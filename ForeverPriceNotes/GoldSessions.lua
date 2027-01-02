-- ForeverPriceNotes GoldSessions.lua (0.3.6): the gold tracker's dialogs and
-- the "Gold sessions" tab (Tim, Nov 23 2026 10:39 EST; mockup approved 10:45).
--   * Reset confirm: the client's StaticPopup with selectCallbackByIndex and
--     OnButton1..3 only (Forever Blizzard_StaticPopup/StaticPopup.lua 695-720).
--     No OnAccept/OnCancel: in Forever, Escape calls OnEscape or else OnCancel
--     (StaticPopup.lua 793-798) and a failed show calls OnCancel, so no data
--     action is ever tied to OnCancel. Our own small dialog is the fallback.
--   * Save prompt: our own frame (name box, quick picks, recent names). The
--     box never takes the keyboard on its own (SetAutoFocus(false), no
--     SetFocus; lesson 19); typing starts after a click in it.
--   * Gold sessions tab: our own panel over the note area. It never reads or
--     writes the note box, the tabs, or db.lastTab.
-- Only the addon's own frames; no Blizzard frame is touched (lesson 1).
local _, ns = ...

local U = { rows = {}, filter = nil, sort = "newest", offset = 0, view = "list" }
local ctx = {}

local function isSecret(v)
  local f = _G.issecretvalue
  if type(f) ~= "function" then return false end
  local ok, r = pcall(f, v)
  if not ok then return true end
  return r == true
end

local function fill(tex, r, g, b, a)
  if not tex then return end
  if tex.SetColorTexture and pcall(tex.SetColorTexture, tex, r, g, b, a) then return end
  if tex.SetTexture then pcall(tex.SetTexture, tex, r, g, b, a) end
end

local function font(fs, name)
  if not fs or not fs.SetFontObject then return end
  local obj = name and _G[name]
  if obj then pcall(fs.SetFontObject, fs, obj) end
end

local function say(msg)
  if ctx.say then ctx.say(msg) else print("Notes: " .. msg) end
end

local function setText(fs, t)
  if fs and fs.fpnLast ~= t then fs.fpnLast = t; fs:SetText(t) end
end

