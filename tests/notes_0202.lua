-- Lua 5.1 targeted tests for Notes 0.20.2:
-- Track mats Off label, selection while tracking is on, right-click highlight.
-- Not loaded by any TOC. Run: lua5.1 tests/notes_0202.lua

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

-- ---------------------------------------------------------------- pure logic
do
  local ns = {}
  local chunk, err = loadfile(root .. "/ForeverPriceNotes/Logic.lua")
  if not chunk then error(err) end
  chunk("ForeverPriceNotes", ns)
  check("version 0.20.11", ns.VERSION == "0.20.11", ns.VERSION)
  local toc = readFile("ForeverPriceNotes/ForeverPriceNotes.toc")
  check("toc version 0.20.11", toc:find("## Version: 0.20.11", 1, true) ~= nil)
  check("toc interface 16001", toc:find("## Interface: 16001", 1, true) ~= nil)
end

do
  local ns = {}
  local function load(path)
    local chunk, err = loadfile(root .. "/" .. path)
    if not chunk then error(err) end
    chunk("ForeverPriceNotes", ns)
  end
  load("ForeverPriceNotes/Logic.lua")
  load("ForeverPriceNotes/LayoutPlan.lua")
  local off = ns.Layout_MatTrackLabel("track", "off", 200)
  check("off mode label is Track mats: Off", off == "Track mats: Off", off)
  check("off mode label is never Track mats: On", off ~= "Track mats: On", off)
  local offBool = ns.Layout_MatTrackLabel("track", false, 200)
  check("false mode label is Track mats: Off", offBool == "Track mats: Off", offBool)
  local on = ns.Layout_MatTrackLabel("track", true, 200)
  check("true mode label is Track mats: On", on == "Track mats: On", on)
  local onStr = ns.Layout_MatTrackLabel("track", "on", 200)
  check("on string label is Track mats: On", onStr == "Track mats: On", onStr)
  local sel = ns.Layout_MatTrackLabel("track", "sel", 200)
  check("sel mode label is Track mats: Sel", sel == "Track mats: Sel", sel)
end

do
  local mats = readFile("ForeverPriceNotes/MatTrack.lua")
  check("paint passes boolean or sel, never off string",
    mats:find('mode == "sel" and "sel" or mode == "on"', 1, true) ~= nil)
  check("old off ternary is gone",
    mats:find('MatTrack_Mode() == "off" and false or ns.MatTrack_Mode()', 1, true) == nil)
  local core = readFile("ForeverPriceNotes/Core.lua")
  check("right-click restores highlight", core:find("restoreNoteHighlight", 1, true) ~= nil)
  check("scroll right-click opens notes menu", core:find("noteRightUp(edit, button)", 1, true) ~= nil)
  local edit = readFile("ForeverPriceNotes/NotesEdit.lua")
  check("menu ignores opening-click dismiss", edit:find("ignoreDismiss", 1, true) ~= nil)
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

local mouseX, mouseY = 120, 420
_G.GetCursorPosition = function() return mouseX, mouseY end
_G.MouseIsOver = function() return false end

ns.Notes_ShowWindow()
local edit = _G.ForeverPriceNotesEdit
local scroll = _G.ForeverPriceNotesScroll
check("note edit exists", edit ~= nil)
check("scroll exists", scroll ~= nil)

local hlA, hlB
local hlCalls = 0
if edit then
  function edit:HighlightText(a, b)
    hlCalls = hlCalls + 1
    self._hlA, self._hlB = a, b
    hlA, hlB = a, b
  end
  function edit:GetCursorPosition() return self._cursor or 0 end
  function edit:SetCursorPosition(pos) self._cursor = tonumber(pos) or 0 end
end

local function trackLabel()
  local cf = ns.MatTrack_ForTest and ns.MatTrack_ForTest()
  local btn = cf and cf.trackBtn
  local fs = btn and btn.label
  return fs and fs.GetText and fs:GetText() or nil
end

local function menuFrame()
  return _G.ForeverPriceNotesEditMenu
end

