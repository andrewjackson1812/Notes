-- Professions tab UI for ForeverPriceNotes 0.3.39 (0.3.42: cooking role filter).
-- Fixed tab, never in db.tabs. LoadOnDemand data on first open.

local _, ns = ...
ns.ProfUI = ns.ProfUI or {}
local UI = ns.ProfUI

UI.LINE_H = 16
UI.MAT_H = 14
UI.HEADER_ROW_H = 22
UI.RAIL_MIN = 88
UI.RAIL_MAX = 140
UI.GUTTER = 10
UI.CHIP_GAP = 4
UI.FACTION_LABEL = "Faction"
UI.TAB_LABEL = "Profs"
UI.TAB_TIP = "Professions — trainers, tiers, and patterns"
UI.ACTION_LABELS = { "Show on map" }
UI.FILTER_CHIPS = { "All", "Unconfirmed", "Learned" }
UI.HOW_CHIPS = { "All", "Trainer", "Item", "Drop", "Quest" }
UI.ROLE_LONGEST = "Role: General / leveling"

local PANEL_NAME = "ForeverPriceNotesProfPanel"
local panel, api, shown
local widgets = {}
local selectedTrainer
local collapsed = {} -- tier id -> true means collapsed
local W = { lastTop = 78 }

local function fillColor(tex, r, g, b, a)
  if tex and tex.SetColorTexture then
    tex:SetColorTexture(r, g, b, a or 1)
  elseif tex and tex.SetTexture then
    tex:SetTexture(r, g, b, a or 1)
  end
end

local function fontObject(fs, name)
  if fs and fs.SetFontObject and _G[name] then
    pcall(fs.SetFontObject, fs, name)
  elseif fs and fs.SetFont then
    pcall(fs.SetFont, fs, "Fonts\\FRIZQT__.TTF", 12)
  end
end

local function measureDefault(t)
  return math.max(8, #(tostring(t or "")) * 6)
end

-- Layout plan used by layout QC and harness screenshots.
function UI.TabPlan(w, h, opts)
  opts = opts or {}
  local measure = opts.measure or measureDefault
  local P = { w = w, h = h, items = {}, chips = {}, rail = {}, rows = {}, actions = {}, factions = {} }
  local y = 0
  -- Row 1: Faction + search
  local facLabelW = math.max(72, math.ceil(measure(UI.FACTION_LABEL) + 20))
  P.factionLabel = { x = 0, y = y, w = facLabelW, h = UI.HEADER_ROW_H, label = UI.FACTION_LABEL, text = UI.FACTION_LABEL }
  local cx = facLabelW + UI.CHIP_GAP
  local facs = { "Auto", "Alliance", "Horde" }
  for i, lab in ipairs(facs) do
    local fw = math.max(36, math.ceil(measure(lab) + 10))
    local r = { x = cx, y = y, w = fw, h = 18, label = lab, text = lab, key = string.lower(lab) }
    P.factions[i] = r
    cx = cx + fw + UI.CHIP_GAP
  end
  local searchX = cx + 4
  local searchW = math.max(80, w - searchX)
  P.search = { x = searchX, y = y + 1, w = searchW, h = 18, label = "Search", text = opts.search or "" }
  y = y + UI.HEADER_ROW_H
  -- Row 2: filter chips
  cx = 0
  for i, lab in ipairs(UI.FILTER_CHIPS) do
    local fw = math.max(44, math.ceil(measure(lab) + 10))
    local r = { x = cx, y = y, w = fw, h = 18, label = lab, text = lab }
    P.chips[i] = r
    cx = cx + fw + UI.CHIP_GAP
  end
  -- 0.3.42: cooking role filter (one stepper chip; shown only for Cooking)
  local roleW = math.ceil(measure(UI.ROLE_LONGEST) + 12)
  local roleX = cx + 8
  roleW = math.max(40, math.min(roleW, w - roleX))
  P.roleChip = { x = roleX, y = y, w = roleW, h = 18, label = "Role", text = opts.roleText or "Role: Any",
    cut = roleW < math.ceil(measure(UI.ROLE_LONGEST) + 12) }
  y = y + UI.HEADER_ROW_H
  P.headerH = y
  -- Body: rail + list
  local statusH = UI.LINE_H * 2
  local actionH = 22
  local bodyH = math.max(80, h - P.headerH - statusH - actionH - 4)
  local railW = math.min(UI.RAIL_MAX, math.max(UI.RAIL_MIN, math.floor(w * 0.28)))
  if w < 400 then
    railW = math.max(72, math.min(railW, 96))
  end
  P.railBox = { x = 0, y = y, w = railW, h = bodyH }
  -- 0.3.49: listBox is the full pane (gutter included). Layout_ScrollParts
  -- reserves the 22 px bar gutter used by the other tabs.
  P.listBox = { x = railW + 6, y = y, w = math.max(40, w - railW - 6), h = bodyH }
  if ns.Layout_ScrollParts then
    P.listContent, P.listGutter, P.listTrack, P.listUp, P.listDown = ns.Layout_ScrollParts(P.listBox, "scroll:prof")
    P.railContent, P.railGutter, P.railTrack, P.railUp, P.railDown = ns.Layout_ScrollParts(P.railBox, "scroll:profRail")
  else
    P.listContent, P.railContent = P.listBox, P.railBox
  end
  -- profession rail labels (for shots / overlap)
  local profs = opts.profs
  if type(profs) ~= "table" then
    profs = {
      "Alchemy", "Blacksmithing", "Enchanting", "Engineering", "Herbalism",
      "Leatherworking", "Mining", "Skinning", "Tailoring", "Cooking",
      "First Aid", "Fishing", "Comprehension",
    }
  end
  for i, name in ipairs(profs) do
    local rw = (P.railContent and P.railContent.w) or (railW - 4)
    P.rail[i] = { x = 2, y = y + (i - 1) * UI.LINE_H, w = math.max(8, rw - 4), h = UI.LINE_H, label = name, text = name }
  end
  -- sample rows in the list (trainers + a recipe + unconfirmed tag)
  local listY = y
  -- An expanded pattern is the recipe row plus one mat line under it.
  -- The "Mats:" sentence is the tooltip, not a list row.
  local sample = opts.rows or {
    { text = "Apprentice  1–75", h = UI.LINE_H },
    { text = "Shaina Fuller  Stormwind  52.8, 44.8  Alliance", h = UI.LINE_H },
    { text = "Artisan  225–300", h = UI.LINE_H },
    { text = "Quest: Triage, at First Aid 225 and character level 35.", h = UI.LINE_H },
    { text = "+  Linen Bandage  Trainer", h = UI.LINE_H },
    { text = "1x Linen Cloth", h = UI.MAT_H, kind = "mat" },
    { text = "Study  Unconfirmed", h = UI.LINE_H },
  }
  local rowY = listY
  for i, row in ipairs(sample) do
    local text = type(row) == "table" and row.text or row
    local rh = type(row) == "table" and row.h or UI.LINE_H
    local kind = type(row) == "table" and row.kind or nil
    local lw = (P.listContent and P.listContent.w) or P.listBox.w
    P.rows[i] = { x = P.listBox.x + 2, y = rowY, w = math.max(8, lw - 4), h = rh, label = text, text = text, kind = kind }
    rowY = rowY + rh
  end
  y = y + bodyH + 2
  P.status = { x = 0, y = y, w = w, h = statusH, text = opts.status or "Trainers and patterns." }
  y = y + statusH
  P.actions[1] = { x = 0, y = y, w = math.max(80, math.ceil(measure("Show on map") + 16)), h = 20, label = "Show on map", text = "Show on map" }
  -- no overlap checks: rail left of list, header rows stacked, actions below status
  return P
end

local function hideMenu()
  if widgets.menu then
    widgets.menu:Hide()
  end
end

local function ensureMenu()
  if widgets.menu then
    return widgets.menu
  end
  local menu = CreateFrame("Frame", "ForeverPriceNotesProfMenu", panel)
  menu:SetWidth(160)
  menu:SetHeight(66)
  menu:SetFrameStrata("FULLSCREEN_DIALOG")
  local bg = menu:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(menu)
  fillColor(bg, 0.08, 0.08, 0.10, 0.96)
  local labels = { "Mark confirmed", "Not here (hide)", "Reset" }
  local keys = { "confirmed", "hidden", "reset" }
  for i, lab in ipairs(labels) do
    local b = CreateFrame("Button", nil, menu)
    b:SetHeight(20)
    b:SetPoint("TOPLEFT", menu, "TOPLEFT", 2, -2 - (i - 1) * 20)
    b:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -2, -2 - (i - 1) * 20)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", 4, 0)
    fs:SetText(lab)
    b:SetScript("OnClick", function()
      local key = menu.fpnKey
      if key and ns.Prof_SetMark then
        if keys[i] == "reset" then
          ns.Prof_SetMark(key, nil)
        else
          ns.Prof_SetMark(key, keys[i])
        end
      end
      hideMenu()
      if UI.Paint then
        UI.Paint()
      end
    end)
  end
  menu:Hide()
  menu:EnableMouse(true)
  widgets.menu = menu
  return menu
