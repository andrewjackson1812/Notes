-- Notes 0.18.0: daily BG Tracker (Questie-style floating text, one row per ranked BG).
-- Logic: BGTrackerLogic.lua.
-- Rules kept (wow-addon-lessons): only the addon's own frames; no Blizzard frame is
-- touched; no protected or restricted API; every event payload and API return goes
-- through issecretvalue before use; off unregisters every event (lesson 82); never
-- takes keyboard focus (lesson 19); slash keys are written, never the SlashCmdList
-- global itself (lesson 62).
local _, ns = ...
local B = ns.BGTrackerLogic

local api = {}
local ev                 -- event frame (registered only while on or while the log is on)
local frame, hoverBG, hoverEdges, header, divider, totalFS
local rowFS = {}
local registered = {}
local dragging = false

local S = {
  curKey = nil, curLabel = nil, curKind = "none",  -- BG the player is in now (session only)
  enteredAt = nil,
  matchWinner = nil,
}

local TRACK_EVENTS = {
  "PLAYER_ENTERING_WORLD", "PLAYER_JOINED_PVP_MATCH", "PVP_MATCH_COMPLETE",
  "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
}
local LOG_EVENTS = {
  "PLAYER_ENTERING_WORLD", "PLAYER_JOINED_PVP_MATCH", "PVP_MATCH_COMPLETE", "UPDATE_BATTLEFIELD_SCORE",
  "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "PLAYER_LEAVING_WORLD",
}

local WIDTH, PAD, LINE_H, HEADER_H = 150, 6, 14, 16

local function say(msg)
  if api.say then api.say(msg) else print("|cff66ccffNotes|r: " .. tostring(msg)) end
end

local function getDB()
  local db = api.getDB and api.getDB() or _G.ForeverPriceNotesDB
  return db
end

local function state()
  return B.Normalize(getDB())
end

local function logState()
  return B.LogDB(getDB())
end

local function inCombat()
  if type(_G.InCombatLockdown) == "function" then
    local ok, v = pcall(_G.InCombatLockdown)
    if ok and v == true then return true end
  end
  return false
end

local function stamp()
  if type(_G.date) == "function" then
    local ok, s = pcall(_G.date, "%H:%M:%S")
    if ok and type(s) == "string" then return s end
  end
  return ""
end

-- ---------------------------------------------------------------- client reads (secret-safe)
local function readInstance()
  local info = {}
  local name, itype, _, _, _, _, _, instanceID = B.CallPlain(_G.GetInstanceInfo)
  info.name, info.instanceType, info.map = name, itype, instanceID
  local C = _G.C_PvP
  if type(C) == "table" then info.isBG = B.CallPlain(C.IsBattleground) end
  local M = _G.C_Map
  if type(M) == "table" then info.ui = B.CallPlain(M.GetBestMapForUnit, "player") end
  return info
end

local function readTotal()
  local C = _G.C_MajorFactions
  if type(C) ~= "table" or type(C.GetMajorFactionProgressionInfo) ~= "function" then return nil end
  local ok, info = pcall(C.GetMajorFactionProgressionInfo, B.RANK_FACTION_ID)
  if not ok then return nil end
  return B.SeasonTotal(info, C.GetTotalReputationForRenownLevel)
end

local function readDayKey()
  local secs, now
  local D = _G.C_DateAndTime
  if type(D) == "table" then secs = B.CallPlain(D.GetSecondsUntilDailyReset) end
  now = B.CallPlain(_G.GetServerTime)
  local localDate
  if type(_G.date) == "function" then
    local ok, s = pcall(_G.date, "%Y-%m-%d")
    if ok then localDate = s end
  end
  return B.DayKey(now, secs, localDate)
end

local function clock()
  return tonumber(B.CallPlain(_G.GetServerTime)) or (type(_G.time) == "function" and _G.time()) or 0
end

