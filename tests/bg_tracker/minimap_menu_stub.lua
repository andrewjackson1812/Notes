-- Self-contained WoW stubs for tests/bg_tracker/minimap_menu_sim.lua.
-- Used when the shared check kit is not installed. Enough of the client to
-- load ForeverPriceNotes from its TOC, create the minimap button, and click it.
local C = { Stubs = { frames = {} } }
local frames = C.Stubs.frames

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
    _shown = true, _kids = {}, _parent = parent, _w = 0, _h = 0,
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
  function t:SetPoint(...)
    self._points = self._points or {}
    self._points[#self._points + 1] = { ... }
  end
  function t:ClearAllPoints() self._points = {} end
  function t:SetAllPoints(_) end
  function t:SetSize(w, h) self._w, self._h = w, h end
  function t:SetWidth(w) self._w = w end
  function t:SetHeight(h) self._h = h end
  function t:GetWidth() return self._w or 0 end
  function t:GetHeight() return self._h or 0 end
  function t:GetEffectiveScale(_) return 1 end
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
    if was then fireHide(self) end
  end
  function t:IsShown() return self._shown end
  function t:IsVisible() return visible(self) end
  function t:SetShown(s) if s then self:Show() else self:Hide() end end
  function t:SetText(s) self._text = s end
  function t:GetText() return self._text or "" end
  function t:GetName() return self._name end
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
  local files, name, sv = {}, "ForeverPriceNotes", {}
  if toc then
    name = toc:match("([^/]+)%.toc$") or name
    for line in io.lines(toc) do
      local s = line:gsub("%s+$", ""):gsub("^%s+", "")
      local svl = s:match("^##%s*SavedVariables%s*:%s*(.*)$")
      if svl then for v in svl:gmatch("[^,%s]+") do sv[#sv + 1] = v end end
      if s ~= "" and not s:match("^#") then
        local rel = s:gsub("%s*%[.*$", "")
        if rel:match("%.lua$") then files[#files + 1] = folder .. "/" .. rel end
      end
    end
  end
  return name, files, sv
end

function C.load(opts)
  opts = opts or {}
  local name, files, svs = tocFiles(opts.folder)
  _G.GetTime = _G.GetTime or function() return 100 end
  _G.GetServerTime = function() return 1794807600 end
  _G.time = function() return 1794807600 end
  _G.date = function(fmt, ts) return os.date(fmt, ts or 1794807600) end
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
  _G.UIParent = widget("UIParent", "Frame")
  _G.Minimap = widget("Minimap", "Frame")
  _G.Minimap:SetSize(140, 140)
  _G.MinimapCluster = widget("MinimapCluster", "Frame")
  _G.UISpecialFrames = _G.UISpecialFrames or {}
  _G.SlashCmdList = _G.SlashCmdList or {}
  _G.GameTooltip = widget("GameTooltip", "GameTooltip")
  _G.ItemRefTooltip = widget("ItemRefTooltip", "GameTooltip")
  _G.ShoppingTooltip1 = widget("ShoppingTooltip1", "GameTooltip")
  _G.ShoppingTooltip2 = widget("ShoppingTooltip2", "GameTooltip")
  _G.WorldMapFrame = widget("WorldMapFrame", "Frame")
  _G.WorldMapFrame.ScrollContainer = widget("WMSC", "Frame", _G.WorldMapFrame)
  _G.WorldMapFrame.ScrollContainer.Child = widget("WMSCChild", "Frame", _G.WorldMapFrame.ScrollContainer)
  _G.WorldMapFrame:Hide()
  function _G.CreateFrame(typ, fname, parent)
    local f = widget(fname or typ or "Frame", typ, parent or _G.UIParent)
    if parent and parent._kids then parent._kids[#parent._kids + 1] = f end
    frames[#frames + 1] = f
    if fname then _G[fname] = f end
    return f
  end
  if opts.client then opts.client() end
  for _, v in ipairs(svs) do _G[v] = nil end
  local ns = {}
  for i = 1, #files do
    local chunk, err = loadfile(files[i])
    if not chunk then return nil, "LOAD FAIL " .. tostring(err) end
    local ok, e = pcall(chunk, name, ns)
    if not ok then return nil, "LOAD FAIL " .. tostring(e) end
  end
  local function fire(event, ...)
    for i = 1, #frames do
      local f = frames[i]
      if f._events and f._events[event] and f._scripts and f._scripts.OnEvent then
        local ok, err = pcall(f._scripts.OnEvent, f, event, ...)
        if not ok then return err end
      end
    end
  end
  for _, e in ipairs({ { "ADDON_LOADED", name }, { "VARIABLES_LOADED" }, { "PLAYER_LOGIN" }, { "PLAYER_ENTERING_WORLD", true, false } }) do
    local err = fire(unpack(e))
    if err then return nil, "LOAD FAIL " .. e[1] .. ": " .. tostring(err) end
  end
  return ns
end

function C.deliver(ev, ...)
  for _, f in ipairs(frames) do
    if f._events and f._events[ev] and f._scripts and f._scripts.OnEvent then
      f._scripts.OnEvent(f, ev, ...)
    end
  end
end

return C