local function text(parent, fontName, justify)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  font(fs, fontName or "GameFontHighlightSmall")
  fs:SetJustifyH(justify or "LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

local function button(parent, width, height, label, onClick, r, g, b, tooltip)
  local btn = CreateFrame("Button", nil, parent)
  btn:SetWidth(width)
  btn:SetHeight(height or 16)
  local bg = btn:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(btn)
  fill(bg, r or 0.18, g or 0.22, b or 0.3, 1)
  btn.fpnBg = bg
  local hl = btn:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(btn)
  fill(hl, 1, 1, 1, 0.12)
  local fs = btn:CreateFontString(nil, "OVERLAY")
  font(fs, "GameFontNormalSmall")
  fs:SetPoint("CENTER")
  fs:SetText(label)
  btn.fpnLabel = fs
  btn:SetScript("OnClick", onClick)
  if tooltip then
    btn:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      if GameTooltip.SetText then GameTooltip:SetText(tooltip) end
      GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  end
  return btn
end

local function addSpecial(name)
  if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = name end
end

local function fmtDate(fmt, ts)
  ts = tonumber(ts)
  local f = _G.date
  if not ts or type(f) ~= "function" then return "?" end
  local ok, v = pcall(f, fmt, ts)
  if not ok or isSecret(v) or type(v) ~= "string" then return "?" end
  return v
end

local function sessions() return ns.Gold_Sessions and ns.Gold_Sessions() or nil end

-- ---------------------------------------------------------------- confirm dialog
local fallback
local function buildFallback()
  if fallback then return fallback end
  local f = CreateFrame("Frame", "ForeverPriceNotesGoldConfirm", UIParent)
  f:SetWidth(380)
  f:SetHeight(130)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  if f.SetToplevel then f:SetToplevel(true) end
  f:EnableMouse(true)
  f:Hide()
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fill(bg, 0.05, 0.05, 0.07, 0.96)
  local t = f:CreateFontString(nil, "OVERLAY")
  font(t, "GameFontNormal")
  t:SetPoint("TOP", f, "TOP", 0, -14)
  t:SetWidth(350)
  f.fpnText = t
  f.fpnButtons = {}
  for i = 1, 3 do
    local b = button(f, 110, 22, "", function()
      local fn = f.fpnFns and f.fpnFns[i]
      f.fpnFns = nil
      f:Hide()
      if fn then fn() end
    end)
    f.fpnButtons[i] = b
  end
  -- Escape or close: no action at all (fpnFns cleared on hide).
  f:SetScript("OnHide", function(self) self.fpnFns = nil end)
  addSpecial("ForeverPriceNotesGoldConfirm")
  fallback = f
  return f
end

-- spec = { key=, text=, buttons = { {label, fn}, ... } (1-3) }
function ns.GoldUI_Confirm(spec)
  U.lastConfirm = spec
  local spd, show = rawget(_G, "StaticPopupDialogs"), rawget(_G, "StaticPopup_Show")
  if type(spd) == "table" and type(show) == "function" then
    local d = { text = spec.text, timeout = 0, whileDead = 1, hideOnEscape = 1, selectCallbackByIndex = true }
    for i = 1, #spec.buttons do
      local fn = spec.buttons[i][2]
      d["button" .. i] = spec.buttons[i][1]
      d["OnButton" .. i] = function() if fn then fn() end end
    end
    spd[spec.key] = d
    local ok, dlg = pcall(show, spec.key)
    if ok and dlg then U.confirmVia = "popup"; return "popup" end
  end
  local f = buildFallback()
  f.fpnText:SetText(spec.text)
  local n = #spec.buttons
  local fns = {}
  for i = 1, 3 do
    local b = f.fpnButtons[i]
    if i <= n then
      b.fpnLabel:SetText(spec.buttons[i][1])
      fns[i] = spec.buttons[i][2]
      b:ClearAllPoints()
      b:SetPoint("BOTTOMLEFT", f, "BOTTOM", (i - 1) * 120 - (n * 120 - 10) / 2, 14)
      b:Show()
    else
      b:Hide()
    end
  end
  f.fpnFns = fns
  f:Show()
  U.confirmVia = "frame"
  return "frame"
end

-- ---------------------------------------------------------------- save / rename prompt
local P = { pending = false }

local ACT_LIST_H, INST_VISIBLE, INST_ROW_H = 7 * 16 + 4, 12, 16

local function promptName()
  local box = P.box
  if not box or not box.GetText then return "" end
  local ok, t = pcall(box.GetText, box)
  if not ok or isSecret(t) or type(t) ~= "string" then return "" end
  return t
end

local function mouseOver(f)
  return f and f.IsMouseOver and f:IsMouseOver() and true or false
end

local function hideLists()
  if P.actList then P.actList:Hide() end
  if P.instList then P.instList:Hide() end
  if P.dismiss and P.dismiss.UnregisterEvent then
    pcall(P.dismiss.UnregisterEvent, P.dismiss, "GLOBAL_MOUSE_DOWN")
  end
  P.listOpen = nil
end

local function listsShown()
  return (P.actList and P.actList:IsShown()) or (P.instList and P.instList:IsShown())
end

local function watchOutside()
  if not P.dismiss or not P.dismiss.RegisterEvent then return end
  pcall(P.dismiss.RegisterEvent, P.dismiss, "GLOBAL_MOUSE_DOWN")
end

local function currentMeta()
  return {
    activity = P.activity,
    instanceKey = P.instanceKey,
    instanceLabel = P.instanceLabel,
    note = promptName(),
  }
end

local function composedName()
  if ns.goldFormatSessionName then
    return ns.goldFormatSessionName(P.activity, P.instanceLabel, promptName())
  end
  return ns.goldCleanName(promptName(), ns.MAX_SESSION_NAME)
end

local function setActivityLabel()
  if P.actBtn and P.actBtn.fpnLabel then
    P.actBtn.fpnLabel:SetText(P.activity or "Select an activity")
  end
end

local function setInstanceLabel()
  if not P.instBtn or not P.instBtn.fpnLabel then return end
  if P.instanceLabel and P.instanceLabel ~= "" then
    P.instBtn.fpnLabel:SetText(P.instanceLabel)
  elseif P.activity == "Raid" and ns.goldRaidsOpen and not ns.goldRaidsOpen() then
    P.instBtn.fpnLabel:SetText("Raids open December 9, 2026")
  elseif P.activity == "Dungeon" or P.activity == "Raid" then
    P.instBtn.fpnLabel:SetText("Select an instance")
  else
    P.instBtn.fpnLabel:SetText("No instance list")
  end
end

local function instanceEnabled()
  return P.activity == "Dungeon" or P.activity == "Raid"
end

local function paintInstRows()
  local list = P.instItems or {}
  local off = P.instOffset or 0
  if off < 0 then off = 0 end
  local maxOff = #list - INST_VISIBLE
  if maxOff < 0 then maxOff = 0 end
  if off > maxOff then off = maxOff end
  P.instOffset = off
  for i = 1, INST_VISIBLE do
    local r = P.instRows[i]
    local it = list[off + i]
    if it and r then
      r.fpnItem = it
      r.fpnLabel:SetText(it.label)
      if r.fpnRight then
        if it.lo and it.hi then r.fpnRight:SetText(it.lo .. "-" .. it.hi) else r.fpnRight:SetText(it.size or "") end
      end
      r:Show()
    elseif r then
      r.fpnItem = nil
      r:Hide()
    end
  end
  if P.instEmpty then
    if #list == 0 then
      local msg = "No instances"
      if P.activity == "Raid" then msg = "Raids open December 9, 2026." end
      P.instEmpty:SetText(msg)
      P.instEmpty:Show()
    else
      P.instEmpty:Hide()
    end
  end
end

local function loadInstances()
  P.instItems = {}
  P.instOffset = 0
  P.instanceKey, P.instanceLabel = nil, nil
  if ns.goldInstanceList and instanceEnabled() then
    local kind = P.activity == "Raid" and "raid" or "dungeon"
    P.instItems = ns.goldInstanceList(kind)
  end
  setInstanceLabel()
  paintInstRows()
end

local function selectActivity(name)
  if name and ns.goldIsActivity and not ns.goldIsActivity(name) then return end
  P.activity = name
  setActivityLabel()
  loadInstances()
  hideLists()
end

local function selectInstance(it)
  if type(it) ~= "table" then return end
  P.instanceKey = it.key
  P.instanceLabel = it.label or it.name
  setInstanceLabel()
  hideLists()
end

local function applyParsed(parsed)
  parsed = parsed or {}
  P.activity = parsed.activity
  P.instanceKey = parsed.instanceKey
  P.instanceLabel = parsed.instanceLabel
  setActivityLabel()
  if ns.goldInstanceList and instanceEnabled() then
    local kind = P.activity == "Raid" and "raid" or "dungeon"
    P.instItems = ns.goldInstanceList(kind)
    P.instOffset = 0
    paintInstRows()
  else
    P.instItems = {}
    paintInstRows()
  end
  setInstanceLabel()
  local note = parsed.note or ""
  -- Unparsed names live in the note so a rename can keep the exact text.
  if not parsed.activity and type(parsed.raw) == "string" then note = parsed.raw end
  if promptName() ~= note then P.box:SetText(note) end
end

local function toggleList(which)
  if P.ignoreToggle == which then P.ignoreToggle = nil; return end
  local already = P.listOpen == which
  hideLists()
  if already then return end
  if which == "activity" then
    P.actList:Show()
    P.listOpen = "activity"
    watchOutside()
  elseif which == "instance" and instanceEnabled() then
    P.instList:Show()
    P.listOpen = "instance"
    paintInstRows()
    watchOutside()
  end
end

local function settle(choice)
  if not P.pending then return end
  P.pending = false
  local h = P.handlers or {}
  local name = composedName()
  local meta = currentMeta()
  P.handlers = nil
  hideLists()
  if P.frame then P.frame:Hide() end
  if P.box and P.box.ClearFocus then P.box:ClearFocus() end
  local fn = h[choice]
  if fn then fn(name, meta) end
end
ns._GoldSettle = settle

local function buildPrompt()
  if P.frame then return P.frame end
  local f = CreateFrame("Frame", "ForeverPriceNotesGoldSave", UIParent)
  f:SetWidth(400)
  f:SetHeight(260)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 100)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  if f.SetToplevel then f:SetToplevel(true) end
  f:EnableMouse(true)
  f:Hide()
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fill(bg, 0.05, 0.05, 0.07, 0.96)
  local title = text(f, "GameFontNormal", "CENTER")
  title:SetPoint("TOP", f, "TOP", 0, -10)
  title:SetWidth(380)
  P.title = title
  local info1 = text(f, "GameFontDisableSmall", "CENTER")
  info1:SetPoint("TOP", f, "TOP", 0, -27)
  info1:SetWidth(380)
  P.info1 = info1
  local info2 = text(f, "GameFontHighlightSmall", "CENTER")
  info2:SetPoint("TOP", f, "TOP", 0, -40)
  info2:SetWidth(380)
  P.info2 = info2

  local al = text(f, "GameFontNormalSmall")
  al:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -58)
  al:SetText("Activity")
  local actBtn = button(f, 294, 20, "Select an activity", function() toggleList("activity") end, 0.15, 0.15, 0.18)
  actBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 90, -55)
  P.actBtn = actBtn

  local il = text(f, "GameFontNormalSmall")
  il:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -84)
  il:SetText("Instance")
  P.instLabel = il
  local instBtn = button(f, 294, 20, "Pick Dungeon or Raid first", function() toggleList("instance") end, 0.15, 0.15, 0.18)
  instBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 90, -81)
  P.instBtn = instBtn

  local nl = text(f, "GameFontNormalSmall")
  nl:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -110)
  nl:SetText("Note (optional)")
  local box = CreateFrame("EditBox", "ForeverPriceNotesGoldSaveName", f)
  box:SetAutoFocus(false)
  font(box, "GameFontHighlight")
  box:SetWidth(368)
  box:SetHeight(18)
  box:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -124)
  if box.SetMaxLetters then box:SetMaxLetters(ns.MAX_SESSION_NAME or 80) end
  if box.SetTextInsets then box:SetTextInsets(4, 4, 0, 0) end
  local bbg = box:CreateTexture(nil, "BACKGROUND")
  bbg:SetAllPoints(box)
  fill(bbg, 0.15, 0.15, 0.18, 1)
  box:SetScript("OnEnterPressed", function()
    if listsShown() then hideLists(); return end
    settle("save")
  end)
  box:SetScript("OnEscapePressed", function(self)
    if listsShown() then hideLists(); return end
    self:ClearFocus()
  end)
  P.box = box

  -- Activity list (also the compatibility pick targets for the 0.3.6 sim).
  local actList = CreateFrame("Frame", "ForeverPriceNotesGoldSaveActList", f)
  actList:SetWidth(294)
  actList:SetHeight(ACT_LIST_H)
  actList:SetPoint("TOPLEFT", actBtn, "BOTTOMLEFT", 0, -1)
  actList:SetFrameStrata("FULLSCREEN_DIALOG")
  if actList.SetFrameLevel and f.GetFrameLevel then
    pcall(actList.SetFrameLevel, actList, (f:GetFrameLevel() or 1) + 20)
  end
  actList:EnableMouse(true)
  actList:Hide()
  local abg = actList:CreateTexture(nil, "BACKGROUND")
  abg:SetAllPoints(actList)
  fill(abg, 0.08, 0.08, 0.1, 0.98)
  P.actList = actList
  P.picks = {}
  local activities = ns.GOLD_ACTIVITIES or ns.GOLD_QUICK_PICKS or {}
  for i, name in ipairs(activities) do
    local r = button(actList, 286, 16, name, function() selectActivity(name) end, 0.08, 0.08, 0.1)
    r:SetPoint("TOPLEFT", actList, "TOPLEFT", 4, -2 - (i - 1) * 16)
    r.fpnName = name
    P.picks[i] = r
  end

  -- Instance list (scrollable).
  local instList = CreateFrame("Frame", "ForeverPriceNotesGoldSaveInstList", f)
  instList:SetWidth(294)
  instList:SetHeight(INST_VISIBLE * INST_ROW_H + 4)
  instList:SetPoint("TOPLEFT", instBtn, "BOTTOMLEFT", 0, -1)
  instList:SetFrameStrata("FULLSCREEN_DIALOG")
  if instList.SetFrameLevel and f.GetFrameLevel then
    pcall(instList.SetFrameLevel, instList, (f:GetFrameLevel() or 1) + 20)
  end
  instList:EnableMouse(true)
  instList:EnableMouseWheel(true)
  instList:Hide()
  local ibg = instList:CreateTexture(nil, "BACKGROUND")
  ibg:SetAllPoints(instList)
  fill(ibg, 0.08, 0.08, 0.1, 0.98)
  instList:SetScript("OnMouseWheel", function(_, delta)
    delta = tonumber((not isSecret(delta)) and delta or 0) or 0
    P.instOffset = (P.instOffset or 0) - delta
    paintInstRows()
  end)
  P.instList = instList
  P.instRows = {}
  for i = 1, INST_VISIBLE do
    local r = CreateFrame("Button", nil, instList)
    r:SetHeight(INST_ROW_H)
    r:SetPoint("TOPLEFT", instList, "TOPLEFT", 4, -2 - (i - 1) * INST_ROW_H)
    r:SetPoint("TOPRIGHT", instList, "TOPRIGHT", -4, -2 - (i - 1) * INST_ROW_H)
    local hi = r:CreateTexture(nil, "BACKGROUND")
    hi:SetAllPoints(r)
    fill(hi, 0.25, 0.3, 0.4, 0)
    r.fpnHi = hi
    local fs = text(r, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", r, "LEFT", 4, 0)
    fs:SetWidth(200)
    r.fpnLabel = fs
    local right = text(r, "GameFontDisableSmall", "RIGHT")
    right:SetPoint("RIGHT", r, "RIGHT", -4, 0)
    right:SetWidth(50)
    r.fpnRight = right
    r:SetScript("OnEnter", function(self)
      if self.fpnHi then fill(self.fpnHi, 0.25, 0.3, 0.4, 0.75) end
    end)
    r:SetScript("OnLeave", function(self)
      if self.fpnHi then fill(self.fpnHi, 0.25, 0.3, 0.4, 0) end
    end)
    r:SetScript("OnClick", function(self)
      if self.fpnItem then selectInstance(self.fpnItem) end
    end)
    r:Hide()
    P.instRows[i] = r
  end
  local empty = text(instList, "GameFontDisableSmall", "CENTER")
  empty:SetPoint("CENTER", instList, "CENTER", 0, 0)
  empty:SetWidth(280)
  empty:Hide()
  P.instEmpty = empty

  local rl = text(f, "GameFontDisableSmall")
  rl:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -150)
  rl:SetText("Recent:")
  P.recentLabel = rl
  P.recent = {}
  for i = 1, ns.GOLD_RECENT_MAX do
    local b = button(f, 80, 16, "", function(self)
      if type(self.fpnName) ~= "string" then return end
      local parsed = ns.goldParseSessionName and ns.goldParseSessionName(self.fpnName) or { raw = self.fpnName, note = self.fpnName }
      applyParsed(parsed)
    end, 0.12, 0.12, 0.16)
    b:Hide()
    P.recent[i] = b
  end

  local hint = text(f, "GameFontDisableSmall")
  hint:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -172)
  hint:SetWidth(368)
  if hint.SetWordWrap then hint:SetWordWrap(true) end
  hint:SetText("Pick an activity and, for Dungeon or Raid, an instance. The optional note is added after an em dash. Empty name = the zone name.")
  P.hint = hint
  P.btnSave = button(f, 100, 20, "Save", function() settle("save") end, 0.16, 0.42, 0.2)
  P.btnSave:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 20, 12)
  P.btnMid = button(f, 100, 20, "Don't save", function() settle("dontSave") end)
  P.btnMid:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 135, 12)
  P.btnKeep = button(f, 100, 20, "Keep tracking", function() settle("keep") end)
  P.btnKeep:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 250, 12)

  local dismiss = CreateFrame("Frame")
  dismiss:SetScript("OnEvent", function(_, event)
    if event ~= "GLOBAL_MOUSE_DOWN" or not listsShown() then return end
    local overAct = mouseOver(P.actList) or mouseOver(P.actBtn)
    local overInst = mouseOver(P.instList) or mouseOver(P.instBtn)
    if overAct or overInst then
      -- Same click on the toggle should close, not reopen (lesson 5).
      if mouseOver(P.actBtn) then P.ignoreToggle = "activity" end
      if mouseOver(P.instBtn) then P.ignoreToggle = "instance" end
      if mouseOver(P.actList) or mouseOver(P.instList) then return end
      hideLists()
      return
    end
    hideLists()
  end)
  P.dismiss = dismiss

  -- Escape (UISpecialFrames) or any other close = Keep tracking / Cancel.
  f:SetScript("OnHide", function()
    hideLists()
    settle("keep")
  end)
  addSpecial("ForeverPriceNotesGoldSave")
  P.frame = f
  return f