end

function UI.ShowRowMenu(anchor, key)
  if not key then
    return
  end
  hideMenu()
  local menu = ensureMenu()
  menu.fpnKey = key
  -- 0.3.49: recipe rows also offer Whisper / Party / Guild on this same menu.
  if not menu.fpnShare then
    menu.fpnShare = {}
    for i = 1, 3 do
      local b = CreateFrame("Button", nil, menu)
      b:SetHeight(20)
      local fs = b:CreateFontString(nil, "OVERLAY")
      fontObject(fs, "GameFontHighlightSmall")
      fs:SetPoint("LEFT", 4, 0)
      b.fpnLabel = fs
      menu.fpnShare[i] = b
    end
  end
  local itemId = anchor and anchor.fpnItem
  local shareN = 0
  if itemId and ns.ItemShare_PaintButtons then
    shareN = ns.ItemShare_PaintButtons(menu.fpnShare, itemId) or 0
    for i = 1, shareN do
      local b = menu.fpnShare[i]
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", menu, "TOPLEFT", 2, -2 - (3 + i - 1) * 20)
      b:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -2, -2 - (3 + i - 1) * 20)
    end
  else
    for i = 1, #menu.fpnShare do menu.fpnShare[i]:Hide() end
  end
  menu:SetHeight(66 + (shareN > 0 and shareN * 20 or 0))
  menu:ClearAllPoints()
  if anchor then
    menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  else
    menu:SetPoint("CENTER", panel, "CENTER", 0, 0)
  end
  menu:Show()
  if ns.RaiseMenu then ns.RaiseMenu(menu) end
end

local function makeChip(parent, text, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(18)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  b.fpnBg = bg
  local fs = b:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontNormalSmall")
  fs:SetPoint("LEFT", b, "LEFT", 3, 0) -- 0.3.48: a width (the chip), one line
  fs:SetPoint("RIGHT", b, "RIGHT", -3, 0)
  fs:SetJustifyH("CENTER")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  fs:SetText(text)
  b.fpnLabel = fs
  b:SetScript("OnClick", onClick)
  return b
end

local function paintChip(b, on)
  if not b or not b.fpnBg then
    return
  end
  if on then
    fillColor(b.fpnBg, 0.40, 0.32, 0.10, 1)
    if b.fpnLabel and b.fpnLabel.SetTextColor then
      b.fpnLabel:SetTextColor(1, 1, 1)
    end
  else
    fillColor(b.fpnBg, 0.18, 0.16, 0.10, 1)
    if b.fpnLabel and b.fpnLabel.SetTextColor then
      b.fpnLabel:SetTextColor(1, 0.82, 0)
    end
  end
end

-- 0.3.49 (Tim t6895u): a visible, draggable scroll bar like the other tabs.
-- Range prefers the child's height so the bar works before OnScrollRangeChanged.
local function scrollRange(scroll, child)
  local r
  if scroll and scroll.GetVerticalScrollRange then
    r = tonumber(scroll:GetVerticalScrollRange())
  end
  if (not r or r <= 0) and child and child.GetHeight and scroll and scroll.GetHeight then
    r = math.max(0, (tonumber(child:GetHeight()) or 0) - (tonumber(scroll:GetHeight()) or 0))
  end
  return r or 0
end

local function syncScrollBar(scroll, slider, child)
  if not scroll or not slider then
    return
  end
  local maxV = scrollRange(scroll, child)
  local cur = 0
  if scroll.GetVerticalScroll then
    cur = tonumber(scroll:GetVerticalScroll()) or 0
  end
  if cur < 0 then
    cur = 0
  end
  if cur > maxV then
    cur = maxV
  end
  slider.fpnSetting = true
  if slider.SetMinMaxValues then
    slider:SetMinMaxValues(0, maxV)
  end
  if slider.SetValue then
    slider:SetValue(cur)
  end
  if scroll.SetVerticalScroll then
    scroll:SetVerticalScroll(cur)
  end
  slider.fpnSetting = nil
  if maxV > 0 then
    slider:Show()
  else
    slider:Hide()
  end
end

local function placeScrollBar(slider, owner)
  if not slider or not owner then
    return
  end
  local g = ns.LAYOUT_SCROLL_GUTTER or 22
  local tw = ns.LAYOUT_SCROLL_TRACK_W or 16
  local bh = ns.LAYOUT_SCROLL_BTN_H or 16
  local inset = -math.floor(((g - tw) / 2) + 0.5)
  slider:ClearAllPoints()
  slider:SetPoint("TOPRIGHT", owner, "TOPRIGHT", inset, -bh)
  slider:SetPoint("BOTTOMRIGHT", owner, "BOTTOMRIGHT", inset, bh)
end

local function makeScrollBar(parent, name, scroll, child, step)
  local slider = CreateFrame("Slider", name, parent, "UIPanelScrollBarTemplate")
  slider:SetWidth(ns.LAYOUT_SCROLL_TRACK_W or 16)
  -- 0.19.8: attach the custom handler before SetMinMaxValues. These bars are
  -- parented to a ScrollFrame today; the order still matches the other tabs.
  slider:SetScript("OnValueChanged", function(self, value)
    if self.fpnSetting then
      return
    end
    if scroll.SetVerticalScroll then
      scroll:SetVerticalScroll(tonumber(value) or 0)
    end
  end)
  if slider.SetMinMaxValues then
    slider:SetMinMaxValues(0, 0)
  end
  if slider.SetValueStep then
    slider:SetValueStep(1)
  end
  if slider.SetObeyStepOnDrag then
    slider:SetObeyStepOnDrag(true)
  end
  slider:Hide()
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(self, delta)
    local maxV = scrollRange(self, child)
    local cur = (self.GetVerticalScroll and self:GetVerticalScroll()) or 0
    cur = cur - (delta or 0) * (step or 24)
    if cur < 0 then
      cur = 0
    end
    if cur > maxV then
      cur = maxV
    end
    if self.SetVerticalScroll then
      self:SetVerticalScroll(cur)
    end
    syncScrollBar(self, slider, child)
  end)
  scroll:SetScript("OnScrollRangeChanged", function()
    syncScrollBar(scroll, slider, child)
  end)
  return slider
