-- Notes 0.14.0 TabOrder.lua: drag a note tab to a new place (Tim, Dec 9 2026 17:25 EST). The order is the order of
-- ForeverPriceNotesDB.tabs (see TabOrderLogic.lua); the right-click menu has Move left / Move right as the
-- fallback (Core.lua).
--
-- How the drag works, and why it is built this way (lesson 0: no guesses about client behavior):
--   * Same pattern as MapSplit.lua, which is confirmed in game: OnMouseDown (left button) on the tab starts a
--     pending drag, a small ticker frame polls GetCursorPosition and IsMouseButtonDown, and the drag ends on
--     OnMouseUp or as soon as the button is up (OnMouseUp does not fire for a release outside the frame).
--     No RegisterForDrag / OnDragStart: how the client orders OnDragStart against OnClick on a Button is not
--     measured, so a click that moved less than DRAG_PX stays an ordinary click (selects the tab) and nothing
--     depends on that ordering.
--   * Moving 6+ px starts the drag: the tab dims, a gold marker shows the drop place (a gap between two tabs, on any
--     tab row), and releasing there moves the tab. Releasing away from the tab rows, or over the tab's own place,
--     changes nothing. The click that follows a real drag is swallowed once (fpnDragSuppress), so a drop never
--     also selects the tab.
--   * Nothing here is protected: only our own frames are touched (no Blizzard frame, no SetPoint to one, no
--     secure action), so it works in and out of combat.
--   * The ticker runs only while a drag is pending; nothing runs at idle (lesson 13). The drag is cancelled when
--     the button is hidden (window closed, tab moved into More...).
--   * The cursor is converted with the window's effective scale and compared with the buttons' own GetLeft /
--     GetRight / GetTop / GetBottom (lesson 81: one stated unit, tested at other sizes).
local _, ns = ...

local DRAG_PX = 6
local T = { ctx = nil, pending = nil }
ns.TabOrder_State = T

local function plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local function leftButtonHeld()
  if not IsMouseButtonDown then return true end
  local ok, down = pcall(IsMouseButtonDown, "LeftButton")
  if not ok then return true end
  down = plain(down)
  if down == nil then return true end
  return down == true
end

-- cursor in the window's own units (y grows up, like GetLeft / GetTop)
local function cursorUnits()
  local win = T.ctx and T.ctx.S and T.ctx.S.win
  if not win or not GetCursorPosition then return nil end
  local ok, cx, cy = pcall(GetCursorPosition)
  if not ok then return nil end
  cx, cy = plain(cx), plain(cy)
  if type(cx) ~= "number" or type(cy) ~= "number" then return nil end
  local scale = 1
  if win.GetEffectiveScale then
    local okS, sc = pcall(win.GetEffectiveScale, win)
    sc = okS and plain(sc) or nil
    if type(sc) == "number" and sc > 0 then scale = sc end
  end
  return cx / scale, cy / scale
end

local function rectOf(btn)
  local l, r, t, b = plain(btn:GetLeft()), plain(btn:GetRight()), plain(btn:GetTop()), plain(btn:GetBottom())
  if type(l) ~= "number" or type(r) ~= "number" or type(t) ~= "number" or type(b) ~= "number" then return nil end
  return l, r, t, b
end

