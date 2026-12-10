-- ForeverPriceNotes MapSplit.lua (0.5.0, Tim, Dec 4 2026 18:42 EST): a draggable divider between
-- the in-window map and the notes (or Quests) column. Drag toward the map = bigger notes; drag
-- the other way = bigger map. Visible grab handle, resize cursor on hover, minimum widths for
-- both panes (LayoutPlan.lua MapSplit_Limits), the split is saved (ForeverPriceNotesDB.mapSplit,
-- a share of the window width, so it stays proportional when the window is resized), and a
-- reset to the default (double-click the divider, Settings, or /pnotes split reset).
-- The map keeps its zoom and pan and pins stay on their map point after the resize
-- (MapZoomLogic MapZoom_Rebase, used by Map.lua currentFit).
-- Lessons: 0.3.56 (a drag ends when the left button is up, never on OnLeave: the cursor leaves
-- the 6 px handle while dragging); 19 (a Button, no EditBox, never SetFocus / EnableKeyboard);
-- 1 (our own frame only; SetCursor / ResetCursor are plain cursor calls, under pcall).
-- Unconfirmed until in game: the cursor name "UI_RESIZE_CURSOR" is used by Blizzard's
-- PanelResizeButtonMixin (SharedXML/Mainline); if Forever has no such cursor, SetCursor
-- returns false and the normal arrow stays (the handle and tooltip still show it can be dragged).
local _, ns = ...

local S = { frame = nil, ticker = nil, drag = nil, layout = nil, win = nil, hover = false }
ns.MapSplit_State = S

local function isSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function db()
  local d = ForeverPriceNotesDB
  if type(d) ~= "table" then return nil end
  return d
end

local function say(msg)
  if ns.Say then ns.Say(msg) return end
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
    DEFAULT_CHAT_FRAME:AddMessage("|cff88ccffNotes:|r " .. tostring(msg))
  end
end

local function num(v)
  if isSecret(v) then return nil end
  return tonumber(v)
end

-- Read the saved split into the live value Layout_MapWidth uses.
function ns.MapSplit_Load()
  local d = db()
  ns.mapSplitShare = ns.MapSplit_ValidShare and ns.MapSplit_ValidShare(d and d.mapSplit) or nil
  return ns.mapSplitShare
end

function ns.MapSplit_Share()
  return ns.mapSplitShare
end

local function relayout()
  if S.layout then S.layout() elseif ns.Map_Layout then ns.Map_Layout() end
end

local function save(share)
  share = ns.MapSplit_ValidShare and ns.MapSplit_ValidShare(share) or nil
  ns.mapSplitShare = share
  local d = db()
  if d then d.mapSplit = share end
end

function ns.MapSplit_Reset(quiet)
  save(nil)
  relayout()
  if not quiet then say("Map and notes split reset to the default.") end
end

-- Keep the split that is showing now (Settings "on" without a drag): same widths, now saved.
function ns.MapSplit_Keep()
  local winW = S.win and num(S.win:GetWidth()) or nil
  local mapW
  if winW and S.frame and S.frame:IsShown() and ns.Map_ReservedWidth then
    mapW = ns.Map_ReservedWidth()
  else
    -- Window not built or map hidden: keep the default split of the default (or saved) size.
    local d = db()
    winW = winW or (d and type(d.window) == "table" and num(d.window.width)) or ns.WINDOW_DEFAULT_W or 720
    mapW = ns.MapSplit_DefaultWidth and ns.MapSplit_DefaultWidth(winW, false) or nil
  end
  if winW and winW > 0 and mapW and mapW > 0 then save(mapW / winW) end
  relayout()
end

-- SetCursor / ResetCursor are in Forever's GameCursorDocumentation (not in the kit's global list).
-- SetCursor / ResetCursor are in Forever's GameCursorDocumentation (not in the kit's global list).
local function setCursor(on)
  local set, reset = rawget(_G, "SetCursor"), rawget(_G, "ResetCursor")
  if on then
    if type(set) == "function" then pcall(set, "UI_RESIZE_CURSOR") end
  elseif type(reset) == "function" then
    pcall(reset)
  elseif type(set) == "function" then
    pcall(set, nil)
  end
end

local function cursorX()
  if not GetCursorPosition then return nil end
  local ok, x = pcall(GetCursorPosition)
  if not ok then return nil end
  x = num(x)
  if not x then return nil end
  local scale = S.win and S.win.GetEffectiveScale and num(S.win:GetEffectiveScale()) or 1
  if not scale or scale <= 0 then scale = 1 end
  return x / scale
end

local function leftButtonHeld()
  if not IsMouseButtonDown then return true end
  local ok, down = pcall(IsMouseButtonDown, "LeftButton")
  if not ok or isSecret(down) then return true end
  return down == true