end


local function BuildPanel()
  if panel then
    return panel
  end
  local win = api and api.win
  if not win then
    return nil
  end
  panel = CreateFrame("Frame", PANEL_NAME, win)
  panel:Hide()
  local bg = panel:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(panel)
  fillColor(bg, 0.06, 0.06, 0.08, 0.92) -- 0.3.47: was 0.4, the note showed through (Tim t6841u)

  -- Faction label + chips
  local facL = panel:CreateFontString(nil, "OVERLAY")
  fontObject(facL, "GameFontNormalSmall")
  if facL.SetWordWrap then facL:SetWordWrap(false) end -- 0.3.48: one line (it is also the tab's text ruler)
  facL:SetText(UI.FACTION_LABEL)
  widgets.facLabel = facL
  widgets.facChips = {}
  for _, key in ipairs({ "auto", "alliance", "horde" }) do
    local lab = (key == "auto" and "Auto") or (key == "alliance" and "Alliance") or "Horde"
    local b = makeChip(panel, lab, function()
      if ns.Prof_SetFaction then
        ns.Prof_SetFaction(key)
      end
      UI.Paint()
    end)
    b._key = key
    widgets.facChips[#widgets.facChips + 1] = b
  end

  -- Search (never auto-focus)
  local box = CreateFrame("EditBox", "ForeverPriceNotesProfSearch", panel)
  box:SetHeight(18)
  box:SetAutoFocus(false)
  if box.SetFontObject then
    pcall(box.SetFontObject, box, "GameFontHighlightSmall")
  end
  box:SetScript("OnTextChanged", function(self)
    local text = self:GetText() or ""
    if ns.Prof_SetSearch then
      ns.Prof_SetSearch(text)
    end
    UI.Paint()
  end)
  box:SetScript("OnEscapePressed", function(self)
    if self.ClearFocus then
      self:ClearFocus()
    end
  end)
  box:SetScript("OnEnterPressed", function(self)
    if self.ClearFocus then
      self:ClearFocus()
    end
  end)
  widgets.search = box

  widgets.filterChips = {}
  local function setFilter(which)
    local db = ns.Prof_EnsureDB and ns.Prof_EnsureDB()
    if type(db) == "table" then
      if which == "Unconfirmed" then
        db.profFilterUnconfirmed = not db.profFilterUnconfirmed
      elseif which == "Learned" then
        db.profFilterLearned = not db.profFilterLearned
      else
        db.profFilterUnconfirmed = false
        db.profFilterLearned = false
      end
    end
    UI.Paint()
  end
  for _, lab in ipairs(UI.FILTER_CHIPS) do
    local b = makeChip(panel, lab, function()
      setFilter(lab)
    end)
    b._lab = lab
    widgets.filterChips[#widgets.filterChips + 1] = b
  end

  -- 0.3.42: cooking role filter. Left-click next role, right-click back.
  widgets.roleChip = makeChip(panel, "Role: Any", function(_, button)
    if ns.Prof_StepRole then
      ns.Prof_StepRole(button == "RightButton" and -1 or 1)
    end
    UI.Paint()
  end)
  widgets.roleChip:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  widgets.roleChip:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Cooking role: " .. (ns.Prof_RoleLabel and ns.Prof_RoleLabel(ns.Prof_Role()) or "Any"))
    GameTooltip:AddLine("Left-click: next role. Right-click: back.", 0.9, 0.9, 0.9, true)
    GameTooltip:AddLine("Tags come only from each food's buff text (Wowhead Forever tooltip, else the Forever client spell text). A buff that fits several roles is listed under each.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  widgets.roleChip:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)


  -- Profession rail
  widgets.railBtns = {}
  widgets.railScroll = CreateFrame("ScrollFrame", "ForeverPriceNotesProfRail", panel)
  widgets.railChild = CreateFrame("Frame", nil, widgets.railScroll)
  widgets.railScroll:SetScrollChild(widgets.railChild)
  -- 0.3.49: visible, draggable bar; wheel still moves the list.
  widgets.railSlider = makeScrollBar(widgets.railScroll, "ForeverPriceNotesProfRailSlider", widgets.railScroll, widgets.railChild, 20)

  -- List
  widgets.listScroll = CreateFrame("ScrollFrame", "ForeverPriceNotesProfList", panel)
  widgets.listChild = CreateFrame("Frame", nil, widgets.listScroll)
  widgets.listScroll:SetScrollChild(widgets.listChild)
  -- 0.3.49: visible, draggable bar; wheel still moves the list.
  widgets.listSlider = makeScrollBar(widgets.listScroll, "ForeverPriceNotesProfListSlider", widgets.listScroll, widgets.listChild, 1)
  if widgets.listSlider.SetValueStep then widgets.listSlider:SetValueStep(1) end
  widgets.listSlider.scrollStep = 1
  widgets.listOffset = 0
  widgets.expanded = {}
  -- Entry steps, not pixels. The range is reclamped in Paint from the real list height.
  widgets.listSlider:SetScript("OnValueChanged", function(self, value)
    if widgets.listBarLock then return end
    local v = math.floor((tonumber(value) or 0) + 0.5)
    if v < 0 then v = 0 end
    if v ~= (widgets.listOffset or 0) then
      widgets.listOffset = v
      UI.Paint()
    end
  end)
  widgets.listScroll:SetScript("OnMouseWheel", function(_, delta)
    widgets.listOffset = (widgets.listOffset or 0) - (tonumber(delta) or 0)
    UI.Paint()
  end)
  widgets.listScroll:SetScript("OnScrollRangeChanged", nil)
  widgets.listRows = {}
  widgets.itemEv = CreateFrame("Frame", nil, panel)
  widgets.itemEv:SetScript("OnEvent", function(_, event)
    UI.OnItemEvent(event, shown == true)
  end)
  panel:SetScript("OnSizeChanged", function()
    if widgets.layoutBusy or not shown then return end
    UI.Layout()
  end)
  panel:SetScript("OnHide", function()
    local box = widgets.search
    if box and box.HasFocus and box:HasFocus() then box:ClearFocus() end
  end)

  widgets.status = panel:CreateFontString(nil, "OVERLAY")
  fontObject(widgets.status, "GameFontHighlightSmall")
  widgets.status:SetJustifyH("LEFT")
  widgets.status:SetJustifyV("TOP")
  if widgets.status.SetWordWrap then
    widgets.status:SetWordWrap(true)
  end

  widgets.showMap = makeChip(panel, "Show on map", function()
    if selectedTrainer and ns.Prof_ShowTrainerOnMap then
      local ok = ns.Prof_ShowTrainerOnMap(selectedTrainer)
      if not ok and api and api.say then
        api.say("That trainer has no map pin.")
      end
    elseif api and api.say then
      api.say("Select a trainer first, then Show on map.")
    end
  end)

  return panel
end

local function acquireRow(i)
  local r = widgets.listRows[i]
  if r then
    return r
  end
  local b = CreateFrame("Button", nil, widgets.listChild)
  b:SetHeight(UI.LINE_H)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  local chev = CreateFrame("Button", nil, b)
  chev:SetSize(14, UI.LINE_H)
  chev:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
  local chevFs = chev:CreateFontString(nil, "OVERLAY")
  fontObject(chevFs, "GameFontNormalSmall")
  chevFs:SetAllPoints(chev)
  chevFs:SetJustifyH("CENTER")
  if chevFs.SetWordWrap then chevFs:SetWordWrap(false) end
  chev.fpnFs = chevFs
  chev:SetScript("OnClick", function(self)
    local key = self:GetParent() and self:GetParent().fpnKey
    if not key then return end
    widgets.expanded = widgets.expanded or {}
    widgets.expanded[key] = not widgets.expanded[key]
    UI.Paint()
  end)
  chev:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local open = widgets.expanded and widgets.expanded[self:GetParent() and self:GetParent().fpnKey]
    GameTooltip:SetText(open and "Hide crafting mats" or "Show crafting mats")
    GameTooltip:Show()
  end)
  chev:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  chev:Hide()
  b.fpnChev = chev
  -- 0.3.48 (Claude review 0.3.47 finding 1, Tim's photo t6841u: "... on the Apprentice rank spell. (u" cut at the
  -- right edge): the tag is placed first; the row text runs from the left edge to the tag's left edge, one line,
  -- and the client ends a long line with "...". The full text is in the row's tooltip (fpnTip).
  local tag = b:CreateFontString(nil, "OVERLAY")
  fontObject(tag, "GameFontNormalSmall")
  tag:SetPoint("RIGHT", -2, 0)
  if tag.SetWordWrap then tag:SetWordWrap(false) end
  if tag.SetTextColor then
    tag:SetTextColor(1, 0.75, 0.2)
  end
  b.fpnTag = tag
  local fs = b:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontHighlightSmall")
  fs:SetPoint("LEFT", 2, 0)
  fs:SetPoint("RIGHT", tag, "LEFT", -6, 0)
  fs:SetJustifyH("LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  if fs.SetMaxLines then fs:SetMaxLines(1) end
  b.fpnFs = fs
  b:SetScript("OnClick", function(self, button)
    hideMenu()
    if self.fpnKind == "trainer" then
      selectedTrainer = self.fpnRow
    end
    if button == "RightButton" then
      if self.fpnKey then
        UI.ShowRowMenu(self, self.fpnKey)
      elseif self.fpnItem and ns.ItemShare_OnRowClick then
        ns.ItemShare_OnRowClick(self, button, self.fpnItem)
      end
    elseif self.fpnKind == "tier" and self.fpnTierId then
      collapsed[self.fpnTierId] = not collapsed[self.fpnTierId]
      UI.Paint()
    elseif self.fpnKind == "trainer" then
      UI.Paint()
    end
  end)
  b:SetScript("OnEnter", function(self)
    if not GameTooltip or not self.fpnTip then
      return
    end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(self.fpnTip)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function()
    if GameTooltip then
      GameTooltip:Hide()
    end
  end)
  widgets.listRows[i] = b
  return b
end

local function rowText(kind, payload, profId)
  if kind == "tier" then
    local mark = collapsed[payload.id] and "+" or "-"
    return mark .. "  " .. (payload.name or "") .. "  " .. (payload.skill or "")
  end
  if kind == "rule" then
    local t = payload.t or ""
    if payload.c == 1 then
      t = t .. "  (unconfirmed)"
    elseif payload.ok ~= 1 then
      t = t .. "  (unconfirmed)"
    end
    return "  " .. t
  end
  if kind == "trainer" then
    local r = payload
    local fac = r.f or ""
    if fac == "A" then
      fac = "Alliance"
    elseif fac == "H" then
      fac = "Horde"
    elseif fac == "AH" then
      fac = "Both"
    else
      fac = ""
    end
    local xy = ""
    if r.x and r.y then
      xy = string.format("  %.1f, %.1f", r.x, r.y)
    end
    return (r.n or "Trainer") .. "  " .. (r.z or "") .. xy .. (fac ~= "" and ("  " .. fac) or "")
  end
  if kind == "spec" then
    return "  " .. (payload.n or "") .. " — " .. (payload.d or "")
  end
  if kind == "recipe" then
    local r = payload
    local sk = r.sk and ("  " .. tostring(r.sk)) or ""
    local roles = ""
    if profId == "cooking" and ns.Prof_RoleNames then
      local names = ns.Prof_RoleNames(r.roles)
      if names then roles = "  [" .. (names ~= "" and names or "no role") .. "]" end
    end
    return (r.n or "") .. sk .. roles .. "  " .. (ns.Prof_LearnText and ns.Prof_LearnText(profId, r) or "")
  end
  if kind == "head" then
    return payload
  end
  return ""
end

function UI.FillMats(row, mats, open)
  if not row then return end
  local lines = row.fpnMats
  if not open then
    if lines then
      for i = 1, #lines do if lines[i].Hide then lines[i]:Hide() end end
    end
    return
  end
  local M = ns.ProfMats
  local n = (type(mats) == "table" and #mats > 0) and #mats or 1
  row.fpnMats = lines or {}
  lines = row.fpnMats
  for i = 1, n do
    local line = lines[i]
    if not line then
      line = CreateFrame("Frame", nil, row)
      line:SetHeight(UI.MAT_H)
      local icon = line:CreateTexture(nil, "ARTWORK")
      icon:SetSize(12, 12)
      icon:SetPoint("LEFT", 16, 0)
      local bag = line:CreateFontString(nil, "OVERLAY")
      fontObject(bag, "GameFontHighlightSmall")
      bag:SetPoint("RIGHT", -4, 0)
      bag:SetJustifyH("RIGHT")
      if bag.SetWordWrap then bag:SetWordWrap(false) end
      local fs = line:CreateFontString(nil, "OVERLAY")
      fontObject(fs, "GameFontHighlightSmall")
      fs:SetPoint("LEFT", 16, 0)
      fs:SetPoint("RIGHT", bag, "LEFT", -4, 0)
      fs:SetJustifyH("LEFT")
      if fs.SetWordWrap then fs:SetWordWrap(false) end
      line.icon, line.text, line.bag = icon, fs, bag
      lines[i] = line
    end
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", row, "TOPLEFT", 0, -(UI.LINE_H + (i - 1) * UI.MAT_H))
    line:SetPoint("TOPRIGHT", row, "TOPRIGHT", 0, -(UI.LINE_H + (i - 1) * UI.MAT_H))
    local mat = type(mats) == "table" and mats[i] or nil
    local iconShown = false
    local tip = M and M.MissingLine and M.MissingLine() or "Mats: not known yet"
    if not mat then
      if line.icon.Hide then line.icon:Hide() end
      line.bag:SetText("")
      line.text:SetText(tip)
    else
      local name = mat.name
      if (type(name) ~= "string" or name == "") and M and M.ItemName then name = M.ItemName(mat.id) end
      line.text:SetText(M and M.MatText(mat, name) or "")
      local iconId = M and M.ItemIcon and M.ItemIcon(mat.id) or nil
      if iconId and line.icon.SetTexture then
        line.icon:SetTexture(iconId)
        line.icon:Show()
        iconShown = true
      elseif line.icon.Hide then
        line.icon:Hide()
      end
      local have = M and M.BagCount and M.BagCount(mat.id) or nil
      local label, enough
      if M and M.BagLabel then label, enough = M.BagLabel(mat.count or mat.qty, have) end
      if label then
        line.bag:SetText(label)
        if line.bag.SetTextColor then
          if enough then line.bag:SetTextColor(0.25, 0.95, 0.35) else line.bag:SetTextColor(1, 0.28, 0.22) end
        end
      else
        line.bag:SetText("")
      end
      tip = M and M.MatTip and M.MatTip(mat, name, have) or line.text:GetText()
    end
    local left = M and M.MatTextLeft and M.MatTextLeft(iconShown) or (iconShown and 32 or 16)
    line.text:ClearAllPoints()
    line.text:SetPoint("LEFT", left, 0)
    line.text:SetPoint("RIGHT", line.bag, "LEFT", -4, 0)
    line.fpnTip = tip
    if not line.fpnTipHooked then
      line.fpnTipHooked = true
      line:EnableMouse(true)
      line:SetScript("OnEnter", function(self)
        if not GameTooltip or not self.fpnTip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(self.fpnTip)
        GameTooltip:Show()
      end)
      line:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
      end)
      line:SetScript("OnMouseUp", function(self, button)
        local ownerRow = self.GetParent and self:GetParent()
        if ns.ProfMats and ns.ProfMats.ForwardRightClick then
          ns.ProfMats.ForwardRightClick(button, function(which)
            if ownerRow and ownerRow.Click then ownerRow:Click(which)
            elseif ownerRow and ownerRow.GetScript and ownerRow:GetScript("OnClick") then
              ownerRow:GetScript("OnClick")(ownerRow, which)
            end
          end)
        end
      end)
    end
    line:Show()
  end
  for i = n + 1, #lines do if lines[i].Hide then lines[i]:Hide() end end
end

-- One trailing repaint for a burst of GET_ITEM_INFO_RECEIVED. Paint only
-- asks the client about rows that are on screen.
-- Combat end reloads mats only when a mats toggle is still on. The saved
-- db is required: a missing db would look like both toggles are on.
function UI.OnItemEvent(event, isShown)
  if isShown == nil then isShown = shown == true end
  if event == "PLAYER_REGEN_ENABLED" and ns.ProfMats and ns.ProfMats.RefreshIfShown then
    local db = ns.Prof_EnsureDB and ns.Prof_EnsureDB()
    ns.ProfMats.RefreshIfShown(isShown == true, db)
  end
  if event == "GET_ITEM_INFO_RECEIVED" or event == "PLAYER_REGEN_ENABLED" or event == "BAG_UPDATE_DELAYED" then
    UI.QueueItemRepaint()
  end
end

function UI.PanelVisible()
  if not shown then return false end
  if panel and type(panel.IsVisible) == "function" then
    local ok, vis = pcall(panel.IsVisible, panel)
    if not ok or vis ~= true then return false end
  end
  return true
end

function UI.QueueItemRepaint()
  if not UI.PanelVisible() or not ns.ProfMats or not ns.ProfMats.ShouldRepaintItems then return end
  local now = 0
  if type(GetTime) == "function" then
    local ok, t = pcall(GetTime)
    if ok and tonumber(t) then now = tonumber(t) end
  end
  local allow, at, wait = ns.ProfMats.ShouldRepaintItems(now, widgets.itemAt or -100000, 0.1)
  local function go()
    widgets.itemTrail = false
    if not UI.PanelVisible() then return end
    local stamp = now
    if type(GetTime) == "function" then
      local ok, t = pcall(GetTime)
      if ok and tonumber(t) then stamp = tonumber(t) end
    end
    widgets.itemAt = stamp
    UI.Paint()
  end
  if not allow then
    if widgets.itemTrail then return end
    widgets.itemTrail = true
    if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
      if pcall(C_Timer.After, wait or 0, go) then return end
    end
    go()
    return
  end
  widgets.itemAt = at
  UI.Paint()
end

function UI.Paint()
  if not panel then
    return
  end
  ns.Prof_EnsureDB()
  if ns.Prof_BindLearnedEvents then
    ns.Prof_BindLearnedEvents()
  end
  local profs = ns.Prof_Professions and ns.Prof_Professions() or {}
  local selected = ns.Prof_Selected and ns.Prof_Selected() or "alchemy"
  local fac = ns.Prof_Faction and ns.Prof_Faction() or "auto"
  local db = ns.Prof_EnsureDB and ns.Prof_EnsureDB()
  local onlyUnc = db and db.profFilterUnconfirmed == true
  local onlyLearned = db and db.profFilterLearned == true

  -- rail
  local railH = math.max(20, #profs * UI.LINE_H)
  widgets.railChild:SetHeight(railH)
  widgets.railChild:SetWidth(widgets.railScroll:GetWidth() or 100)
  for i = 1, math.max(#profs, #widgets.railBtns) do
    local b = widgets.railBtns[i]
    if i > #profs then
      if b then
        b:Hide()
      end
    else
      if not b then
        b = CreateFrame("Button", nil, widgets.railChild)
        b:SetHeight(UI.LINE_H)
        local fs = b:CreateFontString(nil, "OVERLAY")
        fontObject(fs, "GameFontNormalSmall")
        fs:SetPoint("LEFT", 4, 0)
        fs:SetPoint("RIGHT", -2, 0) -- 0.3.48: a width, one line
        fs:SetJustifyH("LEFT")
        if fs.SetWordWrap then fs:SetWordWrap(false) end
        b.fpnFs = fs
        b:SetScript("OnClick", function(self)
          if ns.Prof_SetSelected then
            ns.Prof_SetSelected(self._id)
          end
          selectedTrainer = nil
          UI.Paint()
        end)
        widgets.railBtns[i] = b
      end
      local p = profs[i]
      b._id = p.id
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", widgets.railChild, "TOPLEFT", 0, -(i - 1) * UI.LINE_H)
      b:SetPoint("TOPRIGHT", widgets.railChild, "TOPRIGHT", 0, -(i - 1) * UI.LINE_H)
      b.fpnFs:SetText(p.name or p.id)
      if p.id == selected then
        if b.fpnFs.SetTextColor then
          b.fpnFs:SetTextColor(1, 1, 1)
        end
      else
        if b.fpnFs.SetTextColor then
          b.fpnFs:SetTextColor(1, 0.82, 0)
        end
      end
      b:Show()
    end
  end

  for _, b in ipairs(widgets.facChips) do
    paintChip(b, b._key == fac)
  end
  for _, b in ipairs(widgets.filterChips) do
    local on = (b._lab == "All" and not onlyUnc and not onlyLearned)
      or (b._lab == "Unconfirmed" and onlyUnc)
      or (b._lab == "Learned" and onlyLearned)
    paintChip(b, on)
  end

  -- Build list: tiers, rules, trainers in that tier, specs under Artisan, then recipes
  local entries = {}
  local tiers = ns.Prof_Tiers and ns.Prof_Tiers(selected) or {}
  local trainers = ns.Prof_Trainers and ns.Prof_Trainers(selected, { onlyUnconfirmed = onlyUnc }) or {}
  local function inTier(row, tid)
    if type(row.ranks) ~= "table" then
      return tid == "apprentice"
    end
    for i = 1, #row.ranks do
      if row.ranks[i] == tid then
        return true
      end
    end
    return false
  end
  for _, tier in ipairs(tiers) do
    entries[#entries + 1] = { kind = "tier", payload = tier, tierId = tier.id }
    if not collapsed[tier.id] then
      for _, rule in ipairs(tier.rules or {}) do
        entries[#entries + 1] = { kind = "rule", payload = rule }
      end
      for _, tr in ipairs(trainers) do
        if tr.kind ~= "spec" and inTier(tr, tier.id) then
          entries[#entries + 1] = { kind = "trainer", payload = tr }
        end
      end
      if tier.id == "artisan" then
        local specs = ns.Prof_Specs and ns.Prof_Specs(selected) or {}
        if #specs > 0 then
          entries[#entries + 1] = { kind = "head", payload = "Specialization quests" }
        end
        for _, sp in ipairs(specs) do
          entries[#entries + 1] = { kind = "spec", payload = sp }
        end
        for _, tr in ipairs(trainers) do
          if tr.kind == "spec" then
            entries[#entries + 1] = { kind = "trainer", payload = tr }
          end
        end
      end
    end
  end
  entries[#entries + 1] = { kind = "head", payload = "Patterns you can buy or farm" }
  local role = (selected == "cooking" and ns.Prof_Role) and ns.Prof_Role() or "any"
  if widgets.roleChip then
    if selected == "cooking" then
      local lab = "Role: " .. ns.Prof_RoleLabel(role)
      if widgets.roleChip.fpnLabel:GetText() ~= lab then widgets.roleChip.fpnLabel:SetText(lab) end
      paintChip(widgets.roleChip, role ~= "any")
      widgets.roleChip:Show()
    else
      widgets.roleChip:Hide()
    end
  end
  local recipes = ns.Prof_Recipes and ns.Prof_Recipes(selected, { onlyUnconfirmed = onlyUnc, onlyLearned = onlyLearned, role = role }) or {}
  local showMats = ns.ProfMats and ns.ProfMats.ShowMats(db) or false
  local showTip = ns.ProfMats and ns.ProfMats.ShowMatsTip(db) or false
  for _, rec in ipairs(recipes) do
    local e = { kind = "recipe", payload = rec }
    if ns.ProfMats and (showMats or showTip) then
      local idx = ns.Prof_RowIndex and ns.Prof_RowIndex(selected, rec) or nil
      local mats, src = ns.ProfMats.Resolve(selected, idx, rec.n, rec.it)
      e.mats, e.matSrc, e.conflict = mats, src, ns.ProfMats.IsConflict(selected, idx)
    end
    entries[#entries + 1] = e
  end

  if widgets.listProf ~= selected then
    widgets.listProf = selected
    widgets.listOffset = 0
  end
  widgets.expanded = widgets.expanded or {}
  local heights = {}
  for i = 1, #entries do
    local e = entries[i]
    local open = false
    if showMats and e.kind == "recipe" then
      local key = ns.Prof_RecipeKey and ns.Prof_RecipeKey(selected, e.payload) or nil
      e.key = key
      open = key and widgets.expanded[key] and true or false
    end
    e.open = open
    local nMats = type(e.mats) == "table" and #e.mats or 0
    if ns.ProfMats and ns.ProfMats.RowHeight then
      heights[i] = ns.ProfMats.RowHeight(open, nMats, showMats and e.kind == "recipe")
    else
      heights[i] = UI.LINE_H
    end
  end
  local viewH = 120
  if widgets.listScroll and widgets.listScroll.GetHeight then
    local okH, h = pcall(widgets.listScroll.GetHeight, widgets.listScroll)
    h = okH and tonumber(h) or nil
    if h and h > 1 then viewH = h end
  end
  local viewW = 200
  if widgets.listScroll and widgets.listScroll.GetWidth then
    local okW, w = pcall(widgets.listScroll.GetWidth, widgets.listScroll)
    w = okW and tonumber(w) or nil
    if w and w > 40 then viewW = w end
  end
  local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
  local contentW = math.max(40, viewW - gutter)
  widgets.listChild:SetWidth(contentW)
  local offset, maxOff, visible = 0, 0, #entries
  if ns.ProfMats and ns.ProfMats.ListWindow then
    offset, maxOff, visible = ns.ProfMats.ListWindow(heights, viewH, widgets.listOffset or 0)
  end
  widgets.listOffset, widgets.listMax, widgets.listVisible = offset, maxOff, visible
  local pool = ns.ProfMats and ns.ProfMats.PoolNeed(#widgets.listRows, visible) or visible
  for i = #widgets.listRows + 1, pool do acquireRow(i) end
  local usedH, y = 0, 0
  for i = 1, visible do
    usedH = usedH + (heights[offset + i] or UI.LINE_H)
  end
  widgets.listChild:SetHeight(math.max(1, usedH))
  for i = 1, math.max(visible, #widgets.listRows) do
    local e = (i <= visible) and entries[offset + i] or nil
    if not e then
      if widgets.listRows[i] then widgets.listRows[i]:Hide() end
    else
      local b = acquireRow(i)
      local rh = heights[offset + i] or UI.LINE_H
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", widgets.listChild, "TOPLEFT", 0, -y)
      b:SetPoint("TOPRIGHT", widgets.listChild, "TOPRIGHT", 0, -y)
      b:SetHeight(rh)
      y = y + rh
      b.fpnKind = e.kind
      b.fpnRow = e.payload
      b.fpnTierId = e.tierId
      b.fpnKey = e.key
      b.fpnItem = nil
      local text = rowText(e.kind, e.payload, selected)
      local tag = ""
      local tip = text
      if e.kind == "trainer" then
        local key = ns.Prof_TrainerKey and ns.Prof_TrainerKey(selected, e.payload)
        b.fpnKey = key
        local catalogOk = e.payload.ok == 1
        local playerOk = key and ns.Prof_IsPlayerConfirmed and ns.Prof_IsPlayerConfirmed(key)
        if not catalogOk and not playerOk then
          tag = "Unconfirmed"
        elseif playerOk and not catalogOk then
          tag = "Marked"
        end
        tip = (e.payload.n or "") .. " — " .. (e.payload.job or "trainer") .. "\n" .. (e.payload.z or "")
        if e.payload.src then
          tip = tip .. "\nSources: " .. e.payload.src
        end
        tip = tip .. "\nRight-click: Mark confirmed / Not here (hide) / Reset"
      elseif e.kind == "recipe" then
        local key = ns.Prof_RecipeKey and ns.Prof_RecipeKey(selected, e.payload)
        b.fpnKey = key
        b.fpnItem = e.payload and e.payload.it or nil
        local catalogOk = e.payload.ok == 1
        local playerOk = key and ns.Prof_IsPlayerConfirmed and ns.Prof_IsPlayerConfirmed(key)
        if not catalogOk and not playerOk then
          tag = "Unconfirmed"
        elseif playerOk and not catalogOk then
          tag = "Marked"
        end
        if ns.Prof_IsLearned and ns.Prof_IsLearned(e.payload.n) then
          if tag == "" then
            tag = "Learned"
          else
            tag = tag .. "  Learned"
          end
        end
        local mark = ns.ProfMats and ns.ProfMats.RowMark(e.matSrc, e.conflict) or nil
        if mark then
          if tag == "" then tag = mark else tag = tag .. "  " .. mark end
        end
        tip = (e.payload.n or "") .. "\n" .. (ns.Prof_LearnText and ns.Prof_LearnText(selected, e.payload) or "")
        if showTip and ns.ProfMats then
          tip = tip .. "\n" .. ns.ProfMats.MatsLine(e.mats, ns.ProfMats.ItemName)
        end
        if selected == "cooking" and type(e.payload.roles) == "string" then
          local names = ns.Prof_RoleNames(e.payload.roles)
          tip = tip .. "\nBuff: " .. ((e.payload.buff and e.payload.buff ~= "") and e.payload.buff or "none in its text")
            .. "\nRoles: " .. (names ~= "" and names or "none (its buff text names no role stat)")
        end
        if e.payload.src then
          tip = tip .. "\nSources: " .. e.payload.src
        end
        local hint = ns.ProfMats and ns.ProfMats.RecipeClickHint and ns.ProfMats.RecipeClickHint(b.fpnItem)
        tip = tip .. "\n" .. (hint or "Right-click: Mark confirmed / Not here (hide) / Reset")
      elseif e.kind == "spec" then
        if e.payload.ok ~= 1 then
          tag = "Unconfirmed"
        end
        tip = (e.payload.n or "") .. "\n" .. (e.payload.d or "")
      elseif e.kind == "rule" then
        tip = e.payload.t or ""
      end
      -- 0.3.48: the tooltip always carries the full row text (the row itself may end in "...")
      local full = (text or ""):gsub("^%s+", "")
      if full ~= "" and not (tip or ""):find(full, 1, true) then
        tip = full .. ((tip and tip ~= "") and ("\n" .. tip) or "")
      end
      b.fpnFs:ClearAllPoints()
      b.fpnTag:ClearAllPoints()
      b.fpnTag:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -1)
      local left = 2
      if b.fpnChev then
        if showMats and e.kind == "recipe" then
          b.fpnChev:Show()
          if b.fpnChev.fpnFs then b.fpnChev.fpnFs:SetText(e.open and "-" or "+") end
          left = 16
        else
          b.fpnChev:Hide()
        end
      end
      b.fpnFs:SetPoint("TOPLEFT", b, "TOPLEFT", left, -1)
      b.fpnFs:SetPoint("RIGHT", b.fpnTag, "LEFT", -6, 0)
      if b.fpnFs.SetWordWrap then b.fpnFs:SetWordWrap(false) end
      if b.fpnTag.SetWordWrap then b.fpnTag:SetWordWrap(false) end
      b.fpnFs:SetText(text)
      b.fpnTag:SetText(tag)
      b.fpnTip = tip
      if UI.FillMats then UI.FillMats(b, e.mats, showMats and e.open) end
      if e.kind == "trainer" and selectedTrainer and selectedTrainer.n == (e.payload.n or "") and selectedTrainer.id == e.payload.id then
        if b.fpnFs.SetTextColor then
          b.fpnFs:SetTextColor(1, 1, 0.6)
        end
      elseif e.kind == "tier" or e.kind == "head" then
        if b.fpnFs.SetTextColor then
          b.fpnFs:SetTextColor(1, 0.82, 0)
        end
      else
        if b.fpnFs.SetTextColor then
          b.fpnFs:SetTextColor(0.95, 0.95, 0.92)
        end
      end
      b:Show()
    end
  end

  local c = ns.Prof_Counts and ns.Prof_Counts(selected) or {}
  local name = selected
  for _, p in ipairs(profs) do
    if p.id == selected then
      name = p.name
    end
  end
  local status = string.format(
    "%s: %d %s (%d Wowhead-confirmed, %d unconfirmed). %d %s (%d Wowhead-confirmed, %d unconfirmed). Confirmed means Wowhead Forever plus one other Forever source.",
    name or "Profession",
    c.trainers or 0, (c.trainers or 0) == 1 and "trainer" or "trainers", c.trainersConfirmed or 0, c.trainersUnconfirmed or 0,
    c.recipes or 0, (c.recipes or 0) == 1 and "pattern" or "patterns", c.recipesConfirmed or 0, c.recipesUnconfirmed or 0
  )
  if selected == "cooking" and role ~= "any" then
    status = string.format("Role %s: %d of %d cooking patterns (tags from each food's buff text). ", ns.Prof_RoleLabel(role), #recipes,
      (ns.Prof_RoleCounts and ns.Prof_RoleCounts("cooking").total) or 0) .. status
  end
  if ns.Prof_LoadError and ns.Prof_LoadError() and (c.trainers or 0) == 0 then
    status = ns.Prof_LoadError()
  end
  widgets.status:SetText(status)
  syncScrollBar(widgets.railScroll, widgets.railSlider, widgets.railChild)
  if widgets.listSlider and widgets.listSlider.SetMinMaxValues then
    widgets.listBarLock = true
    widgets.listSlider:SetMinMaxValues(0, widgets.listMax or 0)
    if widgets.listSlider.SetValueStep then widgets.listSlider:SetValueStep(1) end
    if widgets.listSlider.SetValue then widgets.listSlider:SetValue(widgets.listOffset or 0) end
    if (widgets.listMax or 0) > 0 then widgets.listSlider:Show() else widgets.listSlider:Hide() end
    widgets.listBarLock = false
  end
  if widgets.listScroll and widgets.listScroll.SetVerticalScroll then
    pcall(widgets.listScroll.SetVerticalScroll, widgets.listScroll, 0)
  end
end

function UI.Layout()
  if not panel or widgets.layoutBusy then
    return
  end
  widgets.layoutBusy = true
  local w = panel:GetWidth() or 400
  local h = panel:GetHeight() or 300
  local measure = function(t)
    return measureDefault(t)
  end
  -- Prefer live font width when the faction label exists
  if widgets.facLabel and widgets.facLabel.GetStringWidth then
    measure = function(t)
      -- approximate from the already-fonted label
      local fs = widgets.facLabel
      local prev = fs:GetText()
      fs:SetText(t)
      local ok, sw = pcall(fs.GetStringWidth, fs)
      fs:SetText(prev)
      sw = tonumber(sw)
      if ok and sw and sw > 4 then
        return sw
      end
      return measureDefault(t)
    end
  end
  local P = UI.TabPlan(w, h, { measure = measure })
  widgets.facLabel:ClearAllPoints()
  widgets.facLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", P.factionLabel.x, -P.factionLabel.y)
  widgets.facLabel:SetWidth(P.factionLabel.w)
  for i, b in ipairs(widgets.facChips) do
    local r = P.factions[i]
    if r then
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", panel, "TOPLEFT", r.x, -r.y)
      b:SetWidth(r.w)
      b:Show()
    end
  end
  widgets.search:ClearAllPoints()
  widgets.search:SetPoint("TOPLEFT", panel, "TOPLEFT", P.search.x, -P.search.y)
  widgets.search:SetWidth(P.search.w)
  for i, b in ipairs(widgets.filterChips) do
    local r = P.chips[i]
    if r then
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", panel, "TOPLEFT", r.x, -r.y)
      b:SetWidth(r.w)
      b:Show()
    end
  end
  if widgets.roleChip and P.roleChip then
    widgets.roleChip:ClearAllPoints()
    widgets.roleChip:SetPoint("TOPLEFT", panel, "TOPLEFT", P.roleChip.x, -P.roleChip.y)
    widgets.roleChip:SetWidth(P.roleChip.w)
  end
  widgets.railScroll:ClearAllPoints()
  widgets.railScroll:SetPoint("TOPLEFT", panel, "TOPLEFT", P.railBox.x, -P.railBox.y)
  widgets.railScroll:SetWidth(P.railBox.w)
  widgets.railScroll:SetHeight(P.railBox.h)
  widgets.railChild:SetWidth((P.railContent and P.railContent.w) or P.railBox.w)
  placeScrollBar(widgets.railSlider, widgets.railScroll)
  widgets.listScroll:ClearAllPoints()
  widgets.listScroll:SetPoint("TOPLEFT", panel, "TOPLEFT", P.listBox.x, -P.listBox.y)
  widgets.listScroll:SetWidth(P.listBox.w)
  widgets.listScroll:SetHeight(P.listBox.h)
  widgets.listChild:SetWidth((P.listContent and P.listContent.w) or P.listBox.w)
  placeScrollBar(widgets.listSlider, widgets.listScroll)
  widgets.status:ClearAllPoints()
  widgets.status:SetPoint("TOPLEFT", panel, "TOPLEFT", P.status.x, -P.status.y)
  widgets.status:SetWidth(P.status.w)
  widgets.status:SetHeight(P.status.h)
  widgets.showMap:ClearAllPoints()
  widgets.showMap:SetPoint("TOPLEFT", panel, "TOPLEFT", P.actions[1].x, -P.actions[1].y)
  widgets.showMap:SetWidth(P.actions[1].w)
  placeScrollBar(widgets.listSlider, widgets.listScroll)
  local okPaint, paintErr = pcall(UI.Paint)
  widgets.layoutBusy = false
  if not okPaint then error(paintErr, 0) end
end

-- 0.3.49: read-only scroll widgets for the kit (prof_scroll).
function UI.ScrollState()
  return {
    listSlider = widgets.listSlider, railSlider = widgets.railSlider,
    listScroll = widgets.listScroll, railScroll = widgets.railScroll,
    listChild = widgets.listChild, railChild = widgets.railChild,
    offset = widgets.listOffset or 0, maxOffset = widgets.listMax or 0,
    visibleRows = widgets.listVisible or 0, step = 1,
  }
end

-- 0.3.42: read-only state for the kit (cooking_roles) and harness drawings.
function UI.RoleState()
  local rows = {}
  for _, b in ipairs(widgets.listRows or {}) do
    if b:IsShown() and b.fpnKind == "recipe" then
      rows[#rows + 1] = { text = b.fpnFs:GetText(), tip = b.fpnTip, row = b.fpnRow }
    end
  end
  local chip = widgets.roleChip
  return { role = ns.Prof_Role and ns.Prof_Role() or "any", chipShown = chip and chip:IsShown() or false,
    chipText = chip and chip.fpnLabel:GetText() or nil, status = widgets.status and widgets.status:GetText() or nil,
    rows = rows, chip = chip }
end

function ns.Prof_Build(win, pnApi)
  api = pnApi or {}
  api.win = win
  if ns.Prof_SetDBGetter and api.getDB then
    ns.Prof_SetDBGetter(api.getDB)
  end
  ns.Prof_EnsureDB()
  BuildPanel()
  return panel
end

function ns.Prof_IsShown()
  return shown == true
end

-- One combat-end retry for the reagent load. Used when the tab opens in
-- combat and when mats are turned on during combat.
function UI.ArmMatsRetry()
  if not ns.ProfMats or not ns.ProfMats.ArmCombatRetry then return false end
  return ns.ProfMats.ArmCombatRetry(function(event, fn)
    if type(CreateFrame) ~= "function" then return false end
    if not widgets.retryEv then
      widgets.retryEv = CreateFrame("Frame")
      widgets.retryEv:SetScript("OnEvent", function(_, ev)
        if ev ~= "PLAYER_REGEN_ENABLED" then return end
        if widgets.retryEv.UnregisterEvent then widgets.retryEv:UnregisterEvent("PLAYER_REGEN_ENABLED") end
        local fire = widgets.retryFire
        widgets.retryFire = nil
        if fire then fire() end
      end)
    end
    widgets.retryFire = fn
    if widgets.retryEv.RegisterEvent then widgets.retryEv:RegisterEvent(event) end
    return true
  end, function()
    local win = api and api.win
    local open = win and win.IsShown and win:IsShown() and true or false
    ns.ProfMats.RunRetry({ shown = ns.Prof_IsShown() == true, windowOpen = open }, function()
      if ns.ProfMats.Load then ns.ProfMats.Load() end
      if ns.Prof_Load then ns.Prof_Load() end
      if ns.ProfMats.ScanLive then ns.ProfMats.ScanLive() end
    end, function()
      if UI.Paint then UI.Paint() end
    end)
  end)
end

function ns.Prof_SetShown(want)
  want = want == true
  if want == shown then
    if want and api and api.layout then
      api.layout()
    end
    return
  end
  shown = want
  if want then
    if ns.Views_HideOthers then ns.Views_HideOthers("Prof") end -- 0.3.48: one place (Logic.lua)
    -- 0.3.44 (review finding 7): Prof_Load itself refuses LoadAddOn in combat
    -- (it only adopts a table already in memory); the sources below are guarded too.
    if ns.Prof_Load then
      ns.Prof_Load()
    end
    local matsDb = ns.Prof_EnsureDB and ns.Prof_EnsureDB()
    local wantMats = not ns.ProfMats or not ns.ProfMats.WantsData or ns.ProfMats.WantsData(matsDb)
    if wantMats and ns.ProfMats and ns.ProfMats.Load then
      ns.ProfMats.Load()
    end
    if wantMats and ns.ProfMats and ns.ProfMats.ScanLive then
      ns.ProfMats.ScanLive()
    end
    if ns.Prof_LoadSources then
      ns.Prof_LoadSources()
    end
    UI.ArmMatsRetry()
    BuildPanel()
    if panel then
      panel:Show()
    end
    if widgets.itemEv and widgets.itemEv.RegisterEvent then
      widgets.itemEv:RegisterEvent("GET_ITEM_INFO_RECEIVED")
      widgets.itemEv:RegisterEvent("PLAYER_REGEN_ENABLED")
      widgets.itemEv:RegisterEvent("BAG_UPDATE_DELAYED")
    end
  else
    if widgets.itemEv and widgets.itemEv.UnregisterEvent then
      widgets.itemEv:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
      widgets.itemEv:UnregisterEvent("PLAYER_REGEN_ENABLED")
      widgets.itemEv:UnregisterEvent("BAG_UPDATE_DELAYED")
    end
    if panel then
      panel:Hide()
    end
    hideMenu()
  end
  if api and api.onShownChanged then
    api.onShownChanged(shown)
  end
  if api and api.layout then
    api.layout()
  end
end

function ns.Prof_Layout(top)
  if not panel or not api or not api.win then
    return
  end
  if not shown then
    panel:Hide()
    return
  end
  if type(top) == "number" then
    W.lastTop = top
  end
  top = W.lastTop or top or 78
  local right = 10
  if ns.Map_IsVisible and ns.Map_IsVisible() and ns.Map_ReservedWidth then
    right = (ns.Map_ReservedWidth() or 0) + 16
  end
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", api.win, "TOPLEFT", 10, -(top + 4))
  panel:SetPoint("BOTTOMRIGHT", api.win, "BOTTOMRIGHT", -right, 42)
  panel:Show()
  UI.Layout()
end
