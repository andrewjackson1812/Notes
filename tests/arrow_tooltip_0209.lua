-- Lua 5.1 targeted tests for Notes 0.20.9:
-- Travel Arrow button tooltips sit outside the arrow frame so they never
-- cover the chevron, the label, or the yards line.
-- Not loaded by any TOC. Run: lua5.1 tests/arrow_tooltip_0209.lua

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

local passed, failed = 0, 0
local rawprint = print
local function check(name, cond, detail)
  if cond then
    passed = passed + 1
    rawprint("OK  " .. name)
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    rawprint("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

local function readFile(path)
  local f = io.open(root .. "/" .. path, "r")
  if not f then return "" end
  local s = f:read("*a")
  f:close()
  return s
end

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local frames = {}

local function widget(name, typ, parent)
  local t = {
    _name = name, _type = typ or "Frame", _scripts = {}, _events = {},
    _shown = true, _kids = {}, _parent = parent, _w = 184, _h = 128,
    _text = "", _mouse = true, _scale = 1, _points = {},
  }
  function t:SetScript(ev, fn) self._scripts[ev] = fn end
  function t:GetScript(ev) return self._scripts[ev] end
  function t:RegisterEvent(ev) self._events[ev] = true end
  function t:UnregisterEvent(ev) self._events[ev] = nil end
  function t:SetParent(p) self._parent = p end
  function t:GetParent() return self._parent end
  function t:ClearAllPoints() self._points = {} end
  function t:SetPoint(point, a, b, c, d)
    local rel, relPoint, x, y
    if type(a) == "table" then
      rel, relPoint, x, y = a, b, c, d
    elseif type(a) == "string" then
      rel, relPoint, x, y = self._parent, a, b, c
    elseif type(b) == "string" then
      rel, relPoint, x, y = a, b, c, d
    else
      rel, relPoint, x, y = self._parent, point, a, b
    end
    self._points[#self._points + 1] = {
      point = point, rel = rel, relPoint = relPoint or point,
      x = x or 0, y = y or 0,
    }
  end
  function t:GetScale() return self._scale or 1 end
  function t:SetScale(s) self._scale = s or 1 end
  function t:GetEffectiveScale()
    local s = self._scale or 1
    local p = self._parent
    while p do
      s = s * (p._scale or 1)
      p = p._parent
    end
    return s
  end
  -- WoW GetLeft/GetBottom are in the region's own units. Anchoring across
  -- scales converts through screen pixels (coord * effectiveScale).
  local function screenOf(rel)
    if not rel then return 0, 0, 0, 0 end
    local s = 1
    if rel.GetEffectiveScale then s = rel:GetEffectiveScale() or 1 end
    local left = (rel:GetLeft() or 0) * s
    local bottom = (rel:GetBottom() or 0) * s
    local right = left + (rel:GetWidth() or 0) * s
    local top = bottom + (rel:GetHeight() or 0) * s
    return left, bottom, right, top
  end
  function t:GetLeft()
    local p = self._points[1]
    if not p then return 0 end
    local left, _, right = screenOf(p.rel)
    local relX
    local rp = p.relPoint or ""
    if rp:find("LEFT", 1, true) then
      relX = left
    elseif rp:find("RIGHT", 1, true) then
      relX = right
    else
      relX = (left + right) / 2
    end
    local myScale = self:GetEffectiveScale() or 1
    local my = p.point or ""
    local w = (self._w or 0) * myScale
    local x = (p.x or 0) * myScale
    local screenLeft
    if my:find("LEFT", 1, true) then
      screenLeft = relX + x
    elseif my:find("RIGHT", 1, true) then
      screenLeft = relX + x - w
    else
      screenLeft = relX + x - w / 2
    end
    return screenLeft / myScale
  end
  function t:GetBottom()
    local p = self._points[1]
    if not p then return 0 end
    local _, bottom, _, top = screenOf(p.rel)
    local relY
    local rp = p.relPoint or ""
    if rp:find("BOTTOM", 1, true) then
      relY = bottom
    elseif rp:find("TOP", 1, true) then
      relY = top
    else
      relY = (bottom + top) / 2
    end
    local myScale = self:GetEffectiveScale() or 1
    local my = p.point or ""
    local h = (self._h or 0) * myScale
    local y = (p.y or 0) * myScale
    local screenBottom
    if my:find("BOTTOM", 1, true) then
      screenBottom = relY + y
    elseif my:find("TOP", 1, true) then
      screenBottom = relY + y - h
    else
      screenBottom = relY + y - h / 2
    end
    return screenBottom / myScale
  end
  -- Client clamp: GameTooltip is clamped to the screen by default. Shift a
  -- placed tip back inside UIParent without changing its size.
  local function clampScreen(self, screenLeft, screenBottom)
    if not self._clamped then
      return screenLeft, screenBottom
    end
    local p = _G.UIParent
    local ps = (p and p.GetEffectiveScale and p:GetEffectiveScale()) or 1
    local pLeft = ((p and p.GetLeft and p:GetLeft()) or 0) * ps
    local pBottom = ((p and p.GetBottom and p:GetBottom()) or 0) * ps
    local pRight = pLeft + (((p and p.GetWidth and p:GetWidth()) or 0) * ps)
    local pTop = pBottom + (((p and p.GetHeight and p:GetHeight()) or 0) * ps)
    local myScale = self:GetEffectiveScale() or 1
    local w = (self._w or 0) * myScale
    local h = (self._h or 0) * myScale
    if w >= (pRight - pLeft) then
      screenLeft = pLeft
    else
      if screenLeft < pLeft then screenLeft = pLeft end
      if screenLeft + w > pRight then screenLeft = pRight - w end
    end
    if h >= (pTop - pBottom) then
      screenBottom = pBottom
    else
      if screenBottom < pBottom then screenBottom = pBottom end
      if screenBottom + h > pTop then screenBottom = pTop - h end
    end
    return screenLeft, screenBottom
  end
  local rawGetLeft = t.GetLeft
  local rawGetBottom = t.GetBottom
  function t:GetLeft()
    local myScale = self:GetEffectiveScale() or 1
    local screenLeft = (rawGetLeft(self) or 0) * myScale
    local screenBottom = (rawGetBottom(self) or 0) * myScale
    screenLeft = clampScreen(self, screenLeft, screenBottom)
    return screenLeft / myScale
  end
  function t:GetBottom()
    local myScale = self:GetEffectiveScale() or 1
    local screenLeft = (rawGetLeft(self) or 0) * myScale
    local screenBottom = (rawGetBottom(self) or 0) * myScale
    local _, clampedBottom = clampScreen(self, screenLeft, screenBottom)
    return clampedBottom / myScale
  end
  function t:GetRight() return (self:GetLeft() or 0) + (self._w or 0) end
  function t:GetTop() return (self:GetBottom() or 0) + (self._h or 0) end
  function t.SetAllPoints() end
  function t:SetSize(w, h) self._w, self._h = w, h end
  function t:SetWidth(w) self._w = w end
  function t:SetHeight(h) self._h = h end
  function t:GetWidth() return self._w end
  function t:GetHeight() return self._h end
  function t:Show() self._shown = true end
  function t:Hide() self._shown = false end
  function t:IsShown() return self._shown end
  function t:EnableMouse(v) self._mouse = v and true or false end
  function t:IsMouseEnabled() return self._mouse == true end
  function t:SetText(s) self._text = s or "" end
  function t:GetText() return self._text end
  function t.SetTextColor() end
  function t:CreateFontString()
    local fs = widget((self._name or "anon") .. "FS", "FontString", self)
    fs._w, fs._h = 160, 14
    self._kids[#self._kids + 1] = fs
    return fs
  end
  function t:CreateTexture()
    local tex = widget((self._name or "anon") .. "Tex", "Texture", self)
    function tex.SetColorTexture() end
    function tex.SetTexture() end
    self._kids[#self._kids + 1] = tex
    return tex
  end
  function t:CreateLine()
    local line = widget((self._name or "anon") .. "Line", "Line", self)
    function line.SetStartPoint() end
    function line.SetEndPoint() end
    function line.SetThickness() end
    function line.SetColorTexture() end
    return line
  end
  function t.SetFrameStrata() end
  function t.SetFrameLevel() end
  function t.GetFrameLevel() return 1 end
  function t.SetClampedToScreen() end
  function t.SetMovable() end
  function t.RegisterForDrag() end
  function t.StartMoving() end
  function t.StopMovingOrSizing() end
  function t.SetAlpha() end
  function t.RegisterForClicks() end
  setmetatable(t, {
    __index = function(self, k)
      if type(k) ~= "string" or k:sub(1, 1) == "_" then return nil end
      local fn = function(s) return s end
      rawset(self, k, fn)
      return fn
    end,
  })
  return t
end

_G.UIParent = widget("UIParent", "Frame")
_G.UIParent._w, _G.UIParent._h = 1920, 1080
_G.UIParent._scale = 1
function _G.UIParent.GetLeft() return 0 end
function _G.UIParent.GetBottom() return 0 end
function _G.UIParent.GetRight() return _G.UIParent._w end
function _G.UIParent.GetTop() return _G.UIParent._h end
function _G.UIParent.GetEffectiveScale() return 1 end

_G.CreateFrame = function(typ, fname, parent)
  local f = widget(fname or typ or "Frame", typ, parent or _G.UIParent)
  if parent and parent._kids then
    parent._kids[#parent._kids + 1] = f
  end
  frames[#frames + 1] = f
  if fname then _G[fname] = f end
  return f
end

_G.GameTooltip = widget("GameTooltip", "GameTooltip")
_G.GameTooltip._w, _G.GameTooltip._h = 180, 28
_G.GameTooltip._parent = _G.UIParent
_G.GameTooltip._owner = nil
_G.GameTooltip._anchor = nil
_G.GameTooltip._clamped = true
-- Real GameTooltip:SetOwner(..., "ANCHOR_TOP") does SetPoint("BOTTOM", owner, "TOP").
-- The Explorer < and > buttons sit on the bottom of the arrow, so that
-- placement draws the tooltip up over the arrow. ANCHOR_NONE leaves points
-- for the caller, matching the client.
function _G.GameTooltip:SetOwner(owner, anchor)
  self._owner = owner
  self._anchor = anchor
  self._points = {}
  if anchor == "ANCHOR_TOP" and owner then
    self:SetPoint("BOTTOM", owner, "TOP", 0, 0)
  elseif anchor == "ANCHOR_BOTTOM" and owner then
    self:SetPoint("TOP", owner, "BOTTOM", 0, 0)
  end
end
function _G.GameTooltip:GetOwner() return self._owner end
function _G.GameTooltip:IsOwned(owner) return self._owner == owner end
function _G.GameTooltip:SetText(s)
  self._text = s or ""
  -- One short line. Height stays fixed so the room check is stable.
  self._h = 28
end
function _G.GameTooltip.AddLine() end
function _G.GameTooltip:Show() self._shown = true end
function _G.GameTooltip:Hide()
  self._shown = false
  self._owner = nil
end
function _G.GameTooltip:IsClampedToScreen() return self._clamped == true end
function _G.GameTooltip:SetClampedToScreen(v) self._clamped = v and true or false end

local timers = {}
_G.C_Timer = {
  After = function(_, fn)
    if type(fn) == "function" then
      timers[#timers + 1] = fn
    end
  end,
}
local function flushTimers()
  local pending = timers
  timers = {}
  for i = 1, #pending do
    pending[i]()
  end
end

_G.InCombatLockdown = function() return false end
_G.issecretvalue = function() return false end
_G.UnitName = function() return "Tester" end
_G.GetRealmName = function() return "Forever" end
_G.GetPlayerFacing = function() return 0 end
_G.print = function() end

_G.C_Map = {
  GetBestMapForUnit = function() return 1429 end,
  GetPlayerMapPosition = function()
    return { x = 0.5, y = 0.5, GetXY = function() return 0.5, 0.5 end }
  end,
  GetMapInfo = function()
    return { name = "Elwynn Forest", mapType = 3, parentMapID = 1415 }
  end,
  GetWorldPosFromMapPos = function(_, vec)
    local x = vec and (vec.x or 0) or 0
    local y = vec and (vec.y or 0) or 0
    return 1415, { x = x * 1000, y = y * 1000 }
  end,
}

local ns = {}
loadAddon("ForeverPriceNotes/Logic.lua", ns)
loadAddon("ForeverPriceNotes/TravelArrowLogic.lua", ns)
loadAddon("ForeverPriceNotes/TravelArrow.lua", ns)

check("version 0.20.12", ns.VERSION == "0.20.12", ns.VERSION)
check(
  "toc version 0.20.12",
  readFile("ForeverPriceNotes/ForeverPriceNotes.toc"):find("## Version: 0.20.12", 1, true) ~= nil
)

local db = { travelArrow = { x = 400, y = 300, scale = 100, alpha = 100 } }
ns.TravelArrow_Init({ getDB = function() return db end, say = function() end })

local function hover(btn)
  local onEnter = btn and btn.GetScript and btn:GetScript("OnEnter")
  if onEnter then onEnter(btn) end
end

local function leave(btn)
  local onLeave = btn and btn.GetScript and btn:GetScript("OnLeave")
  if onLeave then onLeave(btn) end
end

local function screenRect(obj)
  local s = 1
  if obj.GetEffectiveScale then s = obj:GetEffectiveScale() or 1 end
  local left = (obj:GetLeft() or 0) * s
  local bottom = (obj:GetBottom() or 0) * s
  local right = left + (obj:GetWidth() or 0) * s
  local top = bottom + (obj:GetHeight() or 0) * s
  return { left = left, bottom = bottom, right = right, top = top }
end

local function overlaps(a, b)
  return not (a.right <= b.left or a.left >= b.right or a.top <= b.bottom or a.bottom >= b.top)
end

local function yardsRect(frame)
  -- Distance text sits inside the arrow, under the label. A band through
  -- the middle of the frame covers that line.
  local r = screenRect(frame)
  local h = r.top - r.bottom
  return {
    left = r.left + 6,
    right = r.right - 6,
    bottom = r.bottom + h * 0.28,
    top = r.bottom + h * 0.48,
  }
end

local function findClose(frame)
  for i = 1, #(frame._kids or {}) do
    local kid = frame._kids[i]
    if kid and kid._type == "Button" and kid._w == 16 then
      return kid
    end
  end
  return nil
end

local function tipOutside(frame, label)
  local tip = screenRect(_G.GameTooltip)
  local arrow = screenRect(frame)
  local yards = yardsRect(frame)
  local below = tip.top <= arrow.bottom
  local above = tip.bottom >= arrow.top
  local leftSide = tip.right <= arrow.left
  local rightSide = tip.left >= arrow.right
  check(label .. " tooltip is shown", _G.GameTooltip._shown == true)
  check(label .. " uses ANCHOR_NONE", _G.GameTooltip._anchor == "ANCHOR_NONE", _G.GameTooltip._anchor)
  check(label .. " tooltip is outside the arrow", below or above or leftSide or rightSide,
    string.format("tip %.1f-%.1f x %.1f-%.1f frame %.1f-%.1f x %.1f-%.1f",
      tip.bottom, tip.top, tip.left, tip.right, arrow.bottom, arrow.top, arrow.left, arrow.right))
  check(label .. " tooltip does not overlap the arrow", not overlaps(tip, arrow))
  check(label .. " tooltip does not overlap the yards text", not overlaps(tip, yards))
  return below, above, tip, arrow, leftSide, rightSide
end

local function tipOnScreen(label)
  local tip = screenRect(_G.GameTooltip)
  local parentRight = (_G.UIParent:GetRight() or 0) * (_G.UIParent:GetEffectiveScale() or 1)
  local parentTop = (_G.UIParent:GetTop() or 0) * (_G.UIParent:GetEffectiveScale() or 1)
  check(label .. " tooltip left stays on screen", tip.left >= -0.01, tip.left)
  check(label .. " tooltip right stays on screen", tip.right <= parentRight + 0.01, tip.right)
  check(label .. " tooltip bottom stays on screen", tip.bottom >= -0.01, tip.bottom)
  check(label .. " tooltip top stays on screen", tip.top <= parentTop + 0.01, tip.top)
end

-- Waypoint mode: close button tooltip.
ns.TravelArrow_Set(1429, 0.40, 0.40)
local frame = ns.TravelArrow_Frame()
check("arrow frame exists", frame ~= nil)
local closeBtn = findClose(frame)
check("close button exists", closeBtn ~= nil)
hover(closeBtn)
check("close tooltip text", _G.GameTooltip._text == "Clear the waypoint arrow", _G.GameTooltip._text)
local closeBelow = tipOutside(frame, "close")
check("close tooltip sits below the arrow by default", closeBelow == true)
leave(closeBtn)
check("close leave hides the tooltip", _G.GameTooltip._shown == false)

-- Explorer mode: prev, next, stop.
local prevHits, nextHits, stopHits = 0, 0, 0
ns.TravelArrow_SetExplorer(1429, 0.4, 0.4, "Northshire", function()
  prevHits = prevHits + 1
end, function()
  nextHits = nextHits + 1
end, function()
  stopHits = stopHits + 1
end, "1 / 3")
frame = ns.TravelArrow_Frame()
local prevBtn, nextBtn, stopBtn = ns.TravelArrow_ExplorerButtons()
check("explorer buttons exist", prevBtn ~= nil and nextBtn ~= nil and stopBtn ~= nil)

-- Mock ANCHOR_TOP matches the client: tooltip BOTTOM on the owner TOP.
-- Prev sits on the bottom of the arrow, so that placement covers the arrow.
_G.GameTooltip:SetOwner(prevBtn, "ANCHOR_TOP")
_G.GameTooltip:SetText("Previous unexplored area")
_G.GameTooltip:Show()
local mockTip = screenRect(_G.GameTooltip)
local mockArrow = screenRect(frame)
check("mock ANCHOR_TOP sits above the prev button", mockTip.bottom >= (screenRect(prevBtn).top - 0.01),
  string.format("tipBottom %.1f btnTop %.1f", mockTip.bottom, screenRect(prevBtn).top))
check("mock ANCHOR_TOP overlaps the arrow", overlaps(mockTip, mockArrow))
_G.GameTooltip:Hide()

hover(prevBtn)
check("prev tooltip text", _G.GameTooltip._text == "Previous unexplored area", _G.GameTooltip._text)
local prevBelow = tipOutside(frame, "prev")
check("prev tooltip sits below the arrow by default", prevBelow == true)
tipOnScreen("prev")
leave(prevBtn)

hover(nextBtn)
check("next tooltip text", _G.GameTooltip._text == "Next unexplored area", _G.GameTooltip._text)
local nextBelow = tipOutside(frame, "next")
check("next tooltip sits below the arrow by default", nextBelow == true)
leave(nextBtn)

hover(stopBtn)
check("stop tooltip text", _G.GameTooltip._text == "Stop Explorer", _G.GameTooltip._text)
local stopBelow = tipOutside(frame, "stop")
check("stop tooltip sits below the arrow by default", stopBelow == true)
leave(stopBtn)

-- Near the bottom of the screen: not enough room below, so the tooltip
-- goes above the arrow. Saved y is UIParent units; Explorer grows down 20.
db.travelArrow.y = 24
ns.TravelArrow_SetScale(100)
frame = ns.TravelArrow_Frame()
check("near-bottom frame sits close to the screen bottom", (frame:GetBottom() or 99) < 20, frame:GetBottom())
hover(prevBtn)
local _, prevAbove = tipOutside(frame, "prev near bottom")
check("prev tooltip sits above the arrow near the screen bottom", prevAbove == true)
leave(prevBtn)
hover(nextBtn)
local _, nextAbove = tipOutside(frame, "next near bottom")
check("next tooltip sits above the arrow near the screen bottom", nextAbove == true)
leave(nextBtn)
hover(stopBtn)
local _, stopAbove = tipOutside(frame, "stop near bottom")
check("stop tooltip sits above the arrow near the screen bottom", stopAbove == true)
leave(stopBtn)

-- /wayp size: 200% scale. GetBottom is in frame units; times effective
-- scale is the screen-pixel room below the arrow.
db.travelArrow.y = 300
ns.TravelArrow_SetScale(200)
frame = ns.TravelArrow_Frame()
check(
  "scale 200 sets effective scale 2",
  math.abs((frame:GetEffectiveScale() or 0) - 2) < 0.001,
  frame:GetEffectiveScale()
)
hover(nextBtn)
local scaledBelow = tipOutside(frame, "next at 200% with room below")
check("scaled arrow still puts the tooltip below when there is room", scaledBelow == true)
leave(nextBtn)

-- 200% and close to the bottom: screen pixels = GetBottom * 2.
db.travelArrow.y = 30
ns.TravelArrow_SetScale(200)
frame = ns.TravelArrow_Frame()
local bottomPx = (frame:GetBottom() or 0) * (frame:GetEffectiveScale() or 1)
check("scaled near-bottom screen pixels are small", bottomPx < 32, bottomPx)
hover(prevBtn)
local _, scaledAbove = tipOutside(frame, "prev at 200% near bottom")
check("scaled arrow puts the tooltip above when screen room is short", scaledAbove == true)
leave(prevBtn)

-- Click behavior is unchanged.
local click = prevBtn:GetScript("OnClick")
if click then click(prevBtn) end
click = nextBtn:GetScript("OnClick")
if click then click(nextBtn) end
check("prev click still cycles", prevHits == 1, prevHits)
check("next click still cycles", nextHits == 1, nextHits)
check("stop was not clicked", stopHits == 0, stopHits)

-- Horizontal screen edge: a wide tooltip centered on an arrow at the left
-- edge would hang off the screen. Shift x so both sides stay inside UIParent.
db.travelArrow.x = 0
db.travelArrow.y = 300
ns.TravelArrow_SetScale(100)
frame = ns.TravelArrow_Frame()
_G.GameTooltip._w = 400
hover(prevBtn)
local _, _, edgeTip, edgeArrow = tipOutside(frame, "prev at left edge")
check("left-edge tooltip stays on screen", edgeTip.left >= -0.01, edgeTip.left)
check("left-edge tooltip does not overlap the arrow", not overlaps(edgeTip, edgeArrow))
tipOnScreen("prev at left edge")
leave(prevBtn)

db.travelArrow.x = 1920 - 184
ns.TravelArrow_SetScale(100)
frame = ns.TravelArrow_Frame()
hover(nextBtn)
local rightBelow, _, rightTip, rightArrow, rightLeft = tipOutside(frame, "next at right edge")
check("right-edge tooltip stays on screen", rightTip.right <= 1920.01, rightTip.right)
check("right-edge tooltip does not overlap the arrow", not overlaps(rightTip, rightArrow))
check("right-edge wide tip goes below, not left", rightBelow == true and rightLeft ~= true,
  string.format("below=%s left=%s", tostring(rightBelow), tostring(rightLeft)))
tipOnScreen("next at right edge")
leave(nextBtn)
_G.GameTooltip._w = 180

-- Narrow screen: below still fits after the x offset keeps the tip on screen.
local savedParentW = _G.UIParent._w
_G.UIParent._w = 220
db.travelArrow.x = 18
db.travelArrow.y = 300
ns.TravelArrow_SetScale(100)
frame = ns.TravelArrow_Frame()
_G.GameTooltip._clamped = false
hover(prevBtn)
local narrowBelow, _, narrowTip, narrowArrow = tipOutside(frame, "prev on a narrow screen")
check("narrow screen still puts the tooltip below", narrowBelow == true)
check("narrow screen tooltip stays on screen without clamp", narrowTip.left >= -0.01 and narrowTip.right <= 220.01,
  string.format("%.1f-%.1f", narrowTip.left, narrowTip.right))
check("narrow screen tooltip does not overlap the arrow", not overlaps(narrowTip, narrowArrow))
check("hover does not change GameTooltip clamp state", _G.GameTooltip._clamped == false)
leave(prevBtn)
_G.GameTooltip._clamped = true
_G.UIParent._w = savedParentW

-- Room above: a short screen with the arrow near the top leaves no room
-- above. With no room below either, the tooltip goes to the side.
local savedParentH = _G.UIParent._h
_G.UIParent._h = 160
db.travelArrow.x = 400
db.travelArrow.y = 8
ns.TravelArrow_SetScale(100)
frame = ns.TravelArrow_Frame()
local shortArrow = screenRect(frame)
local roomBelowPx = shortArrow.bottom
local roomAbovePx = 160 - shortArrow.top
check("short screen has no room below", roomBelowPx < 32, roomBelowPx)
check("short screen has no room above", roomAbovePx < 32, roomAbovePx)
hover(prevBtn)
local sideBelow, sideAbove, sideTip, sideArrow, sideLeft, sideRight = tipOutside(frame, "prev with no vertical room")
check("no vertical room puts the tooltip beside the arrow", sideLeft or sideRight)
check("side tooltip is not above or below", not sideBelow and not sideAbove)
check("side tooltip does not overlap the arrow", not overlaps(sideTip, sideArrow))
tipOnScreen("prev with no vertical room")
leave(prevBtn)

-- Room above exists, room below does not: still flip above, not to the side.
_G.UIParent._h = 400
db.travelArrow.y = 8
ns.TravelArrow_SetScale(100)
frame = ns.TravelArrow_Frame()
hover(nextBtn)
local aboveBelow, aboveAbove = tipOutside(frame, "next with room above only")
check("room above still flips the tooltip above", aboveAbove == true and aboveBelow ~= true)
leave(nextBtn)
_G.UIParent._h = savedParentH

-- Short and narrow: none of the four sides fits fully. Use the clamped
-- placement that overlaps the arrow the least, and stay on screen.
local savedParentW2 = _G.UIParent._w
_G.UIParent._w = 200
_G.UIParent._h = 160
db.travelArrow.x = 8
db.travelArrow.y = 8
ns.TravelArrow_SetScale(100)
frame = ns.TravelArrow_Frame()
hover(prevBtn)
check("prev on a short narrow screen tooltip is shown", _G.GameTooltip._shown == true)
check("prev on a short narrow screen uses ANCHOR_NONE", _G.GameTooltip._anchor == "ANCHOR_NONE")
local tightTip = screenRect(_G.GameTooltip)
local tightArrow = screenRect(frame)
check("short narrow tooltip stays on screen",
  tightTip.left >= -0.01 and tightTip.right <= 200.01
    and tightTip.bottom >= -0.01 and tightTip.top <= 160.01,
  string.format("tip %.1f-%.1f x %.1f-%.1f", tightTip.bottom, tightTip.top, tightTip.left, tightTip.right))
local function overlapArea(a, b)
  local w = math.min(a.right, b.right) - math.max(a.left, b.left)
  local h = math.min(a.top, b.top) - math.max(a.bottom, b.bottom)
  if w <= 0 or h <= 0 then return 0 end
  return w * h
end
local function clampBox(left, bottom, w, h, pW, pH)
  if w >= pW then left = 0
  else
    if left < 0 then left = 0 end
    if left + w > pW then left = pW - w end
  end
  if h >= pH then bottom = 0
  else
    if bottom < 0 then bottom = 0 end
    if bottom + h > pH then bottom = pH - h end
  end
  return { left = left, bottom = bottom, right = left + w, top = bottom + h }
end
local tipW, tipH, gap = 180, 28, 4
local cx = (tightArrow.left + tightArrow.right) / 2
local cy = (tightArrow.bottom + tightArrow.top) / 2
local candidates = {
  clampBox(cx - tipW / 2, tightArrow.bottom - gap - tipH, tipW, tipH, 200, 160),
  clampBox(cx - tipW / 2, tightArrow.top + gap, tipW, tipH, 200, 160),
  clampBox(tightArrow.left - gap - tipW, cy - tipH / 2, tipW, tipH, 200, 160),
  clampBox(tightArrow.right + gap, cy - tipH / 2, tipW, tipH, 200, 160),
}
local best = overlapArea(candidates[1], tightArrow)
for i = 2, #candidates do
  local area = overlapArea(candidates[i], tightArrow)
  if area < best then best = area end
end
local got = overlapArea(tightTip, tightArrow)
check(
  "short narrow uses the least-overlap placement",
  math.abs(got - best) < 0.1,
  tostring(got) .. " vs " .. tostring(best)
)
leave(prevBtn)
_G.UIParent._w = savedParentW2
_G.UIParent._h = savedParentH

-- Late sizing: first Show reports a short tooltip, so it sits below. The
-- next-frame recheck sees the real height and flips above when needed.
db.travelArrow.x = 400
db.travelArrow.y = 60
ns.TravelArrow_SetScale(100)
frame = ns.TravelArrow_Frame()
local lateBottom = (frame:GetBottom() or 0) * (frame:GetEffectiveScale() or 1)
check("late-size frame has room for a short tooltip", lateBottom >= 20, lateBottom)
check("late-size frame lacks room for a tall tooltip", lateBottom < 54, lateBottom)
_G.GameTooltip._h = 10
local origSetText = _G.GameTooltip.SetText
function _G.GameTooltip:SetText(s)
  self._text = s or ""
  self._h = 10
end
hover(prevBtn)
local lateBelow = tipOutside(frame, "prev before late size")
check("short first size sits below", lateBelow == true)
_G.GameTooltip.SetText = origSetText
_G.GameTooltip._h = 50
flushTimers()
local _, lateAbove = tipOutside(frame, "prev after late size")
check("late size recheck flips the tooltip above", lateAbove == true)
leave(prevBtn)

-- A hidden tooltip ignores the late recheck.
_G.GameTooltip._h = 10
function _G.GameTooltip:SetText(s)
  self._text = s or ""
  self._h = 10
end
hover(nextBtn)
leave(nextBtn)
_G.GameTooltip.SetText = origSetText
_G.GameTooltip._h = 50
flushTimers()
check("late recheck does nothing after hide", _G.GameTooltip._shown == false)

-- Leaving a button hides only a tooltip that button still owns.
hover(prevBtn)
local otherOwner = widget("OtherLeaveOwner", "Frame", _G.UIParent)
_G.GameTooltip:SetOwner(otherOwner, "ANCHOR_NONE")
_G.GameTooltip:Show()
leave(prevBtn)
check("leave does not hide a tooltip owned by something else",
  _G.GameTooltip._shown == true and _G.GameTooltip:GetOwner() == otherOwner)
_G.GameTooltip:Hide()

-- Another owner taking GameTooltip drops the late recheck.
_G.GameTooltip._h = 10
function _G.GameTooltip:SetText(s)
  self._text = s or ""
  self._h = 10
end
hover(stopBtn)
local other = widget("OtherOwner", "Frame", _G.UIParent)
_G.GameTooltip:SetOwner(other, "ANCHOR_NONE")
_G.GameTooltip:SetPoint("TOP", frame, "BOTTOM", 0, -4)
_G.GameTooltip._h = 50
flushTimers()
check("late recheck leaves another owner in place", _G.GameTooltip:GetOwner() == other)
_G.GameTooltip:Hide()
_G.GameTooltip.SetText = origSetText
_G.GameTooltip._h = 28
_G.GameTooltip._w = 180

local src = readFile("ForeverPriceNotes/TravelArrow.lua")
check("source uses ANCHOR_NONE", src:find('SetOwner(owner, "ANCHOR_NONE")', 1, true) ~= nil)
check("source no longer anchors arrow tips at ANCHOR_TOP", src:find('SetOwner(self, "ANCHOR_TOP")', 1, true) == nil)
check(
  "source rechecks placement with C_Timer.After",
  src:find("C_Timer", 1, true) ~= nil and src:find("timer.After, 0", 1, true) ~= nil
)
check(
  "source does not HookScript GameTooltip",
  src:find("GameTooltip:HookScript", 1, true) == nil
    and src:find('HookScript("OnUpdate"', 1, true) == nil
)
check("source does not change GameTooltip clamp state",
  src:find("EnsureTipClamped", 1, true) == nil
    and src:find("tip.SetClampedToScreen", 1, true) == nil
    and src:find("tip:SetClampedToScreen", 1, true) == nil)
check("short prev tip", src:find('"Previous unexplored area"', 1, true) ~= nil)
check("short next tip", src:find('"Next unexplored area"', 1, true) ~= nil)
check("old combat sentence is gone from the tips",
  src:find("Previous unexplored area. The < and > buttons still work in combat.", 1, true) == nil
    and src:find("Next unexplored area. The < and > buttons still work in combat.", 1, true) == nil)

rawprint(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
