-- Lua 5.1 targeted tests for Notes 0.20.7:
-- World Map Explorer button strata/level, OnSizeChanged, and (12, 32) anchor.
-- Not loaded by any TOC. Run: lua tests/notes_0206.lua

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

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local function widget(name, typ, parent)
  local t = {
    _name = name, _type = typ or "Frame", _scripts = {}, _hooks = {},
    _shown = true, _kids = {}, _parent = parent, _w = 184, _h = 128,
    _text = "", _strata = "MEDIUM", _level = 1,
  }
  function t:SetScript(ev, fn) self._scripts[ev] = fn end
  function t:GetScript(ev) return self._scripts[ev] end
  function t:HookScript(ev, fn)
    self._hooks[ev] = self._hooks[ev] or {}
    self._hooks[ev][#self._hooks[ev] + 1] = fn
  end
  function t:SetParent(p) self._parent = p end
  function t:GetParent() return self._parent end
  function t:SetPoint(point, a, b, c, d)
    local rel, relPoint, x, y
    if type(a) == "number" then
      x, y = a, b
    elseif type(b) == "number" then
      rel, x, y = a, b, c
    elseif type(c) == "number" then
      rel, relPoint, x, y = a, b, c, d
    else
      rel, relPoint = a, b
    end
    self._point = point
    self._rel = rel
    self._relPoint = relPoint
    self._px, self._py = x or 0, y or 0
  end
  function t:ClearAllPoints()
    self._point, self._rel, self._relPoint, self._px, self._py = nil, nil, nil, nil, nil
  end
  function t.SetAllPoints() end
  function t:SetSize(w, h) self._w, self._h = w, h end
  function t:Show() self._shown = true end
  function t:Hide() self._shown = false end
  function t:IsShown() return self._shown end
  function t:SetText(s) self._text = s or "" end
  function t:GetText() return self._text end
  function t:CreateFontString()
    local fs = widget((self._name or "anon") .. "FS", "FontString", self)
    self._kids[#self._kids + 1] = fs
    return fs
  end
  function t:CreateTexture()
    local tex = widget((self._name or "anon") .. "Tex", "Texture", self)
    function tex.SetColorTexture() end
    self._kids[#self._kids + 1] = tex
    return tex
  end
  function t:SetFrameStrata(s) self._strata = s end
  function t:GetFrameStrata() return self._strata end
  function t:SetFrameLevel(n) self._level = n end
  function t:GetFrameLevel() return self._level end
  function t.RegisterEvent() end
  function t.UnregisterEvent() end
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

local function fire(frame, ev)
  local hooks = frame and frame._hooks and frame._hooks[ev]
  if not hooks then return 0 end
  for i = 1, #hooks do
    hooks[i](frame)
  end
  return #hooks
end

_G.UIParent = widget("UIParent", "Frame")
_G.WorldMapFrame = widget("WorldMapFrame", "Frame")
_G.WorldMapFrame:Hide()
_G.WorldMapFrame._strata = "MEDIUM"
_G.WorldMapFrame._level = 1
_G.WorldMapFrame.GetMapID = function() return 1429 end
_G.CreateFrame = function(typ, fname, parent)
  local f = widget(fname or typ or "Frame", typ, parent or _G.UIParent)
  if fname then _G[fname] = f end
  return f
end
_G.GameTooltip = widget("GameTooltip", "GameTooltip")
function _G.GameTooltip.SetOwner() end
function _G.GameTooltip.AddLine() end
_G.issecretvalue = function() return false end

local ns = {}
loadAddon("ForeverPriceNotes/Logic.lua", ns)
loadAddon("ForeverPriceNotes/ExplorerLogic.lua", ns)
loadAddon("ForeverPriceNotes/Explorer.lua", ns)

check("version 0.20.12", ns.VERSION == "0.20.12", ns.VERSION)
local toc = readFile("ForeverPriceNotes/ForeverPriceNotes.toc")
check("toc version 0.20.12", toc:find("## Version: 0.20.12", 1, true) ~= nil)

local function layer(strata, level)
  return ns.Explorer_WorldButtonLayer(strata, level)
end

local s, l = layer("MEDIUM", 1)
check("windowed MEDIUM 1 strata DIALOG", s == "DIALOG", s)
check("windowed MEDIUM 1 level 500", l == 500, l)

s, l = layer("HIGH", 10)
check("HIGH 10 strata DIALOG", s == "DIALOG", s)
check("HIGH 10 level 500", l == 500, l)

s, l = layer("DIALOG", 600)
check("DIALOG 600 strata DIALOG", s == "DIALOG", s)
check("DIALOG 600 level 620", l == 620, l)

s, l = layer("FULLSCREEN", 1)
check("FULLSCREEN 1 strata FULLSCREEN_DIALOG", s == "FULLSCREEN_DIALOG", s)
check("FULLSCREEN 1 level 5000", l == 5000, l)

s, l = layer("FULLSCREEN_DIALOG", 6000)
check("FULLSCREEN_DIALOG 6000 strata FULLSCREEN_DIALOG", s == "FULLSCREEN_DIALOG", s)
check("FULLSCREEN_DIALOG 6000 level 6020", l == 6020, l)

s, l = layer("TOOLTIP", 1)
check("TOOLTIP 1 strata TOOLTIP", s == "TOOLTIP", s)
check("TOOLTIP 1 level 5000", l == 5000, l)

s, l = layer(nil, nil)
check("unknown strata DIALOG", s == "DIALOG", s)
check("unknown level 500", l == 500, l)

s = layer("BACKGROUND", 1)
check("BACKGROUND stays DIALOG", s == "DIALOG", s)
s = layer("LOW", 1)
check("LOW stays DIALOG", s == "DIALOG", s)

local expSrc = readFile("ForeverPriceNotes/Explorer.lua")
check(
  "world map button parents to UIParent",
  expSrc:find('"FPNExplorerWorldBtn", _G.UIParent', 1, true) ~= nil
)
check(
  "world map button does not parent to WorldMapFrame",
  expSrc:find('"FPNExplorerWorldBtn", _G.WorldMapFrame', 1, true) == nil
)
check(
  "world map button anchors at 12, 32",
  expSrc:find('"BOTTOMLEFT", _G.WorldMapFrame, "BOTTOMLEFT", 12, 32', 1, true) ~= nil
)
check("HookWorldMap uses HookScript", expSrc:find("HookScript", 1, true) ~= nil)
check("HookWorldMap hooks OnSizeChanged", expSrc:find('"OnSizeChanged"', 1, true) ~= nil)
check("Explorer.lua does not SetScript WorldMapFrame", expSrc:find("WorldMapFrame:SetScript", 1, true) == nil)

ns.Explorer_Init({ say = function() end })
local btn = _G.FPNExplorerWorldBtn
check("world button created", btn ~= nil)
check("world button parent is UIParent", btn and btn:GetParent() == _G.UIParent)
check("world button starts hidden", btn and btn:IsShown() == false)
check("OnShow hooked", _G.WorldMapFrame._hooks.OnShow and #_G.WorldMapFrame._hooks.OnShow > 0)
check("OnHide hooked", _G.WorldMapFrame._hooks.OnHide and #_G.WorldMapFrame._hooks.OnHide > 0)
check("OnSizeChanged hooked", _G.WorldMapFrame._hooks.OnSizeChanged and #_G.WorldMapFrame._hooks.OnSizeChanged > 0)

_G.WorldMapFrame._strata = "MEDIUM"
_G.WorldMapFrame._level = 1
_G.WorldMapFrame:Show()
fire(_G.WorldMapFrame, "OnShow")
check("OnShow shows world button", btn and btn:IsShown() == true)
check("shown button strata DIALOG", btn and btn:GetFrameStrata() == "DIALOG", btn and btn:GetFrameStrata())
check("shown button level 500", btn and btn:GetFrameLevel() == 500, btn and btn:GetFrameLevel())
check("shown button point BOTTOMLEFT", btn and btn._point == "BOTTOMLEFT", btn and btn._point)
check("shown button relative WorldMapFrame", btn and btn._rel == _G.WorldMapFrame)
check("shown button relative point BOTTOMLEFT", btn and btn._relPoint == "BOTTOMLEFT", btn and btn._relPoint)
check("shown button x 12", btn and btn._px == 12, btn and btn._px)
check("shown button y 32", btn and btn._py == 32, btn and btn._py)

-- Maximize while the map stays open: OnSizeChanged re-applies strata/level.
_G.WorldMapFrame._strata = "FULLSCREEN"
_G.WorldMapFrame._level = 1
fire(_G.WorldMapFrame, "OnSizeChanged")
check("OnSizeChanged keeps button shown", btn and btn:IsShown() == true)
check(
  "OnSizeChanged FULLSCREEN strata",
  btn and btn:GetFrameStrata() == "FULLSCREEN_DIALOG",
  btn and btn:GetFrameStrata()
)
check("OnSizeChanged FULLSCREEN level", btn and btn:GetFrameLevel() == 5000, btn and btn:GetFrameLevel())
check("OnSizeChanged keeps y 32", btn and btn._py == 32, btn and btn._py)

_G.WorldMapFrame._strata = "MEDIUM"
_G.WorldMapFrame._level = 1
fire(_G.WorldMapFrame, "OnSizeChanged")
check("OnSizeChanged windowed strata DIALOG", btn and btn:GetFrameStrata() == "DIALOG", btn and btn:GetFrameStrata())
check("OnSizeChanged windowed level 500", btn and btn:GetFrameLevel() == 500, btn and btn:GetFrameLevel())

-- S1: OnSizeChanged can fire before WorldMapFrame strata updates.
_G.WorldMapFrame._strata = "MEDIUM"
_G.WorldMapFrame._level = 1
fire(_G.WorldMapFrame, "OnSizeChanged")
check(
  "deferred OnSizeChanged still DIALOG while map is MEDIUM",
  btn and btn:GetFrameStrata() == "DIALOG",
  btn and btn:GetFrameStrata()
)
check(
  "deferred OnSizeChanged still level 500 while map is MEDIUM",
  btn and btn:GetFrameLevel() == 500,
  btn and btn:GetFrameLevel()
)
check("deferred OnSizeChanged schedules one-shot OnUpdate", btn and btn:GetScript("OnUpdate") ~= nil)
_G.WorldMapFrame._strata = "FULLSCREEN"
_G.WorldMapFrame._level = 1
local onUpdate = btn and btn:GetScript("OnUpdate")
if onUpdate then onUpdate(btn, 0.016) end
check(
  "next-frame OnUpdate moves button to FULLSCREEN_DIALOG",
  btn and btn:GetFrameStrata() == "FULLSCREEN_DIALOG",
  btn and btn:GetFrameStrata()
)
check(
  "next-frame OnUpdate moves button to level 5000",
  btn and btn:GetFrameLevel() == 5000,
  btn and btn:GetFrameLevel()
)
check("one-shot OnUpdate clears itself", btn and btn:GetScript("OnUpdate") == nil)
check("next-frame OnUpdate keeps button shown", btn and btn:IsShown() == true)
check("next-frame OnUpdate keeps y 32", btn and btn._py == 32, btn and btn._py)

-- HideWorldButton cancels a pending one-shot and does not re-show.
_G.WorldMapFrame._strata = "MEDIUM"
_G.WorldMapFrame._level = 1
fire(_G.WorldMapFrame, "OnSizeChanged")
check("pending OnUpdate before hide", btn and btn:GetScript("OnUpdate") ~= nil)
_G.WorldMapFrame:Hide()
fire(_G.WorldMapFrame, "OnHide")
check("OnHide hides world button", btn and btn:IsShown() == false)
check("HideWorldButton clears pending OnUpdate", btn and btn:GetScript("OnUpdate") == nil)
_G.WorldMapFrame._strata = "FULLSCREEN_DIALOG"
_G.WorldMapFrame._level = 6000
local hiddenStrata = btn and btn:GetFrameStrata()
local hiddenLevel = btn and btn:GetFrameLevel()
fire(_G.WorldMapFrame, "OnSizeChanged")
check("OnSizeChanged does not show hidden button", btn and btn:IsShown() == false)
check("OnSizeChanged leaves hidden strata", btn and btn:GetFrameStrata() == hiddenStrata, btn and btn:GetFrameStrata())
check("OnSizeChanged leaves hidden level", btn and btn:GetFrameLevel() == hiddenLevel, btn and btn:GetFrameLevel())
check("hidden OnSizeChanged does not schedule OnUpdate", btn and btn:GetScript("OnUpdate") == nil)

-- A leftover one-shot that runs after Hide must not re-show or re-place.
_G.WorldMapFrame:Show()
fire(_G.WorldMapFrame, "OnShow")
_G.WorldMapFrame._strata = "MEDIUM"
_G.WorldMapFrame._level = 1
fire(_G.WorldMapFrame, "OnSizeChanged")
local leftover = btn and btn:GetScript("OnUpdate")
local shownStrata = btn and btn:GetFrameStrata()
if btn then btn:Hide() end
_G.WorldMapFrame._strata = "FULLSCREEN"
if leftover then leftover(btn, 0.016) end
check("leftover OnUpdate does not re-show hidden button", btn and btn:IsShown() == false)
check(
  "leftover OnUpdate does not re-place hidden button",
  btn and btn:GetFrameStrata() == shownStrata,
  btn and btn:GetFrameStrata()
)
check("leftover OnUpdate still clears itself", btn and btn:GetScript("OnUpdate") == nil)

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
