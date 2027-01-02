-- Lua 5.1 targeted tests for Notes 0.20.4:
-- Track mats overlay scroll child, EditBox alpha hide, scroll restore, top inset.
-- Not loaded by any TOC. Run: lua5.1 tests/notes_0204.lua

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

local passed, failed = 0, 0
local function check(name, cond, detail)
  if cond then
    passed = passed + 1
    print("OK  " .. name)
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

local function readFile(path)
  local f = io.open(root .. "/" .. path, "r")
  if not f then return "" end
  local s = f:read("*a")
  f:close()
  return s
end

-- ---------------------------------------------------------------- client stub
local frames = {}
local focused = nil
local SCREEN_W, SCREEN_H = 1365, 768

local function visible(f)
  if not f or not f._shown then return false end
  local p = f._parent
  if p and p._kids then return visible(p) end
  return true
end

local function run(f, script, ...)
  local fn = f._scripts and f._scripts[script]
  if fn then fn(f, ...) end
  local hooks = f._hooks and f._hooks[script]
  if hooks then for i = 1, #hooks do hooks[i](f, ...) end end
end

local function fireShow(f)
  run(f, "OnShow")
  for i = 1, #(f._kids or {}) do if f._kids[i]._shown then fireShow(f._kids[i]) end end
end

local function fireHide(f)
  run(f, "OnHide")
  for i = 1, #(f._kids or {}) do if f._kids[i]._shown then fireHide(f._kids[i]) end end
end