local function menuHasSel()
  local f = menuFrame()
  if not f or not f.rows then return false, false end
  for i = 1, #f.rows do
    local row = f.rows[i]
    if row and row.fpnId == "trackmats_sel" then
      return true, row.fpnEnabled == true
    end
  end
  return false, false
end

local function fireMouse(frame, down, button)
  local script = frame and frame.GetScript and frame:GetScript(down and "OnMouseDown" or "OnMouseUp")
  if type(script) == "function" then script(frame, button) end
end

local function dragSelect(a, b)
  mouseX, mouseY = 120, 420
  edit._cursor = a
  fireMouse(edit, true, "LeftButton")
  edit._cursor = b
  mouseX, mouseY = 140, 400
  local cursorChanged = edit:GetScript("OnCursorChanged")
  if type(cursorChanged) == "function" then
    cursorChanged(edit, 0, 0, 0, 14, "mouse")
  end
  fireMouse(edit, false, "LeftButton")
end

local function fireGlobalMouse(button)
  for i = 1, #frames do
    local f = frames[i]
    if f._events and f._events.GLOBAL_MOUSE_DOWN and f._scripts and f._scripts.OnEvent then
      f._scripts.OnEvent(f, "GLOBAL_MOUSE_DOWN", button or "RightButton")
    end
  end
end

-- Off button label
if ns.MatTrack_Mode() ~= "off" then ns.MatTrack_Toggle() end
flushTimers()
check("track mode starts off", ns.MatTrack_Mode() == "off", ns.MatTrack_Mode())
local labelOff = trackLabel()
check("off button label is Track mats: Off", labelOff == "Track mats: Off", labelOff)
check("off button label is never Track mats: On", labelOff ~= "Track mats: On", labelOff)

-- Toggle while already on, with a new selection, switches to Sel
local note = "Keep this header\n2 [Linen Cloth]\nKeep this footer\n3 [Wool Cloth]"
edit:SetText(note)
if edit.ClearFocus then edit:ClearFocus() end
ns.Notes_SetSelection(nil)
ns.MatTrack_Toggle()
flushTimers()
check("toggle from off with no selection is On", ns.MatTrack_Mode() == "on", ns.MatTrack_Mode())
local labelOn = trackLabel()
check("on button label is Track mats: On", labelOn == "Track mats: On", labelOn)

-- bytes: header 16 + newline = 17, line 2 is "2 [Linen Cloth]" (15 chars) -> 17..32
ns.Notes_SetSelection(17, 32)
ns.MatTrack_Toggle()
flushTimers()
check("toggle while On with selection is Sel", ns.MatTrack_Mode() == "sel", ns.MatTrack_Mode())
local tab = ns.currentTab(_G.ForeverPriceNotesDB)
local selStart = tab and tab.matTrackSelection and tab.matTrackSelection.startLine
check("sel range is line 2", selStart == 2, selStart)
check("selection consumed after sel switch", ns.Notes_GetSelection() == nil)
local labelSel = trackLabel()
check("sel button label is Track mats: Sel", labelSel == "Track mats: Sel", labelSel)

-- New selection while already Sel switches to the new range
-- line 4 starts after header(16)+nl+line2(15)+nl+footer(16)+nl = 50
ns.Notes_SetSelection(50, 63)
ns.MatTrack_Toggle()
flushTimers()
check("toggle while Sel with new selection stays Sel", ns.MatTrack_Mode() == "sel", ns.MatTrack_Mode())
tab = ns.currentTab(_G.ForeverPriceNotesDB)
local switched = tab and tab.matTrackSelection
local switchedDetail = switched and (tostring(switched.startLine) .. "-" .. tostring(switched.endLine))
check("sel range switched to line 4", switched and switched.startLine == 4, switchedDetail)

-- Toggle with no selection turns tracking off
ns.MatTrack_Toggle()
flushTimers()
check("toggle with no selection turns Off", ns.MatTrack_Mode() == "off", ns.MatTrack_Mode())
labelOff = trackLabel()
check("after Off, button label is Track mats: Off", labelOff == "Track mats: Off", labelOff)
check("after Off, button label is never Track mats: On", labelOff ~= "Track mats: On", labelOff)

