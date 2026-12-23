-- Notes: built-in Lua error catcher, logic and layout planner (Tim, 23 Dec 2026: "can we make our own within Notes",
-- "yes add it and make it its own tab show mockups"). Pure Lua, no WoW APIs: the live Errors tab (ErrorLog.lua) and
-- the mockup renderer both read ErrorLog_Plan, so the drawing uses the same numbers the frames apply (lessons 31, 32).
-- Every value that reaches this file from the client must already be a plain string (ErrorLog.lua guards secret
-- values with issecretvalue + pcall before calling in here).
local _, ns = ...
ns = ns or {}
local L = {}
ns.ErrorLogLogic = L

L.MAX_ENTRIES = 100      -- unique errors kept in SavedVariables
L.MAX_STACK = 4000       -- characters of stack trace kept per entry
L.MAX_MESSAGE = 1000     -- characters of message kept per entry
L.MAX_PER_SEC = 20       -- captures per second before the flood pause
L.PAUSE_SEC = 3          -- how long capture pauses after a flood

L.KINDS = { lua = "Lua error", taint = "Blocked action", warning = "Lua warning" }

-- ------------------------------------------------------------------ plain text helpers

-- A plain string or nil. Tables, functions, booleans and numbers become nil unless told otherwise.
function L.Str(v)
  if type(v) == "string" then return v end
  return nil
end

