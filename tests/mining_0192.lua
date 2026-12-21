-- Lua 5.1 targeted tests for Notes 0.19.2 mining: all-zone ore linking,
-- single-ore migration, Mount Hyjal ridge avoidance, and user-blocked legs.
-- Not loaded by any TOC. Run: lua5.1 tests/mining_0192.lua

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local ns = {}
loadAddon("ForeverPriceNotes/MiningOreData.lua", ns)
loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
local Logic = ns.MiningLogic
local Catalog = ns.MiningOreData.Catalog

local passed, failed = 0, 0
local function check(name, cond, detail)
  if cond then
    passed = passed + 1
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
  end
end

local function namesById()
  local names = {}
  for i = 1, #Catalog do
    local e = Catalog[i]
    if type(e) == "table" and type(e.objectId) == "number" then
      names[e.objectId] = e.name
    end
  end
  return names
end

local NAMES = namesById()

local function zonesWithCoords()
  local seen, list = {}, {}
  for i = 1, #Catalog do
    local e = Catalog[i]
    if type(e) == "table" and type(e.coords) == "table" then
      for mapID, pts in pairs(e.coords) do
        if type(mapID) == "number" and type(pts) == "table" and #pts > 0 and not seen[mapID] then
          seen[mapID] = true
          list[#list + 1] = mapID
        end
      end
    end
  end
  table.sort(list)
  return list
end

local function oresInZone(mapID)
  local ids, names = {}, {}
  for i = 1, #Catalog do
    local e = Catalog[i]
    if type(e) == "table" and type(e.coords) == "table" and type(e.coords[mapID]) == "table" and #e.coords[mapID] > 0 then
      ids[e.objectId] = true
      names[e.objectId] = e.name
    end
  end
  return ids, names
end

local function nodeSig(nodes)
  local t = {}
  for i = 1, #nodes do
    local n = nodes[i]
    t[i] = string.format("%.4f,%.4f", n.x or 0, n.y or 0)
  end
  table.sort(t)
  return table.concat(t, ";")
end

-- Version is checked from Logic.lua of the main addon, loaded separately.
do
  local main = {}
  loadAddon("ForeverPriceNotes/Logic.lua", main)
  check("version 0.19.2", main.VERSION == "0.19.2", main.VERSION)
end

check("43 zones with coords", #zonesWithCoords() == 43, #zonesWithCoords())

-- Single-ore backwards compatibility: oreId -> oreIds migration.
do
  local db = { oreId = 175404 }
  Logic.NormalizeOreIds(db)
  check("migrate oreId into oreIds", db.oreIds[175404] == true and db.oreId == 175404)
  local db2 = { oreId = 566779, oreIds = {} }
  Logic.NormalizeOreIds(db2)
  check("migrate empty oreIds", db2.oreIds[566779] == true)
  local db3 = { oreId = 175404, oreIds = { [175404] = true, [566779] = true } }
  Logic.NormalizeOreIds(db3)
  check("keep existing oreIds", db3.oreIds[175404] and db3.oreIds[566779] and db3.oreId == 175404)
end

check("selection key sorted", Logic.OreSelectionKey({ [566779] = true, [175404] = true }) == "175404,566779")
check("selection label two", Logic.OreSelectionLabel({ [175404] = true, [566779] = true }, NAMES) == "Heavy Thorium Vein + Rich Thorium Vein")
check("selection label three", Logic.OreSelectionLabel({ [175404] = true, [566779] = true, [324] = true }, NAMES) == "3 ores")
check("selection label one", Logic.OreSelectionLabel({ [175404] = true }, NAMES) == "Rich Thorium Vein")

-- CollectNodes parity and all-zone multi-ore sums.
local zones = zonesWithCoords()
local sumMismatch, parityFail = 0, 0
for zi = 1, #zones do
  local zone = zones[zi]
  local ids, names = oresInZone(zone)
  local sum = 0
  for oreId, _ in pairs(ids) do
    local single = Logic.CollectNodes(nil, zone, oreId, names[oreId], nil)
    local multiOne = Logic.CollectNodesMulti(nil, zone, { [oreId] = true }, names, nil)
    sum = sum + #single
    if #single ~= #multiOne or nodeSig(single) ~= nodeSig(multiOne) then
      parityFail = parityFail + 1
    end
    for j = 1, #multiOne do
      if multiOne[j].oreId ~= oreId or multiOne[j].oreName ~= names[oreId] then
        parityFail = parityFail + 1
        break
      end
    end
  end
  local merged = Logic.CollectNodesMulti(nil, zone, ids, names, nil)
  if #merged ~= sum then
    sumMismatch = sumMismatch + 1
    io.stderr:write(string.format("  zone %d merged %d sum %d\n", zone, #merged, sum))
  end
end
check("CollectNodes parity all zones", parityFail == 0, parityFail)
check("all 43 zones match single-ore sums", sumMismatch == 0, sumMismatch)

-- Mount Hyjal Heavy+Rich = 240.
do
  local heavy = Logic.CollectNodes(nil, 2482, 566779, "Heavy Thorium Vein", nil)
  local rich = Logic.CollectNodes(nil, 2482, 175404, "Rich Thorium Vein", nil)
  local both = Logic.CollectNodesMulti(nil, 2482, { [566779] = true, [175404] = true }, NAMES, nil)
  check("Hyjal Heavy count", #heavy == 128, #heavy)
  check("Hyjal Rich count", #rich == 112, #rich)
  check("Hyjal Heavy+Rich = 240", #both == 240, #both)
end

-- 3-ore Classic zones.
local function threeOre(zone, a, b, c, label)
  local ids = { [a] = true, [b] = true, [c] = true }
  local names = { [a] = NAMES[a], [b] = NAMES[b], [c] = NAMES[c] }
  local n1 = #Logic.CollectNodes(nil, zone, a, names[a], nil)
  local n2 = #Logic.CollectNodes(nil, zone, b, names[b], nil)
  local n3 = #Logic.CollectNodes(nil, zone, c, names[c], nil)
  local merged = Logic.CollectNodesMulti(nil, zone, ids, names, nil)
  check(label .. " 3-ore merge", #merged == n1 + n2 + n3, string.format("%d vs %d+%d+%d", #merged, n1, n2, n3))
  check(label .. " 3-ore nonempty", n1 > 0 and n2 > 0 and n3 > 0)
end
-- Winterspring 1452: Mithril, Gold, Truesilver
threeOre(1452, 2040, 1734, 2047, "Winterspring")
-- Burning Steppes 1428: Dark Iron, Mithril, Small Thorium
threeOre(1428, 165658, 2040, 324, "Burning Steppes")

-- StopOreBreakdown example shape.
do
  local nodes = {
    { oreName = "Rich Thorium Vein" },
    { oreName = "Rich Thorium Vein" },
    { oreName = "Rich Thorium Vein" },
    { oreName = "Heavy Thorium Vein" },
    { oreName = "Heavy Thorium Vein" },
  }
  local text = Logic.StopOreBreakdown({ members = { 1, 2, 3, 4, 5 } }, nodes)
  check("stop breakdown", text == "Rich Thorium Vein (3), Heavy Thorium Vein (2)", text)
end

local function ridgeCrossings(route, mapId)
  local n = 0
  if type(route) ~= "table" or type(route.order) ~= "table" or #route.order < 2 then
    return 0
  end
  for i = 1, #route.order do
    local a = route.clusters[route.order[i]]
    local b = route.clusters[route.order[(i == #route.order) and 1 or (i + 1)]]
    if Logic.CrossesTerrain(a, b, mapId) then
      n = n + 1
    end
  end
  return n
end

local STARTS = {
  { 0.20, 0.70 }, -- southern foothill
  { 0.50, 0.35 }, -- upper central basin
  { 0.15, 0.50 }, -- west pass
  { 0.85, 0.50 }, -- east pass
  { 0.50, 0.80 }, -- south rim
  { 0.40, 0.45 }, -- north of shrine
}

local function hyjalRoute(oreIds, start)
  local nodes = Logic.CollectNodesMulti(nil, 2482, oreIds, NAMES, nil)
  return Logic.BuildLoop(nodes, {
    mapId = 2482,
    startX = start[1],
    startY = start[2],
  })
end

local hyjalSets = {
  { name = "Heavy", ids = { [566779] = true } },
  { name = "Rich", ids = { [175404] = true } },
  { name = "Heavy+Rich", ids = { [566779] = true, [175404] = true } },
}
for si = 1, #hyjalSets do
  local set = hyjalSets[si]
  local total = 0
  for pi = 1, #STARTS do
    local route = hyjalRoute(set.ids, STARTS[pi])
    local c = ridgeCrossings(route, 2482)
    total = total + c
    check(string.format("Hyjal %s start %d has route", set.name, pi), (route.clusterCount or 0) >= 2, route.clusterCount)
  end
  check("Hyjal " .. set.name .. " zero ridge crossings", total == 0, total)
end

-- Terrain helpers.
check("SegmentsCross proper", Logic.SegmentsCross(0, 0, 1, 1, 0, 1, 1, 0) == true)
check("SegmentsCross miss", Logic.SegmentsCross(0, 0, 0.2, 0, 0.8, 1, 1, 1) == false)
check("Hyjal barrier seeded", type(Logic.TERRAIN[2482]) == "table" and #Logic.TERRAIN[2482] == 3)
check("LegCost penalty", Logic.LegCost({ x = 0.40, y = 0.60 }, { x = 0.40, y = 0.40 }, function() return 10 end, 2482, nil) == 10 + Logic.TERRAIN_PENALTY)
check("LegCost open west", Logic.LegCost({ x = 0.20, y = 0.60 }, { x = 0.20, y = 0.40 }, function() return 10 end, 2482, nil) == 10)

-- User-blocked legs.
local function routeKey(route)
  local parts = {}
  for i = 1, #(route.order or {}) do
    local c = route.clusters[route.order[i]]
    parts[i] = string.format("%.4f,%.4f", c.x, c.y)
  end
  return table.concat(parts, "|")
end

local function firstLeg(route)
  local a = route.clusters[route.order[1]]
  local b = route.clusters[route.order[2]]
  return { ax = a.x, ay = a.y, bx = b.x, by = b.y }, a, b
end

do
  local nodes = Logic.CollectNodes(nil, 1452, 2047, "Truesilver Deposit", nil)
  local base = Logic.BuildLoop(nodes, { mapId = 1452, startX = 0.5, startY = 0.5 })
  check("Winterspring route for blocking", (base.clusterCount or 0) >= 3, base.clusterCount)
  local leg, a, b = firstLeg(base)
  local blocked = { [1452] = { leg } }
  local rerouted = Logic.BuildLoop(nodes, { mapId = 1452, startX = 0.5, startY = 0.5, blockedLegs = blocked[1452] })
  check("blocking a leg changes the route", routeKey(rerouted) ~= routeKey(base), routeKey(rerouted))

  -- The blocked hop itself should not remain as a consecutive pair.
  local still = false
  for i = 1, #rerouted.order do
    local p = rerouted.clusters[rerouted.order[i]]
    local q = rerouted.clusters[rerouted.order[(i == #rerouted.order) and 1 or (i + 1)]]
    if Logic.LegMatchesBlocked(p, q, leg) then
      still = true
    end
  end
  check("blocked hop left the route", still == false)

  -- Symmetric match: B<->A
  local reverse = { ax = b.x, ay = b.y, bx = a.x, by = a.y }
  check("symmetric match", Logic.LegMatchesBlocked(a, b, reverse) == true)
  local rerouteRev = Logic.BuildLoop(nodes, { mapId = 1452, startX = 0.5, startY = 0.5, blockedLegs = { reverse } })
  check("symmetric block changes the route", routeKey(rerouteRev) ~= routeKey(base))

  -- Nearby match within 0.04, miss beyond 0.04.
  local near = { ax = a.x + 0.03, ay = a.y, bx = b.x - 0.03, by = b.y }
  check("nearby match within 0.04", Logic.LegMatchesBlocked(a, b, near) == true)
  local far = { ax = a.x + 0.05, ay = a.y, bx = b.x, by = b.y }
  check("nearby miss beyond 0.04", Logic.LegMatchesBlocked(a, b, far) == false)
  local rerouteNear = Logic.BuildLoop(nodes, { mapId = 1452, startX = 0.5, startY = 0.5, blockedLegs = { near } })
  check("nearby block changes the route", routeKey(rerouteNear) ~= routeKey(base))

  -- Clearing restores the original route.
  local restored = Logic.BuildLoop(nodes, { mapId = 1452, startX = 0.5, startY = 0.5, blockedLegs = {} })
  check("clearing restores original route", routeKey(restored) == routeKey(base))

  -- Zone isolation: a Hyjal blocked list must not change Winterspring.
  local hyjalBlocked = Logic.BuildLoop(nodes, {
    mapId = 1452,
    startX = 0.5,
    startY = 0.5,
    blockedLegs = blocked[2482],
  })
  check("zone isolation holds", routeKey(hyjalBlocked) == routeKey(base))
end

io.stdout:write(string.format("mining_0192: %d passed, %d failed\n", passed, failed))
if failed > 0 then
  os.exit(1)
end
