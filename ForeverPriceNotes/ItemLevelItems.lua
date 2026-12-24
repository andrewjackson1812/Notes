-- ForeverPriceNotes ItemLevelItems.lua (0.19.6): each gear item's own item
-- level on item tooltips, character / inspect slot icons, and bag buttons.
-- Pure filters and formatting live in ItemLevelLogic.lua (ns.ILVL).
--
-- Taint (Forever 1.60.1): never write fields or call setters on Blizzard slot
-- frames or GameTooltip. Overlays are our own click-through frames, kept in
-- weak-keyed tables. Bag frames are found from plain tables and named globals
-- only (KeepMarks.lua / lesson 7): ContainerFrameContainer.ContainerFrames,
-- ContainerFrameN, ContainerFrameCombinedBags, rawget(frame, "Items").
-- Never ContainerFrameUtil_EnumerateContainerFrames, EnumerateValidItems,
-- GetBagSize, or ContainerFrameSettingsManager:GetBagsShown.
-- Tooltip lines are added at once so rebuilds do not flicker, except while a
-- bag-slot click is in progress (then one frame later).
-- /pnotes ilvl itemtooltip|slots|bags on|off (saved in ForeverPriceNotesDB.ilvl).
local _, ns = ...

local IL = ns.ILVL
local I = {
  installed = false, tipsInstalled = false, bagClick = false,
  paperShown = false, inspectShown = false,
  wanted = {}, failed = {},
}
ns.ItemLevel_ItemsState = I

local slotOverlays = setmetatable({}, { __mode = "k" })
local bagOverlays = setmetatable({}, { __mode = "k" })
local hookedFrames = setmetatable({}, { __mode = "k" })
local hookedSlots = setmetatable({}, { __mode = "k" })
local dirtyFrames = setmetatable({}, { __mode = "k" })
local tipDone = setmetatable({}, { __mode = "k" })

local deferFrame
local dirtyBags = false
local pendingTip, pendingTipData, pendingTipId, pendingTipLink

local function isSecret(v)
  local fn = rawget(_G, "issecretvalue")
  if type(fn) ~= "function" then return false end
  local ok, s = pcall(fn, v)
  return (not ok) or s == true
end

local function pass(ok, ...)
  if not ok then return nil end
  for i = 1, select("#", ...) do
    if isSecret((select(i, ...))) then return nil end
  end
  return ...
end

local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  return pass(pcall(fn, ...))
end

local function itemIdOf(link)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("item:(%d+)"))
end

local function requestLoad(id)
  id = tonumber(id)
  if not IL.CanRequestItem(I.failed, id) then return end
  I.wanted[id] = true
  local ci = rawget(_G, "C_Item")
  local req = type(ci) == "table" and ci.RequestLoadItemDataByID or nil
  if type(req) == "function" then pcall(req, id) end
end

-- Detailed level when the client has it, else GetItemInfo's 4th return.
local function readItem(linkOrId)
  if linkOrId == nil or isSecret(linkOrId) then return nil end
  local ci = rawget(_G, "C_Item")
  local infoFn = (type(ci) == "table" and ci.GetItemInfo) or rawget(_G, "GetItemInfo")
  local name, _, quality, infoLevel, _, _, _, _, loc, _, _, classID =
    call(infoFn, linkOrId)
  local detailed
  local detFn = type(ci) == "table" and ci.GetDetailedItemLevelInfo or nil
  if type(detFn) == "function" then
    detailed = call(detFn, linkOrId)
  end
  if (not loc or not classID) then
    local inst = (type(ci) == "table" and ci.GetItemInfoInstant)
      or rawget(_G, "GetItemInfoInstant")
    local _, _, _, iloc, _, iclass = call(inst, linkOrId)
    loc = loc or iloc
    classID = classID or iclass
  end
  local level = IL.PickItemLevel(detailed, infoLevel)
  local cached = name ~= nil and level ~= nil
  local id = type(linkOrId) == "number" and linkOrId or itemIdOf(linkOrId)
  if not cached and id then requestLoad(id) end
  return {
    name = name, quality = quality, level = level, loc = loc,
    classID = classID, cached = cached, id = id,
  }