-- Right-click with an active selection keeps highlight and opens the menu
edit:SetText(note)
if edit.ClearFocus then edit:ClearFocus() end
ns.Notes_SetSelection(17, 32)
edit:HighlightText(17, 32)
check("selection stored before right-click", ns.Notes_GetSelection() ~= nil)
-- Native 1.60.1 right-click collapses the visible highlight.
edit._hlA, edit._hlB = 32, 32
hlA, hlB = 32, 32
hlCalls = 0
fireMouse(edit, true, "RightButton")
fireMouse(edit, false, "RightButton")
local sa, sb = ns.Notes_GetSelection()
check("right-click preserves selection", sa == 17 and sb == 32, tostring(sa) .. "-" .. tostring(sb))
local hlNow = tostring(hlA) .. "-" .. tostring(hlB)
check("right-click re-applies HighlightText immediately", hlA == 17 and hlB == 32, hlNow)
check("right-click opens notes menu", ns.NotesEdit_MenuIsShown and ns.NotesEdit_MenuIsShown() == true)
local sawSel, selEnabled = menuHasSel()
check("menu shows Track mats (selection)", sawSel)
check("Track mats (selection) is enabled", selEnabled)

-- Same-click GLOBAL_MOUSE_DOWN must not dismiss the menu. Fire it before
-- the next-frame timer clears ignoreDismiss.
fireGlobalMouse("RightButton")
check("opening right-click does not dismiss menu", ns.NotesEdit_MenuIsShown and ns.NotesEdit_MenuIsShown() == true)
flushTimers()
check("right-click re-applies HighlightText next frame", hlA == 17 and hlB == 32, tostring(hlA) .. "-" .. tostring(hlB))
fireGlobalMouse("LeftButton")
check("later outside click dismisses menu", ns.NotesEdit_MenuIsShown and ns.NotesEdit_MenuIsShown() ~= true)

-- Scroll backdrop right-click also opens the menu and keeps selection
ns.Notes_SetSelection(17, 32)
edit._hlA, edit._hlB = 32, 32
fireMouse(scroll, true, "RightButton")
fireMouse(scroll, false, "RightButton")
sa, sb = ns.Notes_GetSelection()
check("scroll right-click preserves selection", sa == 17 and sb == 32, tostring(sa) .. "-" .. tostring(sb))
flushTimers()
check("scroll right-click opens notes menu", ns.NotesEdit_MenuIsShown and ns.NotesEdit_MenuIsShown() == true)
sawSel, selEnabled = menuHasSel()
check("scroll right-click menu has Track mats (selection)", sawSel and selEnabled)
if ns.NotesEdit_CloseMenu then ns.NotesEdit_CloseMenu("test") end
flushTimers()

-- Stuck itemShareAteRight must not suppress the Notes menu
ns.Notes_SetSelection(17, 32)
-- The flag is private; a leftover true with no share menu must still open Notes.
-- Drive it through a hyperlink click that does not open a share menu, then mouse-up.
local hyper = edit:GetScript("OnHyperlinkClick")
if type(hyper) == "function" then
  hyper(edit, "quest:1:60", "[A Quest]", "RightButton")
end
fireMouse(edit, true, "RightButton")
fireMouse(edit, false, "RightButton")
flushTimers()
local menuAfterLink = ns.NotesEdit_MenuIsShown and ns.NotesEdit_MenuIsShown()
check("right-click after non-item hyperlink still opens menu", menuAfterLink == true)
if ns.NotesEdit_CloseMenu then ns.NotesEdit_CloseMenu("test") end
flushTimers()

-- Plain left-click still clears the selection and the highlight
ns.Notes_SetSelection(17, 32)
edit:HighlightText(17, 32)
fireMouse(edit, true, "LeftButton")
fireMouse(edit, false, "LeftButton")
check("plain left-click clears selection", ns.Notes_GetSelection() == nil)
check("plain left-click does not open notes menu", ns.NotesEdit_MenuIsShown and ns.NotesEdit_MenuIsShown() ~= true)

