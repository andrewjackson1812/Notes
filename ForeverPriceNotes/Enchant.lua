-- Notes 0.14.1 Enchant.lua (0.13.0 enchant lists; 0.14.0 review fixes: info box height, one-line Calc mats, Escape): the enchant list for a Gear Plan slot (Tim, Dec 9 2026 11:17 EST).
-- Each enchantable slot in Gear Plan has a small "E" button (GearPlan.lua). It opens this panel:
--   - every enchant for that slot (quest rewards and Arcanums too), best first for the chosen spec,
--     each with its stats and a rough gold price from the AH data ("no price" when a mat has none);
--   - a spec picker (default: this character's spec);
--   - click an enchant: its stats, each mat with quantity, the AH price per mat and the total;
--   - Calc mats: the shopping list for this slot's chosen enchant (or the top-ranked one).
-- Prices are read live from ForeverAHPrices every time the panel paints, so a /reload (which reloads the
-- helper's Data.lua) shows new prices, with the "AH prices as of" time. Nothing is guessed (lesson 17).
-- Lessons: 1 (own frames only), 5/16 (every menu closes on every path), 19 (no focus grabs), 38 (client names).
local _, ns = ...
local EL = ns.EnchantLogic

local E = { rows = {}, specRows = {}, offset = 0 }
ns.Enchant_State = E

local function fill(tex, r, g, b, a) if tex and tex.SetColorTexture then tex:SetColorTexture(r, g, b, a or 1) end end
local function font(fs, name) if fs and fs.SetFontObject and _G[name] then fs:SetFontObject(_G[name]) end end
local function plain(v) if issecretvalue and issecretvalue(v) then return nil end return v end

local function itemName(id)
  local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if type(fn) ~= "function" then return nil end
  local ok, name = pcall(fn, id)
  name = ok and plain(name) or nil
  if type(name) == "string" and name ~= "" then return name end
  return nil
end

local function priceFn(id) return ns.calcAhPrice and ns.calcAhPrice(id) or nil end
local function hasPriceSource() return type(ForeverAHPrices_GetCheapest) == "function" end
local function ageText()
  if not ns.calcAhPriceAgeText then return nil end
  local ok, t = pcall(ns.calcAhPriceAgeText)
  return ok and t or nil
end
local function money(c) return ns.formatMoney and ns.formatMoney(c) or (tostring(c) .. "c") end

-- Saved choices: ForeverPriceNotesDB.enchant = { spec = { [charKey] = key }, pick = { [charKey] = { [spec] = { [slot] = id } } } }
local function saved()
  local d = E.ctx and E.ctx.getDB and E.ctx.getDB() or ForeverPriceNotesDB
  if type(d) ~= "table" then return nil end
  if type(d.enchant) ~= "table" then d.enchant = {} end
  local t = d.enchant
  if type(t.spec) ~= "table" then t.spec = {} end
  if type(t.pick) ~= "table" then t.pick = {} end
  return t
end
local function charKey() return (E.ctx and E.ctx.charKey) or "?" end

function ns.Enchant_Spec()
  local t = saved()
  local k = t and t.spec[charKey()]
  if k and EL.Data() and EL.Data().specs[k] then return k end
  k = E.ctx and E.ctx.specKey
  if k and EL.Data() and EL.Data().specs[k] then return k end
  return EL.SpecKeys()[1]
end

function ns.Enchant_SetSpec(key)
  local t = saved()
  if t and EL.Data() and EL.Data().specs[key] then t.spec[charKey()] = key end
  E.selected = nil; E.mode = nil; E.offset = 0
  if E.specMenu then E.specMenu:Hide() end
  ns.Enchant_Repaint()
end

function ns.Enchant_Pick(slot, spec)
  local t = saved()
  local c = t and t.pick[charKey()]
  local s = c and c[spec or ns.Enchant_Spec()]
  return s and s[slot] or nil
end

local function setPick(slot, id)
  local t = saved()
  if not t then return end
  local ck, sp = charKey(), ns.Enchant_Spec()
  t.pick[ck] = t.pick[ck] or {}
  t.pick[ck][sp] = t.pick[ck][sp] or {}
  t.pick[ck][sp][slot] = id
end

local function button(parent, label, w, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 18)
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(b); fill(bg, 0.18, 0.18, 0.22, 1)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(b); fill(hl, 1, 1, 1, 0.10)
  local fs = b:CreateFontString(nil, "OVERLAY"); font(fs, "GameFontHighlightSmall"); fs:SetPoint("CENTER"); fs:SetText(label)
  -- 0.14.0 (Claude review 0.13.1, 2): a button label never wraps ("Calc mats" broke into two lines in a narrow panel).
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  b.fpnLabel, b.fpnBg = fs, bg
  b:SetScript("OnClick", onClick)
  return b
end

-- Width for a button whose label stays on one line: the measured label plus padding, kept between lo and hi.
local function labelButtonWidth(btn, label, lo, hi)
  local w = hi
  local fs = btn and btn.fpnLabel
  if fs and fs.SetText then
    fs:SetText(label)
    if fs.GetStringWidth then
      local ok, sw = pcall(fs.GetStringWidth, fs)
      sw = ok and plain(sw) or nil
      if type(sw) == "number" and sw > 0 then w = math.ceil(sw) + 16 end
    end
  end
  return math.max(lo, math.min(hi, w))
end

local ROW_H = 14
local INFO_MAX = 64
-- Escape (0.13.1 A; 0.14.0 Tim: "panel first, then Notes").
-- The panel and its two menus are listed in UISpecialFrames (appended, never inserted at index 1: index 1 would
-- shift Blizzard's own entries). Blizzard's CloseSpecialWindows walks every entry and hides EVERY shown frame in
-- one press, so with the Notes window listed too, one Escape would close the menus, the panel and Notes together.
-- While the panel is shown, the Notes window's entry is swapped for a placeholder name (a global that does not
-- exist, so CloseSpecialWindows skips it); the panel's OnHide swaps it back, on every path that hides the panel
-- (Escape, the x button, Enchant_Close, the parent hiding). The swap changes the VALUE of an existing slot and never
-- adds a key: CloseSpecialWindows is iterating that table with pairs() when the panel hides, and adding a key during
-- a traversal is undefined in Lua (it could visit the restored Notes entry in the same press and close Notes too).
-- If the panel's slot ever sits BEFORE the Notes slot (another addon reordered the list), the restore waits one
-- frame instead of running inside the loop. A focused edit box (the Notes box, the Gear Plan notes) handles Escape
-- itself, so those handlers call Enchant_HandleEscape (menus first, then the panel); that path is unchanged.
local PANEL_NAME = "ForeverPriceNotesEnchantPanel"
local MENU_NAME = "ForeverPriceNotesEnchantSpecMenu"
local SLOT_MENU_NAME = "ForeverPriceNotesEnchantSlotMenu"
local NOTES_NAME = "ForeverPriceNotesFrame"
local HOLD_NAME = "ForeverPriceNotesFrame_EscapeHeldForEnchantPanel" -- never a real frame
local function addSpecialFrame(name)
  if type(UISpecialFrames) ~= "table" then return end
  for i = 1, #UISpecialFrames do if UISpecialFrames[i] == name then return end end
  UISpecialFrames[#UISpecialFrames + 1] = name
end
local function specialIndex(name)
  if type(UISpecialFrames) ~= "table" then return nil end
  for i = 1, #UISpecialFrames do if UISpecialFrames[i] == name then return i end end
  return nil
end
local function holdNotesWindow()
  if E.heldNotes then return end
  local i = specialIndex(NOTES_NAME)
  if i then UISpecialFrames[i] = HOLD_NAME; E.heldNotes = true end
end
local function restoreNotesWindow()
  if not E.heldNotes then return end
  E.heldNotes = false
  local i = specialIndex(HOLD_NAME)
  if i then
    UISpecialFrames[i] = NOTES_NAME
  elseif not specialIndex(NOTES_NAME) and type(UISpecialFrames) == "table" then
    UISpecialFrames[#UISpecialFrames + 1] = NOTES_NAME
  end
end
local function onPanelShow() holdNotesWindow() end
local function onPanelHide()
  if not E.heldNotes then return end
  local ih, ip = specialIndex(HOLD_NAME), specialIndex(PANEL_NAME)
  if ih and ip and ip < ih and C_Timer and C_Timer.After then
    C_Timer.After(0, restoreNotesWindow) -- see the comment above: never inside the CloseSpecialWindows loop
  else
    restoreNotesWindow()
  end
end
-- Returns true when Escape closed the spec/slot menu or the panel (the caller then leaves focus/window alone).
function ns.Enchant_HandleEscape()
  if E.slotMenu and E.slotMenu:IsShown() then E.slotMenu:Hide(); return true end
  if E.specMenu and E.specMenu:IsShown() then E.specMenu:Hide(); return true end
  if E.frame and E.frame:IsShown() then ns.Enchant_Close(); return true end
  return false
end
local function build(parent)
  if E.frame then
    if E.frame.GetParent and E.frame:GetParent() ~= parent and E.frame.SetParent then E.frame:SetParent(parent) end
    return E.frame
  end
  local f = CreateFrame("Frame", PANEL_NAME, parent)
  f:EnableMouse(true)
  addSpecialFrame(PANEL_NAME)
  f:SetScript("OnShow", onPanelShow)
  f:SetScript("OnHide", onPanelHide)
  local bg = f:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(f); fill(bg, 0.05, 0.05, 0.07, 0.98)
  local edge = f:CreateTexture(nil, "BORDER"); edge:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0); edge:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0); edge:SetHeight(2); fill(edge, 0.4, 0.3, 0.7, 1)
  E.title = f:CreateFontString(nil, "OVERLAY"); font(E.title, "GameFontNormal"); E.title:SetJustifyH("LEFT")
  E.title:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -6)
  E.close = button(f, "x", 18, function() ns.Enchant_Close() end)
  E.close:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -4)
  E.specBtn = button(f, "Spec", 180, function()
    if E.slotMenu then E.slotMenu:Hide() end
    if E.specMenu and E.specMenu:IsShown() then E.specMenu:Hide() else ns.Enchant_OpenSpecMenu() end
  end)
  E.specBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -26)
  -- 0.14.0 (Claude review 0.13.1, 1): the info box is cut at a cap, so the Spec button's tooltip carries every note.
  E.specBtn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(E.specBtn.fpnLabel and E.specBtn.fpnLabel:GetText() or "Spec")
    for _, line in ipairs(E.infoNotes or {}) do GameTooltip:AddLine(line, 0.85, 0.85, 0.85, true) end
    GameTooltip:Show()
  end)
  E.specBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  E.calcBtn = button(f, "Calc mats", 70, function() ns.Enchant_CalcMats() end)
  E.calcBtn:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -26)
  -- 0.13.1 (Tim 14:28 EST, Claude question 3): slot picker at the top of the panel. Shown when the panel was
  -- opened from the Gear Plan "Enchants" button; the E buttons stay a per-slot shortcut.
  E.slotBtn = button(f, "Slot", 110, function()
    if E.specMenu then E.specMenu:Hide() end
    if E.slotMenu and E.slotMenu:IsShown() then E.slotMenu:Hide() else ns.Enchant_OpenSlotMenu() end
  end)
  E.slotBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -26)
  E.slotBtn:Hide()
  E.info = f:CreateFontString(nil, "OVERLAY"); font(E.info, "GameFontDisableSmall"); E.info:SetJustifyH("LEFT"); E.info:SetJustifyV("TOP")
  if E.info.SetWordWrap then E.info:SetWordWrap(true) end
  E.info:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -48)
  E.list = CreateFrame("Frame", nil, f)
  E.list:EnableMouseWheel(true)
  E.list:SetScript("OnMouseWheel", function(_, delta) ns.Enchant_Scroll(delta > 0 and -3 or 3) end)
  local lbg = E.list:CreateTexture(nil, "BACKGROUND"); lbg:SetAllPoints(E.list); fill(lbg, 0.09, 0.09, 0.12, 1)
  -- 0.13.1 (Claude review 0.13.0, C): the detail sits in a ScrollFrame so a 9-10 line detail is reachable in the
  -- 160 px panel. Mouse wheel over the detail scrolls it; a thin scroll bar shows only when it scrolls.
  local ds = CreateFrame("ScrollFrame", "ForeverPriceNotesEnchantDetailScroll", f)
  local dc = CreateFrame("Frame", nil, ds)
  ds:SetScrollChild(dc)
  -- anchor the child explicitly (the client does this in SetScrollChild; test harnesses may not)
  dc:SetPoint("TOPLEFT", ds, "TOPLEFT", 0, 0)
  ds:EnableMouseWheel(true)
  ds:SetScript("OnMouseWheel", function(_, delta) ns.Enchant_DetailScroll(delta > 0 and -2 or 2) end)
  E.detailScroll, E.detailChild = ds, dc
  E.detail = dc:CreateFontString(nil, "OVERLAY"); font(E.detail, "GameFontHighlightSmall"); E.detail:SetJustifyH("LEFT"); E.detail:SetJustifyV("TOP")
  if E.detail.SetWordWrap then E.detail:SetWordWrap(true) end
  E.detail:SetPoint("TOPLEFT", dc, "TOPLEFT", 0, 0)
  local sb = CreateFrame("Slider", nil, f)
  sb:SetOrientation("VERTICAL")
  sb:SetWidth(6)
  local thumb = sb:CreateTexture(nil, "OVERLAY"); thumb:SetSize(6, 20); fill(thumb, 0.6, 0.55, 0.85, 0.9)
  if sb.SetThumbTexture then sb:SetThumbTexture(thumb) end
  sb:SetScript("OnValueChanged", function(_, v)
    if E.detailScroll and E.detailScroll.SetVerticalScroll then E.detailScroll:SetVerticalScroll(v) end
  end)
  sb:Hide()
  E.detailBar = sb
  E.frame = f
  f:Hide()
  return f