end

local function paintHandle()
  local f = S.frame
  if not f then return end
  local a = (S.drag or S.hover) and 0.95 or 0.55
  if f.fpnBar and f.fpnBar.SetColorTexture then f.fpnBar:SetColorTexture(0.55, 0.50, 0.28, a) end
end

local function finishDrag()
  if not S.drag then return end
  S.drag = nil
  if S.ticker then S.ticker:Hide() end
  if not S.hover then setCursor(false) end
  paintHandle()
end

local function dragTick()
  local d = S.drag
  if not d then if S.ticker then S.ticker:Hide() end return end
  if not leftButtonHeld() then finishDrag() return end
  local x = cursorX()
  if not x then return end
  local share, mapW = ns.MapSplit_FromDrag(d.winW, d.quests, d.startMapW, x - d.startX)
  if mapW ~= d.lastMapW then
    d.lastMapW = mapW
    save(share)
    relayout()
  end
end

local function startDrag()
  local winW = S.win and num(S.win:GetWidth()) or nil
  local mapW = ns.Map_ReservedWidth and ns.Map_ReservedWidth() or nil
  local x = cursorX()
  if not winW or not mapW or not x then return end
  S.drag = { startX = x, startMapW = mapW, winW = winW, lastMapW = mapW,
    quests = ns.Views_NotesCovered and ns.Views_NotesCovered() and true or false }
  setCursor(true)
  paintHandle()
  if S.ticker then S.ticker:Show() end
end

-- Built once with the map panel (Map.lua ns.Map_Build). layoutFn re-lays the whole window.
function ns.MapSplit_Build(win, layoutFn)
  if S.frame or not win or not CreateFrame then return S.frame end
  S.win = win
  S.layout = layoutFn
  ns.MapSplit_Load()
  local f = CreateFrame("Button", "ForeverPriceNotesMapDivider", win)
  f:SetWidth(ns.MAP_SPLIT_DIVIDER_W or 6)
  f:EnableMouse(true)
  if f.RegisterForClicks then f:RegisterForClicks("LeftButtonUp") end
  f:SetFrameLevel((win:GetFrameLevel() or 1) + 20)
  local bar = f:CreateTexture(nil, "BACKGROUND")
  bar:SetPoint("TOPLEFT", f, "TOPLEFT", 2, 0)
  bar:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -2, 0)
  f.fpnBar = bar
  -- Grab handle: three dots in the middle.
  f.fpnDots = {}
  for i = 1, 3 do
    local dot = f:CreateTexture(nil, "ARTWORK")
    dot:SetWidth(4)
    dot:SetHeight(4)
    dot:SetPoint("CENTER", f, "CENTER", 0, (i - 2) * 8)
    if dot.SetColorTexture then dot:SetColorTexture(0.95, 0.85, 0.45, 1) end
    f.fpnDots[i] = dot
  end
  f:SetScript("OnEnter", function(self)
    S.hover = true
    setCursor(true)
    paintHandle()
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText("Drag to resize the map and the notes")
      if GameTooltip.AddLine then
        GameTooltip:AddLine("Double-click to reset to the default split.", 1, 1, 1, true)
      end
      GameTooltip:Show()
    end
  end)
  f:SetScript("OnLeave", function()
    S.hover = false
    -- 0.3.56 lesson: leaving the handle never ends a drag.
    if not S.drag then setCursor(false) end
    paintHandle()
    if GameTooltip then GameTooltip:Hide() end
  end)
  f:SetScript("OnMouseDown", function(_, button)
    if button == "LeftButton" then startDrag() end
  end)
  f:SetScript("OnMouseUp", function(_, button)
    if button == "LeftButton" then finishDrag() end
  end)
  f:SetScript("OnDoubleClick", function()
    finishDrag()
    ns.MapSplit_Reset()
  end)
  f:SetScript("OnHide", function()
    finishDrag()
    if S.hover then S.hover = false; setCursor(false) end
  end)
  local t = CreateFrame("Frame", nil, f)
  t:Hide()
  t:SetScript("OnUpdate", dragTick)
  S.ticker = t
  f:Hide()
  S.frame = f
  paintHandle()
  return f
end

-- Called by Map_Layout: mapW = the map width, top = the map's top offset. mapW nil = map hidden.
function ns.MapSplit_Place(win, mapW, top)
  local f = S.frame
  if not f then return end
  if not mapW or not win then
    finishDrag()
    f:Hide()
    return
  end
  f:ClearAllPoints()
  f:SetPoint("TOPRIGHT", win, "TOPRIGHT", -(mapW + 10), -top)
  f:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -(mapW + 10), 42)
  f:SetWidth(ns.MAP_SPLIT_DIVIDER_W or 6)
  f:Show()
end
