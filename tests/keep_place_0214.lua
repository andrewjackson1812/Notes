-- Lua 5.1 targeted tests for Notes 0.20.14:
-- Keep my place when I close Notes. Default on. Off is the 0.3.48 clean open.
-- Not loaded by any TOC. Run: lua5.1 tests/keep_place_0214.lua
-- luacheck: globals ForeverPriceNotesDB SlashCmdList

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end
if arg then
  for i = 1, #arg do
    if arg[i] == "--root" and arg[i + 1] then root = arg[i + 1] end
  end
end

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
    -- Fire OnHide while the frame is still considered visible, matching the client.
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
  function t.GetLineHeight() return 12 end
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
  function t.UpdateScrollChildRect() end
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
    if name == "ForeverPriceNotes_SpawnDB" then
      loadLua("ForeverPriceNotes_SpawnDB/SpawnDB.lua")()
      return true
    end
    if name == "ForeverPriceNotes_RewardDB" then
      loadLua("ForeverPriceNotes_RewardDB/RewardDB.lua")()
      return true
    end
    if name == "ForeverPriceNotes_TierDB" then
      loadLua("ForeverPriceNotes_TierDB/TierDB.lua")()
      return true
    end
    if name == "ForeverPriceNotes_EnchantDB" then
      loadLua("ForeverPriceNotes_EnchantDB/EnchantDB.lua")()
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


