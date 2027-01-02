-- ForeverPriceNotes 0.8.0 Tier.lua (Binds column added in 0.8.0): the Tier tab (Tim, Dec 5 2026 01:07 EST, mockups 070_1..070_5).
-- 0.7.1: refresh an open hover when item data arrives; batch GET_ITEM_INFO_RECEIVED repaints; pin only closes if GetItem is still this row.
-- The panel covers the notes column like the other views (Logic.lua NOTES_COVERING_VIEWS "Tier").
-- Data: TierLogic.lua (pure) + the load-on-demand ForeverPriceNotes_TierDB, loaded the first time the
-- tab opens, out of combat (lessons 7/70/74). Nothing is saved: the class picker starts on your class
-- each time the tab opens, and browsing never writes anything.
-- Rows act like item links (lessons 34/45/54/60, read at click time):
--   hover        the game's item tooltip by item ID (set name, pieces owned, set bonuses) + where it drops
--   click        pin it in ItemRefTooltip (SetHyperlink, no SetItemRef; click the same item again to close)
--   shift-click  one item link into the open chat box (ns.BIS_InsertLink, the shared once-per-click path)
--   ctrl-click   the dressing room (IsModifiedClick("DRESSUP"); Tim's Windows key, modifiers swapped)
--   right-click  share the item (ns.ItemShare_OnRowClick, like the BiS rows)
-- Lessons: 1/62 (own frames only; GameTooltip, ItemRefTooltip, DressUpItemLink are calls, no writes), 19 (no
-- focus), 31/32/51 (TierLogic.Layout is the one planner; 22 px scroll gutter), 38 (names, never "item N"),
-- 49 (steppers), 61 (a click that does nothing says why in one chat line).
local _, ns = ...
local T = ns.Tier

local V = { shown = false, rows = {}, pending = {}, offset = 0 }
ns.Tier_State = V
local api, panel, ev = nil, nil, nil

local function isSecret(v) return issecretvalue and issecretvalue(v) or false end
local function plain(v) if isSecret(v) then return nil end return v end
local function say(msg)
  if api and api.say then api.say(msg) return end
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then DEFAULT_CHAT_FRAME:AddMessage("|cff88ccffNotes:|r " .. tostring(msg)) end
end
local function fill(tex, r, g, b, a) if tex and tex.SetColorTexture then tex:SetColorTexture(r, g, b, a or 1) end end
local function font(fs, name)
  local f = _G[name]
  if fs and fs.SetFontObject and f then fs:SetFontObject(f) end
end
local function noWrap(fs) if fs and fs.SetWordWrap then fs:SetWordWrap(false) end end

-- ------------------------------------------------------------------ client item facts
local function getInfo(id)
  local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if type(fn) ~= "function" then return nil end
  local ok, name, link, q = pcall(fn, id)
  if not ok or not plain(name) then return nil end
  return { name = plain(name), link = plain(link), quality = tonumber(plain(q)) }
end
local function instantLoc(id)
  local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if type(fn) ~= "function" then return nil end
  local ok, _, _, _, loc = pcall(fn, id)
  if not ok then return nil end
  return plain(loc)
end
local function request(id)
  if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then pcall(C_Item.RequestLoadItemDataByID, id) end
end
local function waitFor(id)
  if not V.pending[id] then
    V.pending[id] = true
    request(id)
  end
  if ev and not V.waiting then V.waiting = true; ev:RegisterEvent("GET_ITEM_INFO_RECEIVED") end
end

local LOC_SLOT = {
  INVTYPE_HEAD = "Head", INVTYPE_SHOULDER = "Shoulder", INVTYPE_CHEST = "Chest", INVTYPE_ROBE = "Chest",
  INVTYPE_WRIST = "Wrist", INVTYPE_HAND = "Hands", INVTYPE_WAIST = "Waist", INVTYPE_LEGS = "Legs", INVTYPE_FEET = "Feet",
}

local env = {
  itemInfo = function(id)
    local info = getInfo(id)
    if info then V.pending[id] = nil; return info.name, info.quality end
    waitFor(id)
    return nil
  end,
  slotOf = function(id) return LOC_SLOT[instantLoc(id) or ""] end,
  equipped = {},
}

local function readEquipped()
  local out = {}
  local inv = rawget(_G, "GetInventoryItemID")
  if type(inv) == "function" then
    for slot = 1, 19 do
      local ok, id = pcall(inv, "player", slot)
      id = ok and tonumber(plain(id)) or nil
      if id then out[id] = true end
    end
  end
  env.equipped = out
end

-- ------------------------------------------------------------------ click modes (read at click time)
local function chatOpen()
  local fn = (ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or ChatEdit_GetActiveWindow
  if type(fn) == "function" then
    local ok, w = pcall(fn)
    if ok and w ~= nil then return true end
  end
  return false
end
local function modified(what)
  if type(IsModifiedClick) ~= "function" then return false end
  local ok, v = pcall(IsModifiedClick, what)
  return ok and v == true
end
local function shiftDown() return (IsShiftKeyDown and IsShiftKeyDown()) and true or modified("CHATLINK") end
local function dressDown()
  if modified("DRESSUP") then return true end
  return (IsControlKeyDown and IsControlKeyDown()) and true or false
end

local function rowLink(r)
  local info = getInfo(r.id)
  return info and info.link or nil
end

-- Pin: shows the item in ItemRefTooltip, the window a clicked chat link opens (calls only: SetOwner,
-- SetHyperlink, Show/Hide). No SetItemRef call (taint_scan: it can trip a protected action). Clicking the
-- same item again while it is pinned closes it, like a chat link.
-- ItemRefTooltip:GetItem() returns name, link. Used so click-again does not hide a
-- different item a chat link has put in the same window (0.7.1).
local function tipItemId(tip)
  if not (tip and tip.GetItem) then return nil end
  local ok, name, link = pcall(tip.GetItem, tip)
  if not ok then return nil end
  return tonumber(tostring(link or name or ""):match("item:(%d+)"))
end

local function pin(r)
  local link = rowLink(r)
  local ref = (link and link:match("|H(item:[^|]+)|h")) or ("item:" .. r.id)
  local tip = rawget(_G, "ItemRefTooltip")
  if not (tip and tip.SetHyperlink) then return false end
  -- Click-again closes only when this row's item is still the one in ItemRefTooltip (GetItem).
  -- If a chat link has replaced it, pin this row's item instead of hiding the other one.
  local shownId = tipItemId(tip)
  local stillThis = tip.IsShown and tip:IsShown() and shownId == r.id
  if not stillThis and tip.IsShown and tip:IsShown() and shownId == nil and V.pinnedRef == ref then
    stillThis = true -- GetItem missing or empty: fall back to the recorded pin
  end
  if stillThis then
    if tip.Hide then tip:Hide() end
    V.pinnedRef = nil
    return true
  end
  if tip.SetOwner then pcall(tip.SetOwner, tip, UIParent, "ANCHOR_PRESERVE") end
  local ok = pcall(tip.SetHyperlink, tip, ref)
  if not ok then return false end
  if tip.Show then tip:Show() end
  V.pinnedRef = ref
  return true
end

local function linkToChat(link)
  if ns.BIS_InsertLink then
    V.ownInsert = true
    ns.BIS_InsertLink(link)
    V.ownInsert = false
    return true
  end
  return false
end

local function onRowClick(btn, button)
  local r = btn.fpnRow
  if not r then return end
  local act = T.ClickAction(button, shiftDown(), dressDown())
  V.lastAction = act
  if act == "share" then
    if ns.ItemShare_OnRowClick then ns.ItemShare_OnRowClick(btn, button, r.id) end
    return
  end
  if not r.linkable then
    say("That raid piece is not in the game yet (name not published), so it can't be linked, pinned or previewed.")
    return
  end
  if act == "link" then
    if not chatOpen() then
      say("Open a chat box first (press Enter), then shift-click the piece to link it.")
      return
    end
    local link = rowLink(r)
    if link then linkToChat(link)
    else
      V.pendingLink = r.id -- inserted once the client sends the item (GET_ITEM_INFO_RECEIVED)
      waitFor(r.id)
    end
  elseif act == "dress" then
    local link = rowLink(r) or ("item:" .. r.id)
    if type(DressUpItemLink) == "function" then pcall(DressUpItemLink, link) end
  elseif act == "pin" then
    pin(r)
  end
end

local function onRowEnter(btn)
  local r = btn.fpnRow
  if not r or not GameTooltip then return end
  GameTooltip:SetOwner(btn, "ANCHOR_RIGHT")
  local shown = false
  if r.linkable and getInfo(r.id) then
    local ok = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, r.id)
    if not ok and GameTooltip.SetHyperlink then ok = pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. r.id) end
    shown = ok and true or false
  end
  if not shown then
    local hex = T.QUALITY_HEX[r.quality or 4] or "ffffff"
    GameTooltip:SetText("|cff" .. hex .. tostring(r.name) .. "|r")
    if r.linkable then
      waitFor(r.id)
      GameTooltip:AddLine("Loading the item from the server...", 0.7, 0.7, 0.7)
    end
  end
  for _, l in ipairs(T.RowTipLines(r, V.view)) do
    local hx = l[2] or "ffffff"
    GameTooltip:AddLine(l[1], tonumber(hx:sub(1, 2), 16) / 255, tonumber(hx:sub(3, 4), 16) / 255, tonumber(hx:sub(5, 6), 16) / 255, true)
  end
  GameTooltip:Show()