-- the tab buttons drawn right now (not the ones in More...), with where they are
local function slots()
  local S = T.ctx and T.ctx.S
  local out = {}
  if not S or not S.tabButtons then return out end
  for _, btn in ipairs(S.tabButtons) do
    if btn.fpnId and btn:IsShown() then
      local l, r, t, b = rectOf(btn)
      if l then out[#out + 1] = { id = btn.fpnId, l = l, r = r, t = t, b = b, btn = btn } end
    end
  end
  return out
end

local function buttonFor(id)
  local S = T.ctx and T.ctx.S
  for _, btn in ipairs((S and S.tabButtons) or {}) do
    if btn.fpnId == id and btn:IsShown() then return btn end
  end
  return nil
end

local function marker()
  if T.marker then return T.marker end
  local S = T.ctx and T.ctx.S
  if not S or not S.win then return nil end
  local m = CreateFrame("Frame", "ForeverPriceNotesTabDropMarker", S.win)
  m:SetSize(3, 20)
  m:SetFrameLevel((S.win:GetFrameLevel() or 1) + 30)
  local tex = m:CreateTexture(nil, "OVERLAY")
  tex:SetAllPoints(m)
  if tex.SetColorTexture then tex:SetColorTexture(1, 0.82, 0.1, 1) end
  m:Hide()
  T.marker = m
  return m
end

local function showMarker(anchorBtn, after)
  local m = marker()
  if not m then return end
  m:ClearAllPoints()
  if after then m:SetPoint("TOPLEFT", anchorBtn, "TOPRIGHT", 0, 0) else m:SetPoint("TOPRIGHT", anchorBtn, "TOPLEFT", 0, 0) end
  m:Show()
end

local function hideMarker() if T.marker then T.marker:Hide() end end

local function ticker()
  if T.tick then return T.tick end
  local S = T.ctx and T.ctx.S
  if not S or not S.win then return nil end
  local f = CreateFrame("Frame", nil, S.win)
  f:Hide()
  f:SetScript("OnUpdate", function() ns.TabOrder_Tick() end)
  T.tick = f
  return f
end

-- Where the cursor would drop the dragged tab; sets d.anchor / d.after (nil = cancel) and returns true when the drop
-- would really change the order.
local function aim(d)
  d.anchor, d.after = nil, nil
  local x, y = cursorUnits()
  if not x then return false end
  local anchor, after = ns.TabOrder_Target(slots(), x, y)
  if not anchor then return false end
  local db = T.ctx.getDB()
  local idx, cur = ns.TabOrder_Index(db, d.id, anchor, after)
  if not idx then return false end
  d.anchor, d.after = anchor, after
  return idx ~= cur
end

local function finish(commit)
  local d = T.pending
  if not d then return end
  T.pending = nil
  if T.tick then T.tick:Hide() end
  if not d.active then return end
  hideMarker()
  if d.btn.SetAlpha then d.btn:SetAlpha(1) end
  d.btn.fpnDragSuppress = true -- the click that follows a drag must not select the tab
  if commit then
    local changed = aim(d)
    if changed and d.anchor then
      local ok, _, did = ns.moveTabTo(T.ctx.getDB(), d.id, d.anchor, d.after)
      if ok and did then T.ctx.refresh() end
    end
  end
end

function ns.TabOrder_Tick()
  local d = T.pending
  if not d then if T.tick then T.tick:Hide() end return end
  if not d.btn:IsShown() then finish(false) return end
  if not leftButtonHeld() then finish(true) return end
  local x, y = cursorUnits()
  if not x then return end
  if not d.active then
    if math.abs(x - d.x0) < DRAG_PX and math.abs(y - d.y0) < DRAG_PX then return end
    if ns.tabCount(T.ctx.getDB()) < 2 then return end
    d.active = true
    if d.btn.SetAlpha then d.btn:SetAlpha(0.5) end
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
  end
  local changes = aim(d)
  local a = d.anchor and buttonFor(d.anchor)
  if a and changes then showMarker(a, d.after) else hideMarker() end
end

local function onMouseDown(self, button)
  self.fpnDragSuppress = nil
  button = plain(button)
  if button ~= "LeftButton" or not T.ctx then return end
  if T.pending then finish(false) end
  local x, y = cursorUnits()
  if not x then return end
  T.pending = { btn = self, id = self.fpnId, x0 = x, y0 = y, active = false }
  local tk = ticker()
  if tk then tk:Show() end
end

local function onMouseUp(_, button)
  button = plain(button)
  if button == "LeftButton" and T.pending then finish(true) end
end

local function onHide(self)
  if T.pending and T.pending.btn == self then finish(false) end
end

-- Core.lua gives the module the window state (S.win, S.tabButtons), the DB getter and the "redraw the tab
-- buttons" function once, when the window is built.
function ns.TabOrder_Init(S, getDB, refresh)
  T.ctx = { S = S, getDB = getDB, refresh = refresh }
  T.marker, T.tick, T.pending = nil, nil, nil
end

-- Called by Core.lua for every tab button it creates (once per button).
function ns.TabOrder_Attach(btn)
  btn:SetScript("OnMouseDown", onMouseDown)
  btn:SetScript("OnMouseUp", onMouseUp)
  btn:SetScript("OnHide", onHide)
  btn:SetScript("OnEnter", function(self)
    if T.pending and T.pending.active then return end
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(self.fpnName or "Tab")
    GameTooltip:AddLine("Drag to move this tab. Right-click for Rename, Delete, Move left and Move right.", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  btn:SetScript("OnLeave", function() if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end end)
end

-- Move left / Move right from the tab menu. Returns ok, message.
function ns.TabOrder_Move(id, delta)
  if not T.ctx then return nil, "Tabs are not ready." end
  local ok, res = ns.moveTab(T.ctx.getDB(), id, delta)
  if not ok then return nil, res end
  T.ctx.refresh()
  return true
end

function ns.TabOrder_IsDragging() return T.pending ~= nil and T.pending.active == true end