local printed = {}
local rawprint = print
_G.print = function(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
  local line = table.concat(parts, " ")
  printed[#printed + 1] = line
  rawprint(line)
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


local reloadPath = nil
local mutant = nil
local reloadCase = nil
if arg then
  for i = 1, #arg do
    if arg[i] == "--reload" then reloadPath = arg[i + 1] end
    if arg[i] == "--mutant" then mutant = arg[i + 1] end
    if arg[i] == "--case" then reloadCase = arg[i + 1] end
  end
end

if reloadPath then
  local chunk, err = loadfile(reloadPath)
  if not chunk then error(err) end
  ForeverPriceNotesDB = chunk()
end

fire("ADDON_LOADED", name)
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", true, false)

local function slash(msg)
  local fn = SlashCmdList and SlashCmdList.FOREVERPRICENOTES
  if fn then fn(msg) end
end

local function win()
  return _G.ForeverPriceNotesFrame
end

local function hideWin()
  local w = win()
  if w then w:Hide() end
  flushTimers()
end

local function plainOpen()
  ns.Notes_ShowWindow()
  flushTimers()
end

local function currentView()
  local covered, view = ns.Views_NotesCovered()
  if covered then return view end
  return "notes"
end

local function state()
  return ns.Quests_StateForTest()
end

local function clickQuests()
  ns.Views_ShowOnly("Quests")
  flushTimers()
end

local function clickNotes()
  ns.Views_ShowOnly(nil)
  flushTimers()
end

local function canon(v, seen)
  local tv = type(v)
  if tv == "nil" then return "nil" end
  if tv == "boolean" or tv == "number" then return tostring(v) end
  if tv == "string" then return string.format("%q", v) end
  if tv ~= "table" then return "nil" end
  seen = seen or {}
  if seen[v] then return "nil" end
  seen[v] = true
  local keys = {}
  for k in pairs(v) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
  local parts = { "{" }
  for i = 1, #keys do
    local k = keys[i]
    parts[#parts + 1] = "[" .. canon(k) .. "]=" .. canon(v[k], seen) .. ","
  end
  parts[#parts + 1] = "}"
  return table.concat(parts)
end

if mutant then
  ForeverPriceNotesDB.keepPlace = true
  ns.Notes_ShowWindow()
  flushTimers()
  local red = false
  if mutant == "novalidate" then
    ForeverPriceNotesDB.place = {
      view = "Quests",
      quests = { search = "stockade", viewChar = "NoSuch-Realm", profStep = 99999, rw = { cat = "not-a-cat" } },
    }
    -- Validation removed: restore reads the raw saved place.
    ns.Views_ShowOnly("Quests")
    flushTimers()
    local st = ns.Quests_StateForTest()
    red = not (st.viewChar == nil and st.profStep == "auto" and st.rwCat == "any")
  elseif mutant == "notescroll" then
    ns.Views_ShowOnly(nil)
    flushTimers()
    local sc = _G.ForeverPriceNotesScroll
    local scrollAt = sc and sc.GetVerticalScroll and sc:GetVerticalScroll() or -1
    red = scrollAt ~= 0
  elseif mutant == "resetrestore" then
    ns.Views_ShowOnly("Quests")
    flushTimers()
    ns.Quests_SetSearchForTest("stockade")
    ns.KeepPlace_Save()
    ns.Views_ShowOnly(nil)
    flushTimers()
    ns.Views_ShowOnly("Quests")
    flushTimers()
    local st = ns.Quests_StateForTest()
    red = st.search ~= "stockade"
  end
  os.exit(red and 0 or 1)
end

check("loaded version", ns.VERSION == "0.20.14", ns.VERSION)
local tocText = readFile("ForeverPriceNotes/ForeverPriceNotes.toc")
check("toc version 0.20.14", tocText:find("## Version: 0.20.14", 1, true) ~= nil)
check("KeepPlace.lua in TOC", readFile("ForeverPriceNotes/ForeverPriceNotes.toc"):find("KeepPlace.lua", 1, true) ~= nil)
if not reloadPath then
  check("default keepPlace on", ns.KeepPlace_On() == true)
end

if reloadPath and reloadCase then
  plainOpen()
  if reloadCase == "sessions_then_quests" or reloadCase == "tier_then_quests" then
    ns.Views_ShowOnly("Quests")
    flushTimers()
    local st = state()
    check(reloadCase .. " search", st.search == "stockade", st.search)
    check(reloadCase .. " chip", st.chip == "Dungeon", st.chip)
    check(reloadCase .. " selection", st.selected == 378, st.selected)
  elseif reloadCase == "sessions_then_tier" then
    ns.Views_ShowOnly("Tier")
    flushTimers()
    check("sessions_then_tier class", ns.Tier_State.cls == "PRIEST", ns.Tier_State.cls)
    check("sessions_then_tier tier", ns.Tier_State.tier == "t1", ns.Tier_State.tier)
    check("sessions_then_tier offset", ns.Tier_State.offset == 3, ns.Tier_State.offset)
  elseif reloadCase == "tier_then_sessions" then
    ns.Views_ShowOnly("Sessions")
    flushTimers()
    check("tier_then_sessions detail", ns._GoldUI and ns._GoldUI.view == "detail", ns._GoldUI and ns._GoldUI.view)
  elseif reloadCase == "quests_then_sessions" then
    ns.Views_ShowOnly("Sessions")
    flushTimers()
    check("quests_then_sessions detail", ns._GoldUI and ns._GoldUI.view == "detail", ns._GoldUI and ns._GoldUI.view)
  elseif reloadCase == "quests_then_tier" then
    ns.Views_ShowOnly("Tier")
    flushTimers()
    check("quests_then_tier class", ns.Tier_State.cls == "PRIEST", ns.Tier_State.cls)
    check("quests_then_tier tier", ns.Tier_State.tier == "t1", ns.Tier_State.tier)
    check("quests_then_tier offset", ns.Tier_State.offset == 3, ns.Tier_State.offset)
  elseif reloadCase == "turn_on_keeps_live" then
    plainOpen()
    ns.Views_ShowOnly("Sessions")
    flushTimers()
    if ns._GoldUI then ns._GoldUI.view = "list" end
    ns.Views_ShowOnly("Tier")
    flushTimers()
    if ns.Tier_State then ns.Tier_State.cls = "MAGE" end
    ns.Views_ShowOnly("Quests")
    flushTimers()
    ns.Quests_SetSearchForTest("deadmines")
    slash("keepplace on")
    ns.Views_ShowOnly("Tier")
    flushTimers()
    check("turn on keeps live Tier MAGE", ns.Tier_State.cls == "MAGE", ns.Tier_State.cls)
    ns.Views_ShowOnly("Sessions")
    flushTimers()
    check("turn on keeps live Sessions list", ns._GoldUI and ns._GoldUI.view == "list", ns._GoldUI and ns._GoldUI.view)
    ns.Views_ShowOnly("Quests")
    flushTimers()
    check("turn on keeps live Quests search", state().search == "deadmines", state().search)
  elseif reloadCase == "turn_on_restores_untouched" then
    check("off login does not write selectedPending",
      ForeverPriceNotesDB.place.quests.selectedPending == nil,
      ForeverPriceNotesDB.place.quests.selectedPending)
    plainOpen()
    ns.Views_ShowOnly("Sessions")
    flushTimers()
    slash("keepplace on")
    ns.Views_ShowOnly("Quests")
    flushTimers()
    local st = state()
    check("untouched Quests restores saved search", st.search == "stockade", st.search)
    check("untouched Quests restores saved chip", st.chip == "Dungeon", st.chip)
    ns.Views_ShowOnly("Tier")
    flushTimers()
    check("untouched Tier restores saved class", ns.Tier_State.cls == "PRIEST", ns.Tier_State.cls)
  elseif reloadCase == "off_pending" then
    local before = canon(ForeverPriceNotesDB.place)
    plainOpen()
    ns.Views_ShowOnly("Quests")
    flushTimers()
    ns.Views_ShowOnly("Tier")
    flushTimers()
    hideWin()
    fire("PLAYER_LOGOUT")
    local after = canon(ForeverPriceNotesDB.place)
    check("off use leaves selectedPending unchanged", before == after, after)
    check("selectedPending still stored", ForeverPriceNotesDB.place.quests.selectedPending == true,
      ForeverPriceNotesDB.place.quests.selectedPending)
  elseif reloadCase == "off_reload" then
    ForeverPriceNotesDB = ns.normalizeDB(ForeverPriceNotesDB)
    local before = canon(ForeverPriceNotesDB.place)
    plainOpen()
    ns.Views_ShowOnly("Quests")
    flushTimers()
    ns.Views_ShowOnly("Sessions")
    flushTimers()
    ns.Views_ShowOnly("Tier")
    flushTimers()
    hideWin()
    fire("PLAYER_LOGOUT")
    local after = canon(ForeverPriceNotesDB.place)
    check("off reload leaves saved place unchanged", before == after, after)
    if arg then
      for i = 1, #arg do
        if arg[i] == "--out" and arg[i + 1] then
          local out = io.open(arg[i + 1], "w")
          ForeverPriceNotesDB.keepPlace = true
          out:write("return " .. canon(ForeverPriceNotesDB) .. "\n")
          out:close()
        end
      end
    end
  elseif reloadCase == "restore_after_off" then
    plainOpen()
    ns.Views_ShowOnly("Quests")
    flushTimers()
    local st = state()
    check("option on again restores old search", st.search == "stockade", st.search)
    check("option on again restores old chip", st.chip == "Dungeon", st.chip)
    check("option on again restores old selection", st.selected == 378, st.selected)
    ns.Views_ShowOnly("Sessions")
    flushTimers()
    check("option on again restores Sessions detail", ns._GoldUI and ns._GoldUI.view == "detail",
      ns._GoldUI and ns._GoldUI.view)
    ns.Views_ShowOnly("Tier")
    flushTimers()
    check("option on again restores Tier class", ns.Tier_State.cls == "PRIEST", ns.Tier_State.cls)
  elseif reloadCase == "viewchar" then
    hideWin()
    check("viewChar survives close", ForeverPriceNotesDB.place.quests.viewChar == "Altguy-Realm",
      ForeverPriceNotesDB.place.quests.viewChar)
    plainOpen()
    ns.Views_ShowOnly("Quests")
    flushTimers()
    check("viewChar survives reopen", state().viewChar == "Altguy-Realm", state().viewChar)
  end
  print(string.format("%d passed, %d failed", passed, failed))
  if failed > 0 then os.exit(1) end
  return
end

if reloadPath then
  plainOpen()
  check("reload restores Quests view", currentView() == "Quests", currentView())
  local st = state()
  check("reload restores search", st.search == "stockade", st.search)
  check("reload restores Dungeon chip", st.chip == "Dungeon", st.chip)
  check("reload restores selection", st.selected == 378, st.selected)
  check("reload restores open group", (st.openGroups or 0) >= 1, st.openGroups)
  print(string.format("%d passed, %d failed", passed, failed))
  if failed > 0 then os.exit(1) end
  return
end

-- ---------------------------------------------------------------- 1. Option OFF
ForeverPriceNotesDB.keepPlace = false
plainOpen()
clickQuests()
check("off: quests shown", ns.Quests_IsShown() == true)
ns.Quests_SetSearchForTest("stockade")
ns.Quests_SetChipForTest("Dungeon")
ns.Quests_SelectForTest(378)
hideWin()
plainOpen()
check("off: reopen lands on Notes", currentView() == "notes", currentView())
clickQuests()
local off = state()
check("off: empty search", off.search == "", off.search)
check("off: status All", off.status == "All", off.status)
check("off: chip All", off.chip == "All", off.chip)
check("off: no open groups", off.openGroups == 0, off.openGroups)
check("off: nothing selected", off.selected == nil, off.selected)
check("off: scroll 0", off.offset == 0, off.offset)

-- ---------------------------------------------------------------- 2. Option ON hide/show
slash("keepplace on")
check("slash turns keepplace on", ns.KeepPlace_On() == true)
clickQuests()
ns.Quests_SetSearchForTest("stockade")
ns.Quests_SetChipForTest("Dungeon")
local q378 = ns.Quest_Get(378)
check("quest 378 exists", q378 ~= nil)
local stockKey = q378 and tostring(q378.z) or "Stockade"
ns.Quests_OpenGroupForTest(stockKey)
ns.Quests_SelectForTest(378)
ns.Quests_ScrollForTest(2)
local before = state()
check("on: search set", before.search == "stockade", before.search)
check("on: chip Dungeon", before.chip == "Dungeon", before.chip)
check("on: selected 378", before.selected == 378, before.selected)
local savedOffset = before.offset
hideWin()
plainOpen()
check("on: reopen shows Quests", currentView() == "Quests", currentView())
local after = state()
check("on: search kept", after.search == "stockade", after.search)
check("on: chip kept", after.chip == "Dungeon", after.chip)
check("on: selection kept", after.selected == 378, after.selected)
check("on: open group kept", (after.openGroups or 0) >= 1, after.openGroups)
check("on: scroll kept", after.offset == savedOffset, tostring(after.offset) .. " vs " .. tostring(savedOffset))
check("on: box text kept", after.boxText == "stockade", after.boxText)
check("on: mapShownFor is selection", after.mapShownFor == 378, after.mapShownFor)

-- ---------------------------------------------------------------- 3. Tab switch
clickNotes()
check("tab switch hid Quests", ns.Quests_IsShown() ~= true)
clickQuests()
local tab = state()
check("tab switch keeps search", tab.search == "stockade", tab.search)
check("tab switch keeps chip", tab.chip == "Dungeon", tab.chip)
check("tab switch keeps selection", tab.selected == 378, tab.selected)

-- ---------------------------------------------------------------- 4. Simulated /reload
ns.KeepPlace_Save()
local function ser(v, seen)
  local tv = type(v)
  if tv == "nil" then return "nil" end
  if tv == "boolean" or tv == "number" then return tostring(v) end
  if tv == "string" then return string.format("%q", v) end
  if tv ~= "table" then return "nil" end
  seen = seen or {}
  if seen[v] then return "nil" end
  seen[v] = true
  local parts = { "{" }
  for k, val in pairs(v) do
    local key
    if type(k) == "string" then key = "[" .. string.format("%q", k) .. "]"
    elseif type(k) == "number" then key = "[" .. tostring(k) .. "]"
    else key = nil end
    if key then parts[#parts + 1] = key .. "=" .. ser(val, seen) .. "," end
  end
  parts[#parts + 1] = "}"
  return table.concat(parts)
end
local dump = os.tmpname()
local df = io.open(dump, "w")
df:write("return " .. ser(ForeverPriceNotesDB) .. "\n")
df:close()
local cmd = string.format('lua5.1 %q --reload %q', root .. "/tests/keep_place_0214.lua", dump)
local okReload = os.execute(cmd)
check("reload child restored place", okReload == 0 or okReload == true, tostring(okReload))
os.remove(dump)

-- ---------------------------------------------------------------- 5. Invalid saved data
local db = ForeverPriceNotesDB
db.keepPlace = true
db.place = {
  view = "Quests",
  quests = { search = "stockade", status = "All", chip = "All", selected = 99999999, offset = 0 },
}
ns.KeepPlace_Normalize(db)
check("deleted quest id drops selection", db.place.quests.selected == nil, db.place.quests.selected)
check("deleted quest keeps search", db.place.quests.search == "stockade", db.place.quests.search)

db.place = { view = "NoSuchTab" }
ns.KeepPlace_Normalize(db)
check("unknown view becomes notes", db.place.view == "notes", db.place.view)

db.pvpToggles = db.pvpToggles or {}
db.pvpToggles.tab = false
db.place = { view = "PvP" }
ns.KeepPlace_Normalize(db)
check("PvP while hidden becomes notes", db.place.view == "notes", db.place.view)
db.pvpToggles.tab = true

local okBad, errBad = pcall(function()
  db.place = "nope"
  db.keepPlace = true
  ns.KeepPlace_Normalize(db)
  db.place = { view = "Quests", quests = { search = 12, offset = -4 } }
  ns.KeepPlace_Normalize(db)
end)
check("bad place/search/offset no Lua error", okBad == true, errBad)
check("place string dropped", db.place == nil or type(db.place) == "table")
if type(ForeverPriceNotesDB.place) == "table" and type(ForeverPriceNotesDB.place.quests) == "table" then
  local qn = ForeverPriceNotesDB.place.quests
  check("numeric search becomes empty", qn.search == "", qn.search)
  check("negative offset becomes 0", qn.offset == 0, qn.offset)
end

db.keepPlace = "yes"
ns.KeepPlace_Normalize(db)
check("keepPlace yes uses default on", ns.KeepPlace_On() == true)
check("keepPlace yes stored as missing/default", db.keepPlace == nil or db.keepPlace == true)

-- ---------------------------------------------------------------- 6. Notes tab
db.keepPlace = true
-- add a second tab and select it
local extra = ns.addTab(db, "KeepTab")
ns.setCurrentTab(db, extra.id)
hideWin()
plainOpen()
check("notes lastTab kept", db.lastTab == extra.id, db.lastTab)
check("load still calls showTop", readFile("ForeverPriceNotes/Core.lua"):find('S.showTop("load")', 1, true) ~= nil)

-- Put a long note, scroll down, close, reopen, confirm top.
clickNotes()
local tabRec = ns.getTab(db, db.lastTab)
if tabRec then
  tabRec.text = string.rep("line of note text\n", 40)
end
plainOpen()
flushTimers()
local box = _G.ForeverPriceNotesEdit
check("note edit box exists", box ~= nil)
if box and box.SetCursorPosition then box:SetCursorPosition(20) end
hideWin()
plainOpen()
flushTimers()
local noteScroll = _G.ForeverPriceNotesScroll
local scrollAt = noteScroll and noteScroll.GetVerticalScroll and noteScroll:GetVerticalScroll() or -1
check("note still opens at top (0.3.5)", scrollAt == 0, scrollAt)
check("note open still uses showTop", readFile("ForeverPriceNotes/Core.lua"):find('S.showTop("load")', 1, true) ~= nil)

-- ---------------------------------------------------------------- 7. Explicit opens
clickQuests()
ns.Quests_SetSearchForTest("keepme")
hideWin()
slash("quest stockade")
flushTimers()
local typed = state()
check("typed quest search starts clean then applies", typed.search == "stockade", typed.search)
check("typed quest search cleared old selection or applied search", typed.search == "stockade")

ns.Quests_SetSearchForTest("keepme")
ns.Quests_OpenTo(378)
flushTimers()
local opened = state()
check("OpenTo selects named quest", opened.selected == 378, opened.selected)
check("OpenTo starts clean search", opened.search == "", opened.search)

hideWin()
slash("ah")
flushTimers()
check("/pnotes ah opens AH", currentView() == "AH", currentView())

-- ---------------------------------------------------------------- 8. Clear
slash("keepplace on")
clickQuests()
ns.Quests_SetSearchForTest("stockade")
ns.Quests_SetChipForTest("Dungeon")
ns.Quests_SelectForTest(378)
local clearBtn = ns.Quests_ClearBtnForTest and ns.Quests_ClearBtnForTest()
check("Clear button exists", clearBtn ~= nil)
if clearBtn and clearBtn.Click then clearBtn:Click() end
local cleared = state()
check("Clear empties search", cleared.search == "", cleared.search)
check("Clear clears selection", cleared.selected == nil, cleared.selected)
hideWin()
plainOpen()
clickQuests()
local afterClear = state()
check("reopen after Clear is clean search", afterClear.search == "", afterClear.search)
check("reopen after Clear has no selection", afterClear.selected == nil, afterClear.selected)

-- ---------------------------------------------------------------- 9. No heavy work
clickQuests()
ns.Quests_SetSearchForTest("stockade")
ns.KeepPlace_Save()
local c0 = state().refreshCount or 0
clickNotes()
clickQuests()
local c1 = state().refreshCount or 0
check("restore refreshList once", (c1 - c0) == 1, tostring(c1 - c0))
local searchBox = _G.ForeverPriceNotesQuestSearch
check("restore does not focus search", not (searchBox and searchBox.HasFocus and searchBox:HasFocus()))

-- clean open count
ForeverPriceNotesDB.keepPlace = false
clickNotes()
local k0 = state().refreshCount or 0
clickQuests()
local k1 = state().refreshCount or 0
check("clean open refreshList once", (k1 - k0) == 1, tostring(k1 - k0))
ForeverPriceNotesDB.keepPlace = true

-- ---------------------------------------------------------------- 10. Tier and Gold sessions
if ns.goldSessionsAdd and ns.normalizeGoldSessions then
  ns.normalizeGoldSessions(db)
  local gs = db.goldSessions
  local entry = ns.goldSessionsAdd(gs, {
    started = 1, ended = 2, coin = 1, vend = 0, ah = 0, items = 0, secs = 1,
  }, "Keep session")
  ns.Sessions_Open()
  flushTimers()
  if entry and ns.Sessions_ShowDetail then ns.Sessions_ShowDetail(entry.id) end
  hideWin()
  plainOpen()
  check("on: sessions view restored", currentView() == "Sessions", currentView())
  check("on: sessions detail restored", ns._GoldUI and ns._GoldUI.view == "detail", ns._GoldUI and ns._GoldUI.view)
  hideWin()
  ForeverPriceNotesDB.keepPlace = false
  plainOpen()
  ns.Sessions_Open()
  flushTimers()
  check("off: sessions reset to list", ns._GoldUI and ns._GoldUI.view == "list", ns._GoldUI and ns._GoldUI.view)
  ForeverPriceNotesDB.keepPlace = true
end

if ns.Tier_Open then
  ns.Tier_Open()
  flushTimers()
  if ns.Tier_IsShown() then
    ns.Tier_State.cls = "MAGE"
    ns.Tier_State.tier = "t1"
    ns.Tier_State.offset = 3
    ns.Tier_State.opts = { ["MAGE:t1"] = "x" }
    hideWin()
    plainOpen()
    check("on: Tier view restored", currentView() == "Tier", currentView())
    check("on: Tier class restored", ns.Tier_State.cls == "MAGE", ns.Tier_State.cls)
    check("on: Tier scroll restored", ns.Tier_State.offset == 3, ns.Tier_State.offset)
    hideWin()
    ForeverPriceNotesDB.keepPlace = false
    plainOpen()
    ns.Tier_Open()
    flushTimers()
    local tierReset = ns.Tier_State.cls ~= "MAGE" or ns.Tier_State.cls == ns.Tier_State.mine
    check("off: Tier class reset", tierReset, ns.Tier_State.cls)
    ForeverPriceNotesDB.keepPlace = true
    -- In-window tab switch must keep the live Tier class, not the stale save.
    ns.Tier_Open()
    flushTimers()
    ns.Tier_State.cls = "MAGE"
    hideWin()
    plainOpen()
    check("tier reopen restored MAGE", ns.Tier_State.cls == "MAGE", ns.Tier_State.cls)
    ns.Tier_State.cls = "PRIEST"
    clickNotes()
    ns.Views_ShowOnly("Tier")
    flushTimers()
    check("tier tab switch keeps live PRIEST", ns.Tier_State.cls == "PRIEST", ns.Tier_State.cls)
  else
    check("Tier tab opened", false, "Tier data did not load")
  end
end

if ns.Sessions_Open and ns._GoldUI then
  ns.Sessions_Open()
  flushTimers()
  ns._GoldUI.view = "detail"
  hideWin()
  plainOpen()
  check("sessions reopen restored detail", ns._GoldUI.view == "detail", ns._GoldUI.view)
  ns._GoldUI.view = "list"
  clickNotes()
  ns.Sessions_Open()
  flushTimers()
  check("sessions tab switch keeps live list", ns._GoldUI.view == "list", ns._GoldUI.view)
end

clickQuests()
ns.Views_ShowOnly("Settings")
flushTimers()
local savedView = ForeverPriceNotesDB.place and ForeverPriceNotesDB.place.view
check("Quests to Settings saves view Settings", savedView == "Settings", savedView)

do
  local d = ForeverPriceNotesDB
  d.place = {
    view = "Quests",
    quests = {
      search = "stockade", status = "All", chip = "All",
      viewChar = "NoSuch-Realm", profStep = 99999,
      rw = { cat = "not-a-cat" },
    },
    tier = {
      cls = "MAGE", tier = "t1",
      opts = { bad = true, ["NOPE:t1"] = "x", ["MAGE:t1"] = "holy", ["PRIEST:t0"] = {} },
    },
  }
  ns.KeepPlace_Normalize(d)
  check("unknown viewChar falls back", d.place.quests.viewChar == nil, d.place.quests.viewChar)
  check("unknown profStep falls back", d.place.quests.profStep == "auto", d.place.quests.profStep)
  check("unknown reward cat falls back", d.place.quests.rw.cat == "any", d.place.quests.rw.cat)
  check("bad tier opt key dropped", d.place.tier.opts.bad == nil and d.place.tier.opts["NOPE:t1"] == nil)
  check("bad tier opt value dropped", d.place.tier.opts["MAGE:t1"] == "holy" and d.place.tier.opts["PRIEST:t0"] == nil,
    d.place.tier.opts["MAGE:t1"])
end

-- ---------------------------------------------------------------- 11. Layout
do
  local L = ns.SettingsLogic
  local function measure(text) return #(tostring(text or "")) * 5.6 end
  local function rectsOverlap(a, b)
    if not a or not b then return false end
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
  end
  local widths = { 480, 560, 720, 1100 }
  local found = false
  for i = 1, #L.ENTRIES do if L.ENTRIES[i].id == "pn_keepplace" then found = true end end
  check("settings has keepplace row", found)
  for _, w in ipairs(widths) do
    local rows = L.Plan(w, L.ENTRIES, L.GROUPS, measure)
    local rects = {}
    local outside = 0
    local overlaps = 0
    local labelOk = false
    for r = 1, #rows do
      local row = rows[r]
      local list = {}
      if row.kind == "head" then list[#list + 1] = { x = row.x, y = row.y, w = row.w, h = row.h }
      else
        if row.check then list[#list + 1] = row.check end
        if row.label then list[#list + 1] = row.label end
        if row.slash then list[#list + 1] = row.slash end
        if row.help then list[#list + 1] = row.help end
      end
      if row.id == "pn_keepplace" then
        local e
        for j = 1, #L.ENTRIES do if L.ENTRIES[j].id == "pn_keepplace" then e = L.ENTRIES[j] end end
        local need = measure(e.label) + 4
        labelOk = row.label ~= nil and row.label.w + 0.1 >= need
      end
      for n = 1, #list do
        local rc = list[n]
        if rc.x < -0.1 or rc.y < -0.1 or rc.x + rc.w > w + 0.1 then outside = outside + 1 end
        rects[#rects + 1] = rc
      end
    end
    for a = 1, #rects do
      for b = a + 1, #rects do
        if rectsOverlap(rects[a], rects[b]) then overlaps = overlaps + 1 end
      end
    end
    check("layout " .. w .. " overlaps 0", overlaps == 0, overlaps)
    check("layout " .. w .. " outside 0", outside == 0, outside)
    check("layout " .. w .. " label or tooltip", labelOk == true)
  end
end

-- ---------------------------------------------------------------- 12. Red proofs
-- Each mutant changes the live behavior or the source the real checks read.
-- The same assertion the real code passes must fail on the mutant.
local function mutantGoesRed(label, probe)
  check("mutant goes red: " .. label, probe() ~= true)
end

do
  local realOn = ns.KeepPlace_On
  ns.KeepPlace_On = function() return false end
  ForeverPriceNotesDB.keepPlace = true
  clickQuests()
  ns.Quests_SetSearchForTest("stockade")
  hideWin()
  plainOpen()
  mutantGoesRed("ignore option", function()
    return currentView() == "Quests" and state().search == "stockade"
  end)
  ns.KeepPlace_On = realOn
end

local function shellOk(rc)
  return rc == 0 or rc == true
end

local function runMutant(which)
  local dir = os.tmpname() .. "_kp"
  os.execute("rm -rf '" .. dir .. "' && mkdir -p '" .. dir .. "'")
  os.execute(string.format("cp -a %q %q", root .. "/ForeverPriceNotes", dir .. "/ForeverPriceNotes"))
  for _, folder in ipairs({
    "ForeverPriceNotes_QuestDB", "ForeverPriceNotes_SpawnDB", "ForeverPriceNotes_RewardDB",
    "ForeverPriceNotes_TierDB", "ForeverPriceNotes_BISDB", "ForeverPriceNotes_PvPDB",
    "ForeverPriceNotes_ProfDB", "ForeverPriceNotes_EnchantDB",
  }) do
    local src = root .. "/" .. folder
    if root == "." then src = io.popen("pwd"):read("*l") .. "/" .. folder end
    os.execute(string.format("ln -s %q %q", src, dir .. "/" .. folder))
  end
  local path = dir .. "/ForeverPriceNotes/"
  local function patch(file, old, new)
    local fh = io.open(path .. file, "r")
    local s = fh:read("*a")
    fh:close()
    local n, count = s:gsub(old, new, 1)
    if count ~= 1 then error("mutant patch failed: " .. which .. " " .. file) end
    fh = io.open(path .. file, "w")
    fh:write(n)
    fh:close()
  end
  if which == "novalidate" then
    patch("KeepPlace.lua", "function ns%.KeepPlace_Normalize%(db%)",
      "function ns.KeepPlace_Normalize(db)\n  if true then return db end")
  elseif which == "notescroll" then
    patch("Core.lua", 'S%.showTop%("load"%)',
      "do local sc = S.scroll; if sc and sc.SetVerticalScroll then sc:SetVerticalScroll(40) end end")
  elseif which == "resetrestore" then
    patch("Quests.lua", "      restoreState%(%)", "      resetState()")
  end
  local launch = string.format("lua5.1 %q --mutant %q --root %q", arg[0], which, dir)
  local rc = os.execute(launch)
  os.execute("rm -rf '" .. dir .. "'")
  return shellOk(rc)
end

local function savedPlaceDump()
  return {
    version = 2,
    keepPlace = true,
    lastTab = "1",
    nextId = 2,
    tabs = { { id = "1", name = "Notes", text = "" } },
    questDone = { ["Altguy-Realm"] = { ids = { 378 }, t = 1 } },
    goldSessions = ForeverPriceNotesDB.goldSessions,
    place = {
      view = "Quests",
      quests = {
        search = "stockade", status = "All", chip = "Dungeon", other = false,
        factionStep = "auto", profStep = "auto",
        open = { ["34"] = true },
        selected = 378, offset = 0, viewChar = "Altguy-Realm",
        rw = { cat = "any", bis = false },
      },
      sessionsView = "detail",
      sessionsDetailId = (ForeverPriceNotesDB.goldSessions and ForeverPriceNotesDB.goldSessions.list
        and ForeverPriceNotesDB.goldSessions.list[1] and ForeverPriceNotesDB.goldSessions.list[1].id) or 1,
      tier = { cls = "PRIEST", tier = "t1", opts = {}, offset = 3 },
      map = { shownFor = 378 },
    },
  }
end

local function runReloadCase(caseName, firstView)
  local caseDump = os.tmpname()
  local data = savedPlaceDump()
  data.place.view = firstView
  local fh = io.open(caseDump, "w")
  fh:write("return " .. ser(data) .. "\n")
  fh:close()
  local launch = string.format("lua5.1 %q --reload %q --case %q", arg[0], caseDump, caseName)
  local rc = os.execute(launch)
  os.remove(caseDump)
  return rc == 0 or rc == true
end

check("reload Sessions then Quests keeps Quests place", runReloadCase("sessions_then_quests", "Sessions"))
check("reload Tier then Quests keeps Quests place", runReloadCase("tier_then_quests", "Tier"))
check("reload Sessions then Tier keeps Tier place", runReloadCase("sessions_then_tier", "Sessions"))
check("reload Tier then Sessions keeps Sessions detail", runReloadCase("tier_then_sessions", "Tier"))
check("reload Quests then Sessions keeps Sessions detail", runReloadCase("quests_then_sessions", "Quests"))
check("reload Quests then Tier keeps Tier place", runReloadCase("quests_then_tier", "Quests"))
check("reload viewChar survives close and reopen", runReloadCase("viewchar", "Sessions"))

if not (win() and win():IsShown()) then plainOpen() end
clickQuests()
slash("quest close")
flushTimers()
local closeView = ForeverPriceNotesDB.place and ForeverPriceNotesDB.place.view
check("quest close saves view notes", closeView == "notes", closeView)

local function placeSnap()
  return canon(ForeverPriceNotesDB.place)
end

local function useTabsCloseLogout()
  if not (win() and win():IsShown()) then plainOpen() end
  ns.Views_ShowOnly("Quests")
  flushTimers()
  ns.Views_ShowOnly("Sessions")
  flushTimers()
  ns.Views_ShowOnly("Tier")
  flushTimers()
  hideWin()
  fire("PLAYER_LOGOUT")
end

-- Mid-session: turn the option off after a place was saved while it was on.
ForeverPriceNotesDB.keepPlace = true
if not (win() and win():IsShown()) then plainOpen() end
clickQuests()
ns.Quests_SetSearchForTest("stockade")
ns.Quests_SetChipForTest("Dungeon")
ns.Quests_SelectForTest(378)
ns.Views_ShowOnly("Sessions")
flushTimers()
if ns._GoldUI then ns._GoldUI.view = "detail" end
ns.Views_ShowOnly("Tier")
flushTimers()
if ns.Tier_State then
  ns.Tier_State.cls = "PRIEST"
  ns.Tier_State.tier = "t1"
  ns.Tier_State.offset = 3
end
hideWin()
ForeverPriceNotesDB = ns.normalizeDB(ForeverPriceNotesDB)
local midBefore = placeSnap()
slash("keepplace off")
useTabsCloseLogout()
check("mid-session off leaves saved place unchanged", placeSnap() == midBefore, placeSnap())
slash("keepplace on")

local offDump = os.tmpname()
local offData = savedPlaceDump()
offData.keepPlace = false
local offFh = io.open(offDump, "w")
offFh:write("return " .. ser(offData) .. "\n")
offFh:close()
local offOut = os.tmpname()
local offLaunch = string.format("lua5.1 %q --reload %q --case off_reload --out %q", arg[0], offDump, offOut)
check("reload with option off leaves saved place unchanged", shellOk(os.execute(offLaunch)))
local onLaunch = string.format("lua5.1 %q --reload %q --case restore_after_off", arg[0], offOut)
check("turning the option back on restores the old place", shellOk(os.execute(onLaunch)))
os.remove(offDump)
os.remove(offOut)

local liveDump = os.tmpname()
local liveData = savedPlaceDump()
liveData.keepPlace = false
local liveFh = io.open(liveDump, "w")
liveFh:write("return " .. ser(liveData) .. "\n")
liveFh:close()
local liveLaunch = string.format("lua5.1 %q --reload %q --case turn_on_keeps_live", arg[0], liveDump)
check("turning on keeps views used while the option was off", shellOk(os.execute(liveLaunch)))
local untouchedLaunch = string.format("lua5.1 %q --reload %q --case turn_on_restores_untouched", arg[0], liveDump)
check("turning on still restores a view not shown while off", shellOk(os.execute(untouchedLaunch)))
liveData.place.quests.selectedPending = true
liveFh = io.open(liveDump, "w")
liveFh:write("return " .. ser(liveData) .. "\n")
liveFh:close()
local pendingLaunch = string.format("lua5.1 %q --reload %q --case off_pending", arg[0], liveDump)
check("option off leaves selectedPending unchanged", shellOk(os.execute(pendingLaunch)))
os.remove(liveDump)

if not mutant then
  check("mutant goes red: restore without validation", runMutant("novalidate"))
  check("mutant goes red: restore note scroll", runMutant("notescroll"))
  check("mutant goes red: reset on restore", runMutant("resetrestore"))
end

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