end

local function fillRecent()
  local gs = sessions()
  local names = gs and gs.recent or {}
  local x = 60
  for i = 1, #P.recent do
    local b, n = P.recent[i], names[i]
    if n then
      local w = #n * 6 + 16
      if w > 140 then w = 140 end
      b:SetWidth(w)
      b.fpnName = n
      b.fpnLabel:SetText(n)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", P.frame, "TOPLEFT", x, -148)
      b:Show()
      x = x + w + 5
    else
      b:Hide()
    end
  end
  if #names > 0 then P.recentLabel:Show() else P.recentLabel:Hide() end
end

local function infoLines(info)
  local when = fmtDate("%b %d  %H:%M", info.started)
  if info.ended then when = when .. "-" .. fmtDate("%H:%M", info.ended) end
  local l1 = when .. "  |  " .. ns.goldTime(info.secs)
  if info.zone then l1 = l1 .. "  |  " .. info.zone end
  local l2 = "Coin + vendor " .. ns.goldMoney(info.gold) .. (info.rate and (" (" .. ns.goldMoney(info.rate) .. "/h)") or "")
    .. "  |  AH " .. ns.goldMoney(info.ah)
  return l1, l2
end

local function openPrompt(mode, info, handlers, initial)
  local f = buildPrompt()
  if P.pending then settle("keep") end
  P.mode, P.handlers = mode, handlers
  P.title:SetText(mode == "rename" and "Rename gold session" or "Save this gold session")
  local l1, l2 = infoLines(info)
  P.info1:SetText(l1)
  P.info2:SetText(l2)
  local parsed
  if type(initial) == "table" then
    parsed = initial
  elseif type(initial) == "string" and initial ~= "" and ns.goldParseSessionName then
    parsed = ns.goldParseSessionName(initial)
  else
    parsed = { activity = nil, note = "" }
  end
  applyParsed(parsed)
  hideLists()
  P.btnMid.fpnLabel:SetText("Don't save")
  if mode == "end" then
    P.btnKeep.fpnLabel:SetText("Keep tracking")
    P.btnMid:Show()
  elseif mode == "reset" then
    P.btnKeep.fpnLabel:SetText("Cancel")
    P.btnMid:Show()
  else
    P.btnKeep.fpnLabel:SetText("Cancel")
    P.btnMid:Hide()
  end
  fillRecent()
  P.pending = true
  f:Show()