-- After a drag, clearing the selection must not let a later right-click
-- resurrect the old range from S.dragAnchor / S.dragNat.
local function assertNoResurrect(label)
  hlCalls = 0
  fireMouse(edit, true, "RightButton")
  fireMouse(edit, false, "RightButton")
  check(label .. " keeps selection nil", ns.Notes_GetSelection() == nil)
  check(label .. " does not re-apply HighlightText", hlCalls == 0, tostring(hlCalls))
  flushTimers()
  check(label .. " next frame still no HighlightText", hlCalls == 0, tostring(hlCalls))
  local sawClearedSel = menuHasSel()
  check(label .. " menu has no Track mats (selection)", not sawClearedSel)
  if ns.NotesEdit_CloseMenu then ns.NotesEdit_CloseMenu("test") end
  flushTimers()
end

if ns.MatTrack_Mode() ~= "off" then ns.MatTrack_Toggle() end
flushTimers()
edit:SetText(note)
if edit.ClearFocus then edit:ClearFocus() end
dragSelect(17, 32)
local dragA, dragB = ns.Notes_GetSelection()
local dragDetail = tostring(dragA) .. "-" .. tostring(dragB)
check("drag select stores a range", dragA ~= nil and dragB ~= nil and dragA ~= dragB, dragDetail)
ns.MatTrack_Toggle()
flushTimers()
check("Track mats click consumed drag selection", ns.Notes_GetSelection() == nil)
assertNoResurrect("after Track mats click")
if ns.MatTrack_Mode() ~= "off" then ns.MatTrack_Toggle() end
flushTimers()

edit:SetText(note)
if edit.ClearFocus then edit:ClearFocus() end
dragSelect(17, 32)
check("drag select before Escape", ns.Notes_GetSelection() ~= nil)
local esc = edit:GetScript("OnEscapePressed")
if type(esc) == "function" then esc(edit) end
check("Escape cleared drag selection", ns.Notes_GetSelection() == nil)
assertNoResurrect("after Escape")

edit:SetText(note)
if edit.SetFocus then edit:SetFocus() end
dragSelect(17, 32)
check("drag select before typing", ns.Notes_GetSelection() ~= nil)
edit:SetText(note .. "x")
local textChanged = edit:GetScript("OnTextChanged")
if type(textChanged) == "function" then textChanged(edit, true) end
check("typing cleared drag selection", ns.Notes_GetSelection() == nil)
assertNoResurrect("after typing")

-- Keyboard caret move after a drag clears the remembered selection.
local rightHeld = false
_G.IsMouseButtonDown = function(btn)
  if btn == "RightButton" then return rightHeld end
  return false
end

if ns.MatTrack_Mode() ~= "off" then ns.MatTrack_Toggle() end
flushTimers()
edit:SetText(note)
if edit.SetFocus then edit:SetFocus() end
ns.MatTrack_Toggle()
flushTimers()
check("track On before keyboard caret test", ns.MatTrack_Mode() == "on", ns.MatTrack_Mode())
dragSelect(17, 32)
check("drag select before arrow key", ns.Notes_GetSelection() ~= nil)
edit._cursor = 4
rightHeld = false
local cursorChanged = edit:GetScript("OnCursorChanged")
if type(cursorChanged) == "function" then
  cursorChanged(edit, 0, 0, 0, 14, "keyboard")
end
check("arrow key clears remembered selection", ns.Notes_GetSelection() == nil)
ns.MatTrack_Toggle()
flushTimers()
check("Track mats after arrow key turns Off", ns.MatTrack_Mode() == "off", ns.MatTrack_Mode())
assertNoResurrect("after arrow key")

-- Right-click still keeps the drag selection if OnCursorChanged fires
-- while RightButton is down.
edit:SetText(note)
if edit.SetFocus then edit:SetFocus() end
dragSelect(17, 32)
local keepA, keepB = ns.Notes_GetSelection()
check("drag select before right-click caret move", keepA ~= nil and keepB ~= nil)
edit._hlA, edit._hlB = keepB, keepB
hlA, hlB = keepB, keepB
hlCalls = 0
rightHeld = true
fireMouse(edit, true, "RightButton")
edit._cursor = 4
if type(cursorChanged) == "function" then
  cursorChanged(edit, 0, 0, 0, 14, "mouse")