end

local function rowButton(i)
  local r = E.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, E.list)
  r:SetHeight(ROW_H)
  local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(r); fill(hl, 1, 1, 1, 0.08)
  r.fpnSel = r:CreateTexture(nil, "BACKGROUND"); r.fpnSel:SetAllPoints(r); fill(r.fpnSel, 0.3, 0.25, 0.6, 0.5); r.fpnSel:Hide()
  r.fpnText = r:CreateFontString(nil, "OVERLAY"); font(r.fpnText, "GameFontHighlightSmall"); r.fpnText:SetJustifyH("LEFT")
  r.fpnText:SetPoint("LEFT", r, "LEFT", 4, 0)
  if r.fpnText.SetWordWrap then r.fpnText:SetWordWrap(false) end
  r.fpnStats = r:CreateFontString(nil, "OVERLAY"); font(r.fpnStats, "GameFontDisableSmall"); r.fpnStats:SetJustifyH("RIGHT")
  r.fpnStats:SetPoint("RIGHT", r, "RIGHT", -4, 0)
  if r.fpnStats.SetWordWrap then r.fpnStats:SetWordWrap(false) end
  r:SetScript("OnClick", function(self)
    if E.specMenu then E.specMenu:Hide() end
    local row = self.fpnRow
    if row and row.kind == "entry" then
      E.selected = row.id; E.mode = "detail"
      setPick(E.slot, row.id)
      ns.Enchant_Repaint()
      if E.ctx and E.ctx.onPick then pcall(E.ctx.onPick, E.slot, row.id) end
    end
  end)
  r:SetScript("OnEnter", function(self)
    local row = self.fpnRow
    if not (row and GameTooltip) then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(row.e and row.e.n or row.text or "")
    if row.stats and row.stats ~= "" then GameTooltip:AddLine(row.stats, 1, 1, 1, true) end
    if row.why then GameTooltip:AddLine(row.why, 0.7, 0.7, 0.7, true) end
    if row.e and row.e.src then GameTooltip:AddLine(row.e.src, 0.7, 0.7, 0.7, true) end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  E.rows[i] = r
  return r
end

local function visibleRows()
  local h = E.listH or 0
  local n = math.floor(h / ROW_H)
  if n < 1 then n = 1 end
  return n
end

function ns.Enchant_Scroll(d)
  local max = math.max(0, #(E.data or {}) - visibleRows())
  E.offset = math.max(0, math.min(max, (E.offset or 0) + (d or 0)))
  ns.Enchant_Repaint()
end

local function selectedEntry()
  local d = EL.Data()
  if not d then return nil end
  local id = E.selected or ns.Enchant_Pick(E.slot)
  if id and d.entries[id] then return id, d.entries[id] end
  for _, row in ipairs(E.data or {}) do
    if row.kind == "entry" and row.group == "ranked" then return row.id, row.e end
  end
  return nil
end

function ns.Enchant_CalcMats()
  if E.specMenu then E.specMenu:Hide() end
  if E.slotMenu then E.slotMenu:Hide() end
  E.mode = "calc"
  -- 0.13.1 (Tim 14:28 EST): also write the marked block into the current note (same format as the recipe Calc mats).
  local okw, wrote = pcall(ns.Enchant_WriteCalcMatsToNote)
  E.noteWritten = okw and wrote == true
  ns.Enchant_Repaint()
end

function ns.Enchant_DetailLines()
  local id, e = selectedEntry()
  if not e then return { "No enchant for this slot for " .. EL.SpecLabel(ns.Enchant_Spec()) .. "." } end
  local c = EL.Cost(e, priceFn, itemName)
  local lines = EL.DetailLines(e, c, money, ageText(), hasPriceSource())
  if E.mode == "calc" then
    table.insert(lines, 1, "Calc mats - " .. tostring(E.slotLabel or "slot") .. ((E.selected or ns.Enchant_Pick(E.slot)) and "" or " (top-ranked)") .. ":")
  end
  return lines, id
end

function ns.Enchant_Repaint()
  local f = E.frame
  if not f or not f:IsShown() then return end
  local W, H = E.w or 340, E.h or 420
  local spec = ns.Enchant_Spec()
  E.title:SetText("Enchants - " .. tostring(E.slotLabel or "?"))
  E.title:SetWidth(W - 40)
  E.specBtn.fpnLabel:SetText("Spec: " .. EL.SpecLabel(spec))
  -- 0.14.0 (Claude review 0.13.1, 2): the Calc mats button is sized to its one-line label (about 70 px); when the
  -- panel is too narrow to leave the Spec (and Slot) buttons their minimum room, the label is "Mats" instead.
  local minLeft = E.slotList and (70 + 4 + 60) or 80
  local calcLabel, calcW = "Calc mats", labelButtonWidth(E.calcBtn, "Calc mats", 56, 80)
  if W - 8 - 8 - 8 - calcW < minLeft then
    calcLabel = "Mats"; calcW = labelButtonWidth(E.calcBtn, "Mats", 30, 56)
  end
  E.calcBtn.fpnLabel:SetText(calcLabel)
  E.calcBtn:SetWidth(calcW)
  E.calcLabelText = calcLabel
  -- 0.13.1: with the slot picker shown, the Spec button starts to its right.
  E.specBtn:ClearAllPoints()
  if E.slotList then
    local slotW = math.max(70, math.floor((W - 8 - 8 - calcW - 8 - 4) * 0.42))
    E.slotBtn:SetWidth(slotW)
    E.slotBtn.fpnLabel:SetText("Slot: " .. tostring(E.slotLabel or "?"))
    E.slotBtn:Show()
    E.specBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 8 + slotW + 4, -26)
    E.specBtn:SetWidth(math.max(60, W - 8 - 8 - calcW - 8 - slotW - 4))
  else
    if E.slotBtn then E.slotBtn:Hide() end
    if E.slotMenu then E.slotMenu:Hide() end
    E.specBtn:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -26)
    E.specBtn:SetWidth(math.max(80, W - 8 - 8 - calcW - 8))
  end
  E.data = EL.Rows(spec, E.slot, E.slotCtx, priceFn, itemName)
  local notes = EL.SlotNotes(spec, E.slot, E.slotCtx)
  -- 0.14.1 (Claude review 0.14.0, should-fix): the "AH prices as of ..." line (or the "not loaded" line) goes FIRST in
  -- the info box. The box is capped at INFO_MAX, so in a narrow panel the LAST lines are cut; the as-of line must never
  -- be the one cut. (The detail already repeats it under Total; there it scrolls, but in a short panel it starts below
  -- the visible part.)
  local age = ageText()
  local status = age or ((not hasPriceSource()) and "Forever AH Prices is not loaded; prices show no price." or nil)
  if status then table.insert(notes, 1, status) end
  E.infoNotes = notes
  E.info:SetHeight(0) -- automatic height, so the measure below is the full wrapped text (never the previous cap)
  E.info:SetWidth(W - 16)
  E.info:SetText(table.concat(notes, "\n"))
  -- 0.14.0 (Claude review 0.13.1, 1): size the box by the MEASURED wrapped text height (a note can wrap to 2 or 3
  -- lines in a narrow panel), capped at INFO_MAX; whatever does not fit is cut off at the box and is in the Spec
  -- button's tooltip. Never count notes: that let the text run over the top of the list.
  local textH = 12 * #notes
  if E.info.GetStringHeight then
    local okh, h = pcall(E.info.GetStringHeight, E.info)
    h = okh and plain(h) or nil
    if type(h) == "number" and h > 0 then textH = h end
  end
  local infoH = math.max(12, math.min(INFO_MAX, math.ceil(textH) + 2))
  E.info:SetHeight(infoH)
  E.infoTextH, E.infoBoxH = textH, infoH
  local detailH = math.floor(H * 0.36)
  local listTop = 48 + infoH + 4
  E.listH = math.max(ROW_H, H - listTop - detailH - 12)
  -- 0.13.1 (C): when the info lines and the one-row minimum list use the space, the detail must still end
  -- inside the panel (it scrolls instead).
  detailH = math.max(ROW_H, math.min(detailH, H - (listTop + E.listH + 6) - 6))
  E.list:ClearAllPoints()
  E.list:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -listTop)
  E.list:SetSize(W - 12, E.listH)
  local n = visibleRows()
  local max = math.max(0, #E.data - n)
  if (E.offset or 0) > max then E.offset = max end
  local curId = E.selected or ns.Enchant_Pick(E.slot)
  for i = 1, math.max(n, #E.rows) do
    local row = E.data[i + (E.offset or 0)]
    local b = (i <= n) and rowButton(i) or E.rows[i]
    if b then
      if i <= n and row then
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", E.list, "TOPLEFT", 0, -(i - 1) * ROW_H)
        b:SetWidth(W - 12)
        b.fpnRow = row
        local statW = math.floor((W - 12) * 0.40)
        b.fpnText:SetWidth(W - 12 - statW - 12)
        b.fpnStats:SetWidth(statW)
        if row.kind == "head" then
          b.fpnText:SetText("|cffffd200" .. row.text .. "|r"); b.fpnStats:SetText("")
        elseif row.kind == "nr" then
          b.fpnText:SetText("|cff808080" .. row.text .. " (not released)|r"); b.fpnStats:SetText("|cff808080" .. (row.stats or "") .. "|r")
        else
          b.fpnText:SetText(row.text); b.fpnStats:SetText(row.stats or "")
        end
        b.fpnSel:SetShown(row.kind == "entry" and row.id == curId)
        b:Show()
      else
        b.fpnRow = nil
        b:Hide()
      end
    end
  end
  local lines = ns.Enchant_DetailLines()
  local ds = E.detailScroll
  ds:ClearAllPoints()
  ds:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -(listTop + E.listH + 6))
  ds:SetSize(W - 16 - 8, detailH)
  E.detail:SetWidth(W - 16 - 8)
  E.detail:SetText(table.concat(lines, "\n"))
  local lh = (E.detail.GetLineHeight and E.detail:GetLineHeight()) or 12
  local nLines = 0
  for _ in (table.concat(lines, "\n") .. "\n"):gmatch("(.-)\n") do nLines = nLines + 1 end
  local detailTextH = math.max(lh, nLines * lh)
  if E.detail.GetStringHeight then
    local okh, h = pcall(E.detail.GetStringHeight, E.detail)
    if okh and type(h) == "number" and h > detailTextH then detailTextH = h end
  end
  E.detailChild:SetSize(W - 16 - 8, detailTextH)
  if E.detail.SetHeight then E.detail:SetHeight(detailTextH) end
  local range = math.max(0, detailTextH - detailH)
  E.detailRange = range
  local cur = (ds.GetVerticalScroll and ds:GetVerticalScroll()) or 0
  if cur > range then cur = range end
  if ds.SetVerticalScroll then ds:SetVerticalScroll(math.max(0, cur)) end
  local sb = E.detailBar
  if range > 0 then
    sb:ClearAllPoints()
    sb:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -(listTop + E.listH + 6))
    sb:SetHeight(detailH)
    sb:SetMinMaxValues(0, range)
    sb:SetValue(math.max(0, cur))
    sb:Show()
  else
    sb:Hide()
  end
  E.detailLines, E.detailTextH, E.detailViewH = nLines, textH, detailH
