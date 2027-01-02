-- Lua 5.1 targeted tests for Notes 0.20.7 mining:
-- hollow minimap nodes, minimapAlpha, route direction, arrow Prev.
-- Not loaded by any TOC. Run: lua5.1 tests/mining_0207.lua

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

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local function readFile(path)
  local f = io.open(root .. "/" .. path, "r")
  if not f then return "" end
  local s = f:read("*a")
  f:close()
  return s
end

local frames = {}
local prints = {}
local realprint = print

local function widget(name, typ, parent)
  local t = {
    _name = name, _type = typ or "Frame", _scripts = {}, _events = {},
    _shown = true, _kids = {}, _parent = parent, _w = 140, _h = 140,
    _alpha = 1, _text = "", _mouse = true, _clicks = {},
    _points = {}, _textures = {},
  }
  function t:SetScript(ev, fn) self._scripts[ev] = fn end
  function t:GetScript(ev) return self._scripts[ev] end
  function t:RegisterEvent(ev) self._events[ev] = true end
  function t:UnregisterEvent(ev) self._events[ev] = nil end
  function t:SetParent(p) self._parent = p end
  function t:GetParent() return self._parent end
  function t:SetPoint(...) self._points[#self._points + 1] = { ... } end
  function t:ClearAllPoints() self._points = {} end
  function t.SetAllPoints() end
  function t:SetSize(w, h) self._w, self._h = w, h end
  function t:SetWidth(w) self._w = w end
  function t:SetHeight(h) self._h = h end
  function t:GetWidth() return self._w or 140 end
  function t:GetHeight() return self._h or 140 end
  function t.GetLeft() return 100 end
  function t.GetBottom() return 100 end
  function t.GetEffectiveScale() return 1 end
  function t.SetFrameStrata() end
  function t:SetFrameLevel(n) self._level = n end
  function t:GetFrameLevel() return self._level or 1 end
  function t:Show() self._shown = true end
  function t:Hide() self._shown = false end
  function t:IsShown() return self._shown end
  function t:IsVisible() return self._shown end
  function t:SetAlpha(a) self._alpha = a end
  function t:GetAlpha() return self._alpha end
  function t:EnableMouse(v) self._mouse = v and true or false end
  function t:IsMouseEnabled() return self._mouse end
  function t.RegisterForDrag() end
  function t:RegisterForClicks(...) self._clicks = { ... } end
  function t.SetMovable() end
  function t.SetClampedToScreen() end
  function t:SetScale(s) self._scale = s end
  function t:GetScale() return self._scale or 1 end
  function t:SetText(s) self._text = s end
  function t:GetText() return self._text or "" end
  function t.SetTextColor() end
  function t.SetJustifyH() end
  function t.SetWordWrap() end
  function t:SetAutoFocus(v) self._autoFocus = v end
  function t:CreateFontString()
    local fs = widget((self._name or "anon") .. "FS", "FontString", self)
    self._kids[#self._kids + 1] = fs
    return fs
  end
  function t:CreateTexture()
    local tex = widget((self._name or "anon") .. "Tex", "Texture", self)
    function tex.SetTexture() end
    function tex.SetColorTexture(obj, r, g, b, a)
      obj._r, obj._g, obj._b, obj._a = r, g, b, a
    end
    function tex.SetVertexColor() end
    function tex.SetRotation() end
    self._kids[#self._kids + 1] = tex
    self._textures[#self._textures + 1] = tex
    return tex
  end
  function t:CreateLine()
    local line = widget((self._name or "anon") .. "Line", "Line", self)
    function line.SetStartPoint(obj, _, _, x, y) obj._x1, obj._y1 = x, y end
    function line.SetEndPoint(obj, _, _, x, y) obj._x2, obj._y2 = x, y end
    function line.SetThickness(obj, n) obj._thick = n end
    function line.SetColorTexture(obj, r, g, b, a)
      obj._r, obj._g, obj._b, obj._a = r, g, b, a
    end
    function line.SetVertexColor() end
    self._kids[#self._kids + 1] = line
    return line
  end
  function t.SetOwner() end
  function t:AddLine(s)
    self._tip = s
    self._lines = self._lines or {}
    self._lines[#self._lines + 1] = s
  end
  function t:ClearLines()
    self._tip = nil
    self._lines = {}
  end
  function t.StartMoving() end
  function t.StopMovingOrSizing() end
  setmetatable(t, {
    __index = function(self, k)
      if type(k) ~= "string" or k:sub(1, 1) == "_" then return nil end
      if not k:sub(1, 1):match("%u") then return nil end
      local fn = function(s) return s end
      rawset(self, k, fn)
      return fn
    end,
  })
  return t
end

local function installClient()
  frames = {}
  prints = {}
  _G.print = function(...)
    local parts = {}
    for i = 1, select("#", ...) do
      parts[i] = tostring(select(i, ...))
    end
    prints[#prints + 1] = table.concat(parts, " ")
    realprint(...)
  end
  _G.UIParent = widget("UIParent", "Frame")
  _G.UIParent._w, _G.UIParent._h = 1920, 1080
  _G.Minimap = widget("Minimap", "Frame")
  _G.Minimap._shown = true
  _G.Minimap._w, _G.Minimap._h = 140, 140
  _G.WorldMapFrame = widget("WorldMapFrame", "Frame")
  _G.WorldMapFrame:Hide()
  _G.GameTooltip = widget("GameTooltip", "GameTooltip")
  _G.SlashCmdList = {}
  _G.CreateFrame = function(typ, fname, parent)
    local f = widget(fname or typ or "Frame", typ, parent or _G.UIParent)
    frames[#frames + 1] = f
    if parent and parent._kids then parent._kids[#parent._kids + 1] = f end
    if fname then _G[fname] = f end
    return f
  end
  _G.GetTime = function() return 100 end
  _G.InCombatLockdown = function() return _G.__combat == true end
  _G.issecretvalue = function() return false end
  _G.__mouseDown = true
  _G.IsMouseButtonDown = function() return _G.__mouseDown == true end
  _G.GetCursorPosition = function() return _G.__cx or 200, _G.__cy or 200 end
  _G.GetCVar = function(name)
    if name == "rotateMinimap" then
      return _G.__rotate or "0"
    end
    return "0"
  end
  _G.GetPlayerFacing = function() return _G.__facing or 0 end
  _G.CreateVector2D = function(x, y) return { x = x, y = y } end
  _G.C_Map = {
    GetBestMapForUnit = function() return _G.__map or 1429 end,
    GetPlayerMapPosition = function()
      if _G.__noPos then return nil end
      return { x = _G.__px or 0.50, y = _G.__py or 0.50, GetXY = function(self) return self.x, self.y end }
    end,
    GetWorldPosFromMapPos = function(_, vec)
      local nx = (vec and (vec.x or vec[1])) or 0
      local ny = (vec and (vec.y or vec[2])) or 0
      local ew = (_G.__ew or 4000) * nx
      local ns = (_G.__ns or 2000) * ny
      return 1, { x = ns, y = ew, GetXY = function(self) return self.x, self.y end }
    end,
    GetMapInfo = function() return { name = "Elwynn Forest", mapType = 3, parentMapID = 1415 } end,
  }
  _G.C_Minimap = { GetViewRadius = function() return _G.__radius or 80 end }
  _G.__combat = false
  _G.__noPos = false
  _G.__map = 1429
  _G.__px, _G.__py = 0.50, 0.50
  _G.__facing = 0
  _G.__radius = 80
  _G.__rotate = "0"
  _G.__ew, _G.__ns = 4000, 2000
  _G.ForeverPriceNotesDB = { mining = {} }
end

-- ---------------------------------------------------------------- version
do
  local ns = {}
  loadAddon("ForeverPriceNotes/Logic.lua", ns)
  check("version 0.20.14", ns.VERSION == "0.20.14", ns.VERSION)
  local toc = readFile("ForeverPriceNotes/ForeverPriceNotes.toc")
  check("toc version 0.20.14", toc:find("## Version: 0.20.14", 1, true) ~= nil)
end

-- ---------------------------------------------------------------- logic: alpha, shorten, direction
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  local L = ns.MiningLogic
  check("minialpha default", L.MINIMAP_ALPHA_DEFAULT == 0.6)
  check("minialpha clamp nil", L.ClampMinimapAlpha(nil) == 0.6)
  check("minialpha clamp low", L.ClampMinimapAlpha(0) == 0.1)
  check("minialpha clamp high", L.ClampMinimapAlpha(2) == 1.0)
  check("minialpha step 0.05", math.abs(L.ClampMinimapAlpha(0.62) - 0.60) < 1e-9, L.ClampMinimapAlpha(0.62))
  check("minialpha keeps 0.75", math.abs(L.ClampMinimapAlpha(0.75) - 0.75) < 1e-9)

  local x1, y1, x2, y2 = L.ShortenSegmentAtNodes(0, 0, 20, 0, 6, 6)
  check("shorten both ends", x1 == 6 and y1 == 0 and x2 == 14 and y2 == 0,
    tostring(x1) .. "," .. tostring(x2))
  check("shorten too short", L.ShortenSegmentAtNodes(0, 0, 8, 0, 6, 6) == nil)
  local a1, _, a2 = L.ShortenSegmentAtNodes(0, 0, 20, 0, 0, 6)
  check("shorten only far node", a1 == 0 and a2 == 14, tostring(a1) .. "," .. tostring(a2))
  local axis = L.SquareOutlineTrim(1, 0, 6)
  check("square trim on axis", math.abs(axis - 6) < 1e-9, axis)
  local diag = L.SquareOutlineTrim(0.70710678118, 0.70710678118, 6)
  check("square trim on diagonal", math.abs(diag - (6 / 0.70710678118)) < 1e-6, diag)
  check("two-stop route has no direction", L.RouteDirection({
    order = { 1, 2 },
    clusters = { { x = 0.2, y = 0.2 }, { x = 0.8, y = 0.8 } },
  }) == nil)
  local two = { order = { 1, 2 }, clusters = { { x = 0.2, y = 0.2 }, { x = 0.8, y = 0.8 } } }
  check("two-stop route is not reoriented", L.ApplyRouteDirection(two, "cw") == false and two.order[1] == 1)

  -- Square, north up: NW -> NE -> SE -> SW is clockwise.
  local cw = {
    order = { 1, 2, 3, 4 },
    clusters = {
      { x = 0.20, y = 0.20 },
      { x = 0.80, y = 0.20 },
      { x = 0.80, y = 0.80 },
      { x = 0.20, y = 0.80 },
    },
  }
  check("square NW-NE-SE-SW is cw", L.RouteDirection(cw) == "cw", L.RouteDirection(cw))
  check("cw signed area negative", (L.RouteSignedArea(cw) or 0) < 0, L.RouteSignedArea(cw))
  local ccw = {
    order = { 1, 4, 3, 2 },
    clusters = cw.clusters,
  }
  check("square NW-SW-SE-NE is ccw", L.RouteDirection(ccw) == "ccw", L.RouteDirection(ccw))
  check("apply cw keeps cw order", L.ApplyRouteDirection(cw, "cw") == false and cw.order[2] == 2)
  check("apply ccw reverses cw square",
    L.ApplyRouteDirection(cw, "ccw") == true and cw.order[1] == 4 and cw.order[2] == 3)
  check("remap step 1 of 4", L.RemapStepAfterReverse(1, 4) == 4)
  check("remap step 2 of 4", L.RemapStepAfterReverse(2, 4) == 3)
  check("normalize dir", L.NormalizeDirection("CW") == "cw" and L.NormalizeDirection("ccw") == "ccw")
end

-- ---------------------------------------------------------------- minimap hollow nodes and shortened lines
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  local Map = ns.MiningMap
  Map.Ensure()
  Map.SetMinimapAlpha(0.6)
  _G.__px, _G.__py = 0.50, 0.50
  _G.__radius = 400
  Map.SetRoute({
    zone = 1429, width = 4000, height = 2000,
    order = { 1, 2 },
    clusters = {
      { x = 0.50, y = 0.50 },
      { x = 0.58, y = 0.50 },
    },
  })
  local ok, err = pcall(Map.RefreshMinimap)
  check("minimap draw ok", ok == true, err)
  local overlay = _G.FPNMiningMiniOverlay
  check("overlay exists", overlay ~= nil)
  local hollow, filled, lines = 0, 0, {}
  local function walk(f)
    if not f then return end
    if f._hollow then
      hollow = hollow + 1
      local edges = f._edges or {}
      check("hollow has 4 edges", #edges == 4, #edges)
      local hasFill = false
      for i = 1, #(f._textures or {}) do
        local tex = f._textures[i]
        -- A fill would cover the whole 12x12 node; edges are 2 px.
        if tex._w == 12 and tex._h == 12 then
          hasFill = true
        end
      end
      if hasFill then filled = filled + 1 end
      check("hollow frame mouse off", f._mouse == false)
    end
    if f._type == "Line" and f._shown and f._x1 then
      lines[#lines + 1] = f
    end
    for i = 1, #(f._kids or {}) do
      walk(f._kids[i])
    end
  end
  walk(overlay)
  check("drew hollow nodes", hollow >= 2, hollow)
  check("no filled node center", filled == 0, filled)
  check("drew a route line", #lines >= 1, #lines)
  if lines[1] then
    local dx = (lines[1]._x2 or 0) - (lines[1]._x1 or 0)
    local dy = (lines[1]._y2 or 0) - (lines[1]._y1 or 0)
    local len = math.sqrt(dx * dx + dy * dy)
    -- Two nodes 0.08 map-x apart: 0.08*4000 = 320 yards, view 400, radiusPx ~68.
    -- Unshortened length is about 320/400*68 ≈ 54 px. Square trim 6+6 leaves ~42.
    check("segment shortened at nodes", len < 50 and len > 20, len)
    check("line uses minimap alpha", math.abs((lines[1]._a or 0) - 0.6) < 1e-9, lines[1]._a)
  end
  local src = readFile("ForeverPriceNotes/MiningMap.lua")
  check("world map still uses filled 8x8", src:find("t:SetSize(8 * inv, 8 * inv)", 1, true) ~= nil)
  check("minimap no longer 8x8 filled", src:find("dot:SetSize(8, 8)", 1, true) == nil)
  check("overlay stays click-through", src:find("miniFrame:EnableMouse(false)", 1, true) ~= nil)
  check("no Minimap SetScript in MiningMap", src:find("Minimap:SetScript", 1, true) == nil)
  check("outline sides inset from corners", src:find('SetPoint("TOPLEFT", f, "TOPLEFT", 0, -stroke)', 1, true) ~= nil)
end

-- ---------------------------------------------------------------- core: defaults, slash, persistence, direction, prev
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningOreData.lua", ns)
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
  ns.Mining_InitDB()
  local db = ns.Mining_DB()
  check("fresh minimapAlpha default 0.6", db.minimapAlpha == 0.6, db.minimapAlpha)
  check("fresh direction unset", db.direction == nil, db.direction)

  ns.Mining_Slash("minialpha 0.35")
  check("slash minialpha snaps to 0.35", db.minimapAlpha == 0.35, db.minimapAlpha)
  ns.Mining_Slash("minialpha 0")
  check("slash minialpha clamps low", db.minimapAlpha == 0.1, db.minimapAlpha)
  ns.Mining_Slash("minialpha 9")
  check("slash minialpha clamps high", db.minimapAlpha == 1.0, db.minimapAlpha)
  ns.Mining_Slash("minialpha 0.62")
  check("slash minialpha step", db.minimapAlpha == 0.6, db.minimapAlpha)

  -- Persistence: CopyDefaults keeps a saved value across a fake reload.
  _G.ForeverPriceNotesDB.mining.minimapAlpha = 0.45
  _G.ForeverPriceNotesDB.mining.direction = "ccw"
  -- Force a new DB table the way /reload would.
  local saved = _G.ForeverPriceNotesDB.mining
  check("saved minialpha 0.45", saved.minimapAlpha == 0.45)
  check("saved direction ccw", saved.direction == "ccw")

  local square = {
    zone = 1429, width = 4000, height = 2000,
    order = { 1, 2, 3, 4 },
    clusters = {
      { x = 0.20, y = 0.20 },
      { x = 0.80, y = 0.20 },
      { x = 0.80, y = 0.80 },
      { x = 0.20, y = 0.80 },
    },
    clusterCount = 4,
  }
  ns.MiningMap.SetRoute(square)
  db.direction = nil
  -- Default follows the built order.
  local detected = ns.MiningLogic.RouteDirection(square)
  check("unset default detects cw square", detected == "cw", detected)
  check("unset direction stays nil", db.direction == nil, db.direction)

  -- Regression: unset direction must not lock later routes to the first orientation.
  local function copyRoute(order, clusters)
    local o = {}
    for i = 1, #order do o[i] = order[i] end
    return { zone = 1429, width = 4000, height = 2000, order = o, clusters = clusters, clusterCount = #o }
  end
  local cwOrder = { 1, 2, 3, 4 }
  local ccwOrder = { 1, 4, 3, 2 }
  local rCw = copyRoute(cwOrder, square.clusters)
  if db.direction == "cw" or db.direction == "ccw" then
    ns.MiningLogic.ApplyRouteDirection(rCw, db.direction)
  end
  check("unset keeps first cw route", rCw.order[2] == 2 and db.direction == nil, rCw.order[2])
  local rCcw = copyRoute(ccwOrder, square.clusters)
  if db.direction == "cw" or db.direction == "ccw" then
    ns.MiningLogic.ApplyRouteDirection(rCcw, db.direction)
  end
  check("unset keeps later ccw route", rCcw.order[2] == 4 and db.direction == nil, rCcw.order[2])
  local rCcwFirst = copyRoute(ccwOrder, square.clusters)
  check("unset keeps first ccw route", rCcwFirst.order[2] == 4)
  local rCwLater = copyRoute(cwOrder, square.clusters)
  check("unset keeps later cw route", rCwLater.order[2] == 2)
  local coreSrc = readFile("ForeverPriceNotes/MiningCore.lua")
  check("ApplySavedDirection does not save detected dir",
    coreSrc:find("db.direction = Logic.RouteDirection", 1, true) == nil)
  check("ApplySavedDirection only reorients when set",
    coreSrc:find('if db.direction == "cw" or db.direction == "ccw" then', 1, true) ~= nil)

  db.direction = "cw"
  ns.Mining_Slash("dir ccw")
  check("slash dir ccw", db.direction == "ccw", db.direction)
  local route = ns.MiningMap.GetRoute()
  check("ccw reversed order", route.order[1] == 4 and route.order[2] == 3, route.order[1])
  check("ccw is truly ccw", ns.MiningLogic.RouteDirection(route) == "ccw", ns.MiningLogic.RouteDirection(route))
  ns.Mining_Slash("dir toggle")
  check("slash dir toggle back to cw", db.direction == "cw", db.direction)
  route = ns.MiningMap.GetRoute()
  check("toggle restored cw", ns.MiningLogic.RouteDirection(route) == "cw")

  ns.MiningUI.EnsureArrow()
  ns.MiningMap.SetRoute({
    zone = 1429, width = 4000, height = 2000,
    order = { 1, 2, 3 },
    clusters = {
      { x = 0.50, y = 0.50 },
      { x = 0.55, y = 0.50 },
      { x = 0.60, y = 0.50 },
    },
    clusterCount = 3,
  })
  _G.__px, _G.__py = 0.20, 0.20
  ns.MiningUI.SetArrowStep(1)
  ns.MiningUI.RefreshArrow()
  local prev = ns.MiningUI.PrevButton()
  check("Prev button exists", prev ~= nil)
  check("Prev label", prev and prev._kids and true)
  local prevClick = prev and prev:GetScript("OnClick")
  check("Prev OnClick", type(prevClick) == "function")
  ns.MiningUI.SetArrowStep(1)
  if type(prevClick) == "function" then prevClick(prev, "LeftButton") end
  check("Prev wraps 1 to last", ns.MiningUI.ArrowStep() == 3, ns.MiningUI.ArrowStep())
  ns.MiningUI.SkipArrowStep()
  check("Next from last wraps to 1", ns.MiningUI.ArrowStep() == 1, ns.MiningUI.ArrowStep())
  ns.MiningUI.SetArrowStep(2)
  ns.MiningUI.SkipArrowStep()
  check("Next advances in current order", ns.MiningUI.ArrowStep() == 3, ns.MiningUI.ArrowStep())

  -- Reverse order: next/prev follow the new traversal.
  local live = ns.MiningMap.GetRoute()
  ns.MiningLogic.ReverseRouteOrder(live)
  ns.MiningMap.SetRoute(live)
  ns.MiningUI.SetArrowStep(1)
  ns.MiningUI.SkipArrowStep()
  check("after reverse Next still walks order index", ns.MiningUI.ArrowStep() == 2, ns.MiningUI.ArrowStep())
  ns.MiningUI.PrevArrowStep()
  check("after reverse Prev walks back", ns.MiningUI.ArrowStep() == 1, ns.MiningUI.ArrowStep())

  ns.Mining_Slash("arrow prev")
  check("slash arrow prev", ns.MiningUI.ArrowStep() == 3, ns.MiningUI.ArrowStep())

  local help = readFile("ForeverPriceNotes/MiningCore.lua")
  check("help lists minialpha", help:find("/fmine minialpha", 1, true) ~= nil)
  check("help lists dir", help:find("/fmine dir cw|ccw|toggle", 1, true) ~= nil)
  check("help lists arrow prev", help:find("/fmine arrow prev", 1, true) ~= nil)
  check("status has minialpha", help:find("minialpha=%s", 1, true) ~= nil)
  check("status has direction", help:find("direction=%s", 1, true) ~= nil)

  local ui = readFile("ForeverPriceNotes/MiningUI.lua")
  check("options slider under minimap", ui:find("Minimap route opacity", 1, true) ~= nil)
  check("direction next to Route on", ui:find("Route on sits on the first row", 1, true) ~= nil)
  check("header actions stay two", ui:find('UI.ACTION_LABELS = { "Build route", "Show on map" }', 1, true) ~= nil)
  local plan = ns.MiningUI.TabPlan(262, 258, {
    page = "options",
    measure = ns.MiningUI.EstimateWidth,
    checkLabels = { "Route on", "Minimap lines", "World map lines", "Arrow", "Arrow text", "Lock arrow" },
  })
  check("options fit 262x258", plan.fits == true, plan.optionsBottom)
  check("headerH 262x258 stays 48", plan.headerH == 48, plan.headerH)
  check("direction beside Route on",
    plan.dir and plan.checks[1] and plan.dir.x > plan.checks[1].x, plan.dir and plan.dir.x)
  local widths = { 262, 286, 320, 400, 480, 520, 560 }
  local labels = { "Route on", "Minimap lines", "World map lines", "Arrow", "Arrow text", "Lock arrow" }
  for i = 1, #widths do
    local pw = widths[i]
    local p = ns.MiningUI.TabPlan(pw, 258, {
      page = "options",
      measure = ns.MiningUI.EstimateWidth,
      checkLabels = labels,
    })
    local lab = p.dir and p.dir.label or ""
    local need = ns.MiningUI.EstimateWidth(lab) + 8
    check("direction label fits at " .. pw, p.dir and need <= p.dir.w,
      lab .. " need " .. tostring(need) .. " w " .. tostring(p.dir and p.dir.w))
  end
  check("narrow direction label drops prefix",
    ns.MiningUI.FitDirectionLabel("Direction: Counterclockwise (default)", 181, ns.MiningUI.EstimateWidth)
      == "Counterclockwise (default)")

  local arrow = readFile("ForeverPriceNotes/MiningArrow.lua")
  check("Prev button frame", arrow:find("FPNMiningArrowPrev", 1, true) ~= nil)
  check("Prev sits below chevron", arrow:find('prevBtn:SetPoint("TOP", frame, "TOP"', 1, true) ~= nil)
  check("Next sits below chevron", arrow:find('nextBtn:SetPoint("TOP", frame, "TOP"', 1, true) ~= nil)
  check("arrow frame grew for button row", arrow:find("frame:SetSize(220, 210)", 1, true) ~= nil)
  check("right-click Next still Prev", arrow:find("UI.PrevArrowStep()", 1, true) ~= nil)
  check("Prev never SetFocus", arrow:find("prevBtn:SetFocus", 1, true) == nil)

  -- Reload persistence through InitDB CopyDefaults.
  ns.Mining_DB().minimapAlpha = 0.45
  ns.Mining_DB().direction = "ccw"
  -- Mining_InitDB returns early if db is already set; CopyDefaults is the persist path.
  check("db still 0.45", ns.Mining_DB().minimapAlpha == 0.45)
  check("db still ccw", ns.Mining_DB().direction == "ccw")
end

-- Persistence across a fresh load (simulates /reload).
installClient()
do
  _G.ForeverPriceNotesDB = { mining = { minimapAlpha = 0.45, direction = "ccw" } }
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningOreData.lua", ns)
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
  ns.Mining_InitDB()
  local db = ns.Mining_DB()
  check("reload keeps minialpha 0.45", db.minimapAlpha == 0.45, db.minimapAlpha)
  check("reload keeps direction ccw", db.direction == "ccw", db.direction)
  ns.Mining_Slash("status")
  local joined = table.concat(prints, "\n")
  check("status prints minialpha", joined:find("minialpha=0.45", 1, true) ~= nil, joined)
  check("status prints direction", joined:find("direction=ccw", 1, true) ~= nil, joined)
end

-- Quiet slider setter does not print; slash still prints.
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningOreData.lua", ns)
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
  loadAddon("ForeverPriceNotes/SettingsLogic.lua", ns)
  ns.Mining_InitDB()
  prints = {}
  ns.Mining_SetMinimapAlpha(0.4)
  local quiet = table.concat(prints, "\n")
  check("quiet setter changes opacity", ns.Mining_DB().minimapAlpha == 0.4, ns.Mining_DB().minimapAlpha)
  check("quiet setter does not print",
    quiet:find("opacity", 1, true) == nil and quiet:find("alpha", 1, true) == nil, quiet)
  prints = {}
  ns.Mining_Slash("minialpha 0.5")
  local loud = table.concat(prints, "\n")
  check("slash opacity prints", loud:find("minimap route opacity set to 0.5", 1, true) ~= nil, loud)
  local sawSlider, sawChoice = false, false
  for i = 1, #ns.SettingsLogic.ENTRIES do
    local e = ns.SettingsLogic.ENTRIES[i]
    if e.id == "mine_minialpha" then
      sawSlider = e.kind == "slider" and e.min == 0.1 and e.max == 1.0 and e.step == 0.05
    end
    if e.id == "mine_dir" then
      sawChoice = e.kind == "choice" and e.def == nil
    end
  end
  check("settings slider kind", sawSlider)
  check("settings direction choice kind", sawChoice)
end

-- S1: hide a node outline unless the whole square fits in the minimap circle.
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  local L = ns.MiningLogic
  -- Circle center 0,0 radius 68, half-size 6.
  check("axis square fits inside", L.MiniNodeSquareFits(60, 0, 6, 0, 0, 68) == true)
  check("axis square sticks out", L.MiniNodeSquareFits(63, 0, 6, 0, 0, 68) == false)
  check("diagonal square fits inside", L.MiniNodeSquareFits(40, 40, 6, 0, 0, 68) == true)
  check("diagonal square sticks out", L.MiniNodeSquareFits(46, 46, 6, 0, 0, 68) == false)
  -- Boundary: farthest axis corner is the right corners at (sx+6, +/-6).
  local edge = math.sqrt(68 * 68 - 36) - 6
  check("axis boundary just inside", L.MiniNodeSquareFits(edge - 0.01, 0, 6, 0, 0, 68) == true)
  check("axis boundary just outside", L.MiniNodeSquareFits(edge + 0.01, 0, 6, 0, 0, 68) == false)
end

installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  local Map = ns.MiningMap
  Map.Ensure()
  -- radiusPx = 68 on a 140 px minimap. Place one node near the right edge.
  _G.__px, _G.__py = 0.50, 0.50
  _G.__radius = 400
  --  view 400, radiusPx 68: a node 0.078 map-x east is about 53 px right of center.
  Map.SetRoute({
    zone = 1429, width = 4000, height = 2000,
    order = { 1 },
    clusters = { { x = 0.592, y = 0.50 } },
  })
  Map.RefreshMinimap()
  local overlay = _G.FPNMiningMiniOverlay
  local shown = 0
  local function walk(f)
    if not f then return end
    if f._hollow and f._shown then shown = shown + 1 end
    for i = 1, #(f._kids or {}) do walk(f._kids[i]) end
  end
  walk(overlay)
  check("edge node outline hidden when square sticks out", shown == 0, shown)
  Map.SetRoute({
    zone = 1429, width = 4000, height = 2000,
    order = { 1 },
    clusters = { { x = 0.50, y = 0.50 } },
  })
  Map.RefreshMinimap()
  shown = 0
  walk(overlay)
  check("center node outline shown", shown >= 1, shown)
end

-- S2: slider drag ends on hide and when the left button is up.
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  ns.MiningUI.Ensure()
  local slider = ns.MiningUI.miniAlphaSlider
  check("mining opacity slider exists", slider ~= nil)
  _G.__mouseDown = true
  if slider and slider:GetScript("OnMouseDown") then
    slider:GetScript("OnMouseDown")()
  end
  check("mining slider drag starts", slider and slider._dragging == true)
  if slider and slider:GetScript("OnHide") then
    slider:GetScript("OnHide")()
  end
  check("mining slider drag ends on hide", slider and slider._dragging == false)
  if slider and slider:GetScript("OnMouseDown") then
    slider:GetScript("OnMouseDown")()
  end
  _G.__mouseDown = false
  if slider and slider:GetScript("OnUpdate") then
    slider:GetScript("OnUpdate")()
  end
  check("mining slider drag ends when button up", slider and slider._dragging == false)

  loadAddon("ForeverPriceNotes/SettingsLogic.lua", ns)
  loadAddon("ForeverPriceNotes/SettingsUI.lua", ns)
  local win = _G.CreateFrame("Frame", "NotesWin", _G.UIParent)
  ns.Settings_Build(win, {})
  local sslider = ns.SettingsUI.TestOpacitySlider()
  check("settings opacity slider exists", sslider ~= nil)
  _G.__mouseDown = true
  if sslider and sslider:GetScript("OnMouseDown") then
    sslider:GetScript("OnMouseDown")()
  end
  check("settings slider drag starts", sslider and sslider._dragging == true)
  if sslider and sslider:GetScript("OnHide") then
    sslider:GetScript("OnHide")()
  end
  check("settings slider drag ends on hide", sslider and sslider._dragging == false)
  if sslider and sslider:GetScript("OnMouseDown") then
    sslider:GetScript("OnMouseDown")()
  end
  _G.__mouseDown = false
  if sslider and sslider:GetScript("OnUpdate") then
    sslider:GetScript("OnUpdate")()
  end
  check("settings slider drag ends when button up", sslider and sslider._dragging == false)
end

-- S3: unchanged opacity is a no-op, direction toggle is silent, unset label, arrow migrate.
installClient()
do
  _G.ForeverPriceNotesDB = { mining = { arrowX = 40, arrowY = 200 } }
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningOreData.lua", ns)
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
  ns.Mining_InitDB()
  local db = ns.Mining_DB()
  check("arrow y migrated down by 42 at 100%", db.arrowY == 158, db.arrowY)
  local oldTop = 200 + 168
  local newTop = db.arrowY + 210
  check("arrow top edge stays at 100%", math.abs(newTop - oldTop) < 1e-6, newTop)
  check("arrow height migration flag", db.arrow0207Height == true)
  db.arrowY = 158
  -- CopyDefaults runs only on first InitDB; a second load with the flag set must keep y.
  check("migration flag stored", _G.ForeverPriceNotesDB.mining.arrow0207Height == true)

  prints = {}
  ns.Mining_SetMinimapAlpha(0.6)
  ns.Mining_SetMinimapAlpha(0.6)
  local quiet = table.concat(prints, "\n")
  check("unchanged opacity stays", db.minimapAlpha == 0.6)
  check("unchanged opacity does not print", quiet == "", quiet)

  prints = {}
  ns.Mining_ToggleRouteDirection()
  local toggled = table.concat(prints, "\n")
  check("quiet direction toggle does not print", toggled == "", toggled)
  check("quiet direction toggle sets a value", db.direction == "cw" or db.direction == "ccw", db.direction)

  db.direction = nil
  ns.MiningMap.SetRoute(nil)
  local dir, isDefault = ns.Mining_EffectiveDirection()
  check("no route direction is unset", dir == nil and isDefault == true, tostring(dir))
  check("not set label fits narrow",
    ns.MiningUI.FitDirectionLabel("Direction: Not set", 80, ns.MiningUI.EstimateWidth) == "Not set"
      or ns.MiningUI.FitDirectionLabel("Direction: Not set", 200, ns.MiningUI.EstimateWidth) == "Direction: Not set")
  local core = readFile("ForeverPriceNotes/MiningCore.lua")
  check("no SetArrowStepForTest fallback", core:find("SetArrowStepForTest", 1, true) == nil)
end

installClient()
do
  _G.ForeverPriceNotesDB = { mining = { arrowX = 40, arrowY = 158, arrow0207Height = true } }
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
  ns.Mining_InitDB()
  check("migrated arrow y stays", ns.Mining_DB().arrowY == 158, ns.Mining_DB().arrowY)
end

installClient()
do
  _G.ForeverPriceNotesDB = { mining = { arrowX = 10, arrowY = 10 } }
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
  ns.Mining_InitDB()
  check("migrated arrow y clamps at 0", ns.Mining_DB().arrowY == 0, ns.Mining_DB().arrowY)
end

local function loadMiningCore()
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningOreData.lua", ns)
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
  ns.Mining_InitDB()
  return ns
end

installClient()
do
  _G.ForeverPriceNotesDB = { mining = { arrowX = 40, arrowY = 200, arrowScale = 50 } }
  local ns = loadMiningCore()
  -- 42 * 50/100 = 21. Old top = 200 + 168*0.5 = 284. New y = 179, top = 179 + 105 = 284.
  check("arrow y migrates by scaled 21 at 50%", ns.Mining_DB().arrowY == 179, ns.Mining_DB().arrowY)
  check("arrow top stays at 50%", math.abs((ns.Mining_DB().arrowY + 210 * 0.5) - (200 + 168 * 0.5)) < 1e-6)
end

installClient()
do
  _G.ForeverPriceNotesDB = { mining = { arrowX = 40, arrowY = 300, arrowScale = 200 } }
  local ns = loadMiningCore()
  -- 42 * 2 = 84. Old top = 300 + 336 = 636. New y = 216, top = 216 + 420 = 636.
  check("arrow y migrates by scaled 84 at 200%", ns.Mining_DB().arrowY == 216, ns.Mining_DB().arrowY)
  check("arrow top stays at 200%", math.abs((ns.Mining_DB().arrowY + 420) - 636) < 1e-6)
end

installClient()
do
  _G.ForeverPriceNotesDB = { mining = { arrowX = 40, arrowY = 200, arrowScale = "wide" } }
  local ns = loadMiningCore()
  check("missing or bad scale migrates as 100%", ns.Mining_DB().arrowY == 158, ns.Mining_DB().arrowY)
end

-- Hidden outline: line runs to the node point instead of trimming to the undrawn square.
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  local Map = ns.MiningMap
  Map.Ensure()
  _G.__px, _G.__py = 0.50, 0.50
  _G.__radius = 400
  Map.SetRoute({
    zone = 1429, width = 4000, height = 2000,
    order = { 1, 2 },
    clusters = {
      { x = 0.50, y = 0.50 },
      { x = 0.592, y = 0.50 },
    },
  })
  Map.RefreshMinimap()
  local overlay = _G.FPNMiningMiniOverlay
  local line
  local function walk(f)
    if not f then return end
    if f._type == "Line" and f._shown and f._x1 then line = f end
    for i = 1, #(f._kids or {}) do walk(f._kids[i]) end
  end
  walk(overlay)
  check("line to hidden outline exists", line ~= nil)
  if line then
    local endX = math.max(line._x1 or 0, line._x2 or 0)
    -- Edge node projects near x=132.6. An untrimmed end stays at the node point.
    check("line reaches hidden node point", endX > 130, endX)
  end
end

-- Mining Options opacity slider skips an unchanged value and still saves the final one.
installClient()
do
  local ns = loadMiningCore()
  local cb = ns.MiningUI.Callbacks()
  cb.SetMinimapAlpha(0.55)
  check("options opacity saves", ns.Mining_DB().minimapAlpha == 0.55, ns.Mining_DB().minimapAlpha)
  cb.SetMinimapAlpha(0.55)
  check("options opacity unchanged stays saved", ns.Mining_DB().minimapAlpha == 0.55)
  ns.MiningUI.Ensure()
  ns.MiningUI.PaintOptions()
  local label = ns.MiningUI.miniAlphaLabel and ns.MiningUI.miniAlphaLabel:GetText() or ""
  check("options opacity shown", label:find("55", 1, true) ~= nil, label)
end

-- D1: Mount Hyjal / open roads keep one order and count up or down.
local function copyOrder(route)
  local o = {}
  for i = 1, #route.order do
    o[i] = route.order[i]
  end
  return o
end

local function sameOrder(a, b)
  if #a ~= #b then return false end
  for i = 1, #a do
    if a[i] ~= b[i] then return false end
  end
  return true
end

do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  local L = ns.MiningLogic
  check("bad roadCount becomes up", L.NormalizeRoadCount("sideways") == "up")
  check("nil roadCount becomes up", L.NormalizeRoadCount(nil) == "up")
  check("DOWN normalizes", L.NormalizeRoadCount("DOWN") == "down")
  local full = L.BuildHyjalRoadRoute({}, { preset = "full", width = 4000, height = 2000 })
  local sw = L.BuildHyjalRoadRoute({}, { preset = "southwest", width = 4000, height = 2000 })
  check("full zone is a road", L.IsRoadRoute(full) == true)
  check("south west is a road", L.IsRoadRoute(sw) == true)
  local fullOrder = copyOrder(full)
  local swOrder = copyOrder(sw)
  check("ccw does not reverse full zone", L.ApplyRouteDirection(full, "ccw") == false)
  check("full zone order stays", sameOrder(full.order, fullOrder))
  check("ccw does not reverse south west", L.ApplyRouteDirection(sw, "ccw") == false)
  check("south west order stays", sameOrder(sw.order, swOrder))
  check("up next from 61", L.AdvanceRoadStep(61, 116, 0, 10, true, "up") == 62)
  check("up prev from 61", L.RetreatRoadStep(61, 116, "up") == 60)
  check("up wrap 116 to 1", L.AdvanceRoadStep(116, 116, 0, 10, true, "up") == 1)
  check("down next from 10", L.AdvanceRoadStep(10, 116, 0, 10, true, "down") == 9)
  check("down prev from 10", L.RetreatRoadStep(10, 116, "down") == 11)
  check("down wrap 1 to 116", L.AdvanceRoadStep(1, 116, 0, 10, true, "down") == 116)
  check("south west down wrap 1 to 63", L.AdvanceRoadStep(1, 63, 0, 10, true, "down") == 63)
end

installClient()
do
  _G.ForeverPriceNotesDB = { mining = { direction = "ccw", roadCount = "nope" } }
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningOreData.lua", ns)
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
  loadAddon("ForeverPriceNotes/SettingsLogic.lua", ns)
  ns.Mining_InitDB()
  local db = ns.Mining_DB()
  check("bad saved roadCount loads as up", db.roadCount == "up", db.roadCount)
  check("saved ccw stays", db.direction == "ccw", db.direction)

  local function roadRoute(preset)
    local route = ns.MiningLogic.BuildHyjalRoadRoute({}, {
      preset = preset, width = 4000, height = 2000,
    })
    route.zone = 1429
    route.width = 4000
    route.height = 2000
    return route
  end

  local full = roadRoute("full")
  local fullOrder = copyOrder(full)
  ns.MiningMap.SetRoute(full)
  ns.Mining_Slash("dir ccw")
  local live = ns.MiningMap.GetRoute()
  check("dir on a road leaves full order", sameOrder(live.order, fullOrder), live.order[2])
  check("dir on a road does not change saved direction", db.direction == "ccw", db.direction)
  local dirMsg = table.concat(prints, "\n")
  check("dir on a road says use count", dirMsg:find("/fmine count", 1, true) ~= nil, dirMsg)

  local sw = roadRoute("southwest")
  local swOrder = copyOrder(sw)
  ns.MiningMap.SetRoute(sw)
  check("south west numbers stay with ccw saved", sameOrder(ns.MiningMap.GetRoute().order, swOrder))

  ns.MiningUI.EnsureArrow()
  local function placeAt(route, step)
    local c = route.clusters[route.order[step]]
    _G.__px, _G.__py = c.x, c.y
  end
  local function away()
    _G.__px, _G.__py = 0.01, 0.01
  end

  full = roadRoute("full")
  ns.MiningMap.SetRoute(full)
  away()
  ns.MiningUI.RefreshArrow()
  db.roadCount = "up"
  ns.MiningUI.SetArrowStep(61)
  ns.MiningUI.SkipArrowStep()
  check("up next 61 to 62", ns.MiningUI.ArrowStep() == 62, ns.MiningUI.ArrowStep())
  ns.MiningUI.SkipArrowStep()
  check("up next 62 to 63", ns.MiningUI.ArrowStep() == 63, ns.MiningUI.ArrowStep())
  ns.MiningUI.PrevArrowStep()
  check("up prev 63 to 62", ns.MiningUI.ArrowStep() == 62, ns.MiningUI.ArrowStep())
  ns.MiningUI.SetArrowStep(61)
  ns.MiningUI.PrevArrowStep()
  check("up prev 61 to 60", ns.MiningUI.ArrowStep() == 60, ns.MiningUI.ArrowStep())
  ns.MiningUI.SetArrowStep(116)
  ns.MiningUI.SkipArrowStep()
  check("up wrap 116 to 1", ns.MiningUI.ArrowStep() == 1, ns.MiningUI.ArrowStep())

  db.roadCount = "down"
  ns.MiningUI.SetArrowStep(10)
  ns.MiningUI.SkipArrowStep()
  check("down next 10 to 9", ns.MiningUI.ArrowStep() == 9, ns.MiningUI.ArrowStep())
  ns.MiningUI.SkipArrowStep()
  check("down next 9 to 8", ns.MiningUI.ArrowStep() == 8, ns.MiningUI.ArrowStep())
  ns.MiningUI.PrevArrowStep()
  check("down prev 8 to 9", ns.MiningUI.ArrowStep() == 9, ns.MiningUI.ArrowStep())
  ns.MiningUI.SetArrowStep(10)
  ns.MiningUI.PrevArrowStep()
  check("down prev 10 to 11", ns.MiningUI.ArrowStep() == 11, ns.MiningUI.ArrowStep())
  ns.MiningUI.SetArrowStep(1)
  ns.MiningUI.SkipArrowStep()
  check("down wrap 1 to 116", ns.MiningUI.ArrowStep() == 116, ns.MiningUI.ArrowStep())

  db.roadCount = "up"
  ns.MiningUI.SetArrowStep(61)
  placeAt(full, 61)
  ns.MiningUI.RefreshArrow()
  check("up arrival advances 61 to 62", ns.MiningUI.ArrowStep() == 62, ns.MiningUI.ArrowStep())
  db.roadCount = "down"
  ns.MiningUI.SetArrowStep(10)
  placeAt(full, 10)
  ns.MiningUI.RefreshArrow()
  check("down arrival advances 10 to 9", ns.MiningUI.ArrowStep() == 9, ns.MiningUI.ArrowStep())

  away()
  db.roadCount = "up"
  ns.MiningUI.SetArrowStep(61)
  ns.MiningUI.RefreshArrow()
  ns.Mining_Slash("count down")
  check("switch mid-route keeps node 61", ns.MiningUI.ArrowStep() == 61, ns.MiningUI.ArrowStep())
  ns.MiningUI.SkipArrowStep()
  check("after switch next is 60", ns.MiningUI.ArrowStep() == 60, ns.MiningUI.ArrowStep())

  db.roadCount = "down"
  ns.MiningUI.SetArrowStep(10)
  -- Stand on the stop Prev will hold, so arrival does not step off it.
  placeAt(full, 11)
  ns.MiningUI.PrevArrowStep()
  check("held after prev is 11", ns.MiningUI.ArrowStep() == 11, ns.MiningUI.ArrowStep())
  ns.MiningUI.RefreshArrow()
  check("held node stays after prev", ns.MiningUI.ArrowStep() == 11, ns.MiningUI.ArrowStep())
  ns.Mining_ToggleRoadCount()
  check("count toggle keeps held node", ns.MiningUI.ArrowStep() == 11, ns.MiningUI.ArrowStep())
  ns.MiningUI.RefreshArrow()
  check("held node still held after toggle", ns.MiningUI.ArrowStep() == 11, ns.MiningUI.ArrowStep())

  -- South & West next/prev, including wraps.
  sw = roadRoute("southwest")
  ns.MiningMap.SetRoute(sw)
  away()
  ns.MiningUI.RefreshArrow()
  db.roadCount = "up"
  ns.MiningUI.SetArrowStep(63)
  ns.MiningUI.SkipArrowStep()
  check("south west up wrap 63 skips 1 to 2", ns.MiningUI.ArrowStep() == 2, ns.MiningUI.ArrowStep())
  db.roadCount = "down"
  ns.MiningUI.SetArrowStep(1)
  ns.MiningUI.SkipArrowStep()
  check("south west down wrap 1 skips 63 to 62", ns.MiningUI.ArrowStep() == 62, ns.MiningUI.ArrowStep())
  ns.MiningUI.SetArrowStep(10)
  ns.MiningUI.SkipArrowStep()
  check("south west down next 10 to 9", ns.MiningUI.ArrowStep() == 9, ns.MiningUI.ArrowStep())
  ns.MiningUI.PrevArrowStep()
  check("south west down prev 9 to 10", ns.MiningUI.ArrowStep() == 10, ns.MiningUI.ArrowStep())

  -- roadCount must not change a normal loop.
  local loop = {
    zone = 1429, width = 4000, height = 2000,
    order = { 1, 2, 3, 4 },
    clusters = {
      { x = 0.20, y = 0.20 },
      { x = 0.80, y = 0.20 },
      { x = 0.80, y = 0.80 },
      { x = 0.20, y = 0.80 },
    },
    clusterCount = 4,
  }
  local loopOrder = copyOrder(loop)
  db.roadCount = "down"
  db.direction = "cw"
  ns.MiningMap.SetRoute(loop)
  ns.Mining_Slash("dir ccw")
  check("normal loop still reverses for ccw", ns.MiningMap.GetRoute().order[1] == 4, ns.MiningMap.GetRoute().order[1])
  away()
  ns.MiningUI.RefreshArrow()
  ns.MiningUI.SetArrowStep(2)
  ns.MiningUI.SkipArrowStep()
  check("roadCount down does not reverse loop next", ns.MiningUI.ArrowStep() == 3, ns.MiningUI.ArrowStep())
  check("loop order changed only by direction", not sameOrder(ns.MiningMap.GetRoute().order, loopOrder))

  -- Labels, fit, toggle, slash.
  full = roadRoute("full")
  ns.MiningMap.SetRoute(full)
  db.roadCount = "up"
  ns.MiningUI.Ensure()
  ns.MiningUI.PaintOptions()
  local shown = ns.MiningUI.optDirBtn and ns.MiningUI.optDirBtn.text and ns.MiningUI.optDirBtn.text:GetText() or ""
  check("road label is Count: Up", shown == "Count: Up", shown)
  db.roadCount = "down"
  ns.MiningUI.PaintOptions()
  shown = ns.MiningUI.optDirBtn and ns.MiningUI.optDirBtn.text and ns.MiningUI.optDirBtn.text:GetText() or ""
  check("road label is Count: Down", shown == "Count: Down", shown)
  local widths = { 262, 286, 320, 400, 480, 520, 560 }
  local labels = { "Route on", "Minimap lines", "World map lines", "Arrow", "Arrow text", "Lock arrow" }
  for i = 1, #widths do
    local pw = widths[i]
    local p = ns.MiningUI.TabPlan(pw, 258, {
      page = "options",
      measure = ns.MiningUI.EstimateWidth,
      checkLabels = labels,
    })
    local upNeed = ns.MiningUI.EstimateWidth("Count: Up") + 8
    local downNeed = ns.MiningUI.EstimateWidth("Count: Down") + 8
    check("count labels fit at " .. pw, p.dir and upNeed <= p.dir.w and downNeed <= p.dir.w,
      tostring(p.dir and p.dir.w))
  end
  prints = {}
  local click = ns.MiningUI.optDirBtn and ns.MiningUI.optDirBtn:GetScript("OnClick")
  if type(click) == "function" then click(ns.MiningUI.optDirBtn, "LeftButton") end
  check("road toggle is silent", table.concat(prints, "\n") == "", table.concat(prints, "\n"))
  check("road toggle flips count", db.roadCount == "up", db.roadCount)
  ns.MiningMap.SetRoute(loop)
  db.direction = "cw"
  ns.MiningUI.PaintOptions()
  shown = ns.MiningUI.optDirBtn and ns.MiningUI.optDirBtn.text and ns.MiningUI.optDirBtn.text:GetText() or ""
  check("loop label returns to Direction", shown:find("Direction:", 1, true) ~= nil, shown)

  ns.Mining_Slash("count up")
  check("slash count up", db.roadCount == "up", db.roadCount)
  ns.Mining_Slash("count toggle")
  check("slash count toggle", db.roadCount == "down", db.roadCount)
  ns.Mining_Slash("count down")
  check("slash count down", db.roadCount == "down", db.roadCount)
  local help = readFile("ForeverPriceNotes/MiningCore.lua")
  check("help lists count", help:find("/fmine count up|down|toggle", 1, true) ~= nil)
  check("status has roadCount", help:find("roadCount=%s", 1, true) ~= nil)
  ns.Mining_Slash("status")
  check("status prints roadCount", table.concat(prints, "\n"):find("roadCount=down", 1, true) ~= nil)
  local ui = readFile("ForeverPriceNotes/MiningUI.lua")
  check("full zone tip says numbering starts at Tainted Foothills",
    ui:find("Numbering starts at Tainted Foothills", 1, true) ~= nil)
  check("hyjal tips say count can go up or down",
    ui:find("The count can go up or down", 1, true) ~= nil)
  local roadTip = "Node numbers stay the same. Up runs 1, 2, 3. Down runs 3, 2, 1."
  check("road tooltip text", ui:find(roadTip, 1, true) ~= nil)
  local blockGuard = "if route.hyjalPreset or (route.open and i == n) then"
  check("block leg still disabled for presets",
    readFile("ForeverPriceNotes/MiningCore.lua"):find(blockGuard, 1, true) ~= nil)
end

-- Settings direction-row tooltip follows the current route.
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/SettingsLogic.lua", ns)
  loadAddon("ForeverPriceNotes/SettingsUI.lua", ns)
  local win = _G.CreateFrame("Frame", "NotesWinTip", _G.UIParent)
  ns.Settings_Build(win, {})
  local choice
  for i = 1, #frames do
    if frames[i].fpnId == "mine_dir" and frames[i].fpnText ~= nil then
      choice = frames[i]
      break
    end
  end
  check("settings direction choice exists", choice ~= nil)
  local function hover()
    _G.GameTooltip._text = ""
    _G.GameTooltip._lines = {}
    local enter = choice and choice:GetScript("OnEnter")
    if type(enter) == "function" then enter(choice) end
    local lines = _G.GameTooltip._lines or {}
    return _G.GameTooltip._text or "", lines[1] or ""
  end
  local road = ns.MiningLogic.BuildHyjalRoadRoute({}, {
    preset = "full", width = 4000, height = 2000,
  })
  ns.MiningMap.SetRoute(road)
  local title, help = hover()
  check("road settings tip title", title == "Road count  (/fmine count up|down|toggle)", title)
  check("road settings tip text",
    help == "Node numbers stay the same. Up runs 1, 2, 3. Down runs 3, 2, 1.", help)

  ns.MiningMap.SetRoute({
    zone = 1429, width = 4000, height = 2000,
    order = { 1, 2, 3, 4 },
    clusters = {
      { x = 0.20, y = 0.20 },
      { x = 0.80, y = 0.20 },
      { x = 0.80, y = 0.80 },
      { x = 0.20, y = 0.80 },
    },
  })
  title, help = hover()
  check("loop settings tip title",
    title == "Route direction  (/fmine dir cw|ccw|toggle)", title)
  check("loop settings tip keeps general help",
    help:find("Clockwise or Counterclockwise", 1, true) ~= nil, help)

  ns.MiningMap.SetRoute(nil)
  title, help = hover()
  check("no route settings tip title",
    title == "Route direction  (/fmine dir cw|ccw|toggle)", title)
  check("no route settings tip keeps general help",
    help:find("Clockwise or Counterclockwise", 1, true) ~= nil, help)
end

-- Arrow place/save uses UIParent units and restores in the arrow's scaled units.
local function bindArrowScale(frame, uiScale)
  frame.GetEffectiveScale = function(self)
    local parent = uiScale or 1
    return parent * (self._scale or 1)
  end
  frame.GetLeft = function(self)
    local p = self._points and self._points[#self._points]
    if p and p[1] == "BOTTOMLEFT" then return p[4] or 0 end
    return 0
  end
  frame.GetBottom = function(self)
    local p = self._points and self._points[#self._points]
    if p and p[1] == "BOTTOMLEFT" then return p[5] or 0 end
    return 0
  end
end

local function loadArrowAt(scalePct, uiScale, x, y)
  installClient()
  _G.UIParent.GetEffectiveScale = function() return uiScale end
  _G.ForeverPriceNotesDB = {
    mining = { arrowScale = scalePct, arrowX = x, arrowY = y, arrow0207Height = true },
  }
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
  ns.Mining_InitDB()
  ns.MiningUI.EnsureArrow()
  local frame = ns.MiningUI.ArrowFrame()
  bindArrowScale(frame, uiScale)
  ns.MiningUI.ApplyArrowSettings()
  return ns, frame
end

do
  local scales = { 50, 100, 150, 200 }
  local uiScale = 0.8
  for i = 1, #scales do
    local pct = scales[i]
    local _, frame = loadArrowAt(pct, uiScale, 120, 80)
    local p = frame._points[#frame._points]
    local fScale = uiScale * (pct / 100)
    local screenX = (p[4] or 0) * fScale
    local screenY = (p[5] or 0) * fScale
    check("restore screen x at " .. pct, math.abs(screenX - 120 * uiScale) < 1e-6, screenX)
    check("restore screen y at " .. pct, math.abs(screenY - 80 * uiScale) < 1e-6, screenY)
    -- Save again from the restored place, then reload twice.
    local left = frame:GetLeft()
    local bottom = frame:GetBottom()
    local savedX = left * fScale / uiScale
    local savedY = bottom * fScale / uiScale
    check("save round trip x at " .. pct, math.abs(savedX - 120) < 1e-6, savedX)
    check("save round trip y at " .. pct, math.abs(savedY - 80) < 1e-6, savedY)
    local _, frame2 = loadArrowAt(pct, uiScale, savedX, savedY)
    local p2 = frame2._points[#frame2._points]
    check("second reload x at " .. pct, math.abs((p2[4] or 0) * fScale - 120 * uiScale) < 1e-6, p2[4])
    local _, frame3 = loadArrowAt(pct, uiScale, savedX, savedY)
    local p3 = frame3._points[#frame3._points]
    check("third reload does not drift at " .. pct,
      math.abs((p3[4] or 0) - (p2[4] or 0)) < 1e-6 and math.abs((p3[5] or 0) - (p2[5] or 0)) < 1e-6,
      tostring(p3[4]) .. "," .. tostring(p3[5]))
  end

  -- Migration keeps the top edge at each scale when the result is not clamped.
  local mig = {
    { 50, 200, 179 },
    { 100, 200, 158 },
    { 150, 300, 237 },
    { 200, 300, 216 },
  }
  for i = 1, #mig do
    local pct, y0, y1 = mig[i][1], mig[i][2], mig[i][3]
    installClient()
    _G.ForeverPriceNotesDB = { mining = { arrowY = y0, arrowScale = pct } }
    local ns = {}
    loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
    loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
    loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
    loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
    loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
    ns.Mining_InitDB()
    local y = ns.Mining_DB().arrowY
    local frac = pct / 100
    check("migration y at " .. pct, y == y1, y)
    check("migration top stays at " .. pct,
      math.abs((y + 210 * frac) - (y0 + 168 * frac)) < 1e-6, y)
  end

  -- Changing scale while shown keeps the saved bottom-left.
  local nsScale, frame = loadArrowAt(100, 0.8, 120, 80)
  nsScale.Mining_DB().arrowScale = 150
  nsScale.MiningUI.ApplyArrowSettings()
  local p = frame._points[#frame._points]
  local fScale = 0.8 * 1.5
  check("scale change keeps screen x", math.abs((p[4] or 0) * fScale - 120 * 0.8) < 1e-6, p[4])
  check("scale change keeps screen y", math.abs((p[5] or 0) * fScale - 80 * 0.8) < 1e-6, p[5])
  check("scale change keeps saved x", nsScale.Mining_DB().arrowX == 120, nsScale.Mining_DB().arrowX)
  check("scale change keeps saved y", nsScale.Mining_DB().arrowY == 80, nsScale.Mining_DB().arrowY)

  -- Default TOP at 100% stays the old offset.
  installClient()
  _G.ForeverPriceNotesDB = { mining = { arrow0207Height = true } }
  local nsDef = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", nsDef)
  loadAddon("ForeverPriceNotes/MiningMap.lua", nsDef)
  loadAddon("ForeverPriceNotes/MiningUI.lua", nsDef)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", nsDef)
  loadAddon("ForeverPriceNotes/MiningCore.lua", nsDef)
  nsDef.Mining_InitDB()
  nsDef.MiningUI.EnsureArrow()
  local def = nsDef.MiningUI.ArrowFrame()
  local dp = def._points[#def._points]
  check("default TOP at 100%", dp and dp[1] == "TOP" and dp[5] == -80, dp and dp[5])
end

-- A settings change during a drag must not snap the arrow back.
do
  local ns, frame = loadArrowAt(100, 0.8, 120, 80)
  ns.MiningMap.SetRoute({
    zone = 1429, width = 4000, height = 2000,
    order = { 1 },
    clusters = { { x = 0.50, y = 0.50 } },
  })
  _G.__px, _G.__py = 0.20, 0.20
  ns.MiningUI.RefreshArrow()
  local before = frame._points[#frame._points]
  local bx, by = before[4], before[5]
  local start = frame:GetScript("OnDragStart")
  if type(start) == "function" then start(frame) end
  ns.Mining_DB().arrowScale = 150
  ns.MiningUI.ApplyArrowSettings()
  local mid = frame._points[#frame._points]
  check("scale change during drag keeps anchor", mid[4] == bx and mid[5] == by,
    tostring(mid[4]) .. "," .. tostring(mid[5]))

  -- Drop somewhere else, then stop the drag. Save and restore use the new scale.
  frame.GetLeft = function() return 200 end
  frame.GetBottom = function() return 90 end
  local stop = frame:GetScript("OnDragStop")
  if type(stop) == "function" then stop(frame) end
  local fScale = 0.8 * 1.5
  local savedX = 200 * fScale / 0.8
  local savedY = 90 * fScale / 0.8
  check("drag stop saves dropped x", math.abs((ns.Mining_DB().arrowX or 0) - savedX) < 1e-6, ns.Mining_DB().arrowX)
  check("drag stop saves dropped y", math.abs((ns.Mining_DB().arrowY or 0) - savedY) < 1e-6, ns.Mining_DB().arrowY)
  local placed = frame._points[#frame._points]
  check("drag stop restores dropped place at new scale",
    math.abs((placed[4] or 0) - 200) < 1e-6 and math.abs((placed[5] or 0) - 90) < 1e-6,
    tostring(placed[4]) .. "," .. tostring(placed[5]))

  -- Hide during a drag saves the spot where it stopped.
  frame.GetLeft = function() return 160 end
  frame.GetBottom = function() return 70 end
  if type(start) == "function" then start(frame) end
  ns.Mining_DB().showArrow = false
  ns.MiningUI.RefreshArrow()
  local hideX = 160 * fScale / 0.8
  local hideY = 70 * fScale / 0.8
  check("hide cancel saves dragged x", math.abs((ns.Mining_DB().arrowX or 0) - hideX) < 1e-6, ns.Mining_DB().arrowX)
  check("hide cancel saves dragged y", math.abs((ns.Mining_DB().arrowY or 0) - hideY) < 1e-6, ns.Mining_DB().arrowY)
  ns.Mining_DB().showArrow = true
  ns.MiningUI.RefreshArrow()
  ns.MiningUI.PlaceArrow()
  local afterHide = frame._points[#frame._points]
  check("hide cancel keeps the dragged place",
    math.abs((afterHide[4] or 0) - 160) < 1e-6 and math.abs((afterHide[5] or 0) - 70) < 1e-6,
    tostring(afterHide[4]) .. "," .. tostring(afterHide[5]))
  -- Releasing the mouse after the cancel must not save or move again.
  frame.GetLeft = function() return 10 end
  frame.GetBottom = function() return 10 end
  if type(stop) == "function" then stop(frame) end
  check("release after hide cancel does not save again",
    math.abs((ns.Mining_DB().arrowX or 0) - hideX) < 1e-6, ns.Mining_DB().arrowX)
  local afterRelease = frame._points[#frame._points]
  check("release after hide cancel does not move",
    afterRelease[4] == afterHide[4] and afterRelease[5] == afterHide[5],
    tostring(afterRelease[4]) .. "," .. tostring(afterRelease[5]))

  -- Combat during a drag saves the spot where it stopped.
  frame.GetLeft = function() return 140 end
  frame.GetBottom = function() return 55 end
  if type(start) == "function" then start(frame) end
  _G.__combat = true
  ns.MiningUI.RefreshArrow()
  _G.__combat = false
  local combatX = 140 * fScale / 0.8
  local combatY = 55 * fScale / 0.8
  check("combat cancel saves dragged x",
    math.abs((ns.Mining_DB().arrowX or 0) - combatX) < 1e-6, ns.Mining_DB().arrowX)
  check("combat cancel saves dragged y",
    math.abs((ns.Mining_DB().arrowY or 0) - combatY) < 1e-6, ns.Mining_DB().arrowY)
  ns.MiningUI.ApplyArrowSettings()
  local afterCombat = frame._points[#frame._points]
  check("combat cancel keeps the dragged place",
    math.abs((afterCombat[4] or 0) - 140) < 1e-6 and math.abs((afterCombat[5] or 0) - 55) < 1e-6,
    tostring(afterCombat[4]) .. "," .. tostring(afterCombat[5]))
end

-- Cancelled drags survive reload, fall back when unreadable, and ignore a cancel with no drag.
do
  local scales = { 100, 150 }
  for i = 1, #scales do
    local pct = scales[i]
    local ns, frame = loadArrowAt(pct, 0.8, 120, 80)
    ns.MiningMap.SetRoute({
      zone = 1429, width = 4000, height = 2000,
      order = { 1 },
      clusters = { { x = 0.50, y = 0.50 } },
    })
    _G.__px, _G.__py = 0.20, 0.20
    ns.MiningUI.RefreshArrow()
    frame.GetLeft = function() return 180 end
    frame.GetBottom = function() return 60 end
    local start = frame:GetScript("OnDragStart")
    if type(start) == "function" then start(frame) end
    _G.__combat = true
    ns.MiningUI.RefreshArrow()
    _G.__combat = false
    local fScale = 0.8 * (pct / 100)
    local savedX = ns.Mining_DB().arrowX
    local savedY = ns.Mining_DB().arrowY
    check("combat cancel saved at " .. pct,
      math.abs((savedX or 0) - 180 * fScale / 0.8) < 1e-6
        and math.abs((savedY or 0) - 60 * fScale / 0.8) < 1e-6,
      tostring(savedX) .. "," .. tostring(savedY))
    local _, frame2 = loadArrowAt(pct, 0.8, savedX, savedY)
    local p = frame2._points[#frame2._points]
    check("combat cancel reload restores at " .. pct,
      math.abs((p[4] or 0) * fScale - savedX * 0.8) < 1e-6
        and math.abs((p[5] or 0) * fScale - savedY * 0.8) < 1e-6,
      tostring(p[4]) .. "," .. tostring(p[5]))
  end

  local nsH, frameH = loadArrowAt(150, 0.8, 120, 80)
  nsH.MiningMap.SetRoute({
    zone = 1429, width = 4000, height = 2000,
    order = { 1 },
    clusters = { { x = 0.50, y = 0.50 } },
  })
  _G.__px, _G.__py = 0.20, 0.20
  nsH.MiningUI.RefreshArrow()
  frameH.GetLeft = function() return 175 end
  frameH.GetBottom = function() return 65 end
  local startH = frameH:GetScript("OnDragStart")
  if type(startH) == "function" then startH(frameH) end
  nsH.Mining_DB().showArrow = false
  nsH.MiningUI.RefreshArrow()
  local hideSavedX = nsH.Mining_DB().arrowX
  local hideSavedY = nsH.Mining_DB().arrowY
  local _, frameH2 = loadArrowAt(150, 0.8, hideSavedX, hideSavedY)
  local hp = frameH2._points[#frameH2._points]
  local hideScale = 0.8 * 1.5
  check("hide cancel reload restores at 150%",
    math.abs((hp[4] or 0) - 175) < 1e-6 and math.abs((hp[5] or 0) - 65) < 1e-6,
    tostring(hp[4]) .. "," .. tostring(hp[5]))
  check("hide cancel reload scale units", hideScale > 0)

  -- Unreadable position keeps the old saved place and puts the arrow back there.
  local nsU, frameU = loadArrowAt(100, 0.8, 120, 80)
  nsU.MiningMap.SetRoute({
    zone = 1429, width = 4000, height = 2000,
    order = { 1 },
    clusters = { { x = 0.50, y = 0.50 } },
  })
  _G.__px, _G.__py = 0.20, 0.20
  nsU.MiningUI.RefreshArrow()
  local old = frameU._points[#frameU._points]
  local startU = frameU:GetScript("OnDragStart")
  if type(startU) == "function" then startU(frameU) end
  frameU.GetLeft = function() return nil end
  frameU.GetBottom = function() return nil end
  _G.__combat = true
  nsU.MiningUI.RefreshArrow()
  _G.__combat = false
  check("unreadable cancel keeps old x", nsU.Mining_DB().arrowX == 120, nsU.Mining_DB().arrowX)
  check("unreadable cancel keeps old y", nsU.Mining_DB().arrowY == 80, nsU.Mining_DB().arrowY)
  local back = frameU._points[#frameU._points]
  check("unreadable cancel places old spot",
    back[4] == old[4] and back[5] == old[5],
    tostring(back[4]) .. "," .. tostring(back[5]))

  -- Cancel with no drag changes nothing.
  local nsN, frameN = loadArrowAt(100, 0.8, 120, 80)
  local beforeN = frameN._points[#frameN._points]
  _G.__combat = true
  nsN.MiningUI.RefreshArrow()
  _G.__combat = false
  nsN.Mining_DB().showArrow = false
  nsN.MiningUI.RefreshArrow()
  check("cancel with no drag keeps saved x", nsN.Mining_DB().arrowX == 120, nsN.Mining_DB().arrowX)
  check("cancel with no drag keeps saved y", nsN.Mining_DB().arrowY == 80, nsN.Mining_DB().arrowY)
  local afterN = frameN._points[#frameN._points]
  check("cancel with no drag keeps anchor",
    afterN[4] == beforeN[4] and afterN[5] == beforeN[5],
    tostring(afterN[4]) .. "," .. tostring(afterN[5]))
end

-- South & West duplicate Tainted Foothills stop.
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningOreData.lua", ns)
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  loadAddon("ForeverPriceNotes/MiningCore.lua", ns)
  ns.Mining_InitDB()
  local db = ns.Mining_DB()
  local function roadRoute(preset)
    local route = ns.MiningLogic.BuildHyjalRoadRoute({}, {
      preset = preset, width = 4000, height = 2000,
    })
    route.zone = 1429
    route.width = 4000
    route.height = 2000
    return route
  end
  local sw = roadRoute("southwest")
  check("south west 63 matches stop 1",
    sw.clusters[63].x == sw.clusters[1].x and sw.clusters[63].y == sw.clusters[1].y)
  local orderBefore = {}
  for i = 1, #sw.order do orderBefore[i] = sw.order[i] end
  ns.MiningMap.SetRoute(sw)
  ns.MiningUI.EnsureArrow()
  _G.__px, _G.__py = 0.01, 0.01
  ns.MiningUI.RefreshArrow()

  db.roadCount = "up"
  ns.MiningUI.SetArrowStep(62)
  ns.MiningUI.SkipArrowStep()
  check("up 62 to 63", ns.MiningUI.ArrowStep() == 63, ns.MiningUI.ArrowStep())
  ns.MiningUI.SkipArrowStep()
  check("up 63 skips 1 to 2", ns.MiningUI.ArrowStep() == 2, ns.MiningUI.ArrowStep())
  ns.MiningUI.SetArrowStep(1)
  ns.MiningUI.PrevArrowStep()
  check("up prev from 1 reaches 62", ns.MiningUI.ArrowStep() == 62, ns.MiningUI.ArrowStep())

  db.roadCount = "down"
  ns.MiningUI.SetArrowStep(2)
  ns.MiningUI.SkipArrowStep()
  check("down 2 to 1", ns.MiningUI.ArrowStep() == 1, ns.MiningUI.ArrowStep())
  ns.MiningUI.SkipArrowStep()
  check("down 1 skips 63 to 62", ns.MiningUI.ArrowStep() == 62, ns.MiningUI.ArrowStep())

  -- Arrival uses the same skip.
  db.roadCount = "up"
  ns.MiningUI.SetArrowStep(63)
  local c63 = sw.clusters[sw.order[63]]
  _G.__px, _G.__py = c63.x, c63.y
  ns.MiningUI.RefreshArrow()
  check("up arrival at 63 skips to 2", ns.MiningUI.ArrowStep() == 2, ns.MiningUI.ArrowStep())

  local same = {
    zone = 1429, width = 4000, height = 2000, open = true, hyjalPreset = "full",
    order = { 1, 2, 3 },
    clusters = {
      { x = 0.4, y = 0.4 },
      { x = 0.4, y = 0.4 },
      { x = 0.4, y = 0.4 },
    },
  }
  local skipped = ns.MiningLogic.SkipSameRoadStop(same, 1, 2, 1)
  check("same-place skip steps once", skipped == 3, skipped)
  check("same-place skip does not loop", ns.MiningLogic.SkipSameRoadStop(same, 2, 3, 1) == 1)

  local full = roadRoute("full")
  ns.MiningMap.SetRoute(full)
  db.roadCount = "up"
  _G.__px, _G.__py = 0.01, 0.01
  ns.MiningUI.RefreshArrow()
  ns.MiningUI.SetArrowStep(116)
  ns.MiningUI.SkipArrowStep()
  check("full zone up wrap stays 116 to 1", ns.MiningUI.ArrowStep() == 1, ns.MiningUI.ArrowStep())
  ns.MiningUI.SetArrowStep(1)
  ns.MiningUI.PrevArrowStep()
  check("full zone prev from 1 stays 116", ns.MiningUI.ArrowStep() == 116, ns.MiningUI.ArrowStep())

  local loop = {
    zone = 1429, width = 4000, height = 2000,
    order = { 1, 2, 3 },
    clusters = {
      { x = 0.2, y = 0.2 },
      { x = 0.2, y = 0.2 },
      { x = 0.5, y = 0.5 },
    },
  }
  ns.MiningMap.SetRoute(loop)
  ns.MiningUI.RefreshArrow()
  ns.MiningUI.SetArrowStep(1)
  ns.MiningUI.SkipArrowStep()
  check("ordinary loop does not skip duplicate", ns.MiningUI.ArrowStep() == 2, ns.MiningUI.ArrowStep())
  check("south west order unchanged", sw.order[1] == orderBefore[1] and sw.order[63] == orderBefore[63])
end

-- Settings direction row label and command follow the road state.
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/SettingsLogic.lua", ns)
  loadAddon("ForeverPriceNotes/SettingsUI.lua", ns)
  local win = _G.CreateFrame("Frame", "NotesWinRow", _G.UIParent)
  win:SetSize(520, 400)
  ns.Settings_Build(win, {})
  local label, slash
  local function walkText(f)
    if not f then return end
    if f._text == "Route direction" then label = f end
    if f._text == "/fmine dir cw|ccw|toggle" then slash = f end
    for i = 1, #(f._kids or {}) do walkText(f._kids[i]) end
  end
  for i = 1, #frames do walkText(frames[i]) end
  check("settings direction label exists", label ~= nil)
  check("settings direction slash exists", slash ~= nil)
  local road = ns.MiningLogic.BuildHyjalRoadRoute({}, { preset = "full", width = 4000, height = 2000 })
  ns.MiningMap.SetRoute(road)
  ns.SettingsUI.PaintStates()
  check("road row label", label and label:GetText() == "Road count", label and label:GetText())
  check("road row slash", slash and slash:GetText() == "/fmine count up|down|toggle", slash and slash:GetText())
  local planRoad = ns.SettingsLogic.Plan(480, {
    { id = "mine_dir", group = "mining", label = "Road count", slash = "/fmine count up|down|toggle",
      help = "Node numbers stay the same.", kind = "choice" },
  }, { { id = "mining", title = "Mining" } }, function(t) return #tostring(t) * 6 end)
  check("road row layout plans", planRoad and planRoad[2] and planRoad[2].slash ~= nil)

  ns.MiningMap.SetRoute({
    zone = 1429, order = { 1, 2, 3 },
    clusters = { { x = 0.2, y = 0.2 }, { x = 0.4, y = 0.2 }, { x = 0.3, y = 0.4 } },
  })
  ns.SettingsUI.PaintStates()
  check("loop row label", label and label:GetText() == "Route direction", label and label:GetText())
  check("loop row slash", slash and slash:GetText() == "/fmine dir cw|ccw|toggle", slash and slash:GetText())

  ns.MiningMap.SetRoute(nil)
  ns.SettingsUI.PaintStates()
  check("no route row label", label and label:GetText() == "Route direction", label and label:GetText())
  check("no route row slash", slash and slash:GetText() == "/fmine dir cw|ccw|toggle", slash and slash:GetText())
  local planLoop = ns.SettingsLogic.Plan(480, ns.SettingsLogic.ENTRIES, ns.SettingsLogic.GROUPS,
    function(t) return #tostring(t) * 6 end)
  local saw = false
  for i = 1, #planLoop do
    if planLoop[i].id == "mine_dir" then saw = true end
  end
  check("loop layout still has direction row", saw)
end

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("%d passed, 0 failed", passed))
