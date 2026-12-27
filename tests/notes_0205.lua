-- Lua 5.1 targeted tests for Notes 0.20.5:
-- Explorer guide: 43 zones / 549 areas, criteria + texture fallback,
-- nearest-first route, Travel Arrow Explorer mode, messages, events.
-- Not loaded by any TOC. Run: lua5.1 tests/notes_0205.lua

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

-- ---------------------------------------------------------------- stubs
local frames = {}
local printed = {}
_G.print = function(...)
  local parts = {}
  for i = 1, select("#", ...) do
    parts[#parts + 1] = tostring(select(i, ...))
  end
  printed[#printed + 1] = table.concat(parts, " ")
end

local function widget(name, typ, parent)
  local t = {
    _name = name, _type = typ or "Frame", _scripts = {}, _events = {},
    _shown = true, _kids = {}, _parent = parent, _w = 184, _h = 128,
    _text = "", _mouse = true,
  }
  function t:SetScript(ev, fn) self._scripts[ev] = fn end
  function t:GetScript(ev) return self._scripts[ev] end
  function t:HookScript(ev, fn)
    self._hooks = self._hooks or {}
    self._hooks[ev] = self._hooks[ev] or {}
    self._hooks[ev][#self._hooks[ev] + 1] = fn
  end
  function t:RegisterEvent(ev) self._events[ev] = true end
  function t:UnregisterEvent(ev) self._events[ev] = nil end
  function t:UnregisterAllEvents() self._events = {} end
  function t:IsEventRegistered(ev) return self._events[ev] == true end
  function t:SetParent(p) self._parent = p end
  function t:GetParent() return self._parent end
  function t.SetPoint() end
  function t.ClearAllPoints() end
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
  function t:SetText(s)
    s = s or ""
    -- Forever EditBox:SetText silently rejects Battle.net KString lines.
    local token = _G.FPN_TEST_BNET_TOKEN
    if (self._rejectBnet or _G.FPN_TEST_REJECT_BNET) and type(token) == "string"
        and type(s) == "string" and s:find(token, 1, true) then
      self._text = ""
    else
      self._text = s
    end
    local fn = self._scripts and self._scripts.OnTextChanged
    if fn then fn(self) end
  end
  function t:GetText() return self._text end
  function t.SetTextColor() end
  function t:CreateFontString()
    local fs = widget((self._name or "anon") .. "FS", "FontString", self)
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
  function t.SetScale() end
  function t.SetAlpha() end
  function t.GetEffectiveScale() return 1 end
  function t.GetLeft() return 0 end
  function t.GetBottom() return 0 end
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
_G.UIParent.GetEffectiveScale = function() return 1 end
_G.WorldMapFrame = widget("WorldMapFrame", "Frame")
_G.WorldMapFrame:Hide()
_G.WorldMapFrame.GetMapID = function() return 1429 end
_G.CreateFrame = function(typ, fname, parent)
  local f = widget(fname or typ or "Frame", typ, parent or _G.UIParent)
  frames[#frames + 1] = f
  if fname then _G[fname] = f end
  return f
end
_G.GameTooltip = widget("GameTooltip", "GameTooltip")
function _G.GameTooltip.SetOwner() end
function _G.GameTooltip:SetText(s) self._text = s end
function _G.GameTooltip.AddLine() end
function _G.GameTooltip.Show() end
function _G.GameTooltip.Hide() end
_G.InCombatLockdown = function() return false end
_G.issecretvalue = function() return false end
_G.UnitName = function() return "Tester" end
_G.GetRealmName = function() return "Forever" end
_G.GetPlayerFacing = function() return 0 end

local playerMap = 1429
local playerX, playerY = 0.50, 0.50
_G.C_Map = {
  GetBestMapForUnit = function() return playerMap end,
  GetPlayerMapPosition = function()
    return { x = playerX, y = playerY, GetXY = function() return playerX, playerY end }
  end,
  GetMapInfo = function(id)
    local names = {
      [1415] = { name = "Eastern Kingdoms", mapType = 2, parentMapID = 947 },
      [1429] = { name = "Elwynn Forest", mapType = 3, parentMapID = 1415 },
      [1452] = { name = "Winterspring", mapType = 3, parentMapID = 1414 },
      [1414] = { name = "Kalimdor", mapType = 2, parentMapID = 947 },
    }
    return names[id] or { name = "Unknown", mapType = 3, parentMapID = 0 }
  end,
  GetWorldPosFromMapPos = function(_, vec)
    local x = vec and (vec.x or 0) or 0
    local y = vec and (vec.y or 0) or 0
    return 1415, { x = x * 1000, y = y * 1000 }
  end,
}

local criteriaDone = {}
_G.GetAchievementNumCriteria = function(achID)
  if achID == 776 then return 6 end
  return 0
end
_G.GetAchievementCriteriaInfo = function(_, k)
  -- Elwynn Forest 776: overlay IDs 128, 131, 126, 122, 124, 132
  local ids = { 128, 131, 126, 122, 124, 132 }
  local assetID = ids[k]
  local done = assetID and criteriaDone[assetID] == true
  return "crit", 0, done, 0, 1, "", 0, assetID
end

local exploredTextures = {}
_G.C_MapExplorationInfo = {
  GetExploredMapTextures = function()
    return exploredTextures
  end,
}

-- ---------------------------------------------------------------- load
local ns = {}
loadAddon("ForeverPriceNotes/Logic.lua", ns)
loadAddon("ForeverPriceNotes/LayoutPlan.lua", ns)
loadAddon("ForeverPriceNotes/TravelArrowLogic.lua", ns)
loadAddon("ForeverPriceNotes/TravelArrow.lua", ns)
loadAddon("ForeverPriceNotes/ExplorerData.lua", ns)
loadAddon("ForeverPriceNotes/ExplorerLogic.lua", ns)
loadAddon("ForeverPriceNotes/Explorer.lua", ns)

check("version 0.20.5", ns.VERSION == "0.20.5", ns.VERSION)
local toc = readFile("ForeverPriceNotes/ForeverPriceNotes.toc")
check("toc version 0.20.5", toc:find("## Version: 0.20.5", 1, true) ~= nil)
check("toc loads ExplorerData", toc:find("ExplorerData.lua", 1, true) ~= nil)
check("toc loads ExplorerLogic", toc:find("ExplorerLogic.lua", 1, true) ~= nil)
check("toc loads Explorer", toc:find("Explorer.lua", 1, true) ~= nil)
do
  local iData = toc:find("ExplorerData.lua", 1, true)
  local iLogic = toc:find("ExplorerLogic.lua", 1, true)
  local iRun = toc:find("\nExplorer.lua", 1, true)
  local iArrow = toc:find("TravelArrow.lua", 1, true)
  local iCore = toc:find("\nCore.lua", 1, true)
  check("toc Explorer after TravelArrow", iArrow and iData and iArrow < iData)
  check("toc ExplorerData before Logic", iData and iLogic and iData < iLogic)
  check("toc ExplorerLogic before Explorer", iLogic and iRun and iLogic < iRun)
  check("toc Explorer after TravelArrow file", iRun and iArrow and iArrow < iRun)
  check("toc Core.lua present", iCore ~= nil)
end

-- ---------------------------------------------------------------- data
local zoneCount, areaCount = 0, 0
local badCoord, dupZones = 0, 0
local sawHyjal, sawShen, sawElwynn = false, false, false
for _, zone in pairs(ns.ExplorerZones or {}) do
  zoneCount = zoneCount + 1
  if zone.name == "Mount Hyjal" then sawHyjal = true end
  if zone.name == "Shen'dralas" then sawShen = true end
  if zone.name == "Elwynn Forest" then sawElwynn = true end
  local seen = {}
  for i = 1, #(zone.areas or {}) do
    local a = zone.areas[i]
    areaCount = areaCount + 1
    local x, y = a[3], a[4]
    if type(x) ~= "number" or type(y) ~= "number" or x < 0.02 or x > 0.98 or y < 0.02 or y > 0.98 then
      badCoord = badCoord + 1
    end
    if seen[a[1]] then dupZones = dupZones + 1 end
    seen[a[1]] = true
  end
  check("zone has achID " .. tostring(zone.name), type(zone.achID) == "number")
end
check("43 Explore Azeroth zones", zoneCount == 43, zoneCount)
check("549 areas", areaCount == 549, areaCount)
check("coords in [0.02, 0.98]", badCoord == 0, badCoord)
check("no duplicate overlay IDs per zone", dupZones == 0, dupZones)
check("includes Mount Hyjal", sawHyjal)
check("includes Shen'dralas", sawShen)
check("includes Elwynn Forest", sawElwynn)
check("GetZone Elwynn", ns.Explorer_GetZone(1429) and ns.Explorer_GetZone(1429).achID == 776)
check("GetZone unknown is nil", ns.Explorer_GetZone(1) == nil)
check("GetZone Hyjal", ns.Explorer_GetZone(2482) ~= nil)
check("GetZone Shen'dralas", ns.Explorer_GetZone(2652) ~= nil)

-- ---------------------------------------------------------------- filter
local elwynn = ns.Explorer_GetZone(1429)
local overlay = { [128] = true, [131] = true }
local remaining, explored, total = ns.Explorer_FilterRemaining(elwynn, overlay, nil)
check("criteria filter total", total == #elwynn.areas, total)
check("criteria filter explored 2", explored == 2, explored)
check("criteria filter remaining", #remaining == total - 2, #remaining)
local still128 = false
for i = 1, #remaining do
  if remaining[i][1] == 128 or remaining[i][1] == 131 then still128 = true end
end
check("criteria filter drops explored overlays", not still128)

local rects = {}
local a0 = elwynn.areas[1]
rects[ns.Explorer_RectKey(a0[5], a0[6], a0[7], a0[8])] = true
local rem2, exp2, tot2 = ns.Explorer_FilterRemaining(elwynn, nil, rects)
check("texture fallback total", tot2 == #elwynn.areas)
check("texture fallback explored 1", exp2 == 1, exp2)
check("texture fallback remaining", #rem2 == tot2 - 1, #rem2)

local rem3, exp3 = ns.Explorer_FilterRemaining(elwynn, {}, rects)
check("empty criteria falls back to textures", exp3 == 1, exp3)
check("empty criteria remaining from textures", #rem3 == tot2 - 1)

-- overlay primary wins over rects
local _, exp4 = ns.Explorer_FilterRemaining(elwynn, overlay, rects)
check("criteria primary over textures", exp4 == 2, exp4)

-- ---------------------------------------------------------------- order / route
local sample = {
  { 1, "Far", 0.90, 0.90, 0, 0, 1, 1 },
  { 2, "Near", 0.52, 0.51, 0, 0, 1, 1 },
  { 3, "Mid", 0.70, 0.70, 0, 0, 1, 1 },
}
local ordered = ns.Explorer_OrderNearest(sample, 0.50, 0.50)
check("nearest first is Near", ordered[1] and ordered[1][2] == "Near", ordered[1] and ordered[1][2])
check("nearest then Mid", ordered[2] and ordered[2][2] == "Mid", ordered[2] and ordered[2][2])
check("nearest last Far", ordered[3] and ordered[3][2] == "Far", ordered[3] and ordered[3][2])

local route = ns.Explorer_MakeRoute(sample, 0.50, 0.50)
local cur = ns.Explorer_RouteCurrent(route)
check("route current is nearest", cur and cur[2] == "Near")
local nxt = ns.Explorer_RouteNext(route)
check("route next", nxt and nxt[2] == "Mid")
ns.Explorer_RouteNext(route)
local wrap = ns.Explorer_RouteNext(route)
check("route next wraps", wrap and wrap[2] == "Near", wrap and wrap[2])
local prev = ns.Explorer_RoutePrev(route)
check("route prev wraps", prev and prev[2] == "Far", prev and prev[2])

local left = { sample[1], sample[3] } -- Near explored
local after = ns.Explorer_RouteRemoveExplored(route, left, 0.50, 0.50)
check("auto-advance drops explored", after and after[2] ~= "Near", after and after[2])
check("auto-advance nearest remaining", after and after[2] == "Mid", after and after[2])
check("auto-advance remaining count", route.stops and #route.stops == 2, route.stops and #route.stops)

-- layout planner: Explorer button never overlaps coord/reset/pin
if ns.Layout_NotesPlan and ns.Layout_Issues then
  local overlapHits = 0
  for w = 480, 1400, 20 do
    local plan = ns.Layout_NotesPlan(w, 440, { mapVisible = true, showMap = true, explorerOn = false })
    local issues = ns.Layout_Issues(plan)
    for i = 1, #issues do
      if issues[i].kind == "overlap" then
        local a, b = issues[i].a, issues[i].b
        if a == "mapExplorer" or b == "mapExplorer" or a == "mapCoord" or b == "mapCoord" then
          overlapHits = overlapHits + 1
        end
      end
    end
    local planOn = ns.Layout_NotesPlan(w, 440, { mapVisible = true, showMap = true, explorerOn = true })
    local issuesOn = ns.Layout_Issues(planOn)
    for i = 1, #issuesOn do
      if issuesOn[i].kind == "overlap" then
        local a, b = issuesOn[i].a, issuesOn[i].b
        if a == "mapExplorer" or b == "mapExplorer" then
          overlapHits = overlapHits + 1
        end
      end
    end
  end
  check("layout Explorer button no overlap", overlapHits == 0, overlapHits)

  local function explorerRect(plan)
    for i = 1, #(plan.rects or {}) do
      if plan.rects[i].name == "mapExplorer" then return plan.rects[i] end
    end
  end
  local offPlan = ns.Layout_NotesPlan(720, 440, { mapVisible = true, showMap = true, explorerOn = false })
  local onPlan = ns.Layout_NotesPlan(720, 440, { mapVisible = true, showMap = true, explorerOn = true })
  local offRect, onRect = explorerRect(offPlan), explorerRect(onPlan)
  check(
    "notes plan keeps explorerOn false",
    offRect and offRect.label ~= nil and offRect.label ~= onRect.label,
    offRect and offRect.label
  )
  local onLabel = onRect and onRect.label
  check(
    "notes plan keeps explorerOn true",
    onLabel == "Explorer: On" or onLabel == "Stop" or onLabel == "On",
    onLabel
  )
  check(
    "notes plan explorerOn changes button width",
    offRect and onRect and onRect.w ~= offRect.w,
    (offRect and offRect.w or 0) .. "/" .. (onRect and onRect.w or 0)
  )
end

if ns.Layout_MapBarPlan then
  local wideOff = ns.Layout_MapBarPlan(320, false)
  local wideOn = ns.Layout_MapBarPlan(320, true)
  local medOff = ns.Layout_MapBarPlan(250, false)
  local medOn = ns.Layout_MapBarPlan(250, true)
  local narOff = ns.Layout_MapBarPlan(180, false)
  local narOn = ns.Layout_MapBarPlan(180, true)
  check("wide Explorer width 72/88", wideOff.explorerW == 72 and wideOn.explorerW == 88)
  check("medium Explorer width 64/44", medOff.explorerW == 64 and medOn.explorerW == 44)
  check("narrow Explorer width 38/30", narOff.explorerW == 38 and narOn.explorerW == 30)
end

-- ---------------------------------------------------------------- runtime
local db = { travelArrow = {} }
ns.TravelArrow_Init({ getDB = function() return db end, say = function() end })
ns.Explorer_Init({ say = function(msg) printed[#printed + 1] = msg end })

local function lastPrint()
  return printed[#printed] or ""
end
local function printedHas(s)
  for i = 1, #printed do
    if printed[i]:find(s, 1, true) then return true end
  end
  return false
end

printed = {}
playerMap = 9999
check("non-explorer zone does not start", ns.Explorer_Start(9999) == false)
check("non-explorer zone message", printedHas("Notes Explorer: No Explore Azeroth areas in"), lastPrint())
check("non-explorer zone does not print raw map ID", not printedHas("9999"), lastPrint())
check("non-explorer zone uses a non-ID label", printedHas("Unknown") or printedHas("this zone"), lastPrint())

playerMap = 1429
criteriaDone = {}
for i = 1, #elwynn.areas do
  criteriaDone[elwynn.areas[i][1]] = true
end
-- Criteria stub only returns 6 Elwynn IDs; mark those done and also
-- fill remaining overlay IDs so FilterRemaining sees a full overlay map.
_G.GetAchievementNumCriteria = function(achID)
  if achID == 776 then return #elwynn.areas end
  return 0
end
_G.GetAchievementCriteriaInfo = function(_, k)
  local area = elwynn.areas[k]
  local assetID = area and area[1]
  local done = assetID and criteriaDone[assetID] == true
  return "crit", 0, done, 0, 1, "", 0, assetID
end
printed = {}
check("already explored does not start", ns.Explorer_Start(1429) == false)
check("already explored message", printedHas("already 100% explored"), lastPrint())
check("already explored counts", printedHas("(" .. #elwynn.areas .. "/" .. #elwynn.areas .. ")"), lastPrint())

criteriaDone = {}
printed = {}
check("start Elwynn", ns.Explorer_Start(1429) == true)
check("explorer active", ns.Explorer_Active() == true)
local st = ns.Explorer_GetStatus()
check("status zone Elwynn", st.zone == "Elwynn Forest", st.zone)
check("status left equals total at start", st.left == #elwynn.areas, st.left)
check("TravelArrow explorer mode on", ns.TravelArrow_ExplorerMode() == true)
local prevBtn, nextBtn, stopBtn = ns.TravelArrow_ExplorerButtons()
check("Prev button shown", prevBtn and prevBtn:IsShown())
check("Next button shown", nextBtn and nextBtn:IsShown())
check("Stop button shown", stopBtn and stopBtn:IsShown())
local ev = ns.Explorer_EventFrame()
check("events registered while active", ev and ev:IsEventRegistered("CRITERIA_UPDATE"))
check("ZONE_CHANGED registered", ev and ev:IsEventRegistered("ZONE_CHANGED"))
check("MAP_EXPLORATION_UPDATED registered", ev and ev:IsEventRegistered("MAP_EXPLORATION_UPDATED"))

local first = st.area
ns.Explorer_Next()
local afterNext = ns.Explorer_GetStatus()
check("Next changes stop or wraps", afterNext.area ~= nil)
ns.Explorer_Prev()
check("Prev returns toward first", ns.Explorer_GetStatus().area == first, ns.Explorer_GetStatus().area)

-- Discover the current area
local currentArea
do
  local status = ns.Explorer_GetStatus()
  for i = 1, #elwynn.areas do
    if elwynn.areas[i][2] == status.area then currentArea = elwynn.areas[i] end
  end
end
check("found current area row", currentArea ~= nil)
printed = {}
criteriaDone[currentArea[1]] = true
ns.Explorer_OnEvent("CRITERIA_UPDATE")
check("discovered message", printedHas("Notes Explorer: Discovered " .. currentArea[2]), lastPrint())
check("discovered count", printedHas("/" .. #elwynn.areas .. " in Elwynn Forest"), lastPrint())
check("auto-advanced off discovered", ns.Explorer_GetStatus().area ~= currentArea[2], ns.Explorer_GetStatus().area)
check("still active after one discovery", ns.Explorer_Active() == true)

-- Manual TravelArrow_Set exits Explorer mode
ns.TravelArrow_Set(1429, 0.4, 0.4)
check("manual TravelArrow_Set exits Explorer mode", ns.TravelArrow_ExplorerMode() == false)
check("manual TravelArrow_Set stops Explorer", ns.Explorer_Active() == false)
prevBtn, nextBtn, stopBtn = ns.TravelArrow_ExplorerButtons()
check("Prev hidden after manual set", not (prevBtn and prevBtn:IsShown()))
check("Next hidden after manual set", not (nextBtn and nextBtn:IsShown()))
check("Stop hidden after manual set", not (stopBtn and stopBtn:IsShown()))

-- Restart, then 10-yard arrive must NOT clear Explorer
criteriaDone = {}
ns.Explorer_Start(1429)
check("restarted explorer", ns.Explorer_Active() == true)
local arrow = ns.TravelArrow_Target()
check("explorer target set", arrow ~= nil)
-- Put the player on the target so yards ~= 0
if arrow then
  playerX, playerY = arrow.x, arrow.y
end
ns.TravelArrow_Refresh()
check("explorer does not auto-clear at 10 yards", ns.Explorer_Active() == true)
check("explorer mode stays after arrive yards", ns.TravelArrow_ExplorerMode() == true)

-- Complete every remaining area
printed = {}
for i = 1, #elwynn.areas do
  criteriaDone[elwynn.areas[i][1]] = true
end
ns.Explorer_OnEvent("CRITERIA_UPDATE")
check("fully explored message", printedHas("fully explored"), lastPrint())
check("stops when zone complete", ns.Explorer_Active() == false)
ev = ns.Explorer_EventFrame()
check("events unregistered when stopped", ev == nil or not ev:IsEventRegistered("CRITERIA_UPDATE"))
check("OnUpdate cleared when stopped", ev == nil or ev:GetScript("OnUpdate") == nil)

-- Texture fallback when criteria unavailable
_G.GetAchievementNumCriteria = function() return 0 end
exploredTextures = {}
playerX, playerY = 0.5, 0.5
printed = {}
check("start with texture fallback", ns.Explorer_Start(1429) == true)
local a = elwynn.areas[1]
exploredTextures = {
  { offsetX = a[5], offsetY = a[6], textureWidth = a[7], textureHeight = a[8] },
}
printed = {}
ns.Explorer_OnEvent("MAP_EXPLORATION_UPDATED")
check("texture fallback discovers area", printedHas("Discovered " .. a[2]), lastPrint())
ns.Explorer_Stop(true)

-- /wayp close while Explorer is active stops Explorer and stays closed.
criteriaDone = {}
_G.GetAchievementNumCriteria = function(achID)
  if achID == 776 then return #elwynn.areas end
  return 0
end
_G.GetAchievementCriteriaInfo = function(_, k)
  local area = elwynn.areas[k]
  local assetID = area and area[1]
  local done = assetID and criteriaDone[assetID] == true
  return "crit", 0, done, 0, 1, "", 0, assetID
end
playerMap = 1429
playerX, playerY = 0.5, 0.5
check("restart for close test", ns.Explorer_Start(1429) == true)
ns.TravelArrow_SetShown(false)
check("wayp close stops Explorer", ns.Explorer_Active() == false)
local arrowFrame = ns.TravelArrow_Frame()
check("wayp close hides arrow", arrowFrame and not arrowFrame:IsShown())
ns.Explorer_OnUpdate(2)
check("Explorer tick does not reopen after close", ns.Explorer_Active() == false)
check("arrow stays closed after Explorer tick", arrowFrame and not arrowFrame:IsShown())

-- Prior waypoint hidden flag survives Explorer start/stop.
ns.TravelArrow_Set(1429, 0.40, 0.40)
ns.TravelArrow_SetShown(false)
check("waypoint closed before Explorer", db.travelArrow.hidden == true)
check("start Explorer over closed waypoint", ns.Explorer_Start(1429) == true)
ns.Explorer_Stop(true)
check("stop Explorer restores hidden waypoint", db.travelArrow.hidden == true, db.travelArrow.hidden)
arrowFrame = ns.TravelArrow_Frame()
check("closed waypoint stays closed after Explorer", arrowFrame and not arrowFrame:IsShown())

-- Slash / source
local core = readFile("ForeverPriceNotes/Core.lua")
check("slash explore", core:find('cmd == "explore"', 1, true) ~= nil)
check("help mentions explore", core:find("/pnotes explore", 1, true) ~= nil)
check("help mentions explore stop", core:find("/pnotes explore stop", 1, true) ~= nil)
local mapSrc = readFile("ForeverPriceNotes/Map.lua")
check("Map tab Explorer button", mapSrc:find("ForeverPriceNotesExplorerBtn", 1, true) ~= nil)
check("Map uses layout planner for Explorer", mapSrc:find("Layout_MapBarPlan", 1, true) ~= nil)
check("Map_PaintExplorer relayouts coord bar", mapSrc:find("ns.Map_LayoutCoordBar()", 1, true) ~= nil)
local arrowSrc = readFile("ForeverPriceNotes/TravelArrow.lua")
check("TravelArrow_SetExplorer", arrowSrc:find("function ns.TravelArrow_SetExplorer", 1, true) ~= nil)
check("TravelArrow_ClearExplorer", arrowSrc:find("function ns.TravelArrow_ClearExplorer", 1, true) ~= nil)
check("Explorer mode skips 10-yard clear", arrowSrc:find("not explorerMode", 1, true) ~= nil)
local expSrc = readFile("ForeverPriceNotes/Explorer.lua")
check("world map Explorer button", expSrc:find("FPNExplorerWorldBtn", 1, true) ~= nil)
check("PlayerXY does not reuse secret pos", expSrc:find("Plain(pos) or pos", 1, true) == nil)
check("PlayerXY returns on secret pos", expSrc:find("if pos == nil then", 1, true) ~= nil)
check("MapName never prints raw map IDs", expSrc:find('"map " ..', 1, true) == nil)
check(
  "world map button does not parent to WorldMapFrame",
  expSrc:find('"FPNExplorerWorldBtn", _G.UIParent', 1, true) ~= nil
)

-- ---------------------------------------------------------------- Copy chat blank box
_G.FPN_TEST_BNET_TOKEN = "BNET_KSTRING_TOKEN"
_G.UISpecialFrames = _G.UISpecialFrames or {}
_G.SELECTED_CHAT_FRAME = nil

local chatMessages = {
  "Guild: hello there",
  "[Don Holyo] has come online. BNET_KSTRING_TOKEN",
  "Say: Stormwind is busy",
  "BNET_KSTRING_TOKEN friend logged off",
  "Loot: You receive item",
}
_G.ChatFrame1 = widget("ChatFrame1", "Frame")
_G.ChatFrame1.name = "General"
_G.ChatFrame1.GetNumMessages = function() return #chatMessages end
_G.ChatFrame1.GetMessageInfo = function(_, i) return chatMessages[i] end

loadAddon("ForeverPriceNotes/ChatCopyLogic.lua", ns)
loadAddon("ForeverPriceNotes/ChatCopy.lua", ns)

check("protected line placeholder", ns.CHAT_COPY_PROTECTED_LINE == "[protected Battle.net line]")

-- Without fallback, a combined SetText that contains one protected line blanks the box.
local probe = widget("ProbeEdit", "EditBox")
probe._rejectBnet = true
local fullText = table.concat(chatMessages, "\n")
probe:SetText(fullText)
check("unprotected SetText blanks the combined chat", (probe:GetText() or "") == "", probe:GetText())
probe:SetText(chatMessages[1])
check("plain line SetText succeeds", probe:GetText() == chatMessages[1], probe:GetText())
probe:SetText(chatMessages[2])
check("protected line SetText blanks", (probe:GetText() or "") == "", probe:GetText())

ns.ChatCopy_Init({ say = function() end, noteReady = function() return false end })
_G.FPN_TEST_REJECT_BNET = true
ns.ChatCopy_Toggle()
local C = ns._ChatCopy
check("copy chat frame built", C and C.edit ~= nil and C.scroll ~= nil)
if C and C.edit then
  C.edit._rejectBnet = true
end

local rectCalls = 0
if C and C.scroll then
  C.scroll.UpdateScrollChildRect = function()
    rectCalls = rectCalls + 1
  end
end

local textChanged = 0
local churnDuringProbe = 0
if C and C.edit then
  local orig = C.edit:GetScript("OnTextChanged")
  C.edit:SetScript("OnTextChanged", function(...)
    textChanged = textChanged + 1
    local before = rectCalls
    if orig then orig(...) end
    if C.probing and rectCalls > before then
      churnDuringProbe = churnDuringProbe + 1
    end
  end)
end

-- Refresh with the reject stub on the live edit box.
ns.ChatCopy_Refresh()
local shown = C and C.edit and (C.edit:GetText() or "") or ""
check("copy chat box is not blank", shown ~= "", shown)
check("plain guild line kept", shown:find("Guild: hello there", 1, true) ~= nil, shown)
check("plain say line kept", shown:find("Say: Stormwind is busy", 1, true) ~= nil, shown)
check("plain loot line kept", shown:find("Loot: You receive item", 1, true) ~= nil, shown)
check("protected lines replaced", select(2, shown:gsub("%[protected Battle.net line%]", "")) == 2, shown)
check("protected token gone from box", shown:find("BNET_KSTRING_TOKEN", 1, true) == nil, shown)
check("hidden count does not include protected lines", C and (C.hidden or 0) == 0, C and C.hidden)
check("protected count is 2", C and (C.protected or 0) == 2, C and C.protected)
local statusText = C and C.status and C.status.GetText and C.status:GetText() or ""
check("status reports protected lines", statusText:find("2 protected", 1, true) ~= nil, statusText)
check("status does not call protected lines hidden", statusText:find("hidden", 1, true) == nil, statusText)
check("OnTextChanged ran", textChanged > 0, textChanged)
check("OnTextChanged no churn during probing", churnDuringProbe == 0, churnDuringProbe)
check("UpdateScrollChildRect called", rectCalls > 0, rectCalls)

local copySrc = readFile("ForeverPriceNotes/ChatCopy.lua")
check("showLines probes rejected SetText", copySrc:find("sanitizeProtectedLines", 1, true) ~= nil)
check("OnTextChanged skips probing", copySrc:find("if C.probing then return end", 1, true) ~= nil)
check("fitEditHeight updates scroll child", copySrc:find("UpdateScrollChildRect", 1, true) ~= nil)
check("sanitizeProtectedLines uses pcall", copySrc:find("pcall(C.edit.SetText", 1, true) ~= nil)
check("sanitizeProtectedLines always clears probing", copySrc:find("C.probing = false", 1, true) ~= nil)

-- Probe SetText error must not leave C.probing stuck on.
if C and C.edit then
  local origSet = C.edit.SetText
  local blew = false
  C.edit.SetText = function(self, s)
    if C.probing and not blew then
      blew = true
      error("probe boom")
    end
    return origSet(self, s)
  end
  C.edit._text = ""
  local okRefresh = pcall(ns.ChatCopy_Refresh)
  check("copy chat refresh survives probe error", okRefresh == true)
  check("probing flag cleared after probe error", C.probing ~= true, C.probing)
  C.edit.SetText = origSet
  local beforeRect = rectCalls
  C.probing = false
  C.edit:SetText("after probe error")
  check("OnTextChanged works after probe error", rectCalls > beforeRect, rectCalls)
end

check("HANDOFF lists merged PR 24", readFile("HANDOFF.md"):find("#24 (0.20.4)", 1, true) ~= nil)

rawprint(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
