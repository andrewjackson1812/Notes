-- ForeverPriceNotes ItemLevel.lua (0.5.0, Tim, Dec 4 2026 17:49 / 17:53 EST): a small line
-- "Item Level 62.4" on the character sheet, centered just under the "Level 60 Human Paladin" line,
-- live on gear changes, movable / lockable like TacoTip's badge, with a reset.
-- The math is ns.ILVL (ItemLevelLogic.lua); the rule is written down there.
-- Our own frame, a child of PaperDollFrame, anchored below PaperDollLevelInfo (Camelot
-- PaperDollFrame.xml: 220x20, CENTER y-2 of the 36 px top strip). Nothing is written to a Blizzard
-- frame (lesson 1): post-hooks only (HookScript OnShow / OnHide on PaperDollFrame), no SetPoint on
-- anything but our own frame. Events are registered only while the character sheet is shown.
-- No edit box, no SetFocus (lesson 19).
-- /pnotes ilvl on|off, lock|unlock, reset, rule classic|tacotip (saved in ForeverPriceNotesDB.ilvl).
local _, ns = ...

local IL = ns.ILVL
local S = { installed = false, frame = nil, dirty = true, shown = false, res = nil, alt = nil, drag = nil }
ns.ItemLevel_State = S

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

-- items[slot] for the player, in the shape ns.ILVL.Compute takes.
function ns.ItemLevel_ReadGear()
  local items = {}
  for s = 1, 19 do
    local link = call(GetInventoryItemLink, "player", s)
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
    for _, it in pairs(items) do
      if not it.cached and it.id and C_Item and C_Item.RequestLoadItemDataByID then
        pcall(C_Item.RequestLoadItemDataByID, it.id)
      end
    end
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
    out[#out + 1] = { "Waiting for " .. r.pending .. " item" .. (r.pending == 1 and "" or "s") .. " to load from the game", 1, 1, 1 }
  else
    out[#out + 1] = { "Average of " .. r.count .. " equipped item level" .. (r.count == 1 and "" or "s")
      .. " (shirt and tabard not counted)", 1, 1, 1, true }
  end
  if r.twoHandAlone then
    out[#out + 1] = { "Rule: " .. IL.RULE_TEXT[r.rule], 0.8, 0.8, 0.8, true }
    if a and a.ready then
      out[#out + 1] = { (a.rule == "classic" and "Counted twice" or "Counted once") .. ": " .. IL.Format(a.avg), 0.8, 0.8, 0.8 }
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
    out[#out + 1] = { "Drag to move. /pnotes ilvl lock when done, /pnotes ilvl reset to put it back", 0.6, 0.6, 0.6, true }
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
  elseif key == "rule" then st.rule = (value == "classic") and "classic" or "tacotip"
  elseif key == "reset" then st.dx, st.dy = 0, 0; S.drag = nil
  end
  if S.frame then
    if key == "rule" then paint() else place() end
    refreshLook()
  end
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
  if not S.frame then return end
  if S.shown and ns.ItemLevel_On() then onShow() else refreshLook() end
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