local function trim(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end

-- Strip color and link codes so the stored text is plain and cannot start a hyperlink in the detail box.
function L.StripCodes(s)
  s = L.Str(s) or ""
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:gsub("|H.-|h(.-)|h", "%1")
  s = s:gsub("|T.-|t", ""):gsub("|A.-|a", "")
  s = s:gsub("|", "/") -- any leftover escape start becomes a slash (lesson 48 style)
  return s
end

function L.Cap(s, n)
  s = L.Str(s) or ""
  if #s > n then s = s:sub(1, n - 3) .. "..." end
  return s
end

-- ------------------------------------------------------------------ culprit addon

-- Folder name from the first "Interface/AddOns/<Folder>/" (or backslash) path in the text.
local function addonFromPath(text)
  if not text then return nil end
  local norm = text:gsub(string.char(92), "/")
  local folder = norm:match("[Ii]nterface/[Aa]dd[Oo]ns/([^/]+)/") or norm:match("[Ii]nterface/[Aa]dd[Oo]ns/([^/]+)$")
  return folder
end

local function isBlizzardPath(text)
  if not text then return false end
  local norm = text:gsub(string.char(92), "/")
  return norm:find("[Ii]nterface/[Ff]rame[Xx][Mm][Ll]/") ~= nil or norm:find("[Ii]nterface/[Aa]dd[Oo]ns/[Bb]lizzard_") ~= nil
end

-- addonHint: the addon name an ADDON_ACTION_BLOCKED / FORBIDDEN event gives.
-- Returns the culprit folder, "Blizzard UI", or "Unknown".
function L.Culprit(message, stack, addonHint)
  local hint = L.Str(addonHint)
  if hint and trim(hint) ~= "" then return L.Cap(trim(hint), 60) end
  local a = addonFromPath(L.Str(message)) or addonFromPath(L.Str(stack))
  if a then
    if a:lower():match("^blizzard_") then return a end
    return L.Cap(a, 60)
  end
  if isBlizzardPath(L.Str(message)) or isBlizzardPath(L.Str(stack)) then return "Blizzard UI" end
  return "Unknown"
end

-- ------------------------------------------------------------------ dedupe key

-- First stack line that names a file (skips the "Stack:" header and our own handler frames).
function L.FirstStackLine(stack)
  stack = L.Str(stack) or ""
  for line in (stack .. string.char(10)):gmatch("(.-)" .. string.char(10)) do
    local t = trim(line)
    if t ~= "" and t ~= "Stack:" and not t:find("ErrorLog%.lua") then return t end
  end
  return ""
end

-- Normalize a message: drop the leading path and line number differences are kept, but collapse spaces,
-- strip codes, and replace memory addresses (table: 0x...) so the same error merges.
function L.Normalize(message)
  local s = L.StripCodes(L.Str(message) or "")
  s = s:gsub("0x%x+", "0x")
  s = s:gsub("%s+", " ")
  return trim(s)
end

function L.Key(kind, message, stack)
  return tostring(kind) .. string.char(1) .. L.Normalize(message) .. string.char(1) .. L.Normalize(L.FirstStackLine(stack))
end

-- ------------------------------------------------------------------ store

-- store = { entries = { e, ... } (newest last-seen first is done by List), nextId = n }
function L.NewStore()
  return { entries = {}, nextId = 1 }
end

local function findKey(store, key)
  for i = 1, #store.entries do
    if store.entries[i].key == key then return store.entries[i], i end
  end
  return nil
end

local function dropOldest(store)
  while #store.entries > L.MAX_ENTRIES do
    local oi, ot = nil, nil
    for i, e in ipairs(store.entries) do
      local t = tonumber(e.lastTime) or 0
      if not ot or t < ot then oi, ot = i, t end
    end
    table.remove(store.entries, oi)
  end
end

-- Add or merge one plain-string error. Returns entry, isNew.
function L.Add(store, kind, message, stack, now, addonHint)
  kind = (kind == "taint" or kind == "warning") and kind or "lua"
  message = L.Cap(L.StripCodes(L.Str(message) or "(no message)"), L.MAX_MESSAGE)
  stack = L.Cap(L.StripCodes(L.Str(stack) or ""), L.MAX_STACK)
  now = tonumber(now) or 0
  local key = L.Key(kind, message, stack)
  local e = findKey(store, key)
  if e then
    e.count = (tonumber(e.count) or 0) + 1
    e.lastTime = now
    e.session = true
    if stack ~= "" and (not e.stack or e.stack == "") then e.stack = stack end
    return e, false
  end
  e = {
    id = store.nextId or 1, key = key, kind = kind,
    addon = L.Culprit(message, stack, addonHint),
    message = message, stack = stack, count = 1,
    firstTime = now, lastTime = now, session = true,
  }
  store.nextId = (store.nextId or 1) + 1
  store.entries[#store.entries + 1] = e
  dropOldest(store)
  return e, true
end

-- Load saved entries (after login): plain fields only, caps applied, all marked as earlier sessions.
function L.LoadSaved(saved)
  local store = L.NewStore()
  if type(saved) ~= "table" or type(saved.entries) ~= "table" then return store end
  local maxId = 0
  for _, s in ipairs(saved.entries) do
    if type(s) == "table" and type(s.message) == "string" then
      local e = {
        id = tonumber(s.id) or (#store.entries + 1),
        kind = (s.kind == "taint" or s.kind == "warning") and s.kind or "lua",
        addon = type(s.addon) == "string" and L.Cap(s.addon, 60) or "Unknown",
        message = L.Cap(s.message, L.MAX_MESSAGE),
        stack = type(s.stack) == "string" and L.Cap(s.stack, L.MAX_STACK) or "",
        count = math.max(1, math.floor(tonumber(s.count) or 1)),
        firstTime = tonumber(s.firstTime) or 0,
        lastTime = tonumber(s.lastTime) or 0,
        session = false,
      }
      e.key = L.Key(e.kind, e.message, e.stack)
      if e.id > maxId then maxId = e.id end
      store.entries[#store.entries + 1] = e
    end
  end
  store.nextId = math.max(tonumber(saved.nextId) or 1, maxId + 1)
  dropOldest(store)
  return store
end

-- Plain copy for SavedVariables (strings, numbers, booleans only).
function L.SaveCopy(store)
  local out = { entries = {}, nextId = store.nextId or 1 }
  for _, e in ipairs(store.entries) do
    out.entries[#out.entries + 1] = {
      id = e.id, kind = e.kind, addon = e.addon, message = e.message, stack = e.stack,
      count = e.count, firstTime = e.firstTime, lastTime = e.lastTime,
    }
  end
  return out
end

-- Merge entries caught before SavedVariables were ready into the loaded store.
function L.MergeEarly(store, early)
  for _, e in ipairs(early or {}) do
    for _ = 1, (tonumber(e.count) or 1) do
      local m = findKey(store, e.key)
      if m then
        m.count = (m.count or 0) + 1
        m.lastTime = math.max(m.lastTime or 0, e.lastTime or 0)
        m.session = true
      else
        local c = {}
        for k, v in pairs(e) do c[k] = v end
        c.id = store.nextId
        store.nextId = store.nextId + 1
        c.session = true
        store.entries[#store.entries + 1] = c
        break
      end
    end
  end
  dropOldest(store)
  return store
end

-- ------------------------------------------------------------------ flood throttle

-- state = { start = t, n = count in this second, pausedUntil = t, noticed = bool }
-- Returns "ok", "pause" (this event starts a pause: record one notice), or "drop".
function L.Throttle(state, now)
  now = tonumber(now) or 0
  if state.pausedUntil and now < state.pausedUntil then return "drop" end
  if not state.start or now - state.start >= 1 or now < state.start then
    state.start, state.n = now, 0
  end
  state.n = (state.n or 0) + 1
  if state.n > L.MAX_PER_SEC then
    state.pausedUntil = now + L.PAUSE_SEC
    return "pause"
  end
  return "ok"
end

-- ------------------------------------------------------------------ lists and labels

function L.List(store, scope, addon)
  local out = {}
  for _, e in ipairs(store.entries or {}) do
    if (scope ~= "session" or e.session) and (not addon or addon == "" or addon == "all" or e.addon == addon) then
      out[#out + 1] = e
    end
  end
  table.sort(out, function(a, b)
    if (a.lastTime or 0) ~= (b.lastTime or 0) then return (a.lastTime or 0) > (b.lastTime or 0) end
    return (a.id or 0) > (b.id or 0)
  end)
  return out
end

function L.Addons(store, scope)
  local seen, out = {}, {}
  for _, e in ipairs(L.List(store, scope)) do
    if not seen[e.addon] then seen[e.addon] = true; out[#out + 1] = e.addon end
  end
  table.sort(out)
  return out
end

function L.SessionCount(store)
  local n = 0
  for _, e in ipairs(store.entries or {}) do
    if e.session then n = n + (tonumber(e.count) or 1) end
  end
  return n
end

function L.SessionUnique(store)
  local n = 0
  for _, e in ipairs(store.entries or {}) do if e.session then n = n + 1 end end
  return n
end

function L.TabLabel(sessionCount)
  sessionCount = tonumber(sessionCount) or 0
  if sessionCount <= 0 then return "Errors" end
  if sessionCount > 99 then return "Errors (99+)" end
  return "Errors (" .. sessionCount .. ")"
end

function L.KindLabel(kind) return L.KINDS[kind] or L.KINDS.lua end

-- 24-hour clock text from an epoch, via the caller's date function (os.date in game is fine).
function L.TimeText(t, dateFn)
  t = tonumber(t) or 0
  if t <= 0 then return "?" end
  if dateFn then
    local ok, s = pcall(dateFn, "%H:%M:%S", t)
    if ok and type(s) == "string" then return s end
  end
  return tostring(t)
end

function L.DateText(t, dateFn)
  t = tonumber(t) or 0
  if t <= 0 then return "?" end
  if dateFn then
    local ok, s = pcall(dateFn, "%b %d, %H:%M:%S", t)
    if ok and type(s) == "string" then return s end
  end
  return tostring(t)
end

function L.DetailText(e, dateFn)
  if not e then return "" end
  local head = (e.addon or "Unknown") .. " - " .. L.KindLabel(e.kind) .. " - x" .. tostring(e.count or 1)
  local times = "First: " .. L.DateText(e.firstTime, dateFn) .. "    Last: " .. L.DateText(e.lastTime, dateFn)
    .. (e.session and "    (this session)" or "    (earlier session)")
  local body = e.message or ""
  local st = e.stack or ""
  if st ~= "" then body = body .. string.char(10, 10) .. st end
  return head .. string.char(10) .. times .. string.char(10, 10) .. body
end

-- Body only (message + stack) for the detail box; the detail header already shows addon, kind, count and times.
function L.DetailBody(e)
  if not e then return "" end
  local body = e.message or ""
  local st = e.stack or ""
  if st ~= "" then body = body .. string.char(10, 10) .. st end
  return body
end

function L.ShortMessage(message)
  local s = L.Str(message) or ""
  s = s:gsub(string.char(92), "/")
  -- drop the leading "Interface/AddOns/X/File.lua:12: " path so the list shows the message itself
  local rest = s:match("^.-%.lua:%d+:%s*(.+)$") or s:match("^%[string [^%]]+%]:%d+:%s*(.+)$") or s
  return (rest:gsub(string.char(10) .. ".*$", ""))
end

-- ------------------------------------------------------------------ layout planner

L.PAD = 6
L.HEADER_H = 24
L.ROW_H = 34
L.DETAIL_HEAD_H = 46
L.FOOT_H = 16
L.GUTTER = 22
L.SPLIT_GAP = 6

local function rect(x, y, w, h) return { x = x, y = y, w = math.max(0, w), h = math.max(0, h) } end

-- Header pieces, left to right then right to left. Labels give way to shorter ones on narrow panels;
-- every button carries tooltip=true (lesson 31).
local function planHeader(w, opts, measure)
  local H = {}
  local y, h = L.PAD, L.HEADER_H - 4
  local x = L.PAD
  local function btn(name, label, tip, bw)
    local r = rect(x, y, bw, h); r.name, r.label, r.tooltip, r.tip = name, label, true, tip
    H[#H + 1] = r
    x = x + bw + 4
    return r
  end
  local session = opts.scope ~= "all"
  local b1 = btn("scopeSession", "Session", "Show only errors caught since you logged in or reloaded", 62)
  b1.on = session
  local b2 = btn("scopeAll", "All", "Show errors from earlier sessions too (kept after /reload)", 40)
  b2.on = not session
  x = x + 6
  local addonLabel = (opts.addon and opts.addon ~= "all") and ("Addon: " .. opts.addon) or "Addon: All"
  if measure(addonLabel) + 14 > 150 then addonLabel = (opts.addon and opts.addon ~= "all") and opts.addon or "All addons" end
  -- right side width: Copy 50, Clear 50, Capture 84, gaps
  local rightW = 50 + 4 + 50 + 4 + 84
  local availAddon = (w - L.PAD - rightW - 8) - x
  local addonW = math.max(70, math.min(150, availAddon))
  if addonW < 110 and opts.addon and opts.addon ~= "all" then addonLabel = opts.addon end
  if addonW < 110 and (not opts.addon or opts.addon == "all") then addonLabel = "All addons" end
  btn("addonFilter", addonLabel, "Click to show the next addon; right-click to go back. Shows one addon at a time or all.", addonW)

  -- right side
  local rx = w - L.PAD
  local function rbtn(name, label, tip, bw)
    rx = rx - bw
    local r = rect(rx, y, bw, h); r.name, r.label, r.tooltip, r.tip = name, label, true, tip
    H[#H + 1] = r
    rx = rx - 4
    return r
  end
  rbtn("copy", "Copy", "Selects all text in the detail box. Then press Cmd+C to copy it.", 50)
  rbtn("clear", "Clear", "Delete every saved error from the log", 50)
  local capLabel = opts.capture == false and "Capture: Off" or "Capture: On"
  local cb = rbtn("capture", capLabel, "Turn the error catcher on or off (same as /pnotes errors on|off)", 84)
  cb.on = opts.capture ~= false

  -- summary in the middle
  local sx = x + 4
  local sw = rx - 4 - sx
  if sw >= 60 then
    local r = rect(sx, y, sw, h); r.name, r.role = "summary", "label"
    r.text = opts.summary or ""
    r.short = opts.summaryShort or r.text
    r.tooltip = true
    H[#H + 1] = r
  end
  return H
end

-- ErrorLog_Plan(w, h, opts) -> plan of panel-local rects (y down from the panel top).
-- opts: scope ("session"|"all"), addon, capture (bool), summary, summaryShort, rows (number of list rows),
--       measure (text -> px) optional.
function L.Plan(w, h, opts)
  w = math.max(200, tonumber(w) or 700)
  h = math.max(120, tonumber(h) or 320)
  opts = opts or {}
  local measure = opts.measure or function(t) return #(t or "") * 6 end
  local P = { w = w, h = h, header = planHeader(w, opts, measure) }
  local top = L.PAD + L.HEADER_H + 2
  local bottom = h - L.PAD - L.FOOT_H
  local bodyH = math.max(40, bottom - top)
  local inner = w - 2 * L.PAD
  local leftW = math.floor(inner * 0.40)
  if leftW < 170 then leftW = 170 end
  if leftW > 420 then leftW = 420 end
  P.list = rect(L.PAD, top, leftW, bodyH)
  P.list.role = "scroll"
  -- LayoutPlan.lua loads after this file (TOC). Plan() runs later, once Layout_ScrollParts exists.
  local scrollParts = ns.Layout_ScrollParts
  local function parts(frame, prefix)
    if type(scrollParts) == "function" then return scrollParts(frame, prefix) end
    local g = 22
    local content = rect(frame.x, frame.y, math.max(1, (frame.w or 0) - g), frame.h)
    local gutter = rect(frame.x + (frame.w or 0) - g, frame.y, g, frame.h)
    return content, gutter, gutter, nil, nil
  end
  local lc, lg, lt, lu, ld = parts(P.list, "errorsList")
  P.listContent, P.listGutter, P.listTrack, P.listUp, P.listDown = lc, lg, lt, lu, ld
  local dx = L.PAD + leftW + L.SPLIT_GAP
  P.detail = rect(dx, top, w - L.PAD - dx, bodyH)
  P.detailHead = rect(dx + 4, top + 2, P.detail.w - 8, L.DETAIL_HEAD_H - 4)
  local boxY = top + L.DETAIL_HEAD_H
  P.detailScroll = rect(dx, boxY, P.detail.w, math.max(20, top + bodyH - boxY))
  P.detailScroll.role = "scroll"
  local dc, dg, dt, du, dd = parts(P.detailScroll, "errorsDetail")
  P.detailContent, P.detailGutter, P.detailTrack, P.detailUp, P.detailDown = dc, dg, dt, du, dd
  P.footer = rect(L.PAD, h - L.PAD - L.FOOT_H + 1, inner, L.FOOT_H - 2)
  P.rowH = L.ROW_H
  P.visibleRows = math.max(1, math.floor(bodyH / L.ROW_H))
  return P
end

ns.ErrorLog_Plan = L.Plan

-- Flat list of every rect the QC overlap check should look at.
function L.PlanRects(P)
  local out = {}
  for _, r in ipairs(P.header) do out[#out + 1] = r end
  for _, k in ipairs({ "list", "listContent", "listGutter", "listTrack", "listUp", "listDown", "detail", "detailHead",
      "detailScroll", "detailContent", "detailGutter", "detailTrack", "detailUp", "detailDown", "footer" }) do
    if P[k] then local r = {}; for a, b in pairs(P[k]) do r[a] = b end; r.name = r.name or k; out[#out + 1] = r end
  end
  return out
end

return L
