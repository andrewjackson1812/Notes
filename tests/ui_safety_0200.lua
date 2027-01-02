-- Lua 5.1 targeted tests for Notes 0.20.0 PR A: Settings regroup, Calc Gold
-- options, OnHide focus clears, UISpecialFrames appends, and screen-fit clamp.
-- Not loaded by any TOC. Run: lua5.1 tests/ui_safety_0200.lua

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

-- ---------------------------------------------------------------- Settings regroup (pure Lua)
do
  local ns = {}
  local chunk, err = loadfile(root .. "/ForeverPriceNotes/SettingsLogic.lua")
  if not chunk then error(err) end
  chunk("ForeverPriceNotes", ns)
  local L = ns.SettingsLogic
  check("settings has 63 entries", #L.ENTRIES == 63, tostring(#L.ENTRIES))
  check("settings has 9 groups", #L.GROUPS == 9, tostring(#L.GROUPS))

  local wantGroups = {
    { "notes", "Notes window and map (/pnotes)" },
    { "ah", "Price replies and tooltips (/ahp)" },
    { "qw", "Quest map, minimap and tracker (/pnotes)" },
    { "trackers", "Trackers (/pnotes)" },
    { "ilvl", "Item level (/pnotes)" },
    { "pvp", "PvP (/pnotes)" },
    { "profs", "Professions (/pnotes)" },
    { "mining", "Mining (/fmine)" },
    { "diag", "Diagnostic logs (/pnotes)" },
  }
  for i = 1, #wantGroups do
    local g = L.GROUPS[i]
    check("group " .. i .. " id", g and g.id == wantGroups[i][1], g and g.id)
    check("group " .. i .. " title", g and g.title == wantGroups[i][2], g and g.title)
  end

  local want = {
    ah_auto = { slash = "/ahp auto on|off", group = "ah", key = "ah.auto" },
    ah_item = { slash = "/ahp item on|off", group = "ah", key = "ah.itemAuto" },
    ah_bnauto = { slash = "/ahp bnauto on|off", group = "ah", key = "ah.bnAuto" },
    ah_cooldown = { slash = "/ahp cooldown on|off", group = "ah", key = "ah.autoCooldown" },
    ah_rate = { slash = "/ahp rate on|off", group = "ah", key = "ah.autoRate" },
    ah_vendordot = { slash = "/ahp vendordot on|off", group = "ah", key = "ah.vendorDot" },
    ah_mode = { slash = "/ahp mode all|one", group = "ah", key = "ah.mode" },
    ah_min = { slash = "/ahp toggle min", group = "ah", key = "ah.showMin" },
    ah_market = { slash = "/ahp toggle market", group = "ah", key = "ah.showMarket" },
    ah_qty = { slash = "/ahp toggle qty", group = "ah", key = "ah.showQuantity" },
    ah_age = { slash = "/ahp toggle age", group = "ah", key = "ah.showAge" },
    pn_minimap = { slash = "/pnotes minimap", group = "notes", key = "minimapHide" },
    pn_map = { slash = "/pnotes map", group = "notes", key = "showMap" },
    pn_keepplace = { slash = "/pnotes keepplace on|off", group = "notes", key = "keepPlace" },
    pn_split = { slash = "/pnotes split keep|reset", group = "notes", key = "mapSplit" },
    pn_wayp = { slash = "/pnotes way on|off", group = "notes", key = "travelArrow.hidden" },
    pn_wayp_lock = { slash = "/pnotes way lock|unlock", group = "notes", key = "travelArrow.locked" },
    pn_bistip = { slash = "/pnotes bistip on|off", group = "notes", key = "bis.tooltip" },
    pn_ilvl = { slash = "/pnotes ilvl on|off", group = "ilvl", key = "ilvl.show" },
    pn_ilvl_lock = { slash = "/pnotes ilvl lock|unlock", group = "ilvl", key = "ilvl.locked" },
    pn_ilvl_rule = { slash = "/pnotes ilvl rule classic|tacotip", group = "ilvl", key = "ilvl.rule" },
    pn_ilvl_inspect = { slash = "/pnotes ilvl inspect on|off", group = "ilvl", key = "ilvl.inspect" },
    pn_ilvl_tooltip = { slash = "/pnotes ilvl tooltip on|off", group = "ilvl", key = "ilvl.tooltip" },
    pn_ilvl_itemtooltip = { slash = "/pnotes ilvl itemtooltip on|off", group = "ilvl", key = "ilvl.itemtooltip" },
    pn_ilvl_slots = { slash = "/pnotes ilvl slots on|off", group = "ilvl", key = "ilvl.slots" },
    pn_ilvl_bags = { slash = "/pnotes ilvl bags on|off", group = "ilvl", key = "ilvl.bags" },
    pn_kills = { slash = "/pnotes kills on|off", group = "trackers", key = "kills.on" },
    pn_killmini = { slash = "/pnotes kills mini on|off", group = "trackers", key = "kills.mini.shown" },
    pn_bgtracker = { slash = "/pnotes bgtracker on|off", group = "trackers", key = "bgTracker.shown" },
    pn_bgtracker_lock = { slash = "/pnotes bgtracker lock|unlock", group = "trackers", key = "bgTracker.locked" },
    pn_gold = { slash = "/pnotes gold on|off", group = "trackers", key = "gold.on" },
    pn_itemlog = { slash = "/pnotes itemlog on|off", group = "diag", key = "itemMissAsker" },
    qw_tracker = { slash = "/pnotes tracker", group = "qw", key = "questWorld.tracker" },
    qw_worldMap = { slash = "/pnotes qw worldMap on|off", group = "qw", key = "questWorld.worldMap" },
    qw_minimap = { slash = "/pnotes qw minimap on|off", group = "qw", key = "questWorld.minimap" },
    qw_objectives = { slash = "/pnotes qw objectives on|off", group = "qw", key = "questWorld.objectives" },
    qw_edgeArrows = { slash = "/pnotes qw edgeArrows on|off", group = "qw", key = "questWorld.edgeArrows" },
    qw_lowLevel = { slash = "/pnotes qw lowLevel on|off", group = "qw", key = "questWorld.lowLevel" },
    qw_tooltips = { slash = "/pnotes qw tooltips on|off", group = "qw", key = "questWorld.tooltips" },
    qw_hideBlizzTracker = { slash = "/pnotes qw hideBlizzTracker on|off", group = "qw", key = "questWorld.hideBlizzTracker" },
    qw_preview = { slash = "/pnotes qw preview on|off", group = "qw", key = "questWorld.preview" },
    mine_route = { slash = "/fmine on|off", group = "mining", key = "mining.enabled" },
    mine_minimap = { slash = "/fmine minimap on|off", group = "mining", key = "mining.showMinimap" },
    mine_minialpha = { slash = "/fmine minialpha 0.1-1", group = "mining", key = "mining.minimapAlpha" },
    mine_dir = { slash = "/fmine dir cw|ccw|toggle", group = "mining", key = "mining.direction" },
    mine_map = { slash = "/fmine map on|off", group = "mining", key = "mining.showWorldMap" },
    mine_arrow = { slash = "/fmine arrow on|off", group = "mining", key = "mining.showArrow" },
    mine_arrowText = { slash = "/fmine arrow text on|off", group = "mining", key = "mining.arrowShowText" },
    mine_arrowLock = { slash = "/fmine arrow lock|unlock", group = "mining", key = "mining.arrowLocked" },
    diag_keylog = { slash = "/pnotes keylog on|off", group = "diag", key = "keylog.on" },
    diag_keylogKeys = { slash = "/pnotes keylog keys on|off", group = "diag", key = "keylog.keys" },
    diag_killlog = { slash = "/pnotes killlog on|off", group = "diag", key = "killlog.on" },
    diag_goldlog = { slash = "/pnotes goldlog on|off", group = "diag", key = "goldlog.on" },
    pvp_tab = { slash = "/pnotes pvp tab on|off", group = "pvp", key = "pvpToggles.tab" },
    pvp_gear = { slash = "/pnotes pvp gear on|off", group = "pvp", key = "pvpToggles.viewGear" },
    pvp_bis = { slash = "/pnotes pvp bis on|off", group = "pvp", key = "pvpToggles.viewBis" },
    pvp_talents = { slash = "/pnotes pvp talents on|off", group = "pvp", key = "pvpToggles.viewTalents" },
    pvp_ranks = { slash = "/pnotes pvp ranks on|off", group = "pvp", key = "pvpToggles.viewRanks" },
    pn_prof_mats = { slash = "/pnotes profs mats on|off", group = "profs", key = "profShowMats" },
    pn_prof_matstip = { slash = "/pnotes profs matstip on|off", group = "profs", key = "profMatsTip" },
    diag_errors = { slash = "/pnotes errors on|off", group = "diag", key = "errorLog.on" },
    diag_bglog = { slash = "/pnotes bglog on|off", group = "diag", key = "bglog.on" },
    diag_mininglog = { slash = "/fmine log on|off", group = "diag", key = "mining.logEnabled" },
  }
  local seen, nWant = {}, 0
  for id in pairs(want) do nWant = nWant + 1 end
  check("expected id map has 63", nWant == 63, tostring(nWant))
  for i = 1, #L.ENTRIES do
    local e = L.ENTRIES[i]
    local w = want[e.id]
    check("entry " .. tostring(e.id) .. " known", w ~= nil)
    if w then
      check("entry " .. e.id .. " slash", e.slash == w.slash, e.slash)
      check("entry " .. e.id .. " group", e.group == w.group, e.group)
      check("entry " .. e.id .. " key", e.key == w.key, e.key)
    end
    seen[e.id] = true
  end
  for id in pairs(want) do
    check("id present " .. id, seen[id] == true)
  end
  check("intro names questopts", type(L.INTRO) == "string" and L.INTRO:find("/pnotes questopts", 1, true) ~= nil)
  check("intro names Gold options", type(L.INTRO) == "string" and L.INTRO:find("Gold options", 1, true) ~= nil)
  check("no calc gold Settings rows", (function()
    for i = 1, #L.ENTRIES do
      local id = L.ENTRIES[i].id
      if id == "calc_cut" or id == "calc_ore" or id == "calc_hours" or id == "calc_gold" then return false end
    end
    return true
  end)())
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
    local x, y = l, b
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
  function t:GetEffectiveScale() return 1 end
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
  function t:GetStringHeight() return 12 end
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
function _G.UIParent:GetLeft() return 0 end
function _G.UIParent:GetBottom() return 0 end
function _G.UIParent:GetRight() return SCREEN_W end
function _G.UIParent:GetTop() return SCREEN_H end
function _G.UIParent:GetWidth() return SCREEN_W end
function _G.UIParent:GetHeight() return SCREEN_H end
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

check("addon version", ns.VERSION == "0.20.14", ns.VERSION)

local function rectsOverlap(a, b)
  if not a or not b then return false end
  return a.l < b.r and b.l < a.r and a.b < b.t and b.b < a.t
end

local function frameRect(f)
  if not f then return nil end
  return { l = f:GetLeft() or 0, r = f:GetRight() or 0, b = f:GetBottom() or 0, t = f:GetTop() or 0 }
end

-- ---------------------------------------------------------------- focus clears via win:Hide()
ns.Notes_ShowWindow()
local win = _G.ForeverPriceNotesFrame
check("notes window built", win ~= nil)
check("notes window shown", win and win:IsShown())
local noteBox = _G.ForeverPriceNotesEdit
local calcBox = _G.ForeverPriceNotesCalcEdit
check("note edit exists", noteBox ~= nil)
check("calc edit exists", calcBox ~= nil)
check("note SetAutoFocus false", noteBox and noteBox._autoFocus == false)
check("calc SetAutoFocus false", calcBox and calcBox._autoFocus == false)

if ns.Calc_SetOpen then ns.Calc_SetOpen(true) end
noteBox:SetFocus()
check("note focused before hide", noteBox:HasFocus() == true)
win:Hide() -- X / Escape path, not hideWindow
check("note focus cleared on win:Hide", noteBox:HasFocus() ~= true)
check("calc focus cleared on win:Hide after note", calcBox:HasFocus() ~= true)

ns.Notes_ShowWindow()
if ns.Calc_SetOpen then ns.Calc_SetOpen(true) end
calcBox:SetFocus()
check("calc focused before hide", calcBox:HasFocus() == true)
win:Hide()
check("calc focus cleared on win:Hide", calcBox:HasFocus() ~= true)
check("note focus cleared on win:Hide after calc", noteBox:HasFocus() ~= true)

-- PvP / Professions / Mining search boxes clear from the panel's own OnHide
-- when the main Notes window hides.
ns.Notes_ShowWindow()
if ns.PvP_SetShown then ns.PvP_SetShown(true) end
local pvpSearch = ns.PvP_State and ns.PvP_State.search
check("pvp search exists", pvpSearch ~= nil)
check("pvp search SetAutoFocus false", pvpSearch and pvpSearch._autoFocus == false)
if pvpSearch then
  pvpSearch:SetFocus()
  check("pvp search focused", pvpSearch:HasFocus() == true)
  win:Hide()
  check("pvp search focus cleared when Notes hides", pvpSearch:HasFocus() ~= true)
end

ns.Notes_ShowWindow()
if ns.Prof_Open then ns.Prof_Open() elseif ns.Prof_SetShown then ns.Prof_SetShown(true) end
local profSearch = _G.ForeverPriceNotesProfSearch
check("prof search exists", profSearch ~= nil)
check("prof search SetAutoFocus false", profSearch and profSearch._autoFocus == false)
if profSearch then
  profSearch:SetFocus()
  check("prof search focused", profSearch:HasFocus() == true)
  win:Hide()
  check("prof search focus cleared when Notes hides", profSearch:HasFocus() ~= true)
end

ns.Notes_ShowWindow()
if ns.Mining_Open then ns.Mining_Open() elseif ns.Mining_SetShown then ns.Mining_SetShown(true) end
local mineSearch = ns.MiningUI and ns.MiningUI.searchBox
check("mining search exists", mineSearch ~= nil)
check("mining search SetAutoFocus false", mineSearch and mineSearch._autoFocus == false)
if mineSearch then
  mineSearch:SetFocus()
  check("mining search focused", mineSearch:HasFocus() == true)
  win:Hide()
  check("mining search focus cleared when Notes hides", mineSearch:HasFocus() ~= true)
end

-- ---------------------------------------------------------------- UISpecialFrames append once
local function specialIndex(frameName)
  local found, count = nil, 0
  for i = 1, #UISpecialFrames do
    if UISpecialFrames[i] == frameName then
      count = count + 1
      if not found then found = i end
    end
  end
  return found, count
end

local lootParent = CreateFrame("Frame", "LootParent", UIParent)
lootParent:SetSize(400, 300)
if ns.LootUI and ns.LootUI.Show then
  ns.LootUI.Show(lootParent)
end
local lootIdx, lootCount = specialIndex("ForeverPriceNotesLoot")
check("loot window listed in UISpecialFrames", lootIdx ~= nil)
check("loot window listed once", lootCount == 1, tostring(lootCount))
check("loot window not inserted at index 1", lootIdx ~= 1, tostring(lootIdx))
check("Blizzard GameMenuFrame stays first", UISpecialFrames[1] == "GameMenuFrame", UISpecialFrames[1])
if ns.LootUI and ns.LootUI.Show then ns.LootUI.Show(lootParent) end
local _, lootCount2 = specialIndex("ForeverPriceNotesLoot")
check("loot window still listed once after rebuild path", lootCount2 == 1, tostring(lootCount2))

if ns.BIS_Show then ns.BIS_Show() end
if ns.BIS_OpenDrop then ns.BIS_OpenDrop("class") end
local dropIdx, dropCount = specialIndex("ForeverPriceNotesBISDrop")
check("BIS dropdown listed in UISpecialFrames", dropIdx ~= nil)
check("BIS dropdown listed once", dropCount == 1, tostring(dropCount))
check("BIS dropdown not inserted at index 1", dropIdx ~= 1, tostring(dropIdx))
if ns.BIS_OpenDrop then
  ns.BIS_OpenDrop("class")
  ns.BIS_OpenDrop("spec")
end
local _, dropCount2 = specialIndex("ForeverPriceNotesBISDrop")
check("BIS dropdown still listed once", dropCount2 == 1, tostring(dropCount2))

-- Source guard: the two files no longer insert at the front.
local function readFile(path)
  local fh = assert(io.open(root .. "/" .. path, "r"))
  local src = fh:read("*a")
  fh:close()
  return src
end
check("LootUI.lua appends UISpecialFrames", readFile("ForeverPriceNotes/LootUI.lua"):find("UISpecialFrames%[#UISpecialFrames %+ 1%] = FRAME_NAME") ~= nil)
check("LootUI.lua does not insert at 1", readFile("ForeverPriceNotes/LootUI.lua"):find("table.insert%(UISpecialFrames, 1") == nil)
check("BIS.lua dropdown appends UISpecialFrames", readFile("ForeverPriceNotes/BIS.lua"):find("UISpecialFrames%[#UISpecialFrames %+ 1%] = DROP_NAME") ~= nil)
check("BIS.lua dropdown does not insert at 1", readFile("ForeverPriceNotes/BIS.lua"):find("table.insert%(UISpecialFrames, 1, DROP_NAME%)") == nil)

-- ---------------------------------------------------------------- screen fit
local db = _G.ForeverPriceNotesDB
check("db exists", type(db) == "table")
db.window = {
  point = "CENTER", relPoint = "CENTER", x = 0, y = 40,
  width = 1400, height = 900,
}
ns.Notes_ShowWindow()
win = _G.ForeverPriceNotesFrame
local maxW, maxH = SCREEN_W - 40, SCREEN_H - 40
check("restored width clamped to screen-40", (win:GetWidth() or 0) <= maxW, tostring(win:GetWidth()))
check("restored height clamped to screen-40", (win:GetHeight() or 0) <= maxH, tostring(win:GetHeight()))
check("restored width is the clamp", win:GetWidth() == maxW, tostring(win:GetWidth()))
check("restored height is the clamp", win:GetHeight() == maxH, tostring(win:GetHeight()))
local _, _, boundW, boundH = win:GetResizeBounds()
check("resize max width capped to screen-40", boundW ~= nil and boundW <= maxW, tostring(boundW))
check("resize max height capped to screen-40", boundH ~= nil and boundH <= maxH, tostring(boundH))
check("title bar on screen", (win:GetTop() or 0) <= SCREEN_H, tostring(win:GetTop()))
check("window bottom on screen", (win:GetBottom() or 0) >= 0, tostring(win:GetBottom()))

win:Hide()
check("close saved clamped width", db.window and db.window.width == maxW, db.window and tostring(db.window.width))
check("close saved clamped height", db.window and db.window.height == maxH, db.window and tostring(db.window.height))
ns.Notes_ShowWindow()
check("reopen width still clamped", (win:GetWidth() or 0) <= maxW, tostring(win:GetWidth()))
check("reopen height still clamped", (win:GetHeight() or 0) <= maxH, tostring(win:GetHeight()))
check("reopen title bar on screen", (win:GetTop() or 0) <= SCREEN_H, tostring(win:GetTop()))
check("reopen db.window width valid", db.window and db.window.width <= maxW, db.window and tostring(db.window.width))
check("reopen db.window height valid", db.window and db.window.height <= maxH, db.window and tostring(db.window.height))

-- ---------------------------------------------------------------- Calc Gold options
local function openCalcAt(w, h)
  if not win:IsShown() then ns.Notes_ShowWindow() end
  win:SetWidth(w)
  win:SetHeight(h)
  if ns.Calc_SetOpen then ns.Calc_SetOpen(true) end
  if ns.Calc_Layout then ns.Calc_Layout() end
end

local goldBtn = _G.ForeverPriceNotesCalcGoldOpts
check("Gold options button exists", goldBtn ~= nil)

local sizes = {
  { "min", 480, 380 },
  { "default", 720, 440 },
  { "wide", 1100, 700 },
}
local calcControls = {
  "ForeverPriceNotesCalcEdit",
  "ForeverPriceNotesCalcClose",
  "ForeverPriceNotesCalcInsert",
  "ForeverPriceNotesCalcCopy",
  "ForeverPriceNotesCalcBreak",
  "ForeverPriceNotesCalcGold",
  "ForeverPriceNotesCalcKeysSmall",
  "ForeverPriceNotesCalcKeysNormal",
}
for _, sz in ipairs(sizes) do
  openCalcAt(sz[2], sz[3])
  goldBtn = _G.ForeverPriceNotesCalcGoldOpts
  local br = frameRect(goldBtn)
  check(sz[1] .. " Gold options has a rect", br ~= nil and (br.r - br.l) > 0)
  local panel = _G.ForeverPriceNotesCalc
  if panel and br then
    check(sz[1] .. " Gold options inside calc panel",
      br.l >= (panel:GetLeft() or 0) - 0.5 and br.r <= (panel:GetRight() or 0) + 0.5
        and br.b >= (panel:GetBottom() or 0) - 0.5 and br.t <= (panel:GetTop() or 0) + 0.5,
      string.format("btn %.1f,%.1f-%.1f,%.1f panel %.1f,%.1f-%.1f,%.1f",
        br.l, br.b, br.r, br.t, panel:GetLeft() or 0, panel:GetBottom() or 0, panel:GetRight() or 0, panel:GetTop() or 0))
  end
  for i = 1, #calcControls do
    local other = _G[calcControls[i]]
    if other and other.IsShown and other:IsShown() then
      check(sz[1] .. " Gold options does not overlap " .. calcControls[i],
        not rectsOverlap(br, frameRect(other)))
    end
  end
end

openCalcAt(720, 440)
noteBox = _G.ForeverPriceNotesEdit
calcBox = _G.ForeverPriceNotesCalcEdit
if noteBox then noteBox:ClearFocus() end
if calcBox then calcBox:ClearFocus() end
check("no focus before Gold options click", (not noteBox or not noteBox:HasFocus()) and (not calcBox or not calcBox:HasFocus()))
goldBtn = _G.ForeverPriceNotesCalcGoldOpts
if goldBtn then goldBtn:Click() end
local opts = _G.ForeverPriceNotesQuestOptions
check("Gold options opens Quest options", opts ~= nil and opts:IsShown() == true)
check("Gold options click does not focus note", not noteBox or noteBox:HasFocus() ~= true)
check("Gold options click does not focus calc", not calcBox or calcBox:HasFocus() ~= true)
local cut = opts and opts._kids
-- Quest options AH cut box must not take focus on open.
local cutFocused = false
if opts then
  local function walk(f)
    if f.HasFocus and f:HasFocus() then cutFocused = true end
    for i = 1, #(f._kids or {}) do walk(f._kids[i]) end
  end
  walk(opts)
end
check("Quest options open does not take keyboard focus", cutFocused ~= true)

-- S1: hiding Quest options clears AH cut % focus.
local cutBox = nil
if opts then
  local function findEdit(f)
    if cutBox then return end
    if f._type == "EditBox" then cutBox = f; return end
    for i = 1, #(f._kids or {}) do findEdit(f._kids[i]) end
  end
  findEdit(opts)
end
check("Quest options AH cut box exists", cutBox ~= nil)
if cutBox then
  check("AH cut SetAutoFocus false", cutBox._autoFocus == false)
  if not opts:IsShown() and ns.QWUI_ToggleOptions then ns.QWUI_ToggleOptions() end
  cutBox:SetFocus()
  check("AH cut focused before hide", cutBox:HasFocus() == true)
  opts:Hide()
  check("AH cut focus cleared on Quest options Hide", cutBox:HasFocus() ~= true)
end

-- A stranger's !item whisper must not load the Reward DB.
do
  local loadCalls, addonLoads, sent = 0, 0, 0
  local realLoad = ns.RW and ns.RW.Load
  if ns.RW then
    ns.RW.Load = function(...)
      loadCalls = loadCalls + 1
      return realLoad(...)
    end
  end
  local prevLoad = _G.C_AddOns.LoadAddOn
  _G.C_AddOns.LoadAddOn = function(...)
    addonLoads = addonLoads + 1
    return prevLoad(...)
  end
  _G.LoadAddOn = _G.C_AddOns.LoadAddOn
  _G.C_ChatInfo = _G.C_ChatInfo or {}
  _G.C_ChatInfo.SendChatMessage = function()
    sent = sent + 1
  end
  check("Reward DB is not loaded before the whisper test", ns.RW and ns.RW.IsLoaded() ~= true)
  fire("CHAT_MSG_WHISPER", "!item |cffffffff|Hitem:2589:0:0:0:0:0:0:0|h[Linen Cloth]|h|r", "Stranger", "", "", "", "", 0, 0, "", 0, 1, "Player-1-1")
  check("!item whisper answers without loading", sent > 0, sent)
  check("!item whisper does not call RW.Load", loadCalls == 0, loadCalls)
  check("!item whisper does not call LoadAddOn", addonLoads == 0, addonLoads)
  if ns.RW then ns.RW.Load = realLoad end
end

-- keep slash commands present
check("slash /pnotes registered", SlashCmdList.FOREVERPRICENOTES ~= nil)
check("db.version not bumped past existing migrate", db.version == nil or tonumber(db.version) ~= nil)

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("%d passed, 0 failed", passed))