end

function ns.GoldUI_ShowSave(mode, info, handlers)
  openPrompt(mode, info, handlers, "")
end

-- Started again or reset before the prompt was answered: settle as Don't save.
function ns.GoldUI_DropPending()
  if P.pending and (P.mode == "end" or P.mode == "reset") then
    P.pending = false
    P.handlers = nil
    hideLists()
    if P.frame then P.frame:Hide() end
  end
end

-- ---------------------------------------------------------------- sessions panel
local SORTS = { "newest", "rate", "gold" }
local SORT_LABEL = { newest = "Sort: Newest", rate = "Sort: Gold/h", gold = "Sort: Gold" }
local ROW_H = 16
local COLS = {
  { key = "name", x = 6, w = 210, justify = "LEFT" },
  { key = "date", x = 220, w = 84, justify = "LEFT" },
  { key = "time", x = 304, w = 48, justify = "RIGHT" },
  { key = "gold", x = 356, w = 80, justify = "RIGHT" },
  { key = "rate", x = 440, w = 66, justify = "RIGHT" },
  { key = "ah", x = 510, w = 70, justify = "RIGHT" },
}

local function hideMenu()
  if U.menu and U.menu:IsShown() then U.menu:Hide() end
end

local function itemLabel(id)
  local ci = _G.C_Item
  local fn = type(ci) == "table" and ci.GetItemInfo or _G.GetItemInfo
  if type(fn) == "function" then
    local ok, name, link = pcall(fn, id)
    if ok and not isSecret(link) and type(link) == "string" and link:find("|H", 1, true) then
      return (link:gsub("|H[^|]*|h", ""):gsub("|h", ""))
    end
    if ok and not isSecret(name) and type(name) == "string" then return "[" .. name .. "]" end
  end
  U.waitItems = U.waitItems or {}
  U.waitItems[id] = true
  return "item " .. tostring(id)
