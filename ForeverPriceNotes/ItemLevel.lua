-- ForeverPriceNotes ItemLevel.lua (0.5.0, Tim, Dec 4 2026 17:49 / 17:53 EST): a small line
-- "Item Level 62.4" on the character sheet, centered just under the "Level 60 Human Paladin" line,
-- live on gear changes, movable / lockable like TacoTip's badge, with a reset.
-- 0.19.5: the same math on the Inspect window and on player hover tooltips.
-- 0.19.6: each gear item's own item level is in ItemLevelItems.lua.
-- 0.19.7: hover inspect never calls CheckInteractDistance, CanInspect, or
-- NotifyInspect in combat (Warsong Gulch ADDON_ACTION_BLOCKED).
-- The math is ns.ILVL (ItemLevelLogic.lua); the rule is written down there.
-- Our own frame, a child of PaperDollFrame, anchored below PaperDollLevelInfo (Camelot
-- PaperDollFrame.xml: 220x20, CENTER y-2 of the 36 px top strip). Nothing is written to a Blizzard
-- frame (lesson 1): post-hooks only (HookScript OnShow / OnHide on PaperDollFrame), no SetPoint on
-- anything but our own frame. Events are registered only while the character sheet is shown.
-- Inspect uses its own child of InspectPaperDollFrame / InspectFrame, same post-hook rules.
-- Hover tooltips use TooltipDataProcessor.AddTooltipPostCall only (never OnTooltipSetUnit).
-- No edit box, no SetFocus (lesson 19).
-- /pnotes ilvl on|off, lock|unlock, reset, rule classic|tacotip, inspect on|off, tooltip on|off,
-- itemtooltip on|off, slots on|off, bags on|off (saved in ForeverPriceNotesDB.ilvl).
local _, ns = ...

local IL = ns.ILVL
local S = { installed = false, frame = nil, dirty = true, shown = false, res = nil, alt = nil, drag = nil }
ns.ItemLevel_State = S
local wantedItemIds = {}

