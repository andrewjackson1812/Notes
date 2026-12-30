-- ForeverPriceNotes 0.6.0 GearPlan.lua: the Gear Plan tab (Tim, Dec 4 2026 18:46-18:54 EST).
-- The panel covers the notes column like the other views (Logic.lua NOTES_COVERING_VIEWS "GearPlan").
-- Slots in the character sheet's order (8 left, 8 right, 3 bottom). The BiS plan is built from BISDB
-- (+ the WoWSims picks, GearPlanSimData.lua) every time it shows and is never saved; copies are saved per
-- character (ForeverPriceNotesDB.gearPlans[name-realm]).
-- Clicks on a slot (read at click time, lesson 45):
--   hover        the regular item tooltip (+ source line and what the clicks do)
--   shift-click  chat box open: the item link into chat as usual; else our own pinned stats window
--                (a GameTooltip of ours in the ItemRefTooltip style, stays until closed) with the
--                differences against the item equipped in that slot (green more, red less)
--   ctrl-click   the dressing room (IsModifiedClick("DRESSUP"); Tim's Windows key, modifiers swapped)
--   click        editable plan: pick an item for the slot (its BiS list or search by name)
--   right-click  the item's source in the Quests search (existing quest / NPC data)
--   x            clear the slot (editable plans)
-- Shift-clicking an item link from bags, the AH or chat with an editable plan showing (no chat box, no
-- focused box) puts it in the picked slot, or the first slot it fits (Core.lua tryInsert -> GearPlan_TakeLink).
-- Lessons: 1 (own frames only; GameTooltip / DressUpItemLink are calls, no writes), 19 (no focus until a box
-- is clicked: every EditBox SetAutoFocus(false), SetFocus only in OnMouseDown), 45 (modifiers at click time),
-- 60 (link intake = post-hook only), 74 (no data loads at login: BISDB loads when the tab opens).
local _, ns = ...
local GP = ns.GP

local G = { shown = false, items = {}, pending = {}, slotBtns = {}, statRows = {}, pickRows = {} }
ns.GearPlan_State = G
local api = nil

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

-- ------------------------------------------------------------------ client item facts
local function getInfo(id)
  local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if type(fn) ~= "function" then return nil end
  local ok, name, link, q, lvl, _, _, _, _, loc, tex = pcall(fn, id)
  if not ok or not plain(name) then return nil end
  return { name = plain(name), link = plain(link), quality = tonumber(plain(q)), level = tonumber(plain(lvl)), loc = plain(loc), icon = plain(tex) }
end
local function instant(id)
  local fn = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
  if type(fn) ~= "function" then return nil, nil end
  local ok, _, _, _, loc, icon = pcall(fn, id)
  if not ok then return nil, nil end
  return plain(loc), plain(icon)
end
local function request(id)
  if C_Item and type(C_Item.RequestLoadItemDataByID) == "function" then pcall(C_Item.RequestLoadItemDataByID, id) end
end
local function statsOf(link)
  if type(link) ~= "string" then return nil end
  local fn = (C_Item and C_Item.GetItemStats) or rawget(_G, "GetItemStats")
  if type(fn) ~= "function" then return nil end
  local ok, t = pcall(fn, link)
  if ok and type(t) == "table" then return t end
  return nil
end
local function idFromLink(link)
  if type(link) ~= "string" or isSecret(link) then return nil end
  return tonumber(link:match("|Hitem:(%d+)") or link:match("^item:(%d+)"))
end

local ev -- event frame (registered only while needed)
local function waitFor(id)
  if not G.pending[id] then
    G.pending[id] = true
    request(id)
  end
  if ev and not G.waiting then G.waiting = true; ev:RegisterEvent("GET_ITEM_INFO_RECEIVED") end
end

-- Everything a slot shows for item `id`; never blank: until the client sends the item, the stored name
-- (BISDB / sim data / our name cache) and the instant icon show, then the real data replaces them.
local function itemView(id, pick)
  local info = getInfo(id)
  local loc, icon = instant(id)
  if info then
    G.pending[id] = nil
    return { id = id, cached = true, name = info.name, link = info.link, quality = info.quality,
      level = info.level, loc = info.loc or loc, icon = info.icon or icon, stats = statsOf(info.link) }
  end
  waitFor(id)
  local name = (pick and pick.name) or (ns.lookupItemName and ns.lookupItemName(id)) or nil
  return { id = id, cached = false, name = name or ("Item " .. id), loading = true,
    link = "item:" .. id, quality = pick and pick.quality, level = pick and pick.ilvl, loc = loc, icon = icon }
end
ns.GearPlan_ItemView = itemView

-- ------------------------------------------------------------------ data: store, BiS plan, current plan
local function store()
  local db = api and api.getDB and api.getDB() or ForeverPriceNotesDB
  local ck = ns.BIS_PlayerCharKey and ns.BIS_PlayerCharKey() or nil
  return GP.Store(db, ck)
end

local function specKey()
  if not ns.BIS_MySpec then return nil end
  local cls, key = ns.BIS_MySpec()
  if not key and cls and ns.BIS_DefaultSpec then key = ns.BIS_DefaultSpec(cls) end
  if type(key) == "table" then key = key.cls .. ":" .. key.key end
  -- BIS_MySpec returns the spec key alone ("retribution"); BIS_Rows and the sim data use "PALADIN:retribution"
  if type(key) == "string" and type(cls) == "string" and not key:find(":", 1, true) then key = cls .. ":" .. key end
  return key
end

local function faction()
  if not UnitFactionGroup then return nil end
  local ok, f = pcall(UnitFactionGroup, "player")
  return ok and plain(f) or nil
end

local function bisPlan(side)
  local key = specKey()
  local rows = {}
  if key and ns.BIS_Load and ns.BIS_Rows then
    if not (ns.BIS_IsLoaded and ns.BIS_IsLoaded()) then ns.BIS_Load() end
    if ns.BIS_IsLoaded and ns.BIS_IsLoaded() then rows = ns.BIS_Rows(key, 60, side, faction()) end
  end
  local p = GP.BuildBiS(key, side, rows, ns.GP_SIM)
  p.specLabel = key and ns.BIS_SpecLabelForKey and ns.BIS_SpecLabelForKey(key) or nil
  return p
end

local function currentPlan()
  local st = store()
  if not st then return bisPlan("nonraid"), nil end
  if st.active ~= "bis" then
    local p = GP.Find(st, st.active)
    if p then return p, st end
  end
  return bisPlan(st.side), st
end
ns.GearPlan_CurrentPlan = currentPlan

local function equippedIds()
  local out = {}
  if not GetInventoryItemLink then return out end
  for _, s in ipairs(GP.ALL) do
    local ok, l = pcall(GetInventoryItemLink, "player", s)
    out[s] = ok and idFromLink(plain(l)) or nil
  end
  return out
end

-- ------------------------------------------------------------------ painting
local panel, picker, pin, confirm, renameBox
local repaint

local schedule
do
  local t
  schedule = function()
    if not t and CreateFrame then
      t = CreateFrame("Frame")
      t:Hide()
      t:SetScript("OnUpdate", function(self) self:Hide(); if G.shown then repaint() end end)
    end
    if t then t:Show() end
  end
end

local function qualityHex(q) return (ns.BIS_QUALITY_HEX and ns.BIS_QUALITY_HEX[q]) or "ffffff" end
local function hexRGB(hx)
  return tonumber(hx:sub(1, 2), 16) / 255, tonumber(hx:sub(3, 4), 16) / 255, tonumber(hx:sub(5, 6), 16) / 255
end

local function paintSlot(btn, slot, plan, eq)
  local pick = plan.slots[slot]
  btn.fpnPick = pick
  btn.fpnView = nil
  local v
  if pick and pick.id then v = itemView(pick.id, pick) end
  btn.fpnView = v
  if v then
    if btn.fpnIcon.SetTexture then btn.fpnIcon:SetTexture(v.icon or "Interface\\Icons\\INV_Misc_QuestionMark") end
    local hx = qualityHex(v.quality)
    local r, g, b = hexRGB(hx)
    fill(btn.fpnBorder, r, g, b, 1)
    btn.fpnName:SetText("|cff" .. hx .. v.name .. "|r")
    local bits = {}
    bits[#bits + 1] = v.level and ("ilvl " .. v.level) or (v.loading and "loading" or "")
    local src = GP.SRC_LABEL[pick.src or "user"] or ""
    if src ~= "" then bits[#bits + 1] = src end
    if pick.flags and #pick.flags > 0 then bits[#bits + 1] = "|cffff8020! sim artifact|r" end
    local isEq = GP.IsEquipped(slot, pick.id, eq)
    btn.fpnEquipped = isEq
    if isEq then bits[#bits + 1] = "|cff1eff00equipped|r" end
    -- 0.8.0: wide panels show where the item comes from on the slot's second line.
    if G.srcMode == "line" then
      local st, known = GP.SlotSource(pick)
      if st then bits[#bits + 1] = known and ("|cffb0b0b0" .. st .. "|r") or ("|cff" .. GP.SRC_UNKNOWN_HEX .. st .. "|r") end
    end
    btn.fpnSub:SetText(table.concat(bits, "  "))
    btn.fpnBadge:SetText(src ~= "" and src:sub(1, 1) or "")
    if btn.fpnCheck then btn.fpnCheck:SetShown(isEq) end
  else
    if btn.fpnIcon.SetTexture then btn.fpnIcon:SetTexture(nil) end
    fill(btn.fpnBorder, 0.25, 0.25, 0.28, 1)
    local why = pick and pick.why
    btn.fpnName:SetText("|cff9d9d9d" .. GP.SLOT_LABEL[slot] .. "|r")
    local sub = why or (plan.readOnly and "no BiS pick" or "empty (click to pick)")
    if pick and pick.flags and #pick.flags > 0 then sub = sub .. "  |cffff8020! sim artifact|r" end
    btn.fpnSub:SetText(sub)
    btn.fpnBadge:SetText("")
    btn.fpnEquipped = false
    if btn.fpnCheck then btn.fpnCheck:Hide() end
  end
  if btn.fpnClear then btn.fpnClear:SetShown((not plan.readOnly) and v ~= nil) end
  if btn.fpnEnch then
    local m = btn.fpnEnchMode or "gutter"
    btn.fpnEnch:SetShown(m == "gutter" or not (btn.fpnClear and btn.fpnClear:IsShown()))
  end
end

local function planInfos(plan)
  local infos, list = {}, {}
  for _, s in ipairs(GP.ALL) do
    local p = plan.slots[s]
    if p and p.id then
      local v = itemView(p.id, p)
      infos[s] = { level = v.cached and v.level or nil, loc = v.loc, cached = v.cached }
      list[s] = v.stats
      if not v.cached then list[s] = nil end
    end
  end
  return infos, list
end

local function equippedInfos()
  local infos, list = {}, {}
  for _, s in ipairs(GP.ALL) do
    local ok, l = false, nil
    if GetInventoryItemLink then ok, l = pcall(GetInventoryItemLink, "player", s) end
    local id = ok and idFromLink(plain(l)) or nil
    if id then
      local info = getInfo(id)
      if info then
        infos[s] = { level = info.level, loc = info.loc, cached = true }
        list[s] = statsOf(plain(l))
      else
        infos[s] = { cached = false }
        waitFor(id)
      end
    end
  end
  return infos, list
end

local function paintStats(plan)
  local box = G.statsBox
  if not box then return end
  local _, planStats = planInfos(plan)
  local _, eqStats = equippedInfos()
  local rows = GP.Compare(GP.Totals(planStats), GP.Totals(eqStats), _G)
  G.lastCompare = rows
  local h = tonumber(box.fpnH) or 200
  local maxRows = math.max(1, math.floor((h - 34) / 13))
  for i = 1, math.max(#rows, #G.statRows) do
    local r = G.statRows[i]
    local d = rows[i]
    if d and i <= maxRows then
      if not r then
        r = {}
        for _, k in ipairs({ "label", "plan", "eq", "diff" }) do
          local fs = box:CreateFontString(nil, "OVERLAY")
          font(fs, "GameFontHighlightSmall")
          if fs.SetWordWrap then fs:SetWordWrap(false) end
          r[k] = fs
        end
        G.statRows[i] = r
      end
      local y = -(30 + (i - 1) * 13)
      local w = tonumber(box.fpnW) or 200
      local numW = math.floor((w - 12) * 0.18)
      r.label:ClearAllPoints(); r.label:SetPoint("TOPLEFT", box, "TOPLEFT", 6, y); r.label:SetWidth(w - 12 - 3 * numW)
      r.label:SetJustifyH("LEFT")
      r.plan:ClearAllPoints(); r.plan:SetPoint("TOPRIGHT", box, "TOPRIGHT", -(6 + 2 * numW), y); r.plan:SetWidth(numW); r.plan:SetJustifyH("RIGHT")
      r.eq:ClearAllPoints(); r.eq:SetPoint("TOPRIGHT", box, "TOPRIGHT", -(6 + numW), y); r.eq:SetWidth(numW); r.eq:SetJustifyH("RIGHT")
      r.diff:ClearAllPoints(); r.diff:SetPoint("TOPRIGHT", box, "TOPRIGHT", -6, y); r.diff:SetWidth(numW); r.diff:SetJustifyH("RIGHT")
      r.label:SetText(d.label)
      r.plan:SetText(GP.FmtNum(d.plan))
      r.eq:SetText(GP.FmtNum(d.eq))
      local txt, hx = GP.Diff(d.diff)
      r.diff:SetText("|cff" .. hx .. txt .. "|r")
      for _, fs in pairs(r) do fs:Show() end
    elseif r then
      for _, fs in pairs(r) do fs:Hide() end
    end
  end
  if G.statsMore then
    if #rows > maxRows then G.statsMore:SetText("+" .. (#rows - maxRows) .. " more (hover)"); G.statsMore:Show()
    else G.statsMore:Hide() end
  end
  if G.statsEmpty then G.statsEmpty:SetShown(#rows == 0) end
end

-- 0.8.0: the Sources list (medium: in the middle panel via the Stats | Sources switch; narrow: the overlay).
-- One line per planned slot, "Head  Drops from ... (12%)"; unknown ones in orange; the rest on hover.
local function paintSources(plan)
  local box = G.srcBox
  if not box or not box:IsShown() then return end
  local lines = {}
  for _, s in ipairs(GP.ALL) do
    local p = plan.slots[s]
    local t, known = GP.SlotSource(p)
    if t then lines[#lines + 1] = { slot = GP.SLOT_LABEL[s], text = t, known = known } end
  end
  G.srcLines = lines
  local h = tonumber(box.fpnH) or 200
  local w = tonumber(box.fpnW) or 200
  local maxRows = math.max(1, math.floor((h - 34) / 13))
  for i = 1, math.max(#lines, #G.srcRows) do
    local r = G.srcRows[i]
    local d = lines[i]
    if d and i <= maxRows then
      if not r then
        r = box:CreateFontString(nil, "OVERLAY")
        font(r, "GameFontHighlightSmall")
        if r.SetWordWrap then r:SetWordWrap(false) end
        r:SetJustifyH("LEFT")
        G.srcRows[i] = r
      end
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", box, "TOPLEFT", 6, -(22 + (i - 1) * 13))
      r:SetWidth(math.max(10, w - 12))
      local hx = d.known and "d0d0d0" or GP.SRC_UNKNOWN_HEX
      r:SetText("|cffffd100" .. d.slot .. "|r  |cff" .. hx .. d.text .. "|r")
      r:Show()
    elseif r then
      r:Hide()
    end
  end
  if G.srcMore then
    if #lines > maxRows then G.srcMore:SetText("+" .. (#lines - maxRows) .. " more (hover)"); G.srcMore:Show() else G.srcMore:Hide() end
  end
  if G.srcEmpty then G.srcEmpty:SetShown(#lines == 0) end
end

local function paintIlvl(plan)
  local rule = ns.ItemLevel_Rule and ns.ItemLevel_Rule() or "tacotip"
  local pInfos = planInfos(plan)
  local eInfos = equippedInfos()
  local pr = GP.AvgItemLevel(pInfos, rule)
  local er = GP.AvgItemLevel(eInfos, rule)
  local function f(r) if not r then return "?" end if not r.ready then return "..." end return ns.ILVL.Format(r.avg) end
  G.ilvlPlan, G.ilvlEq = pr, er
  local txt = "Item Level  plan |cffffffff" .. f(pr) .. "|r   equipped |cffffffff" .. f(er) .. "|r"
  if pr and er and pr.ready and er.ready then
    local s, hx = GP.Diff(ns.ILVL.Round1(pr.avg) - ns.ILVL.Round1(er.avg))
    txt = txt .. "  |cff" .. hx .. s .. "|r"
  end
  if G.ilvl then G.ilvl:SetText(txt) end
  G.ilvlFull = txt
end

local function paintBar(plan, st)
  if G.picker then G.picker.fpnLabel:SetText((plan.readOnly and (GP.SIDE_LABEL[plan.side] .. (plan.specLabel and (" - " .. plan.specLabel) or "") .. " (read-only)")) or plan.name) end
  local side = plan.readOnly and plan.side or nil
  for _, s in ipairs(GP.SIDES) do
    local b = G.toggle and G.toggle[s]
    if b then
      local on = side == s
      fill(b.fpnBg, on and 0.10 or 0.12, on and 0.45 or 0.12, on and 0.12 or 0.14, 1)
      b.fpnLabel:SetText(b.fpnText or GP.SIDE_LABEL[s]) -- the green fill marks the active one
      b.fpnOn = on
      b:SetShown(plan.readOnly == true)
    end
  end
  if G.renameBtn then G.renameBtn:SetShown(not plan.readOnly) end
  if G.deleteBtn then G.deleteBtn:SetShown(not plan.readOnly) end
end

local placeAll
repaint = function()
  if not panel or not G.shown then return end
  local plan, st = currentPlan()
  G.plan, G.st = plan, st
  placeAll(plan)
  local eq = equippedIds()
  G.eq = eq
  for _, s in ipairs(GP.ALL) do if G.slotBtns[s] then paintSlot(G.slotBtns[s], s, plan, eq) end end
  paintBar(plan, st)
  paintIlvl(plan)
  paintStats(plan)
  paintSources(plan)
  if G.notes then
    local editable = not plan.readOnly
    G.notesFrame:SetShown(editable and G.mode ~= "narrow" or (G.overlay == "Notes"))
    if editable and not (G.notes.HasFocus and G.notes:HasFocus()) then
      G.notesSetting = true
      G.notes:SetText(plan.notes or "")
      G.notesSetting = false
    end
  end
  if next(G.pending) == nil and G.waiting and ev then G.waiting = false; ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
end
ns.GearPlan_Repaint = function() if G.shown then repaint() end end

-- ------------------------------------------------------------------ click modes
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

local showPin, openPicker
local function slotLink(btn)
  local v = btn.fpnView
  if not v then return nil end
  return v.link or ("item:" .. v.id)
end

local function onSlotClick(btn, button)
  local plan = G.plan
  if not plan then return end
  local act = GP.ClickAction(button, shiftDown(), dressDown(), chatOpen(), not plan.readOnly)
  G.lastAction = act
  local link = slotLink(btn)
  if act == "chat" then
    if link and ns.BIS_InsertLink then G.ownInsert = true; ns.BIS_InsertLink(link); G.ownInsert = false end
  elseif act == "pin" then
    if link then showPin(btn.fpnSlot, btn) end
  elseif act == "dress" then
    if link and type(DressUpItemLink) == "function" then pcall(DressUpItemLink, link) end
  elseif act == "pick" then
    openPicker(btn.fpnSlot)
  elseif act == "source" then
    local v = btn.fpnView
    if v and v.name and ns.Quests_Slash then ns.Quests_Slash(v.name) end
  end
end
ns.GearPlan_ClickSlot = function(slot, button) local b = G.slotBtns[slot]; if b then onSlotClick(b, button or "LeftButton") end end

local function onSlotEnter(btn)
  if not GameTooltip then return end
  GameTooltip:SetOwner(btn, btn.fpnRight and "ANCHOR_LEFT" or "ANCHOR_RIGHT")
  local v, pick = btn.fpnView, btn.fpnPick
  if v then
    if v.cached and v.link then GameTooltip:SetHyperlink(v.link)
    else
      GameTooltip:SetText(v.name, 1, 1, 1)
      GameTooltip:AddLine("Loading the item from the server...", 0.7, 0.7, 0.7)
    end
    local src = GP.SourceText(pick)
    if src then GameTooltip:AddLine("Source: " .. src, 0.9, 0.8, 0.5, true) end
    if pick and pick.src == "sim" then
      GameTooltip:AddLine(string.format("Sim pick: WoWSims Dec 3 sweep #%d, +%s DPS over the guide item", pick.simRank or 1, GP.FmtNum(pick.gain or 0)), 0.5, 0.8, 1, true)
    elseif pick and pick.src == "guide" then
      GameTooltip:AddLine("Guide pick: Notes BiS list (BISDB)", 0.8, 0.8, 0.5, true)
    end
    if btn.fpnEquipped then GameTooltip:AddLine("You have this equipped.", 0.12, 1, 0) end
    GameTooltip:AddLine("Shift-click: pinned stats vs equipped (chat box open: link in chat). Ctrl-click: dressing room. Right-click: source in Quests.", 0.6, 0.6, 0.6, true)
  else
    GameTooltip:SetText(GP.SLOT_LABEL[btn.fpnSlot], 1, 1, 1)
    if pick and pick.why then GameTooltip:AddLine(pick.why, 0.7, 0.7, 0.7, true) end
    if G.plan and not G.plan.readOnly then GameTooltip:AddLine("Click to pick an item, or shift-click an item link from your bags, the AH or chat.", 0.6, 0.6, 0.6, true) end
  end
  if pick and pick.flags then
    for _, f in ipairs(pick.flags) do
      GameTooltip:AddLine("Not used (sim artifact): " .. tostring(f.name) .. " - " .. tostring(f.why), 1, 0.5, 0.12, true)
    end
  end
  GameTooltip:Show()
end

-- ------------------------------------------------------------------ pinned stats window (shift-click)
local function equippedView(slot)
  if not GetInventoryItemLink then return nil end
  local ok, l = pcall(GetInventoryItemLink, "player", slot)
  l = ok and plain(l) or nil
  local id = idFromLink(l)
  if not id then return nil end
  local info = getInfo(id)
  if not info then waitFor(id) return { id = id, name = "Item " .. id, cached = false } end
  return { id = id, name = info.name, link = l, quality = info.quality, stats = statsOf(l), cached = true }
end

showPin = function(slot, owner)
  local btn = G.slotBtns[slot]
  local v = btn and btn.fpnView
  if not v then return end
  if not pin then
    pin = CreateFrame("GameTooltip", "ForeverPriceNotesGearPinTip", UIParent, "GameTooltipTemplate")
    pin:SetFrameStrata("DIALOG")
    if pin.EnableMouse then pin:EnableMouse(true) end
    if pin.SetMovable then pin:SetMovable(true) end
    if pin.SetClampedToScreen then pin:SetClampedToScreen(true) end
    if pin.RegisterForDrag then pin:RegisterForDrag("LeftButton") end
    pin:SetScript("OnDragStart", function(self) if self.StartMoving then self:StartMoving() end end)
    pin:SetScript("OnDragStop", function(self) if self.StopMovingOrSizing then self:StopMovingOrSizing() end end)
    local close = CreateFrame("Button", "ForeverPriceNotesGearPinClose", pin, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", pin, "TOPRIGHT", 1, 0)
    close:SetScript("OnClick", function() pin:Hide() end)
    pin.fpnClose = close
    -- Escape closes the pinned window (UISpecialFrames). Append only; never replace the table.
    if type(UISpecialFrames) == "table" then
      local present = false
      for i = 1, #UISpecialFrames do
        if UISpecialFrames[i] == "ForeverPriceNotesGearPinTip" then present = true end
      end
      if not present then UISpecialFrames[#UISpecialFrames + 1] = "ForeverPriceNotesGearPinTip" end
    end
  end
  G.pinSlot = slot
  pin:SetOwner(UIParent, "ANCHOR_NONE")
  pin:ClearAllPoints()
  local ox, oy = 400, 300
  if owner and owner.GetRight and owner.GetTop then ox, oy = tonumber(owner:GetRight()) or ox, tonumber(owner:GetTop()) or oy end
  pin:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", ox + 8, oy)
  if v.cached and v.link then pin:SetHyperlink(v.link) else pin:SetText(v.name, 1, 1, 1); pin:AddLine("Loading the item from the server...", 0.7, 0.7, 0.7) end
  local e = equippedView(slot)
  local rows
  if e and e.cached then
    rows = GP.Compare(v.stats or {}, e.stats or {}, _G)
    pin:AddLine(" ")
    pin:AddLine("Compared with your " .. GP.SLOT_LABEL[slot] .. ": " .. e.name, 1, 0.82, 0, true)
    if e.id == v.id then pin:AddLine("You have this item equipped.", 0.12, 1, 0) end
    for _, r in ipairs(rows) do
      local txt, hx = GP.Diff(r.diff)
      local cr, cg, cb = hexRGB(hx)
      pin:AddLine(txt .. " " .. r.label, cr, cg, cb)
    end
    if #rows == 0 then pin:AddLine("Same stats.", 0.6, 0.6, 0.6) end
  elseif e then
    pin:AddLine(" ")
    pin:AddLine("Your " .. GP.SLOT_LABEL[slot] .. " is loading; shift-click again in a moment.", 0.7, 0.7, 0.7, true)
  else
    pin:AddLine(" ")
    pin:AddLine("Nothing equipped in " .. GP.SLOT_LABEL[slot] .. ".", 0.7, 0.7, 0.7)
  end
  G.pinRows = rows
  pin:Show()
  if ns.RaiseMenu then ns.RaiseMenu(pin) end
end
ns.GearPlan_ShowPin = showPin

-- ------------------------------------------------------------------ plan bar actions
local function doCopy()
  local plan, st = currentPlan()
  if not st then return end
  local p, err = GP.Copy(st, plan)
  if not p then say(err) return end
  say("Copied to \"" .. p.name .. "\" - you can change it now.")
  repaint()
end

local function showConfirm(text, onYes)
  if not confirm then
    confirm = CreateFrame("Frame", "ForeverPriceNotesGearConfirm", panel)
    confirm:SetFrameLevel((panel:GetFrameLevel() or 1) + 40)
    confirm:EnableMouse(true)
    local bg = confirm:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(confirm); fill(bg, 0.05, 0.05, 0.07, 0.97)
    confirm.fpnText = confirm:CreateFontString(nil, "OVERLAY"); font(confirm.fpnText, "GameFontHighlightSmall")
    confirm.fpnText:SetPoint("TOPLEFT", confirm, "TOPLEFT", 10, -10); confirm.fpnText:SetPoint("TOPRIGHT", confirm, "TOPRIGHT", -10, -10)
    local function btn(label, x)
      local b = CreateFrame("Button", nil, confirm)
      b:SetSize(70, 20); b:SetPoint("BOTTOM", confirm, "BOTTOM", x, 8)
      local t = b:CreateTexture(nil, "BACKGROUND"); t:SetAllPoints(b); fill(t, 0.2, 0.2, 0.24, 1)
      local fs = b:CreateFontString(nil, "OVERLAY"); font(fs, "GameFontNormalSmall"); fs:SetPoint("CENTER"); fs:SetText(label)
      return b
    end
    confirm.fpnYes = btn("Delete", -40)
    confirm.fpnNo = btn("Cancel", 40)
    confirm.fpnNo:SetScript("OnClick", function() GP.DeleteCancel(G.st); confirm:Hide() end)
  end
  confirm:ClearAllPoints()
  confirm:SetPoint("CENTER", panel, "CENTER", 0, 0)
  confirm:SetSize(280, 84)
  confirm.fpnText:SetText(text)
  confirm.fpnYes:SetScript("OnClick", function() confirm:Hide(); onYes() end)
  confirm:Show()
  if ns.RaiseMenu then ns.RaiseMenu(confirm) end
end

local function doDelete()
  local plan, st = currentPlan()
  if not st or plan.readOnly then return end
  local q = GP.DeleteAsk(st, plan.id)
  if not q then return end
  showConfirm(q, function()
    if GP.DeleteConfirm(st, plan.id) then say("Deleted the plan \"" .. plan.name .. "\".") end
    repaint()
  end)
end
ns.GearPlan_Delete = doDelete
ns.GearPlan_ConfirmYes = function() if confirm and confirm:IsShown() then confirm.fpnYes:GetScript("OnClick")() end end
ns.GearPlan_ConfirmShown = function() return confirm ~= nil and confirm:IsShown() end

local function doRename()
  local plan, st = currentPlan()
  if not st or plan.readOnly then return end
  if not renameBox then
    renameBox = CreateFrame("Frame", "ForeverPriceNotesGearRename", panel)
    renameBox:SetFrameLevel((panel:GetFrameLevel() or 1) + 40)
    renameBox:EnableMouse(true)
    local bg = renameBox:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(renameBox); fill(bg, 0.05, 0.05, 0.07, 0.97)
    local lab = renameBox:CreateFontString(nil, "OVERLAY"); font(lab, "GameFontNormalSmall")
    lab:SetPoint("TOPLEFT", renameBox, "TOPLEFT", 8, -8); lab:SetText("New name (click the box, type, Enter):")
    local eb = CreateFrame("EditBox", "ForeverPriceNotesGearRenameBox", renameBox)
    eb:SetAutoFocus(false)
    eb:SetMaxLetters(GP.NAME_MAX)
    eb:SetPoint("TOPLEFT", renameBox, "TOPLEFT", 8, -26); eb:SetPoint("TOPRIGHT", renameBox, "TOPRIGHT", -8, -26); eb:SetHeight(20)
    if eb.SetFontObject and ChatFontNormal then eb:SetFontObject(ChatFontNormal) end
    local ebg = eb:CreateTexture(nil, "BACKGROUND"); ebg:SetAllPoints(eb); fill(ebg, 0.15, 0.15, 0.18, 1)
    eb:SetScript("OnMouseDown", function(self) self:SetFocus() end)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus(); renameBox:Hide() end)
    eb:SetScript("OnEnterPressed", function(self)
      local ok, err = GP.Rename(G.st, G.plan and G.plan.id, self:GetText())
      if not ok then say(err) return end
      self:ClearFocus(); renameBox:Hide(); repaint()
    end)
    renameBox.fpnEdit = eb
  end
  renameBox:ClearAllPoints()
  renameBox:SetPoint("TOP", panel, "TOP", 0, -26)
  renameBox:SetSize(260, 54)
  renameBox.fpnEdit:SetText(plan.name or "")
  renameBox:Show()
  if ns.RaiseMenu then ns.RaiseMenu(renameBox) end
end
ns.GearPlan_RenameTo = function(name) local ok, err = GP.Rename(G.st, G.plan and G.plan.id, name); if ok then repaint() end; return ok, err end

local menu
local function openPlanMenu()
  local st = store()
  if not st then return end
  if not menu then
    menu = CreateFrame("Frame", "ForeverPriceNotesGearPlanMenu", panel)
    menu:SetFrameLevel((panel:GetFrameLevel() or 1) + 40)
    menu:EnableMouse(true)
    local bg = menu:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(menu); fill(bg, 0.05, 0.05, 0.07, 0.97)
    menu.fpnRows = {}
  end
  local entries = { { id = "bis", label = (GP.SIDE_LABEL[st.side] or "BiS") .. " (read-only)" } }
  for _, p in ipairs(st.plans) do entries[#entries + 1] = { id = p.id, label = p.name } end
  for i, e in ipairs(entries) do
    local r = menu.fpnRows[i]
    if not r then
      r = CreateFrame("Button", nil, menu)
      r:SetHeight(18)
      local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(r); fill(hl, 1, 1, 1, 0.12)
      r.fpnLabel = r:CreateFontString(nil, "OVERLAY"); font(r.fpnLabel, "GameFontHighlightSmall")
      r.fpnLabel:SetPoint("LEFT", r, "LEFT", 6, 0); r.fpnLabel:SetPoint("RIGHT", r, "RIGHT", -6, 0)
      r.fpnLabel:SetJustifyH("LEFT"); if r.fpnLabel.SetWordWrap then r.fpnLabel:SetWordWrap(false) end
      menu.fpnRows[i] = r
    end
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", menu, "TOPLEFT", 2, -2 - (i - 1) * 18)
    r:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -2, -2 - (i - 1) * 18)
    r.fpnLabel:SetText(((st.active == e.id) and "> " or "") .. e.label)
    r:SetScript("OnClick", function() GP.Switch(st, e.id); menu:Hide(); repaint() end)
    r:Show()
  end
  for i = #entries + 1, #menu.fpnRows do menu.fpnRows[i]:Hide() end
  menu:ClearAllPoints()
  menu:SetPoint("TOPLEFT", G.picker, "BOTTOMLEFT", 0, -2)
  menu:SetSize(math.max(160, tonumber(G.picker:GetWidth()) or 160), #entries * 18 + 4)
  menu:Show()
  if ns.RaiseMenu then ns.RaiseMenu(menu) end
end
ns.GearPlan_Switch = function(id) local st = store(); if GP.Switch(st, id) then repaint() return true end return false end
ns.GearPlan_Copy = doCopy
ns.GearPlan_SetSide = function(side) local st = store(); GP.SetSide(st, side); if st then st.active = "bis" end; repaint() end

-- ------------------------------------------------------------------ slot picker (BiS list for the slot + search)
local searchIndex
local function buildIndex()
  if searchIndex then return searchIndex end
  local db = ns.BIS_DB and ns.BIS_DB()
  -- Do not cache an empty index from a search before BIS data is loaded.
  if not db then return {} end
  searchIndex = {}
  if type(db.items) == "table" then
    for id, it in pairs(db.items) do
      if type(it) == "table" and type(it[1]) == "string" then searchIndex[#searchIndex + 1] = { id = id, name = ns.BIS_CleanName and ns.BIS_CleanName(it[1]) or it[1] } end
    end
  end
  return searchIndex
end
ns.GearPlan_SearchIndex = buildIndex

local function setSlotItem(slot, id, src, name)
  local plan = G.plan
  if not plan or plan.readOnly then return false, "the BiS plan is read-only: Copy plan to change it" end
  local loc = instant(id)
  local info = getInfo(id)
  local ok, err = GP.SetSlot(plan, slot, id, loc, src, (info and info.name) or name)
  if not ok then say(err) return false, err end
  repaint()
  return true
end
ns.GearPlan_SetSlot = setSlotItem

local function fillPicker(slot, query)
  local list = {}
  if query and #query >= 2 then
    for _, h in ipairs(GP.Search(buildIndex(), query, 40)) do
      local loc = instant(h.id)
      if GP.SlotTakes(slot, loc) then list[#list + 1] = { id = h.id, name = h.name, why = "search" } end
    end
  else
    local bis = bisPlan(G.st and G.st.side or "nonraid")
    for _, r in ipairs((bis.alts and bis.alts[slot]) or {}) do list[#list + 1] = { id = r.id, name = r.name, quality = r.quality, why = "BiS list" } end
  end
  G.pickList = list
  local box = picker.fpnList
  for i = 1, math.max(#list, #G.pickRows) do
    local r = G.pickRows[i]
    local e = list[i]
    if e and i <= 12 then
      if not r then
        r = CreateFrame("Button", nil, box)
        r:SetHeight(16)
        local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(r); fill(hl, 1, 1, 1, 0.12)
        r.fpnLabel = r:CreateFontString(nil, "OVERLAY"); font(r.fpnLabel, "GameFontHighlightSmall")
        r.fpnLabel:SetPoint("LEFT", r, "LEFT", 4, 0); r.fpnLabel:SetPoint("RIGHT", r, "RIGHT", -4, 0)
        r.fpnLabel:SetJustifyH("LEFT"); if r.fpnLabel.SetWordWrap then r.fpnLabel:SetWordWrap(false) end
        G.pickRows[i] = r
      end
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", box, "TOPLEFT", 0, -(i - 1) * 16)
      r:SetPoint("TOPRIGHT", box, "TOPRIGHT", 0, -(i - 1) * 16)
      r.fpnLabel:SetText("|cff" .. qualityHex(e.quality or 1) .. e.name .. "|r")
      r:SetScript("OnClick", function() if setSlotItem(slot, e.id, "user", e.name) then picker:Hide() end end)
      r:Show()
    elseif r then r:Hide() end
  end
  picker.fpnEmpty:SetShown(#list == 0)
end

openPicker = function(slot)
  if not panel then return end
  if not picker then
    picker = CreateFrame("Frame", "ForeverPriceNotesGearPicker", panel)
    picker:SetFrameLevel((panel:GetFrameLevel() or 1) + 40)
    picker:EnableMouse(true)
    local bg = picker:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(picker); fill(bg, 0.05, 0.05, 0.07, 0.97)
    picker.fpnTitle = picker:CreateFontString(nil, "OVERLAY"); font(picker.fpnTitle, "GameFontNormalSmall")
    picker.fpnTitle:SetPoint("TOPLEFT", picker, "TOPLEFT", 8, -6)
    local eb = CreateFrame("EditBox", "ForeverPriceNotesGearSearch", picker)
    eb:SetAutoFocus(false)
    eb:SetPoint("TOPLEFT", picker, "TOPLEFT", 8, -22); eb:SetPoint("TOPRIGHT", picker, "TOPRIGHT", -28, -22); eb:SetHeight(18)
    if eb.SetFontObject and ChatFontNormal then eb:SetFontObject(ChatFontNormal) end
    local ebg = eb:CreateTexture(nil, "BACKGROUND"); ebg:SetAllPoints(eb); fill(ebg, 0.15, 0.15, 0.18, 1)
    eb:SetScript("OnMouseDown", function(self) self:SetFocus() end)
    eb:SetScript("OnEscapePressed", function(self)
      -- 0.13.1 (A): close the enchant menu / panel first, then clear focus.
      if ns.Enchant_HandleEscape and ns.Enchant_HandleEscape() then return end
      self:ClearFocus()
    end)
    eb:SetScript("OnTextChanged", function(self) if G.pickSlot then fillPicker(G.pickSlot, self:GetText()) end end)
    picker.fpnSearch = eb
    local close = CreateFrame("Button", nil, picker, "UIPanelCloseButton")
    close:SetPoint("TOPRIGHT", picker, "TOPRIGHT", 2, 2)
    close:SetScript("OnClick", function() picker:Hide() end)
    local list = CreateFrame("Frame", nil, picker)
    list:SetPoint("TOPLEFT", picker, "TOPLEFT", 8, -44); list:SetPoint("BOTTOMRIGHT", picker, "BOTTOMRIGHT", -8, 8)
    picker.fpnList = list
    picker.fpnEmpty = list:CreateFontString(nil, "OVERLAY"); font(picker.fpnEmpty, "GameFontDisableSmall")
    picker.fpnEmpty:SetPoint("TOPLEFT", list, "TOPLEFT", 0, 0); picker.fpnEmpty:SetText("Nothing found. Type 2+ letters of an item name, or shift-click an item link.")
    picker:SetScript("OnHide", function() G.pickSlot = nil; if picker.fpnSearch.ClearFocus then picker.fpnSearch:ClearFocus() end end)
  end
  G.pickSlot = slot
  picker.fpnTitle:SetText("Pick for " .. GP.SLOT_LABEL[slot] .. " (its BiS list, or search by name)")
  picker.fpnSearch:SetText("")
  picker:ClearAllPoints()
  picker:SetPoint("CENTER", panel, "CENTER", 0, 0)
  picker:SetSize(math.min(300, (tonumber(panel:GetWidth()) or 300) - 8), 44 + 12 * 16 + 10)
  fillPicker(slot, nil)
  picker:Show()
  if ns.RaiseMenu then ns.RaiseMenu(picker) end
end
ns.GearPlan_OpenPicker = openPicker
ns.GearPlan_PickerSearch = function(text) if picker and G.pickSlot then fillPicker(G.pickSlot, text) end return G.pickList end

-- ------------------------------------------------------------------ shift-click link intake (Core.lua tryInsert)
local function keyboardBusy()
  if GetCurrentKeyBoardFocus then
    local ok, f = pcall(GetCurrentKeyBoardFocus)
    if ok and f ~= nil then return true end
  end
  return false
end

function ns.GearPlan_WantsLink(link)
  if not G.shown or G.ownInsert or isSecret(link) or type(link) ~= "string" then return false end
  if not G.plan or G.plan.readOnly then return false end
  if keyboardBusy() or chatOpen() then return false end
  return idFromLink(link) ~= nil
end

function ns.GearPlan_TakeLink(link)
  if not ns.GearPlan_WantsLink(link) then return false end
  local id = idFromLink(link)
  local loc = instant(id)
  local slot = G.pickSlot
  if not slot or not GP.SlotTakes(slot, loc) then slot = GP.SlotForLoc(loc, G.plan) end
  if not slot then say("Shift-click a piece of gear (that item has no gear slot).") return false end
  local ok = setSlotItem(slot, id, "user")
  if ok and picker then picker:Hide() end
  return ok
end

-- ------------------------------------------------------------------ build + layout
local function makeButton(parent, label, w)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, GP.BAR_H)
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(b); fill(bg, 0.18, 0.18, 0.22, 1)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(b); fill(hl, 1, 1, 1, 0.12)
  local fs = b:CreateFontString(nil, "OVERLAY"); font(fs, "GameFontNormalSmall"); fs:SetPoint("CENTER"); fs:SetText(label)
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  b.fpnBg, b.fpnLabel = bg, fs
  return b
end

local function makeSlot(slot)
  local b = CreateFrame("Button", "ForeverPriceNotesGearSlot" .. slot, panel)
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  b.fpnSlot = slot
  local bg = b:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(b); fill(bg, 0.08, 0.08, 0.10, 0.9)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetAllPoints(b); fill(hl, 1, 1, 1, 0.08)
  b.fpnBorder = b:CreateTexture(nil, "BORDER")
  b.fpnIcon = b:CreateTexture(nil, "ARTWORK")
  b.fpnBadge = b:CreateFontString(nil, "OVERLAY"); font(b.fpnBadge, "GameFontHighlightSmall")
  b.fpnCheck = b:CreateTexture(nil, "OVERLAY"); fill(b.fpnCheck, 0.12, 1, 0, 0.9); b.fpnCheck:Hide()
  b.fpnName = b:CreateFontString(nil, "OVERLAY"); font(b.fpnName, "GameFontNormalSmall")
  b.fpnSub = b:CreateFontString(nil, "OVERLAY"); font(b.fpnSub, "GameFontHighlightSmall")
  for _, fs in ipairs({ b.fpnName, b.fpnSub }) do if fs.SetWordWrap then fs:SetWordWrap(false) end end
  local x = CreateFrame("Button", nil, b)
  x:SetSize(14, 14)
  local xfs = x:CreateFontString(nil, "OVERLAY"); font(xfs, "GameFontHighlightSmall"); xfs:SetPoint("CENTER"); xfs:SetText("x")
  local xbg = x:CreateTexture(nil, "BACKGROUND"); xbg:SetAllPoints(x); fill(xbg, 0.45, 0.10, 0.10, 0.9)
  x:SetScript("OnClick", function() if GP.ClearSlot(G.plan, slot) then repaint() end end)
  x:SetScript("OnEnter", function(self) if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText("Clear this slot"); GameTooltip:Show() end end)
  x:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  x:Hide()
  b.fpnClear = x
  -- 0.13.0 (Tim, Dec 9 2026): "E" opens the enchant list for this slot (Enchant.lua). Only slots that take enchants.
  if GP.ENCH_SLOT[slot] then
    local e = CreateFrame("Button", "ForeverPriceNotesGearEnch" .. slot, b)
    e:SetSize(14, 14)
    local efs = e:CreateFontString(nil, "OVERLAY"); font(efs, "GameFontHighlightSmall"); efs:SetPoint("CENTER"); efs:SetText("E")
    local ebg = e:CreateTexture(nil, "BACKGROUND"); ebg:SetAllPoints(e); fill(ebg, 0.30, 0.22, 0.55, 0.9)
    e:SetScript("OnClick", function() ns.GearPlan_OpenEnchants(slot) end)
    e:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetText("Enchants for this slot")
      local pick = ns.Enchant_Pick and ns.EnchantLogic and ns.EnchantLogic.Data() and ns.Enchant_Pick(slot) or nil
      local d = ns.EnchantLogic and ns.EnchantLogic.Data()
      if pick and d and d.entries[pick] then GameTooltip:AddLine("Chosen: " .. d.entries[pick].n, 1, 1, 1, true) end
      GameTooltip:AddLine("Best first for your spec, with stats, mats and AH prices.", 0.8, 0.8, 0.8, true)
      GameTooltip:Show()
    end)
    e:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b.fpnEnch = e
  end
  b:SetScript("OnClick", onSlotClick)
  b:SetScript("OnEnter", onSlotEnter)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return b
end

local function build()
  if panel or not api or not api.win or not CreateFrame then return panel end
  panel = CreateFrame("Frame", "ForeverPriceNotesGearPlan", api.win)
  panel:SetFrameLevel((api.win:GetFrameLevel() or 1) + 5)
  local bg = panel:CreateTexture(nil, "BACKGROUND"); bg:SetAllPoints(panel); fill(bg, 0.03, 0.03, 0.04, 0.96)
  local pl = panel:CreateFontString(nil, "OVERLAY"); font(pl, "GameFontNormalSmall"); pl:SetText("Plan:")
  G.planLabel = pl
  G.picker = makeButton(panel, "", 120)
  G.picker.fpnLabel:ClearAllPoints(); G.picker.fpnLabel:SetPoint("LEFT", G.picker, "LEFT", 6, 0); G.picker.fpnLabel:SetPoint("RIGHT", G.picker, "RIGHT", -16, 0)
  G.picker.fpnLabel:SetJustifyH("LEFT")
  G.picker:SetScript("OnClick", openPlanMenu)
  G.picker:SetScript("OnEnter", function(self) if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText("Switch plan"); GameTooltip:AddLine((G.plan and G.plan.name) or "", 1, 1, 1, true); GameTooltip:Show() end end)
  G.picker:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  G.copyBtn = makeButton(panel, "Copy plan", 72); G.copyBtn:SetScript("OnClick", doCopy)
  G.copyBtn:SetScript("OnEnter", function(self) if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText("Copy plan"); GameTooltip:AddLine("Make an editable copy of the plan showing (its items and notes).", 1, 1, 1, true); GameTooltip:Show() end end)
  G.copyBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  G.renameBtn = makeButton(panel, "Rename", 60); G.renameBtn:SetScript("OnClick", doRename)
  G.deleteBtn = makeButton(panel, "Delete", 54); G.deleteBtn:SetScript("OnClick", doDelete)
  G.toggle = {}
  for _, s in ipairs(GP.SIDES) do
    local b = makeButton(panel, GP.SIDE_LABEL[s], 92)
    b:SetScript("OnClick", function() ns.GearPlan_SetSide(s) end)
    b:SetScript("OnEnter", function(self) if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText(GP.SIDE_LABEL[s]); GameTooltip:AddLine("Switch the read-only BiS plan between the Non-Raid and Raid lists (remembered for this character).", 1, 1, 1, true); GameTooltip:Show() end end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    G.toggle[s] = b
  end
  G.ilvl = panel:CreateFontString(nil, "OVERLAY"); font(G.ilvl, "GameFontNormalSmall"); G.ilvl:SetJustifyH("LEFT")
  if G.ilvl.SetWordWrap then G.ilvl:SetWordWrap(false) end
  G.ilvlHit = CreateFrame("Frame", nil, panel) -- narrow panels cut the line; hover shows all of it
  G.ilvlHit:EnableMouse(true)
  G.ilvlHit:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Average item level")
    GameTooltip:AddLine(G.ilvlFull or "", 1, 1, 1, true)
    GameTooltip:AddLine("Same rule as the character sheet line (Settings).", 0.7, 0.7, 0.7, true)
    GameTooltip:Show()
  end)
  G.ilvlHit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  for _, s in ipairs(GP.ALL) do G.slotBtns[s] = makeSlot(s) end
  -- stats summary
  local sb = CreateFrame("Frame", "ForeverPriceNotesGearStats", panel)
  local sbg = sb:CreateTexture(nil, "BACKGROUND"); sbg:SetAllPoints(sb); fill(sbg, 0.07, 0.07, 0.09, 1)
  local st = sb:CreateFontString(nil, "OVERLAY"); font(st, "GameFontNormalSmall"); st:SetPoint("TOPLEFT", sb, "TOPLEFT", 6, -6); st:SetText("Plan vs equipped")
  local hd = sb:CreateFontString(nil, "OVERLAY"); font(hd, "GameFontDisableSmall"); hd:SetPoint("TOPRIGHT", sb, "TOPRIGHT", -6, -18); hd:SetText("plan  equipped  diff")
  G.statsMore = sb:CreateFontString(nil, "OVERLAY"); font(G.statsMore, "GameFontDisableSmall"); G.statsMore:SetPoint("BOTTOMLEFT", sb, "BOTTOMLEFT", 6, 4)
  G.statsEmpty = sb:CreateFontString(nil, "OVERLAY"); font(G.statsEmpty, "GameFontDisableSmall"); G.statsEmpty:SetPoint("TOPLEFT", sb, "TOPLEFT", 6, -32); G.statsEmpty:SetText("No stats yet.")
  sb:EnableMouse(true)
  sb:SetScript("OnEnter", function(self)
    if not GameTooltip or not G.lastCompare then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Plan vs equipped (totals of the item stats)")
    for _, r in ipairs(G.lastCompare) do
      local txt, hx = GP.Diff(r.diff)
      GameTooltip:AddDoubleLine(r.label .. "  " .. GP.FmtNum(r.plan) .. " / " .. GP.FmtNum(r.eq), "|cff" .. hx .. txt .. "|r", 1, 1, 1, 1, 1, 1)
    end
    GameTooltip:AddLine("Totals of what the game lists as item stats. Weapon damage, procs and set bonuses are not added.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  sb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  G.statsBox = sb
  -- notes box (editable plans): no focus until clicked (lesson 19)
  local nf = CreateFrame("ScrollFrame", "ForeverPriceNotesGearNotesScroll", panel)
  local nbg = nf:CreateTexture(nil, "BACKGROUND"); nbg:SetAllPoints(nf); fill(nbg, 0.07, 0.07, 0.09, 1)
  local eb = CreateFrame("EditBox", "ForeverPriceNotesGearNotes", nf)
  eb:SetAutoFocus(false)
  eb:SetMultiLine(true)
  eb:SetMaxLetters(GP.NOTES_MAX)
  if eb.SetFontObject and ChatFontNormal then eb:SetFontObject(ChatFontNormal) end
  eb:SetScript("OnMouseDown", function(self) self:SetFocus() end)
  eb:SetScript("OnEscapePressed", function(self)
    -- 0.13.1 (A): close the enchant menu / panel first, then clear focus.
    if ns.Enchant_HandleEscape and ns.Enchant_HandleEscape() then return end
    self:ClearFocus()
  end)
  local function fitNotes()
    if not G.notes or not G.notesFrame then return end
    local text = G.notes.GetText and G.notes:GetText() or ""
    if type(text) ~= "string" then text = "" end
    local lines = 1
    for _ in text:gmatch("\n") do lines = lines + 1 end
    local floorH = lines * 14 + 8
    local measured = 0
    -- Measure with a hidden FontString (same idea as Core.lua measureText),
    -- not EditBox:GetStringHeight.
    if not G.notesMeasure and G.notesFrame and G.notesFrame.CreateFontString then
      local fs = G.notesFrame:CreateFontString(nil, "BACKGROUND")
      if fs.SetFontObject and ChatFontNormal then pcall(fs.SetFontObject, fs, ChatFontNormal) end
      if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
      if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, true) end
      if fs.SetNonSpaceWrap then pcall(fs.SetNonSpaceWrap, fs, true) end
      if fs.Hide then fs:Hide() end
      G.notesMeasure = fs
    end
    local m = G.notesMeasure
    if m and m.SetWidth and m.SetText and m.GetStringHeight then
      local w = tonumber(G.notes.GetWidth and G.notes:GetWidth()) or 80
      m:SetWidth(math.max(8, w - 8))
      m:SetText(text)
      measured = tonumber(m:GetStringHeight()) or 0
    end
    local textH = measured
    if floorH > textH then textH = floorH end
    local view = tonumber(G.notesFrame.GetHeight and G.notesFrame:GetHeight()) or 40
    local want = math.max(view, math.ceil(textH))
    local cur = tonumber(G.notes.GetHeight and G.notes:GetHeight()) or 0
    if cur ~= want then G.notes:SetHeight(want) end
    if G.notesFrame.UpdateScrollChildRect then
      pcall(G.notesFrame.UpdateScrollChildRect, G.notesFrame)
    end
  end
  G.fitNotes = fitNotes
  eb:SetScript("OnTextChanged", function(self)
    if G.notesSetting then return end
    if G.plan and not G.plan.readOnly then GP.SetNotes(G.plan, self:GetText()) end
    fitNotes()
  end)
  nf:SetScrollChild(eb)
  nf:EnableMouse(true)
  nf:EnableMouseWheel(true)
  nf:SetScript("OnMouseWheel", function(self, delta)
    local cur = self.GetVerticalScroll and (tonumber(self:GetVerticalScroll()) or 0) or 0
    cur = cur - (tonumber(delta) or 0) * 20
    if cur < 0 then cur = 0 end
    local maxV = 0
    if self.GetVerticalScrollRange then maxV = tonumber(self:GetVerticalScrollRange()) or 0 end
    if cur > maxV then cur = maxV end
    if self.SetVerticalScroll then self:SetVerticalScroll(cur) end
  end)
  nf:SetScript("OnMouseDown", function() eb:SetFocus() end)
  G.notes, G.notesFrame = eb, nf
  -- 0.8.0: Sources list frame, its switch (medium) and button (narrow).
  local srb = CreateFrame("Frame", "ForeverPriceNotesGearSources", panel)
  local srbg = srb:CreateTexture(nil, "BACKGROUND"); srbg:SetAllPoints(srb); fill(srbg, 0.07, 0.07, 0.09, 1)
  local srt = srb:CreateFontString(nil, "OVERLAY"); font(srt, "GameFontNormalSmall"); srt:SetPoint("TOPLEFT", srb, "TOPLEFT", 6, -6); srt:SetText("Where each item comes from")
  G.srcTitle = srt
  G.srcMore = srb:CreateFontString(nil, "OVERLAY"); font(G.srcMore, "GameFontDisableSmall"); G.srcMore:SetPoint("BOTTOMLEFT", srb, "BOTTOMLEFT", 6, 4)
  G.srcEmpty = srb:CreateFontString(nil, "OVERLAY"); font(G.srcEmpty, "GameFontDisableSmall"); G.srcEmpty:SetPoint("TOPLEFT", srb, "TOPLEFT", 6, -24); G.srcEmpty:SetText("No items in this plan yet.")
  G.srcRows = {}
  srb:EnableMouse(true)
  srb:SetScript("OnEnter", function(self)
    if not GameTooltip or not G.srcLines then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText("Where each item comes from")
    for _, d in ipairs(G.srcLines) do
      if d.known then GameTooltip:AddDoubleLine(d.slot, d.text, 1, 0.82, 0, 1, 1, 1)
      else GameTooltip:AddDoubleLine(d.slot, d.text, 1, 0.82, 0, 1, 0.6, 0.2) end
    end
    GameTooltip:AddLine("From the drop, quest, craft and vendor data in Notes. A drop chance is shown only where the data has one.", 0.6, 0.6, 0.6, true)
    GameTooltip:Show()
  end)
  srb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  srb:Hide()
  G.srcBox = srb
  G.srcSwitch = makeButton(panel, "Sources", 58)
  G.srcSwitch:SetScript("OnClick", function()
    if G.srcMode == "overlay" then G.overlay = (G.overlay == "Sources") and "Stats" or "Sources" else G.srcView = not G.srcView end
    repaint()
  end)
  G.srcSwitch:SetScript("OnEnter", function(self)
    local onSrc = (G.srcMode == "overlay") and (G.overlay == "Sources") or (G.srcMode ~= "overlay" and G.srcView)
    if GameTooltip then GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText(onSrc and "Show Plan vs equipped stats" or "Show where each item comes from"); GameTooltip:Show() end
  end)
  G.srcSwitch:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  G.srcSwitch:Hide()
  -- 0.13.1 (Tim 14:28 EST): "Enchants" on the toggle row opens the enchant panel with the slot list at the top.
  G.enchantsBtn = makeButton(panel, "Enchants", 66)
  G.enchantsBtn:SetScript("OnClick", function() ns.GearPlan_OpenEnchantsList() end)
  G.enchantsBtn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM"); GameTooltip:SetText("Enchants")
    GameTooltip:AddLine("Open the enchant lists. Pick a slot at the top of the panel.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  G.enchantsBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  G.enchantsBtn:Hide()
  G.sourcesBtn = makeButton(panel, "Sources", 60)
  G.sourcesBtn:SetScript("OnClick", function() G.overlay = G.overlay ~= "Sources" and "Sources" or nil; repaint() end)
  G.sourcesBtn:Hide()
  G.statsBtn = makeButton(panel, "Stats", 56)
  G.notesBtn = makeButton(panel, "Notes", 56)
  G.statsBtn:SetScript("OnClick", function() G.overlay = G.overlay ~= "Stats" and "Stats" or nil; repaint() end)
  G.notesBtn:SetScript("OnClick", function() G.overlay = G.overlay ~= "Notes" and "Notes" or nil; repaint() end)
  -- events: only while shown (equipment) / while an item loads
  ev = CreateFrame("Frame")
  ev:SetScript("OnEvent", function(_, event, arg1)
    if event == "GET_ITEM_INFO_RECEIVED" then
      local id = tonumber(plain(arg1))
      if id and G.pending[id] then G.pending[id] = nil; schedule() end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
      schedule()
    end
  end)
  panel:Hide()
  return panel
end

local function at(f, r, ox, oy)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", panel, "TOPLEFT", ox + r.x, -(oy + r.y))
  f:SetSize(r.w, r.h)
end

placeAll = function(plan)
  local w = tonumber(panel:GetWidth()) or 0
  local h = tonumber(panel:GetHeight()) or 0
  if w <= 0 or h <= 0 then return end
  local L = GP.Layout(w - 8, h - 8, { editable = not plan.readOnly, planName = plan.name, overlay = G.overlay, srcView = G.srcView })
  G.layout = L
  G.mode = L.mode
  G.srcMode = GP.SourcesMode(L)
  if G.srcMode ~= "switch" then G.srcView = nil end
  if G.srcMode ~= "button" and G.srcMode ~= "overlay" and G.overlay == "Sources" then G.overlay = nil end
  local by = {}
  for _, r in ipairs(L.rects) do by[r.name] = r end
  local ox, oy = 4, 4
  if by.gpPlanLabel then at(G.planLabel, by.gpPlanLabel, ox, oy); G.planLabel:Show() else G.planLabel:Hide() end
  at(G.picker, by.gpPicker, ox, oy)
  at(G.copyBtn, by.gpCopy, ox, oy)
  G.copyBtn.fpnLabel:SetText(by.gpCopy.label)
  if by.gpRename then at(G.renameBtn, by.gpRename, ox, oy) end
  if by.gpDelete then at(G.deleteBtn, by.gpDelete, ox, oy) end
  if by.gpToggleNonRaid then
    at(G.toggle.nonraid, by.gpToggleNonRaid, ox, oy); at(G.toggle.raid, by.gpToggleRaid, ox, oy)
    G.toggle.nonraid.fpnText, G.toggle.raid.fpnText = by.gpToggleNonRaid.label, by.gpToggleRaid.label
    G.toggle.nonraid.fpnLabel:SetText(by.gpToggleNonRaid.label); G.toggle.raid.fpnLabel:SetText(by.gpToggleRaid.label)
  else
    G.toggle.nonraid:Hide(); G.toggle.raid:Hide()
  end
  at(G.ilvl, by.gpIlvl, ox, oy)
  at(G.ilvlHit, by.gpIlvl, ox, oy)
  for _, s in ipairs(GP.ALL) do
    local b, r = G.slotBtns[s], by["slot" .. s]
    at(b, r, ox, oy)
    local ic = r.icon
    b.fpnRight = r.rightSide
    b.fpnBorder:ClearAllPoints(); b.fpnIcon:ClearAllPoints(); b.fpnName:ClearAllPoints(); b.fpnSub:ClearAllPoints()
    b.fpnClear:ClearAllPoints(); b.fpnBadge:ClearAllPoints(); b.fpnCheck:ClearAllPoints()
    local iconX = r.rightSide and (r.w - ic - 2) or 2
    b.fpnBorder:SetPoint("TOPLEFT", b, "TOPLEFT", iconX - 1, -1); b.fpnBorder:SetSize(ic + 2, ic + 2)
    b.fpnIcon:SetPoint("TOPLEFT", b, "TOPLEFT", iconX, -2); b.fpnIcon:SetSize(ic, ic)
    b.fpnBadge:SetPoint("BOTTOMRIGHT", b.fpnIcon, "BOTTOMRIGHT", 0, 0)
    b.fpnCheck:SetPoint("TOPRIGHT", b.fpnIcon, "TOPRIGHT", 0, 0); b.fpnCheck:SetSize(6, 6)
    local eg = (b.fpnEnch and r.ench == "gutter") and (GP.ENCH_GUTTER or 16) or 0 -- 0.13.0: room for the "E" button next to the x
    local textX = r.rightSide and (18 + eg) or (ic + 8)
    local textW = r.w - ic - 8 - 18 - eg
    b.fpnName:SetPoint("TOPLEFT", b, "TOPLEFT", textX, -2); b.fpnName:SetWidth(textW)
    b.fpnSub:SetPoint("TOPLEFT", b, "TOPLEFT", textX, -15); b.fpnSub:SetWidth(textW)
    b.fpnName:SetJustifyH(r.rightSide and "RIGHT" or "LEFT"); b.fpnSub:SetJustifyH(r.rightSide and "RIGHT" or "LEFT")
    b.fpnSub:SetShown(r.h >= 26)
    b.fpnClear:SetPoint(r.rightSide and "TOPLEFT" or "TOPRIGHT", b, r.rightSide and "TOPLEFT" or "TOPRIGHT", r.rightSide and 2 or -2, -2)
    if b.fpnEnch then
      -- "gutter": next to the x; "shared" (narrow panels): the x's spot, shown while the x is hidden (paintSlot)
      local off = (r.ench == "gutter") and 18 or 2
      b.fpnEnchMode = r.ench
      b.fpnEnch:ClearAllPoints()
      b.fpnEnch:SetPoint(r.rightSide and "TOPLEFT" or "TOPRIGHT", b, r.rightSide and "TOPLEFT" or "TOPRIGHT", r.rightSide and off or -off, -2)
      b.fpnEnch:SetShown(r.ench == "gutter" or (r.ench == "shared" and not b.fpnClear:IsShown()))
    end
  end
  -- 0.8.0: Sources take the stats panel's place (medium, switched) or the overlay (narrow, Sources button).
  local srcR = (G.srcMode == "switch" and G.srcView and by.gpStats) or (G.overlay == "Sources" and by.gpOverlay) or nil
  local statsR = (not srcR) and (by.gpStats or (G.overlay == "Stats" and by.gpOverlay)) or nil
  if statsR then at(G.statsBox, statsR, ox, oy); G.statsBox.fpnW, G.statsBox.fpnH = statsR.w, statsR.h; G.statsBox:Show() else G.statsBox:Hide() end
  if srcR then at(G.srcBox, srcR, ox, oy); G.srcBox.fpnW, G.srcBox.fpnH = srcR.w, srcR.h; G.srcBox:Show() else G.srcBox:Hide() end
  if by.gpSrcSwitch then
    at(G.srcSwitch, by.gpSrcSwitch, ox, oy)
    local swl = by.gpSrcSwitch.label or (G.srcView and "Stats" or "Sources")
    if G.srcSwitch.fpnLabel then G.srcSwitch.fpnLabel:SetText(swl) elseif G.srcSwitch.SetText then G.srcSwitch:SetText(swl) end
    if G.srcSwitch.SetFrameLevel and G.srcBox.GetFrameLevel and G.statsBox.GetFrameLevel and panel.GetFrameLevel then
      -- above the stats / sources panel it sits on (both are children of the Gear Plan panel)
      G.srcSwitch:SetFrameLevel((panel:GetFrameLevel() or 1) + 26) -- above the boxes (panel + 1, or panel + 20 as an overlay)
    end
    G.srcSwitch:Show()
  else G.srcSwitch:Hide() end
  if by.gpSourcesBtn then at(G.sourcesBtn, by.gpSourcesBtn, ox, oy); G.sourcesBtn:Show() else G.sourcesBtn:Hide() end
  if by.gpEnchantsBtn and G.enchantsBtn then at(G.enchantsBtn, by.gpEnchantsBtn, ox, oy); G.enchantsBtn:Show() elseif G.enchantsBtn then G.enchantsBtn:Hide() end
  -- 0.8.0: a narrow-panel overlay (Stats, Notes or Sources) covers the slots: give it a frame level above them,
  -- so the slot rows never draw through it or take its clicks.
  if panel.GetFrameLevel then
    local base = (panel:GetFrameLevel() or 1)
    local over = by.gpOverlay ~= nil
    for _, f in ipairs({ G.statsBox, G.srcBox, G.notesFrame }) do
      if f and f.SetFrameLevel then f:SetFrameLevel(base + (over and 20 or 1)) end
    end
  end
  local notesR = by.gpNotes or (G.overlay == "Notes" and by.gpOverlay) or nil
  if notesR and not plan.readOnly then at(G.notesFrame, notesR, ox, oy); G.notes:SetWidth(notesR.w - 8); G.notesFrame:Show(); if G.fitNotes then G.fitNotes() end else G.notesFrame:Hide() end
  if by.gpStatsBtn then
    at(G.statsBtn, by.gpStatsBtn, ox, oy); G.statsBtn:Show()
    if by.gpNotesBtn then at(G.notesBtn, by.gpNotesBtn, ox, oy); G.notesBtn:Show() else G.notesBtn:Hide() end
  else G.statsBtn:Hide(); G.notesBtn:Hide() end
end

function ns.GearPlan_Build(win, pnApi)
  api = pnApi or {}
  api.win = win
  return nil -- built on first show (no work at login)
end

function ns.GearPlan_IsShown() return G.shown == true end

-- False in combat (including a thrown or secret InCombatLockdown). The paint
-- path and the tab-open path both use this so BISDB is not loaded in combat.
function ns.GearPlan_MayLoad()
  return not (ns.IsInCombat and ns.IsInCombat())
end

function ns.GearPlan_SetShown(want)
  want = want == true
  if want == G.shown then
    if want and api and api.layout then api.layout() end
    return
  end
  G.shown = want
  if want then
    if ns.Views_HideOthers then ns.Views_HideOthers("GearPlan") end -- 0.3.48: one place (Logic.lua)
    build()
    -- 0.8.0: the Sources lines read the one source store (drops with rates, quests, crafts, vendors), like
    -- the BiS window. Load it when the tab opens, never in combat (lesson 7); until then a slot says "Source loading".
    if ns.GearPlan_MayLoad() then
      if ns.RW and ns.RW.Load then pcall(ns.RW.Load) end
      if ns.Prof_Load then pcall(ns.Prof_Load) end
      if ns.Quest_EnsureLoaded then pcall(ns.Quest_EnsureLoaded) end
      if ns.QW and ns.QW.EnsureSpawns then pcall(ns.QW.EnsureSpawns) end
    end
    if ev then ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED") end
    if panel then panel:Show() end
  else
    if panel then panel:Hide() end
    if ev then ev:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED"); ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED"); G.waiting = false end
    if G.notes and G.notes.ClearFocus then G.notes:ClearFocus() end
    if picker then picker:Hide() end
    if menu then menu:Hide() end
    if ns.Enchant_Close then ns.Enchant_Close() end -- 0.13.0: the enchant panel closes with the tab
  end
  if api and api.onShownChanged then api.onShownChanged(G.shown) end
  if api and api.layout then api.layout() end
end

function ns.GearPlan_Layout(top)
  if not panel or not api or not api.win then return end
  if not G.shown then panel:Hide(); return end
  if type(top) == "number" then G.lastTop = top end
  top = G.lastTop or top or 78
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

-- 0.13.0: open the enchant list for one slot (Enchant.lua), with this plan's weapon type / off-hand kind.
function ns.GearPlan_OpenEnchants(slot)
  if not panel or not ns.Enchant_Open then return false end
  if picker then picker:Hide() end
  if menu then menu:Hide() end
  local plan = G.plan
  local pick = plan and plan.slots and plan.slots[slot] or nil
  local loc = pick and pick.id and instant(pick.id) or nil
  local twoHand = false
  if slot == 16 then twoHand = (pick and pick.twoHand) and true or loc == "INVTYPE_2HWEAPON" end
  local ck = ns.BIS_PlayerCharKey and ns.BIS_PlayerCharKey() or nil
  G.lastEnchSlot = slot
  return ns.Enchant_Open(slot, { parent = panel, slotLabel = GP.SLOT_LABEL[slot], twoHand = twoHand, equipLoc = loc,
    specKey = specKey(), charKey = ck, say = say,
    getDB = function() return api and api.getDB and api.getDB() or ForeverPriceNotesDB end })
end

-- 0.13.1: the toggle-row "Enchants" button. Opens the enchant panel with the slot list at the top; the slot
-- shown is the last slot used this session, else Head. The E buttons on the slots stay a shortcut.
local function slotWeaponInfo(slot)
  local plan = G.plan
  local pick = plan and plan.slots and plan.slots[slot] or nil
  local loc = pick and pick.id and instant(pick.id) or nil
  local twoHand = false
  if slot == 16 then twoHand = (pick and pick.twoHand) and true or loc == "INVTYPE_2HWEAPON" end
  return GP.SLOT_LABEL[slot], twoHand, loc
end

function ns.GearPlan_EnchantSlots()
  local out = {}
  for _, s in ipairs(GP.ALL) do
    if GP.ENCH_SLOT[s] then out[#out + 1] = { slot = s, label = GP.SLOT_LABEL[s] } end
  end
  return out
end

function ns.GearPlan_OpenEnchantsList()
  if not panel or not ns.Enchant_Open then return false end
  if picker then picker:Hide() end
  if menu then menu:Hide() end
  local slots = ns.GearPlan_EnchantSlots()
  local slot = G.lastEnchSlot
  local known = false
  for _, it in ipairs(slots) do if it.slot == slot then known = true end end
  if not known then slot = slots[1] and slots[1].slot end
  if not slot then return false end
  local label, twoHand, loc = slotWeaponInfo(slot)
  local ck = ns.BIS_PlayerCharKey and ns.BIS_PlayerCharKey() or nil
  return ns.Enchant_Open(slot, { parent = panel, slotLabel = label, twoHand = twoHand, equipLoc = loc,
    specKey = specKey(), charKey = ck, say = say, slotList = true, slots = slots, slotInfo = slotWeaponInfo,
    onSlot = function(sl) G.lastEnchSlot = sl end,
    openSlotMenu = true,
    getDB = function() return api and api.getDB and api.getDB() or ForeverPriceNotesDB end })
end

-- /pnotes gear: open the window on the Gear Plan tab.
function ns.GearPlan_Open()
  if api and api.open then api.open() end
  ns.GearPlan_SetShown(true)
end

-- 0.8.0 kit hooks: the Sources switch / button and what the Sources list shows.
function ns.GearPlan_SourcesForTest()
  return { mode = G.srcMode, view = G.srcView, overlay = G.overlay, switch = G.srcSwitch, button = G.sourcesBtn, statsBtn = G.statsBtn,
    box = G.srcBox, lines = G.srcLines, rows = G.srcRows, stats = G.statsBox }
end