end

local function tooltipTexts(tip)
  local texts = {}
  local n = tonumber((call(tip.NumLines, tip))) or 0
  local name = call(tip.GetName, tip)
  if type(name) ~= "string" then return texts end
  for i = 1, n do
    local fs = rawget(_G, name .. "TextLeft" .. i)
    if fs and type(fs.GetText) == "function" then
      local t = call(fs.GetText, fs)
      if type(t) == "string" then texts[#texts + 1] = t end
    end
  end
  return texts
end

local function tooltipItem(tip, data)
  local id, link
  if type(data) == "table" and not isSecret(data) then
    id = tonumber(IL.Plain(rawget(data, "id"), isSecret))
    local hyper = IL.Plain(rawget(data, "hyperlink"), isSecret)
    if type(hyper) == "string" then link = hyper end
  end
  if tip and type(tip.GetItem) == "function" then
    local _, tipLink = call(tip.GetItem, tip)
    if type(tipLink) == "string" then
      link = link or tipLink
      id = id or itemIdOf(tipLink)
    end
  end
  return id, link
end

local function inCombat()
  if ns.IsInCombat then return ns.IsInCombat() and true or false end
  local fn = rawget(_G, "InCombatLockdown")
  if type(fn) ~= "function" then return false end
  local ok, v = pcall(fn)
  if not ok or isSecret(v) then return true end
  return v == true
end

local function clearUncachedTip()
  I.uncachedTip, I.uncachedId, I.uncachedLink = nil, nil, nil
end

local function noteUncachedTip(tip, id, link)
  id = tonumber(id)
  if not tip or not id then return end
  I.uncachedTip = tip
  I.uncachedId = id
  I.uncachedLink = (type(link) == "string" and link ~= "") and link or nil
  requestLoad(id)
end

local function resizeTip(tip)
  if not tip or not tip.Show then return end
  if not IL.CanResizeTooltip(inCombat()) then return end
  pcall(tip.Show, tip)
end

local function addItemTipLine(tip, id, link)
  if not tip or not ns.ItemLevel_ItemTooltipOn or not ns.ItemLevel_ItemTooltipOn() then
    return false
  end
  if tip.IsForbidden and call(tip.IsForbidden, tip) then return false end
  if IL.HasItemLevelLine(tooltipTexts(tip)) then return false end
  local facts = readItem(link or id)
  if not facts or not facts.cached then
    noteUncachedTip(tip, id or (facts and facts.id), link)
    return false
  end
  if I.uncachedTip == tip then clearUncachedTip() end
  if not IL.ShowItemLevel(facts.loc, facts.classID, facts.level) then return false end
  local txt = IL.ItemLevelLine(facts.level)
  if not txt then return false end
  local r, g, b = IL.QualityRGB(facts.quality)
  local ok = pcall(tip.AddLine, tip, txt, r, g, b)
  return ok and true or false
end

local function scheduleDefer()
  if deferFrame and deferFrame.Show then deferFrame:Show() end
end

function ns.ItemLevel_OnItemTooltip(tip, data)
  if tip ~= rawget(_G, "GameTooltip") and tip ~= rawget(_G, "ItemRefTooltip") then
    return
  end
  if not ns.ItemLevel_ItemTooltipOn or not ns.ItemLevel_ItemTooltipOn() then return end
  if type(data) == "table" and isSecret(data) then return end
  local id, link = tooltipItem(tip, data)
  if not id and not link then return end
  local n = tonumber((call(tip.NumLines, tip))) or 0
  local last = tipDone[tip]
  if last and last.data == data and last.n == n then return end
  if I.bagClick then
    pendingTip, pendingTipData, pendingTipId, pendingTipLink = tip, data, id, link
    scheduleDefer()
    return
  end
  if addItemTipLine(tip, id, link) then
    tipDone[tip] = { data = data, n = tonumber((call(tip.NumLines, tip))) or 0 }
  end
end

local function installTooltips()
  if I.tipsInstalled then return end
  local tdp = rawget(_G, "TooltipDataProcessor")
  local e = rawget(_G, "Enum")
  local tt = e and rawget(e, "TooltipDataType")
  local kind = type(tt) == "table" and rawget(tt, "Item") or nil
  if type(tdp) ~= "table" or type(tdp.AddTooltipPostCall) ~= "function" or kind == nil then
    return
  end
  I.tipsInstalled = true
  pcall(tdp.AddTooltipPostCall, kind, function(tip, data)
    pcall(ns.ItemLevel_OnItemTooltip, tip, data)
  end)
end

-- ------------------------------------------------------------------ overlays

local function outlineFont(fs)
  if not fs or not fs.SetFont then return end
  local path, size
  local fontObj = rawget(_G, "GameFontNormalSmall") or rawget(_G, "NumberFontNormal")
  if fontObj and fontObj.GetFont then
    path, size = call(fontObj.GetFont, fontObj)
  end
  path = (type(path) == "string" and path ~= "") and path
    or rawget(_G, "STANDARD_TEXT_FONT") or "Fonts\\FRIZQT__.TTF"
  size = tonumber(size) or 11
  if size < 10 then size = 10 end
  pcall(fs.SetFont, fs, path, size, "OUTLINE")
end

local function ensureOverlay(store, anchor, parent, corner, x, y)
  local ov = store[anchor]
  if ov and ov.holder then return ov end
  local create = rawget(_G, "CreateFrame")
  if type(create) ~= "function" then return nil end
  if type(parent) ~= "table" then parent = rawget(_G, "UIParent") end
  local ok, holder = pcall(create, "Frame", nil, parent)
  if not ok or not holder then return nil end
  if holder.EnableMouse then holder:EnableMouse(false) end
  holder:SetSize(28, 12)
  local fs = holder:CreateFontString(nil, "OVERLAY")
  outlineFont(fs)
  fs:SetPoint("CENTER", holder, "CENTER", 0, 0)
  if fs.SetJustifyH then fs:SetJustifyH("CENTER") end
  ov = { holder = holder, text = fs, corner = corner, x = x, y = y }
  store[anchor] = ov
  return ov
end

local function layoutOverlay(ov, anchor, parent)
  local holder = ov.holder
  if type(parent) == "table" and holder.SetParent then
    local cur = holder.GetParent and holder:GetParent()
    if cur ~= parent then pcall(holder.SetParent, holder, parent) end
  end
  local level = 0
  if anchor.GetFrameLevel then
    level = tonumber((call(anchor.GetFrameLevel, anchor))) or 0
  end
  -- Below the AH Prices vendor dot (slot level + 10).
  if holder.SetFrameLevel then pcall(holder.SetFrameLevel, holder, level + 5) end
  holder:ClearAllPoints()
  holder:SetPoint(ov.corner, anchor, ov.corner, ov.x, ov.y)
end

local function paintOverlay(store, anchor, parent, corner, x, y, text, quality)
  if not text then
    local ov = store[anchor]
    if ov and ov.holder and ov.holder.Hide then ov.holder:Hide() end
    return
  end
  local ov = ensureOverlay(store, anchor, parent, corner, x, y)
  if not ov then return end
  layoutOverlay(ov, anchor, parent)
  if ov.text:GetText() ~= text then ov.text:SetText(text) end
  local r, g, b = IL.QualityRGB(quality)
  if ov.text.SetTextColor then ov.text:SetTextColor(r, g, b) end
  ov.holder:Show()
end

-- ------------------------------------------------------------------ paperdoll / inspect slots

local function slotButton(prefix, suffix)
  return rawget(_G, prefix .. suffix)
end

local function unitGuid(unit)
  unit = IL.UnitToken(unit, isSecret)
  if not unit then return nil end
  return IL.GUIDKey(call(rawget(_G, "UnitGUID"), unit), isSecret)
end

local function inspectFrame()
  return rawget(_G, "InspectFrame")
end

local function inspectIsShown()
  local inf = inspectFrame()
  if not inf or type(inf.IsShown) ~= "function" then return false end
  return call(inf.IsShown, inf) == true
end

local function inspectUnit()
  local inf = inspectFrame()
  if not inf then return nil end
  local ok, u = pcall(function() return inf.unit end)
  if not ok then return nil end
  return IL.UnitToken(u, isSecret)
end

local function paintUnitSlots(prefix, unit, parent)
  local getLink = rawget(_G, "GetInventoryItemLink")
  local getQuality = rawget(_G, "GetInventoryItemQuality")
  for i = 1, #IL.PAPERDOLL_SLOTS do
    local spec = IL.PAPERDOLL_SLOTS[i]
    local btn = slotButton(prefix, spec.suffix)
    if btn then
      local link = call(getLink, unit, spec.id)
      local text, quality
      if type(link) == "string" and link ~= "" then
        local facts = readItem(link)
        quality = call(getQuality, unit, spec.id)
        if quality == nil and facts then quality = facts.quality end
        if facts and facts.cached and IL.ShowItemLevel(facts.loc, facts.classID, facts.level) then
          text = IL.BadgeText(facts.level)
        end
      end
      paintOverlay(slotOverlays, btn, parent or (btn.GetParent and btn:GetParent()),
        IL.SLOT_CORNER, 0, 1, text, quality)
    end
  end
end

local function hidePrefixSlots(prefix)
  for i = 1, #IL.PAPERDOLL_SLOTS do
    local btn = slotButton(prefix, IL.PAPERDOLL_SLOTS[i].suffix)
    if btn then
      local ov = slotOverlays[btn]
      if ov and ov.holder and ov.holder.Hide then ov.holder:Hide() end
    end
  end
end

local function paintPaperdoll()
  if not (I.paperShown and ns.ItemLevel_SlotsOn and ns.ItemLevel_SlotsOn()) then
    hidePrefixSlots("Character")
    return
  end
  paintUnitSlots("Character", "player", rawget(_G, "PaperDollFrame"))
end

local function paintInspectSlots()
  if not (ns.ItemLevel_SlotsOn and ns.ItemLevel_SlotsOn()) then
    hidePrefixSlots("Inspect")
    return
  end
  local shown = inspectIsShown()
  I.inspectShown = shown
  local unit = shown and inspectUnit() or nil
  local guid = unit and unitGuid(unit) or nil
  local st = ns.ItemLevel_InspectState
  local readyGuid = type(st) == "table" and st.readyGuid or nil
  if not IL.InspectSlotsOK(shown, readyGuid, guid) then
    hidePrefixSlots("Inspect")
    return
  end
  paintUnitSlots("Inspect", unit, rawget(_G, "InspectPaperDollFrame") or inspectFrame())
end
ns.ItemLevel_PaintInspectSlots = paintInspectSlots

-- ------------------------------------------------------------------ bags

local function bagAndSlotOf(slot)
  if type(slot) ~= "table" then return nil, nil end
  local index
  if slot.GetID then index = tonumber((call(slot.GetID, slot))) end
  local bag
  if slot.GetBagID then bag = tonumber((call(slot.GetBagID, slot))) end
  if bag == nil then
    local parent = slot.GetParent and slot:GetParent()
    if parent and parent.GetID then bag = tonumber((call(parent.GetID, parent))) end
  end
  return bag, index
end

local function bagItem(bag, index)
  if type(bag) ~= "number" or type(index) ~= "number" then return nil end
  local cc = rawget(_G, "C_Container")
  if type(cc) == "table" and type(cc.GetContainerItemInfo) == "function" then
    local info = call(cc.GetContainerItemInfo, bag, index)
    if type(info) == "table" then
      local id = tonumber(IL.Plain(info.itemID, isSecret) or IL.Plain(info.itemId, isSecret))
      local link = IL.Plain(info.hyperlink, isSecret)
      local quality = tonumber(IL.Plain(info.quality, isSecret))
      if type(link) ~= "string" then link = nil end
      if id or link then return id, link, quality end
    end
  end
  local linkFn = (type(cc) == "table" and cc.GetContainerItemLink)
    or rawget(_G, "GetContainerItemLink")
  local link = call(linkFn, bag, index)
  if type(link) == "string" then return itemIdOf(link), link, nil end
  return nil
end

local function slotsOf(frame)
  local out = {}
  if type(frame) ~= "table" then return out end
  local items = rawget(frame, "Items")
  if type(items) == "table" then
    for i = 1, #items do
      if items[i] then out[#out + 1] = items[i] end
    end
    if #out > 0 then return out end
  end
  local name = frame.GetName and call(frame.GetName, frame)
  if type(name) == "string" then
    for i = 1, 36 do
      local s = rawget(_G, name .. "Item" .. i)
      if s then out[#out + 1] = s else break end
    end
  end
  return out
end

local function collectFrames()
  local seen, list = {}, {}
  local function add(frame)
    if type(frame) ~= "table" or seen[frame] then return end
    seen[frame] = true
    list[#list + 1] = frame
  end
  local container = rawget(_G, "ContainerFrameContainer")
  local blizzList = container and rawget(container, "ContainerFrames")
  if type(blizzList) == "table" then
    for _, frame in pairs(blizzList) do add(frame) end
  end
  local maxFrames = tonumber(rawget(_G, "NUM_CONTAINER_FRAMES")) or 13
  if maxFrames < 13 then maxFrames = 13 end
  for i = 1, maxFrames do add(rawget(_G, "ContainerFrame" .. i)) end
  add(rawget(_G, "ContainerFrameCombinedBags"))
  return list
end

local function slotIsShown(slot)
  if type(slot) ~= "table" or type(slot.IsShown) ~= "function" then return false end
  return call(slot.IsShown, slot) == true
end

local function paintBagButton(slot)
  local parent = slot.GetParent and slot:GetParent() or nil
  if not slotIsShown(slot) then
    paintOverlay(bagOverlays, slot, parent, IL.BAG_CORNER, -1, 1, nil)
    return
  end
  if not (ns.ItemLevel_BagsOn and ns.ItemLevel_BagsOn()) then
    paintOverlay(bagOverlays, slot, parent, IL.BAG_CORNER, -1, 1, nil)
    return
  end
  local bag, index = bagAndSlotOf(slot)
  local id, link, quality = bagItem(bag, index)
  local text
  if id or link then
    local facts = readItem(link or id)
    if facts then
      quality = quality or facts.quality
      if facts.cached and IL.ShowItemLevel(facts.loc, facts.classID, facts.level) then
        text = IL.BadgeText(facts.level)
      end
    end
  end
  paintOverlay(bagOverlays, slot, parent, IL.BAG_CORNER, -1, 1, text, quality)
end

local function onBagMouseDown()
  I.bagClick = true
end

local function onBagClickDone()
  I.bagClick = false
end

local function hookBagSlot(slot)
  if type(slot) ~= "table" or hookedSlots[slot] or not slot.HookScript then return end
  hookedSlots[slot] = true
  pcall(slot.HookScript, slot, "OnMouseDown", onBagMouseDown)
  pcall(slot.HookScript, slot, "OnClick", onBagClickDone)
  pcall(slot.HookScript, slot, "OnDragStart", onBagClickDone)
  pcall(slot.HookScript, slot, "OnLeave", onBagClickDone)
end

local function updateBagFrame(frame)
  local list = slotsOf(frame)
  for i = 1, #list do
    hookBagSlot(list[i])
    paintBagButton(list[i])
  end
end

local function scheduleBags(frame)
  if frame then dirtyFrames[frame] = true else dirtyBags = true end
  scheduleDefer()
end

local function hookBagFrame(frame)
  if type(frame) ~= "table" or hookedFrames[frame] then return end
  hookedFrames[frame] = true
  local hook = rawget(_G, "hooksecurefunc")
  if type(hook) == "function" and type(frame.UpdateItems) == "function" then
    pcall(hook, frame, "UpdateItems", function(self) scheduleBags(self) end)
  end
  if frame.HookScript then
    pcall(frame.HookScript, frame, "OnShow", function(self) scheduleBags(self) end)
    pcall(frame.HookScript, frame, "OnHide", function(self)
      local list = slotsOf(self)
      for i = 1, #list do
        local ov = bagOverlays[list[i]]
        if ov and ov.holder and ov.holder.Hide then ov.holder:Hide() end
      end
    end)
  end
  local list = slotsOf(frame)
  for i = 1, #list do hookBagSlot(list[i]) end
end

local function hookAllBags()
  local frames = collectFrames()
  for i = 1, #frames do hookBagFrame(frames[i]) end
  return frames
end

local function flushBags()
  local frames = hookAllBags()
  if dirtyBags then
    dirtyBags = false
    for i = 1, #frames do
      local fr = frames[i]
      local shown = true
      if fr.IsShown then shown = call(fr.IsShown, fr) == true end
      if shown then updateBagFrame(fr) end
    end
  end
  local pending = {}
  for fr in pairs(dirtyFrames) do
    pending[#pending + 1] = fr
    dirtyFrames[fr] = nil
  end
  for i = 1, #pending do updateBagFrame(pending[i]) end
  local live = {}
  for i = 1, #frames do
    local fr = frames[i]
    local shown = true
    if fr.IsShown then shown = call(fr.IsShown, fr) == true end
    if shown then
      local list = slotsOf(fr)
      for s = 1, #list do live[list[s]] = true end
    end
  end
  for slot, ov in pairs(bagOverlays) do
    if not IL.BagSlotLive(slotIsShown(slot), live[slot] == true) then
      if ov and ov.holder and ov.holder.Hide then ov.holder:Hide() end
    end
  end
end

local function flushDefer()
  if deferFrame and deferFrame.Hide then deferFrame:Hide() end
  local tip, data, id, link = pendingTip, pendingTipData, pendingTipId, pendingTipLink
  pendingTip, pendingTipData, pendingTipId, pendingTipLink = nil, nil, nil, nil
  if tip and (id or link) then
    local shown = tip.IsShown and call(tip.IsShown, tip)
    local curId, curLink = tooltipItem(tip, nil)
    if shown == true and IL.SameTooltipItem(id, link, curId, curLink)
        and IL.AsyncTipAddOK(inCombat())
        and addItemTipLine(tip, id, link) then
      tipDone[tip] = { data = data, n = tonumber((call(tip.NumLines, tip))) or 0 }
      -- Resize only a tooltip that is already shown (deferred path).
      resizeTip(tip)
    end
  end
  flushBags()
end

local function paintUncachedTip(loadedId, success)
  local tip = I.uncachedTip
  local pendingId = I.uncachedId
  if not tip or not pendingId then return end
  local shown = tip.IsShown and call(tip.IsShown, tip) == true
  local curId, curLink = tooltipItem(tip, nil)
  if not shown or not IL.SameTooltipItem(pendingId, I.uncachedLink, curId, curLink) then
    clearUncachedTip()
    return
  end
  if success == false then
    I.failed[pendingId] = true
    clearUncachedTip()
    return
  end
  if not IL.UncachedTipReady(pendingId, loadedId, success, shown, curId) then
    return
  end
  if not IL.AsyncTipAddOK(inCombat()) then
    -- Keep the pending record so the next hover or rebuild can add the line.
    return
  end
  if addItemTipLine(tip, pendingId, I.uncachedLink) then
    tipDone[tip] = { data = nil, n = tonumber((call(tip.NumLines, tip))) or 0 }
    resizeTip(tip)
    clearUncachedTip()
    return
  end
  local facts = readItem(I.uncachedLink or pendingId)
  if facts and facts.cached then clearUncachedTip() end
end

-- ------------------------------------------------------------------ install / refresh

local function paperDoll()
  return rawget(_G, "PaperDollFrame")
end

local function onPaperShow()
  I.paperShown = true
  paintPaperdoll()
end

local function onPaperHide()
  I.paperShown = false
  hidePrefixSlots("Character")
end

local function onInspectShow()
  I.inspectShown = true
  paintInspectSlots()
end

local function onInspectHide()
  I.inspectShown = false
  hidePrefixSlots("Inspect")
end

local function inspectInstall()
  local parent = rawget(_G, "InspectPaperDollFrame") or inspectFrame()
  if not parent or type(parent.HookScript) ~= "function" then return false end
  if I.inspectHooked then return true end
  I.inspectHooked = true
  parent:HookScript("OnShow", onInspectShow)
  parent:HookScript("OnHide", onInspectHide)
  local inf = inspectFrame()
  if inf and inf ~= parent and type(inf.HookScript) == "function" then
    inf:HookScript("OnShow", onInspectShow)
    inf:HookScript("OnHide", onInspectHide)
  end
  if parent.IsVisible and call(parent.IsVisible, parent) then onInspectShow() end
  return true
end

function ns.ItemLevel_ItemsRefresh()
  paintPaperdoll()
  paintInspectSlots()
  dirtyBags = true
  scheduleDefer()
end

function ns.ItemLevel_ItemsInstall()
  if I.installed then return true end
  local pd = paperDoll()
  if not pd or type(pd.HookScript) ~= "function" then return false end
  I.installed = true
  pd:HookScript("OnShow", onPaperShow)
  pd:HookScript("OnHide", onPaperHide)
  if pd.IsVisible and call(pd.IsVisible, pd) then onPaperShow() end
  inspectInstall()
  installTooltips()
  if not deferFrame then
    local create = rawget(_G, "CreateFrame")
    if type(create) == "function" then
      deferFrame = create("Frame")
      deferFrame:SetScript("OnUpdate", flushDefer)
      deferFrame:Hide()
    end
  end
  hookAllBags()
  dirtyBags = true
  scheduleDefer()
  return true
end

local function inspectAddonLoaded()
  local addons = rawget(_G, "C_AddOns")
  local loadedFn = (type(addons) == "table" and addons.IsAddOnLoaded)
    or rawget(_G, "IsAddOnLoaded")
  if type(loadedFn) ~= "function" then return end
  local ok, loaded = pcall(loadedFn, "Blizzard_InspectUI")
  if ok and not isSecret(loaded) and loaded then inspectInstall() end
end

local createFrame = rawget(_G, "CreateFrame")
local ev = type(createFrame) == "function" and createFrame("Frame") or nil
if ev then
  I.ev = ev
  ev:Hide()
  ev:RegisterEvent("PLAYER_LOGIN")
  ev:RegisterEvent("ADDON_LOADED")
  ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  ev:RegisterEvent("UNIT_INVENTORY_CHANGED")
  ev:RegisterEvent("INSPECT_READY")
  ev:RegisterEvent("BAG_UPDATE_DELAYED")
  ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  ev:SetScript("OnEvent", function(self, event, arg1, arg2)
    if event == "PLAYER_LOGIN" then
      ns.ItemLevel_ItemsInstall()
      inspectAddonLoaded()
      self:UnregisterEvent("PLAYER_LOGIN")
    elseif event == "ADDON_LOADED" then
      if arg1 == "Blizzard_InspectUI" or not I.inspectHooked then inspectAddonLoaded() end
      if not I.installed then ns.ItemLevel_ItemsInstall() end
      if not I.tipsInstalled then installTooltips() end
      if IL.ShouldDropAddonLoaded(I.installed, I.tipsInstalled, I.inspectHooked) then
        self:UnregisterEvent("ADDON_LOADED")
      end
    elseif event == "PLAYER_EQUIPMENT_CHANGED" then
      paintPaperdoll()
    elseif event == "UNIT_INVENTORY_CHANGED" then
      if arg1 == "player" then paintPaperdoll() end
      if I.inspectShown then paintInspectSlots() end
    elseif event == "INSPECT_READY" then
      paintInspectSlots()
    elseif event == "BAG_UPDATE_DELAYED" then
      dirtyBags = true
      scheduleDefer()
    elseif event == "GET_ITEM_INFO_RECEIVED" then
      -- Paint only. Never start or clear an inspect from this event.
      local id = tonumber(arg1)
      if not IL.ItemInfoWanted(I.wanted, I.uncachedId, id) then return end
      if id then I.wanted[id] = nil end
      if arg2 == false then
        if id then I.failed[id] = true end
        if id and I.uncachedId == id then clearUncachedTip() end
        return
      end
      paintPaperdoll()
      paintInspectSlots()
      dirtyBags = true
      scheduleDefer()
      paintUncachedTip(arg1, arg2)
    end
  end)
end