end

local showDetail, refreshList

local function confirmDelete(e)
  ns.GoldUI_Confirm({
    key = "FOREVERPRICENOTES_GOLD_DELETE",
    text = string.format("Delete gold session \"%s\"?\n%s, %s, %s. This cannot be undone.", e.name,
      fmtDate("%b %d", e.started), ns.goldTime(e.secs), ns.goldMoney(e.coin + e.vend)),
    buttons = {
      { "Delete", function()
        local gs = sessions()
        if gs and ns.goldSessionsDelete(gs, e.id) then
          say("Deleted gold session \"" .. e.name .. "\".")
          if U.detailId == e.id then U.view, U.detailId = "list", nil end
          ns.Sessions_Refresh()
        end
      end },
      { "Cancel", function() end },
    },
  })
end

local function renameSession(e)
  local initial
  if e.activity or e.instance or e.note then
    initial = { activity = e.activity, instanceKey = e.instance, note = e.note, raw = e.name }
    if e.instance and ns.goldInstanceByKey then
      local inst = ns.goldInstanceByKey(e.instance)
      if inst then initial.instanceLabel = ns.goldInstanceLabel(inst) end
    elseif e.name and ns.goldParseSessionName then
      local parsed = ns.goldParseSessionName(e.name)
      initial.instanceLabel = initial.instanceLabel or parsed.instanceLabel
    end
  elseif e.name and ns.goldParseSessionName then
    initial = ns.goldParseSessionName(e.name)
  else
    initial = { raw = e.name, note = e.name }
  end
  openPrompt("rename", {
    secs = e.secs, started = e.started, ended = e.ended, zone = e.zone,
    gold = e.coin + e.vend, rate = ns.goldRate(e.coin + e.vend, e.secs), ah = e.ah,
  }, {
    save = function(name, meta)
      local gs = sessions()
      local ok, err = ns.goldSessionsRename(gs, e.id, name, meta)
      if not ok then say(err or "Could not rename that session.") return end
      ns.goldRecentAdd(gs, ok.name)
      ns.Sessions_Refresh()
    end,
  }, initial)
end
ns.Sessions_Rename = function(id)
  local e = ns.goldSessionsFind(sessions(), id)
  if e then renameSession(e) end
end
ns.Sessions_Delete = function(id)
  local e = ns.goldSessionsFind(sessions(), id)
  if e then confirmDelete(e) end
end

