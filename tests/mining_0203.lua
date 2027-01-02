-- Lua 5.1 targeted tests for Notes 0.20.3 mining:
-- HideMiniKids nil holes, ZoneSize (EW, NS), arrow Next >, Mount Hyjal roads.
-- Not loaded by any TOC. Run: lua5.1 tests/mining_0203.lua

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

-- ---------------------------------------------------------------- frame stub
local frames = {}

local function widget(name, typ, parent)
  local t = {
    _name = name, _type = typ or "Frame", _scripts = {}, _events = {},
    _shown = true, _kids = {}, _parent = parent, _w = 140, _h = 140,
    _alpha = 1, _text = "", _mouse = true, _clicks = {},
  }
  function t:SetScript(ev, fn) self._scripts[ev] = fn end
  function t:GetScript(ev) return self._scripts[ev] end
  function t:RegisterEvent(ev) self._events[ev] = true end
  function t:UnregisterEvent(ev) self._events[ev] = nil end
  function t:SetParent(p) self._parent = p end
  function t:GetParent() return self._parent end
  function t:SetPoint() end
  function t:ClearAllPoints() end
  function t:SetAllPoints() end
  function t:SetSize(w, h) self._w, self._h = w, h end
  function t:SetWidth(w) self._w = w end
  function t:SetHeight(h) self._h = h end
  function t:GetWidth() return self._w or 140 end
  function t:GetHeight() return self._h or 140 end
  function t:GetLeft() return 100 end
  function t:GetBottom() return 100 end
  function t:GetEffectiveScale() return 1 end
  function t:SetFrameStrata() end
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
  function t:RegisterForDrag() end
  function t:RegisterForClicks(...) self._clicks = { ... } end
  function t:SetMovable() end
  function t:SetClampedToScreen() end
  function t:SetScale(s) self._scale = s end
  function t:GetScale() return self._scale or 1 end
  function t:SetText(s) self._text = s end
  function t:GetText() return self._text or "" end
  function t:SetTextColor() end
  function t:SetJustifyH() end
  function t:SetWordWrap() end
  function t:SetAutoFocus(v) self._autoFocus = v end
  function t:CreateFontString()
    local fs = widget((self._name or "anon") .. "FS", "FontString", self)
    self._kids[#self._kids + 1] = fs
    return fs
  end
  function t:CreateTexture()
    local tex = widget((self._name or "anon") .. "Tex", "Texture", self)
    function tex:SetTexture() end
    function tex:SetColorTexture() end
    function tex:SetVertexColor() end
    function tex:SetRotation() end
    self._kids[#self._kids + 1] = tex
    return tex
  end
  function t:CreateLine()
    local line = widget((self._name or "anon") .. "Line", "Line", self)
    function line:SetStartPoint() end
    function line:SetEndPoint() end
    function line:SetThickness() end
    function line:SetColorTexture() end
    function line:SetVertexColor() end
    self._kids[#self._kids + 1] = line
    return line
  end
  function t:SetOwner() end
  function t:AddLine(s)
    self._tip = s
    self._lines = self._lines or {}
    self._lines[#self._lines + 1] = s
  end
  function t:ClearLines()
    self._tip = nil
    self._lines = {}
  end
  function t:StartMoving() end
  function t:StopMovingOrSizing() end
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
  _G.UIParent = widget("UIParent", "Frame")
  _G.UIParent._w, _G.UIParent._h = 1920, 1080
  _G.Minimap = widget("Minimap", "Frame")
  _G.Minimap._shown = true
  _G.Minimap._w, _G.Minimap._h = 140, 140
  _G.WorldMapFrame = widget("WorldMapFrame", "Frame")
  _G.WorldMapFrame:Hide()
  _G.GameTooltip = widget("GameTooltip", "GameTooltip")
  _G.CreateFrame = function(typ, fname, parent)
    local f = widget(fname or typ or "Frame", typ, parent or _G.UIParent)
    frames[#frames + 1] = f
    if fname then _G[fname] = f end
    return f
  end
  _G.GetTime = function() return 100 end
  _G.InCombatLockdown = function() return _G.__combat == true end
  _G.issecretvalue = function() return false end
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
    -- World x is North-South (map y), world y is East-West (map x).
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
end

-- ---------------------------------------------------------------- version
do
  local ns = {}
  loadAddon("ForeverPriceNotes/Logic.lua", ns)
  check("version 0.20.11", ns.VERSION == "0.20.11", ns.VERSION)
  check("toc version 0.20.11", readFile("ForeverPriceNotes/ForeverPriceNotes.toc"):find("## Version: 0.20.11", 1, true) ~= nil)
end

-- ---------------------------------------------------------------- ZoneSize (EW, NS)
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  local Map = ns.MiningMap
  local Logic = ns.MiningLogic
  local ew, nsSpan = Map.ZoneSize(1429)
  check("ZoneSize returns EW first", ew == 4000, tostring(ew))
  check("ZoneSize returns NS second", nsSpan == 2000, tostring(nsSpan))
  check("ZoneSize is not swapped NS,EW", not (ew == 2000 and nsSpan == 4000), tostring(ew) .. "," .. tostring(nsSpan))

  -- ArrowOffsetYards uses width as EW and height as NS.
  local east, north, yards = Logic.ArrowOffsetYards(0.50, 0.50, 0.60, 0.50, ew, nsSpan)
  check("ArrowOffsetYards east uses EW width", math.abs((east or 0) - 400) < 1e-6, tostring(east))
  check("ArrowOffsetYards north stays 0 on same y", math.abs(north or 99) < 1e-6, tostring(north))
  check("ArrowOffsetYards yards match EW", math.abs((yards or 0) - 400) < 1e-6, tostring(yards))
  local east2, north2 = Logic.ArrowOffsetYards(0.50, 0.50, 0.50, 0.40, ew, nsSpan)
  check("ArrowOffsetYards north uses NS height", math.abs((north2 or 0) - 200) < 1e-6, tostring(north2))
  check("ArrowOffsetYards east stays 0 on same x", math.abs(east2 or 99) < 1e-6, tostring(east2))

  -- toOffset: a stop due east of the player must land to the right of center
  -- when rotateMinimap is on and facing is north.
  Map.Ensure()
  _G.__rotate = "1"
  _G.__facing = 0
  _G.__px, _G.__py = 0.50, 0.50
  _G.__radius = 500
  Map.SetRoute({
    zone = 1429, width = ew, height = nsSpan,
    order = { 1 },
    clusters = { { x = 0.55, y = 0.50 } },
  })
  local okDraw = pcall(Map.RefreshMinimap)
  check("rotateMinimap draw with EW/NS size", okDraw == true)
end

-- ---------------------------------------------------------------- HideMiniKids sparse / partial visible
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  local Map = ns.MiningMap
  Map.Ensure()
  -- Stop 1 is far outside the minimap radius; stops 2-4 sit on the player.
  -- On 0.20.2 this wrote miniDots[2], miniDots[3], miniDots[4] and left
  -- miniDots[1] nil. Lua 5.1 then reports #miniDots == 4, and HideMiniKids
  -- threw at MiningMap.lua:436 on the next refresh.
  _G.__px, _G.__py = 0.50, 0.50
  _G.__radius = 40
  Map.SetRoute({
    zone = 1429, width = 4000, height = 2000,
    order = { 1, 2, 3, 4 },
    clusters = {
      { x = 0.90, y = 0.90 },
      { x = 0.50, y = 0.50 },
      { x = 0.501, y = 0.50 },
      { x = 0.502, y = 0.50 },
    },
  })
  local ok1, err1 = pcall(Map.RefreshMinimap)
  check("partial visible first draw", ok1 == true, err1)
  local ok2, err2 = pcall(Map.RefreshMinimap)
  check("HideMiniKids redraw with partial stops", ok2 == true, err2)
  local okSparse, errSparse = pcall(Map.RefreshMinimap)
  check("HideMiniKids nil-hole probe stop1 hidden stops2-4 visible", okSparse == true, errSparse)
  Map.SetRoute(nil)
  local ok3, err3 = pcall(Map.RefreshMinimap)
  check("HideMiniKids idle after partial draw", ok3 == true, err3)

  local src = readFile("ForeverPriceNotes/MiningMap.lua")
  check("HideMiniKids guards nil dots", src:find("if dot then", 1, true) ~= nil)
  check("HideMiniKids guards nil lines", src:find("if line then", 1, true) ~= nil)
  check("AcquireMiniDot uses dense usedDots", src:find("usedDots = usedDots + 1", 1, true) ~= nil)
  check("AcquireMiniLine uses dense usedLines", src:find("usedLines = usedLines + 1", 1, true) ~= nil)
end

-- ---------------------------------------------------------------- Arrow Next >
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  loadAddon("ForeverPriceNotes/MiningUI.lua", ns)
  loadAddon("ForeverPriceNotes/MiningArrow.lua", ns)
  local UI = ns.MiningUI
  local Map = ns.MiningMap
  local locked = false
  UI.Bind({
    ShowArrow = function() return true end,
    ArrowLocked = function() return locked end,
    ArrowScale = function() return 100 end,
    ArrowAlpha = function() return 100 end,
    ArrowShowText = function() return true end,
    ArrowOreName = function() return "Rich Thorium Vein" end,
  })
  Map.SetRoute({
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
  UI.EnsureArrow()
  UI.SetArrowStepForTest(1)
  UI.RefreshArrow()
  local btn = UI.NextButton()
  check("Next button exists", btn ~= nil)
  check("Next button size 68x26", btn and btn:GetWidth() == 68 and btn:GetHeight() == 26,
    btn and (tostring(btn:GetWidth()) .. "x" .. tostring(btn:GetHeight())))
  check("Next button label", btn and btn._kids and true)
  local click = btn and btn:GetScript("OnClick")
  check("Next OnClick is a function", type(click) == "function")

  if type(click) == "function" then
    click(btn, "LeftButton")
  end
  check("unlocked left-click advances", UI.ArrowStep() == 2, UI.ArrowStep())
  if type(click) == "function" then
    click(btn, "RightButton")
  end
  check("unlocked right-click steps back", UI.ArrowStep() == 1, UI.ArrowStep())

  locked = true
  UI.ApplyArrowSettings()
  UI.SetArrowStepForTest(1)
  if type(click) == "function" then
    click(btn, "LeftButton")
  end
  check("locked left-click still advances", UI.ArrowStep() == 2, UI.ArrowStep())
  if type(click) == "function" then
    click(btn, "RightButton")
  end
  check("locked right-click still steps back", UI.ArrowStep() == 1, UI.ArrowStep())

  locked = false
  _G.__combat = true
  local ev = UI.ArrowFrame()
  if ev and ev:GetScript("OnEvent") then
    ev:GetScript("OnEvent")(ev, "PLAYER_REGEN_DISABLED")
  end
  UI.RefreshArrow()
  check("combat dims Next", btn and (btn:GetAlpha() or 1) < 1, btn and btn:GetAlpha())
  check("combat disables Next mouse", btn and btn:IsMouseEnabled() == false)
  UI.SetArrowStepForTest(1)
  if type(click) == "function" then
    click(btn, "LeftButton")
  end
  check("combat click does not advance", UI.ArrowStep() == 1, UI.ArrowStep())

  _G.__combat = false
  if ev and ev:GetScript("OnEvent") then
    ev:GetScript("OnEvent")(ev, "PLAYER_REGEN_ENABLED")
  end
  UI.RefreshArrow()
  check("combat exit restores Next mouse", btn and btn:IsMouseEnabled() == true)
  check("combat exit restores Next alpha", btn and (btn:GetAlpha() or 0) == 1, btn and btn:GetAlpha())
  if type(click) == "function" then
    click(btn, "LeftButton")
  end
  check("after combat left-click advances", UI.ArrowStep() == 2, UI.ArrowStep())

  local src = readFile("ForeverPriceNotes/MiningArrow.lua")
  check("Next tooltip text", src:find("Left-click: Next stop | Right-click: Previous stop", 1, true) ~= nil)
  check("Next never SetFocus", src:find("nextBtn:SetFocus", 1, true) == nil)
  check("RetreatArrowStep wraps 1 to n", ns.MiningLogic.RetreatArrowStep(1, 3) == 3)
  check("AdvanceArrowStep wraps n to 1", ns.MiningLogic.AdvanceArrowStep(3, 3, 0, 10, true) == 1)

  -- S1: player standing on stop 1, arrow at stop 2, right-click Previous
  -- must stay on stop 1 across refreshes until the player leaves the
  -- 10-yard arrival radius and comes back.
  _G.__px, _G.__py = 0.50, 0.50
  UI.SetArrowStepForTest(2)
  UI.RefreshArrow()
  check("S1 setup arrow at stop 2", UI.ArrowStep() == 2, UI.ArrowStep())
  if type(click) == "function" then
    click(btn, "RightButton")
  end
  check("S1 right-click Previous lands on stop 1", UI.ArrowStep() == 1, UI.ArrowStep())
  UI.RefreshArrow()
  UI.RefreshArrow()
  check("S1 hold stop 1 across two refreshes", UI.ArrowStep() == 1, UI.ArrowStep())
  _G.__px = 0.51 -- 40 yards east at 4000-yard EW width
  UI.RefreshArrow()
  check("S1 leaving arrival radius keeps stop 1", UI.ArrowStep() == 1, UI.ArrowStep())
  _G.__px = 0.50
  UI.RefreshArrow()
  check("S1 returning after leave advances to stop 2", UI.ArrowStep() == 2, UI.ArrowStep())
end

-- ---------------------------------------------------------------- Mount Hyjal roads
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningOreData.lua", ns)
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  local Logic = ns.MiningLogic
  check("Hyjal full table has 116 stops", #Logic.HYJAL_FULL == 116, #Logic.HYJAL_FULL)
  check("Hyjal full starts at Tainted Foothills",
    Logic.HYJAL_FULL[1][1] == 0.5510 and Logic.HYJAL_FULL[1][2] == 0.8250)
  check("Hyjal full ends at Summit of Eternity",
    Logic.HYJAL_FULL[116][1] == 0.6860 and Logic.HYJAL_FULL[116][2] == 0.4410)

  local full, openFull = Logic.HyjalRoadStops("full")
  check("Full Zone has 116 stops", #full == 116, #full)
  check("Full Zone is open", openFull == true)
  local routeFull = Logic.BuildHyjalRoadRoute({ { x = 0.5, y = 0.5 } }, { preset = "full", width = 4000, height = 2000 })
  check("Full Zone route open=true", routeFull.open == true)
  check("Full Zone route 116 clusters", routeFull.clusterCount == 116, routeFull.clusterCount)
  check("Full Zone first stop", routeFull.clusters[1].x == 0.5510 and routeFull.clusters[1].y == 0.8250)
  check("Full Zone last stop", routeFull.clusters[116].x == 0.6860 and routeFull.clusters[116].y == 0.4410)

  local sw, openSW = Logic.HyjalRoadStops("southwest")
  check("South & West has 63 stops", #sw == 63, #sw)
  check("South & West is closed", openSW == false)
  check("South & West uses stops 1..55", sw[1].x == 0.5510 and sw[55].x == Logic.HYJAL_FULL[55][1])
  local ret = Logic.HYJAL_SW_RETURN
  check("South & West return count", #ret == 8, #ret)
  local retOK = true
  for i = 1, #ret do
    local p = sw[55 + i]
    local src = Logic.HYJAL_FULL[ret[i]]
    if not p or p.x ~= src[1] or p.y ~= src[2] then
      retOK = false
    end
  end
  check("South & West return hops 51,49,47,43,41,35,29,1", retOK)
  check("South & West closes at Tainted Foothills", sw[63].x == 0.5510 and sw[63].y == 0.8250)
  local routeSW = Logic.BuildHyjalRoadRoute({ { x = 0.5, y = 0.5 } }, { preset = "southwest", width = 4000, height = 2000 })
  check("South & West route open=false", routeSW.open == false)
  check("South & West route 63 clusters", routeSW.clusterCount == 63, routeSW.clusterCount)

  check("default preset is Full Zone", Logic.NormalizeHyjalPreset(nil) == "full")
  check("Wants Hyjal Heavy", Logic.WantsHyjalRoad(2482, { [566779] = true }) == true)
  check("Wants Hyjal Rich", Logic.WantsHyjalRoad(2482, { [175404] = true }) == true)
  check("Wants Hyjal Heavy+Rich", Logic.WantsHyjalRoad(2482, { [566779] = true, [175404] = true }) == true)
  check("Small Thorium keeps TSP", Logic.WantsHyjalRoad(2482, { [324] = true }, { [324] = "Small Thorium Vein" }) == false)
  check("mixed Rich + Truesilver keeps TSP",
    Logic.WantsHyjalRoad(2482, { [175404] = true, [2047] = true }, { [175404] = "Rich Thorium Vein", [2047] = "Truesilver Deposit" }) == false)
  check("other zone keeps TSP", Logic.WantsHyjalRoad(1452, { [175404] = true }) == false)
  check("HYJAL_MAP_ID is 2482", Logic.HYJAL_MAP_ID == 2482)

  local labels = Logic.CombinedStopLabels(routeFull)
  check("combined label 57/60", labels[57] == "57/60", labels[57])
  check("duplicate stop 60 hidden", labels[60] == nil, labels[60])
  check("combined label 56/61", labels[56] == "56/61", labels[56])
  check("combined label 68/72", labels[68] == "68/72", labels[68])
  check("combined label 67/73", labels[67] == "67/73", labels[67])
  check("combined label 64/75", labels[64] == "64/75", labels[64])
  check("combined label 100/114", labels[100] == "100/114", labels[100])

  -- Other zones still use BuildLoop.
  local nodes = Logic.CollectNodes(nil, 1452, 2047, "Truesilver Deposit", nil)
  local loop = Logic.BuildLoop(nodes, { mapId = 1452, startX = 0.5, startY = 0.5 })
  check("Winterspring still builds a TSP loop", (loop.clusterCount or 0) >= 2, loop.clusterCount)
  check("Winterspring route is not marked open", loop.open ~= true)

  local mapSrc = readFile("ForeverPriceNotes/MiningMap.lua")
  check("world map skips closing segment when open", mapSrc:find("route.open and (#pts - 1)", 1, true) ~= nil)
  check("minimap skips closing segment when open", mapSrc:find("route.open and (#route.order - 1)", 1, true) ~= nil)
  local notesMap = readFile("ForeverPriceNotes/Map.lua")
  check("Notes map skips closing segment when open", notesMap:find("route.open and (#pts - 1)", 1, true) ~= nil)
  local coreSrc = readFile("ForeverPriceNotes/MiningCore.lua")
  check("Build uses Hyjal road for Heavy/Rich", coreSrc:find("BuildHyjalRoadRoute", 1, true) ~= nil)
  check("hyjalPreset saved default full", coreSrc:find('hyjalPreset = "full"', 1, true) ~= nil)
  local uiSrc = readFile("ForeverPriceNotes/MiningUI.lua")
  check("UI has Full Zone", uiSrc:find("Full Zone", 1, true) ~= nil)
  check("UI has South & West", uiSrc:find("South & West", 1, true) ~= nil)
  check("UI does not hardcode 2482", uiSrc:find("2482", 1, true) == nil)
  check("UI shows Hyjal row from WantsHyjalRoad or ShowHyjalPreset",
    uiSrc:find("ShowHyjalPreset", 1, true) ~= nil and uiSrc:find("WantsHyjalRoad", 1, true) ~= nil)
  local mapMenu = readFile("ForeverPriceNotes/Map.lua")
  check("preset road hides Block leg", mapMenu:find("presetRoad", 1, true) ~= nil)
  local arrowSrc = readFile("ForeverPriceNotes/MiningArrow.lua")
  check("Next button uses okLvl", arrowSrc:find("okLvl", 1, true) ~= nil)
end

-- Open Full Zone world overlay draws 115 segments, not 116.
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  local Map = ns.MiningMap
  local Logic = ns.MiningLogic
  local canvas = widget("WorldMapCanvas", "Frame")
  canvas._w, canvas._h = 1000, 800
  _G.WorldMapFrame.ScrollContainer = { Child = canvas, GetCanvasScale = function() return 1 end }
  _G.WorldMapFrame.GetMapID = function() return 2482 end
  _G.WorldMapFrame:Show()
  local route = Logic.BuildHyjalRoadRoute({}, { preset = "full", width = 4000, height = 2000 })
  route.zone = 2482
  route.nodes = {}
  Map.SetEnabled(true, true)
  Map.SetRoute(route)
  Map.RefreshWorld()
  local overlay = _G.FPNMiningWorldOverlay
  check("world overlay exists for Hyjal", overlay ~= nil)
  local shownLines = 0
  if overlay then
    for i = 1, #overlay._kids do
      local kid = overlay._kids[i]
      if kid._type == "Line" and kid:IsShown() then
        shownLines = shownLines + 1
      end
    end
  end
  check("Full Zone world map draws 115 segments", shownLines == 115, shownLines)

  local closed = Logic.BuildHyjalRoadRoute({}, { preset = "southwest", width = 4000, height = 2000 })
  closed.zone = 2482
  closed.nodes = {}
  Map.SetRoute(closed)
  Map.RefreshWorld()
  shownLines = 0
  overlay = _G.FPNMiningWorldOverlay
  if overlay then
    for i = 1, #overlay._kids do
      local kid = overlay._kids[i]
      if kid._type == "Line" and kid:IsShown() then
        shownLines = shownLines + 1
      end
    end
  end
  check("South & West world map draws 63 segments", shownLines == 63, shownLines)
end

-- N7 / N8: preset road stop menu and tooltip
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/Logic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/Map.lua", ns)
  local Logic = ns.MiningLogic
  local blocked = 0
  ns.Mining_BlockedLegCount = function()
    return blocked
  end
  local route = Logic.BuildHyjalRoadRoute({}, { preset = "full", width = 4000, height = 2000 })
  route.zone = 2482
  route.nodes = {}
  ns.Map_SetMiningRoute(route, true)

  local btn = { fpnZone = 2482, fpnStopIndex = 1 }
  ns.Map_ShowStopMenu(btn)
  local menu = _G.ForeverPriceNotesStopMenu
  check("N7 empty preset menu is not created", menu == nil or menu:IsShown() ~= true,
    menu and tostring(menu:IsShown()))

  blocked = 1
  ns.Map_ShowStopMenu(btn)
  menu = _G.ForeverPriceNotesStopMenu
  check("N7 preset menu shows when a blocked leg exists", menu and menu:IsShown() == true)

  local canvas = widget("NotesMapCanvas", "Frame")
  canvas._w, canvas._h = 800, 600
  local state = ns._MapState
  check("N8 map state exists", type(state) == "table")
  if type(state) == "table" then
    state.canvas = canvas
    state.mapID = 2482
    state.artEntry = nil
  end
  local tip = _G.GameTooltip
  function tip:AddLine(s)
    self._tip = s
    self._lines = self._lines or {}
    self._lines[#self._lines + 1] = s
  end
  function tip:SetText(s) self._text = s end
  function tip:ClearLines()
    self._tip = nil
    self._lines = {}
  end

  blocked = 0
  ns.Map_PaintMining()
  local stop
  if type(state) == "table" then
    for i = 1, #(state.mStops or {}) do
      if state.mStops[i] and state.mStops[i]:IsShown() then
        stop = state.mStops[i]
        break
      end
    end
  end
  check("N8 preset stop button exists", stop ~= nil)
  if stop and stop:GetScript("OnEnter") then
    tip._lines = {}
    stop:GetScript("OnEnter")(stop)
  end
  local hint0
  for i = 1, #(tip._lines or {}) do
    if type(tip._lines[i]) == "string" and tip._lines[i]:find("Right-click:", 1, true) then
      hint0 = tip._lines[i]
    end
  end
  check("N8 preset tooltip omits right-click hint with 0 blocked legs", hint0 == nil, hint0)

  blocked = 2
  if stop and stop:GetScript("OnEnter") then
    tip._lines = {}
    stop:GetScript("OnEnter")(stop)
  end
  local hint2
  for i = 1, #(tip._lines or {}) do
    if type(tip._lines[i]) == "string" and tip._lines[i]:find("Right-click:", 1, true) then
      hint2 = tip._lines[i]
    end
  end
  check("N8 preset tooltip with blocked legs", hint2 == "Right-click: clear blocked legs", hint2)
  check("N8 preset tooltip drops mark a vein", hint2 and hint2:find("mark a vein", 1, true) == nil, hint2)
end

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("%d passed, 0 failed", passed))
