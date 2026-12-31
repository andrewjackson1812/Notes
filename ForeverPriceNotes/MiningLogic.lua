-- Notes 0.3.35 Mining tab: merged from ForeverMining 0.1.9 Logic.lua.
local _, ns = ...
-- Tables live on the Notes namespace (ns.Mining*); frame names use FPNMining
-- so the standalone ForeverMining addon can stay installed.
-- ForeverMining 0.1.9 — pure route logic (no WoW API).
-- Cluster nodes, then a nearest-neighbor + 2-opt loop.
-- Safe to load in the box Lua 5.1 sim.

ns.MiningLogic = ns.MiningLogic or {}
local Logic = ns.MiningLogic

Logic.DEFAULT_CLUSTER_YARDS = 80
Logic.MAX_TWO_OPT_PASSES = 40
Logic.MINING_TYPE = "Mining"

function Logic.Secret(v, issecret)
    if issecret and issecret(v) == true then
        return true
    end
    return false
end

function Logic.Plain(v, issecret)
    if v == nil then
        return nil
    end
    if Logic.Secret(v, issecret) then
        return nil
    end
    return v
end

-- Public GatherMate2 coordinate format: floor(x*10000+0.5)*1000000 + floor(y*10000+0.5)*100
function Logic.DecodeLoc(id)
    if type(id) ~= "number" then
        return nil, nil
    end
    local x = math.floor(id / 1000000) / 10000
    local y = math.floor((id % 1000000) / 100) / 10000
    return x, y
end

function Logic.MapDistance(a, b, width, height)
    if not a or not b then
        return math.huge
    end
    local dx = (a.x or 0) - (b.x or 0)
    local dy = (a.y or 0) - (b.y or 0)
    if width and height and width > 0 and height > 0 then
        dx = dx * width
        dy = dy * height
    end
    return math.sqrt(dx * dx + dy * dy)
end

-- 0.19.2: built-in per-zone terrain barriers (0..1 map coords) plus
-- player-blocked legs. A crossing leg costs TERRAIN_PENALTY extra so
-- nearest-neighbor and 2-opt walk around the ridge or the blocked hop.
Logic.TERRAIN_PENALTY = 100000
Logic.BLOCKED_LEG_EPS = 0.04
Logic.TERRAIN = {
    -- Mount Hyjal: southern Foothill basin vs the upper central basin
    -- north of Shrine of Aviana. West (x < 0.330) and east (x > 0.680)
    -- stay open so the loop can walk around the ridge.
    [2482] = {
        { 0.3300, 0.5200, 0.4467, 0.5133 },
        { 0.4467, 0.5133, 0.5633, 0.5067 },
        { 0.5633, 0.5067, 0.6800, 0.5000 },
    },
}

local function orient(ax, ay, bx, by, cx, cy)
    return (bx - ax) * (cy - ay) - (by - ay) * (cx - ax)
end

local function onSegment(ax, ay, bx, by, cx, cy)
    return math.min(ax, bx) - 1e-9 <= cx and cx <= math.max(ax, bx) + 1e-9
        and math.min(ay, by) - 1e-9 <= cy and cy <= math.max(ay, by) + 1e-9
end

-- True when segments (x1,y1)-(x2,y2) and (x3,y3)-(x4,y4) cross or touch.
function Logic.SegmentsCross(x1, y1, x2, y2, x3, y3, x4, y4)
    if type(x1) ~= "number" or type(y1) ~= "number" or type(x2) ~= "number" or type(y2) ~= "number"
        or type(x3) ~= "number" or type(y3) ~= "number" or type(x4) ~= "number" or type(y4) ~= "number" then
        return false
    end
    local o1 = orient(x1, y1, x2, y2, x3, y3)
    local o2 = orient(x1, y1, x2, y2, x4, y4)
    local o3 = orient(x3, y3, x4, y4, x1, y1)
    local o4 = orient(x3, y3, x4, y4, x2, y2)
    if ((o1 > 0 and o2 < 0) or (o1 < 0 and o2 > 0))
        and ((o3 > 0 and o4 < 0) or (o3 < 0 and o4 > 0)) then
        return true
    end
    if math.abs(o1) < 1e-12 and onSegment(x1, y1, x2, y2, x3, y3) then
        return true
    end
    if math.abs(o2) < 1e-12 and onSegment(x1, y1, x2, y2, x4, y4) then
        return true
    end
    if math.abs(o3) < 1e-12 and onSegment(x3, y3, x4, y4, x1, y1) then
        return true
    end
    if math.abs(o4) < 1e-12 and onSegment(x3, y3, x4, y4, x2, y2) then
        return true
    end
    return false
end

function Logic.CrossesTerrain(a, b, mapId)
    if type(a) ~= "table" or type(b) ~= "table" or type(mapId) ~= "number" then
        return false
    end
    local barriers = Logic.TERRAIN[mapId]
    if type(barriers) ~= "table" then
        return false
    end
    local ax, ay, bx, by = a.x, a.y, b.x, b.y
    if type(ax) ~= "number" or type(ay) ~= "number" or type(bx) ~= "number" or type(by) ~= "number" then
        return false
    end
    for i = 1, #barriers do
        local s = barriers[i]
        if type(s) == "table" and Logic.SegmentsCross(ax, ay, bx, by, s[1], s[2], s[3], s[4]) then
            return true
        end
    end
    return false
end

local function endpointNear(ax, ay, bx, by, eps)
    local dx, dy = (ax or 0) - (bx or 0), (ay or 0) - (by or 0)
    return (dx * dx + dy * dy) <= (eps * eps)
end

-- Match a stored blocked leg to a candidate hop, either direction, each
-- endpoint within eps map units (default BLOCKED_LEG_EPS).
function Logic.LegMatchesBlocked(a, b, leg, eps)
    if type(a) ~= "table" or type(b) ~= "table" or type(leg) ~= "table" then
        return false
    end
    eps = tonumber(eps) or Logic.BLOCKED_LEG_EPS
    local ax, ay, bx, by = a.x, a.y, b.x, b.y
    local lax, lay, lbx, lby = leg.ax, leg.ay, leg.bx, leg.by
    if type(ax) ~= "number" or type(bx) ~= "number" or type(lax) ~= "number" or type(lbx) ~= "number" then
        return false
    end
    if endpointNear(ax, ay, lax, lay, eps) and endpointNear(bx, by, lbx, lby, eps) then
        return true
    end
    if endpointNear(ax, ay, lbx, lby, eps) and endpointNear(bx, by, lax, lay, eps) then
        return true
    end
    return false
end

function Logic.LegIsBlocked(a, b, blocked, eps)
    if type(blocked) ~= "table" then
        return false
    end
    for i = 1, #blocked do
        if Logic.LegMatchesBlocked(a, b, blocked[i], eps) then
            return true
        end
    end
    return false
end

-- Stops can sit 0.02 apart. A fixed 0.04 window then treats several
-- different hops as the same blocked leg. Use the smaller of the default
-- window and 45% of the closest pair of stops.
function Logic.BlockedMatchEps(points)
    local gap
    if type(points) == "table" then
        for i = 1, #points do
            local a = points[i]
            if type(a) == "table" and type(a.x) == "number" and type(a.y) == "number" then
                for j = i + 1, #points do
                    local b = points[j]
                    if type(b) == "table" and type(b.x) == "number" and type(b.y) == "number" then
                        local dx, dy = a.x - b.x, a.y - b.y
                        local d = math.sqrt(dx * dx + dy * dy)
                        if d > 1e-9 and (not gap or d < gap) then
                            gap = d
                        end
                    end
                end
            end
        end
    end
    local cap = Logic.BLOCKED_LEG_EPS or 0.04
    if not gap then
        return cap
    end
    local tight = 0.45 * gap
    if tight < cap then
        return tight
    end
    return cap
end

function Logic.LegCost(a, b, distFn, mapId, blocked, eps)
    local d
    if type(distFn) == "function" then
        d = distFn(a, b)
    else
        d = Logic.MapDistance(a, b)
    end
    if type(d) ~= "number" then
        d = math.huge
    end
    if Logic.CrossesTerrain(a, b, mapId) or Logic.LegIsBlocked(a, b, blocked, eps) then
        d = d + (Logic.TERRAIN_PENALTY or 100000)
    end
    return d
end