end

local function hideTip() if GameTooltip then GameTooltip:Hide() end end
local function simpleTip(frame, title, lines)
  frame:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(type(title) == "function" and title() or title, 1, 1, 1, true)
    local ls = type(lines) == "function" and lines() or lines
    for _, l in ipairs(ls or {}) do GameTooltip:AddLine(l, 0.85, 0.85, 0.85, true) end
    GameTooltip:Show()
  end)
  frame:SetScript("OnLeave", hideTip)
end

-- ------------------------------------------------------------------ state
local function playerClass()
  if ns.BIS_PlayerClass then
    local ok, c = pcall(ns.BIS_PlayerClass)
    if ok and c then return c end
  end
  if UnitClass then
    local ok, _, c = pcall(UnitClass, "player")
    c = ok and plain(c) or nil
    if c and T.ClassIndex(c) then return c end
  end
  return T.CLASSES[1].cls
end
local function mySpec(cls)
  if ns.BIS_MySpec then
    local ok, c, key = pcall(ns.BIS_MySpec)
    if ok and c == cls then return key end
  end
  return nil
end

local function resetState()
  V.cls = playerClass()
  V.mine = V.cls
  V.tier = V.tier or "t0"
  V.opts = {}
  V.offset = 0
end

local function stateFor()
  local key = V.cls .. ":" .. V.tier
  return { cls = V.cls, tier = V.tier, opt = V.opts[key], mySpec = mySpec(V.cls) }