local function widget(name, typ, parent)
  local t = {
    _name = name, _type = typ or "Frame", _scripts = {}, _events = {}, _points = {},
    _shown = true, _kids = {}, _parent = parent, _w = 0, _h = 0, _text = "",
  }
  function t:SetScript(ev, fn) self._scripts[ev] = fn end
  function t:HookScript(ev, fn)
    self._hooks = self._hooks or {}
    self._hooks[ev] = self._hooks[ev] or {}
    self._hooks[ev][#self._hooks[ev] + 1] = fn
  end
  function t:GetScript(ev) return self._scripts[ev] end
  function t:RegisterEvent(ev) self._events[ev] = true end
  function t:UnregisterEvent(ev) self._events[ev] = nil end
  function t:UnregisterAllEvents() self._events = {} end
  function t:SetParent(p)
    self._parent = p
    if p and p._kids then p._kids[#p._kids + 1] = self end
  end
  function t:GetParent() return self._parent end
  function t:SetPoint(point, a, b, c, d)
    local rel, relPoint, x, y
    if type(a) == "table" then
      rel, relPoint, x, y = a, b or point, c or 0, d or 0
    elseif type(a) == "number" then
      rel, relPoint, x, y = self._parent or _G.UIParent, point, a, b or 0
    else
      rel, relPoint, x, y = self._parent or _G.UIParent, point, 0, 0
    end
    self._points[#self._points + 1] = { point, rel, relPoint, x or 0, y or 0 }
  end
  function t:ClearAllPoints() self._points = {} end
  function t:SetAllPoints(rel)
    self._allPoints = rel or self._parent
    self._points = {}
  end
  function t:GetPoint(i)
    local p = self._points[i or 1]
    if not p then return nil end
    return p[1], p[2], p[3], p[4], p[5]
  end
  function t:GetNumPoints() return #self._points end
  function t:SetSize(w, h) self._w, self._h = w, h end
  function t:SetWidth(w) self._w = w end
  function t:SetHeight(h) self._h = h end
  function t:GetWidth()
    if self._allPoints and self._allPoints.GetWidth then return self._allPoints:GetWidth() end
    return self._w or 0
  end
  function t:GetHeight()
    if self._allPoints and self._allPoints.GetHeight then return self._allPoints:GetHeight() end
    return self._h or 0
  end
  local function relBox(rel)
    rel = rel or _G.UIParent
    if not rel then return 0, 0, SCREEN_W, SCREEN_H end
    return rel:GetLeft() or 0, rel:GetBottom() or 0, rel:GetWidth() or 0, rel:GetHeight() or 0
  end
  local function anchorXY(rel, relPoint)
    local l, b, w, h = relBox(rel)
    relPoint = relPoint or "CENTER"
    local x, y
    if relPoint:find("RIGHT") then x = l + w elseif relPoint:find("LEFT") then x = l else x = l + w / 2 end
    if relPoint:find("TOP") then y = b + h elseif relPoint:find("BOTTOM") then y = b else y = b + h / 2 end
    return x, y
  end
  function t:GetLeft()
    if self._allPoints then
      local l = relBox(self._allPoints)
      return l
    end
    local p = self._points[1]
    if not p then return 0 end
    local ax = anchorXY(p[2], p[3])
    local x = ax + (p[4] or 0)
    local w = self:GetWidth() or 0
    if p[1]:find("RIGHT") then return x - w end
    if p[1]:find("LEFT") then return x end
    return x - w / 2
  end
  function t:GetBottom()
    if self._allPoints then
      local _, b = relBox(self._allPoints)
      return b
    end
    local p = self._points[1]
    if not p then return 0 end
    local _, ay = anchorXY(p[2], p[3])
    local y = ay + (p[5] or 0)
    local h = self:GetHeight() or 0
    if p[1]:find("TOP") then return y - h end
    if p[1]:find("BOTTOM") then return y end
    return y - h / 2
  end
  function t:GetRight() return (self:GetLeft() or 0) + (self:GetWidth() or 0) end
  function t:GetTop() return (self:GetBottom() or 0) + (self:GetHeight() or 0) end
  function t.GetEffectiveScale() return 1 end
  function t:IsMouseOver() return self._over == true end
  function t:SetFrameStrata(s) self._strata = s end
  function t:GetFrameStrata() return self._strata or "MEDIUM" end
  function t:SetFrameLevel(l) self._level = l end
  function t:GetFrameLevel() return self._level or 1 end
  function t:Raise() self._level = math.max(self._level or 1, 200) end
  function t:Show()
    if self._shown then return end
    self._shown = true
    if visible(self) then fireShow(self) end
  end
  function t:Hide()
    if not self._shown then return end
    local was = visible(self)
    self._shown = false
    if focused == self then focused = nil end
    if was then fireHide(self) end
  end
  function t:IsShown() return self._shown end
  function t:IsVisible() return visible(self) end
  function t:SetShown(s) if s then self:Show() else self:Hide() end end
  function t:SetText(s) self._text = s end
  function t:GetText() return self._text or "" end
  function t:GetName() return self._name end
  function t:GetValue() return self._value or 0 end
  function t:SetValue(v) self._value = tonumber(v) or 0 end
  function t:SetMinMaxValues(a, b) self._minv, self._maxv = a, b end
  function t:GetMinMaxValues() return self._minv or 0, self._maxv or 0 end
  function t:GetStringWidth() return #(tostring(self._text or "")) * 6 end
  function t:GetStringHeight()
    if self._type == "FontString" then
      if not self._shown or (self._parent and self._parent.IsShown and not self._parent:IsShown()) then
        return 0
      end
      local text = tostring(self._text or "")
      local lines = 1
      for _ in text:gmatch("\n") do lines = lines + 1 end
      local wrap = tonumber(self._w) or 80
      if wrap < 8 then wrap = 8 end
      local extra = 0
      for line in (text .. "\n"):gmatch("(.-)\n") do
        extra = extra + math.max(0, math.ceil(#line / math.max(1, math.floor(wrap / 7))) - 1)
      end
      return (lines + extra) * 14
    end
    return 12
  end
  function t:SetFocus() focused = self end
  function t:ClearFocus() if focused == self then focused = nil end end
  function t:HasFocus() return focused == self end
  function t:SetAutoFocus(v) self._autoFocus = v and true or false end
  function t:IsAutoFocus() return self._autoFocus == true end
  function t:SetResizeBounds(minW, minH, maxW, maxH)
    self._minW, self._minH, self._maxW, self._maxH = minW, minH, maxW, maxH
  end
  function t:SetMinResize(w, h) self._minW, self._minH = w, h end
  function t:SetMaxResize(w, h) self._maxW, self._maxH = w, h end
  function t:GetResizeBounds() return self._minW, self._minH, self._maxW, self._maxH end
  function t:CreateFontString(n)
    local fs = widget(n or ((self._name or "anon") .. "FS"), "FontString", self)
    fs._shown = true
    self._kids[#self._kids + 1] = fs
    return fs
  end
  function t:CreateTexture(n)
    local tex = widget(n or ((self._name or "anon") .. "Tex"), "Texture", self)
    tex._shown = true
    self._kids[#self._kids + 1] = tex
    return tex
  end
  function t:CreateMaskTexture()
    return widget((self._name or "anon") .. "Mask", "MaskTexture", self)
  end
  function t:Click()
    local fn = self._scripts.OnClick
    if fn then fn(self, "LeftButton") end
  end
  function t:SetScrollChild(child)
    self._scrollChild = child
    if child and child.SetParent then child:SetParent(self) end
  end
  function t:GetScrollChild() return self._scrollChild end
  function t:SetAlpha(a) self._alpha = tonumber(a) or 0 end
  function t:GetAlpha()
    if self._alpha == nil then return 1 end
    return self._alpha
  end
  function t:EnableMouse(v) self._mouse = v and true or false end
  function t:IsMouseEnabled()
    if self._mouse == nil then return true end
    return self._mouse
  end
  function t:SetClipsChildren(v) self._clips = v and true or false end
  function t:GetClipsChildren() return self._clips == true end
  function t:SetTextInsets(l, r, top, b)
    self._insetL, self._insetR, self._insetT, self._insetB = l, r, top, b
  end
  function t:GetTextInsets()
    return self._insetL or 0, self._insetR or 0, self._insetT or 0, self._insetB or 0
  end
  function t:UpdateScrollChildRect() end
  function t:GetVerticalScroll() return tonumber(self._vscroll) or 0 end
  function t:SetVerticalScroll(v) self._vscroll = tonumber(v) or 0 end
  function t:GetVerticalScrollRange()
    local child = self._scrollChild
    local view = self:GetHeight() or 0
    local h = child and child.GetHeight and child:GetHeight() or 0
    local r = h - view
    if r < 0 then r = 0 end
    return r
  end
  setmetatable(t, {
    __index = function(self, k)
      if type(k) ~= "string" or k:sub(1, 1) == "_" then return nil end
      if not k:sub(1, 1):match("%u") then return nil end
      local fn
      if k:sub(1, 2) == "Is" or k:sub(1, 3) == "Has" then
        fn = function() return false end
      else
        fn = function(s) return s end
      end
      rawset(self, k, fn)
      return fn
    end,
  })
  return t
end

local function tocFiles(folder)
  local toc
  local p = io.popen('ls -1 "' .. folder:gsub('"', '\\"') .. '"/*.toc 2>/dev/null')
  if p then toc = p:read("*l"); p:close() end
  local files, name = {}, "ForeverPriceNotes"
  if toc then
    name = toc:match("([^/]+)%.toc$") or name
    for line in io.lines(toc) do
      local s = line:gsub("%s+$", ""):gsub("^%s+", "")
      if s ~= "" and not s:match("^#") then
        local rel = s:gsub("%s*%[.*$", "")
        if rel:match("%.lua$") then files[#files + 1] = folder .. "/" .. rel end
      end
    end
  end
  return name, files
end

_G.GetTime = function() return 100 end
_G.GetServerTime = function() return 1794807600 end
_G.time = function() return 1794807600 end
_G.date = function(fmt, ts) return os.date(fmt or "%Y-%m-%d", ts or 1794807600) end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end; return t end
_G.strsplit = function(sep, s)
  local out, from = {}, 1
  sep = sep or ":"
  while true do
    local i, j = string.find(s, sep, from, true)
    if not i then out[#out + 1] = string.sub(s, from); break end
    out[#out + 1] = string.sub(s, from, i - 1)
    from = j + 1
  end
  return unpack(out)
end
_G.InCombatLockdown = function() return false end
_G.issecretvalue = function() return false end
_G.UnitClass = function() return "Paladin", "PALADIN" end
_G.UnitFactionGroup = function() return "Alliance" end
_G.UnitName = function() return "Tester" end
_G.UnitLevel = function() return 60 end
_G.GetRealmName = function() return "Forever" end
_G.UIParent = widget("UIParent", "Frame")
_G.UIParent:SetSize(SCREEN_W, SCREEN_H)
_G.UIParent:SetPoint("BOTTOMLEFT", nil, "BOTTOMLEFT", 0, 0)
function _G.UIParent.GetLeft() return 0 end
function _G.UIParent.GetBottom() return 0 end
function _G.UIParent.GetRight() return SCREEN_W end
function _G.UIParent.GetTop() return SCREEN_H end
function _G.UIParent.GetWidth() return SCREEN_W end
function _G.UIParent.GetHeight() return SCREEN_H end
_G.Minimap = widget("Minimap", "Frame")
_G.Minimap:SetSize(140, 140)
_G.MinimapCluster = widget("MinimapCluster", "Frame")
_G.UISpecialFrames = { "GameMenuFrame", "QuestLogFrame" }
_G.SlashCmdList = {}
_G.GameTooltip = widget("GameTooltip", "GameTooltip")
_G.ItemRefTooltip = widget("ItemRefTooltip", "GameTooltip")
_G.ShoppingTooltip1 = widget("ShoppingTooltip1", "GameTooltip")
_G.ShoppingTooltip2 = widget("ShoppingTooltip2", "GameTooltip")
_G.WorldMapFrame = widget("WorldMapFrame", "Frame")
_G.WorldMapFrame.ScrollContainer = widget("WMSC", "Frame", _G.WorldMapFrame)
_G.WorldMapFrame.ScrollContainer.Child = widget("WMSCChild", "Frame", _G.WorldMapFrame.ScrollContainer)
_G.WorldMapFrame:Hide()
_G.CreateFrame = function(typ, fname, parent)
  local f = widget(fname or typ or "Frame", typ, parent or _G.UIParent)
  if parent and parent._kids then parent._kids[#parent._kids + 1] = f end
  frames[#frames + 1] = f
  if fname then _G[fname] = f end
  return f
end

local function loadLua(path)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk
end

_G.C_AddOns = {
  LoadAddOn = function(name)
    if name == "ForeverPriceNotes_PvPDB" then
      loadLua("ForeverPriceNotes_PvPDB/PvPDB.lua")()
      return true
    end
    if name == "ForeverPriceNotes_BISDB" then
      loadLua("ForeverPriceNotes_BISDB/BISDB.lua")()
      return true
    end
    if name == "ForeverPriceNotes_QuestDB" then
      loadLua("ForeverPriceNotes_QuestDB/QuestDB.lua")()
      return true
    end
    return false
  end,
  IsAddOnLoaded = function() return false end,
}
_G.LoadAddOn = _G.C_AddOns.LoadAddOn
_G.IsAddOnLoaded = _G.C_AddOns.IsAddOnLoaded

local hyperCalls = {}
function _G.GameTooltip.SetHyperlink(_, link)
  hyperCalls[#hyperCalls + 1] = link
  return true
end
function _G.GameTooltip.SetOwner() end
function _G.GameTooltip:AddLine(s)
  self._lines = self._lines or {}
  self._lines[#self._lines + 1] = s
end
function _G.GameTooltip:SetText(s) self._text = s; self._lines = {} end
function _G.GameTooltip:Show() self._shown = true end
function _G.GameTooltip:Hide() self._shown = false end

local timerQ = {}
_G.C_Timer = {
  After = function(_, fn)
    timerQ[#timerQ + 1] = fn
  end,
}
local function flushTimers()
  local q = timerQ
  timerQ = {}
  for i = 1, #q do q[i]() end
end



-- Source checks for the 0.20.4 scroll-child architecture.
do
  local ns = {}
  local chunk, err = loadfile(root .. "/ForeverPriceNotes/Logic.lua")
  if not chunk then error(err) end
  chunk("ForeverPriceNotes", ns)
  check("version 0.20.11", ns.VERSION == "0.20.11", ns.VERSION)
  local toc = readFile("ForeverPriceNotes/ForeverPriceNotes.toc")
  check("toc version 0.20.11", toc:find("## Version: 0.20.11", 1, true) ~= nil)
  check("toc interface 16001", toc:find("## Interface: 16001", 1, true) ~= nil)
  local core = readFile("ForeverPriceNotes/Core.lua")
  local mats = readFile("ForeverPriceNotes/MatTrack.lua")
  check("Core creates a named plain scroll child", core:find('CreateFrame("Frame", "ForeverPriceNotesScrollChild"', 1, true) ~= nil)
  check("Core sets the plain Frame as the scroll child", core:find("scroll:SetScrollChild(scrollChild)", 1, true) ~= nil)
  check("Core no longer uses the EditBox as the scroll child", core:find("scroll:SetScrollChild(edit)", 1, true) == nil)
  check("Core does not clip the notes scroll child", core:find("scrollChild:SetClipsChildren", 1, true) == nil)
  check("overlay is not parented to the EditBox", mats:find('CreateFrame("Frame", nil, edit)', 1, true) == nil)
  check("overlay does not enable child clipping", mats:find("SetClipsChildren, overlayFrame, true", 1, true) == nil)
  check("hidden EditBox uses alpha 0", mats:find("SetAlpha, edit, 0", 1, true) ~= nil)
  check("shown EditBox restores alpha 1", mats:find("SetAlpha, edit, 1", 1, true) ~= nil)
  check("toggle captures vertical scroll", mats:find("captureVerticalScroll", 1, true) ~= nil)
  check("toggle restores vertical scroll", mats:find("restoreVerticalScroll", 1, true) ~= nil)
  check("overlayText TOPLEFT only", mats:find('overlayText:SetPoint("TOPLEFT", overlayFrame, "TOPLEFT"', 1, true) ~= nil)
end

local name, files = tocFiles(root .. "/ForeverPriceNotes")
local ns = {}
for i = 1, #files do
  local chunk, err = loadfile(files[i])
  if not chunk then error(err) end
  local ok, e = pcall(chunk, name, ns)
  if not ok then error("LOAD FAIL " .. files[i] .. ": " .. tostring(e)) end
end

local function fire(event, ...)
  for i = 1, #frames do
    local f = frames[i]
    if f._events and f._events[event] and f._scripts and f._scripts.OnEvent then
      local ok, err = pcall(f._scripts.OnEvent, f, event, ...)
      if not ok then error("EVENT " .. event .. ": " .. tostring(err)) end
    end
  end
end

fire("ADDON_LOADED", name)
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", true, false)

check("loaded version", ns.VERSION == "0.20.11", ns.VERSION)

ns.Notes_ShowWindow()
flushTimers()

local edit = _G.ForeverPriceNotesEdit
local scroll = _G.ForeverPriceNotesScroll
local namedChild = _G.ForeverPriceNotesScrollChild
check("note edit exists", edit ~= nil)
check("scroll exists", scroll ~= nil)
check("named scroll child exists", namedChild ~= nil)

local scrollChild = scroll and scroll.GetScrollChild and scroll:GetScrollChild() or namedChild
check("scroll child is the plain Frame", scrollChild ~= nil and scrollChild == namedChild, scrollChild and scrollChild._name)
check("scroll child type is Frame", scrollChild and scrollChild._type == "Frame", scrollChild and scrollChild._type)
check("scroll child is not the EditBox", scrollChild ~= edit)
check("scroll child parent is the ScrollFrame", scrollChild and scrollChild:GetParent() == scroll)
check("scroll child does not clip children", not (scrollChild and scrollChild.GetClipsChildren and scrollChild:GetClipsChildren()))

check("edit parent is the scroll child", edit and edit:GetParent() == scrollChild)
check("edit is not parented to the ScrollFrame", edit and edit:GetParent() ~= scroll)

local overlayFrame, overlayText, overlayOn = ns.MatTrack_OverlayForTest()
check("overlay frame built", overlayFrame ~= nil and overlayText ~= nil)
check("overlay parent is the scroll child", overlayFrame and overlayFrame:GetParent() == scrollChild)
check("overlay is not parented to the EditBox", overlayFrame and overlayFrame:GetParent() ~= edit)
check("overlay is not parented to the ScrollFrame", overlayFrame and overlayFrame:GetParent() ~= scroll)
check("overlay type is Frame", overlayFrame and overlayFrame._type == "Frame", overlayFrame and overlayFrame._type)
check("overlay does not clip children", overlayFrame and overlayFrame.GetClipsChildren and overlayFrame:GetClipsChildren() ~= true)
check("overlay is click-through", overlayFrame and overlayFrame.IsMouseEnabled and overlayFrame:IsMouseEnabled() == false)
check("edit stays mouse-enabled", edit and edit.IsMouseEnabled and edit:IsMouseEnabled() == true)

local insetL, insetR, insetT, insetB = 4, 4, 4, 4
if edit and edit.GetTextInsets then
  insetL, insetR, insetT, insetB = edit:GetTextInsets()
end
local p1, rel, relPoint, x, y
if overlayText and overlayText.GetPoint then
  p1, rel, relPoint, x, y = overlayText:GetPoint(1)
end
check("overlayText TOPLEFT anchored", p1 == "TOPLEFT", p1)
check("overlayText left inset matches edit", tonumber(x) == tonumber(insetL), tostring(x) .. " vs " .. tostring(insetL))
check("overlayText top inset matches edit", tonumber(y) == -tonumber(insetT), tostring(y) .. " vs -" .. tostring(insetT))
check("overlayText is not shifted above the overlay", (tonumber(y) or 0) <= 0, y)
if overlayFrame and scrollChild and overlayFrame.GetTop and scrollChild.GetTop then
  local overlayTop = overlayFrame:GetTop() or 0
  local childTop = scrollChild:GetTop() or 0
  check("overlay top is not above the scroll child", overlayTop <= childTop + 0.1, "overlay=" .. tostring(overlayTop) .. " child=" .. tostring(childTop))
end
if overlayText and scrollChild and overlayText.GetTop and scrollChild.GetTop then
  local textTop = overlayText:GetTop() or 0
  local childTop = scrollChild:GetTop() or 0
  check("overlayText top is not above the scroll child", textTop <= childTop + 0.1, "text=" .. tostring(textTop) .. " child=" .. tostring(childTop))
end

-- Long note so the pane can scroll.
local long = {}
for i = 1, 40 do
  long[i] = string.format("%d [Linen Cloth]", i)
end
edit:SetText(table.concat(long, "\n"))
if edit.ClearFocus then edit:ClearFocus() end
flushTimers()

if ns.MatTrack_Mode() ~= "off" then
  ns.MatTrack_Toggle()
  flushTimers()
end
check("track mode starts off", ns.MatTrack_Mode() == "off", ns.MatTrack_Mode())
check("edit alpha is 1 while overlay is off", (edit.GetAlpha and edit:GetAlpha() or 1) == 1, edit.GetAlpha and edit:GetAlpha())

-- Scroll down, then toggle Track mats on and off.
local range = scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange() or 0
local want = math.min(80, math.max(0, range))
if want <= 0 then
  -- Force a scrolled offset even if the stub range is still small; restore clamps later.
  want = 40
end
scroll:SetVerticalScroll(want)
check("scrolled down before toggle", (scroll:GetVerticalScroll() or 0) == want, scroll:GetVerticalScroll())

ns.MatTrack_Toggle()
local afterOn = scroll:GetVerticalScroll() or 0
check("track mode on", ns.MatTrack_Mode() == "on", ns.MatTrack_Mode())
overlayFrame, overlayText, overlayOn = ns.MatTrack_OverlayForTest()
check("overlay shown", overlayFrame and overlayFrame:IsShown() == true)
check("overlayOn flag", overlayOn == true, tostring(overlayOn))
check("overlay alpha stays 1", (overlayFrame.GetAlpha and overlayFrame:GetAlpha() or 1) == 1, overlayFrame.GetAlpha and overlayFrame:GetAlpha())
check("edit alpha is 0 while overlay is on", edit.GetAlpha and edit:GetAlpha() == 0, edit.GetAlpha and edit:GetAlpha())
local rangeOn = scroll:GetVerticalScrollRange() or 0
local expectOn = want
if expectOn > rangeOn then expectOn = rangeOn end
if expectOn < 0 then expectOn = 0 end
check("scroll preserved immediately after Track mats On", afterOn == expectOn, "got=" .. tostring(afterOn) .. " want=" .. tostring(expectOn) .. " range=" .. tostring(rangeOn))

flushTimers()
local afterOnLater = scroll:GetVerticalScroll() or 0
rangeOn = scroll:GetVerticalScrollRange() or 0
expectOn = want
if expectOn > rangeOn then expectOn = rangeOn end
check("scroll preserved after deferred remeasure On", afterOnLater == expectOn, "got=" .. tostring(afterOnLater) .. " want=" .. tostring(expectOn) .. " range=" .. tostring(rangeOn))

-- Click/focus hides the overlay and restores EditBox alpha. Never auto-focus on toggle.
check("toggle did not focus the EditBox", not (edit.HasFocus and edit:HasFocus()))
if edit.SetFocus then edit:SetFocus() end
local focusScript = edit.GetScript and edit:GetScript("OnEditFocusGained")
if focusScript then focusScript(edit) end
flushTimers()
overlayFrame, overlayText, overlayOn = ns.MatTrack_OverlayForTest()
check("focus hides overlay", overlayOn ~= true, tostring(overlayOn))
check("focus restores edit alpha 1", edit.GetAlpha and edit:GetAlpha() == 1, edit.GetAlpha and edit:GetAlpha())

if edit.ClearFocus then edit:ClearFocus() end
local lost = edit.GetScript and edit:GetScript("OnEditFocusLost")
if lost then lost(edit) end
-- Focus-lost queues a throttled refresh; drive OnUpdate past 0.25s.
for i = 1, #frames do
  local f = frames[i]
  local upd = f._scripts and f._scripts.OnUpdate
  if upd and f._shown then upd(f, 0.3) end
end
flushTimers()
overlayFrame, overlayText, overlayOn = ns.MatTrack_OverlayForTest()
check("overlay returns after focus lost", overlayOn == true, tostring(overlayOn))
check("edit alpha 0 again after overlay returns", edit.GetAlpha and edit:GetAlpha() == 0, edit.GetAlpha and edit:GetAlpha())

scroll:SetVerticalScroll(want)
ns.MatTrack_Toggle()
local afterOff = scroll:GetVerticalScroll() or 0
check("track mode off", ns.MatTrack_Mode() == "off", ns.MatTrack_Mode())
check("overlay hidden after Off", overlayFrame and overlayFrame:IsShown() ~= true)
check("edit alpha restored after Off", edit.GetAlpha and edit:GetAlpha() == 1, edit.GetAlpha and edit:GetAlpha())
local rangeOff = scroll:GetVerticalScrollRange() or 0
local expectOff = want
if expectOff > rangeOff then expectOff = rangeOff end
if expectOff < 0 then expectOff = 0 end
check("scroll preserved immediately after Track mats Off", afterOff == expectOff, "got=" .. tostring(afterOff) .. " want=" .. tostring(expectOff) .. " range=" .. tostring(rangeOff))
flushTimers()
afterOff = scroll:GetVerticalScroll() or 0
rangeOff = scroll:GetVerticalScrollRange() or 0
expectOff = want
if expectOff > rangeOff then expectOff = rangeOff end
check("scroll preserved after deferred remeasure Off", afterOff == expectOff, "got=" .. tostring(afterOff) .. " want=" .. tostring(expectOff) .. " range=" .. tostring(rangeOff))

-- Heights stay in lockstep.
ns.MatTrack_Toggle()
flushTimers()
local childH = scrollChild and scrollChild:GetHeight() or 0
local editH = edit:GetHeight() or 0
local overlayH = overlayFrame and overlayFrame:GetHeight() or 0
local viewH = scroll:GetHeight() or 0
check("scroll child height covers the viewport", childH >= viewH, "child=" .. tostring(childH) .. " view=" .. tostring(viewH))
check("edit height matches scroll child", editH == childH, "edit=" .. tostring(editH) .. " child=" .. tostring(childH))
check("overlay height matches scroll child", overlayH == childH, "overlay=" .. tostring(overlayH) .. " child=" .. tostring(childH))

-- M1: wrapped plaintext must size the scroll child even with Track mats Off.
if ns.MatTrack_Mode() ~= "off" then
  ns.MatTrack_Toggle()
  flushTimers()
end
check("M1 track mats off", ns.MatTrack_Mode() == "off", ns.MatTrack_Mode())
local wrapLines = {}
for i = 1, 6 do
  wrapLines[i] = string.rep("W", 800)
end
local wrapText = table.concat(wrapLines, "\n")
edit:SetText(wrapText)
if edit.ClearFocus then edit:ClearFocus() end
scroll:SetWidth(420)
scroll:SetHeight(300)
local scrollSize = scroll.GetScript and scroll:GetScript("OnSizeChanged")
if scrollSize then scrollSize(scroll) end
flushTimers()
local wrapW = 420 - 22 - 4 - 8
local wrapEst = (ns.matTrackEstimateOverlayHeight(wrapText, wrapW, 14) or 0) + 24
local wrapChildH = scrollChild and scrollChild:GetHeight() or 0
check("M1 scroll child covers wrapped estimate", wrapChildH >= wrapEst, "child=" .. tostring(wrapChildH) .. " est=" .. tostring(wrapEst))

scroll:SetWidth(280)
if scrollSize then scrollSize(scroll) end
flushTimers()
local narrowChildH = scrollChild and scrollChild:GetHeight() or 0
check("M1 narrowing grows scroll child", narrowChildH > wrapChildH, "before=" .. tostring(wrapChildH) .. " after=" .. tostring(narrowChildH))

-- N2: bag refresh and Track all keep the current vertical scroll.
edit:SetText(table.concat(long, "\n"))
if scrollSize then
  scroll:SetWidth(420)
  scroll:SetHeight(300)
  scrollSize(scroll)
end
if edit.ClearFocus then edit:ClearFocus() end
if ns.MatTrack_Mode() ~= "on" then
  ns.MatTrack_Toggle()
end
flushTimers()
check("N2 track mats on", ns.MatTrack_Mode() == "on", ns.MatTrack_Mode())
local n2Range = scroll:GetVerticalScrollRange() or 0
check("N2 scroll range covers 80", n2Range >= 80, tostring(n2Range))
scroll:SetVerticalScroll(80)
fire("BAG_UPDATE")
for i = 1, #frames do
  local f = frames[i]
  local upd = f._scripts and f._scripts.OnUpdate
  if upd and f._shown then upd(f, 0.3) end
end
ns.MatTrack_TrackAll()
flushTimers()
check("N2 scroll stays 80 after bag refresh and Track all", (scroll:GetVerticalScroll() or 0) == 80, scroll:GetVerticalScroll())

-- S3: client grow then shrink of the EditBox must grow and then drop extra scroll-child height.
overlayFrame, overlayText, overlayOn = ns.MatTrack_OverlayForTest()
local setH = edit:GetHeight() or 0
check("S3 have a set edit height", setH > 0, tostring(setH))
local editSize = edit.GetScript and edit:GetScript("OnSizeChanged")
edit:SetHeight(800)
if editSize then editSize(edit, edit:GetWidth() or 0, 800) end
check("S3 grow scroll child to 800", (scrollChild and scrollChild:GetHeight() or 0) == 800, scrollChild and scrollChild:GetHeight())
check("S3 grow overlay to 800", overlayFrame and (overlayFrame:GetHeight() or 0) == 800, overlayFrame and overlayFrame:GetHeight())
local viewH3 = scroll:GetHeight() or 0
local rangeGrown = scroll:GetVerticalScrollRange() or 0
local intoExtra = math.min(rangeGrown, math.max(0, setH - viewH3) + 40)
if intoExtra <= math.max(0, setH - viewH3) then intoExtra = rangeGrown end
scroll:SetVerticalScroll(intoExtra)
check("S3 scrolled into extra height", (scroll:GetVerticalScroll() or 0) == intoExtra, scroll:GetVerticalScroll())
edit:SetHeight(setH)
if editSize then editSize(edit, edit:GetWidth() or 0, setH) end
check("S3 shrink scroll child back to editSetH", (scrollChild and scrollChild:GetHeight() or 0) == setH, "child=" .. tostring(scrollChild and scrollChild:GetHeight()) .. " setH=" .. tostring(setH))
check("S3 shrink overlay back to editSetH", overlayFrame and (overlayFrame:GetHeight() or 0) == setH, "overlay=" .. tostring(overlayFrame and overlayFrame:GetHeight()) .. " setH=" .. tostring(setH))
local rangeShrunk = scroll:GetVerticalScrollRange() or 0
local vShrunk = scroll:GetVerticalScroll() or 0
check("S3 shrink clamps vertical scroll", vShrunk <= rangeShrunk + 0.1, "v=" .. tostring(vShrunk) .. " range=" .. tostring(rangeShrunk))

-- S4: while the EditBox has focus, a bag refresh must not restore an older scroll.
if edit.SetFocus then edit:SetFocus() end
local focusGained = edit.GetScript and edit:GetScript("OnEditFocusGained")
if focusGained then focusGained(edit) end
flushTimers()
check("S4 edit has focus", edit.HasFocus and edit:HasFocus())
scroll:SetVerticalScroll(80)
fire("BAG_UPDATE")
for i = 1, #frames do
  local f = frames[i]
  local upd = f._scripts and f._scripts.OnUpdate
  if upd and f._shown then upd(f, 0.3) end
end
scroll:SetVerticalScroll(40)
flushTimers()
check("S4 focused bag refresh keeps newer scroll", (scroll:GetVerticalScroll() or 0) == 40, scroll:GetVerticalScroll())

-- S4: an unfocused refresh queues a deferred restore; focus then a newer scroll must win.
if edit.ClearFocus then edit:ClearFocus() end
local focusLost = edit.GetScript and edit:GetScript("OnEditFocusLost")
if focusLost then focusLost(edit) end
flushTimers()
scroll:SetVerticalScroll(80)
fire("BAG_UPDATE")
for i = 1, #frames do
  local f = frames[i]
  local upd = f._scripts and f._scripts.OnUpdate
  if upd and f._shown then upd(f, 0.3) end
end
if edit.SetFocus then edit:SetFocus() end
if focusGained then focusGained(edit) end
scroll:SetVerticalScroll(40)
flushTimers()
check("S4 deferred restore canceled after focus", (scroll:GetVerticalScroll() or 0) == 40, scroll:GetVerticalScroll())

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("%d passed, 0 failed", passed))
