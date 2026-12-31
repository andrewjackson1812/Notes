-- Lua 5.1 targeted tests for Notes 0.20.1:
-- trade: hover, Track mats overlay scroll height, selective Track mats.
-- Not loaded by any TOC. Run: lua5.1 tests/notes_0201.lua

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
  check("version 0.20.10", ns.VERSION == "0.20.10", ns.VERSION)
  check("toc version 0.20.10", readFile("ForeverPriceNotes/ForeverPriceNotes.toc"):find("## Version: 0.20.10", 1, true) ~= nil)
  check("toc interface 16001", readFile("ForeverPriceNotes/ForeverPriceNotes.toc"):find("## Interface: 16001", 1, true) ~= nil)

  check("raw item type", ns.hyperlinkType("item:2589") == "item")
  check("H item type", ns.hyperlinkType("|cff9d9d9d|Hitem:2589::::::::|h[Linen Cloth]|h|r") == "item")
  check("raw trade type", ns.hyperlinkType("trade:7411:1:2:3") == "trade")
  check("H trade type", ns.hyperlinkType("|cffffd000|Htrade:7411:1:2:3|h[Enchanting]|h|r") == "trade")
  check("item is tooltip safe", ns.hyperlinkTooltipSafe("item:2589") == true)
  check("spell is tooltip safe", ns.hyperlinkTooltipSafe("spell:133") == true)
  check("enchant is tooltip safe", ns.hyperlinkTooltipSafe("enchant:20008") == true)
  check("quest is tooltip safe", ns.hyperlinkTooltipSafe("quest:1:60") == true)
  check("trade is not tooltip safe", ns.hyperlinkTooltipSafe("trade:7411:1:2:3") ~= true)
  check("trade is trade", ns.hyperlinkIsTrade("|Htrade:7411:1:2:3|h[Enchanting]|h") == true)
  check("fpnmap is not tooltip safe", ns.hyperlinkTooltipSafe("fpnmap:1:10.0:20.0") ~= true)
end