local function buildMenu(panel)
  local m = CreateFrame("Frame", "ForeverPriceNotesGoldSessionMenu", panel)
  m:SetWidth(130)
  m:SetHeight(44)
  m:SetFrameStrata("TOOLTIP")
  m:EnableMouse(true)
  m:Hide()
  local bg = m:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(m)
  fill(bg, 0.08, 0.08, 0.1, 0.98)
  local function row(label, y, fn)
    local b = CreateFrame("Button", nil, m)
    b:SetHeight(18)
    b:SetPoint("TOPLEFT", m, "TOPLEFT", 4, y)
    b:SetPoint("TOPRIGHT", m, "TOPRIGHT", -4, y)
    local fs = text(b, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", b, "LEFT", 4, 0)
    fs:SetText(label)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    fill(hl, 1, 1, 1, 0.12)
    b:SetScript("OnClick", function()
      local id = m.fpnId
      m:Hide()
      fn(id)
    end)
    return b
  end
  m.fpnRename = row("Rename", -4, function(id) ns.Sessions_Rename(id) end)
  m.fpnDelete = row("Delete", -22, function(id) ns.Sessions_Delete(id) end)
  -- Outside click closes it (GLOBAL_MOUSE_DOWN only while shown).
  local dismiss = CreateFrame("Frame")
  dismiss:SetScript("OnEvent", function()
    if m:IsShown() and not (m.IsMouseOver and m:IsMouseOver()) then m:Hide() end
  end)
  m:SetScript("OnShow", function() pcall(dismiss.RegisterEvent, dismiss, "GLOBAL_MOUSE_DOWN") end)
  m:SetScript("OnHide", function() pcall(dismiss.UnregisterEvent, dismiss, "GLOBAL_MOUSE_DOWN") end)
  U.menu = m
  return m
end

local function showMenu(row)
  local m = U.menu
  if not m then return end
  if m:IsShown() and m.fpnId == row.fpnId then m:Hide(); return end
  m.fpnId = row.fpnId
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", row, "TOPLEFT", 120, -6)
  m:Show()
  if ns.RaiseMenu then ns.RaiseMenu(m) end
end

local function rowUI(i)
  local r = U.rows[i]
  if r then return r end
  local list = U.list
  r = CreateFrame("Button", nil, list)
  r:SetHeight(ROW_H)
  if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  local stripe = r:CreateTexture(nil, "BACKGROUND")
  stripe:SetAllPoints(r)
  r.fpnStripe = stripe
  local hl = r:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(r)
  fill(hl, 1, 1, 1, 0.12)
  r.fpnCols = {}
  for c = 1, #COLS do
    local col = COLS[c]
    local fs = text(r, "GameFontHighlightSmall", col.justify)
    fs:SetPoint("LEFT", r, "LEFT", col.x, 0)
    fs:SetWidth(col.w)
    r.fpnCols[col.key] = fs
  end
  r:SetScript("OnClick", function(self, btn)
    btn = (not isSecret(btn)) and btn or nil
    if btn == "RightButton" then showMenu(self) return end
    hideMenu()
    showDetail(self.fpnId)
  end)
  U.rows[i] = r
  return r
end

local function visibleRows()
  local h = U.list and tonumber((ctx.safe or function(v) return v end)(U.list:GetHeight())) or 200
  local n = math.floor(((h or 200) - 62 - 20) / ROW_H)
  if n < 3 then n = 3 end
  if n > 40 then n = 40 end
  return n
end

refreshList = function()
  local gs = sessions()
  if not U.list or not gs then return end
  local view = ns.goldSessionsView(gs, U.filter, U.sort)
  U.viewRows = view
  local t = ns.goldSessionsTotals(view)
  setText(U.totals, string.format("%d session%s  |  %s  |  %s coin + vendor%s  |  AH %s", t.n, t.n == 1 and "" or "s",
    ns.goldTime(t.secs), ns.goldMoney(t.gold), t.rate and (" (avg " .. ns.goldMoney(t.rate) .. "/h)") or "", ns.goldMoney(t.ah)))
  for i = 1, #U.filters do
    local b = U.filters[i]
    local on = (b.fpnWord or false) == (U.filter or false)
    fill(b.fpnBg, on and 0.25 or 0.12, on and 0.3 or 0.12, on and 0.4 or 0.16, 1)
  end
  setText(U.sortBtn.fpnLabel, SORT_LABEL[U.sort] or "Sort")
  local n = visibleRows()
  local maxOff = math.max(0, #view - n)
  if U.offset > maxOff then U.offset = maxOff end
  if U.offset < 0 then U.offset = 0 end
  local shown = 0
  for i = 1, n do
    local e = view[U.offset + i]
    local r = rowUI(i)
    if e then
      r.fpnId = e.id
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", U.list, "TOPLEFT", 2, -62 - (i - 1) * ROW_H)
      r:SetPoint("TOPRIGHT", U.list, "TOPRIGHT", -2, -62 - (i - 1) * ROW_H)
      local migrated = e.name == ns.GOLD_MIGRATED_NAME
      local rate = ns.goldRate(e.coin + e.vend, e.secs)
      setText(r.fpnCols.name, e.name)
      setText(r.fpnCols.date, fmtDate("%b %d %H:%M", e.started))
      setText(r.fpnCols.time, ns.goldTime(e.secs))
      setText(r.fpnCols.gold, ns.goldMoney(e.coin + e.vend))
      setText(r.fpnCols.rate, rate and ns.goldMoney(rate) or "--")
      setText(r.fpnCols.ah, ns.goldMoney(e.ah))
      for key, fs in pairs(r.fpnCols) do
        if migrated then fs:SetTextColor(0.6, 0.6, 0.6)
        elseif key == "rate" then fs:SetTextColor(1, 0.82, 0)
        else fs:SetTextColor(1, 1, 1) end
      end
      fill(r.fpnStripe, 1, 1, 1, (i % 2 == 0) and 0.03 or 0)
      r:Show()
      shown = shown + 1
    else
      r:Hide()
    end
  end
  for i = n + 1, #U.rows do U.rows[i]:Hide() end
  if #view == 0 then
    setText(U.empty, (#gs.list == 0) and "No saved sessions yet. Turn Gold on, then use End & save." or "No sessions match this filter.")
    U.empty:Show()
  else
    U.empty:Hide()
  end
  U.shownRows = shown
end

local DETAIL_LABELS = { "When:", "Where:", "Time:", "Coin looted:", "Items looted:", "AH value:", "Coin + vendor:", "Coin + AH:", "Sold to vendors:" }

local function refreshDetail()
  local e = ns.goldSessionsFind(sessions(), U.detailId)
  if not e then U.view = "list"; return false end
  local d = U.detail
  setText(d.title, e.name)
  local when = fmtDate("%a %b %d %Y, %H:%M", e.started)
  if e.ended then when = when .. "-" .. fmtDate("%H:%M", e.ended) end
  local rate = ns.goldRate(e.coin + e.vend, e.secs)
  local ahRate = ns.goldRate(e.coin + e.ah, e.secs)
  local vals = {
    when,
    e.zone and (e.zone .. " (zone where the session started)") or "not recorded",
    ns.goldTime(e.secs),
    ns.goldMoney(e.coin),
    e.items .. " (vendor value " .. ns.goldMoney(e.vend) .. ")",
    ns.goldMoney(e.ah) .. " for " .. e.ahItems .. (e.ahItems == 1 and " item with a listing; " or " items with a listing; ") .. e.unpriced .. " unpriced",
    ns.goldMoney(e.coin + e.vend) .. (rate and ("  (" .. ns.goldMoney(rate) .. "/h)") or ""),
    ns.goldMoney(e.coin + e.ah) .. (ahRate and ("  (" .. ns.goldMoney(ahRate) .. "/h)") or ""),
    ns.goldMoney(e.sold) .. "  (not in the totals)",
  }
  for i = 1, #vals do setText(d.vals[i], vals[i]) end
  for i = 1, ns.GOLD_TOP_N do
    local t, row = e.top[i], d.top[i]
    if t then
      setText(row.name, itemLabel(t.id))
      setText(row.count, "x" .. t.n)
      setText(row.value, t.ah > 0 and ("AH " .. ns.goldMoney(t.ah)) or ("vendor " .. ns.goldMoney(t.vend)))
      row.name:Show(); row.count:Show(); row.value:Show()
    else
      row.name:Hide(); row.count:Hide(); row.value:Hide()
    end
  end
  if #e.top == 0 then setText(d.noTop, "No item list for this session (sessions saved from 0.3.6 on have one).") d.noTop:Show() else d.noTop:Hide() end
  return true
end

local function applyView()
  if not U.panel then return end
  hideMenu()
  if U.view == "detail" and refreshDetail() then
    U.list:Hide(); U.detail:Show()
  else
    U.view = "list"
    U.detail:Hide(); U.list:Show()
    refreshList()
  end
end

showDetail = function(id)
  U.view, U.detailId = "detail", id
  applyView()
end
ns.Sessions_ShowDetail = showDetail

local function buildList(panel)
  local l = CreateFrame("Frame", nil, panel)
  l:SetAllPoints(panel)
  U.list = l
  local tot = text(l, "GameFontNormalSmall")
  tot:SetPoint("TOPLEFT", l, "TOPLEFT", 6, -6)
  tot:SetPoint("TOPRIGHT", l, "TOPRIGHT", -6, -6)
  U.totals = tot
  local show = text(l, "GameFontDisableSmall")
  show:SetPoint("TOPLEFT", l, "TOPLEFT", 6, -24)
  show:SetText("Show:")
  U.filters = {}
  local x = 40
  local words = { false }
  for _, w in ipairs(ns.GOLD_QUICK_PICKS) do words[#words + 1] = w end
  for i, w in ipairs(words) do
    local label = w or "All"
    local bw = #label * 6 + 12
    local b = button(l, bw, 14, label, function(self)
      U.filter = self.fpnWord or nil
      U.offset = 0
      hideMenu()
      refreshList()
    end, 0.12, 0.12, 0.16)
    b.fpnWord = w
    b:SetPoint("TOPLEFT", l, "TOPLEFT", x, -22)
    U.filters[i] = b
    x = x + bw + 4
  end
  local sortBtn = button(l, 80, 14, "Sort: Newest", function()
    local i = 1
    for k = 1, #SORTS do if SORTS[k] == U.sort then i = k end end
    U.sort = SORTS[(i % #SORTS) + 1]
    U.offset = 0
    hideMenu()
    refreshList()
  end, 0.12, 0.12, 0.16, "Change the order: newest, gold per hour, or most gold")
  sortBtn:SetPoint("TOPRIGHT", l, "TOPRIGHT", -6, -22)
  U.sortBtn = sortBtn
  local head = l:CreateTexture(nil, "BACKGROUND")
  head:SetPoint("TOPLEFT", l, "TOPLEFT", 2, -44)
  head:SetPoint("TOPRIGHT", l, "TOPRIGHT", -2, -44)
  head:SetHeight(14)
  fill(head, 0.12, 0.12, 0.16, 1)
  local titles = { name = "Name", date = "Date", time = "Time", gold = "Coin + vendor", rate = "Gold/h", ah = "AH value" }
  for c = 1, #COLS do
    local col = COLS[c]
    local fs = text(l, "GameFontNormalSmall", col.justify)
    fs:SetPoint("TOPLEFT", l, "TOPLEFT", col.x + 2, -45)
    fs:SetWidth(col.w)
    fs:SetText(titles[col.key])
  end
  local empty = text(l, "GameFontDisableSmall")
  empty:SetPoint("TOPLEFT", l, "TOPLEFT", 8, -66)
  empty:SetPoint("TOPRIGHT", l, "TOPRIGHT", -8, -66) -- 0.3.48: a width
  empty:Hide()
  U.empty = empty
  local hint = text(l, "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", l, "BOTTOMLEFT", 6, 4)
  hint:SetPoint("BOTTOMRIGHT", l, "BOTTOMRIGHT", -6, 4) -- 0.3.48: a width (one line, ends in "...")
  hint:SetText("Click a session for details; right-click to rename or delete.  /pnotes sessions  or  Shift+click the minimap button.")
  l:EnableMouseWheel(true)
  l:SetScript("OnMouseWheel", function(_, delta)
    delta = tonumber((not isSecret(delta)) and delta or 0) or 0
    U.offset = U.offset - delta * 3
    hideMenu()
    refreshList()
  end)
  l:SetScript("OnMouseDown", function() hideMenu() end)
end

local function buildDetail(panel)
  local d = CreateFrame("Frame", nil, panel)
  d:SetAllPoints(panel)
  d:Hide()
  U.detail = d
  local back = button(d, 90, 16, "< All sessions", function() U.view = "list"; applyView() end)
  back:SetPoint("TOPLEFT", d, "TOPLEFT", 6, -6)
  d.back = back
  local title = text(d, "GameFontNormalLarge")
  title:SetPoint("LEFT", back, "RIGHT", 10, 0)
  title:SetWidth(240)
  d.title = title
  local del = button(d, 60, 16, "Delete", function() ns.Sessions_Delete(U.detailId) end, 0.45, 0.14, 0.12)
  del:SetPoint("TOPRIGHT", d, "TOPRIGHT", -6, -6)
  d.delete = del
  local ren = button(d, 56, 16, "Rename", function() ns.Sessions_Rename(U.detailId) end)
  ren:SetPoint("RIGHT", del, "LEFT", -6, 0)
  d.rename = ren
  d.vals = {}
  for i, label in ipairs(DETAIL_LABELS) do
    local y = -32 - (i - 1) * 14
    local k = text(d, "GameFontNormalSmall")
    k:SetPoint("TOPLEFT", d, "TOPLEFT", 10, y)
    k:SetText(label)
    local v = text(d, "GameFontHighlightSmall")
    v:SetPoint("TOPLEFT", d, "TOPLEFT", 105, y)
    v:SetPoint("RIGHT", d, "RIGHT", -8, 0)
    d.vals[i] = v
  end
  local ty = -32 - #DETAIL_LABELS * 14 - 6
  local th = text(d, "GameFontNormalSmall")
  th:SetPoint("TOPLEFT", d, "TOPLEFT", 10, ty)
  th:SetText("Top items (by AH value)")
  d.top = {}
  for i = 1, ns.GOLD_TOP_N do
    local y = ty - 16 - (i - 1) * 13
    local n = text(d, "GameFontHighlightSmall")
    n:SetPoint("TOPLEFT", d, "TOPLEFT", 14, y)
    n:SetWidth(180)
    local c = text(d, "GameFontHighlightSmall", "RIGHT")
    c:SetPoint("TOPLEFT", d, "TOPLEFT", 196, y)
    c:SetWidth(40)
    local val = text(d, "GameFontHighlightSmall", "RIGHT")
    val:SetPoint("TOPLEFT", d, "TOPLEFT", 240, y)
    val:SetWidth(90)
    d.top[i] = { name = n, count = c, value = val }
  end
  local noTop = text(d, "GameFontDisableSmall")
  noTop:SetPoint("TOPLEFT", d, "TOPLEFT", 14, ty - 16)
  noTop:Hide()
  d.noTop = noTop
  local hint = text(d, "GameFontDisableSmall")
  hint:SetPoint("BOTTOMLEFT", d, "BOTTOMLEFT", 6, 4)
  hint:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -6, 4) -- 0.3.48: a width (one line, ends in "...")
  hint:SetText("Prices are as of the moment each item was looted (Forever AH Prices, house 111). Unpriced items are never guessed.")
end

-- Core: build once with the notes window.
-- c = { say=, safe=, onShownChanged=function(shown) end }
function ns.Sessions_Build(win, c)
  if U.panel then return U.panel end
  ctx = c or {}
  local p = CreateFrame("Frame", "ForeverPriceNotesGoldSessionsPanel", win)
  p:EnableMouse(true)
  local lvl = win.GetFrameLevel and tonumber((ctx.safe or function(v) return v end)(win:GetFrameLevel())) or 1
  if p.SetFrameLevel then pcall(p.SetFrameLevel, p, (lvl or 1) + 40) end
  local bg = p:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(p)
  fill(bg, 0.02, 0.02, 0.03, 1)
  p:Hide()
  p:SetScript("OnHide", function() hideMenu() end)
  U.panel = p
  buildList(p)
  buildDetail(p)
  buildMenu(p)
  return p
end

-- Core's layout passes the top offset under the tabs and kill bar.
function ns.Sessions_Layout(top, win)
  local p = U.panel
  if not p then return end
  p:ClearAllPoints()
  p:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -top)
  p:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -10, 24)
  if p:IsShown() and U.view == "list" then refreshList() end
end

function ns.Sessions_IsShown()
  return U.panel ~= nil and U.shownFlag == true
end

function ns.Sessions_SavePlace()
  if U.view == "detail" then return "detail", U.detailId end
  return "list", nil
end

function ns.Sessions_PlaceLive()
  return U.liveReady == true
end

function ns.Sessions_SetShown(shown)
  shown = shown and true or false
  if not U.panel then return end
  if shown == (U.shownFlag == true) then
    if shown then applyView() end
    return
  end
  if not shown and U.shownFlag and ns.KeepPlace_Save then ns.KeepPlace_Save() end -- save while Sessions is still shown
  U.shownFlag = shown
  if shown then
    -- 0.20.14: Keep my place restores list or detail only on the first show
    -- this session. A later tab switch keeps the live list/detail view.
    -- Off still starts on the list.
    if ns.KeepPlace_On and ns.KeepPlace_On() then
      if not U.liveReady then
        local db = _G.ForeverPriceNotesDB
        local saved = type(db) == "table" and type(db.place) == "table" and db.place.sessionsView
        if saved == "detail" then
          U.view = "detail"
          U.detailId = type(db.place) == "table" and db.place.sessionsDetailId or U.detailId
        else
          U.view = "list"
        end
      end
    else
      U.view = "list"
    end
    -- Mark live even while the option is off, matching Quests.
    U.liveReady = true
    U.panel:Show()
    applyView()
  else
    hideMenu()
    U.panel:Hide()
  end
  if ctx.onShownChanged then ctx.onShownChanged(shown) end
end

function ns.Sessions_Refresh()
  if U.panel and U.shownFlag then applyView() end
end

function ns.Sessions_ItemInfo(id)
  if U.waitItems and U.waitItems[id] then
    U.waitItems[id] = nil
    if U.shownFlag and U.view == "detail" then refreshDetail() end
  end
end

-- test access
ns._GoldUI = U
ns._GoldPrompt = P
