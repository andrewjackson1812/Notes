-- Lua 5.1 regression for Notes 0.19.8: UIPanelScrollBarTemplate default
-- OnValueChanged calls self:GetParent():SetVerticalScroll(value). PvP list
-- and grid bars are parented to a plain Frame, so SetValue before the custom
-- handler is replaced errors with "attempt to call a nil value".
-- Not loaded by any TOC. Run: lua5.1 tests/pvp_scroll_0198.lua

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local ns = {}
loadAddon("ForeverPriceNotes/Logic.lua", ns)
loadAddon("ForeverPriceNotes/PvPLogic.lua", ns)
do
  local chunk, err = loadfile(root .. "/ForeverPriceNotes_PvPDB/PvPDB.lua")
  if not chunk then error(err) end
  chunk()
end

local P = ns.PvP
local passed, failed = 0, 0
local errors = {}

local function check(name, cond, detail)
  if cond then
    passed = passed + 1
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
  end
end

local function recordError(err)
  errors[#errors + 1] = tostring(err)
end

-- ---------------------------------------------------------------- client stubs
_G.InCombatLockdown = function() return false end
_G.issecretvalue = function() return false end
_G.UnitClass = function() return "Paladin", "PALADIN" end
_G.UnitFactionGroup = function() return "Alliance" end
_G.GetTime = function() return 0 end
_G.ForeverPriceNotesDB = {}
P.Normalize(_G.ForeverPriceNotesDB)
_G.ForeverPriceNotes_PvPDB = ForeverPriceNotes_PvPDB
_G.C_AddOns = {
  LoadAddOn = function()
    _G.ForeverPriceNotes_PvPDB = ForeverPriceNotes_PvPDB
    return true
  end,
}
_G.LoadAddOn = _G.C_AddOns.LoadAddOn

local function fire(self, script, ...)
  local fn = self.scripts and self.scripts[script]
  if type(fn) == "function" then
    local ok, err = pcall(fn, self, ...)
    if not ok then
      recordError(err)
      error(err)
    end
  end
end

local function makeFrame(kind, name, parent, template)
  local f = {
    kind = kind or "Frame",
    name = name,
    parent = parent,
    template = template,
    scripts = {},
    shown = true,
    text = "",
    value = 0,
    minv = 0,
    maxv = 0,
    width = 400,
    height = 230,
    vscroll = 0,
  }

  function f:GetParent() return self.parent end
  function f:GetName() return self.name end
  function f:Show() self.shown = true end
  function f:Hide() self.shown = false end
  function f:SetShown(on) self.shown = on and true or false end
  function f:IsShown() return self.shown == true end
  function f:IsVisible() return self.shown == true end
  function f:SetScript(script, fn) self.scripts[script] = fn end
  function f:GetScript(script) return self.scripts[script] end
  function f:HookScript(script, fn)
    local prev = self.scripts[script]
    self.scripts[script] = function(...)
      if prev then prev(...) end
      fn(...)
    end
  end
  function f:RegisterEvent() return true end
  function f:UnregisterEvent() end
  function f:SetText(text) self.text = text or "" end
  function f:GetText() return self.text or "" end
  function f:SetWidth(w) self.width = tonumber(w) or self.width end
  function f:SetHeight(h) self.height = tonumber(h) or self.height end
  function f:SetSize(w, h) self:SetWidth(w); self:SetHeight(h) end
  function f:GetWidth() return self.width or 400 end
  function f:GetHeight() return self.height or 230 end
  function f:CreateTexture() return makeFrame("Texture", nil, self) end
  function f:CreateFontString() return makeFrame("FontString", nil, self) end
  function f:SetScrollChild(child) self.scrollChild = child end
  function f:GetScrollChild() return self.scrollChild end
  function f:EnableMouseWheel() end
  function f:EnableMouse() end
  function f:RegisterForClicks() end
  function f:SetAutoFocus() end
  function f:ClearFocus() end
  function f:SetFontObject() end
  function f:SetOrientation() end
  function f:SetThumbTexture() end
  function f:SetValueStep(step) self.step = step end
  function f:SetObeyStepOnDrag() end
  function f:GetFrameLevel() return 1 end
  function f:SetFrameLevel() end
  function f:SetFrameStrata() end
  function f:ClearAllPoints() end
  function f:SetPoint() end
  function f:SetAllPoints() end
  function f:SetJustifyH() end
  function f:SetJustifyV() end
  function f:SetWordWrap() end
  function f:SetTextColor() end
  function f:SetColorTexture() end
  function f:SetTexture() end

  -- Only ScrollFrames implement SetVerticalScroll. A plain Frame must not,
  -- or the template default OnValueChanged would succeed and hide the bug.
  if kind == "ScrollFrame" then
    function f:SetVerticalScroll(v) self.vscroll = tonumber(v) or 0 end
    function f:GetVerticalScroll() return self.vscroll or 0 end
    function f:GetVerticalScrollRange() return 0 end
  end

  if kind == "Slider" then
    function f:GetValue() return self.value or 0 end
    function f:GetMinMaxValues() return self.minv or 0, self.maxv or 0 end
    function f:SetMinMaxValues(minv, maxv)
      self.minv = tonumber(minv) or 0
      self.maxv = tonumber(maxv) or 0
      if (self.value or 0) < self.minv then self.value = self.minv end
      if (self.value or 0) > self.maxv then self.value = self.maxv end
      fire(self, "OnValueChanged", self.value)
    end
    function f:SetValue(v)
      v = tonumber(v) or 0
      if v < (self.minv or 0) then v = self.minv or 0 end
      if self.maxv and v > self.maxv then v = self.maxv end
      self.value = v
      -- Forever fires OnValueChanged from SetValue, including the first 0.
      fire(self, "OnValueChanged", self.value)
    end
  end

  if template == "UIPanelScrollBarTemplate" then
    -- Forever 1.60.1 SecureScrollTemplates.lua:24
    f.scripts.OnValueChanged = function(self, value)
      local p = self:GetParent()
      p:SetVerticalScroll(value)
    end
    local function button(btnName)
      local b = makeFrame("Button", btnName, f)
      b.scripts.OnClick = function(self)
        local bar = self:GetParent()
        local scrollStep = bar.scrollStep or ((bar.GetHeight and bar:GetHeight() or 0) / 2)
        local delta = (btnName and btnName:find("Up", 1, true)) and -scrollStep or scrollStep
        bar:SetValue((bar:GetValue() or 0) + delta)
      end
      return b
    end
    f.ScrollUpButton = button((name or "ScrollBar") .. "ScrollUpButton")
    f.ScrollDownButton = button((name or "ScrollBar") .. "ScrollDownButton")
  end

  if name then _G[name] = f end
  return setmetatable(f, {
    __index = function(self, key)
      -- Do not invent SetVerticalScroll: a plain Frame must keep it nil so the
      -- template default OnValueChanged fails the same way it does in game.
      if key == "SetVerticalScroll" or key == "GetVerticalScroll" then
        return nil
      end
      if key == "ScrollUpButton" or key == "ScrollDownButton" then
        return rawget(self, key)
      end
      return function() return self end
    end,
  })
end

_G.CreateFrame = function(kind, name, parent, template)
  return makeFrame(kind, name, parent, template)
end

-- Prove the stub reproduces the in-game error when SetValue runs first.
do
  local panel = CreateFrame("Frame", "ProbePanel")
  local bar = CreateFrame("Slider", "ProbeBar", panel, "UIPanelScrollBarTemplate")
  local ok, err = pcall(function() bar:SetValue(0) end)
  check("stub default OnValueChanged errors on a Frame parent", ok == false)
  check("stub error is a nil SetVerticalScroll", type(err) == "string" and err:find("SetVerticalScroll", 1, true) ~= nil)
end

-- Source order: every UIPanelScrollBarTemplate slider whose parent is not a
-- ScrollFrame must attach OnValueChanged before SetMinMaxValues or SetValue.
local function readFile(path)
  local fh = assert(io.open(root .. "/" .. path, "r"))
  local src = fh:read("*a")
  fh:close()
  return src
end

local sliderFiles = {
  "ForeverPriceNotes/PvP.lua",
  "ForeverPriceNotes/QuestTrack.lua",
  "ForeverPriceNotes/AHUI.lua",
  "ForeverPriceNotes/BIS.lua",
  "ForeverPriceNotes/Tier.lua",
  "ForeverPriceNotes/Quests.lua",
  "ForeverPriceNotes/ProfUI.lua",
}

for i = 1, #sliderFiles do
  local path = sliderFiles[i]
  local src = readFile(path)
  local pos = 1
  local n = 0
  while true do
    -- Match both CreateFrame("Slider", ...) and pcall(CreateFrame, "Slider", ...).
    local s1, e1 = src:find('CreateFrame%(%s*"Slider".-UIPanelScrollBarTemplate', pos)
    local s2, e2 = src:find('CreateFrame,%s*"Slider".-UIPanelScrollBarTemplate', pos)
    local s, e
    if s1 and s2 then
      if s1 <= s2 then s, e = s1, e1 else s, e = s2, e2 end
    elseif s1 then
      s, e = s1, e1
    elseif s2 then
      s, e = s2, e2
    end
    if not s then break end
    n = n + 1
    local window = src:sub(e, math.min(#src, e + 900))
    local scriptAt = window:find(':SetScript%(%s*"OnValueChanged"')
    local helperAt = window:find("setupTemplateBar%(")
    local minAt = window:find(":SetMinMaxValues")
    local valAt = window:find(":SetValue%(")
    local handlerAt = scriptAt or helperAt
    check(path .. " slider " .. n .. " sets OnValueChanged", handlerAt ~= nil)
    if handlerAt and minAt then
      check(path .. " slider " .. n .. " OnValueChanged before SetMinMaxValues", handlerAt < minAt)
    end
    if handlerAt and valAt then
      check(path .. " slider " .. n .. " OnValueChanged before SetValue", handlerAt < valAt)
    end
    pos = e + 1
  end
  check(path .. " has a template slider", n > 0)
end

-- PvP setup helper must replace the handler before SetValue.
do
  local src = readFile("ForeverPriceNotes/PvP.lua")
  check("PvP setupTemplateBar exists", src:find("setupTemplateBar", 1, true) ~= nil)
  local helper = src:match("local function setupTemplateBar%(.-%)\n(.-)\nend")
  check("setupTemplateBar body found", type(helper) == "string")
  if helper then
    local scriptAt = helper:find('SetScript%(%s*"OnValueChanged"')
    local minAt = helper:find("SetMinMaxValues")
    local valAt = helper:find("SetValue")
    local lockAt = helper:find("barLock")
    local prevAt = helper:find("prevLock")
    check("setupTemplateBar locks the bar", lockAt ~= nil)
    check("setupTemplateBar saves prevLock", prevAt ~= nil)
    check("setupTemplateBar restores prevLock", helper:find("S%.barLock%s*=%s*prevLock") ~= nil)
    check("setupTemplateBar sets OnValueChanged first", scriptAt and minAt and scriptAt < minAt)
    check("setupTemplateBar SetValue after handler", scriptAt and valAt and scriptAt < valAt)
  end
  check("PvP leaves template scroll button OnClick intact", src:find("guardScrollButtons", 1, true) == nil)
  check("PvP.lua pcall CreateFrame list bar is scanned", src:find('pcall%(CreateFrame, "Slider", "ForeverPriceNotesPvPListBar"') ~= nil)
  check("PvP.lua pcall CreateFrame grid bar is scanned", src:find('pcall%(CreateFrame, "Slider", "ForeverPriceNotesPvPGridBar"') ~= nil)
end

loadAddon("ForeverPriceNotes/PvP.lua", ns)

check("addon version", ns.VERSION == "0.20.10")

if ns.PvP_ResetUI then ns.PvP_ResetUI() end
local win = CreateFrame("Frame", "ForeverPriceNotesWindow")
function win:IsShown() return true end
ns.PvP_Build(win, {
  getDB = function() return _G.ForeverPriceNotesDB end,
  layout = function() end,
  say = function() end,
  open = function() end,
})

errors = {}
local okOpen, errOpen = pcall(ns.PvP_SetShown, true)
check("PvP_SetShown(true) does not error", okOpen == true, errOpen)
check("PvP_SetShown recorded 0 errors", #errors == 0, errors[1])
check("PvP tab is shown", ns.PvP_IsShown() == true)
check("PvP panel built", ns.PvP_State.built == true)
check("list bar exists", ns.PvP_State.listBar ~= nil)
check("grid bar exists", ns.PvP_State.gridBar ~= nil)

local listBar = ns.PvP_State.listBar
local gridBar = ns.PvP_State.gridBar
if listBar then
  check("list bar parent is the panel Frame", listBar:GetParent() and listBar:GetParent().SetVerticalScroll == nil)
  check("list bar custom OnValueChanged replaced default", type(listBar:GetScript("OnValueChanged")) == "function")
  errors = {}
  local okSet, errSet = pcall(function() listBar:SetValue(0) end)
  check("list bar SetValue after open is clean", okSet == true, errSet)
  check("list bar SetValue recorded 0 errors", #errors == 0, errors[1])
  if listBar.ScrollUpButton and listBar.ScrollUpButton.GetScript then
    errors = {}
    local click = listBar.ScrollUpButton:GetScript("OnClick")
    check("list bar keeps template up button OnClick", type(click) == "function")
    local okUp, errUp = pcall(click, listBar.ScrollUpButton)
    check("list bar up button click is clean", okUp == true, errUp)
    check("list bar up button recorded 0 errors", #errors == 0, errors[1])
  else
    check("list bar has ScrollUpButton", false)
  end
  if listBar.ScrollDownButton and listBar.ScrollDownButton.GetScript then
    errors = {}
    local click = listBar.ScrollDownButton:GetScript("OnClick")
    check("list bar keeps template down button OnClick", type(click) == "function")
    local before = listBar:GetValue() or 0
    local okDn, errDn = pcall(click, listBar.ScrollDownButton)
    check("list bar down button click is clean", okDn == true, errDn)
    check("list bar down button recorded 0 errors", #errors == 0, errors[1])
    -- Blizzard's template OnClick calls the slider SetValue directly.
    check("list bar down button used slider SetValue", (listBar:GetValue() or 0) >= before)
  else
    check("list bar has ScrollDownButton", false)
  end
end

if gridBar then
  check("grid bar parent is the panel Frame", gridBar:GetParent() and gridBar:GetParent().SetVerticalScroll == nil)
  errors = {}
  local okSet, errSet = pcall(function() gridBar:SetValue(0) end)
  check("grid bar SetValue after open is clean", okSet == true, errSet)
  if gridBar.ScrollDownButton and gridBar.ScrollDownButton.GetScript then
    errors = {}
    local click = gridBar.ScrollDownButton:GetScript("OnClick")
    check("grid bar keeps template down button OnClick", type(click) == "function")
    local okDn, errDn = pcall(click, gridBar.ScrollDownButton)
    check("grid bar down button click is clean", okDn == true, errDn)
    check("grid bar down button recorded 0 errors", #errors == 0, errors[1])
  end
end

-- Opening talents uses the grid bar; switching views must stay clean.
errors = {}
local okTal, errTal = pcall(function()
  if ns.PvP_Slash then ns.PvP_Slash("talents") end
end)
check("talents slash does not error", okTal == true, errTal)

ns.PvP_SetShown(false)
errors = {}
local okRe, errRe = pcall(ns.PvP_SetShown, true)
check("second PvP_SetShown(true) does not error", okRe == true, errRe)
check("second open recorded 0 errors", #errors == 0, errors[1])
check("second open stays shown", ns.PvP_IsShown() == true)

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("ok %d", passed))