do
  local ns = {}
  local function load(path)
    local chunk, err = loadfile(root .. "/" .. path)
    if not chunk then error(err) end
    chunk("ForeverPriceNotes", ns)
  end
  load("ForeverPriceNotes/Logic.lua")
  load("ForeverPriceNotes/MatTrackLogic.lua")

  local bags = { byId = {}, byName = {} }
  local note = "Keep this header\n2 [Linen Cloth]\nKeep this footer"
  local all = ns.matTrackColorNote(note, bags)
  check("full track colors the mat line", type(all) == "string" and all:find("Linen Cloth", 1, true) ~= nil and all ~= note, all)

  local sel = ns.matTrackColorNote(note, bags, { lineRange = { startLine = 2, endLine = 2 } })
  local lines = ns.matTrackSplitLines(sel)
  check("selection leaves header untouched", lines[1] == "Keep this header", lines[1])
  check("selection leaves footer untouched", lines[#lines] == "Keep this footer", lines[#lines])
  check("selection colors the selected mat line", lines[2] ~= "2 [Linen Cloth]", lines[2])
  check("selection does not rewrite saved-looking header/footer", sel:find("Keep this header", 1, true) ~= nil and sel:find("Keep this footer", 1, true) ~= nil)

  local outside = ns.matTrackColorNote(note, bags, { lineRange = { startLine = 1, endLine = 1 } })
  local ol = ns.matTrackSplitLines(outside)
  check("range on header leaves mat line plain", ol[2] == "2 [Linen Cloth]", ol[2])

  local sl, el = ns.matTrackByteRangeToLines(note, 17, 32)
  check("byte range maps to line 2", sl == 2 and el == 2, tostring(sl) .. "-" .. tostring(el))
  sl, el = ns.matTrackByteRangeToLines(note, 0, #note)
  check("full byte range covers all lines", sl == 1 and el == 3, tostring(sl) .. "-" .. tostring(el))

  local tall = ns.matTrackEstimateOverlayHeight("one\ntwo\nthree", 200, 14)
  check("estimate height covers 3 lines", tall >= 42, tostring(tall))
  local wrapped = ns.matTrackEstimateOverlayHeight(string.rep("x", 80), 70, 14)
  check("estimate height counts wraps", wrapped > 14, tostring(wrapped))
end

-- Source checks that OnHyperlinkEnter never SetHyperlink on trade:
do
  local core = readFile("ForeverPriceNotes/Core.lua")
  local enter = core:match('edit:SetScript%("OnHyperlinkEnter".-edit:SetScript%("OnHyperlinkLeave"')
  check("OnHyperlinkEnter block found", type(enter) == "string" and #enter > 40)
  check("hover checks hyperlinkIsTrade", enter and enter:find("hyperlinkIsTrade", 1, true) ~= nil)
  check("hover checks hyperlinkTooltipSafe", enter and enter:find("hyperlinkTooltipSafe", 1, true) ~= nil)
  check("hover keeps location links", enter and enter:find("isLocationLink", 1, true) ~= nil)
  check("hover trade hint Profession link", enter and enter:find("Profession link", 1, true) ~= nil)
  check("hover trade hint Click to open", enter and enter:find("Click to open", 1, true) ~= nil)
  local mats = readFile("ForeverPriceNotes/MatTrack.lua")
  check("overlayText TOPLEFT only", mats:find('overlayText:SetPoint%("TOPLEFT", overlayFrame, "TOPLEFT"') ~= nil)
  check("overlayText has no TOPRIGHT anchor", mats:find('overlayText:SetPoint%("TOPRIGHT"') == nil)
  check("overlayText has no BOTTOM anchor", mats:find('overlayText:SetPoint%("BOTTOM') == nil)
  check("showOverlay shows before paint", mats:find("overlayFrame:Show%(%)%s*\n%s*paintOverlay%(%)") ~= nil)
  check("UpdateScrollChildRect in Core", core:find("UpdateScrollChildRect", 1, true) ~= nil)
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

check("loaded version", ns.VERSION == "0.20.10", ns.VERSION)

ns.Notes_ShowWindow()
local edit = _G.ForeverPriceNotesEdit
local scroll = _G.ForeverPriceNotesScroll
check("note edit exists", edit ~= nil)
check("scroll exists", scroll ~= nil)

local enter = edit and edit:GetScript("OnHyperlinkEnter")
check("OnHyperlinkEnter installed", type(enter) == "function")

local function hover(link)
  hyperCalls = {}
  _G.GameTooltip._text = nil
  _G.GameTooltip._lines = {}
  enter(edit, link)
  return hyperCalls
end

local calls = hover("trade:7411:300:300:FFFFFF:FFFFFFFF")
check("trade hover does not SetHyperlink", #calls == 0, table.concat(calls, ","))
check("trade hover shows Profession link", _G.GameTooltip._text == "Profession link", _G.GameTooltip._text)
check("trade hover shows Click to open", _G.GameTooltip._lines and _G.GameTooltip._lines[1] == "Click to open")

calls = hover("|cffffd000|Htrade:7411:300:300:FFFFFF:FFFFFFFF|h[Enchanting]|h|r")
check("|Htrade hover does not SetHyperlink", #calls == 0, table.concat(calls, ","))

calls = hover("item:2589")
check("item hover SetHyperlink", #calls == 1 and calls[1] == "item:2589", table.concat(calls, ","))
calls = hover("spell:133")
check("spell hover SetHyperlink", #calls == 1 and calls[1] == "spell:133", table.concat(calls, ","))
calls = hover("enchant:20008")
check("enchant hover SetHyperlink", #calls == 1 and calls[1] == "enchant:20008", table.concat(calls, ","))
calls = hover("quest:783:60")
check("quest hover SetHyperlink", #calls == 1 and calls[1] == "quest:783:60", table.concat(calls, ","))

local loc = ns.formatLocationLink and ns.formatLocationLink(1413, 0.45, 0.60, "The Barrens")
if type(loc) == "string" then
  calls = hover(loc)
  check("fpnmap hover does not SetHyperlink", #calls == 0, table.concat(calls, ","))
  check("fpnmap hover shows a location label", type(_G.GameTooltip._text) == "string" and _G.GameTooltip._text ~= "", _G.GameTooltip._text)
end

-- Track mats overlay height / scroll
local scrollRectCalls = 0
if scroll then
  local orig = scroll.UpdateScrollChildRect
  scroll.UpdateScrollChildRect = function(self, ...)
    scrollRectCalls = scrollRectCalls + 1
    if type(orig) == "function" then return orig(self, ...) end
  end
  scroll.GetVerticalScrollRange = function(self)
    local child = (self.GetScrollChild and self:GetScrollChild()) or edit
    local view = self:GetHeight() or 0
    local h = child and child:GetHeight() or 0
    local r = h - view
    if r < 0 then r = 0 end
    return r
  end
  scroll.GetVerticalScroll = function(self) return tonumber(self._vscroll) or 0 end
  scroll.SetVerticalScroll = function(self, v) self._vscroll = tonumber(v) or 0 end
end

local long = {}
for i = 1, 40 do
  long[i] = string.format("%d [Linen Cloth]", i)
end
local longText = table.concat(long, "\n")
edit:SetText(longText)
if edit.ClearFocus then edit:ClearFocus() end

local overlayFrame, overlayText = ns.MatTrack_OverlayForTest()
check("overlay frame built", overlayFrame ~= nil and overlayText ~= nil)
local pts = overlayText and overlayText._points or {}
local hasBottom, hasTopRight, hasTopLeft = false, false, false
for i = 1, #pts do
  local p = pts[i][1] or ""
  if p:find("BOTTOM") then hasBottom = true end
  if p == "TOPRIGHT" then hasTopRight = true end
  if p == "TOPLEFT" then hasTopLeft = true end
end
check("overlayText TOPLEFT anchored", hasTopLeft)
check("overlayText unconstrained (no BOTTOM)", not hasBottom)
check("overlayText unconstrained (no TOPRIGHT)", not hasTopRight)

local shownAtMeasure = nil
if overlayText then
  local origH = overlayText.GetStringHeight
  overlayText.GetStringHeight = function(self)
    if shownAtMeasure == nil then
      shownAtMeasure = overlayFrame and overlayFrame:IsShown()
    end
    return origH(self)
  end
end

local hBefore = edit:GetHeight() or 0
scrollRectCalls = 0
ns.MatTrack_Toggle()
flushTimers()
check("track mode on", ns.MatTrack_Mode() == "on", ns.MatTrack_Mode())
check("overlay shown before first measure", shownAtMeasure == true, tostring(shownAtMeasure))
local contentH = ns.MatTrack_ContentHeight()
check("overlay content height covers long note", contentH > 200, tostring(contentH))
local hAfter = edit:GetHeight() or 0
check("edit grew for overlay", hAfter >= contentH or hAfter > hBefore, "before=" .. tostring(hBefore) .. " after=" .. tostring(hAfter) .. " content=" .. tostring(contentH))
check("UpdateScrollChildRect called", scrollRectCalls > 0, tostring(scrollRectCalls))
local range = scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange() or 0
check("scroll range reaches overlay bottom", range > 0 or hAfter <= (scroll:GetHeight() or 0), "range=" .. tostring(range) .. " editH=" .. tostring(hAfter))

-- Toggle off shrinks and clamps
if scroll.SetVerticalScroll then scroll:SetVerticalScroll(math.max(0, (edit:GetHeight() or 0) - 10)) end
ns.MatTrack_Toggle()
flushTimers()
check("track mode off", ns.MatTrack_Mode() == "off", ns.MatTrack_Mode())
local hOff = edit:GetHeight() or 0
check("edit shrank after Track mats Off", hOff < hAfter, "off=" .. tostring(hOff) .. " on=" .. tostring(hAfter))
local v = scroll.GetVerticalScroll and scroll:GetVerticalScroll() or 0
local rangeOff = scroll.GetVerticalScrollRange and scroll:GetVerticalScrollRange() or 0
check("scroll clamped after Off", v <= rangeOff + 0.1, "v=" .. tostring(v) .. " range=" .. tostring(rangeOff))

-- Selective tracking
local selNote = "Keep this header\n2 [Linen Cloth]\nKeep this footer"
edit:SetText(selNote)
if edit.ClearFocus then edit:ClearFocus() end
-- bytes: header is 16 chars, newline, line 2 starts at 17
ns.Notes_SetSelection(17, 32)
check("selection stored", ns.Notes_GetSelection() ~= nil)
local items = ns.MatTrack_MenuItems()
local sawSel = false
for i = 1, #items do if items[i].id == "trackmats_sel" then sawSel = true end end
check("menu offers Track mats (selection)", sawSel)

ns.MatTrack_Toggle()
flushTimers()
check("track mode sel", ns.MatTrack_Mode() == "sel", ns.MatTrack_Mode())
local db = _G.ForeverPriceNotesDB
local tab = ns.currentTab(db)
check("tab stores selection range", tab and tab.matTrackSelection and tab.matTrackSelection.startLine == 2, tab and tab.matTrackSelection and tab.matTrackSelection.startLine)
check("edit text untouched", edit:GetText() == selNote, edit:GetText())
check("tab.text not rewritten by overlay", (not tab) or tab.text == "" or tab.text == selNote, tab and tab.text)

overlayFrame, overlayText = ns.MatTrack_OverlayForTest()
local painted = overlayText and overlayText:GetText() or ""
local pl = ns.matTrackSplitLines(painted)
check("overlay header plain", pl[1] == "Keep this header", pl[1])
check("overlay footer plain", pl[#pl] == "Keep this footer", pl[#pl])
check("overlay selected line tracked", pl[2] ~= "2 [Linen Cloth]", pl[2])

items = ns.MatTrack_MenuItems()
local sawAll = false
for i = 1, #items do if items[i].id == "trackmats_all" then sawAll = true end end
check("menu offers Track all mats", sawAll)

ns.MatTrack_TrackAll()
flushTimers()
check("track all mode on", ns.MatTrack_Mode() == "on", ns.MatTrack_Mode())
tab = ns.currentTab(_G.ForeverPriceNotesDB)
check("track all cleared selection filter", tab and tab.matTrackSelection == nil)

ns.MatTrack_Toggle()
flushTimers()
check("toggle off from on", ns.MatTrack_Mode() == "off", ns.MatTrack_Mode())

-- ---------------------------------------------------------------- 0.20.1 audit
do
  local core = readFile("ForeverPriceNotes/Core.lua")
  local calc = readFile("ForeverPriceNotes/Calc.lua")
  local quests = readFile("ForeverPriceNotes/Quests.lua")
  local share = readFile("ForeverPriceNotes/Share.lua")
  local gear = readFile("ForeverPriceNotes/GearPlan.lua")
  check("cost list sizes child from text", core:find("costChild:SetHeight%(childH%)") ~= nil)
  check("cost list UpdateScrollChildRect", core:find("S.costScroll.UpdateScrollChildRect", 1, true) ~= nil)
  check("calc hover uses trade filter", calc:find("hyperlinkIsTrade", 1, true) ~= nil)
  check("calc break measures text height", calc:find("breakFS:GetStringHeight", 1, true) ~= nil)
  check("calc break UpdateScrollChildRect", calc:find("breakScroll.UpdateScrollChildRect", 1, true) ~= nil)
  check("quest detail UpdateScrollChildRect", quests:find("Q.dScroll.UpdateScrollChildRect", 1, true) ~= nil)
  check("quest detail slider range updated", quests:find("Q.dSlider:SetMinMaxValues%(0, range%)") ~= nil)
  check("share preview UpdateScrollChildRect", share:find("D.pv.UpdateScrollChildRect", 1, true) ~= nil)
  check("gear notes fitNotes", gear:find("G.fitNotes", 1, true) ~= nil)
end

local calcEdit = _G.ForeverPriceNotesCalcEdit
check("calc edit exists", calcEdit ~= nil)
if calcEdit and calcEdit.GetScript then
  local calcEnter = calcEdit:GetScript("OnHyperlinkEnter")
  check("calc OnHyperlinkEnter installed", type(calcEnter) == "function")
  if type(calcEnter) == "function" then
    hyperCalls = {}
    calcEnter(calcEdit, "trade:7411:300:300:FFFFFF:FFFFFFFF")
    check("calc trade hover does not SetHyperlink", #hyperCalls == 0, table.concat(hyperCalls, ","))
    hyperCalls = {}
    calcEnter(calcEdit, "item:2589")
    check("calc item hover SetHyperlink", #hyperCalls == 1 and hyperCalls[1] == "item:2589", table.concat(hyperCalls, ","))
  end
end

local cost = _G.ForeverPriceNotesCostScroll
local costChild = _G.ForeverPriceNotesCostChild
check("cost scroll exists", cost ~= nil and costChild ~= nil)
if costChild and ns.refreshNotePrices then
  local many = {}
  for i = 1, 30 do many[i] = "1 [Linen Cloth]" end
  edit:SetText(table.concat(many, "\n"))
  ns.refreshNotePrices()
  local ch = costChild:GetHeight() or 0
  local view = cost.GetHeight and (cost:GetHeight() or 0) or 0
  -- Old bug: child stayed 200 even when the view or the list was a different height.
  check("cost child is not stuck at 200", ch ~= 200 or view == 200, "child=" .. tostring(ch) .. " view=" .. tostring(view))
end

if ns.Calc_Toggle then ns.Calc_Toggle()
elseif ns.Calc_Show then ns.Calc_Show() end
local breakScroll = _G.ForeverPriceNotesCalcBreakScroll
check("calc break scroll exists", breakScroll ~= nil)
if breakScroll and breakScroll.GetScrollChild then
  local child = breakScroll:GetScrollChild()
  -- Force a long breakdown string onto the font if the calc UI exposed it.
  if child and child.GetHeight then
    check("calc break child has a height", (child:GetHeight() or 0) > 0, tostring(child:GetHeight()))
  end
end

-- ---------------------------------------------------------------- S1 / S2 review fixes
do
  local core = readFile("ForeverPriceNotes/Core.lua")
  local mats = readFile("ForeverPriceNotes/MatTrack.lua")
  local calc = readFile("ForeverPriceNotes/Calc.lua")
  local gear = readFile("ForeverPriceNotes/GearPlan.lua")
  local quests = readFile("ForeverPriceNotes/Quests.lua")
  check("S1 toggle clears remembered selection", mats:find("Notes_SetSelection%(nil%)") ~= nil)
  check("S1 escape clears selection", core:find("clearNoteSelection()", 1, true) ~= nil)
  check("S2 applyNoteText clears matTrackSelection", core:find("if tabNow then tabNow.matTrackSelection = nil end", 1, true) ~= nil)
  check("N1 off tooltip mentions drag", mats:find("Drag to highlight lines first", 1, true) ~= nil)
  check("N7 sel tooltip uses to not en dash", mats:find("lines %d to %d", 1, true) ~= nil)
  check("N5 calc trade hover has no Click to open", calc:find("Calc has no OnHyperlinkClick", 1, true) ~= nil)
  check("N4 gear notes measure FontString", gear:find("G.notesMeasure", 1, true) ~= nil)
  check("N6 quest slider not always shown", quests:find("childH > view + 1", 1, true) ~= nil)
end

local win = _G.ForeverPriceNotesFrame
if not (win and win:IsShown()) then ns.Notes_ShowWindow() end
edit:SetText("Keep this header\n2 [Linen Cloth]\nKeep this footer")
if edit.ClearFocus then edit:ClearFocus() end

-- S1: highlight -> Sel -> Off -> Track mats again is On, not Sel
ns.Notes_SetSelection(17, 32)
ns.MatTrack_Toggle()
flushTimers()
check("S1 first toggle is Sel", ns.MatTrack_Mode() == "sel", ns.MatTrack_Mode())
check("S1 selection consumed after toggle", ns.Notes_GetSelection() == nil)
ns.MatTrack_Toggle()
flushTimers()
check("S1 second toggle is Off", ns.MatTrack_Mode() == "off", ns.MatTrack_Mode())
ns.MatTrack_Toggle()
flushTimers()
check("S1 third toggle is On not Sel", ns.MatTrack_Mode() == "on", ns.MatTrack_Mode())
ns.MatTrack_Toggle()
flushTimers()

-- S1: highlight -> Escape -> Track mats is On
ns.Notes_SetSelection(17, 32)
local esc = edit:GetScript("OnEscapePressed")
if type(esc) == "function" then esc(edit) end
check("S1 escape cleared selection", ns.Notes_GetSelection() == nil)
ns.MatTrack_Toggle()
flushTimers()
check("S1 after escape Track mats is On", ns.MatTrack_Mode() == "on", ns.MatTrack_Mode())
ns.MatTrack_Toggle()
flushTimers()

-- S1: right-click with nothing highlighted has no Track mats (selection)
ns.Notes_SetSelection(nil)
local emptyItems = ns.MatTrack_MenuItems()
local sawEmptySel = false
for i = 1, #emptyItems do if emptyItems[i].id == "trackmats_sel" then sawEmptySel = true end end
check("S1 no selection menu item when nothing highlighted", not sawEmptySel)

-- S1: window hide clears selection
ns.Notes_SetSelection(0, 4)
check("S1 selection set before hide", ns.Notes_GetSelection() ~= nil)
if win then win:Hide() end
check("S1 hide cleared selection", ns.Notes_GetSelection() == nil)
ns.Notes_ShowWindow()

-- S2: applyNoteText clears matTrackSelection
edit:SetText("Keep this header\n2 [Linen Cloth]\nKeep this footer")
if edit.ClearFocus then edit:ClearFocus() end
ns.Notes_SetSelection(17, 32)
ns.MatTrack_Toggle()
flushTimers()
check("S2 sel before applyNoteText", ns.MatTrack_Mode() == "sel", ns.MatTrack_Mode())
if ns.MatTrack_NoteAPI and ns.MatTrack_NoteAPI.setText then
  ns.MatTrack_NoteAPI.setText("rewritten note\nsecond line")
end
tab = ns.currentTab(_G.ForeverPriceNotesDB)
check("S2 applyNoteText cleared matTrackSelection", tab and tab.matTrackSelection == nil)
ns.MatTrack_Toggle()
flushTimers()

-- S2: Note_InsertAtCursor with newline clears matTrackSelection
edit:SetText("Keep this header\n2 [Linen Cloth]\nKeep this footer")
if edit.ClearFocus then edit:ClearFocus() end
ns.Notes_SetSelection(17, 32)
ns.MatTrack_Toggle()
flushTimers()
check("S2 sel before insert", ns.MatTrack_Mode() == "sel", ns.MatTrack_Mode())
ns.Note_InsertAtCursor("extra\nline")
tab = ns.currentTab(_G.ForeverPriceNotesDB)
check("S2 insert newline cleared matTrackSelection", tab and tab.matTrackSelection == nil)
ns.MatTrack_Toggle()
flushTimers()

-- S2: loadTabIntoEdit line-count change clears matTrackSelection
local block = "1 [Linen Cloth]\n  -- Calc mats\n  stale one\n  stale two\n  -- end Calc mats"
edit:SetText(block)
tab = ns.currentTab(_G.ForeverPriceNotesDB)
if tab then
  tab.text = block
  tab.trackMats = true
  tab.matTrackSelection = { startLine = 1, endLine = 2 }
end
if win then win:Hide() end
ns.Notes_ShowWindow()
tab = ns.currentTab(_G.ForeverPriceNotesDB)
local refreshed = ns.MatTrack_RefreshTextOnOpen and select(1, ns.MatTrack_RefreshTextOnOpen(block)) or block
local function lineCount(s)
  local n = 1
  if type(s) == "string" then for _ in s:gmatch("\n") do n = n + 1 end end
  return n
end
check("S2 refresh changes line count", lineCount(refreshed) ~= lineCount(block), tostring(lineCount(block)) .. " -> " .. tostring(lineCount(refreshed)))
check("S2 loadTabIntoEdit cleared matTrackSelection", tab and tab.matTrackSelection == nil, tab and tab.matTrackSelection and tostring(tab.matTrackSelection.startLine))

-- S2b: one-line Calc Insert pads with newlines and must clear the saved line filter.
if ns.MatTrack_Mode() ~= "off" then ns.MatTrack_Toggle() end
flushTimers()
edit:SetText("Keep this header\n2 [Linen Cloth]\nKeep this footer")
if edit.ClearFocus then edit:ClearFocus() end
ns.Notes_SetSelection(17, 32)
ns.MatTrack_Toggle()
flushTimers()
check("S2b sel before one-line insert", ns.MatTrack_Mode() == "sel", ns.MatTrack_Mode())
edit._cursor = 8 -- mid line 1 ("Keep this header")
function edit:GetCursorPosition() return self._cursor or 0 end
function edit:SetCursorPosition(pos) self._cursor = tonumber(pos) or 0 end
if edit.SetFocus then edit:SetFocus() end
ns.Note_InsertAtCursor("one line")
tab = ns.currentTab(_G.ForeverPriceNotesDB)
check("S2b one-line insert cleared matTrackSelection", tab and tab.matTrackSelection == nil, tab and tab.matTrackSelection and tostring(tab.matTrackSelection.startLine))
if edit.ClearFocus then edit:ClearFocus() end
if ns.MatTrack_Mode() ~= "off" then ns.MatTrack_Toggle() end
flushTimers()

if calcEdit and calcEdit.GetScript then
  local calcEnter = calcEdit:GetScript("OnHyperlinkEnter")
  if type(calcEnter) == "function" then
    _G.GameTooltip._lines = {}
    calcEnter(calcEdit, "trade:7411:300:300:FFFFFF:FFFFFFFF")
    check("N5 calc trade tooltip has no second line", not (_G.GameTooltip._lines and _G.GameTooltip._lines[1]), _G.GameTooltip._lines and _G.GameTooltip._lines[1])
  end
end

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("%d passed, 0 failed", passed))
