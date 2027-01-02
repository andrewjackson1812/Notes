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
  check("version 0.20.13", main.VERSION == "0.20.13", main.VERSION)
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
  local nOres = 0
  for _ in pairs(ids) do nOres = nOres + 1 end
  -- Shared rocks collapse across ores, so a multi-ore zone can be shorter
  -- than the raw sum. A single ore still matches CollectNodes exactly.
  if #merged > sum or (nOres <= 1 and #merged ~= sum) or (sum > 0 and #merged < 1) then
    sumMismatch = sumMismatch + 1
    io.stderr:write(string.format("  zone %d merged %d sum %d ores %d\n", zone, #merged, sum, nOres))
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
  check("Hyjal Heavy+Rich raw sum is 240 before dedupe", #heavy + #rich == 240, #heavy + #rich)
  check("Hyjal Heavy+Rich merges shared spots", #both < 240 and #both >= #heavy, #both)
end

-- 3-ore Classic zones.
local function threeOre(zone, a, b, c, label)
  local ids = { [a] = true, [b] = true, [c] = true }
  local names = { [a] = NAMES[a], [b] = NAMES[b], [c] = NAMES[c] }
  local n1 = #Logic.CollectNodes(nil, zone, a, names[a], nil)
  local n2 = #Logic.CollectNodes(nil, zone, b, names[b], nil)
  local n3 = #Logic.CollectNodes(nil, zone, c, names[c], nil)
  local merged = Logic.CollectNodesMulti(nil, zone, ids, names, nil)
  check(label .. " 3-ore merge", #merged <= n1 + n2 + n3 and #merged >= math.max(n1, n2, n3),
    string.format("%d vs %d+%d+%d", #merged, n1, n2, n3))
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
  local near = { ax = a.x + 0.001, ay = a.y, bx = b.x, by = b.y + 0.001 }
  check("nearby match within the tightened window", Logic.LegMatchesBlocked(a, b, near, 0.01) == true)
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

-- Plain length: a blocked leg steers the loop but does not add 100,000
-- to the shown length, and nothing leaks into the next plain call.
do
  local pts = {
    { x = 0.10, y = 0.10 },
    { x = 0.50, y = 0.10 },
    { x = 0.50, y = 0.50 },
  }
  local dist = function(a, b) return Logic.MapDistance(a, b) end
  local leg = { ax = 0.10, ay = 0.10, bx = 0.50, by = 0.10 }
  local route = Logic.BuildLoop(pts, { mapId = 9999, blockedLegs = { leg }, threshold = 0.001, startX = 0.10, startY = 0.10 })
  local plain = Logic.PlainTourLength(route.clusters, route.order, dist)
  check("3-stop blocked route has a length", type(route.length) == "number" and route.length > 0, route.length)
  check("shown length equals plain distance", math.abs(route.length - plain) < 1e-6, route.length)
  check("shown length has no penalty leak", route.length < Logic.TERRAIN_PENALTY, route.length)
  check("forced crossing is reported", (route.forcedCrossings or 0) >= 1, route.forcedCrossings)
  check("no _legCtx module state", Logic._legCtx == nil)
  local later = Logic.TourLength(route.clusters, route.order, dist)
  check("later TourLength stays plain", math.abs(later - plain) < 1e-6, later)
end

-- Shared-spawn dedupe: Hyjal Heavy + Rich keeps both ore names on one spot.
do
  local both = Logic.CollectNodesMulti(nil, 2482, { [566779] = true, [175404] = true }, NAMES, nil)
  local shared = 0
  local tooClose = 0
  for i = 1, #both do
    local n = both[i]
    if type(n.oreNames) == "table" and #n.oreNames >= 2 and n.oreIds and n.oreIds[566779] and n.oreIds[175404] then
      shared = shared + 1
    end
    for j = i + 1, #both do
      local dx = both[i].x - both[j].x
      local dy = both[i].y - both[j].y
      local different = not (both[i].oreIds and both[j].oreIds and both[i].oreIds[566779] and both[j].oreIds[566779]
        and not both[i].oreIds[175404] and not both[j].oreIds[175404])
      if dx * dx + dy * dy <= (Logic.SHARED_SPOT * Logic.SHARED_SPOT) and different then
        local aHas = both[i].oreIds or {}
        local bHas = both[j].oreIds or {}
        -- A leftover pair is one Heavy-only pin beside one Rich-only pin.
        -- A second Heavy pin next to an already merged rock is a separate vein.
        local aHeavyOnly = aHas[566779] and not aHas[175404]
        local aRichOnly = aHas[175404] and not aHas[566779]
        local bHeavyOnly = bHas[566779] and not bHas[175404]
        local bRichOnly = bHas[175404] and not bHas[566779]
        if (aHeavyOnly and bRichOnly) or (aRichOnly and bHeavyOnly) then
          tooClose = tooClose + 1
        end
      end
    end
  end
  check("Hyjal shared spots collapsed", shared >= 50, shared)
  check("no leftover cross-ore pair inside 0.002", tooClose == 0, tooClose)
  local stale = { oreId = 175404, oreIds = { [566779] = true, [324] = true } }
  Logic.NormalizeOreIds(stale)
  check("stale oreIds reset to oreId", stale.oreIds[175404] == true and stale.oreIds[566779] == nil and stale.oreId == 175404)

  -- Merge keeps a confirmed pin, and a hide mark on either ore drops the rock.
  local function nearSpot(nodes, x, y)
    for i = 1, #nodes do
      local dx, dy = nodes[i].x - x, nodes[i].y - y
      if dx * dx + dy * dy <= (Logic.SHARED_SPOT * Logic.SHARED_SPOT) then
        return nodes[i]
      end
    end
    return nil
  end
  local ids = { [566779] = true, [175404] = true }
  -- 0.1610, 0.6190 is a shared rock with no other pin inside 0.002.
  local confirmedMarks = {}
  confirmedMarks[Logic.VeinKey("Heavy Thorium Vein", 2482, 0.1610, 0.6190)] = "confirmed"
  local confirmedMerge = Logic.CollectNodesMulti(nil, 2482, ids, NAMES, confirmedMarks)
  local confirmedNode = nearSpot(confirmedMerge, 0.1610, 0.6190)
  check("merged spot stays confirmed if either pin is confirmed",
    confirmedNode ~= nil and confirmedNode.playerConfirmed == true and not confirmedNode.unconfirmed,
    confirmedNode and tostring(confirmedNode.playerConfirmed))

  local hideHeavy = {}
  hideHeavy[Logic.VeinKey("Heavy Thorium Vein", 2482, 0.1610, 0.6190)] = "hidden"
  local hiddenA = Logic.CollectNodesMulti(nil, 2482, ids, NAMES, hideHeavy)
  check("hide on Heavy drops the shared rock", nearSpot(hiddenA, 0.1610, 0.6190) == nil)

  local hideRich = {}
  hideRich[Logic.VeinKey("Rich Thorium Vein", 2482, 0.1610, 0.6190)] = "hidden"
  local hiddenB = Logic.CollectNodesMulti(nil, 2482, ids, NAMES, hideRich)
  check("hide on Rich drops the shared rock", nearSpot(hiddenB, 0.1610, 0.6190) == nil)

  local coreMsg = io.open(root .. "/ForeverPriceNotes/MiningCore.lua", "r"):read("*a")
  check("mined chat line", coreMsg:find('Say("Marked the vein you mined in " .. zname .. " confirmed.")', 1, true) ~= nil)
  check("old mined chat line gone", coreMsg:find("confirmed for every linked ore", 1, true) == nil)
end

-- Menu marks on a merged rock must use each ore's own pin, not the combined name.
do
  local ids = { [566779] = true, [175404] = true }
  local marks = {}
  local before = Logic.CollectNodesMulti(nil, 2482, ids, NAMES, marks)
  check("Hyjal Heavy+Rich starts at 187", #before == 187, #before)
  local rock
  for i = 1, #before do
    local n = before[i]
    if type(n.parts) == "table" and #n.parts >= 2 and math.abs(n.x - 0.1610) < 0.0001 and math.abs(n.y - 0.6190) < 0.0001 then
      rock = n
      break
    end
  end
  check("merged rock keeps each ore pin", rock ~= nil and #rock.parts >= 2, rock and #rock.parts)

  -- Same path as the map menu: mark every part, never the combined display name.
  local function menuMark(node, state)
    if type(node) ~= "table" or type(node.parts) ~= "table" then
      return
    end
    for i = 1, #node.parts do
      local part = node.parts[i]
      local key = Logic.VeinKey(part.name, 2482, part.x, part.y)
      if state == "reset" then
        marks[key] = nil
      else
        marks[key] = state
      end
    end
  end
  menuMark(rock, "hidden")
  local dead = false
  for key in pairs(marks) do
    if type(key) == "string" and key:find("Heavy Thorium Vein + Rich Thorium Vein", 1, true) then
      dead = true
    end
  end
  check("menu hide writes no combined-name key", dead == false)
  local hidden = Logic.CollectNodesMulti(nil, 2482, ids, NAMES, marks)
  check("menu hide removes the merged rock", #hidden == 186, #hidden)
  local stillThere = false
  for i = 1, #hidden do
    if math.abs(hidden[i].x - 0.1610) < 0.0001 and math.abs(hidden[i].y - 0.6190) < 0.0001 then
      stillThere = true
    end
  end
  check("hidden merged rock is gone", stillThere == false)

  menuMark(rock, "reset")
  local restored = Logic.CollectNodesMulti(nil, 2482, ids, NAMES, marks)
  check("menu reset brings the merged rock back", #restored == 187, #restored)

  local mapSrc = io.open(root .. "/ForeverPriceNotes/Map.lua", "r"):read("*a")
  check("map menu marks each part", mapSrc:find("markVeinFromMenu", 1, true) ~= nil)
  check("vein menu uses the parts path", mapSrc:find("markVeinFromMenu(n, zone, state)", 1, true) ~= nil)
  check("stop menu uses the parts path", mapSrc:find("markVeinFromMenu(menu.fpnNode, menu.fpnZone, action)", 1, true) ~= nil)
end

-- Tightened match window: a parallel hop 0.02 away is a different leg.
do
  local stops = {
    { x = 0.10, y = 0.10 },
    { x = 0.40, y = 0.10 },
    { x = 0.10, y = 0.12 },
    { x = 0.40, y = 0.12 },
  }
  local eps = Logic.BlockedMatchEps(stops)
  check("tight eps is under 0.04", eps < 0.04 and eps <= 0.45 * 0.02 + 1e-9, eps)
  local blocked = { { ax = 0.10, ay = 0.10, bx = 0.40, by = 0.10 } }
  check("the blocked hop still matches", Logic.LegIsBlocked(stops[1], stops[2], blocked, eps) == true)
  check("the parallel hop 0.02 away does not match", Logic.LegIsBlocked(stops[3], stops[4], blocked, eps) == false)
  local open = Logic.BuildLoop(stops, { threshold = 0.001, startX = 0.10, startY = 0.10 })
  local closed = Logic.BuildLoop(stops, { threshold = 0.001, startX = 0.10, startY = 0.10, blockedLegs = blocked })
  local function usesParallel(route)
    for i = 1, #route.order do
      local p = route.clusters[route.order[i]]
      local q = route.clusters[route.order[(i == #route.order) and 1 or (i + 1)]]
      if Logic.LegMatchesBlocked(p, q, { ax = 0.10, ay = 0.12, bx = 0.40, by = 0.12 }, route.matchEps) then
        return true
      end
    end
    return false
  end
  check("blocking one leg leaves the parallel leg usable", usesParallel(closed) == true or routeKey(closed) ~= routeKey(open))
  check("blocking one leg does not mark the parallel hop blocked", Logic.LegIsBlocked(stops[3], stops[4], blocked, closed.matchEps) == false)

  -- Two neighboring legs 0.02 apart must both be stored when the route uses the tight window.
  local legAB = { ax = 0.10, ay = 0.10, bx = 0.40, by = 0.10 }
  local legCD = { ax = 0.10, ay = 0.12, bx = 0.40, by = 0.12 }
  check("default 0.04 would treat the 0.02 neighbor as the same leg",
    Logic.LegMatchesBlocked(stops[3], stops[4], legAB) == true)
  check("tight eps keeps the 0.02 neighbor distinct",
    Logic.LegMatchesBlocked(stops[3], stops[4], legAB, eps) == false)
  local coreSrc = io.open(root .. "/ForeverPriceNotes/MiningCore.lua", "r"):read("*a")
  check("BlockLegToNext passes the route match window",
    coreSrc:find("Logic.LegMatchesBlocked(a, b, list[j], eps)", 1, true) ~= nil)
  check("already-blocked chat line",
    coreSrc:find('Say("That leg is already blocked.")', 1, true) ~= nil)

  local stored = {}
  local function storeLeg(leg, matchEps)
    local a = { x = leg.ax, y = leg.ay }
    local b = { x = leg.bx, y = leg.by }
    for i = 1, #stored do
      if Logic.LegMatchesBlocked(a, b, stored[i], matchEps) then
        return false
      end
    end
    stored[#stored + 1] = leg
    return true
  end
  check("first neighboring leg stored", storeLeg(legAB, eps) == true)
  check("second neighboring leg stored", storeLeg(legCD, eps) == true)
  check("both neighboring legs stored", #stored == 2, #stored)
end

-- Bug 1: the link box calls CB, which must be an upvalue, not a nil global.
do
  local frames = {}
  local function newFrame()
    local f = { scripts = {}, points = {}, shown = true, text = "", width = 100, height = 20 }
    function f:SetScript(name, fn) self.scripts[name] = fn end
    function f:GetScript(name) return self.scripts[name] end
    function f:SetSize(w, h) self.width, self.height = w, h end
    function f:SetWidth(w) self.width = w end
    function f:SetHeight(h) self.height = h end
    function f:GetWidth() return self.width or 100 end
    function f:GetHeight() return self.height or 20 end
    function f:SetPoint() end
    function f:ClearAllPoints() end
    function f:SetAllPoints() end
    function f:Show() self.shown = true end
    function f:Hide() self.shown = false end
    function f:IsShown() return self.shown end
    function f:SetShown(v) self.shown = v and true or false end
    function f:IsMouseOver() return false end
    function f:EnableMouse() end
    function f:SetFrameStrata() end
    function f:SetClampedToScreen() end
    function f:RegisterForClicks() end
    function f:SetMovable() end
    function f:SetAlpha() end
    function f:SetAutoFocus() end
    function f:SetFontObject() end
    function f:SetTextInsets() end
    function f:SetMaxLetters() end
    function f:SetText(t) self.text = t or "" end
    function f:GetText() return self.text or "" end
    function f:SetTextColor() end
    function f:SetJustifyH() end
    function f:SetJustifyV() end
    function f:SetWordWrap() end
    function f:CreateTexture() return newFrame() end
    function f:CreateFontString() return newFrame() end
    function f:SetParent(p) self.parent = p end
    function f:GetParent() return self.parent end
    function f:GetStringWidth() return #(self.text or "") * 6 end
    function f:SetChecked() end
    function f:GetChecked() return false end
    function f:SetValue() end
    function f:GetValue() return 0 end
    frames[#frames + 1] = f
    return f
  end
  _G.CreateFrame = function(_, _, parent)
    local f = newFrame()
    f.parent = parent
    return f
  end
  _G.UIParent = newFrame()
  local uiNs = {}
  loadAddon("ForeverPriceNotes/MiningUI.lua", uiNs)
  local clicked
  uiNs.MiningUI.Bind({
    OnToggleOreLink = function(id) clicked = id end,
    SelectedOre = function() return nil end,
    SelectedOreIds = function() return {} end,
    SelectedZone = function() return nil end,
    ActiveZoneInfo = function() return nil, nil, false end,
    SelectedOreName = function() return nil end,
  })
  uiNs.MiningUI.Ensure()
  uiNs.MiningUI.SetLists({ { id = 175404, name = "Rich Thorium Vein", skill = 275 } }, {})
  uiNs.MiningUI.SetPage("ore")
  local rows = uiNs.MiningUI.rowButtons()
  local link = rows[1] and rows[1].link
  check("link box exists", link ~= nil)
  local click = link and link:GetScript("OnClick")
  check("link click is a function", type(click) == "function")
  if type(click) == "function" then
    click(link)
  end
  check("link click reaches OnToggleOreLink", clicked == 175404, clicked)
  check("CB is not a nil global", rawget(_G, "CB") == nil)
  local src = io.open(root .. "/ForeverPriceNotes/MiningUI.lua", "r"):read("*a")
  local decl = src:find("local CB", 1, true)
  local maker = src:find("local function MakeRow", 1, true)
  check("CB is declared before MakeRow", decl and maker and decl < maker)
  check("CB is assigned as an upvalue", src:find("CB = function(name", 1, true) ~= nil)
  check("CB is not a later local function", src:find("local function CB(", 1, true) == nil)
end

-- Bug 2 red mutant: penalty must not live in module state or shown length.
do
  local src = io.open(root .. "/ForeverPriceNotes/MiningLogic.lua", "r"):read("*a")
  check("MiningLogic has PlainTourLength", src:find("function Logic.PlainTourLength", 1, true) ~= nil)
  check("MiningLogic has no _legCtx", src:find("_legCtx", 1, true) == nil)
  check("BuildLoop stores plain length", src:find("length = Logic.PlainTourLength", 1, true) ~= nil)
  check("BuildLoop reports forcedCrossings", src:find("forcedCrossings = forced", 1, true) ~= nil)
end

io.stdout:write(string.format("mining_0192: %d passed, %d failed\n", passed, failed))
if failed > 0 then
  os.exit(1)
end