end

-- ------------------------------------------------------------------ painting
local repaint, relayout

local function paintSteppers(v)
  V.classStep.fpnLabel:SetText("<  " .. T.ClassLabel(V.cls) .. (V.cls == V.mine and " (you)" or "") .. "  >")
  local opts = v.options or {}
  local label
  if V.tier == "t0" then label = "All specs (one set)"
  else
    for _, o in ipairs(opts) do if o.key == v.opt then label = o.label end end
    label = label or "No specs listed"
  end
  V.specStep.fpnLabel:SetText((#opts > 1 and "<  " or "") .. label .. (#opts > 1 and "  >" or ""))
  for i, t in ipairs(T.TIERS) do
    local b = V.tierBtns[i]
    local on = t.key == V.tier
    fill(b.fpnBg, on and 0.36 or 0.16, on and 0.28 or 0.16, on and 0.06 or 0.20, 1)
    b.fpnLabel:SetText(V.layout and V.layout.mode ~= "wide" and t.short or t.label)
    if b.fpnLabel.SetTextColor then
      if on then b.fpnLabel:SetTextColor(1, 0.82, 0) else b.fpnLabel:SetTextColor(0.9, 0.9, 0.9) end
    end
  end
end

local function paintRows()
  local v = V.view
  local L = V.layout
  if not v or not L then return end
  local n = math.min(#V.rows, L.visibleRows)
  local total = #v.rows
  local maxOff = math.max(0, total - n)
  if V.offset > maxOff then V.offset = maxOff end
  if V.offset < 0 then V.offset = 0 end
  if V.slider then
    V.slider:SetMinMaxValues(0, maxOff)
    if maxOff == 0 then V.slider:Hide() else V.slider:Show() end
    if math.floor((V.slider:GetValue() or 0) + 0.5) ~= V.offset then V.slider:SetValue(V.offset) end
  end
  for i = 1, #V.rows do
    local b = V.rows[i]
    local r = (i <= n) and v.rows[V.offset + i] or nil
    b.fpnRow = r
    if r then
      local hex = T.QUALITY_HEX[r.quality or 4] or "ffffff"
      b.slot:SetText(r.slot)
      b.name:SetText("|cff" .. hex .. tostring(r.name) .. "|r")
      b.src:SetText(r.source.text)
      b.rate:SetText(r.rate.text)
      b.bind:SetText(r.bind and r.bind.text or "?")
      if r.equipped then b.check:Show() else b.check:Hide() end
      b:Show()
    else
      b:Hide()
    end
  end
  if V.empty then
    if v.empty then V.empty:SetText(v.empty); V.empty:Show() else V.empty:Hide() end
  end
end

local function bonusLinesText(v)
  return table.concat(v.bonuses or {}, "\n")
end

local function paintBonus(v)
  local L = V.layout
  local tag = v.bonusTag and ("  |cff" .. (v.placeholder and T.HEX.unknown or T.HEX.dim) .. "[" .. v.bonusTag .. "]|r") or ""
  if L.bonusMode == "full" then
    V.bonusTitle:SetText((v.bonusTitle or "Set bonuses") .. tag)
    V.bonusText:SetText(bonusLinesText(v))
    V.bonusText:Show()
  else
    local nb = #(v.bonuses or {})
    V.bonusTitle:SetText("Set bonuses: hover here (" .. nb .. (nb == 1 and " line)" or " lines)") .. tag)
    V.bonusText:SetText("")
    V.bonusText:Hide()
  end
end

repaint = function()
  if not panel or not V.shown then return end
  readEquipped()
  V.view = T.View(stateFor(), env)
  local v = V.view
  if v.opt then V.opts[V.cls .. ":" .. V.tier] = v.opt end
  if not relayout() then return end -- the planner sizes the bonus block for this view's lines
  paintSteppers(v)
  V.title:SetText(v.title or (T.ClassLabel(V.cls) .. " - " .. T.TierLabel(V.tier)))
  V.count:SetText(v.count or "")
  V.note:SetText(v.note or "")
  paintRows()
  paintBonus(v)
  if next(V.pending) == nil and V.waiting and ev then V.waiting = false; ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
end
ns.Tier_Repaint = function() if V.shown then repaint() end end

-- If the cursor is already on a Tier row when its item data arrives, rebuild that
-- open tooltip (otherwise it keeps "Loading..." until the pointer moves off and back).
local function refreshOwnedTip()
  local tip = rawget(_G, "GameTooltip")
  if not (tip and tip.IsOwned) then return end
  for _, row in ipairs(V.rows) do
    if row.IsShown and row:IsShown() and tip:IsOwned(row) then
      onRowEnter(row)
      return
    end
  end
end

-- One repaint on the next frame for any number of our GET_ITEM_INFO_RECEIVED events.
local function queueRepaint()
  if V.repaintQueued then return end
  V.repaintQueued = true
  local function go()
    V.repaintQueued = false
    if not V.shown then return end
    repaint()
    refreshOwnedTip()
  end
  if C_Timer and type(C_Timer.After) == "function" then
    C_Timer.After(0, go)
  else
    go()
  end
end

-- ------------------------------------------------------------------ build
local function makeButton(parent, label, w)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, T.BAR_H)
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(b); fill(bg, 0.16, 0.16, 0.20, 1)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(b); fill(hl, 1, 1, 1, 0.12)
  local fs = b:CreateFontString(nil, "OVERLAY"); font(fs, "GameFontNormalSmall")
  fs:SetPoint("LEFT", b, "LEFT", 4, 0); fs:SetPoint("RIGHT", b, "RIGHT", -4, 0)
  fs:SetText(label); noWrap(fs)
  b.fpnBg, b.fpnLabel = bg, fs
  return b
end

local function stepClass(dir)
  V.cls = T.Step(T.CLASSES, V.cls, dir, function(c) return c.cls end)
  V.offset = 0
  repaint()
end

local function stepSpec(dir)
  local v = V.view
  local opts = v and v.options or {}
  if #opts < 2 then
    if V.tier == "t0" then say("The Dungeon Set is one set for every spec, so there is no spec to pick.")
    else say("Only one choice for " .. T.ClassLabel(V.cls) .. " here.") end
    return
  end
  V.opts[V.cls .. ":" .. V.tier] = T.Step(opts, v.opt, dir, function(o) return o.key end)
  V.offset = 0
  repaint()
end

local function makeRow(i)
  local b = CreateFrame("Button", "ForeverPriceNotesTierRow" .. i, V.list)
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(b)
  fill(bg, 0.10, 0.10, 0.13, (i % 2 == 0) and 0.9 or 0.5)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(b); fill(hl, 1, 1, 1, 0.08)
  b.slot = b:CreateFontString(nil, "OVERLAY"); font(b.slot, "GameFontNormalSmall")
  b.name = b:CreateFontString(nil, "OVERLAY"); font(b.name, "GameFontHighlightSmall")
  b.src = b:CreateFontString(nil, "OVERLAY"); font(b.src, "GameFontDisableSmall")
  b.rate = b:CreateFontString(nil, "OVERLAY"); font(b.rate, "GameFontHighlightSmall")
  b.bind = b:CreateFontString(nil, "OVERLAY"); font(b.bind, "GameFontHighlightSmall")
  for _, fs in ipairs({ b.slot, b.name, b.src, b.rate, b.bind }) do noWrap(fs); fs:SetJustifyH("LEFT") end
  b.rate:SetJustifyH("RIGHT")
  b.bind:SetJustifyH("LEFT")
  b.check = b:CreateTexture(nil, "OVERLAY"); fill(b.check, 0.12, 1, 0, 0.9); b.check:SetSize(3, 12); b.check:Hide()
  b:SetScript("OnClick", onRowClick)
  b:SetScript("OnEnter", onRowEnter)
  b:SetScript("OnLeave", hideTip)
  b:Hide()
  return b
end

local function build()
  if panel or not api or not api.win or not CreateFrame then return panel end
  panel = CreateFrame("Frame", "ForeverPriceNotesTier", api.win)
  panel:SetFrameLevel((api.win:GetFrameLevel() or 1) + 5)
  local bg = panel:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(panel); fill(bg, 0.03, 0.03, 0.04, 0.96)

  V.classLabel = panel:CreateFontString(nil, "OVERLAY"); font(V.classLabel, "GameFontHighlightSmall"); V.classLabel:SetText("Class")
  V.specLabel = panel:CreateFontString(nil, "OVERLAY"); font(V.specLabel, "GameFontHighlightSmall"); V.specLabel:SetText("Spec")
  V.classStep = makeButton(panel, "", 120)
  V.classStep.fpnLabel:SetJustifyH("CENTER")
  V.classStep:SetScript("OnClick", function(_, button) stepClass(button == "RightButton" and -1 or 1) end)
  simpleTip(V.classStep, "Class", function()
    return { "Click: next class. Right-click: previous class.", "Opens on your class (" .. T.ClassLabel(V.mine) .. ") each time." }
  end)
  V.specStep = makeButton(panel, "", 140)
  V.specStep.fpnLabel:SetJustifyH("CENTER")
  V.specStep:SetScript("OnClick", function(_, button) stepSpec(button == "RightButton" and -1 or 1) end)
  simpleTip(V.specStep, function() return (V.specStep.fpnLabel:GetText() or ""):gsub("^<  ", ""):gsub("  >$", "") end,
    { "Click: next. Right-click: previous.", "Dungeon Set 2: the variants your spec's Notes BiS lists name. Raid Tier 1: one set per spec." })
  V.tierBtns = {}
  for i, t in ipairs(T.TIERS) do
    local b = makeButton(panel, t.label, 90)
    b.fpnLabel:SetJustifyH("CENTER")
    b:SetScript("OnClick", function()
      if V.tier == t.key then say(t.label .. " is already showing.") return end
      V.tier = t.key; V.offset = 0; repaint()
    end)
    simpleTip(b, t.label, { (t.key == "t0" and "Tier 0: dungeon drops (Stratholme, Scholomance, Blackrock Spire).")
      or (t.key == "t05" and "Tier 0.5: the Forever quest-chain upgrade of the Dungeon Set.")
      or "Tier 1: crafted pieces now; raid pieces when Barrow Deeps and Hyjal Summit open." })
    V.tierBtns[i] = b
  end

  V.title = panel:CreateFontString(nil, "OVERLAY"); font(V.title, "GameFontNormal"); noWrap(V.title); V.title:SetJustifyH("LEFT")
  V.titleHit = CreateFrame("Frame", nil, panel); V.titleHit:EnableMouse(true)
  simpleTip(V.titleHit, function() return V.title:GetText() or "" end, function()
    local v = V.view
    return { v and v.count or "", v and v.tierLabel or "", v and v.note or "" }
  end)
  V.count = panel:CreateFontString(nil, "OVERLAY"); font(V.count, "GameFontHighlightSmall"); noWrap(V.count); V.count:SetJustifyH("RIGHT")
  V.note = panel:CreateFontString(nil, "OVERLAY"); font(V.note, "GameFontDisableSmall"); V.note:SetJustifyH("LEFT"); V.note:SetJustifyV("TOP")
  if V.note.SetMaxLines then V.note:SetMaxLines(2) end
  V.noteHit = CreateFrame("Frame", nil, panel); V.noteHit:EnableMouse(true)
  simpleTip(V.noteHit, function() return V.title:GetText() or "" end, function() return { V.note:GetText() or "" } end)

  V.header = {}
  for _, k in ipairs({ "slot", "item", "source", "rate", "bind" }) do
    local fs = panel:CreateFontString(nil, "OVERLAY"); font(fs, "GameFontDisableSmall"); noWrap(fs)
    fs:SetText(({ slot = "Slot", item = "Item", source = "Source", rate = "Drop %", bind = "Binds" })[k])
    fs:SetJustifyH(k == "rate" and "RIGHT" or "LEFT")
    V.header[k] = fs
  end

  local list = CreateFrame("Frame", nil, panel)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    V.offset = V.offset - delta * 3
    paintRows()
  end)
  local lbg = list:CreateTexture(nil, "BACKGROUND"); lbg:SetAllPoints(list); fill(lbg, 0.06, 0.06, 0.08, 0.8)
  V.list = list
  local slider = CreateFrame("Slider", "ForeverPriceNotesTierSlider", list, "UIPanelScrollBarTemplate")
  local g = ns.LAYOUT_SCROLL_GUTTER or T.GUTTER
  local tw = ns.LAYOUT_SCROLL_TRACK_W or 16
  local bh = ns.LAYOUT_SCROLL_BTN_H or 16
  slider:SetWidth(tw)
  local inset = -math.floor(((g - tw) / 2) + 0.5)
  slider:SetPoint("TOPRIGHT", list, "TOPRIGHT", inset, -bh)
  slider:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", inset, bh)
  -- 0.19.8: replace UIPanelScrollBarTemplate OnValueChanged before SetMinMaxValues.
  slider:SetScript("OnValueChanged", function(_, value)
    local vv = math.floor((tonumber(value) or 0) + 0.5)
    if vv ~= V.offset then V.offset = vv; paintRows() end
  end)
  slider:SetMinMaxValues(0, 0)
  slider:SetValueStep(1)
  if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
  V.slider = slider
  V.empty = list:CreateFontString(nil, "OVERLAY"); font(V.empty, "GameFontDisable"); V.empty:SetJustifyH("LEFT")
  V.empty:SetPoint("TOPLEFT", list, "TOPLEFT", 8, -8); V.empty:SetPoint("RIGHT", list, "RIGHT", -(g + 4), 0); V.empty:Hide()

  V.bonusHit = CreateFrame("Frame", nil, panel); V.bonusHit:EnableMouse(true)
  local bbg = V.bonusHit:CreateTexture(nil, "BACKGROUND"); bbg:SetAllPoints(V.bonusHit); fill(bbg, 0.08, 0.08, 0.10, 0.85)
  V.bonusTitle = V.bonusHit:CreateFontString(nil, "OVERLAY"); font(V.bonusTitle, "GameFontNormalSmall"); noWrap(V.bonusTitle); V.bonusTitle:SetJustifyH("LEFT")
  V.bonusText = V.bonusHit:CreateFontString(nil, "OVERLAY"); font(V.bonusText, "GameFontHighlightSmall"); V.bonusText:SetJustifyH("LEFT"); V.bonusText:SetJustifyV("TOP")
  V.measure = panel:CreateFontString(nil, "OVERLAY"); font(V.measure, "GameFontHighlightSmall"); noWrap(V.measure); V.measure:Hide()
  simpleTip(V.bonusHit, function()
    local v = V.view
    return (v and v.set and (tostring(v.set.name) .. " (" .. v.have .. "/" .. v.pieces .. ")")) or "Set bonuses"
  end, function()
    local v = V.view
    local out = {}
    for _, b in ipairs(v and v.bonuses or {}) do out[#out + 1] = b end
    if v and v.bonusTagTip then out[#out + 1] = v.bonusTagTip end
    return out
  end)

  V.legend = panel:CreateFontString(nil, "OVERLAY"); font(V.legend, "GameFontDisableSmall"); noWrap(V.legend); V.legend:SetJustifyH("LEFT")
  V.legend:SetText("|cff" .. T.HEX.wh .. "Green|r Wowhead Forever tooltip  |cff" .. T.HEX.rdb .. "Blue|r Notes RewardDB  "
    .. "(both shown when they disagree)  |cff" .. T.HEX.quest .. "Quest reward|r  |cff" .. T.HEX.craft .. "Crafted|r  |cff"
    .. T.HEX.unknown .. "not known yet|r  |cff" .. T.HEX.boe .. "BoE|r binds when equipped  |cff" .. T.HEX.bop .. "BoP|r binds when picked up")
  V.legendHit = CreateFrame("Frame", nil, panel); V.legendHit:EnableMouse(true)
  simpleTip(V.legendHit, "Where each number comes from", {
    "Green: the Drop Chance on the Wowhead Forever item tooltip.",
    "Blue: the Notes RewardDB rate (the same rate the dungeon loot lists use).",
    "When the two disagree, both are shown, Wowhead first. They are never averaged.",
    "Gray Quest reward: no drop chance. Purple: crafted. Orange: not known yet.",
    "Rows: hover for the item tooltip, click to pin, shift-click to link in chat, ctrl-click for the dressing room.",
  })
  V.footer = panel:CreateFontString(nil, "OVERLAY"); font(V.footer, "GameFontDisableSmall"); noWrap(V.footer); V.footer:SetJustifyH("LEFT")
  V.footer:SetText("Hover: item tooltip. Click: pin. Shift-click: link in chat. Ctrl-click: dressing room. Right-click: share.")
  V.footerHit = CreateFrame("Frame", nil, panel); V.footerHit:EnableMouse(true)
  simpleTip(V.footerHit, "Tier rows work like item links", {
    "Hover: the game's item tooltip (set name, pieces you have, set bonuses) and where it drops.",
    "Click: pin it in the item window (click it again to close).",
    "Shift-click: put one link in the open chat box. Ctrl-click: the dressing room. Right-click: share.",
  })

  ev = CreateFrame("Frame")
  ev:SetScript("OnEvent", function(_, event, id)
    if event == "GET_ITEM_INFO_RECEIVED" then
      id = tonumber(plain(id))
      local ours = id and V.pending[id] and true or false
      if ours then V.pending[id] = nil end
      if id and V.pendingLink == id then
        V.pendingLink = nil
        local link = rowLink({ id = id })
        if link and chatOpen() then linkToChat(link) end
      end
      if ours and V.shown then queueRepaint() end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
      if V.shown then repaint() end
    end
  end)
  panel:Hide()
  return panel
end

-- ------------------------------------------------------------------ layout
local function at(f, r, ox, oy)
  if not f or not r then return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", panel, "TOPLEFT", ox + r.x, -(oy + r.y))
  f:SetSize(math.max(1, r.w), math.max(1, r.h))
end

-- Wrapped lines the bonus block needs at width w: each line measured with the block's own font, plus 15 %
-- for word breaks (a wrapped line never fills its width).
local function bonusLineCount(w)
  local v = V.view
  if not v then return 5 end
  local m = V.measure
  local n = 0
  w = math.max(40, w - 8)
  for _, b in ipairs(v.bonuses or {}) do
    local sw
    if m and m.SetText and m.GetStringWidth then
      m:SetText(b)
      local ok, x = pcall(m.GetStringWidth, m)
      sw = ok and tonumber(plain(x)) or nil
    end
    sw = sw or (#b * 6)
    n = n + math.max(1, math.ceil(sw * 1.15 / w))
  end
  return math.max(1, n)
end

relayout = function()
  if not panel then return end
  local w = panel:GetWidth() or 0
  local h = panel:GetHeight() or 0
  if w < 50 or h < 50 then return false end
  local L = T.Layout(w, h, { bonusLines = bonusLineCount(w - 12) })
  V.layout = L
  local R = L.rows
  at(V.classLabel, R.classLabel, 0, 0); V.classLabel:SetJustifyH("LEFT")
  at(V.classStep, R.classStep, 0, 0)
  at(V.specLabel, R.specLabel, 0, 0); V.specLabel:SetJustifyH("LEFT")
  at(V.specStep, R.specStep, 0, 0)
  for i = 1, 3 do at(V.tierBtns[i], R["tier" .. i], 0, 0) end
  at(V.title, R.title, 0, 0)
  at(V.count, R.count, 0, 0)
  if R.note then
    at(V.note, R.note, 0, 0); at(V.noteHit, R.note, 0, 0)
    V.note:Show(); V.noteHit:Show()
  else
    V.note:Hide(); V.noteHit:Hide() -- tiny window: the title's tooltip carries the note
  end
  local hdr = R.header
  for k, fs in pairs(V.header) do
    if hdr then
      local c = L.cols[k]
      fs:ClearAllPoints()
      fs:SetPoint("TOPLEFT", panel, "TOPLEFT", hdr.x + c.x + 4, -hdr.y)
      fs:SetSize(math.max(1, c.w - 4), hdr.h)
      fs:Show()
    else
      fs:Hide()
    end
  end
  at(V.list, R.list, 0, 0)
  -- the row pool grows to the rows that fit; extra rows stay hidden
  for i = #V.rows + 1, L.visibleRows do V.rows[i] = makeRow(i) end
  local lw = R.list.w - T.GUTTER
  for i, b in ipairs(V.rows) do
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", V.list, "TOPLEFT", 0, -(i - 1) * L.rowH)
    b:SetSize(lw, L.rowH - 1)
    local C = L.cols
    local function put(fs, c, line)
      fs:ClearAllPoints()
      local y = L.tall and (line == 2 and -15 or -2) or -2
      fs:SetPoint("TOPLEFT", b, "TOPLEFT", c.x + 4, y)
      fs:SetSize(math.max(1, c.w - 4), 13)
    end
    put(b.slot, C.slot, 1)
    put(b.name, C.item, 1)
    put(b.src, C.source, L.tall and 2 or 1)
    put(b.rate, C.rate, 1)
    if C.bind then put(b.bind, C.bind, L.tall and 2 or 1) end
    b.check:ClearAllPoints(); b.check:SetPoint("LEFT", b, "LEFT", 0, 0)
    if i > L.visibleRows then b:Hide() end
  end
  at(V.bonusHit, R.bonus, 0, 0)
  V.bonusTitle:ClearAllPoints(); V.bonusTitle:SetPoint("TOPLEFT", V.bonusHit, "TOPLEFT", 4, -2); V.bonusTitle:SetSize(math.max(1, R.bonus.w - 8), 13)
  V.bonusText:ClearAllPoints(); V.bonusText:SetPoint("TOPLEFT", V.bonusHit, "TOPLEFT", 4, -16)
  V.bonusText:SetSize(math.max(1, R.bonus.w - 8), math.max(1, R.bonus.h - 18))
  at(V.legend, R.legend, 0, 0); at(V.legendHit, R.legend, 0, 0)
  if R.footer then
    at(V.footer, R.footer, 0, 0); at(V.footerHit, R.footer, 0, 0)
    V.footer:Show(); V.footerHit:Show()
  else
    V.footer:Hide(); V.footerHit:Hide() -- tiny window: the legend's tooltip carries the click help too
  end
  at(V.titleHit, R.title, 0, 0)
  return true
end

-- ------------------------------------------------------------------ show / hide
function ns.Tier_Build(win, pnApi)
  api = pnApi or {}
  api.win = win
  return nil -- built on first show (no work at login, lesson 74)
end

function ns.Tier_IsShown() return V.shown == true end

function ns.Tier_SavePlace()
  return { cls = V.cls, tier = V.tier, opts = V.opts or {}, offset = V.offset or 0 }
end

function ns.Tier_PlaceLive()
  return V.liveReady == true
end

function ns.Tier_SetShown(want)
  want = want == true
  if want == V.shown then
    if want and api and api.layout then api.layout() end
    return
  end
  if want then
    if not T.Load() then
      say(T.LoadError() or "Tier data could not load.")
      return
    end
    T.LoadStores()
  end
  if not want and V.shown and ns.KeepPlace_Save then ns.KeepPlace_Save() end -- save while Tier is still shown
  V.shown = want
  if want then
    if ns.Views_HideOthers then ns.Views_HideOthers("Tier") end -- one place (Logic.lua)
    build()
    -- 0.20.14: Keep my place restores the saved Tier place only on the first
    -- show this session (login or /reload). A later tab switch keeps the live
    -- class, tier, options, and scroll. Off still resets on every show.
    if ns.KeepPlace_On and ns.KeepPlace_On() then
      if V.liveReady then
        V.mine = playerClass()
      else
        local db = _G.ForeverPriceNotesDB
        local saved = type(db) == "table" and type(db.place) == "table" and db.place.tier
        if type(saved) == "table" and type(saved.cls) == "string" and saved.cls ~= "" then
          V.cls = saved.cls
          if type(saved.tier) == "string" and saved.tier ~= "" then V.tier = saved.tier end
          if type(saved.opts) == "table" then V.opts = saved.opts end
          local off = tonumber(saved.offset)
          V.offset = (off and off >= 0) and math.floor(off) or 0
          V.mine = playerClass()
        else
          resetState()
        end
      end
    else
      resetState()
    end
    -- Mark live even while the option is off, so turning it on keeps a view
    -- the user already used this session. An untouched view still restores.
    V.liveReady = true
    if ev then ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED") end
    if panel then panel:Show() end
  else
    if panel then panel:Hide() end
    if ev then ev:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED"); ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED"); V.waiting = false end
    V.pendingLink = nil
  end
  if api and api.onShownChanged then api.onShownChanged(V.shown) end
  if api and api.layout then api.layout() end
end

function ns.Tier_Layout(top)
  if not panel or not api or not api.win then return end
  if not V.shown then panel:Hide(); return end
  if type(top) == "number" then V.lastTop = top end
  top = V.lastTop or top or 78
  local right = 10
  if ns.Map_IsVisible and ns.Map_IsVisible() and ns.Map_ReservedWidth then
    right = (ns.Map_ReservedWidth() or 0) + 16
  end
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", api.win, "TOPLEFT", 10, -(top + 4))
  panel:SetPoint("BOTTOMRIGHT", api.win, "BOTTOMRIGHT", -right, 42)
  panel:Show()
  repaint()
end

-- /pnotes tier: open the window on the Tier tab.
function ns.Tier_Open()
  if api and api.open then api.open() end
  ns.Tier_SetShown(true)
end

-- Kit hooks (the sim drives these; nothing in game calls them).
ns.Tier_ClickRow = function(i, button) local b = V.rows[i]; if b then onRowClick(b, button or "LeftButton") end end
ns.Tier_EnterRow = function(i) local b = V.rows[i]; if b then onRowEnter(b) end end
ns.Tier_StepClass = stepClass
ns.Tier_StepSpec = stepSpec