-- 18:55 fix (Tim's 18:46 screenshot + Camelot PaperDollFrame.xml:653): the model's zoom / rotate /
-- reset buttons (CharacterModelScene.ControlFrame, ModelSceneControlFrameTemplate, 32 px squares)
-- sit at TOP of the left pane y -40, right under the title. The line must fit in the 10 px gap
-- between the title text and those buttons: 12 px tall, starting 2 px inside the (empty) bottom of
-- the 20 px title frame, so it ends exactly at y 40 where the buttons start. Title text: 13..27.
local TOP_GAP = -2  -- px between the title frame's bottom and our line (negative = up into its empty bottom)
local PAD_W, LINE_H = 8, 12

local function isSecret(v)
  return issecretvalue and issecretvalue(v) or false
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

local function settings()
  local db = ForeverPriceNotesDB
  if type(db) ~= "table" then return {} end
  if type(db.ilvl) ~= "table" then db.ilvl = {} end
  return db.ilvl
end

function ns.ItemLevel_On() return settings().show ~= false end
function ns.ItemLevel_Locked() return settings().locked ~= false end
function ns.ItemLevel_Rule() return settings().rule == "classic" and "classic" or IL.DEFAULT_RULE end
function ns.ItemLevel_InspectWanted() return settings().inspect ~= false end
function ns.ItemLevel_TooltipWanted() return settings().tooltip ~= false end
function ns.ItemLevel_InspectOn() return ns.ItemLevel_On() and ns.ItemLevel_InspectWanted() end
function ns.ItemLevel_TooltipOn() return ns.ItemLevel_On() and ns.ItemLevel_TooltipWanted() end
function ns.ItemLevel_ItemTooltipWanted() return settings().itemtooltip ~= false end
function ns.ItemLevel_SlotsWanted() return settings().slots ~= false end
function ns.ItemLevel_BagsWanted() return settings().bags ~= false end
function ns.ItemLevel_ItemTooltipOn()
  return ns.ItemLevel_On() and ns.ItemLevel_ItemTooltipWanted()
end
function ns.ItemLevel_SlotsOn() return ns.ItemLevel_On() and ns.ItemLevel_SlotsWanted() end
function ns.ItemLevel_BagsOn() return ns.ItemLevel_On() and ns.ItemLevel_BagsWanted() end

-- ------------------------------------------------------------------ reading the gear
local function itemInfo(link)
  local ci = C_Item
  local fn = (type(ci) == "table" and ci.GetItemInfo) or GetItemInfo
  local name, _, _, level, _, _, _, _, loc = call(fn, link)
  return name, level, loc
end

local function itemIdOf(link)
  return tonumber(type(link) == "string" and link:match("item:(%d+)") or nil)
end

local function requestLoads(items)
  if type(items) ~= "table" then return false end
  local pending = false
  for _, it in pairs(items) do
    if type(it) == "table" and not it.cached and it.id then
      local ci = rawget(_G, "C_Item")
      local req = type(ci) == "table" and ci.RequestLoadItemDataByID or nil
      if type(req) == "function" then
        pending = true
        wantedItemIds[it.id] = true
        pcall(req, it.id)
      end
    end
  end
  return pending
end

-- items[slot] for a unit (default "player"), in the shape ns.ILVL.Compute takes.
-- Same 17 counted slots as the character sheet; shirt and tabard are read but
-- Compute skips them. Every client read is pcall + issecretvalue.
function ns.ItemLevel_ReadGear(unit)
  if unit == nil then unit = "player" end
  unit = IL.UnitToken(unit, issecretvalue)
  if not unit then return {} end
  local items = {}
  for s = 1, 19 do
    local link = call(GetInventoryItemLink, unit, s)
    if type(link) == "string" and link ~= "" then
      local name, level, loc = itemInfo(link)
      if name and type(level) == "number" then
        items[s] = { level = level, loc = loc, cached = true }
      else
        items[s] = { cached = false, id = itemIdOf(link) }
      end
    end
  end
  return items
end

function ns.ItemLevel_ComputeUnit(unit)
  local items = ns.ItemLevel_ReadGear(unit)
  local res = IL.ComputeGear(items, ns.ItemLevel_Rule())
  return res, items
end

-- ------------------------------------------------------------------ the line
local function paneSize()
  local pane = rawget(_G, "CharacterFrameLeftPaneHost")
  local w = pane and tonumber((call(pane.GetWidth, pane))) or 398
  local h = pane and tonumber((call(pane.GetHeight, pane))) or 464
  return w, h
end

-- The default spot's top edge below the left pane's top: title frame bottom + gap.
local function defaultTop()
  return 30 + TOP_GAP   -- title frame 10..30 (Camelot PaperDollFrame.xml) -> line 28..40, buttons from 40
end

local function place()
  local f = S.frame
  if not f then return end
  local st = settings()
  local w = f:GetWidth()
  local pw, ph = paneSize()
  local dx, dy = IL.Clamp(st.dx, st.dy, w, LINE_H, pw, ph, defaultTop())
  f:ClearAllPoints()
  local title = rawget(_G, "PaperDollLevelInfo")
  if title then
    f:SetPoint("TOP", title, "BOTTOM", dx, dy - TOP_GAP)
  else
    local pane = rawget(_G, "CharacterFrameLeftPaneHost") or f:GetParent()
    f:SetPoint("TOP", pane, "TOP", dx, dy - defaultTop())
  end
end
ns.ItemLevel_Place = place

local function paint()
  local f = S.frame
  if not f then return end
  local items = ns.ItemLevel_ReadGear()
  local rule = ns.ItemLevel_Rule()
  S.res = IL.Compute(items, rule)
  S.alt = IL.Compute(items, rule == "classic" and "tacotip" or "classic")
  S.taco = IL.TacoTipNumber(items)
  S.items = items
  local txt = IL.Text(S.res)
  if f.text:GetText() ~= txt then f.text:SetText(txt) end
  local w = math.ceil(f.text:GetStringWidth() or 0) + PAD_W
  if math.abs((f:GetWidth() or 0) - w) > 0.5 then f:SetWidth(w) end
  place()
  if S.res.pending > 0 then
    requestLoads(items)
    if not S.waiting then S.waiting = true; S.ev:RegisterEvent("GET_ITEM_INFO_RECEIVED") end
  elseif S.waiting then
    S.waiting = false
    S.ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
  end
end
ns.ItemLevel_Paint = paint

local function refreshLook()
  local f = S.frame
  if not f then return end
  if f.bg then
    if ns.ItemLevel_Locked() then f.bg:Hide() else f.bg:Show() end
  end
  if ns.ItemLevel_On() and S.shown then f:Show() else f:Hide() end
end

-- Events set a flag; one repaint on the next frame (only while the sheet is shown).
local function markDirty()
  S.dirty = true
  if S.ticker then S.ticker:Show() end
end

local function hoverLines()
  local r, a = S.res, S.alt
  local out = {}
  if not r then return out end
  out[#out + 1] = { IL.Text(r, true), 1, 0.82, 0 }
  if not r.ready then
    out[#out + 1] = {
      "Waiting for " .. r.pending .. " item" .. (r.pending == 1 and "" or "s") .. " to load from the game",
      1, 1, 1,
    }
  else
    out[#out + 1] = { "Average of " .. r.count .. " equipped item level" .. (r.count == 1 and "" or "s")
      .. " (shirt and tabard not counted)", 1, 1, 1, true }
  end
  if r.twoHandAlone then
    out[#out + 1] = { "Rule: " .. IL.RULE_TEXT[r.rule], 0.8, 0.8, 0.8, true }
    if a and a.ready then
      out[#out + 1] = {
        (a.rule == "classic" and "Counted twice" or "Counted once") .. ": " .. IL.Format(a.avg),
        0.8, 0.8, 0.8,
      }
    end
  end
  if S.taco then out[#out + 1] = { "TacoTip shows: " .. S.taco, 0.8, 0.8, 0.8 } end
  local gail = rawget(_G, "GetAverageItemLevel") -- in Camelot PaperDollFrame.lua, not in the API docs
  if type(gail) == "function" then
    local _, equipped = call(gail)
    if type(equipped) == "number" then
      out[#out + 1] = { "Game's own average: " .. IL.Format(equipped), 0.8, 0.8, 0.8 }
    end
  end
  if ns.ItemLevel_Locked() then
    out[#out + 1] = { "/pnotes ilvl unlock to move it, /pnotes ilvl reset to put it back", 0.6, 0.6, 0.6, true }
  else
    out[#out + 1] = {
      "Drag to move. /pnotes ilvl lock when done, /pnotes ilvl reset to put it back",
      0.6, 0.6, 0.6, true,
    }
  end
  return out
end
ns.ItemLevel_HoverLines = hoverLines

local function cursorUI()
  return IL.CursorUI(GetCursorPosition, function()
    if UIParent and UIParent.GetEffectiveScale then return UIParent:GetEffectiveScale() end
  end, issecretvalue)
end

local function build(parent)
  local f = CreateFrame("Frame", "ForeverPriceNotesItemLevel", parent)
  f:SetFrameLevel(110)  -- above the model scene (50), the top strip (50) and the item slots (100)
  f:SetSize(80, LINE_H)
  f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.text:SetPoint("CENTER", f, "CENTER", 0, 0)
  f.text:SetWordWrap(false)
  f.bg = f:CreateTexture(nil, "BACKGROUND")
  f.bg:SetAllPoints(f)
  f.bg:SetColorTexture(0, 0, 0, 0.45)
  f.bg:Hide()
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    for _, l in ipairs(hoverLines()) do GameTooltip:AddLine(l[1], l[2], l[3], l[4], l[5]) end
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function(self)
    if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
  end)
  local function dragUpdate(self)
    if not S.drag then
      self:SetScript("OnUpdate", nil)
      return
    end
    ns.ItemLevel_DragTo()
    if not S.drag then self:SetScript("OnUpdate", nil) end
  end
  f:SetScript("OnDragStart", function(self)
    if ns.ItemLevel_Locked() then return end
    local cx, cy = cursorUI()
    if not cx then
      S.drag = nil
      return
    end
    local st = settings()
    S.drag = { cx = cx, cy = cy, dx = tonumber(st.dx) or 0, dy = tonumber(st.dy) or 0 }
    self:SetScript("OnUpdate", dragUpdate)
  end)
  f:SetScript("OnDragStop", function(self)
    self:SetScript("OnUpdate", nil)
    if S.drag then ns.ItemLevel_DragTo(nil, nil, true) end
  end)
  return f
end

-- One drag step (cx/cy: cursor in UI units, read from the client when nil).
function ns.ItemLevel_DragTo(cx, cy, stop)
  local d = S.drag
  if not d or not S.frame then return end
  if cx == nil then cx, cy = cursorUI() end
  if cx == nil then S.drag = nil; return end
  local st = settings()
  local pw, ph = paneSize()
  st.dx, st.dy = IL.Clamp(d.dx + (cx - d.cx), d.dy + (cy - d.cy), S.frame:GetWidth(), LINE_H, pw, ph, defaultTop())
  place()
  if stop then S.drag = nil end
end

function ns.ItemLevel_Set(key, value)
  local st = settings()
  if key == "show" then st.show = value and true or false
  elseif key == "locked" then st.locked = value and true or false; if value then S.drag = nil end
  elseif key == "rule" then
    st.rule = (value == "classic") and "classic" or "tacotip"
    if ns.ItemLevel_ClearCache then ns.ItemLevel_ClearCache() end
  elseif key == "reset" then st.dx, st.dy = 0, 0; S.drag = nil
  elseif key == "inspect" then st.inspect = value and true or false
  elseif key == "tooltip" then st.tooltip = value and true or false
  elseif key == "itemtooltip" then st.itemtooltip = value and true or false
  elseif key == "slots" then st.slots = value and true or false
  elseif key == "bags" then st.bags = value and true or false
  end
  if S.frame then
    if key == "rule" then paint() else place() end
    refreshLook()
  end
  if ns.ItemLevel_InspectRefresh then ns.ItemLevel_InspectRefresh() end
  if ns.ItemLevel_ItemsRefresh then ns.ItemLevel_ItemsRefresh() end
end

local function onShow()
  S.shown = true
  if not ns.ItemLevel_On() then refreshLook(); return end
  S.ev:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
  S.ev:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
  paint()
  refreshLook()
end

local function onHide()
  S.shown = false
  S.drag = nil
  S.ev:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
  S.ev:UnregisterEvent("UNIT_INVENTORY_CHANGED")
  S.ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
  S.waiting = false
  if S.ticker then S.ticker:Hide() end
  if S.frame then S.frame:Hide() end
end

function ns.ItemLevel_Install()
  if S.installed then return true end
  local pd = rawget(_G, "PaperDollFrame")
  if not pd or type(pd.HookScript) ~= "function" then return false end
  S.installed = true
  S.frame = build(pd)
  S.frame:Hide()
  S.ticker = CreateFrame("Frame")
  S.ticker:Hide()
  S.ticker:SetScript("OnUpdate", function(self)
    self:Hide()
    if S.dirty and S.shown and ns.ItemLevel_On() then S.dirty = false; paint(); refreshLook() end
  end)
  pd:HookScript("OnShow", onShow)
  pd:HookScript("OnHide", onHide)
  if pd.IsVisible and pd:IsVisible() then onShow() end
  return true
end

-- A slash command switched it on or off while the sheet is open.
function ns.ItemLevel_Refresh()
  if S.frame then
    if S.shown and ns.ItemLevel_On() then onShow() else refreshLook() end
  end
  if ns.ItemLevel_InspectRefresh then ns.ItemLevel_InspectRefresh() end
  if ns.ItemLevel_ItemsRefresh then ns.ItemLevel_ItemsRefresh() end
end

local ev = CreateFrame("Frame")
S.ev = ev
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, arg1)
  if event == "PLAYER_LOGIN" then
    if ns.ItemLevel_Install() then self:UnregisterEvent("PLAYER_LOGIN") else self:RegisterEvent("ADDON_LOADED") end
    self:UnregisterEvent("PLAYER_LOGIN")
  elseif event == "ADDON_LOADED" then
    if ns.ItemLevel_Install() then self:UnregisterEvent("ADDON_LOADED") end
  elseif event == "UNIT_INVENTORY_CHANGED" then
    if arg1 == "player" then markDirty() end
  else
    markDirty()  -- PLAYER_EQUIPMENT_CHANGED, GET_ITEM_INFO_RECEIVED
  end
end)

-- ------------------------------------------------------------------ inspect window + hover tooltips (0.19.5)
local X = {
  installed = false, hooked = false, shown = false, frame = nil, unit = nil,
  cache = IL.CacheNew(), inspect = IL.InspectNew(),
  waitingItems = false, loadGuid = nil, loadUnit = nil, loadUntil = 0,
  readyGuid = nil, loadOurs = false, ourGuid = nil, lastRead = nil,
  wantedItemIds = wantedItemIds, debounceAt = 0, debounceQueued = false,
  confirmGuid = nil, loadGen = 0, tipsInstalled = false,
}
ns.ItemLevel_InspectState = X

local function now()
  return tonumber((call(rawget(_G, "GetTime")))) or 0
end

local function after(delay, fn)
  local ct = rawget(_G, "C_Timer")
  if type(ct) == "table" and type(ct.After) == "function" then
    pcall(ct.After, delay, fn)
    return
  end
  local t = CreateFrame("Frame")
  local left = delay
  t:SetScript("OnUpdate", function(self, elapsed)
    left = left - (tonumber(elapsed) or 0)
    if left <= 0 then
      self:SetScript("OnUpdate", nil)
      fn()
    end
  end)
end

local function inspectFrame()
  return rawget(_G, "InspectFrame")
end

local function inspectShown()
  local inf = inspectFrame()
  if not inf or type(inf.IsShown) ~= "function" then return false end
  local shown = call(inf.IsShown, inf)
  if shown == nil then return true end -- unreadable: fail closed, never steal Inspect
  return shown and true or false
end

local function inspectUnit()
  local inf = inspectFrame()
  if not inf then return nil end
  local ok, u = pcall(function() return inf.unit end)
  if not ok then return nil end
  return IL.UnitToken(u, issecretvalue)
end

local function unitGUID(unit)
  unit = IL.UnitToken(unit, issecretvalue)
  if not unit then return nil end
  return IL.GUIDKey(call(rawget(_G, "UnitGUID"), unit), issecretvalue)
end

local function isPlayerUnit(unit)
  unit = IL.UnitToken(unit, issecretvalue)
  if not unit then return false end
  return call(rawget(_G, "UnitIsPlayer"), unit) == true
end

local function isSelfUnit(unit)
  unit = IL.UnitToken(unit, issecretvalue)
  if not unit then return false end
  if unit == "player" then return true end
  return call(rawget(_G, "UnitIsUnit"), unit, "player") == true
end

local function findUnitByGUID(guid)
  guid = IL.GUIDKey(guid, issecretvalue)
  if not guid then return nil end
  local tokens = { "mouseover", "target", "focus" }
  for i = 1, #tokens do
    if unitGUID(tokens[i]) == guid then return tokens[i] end
  end
  for i = 1, 4 do
    local u = "party" .. i
    if unitGUID(u) == guid then return u end
  end
  for i = 1, 40 do
    local u = "raid" .. i
    if unitGUID(u) == guid then return u end
  end
  for i = 1, 40 do
    local u = "nameplate" .. i
    if unitGUID(u) == guid then return u end
  end
  return nil
end

local function maybeClearInspect()
  if not IL.ShouldClearInspect(X.loadOurs, inspectShown()) then return end
  local clearInspect = rawget(_G, "ClearInspectPlayer")
  if type(clearInspect) == "function" then pcall(clearInspect) end
  X.loadOurs = false
  X.ourGuid = nil
  X.readyGuid = nil
end

local function releaseIfOurs(completed)
  if IL.ShouldReleaseInspect(X.loadOurs, completed) then maybeClearInspect() end
end

local function cacheSettled(guid, res)
  if not IL.CanCacheOther(X.readyGuid, guid, res) then return false end
  return IL.CacheSet(X.cache, guid, res.avg, now())
end

local stopItemLoads, paintInspect

local function watchItemLoads(guid, unit)
  local already = X.waitingItems and X.loadGuid == guid
  X.waitingItems = true
  X.loadGuid = guid
  X.loadUnit = unit
  if X.ev then X.ev:RegisterEvent("GET_ITEM_INFO_RECEIVED") end
  if already then return end
  X.loadUntil = now() + IL.INSPECT_TIMEOUT
  X.loadGen = (X.loadGen or 0) + 1
  local gen = X.loadGen
  after(IL.INSPECT_TIMEOUT, function()
    if X.loadGen ~= gen then return end
    if IL.ItemLoadTimedOut(X.waitingItems, X.loadGuid, guid, now(), X.loadUntil) then
      stopItemLoads()
      releaseIfOurs(false)
      if X.shown then paintInspect() end
    end
  end)
end
ns.ItemLevel_WatchItemLoads = watchItemLoads

function stopItemLoads()
  X.waitingItems = false
  X.loadGuid, X.loadUnit, X.loadUntil = nil, nil, 0
  X.loadGen = (X.loadGen or 0) + 1
  if X.ev and not X.shown then X.ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
end

local function readUnit(unit)
  unit = IL.UnitToken(unit, issecretvalue)
  if not unit then return nil, nil end
  return ns.ItemLevel_ComputeUnit(unit)
end

local function noteRead(guid, res, confirmed)
  local prev = (type(X.lastRead) == "table" and X.lastRead.guid == guid) and X.lastRead or nil
  if type(res) == "table" and res.pending and res.pending > 0 then
    X.lastRead = { guid = guid, count = res.count, pending = res.pending, ready = res.ready }
    return false
  end
  local cur = res
  if type(res) == "table" then
    cur = { guid = guid, ready = res.ready, count = res.count, pending = res.pending, avg = res.avg }
  end
  if IL.CanCacheOther(X.readyGuid, guid, res) and IL.ReadSettled(prev, cur, confirmed) then
    cacheSettled(guid, res)
    X.lastRead = { guid = guid, count = res.count, pending = 0, ready = true }
    return true
  end
  if type(res) == "table" then
    X.lastRead = { guid = guid, count = res.count, pending = res.pending, ready = res.ready }
  end
  return false
end

local function inspectParent()
  return rawget(_G, "InspectPaperDollFrame") or inspectFrame()
end

local function placeInspect()
  local f = X.frame
  if not f then return end
  f:ClearAllPoints()
  local level = rawget(_G, "InspectLevelText")
  if level then
    f:SetPoint("TOP", level, "BOTTOM", 0, -2)
    return
  end
  local parent = inspectParent()
  if parent then
    f:SetPoint("TOP", parent, "TOP", 0, -36)
  end
end

local function showInspectText(txt)
  local f = X.frame
  if not f then return end
  if f.text:GetText() ~= txt then f.text:SetText(txt) end
  local w = math.ceil((f.text:GetStringWidth() or 0) + 8)
  if math.abs((f:GetWidth() or 0) - w) > 0.5 then f:SetWidth(w) end
  placeInspect()
  f:Show()
end

function paintInspect()
  local f = X.frame
  if not f then return end
  if not (X.shown and ns.ItemLevel_InspectOn()) then f:Hide(); return end
  local unit = inspectUnit()
  X.unit = unit
  local guid = unit and unitGUID(unit) or nil
  if not unit or not guid or X.readyGuid ~= guid then
    showInspectText(IL.InspectLine(nil, X.readyGuid, guid))
    return
  end
  local res, items = readUnit(unit)
  if res and res.pending > 0 then
    requestLoads(items)
    watchItemLoads(guid, unit)
  end
  showInspectText(IL.InspectLine(res, X.readyGuid, guid))
end

local function buildInspect(parent)
  local f = CreateFrame("Frame", "ForeverPriceNotesInspectItemLevel", parent)
  f:SetFrameLevel((tonumber((call(parent.GetFrameLevel, parent))) or 1) + 10)
  f:SetSize(90, 12)
  f.text = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
  f.text:SetPoint("CENTER", f, "CENTER", 0, 0)
  f.text:SetWordWrap(false)
  f:EnableMouse(false)
  f:Hide()
  return f
end

local function inspectPaperDoll()
  return rawget(_G, "InspectPaperDollFrame")
end

local function paperDollVisible()
  local pd = inspectPaperDoll()
  if not pd then return inspectShown() end
  local vis
  if type(pd.IsVisible) == "function" then vis = call(pd.IsVisible, pd) end
  if vis == nil and type(pd.IsShown) == "function" then vis = call(pd.IsShown, pd) end
  return vis and true or false
end

local function onInspectShow()
  if inspectPaperDoll() and not paperDollVisible() then return end
  X.shown = true
  if X.ev then
    X.ev:RegisterEvent("INSPECT_READY")
    X.ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  end
  paintInspect()
end

local function onInspectHide()
  X.shown = false
  X.unit = nil
  if X.frame then X.frame:Hide() end
  if X.ev and not X.waitingItems then
    X.ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
  end
end

local function onInspectFrameShow()
  X.readyGuid = nil
  X.loadOurs = false
  X.ourGuid = nil
  IL.InspectClear(X.inspect)
  if inspectParent() == inspectFrame() then
    X.shown = true
    if X.ev then
      X.ev:RegisterEvent("INSPECT_READY")
      X.ev:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    end
    paintInspect()
  end
end

local function onInspectFrameHide()
  X.readyGuid = nil
  X.loadOurs = false
  X.ourGuid = nil
  IL.InspectClear(X.inspect)
  if inspectParent() == inspectFrame() then
    onInspectHide()
  end
end

function ns.ItemLevel_InspectInstall()
  if X.installed then return true end
  local parent = inspectParent()
  if not parent or type(parent.HookScript) ~= "function" then return false end
  X.installed = true
  X.frame = buildInspect(parent)
  local inf = inspectFrame()
  if parent == inf then
    parent:HookScript("OnShow", onInspectFrameShow)
    parent:HookScript("OnHide", onInspectFrameHide)
    if parent.IsVisible and parent:IsVisible() then onInspectFrameShow() end
  else
    parent:HookScript("OnShow", onInspectShow)
    parent:HookScript("OnHide", onInspectHide)
    if inf and type(inf.HookScript) == "function" then
      inf:HookScript("OnShow", onInspectFrameShow)
      inf:HookScript("OnHide", onInspectFrameHide)
    end
    if parent.IsVisible and parent:IsVisible() then onInspectShow() end
  end
  X.hooked = true
  return true
end

function ns.ItemLevel_InspectRefresh()
  if not X.frame then return end
  if X.shown then paintInspect() elseif X.frame then X.frame:Hide() end
end

function ns.ItemLevel_ClearCache()
  X.cache = IL.CacheReset(X.cache)
end

local function inspectAddonLoaded()
  local addons = rawget(_G, "C_AddOns")
  local loadedFn = (type(addons) == "table" and addons.IsAddOnLoaded) or rawget(_G, "IsAddOnLoaded")
  if type(loadedFn) ~= "function" then return end
  local ok, loaded = pcall(loadedFn, "Blizzard_InspectUI")
  if ok and not isSecret(loaded) and loaded then ns.ItemLevel_InspectInstall() end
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

local function tooltipHasLine(tip)
  return IL.HasItemLevelLine(tooltipTexts(tip))
end

local function addTipLine(tip, res)
  if not tip or type(res) ~= "table" then return false end
  if tooltipHasLine(tip) then return false end
  local txt = IL.LineText(res, true)
  local ok = pcall(tip.AddLine, tip, txt, 1, 0.82, 0)
  return ok and true or false
end

local function tooltipUnit(tip, data)
  if tip and type(tip.GetUnit) == "function" then
    local ok, _, unit = pcall(tip.GetUnit, tip)
    if ok then
      unit = IL.UnitToken(unit, issecretvalue)
      if unit then return unit end
    end
  end
  local guid = nil
  if type(data) == "table" and not isSecret(data) then
    guid = IL.GUIDKey(rawget(data, "guid"), issecretvalue)
  end
  if guid then
    local found = findUnitByGUID(guid)
    if found then return found end
  end
  return nil
end

local function canInspectUnit(unit)
  unit = IL.UnitToken(unit, issecretvalue)
  if not unit then return false end
  local canInspect = rawget(_G, "CanInspect")
  local can = call(canInspect, unit, false)
  if can == nil then can = call(canInspect, unit) end
  return can == true
end

-- Fail closed: InCombatLockdown or UnitAffectingCombat("player") means combat.
-- An error or a secret return from either check is treated as combat so
-- CheckInteractDistance / CanInspect / NotifyInspect never run.
local function inCombat()
  if ns.IsInCombat and ns.IsInCombat() then return true end
  local affecting = rawget(_G, "UnitAffectingCombat")
  if type(affecting) ~= "function" then return false end
  local v = call(affecting, "player")
  if v == nil then return true end
  return v == true
end

local function inInspectRange(unit)
  if inCombat() then return nil end
  local checkDist = rawget(_G, "CheckInteractDistance")
  if type(checkDist) ~= "function" then return nil end
  local ok = call(checkDist, unit, 1)
  if ok == nil then return nil end
  return ok and true or false
end

local function queueInspect(unit, guid)
  if inCombat() then return false end
  if inspectShown() then return false end
  if IL.InspectExpire(X.inspect, now()) then releaseIfOurs(false) end
  if IL.InspectPendingLive(X.inspect, now()) then return false end
  local lastAt = X.inspect.lastAt or 0
  if (now() - lastAt) < IL.INSPECT_THROTTLE then return false end
  local canInspect = canInspectUnit(unit)
  if canInspect ~= true then return false end
  local inRange = inInspectRange(unit)
  local gateOk = IL.InspectGate({
    now = now(),
    lastAt = X.inspect.lastAt,
    pendingGuid = X.inspect.pendingGuid,
    pendingAt = X.inspect.pendingAt,
    inCombat = inCombat(),
    inspectShown = inspectShown(),
    canInspect = canInspect,
    inRange = inRange,
  })
  if not gateOk then return false end
  local notifyInspect = rawget(_G, "NotifyInspect")
  if type(notifyInspect) ~= "function" then return false end
  if not IL.InspectStart(X.inspect, guid, unit, now()) then return false end
  X.loadOurs = true
  X.ourGuid = guid
  X.readyGuid = nil
  X.lastRead = nil
  local ok = pcall(notifyInspect, unit)
  if not ok then
    IL.InspectClear(X.inspect)
    releaseIfOurs(false)
    return false
  end
  if X.ev then X.ev:RegisterEvent("INSPECT_READY") end
  return true
end

local function refreshOpenTooltip(guid, res)
  if ns.IsInCombat and ns.IsInCombat() then return end
  local tip = rawget(_G, "GameTooltip")
  if not tip or type(tip.IsShown) ~= "function" then return end
  if call(tip.IsShown, tip) ~= true then return end
  if not ns.ItemLevel_TooltipOn() then return end
  local unit = tooltipUnit(tip, nil)
  if not unit or not isPlayerUnit(unit) then return end
  local tipGuid = unitGUID(unit)
  if not IL.RefreshTooltipOK(false, tipGuid, guid) then return end
  if addTipLine(tip, res) then
    pcall(tip.Show, tip)
  end
end

function ns.ItemLevel_OnUnitTooltip(tip, data)
  if tip ~= rawget(_G, "GameTooltip") then return end
  if not ns.ItemLevel_TooltipOn() then return end
  if type(data) == "table" and isSecret(data) then return end
  local unit = tooltipUnit(tip, data)
  if not unit or not isPlayerUnit(unit) then return end
  if tooltipHasLine(tip) then return end
  if isSelfUnit(unit) then
    local res, items = ns.ItemLevel_ComputeUnit("player")
    if res and res.pending > 0 then requestLoads(items) end
    addTipLine(tip, res)
    return
  end
  local guid = unitGUID(unit)
  if not guid and type(data) == "table" then
    guid = IL.GUIDKey(rawget(data, "guid"), issecretvalue)
  end
  if not guid then return end
  if IL.InspectExpire(X.inspect, now()) then releaseIfOurs(false) end
  local cached = IL.CacheGet(X.cache, guid, now(), IL.CACHE_TTL)
  local plan = IL.TooltipPlan({
    cached = cached ~= nil,
    pending = IL.InspectPendingLive(X.inspect, now()) and X.inspect.pendingGuid == guid,
    canRequest = true,
  })
  if plan == "show" and cached then
    addTipLine(tip, { ready = true, avg = cached.avg, count = 1 })
  elseif plan == "request" and not inCombat() then
    queueInspect(unit, guid)
  end
end

local function installTooltips()
  if X.tipsInstalled then return end
  local tdp = rawget(_G, "TooltipDataProcessor")
  local e = rawget(_G, "Enum")
  local tt = e and rawget(e, "TooltipDataType")
  local kind = type(tt) == "table" and rawget(tt, "Unit") or nil
  if type(tdp) ~= "table" or type(tdp.AddTooltipPostCall) ~= "function" or kind == nil then return end
  X.tipsInstalled = true
  pcall(tdp.AddTooltipPostCall, kind, function(tip, data) pcall(ns.ItemLevel_OnUnitTooltip, tip, data) end)
end
ns.ItemLevel_InstallTooltips = installTooltips

local function finishOtherPlayer(guid, unit, confirmed)
  if not guid then
    releaseIfOurs(false)
    return nil
  end
  unit = unit or IL.UnitForGUID(X.loadUnit or X.inspect.pendingUnit, guid, unitGUID, findUnitByGUID, issecretvalue)
  if not unit or unitGUID(unit) ~= guid then
    releaseIfOurs(false)
    return nil
  end
  local res, items = readUnit(unit)
  if res and res.pending > 0 then
    requestLoads(items)
    watchItemLoads(guid, unit)
    noteRead(guid, res, false)
    return res
  end
  local settled = noteRead(guid, res, confirmed)
  if settled then
    refreshOpenTooltip(guid, res)
    if X.waitingItems then stopItemLoads() end
    maybeClearInspect()
  elseif not (res and res.ready and (res.count or 0) >= 1) then
    if not X.waitingItems then releaseIfOurs(false) end
  end
  return res
end

local function scheduleConfirm(guid)
  X.confirmGuid = guid
  after(IL.SETTLE_DELAY, function()
    if X.confirmGuid ~= guid or X.readyGuid ~= guid then return end
    local saved = X.loadUnit or (X.shown and inspectUnit() or X.inspect.pendingUnit)
    local unit = IL.UnitForGUID(saved, guid, unitGUID, findUnitByGUID, issecretvalue)
    if X.shown then
      local iu = inspectUnit()
      if iu and unitGUID(iu) == guid then unit = iu end
    end
    finishOtherPlayer(guid, unit, true)
    if X.shown then paintInspect() end
  end)
end

local function onInspectReady(guid)
  guid = IL.GUIDKey(guid, issecretvalue)
  if not guid then
    releaseIfOurs(false)
    return
  end
  X.readyGuid = guid
  if ns.ItemLevel_PaintInspectSlots then ns.ItemLevel_PaintInspectSlots() end
  if IL.ForeignInspectReady(X.loadOurs, X.ourGuid, guid) then
    X.loadOurs = false
    X.ourGuid = nil
  end
  local pending = IL.InspectMatch(X.inspect, guid)
  local ours = IL.OwnsBackgroundReady(pending, X.loadOurs, X.ourGuid, guid)
  if X.shown then
    local unit = inspectUnit()
    local uGuid = unit and unitGUID(unit) or nil
    if not unit or uGuid ~= guid then
      paintInspect()
      return
    end
    finishOtherPlayer(guid, unit, false)
    scheduleConfirm(guid)
    paintInspect()
    if pending then IL.InspectClear(X.inspect) end
    return
  end
  if ours then
    local unit = IL.UnitForGUID(X.inspect.pendingUnit or X.loadUnit, guid, unitGUID, findUnitByGUID, issecretvalue)
    IL.InspectClear(X.inspect)
    if not unit then
      releaseIfOurs(false)
      return
    end
    finishOtherPlayer(guid, unit, false)
    scheduleConfirm(guid)
    return
  end
  -- Another addon inspected; cache only after a settled read, never clear their inspect.
  local unit = findUnitByGUID(guid)
  if unit then
    finishOtherPlayer(guid, unit, false)
    scheduleConfirm(guid)
  end
end

local function flushItemInfo()
  X.debounceQueued = false
  X.debounceAt = now()
  if X.waitingItems and now() > (X.loadUntil or 0) then
    stopItemLoads()
    releaseIfOurs(false)
    if X.shown then paintInspect() end
    return
  end
  if X.waitingItems then
    local guid = X.loadGuid
    local unit = IL.UnitForGUID(X.loadUnit, guid, unitGUID, findUnitByGUID, issecretvalue)
    if not unit then
      stopItemLoads()
      releaseIfOurs(false)
    else
      X.loadUnit = unit
      finishOtherPlayer(guid, unit, false)
    end
  end
  if X.shown then paintInspect() end
end

local function onItemInfo(itemID)
  if itemID ~= nil and not IL.WantedItem(X.wantedItemIds, itemID) then return end
  if not X.waitingItems and not X.shown then return end
  if X.debounceQueued then return end
  X.debounceQueued = true
  after(IL.ITEM_DEBOUNCE, flushItemInfo)
end

local xev = CreateFrame("Frame")
X.ev = xev
xev:RegisterEvent("PLAYER_LOGIN")
xev:RegisterEvent("ADDON_LOADED")
xev:RegisterEvent("INSPECT_READY")
local function maybeUnregisterAddonLoaded(self)
  if X.installed and X.tipsInstalled then self:UnregisterEvent("ADDON_LOADED") end
end

xev:SetScript("OnEvent", function(self, event, arg1)
  if event == "PLAYER_LOGIN" then
    inspectAddonLoaded()
    installTooltips()
    self:UnregisterEvent("PLAYER_LOGIN")
    maybeUnregisterAddonLoaded(self)
  elseif event == "ADDON_LOADED" then
    if arg1 == "Blizzard_InspectUI" or not X.installed then inspectAddonLoaded() end
    if not X.tipsInstalled then installTooltips() end
    maybeUnregisterAddonLoaded(self)
  elseif event == "INSPECT_READY" then
    onInspectReady(arg1)
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    onItemInfo(arg1)
  end
end)