end

-- 0.13.1 (C): wheel over the detail. Lines, not pixels: 2 lines per notch.
function ns.Enchant_DetailScroll(deltaLines)
  local ds = E.detailScroll
  if not ds or not ds.SetVerticalScroll then return end
  local lh = (E.detail.GetLineHeight and E.detail:GetLineHeight()) or 12
  local cur = (ds.GetVerticalScroll and ds:GetVerticalScroll()) or 0
  local v = math.max(0, math.min(E.detailRange or 0, cur + (deltaLines or 0) * lh))
  ds:SetVerticalScroll(v)
  if E.detailBar and E.detailBar:IsShown() then E.detailBar:SetValue(v) end
end

function ns.Enchant_OpenSpecMenu()
  local f = E.frame
  if not f then return end
  if not E.specMenu then
    local m = CreateFrame("Frame", MENU_NAME, f)
    m:EnableMouse(true)
    m:EnableMouseWheel(true)
    local bg = m:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(m); fill(bg, 0.02, 0.02, 0.03, 1)
    m:SetScript("OnMouseWheel", function(_, delta) E.specOffset = (E.specOffset or 0) + (delta > 0 and -3 or 3); ns.Enchant_OpenSpecMenu() end)
    -- 0.13.1 (Claude review 0.13.0, B): a click outside the spec menu closes it. GLOBAL_MOUSE_DOWN is registered only
    -- while the menu is shown, wrapped in pcall (as in BIS.lua). A click on the Spec button is left to its own toggle.
    m:SetScript("OnShow", function(self)
      if self.RegisterEvent then pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end
    end)
    m:SetScript("OnHide", function(self)
      if self.UnregisterEvent then pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end
    end)
    m:SetScript("OnEvent", function(self, event)
      if event ~= "GLOBAL_MOUSE_DOWN" then return end
      if self.IsMouseOver and self:IsMouseOver() then return end
      if E.specBtn and E.specBtn.IsMouseOver and E.specBtn:IsMouseOver() then return end
      self:Hide()
    end)
    E.specMenu = m
    addSpecialFrame(MENU_NAME)
  end
  local m = E.specMenu
  local keys = EL.SpecKeys()
  local W, H = E.w or 340, E.h or 420
  local avail = math.max(ROW_H, H - 48 - 8)
  local n = math.min(#keys, math.floor(avail / ROW_H))
  local maxOff = math.max(0, #keys - n)
  E.specOffset = math.max(0, math.min(maxOff, E.specOffset or 0))
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", E.specBtn, "BOTTOMLEFT", 0, -2)
  m:SetSize(math.min(200, W - 16), n * ROW_H + 4)
  if m.SetFrameLevel and f.GetFrameLevel then m:SetFrameLevel((f:GetFrameLevel() or 1) + 10) end
  for i = 1, math.max(n, #E.specRows) do
    local key = keys[i + E.specOffset]
    local b = E.specRows[i]
    if not b and i <= n then
      b = CreateFrame("Button", nil, m)
      b:SetHeight(ROW_H)
      local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(b); fill(hl, 1, 1, 1, 0.10)
      b.fpnText = b:CreateFontString(nil, "OVERLAY"); font(b.fpnText, "GameFontHighlightSmall"); b.fpnText:SetPoint("LEFT", b, "LEFT", 4, 0); b.fpnText:SetJustifyH("LEFT")
      b:SetScript("OnClick", function(self) if self.fpnKey then ns.Enchant_SetSpec(self.fpnKey) end end)
      E.specRows[i] = b
    end
    if b then
      if i <= n and key then
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", m, "TOPLEFT", 2, -2 - (i - 1) * ROW_H); b:SetWidth(math.min(200, W - 16) - 4)
        b.fpnKey = key
        b.fpnText:SetText((key == ns.Enchant_Spec() and "> " or "  ") .. EL.SpecLabel(key))
        b:Show()
      else b.fpnKey = nil; b:Hide() end
    end
  end
  m:Show()
end

-- 0.13.1: slot list at the top (opened from the Gear Plan "Enchants" button). ctx.slots = { { slot = n, label = "Head" }, ... }
-- in Gear Plan order; ctx.slotInfo(slot) -> slotLabel, twoHand, equipLoc.
function ns.Enchant_OpenSlotMenu()
  local f = E.frame
  local ctx = E.ctx or {}
  if not f or type(ctx.slots) ~= "table" then return end
  if E.specMenu then E.specMenu:Hide() end
  if not E.slotMenu then
    local m = CreateFrame("Frame", SLOT_MENU_NAME, f)
    m:EnableMouse(true)
    local bg = m:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(m); fill(bg, 0.02, 0.02, 0.03, 1)
    m:SetScript("OnShow", function(self)
      if self.RegisterEvent then pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end
    end)
    m:SetScript("OnHide", function(self)
      if self.UnregisterEvent then pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end
    end)
    m:SetScript("OnEvent", function(self, event)
      if event ~= "GLOBAL_MOUSE_DOWN" then return end
      if self.IsMouseOver and self:IsMouseOver() then return end
      if E.slotBtn and E.slotBtn.IsMouseOver and E.slotBtn:IsMouseOver() then return end
      self:Hide()
    end)
    E.slotMenu, E.slotRows = m, {}
    addSpecialFrame(SLOT_MENU_NAME)
  end
  local m = E.slotMenu
  local slots = ctx.slots
  local W, H = E.w or 340, E.h or 420
  local avail = math.max(ROW_H, H - 48 - 8)
  local n = math.min(#slots, math.floor(avail / ROW_H))
  local mw = math.min(180, W - 16)
  m:ClearAllPoints()
  m:SetPoint("TOPLEFT", E.slotBtn, "BOTTOMLEFT", 0, -2)
  m:SetSize(mw, n * ROW_H + 4)
  if m.SetFrameLevel and f.GetFrameLevel then m:SetFrameLevel((f:GetFrameLevel() or 1) + 10) end
  for i = 1, math.max(n, #E.slotRows) do
    local it = (i <= n) and slots[i] or nil
    local b = E.slotRows[i]
    if not b and it then
      b = CreateFrame("Button", nil, m)
      b:SetHeight(ROW_H)
      local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(b); fill(hl, 1, 1, 1, 0.10)
      b.fpnText = b:CreateFontString(nil, "OVERLAY"); font(b.fpnText, "GameFontHighlightSmall"); b.fpnText:SetPoint("LEFT", b, "LEFT", 4, 0); b.fpnText:SetJustifyH("LEFT")
      b:SetScript("OnClick", function(self) if self.fpnSlot then ns.Enchant_SelectSlot(self.fpnSlot) end end)
      E.slotRows[i] = b
    end
    if b then
      if it then
        b:ClearAllPoints(); b:SetPoint("TOPLEFT", m, "TOPLEFT", 2, -2 - (i - 1) * ROW_H); b:SetWidth(mw - 4)
        b.fpnSlot = it.slot
        b.fpnText:SetText((it.slot == E.slot and "> " or "  ") .. tostring(it.label))
        b:Show()
      else b.fpnSlot = nil; b:Hide() end
    end
  end
  m:Show()
end

function ns.Enchant_SelectSlot(slot)
  local ctx = E.ctx or {}
  if E.slotMenu then E.slotMenu:Hide() end
  local label, twoHand, loc = nil, false, nil
  if type(ctx.slotInfo) == "function" then
    local ok, a, b, c = pcall(ctx.slotInfo, slot)
    if ok then label, twoHand, loc = a, b, c end
  end
  if E.slot ~= slot then E.selected = nil; E.offset = 0 end
  E.slot = slot
  E.slotLabel = label or tostring(slot)
  E.slotCtx = { twoHand = twoHand, equipLoc = loc }
  E.mode = nil
  if type(ctx.onSlot) == "function" then pcall(ctx.onSlot, slot) end
  ns.Enchant_Repaint()
end

-- Open the panel for one Gear Plan slot. ctx = { parent, slotLabel, twoHand, equipLoc, specKey, charKey, getDB, onPick }
function ns.Enchant_Open(slot, ctx)
  ctx = ctx or {}
  if not EL.Load() then
    local msg = EL.LoadError() or "Enchant data is not available."
    if ctx.say then pcall(ctx.say, msg) elseif DEFAULT_CHAT_FRAME then DEFAULT_CHAT_FRAME:AddMessage("Notes: " .. msg) end
    return false
  end
  if not ctx.parent then return false end
  E.ctx = ctx
  E.slotList = ctx.slotList == true
  if E.slot ~= slot then E.selected = nil; E.offset = 0 end
  E.slot, E.slotLabel = slot, ctx.slotLabel or tostring(slot)
  E.slotCtx = { twoHand = ctx.twoHand, equipLoc = ctx.equipLoc }
  E.mode = nil
  local f = build(ctx.parent)
  local pw = ctx.parent.GetWidth and ctx.parent:GetWidth() or 360
  local ph = ctx.parent.GetHeight and ctx.parent:GetHeight() or 440
  E.w = math.max(120, math.min(360, (tonumber(pw) or 360) - 8))
  E.h = math.max(160, math.min(440, (tonumber(ph) or 440) - 8))
  f:ClearAllPoints()
  f:SetPoint("CENTER", ctx.parent, "CENTER", 0, 0)
  f:SetSize(E.w, E.h)
  if f.SetFrameLevel and ctx.parent.GetFrameLevel then f:SetFrameLevel((ctx.parent:GetFrameLevel() or 1) + 40) end
  if E.specMenu then E.specMenu:Hide() end
  if E.slotMenu then E.slotMenu:Hide() end
  f:Show()
  ns.Enchant_Repaint()
  -- 0.13.1: opened from the toggle-row Enchants button: show the slot list right away.
  if E.slotList and ctx.openSlotMenu then ns.Enchant_OpenSlotMenu() end
  return true
end

function ns.Enchant_Close()
  if E.specMenu then E.specMenu:Hide() end
  if E.slotMenu then E.slotMenu:Hide() end
  if E.frame then E.frame:Hide() end
  if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
end

function ns.Enchant_IsShown() return E.frame ~= nil and E.frame:IsShown() == true end
function ns.Enchant_Rows() return E.data or {} end

-- ---------------------------------------------------------------- 0.13.1: Calc mats writes a marked block into the current note
-- Tim, Dec 9 2026 14:28 EST (Claude question 4). Same block format and markers as the recipe Calc mats.
local function noteApi() return ns.MatTrack_NoteAPI end

local function blockOpts()
  if ns.matTrackCalcMatsWriteOpts then
    local ok, o = pcall(ns.matTrackCalcMatsWriteOpts)
    if ok and type(o) == "table" then return o end
  end
  return { includePrices = true, getPrice = priceFn }
end

local function findEnchantEntry(name, slotLabel)
  local d = EL.Data()
  if not d then return nil end
  for id, e in pairs(d.entries) do
    if e.n == name then return e end
  end
  return nil
end

-- Parse "Enchant: <name> (<slot>)" -> name, slot label
local function parseHeading(line)
  if type(line) ~= "string" then return nil end
  local pfx = EL.NOTE_HEADING_PREFIX
  if line:sub(1, #pfx) ~= pfx then return nil end
  local name, slot = line:sub(#pfx + 1):match("^(.*) %(([^()]*)%)$")
  return name, slot
end

-- Insert or replace the block for this heading in text. Returns newText, changed.
local function upsertBlock(text, blockLines)
  local heading = blockLines[1]
  local lines = ns.matTrackSplitLines and ns.matTrackSplitLines(text) or {}
  local out, i, replaced = {}, 1, false
  while i <= #lines do
    local line = lines[i]
    if line == heading and lines[i + 1] and ns.matTrackIsCalcMatsStart and ns.matTrackIsCalcMatsStart(lines[i + 1]) then
      local blockEnd = ns.matTrackCalcMatsBlockEnd(lines, i + 1) or i
      for k = 1, #blockLines do out[#out + 1] = blockLines[k] end
      replaced = true
      i = blockEnd + 1
    else
      out[#out + 1] = line
      i = i + 1
    end
  end
  if not replaced then
    if #out > 0 and out[#out] ~= "" then out[#out + 1] = "" end
    for k = 1, #blockLines do out[#out + 1] = blockLines[k] end
  end
  local newText = table.concat(out, "\n")
  if text:sub(-1) == "\n" and newText:sub(-1) ~= "\n" then newText = newText .. "\n" end
  return newText, newText ~= text
end

-- Refresh every enchant block already in the note (called when a note is opened). Never adds a block.
function ns.Enchant_RefreshNoteBlocks(text)
  if type(text) ~= "string" or text == "" or not EL.Load or not EL.Data() then return text, false end
  if not ns.matTrackSplitLines then return text, false end
  local lines = ns.matTrackSplitLines(text)
  local out, i = {}, 1
  local opts = blockOpts()
  while i <= #lines do
    local name, slot = parseHeading(lines[i])
    if name and lines[i + 1] and ns.matTrackIsCalcMatsStart(lines[i + 1]) then
      local e = findEnchantEntry(name, slot)
      local blockEnd = ns.matTrackCalcMatsBlockEnd(lines, i + 1) or i
      if e then
        local blk = EL.NoteBlockLines(e, slot, opts)
        for k = 1, #blk do out[#out + 1] = blk[k] end
      else
        for k = i, blockEnd do out[#out + 1] = lines[k] end
      end
      i = blockEnd + 1
    else
      out[#out + 1] = lines[i]
      i = i + 1
    end
  end
  local newText = table.concat(out, "\n")
  if text:sub(-1) == "\n" and newText:sub(-1) ~= "\n" then newText = newText .. "\n" end
  return newText, newText ~= text
end

-- Write the block for the enchant shown in the detail area into the current note.
function ns.Enchant_WriteCalcMatsToNote()
  local _, e = selectedEntry()
  if not e then return false, "no enchant" end
  local api = noteApi()
  if not api or not api.getText or not api.setText then return false, "note not available" end
  local text = api.getText()
  if type(text) ~= "string" then text = "" end
  local blk = EL.NoteBlockLines(e, E.slotLabel, blockOpts())
  local newText = upsertBlock(text, blk)
  api.setText(newText)
  return true
end