function Logic.Cluster(points, distFn, threshold)
    local clusters = {}
    if type(points) ~= "table" or #points == 0 then
        return clusters
    end
    local n = #points
    local used = {}
    for i = 1, n do
        if not used[i] then
            local members = { i }
            used[i] = true
            local changed = true
            while changed do
                changed = false
                for j = 1, n do
                    if not used[j] then
                        for m = 1, #members do
                            if distFn(points[j], points[members[m]]) <= threshold then
                                members[#members + 1] = j
                                used[j] = true
                                changed = true
                                break
                            end
                        end
                    end
                end
            end
            local sx, sy = 0, 0
            for m = 1, #members do
                sx = sx + (points[members[m]].x or 0)
                sy = sy + (points[members[m]].y or 0)
            end
            clusters[#clusters + 1] = {
                x = sx / #members,
                y = sy / #members,
                count = #members,
                members = members,
            }
        end
    end
    return clusters
end

-- Straight-line length. Never adds TERRAIN_PENALTY.
function Logic.PlainTourLength(points, order, distFn)
    local n = type(order) == "table" and #order or 0
    if n < 2 or type(points) ~= "table" then
        return 0
    end
    local step = distFn
    if type(step) ~= "function" then
        step = function(a, b)
            return Logic.MapDistance(a, b)
        end
    end
    local s = 0
    for i = 1, n do
        local nxt = i == n and 1 or (i + 1)
        local d = step(points[order[i]], points[order[nxt]])
        if type(d) == "number" then
            s = s + d
        end
    end
    return s
end

-- costFn, when passed, is the local penalty function for this build only.
-- With no costFn the length is the plain distance.
function Logic.TourLength(points, order, distFn, costFn)
    if type(costFn) ~= "function" then
        return Logic.PlainTourLength(points, order, distFn)
    end
    local n = type(order) == "table" and #order or 0
    if n < 2 or type(points) ~= "table" then
        return 0
    end
    local s = 0
    for i = 1, n do
        local nxt = i == n and 1 or (i + 1)
        s = s + costFn(points[order[i]], points[order[nxt]])
    end
    return s
end

function Logic.NearestNeighbor(points, distFn, start, costFn)
    local n = #points
    local order = {}
    if n == 0 then
        return order
    end
    if not start or start < 1 or start > n then
        start = 1
    end
    local step = costFn
    if type(step) ~= "function" then
        step = distFn
    end
    local used = {}
    order[1] = start
    used[start] = true
    for _ = 2, n do
        local last = order[#order]
        local best, bestD = nil, math.huge
        for i = 1, n do
            if not used[i] then
                local d = step(points[last], points[i])
                if d < bestD then
                    best = i
                    bestD = d
                end
            end
        end
        if not best then
            break
        end
        order[#order + 1] = best
        used[best] = true
    end
    return order
end

local function reverseSegment(order, i, j)
    -- Reverse order[i] through order[j] inclusive (1-based, no wrap).
    while i < j do
        order[i], order[j] = order[j], order[i]
        i = i + 1
        j = j - 1
    end
end

function Logic.TwoOpt(points, order, distFn, maxPasses, costFn)
    local n = #order
    if n < 4 then
        return order
    end
    maxPasses = maxPasses or Logic.MAX_TWO_OPT_PASSES
    local step = costFn
    if type(step) ~= "function" then
        step = distFn
    end
    for _ = 1, maxPasses do
        local improved = false
        for i = 1, n - 2 do
            local i2 = i + 1
            for j = i + 2, n do
                if not (i == 1 and j == n) then
                    local j2 = (j == n) and 1 or (j + 1)
                    local a, b = points[order[i]], points[order[i2]]
                    local c, d = points[order[j]], points[order[j2]]
                    local current = step(a, b) + step(c, d)
                    local swapped = step(a, c) + step(b, d)
                    if swapped + 1e-9 < current then
                        reverseSegment(order, i2, j)
                        improved = true
                    end
                end
            end
        end
        if not improved then
            break
        end
    end
    return order
end

function Logic.NearestIndex(points, x, y, distFn)
    local best, bestD = 1, math.huge
    local probe = { x = x, y = y }
    for i = 1, #points do
        local d = distFn(probe, points[i])
        if d < bestD then
            best = i
            bestD = d
        end
    end
    return best, bestD
end

function Logic.EmptyMessage(oreName, zoneName, gmLoaded)
    if not gmLoaded then
        return "GatherMate2 is not loaded. Routes use GatherMate2 when it has nodes; otherwise this addon "
            .. "can use Wowhead Forever object-map coordinates that have a source tag."
    end
    local ore = oreName or "that ore"
    local zone = zoneName or "this zone"
    return "GatherMate2 has no " .. ore .. " nodes in " .. zone .. "."
end

function Logic.BuildLoop(nodes, opts)
    opts = opts or {}
    local width, height = opts.width, opts.height
    local hasSize = width and height and width > 0 and height > 0
    local threshold
    if opts.threshold then
        threshold = opts.threshold
    elseif hasSize then
        threshold = Logic.DEFAULT_CLUSTER_YARDS
    else
        threshold = 0.04
    end
    local distFn = function(a, b)
        return Logic.MapDistance(a, b, width, height)
    end
    if type(nodes) ~= "table" or #nodes == 0 then
        return {
            clusters = {},
            order = {},
            length = 0,
            nodeCount = 0,
            clusterCount = 0,
            forcedCrossings = 0,
            message = opts.emptyMessage or Logic.EmptyMessage(opts.oreName, opts.zoneName, opts.gmLoaded ~= false),
        }
    end
    local clusters = Logic.Cluster(nodes, distFn, threshold)
    local matchEps = Logic.BlockedMatchEps(clusters)
    local costFn = function(a, b)
        return Logic.LegCost(a, b, distFn, opts.mapId, opts.blockedLegs, matchEps)
    end
    local start = 1
    if opts.startX and opts.startY then
        start = Logic.NearestIndex(clusters, opts.startX, opts.startY, distFn)
    end
    local order = Logic.NearestNeighbor(clusters, distFn, start, costFn)
    order = Logic.TwoOpt(clusters, order, distFn, opts.maxPasses or Logic.MAX_TWO_OPT_PASSES, costFn)
    local forced = 0
    if #order >= 2 then
        for i = 1, #order do
            local nxt = i == #order and 1 or (i + 1)
            local a, b = clusters[order[i]], clusters[order[nxt]]
            if Logic.CrossesTerrain(a, b, opts.mapId) or Logic.LegIsBlocked(a, b, opts.blockedLegs, matchEps) then
                forced = forced + 1
            end
        end
    end
    return {
        clusters = clusters,
        order = order,
        -- Shown length is plain yards. The penalty only steers the loop.
        length = Logic.PlainTourLength(clusters, order, distFn),
        nodeCount = #nodes,
        clusterCount = #clusters,
        forcedCrossings = forced,
        matchEps = matchEps,
        message = nil,
        usedYards = hasSize and true or false,
        threshold = threshold,
    }
end

-- Required Mining skill for a node name.
-- Classic-era stems (Copper through Rich Thorium, plus Dark Iron, Incendicite,
-- and Lesser Bloodstone) keep the Classic thresholds, which Wowhead Forever
-- object tooltips still show as Requires Mining (N).
-- Forever-specific stems were added in 0.1.8 from Wowhead Forever tooltips
-- fetched 25 Nov 2026. More specific stems are tested first so
-- "heavy thorium" / "hakkari thorium" do not inherit 245 or 275,
-- "fool's gold" does not inherit 155, "heavy thorium" does not inherit
-- 245 or 275, "cold iron" is matched before the generic iron stem, and
-- "poor copper" matches before "copper".
-- Pyrite, Bauxite, and Pitchblende are scarce drops, not veins; they
-- return nil and must not be given a mining skill.
local UNKNOWN_STEMS = {
    "pyrite",
    "bauxite",
    "pitchblende",
}

-- Lowercase stems only; more specific stems must come before generic ones.
local SKILL_STEMS = {
    { "lesser bloodstone", 155 },
    { "incendicite", 65 },
    { "dark iron", 230 },
    { "truesilver", 230 },
    { "heavy thorium", 300 },
    { "hakkari thorium", 275 },
    { "rich thorium", 275 },
    { "small thorium", 245 },
    { "greater moonstone", 245 },
    { "moonstone", 245 },
    { "starsilver", 245 },
    { "fool's gold", 175 },
    { "fools gold", 175 },
    { "obsidian", 305 },
    { "indurium", 150 },
    { "cold iron", 125 },
    { "mithril", 175 },
    { "gold", 155 },
    { "silver", 75 },
    { "iron", 125 },
    { "tin", 65 },
    { "poor copper", 1 },
    { "amber", 1 },
    { "copper", 1 },
}

function Logic.MiningSkill(name)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    local n = string.lower(name)
    for i = 1, #UNKNOWN_STEMS do
        if string.find(n, UNKNOWN_STEMS[i], 1, true) then
            return nil
        end
    end
    for i = 1, #SKILL_STEMS do
        local stem, skill = SKILL_STEMS[i][1], SKILL_STEMS[i][2]
        if string.find(n, stem, 1, true) then
            return skill
        end
    end
    return nil
end

function Logic.FormatOreName(name, skill)
    local label = name or "that ore"
    if type(skill) == "number" then
        return label .. " (" .. tostring(skill) .. ")"
    end
    return label
end

function Logic.SortOreTypes(list)
    if type(list) ~= "table" then
        return list
    end
    for i = 1, #list do
        local item = list[i]
        if type(item) == "table" then
            if item.skill == nil then
                item.skill = Logic.MiningSkill(item.name)
            end
            if item.zoneText == nil then
                item.zoneText = Logic.OreZoneSummary(item.name)
            end
            if item.zoneTooltip == nil then
                item.zoneTooltip = Logic.OreZoneTooltip(item.name)
            end
        end
    end
    table.sort(list, function(a, b)
        local sa, sb = a and a.skill, b and b.skill
        local aKnown = type(sa) == "number"
        local bKnown = type(sb) == "number"
        if aKnown and bKnown and sa ~= sb then
            return sa > sb
        end
        if aKnown ~= bKnown then
            return aKnown
        end
        return (a and a.name or "") < (b and b.name or "")
    end)
    return list
end


-- Catalog of Forever (and requested special) ores: zones and optional
-- Wowhead-sourced coordinates. Loaded from OreData.lua.
local function Catalog()
    local data = ns.MiningOreData
    if type(data) == "table" and type(data.Catalog) == "table" then
        return data.Catalog
    end
    return nil
end

local function NameFold(name)
    if type(name) ~= "string" then
        return ""
    end
    return string.lower(name)
end
Logic.NameFold = NameFold

function Logic.CatalogEntry(name)
    local cat = Catalog()
    if not cat or type(name) ~= "string" or name == "" then
        return nil
    end
    local n = NameFold(name)
    for i = 1, #cat do
        local e = cat[i]
        if type(e) == "table" and NameFold(e.name) == n then
            return e
        end
    end
    -- Stem fallback: "Greater Moonstone Formation" vs a shorter query.
    local best, bestLen
    for i = 1, #cat do
        local e = cat[i]
        local en = e and NameFold(e.name) or ""
        if en ~= "" and (string.find(n, en, 1, true) or string.find(en, n, 1, true)) then
            if not bestLen or #en > bestLen then
                best, bestLen = e, #en
            end
        end
    end
    return best
end

function Logic.OreZoneList(name)
    local e = Logic.CatalogEntry(name)
    local list = {}
    if not e or type(e.zones) ~= "table" then
        return list
    end
    for i = 1, #e.zones do
        local z = e.zones[i]
        if type(z) == "table" and type(z.id) == "number" then
            list[#list + 1] = {
                id = z.id,
                name = z.name or "Unknown zone",
                hasCoords = z.hasCoords == true,
                fromCatalog = true,
                confirmed = z.confirmed,
                unconfirmed = z.unconfirmed,
            }
        end
    end
    return list
end

function Logic.OreZoneSummary(name)
    local list = Logic.OreZoneList(name)
    if #list == 0 then
        return nil
    end
    if #list == 1 then
        local tag = list[1].hasCoords and "route data" or "zones only"
        return (list[1].name or "a zone") .. " (" .. tag .. ")"
    end
    local routed, only = 0, 0
    for i = 1, #list do
        if list[i].hasCoords then
            routed = routed + 1
        else
            only = only + 1
        end
    end
    local first = list[1].name or "a zone"
    if routed > 0 and only == 0 then
        return first .. " and " .. tostring(#list - 1) .. " more (route data)"
    end
    if routed == 0 then
        return first .. " and " .. tostring(#list - 1) .. " more (zones only)"
    end
    return first .. " and " .. tostring(#list - 1) .. " more"
end

function Logic.OreZoneTooltip(name)
    local list = Logic.OreZoneList(name)
    if #list == 0 then
        return nil
    end
    local lines = {}
    for i = 1, #list do
        local tag = list[i].hasCoords and "route data" or "zones only"
        lines[#lines + 1] = (list[i].name or "Unknown zone") .. " (" .. tag .. ")"
    end
    return table.concat(lines, "\n")
end

function Logic.FallbackNodes(name, mapID)
    local nodes = {}
    local e = Logic.CatalogEntry(name)
    if not e or type(e.coords) ~= "table" or type(mapID) ~= "number" then
        return nodes
    end
    local pts = e.coords[mapID]
    if type(pts) ~= "table" then
        return nodes
    end
    for i = 1, #pts do
        local p = pts[i]
        if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" and type(p.source) == "string" and
            p.source ~= "" then
            if p.x >= 0 and p.x <= 1 and p.y >= 0 and p.y <= 1 then
                nodes[#nodes + 1] = {
                    x = p.x,
                    y = p.y,
                    source = p.source,
                    objectId = p.objectId,
                    name = e.name,
                    unconfirmed = p.unconfirmed == true or nil,
                }
            end
        end
    end
    return nodes
end

function Logic.EachCatalogCoord(visitor)
    if type(visitor) ~= "function" then
        return
    end
    local cat = Catalog()
    if not cat then
        return
    end
    for i = 1, #cat do
        local e = cat[i]
        if type(e) == "table" and type(e.coords) == "table" then
            for mapID, pts in pairs(e.coords) do
                if type(pts) == "table" then
                    for j = 1, #pts do
                        visitor(e, mapID, pts[j])
                    end
                end
            end
        end
    end
end

function Logic.MergeZoneLists(primary, catalogZones)
    local list, seen = {}, {}
    local function add(z)
        if type(z) ~= "table" or type(z.id) ~= "number" or seen[z.id] then
            return
        end
        seen[z.id] = true
        list[#list + 1] = z
    end
    if type(primary) == "table" then
        for i = 1, #primary do
            add(primary[i])
        end
    end
    if type(catalogZones) == "table" then
        for i = 1, #catalogZones do
            local z = catalogZones[i]
            if type(z) == "table" and type(z.id) == "number" and not seen[z.id] then
                add({
                    id = z.id,
                    name = z.name,
                    hasCoords = z.hasCoords,
                    fromCatalog = true,
                    confirmed = z.confirmed,
                    unconfirmed = z.unconfirmed,
                })
            end
        end
    end
    table.sort(list, function(a, b)
        return (a.name or "") < (b.name or "")
    end)
    return list
end

function Logic.NodeSourceSummary(nodes)
    if type(nodes) ~= "table" or #nodes == 0 then
        return nil
    end
    local wow, gm, nodeName = 0, 0, nil
    for i = 1, #nodes do
        local s = nodes[i] and nodes[i].source
        if s == "gathermate2" then
            gm = gm + 1
        elseif type(s) == "string" and s ~= "" then
            wow = wow + 1
            if type(nodes[i].name) == "string" and nodes[i].name ~= "" then
                nodeName = nodeName or nodes[i].name
            end
        else
            gm = gm + 1
        end
    end
    if wow > 0 and gm == 0 then
        -- 0.3.37: names, never numbers (no raw object ID on screen).
        if nodeName then
            return "Coordinates are from the Wowhead Forever map of " .. nodeName .. ", not from GatherMate2."
        end
        return "Coordinates are from a Wowhead Forever object map, not from GatherMate2."
    end
    return nil
end

-- Build the ore picker from GatherMate2's Forever (Vanilla locale) mining types,
-- not a hardcoded list. Union with node IDs actually present in the mining DB
-- so a future Forever-only type still appears once it has been recorded or imported.
function Logic.MiningTypes(gm, vanillaLocale, presentIds)
    local list, seen = {}, {}
    if type(gm) ~= "table" then
        return list
    end
    local function add(id, name)
        if type(id) == "number" and not seen[id] then
            seen[id] = true
            list[#list + 1] = { id = id, name = name or "Unknown ore" }
        end
    end
    if type(vanillaLocale) == "table" and type(gm.GetIDForNode) == "function" then
        for name, _ in pairs(vanillaLocale) do
            if type(name) == "string" then
                local id = gm:GetIDForNode(Logic.MINING_TYPE, name)
                if type(id) == "number" then
                    local display = name
                    if type(gm.GetNameForNode) == "function" then
                        display = gm:GetNameForNode(Logic.MINING_TYPE, id) or name
                    end
                    add(id, display)
                end
            end
        end
    end
    if type(presentIds) == "table" then
        for id, name in pairs(presentIds) do
            if type(id) == "number" then
                local display = name
                if type(display) ~= "string" and type(gm.GetNameForNode) == "function" then
                    display = gm:GetNameForNode(Logic.MINING_TYPE, id)
                end
                add(id, display)
            end
        end
    end
    -- Known Forever ores (and requested special nodes) appear even when
    -- GatherMate2 has not recorded them yet. Match by name so a later
    -- GatherMate2 id wins over the catalog object id.
    local cat = Catalog()
    if cat then
        local byName = {}
        for i = 1, #list do
            if list[i].name then
                byName[NameFold(list[i].name)] = true
            end
        end
        for i = 1, #cat do
            local e = cat[i]
            if type(e) == "table" and type(e.name) == "string" and type(e.objectId) == "number" then
                if not byName[NameFold(e.name)] then
                    add(e.objectId, e.name)
                    byName[NameFold(e.name)] = true
                end
            end
        end
    end
    return Logic.SortOreTypes(list)
end

function Logic.CollectNodes(gm, zone, oreId, oreName, marks)
    local nodes = {}
    if type(gm) == "table" and type(gm.GetNodesForZone) == "function" and zone and oreId then
        for coord, nodeID in gm:GetNodesForZone(zone, Logic.MINING_TYPE, true) do
            if nodeID == oreId and type(coord) == "number" then
                local x, y
                if type(gm.DecodeLoc) == "function" then
                    x, y = gm:DecodeLoc(coord)
                else
                    x, y = Logic.DecodeLoc(coord)
                end
                if type(x) == "number" and type(y) == "number" then
                    nodes[#nodes + 1] = { x = x, y = y, coord = coord, source = "gathermate2" }
                end
            end
        end
    end
    -- When GatherMate2 has no points for this ore and zone, use Wowhead
    -- Forever object-map coordinates that carry a source tag. Never invent.
    if #nodes == 0 and type(oreName) == "string" and type(zone) == "number" then
        local fb = Logic.RouteNodes(oreName, zone, marks)
        for i = 1, #fb do
            nodes[#nodes + 1] = fb[i]
        end
    end
    return nodes
end

-- Sorted ore ids from a set { [oreId] = true } or an array of ids.
function Logic.OreIdList(oreIds)
    local list, seen = {}, {}
    if type(oreIds) ~= "table" then
        return list
    end
    for k, v in pairs(oreIds) do
        local id
        if type(k) == "number" and v == true then
            id = k
        elseif type(k) == "number" and type(v) == "number" and k >= 1 and math.floor(k) == k and oreIds[1] ~= nil then
            id = v
        elseif type(v) == "number" and oreIds[1] ~= nil then
            id = v
        end
        if type(id) == "number" and not seen[id] then
            seen[id] = true
            list[#list + 1] = id
        end
    end
    table.sort(list)
    return list
end

function Logic.OreSelectionKey(oreIds)
    local list = Logic.OreIdList(oreIds)
    if #list == 0 then
        return ""
    end
    local parts = {}
    for i = 1, #list do
        parts[i] = tostring(list[i])
    end
    return table.concat(parts, ",")
end

function Logic.OreSelectionLabel(oreIds, oreNames)
    local list = Logic.OreIdList(oreIds)
    if #list == 0 then
        return nil
    end
    local names = {}
    for i = 1, #list do
        local id = list[i]
        local name
        if type(oreNames) == "function" then
            name = oreNames(id)
        elseif type(oreNames) == "table" then
            name = oreNames[id]
        end
        names[i] = (type(name) == "string" and name ~= "") and name or "Unknown ore"
    end
    table.sort(names)
    if #names == 1 then
        return names[1]
    end
    if #names == 2 then
        return names[1] .. " + " .. names[2]
    end
    return tostring(#names) .. " ores"
end

-- Copy db.oreId into db.oreIds when the set is missing or empty, then
-- keep db.oreId pointing at a primary ore that is still in the set.
function Logic.NormalizeOreIds(db)
    if type(db) ~= "table" then
        return db
    end
    if type(db.oreIds) ~= "table" then
        db.oreIds = {}
    end
    local n = 0
    for id, on in pairs(db.oreIds) do
        if type(id) == "number" and on then
            n = n + 1
        else
            db.oreIds[id] = nil
        end
    end
    if n == 0 and type(db.oreId) == "number" then
        db.oreIds[db.oreId] = true
        n = 1
    end
    -- A non-empty oreIds set that does not contain the saved primary ore
    -- is stale (a downgrade wrote oreId, then the addon was upgraded again).
    if type(db.oreId) == "number" and n > 0 and not db.oreIds[db.oreId] then
        db.oreIds = { [db.oreId] = true }
        return db
    end
    if type(db.oreId) ~= "number" or not db.oreIds[db.oreId] then
        local primary
        for id, on in pairs(db.oreIds) do
            if on and (not primary or id < primary) then
                primary = id
            end
        end
        db.oreId = primary
    end
    return db
end
Logic.SyncOreSelection = Logic.NormalizeOreIds

local function OreNameOf(oreNames, oreId)
    if type(oreNames) == "function" then
        return oreNames(oreId)
    end
    if type(oreNames) == "table" then
        return oreNames[oreId]
    end
    return nil
end

-- Two catalog pins this close are the same rock (Heavy and Rich Thorium
-- share many Mount Hyjal spots).
Logic.SHARED_SPOT = 0.002

local function attachOre(node, oreId, oreName)
    node.oreIds = node.oreIds or {}
    if type(node.oreNames) ~= "table" then
        node.oreNames = {}
    end
    if type(oreId) == "number" then
        node.oreIds[oreId] = true
        if node.oreId == nil then
            node.oreId = oreId
        end
    end
    if type(oreName) == "string" and oreName ~= "" then
        local seen = false
        for i = 1, #node.oreNames do
            if node.oreNames[i] == oreName then
                seen = true
                break
            end
        end
        if not seen then
            node.oreNames[#node.oreNames + 1] = oreName
        end
    end
    if #node.oreNames > 1 then
        local names = {}
        for i = 1, #node.oreNames do
            names[i] = node.oreNames[i]
        end
        table.sort(names)
        node.oreNames = names
        node.oreName = table.concat(names, " + ")
        node.name = node.oreName
    elseif node.oreNames[1] then
        node.oreName = node.oreName or node.oreNames[1]
        node.name = node.name or node.oreName
    end
end

local function sameSpot(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    local dx = (a.x or 0) - (b.x or 0)
    local dy = (a.y or 0) - (b.y or 0)
    local eps = Logic.SHARED_SPOT or 0.002
    return dx * dx + dy * dy <= eps * eps
end

-- Collect nodes for every linked ore. Each node is tagged with oreId
-- and oreName. Spots within SHARED_SPOT of another linked ore collapse
-- to one physical vein that still lists every ore there. Single-ore
-- callers keep using CollectNodes.
-- Same sources as CollectNodes, but hidden catalog pins stay in the list
-- so a merge can see a "Not here" mark on either linked ore.
local function CollectNodesForMerge(gm, zone, oreId, oreName, marks)
    local nodes = {}
    if type(gm) == "table" and type(gm.GetNodesForZone) == "function" and zone and oreId then
        for coord, nodeID in gm:GetNodesForZone(zone, Logic.MINING_TYPE, true) do
            if nodeID == oreId and type(coord) == "number" then
                local x, y
                if type(gm.DecodeLoc) == "function" then
                    x, y = gm:DecodeLoc(coord)
                else
                    x, y = Logic.DecodeLoc(coord)
                end
                if type(x) == "number" and type(y) == "number" then
                    nodes[#nodes + 1] = { x = x, y = y, coord = coord, source = "gathermate2" }
                end
            end
        end
    end
    if #nodes == 0 and type(oreName) == "string" and type(zone) == "number" then
        local fb = Logic.FallbackNodes(oreName, zone)
        Logic.ApplyVeinMarks(fb, marks, oreName, zone)
        for i = 1, #fb do
            nodes[#nodes + 1] = fb[i]
        end
    end
    return nodes
end

function Logic.CollectNodesMulti(gm, zone, oreIds, oreNames, marks)
    local nodes = {}
    local list = Logic.OreIdList(oreIds)
    for i = 1, #list do
        local oreId = list[i]
        local oreName = OreNameOf(oreNames, oreId)
        local part = CollectNodesForMerge(gm, zone, oreId, oreName, marks)
        for j = 1, #part do
            local src = part[j]
            local node = {
                x = src.x,
                y = src.y,
                coord = src.coord,
                source = src.source,
                objectId = src.objectId,
                name = src.name or oreName,
                unconfirmed = src.unconfirmed,
                hidden = src.hidden,
                playerConfirmed = src.playerConfirmed,
                oreId = oreId,
                oreName = oreName or src.name,
            }
            attachOre(node, oreId, node.oreName)
            -- Keep each ore's own pin. The merged display name is not a mark key.
            node.parts = {
                { name = oreName or src.name, x = src.x, y = src.y, oreId = oreId },
            }
            local merged
            if type(oreId) == "number" then
                for k = 1, #nodes do
                    local prev = nodes[k]
                    if sameSpot(prev, node) and type(prev.oreIds) == "table" and not prev.oreIds[oreId] then
                        merged = prev
                        break
                    end
                end
            end
            if merged then
                attachOre(merged, oreId, node.oreName)
                -- A confirmed pin stays confirmed even if the other ore's
                -- pin at this rock is one-source. A hide mark on either
                -- pin hides the merged rock, whichever ore loaded first.
                if node.playerConfirmed or merged.playerConfirmed then
                    merged.playerConfirmed = true
                end
                local mergedConfirmed = merged.playerConfirmed or not merged.unconfirmed
                local nodeConfirmed = node.playerConfirmed or not node.unconfirmed
                if mergedConfirmed or nodeConfirmed then
                    merged.unconfirmed = nil
                else
                    merged.unconfirmed = true
                end
                if node.hidden or merged.hidden then
                    merged.hidden = true
                end
                if type(merged.parts) ~= "table" then
                    merged.parts = {}
                end
                for p = 1, #node.parts do
                    merged.parts[#merged.parts + 1] = node.parts[p]
                end
            else
                nodes[#nodes + 1] = node
            end
        end
    end
    local visible = {}
    for i = 1, #nodes do
        if not nodes[i].hidden then
            visible[#visible + 1] = nodes[i]
        end
    end
    return visible
end

-- Per-stop ore counts, e.g. "Rich Thorium Vein (3), Heavy Thorium Vein (2)".
function Logic.StopOreBreakdown(cluster, nodes)
    if type(cluster) ~= "table" or type(cluster.members) ~= "table" or type(nodes) ~= "table" then
        return nil
    end
    local counts, names = {}, {}
    for m = 1, #cluster.members do
        local n = nodes[cluster.members[m]]
        if type(n) == "table" then
            local listed
            if type(n.oreNames) == "table" and #n.oreNames > 0 then
                listed = n.oreNames
            else
                listed = { n.oreName or n.name or "Vein" }
            end
            for t = 1, #listed do
                local name = listed[t]
                if not counts[name] then
                    counts[name] = 0
                    names[#names + 1] = name
                end
                counts[name] = counts[name] + 1
            end
        end
    end
    if #names == 0 then
        return nil
    end
    table.sort(names, function(a, b)
        if counts[a] ~= counts[b] then
            return counts[a] > counts[b]
        end
        return a < b
    end)
    local parts = {}
    for i = 1, #names do
        parts[i] = names[i] .. " (" .. tostring(counts[names[i]]) .. ")"
    end
    return table.concat(parts, ", ")
end

function Logic.MatchOre(types, query)
    if type(types) ~= "table" or type(query) ~= "string" or query == "" then
        return nil
    end
    local q = string.lower(query)
    local exact, prefix, partial
    for i = 1, #types do
        local name = string.lower(types[i].name or "")
        if name == q or tostring(types[i].id) == query then
            exact = types[i]
            break
        end
        if not prefix and string.sub(name, 1, #q) == q then
            prefix = types[i]
        end
        if not partial and string.find(name, q, 1, true) then
            partial = types[i]
        end
    end
    return exact or prefix or partial
end

function Logic.MatchZone(zones, query)
    if type(zones) ~= "table" or type(query) ~= "string" or query == "" then
        return nil
    end
    local q = string.lower(query)
    local exact, prefix, partial
    for i = 1, #zones do
        local name = string.lower(zones[i].name or "")
        local idStr = tostring(zones[i].id)
        if name == q or idStr == query then
            exact = zones[i]
            break
        end
        if not prefix and string.sub(name, 1, #q) == q then
            prefix = zones[i]
        end
        if not partial and string.find(name, q, 1, true) then
            partial = zones[i]
        end
    end
    return exact or prefix or partial
end

-- Clip the segment (x1,y1)-(x2,y2) to the disk of radius r centered at (cx,cy).
-- Returns the two clipped endpoints, or nil if the segment misses the disk
-- (including a tangent that collapses to a single point).
function Logic.ClipSegmentToCircle(x1, y1, x2, y2, cx, cy, r)
    if type(x1) ~= "number" or type(y1) ~= "number"
        or type(x2) ~= "number" or type(y2) ~= "number"
        or type(cx) ~= "number" or type(cy) ~= "number"
        or type(r) ~= "number" or r <= 0 then
        return nil
    end
    local fx, fy = x1 - cx, y1 - cy
    local dx, dy = x2 - x1, y2 - y1
    local r2 = r * r
    local a = dx * dx + dy * dy
    if a < 1e-12 then
        if fx * fx + fy * fy <= r2 then
            return x1, y1, x2, y2
        end
        return nil
    end
    -- |F + t D|^2 = r^2  =>  (D·D) t^2 + 2(F·D) t + (F·F - r^2) = 0
    local b = 2 * (fx * dx + fy * dy)
    local c = fx * fx + fy * fy - r2
    local disc = b * b - 4 * a * c
    if disc < 0 then
        if c <= 0 then
            return x1, y1, x2, y2
        end
        return nil
    end
    local s = math.sqrt(disc)
    local inv = 1 / (2 * a)
    local t0 = (-b - s) * inv
    local t1 = (-b + s) * inv
    if t0 > t1 then
        t0, t1 = t1, t0
    end
    local u0 = t0
    if u0 < 0 then
        u0 = 0
    end
    local u1 = t1
    if u1 > 1 then
        u1 = 1
    end
    if u0 > u1 then
        return nil
    end
    local sx1 = x1 + dx * u0
    local sy1 = y1 + dy * u0
    local sx2 = x1 + dx * u1
    local sy2 = y1 + dy * u1
    local lx, ly = sx2 - sx1, sy2 - sy1
    if lx * lx + ly * ly < 1e-8 then
        return nil
    end
    return sx1, sy1, sx2, sy2
end

Logic.ARROW_SCALE_MIN = 50
Logic.ARROW_SCALE_MAX = 200
Logic.ARROW_SCALE_DEFAULT = 100
Logic.ARROW_ALPHA_MIN = 10
Logic.ARROW_ALPHA_MAX = 100
Logic.ARROW_ALPHA_DEFAULT = 100
Logic.ARROW_ARRIVE_YARDS = 10

function Logic.ClampNumber(n, lo, hi, default)
    if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
        return default
    end
    if n < lo then
        return lo
    end
    if n > hi then
        return hi
    end
    return n
end

function Logic.ClampArrowScale(n)
    return Logic.ClampNumber(n, Logic.ARROW_SCALE_MIN, Logic.ARROW_SCALE_MAX, Logic.ARROW_SCALE_DEFAULT)
end

function Logic.ClampArrowAlpha(n)
    return Logic.ClampNumber(n, Logic.ARROW_ALPHA_MIN, Logic.ARROW_ALPHA_MAX, Logic.ARROW_ALPHA_DEFAULT)
end

-- 0.20.7: minimap route overlay opacity (lines and hollow node outlines).
Logic.MINIMAP_ALPHA_MIN = 0.1
Logic.MINIMAP_ALPHA_MAX = 1.0
Logic.MINIMAP_ALPHA_DEFAULT = 0.6
Logic.MINIMAP_ALPHA_STEP = 0.05
Logic.MINI_NODE_SIZE = 12
Logic.MINI_NODE_STROKE = 2
Logic.MINI_NODE_RADIUS = 6

function Logic.ClampMinimapAlpha(n)
    n = tonumber(n)
    if type(n) ~= "number" or n ~= n or n == math.huge or n == -math.huge then
        return Logic.MINIMAP_ALPHA_DEFAULT
    end
    if n < Logic.MINIMAP_ALPHA_MIN then
        n = Logic.MINIMAP_ALPHA_MIN
    elseif n > Logic.MINIMAP_ALPHA_MAX then
        n = Logic.MINIMAP_ALPHA_MAX
    end
    local step = Logic.MINIMAP_ALPHA_STEP
    n = math.floor(n / step + 0.5) * step
    n = math.floor(n * 100 + 0.5) / 100
    if n < Logic.MINIMAP_ALPHA_MIN then
        return Logic.MINIMAP_ALPHA_MIN
    end
    if n > Logic.MINIMAP_ALPHA_MAX then
        return Logic.MINIMAP_ALPHA_MAX
    end
    return n
end

-- Distance from a square-outline center to the edge along unit direction
-- (ux, uy). halfSize is half the marker width. Lines meet the outline edge.
-- True when every corner of the axis-aligned square centered at (sx, sy)
-- with half-size `half` lies inside the circle at (cx, cy) radius r.
function Logic.MiniNodeSquareFits(sx, sy, half, cx, cy, r)
    if type(sx) ~= "number" or type(sy) ~= "number" or type(half) ~= "number"
        or type(cx) ~= "number" or type(cy) ~= "number" or type(r) ~= "number" or r <= 0 then
        return false
    end
    local r2 = r * r
    local corners = {
        { sx - half, sy - half },
        { sx + half, sy - half },
        { sx - half, sy + half },
        { sx + half, sy + half },
    }
    for i = 1, 4 do
        local dx = corners[i][1] - cx
        local dy = corners[i][2] - cy
        if dx * dx + dy * dy > r2 then
            return false
        end
    end
    return true
end

function Logic.SquareOutlineTrim(ux, uy, halfSize)
    halfSize = tonumber(halfSize) or 0
    local ax = math.abs(tonumber(ux) or 0)
    local ay = math.abs(tonumber(uy) or 0)
    local m = math.max(ax, ay)
    if m < 1e-12 then
        return halfSize
    end
    return halfSize / m
end

-- Shorten a segment so it stops at each node's hollow-marker edge.
-- rA / rB are 0 when that end is not a visible node.
function Logic.ShortenSegmentAtNodes(x1, y1, x2, y2, rA, rB)
    if type(x1) ~= "number" or type(y1) ~= "number"
        or type(x2) ~= "number" or type(y2) ~= "number" then
        return nil
    end
    rA = tonumber(rA) or 0
    rB = tonumber(rB) or 0
    if rA < 0 then
        rA = 0
    end
    if rB < 0 then
        rB = 0
    end
    local dx, dy = x2 - x1, y2 - y1
    local len = math.sqrt(dx * dx + dy * dy)
    if len <= rA + rB + 1e-6 then
        return nil
    end
    local ux, uy = dx / len, dy / len
    return x1 + ux * rA, y1 + uy * rA, x2 - ux * rB, y2 - uy * rB
end

-- Road count for Mount Hyjal presets and open roads. Default is up.
function Logic.NormalizeRoadCount(v)
    if v == "down" or v == "up" then
        return v
    end
    if type(v) == "string" then
        local s = string.lower(v)
        if s == "down" then
            return "down"
        end
        if s == "up" then
            return "up"
        end
    end
    return "up"
end

-- Hyjal presets and any open road keep one fixed node order.
function Logic.IsRoadRoute(route)
    if type(route) ~= "table" then
        return false
    end
    if type(route.hyjalPreset) == "string" and route.hyjalPreset ~= "" then
        return true
    end
    return route.open == true
end

function Logic.NormalizeDirection(v)
    if v == "cw" or v == "ccw" then
        return v
    end
    if type(v) == "string" then
        local s = string.lower(v)
        if s == "cw" or s == "clockwise" then
            return "cw"
        end
        if s == "ccw" or s == "counterclockwise" or s == "counter-clockwise" then
            return "ccw"
        end
    end
    return nil
end

-- Signed area of route.order with north up (map y grows south, so y is
-- flipped). Negative = clockwise on screen with north up.
function Logic.RouteSignedArea(route)
    if type(route) ~= "table" or type(route.order) ~= "table" or type(route.clusters) ~= "table" then
        return nil
    end
    local n = #route.order
    if n < 3 then
        return 0
    end
    local sum = 0
    for i = 1, n do
        local a = route.clusters[route.order[i]]
        local b = route.clusters[route.order[(i == n) and 1 or (i + 1)]]
        if type(a) ~= "table" or type(b) ~= "table"
            or type(a.x) ~= "number" or type(a.y) ~= "number"
            or type(b.x) ~= "number" or type(b.y) ~= "number" then
            return nil
        end
        local ay, by = -a.y, -b.y
        sum = sum + (a.x * by - b.x * ay)
    end
    return sum / 2
end

function Logic.RouteDirection(route)
    if type(route) ~= "table" or type(route.order) ~= "table" or #route.order < 3 then
        return nil
    end
    local area = Logic.RouteSignedArea(route)
    if type(area) ~= "number" then
        return nil
    end
    if area < 0 then
        return "cw"
    end
    if area > 0 then
        return "ccw"
    end
    return nil
end

function Logic.ReverseRouteOrder(route)
    if type(route) ~= "table" or type(route.order) ~= "table" then
        return route
    end
    local order = route.order
    local n = #order
    local i = 1
    while i < n - i + 1 do
        order[i], order[n - i + 1] = order[n - i + 1], order[i]
        i = i + 1
    end
    return route
end

function Logic.RemapStepAfterReverse(step, n)
    if type(n) ~= "number" or n < 1 then
        return 1
    end
    local s = step
    if type(s) ~= "number" or s < 1 or s > n then
        s = 1
    else
        s = math.floor(s)
    end
    return n - s + 1
end

-- Orient route.order to want ("cw" or "ccw"). Returns true when reversed.
-- Routes with fewer than 3 stops are never reoriented.
function Logic.ApplyRouteDirection(route, want)
    want = Logic.NormalizeDirection(want)
    if type(route) ~= "table" or type(route.order) ~= "table" then
        return false
    end
    -- Roads keep their built order. Direction never reverses them.
    if Logic.IsRoadRoute(route) then
        return false
    end
    if not want or #route.order < 3 then
        if want then
            route.direction = want
        end
        return false
    end
    local have = Logic.RouteDirection(route)
    local reversed = false
    if have and have ~= want then
        Logic.ReverseRouteOrder(route)
        reversed = true
    end
    route.direction = want
    return reversed
end

function Logic.CanDragArrow(locked, inCombat)
    return locked ~= true and inCombat ~= true
end

-- Map-normalized positions (y grows south) to east/north yards and distance.
function Logic.ArrowOffsetYards(px, py, tx, ty, width, height)
    if type(px) ~= "number" or type(py) ~= "number"
        or type(tx) ~= "number" or type(ty) ~= "number" then
        return nil
    end
    if type(width) ~= "number" or type(height) ~= "number" or width <= 0 or height <= 0 then
        return nil
    end
    local east = (tx - px) * width
    local north = -((ty - py) * height)
    local yards = math.sqrt(east * east + north * north)
    return east, north, yards
end

-- Relative heading in radians for a screen arrow that points up at rest.
-- Texture:SetRotation is counter-clockwise; 0 means the target is ahead.
-- Facing convention (same family as the minimap overlay, unconfirmed in game):
-- GetPlayerFacing is 0 = north, increasing counter-clockwise (pi/2 = west).
function Logic.ArrowHeading(east, north, facing)
    if type(east) ~= "number" or type(north) ~= "number" then
        return nil
    end
    local face = facing
    if type(face) ~= "number" then
        face = 0
    end
    local bearing = math.atan2(-east, north)
    return bearing - face
end

function Logic.ArrowYardsAndHeading(px, py, tx, ty, width, height, facing)
    local east, north, yards = Logic.ArrowOffsetYards(px, py, tx, ty, width, height)
    if not east then
        return nil
    end
    return yards, Logic.ArrowHeading(east, north, facing)
end

-- 1-based step on a loop of n stops. Arriving (yards <= arriveYards) or
-- mined (truthy) advances one stop and wraps to 1.
function Logic.AdvanceArrowStep(step, n, yards, arriveYards, mined)
    if type(n) ~= "number" or n < 1 then
        return 1
    end
    local s = step
    if type(s) ~= "number" or s < 1 or s > n then
        s = 1
    else
        s = math.floor(s)
    end
    local reach = arriveYards
    if type(reach) ~= "number" or reach <= 0 then
        reach = Logic.ARROW_ARRIVE_YARDS
    end
    local close = type(yards) == "number" and yards <= reach
    if close or mined then
        if s + 1 > n then
            return 1
        end
        return s + 1
    end
    return s
end

-- Step back one stop. Stop 1 wraps to n so an open Hyjal road can return
-- to the last stop after flying back to Tainted Foothills.
function Logic.RetreatArrowStep(step, n)
    if type(n) ~= "number" or n < 1 then
        return 1
    end
    local s = step
    if type(s) ~= "number" or s < 1 or s > n then
        s = 1
    else
        s = math.floor(s)
    end
    if s <= 1 then
        return n
    end
    return s - 1
end

local function ClampRoadStep(step, n)
    if type(n) ~= "number" or n < 1 then
        return 1, 1
    end
    local s = step
    if type(s) ~= "number" or s < 1 or s > n then
        s = 1
    else
        s = math.floor(s)
    end
    return s, n
end

-- Walk a fixed road order. Up adds one stop, down subtracts one. Both wrap.
function Logic.StepRoad(step, n, delta)
    local s
    s, n = ClampRoadStep(step, n)
    if type(delta) ~= "number" or delta == 0 then
        return s
    end
    s = s + delta
    if s > n then
        return 1
    end
    if s < 1 then
        return n
    end
    return s
end

function Logic.AdvanceRoadStep(step, n, yards, arriveYards, mined, count)
    local s
    s, n = ClampRoadStep(step, n)
    local reach = arriveYards
    if type(reach) ~= "number" or reach <= 0 then
        reach = Logic.ARROW_ARRIVE_YARDS
    end
    local close = type(yards) == "number" and yards <= reach
    if close or mined then
        local delta = (Logic.NormalizeRoadCount(count) == "down") and -1 or 1
        return Logic.StepRoad(s, n, delta)
    end
    return s
end

function Logic.RetreatRoadStep(step, n, count)
    local delta = (Logic.NormalizeRoadCount(count) == "down") and 1 or -1
    return Logic.StepRoad(step, n, delta)
end

local function RoadCluster(route, step)
    if type(route) ~= "table" or type(route.order) ~= "table" or type(route.clusters) ~= "table" then
        return nil
    end
    local idx = route.order[step]
    if idx == nil then
        return nil
    end
    return route.clusters[idx]
end

-- South & West ends on the same Tainted Foothills spot as stop 1.
-- If a step lands on that same position, take one more step. Never more than once.
function Logic.SkipSameRoadStop(route, fromStep, toStep, delta)
    local from = RoadCluster(route, fromStep)
    local dest = RoadCluster(route, toStep)
    if type(from) ~= "table" or type(dest) ~= "table" then
        return toStep
    end
    if from.x == dest.x and from.y == dest.y then
        local n = type(route.order) == "table" and #route.order or 0
        return Logic.StepRoad(toStep, n, delta)
    end
    return toStep
end

-- 0.20.3 Mount Hyjal real-road thorium circuit (uiMapID 2482).
-- Full Zone is the 116-stop open path from Tainted Foothills to Summit
-- of Eternity. South & West is stops 1..55 plus the 8 return hops.
Logic.HYJAL_MAP_ID = 2482
Logic.HYJAL_HEAVY_ID = 566779
Logic.HYJAL_RICH_ID = 175404
Logic.HYJAL_PRESET_FULL = "full"
Logic.HYJAL_PRESET_SOUTHWEST = "southwest"
Logic.HYJAL_FULL = {
    { 0.5510, 0.8250 }, { 0.5560, 0.8600 }, { 0.6050, 0.8790 }, { 0.6200, 0.8421 }, { 0.6630, 0.8549 },
    { 0.6640, 0.8391 }, { 0.6870, 0.8260 }, { 0.7110, 0.8549 }, { 0.7080, 0.8400 }, { 0.7620, 0.7701 },
    { 0.7940, 0.7481 }, { 0.7930, 0.7190 }, { 0.8130, 0.7141 }, { 0.8310, 0.7400 }, { 0.8620, 0.6990 },
    { 0.8410, 0.7250 }, { 0.8220, 0.7120 }, { 0.8260, 0.6900 }, { 0.7720, 0.6790 }, { 0.7710, 0.7470 },
    { 0.7530, 0.7690 }, { 0.6840, 0.6680 }, { 0.6630, 0.6900 }, { 0.5960, 0.6680 }, { 0.5670, 0.7250 },
    { 0.5790, 0.7160 }, { 0.5450, 0.8579 }, { 0.5220, 0.9019 }, { 0.5060, 0.8769 }, { 0.4760, 0.9060 },
    { 0.4750, 0.8891 }, { 0.4280, 0.8840 }, { 0.4090, 0.8620 }, { 0.4590, 0.8731 }, { 0.4660, 0.8579 },
    { 0.4350, 0.7960 }, { 0.3960, 0.7960 }, { 0.4040, 0.8010 }, { 0.3960, 0.7891 }, { 0.4090, 0.7540 },
    { 0.3260, 0.7710 }, { 0.2840, 0.7981 }, { 0.2810, 0.7790 }, { 0.2400, 0.7600 }, { 0.2230, 0.7210 },
    { 0.2210, 0.7400 }, { 0.2180, 0.7141 }, { 0.1780, 0.6900 }, { 0.1930, 0.6609 }, { 0.1590, 0.6171 },
    { 0.1930, 0.6030 }, { 0.2190, 0.5430 }, { 0.2210, 0.4940 }, { 0.2670, 0.5280 }, { 0.2870, 0.4981 },
    { 0.2890, 0.4519 }, { 0.3030, 0.4299 }, { 0.3320, 0.4981 }, { 0.3700, 0.4951 }, { 0.3030, 0.4299 },
    { 0.2890, 0.4519 }, { 0.3260, 0.5160 }, { 0.3930, 0.5280 }, { 0.4090, 0.5451 }, { 0.4180, 0.5250 },
    { 0.4300, 0.5299 }, { 0.4520, 0.5600 }, { 0.4470, 0.6030 }, { 0.4920, 0.5990 }, { 0.5250, 0.6269 },
    { 0.4810, 0.5960 }, { 0.4470, 0.6030 }, { 0.4520, 0.5600 }, { 0.4240, 0.5240 }, { 0.4090, 0.5451 },
    { 0.4180, 0.4590 }, { 0.3930, 0.3990 }, { 0.4090, 0.3460 }, { 0.3980, 0.3269 }, { 0.4180, 0.3290 },
    { 0.4380, 0.2900 }, { 0.4600, 0.3220 }, { 0.4760, 0.3079 }, { 0.4930, 0.4620 }, { 0.5000, 0.4519 },
    { 0.5700, 0.4810 }, { 0.5680, 0.4650 }, { 0.5900, 0.4549 }, { 0.6210, 0.4750 }, { 0.6150, 0.3940 },
    { 0.6250, 0.3440 }, { 0.6370, 0.3540 }, { 0.6400, 0.2921 }, { 0.6310, 0.2731 }, { 0.6430, 0.2500 },
    { 0.6290, 0.2790 }, { 0.6500, 0.4040 }, { 0.6990, 0.3981 }, { 0.6980, 0.4671 }, { 0.7180, 0.4799 },
    { 0.7290, 0.4641 }, { 0.7250, 0.4010 }, { 0.6920, 0.3079 }, { 0.7480, 0.2540 }, { 0.7730, 0.2859 },
    { 0.8120, 0.2500 }, { 0.8070, 0.2641 }, { 0.8500, 0.3579 }, { 0.8230, 0.4150 }, { 0.7860, 0.3900 },
    { 0.7830, 0.4231 }, { 0.7160, 0.4290 }, { 0.7280, 0.4650 }, { 0.7180, 0.4799 }, { 0.7020, 0.4750 },
    { 0.6860, 0.4410 },
}
Logic.HYJAL_SW_RETURN = { 51, 49, 47, 43, 41, 35, 29, 1 }

function Logic.NormalizeHyjalPreset(v)
    if v == Logic.HYJAL_PRESET_SOUTHWEST or v == "South & West" or v == "south" then
        return Logic.HYJAL_PRESET_SOUTHWEST
    end
    return Logic.HYJAL_PRESET_FULL
end

local function hyjalPoint(p)
    if type(p) ~= "table" then
        return nil
    end
    local x, y = p[1], p[2]
    if type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end
    return { x = x, y = y }
end

function Logic.HyjalRoadStops(preset)
    preset = Logic.NormalizeHyjalPreset(preset)
    local src = Logic.HYJAL_FULL
    local stops = {}
    if preset == Logic.HYJAL_PRESET_SOUTHWEST then
        for i = 1, 55 do
            stops[#stops + 1] = hyjalPoint(src[i])
        end
        local ret = Logic.HYJAL_SW_RETURN
        for i = 1, #ret do
            stops[#stops + 1] = hyjalPoint(src[ret[i]])
        end
        return stops, false
    end
    for i = 1, #src do
        stops[i] = hyjalPoint(src[i])
    end
    return stops, true
end

local function hyjalOreName(oreNames, oreId)
    if type(oreNames) == "function" then
        return oreNames(oreId)
    end
    if type(oreNames) == "table" then
        return oreNames[oreId]
    end
    return nil
end

local function isHyjalThorium(id, oreNames)
    if id == Logic.HYJAL_HEAVY_ID or id == Logic.HYJAL_RICH_ID then
        return true
    end
    local name = hyjalOreName(oreNames, id)
    if type(name) == "string" then
        local n = string.lower(name)
        if string.find(n, "heavy thorium", 1, true) or string.find(n, "rich thorium", 1, true) then
            return true
        end
    end
    return false
end

-- Hyjal road preset applies only when every linked ore is Heavy Thorium
-- or Rich Thorium. A mixed non-thorium ore keeps the TSP loop so its
-- off-road nodes stay on the route.
function Logic.WantsHyjalRoad(mapId, oreIds, oreNames)
    if mapId ~= Logic.HYJAL_MAP_ID then
        return false
    end
    local list = Logic.OreIdList(oreIds)
    if #list == 0 then
        return false
    end
    for i = 1, #list do
        if not isHyjalThorium(list[i], oreNames) then
            return false
        end
    end
    return true
end

function Logic.CoordKey(x, y)
    if type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end
    return string.format("%.4f:%.4f", x, y)
end

-- labels[i] is the overlay text for stop i. A later stop that shares an
-- earlier stop's coordinate returns nil so the caller can hide the
-- duplicate marker. Combined labels look like "57/60".
function Logic.CombinedStopLabels(route)
    local labels, firstAt = {}, {}
    if type(route) ~= "table" or type(route.order) ~= "table" or type(route.clusters) ~= "table" then
        return labels
    end
    for i = 1, #route.order do
        local c = route.clusters[route.order[i]]
        if type(c) == "table" then
            local key = Logic.CoordKey(c.x, c.y)
            local first = key and firstAt[key]
            if first then
                labels[first] = labels[first] .. "/" .. tostring(i)
            else
                if key then
                    firstAt[key] = i
                end
                labels[i] = tostring(i)
            end
        end
    end
    return labels
end

function Logic.BuildHyjalRoadRoute(nodes, opts)
    opts = opts or {}
    local width, height = opts.width, opts.height
    local hasSize = width and height and width > 0 and height > 0
    local stops, open = Logic.HyjalRoadStops(opts.preset)
    local clusters, order = {}, {}
    for i = 1, #stops do
        local p = stops[i]
        clusters[i] = {
            x = p.x,
            y = p.y,
            count = 1,
            members = {},
        }
        order[i] = i
    end
    local distFn = function(a, b)
        return Logic.MapDistance(a, b, width, height)
    end
    local length = 0
    local last = open and (#clusters - 1) or #clusters
    if #clusters >= 2 then
        for i = 1, last do
            local nxt = (i == #clusters) and 1 or (i + 1)
            local d = distFn(clusters[i], clusters[nxt])
            if type(d) == "number" then
                length = length + d
            end
        end
    end
    return {
        clusters = clusters,
        order = order,
        length = length,
        nodeCount = type(nodes) == "table" and #nodes or 0,
        clusterCount = #clusters,
        forcedCrossings = 0,
        message = nil,
        usedYards = hasSize and true or false,
        open = open and true or false,
        hyjalPreset = Logic.NormalizeHyjalPreset(opts.preset),
    }
end

function Logic.ArrowStartStep(points, px, py, distFn)
    if type(points) ~= "table" or #points == 0 or type(distFn) ~= "function" then
        return 1
    end
    if type(px) ~= "number" or type(py) ~= "number" then
        return 1
    end
    local i = Logic.NearestIndex(points, px, py, distFn)
    if type(i) == "number" and i >= 1 then
        return i
    end
    return 1
end

-- 0.3.37: Build route / Show on map must never look like a dead button.
-- Zones to suggest when the picked zone has no confirmed nodes: only zones
-- the addon can really draw a route in (GatherMate2 nodes the player
-- recorded or imported, or Wowhead Forever catalog coordinates), never a
-- guessed list and never a zones-only entry. Most nodes first; the current
-- zone is left out.
function Logic.SuggestZones(zones, currentZone, maxN)
    local out = {}
    if type(zones) == "table" then
        for i = 1, #zones do
            local z = zones[i]
            if type(z) == "table" and type(z.id) == "number" and z.id ~= currentZone and type(z.name) == "string"
                and ((z.count or 0) > 0 or z.hasCoords == true) then
                out[#out + 1] = z
            end
        end
    end
    table.sort(out, function(a, b)
        if (a.count or 0) ~= (b.count or 0) then
            return (a.count or 0) > (b.count or 0)
        end
        return a.name < b.name
    end)
    maxN = maxN or 4
    while #out > maxN do
        table.remove(out)
    end
    return out
end

local function zoneTag(z)
    if (z.count or 0) > 0 then
        return z.name .. " (" .. tostring(z.count) .. (z.count == 1 and " node" or " nodes") .. ")"
    end
    -- Name only when there are no recorded node counts (keeps the "Try
    -- these zones" line short enough to fit the window with a long status).
    return z.name
end

-- The message for a Build route / Show on map click that found no nodes.
-- Plain names only (never IDs). gmLoaded=false explains GatherMate2.
function Logic.NoNodesMessage(oreName, zoneName, suggestions, gmLoaded)
    local ore = oreName or "that ore"
    local zone = zoneName or "this zone"
    local msg = "No confirmed " .. ore .. " nodes in " .. zone .. ", so there is no route to draw."
    if type(suggestions) == "table" and #suggestions > 0 then
        local parts = {}
        for i = 1, #suggestions do parts[#parts + 1] = zoneTag(suggestions[i]) end
        local list = parts[1]
        if #parts > 1 then
            list = table.concat(parts, ", ", 1, #parts - 1) .. " or " .. parts[#parts]
        end
        msg = msg .. " Try " .. list .. ". Pick one on the Zone page."
    elseif gmLoaded == false then
        msg = msg .. " GatherMate2 is not loaded, and Notes ships no confirmed Forever map of " .. ore .. "."
    else
        msg = msg .. " No zone has data for it yet: GatherMate2 has none recorded and Notes ships no "
            .. "confirmed Forever map of it."
            .. " Mine a few with GatherMate2 on, or import GatherMate2_Data (Retail & Forever) "
            .. "in GatherMate2's options."
    end
    return msg
end

-- ------------------------------------------------------------ 0.3.37 ranking
-- Tim, Nov 29 2026 (13:59 EST): "can they be ranked in order with the top one
-- being the best chance to mine per hour". An ESTIMATE from shipped
-- two-source Forever data only (Wowhead Forever map pins in zones ForeverDB
-- Forever spots confirmed). Formula:
--   loop seconds  = loop yards / EST_YARDS_PER_SEC + veins * EST_MINE_SECONDS
--   veins per hour = veins * 3600 / loop seconds
-- loop yards = the same straight-line cluster loop Build route draws
-- (cluster range db.clusterYards), over the zone's size in yards.
-- Respawn timers, other players, terrain and flying paths are NOT counted.
Logic.EST_YARDS_PER_SEC = 14   -- 100% mounted speed: 2x the 7 yards/s run speed
Logic.EST_MINE_SECONDS = 5     -- per vein: stop, mine, loot (assumed)
Logic.EST_MIN_VEINS = 5        -- fewer confirmed veins: no estimate (too small a loop)
Logic.TWO_SOURCE = "wowhead-forever-map"
Logic.FDB_SOURCE = "foreverdb-forever"
-- 3 map percent, or 40 yards when the zone size is known: close enough to
-- count as the vein the player just mined (lesson 0: assumed, marked in the tooltip).
Logic.CONFIRM_RADIUS_PCT = 0.03
Logic.CONFIRM_RADIUS_YARDS = 40

function Logic.VeinKey(name, mapID, x, y)
    if type(name) ~= "string" or type(mapID) ~= "number" or type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end
    return string.format("%s\t%d\t%.4f\t%.4f", name, mapID, x, y)
end

local estCache = {}

function Logic.InvalidateEstimates()
    estCache = {}
end

-- Apply account-wide SavedVariables marks. state is "confirmed", "hidden", or nil (reset).
-- Never writes the shipped catalog. Mutates and returns the node list.
function Logic.ApplyVeinMarks(nodes, marks, name, mapID)
    if type(nodes) ~= "table" then
        return nodes
    end
    for i = 1, #nodes do
        local n = nodes[i]
        local key = Logic.VeinKey(name or n.name, mapID, n.x, n.y)
        local state = (type(marks) == "table" and key) and marks[key] or nil
        n.hidden = (state == "hidden") or nil
        if state == "confirmed" then
            n.playerConfirmed = true
            n.unconfirmed = nil
        end
    end
    return nodes
end

function Logic.RouteNodes(name, mapID, marks)
    local nodes = Logic.FallbackNodes(name, mapID)
    Logic.ApplyVeinMarks(nodes, marks, name, mapID)
    local out = {}
    for i = 1, #nodes do
        if not nodes[i].hidden then
            out[#out + 1] = nodes[i]
        end
    end
    return out
end

function Logic.IsEstimateVein(n)
    if type(n) ~= "table" or n.hidden then
        return false
    end
    if n.playerConfirmed then
        return true
    end
    return n.source == Logic.TWO_SOURCE and not n.unconfirmed
end

function Logic.VeinTooltip(n)
    if type(n) ~= "table" then
        return nil
    end
    local name = (type(n.name) == "string" and n.name ~= "") and n.name or "This vein"
    if type(n.oreNames) == "table" and #n.oreNames > 1 then
        name = table.concat(n.oreNames, " + ")
    end
    if n.hidden then
        return name .. " (hidden)"
    end
    if n.playerConfirmed then
        return name .. "\nConfirmed (you marked this vein)."
    end
    if n.unconfirmed then
        local src
        if n.source == Logic.FDB_SOURCE then
            src = "ForeverDB Forever spots recorded in Forever"
        else
            src = "the Wowhead Forever map"
        end
        return name .. "\nUnconfirmed (1 source): " .. src .. "."
    end
    if n.source == Logic.TWO_SOURCE then
        return name .. "\nCoordinates from the Wowhead Forever map, confirmed by ForeverDB spots recorded in Forever."
    end
    if n.source == "gathermate2" then
        return name .. "\nA GatherMate2 node you recorded or imported."
    end
    return name
end

function Logic.NearestUnconfirmed(nodes, x, y, width, height)
    if type(nodes) ~= "table" or type(x) ~= "number" or type(y) ~= "number" then
        return nil
    end
    local best, bestD, limit
    if type(width) == "number" and type(height) == "number" and width > 0 and height > 0 then
        limit = Logic.CONFIRM_RADIUS_YARDS
    else
        limit = Logic.CONFIRM_RADIUS_PCT
    end
    for i = 1, #nodes do
        local n = nodes[i]
        if type(n) == "table" and n.unconfirmed and not n.hidden and not n.playerConfirmed
            and type(n.x) == "number" and type(n.y) == "number" then
            local d
            if type(width) == "number" and type(height) == "number" and width > 0 and height > 0 then
                d = Logic.MapDistance(n, { x = x, y = y }, width, height)
            else
                d = math.sqrt((n.x - x) * (n.x - x) + (n.y - y) * (n.y - y))
            end
            if d <= limit and (not bestD or d < bestD) then
                best, bestD = n, d
            end
        end
    end
    return best, bestD
end

function Logic.FormatThousands(n)
    local s = tostring(math.floor((tonumber(n) or 0) + 0.5))
    local out = s
    while true do
        local k
        out, k = string.gsub(out, "^(-?%d+)(%d%d%d)", "%1,%2")
        if k == 0 then
            break
        end
    end
    return out
end

function Logic.VeinsPerHour(veins, loopYards, speed, mineSecs)
    veins = tonumber(veins) or 0
    loopYards = tonumber(loopYards)
    speed = tonumber(speed) or Logic.EST_YARDS_PER_SEC
    mineSecs = tonumber(mineSecs) or Logic.EST_MINE_SECONDS
    if veins < 1 or not loopYards or loopYards < 0 or speed <= 0 then
        return nil
    end
    local secs = loopYards / speed + veins * mineSecs
    if secs <= 0 then
        return nil
    end
    return veins * 3600 / secs, secs
end

-- Shipped points for an ore in a zone that two Forever sources confirmed.
function Logic.ConfirmedNodes(name, mapID, marks)
    local out = {}
    if type(name) ~= "string" or type(mapID) ~= "number" then
        return out
    end
    local all = Logic.RouteNodes(name, mapID, marks)
    for i = 1, #all do
        if Logic.IsEstimateVein(all[i]) then
            out[#out + 1] = all[i]
        end
    end
    return out
end

-- Estimate for one ore in one zone; nil when there is no two-source data,
-- too few veins, or no zone size (yards) from the client.
function Logic.ZoneEstimate(name, mapID, width, height, clusterYards, marks)
    if type(name) ~= "string" or type(mapID) ~= "number" then
        return nil
    end
    if not (width and height and width > 0 and height > 0) then
        return nil
    end
    clusterYards = tonumber(clusterYards) or Logic.DEFAULT_CLUSTER_YARDS
    local key = string.format("%s|%d|%.1f|%.1f|%.1f", name, mapID, width, height, clusterYards)
    -- Player marks change the confirmed set; InvalidateEstimates (and a
    -- skip here) keep a stale unmarked estimate from being reused.
    local skipCache = type(marks) == "table" and next(marks)
    if not skipCache and estCache[key] ~= nil then
        return estCache[key] or nil
    end
    local nodes = Logic.ConfirmedNodes(name, mapID, marks)
    local est = false
    if #nodes >= Logic.EST_MIN_VEINS then
        local r = Logic.BuildLoop(nodes, { width = width, height = height, threshold = clusterYards, mapId = mapID })
        -- Travel = the loop between stops plus walking between the veins
        -- at each stop (a closed nearest-neighbor walk), so a zone whose
        -- veins all fall in one stop never counts as zero travel.
        local distFn = function(a, b)
            return Logic.MapDistance(a, b, width, height)
        end
        local walk = 0
        for c = 1, #(r.clusters or {}) do
            local m = r.clusters[c].members or {}
            if #m > 1 then
                local pts = {}
                for k = 1, #m do
                    pts[k] = nodes[m[k]]
                end
                walk = walk + Logic.PlainTourLength(pts, Logic.NearestNeighbor(pts, distFn, 1), distFn)
            end
        end
        local yards = (r.length or 0) + walk
        local vph, secs = Logic.VeinsPerHour(#nodes, yards)
        if vph then
            est = { veins = #nodes, stops = r.clusterCount or 0, yards = yards, loopYards = r.length or 0,
                walkYards = walk, seconds = secs, perHour = vph }
        end
    end
    if not skipCache then
        estCache[key] = est or false
    end
    return est or nil
end

-- "~250 veins/hr est." (rounded to 10; never a bare 4+ digit run)
function Logic.EstimateNote(est, short)
    if type(est) ~= "table" or type(est.perHour) ~= "number" then
        return nil
    end
    local v = math.max(10, math.floor(est.perHour / 10 + 0.5) * 10)
    if short then
        return "~" .. Logic.FormatThousands(v) .. "/hr est."
    end
    return "~" .. Logic.FormatThousands(v) .. " veins/hr est."
end

function Logic.EstimateTooltip(est, oreName, zoneName)
    if type(est) ~= "table" then
        return nil
    end
    local v = math.max(10, math.floor(est.perHour / 10 + 0.5) * 10)
    return string.format("%s in %s: about %s veins per hour (an estimate, not a measurement).\n"
        .. "%d %s, %d %s: about %s yards of straight-line travel a loop (between stops and between "
        .. "the veins at each stop). Assumes 100%% mounted speed "
        .. "(%d yards a second) and %d seconds to mine each vein.\n"
        .. "Not counted: respawn timers, other players, mobs, terrain and flying paths, "
        .. "so you will likely mine fewer.\n"
        .. "Vein locations: Wowhead Forever map, confirmed by ForeverDB spots recorded in Forever.",
        oreName or "This ore", zoneName or "this zone", Logic.FormatThousands(v), est.veins, est.veins == 1 and "vein"
            or "veins", est.stops, est.stops == 1 and "stop" or "stops",
        Logic.FormatThousands(est.yards), Logic.EST_YARDS_PER_SEC, Logic.EST_MINE_SECONDS)
end

local function rankTier(z)
    if type(z.est) == "table" then
        return 1
    end
    if (z.count or 0) > 0 or z.hasCoords == true then
        return 2
    end
    return 3
end

-- Deterministic order: estimated zones (most veins/hr first; ties: more
-- veins, then name, then id), then zones with route data but no estimate
-- (GatherMate2 nodes or one-source map; most nodes first), then zones only
-- (name order). Works for zones of an ore and for ores in a zone.
function Logic.RankByEstimate(list)
    if type(list) ~= "table" then
        return list
    end
    for i = 1, #list do
        list[i].tier = rankTier(list[i])
    end
    table.sort(list, function(a, b)
        if a.tier ~= b.tier then
            return a.tier < b.tier
        end
        if a.tier == 1 then
            if a.est.perHour ~= b.est.perHour then
                return a.est.perHour > b.est.perHour
            end
            if a.est.veins ~= b.est.veins then
                return a.est.veins > b.est.veins
            end
        elseif a.tier == 2 then
            if (a.count or 0) ~= (b.count or 0) then
                return (a.count or 0) > (b.count or 0)
            end
        end
        if (a.name or "") ~= (b.name or "") then
            return (a.name or "") < (b.name or "")
        end
        return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
    end)
    return list
end

-- Short right-hand note for a ranked row.
function Logic.RankNote(item, short)
    if type(item) ~= "table" then
        return nil
    end
    if type(item.est) == "table" then
        return Logic.EstimateNote(item.est, short)
    end
    if (item.count or 0) > 0 then
        return tostring(item.count) .. (item.count == 1 and " node" or " nodes")
    end
    if item.hasCoords then
        return "route data"
    end
    return "zones only"
end

-- Every zone with any ore data (catalog zones of every catalog ore plus
-- zones GatherMate2 recorded mining nodes in), with the number of ores.
-- gmZones: { [mapID] = { [oreId] = count } }; nameFn(mapID) -> name or nil;
-- oreNameFn(oreId) -> ore name (so one ore from both sources counts once).
function Logic.AllMiningZones(gmZones, nameFn, oreNameFn)
    local byId, list = {}, {}
    local function add(id, name, oreKey)
        if type(id) ~= "number" then
            return
        end
        local z = byId[id]
        if not z then
            z = { id = id, name = (nameFn and nameFn(id)) or name, oreSet = {}, ores = 0 }
            byId[id] = z
            list[#list + 1] = z
        end
        if not z.name then
            z.name = name
        end
        if oreKey and not z.oreSet[oreKey] then
            z.oreSet[oreKey] = true
            z.ores = z.ores + 1
        end
    end
    local cat = Catalog()
    if cat then
        for i = 1, #cat do
            local e = cat[i]
            if type(e) == "table" and type(e.zones) == "table" and type(e.name) == "string" then
                for j = 1, #e.zones do
                    local z = e.zones[j]
                    if type(z) == "table" then
                        add(z.id, z.name, NameFold(e.name))
                    end
                end
            end
        end
    end
    if type(gmZones) == "table" then
        for id, ores in pairs(gmZones) do
            if type(ores) == "table" then
                for oreId, n in pairs(ores) do
                    if (n or 0) > 0 then
                        local oreName = oreNameFn and oreNameFn(oreId)
                        add(id, nil, type(oreName) == "string" and NameFold(oreName) or oreId)
                    end
                end
            end
        end
    end
    local out = {}
    for i = 1, #list do
        if type(list[i].name) == "string" and list[i].name ~= "" then
            list[i].oreSet = nil
            out[#out + 1] = list[i]
        end
    end
    table.sort(out, function(a, b)
        if a.name ~= b.name then
            return a.name < b.name
        end
        return a.id < b.id
    end)
    return out
end

-- Ores that have data in one zone: from the ore list (GatherMate2 ids and
-- catalog ores), with GatherMate2 node counts and catalog zone flags.
-- estimateFn(oreName) -> estimate or nil.
function Logic.OresInZone(types, mapID, gmCounts, estimateFn)
    local out = {}
    if type(types) ~= "table" or type(mapID) ~= "number" then
        return out
    end
    for i = 1, #types do
        local t = types[i]
        if type(t) == "table" and type(t.name) == "string" then
            local count = (type(gmCounts) == "table" and gmCounts[t.id]) or 0
            local hasCoords, inCat = false, false
            local e = Logic.CatalogEntry(t.name)
            if e and type(e.zones) == "table" then
                for j = 1, #e.zones do
                    local z = e.zones[j]
                    if type(z) == "table" and z.id == mapID then
                        inCat = true
                        hasCoords = z.hasCoords == true
                    end
                end
            end
            if count > 0 or inCat then
                out[#out + 1] = {
                    id = t.id,
                    name = t.name,
                    skill = t.skill,
                    count = count > 0 and count or nil,
                    hasCoords = hasCoords,
                    fromCatalog = inCat,
                    est = estimateFn and estimateFn(t.name) or nil,
                }
            end
        end
    end
    return Logic.RankByEstimate(out)
end

-- Case-insensitive plain-text filter for list rows (search box).
function Logic.FilterByName(list, text)
    if type(list) ~= "table" then
        return {}
    end
    if ns.SearchIsEmpty and ns.SearchIsEmpty(text) then
        return list
    end
    if type(text) == "string" then
        if ns.SearchQuery then
            text = ns.SearchQuery(text)
        else
            text = string.lower((text:gsub("^%s+", ""):gsub("%s+$", "")))
        end
    else
        text = ""
    end
    if text == "" then
        return list
    end
    local out = {}
    for i = 1, #list do
        local n = list[i] and list[i].name
        local hay = nil
        if type(n) == "string" then
            hay = list[i].searchFold or (ns.SearchNorm and ns.SearchNorm(n)) or string.lower(n)
            list[i].searchFold = hay
        end
        if hay and ((ns.SearchFindNorm and ns.SearchFindNorm(hay, text)) or string.find(hay, text, 1, true)) then
            out[#out + 1] = list[i]
        end
    end
    return out
end

-- ---------------------------------------------------------------------------
-- 0.3.37 guide standard (Tim, Nov 29 2026 14:49 EST: "i think the standard
-- should be wowhead/icyveins"). Zone picks per ore, read from the guides on
-- Nov 29 2026 (saved copies in the build notes). Static data, names + ids.
--
-- Wowhead Forever: "Mining Profession Overview in Forever - Leveling, New
--   Ores, and Trainers" by Nodge, updated 2026/11/21,
--   https://www.wowhead.com/forever/guide/professions/mining/overview-leveling
--   Table "1-225 Mining Leveling by Mining in Forever": per skill band an
--   "Ore Node" column and "Suggested Zones" (listed alphabetically, so no
--   ranking). Bands stop at 225: no picks for Dark Iron or thorium.
--   "Any starter zone" (1-65 Copper Vein) = the zones of Wowhead's own
--   starter-zone (Apprentice-only) trainer table, kept only where Wowhead's
--   Copper Vein location list has the zone (Teldrassil has no Copper Vein).
--   Every pick below is also in Wowhead's location list for that vein.
-- Icy Veins: "World of Warcraft: Forever Mining Leveling Guide", last updated
--   Nov 4 2026, https://www.icy-veins.com/wow-forever/mining-leveling-guide
--   Zone tabs per skill band, Horde and Alliance lists, in the guide's own
--   order. An ore counts only where the band says to mine it ("Mine Tin Veins
--   from 65 and Silver Veins from 75"); "any Gold Veins you pass" is not a pick.
--   1-65: Teldrassil copper comes from Chunk of Amber (the guide says so).
-- Not part of the standard: ConquestCapped and every other site.
-- ---------------------------------------------------------------------------
local Z = {
    ashenvale = { 1440, "Ashenvale" }, barrens = { 1413, "The Barrens" }, redridge = { 1433, "Redridge Mountains" },
    needles = { 1441, "Thousand Needles" }, arathi = { 1417, "Arathi Highlands" }, desolace = { 1443, "Desolace" },
    stv = { 1434, "Stranglethorn Vale" }, azshara = { 1447, "Azshara" }, tanaris = { 1446, "Tanaris" },
    hinterlands = { 1425, "The Hinterlands" }, elwynn = { 1429, "Elwynn Forest" }, dunmorogh = { 1426, "Dun Morogh" },
    teldrassil = { 1438, "Teldrassil" }, durotar = { 1411, "Durotar" }, mulgore = { 1412, "Mulgore" },
    tirisfal = { 1420, "Tirisfal Glades" }, zephras = { 2521, "Zephras Isle" }, silverpine = { 1421, "Silverpine Forest"
        },
    hillsbrad = { 1424, "Hillsbrad Foothills" }, stonetalon = { 1442, "Stonetalon Mountains" }, wetlands = { 1437,
        "Wetlands" },
    westfall = { 1436, "Westfall" }, ungoro = { 1449, "Un'Goro Crater" }, felwood = { 1448, "Felwood" },
    winterspring = { 1452, "Winterspring" }, epl = { 1423, "Eastern Plaguelands" },
}
-- Titles leave out the year on screen (names, not numbers); both are 2026.
Logic.GUIDES = {
    wowhead = { name = "Wowhead Forever", short = "Wowhead", read = "Nov 29 2026",
        title = "Mining Profession Overview in Forever (Nodge, updated Nov 21)",
        link = "wowhead.com/forever/guide/professions/mining/overview-leveling" },
    icyveins = { name = "Icy Veins", short = "Icy Veins", read = "Nov 29 2026",
        title = "WoW Forever Mining Leveling Guide (updated Nov 4)",
        link = "icy-veins.com/wow-forever/mining-leveling-guide" },
}
local WH_1_65 = { Z.dunmorogh, Z.durotar, Z.elwynn, Z.mulgore, Z.tirisfal }
local WH_65_125 = { Z.ashenvale, Z.redridge, Z.barrens, Z.needles }
local WH_125_175 = { Z.arathi, Z.desolace, Z.stv, Z.needles }
local WH_175_225 = { Z.azshara, Z.tanaris, Z.hinterlands }
local IV_1_65 = { horde = { Z.durotar, Z.mulgore, Z.tirisfal, Z.zephras },
    alliance = { Z.elwynn, Z.dunmorogh, Z.zephras } }
local IV_65_125 = { horde = { Z.silverpine, Z.hillsbrad, Z.barrens, Z.ashenvale, Z.stonetalon },
    alliance = { Z.wetlands, Z.westfall, Z.ashenvale, Z.stonetalon } }
local IV_125_175 = { both = { Z.arathi, Z.desolace, Z.needles } }
local IV_175_245 = { both = { Z.tanaris, Z.hinterlands } }
local IV_245_275 = { both = { Z.ungoro, Z.felwood } }
local IV_275_300 = { both = { Z.winterspring, Z.epl } }
-- [ore] = { wowhead = { {band, zones}... }, icyveins = { {band, lists}... } }
Logic.GUIDE_PICKS = {
    ["copper vein"] = {
        wowhead = { { band = "1-65", zones = WH_1_65 }, { band = "65-125", zones = WH_65_125 } },
        icyveins = { { band = "1-65", lists = IV_1_65 } } },
    ["tin vein"] = {
        wowhead = { { band = "65-125", zones = WH_65_125 }, { band = "125-175", zones = WH_125_175 } },
        icyveins = { { band = "65-125", lists = IV_65_125 } } },
    ["silver vein"] = {
        wowhead = { { band = "65-125", zones = WH_65_125 }, { band = "125-175", zones = WH_125_175 } },
        icyveins = { { band = "65-125", lists = IV_65_125 } } },
    ["iron deposit"] = {
        wowhead = { { band = "125-175", zones = WH_125_175 } },
        icyveins = { { band = "125-175", lists = IV_125_175 } } },
    ["gold vein"] = {
        wowhead = { { band = "125-175", zones = WH_125_175 }, { band = "175-225", zones = WH_175_225 } },
        icyveins = { { band = "125-175", lists = IV_125_175 } } },
    ["mithril deposit"] = {
        wowhead = { { band = "175-225", zones = WH_175_225 } },
        icyveins = { { band = "175-245", lists = IV_175_245 } } },
    ["truesilver deposit"] = {
        wowhead = { { band = "175-225", zones = WH_175_225 } },
        icyveins = { { band = "225-245", lists = IV_175_245 } } },
    ["small thorium vein"] = {
        icyveins = { { band = "245-275", lists = IV_245_275 }, { band = "275-300", lists = IV_275_300 } } },
    ["rich thorium vein"] = {
        icyveins = { { band = "275-300", lists = IV_275_300 } } },
    ["chunk of amber"] = { icyveins = { { band = "1-65", lists = { alliance = { Z.teldrassil } } } } },
    ["large chunk of amber"] = { icyveins = { { band = "1-65", lists = { alliance = { Z.teldrassil } } } } },
}

-- Saved Ore-tab control: "auto" (the character's faction, default), "Alliance", or "Horde".
-- Anything else, including a missing value, is "auto".
Logic.GUIDE_FACTION_MODES = { "auto", "Alliance", "Horde" }
function Logic.NormalizeGuideFaction(v)
    if v == "Alliance" or v == "Horde" then
        return v
    end
    return "auto"
end

-- Picks for one ore: { [mapID] = { wh = bool, iv = bool, ivRank = n, whBands = {..}, ivBands = {..}, name } },
-- plus the ordered list. faction "Alliance" reads Icy Veins' Alliance list
-- first; anything else the Horde list first (the other list's extras follow).
function Logic.GuidePicks(oreName, faction)
    local entry = type(oreName) == "string" and Logic.GUIDE_PICKS[NameFold(oreName)] or nil
    local byId, order = {}, {}
    if not entry then
        return byId, order, nil
    end
    local function get(z)
        local id = z[1]
        local p = byId[id]
        if not p then
            p = { id = id, name = z[2], whBands = {}, ivBands = {} }
            byId[id] = p
            order[#order + 1] = p
        end
        return p
    end
    local function addBand(t, band)
        for i = 1, #t do
            if t[i] == band then
                return
            end
        end
        t[#t + 1] = band
    end
    for _, b in ipairs(entry.wowhead or {}) do
        for _, z in ipairs(b.zones) do
            local p = get(z)
            p.wh = true
            addBand(p.whBands, b.band)
        end
    end
    local rank = 0
    local first, second = "horde", "alliance"
    if faction == "Alliance" then
        first, second = "alliance", "horde"
    end
    for _, b in ipairs(entry.icyveins or {}) do
        for _, key in ipairs({ "both", first, second }) do
            for _, z in ipairs(b.lists[key] or {}) do
                local p = get(z)
                if not p.iv then
                    rank = rank + 1
                    p.ivRank = rank
                end
                p.iv = true
                addBand(p.ivBands, b.band)
            end
        end
    end
    return byId, order, entry
end

-- "wowhead", "icyveins" or nil: who covers this ore at all.
function Logic.GuideCoverage(oreName)
    local entry = type(oreName) == "string" and Logic.GUIDE_PICKS[NameFold(oreName)] or nil
    if not entry then
        return nil
    end
    if entry.wowhead then
        return "wowhead"
    end
    return "icyveins"
end

local function hasRouteData(z)
    return type(z.est) == "table" or (z.count or 0) > 0 or z.hasCoords == true
end
Logic.HasRouteData = hasRouteData

-- Ore tab ranking with the guide standard: Wowhead Forever picks first
-- (Icy Veins' order among the zones both name; then by our data/estimate),
-- then Icy-Veins-only picks in Icy Veins' order, then every other zone by
-- the veins/hr estimate (RankByEstimate tiers). Guide zones missing from the
-- list are added as "Recommended, no route data" rows (noData = true).
function Logic.RankForOre(list, oreName, faction)
    list = list or {}
    local picks, order = Logic.GuidePicks(oreName, faction)
    local seen = {}
    for i = 1, #list do
        local z = list[i]
        seen[z.id] = true
        local p = picks[z.id]
        z.guide = p
        z.noData = (p ~= nil) and not hasRouteData(z) or nil
    end
    for i = 1, #order do
        local p = order[i]
        if not seen[p.id] then
            list[#list + 1] = { id = p.id, name = p.name, guide = p, noData = true, recommendedOnly = true }
        end
    end
    for i = 1, #list do
        local z = list[i]
        local base = rankTier(z)
        z.tier = base
        if z.guide and z.guide.wh then
            z.gtier = 1
        elseif z.guide and z.guide.iv then
            z.gtier = 2
        else
            z.gtier = 3
        end
    end
    table.sort(list, function(a, b)
        if a.gtier ~= b.gtier then
            return a.gtier < b.gtier
        end
        if a.gtier == 1 then
            local ra, rb = a.guide.ivRank or math.huge, b.guide.ivRank or math.huge
            if ra ~= rb then
                return ra < rb
            end
        elseif a.gtier == 2 then
            if a.guide.ivRank ~= b.guide.ivRank then
                return a.guide.ivRank < b.guide.ivRank
            end
        end
        if a.tier ~= b.tier then
            return a.tier < b.tier
        end
        if a.tier == 1 then
            if a.est.perHour ~= b.est.perHour then
                return a.est.perHour > b.est.perHour
            end
            if a.est.veins ~= b.est.veins then
                return a.est.veins > b.est.veins
            end
        elseif a.tier == 2 then
            if (a.count or 0) ~= (b.count or 0) then
                return (a.count or 0) > (b.count or 0)
            end
        end
        if (a.name or "") ~= (b.name or "") then
            return (a.name or "") < (b.name or "")
        end
        return (tonumber(a.id) or 0) < (tonumber(b.id) or 0)
    end)
    return list
end

-- Row note for a guide zone; nil for other zones.
function Logic.GuideNote(item, short)
    local p = type(item) == "table" and item.guide or nil
    if not p then
        return nil
    end
    local tag
    if p.wh and p.iv then
        tag = short and "Wowhead" or "Wowhead + Icy Veins"
    elseif p.wh then
        tag = short and "Wowhead" or "Wowhead pick"
    else
        tag = short and "Icy Veins" or "Icy Veins pick"
    end
    if item.noData then
        return short and "no route data" or (tag .. ", no route data")
    end
    if item.unconfirmed and not item.confirmed then
        return short and (tag .. ", unconfirmed") or (tag .. ", unconfirmed (1 source)")
    end
    return tag
end

local function bandText(bands)
    return table.concat(bands, ", ")
end

-- Tooltip lines about the guide standard for one zone row of an ore.
function Logic.GuideTooltip(item, oreName)
    local lines = {}
    local G = Logic.GUIDES
    local p = type(item) == "table" and item.guide or nil
    local cover = Logic.GuideCoverage(oreName)
    if p then
        if p.wh then
            lines[#lines + 1] = string.format("Recommended by %s for %s (skill %s): %s, %s.", G.wowhead.name, oreName or
                "this ore",
                bandText(p.whBands), G.wowhead.title, G.wowhead.link)
        end
        if p.iv then
            lines[#lines + 1] = string.format("Recommended by %s for %s (skill %s): %s, %s.", G.icyveins.name, oreName
                or "this ore",
                bandText(p.ivBands), G.icyveins.title, G.icyveins.link)
        end
        if not p.wh then
            lines[#lines + 1] = "Icy Veins only: not confirmed by Wowhead Forever."
        end
        if item.noData then
            lines[#lines + 1] =
                "Recommended, no route data: Notes ships no vein locations confirmed by two Forever sources here, "
                .. "and GatherMate2 has none, so this zone cannot build a route."
        elseif item.unconfirmed and not item.confirmed then
            lines[#lines + 1] = "Unconfirmed (1 source): these veins are on one Forever source only. "
                .. "They are drawn on the route as hollow gray pins and stay out of the veins/hr estimate "
                .. "until you mark them confirmed."
        end
    elseif cover == nil then
        lines[#lines + 1] = string.format(
            "Not confirmed by Wowhead Forever: neither its Mining guide nor Icy Veins' names zones for %s. "
            .. "Ranked by the estimate only.", oreName or "this ore")
    elseif cover == "icyveins" then
        lines[#lines + 1] = string.format("Not a guide pick. Wowhead Forever's Mining guide names no zones for %s; "
            .. "Icy Veins' picks are listed first.", oreName or "this ore")
    else
        lines[#lines + 1] =
            "Not a guide pick (Wowhead Forever, Icy Veins). Ranked by the estimate below the guide picks."
    end
    return table.concat(lines, "\n")
end

return Logic