-- ---------------------------------------------------------------- diagnostic log
local function logSnapshot(tag, extra)
  local l = logState()
  if not l or not l.on then return end
  local info = readInstance()
  local C = type(_G.C_PvP) == "table" and _G.C_PvP or {}
  local total, level, earned = readTotal()
  local parts = {
    "inst=" .. B.LogValue(info.name), "type=" .. B.LogValue(info.instanceType), "map=" .. B.LogValue(info.map),
    "ui=" .. B.LogValue(info.ui), "isBG=" .. B.LogValue(info.isBG),
    "winner=" .. B.LogValue(B.CallPlain(C.GetActiveMatchWinner)),
    "myFaction=" .. B.LogValue(B.CallPlain(_G.GetBattlefieldArenaFaction)),
    "complete=" .. B.LogValue(B.CallPlain(C.IsMatchComplete)),
    "rpTotal=" .. B.LogValue(total), "rank=" .. B.LogValue(level), "rpInRank=" .. B.LogValue(earned),
  }
  local t = state()
  if t then
    parts[#parts + 1] = "lastBG=" .. B.LogValue(t.lastBG)
    parts[#parts + 1] = "baseline=" .. B.LogValue(t.baseline)
    parts[#parts + 1] = "counted=" .. B.LogValue(t.counted)
  end
  if extra then parts[#parts + 1] = extra end
  B.LogAdd(l, stamp(), tag, table.concat(parts, " "))
end

-- ---------------------------------------------------------------- counting
local refresh -- forward

local function rollDay(t)
  B.RollDay(t, readDayKey())
end

-- Credit a positive Rank Point change to the BG it belongs to.
local function creditDelta(t, why)
  local total = readTotal()
  if total == nil then return end
  local base = tonumber(t.baseline)
  if base == nil then t.baseline = total; return end
  local delta = total - base
  t.baseline = total
  if delta <= 0 then return end
  local key, label
  if S.curKind == "ranked" or S.curKind == "other" then
    key, label = S.curKey, S.curLabel
  elseif S.curKind == "av" then
    key = nil -- Alterac Valley: never counted
  elseif t.lastBG and (not t.leftAt or clock() - t.leftAt <= B.PENDING_SECONDS) then
    key, label = t.lastBG, t.lastBGLabel
  end
  if key then B.AddRP(t, key, label, delta) end
  logSnapshot("credit:" .. tostring(why), "delta=" .. tostring(delta) .. " to=" .. tostring(key or "none"))
end

local function enterWorld(t, how)
  local info = readInstance()
  local key, label, kind = B.Identify(info)
  local wasIn = t.inBG
  local prevKey = t.visitKey
  if kind == "none" then
    if wasIn and t.lastBG then t.leftAt = t.leftAt or clock() end
    S.curKey, S.curLabel, S.curKind = nil, nil, "none"
    t.inBG = false
    t.visitKey = nil
    -- Rank Points credited after leaving still go to the last BG (pending window).
    creditDelta(t, "left")
    return
  end
  -- A reload or login inside the same BG is the same visit (saved t.inBG / t.visitKey).
  local newVisit = (not wasIn) or (prevKey ~= key) or how == "joined"
  S.curKey, S.curLabel, S.curKind = key, label, kind
  S.enteredAt = clock()
  t.inBG = true
  t.visitKey = key
  if kind == "av" then
    t.lastBG, t.lastBGLabel, t.leftAt = nil, nil, nil
  else
    t.lastBG, t.lastBGLabel, t.leftAt = key, label, nil
  end
  if newVisit then
    -- New visit: a finished match from an earlier visit no longer blocks counting.
    local C = type(_G.C_PvP) == "table" and _G.C_PvP or {}
    local complete = B.CallPlain(C.IsMatchComplete)
    if complete ~= true then t.counted = false end
    -- Baseline: credit anything earned since the last read to the previous BG first.
    creditDelta(t, "enter")
    local total = readTotal()
    if total ~= nil then t.baseline = total end
  end
end

local function matchComplete(t, winnerArg)
  if t.counted then
    logSnapshot("match:dup")
    return
  end
  local info = readInstance()
  local key, label, kind = B.Identify(info)
  if kind == "none" then
    key, label, kind = S.curKey, S.curLabel, S.curKind
  end
  local C = type(_G.C_PvP) == "table" and _G.C_PvP or {}
  local winner = B.PlainNumber(winnerArg)
  if winner == nil then winner = B.CallPlain(C.GetActiveMatchWinner) end
  local mine = B.CallPlain(_G.GetBattlefieldArenaFaction)
  local win = B.IsWin(winner, mine)
  -- A result that cannot be read (secret) is not final: a later readable event may count it.
  if win == nil and (kind == "ranked" or kind == "other") then
    logSnapshot("match:unreadable", "bg=" .. tostring(key or "none"))
    return
  end
  t.counted = true
  if (kind == "ranked" or kind == "other") and win == true then
    B.AddWin(t, key, label)
  end
  logSnapshot("match", "win=" .. B.LogValue(win) .. " bg=" .. tostring(key or "none"))
  creditDelta(t, "match")
end

-- ---------------------------------------------------------------- frame
local function fill(tex, r, g, b, a)
  if not tex then return end
  if tex.SetColorTexture then tex:SetColorTexture(r, g, b, a or 1) else tex:SetTexture(r, g, b, a or 1) end
end

local function fontObject(fs, name)
  if fs and fs.SetFontObject and _G[name] then pcall(fs.SetFontObject, fs, _G[name]) end
end

local function shadow(fs)
  if not fs then return end
  if fs.SetShadowColor then pcall(fs.SetShadowColor, fs, 0, 0, 0, 1) end
  if fs.SetShadowOffset then pcall(fs.SetShadowOffset, fs, 1, -1) end
end

local function savePos(f)
  local t = state()
  if not t or not f or not f.GetPoint then return end
  local ok, point, _, rel, x, y = pcall(f.GetPoint, f, 1)
  if not ok then return end
  point, rel, x, y = B.Plain(point), B.Plain(rel), B.PlainNumber(x), B.PlainNumber(y)
  if type(point) == "string" and x and y then t.pos = { point, type(rel) == "string" and rel or point, x, y } end
end

local function place(f)
  local t = state()
  f:ClearAllPoints()
  local p = t and t.pos
  if type(p) == "table" then
    f:SetPoint(p[1], UIParent, p[2] or p[1], tonumber(p[3]) or 0, tonumber(p[4]) or 0)
  else
    f:SetPoint("RIGHT", UIParent, "RIGHT", -40, 60)
  end
end

local function applyMouse()
  if not frame then return end
  local t = state()
  local passThrough = (t and t.locked) or inCombat()
  if passThrough and dragging then
    pcall(frame.StopMovingOrSizing, frame)
    dragging = false
  end
  frame:EnableMouse(not passThrough)
  if passThrough and hoverBG then
    hoverBG:Hide()
    for _, e in ipairs(hoverEdges) do e:Hide() end
  end
end

local function showHover(on)
  if not hoverBG then return end
  if on then
    hoverBG:Show()
    for _, e in ipairs(hoverEdges) do e:Show() end
  else
    hoverBG:Hide()
    for _, e in ipairs(hoverEdges) do e:Hide() end
  end
end

local function strWidth(fs)
  if not fs or not fs.GetStringWidth then return 0 end
  local ok, w = pcall(fs.GetStringWidth, fs)
  w = ok and B.PlainNumber(w) or nil
  return w or 0
end

local function newText(parent, font)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fontObject(fs, font)
  shadow(fs)
  fs:SetJustifyH("LEFT")
  return fs
end

local function build()
  if frame then return frame end
  if type(_G.CreateFrame) ~= "function" or not _G.UIParent then return nil end
  local f = CreateFrame("Frame", "ForeverPriceNotesBGTracker", UIParent)
  frame = f
  f:SetWidth(WIDTH)
  f:SetHeight(HEADER_H + 4 * LINE_H + 8 + 2 * PAD)
  f:SetFrameStrata("MEDIUM")
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  place(f)

  -- Hover only: subtle dark tint and a faint gold edge. Hidden otherwise (frameless).
  hoverBG = f:CreateTexture(nil, "BACKGROUND")
  hoverBG:SetAllPoints(f)
  fill(hoverBG, 0, 0, 0, 0.35)
  hoverBG:Hide()
  hoverEdges = {}
  local function edge(p1, p2, w, h)
    local e = f:CreateTexture(nil, "BORDER")
    e:SetPoint(p1, f, p1, 0, 0)
    e:SetPoint(p2, f, p2, 0, 0)
    if w then e:SetWidth(w) end
    if h then e:SetHeight(h) end
    fill(e, 1, 0.82, 0, 0.45)
    e:Hide()
    hoverEdges[#hoverEdges + 1] = e
  end
  edge("TOPLEFT", "TOPRIGHT", nil, 1)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
  edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
  edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)

  header = newText(f, "GameFontNormal")
  header:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -PAD)
  header:SetText("BG Tracker")

  divider = f:CreateTexture(nil, "ARTWORK")
  divider:SetHeight(1)
  fill(divider, 1, 0.82, 0, 0.35)

  f:SetScript("OnEnter", function() showHover(true) end)
  f:SetScript("OnLeave", function() showHover(false) end)
  f:SetScript("OnDragStart", function(self)
    local t = state()
    if (t and t.locked) or inCombat() then return end
    dragging = true
    self:StartMoving()
  end)
  f:SetScript("OnDragStop", function(self)
    local was = dragging
    pcall(self.StopMovingOrSizing, self)
    dragging = false
    if was then savePos(self); place(self) end
  end)
  f:Hide()
  applyMouse()
  return f
end

refresh = function()
  local t = state()
  if not t then return end
  rollDay(t)
  if not t.shown then
    if frame then frame:Hide() end
    return
  end
  local f = build()
  if not f then return end
  local rows, totalText = B.DisplayRows(t)
  local y = -(PAD + HEADER_H)
  local widest = strWidth(header)
  for i, r in ipairs(rows) do
    local fs = rowFS[i]
    if not fs then
      fs = newText(f, "GameFontHighlight")
      if fs.SetTextColor then fs:SetTextColor(1, 1, 1) end
      rowFS[i] = fs
    end
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
    fs:SetText(r.text)
    fs:Show()
    widest = math.max(widest, strWidth(fs))
    y = y - LINE_H
  end
  for i = #rows + 1, #rowFS do rowFS[i]:Hide() end
  y = y - 3
  divider:ClearAllPoints()
  divider:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
  divider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, y)
  y = y - 4
  if not totalFS then
    totalFS = newText(f, "GameFontNormal")
  end
  totalFS:ClearAllPoints()
  totalFS:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
  totalFS:SetText(totalText)
  widest = math.max(widest, strWidth(totalFS))
  y = y - LINE_H
  f:SetWidth(math.max(WIDTH, math.ceil(widest) + 2 * PAD))
  f:SetHeight(-y + PAD)
  applyMouse()
  f:Show()
end
ns.BGTracker_Refresh = refresh

-- ---------------------------------------------------------------- events
local function wantedEvents()
  local want = {}
  local t = state()
  local l = logState()
  if t and t.shown then for _, e in ipairs(TRACK_EVENTS) do want[e] = true end end
  if l and l.on then for _, e in ipairs(LOG_EVENTS) do want[e] = true end end
  return want
end

local function syncEvents()
  if not ev then return end
  local want = wantedEvents()
  for e in pairs(registered) do
    if not want[e] then pcall(ev.UnregisterEvent, ev, e); registered[e] = nil end
  end
  for e in pairs(want) do
    if not registered[e] then
      local ok = pcall(ev.RegisterEvent, ev, e)
      if ok then registered[e] = true end
    end
  end
  if next(registered) == nil and ev.UnregisterAllEvents then pcall(ev.UnregisterAllEvents, ev) end
end

local function onEvent(_, event, a1, a2)
  local t = state()
  if not t then return end
  local l = logState()
  if l and l.on then
    local extra
    if event == "PVP_MATCH_COMPLETE" then
      extra = "argWinner=" .. B.LogValue(a1) .. " argDuration=" .. B.LogValue(a2)
    end
    logSnapshot("ev:" .. tostring(event), extra)
  end
  if not t.shown then return end
  rollDay(t)
  if event == "PLAYER_ENTERING_WORLD" then
    enterWorld(t, false)
  elseif event == "PLAYER_JOINED_PVP_MATCH" then
    enterWorld(t, "joined")
  elseif event == "PVP_MATCH_COMPLETE" then
    matchComplete(t, a1)
  elseif event == "UPDATE_FACTION" or event == "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" then
    if a1 ~= nil and event == "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" then
      local id = B.PlainNumber(a1)
      if id ~= nil and id ~= B.RANK_FACTION_ID then return end
    end
    -- Right after entering, the first read can still be settling: move the baseline instead.
      creditDelta(t, event)
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    applyMouse()
    return
  end
  refresh()
end

-- ---------------------------------------------------------------- slash
-- /pnotes bgtracker [on|off|lock|unlock|reset]
function ns.BGTracker_Slash(rest)
  local t = state()
  if not t then say("The BG Tracker is not ready yet."); return end
  local arg = (type(rest) == "string" and rest:match("^(%S*)") or ""):lower()
  if arg == "" then
    t.shown = not t.shown
  elseif arg == "on" then
    t.shown = true
  elseif arg == "off" then
    t.shown = false
  elseif arg == "lock" then
    t.locked = true
  elseif arg == "unlock" then
    t.locked = false
  elseif arg == "reset" then
    B.ResetToday(t)
    say("BG Tracker: today's counts cleared.")
  else
    say("Use /pnotes bgtracker on|off|lock|unlock|reset")
  end
  if not t.shown then
    if frame then
      if dragging then pcall(frame.StopMovingOrSizing, frame); dragging = false end
      showHover(false)
      frame:Hide()
    end
  else
    -- Turning on: read where the player is and refresh right away.
    if arg == "" or arg == "on" then
      rollDay(t)
      enterWorld(t, false)
    end
  end
  syncEvents()
  refresh()
  if arg == "" or arg == "on" or arg == "off" then
    say("BG Tracker " .. (t.shown and "on" or "off") .. ".")
  elseif arg == "lock" or arg == "unlock" then
    say("BG Tracker " .. (t.locked and "locked (click-through)" or "unlocked") .. ".")
  end
end

-- /pnotes bglog [on|off|clear]
function ns.BGLog_Slash(rest)
  local l = logState()
  if not l then say("The BG log is not ready yet."); return end
  local arg = (type(rest) == "string" and rest:match("^(%S*)") or ""):lower()
  if arg == "on" then
    l.on = true
    syncEvents()
    logSnapshot("logOn", "v=" .. tostring(ns.VERSION))
    say("BG log on (" .. tostring(l.max or B.LOG_MAX) .. " entries kept; written on /reload). Play one BG to the end, then /reload.")
  elseif arg == "off" then
    logSnapshot("logOff")
    l.on = false
    syncEvents()
    say("BG log off.")
  elseif arg == "clear" then
    l.log, l.seq = {}, 0
    say("BG log cleared.")
  else
    say("BG log is " .. (l.on and "on" or "off") .. ", " .. tostring(#l.log) .. " entries kept. /pnotes bglog on|off|clear")
  end
end

function ns.BGTracker_Init(a)
  api = a or {}
  local t = state()
  if not t then return end
  logState()
  ev = CreateFrame("Frame")
  ev:SetScript("OnEvent", onEvent)
  syncEvents()
  rollDay(t)
  if t.shown then
    enterWorld(t, true)
    refresh()
  end
end

-- Test/diagnostic view of what is registered (never used by the UI).
function ns.BGTracker_RegisteredEvents()
  local out = {}
  for e in pairs(registered) do out[#out + 1] = e end
  table.sort(out)
  return out
end