end
check("right-click caret move keeps selection", ns.Notes_GetSelection() ~= nil)
fireMouse(edit, false, "RightButton")
rightHeld = false
local keptA, keptB = ns.Notes_GetSelection()
check("right-click after caret move preserves selection", keptA == keepA and keptB == keepB,
  tostring(keptA) .. "-" .. tostring(keptB))
check("right-click after caret move re-applies HighlightText", hlA == keepA and hlB == keepB,
  tostring(hlA) .. "-" .. tostring(hlB))
flushTimers()
check("right-click after caret move opens notes menu",
  ns.NotesEdit_MenuIsShown and ns.NotesEdit_MenuIsShown() == true)
local sawKeepSel, keepSelEnabled = menuHasSel()
check("right-click after caret move shows Track mats (selection)", sawKeepSel)
check("Track mats (selection) stays enabled after caret move", keepSelEnabled)
if ns.NotesEdit_CloseMenu then ns.NotesEdit_CloseMenu("test") end
flushTimers()

-- IsMouseButtonDown("RightButton") may return 1 instead of true.
edit:SetText(note)
if edit.SetFocus then edit:SetFocus() end
dragSelect(17, 32)
local numA, numB = ns.Notes_GetSelection()
check("drag select before numeric RightButton", numA ~= nil and numB ~= nil)
_G.IsMouseButtonDown = function(btn)
  if btn == "RightButton" then return 1 end
  return false
end
fireMouse(edit, true, "RightButton")
edit._cursor = 4
if type(cursorChanged) == "function" then
  cursorChanged(edit, 0, 0, 0, 14, "mouse")
end
check("numeric RightButton keeps selection on caret move", ns.Notes_GetSelection() ~= nil)
fireMouse(edit, false, "RightButton")
local numKeptA, numKeptB = ns.Notes_GetSelection()
check("numeric RightButton preserves selection", numKeptA == numA and numKeptB == numB,
  tostring(numKeptA) .. "-" .. tostring(numKeptB))
flushTimers()
if ns.NotesEdit_CloseMenu then ns.NotesEdit_CloseMenu("test") end
flushTimers()

-- OnCursorChanged can fire after RightButton is released but before MouseUp.
_G.IsMouseButtonDown = function() return false end
edit:SetText(note)
if edit.SetFocus then edit:SetFocus() end
dragSelect(17, 32)
local relA, relB = ns.Notes_GetSelection()
check("drag select before released RightButton caret", relA ~= nil and relB ~= nil)
edit._hlA, edit._hlB = relB, relB
hlA, hlB = relB, relB
hlCalls = 0
fireMouse(edit, true, "RightButton")
edit._cursor = 4
if type(cursorChanged) == "function" then
  cursorChanged(edit, 0, 0, 0, 14, "mouse")
end
check("released RightButton caret move keeps selection", ns.Notes_GetSelection() ~= nil)
fireMouse(edit, false, "RightButton")
local relKeptA, relKeptB = ns.Notes_GetSelection()
check("released RightButton preserves selection", relKeptA == relA and relKeptB == relB,
  tostring(relKeptA) .. "-" .. tostring(relKeptB))
check("released RightButton re-applies HighlightText", hlA == relA and hlB == relB,
  tostring(hlA) .. "-" .. tostring(hlB))
flushTimers()
check("released RightButton opens notes menu",
  ns.NotesEdit_MenuIsShown and ns.NotesEdit_MenuIsShown() == true)
local sawRelSel, relSelEnabled = menuHasSel()
check("released RightButton shows Track mats (selection)", sawRelSel)
check("Track mats (selection) stays enabled after release", relSelEnabled)
if ns.NotesEdit_CloseMenu then ns.NotesEdit_CloseMenu("test") end
flushTimers()

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("%d passed, 0 failed", passed))
