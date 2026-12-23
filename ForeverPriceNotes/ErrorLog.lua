-- Notes: built-in Lua error catcher and the "Errors" tab (Tim, 23 Dec 2026: "can we make our own within Notes",
-- "yes add it and make it its own tab show mockups").
-- Capture: chains seterrorhandler (inside pcall) and listens for ADDON_ACTION_BLOCKED, ADDON_ACTION_FORBIDDEN and
-- LUA_WARNING. Steps aside when !BugGrabber is loaded. Every client value is checked with issecretvalue and read
-- inside pcall, so a secret value in a battleground or in combat can never make the catcher itself error (lesson 1).
-- Only own frames; no Blizzard frame writes, no protected APIs, no global replacements. The detail box is
-- SetAutoFocus(false) and takes focus only from a click in it (lesson 19). Layout comes from ErrorLogLogic.Plan.
local _, ns = ...
ns = ns or {}
local L = ns.ErrorLogLogic
local E = {}
ns.ErrorLog = E

local PANEL_NAME = "ForeverPriceNotesErrorsPanel"
local S = { store = L.NewStore(), early = nil, ready = false, throttle = {}, installed = false, steppedAside = false,
  scope = "session", addon = "all", selected = nil, offset = 0, lastTop = 78, rows = {}, capture = true, silent = true }
E.S = S

local api = nil
local panel, list, listChild, detail, detailEdit, footer
local hdr = {}
local shown = false
local tabBtn, tabBg, tabFs

-- ------------------------------------------------------------------ guarded reads

local function isSecret(v)
  if type(issecretvalue) ~= "function" then return false end
  local ok, s = pcall(issecretvalue, v)
  return ok and s == true
end

-- Plain string from any client value, or nil (secret, table, error).
local function plainStr(v)
  if v == nil or isSecret(v) then return nil end
  local t = type(v)
  if t == "string" then return v end
  if t == "number" then
    local ok, s = pcall(tostring, v)
    if ok and type(s) == "string" and not isSecret(s) then return s end
  end
  return nil
end

local function plainNum(v)
  if v == nil or isSecret(v) then return nil end
  return tonumber(v)
end

local function now()
  if type(time) == "function" then
    local ok, t = pcall(time)
    t = ok and plainNum(t) or nil
    if t then return t end
  end
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    t = ok and plainNum(t) or nil
    if t then return math.floor(t) end
  end
  return 0
end

local function fill(tex, r, g, b, a)
  if not tex then return end
  if tex.SetColorTexture then tex:SetColorTexture(r, g, b, a or 1) else tex:SetTexture(r, g, b, a or 1) end
end

local function font(fs, name)
  if fs and fs.SetFontObject and _G[name] then pcall(fs.SetFontObject, fs, _G[name]) end
end

local function say(msg)
  if api and api.say then api.say(msg) else print("|cff66ccffNotes|r: " .. msg) end
end

local function root()
  local r = api and api.getDB and api.getDB() or _G.ForeverPriceNotesDB
  return type(r) == "table" and r or nil
end

local function settings()
  local r = root()
  if not r then return nil end
  if type(r.errorLog) ~= "table" then r.errorLog = {} end
  return r.errorLog
end

function E.CaptureOn()
  local s = settings()
  if s and s.on == false then return false end
  return true
end

local function bugGrabberLoaded()
  if rawget(_G, "BugGrabber") ~= nil then return true end
  local C = rawget(_G, "C_AddOns")
  if C and type(C.IsAddOnLoaded) == "function" then
    local ok, loaded = pcall(C.IsAddOnLoaded, "!BugGrabber")
    if ok and loaded == true then return true end
  end
  return false
end

-- ------------------------------------------------------------------ capture

local prevHandler = nil
local inHandler = false

local function stackText(skip)
  local ds = rawget(_G, "debugstack")
  if type(ds) ~= "function" then return "" end
  local ok, s = pcall(ds, skip or 3, 25, 12)
  return (ok and plainStr(s)) or ""
end

local refresh -- forward
local persist -- forward
local requestRefresh -- forward

-- Record one error. kind "lua" | "taint" | "warning". Never raises.
-- Does not copy the full store or refresh the UI here: persist on logout / Clear / Init,
-- and coalesce UI work with a dirty flag (Claude review, PR #12).
local function record(kind, message, stack, addonHint)
  if not E.CaptureOn() or S.steppedAside then return end
  local msg = plainStr(message)
  if not msg then msg = "(error text hidden by the game)" end
  local st = plainStr(stack) or ""
  local hint = plainStr(addonHint)
  local t = now()
  local verdict = L.Throttle(S.throttle, (type(GetTime) == "function" and plainNum(select(2, pcall(GetTime)))) or t)
  if verdict == "drop" then
    S.dropped = (S.dropped or 0) + 1
    return
  end
  local store = S.ready and S.store or (S.early or L.NewStore())
  if not S.ready then S.early = store end
  if verdict == "pause" then
    L.Add(store, "warning", "Notes error catcher: too many errors at once (over " .. L.MAX_PER_SEC
      .. " per second). Capture paused for " .. L.PAUSE_SEC .. " seconds so the game does not lag.", "", t, "Notes (paused)")
  else
    L.Add(store, kind, msg, st, t, hint)
  end
  if E.AlertNew then pcall(E.AlertNew) end
  if requestRefresh then requestRefresh() end
end
E.Record = record

persist = function()
  if not S.ready then return end
  local s = settings()
  if s then s.saved = L.SaveCopy(S.store) end
end
E.Persist = persist

local refreshQueued = false
requestRefresh = function()
  S.refreshDirty = true
  if refreshQueued then return end
  refreshQueued = true
  local function flush()
    refreshQueued = false
    if not S.refreshDirty then return end
    S.refreshDirty = false
    if refresh then pcall(refresh) end
    if S.refreshDirty then requestRefresh() end
  end
  local CT = rawget(_G, "C_Timer")
  if type(CT) == "table" and type(CT.After) == "function" then
    local ok = pcall(CT.After, 0, flush)
    if ok then return end
  end
  flush()
end

-- ------------------------------------------------------------------ alerts (Tim, 23 Dec 2026: "maybe a red dot like
-- notification on the icon, and 1 single mesage <<check error log>>")
-- A new error while the Errors tab is not open: red dot on the Notes minimap button + ONE chat line.
-- Both clear when the Errors tab opens or the log is cleared; a later new error can alert once again.
local ALERT_TEXT = "<<check error log>>"
local DOT_TEXTURE = [[Interface\AddOns\ForeverPriceNotes\Textures\QWDot]] -- bundled 64x64 white circle, tinted red

local function minimapButton()
  local b = rawget(_G, "ForeverPriceNotesMinimapButton")
  if type(b) == "table" and b.CreateTexture then return b end
  return nil
end

local function ensureDot(btn)
  if btn.fpnErrorDot then return btn.fpnErrorDot end
  local dot
  -- own overlay frame above the button's ring, mouse disabled so clicks still reach the button
  local okF, holder = pcall(CreateFrame, "Frame", nil, btn)
  local parent = (okF and holder) or btn
  if holder then
    holder:SetAllPoints(btn)
    if holder.EnableMouse then holder:EnableMouse(false) end
    if holder.SetFrameLevel and btn.GetFrameLevel then
      local okL, lvl = pcall(btn.GetFrameLevel, btn)
      if okL and type(lvl) == "number" then pcall(holder.SetFrameLevel, holder, lvl + 5) end
    end
    btn.fpnErrorDotHolder = holder
  end
  dot = parent:CreateTexture(nil, "OVERLAY", nil, 7)
  dot:SetSize(11, 11)
  dot:SetPoint("TOPRIGHT", btn, "TOPRIGHT", -3, -3)
  local okT, applied = pcall(dot.SetTexture, dot, DOT_TEXTURE)
  if okT and applied then
    if dot.SetVertexColor then dot:SetVertexColor(1, 0.12, 0.1, 1) end
  else
    -- fallback: drawn red square with a dark edge (no texture file needed)
    dot:SetColorTexture(1, 0.12, 0.1, 1)
  end
  -- dark outline behind the dot so it reads on any minimap background
  local back = parent:CreateTexture(nil, "OVERLAY", nil, 6)
  back:SetSize(14, 14)
  back:SetPoint("CENTER", dot, "CENTER", 0, 0)
  local okB, appliedB = pcall(back.SetTexture, back, DOT_TEXTURE)
  if okB and appliedB then
    if back.SetVertexColor then back:SetVertexColor(0, 0, 0, 0.9) end
  else
    back:SetColorTexture(0, 0, 0, 0.9)
  end
  dot.fpnBack = back
  dot:Hide(); back:Hide()
  btn.fpnErrorDot = dot
  return dot
end

function E.UpdateDot()
  local btn = minimapButton()
  if not btn then return end -- button not built yet (or never): minimapCreate calls ErrorLog_MinimapReady later
  local ok, dot = pcall(ensureDot, btn)
  if not ok or not dot then return end
  local on = S.alertPending == true
  if on then dot:Show(); if dot.fpnBack then dot.fpnBack:Show() end
  else dot:Hide(); if dot.fpnBack then dot.fpnBack:Hide() end end
end

local function printAlert()
  local cf = rawget(_G, "DEFAULT_CHAT_FRAME")
  if type(cf) == "table" and type(cf.AddMessage) == "function" then
    pcall(cf.AddMessage, cf, "|cff66ccffNotes|r: " .. ALERT_TEXT)
    return
  end
  if type(print) == "function" then pcall(print, "|cff66ccffNotes|r: " .. ALERT_TEXT) end
end

function E.AlertNew()
  if not E.CaptureOn() or S.steppedAside then return end
  -- Skip the alert only while the Errors tab is actually on screen. Closing Notes
  -- leaves `shown` true, so a closed window must still alert (Claude review, PR #12).
  if shown and panel and panel:IsVisible() then return end
  S.alertPending = true
  if not S.alertSaid then
    S.alertSaid = true
    printAlert()
  end
  E.UpdateDot()
end

function E.AckAlert()
  S.alertPending = false
  S.alertSaid = false
  E.UpdateDot()
end

-- Core calls this at the end of minimapCreate (also covers a button built later at PLAYER_LOGIN).
function ns.ErrorLog_MinimapReady()
  pcall(E.UpdateDot)
end

local function handler(msg)
  if not inHandler then
    inHandler = true
    pcall(record, "lua", msg, stackText(4))
    inHandler = false
  end
  -- Silent (default): keep Blizzard's error popup from opening on every cast. Otherwise pass it on.
  if S.silent and E.CaptureOn() and not S.steppedAside then return end
  if type(prevHandler) == "function" and prevHandler ~= handler then
    return prevHandler(msg)
  end
end
E.Handler = handler

local ev = CreateFrame("Frame")

local function setEvents(on)
  if on then
    pcall(ev.RegisterEvent, ev, "ADDON_ACTION_BLOCKED")
    pcall(ev.RegisterEvent, ev, "ADDON_ACTION_FORBIDDEN")
    pcall(ev.RegisterEvent, ev, "LUA_WARNING")
    pcall(ev.RegisterEvent, ev, "ADDON_LOADED")
  else
    pcall(ev.UnregisterEvent, ev, "ADDON_ACTION_BLOCKED")
    pcall(ev.UnregisterEvent, ev, "ADDON_ACTION_FORBIDDEN")
    pcall(ev.UnregisterEvent, ev, "LUA_WARNING")
  end
end

local function currentErrorHandler()
  local geh = rawget(_G, "geterrorhandler")
  if type(geh) ~= "function" then return nil end
  local ok, h = pcall(geh)
  if ok then return h end
  return nil
end

-- Restore the previous handler only while Notes still owns the chain.
-- If !BugGrabber (or anyone else) already replaced it, leave that handler alone.
local function restorePrevHandler()
  if not S.installed then return end
  local seh = rawget(_G, "seterrorhandler")
  if type(seh) == "function" and type(prevHandler) == "function" and currentErrorHandler() == handler then
    pcall(seh, prevHandler)
  end
  S.installed = false
end

local function install()
  if S.installed then return end
  if bugGrabberLoaded() then
    S.steppedAside = true
    return
  end
  local seh = rawget(_G, "seterrorhandler")
  if type(seh) == "function" then
    local ok, prev = pcall(seh, handler)
    if ok then
      if prev ~= handler then prevHandler = prev end
      S.installed = true
    end
  end
  setEvents(E.CaptureOn())
end

ev:SetScript("OnEvent", function(_, event, a1, a2)
  if event == "ADDON_LOADED" then
    local n = plainStr(a1)
    if n == "!BugGrabber" and not S.steppedAside then
      S.steppedAside = true
      setEvents(false)
      restorePrevHandler()
      if refresh then pcall(refresh) end
    end
    return
  end
  if event == "PLAYER_LOGOUT" then
    persist()
    return
  end
  if inHandler then return end
  inHandler = true
  if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
    local addon = plainStr(a1) or "Unknown"
    local fn = plainStr(a2) or "?"
    local word = (event == "ADDON_ACTION_BLOCKED") and "blocked" or "forbidden"
    -- Empty stack: the event handler's own stack is Notes, not the blocked addon.
    pcall(record, "taint", addon .. " has been " .. word .. " from an action only available to the Blizzard UI (" .. fn .. ")",
      "", addon)
  elseif event == "LUA_WARNING" then
    -- LUA_WARNING: warningType, warningText (order guarded by type checks)
    local text = plainStr(a2) or plainStr(a1) or "(warning text hidden by the game)"
    pcall(record, "warning", text, "")
  end
  inHandler = false
end)

pcall(ev.RegisterEvent, ev, "PLAYER_LOGOUT")

-- Install at file load so errors from addons that load after Notes are caught too.
pcall(install)

-- Called from Core on ADDON_LOADED (SavedVariables ready).
function ns.ErrorLog_Init(pnApi)
  api = api or {}
  for k, v in pairs(pnApi or {}) do api[k] = v end
  local s = settings()
  if s then
    S.store = L.LoadSaved(s.saved)
    if s.on == false then
      -- Capture was saved off: drop anything caught before SavedVariables were ready.
      S.early = nil
      if E.AckAlert then E.AckAlert() end
    elseif S.early then
      L.MergeEarly(S.store, S.early.entries)
      S.early = nil
    end
    s.saved = L.SaveCopy(S.store)
    S.silent = s.silent ~= false
  end
  S.ready = true
  pcall(install)
  setEvents(E.CaptureOn() and not S.steppedAside)
  persist()
  if refresh then pcall(refresh) end
end

local function setCapture(on)
  local s = settings()
  if s then s.on = on and true or false end
  setEvents(on and not S.steppedAside) -- lesson 82: off means no event registrations
  if refresh then pcall(refresh) end
end

-- ------------------------------------------------------------------ tab label

local function updateTab()
  if not tabBtn then return end
  local n = L.SessionCount(S.store)
  local label = L.TabLabel(n)
  if tabFs then
    tabFs:SetText(label)
    if tabFs.SetTextColor then
      if shown then tabFs:SetTextColor(1, 1, 1)
      elseif n > 0 then tabFs:SetTextColor(1, 0.35, 0.3)
      else tabFs:SetTextColor(1, 0.6, 0.55) end
    end
  end
  local w = 52
  if tabFs and tabFs.GetStringWidth then
    local ok, sw = pcall(tabFs.GetStringWidth, tabFs)
    sw = ok and plainNum(sw) or nil
    if sw and sw > 10 then w = math.max(52, math.floor(sw + 16)) end
  end
  if tabBtn.fpnWidth ~= w then
    tabBtn:SetWidth(w)
    tabBtn.fpnWidth = w
    if api and api.layout then api.layout() end
  end
  if tabBg then
    if shown then fill(tabBg, 0.34, 0.10, 0.10, 1)
    elseif n > 0 then fill(tabBg, 0.24, 0.07, 0.07, 1)
    else fill(tabBg, 0.16, 0.08, 0.08, 1) end
  end
end

-- ------------------------------------------------------------------ UI

local function place(f, r, parent)
  if not f or not r then return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", parent or panel, "TOPLEFT", r.x, -r.y)
  f:SetSize(math.max(1, r.w), math.max(1, r.h))
end

local function mkButton(parent, name)
  local b = CreateFrame("Button", name, parent)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  b.fpnBg = bg
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  fill(hl, 1, 1, 1, 0.10)
  local fs = b:CreateFontString(nil, "OVERLAY")
  font(fs, "GameFontNormalSmall")
  fs:SetPoint("CENTER")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  b.fpnLabel = fs
  return b
end

local function tip(self, text)
  if not GameTooltip or not text then return end
  GameTooltip:SetOwner(self, "ANCHOR_TOP")
  if GameTooltip.SetText then GameTooltip:SetText(text, 1, 1, 1, 1, true) end
  GameTooltip:Show()
end

local function paintBtn(b, on, kind)
  if not b then return end
  if kind == "capture" then
    if on then fill(b.fpnBg, 0.12, 0.30, 0.14, 1); b.fpnLabel:SetTextColor(0.6, 1, 0.6)
    else fill(b.fpnBg, 0.32, 0.10, 0.10, 1); b.fpnLabel:SetTextColor(1, 0.55, 0.5) end
  elseif on then
    fill(b.fpnBg, 0.30, 0.25, 0.10, 1); b.fpnLabel:SetTextColor(1, 1, 1)
  else
    fill(b.fpnBg, 0.14, 0.14, 0.17, 1); b.fpnLabel:SetTextColor(1, 0.82, 0.3)
  end
end

local function makeScroll(name, parent)
  local okS, sc = pcall(CreateFrame, "ScrollFrame", name, parent, "UIPanelScrollFrameTemplate")
  local sc2 = (okS and sc) or CreateFrame("ScrollFrame", name, parent)
  sc2:EnableMouseWheel(true)
  return sc2
end

-- Put the template's scroll bar inside the reserved 22 px gutter, arrows inside the pane (lesson 32).
local function showBar(scroll, contentH, viewH)
  local sb = scroll and scroll.ScrollBar
  if type(sb) ~= "table" then return end
  local need = (tonumber(contentH) or 0) > (tonumber(viewH) or 0) + 1
  if sb.SetShown then sb:SetShown(need) elseif need then sb:Show() else sb:Hide() end
end

local function placeBar(scroll)
  local sb = scroll and scroll.ScrollBar
  if type(sb) ~= "table" or not sb.ClearAllPoints then return end
  local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
  local btnH = ns.LAYOUT_SCROLL_BTN_H or 16
  local trackW = ns.LAYOUT_SCROLL_TRACK_W or 16
  local inset = -math.floor(((gutter - trackW) / 2) + 0.5)
  sb:ClearAllPoints()
  if sb.SetWidth then sb:SetWidth(trackW) end
  sb:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", inset, -btnH)
  sb:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", inset, btnH)
end

local KIND_COLOR = { lua = { 1, 0.35, 0.3 }, taint = { 1, 0.62, 0.2 }, warning = { 1, 0.85, 0.35 } }

local function currentList()
  return L.List(S.store, S.scope, S.addon)
end

local function findEntry(id)
  for _, e in ipairs(S.store.entries) do if e.id == id then return e end end
  return nil
end

local applyDetailHeight -- forward
local layout -- forward

local function resetListScroll()
  if list and list.SetVerticalScroll then list:SetVerticalScroll(0) end
end

local function resetDetailScroll()
  if S.detailScroll and S.detailScroll.SetVerticalScroll then S.detailScroll:SetVerticalScroll(0) end
end

-- Write S.detailText first so OnTextChanged never fights a programmatic SetText.
local function setDetailText(text, resetScroll)
  text = text or ""
  S.detailText = text
  if detailEdit then
    local cur = detailEdit.GetText and plainStr(detailEdit:GetText())
    if cur ~= text then detailEdit:SetText(text) end -- lesson 13: write only when it changes
    if detailEdit.SetCursorPosition then detailEdit:SetCursorPosition(0) end
  end
  if applyDetailHeight then applyDetailHeight() end
  if resetScroll then resetDetailScroll() end
end

local function selectEntry(id)
  S.selected = id
  local e = findEntry(id)
  setDetailText(e and L.DetailBody(e, date) or "", true)
  if refresh then refresh() end
end

local function cycleAddon(dir)
  local names = L.Addons(S.store, S.scope)
  local all = { "all" }
  for _, n in ipairs(names) do all[#all + 1] = n end
  local idx = 1
  for i, n in ipairs(all) do if n == S.addon then idx = i end end
  idx = idx + dir
  if idx > #all then idx = 1 end
  if idx < 1 then idx = #all end
  S.addon = all[idx]
  S.offset = 0
  resetListScroll()
  if layout then layout() elseif refresh then refresh() end
end

local function clearAll()
  S.store = L.NewStore()
  S.selected, S.offset, S.addon = nil, 0, "all"
  persist()
  setDetailText("", true)
  resetListScroll()
  if E.AckAlert then E.AckAlert() end
  if layout then layout() elseif refresh then refresh() end
end
E.Clear = clearAll

local function copySelect()
  -- Lesson 47: addons cannot write the clipboard; select all and let the player press Cmd+C.
  if not detailEdit then return end
  if detailEdit.HighlightText then detailEdit:HighlightText(0, -1) end
end

local function buildPanel()
  if panel then return panel end
  local win = api and api.win
  if not win then return nil end
  panel = CreateFrame("Frame", PANEL_NAME, win)
  panel:Hide()
  -- Reopening Notes while the Errors tab is still selected must clear the red dot
  -- and allow a later error to print one new chat line (Claude re-review, PR #12).
  panel:SetScript("OnShow", function(self)
    if shown and self.IsVisible and self:IsVisible() and E.AckAlert then E.AckAlert() end
  end)
  local bg = panel:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(panel)
  fill(bg, 0.06, 0.06, 0.08, 0.92)

  local defs = {
    scopeSession = function() S.scope = "session"; S.offset = 0; resetListScroll(); refresh() end,
    scopeAll = function() S.scope = "all"; S.offset = 0; resetListScroll(); refresh() end,
    addonFilter = function(_, btn) cycleAddon(btn == "RightButton" and -1 or 1) end,
    capture = function() setCapture(not E.CaptureOn()); say("Error catcher " .. (E.CaptureOn() and "on" or "off") .. ".") end,
    clear = function() clearAll(); say("Error log cleared.") end,
    copy = function() copySelect() end,
  }
  for name, fn in pairs(defs) do
    local b = mkButton(panel, "ForeverPriceNotesErrors_" .. name)
    if name == "addonFilter" then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnClick", fn)
    hdr[name] = b
  end
  hdr.summary = panel:CreateFontString(nil, "OVERLAY")
  font(hdr.summary, "GameFontHighlightSmall")
  hdr.summary:SetJustifyH("LEFT")
  if hdr.summary.SetWordWrap then hdr.summary:SetWordWrap(false) end

  list = makeScroll("ForeverPriceNotesErrorsList", panel)
  listChild = CreateFrame("Frame", "ForeverPriceNotesErrorsListChild", list)
  list:SetScrollChild(listChild)
  list:SetScript("OnMouseWheel", function(self, delta)
    local d = plainNum(delta) or 0
    local cur = plainNum(self:GetVerticalScroll()) or 0
    local nxt = cur - d * L.ROW_H
    if nxt < 0 then nxt = 0 end
    local maxV = 0
    if self.GetVerticalScrollRange then
      maxV = plainNum(self:GetVerticalScrollRange()) or 0
    end
    if nxt > maxV then nxt = maxV end
    self:SetVerticalScroll(nxt)
  end)
  placeBar(list)

  detail = CreateFrame("Frame", "ForeverPriceNotesErrorsDetail", panel)
  local dbg = detail:CreateTexture(nil, "BACKGROUND")
  dbg:SetAllPoints(detail)
  fill(dbg, 0.04, 0.04, 0.05, 0.9)
  S.detailHead = {}
  for i = 1, 3 do
    local f = detail:CreateFontString(nil, "OVERLAY")
    font(f, i == 1 and "GameFontNormal" or "GameFontHighlightSmall")
    f:SetJustifyH("LEFT")
    if f.SetWordWrap then f:SetWordWrap(false) end
    S.detailHead[i] = f
  end

  local ds = makeScroll("ForeverPriceNotesErrorsDetailScroll", panel)
  S.detailScroll = ds
  detailEdit = CreateFrame("EditBox", "ForeverPriceNotesErrorsDetailEdit", ds)
  detailEdit:SetMultiLine(true)
  detailEdit:SetAutoFocus(false) -- lesson 19
  if detailEdit.SetFontObject and (_G.ChatFontNormal or _G.GameFontHighlightSmall) then
    detailEdit:SetFontObject(_G.ChatFontNormal or _G.GameFontHighlightSmall)
  end
  if detailEdit.SetTextInsets then detailEdit:SetTextInsets(4, 4, 4, 4) end
  if detailEdit.SetMaxLetters then detailEdit:SetMaxLetters(0) end
  ds:SetScrollChild(detailEdit)
  placeBar(ds)
  detailEdit:SetScript("OnMouseDown", function(self, btn)
    if btn ~= "LeftButton" then return end
    if self.SetFocus and not (self.HasFocus and self:HasFocus()) then self:SetFocus() end
  end)
  detailEdit:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  detailEdit:SetScript("OnHide", function(self)
    if self.ClearFocus then self:ClearFocus() end
  end)
  -- read-only: typed changes are put back. Programmatic SetText (userInput ~= true)
  -- must not fight S.detailText (Claude review, PR #12).
  detailEdit:SetScript("OnTextChanged", function(self, userInput)
    if userInput ~= true then return end
    local want = S.detailText or ""
    local cur = plainStr(self:GetText())
    if cur ~= nil and cur ~= want then
      self:SetText(want)
    end
  end)
  detailEdit:SetScript("OnEditFocusLost", function(self)
    if self.HighlightText then self:HighlightText(0, 0) end
  end)

  footer = panel:CreateFontString(nil, "OVERLAY")
  font(footer, "GameFontDisableSmall")
  footer:SetJustifyH("LEFT")
  if footer.SetWordWrap then footer:SetWordWrap(false) end
  return panel
end

local function rowButton(i)
  local r = S.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, listChild)
  local bg = r:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(r)
  r.fpnBg = bg
  local hl = r:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(r)
  fill(hl, 1, 1, 1, 0.06)
  local stripe = r:CreateTexture(nil, "ARTWORK")
  stripe:SetPoint("TOPLEFT", r, "TOPLEFT", 0, 0)
  stripe:SetPoint("BOTTOMLEFT", r, "BOTTOMLEFT", 0, 0)
  stripe:SetWidth(3)
  r.fpnStripe = stripe
  local function mk(sz)
    local f = r:CreateFontString(nil, "OVERLAY")
    font(f, sz)
    f:SetJustifyH("LEFT")
    if f.SetWordWrap then f:SetWordWrap(false) end
    return f
  end
  r.fpnAddon, r.fpnCount, r.fpnTime, r.fpnMsg = mk("GameFontNormalSmall"), mk("GameFontNormalSmall"), mk("GameFontDisableSmall"), mk("GameFontHighlightSmall")
  r:SetScript("OnClick", function(self) if self.fpnId then selectEntry(self.fpnId) end end)
  r:SetScript("OnEnter", function(self)
    local e = self.fpnId and findEntry(self.fpnId)
    if e and GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(e.addon .. "  x" .. e.count, 1, 0.82, 0.3)
      GameTooltip:AddLine(e.message, 1, 1, 1, true)
      GameTooltip:AddLine(L.KindLabel(e.kind) .. " - last " .. L.DateText(e.lastTime, date), 0.7, 0.7, 0.7)
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  S.rows[i] = r
  return r
end

local function summaryText()
  local listNow = currentList()
  local occ = 0
  for _, e in ipairs(listNow) do occ = occ + (e.count or 1) end
  local scopeWord = S.scope == "all" and "all sessions" or "this session"
  local long = #listNow .. (#listNow == 1 and " error" or " errors") .. ", " .. occ .. (occ == 1 and " time" or " times") .. " (" .. scopeWord .. ")"
  local short = #listNow .. " / " .. occ .. "x"
  return long, short
end

refresh = function()
  updateTab()
  if not panel or not shown then return end
  local P = S.plan
  if not P then return end
  local on = E.CaptureOn()
  for _, r in ipairs(P.header) do
    if r.name == "summary" then
      local long, short = summaryText()
      place(hdr.summary, r)
      hdr.summary:SetText(long)
      local ok, sw = pcall(hdr.summary.GetStringWidth, hdr.summary)
      sw = ok and plainNum(sw) or 0
      if sw and sw > r.w then hdr.summary:SetText(short) end
      hdr.summary:Show()
    else
      local b = hdr[r.name]
      if b then
        place(b, r)
        local label = r.label
        if r.name == "capture" then label = on and "Capture: On" or "Capture: Off" end
        b.fpnLabel:SetText(label)
        if b.fpnLabel.SetWidth then b.fpnLabel:SetWidth(math.max(1, (r.w or 0) - 8)) end
        if b.fpnLabel.SetWordWrap then b.fpnLabel:SetWordWrap(false) end
        b.fpnTip = r.tip
        if not b.fpnTipSet then
          b.fpnTipSet = true
          b:HookScript("OnEnter", function(self) tip(self, self.fpnTip) end)
          b:HookScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        end
        local isOn = (r.name == "scopeSession" and S.scope == "session") or (r.name == "scopeAll" and S.scope == "all")
          or (r.name == "addonFilter" and S.addon ~= "all")
        paintBtn(b, r.name == "capture" and on or isOn, r.name)
        b:Show()
      end
    end
  end

  -- list
  local items = currentList()
  local cw = P.listContent.w
  listChild:SetSize(math.max(1, cw), math.max(P.list.h, #items * L.ROW_H))
  listChild:SetWidth(math.max(1, cw))
  if S.selected then
    local inList = false
    for _, e in ipairs(items) do if e.id == S.selected then inList = true end end
    if not inList then S.selected = nil end
  end
  if not S.selected and items[1] then
    S.selected = items[1].id
    setDetailText(L.DetailBody(items[1], date), true)
  elseif S.selected then
    local sel = findEntry(S.selected)
    local text = sel and L.DetailBody(sel, date) or ""
    if (S.detailText or "") ~= text then setDetailText(text, false) end
  elseif (S.detailText or "") ~= "" then
    setDetailText("", true)
  end
  for i, e in ipairs(items) do
    local r = rowButton(i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", listChild, "TOPLEFT", 0, -(i - 1) * L.ROW_H)
    r:SetSize(math.max(1, cw - 2), L.ROW_H - 2)
    local sel = e.id == S.selected
    fill(r.fpnBg, sel and 0.20 or 0.10, sel and 0.17 or 0.10, sel and 0.08 or 0.12, 1)
    local c = KIND_COLOR[e.kind] or KIND_COLOR.lua
    fill(r.fpnStripe, c[1], c[2], c[3], 1)
    r.fpnAddon:ClearAllPoints(); r.fpnAddon:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -3)
    r.fpnAddon:SetSize(math.max(10, cw - 8 - 90), 14)
    r.fpnAddon:SetText(e.addon)
    r.fpnAddon:SetTextColor(c[1], c[2], c[3])
    r.fpnCount:ClearAllPoints(); r.fpnCount:SetPoint("TOPRIGHT", r, "TOPRIGHT", -46, -3)
    r.fpnCount:SetSize(40, 14); r.fpnCount:SetJustifyH("RIGHT")
    r.fpnCount:SetText("x" .. tostring(e.count))
    r.fpnTime:ClearAllPoints(); r.fpnTime:SetPoint("TOPRIGHT", r, "TOPRIGHT", -4, -3)
    r.fpnTime:SetSize(40, 14); r.fpnTime:SetJustifyH("RIGHT")
    r.fpnTime:SetText(L.TimeText(e.lastTime, date))
    r.fpnMsg:ClearAllPoints(); r.fpnMsg:SetPoint("TOPLEFT", r, "TOPLEFT", 8, -18)
    r.fpnMsg:SetSize(math.max(10, cw - 12), 13)
    r.fpnMsg:SetText(L.ShortMessage(e.message))
    r.fpnId = e.id
    r:Show()
  end
  for i = #items + 1, #S.rows do S.rows[i]:Hide() end
  showBar(list, #items * L.ROW_H, P.list.h)

  -- detail head
  local e = S.selected and findEntry(S.selected)
  local H = S.detailHead
  if e then
    local c = KIND_COLOR[e.kind] or KIND_COLOR.lua
    H[1]:SetText(e.addon); H[1]:SetTextColor(c[1], c[2], c[3])
    H[2]:SetText(L.KindLabel(e.kind) .. "   x" .. e.count .. (e.session and "   this session" or "   earlier session"))
    H[3]:SetText("First " .. L.DateText(e.firstTime, date) .. "    Last " .. L.DateText(e.lastTime, date))
  else
    H[1]:SetText(#items == 0 and "No errors caught" or "")
    H[2]:SetText(""); H[3]:SetText("")
  end

  -- footer
  local ftxt
  if S.steppedAside then
    ftxt = "!BugGrabber is loaded, so Notes steps aside and does not catch errors itself."
  elseif not on then
    ftxt = "Capture is off. Click Capture: Off to turn it back on (/pnotes errors on)."
  else
    ftxt = "Click an error to see it. Copy selects all text in the box; press Cmd+C to copy. Kept after /reload: up to "
      .. L.MAX_ENTRIES .. " errors."
  end
  if (S.dropped or 0) > 0 then ftxt = ftxt .. "  Skipped during flood pauses: " .. S.dropped end
  footer:SetText(ftxt)
end
E.Refresh = function() refresh() end

applyDetailHeight = function()
  if not detailEdit or not S.plan or not S.plan.detailContent or not S.plan.detailScroll then return end
  local P = S.plan
  local ew = math.max(20, P.detailContent.w)
  if plainNum(detailEdit:GetWidth()) ~= ew then detailEdit:SetWidth(ew) end
  local lines = 1
  for _ in (S.detailText or ""):gmatch(string.char(10)) do lines = lines + 1 end
  if detailEdit.GetNumLines then
    local okN, n = pcall(detailEdit.GetNumLines, detailEdit)
    n = okN and plainNum(n) or nil
    if n and n > lines then lines = n end
  end
  local eh = math.max(P.detailContent.h, lines * 14 + 12)
  if plainNum(detailEdit:GetHeight()) ~= eh then detailEdit:SetHeight(eh) end
  showBar(S.detailScroll, eh, P.detailScroll.h)
end

layout = function()
  if not panel or not shown then return end
  local pw = plainNum(panel:GetWidth()) or 0
  local ph = plainNum(panel:GetHeight()) or 0
  if pw <= 0 or ph <= 0 then return end
  local long, short = summaryText()
  local P = L.Plan(pw, ph, { scope = S.scope, addon = S.addon, capture = E.CaptureOn(), summary = long, summaryShort = short })
  S.plan = P
  place(list, P.list)
  place(detail, P.detail)
  local dh = P.detailHead
  for i = 1, 3 do
    local f = S.detailHead[i]
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", panel, "TOPLEFT", dh.x, -(dh.y + (i - 1) * 14))
    f:SetSize(dh.w, 14)
  end
  place(S.detailScroll, P.detailScroll)
  applyDetailHeight()
  place(footer, P.footer)
  placeBar(list)
  placeBar(S.detailScroll)
  refresh()
end
E.Layout = layout

-- ------------------------------------------------------------------ host hooks

function ns.Errors_CreateTab(win, helpers)
  helpers = helpers or {}
  local tab = CreateFrame("Button", "ForeverPriceNotesErrorsTab", win)
  tab:SetHeight(20)
  local bg = tab:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(tab)
  local hl = tab:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(tab)
  fill(hl, 1, 1, 1, 0.12)
  local fs = tab:CreateFontString(nil, "OVERLAY")
  font(fs, "GameFontNormalSmall")
  fs:SetPoint("CENTER")
  fs:SetText("Errors")
  tab:SetWidth(52)
  tab.fpnWidth = 52
  tab.fpnLabel = fs
  tab:SetScript("OnClick", function()
    if helpers.hideTabMenu then helpers.hideTabMenu() end
    local more = helpers.getMore and helpers.getMore()
    if more and more.Hide then more:Hide() end
    if ns.Errors_IsShown() then ns.Views_ShowOnly(nil) else ns.Errors_SetShown(true) end
  end)
  tab:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    local n = L.SessionCount(S.store)
    GameTooltip:SetText("Errors - Lua errors, blocked actions and warnings caught by Notes"
      .. (n > 0 and (" (" .. n .. " this session)") or ""))
    GameTooltip:Show()
  end)
  tab:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  tabBtn, tabBg, tabFs = tab, bg, fs
  local host = helpers.state
  if host then host.errorsTab = tab end
  updateTab()
  return tab
end

function ns.Errors_Build(win, pnApi)
  api = api or {}
  for k, v in pairs(pnApi or {}) do api[k] = v end
  api.win = win
  buildPanel()
  return panel
end

function ns.Errors_IsShown() return shown == true end

function ns.Errors_SetShown(want)
  want = want == true
  if want == shown then
    if want and api and api.layout then api.layout() end
    -- Notes may reopen with the Errors tab already selected; ack once the panel is visible.
    if want and panel and panel.IsVisible and panel:IsVisible() and E.AckAlert then E.AckAlert() end
    return
  end
  shown = want
  if want then
    if ns.Views_HideOthers then ns.Views_HideOthers("Errors") end
    buildPanel()
    if panel then panel:Show() end
    if E.AckAlert then E.AckAlert() end
  else
    if detailEdit and detailEdit.ClearFocus then detailEdit:ClearFocus() end
    if panel then panel:Hide() end
  end
  if api and api.onShownChanged then api.onShownChanged(shown) end
  if api and api.layout then api.layout() end
  updateTab()
end

function ns.Errors_Layout(top)
  if not panel or not api or not api.win then return end
  if not shown then panel:Hide(); return end
  if type(top) == "number" then S.lastTop = top end
  top = S.lastTop or top or 78
  local right = 10
  if ns.Map_IsVisible and ns.Map_IsVisible() and ns.Map_ReservedWidth then
    right = (ns.Map_ReservedWidth() or 0) + 16
  end
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", api.win, "TOPLEFT", 10, -(top + 4))
  panel:SetPoint("BOTTOMRIGHT", api.win, "BOTTOMRIGHT", -right, 42)
  panel:Show()
  if shown and panel.IsVisible and panel:IsVisible() and E.AckAlert then E.AckAlert() end
  layout()
end

function ns.Errors_Open()
  if api and api.showWindow and not (api.win and api.win.IsShown and api.win:IsShown()) then api.showWindow() end
  ns.Errors_SetShown(true)
end

-- /pnotes errors [clear|on|off]
function ns.Errors_Slash(rest)
  rest = (plainStr(rest) or ""):lower():match("^%s*(.-)%s*$")
  if rest == "clear" then
    clearAll()
    say("Error log cleared.")
  elseif rest == "on" or rest == "off" then
    setCapture(rest == "on")
    say("Error catcher " .. rest .. ".")
  elseif rest == "" then
    ns.Errors_Open()
    local n = #S.store.entries
    say("Error catcher " .. (E.CaptureOn() and "on" or "off") .. ", " .. n .. (n == 1 and " saved error. " or " saved errors. ")
      .. "/pnotes errors clear | on | off")
  else
    say("Use /pnotes errors, /pnotes errors clear, /pnotes errors on or /pnotes errors off.")
  end
end

return E
