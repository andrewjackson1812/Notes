-- luacheck: globals SlashCmdList SLASH_FOREVERMINING1 SLASH_FOREVERMINING2
-- Notes 0.3.35 Mining tab: merged from ForeverMining 0.1.9 Core.lua.
-- Pick an ore, build an approximate per-zone mining loop from GatherMate2 at
-- runtime when it has nodes, falling back to sourced Wowhead Forever
-- object-map coordinates. Settings live in ForeverPriceNotesDB.mining; the
-- standalone ForeverMiningDB is copied once (never changed or deleted).
-- If the standalone ForeverMining addon is also enabled, this copy takes
-- over: one arrow, one route, one /fmine (0.3.44: no minimap button).

local addonName, ns = ...
ns = ns or {}
local Logic = ns.MiningLogic
local Map = ns.MiningMap
local UI = ns.MiningUI

local db
local evFrame
local lastMapID
local RefreshLists
local Build
local ApplySavedDirection
local SetRouteDirection
local InitDB

local DEFAULTS = {
    enabled = true,
    showWindow = false,
    showMinimap = true,
    minimapAlpha = 0.6,
    showWorldMap = true,
    showArrow = true,
    arrowLocked = false,
    arrowScale = 100,
    arrowAlpha = 100,
    arrowShowText = true,
    arrowX = nil,
    arrowY = nil,
    oreId = nil,
    oreIds = nil,
    blockedLegs = nil,
    zoneOverride = nil,
    clusterYards = Logic.DEFAULT_CLUSTER_YARDS,
    logEnabled = false,
    -- Ore-tab Icy Veins order: "auto" (character's faction), "Alliance", or "Horde".
    guideFaction = "auto",
    -- Mount Hyjal road preset: "full" (Full Zone) or "southwest" (South & West).
    hyjalPreset = "full",
    -- Road count: "up" (1, 2, 3) or "down" (3, 2, 1). Separate from direction.
    roadCount = "up",
}

local LOG_CAP = 200

local function Say(msg)
    print("|cff66ccffNotes|r Mining: " .. tostring(msg))
end

local function RefreshOptionsUI()
    if UI.PaintOptions then
        UI.PaintOptions()
    elseif UI.PaintArrowControls then
        UI.PaintArrowControls()
    end
    if ns.SettingsUI and ns.SettingsUI.PaintStates then
        pcall(ns.SettingsUI.PaintStates)
    end
end

local function CopyDefaults(dst)
    for k, v in pairs(DEFAULTS) do
        if dst[k] == nil then
            dst[k] = v
        end
    end
    if type(dst.log) ~= "table" then
        dst.log = {}
    end
    if type(dst.clusterYards) ~= "number" or dst.clusterYards < 10 or dst.clusterYards > 400 then
        dst.clusterYards = Logic.DEFAULT_CLUSTER_YARDS
    end
    -- 0.3.44 (Tim, 1 Dec 2026): the Mining minimap (pickaxe) button is gone. Clear its saved
    -- place and on/off so nothing brings it back; the Notes button has its own keys.
    dst.minimapAngle = nil
    dst.showMinimapButton = nil
    if dst.showArrow ~= false then
        dst.showArrow = true
    end
    if dst.arrowLocked == nil then
        dst.arrowLocked = false
    end
    dst.arrowScale = Logic.ClampArrowScale(dst.arrowScale)
    dst.arrowAlpha = Logic.ClampArrowAlpha(dst.arrowAlpha)
    dst.minimapAlpha = Logic.ClampMinimapAlpha(dst.minimapAlpha)
    dst.direction = Logic.NormalizeDirection(dst.direction)
    dst.roadCount = Logic.NormalizeRoadCount(dst.roadCount)
    -- 0.20.7: the arrow frame grew from 168 to 210. Saved place is the
    -- bottom-left in UIParent units (SavePos stores bottom * frameScale /
    -- UIParentScale). Frame scale is arrowScale/100, so the visual growth
    -- is 42 * arrowScale/100. Lower y by that amount once.
    if dst.arrow0207Height ~= true then
        if type(dst.arrowY) == "number" then
            local scalePct = dst.arrowScale
            if type(scalePct) ~= "number" then
                scalePct = 100
            end
            dst.arrowY = dst.arrowY - 42 * (scalePct / 100)
            if dst.arrowY < 0 then
                dst.arrowY = 0
            end
        end
        dst.arrow0207Height = true
    end
    if dst.arrowShowText ~= false then
        dst.arrowShowText = true
    end
    dst.guideFaction = Logic.NormalizeGuideFaction(dst.guideFaction)
    dst.hyjalPreset = Logic.NormalizeHyjalPreset and Logic.NormalizeHyjalPreset(dst.hyjalPreset) or "full"
    if type(dst.veinMarks) ~= "table" then
        dst.veinMarks = {}
    end
    if type(dst.blockedLegs) ~= "table" then
        dst.blockedLegs = {}
    end
    -- 0.19.2: migrate a single saved oreId into the linked ore set.
    if Logic.NormalizeOreIds then
        Logic.NormalizeOreIds(dst)
    end
end

local function Log(ev, fields)
    if not db or not db.logEnabled then
        return
    end
    if type(db.log) ~= "table" then
        db.log = {}
    end
    local entry = { t = (_G.GetTime and _G.GetTime()) or 0, ev = ev }
    if type(fields) == "table" then
        for k, v in pairs(fields) do
            if type(v) ~= "table" then
                entry[k] = v
            end
        end
    end
    local prev = db.log[#db.log]
    if prev and prev.ev == entry.ev and prev.ore == entry.ore and prev.zone == entry.zone
        and prev.nodes == entry.nodes and prev.msg == entry.msg then
        prev.n = (prev.n or 1) + 1
        prev.t = entry.t
        return
    end
    db.log[#db.log + 1] = entry
    while #db.log > LOG_CAP do
        table.remove(db.log, 1)
    end
end

local function AddonLoaded(name)
    if type(_G.C_AddOns) == "table" and type(_G.C_AddOns.IsAddOnLoaded) == "function" then
        local ok, loaded = pcall(_G.C_AddOns.IsAddOnLoaded, name)
        if ok then
            return loaded and true or false
        end
    end
    if type(_G.IsAddOnLoaded) == "function" then
        local ok, loaded = pcall(_G.IsAddOnLoaded, name)
        if ok then
            return loaded and true or false
        end
    end
    return false
end

local function GetGM2()
    if not AddonLoaded("GatherMate2") then
        return nil
    end
    if type(_G.LibStub) == "function" then
        local ok, ace = pcall(_G.LibStub, "AceAddon-3.0", true)
        if ok and ace and type(ace.GetAddon) == "function" then
            local ok2, addon = pcall(ace.GetAddon, ace, "GatherMate2", true)
            if ok2 and type(addon) == "table" and type(addon.GetNodesForZone) == "function" then
                return addon
            end
        end
    end
    -- Public AceAddon object is also commonly the named global.
    local g = _G.GatherMate2
    if type(g) == "table" and type(g.GetNodesForZone) == "function" then
        return g
    end
    return nil
end

local function VanillaLocale()
    if type(_G.LibStub) ~= "function" then
        return nil
    end
    local ok, ace = pcall(_G.LibStub, "AceLocale-3.0", true)
    if not ok or not ace or type(ace.GetLocale) ~= "function" then
        return nil
    end
    local ok2, loc = pcall(ace.GetLocale, ace, "GatherMate2NodesVanilla", true)
    if ok2 and type(loc) == "table" then
        return loc
    end
    return nil
end

local function PresentMiningIds(gm)
    local present = {}
    if type(gm) ~= "table" or type(gm.GetNameForNode) ~= "function" then
        return present
    end
    -- Read the public SavedVariables table GatherMate2 registers as GatherMate2MineDB.
    local raw = _G.GatherMate2MineDB
    if type(raw) ~= "table" then
        return present
    end
    for _, zoneTbl in pairs(raw) do
        if type(zoneTbl) == "table" then
            for _, nodeID in pairs(zoneTbl) do
                if type(nodeID) == "number" and not present[nodeID] then
                    present[nodeID] = gm:GetNameForNode(Logic.MINING_TYPE, nodeID)
                end
            end
        end
    end
    return present
end

local function OreTypes()
    return Logic.MiningTypes(GetGM2(), VanillaLocale(), PresentMiningIds(GetGM2()))
end

local function OreName(id)
    local gm = GetGM2()
    if gm and type(gm.GetNameForNode) == "function" and id then
        local name = gm:GetNameForNode(Logic.MINING_TYPE, id)
        if type(name) == "string" then
            return name
        end
    end
    local types = OreTypes()
    for i = 1, #types do
        if types[i].id == id then
            return types[i].name
        end
    end
    return id and "Unknown ore" or "that ore"
end

local function LinkedOreIds()
    if not db then
        return {}
    end
    if Logic.NormalizeOreIds then
        Logic.NormalizeOreIds(db)
    end
    return db.oreIds or {}
end

local function LinkedOreNames()
    local names = {}
    local ids = Logic.OreIdList and Logic.OreIdList(LinkedOreIds()) or {}
    for i = 1, #ids do
        names[ids[i]] = OreName(ids[i])
    end
    return names
end

local function LinkedOreLabel()
    local ids = LinkedOreIds()
    if Logic.OreSelectionLabel then
        return Logic.OreSelectionLabel(ids, LinkedOreNames())
    end
    return db and db.oreId and OreName(db.oreId) or nil
end

local function LinkedOreKey()
    if Logic.OreSelectionKey then
        return Logic.OreSelectionKey(LinkedOreIds())
    end
    return db and db.oreId and tostring(db.oreId) or ""
end

local function HasLinkedOre()
    local ids = Logic.OreIdList and Logic.OreIdList(LinkedOreIds()) or {}
    return #ids > 0
end

local function BlockedLegsFor(zone)
    if not db or type(zone) ~= "number" or type(db.blockedLegs) ~= "table" then
        return nil
    end
    local list = db.blockedLegs[zone]
    if type(list) ~= "table" then
        return nil
    end
    return list
end

local function ZonesForOre(oreId)
    local list = {}
    local gm = GetGM2()
    if not oreId then
        return list, gm
    end
    local raw = _G.GatherMate2MineDB
    if type(raw) == "table" then
        for zone, zoneTbl in pairs(raw) do
            if type(zone) == "number" and type(zoneTbl) == "table" then
                local count = 0
                for _, nodeID in pairs(zoneTbl) do
                    if nodeID == oreId then
                        count = count + 1
                    end
                end
                if count > 0 then
                    local name = Map.MapName(zone)
                    if name then
                        list[#list + 1] = { id = zone, name = name, count = count }
                    end
                end
            end
        end
    end
    local ore = OreName(oreId)
    if Logic and Logic.MergeZoneLists and Logic.OreZoneList then
        list = Logic.MergeZoneLists(list, Logic.OreZoneList(ore))
    else
        table.sort(list, function(a, b)
            return (a.name or "") < (b.name or "")
        end)
    end
    return list, gm
end

local function ActiveZone()
    if db and type(db.zoneOverride) == "number" then
        return db.zoneOverride, false
    end
    local id = Map.WalkToZoneMap(Map.PlayerMapID())
    return id, true
end

local function StatusText(route, zone, oreId, gm)
    local ore = LinkedOreLabel() or OreName(oreId)
    local zoneName = (zone and Map.MapName(zone)) or "this zone"
    if not db.enabled then
        return "Mining routes are off. Type /fmine on or tick Route on under Options."
    end
    if not HasLinkedOre() then
        return "Pick an ore from the list. Known Forever ores are listed with their zones; "
            .. "GatherMate2 types appear when that addon is loaded."
    end
    if not zone then
        return "No current zone could be read. Open the map, or pick a zone from the list."
    end
    if not route or route.nodeCount == 0 then
        -- 0.3.37: say plainly that there is nothing to draw and where there is.
        local msg = Logic.NoNodesMessage(ore, zoneName, Logic.SuggestZones((ZonesForOre(oreId)), zone), gm ~= nil)
        local blocked = BlockedLegsFor(zone)
        local blockedN = blocked and #blocked or 0
        if blockedN > 0 then
            msg = msg .. string.format(" %d blocked %s in this zone.", blockedN, blockedN == 1 and "leg" or "legs")
        end
        return msg
    end
    -- 0.3.37: shorter (more list rows fit at 480x380) and no bare 4+ digit
    -- number: yards get a thousands separator (names, not numbers).
    local n, stops = route.nodeCount, route.clusterCount or 0
    local yards = ""
    if route.usedYards and route.length then
        yards = ", straight-line loop about " .. Logic.FormatThousands(math.floor(route.length + 0.5)) .. " yards"
    end
    local line = string.format(
        "%s in %s: %d %s, %d %s%s. Nodes may be down.",
        ore, zoneName, n, n == 1 and "node" or "nodes", stops, stops == 1 and "stop" or "stops", yards
    )
    local blocked = BlockedLegsFor(zone)
    local blockedN = blocked and #blocked or 0
    if blockedN > 0 then
        line = line .. string.format(" %d blocked %s in this zone.", blockedN, blockedN == 1 and "leg" or "legs")
    end
    local src = Logic.NodeSourceSummary and Logic.NodeSourceSummary(route.nodes)
    if type(src) == "string" and src ~= "" then
        line = line .. " " .. src
    end
    return line
end

-- 0.3.37 ranking and zone-first lists (Tim, Nov 29 2026 13:59 EST).
local zoneSizeCache = {}
local function ZoneYards(zone)
    if type(zone) ~= "number" then
        return nil, nil
    end
    local c = zoneSizeCache[zone]
    if c then
        return c[1], c[2]
    end
    local w, h = Map.ZoneSize(zone)
    if w and h and w > 0 and h > 0 then
        zoneSizeCache[zone] = { w, h }
    end
    return w, h
end

local function VeinMarks()
    if db and type(db.veinMarks) == "table" then
        return db.veinMarks
    end
    return nil
end

local function EstimateFor(oreName, zone)
    local w, h = ZoneYards(zone)
    return Logic.ZoneEstimate(oreName, zone, w, h, db and db.clusterYards, VeinMarks())
end

-- GatherMate2's recorded mining nodes per zone: { [zone] = { [oreId] = n } }
local function GMZoneCounts()
    local out = {}
    local raw = _G.GatherMate2MineDB
    if type(raw) ~= "table" then
        return out
    end
    for zone, zoneTbl in pairs(raw) do
        if type(zone) == "number" and type(zoneTbl) == "table" then
            local t = {}
            for _, nodeID in pairs(zoneTbl) do
                if type(nodeID) == "number" then
                    t[nodeID] = (t[nodeID] or 0) + 1
                end
            end
            out[zone] = t
        end
    end
    return out
end

local function PlayerFaction()
    if type(_G.UnitFactionGroup) ~= "function" then
        return nil
    end
    local ok, f = pcall(_G.UnitFactionGroup, "player")
    if ok and type(f) == "string" then
        return f
    end
    return nil
end

-- Auto follows the character; Alliance / Horde override the Icy Veins order
-- for Copper, Tin and Silver only (other ores are not faction-specific).
local function GuideFactionMode()
    return Logic.NormalizeGuideFaction(db and db.guideFaction)
end

local function EffectiveFaction()
    local mode = GuideFactionMode()
    if mode == "Alliance" or mode == "Horde" then
        return mode
    end
    return PlayerFaction()
end

function ns.Mining_GuideFaction()
    return GuideFactionMode()
end

function ns.Mining_EffectiveFaction()
    return EffectiveFaction()
end

function ns.Mining_SetHyjalPreset(v)
    if not db then
        return
    end
    local preset = Logic.NormalizeHyjalPreset(v)
    if db.hyjalPreset == preset then
        if UI.PaintHyjal then
            UI.PaintHyjal()
        end
        return
    end
    db.hyjalPreset = preset
    Build("hyjal")
    RefreshLists()
    if UI.Layout then
        UI.Layout()
    elseif UI.PaintHyjal then
        UI.PaintHyjal()
    end
    if ns.Map_PaintMining then
        pcall(ns.Map_PaintMining)
    end
    if Map.RefreshMinimap then
        pcall(Map.RefreshMinimap)
    end
    if UI.RefreshArrow then
        pcall(UI.RefreshArrow)
    end
end

function ns.Mining_SetGuideFaction(v)
    if not db then
        return
    end
    local mode = Logic.NormalizeGuideFaction(v)
    if db.guideFaction == mode then
        return
    end
    db.guideFaction = mode
    RefreshLists()
    if UI.PaintFaction then
        UI.PaintFaction()
    elseif UI.Layout then
        UI.Layout()
    end
end

function ns.Mining_VeinMarks()
    return VeinMarks()
end

function ns.Mining_VeinState(name, mapID, x, y)
    local marks = VeinMarks()
    local key = Logic.VeinKey(name, mapID, x, y)
    if marks and key then
        return marks[key]
    end
    return nil
end

-- state is "confirmed", "hidden", or nil / "reset" to clear the mark.
-- Never writes the shipped catalog (lesson: in-game confirms live in SavedVariables).
function ns.Mining_SetVeinMark(name, mapID, x, y, state, reason, silent)
    if not db then
        return
    end
    if type(db.veinMarks) ~= "table" then
        db.veinMarks = {}
    end
    local key = Logic.VeinKey(name, mapID, x, y)
    if not key then
        return
    end
    if state == "reset" or state == "" then
        state = nil
    end
    if state ~= "confirmed" and state ~= "hidden" then
        state = nil
    end
    if db.veinMarks[key] == state then
        return
    end
    db.veinMarks[key] = state
    if Logic.InvalidateEstimates then
        Logic.InvalidateEstimates()
    end
    RefreshLists()
    Build(reason or "vein-mark")
    local zname = (Map.MapName and Map.MapName(mapID)) or "this zone"
    local oname = (type(name) == "string" and name ~= "") and name or "vein"
    if silent then
        return
    end
    if state == "confirmed" then
        Say("Marked a " .. oname .. " vein in " .. zname .. " confirmed.")
    elseif state == "hidden" then
        Say("Hid a " .. oname .. " vein in " .. zname .. " (you marked it not here).")
    else
        Say("Reset the mark on a " .. oname .. " vein in " .. zname .. ".")
    end
end

-- The player just mined: confirm the nearest unconfirmed vein in a small radius.
-- No protected APIs; uses the character's map position only (no taint).
function ns.Mining_OnMined()
    if not db or db.enabled == false then
        return
    end
    local zone = ActiveZone()
    if type(zone) ~= "number" or not HasLinkedOre() then
        return
    end
    local px, py = Map.PlayerMapPos(zone)
    if type(px) ~= "number" or type(py) ~= "number" then
        return
    end
    local w, h = Map.ZoneSize(zone)
    local ids = Logic.OreIdList(LinkedOreIds())
    local best, bestD
    local pools = {}
    for i = 1, #ids do
        local ore = OreName(ids[i])
        if type(ore) == "string" then
            local nodes = Logic.FallbackNodes(ore, zone)
            Logic.ApplyVeinMarks(nodes, VeinMarks(), ore, zone)
            pools[#pools + 1] = { ore = ore, nodes = nodes }
            local hit, dist = Logic.NearestUnconfirmed(nodes, px, py, w, h)
            if hit and (not bestD or (dist and dist < bestD)) then
                best, bestD = hit, dist
            end
        end
    end
    if not best then
        return
    end
    local eps = Logic.SHARED_SPOT or 0.002
    local marked = 0
    for i = 1, #pools do
        local pool = pools[i]
        for j = 1, #pool.nodes do
            local n = pool.nodes[j]
            if type(n) == "table" and n.unconfirmed and not n.playerConfirmed and not n.hidden
                and type(n.x) == "number" and type(n.y) == "number" then
                local dx, dy = n.x - best.x, n.y - best.y
                if dx * dx + dy * dy <= eps * eps then
                    ns.Mining_SetVeinMark(pool.ore, zone, n.x, n.y, "confirmed", "mined", true)
                    marked = marked + 1
                end
            end
        end
    end
    if marked > 0 then
        local zname = (Map.MapName and Map.MapName(zone)) or "this zone"
        Say("Marked the vein you mined in " .. zname .. " confirmed.")
    end
end

local function SpellNameFromID(id)
    if type(id) ~= "number" then
        return nil
    end
    local C_Spell = _G.C_Spell
    if type(C_Spell) == "table" and type(C_Spell.GetSpellInfo) == "function" then
        local ok, info = pcall(C_Spell.GetSpellInfo, id)
        if ok and type(info) == "table" and type(info.name) == "string" then
            return info.name
        end
    end
    local GetSpellInfo = _G.GetSpellInfo
    if type(GetSpellInfo) == "function" then
        local ok, name = pcall(GetSpellInfo, id)
        if ok and type(name) == "string" then
            return name
        end
    end
    return nil
end

-- UNIT_SPELLCAST_SUCCEEDED payload differs by client: (unit, castGUID, spellID)
-- or (unit, spellName, rank). Never read a secret value; never call protected APIs.
local function MiningSpellSucceeded(...)
    local unit, a, b = ...
    local issecret = _G.issecretvalue
    if type(issecret) == "function" then
        if issecret(unit) or (a ~= nil and issecret(a)) or (b ~= nil and issecret(b)) then
            return false
        end
    end
    if Logic.Plain(unit) ~= "player" then
        return false
    end
    local name
    if type(b) == "number" then
        name = SpellNameFromID(b)
    elseif type(a) == "number" then
        name = SpellNameFromID(a)
    elseif type(a) == "string" and a ~= "" then
        name = a
    elseif type(b) == "string" and b ~= "" then
        name = b
    end
    return Logic.NameFold(name) == "mining"
end

-- Zones that have the picked ore: guide picks first, then best estimated veins per hour.
local function RankedZonesForOre(oreId)
    local list = ZonesForOre(oreId)
    if not oreId then
        return list
    end
    local ore = OreName(oreId)
    for i = 1, #list do
        list[i].est = EstimateFor(ore, list[i].id)
    end
    -- Guide standard (Tim 14:49 EST): Wowhead Forever picks, then Icy Veins
    -- picks, then the rest by the veins/hr estimate.
    return Logic.RankForOre(list, ore, EffectiveFaction())
end

local function CurrentZone()
    return Map.WalkToZoneMap(Map.PlayerMapID())
end

-- Zone-first: every zone with ore data; the zone you are in comes first.
local function AllZones()
    local list = Logic.AllMiningZones(GMZoneCounts(), Map.MapName, OreName)
    local cur = CurrentZone()
    if type(cur) ~= "number" then
        return list
    end
    local out, curItem = {}, nil
    for i = 1, #list do
        if list[i].id == cur then
            curItem = list[i]
        else
            out[#out + 1] = list[i]
        end
    end
    curItem = curItem or { id = cur, name = Map.MapName(cur), ores = 0 }
    if curItem.name then
        curItem.current = true
        table.insert(out, 1, curItem)
    end
    return out
end

-- Ores with data in one zone, best estimated veins per hour first.
local function OresInZone(zone)
    if type(zone) ~= "number" then
        return {}
    end
    local counts = GMZoneCounts()[zone] or {}
    local list = Logic.OresInZone(OreTypes(), zone, counts, function(name)
        return EstimateFor(name, zone)
    end)
    -- guide tags for the tooltip only; this list stays ranked by the estimate
    local faction = EffectiveFaction()
    for i = 1, #list do
        list[i].guide = (Logic.GuidePicks(list[i].name, faction))[zone]
    end
    return list
end
ns.Mining_OresInZone = OresInZone
ns.Mining_RankedZonesForOre = RankedZonesForOre

local function RankedZonesForLinked()
    local ids = Logic.OreIdList(LinkedOreIds())
    local primary = (db and db.oreId) or ids[1]
    if #ids <= 1 then
        return RankedZonesForOre(primary)
    end
    -- Guide picks and veins/hr follow the primary ore. Other linked ores
    -- add their zones so a shared route can still be opened there.
    local merged, seen = {}, {}
    local function take(list, primaryList)
        for j = 1, #list do
            local z = list[j]
            if type(z) == "table" and type(z.id) == "number" and not seen[z.id] then
                seen[z.id] = true
                if not primaryList then
                    z.est = EstimateFor(OreName(primary), z.id)
                end
                merged[#merged + 1] = z
            elseif type(z) == "table" and seen[z.id] then
                for k = 1, #merged do
                    if merged[k].id == z.id then
                        merged[k].count = (merged[k].count or 0) + (z.count or 0)
                        merged[k].hasCoords = merged[k].hasCoords or z.hasCoords
                    end
                end
            end
        end
    end
    local primaryZones = ZonesForOre(primary)
    local ore = OreName(primary)
    for i = 1, #primaryZones do
        primaryZones[i].est = EstimateFor(ore, primaryZones[i].id)
    end
    take(primaryZones, true)
    for i = 1, #ids do
        if ids[i] ~= primary then
            take(ZonesForOre(ids[i]), false)
        end
    end
    return Logic.RankForOre(merged, ore, EffectiveFaction())
end

function RefreshLists()
    UI.SetLists(OreTypes(), RankedZonesForLinked())
    if UI.SetZoneLists then
        local zone = ActiveZone()
        UI.SetZoneLists(AllZones(), OresInZone(zone))
    end
end

local function CurrentRouteIsRoad()
    local route = Map.GetRoute and Map.GetRoute() or nil
    return Logic.IsRoadRoute and Logic.IsRoadRoute(route) == true
end

ApplySavedDirection = function(route)
    if not db or type(route) ~= "table" then
        return
    end
    -- Roads keep one fixed order. A saved direction from another zone
    -- must not reverse Hyjal or any open road.
    if Logic.IsRoadRoute and Logic.IsRoadRoute(route) then
        return
    end
    -- Leave db.direction nil until the player picks. Only reorient when set.
    if db.direction == "cw" or db.direction == "ccw" then
        Logic.ApplyRouteDirection(route, db.direction)
    end
end

local function EffectiveDirection()
    if db and (db.direction == "cw" or db.direction == "ccw") then
        return db.direction, false
    end
    local route = Map.GetRoute()
    local detected = route and Logic.RouteDirection(route) or nil
    return detected, true
end

function ns.Mining_EffectiveDirection()
    if not db then
        InitDB()
    end
    return EffectiveDirection()
end

function ns.Mining_SetMinimapAlpha(n)
    if not db then
        InitDB()
    end
    if not db then
        return
    end
    local nextAlpha = Logic.ClampMinimapAlpha(n)
    if db.minimapAlpha == nextAlpha then
        return db.minimapAlpha
    end
    db.minimapAlpha = nextAlpha
    if Map.SetMinimapAlpha then
        Map.SetMinimapAlpha(db.minimapAlpha)
    end
    RefreshOptionsUI()
    return db.minimapAlpha
end

function ns.Mining_ToggleRouteDirection()
    if not db then
        InitDB()
    end
    if not db then
        return
    end
    local cur = db.direction
    if cur ~= "cw" and cur ~= "ccw" then
        cur = EffectiveDirection() or "cw"
    end
    SetRouteDirection(cur == "cw" and "ccw" or "cw")
end

local function SetRoadCount(want)
    if not db then
        return
    end
    want = Logic.NormalizeRoadCount(want)
    if db.roadCount == want then
        RefreshOptionsUI()
        return
    end
    db.roadCount = want
    -- Keep the current arrow node. Only the next stop changes.
    if UI.RefreshArrow then
        UI.RefreshArrow()
    end
    RefreshOptionsUI()
end

function ns.Mining_SetRoadCount(want)
    if not db then
        InitDB()
    end
    SetRoadCount(want)
    return db and db.roadCount
end

function ns.Mining_ToggleRoadCount()
    if not db then
        InitDB()
    end
    if not db then
        return
    end
    local cur = Logic.NormalizeRoadCount(db.roadCount)
    SetRoadCount(cur == "down" and "up" or "down")
end

function ns.Mining_ToggleDirectionOrCount()
    if CurrentRouteIsRoad() then
        ns.Mining_ToggleRoadCount()
        return
    end
    ns.Mining_ToggleRouteDirection()
end

SetRouteDirection = function(want)
    if not db then
        return
    end
    want = Logic.NormalizeDirection(want)
    if not want then
        return
    end
    local route = Map.GetRoute()
    db.direction = want
    if Logic.IsRoadRoute and Logic.IsRoadRoute(route) then
        RefreshOptionsUI()
        return
    end
    if type(route) == "table" and type(route.order) == "table" and #route.order >= 3 then
        local reversed = Logic.ApplyRouteDirection(route, want)
        if reversed then
            local n = #route.order
            local step = UI.ArrowStep and UI.ArrowStep() or 1
            if UI.SetArrowStep then
                UI.SetArrowStep(Logic.RemapStepAfterReverse(step, n))
            end
        end
        Map.SetRoute(route)
        if UI.RefreshArrow then
            UI.RefreshArrow()
        end
    end
    RefreshOptionsUI()
end

function Build(reason)
    if not db then
        return nil
    end
    local gm = GetGM2()
    local oreId = db.oreId
    local zone = ActiveZone()
    local ore = LinkedOreLabel() or OreName(oreId)
    local zoneName = (zone and Map.MapName(zone)) or "this zone"
    local oreKey = LinkedOreKey()

    if not db.enabled then
        Map.SetRoute(nil)
        if UI.OnArrowRouteChanged then
            UI.OnArrowRouteChanged()
        end
        UI.SetStatus(StatusText(nil, zone, oreId, gm))
        Log(reason or "build", { enabled = "off" })
        return nil
    end

    local nodes = {}
    if zone and HasLinkedOre() then
        nodes = Logic.CollectNodesMulti(gm, zone, LinkedOreIds(), LinkedOreNames(), VeinMarks())
    end
    local px, py = Map.PlayerMapPos(zone)
    local width, height = Map.ZoneSize(zone)
    local route
    if #nodes > 0 and Logic.WantsHyjalRoad and Logic.WantsHyjalRoad(zone, LinkedOreIds(), LinkedOreNames()) then
        route = Logic.BuildHyjalRoadRoute(nodes, {
            width = width,
            height = height,
            preset = db.hyjalPreset,
        })
    else
        route = Logic.BuildLoop(nodes, {
            width = width,
            height = height,
            threshold = (width and height) and db.clusterYards or nil,
            startX = px,
            startY = py,
            oreName = ore,
            zoneName = zoneName,
            gmLoaded = gm ~= nil,
            emptyMessage = Logic.EmptyMessage(ore, zoneName, gm ~= nil),
            mapId = zone,
            blockedLegs = BlockedLegsFor(zone),
        })
    end
    route.zone = zone
    route.oreId = oreId
    route.oreKey = oreKey
    local oreCopy = {}
    local liveIds = LinkedOreIds()
    if type(liveIds) == "table" then
        for id, on in pairs(liveIds) do
            oreCopy[id] = on
        end
    end
    route.oreIds = oreCopy
    route.nodes = nodes
    route.width = width
    route.height = height
    ApplySavedDirection(route)
    Map.SetRoute(route)
    Map.SetEnabled(db.showWorldMap, db.showMinimap)
    if UI.OnArrowRouteChanged then
        UI.OnArrowRouteChanged()
    end
    RefreshOptionsUI()
    UI.SetStatus(StatusText(route, zone, oreId, gm))
    Log(reason or "build", {
        ore = ore,
        zone = zoneName,
        zoneId = zone,
        nodes = #nodes,
        clusters = route.clusterCount,
        msg = route.message or "ok",
    })
    return route
end

-- 0.3.37: one chat line (and status line) per Build route / Show on map
-- click, so a click is never silent. Names only, never IDs.
function ns.Mining_ActionMessage(kind, route, shown)
    if not db then
        return "Mining is still loading. Try again in a moment."
    end
    if not db.enabled then
        return "Mining routes are off. Tick Route on under Options (or type /fmine on)."
    end
    local oreId = db.oreId
    if not HasLinkedOre() then
        return "Pick an ore first (Ore page), then click " .. (kind == "map" and "Show on map." or "Build route.")
    end
    local zone = (route and route.zone) or ActiveZone()
    local ore = LinkedOreLabel() or OreName(oreId)
    local zoneName = (zone and Map.MapName(zone)) or "this zone"
    local nodes = route and route.nodeCount or 0
    -- A clock stamp on the status line so a repeated click visibly answers
    -- even when the result is the same (24-hour client time).
    local stamp = ""
    if type(_G.date) == "function" then
        local ok, t = pcall(_G.date, "%H:%M:%S")
        if ok and type(t) == "string" then
            stamp = (kind == "map" and "Shown " or "Checked ") .. t .. ". "
        end
    end
    if nodes == 0 then
        local msg = Logic.NoNodesMessage(ore, zoneName, Logic.SuggestZones((ZonesForOre(oreId)), zone), GetGM2() ~= nil)
        if kind == "map" and shown then
            msg = zoneName .. " is open on the Notes map. " .. msg
        end
        UI.SetStatus(stamp .. msg)
        return msg
    end
    UI.SetStatus(stamp .. StatusText(route, zone, oreId, GetGM2()))
    if kind == "map" then
        if shown then
            return string.format("Showing the %s route in %s on the Notes map: %d stop(s).", ore, zoneName,
                route.clusterCount or 0)
        end
        return "The Notes map could not be opened. Click Map in the title bar, then try again."
    end
    local where = {}
    if ns.Map_IsVisible and ns.Map_IsVisible() then where[#where + 1] = "the Notes map" end
    if db.showMinimap ~= false then where[#where + 1] = "the minimap" end
    if db.showWorldMap ~= false then where[#where + 1] = "the world map" end
    local list = where[1]
    if #where == 2 then
        list = where[1] .. " and " .. where[2]
    elseif #where == 3 then
        list = where[1] .. ", " .. where[2] .. " and " .. where[3]
    end
    local drawn = (#where > 0) and (" Drawn on " .. list .. ".")
        or " Minimap and world-map lines are off under Options; click Show on map to see it."
    return string.format("Route built: %s in %s, %d node(s), %d stop(s).%s", ore, zoneName,
        nodes, route.clusterCount or 0, drawn)
end

local function MaybeRebuildOnZone(reason)
    if not db or not db.enabled then
        return
    end
    if type(db.zoneOverride) == "number" then
        return
    end
    local zone = ActiveZone()
    if zone == lastMapID then
        return
    end
    lastMapID = zone
    if HasLinkedOre() then
        Build(reason or "zone")
    end
end

local function PrintHelp()
    Say("Notes Mining tab (merged ForeverMining 0.1.9): pick an ore, then build an "
        .. "approximate straight-line loop in a zone.")
    Say("/fmine  open or close the Mining tab (also /pnotes mining)")
    Say("/fmine on|off  enable or disable drawing")
    Say("/fmine ore <name>  select an ore from the list (GatherMate2 types plus known Forever ores)")
    Say("/fmine zone current  use the current zone")
    Say("/fmine zone <name>  override the zone")
    Say("/fmine build  rebuild the loop (also runs on zone change when using the current zone)")
    Say("/fmine cluster <yards>  cluster range (default 80)")
    Say("/fmine minimap on|off  click-through route overlay on the minimap")
    Say("/fmine minialpha <0.1-1>  minimap route opacity (default 0.6)")
    Say("/fmine dir cw|ccw|toggle  route direction, clockwise or counterclockwise")
    Say("/fmine count up|down|toggle  Hyjal and open-road node count")
    Say("/fmine arrow on|off  show or hide the on-screen direction arrow")
    Say("/fmine arrow lock|unlock  lock or unlock dragging the arrow")
    Say("/fmine arrow scale <50-200>  arrow size percent (default 100)")
    Say("/fmine arrow alpha <10-100>  arrow opacity, 100 is solid (/fmine arrow transparency is the same)")
    Say("/fmine arrow text on|off  show or hide the name, yards, and step")
    Say("/fmine arrow reset  restore arrow place, size, and transparency")
    Say("/fmine arrow skip  go to the next stop on the loop")
    Say("/fmine arrow prev  go to the previous stop on the loop")
    Say("/fmine map on|off")
    Say("/fmine log  /fmine log on|off|clear")
    Say("/fmine reset  restore defaults")
    Say("The line is a farming loop, not a road path. GatherMate2 nodes are used when present; "
        .. "otherwise Wowhead Forever coordinates with a source tag.")
end

local function PrintStatus()
    local gm = GetGM2()
    local zone = ActiveZone()
    local route = Map.GetRoute()
    Say(StatusText(route, zone, db and db.oreId, gm))
    Say(string.format(
        "enabled=%s  ore=%s  zone=%s  cluster=%s  map=%s  minimap=%s"
            .. "  minialpha=%s  direction=%s  roadCount=%s  arrow=%s  scale=%s  alpha=%s  lock=%s  gm2=%s",
        tostring(db and db.enabled),
        OreName(db and db.oreId),
        (zone and Map.MapName(zone)) or "unknown zone",
        tostring(db and db.clusterYards),
        db and db.showWorldMap and "on" or "off",
        db and db.showMinimap and "on" or "off",
        tostring(db and db.minimapAlpha),
        tostring(db and db.direction or "unset"),
        tostring(db and db.roadCount or "up"),
        db and db.showArrow and "on" or "off",
        tostring(db and db.arrowScale),
        tostring(db and db.arrowAlpha),
        (db and db.arrowLocked) and "on" or "off",
        gm and "loaded" or "not loaded"
    ))
end

local function PrintLog()
    Say("log is " .. ((db and db.logEnabled) and "on" or "off") .. "  entries=" .. tostring(db and db.log and #db.log or
        0))
    local log = (db and db.log) or {}
    local start = #log - 19
    if start < 1 then
        start = 1
    end
    for i = start, #log do
        local e = log[i]
        local times = ""
        if e.n and e.n > 1 then
            times = " x" .. tostring(e.n)
        end
        print(string.format(
            "  t=%.1f ev=%s ore=%s zone=%s nodes=%s clusters=%s msg=%s%s",
            e.t or 0, e.ev or "?", e.ore or "?", e.zone or "?",
            tostring(e.nodes), tostring(e.clusters), e.msg or "", times
        ))
    end
    if #log == 0 then
        print("  (empty — turn on /fmine log on, then pick an ore or change zones)")
    end
end

local function Slash(msg)
    msg = string.lower(string.gsub(msg or "", "^%s+", ""))
    msg = string.gsub(msg, "%s+$", "")
    if msg == "" then
        UI.Toggle()
        if UI.IsShown() then
            RefreshLists()
        end
        return
    end
    if msg == "help" then
        PrintHelp()
        PrintStatus()
        return
    end
    if msg == "on" then
        db.enabled = true
        Build("slash")
        RefreshOptionsUI()
        PrintStatus()
        return
    end
    if msg == "off" then
        db.enabled = false
        Build("slash")
        RefreshOptionsUI()
        PrintStatus()
        return
    end
    if msg == "build" then
        Build("slash")
        PrintStatus()
        return
    end
    if msg == "reset" then
        db.enabled = true
        db.showMinimap = true
        db.minimapAlpha = Logic.MINIMAP_ALPHA_DEFAULT
        db.direction = nil
        db.roadCount = "up"
        db.showWorldMap = true
        db.showArrow = true
        db.arrowLocked = false
        db.arrowScale = Logic.ARROW_SCALE_DEFAULT
        db.arrowAlpha = Logic.ARROW_ALPHA_DEFAULT
        db.arrowShowText = true
        db.arrowX = nil
        db.arrowY = nil
        db.zoneOverride = nil
        db.clusterYards = Logic.DEFAULT_CLUSTER_YARDS
        db.hyjalPreset = "full"
        Build("slash")
        RefreshLists()
        if UI.EnsureArrow then
            UI.EnsureArrow()
        end
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        RefreshOptionsUI()
        PrintStatus()
        return
    end
    if msg == "minimap button on" or msg == "minimap button off" then
        Say("the Mining minimap button was removed in 0.3.44. Open Mining from the Notes button, "
            .. "/pnotes mining or /fmine.")
        return
    end
    if msg == "minimap on" then
        db.showMinimap = true
        Map.SetEnabled(nil, true)
        RefreshOptionsUI()
        Say("minimap overlay on.")
        return
    end
    if msg == "minimap off" then
        db.showMinimap = false
        Map.SetEnabled(nil, false)
        RefreshOptionsUI()
        Say("minimap overlay off.")
        return
    end
    local miniAlphaArg = msg:match("^minialpha%s+(%S+)$")
    if miniAlphaArg or msg == "minialpha" then
        if not miniAlphaArg then
            Say("minimap route opacity is " .. tostring(db.minimapAlpha) .. ".")
            return
        end
        local n = tonumber(miniAlphaArg)
        if not n then
            Say("minimap route opacity must be a number from 0.1 to 1.")
            return
        end
        ns.Mining_SetMinimapAlpha(n)
        Say("minimap route opacity set to " .. tostring(db.minimapAlpha) .. ".")
        return
    end
    local countArg = msg:match("^count%s+(%S+)$")
    if countArg or msg == "count" then
        if not countArg then
            Say("road count is " .. tostring(Logic.NormalizeRoadCount(db.roadCount)) .. ".")
            return
        end
        if countArg == "toggle" then
            ns.Mining_ToggleRoadCount()
        else
            local want = countArg
            if type(want) == "string" then
                want = string.lower(want)
            end
            if want ~= "up" and want ~= "down" then
                Say("road count must be up, down, or toggle.")
                return
            end
            ns.Mining_SetRoadCount(want)
        end
        Say("road count set to " .. tostring(db.roadCount) .. ".")
        return
    end
    local dirArg = msg:match("^dir%s+(%S+)$")
    if dirArg or msg == "dir" then
        if CurrentRouteIsRoad() then
            Say("this route is a road. Use /fmine count up|down|toggle.")
            return
        end
        if not dirArg then
            Say("direction is " .. tostring(db.direction or "unset") .. ".")
            return
        end
        if dirArg == "toggle" then
            ns.Mining_ToggleRouteDirection()
        else
            local want = Logic.NormalizeDirection(dirArg)
            if not want then
                Say("direction must be cw, ccw, or toggle.")
                return
            end
            SetRouteDirection(want)
        end
        Say("direction set to " .. tostring(db.direction) .. ".")
        return
    end
    if msg == "map on" then
        db.showWorldMap = true
        Map.SetEnabled(true, nil)
        if Map.GetRoute() then
            Map.SetRoute(Map.GetRoute())
        end
        RefreshOptionsUI()
        Say("world-map route on. Open the map yourself; this addon will not open it.")
        return
    end
    if msg == "map off" then
        db.showWorldMap = false
        Map.SetEnabled(false, nil)
        RefreshOptionsUI()
        Say("world-map route off.")
        return
    end
    local oreArg = msg:match("^ore%s+(.+)$")
    if oreArg then
        local hit = Logic.MatchOre(OreTypes(), oreArg)
        if not hit then
            Say("no GatherMate2 mining type matches " .. oreArg .. ".")
            return
        end
        db.oreId = hit.id
        db.oreIds = { [hit.id] = true }
        RefreshLists()
        Build("slash")
        PrintStatus()
        return
    end
    if msg == "zone current" or msg == "zone" then
        db.zoneOverride = nil
        RefreshLists()
        Build("slash")
        PrintStatus()
        return
    end
    local zoneArg = msg:match("^zone%s+(.+)$")
    if zoneArg then
        local hit = Logic.MatchZone(ZonesForOre(db.oreId), zoneArg)
        if not hit then
            -- Names only: zones are picked by name, never by a map number.
            Say("no zone with this ore matches " .. zoneArg .. ". Pick it on the Mining tab's Zone page.")
            return
        end
        db.zoneOverride = hit.id
        RefreshLists()
        Build("slash")
        PrintStatus()
        return
    end
    local yards = msg:match("^cluster%s+(%d+)$")
    if yards then
        local n = tonumber(yards)
        if not n or n < 10 or n > 400 then
            Say("cluster range must be 10 to 400 yards.")
            return
        end
        db.clusterYards = n
        Build("slash")
        PrintStatus()
        return
    end
    if msg == "log" or msg == "log status" then
        PrintLog()
        return
    end
    if msg == "log on" then
        db.logEnabled = true
        Say("log on. Entries go to SavedVariables (capped at " .. tostring(LOG_CAP) .. ").")
        PrintLog()
        return
    end
    if msg == "log off" then
        db.logEnabled = false
        Say("log off.")
        return
    end
    if msg == "log clear" then
        db.log = {}
        Say("log cleared.")
        return
    end

    if msg == "arrow" or msg == "arrow status" then
        Say(string.format(
            "arrow=%s  scale=%s%%  alpha=%s%%  lock=%s  text=%s",
            db and db.showArrow and "on" or "off",
            tostring(db and db.arrowScale),
            tostring(db and db.arrowAlpha),
            (db and db.arrowLocked) and "on" or "off",
            (db and db.arrowShowText ~= false) and "on" or "off"
        ))
        return
    end
    if msg == "arrow on" then
        db.showArrow = true
        if UI.EnsureArrow then
            UI.EnsureArrow()
        end
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        Say("direction arrow shown. It stays visible in combat and is click-through while you fight.")
        return
    end
    if msg == "arrow off" then
        db.showArrow = false
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        Say("direction arrow hidden. Type /fmine arrow on to show it.")
        return
    end
    if msg == "arrow lock" then
        db.arrowLocked = true
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        Say("direction arrow locked. It cannot be dragged.")
        return
    end
    if msg == "arrow unlock" then
        db.arrowLocked = false
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        Say("direction arrow unlocked. Drag it out of combat to move it.")
        return
    end
    if msg == "arrow text on" then
        db.arrowShowText = true
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        Say("arrow name, yards, and step shown.")
        return
    end
    if msg == "arrow text off" then
        db.arrowShowText = false
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        Say("arrow name, yards, and step hidden. The arrow itself is unchanged.")
        return
    end
    if msg == "arrow reset" then
        db.arrowLocked = false
        db.arrowScale = Logic.ARROW_SCALE_DEFAULT
        db.arrowAlpha = Logic.ARROW_ALPHA_DEFAULT
        db.arrowShowText = true
        db.arrowX = nil
        db.arrowY = nil
        if UI.EnsureArrow then
            UI.EnsureArrow()
        end
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        Say("arrow place, size, and transparency restored to defaults.")
        return
    end
    if msg == "arrow skip" then
        if UI.SkipArrowStep then
            UI.SkipArrowStep()
        end
        Say("arrow skipped to the next stop.")
        return
    end
    if msg == "arrow prev" then
        if UI.PrevArrowStep then
            UI.PrevArrowStep()
        end
        Say("arrow stepped back to the previous stop.")
        return
    end
    local scaleArg = msg:match("^arrow scale%s+([%-%d.]+)$")
    if scaleArg then
        local n = tonumber(scaleArg)
        if not n then
            Say("arrow scale must be a number from 50 to 200.")
            return
        end
        db.arrowScale = Logic.ClampArrowScale(n)
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        Say("arrow scale set to " .. tostring(db.arrowScale) .. "%.")
        return
    end
    local alphaArg = msg:match("^arrow alpha%s+([%-%d.]+)$")
        or msg:match("^arrow transparency%s+([%-%d.]+)$")
    if alphaArg then
        local n = tonumber(alphaArg)
        if not n then
            Say("arrow alpha must be a number from 10 to 100 (100 is solid).")
            return
        end
        db.arrowAlpha = Logic.ClampArrowAlpha(n)
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        Say("arrow alpha set to " .. tostring(db.arrowAlpha) .. "%.")
        return
    end
    if msg == "status" then
        PrintStatus()
        return
    end
    Say("unknown command. Type /fmine help")
end

UI.Bind({
    OnPickOre = function(id)
        db.oreId = id
        db.oreIds = { [id] = true }
        RefreshLists()
        Build("ui")
    end,
    OnToggleOreLink = function(id)
        if not db or type(id) ~= "number" then
            return
        end
        Logic.NormalizeOreIds(db)
        if db.oreIds[id] then
            local n = 0
            for _, on in pairs(db.oreIds) do
                if on then
                    n = n + 1
                end
            end
            if n <= 1 then
                Say("One ore always stays linked.")
                return
            end
            db.oreIds[id] = nil
            if db.oreId == id then
                db.oreId = nil
                Logic.NormalizeOreIds(db)
            end
        else
            db.oreIds[id] = true
            if type(db.oreId) ~= "number" then
                db.oreId = id
            end
        end
        RefreshLists()
        Build("ui")
    end,
    RouteOn = function()
        return not db or db.enabled ~= false
    end,
    SetRouteOn = function(v)
        if not db then
            return
        end
        db.enabled = v and true or false
        Build("ui")
        RefreshOptionsUI()
    end,
    ShowMinimapLines = function()
        return not db or db.showMinimap ~= false
    end,
    SetShowMinimapLines = function(v)
        if not db then
            return
        end
        db.showMinimap = v and true or false
        Map.SetEnabled(nil, db.showMinimap)
        RefreshOptionsUI()
    end,
    MinimapAlpha = function()
        return db and db.minimapAlpha
    end,
    SetMinimapAlpha = function(n)
        ns.Mining_SetMinimapAlpha(n)
    end,
    RouteDirection = function()
        return db and db.direction
    end,
    RouteDirectionEffective = function()
        local dir = EffectiveDirection()
        return dir
    end,
    RouteDirectionIsDefault = function()
        local _, isDefault = EffectiveDirection()
        return isDefault
    end,
    SetRouteDirection = function(v)
        SetRouteDirection(v)
        RefreshOptionsUI()
    end,
    ToggleRouteDirection = function()
        ns.Mining_ToggleDirectionOrCount()
    end,
    RoadCount = function()
        return db and Logic.NormalizeRoadCount(db.roadCount) or "up"
    end,
    IsRoadRoute = function()
        return CurrentRouteIsRoad()
    end,
    ToggleRoadCount = function()
        ns.Mining_ToggleRoadCount()
    end,
    ShowWorldMapLines = function()
        return not db or db.showWorldMap ~= false
    end,
    SetShowWorldMapLines = function(v)
        if not db then
            return
        end
        db.showWorldMap = v and true or false
        Map.SetEnabled(db.showWorldMap, nil)
        if db.showWorldMap and Map.GetRoute() then
            Map.SetRoute(Map.GetRoute())
        end
        RefreshOptionsUI()
    end,
    SetShowArrow = function(v)
        if not db then
            return
        end
        db.showArrow = v and true or false
        if UI.ApplyArrowSettings then
            UI.ApplyArrowSettings()
        end
        RefreshOptionsUI()
    end,
    TooltipInfo = function()
        local zone, isCurrent = ActiveZone()
        local zoneName = zone and Map.MapName(zone) or nil
        local oreId = db and db.oreId
        return {
            hasOre = HasLinkedOre(),
            oreName = LinkedOreLabel() or (oreId and OreName(oreId) or nil),
            zoneName = zoneName,
            zoneCurrent = isCurrent and true or false,
        }
    end,
    OreChoices = function()
        return OreTypes()
    end,
    OnWindowShown = function()
        RefreshLists()
    end,
    OnPickZone = function(id)
        db.zoneOverride = id
        RefreshLists()
        Build("ui")
    end,
    -- A guide-recommended zone with no route data: say so, keep the zone.
    OnRecommendedNoData = function(id, name)
        if not db then
            return nil
        end
        local ore = OreName(db.oreId)
        local zoneName = name or (id and Map.MapName(id)) or "That zone"
        local msg = string.format("%s is recommended for %s by the guides, but Notes has no route data there "
            .. "(no vein locations confirmed by two Forever sources, none in GatherMate2), so it cannot build a route.",
            zoneName, ore)
        Say(msg)
        local stamp = ""
        if type(_G.date) == "function" then
            local ok, t = pcall(_G.date, "%H:%M:%S")
            if ok and type(t) == "string" then
                stamp = "Checked " .. t .. ". "
            end
        end
        -- short status so the zone rows keep their room at 480x380
        UI.SetStatus(stamp .. string.format("%s: guide pick, no route data. No route to build.", zoneName))
        return msg
    end,
    -- 0.3.37: both buttons always answer in chat and in the status line.
    -- 0.3.36 rebuilt silently: with no nodes in the zone the status text was
    -- the same string as before the click and nothing was drawn, so the
    -- button looked dead (Tim, Feralas + Mithril, Nov 29 2026).
    OnBuild = function(reason)
        if not db then
            Say("Mining is still loading. Try again in a moment.")
            return nil
        end
        local route = Build(reason or "button")
        local msg = ns.Mining_ActionMessage("build", route)
        Say(msg)
        if route and (route.nodeCount or 0) > 0 and ns.Map_IsVisible and ns.Map_IsVisible()
            and ns.Map_ShowMiningZone then
            ns.Map_ShowMiningZone(route.zone)
        end
        return route
    end,
    OnShowOnMap = function()
        if not db then
            Say("Mining is still loading. Try again in a moment.")
            return nil
        end
        local route = Map.GetRoute()
        local zone = ActiveZone()
        if HasLinkedOre() and zone and (not route or route.zone ~= zone or route.oreKey ~= LinkedOreKey()) then
            route = Build("showmap")
        end
        zone = (route and route.zone) or zone
        if not zone then
            Say("No zone to show yet. Pick an ore and a zone first.")
            return nil
        end
        local shown = ns.Map_ShowMiningZone and ns.Map_ShowMiningZone(zone)
        Say(ns.Mining_ActionMessage("map", route, shown))
        return shown
    end,
    SelectedOre = function()
        return db and db.oreId
    end,
    SelectedOreIds = function()
        return LinkedOreIds()
    end,
    OreLinked = function(id)
        local ids = LinkedOreIds()
        return type(id) == "number" and ids[id] == true
    end,
    SelectedZone = function()
        return db and db.zoneOverride
    end,
    -- The zone the Zone page's ore list is for (picked zone, else current).
    ActiveZoneInfo = function()
        local zone, isCurrent = ActiveZone()
        return zone, zone and Map.MapName(zone) or nil, isCurrent and true or false
    end,
    SelectedOreName = function()
        return LinkedOreLabel()
    end,
    GuideFaction = function()
        return GuideFactionMode()
    end,
    SetGuideFaction = function(v)
        ns.Mining_SetGuideFaction(v)
    end,
    HyjalPreset = function()
        return Logic.NormalizeHyjalPreset(db and db.hyjalPreset)
    end,
    ShowHyjalPreset = function()
        local zone = ActiveZone()
        return Logic.WantsHyjalRoad and Logic.WantsHyjalRoad(zone, LinkedOreIds(), LinkedOreNames()) == true
    end,
    SetHyjalPreset = function(v)
        ns.Mining_SetHyjalPreset(v)
    end,
    SetVeinMark = function(name, mapID, x, y, state)
        ns.Mining_SetVeinMark(name, mapID, x, y, state, "menu")
    end,
    VeinState = function(name, mapID, x, y)
        return ns.Mining_VeinState(name, mapID, x, y)
    end,
    ShowArrow = function()
        return not db or db.showArrow ~= false
    end,
    ArrowLocked = function()
        return db and db.arrowLocked == true
    end,
    SetArrowLocked = function(v)
        if db then
            db.arrowLocked = v and true or false
            if UI.ApplyArrowSettings then
                UI.ApplyArrowSettings()
            end
        end
    end,
    ArrowScale = function()
        return db and db.arrowScale
    end,
    SetArrowScale = function(n)
        if db then
            db.arrowScale = Logic.ClampArrowScale(n)
            if UI.ApplyArrowSettings then
                UI.ApplyArrowSettings()
            end
        end
    end,
    ArrowAlpha = function()
        return db and db.arrowAlpha
    end,
    SetArrowAlpha = function(n)
        if db then
            db.arrowAlpha = Logic.ClampArrowAlpha(n)
            if UI.ApplyArrowSettings then
                UI.ApplyArrowSettings()
            end
        end
    end,
    ArrowShowText = function()
        return not db or db.arrowShowText ~= false
    end,
    SetArrowShowText = function(v)
        if db then
            db.arrowShowText = v ~= false
            if UI.ApplyArrowSettings then
                UI.ApplyArrowSettings()
            end
        end
    end,
    ArrowPosition = function()
        if db and type(db.arrowX) == "number" and type(db.arrowY) == "number" then
            return db.arrowX, db.arrowY
        end
        return nil, nil
    end,
    SetArrowPosition = function(x, y)
        if db and type(x) == "number" and type(y) == "number" then
            db.arrowX = x
            db.arrowY = y
        end
    end,
    ArrowOreName = function()
        return LinkedOreLabel() or OreName(db and db.oreId)
    end,
    LogArrow = function(ev, fields)
        Log(ev, fields)
    end,
})

-- ------------------------------------------------------------ settings home
-- Mining settings live in ForeverPriceNotesDB.mining. The standalone
-- ForeverMiningDB global is read (deep copy) once and never written.
local function DeepCopy(v, seen)
    if type(v) ~= "table" then
        return v
    end
    seen = seen or {}
    if seen[v] then
        return seen[v]
    end
    local out = {}
    seen[v] = out
    for k, x in pairs(v) do
        out[DeepCopy(k, seen)] = DeepCopy(x, seen)
    end
    return out
end

local function SameValue(a, b)
    if type(a) ~= type(b) then
        return false
    end
    if type(a) ~= "table" then
        return a == b
    end
    for k, x in pairs(a) do
        if not SameValue(x, b[k]) then
            return false
        end
    end
    for k in pairs(b) do
        if a[k] == nil then
            return false
        end
    end
    return true
end

-- Pure: copy the old standalone table into the Notes copy.
-- * dst nil: every old key is copied.
-- * dst exists (a load without the standalone made defaults first): an old
--   value replaces a key that is missing or still at its default; keys the
--   player changed in Notes are kept.
-- Returns the merged table and how many keys came from the old table.
function ns.Mining_MergeOld(dst, old, defaults)
    defaults = defaults or DEFAULTS
    if type(old) ~= "table" then
        return dst, 0
    end
    if type(dst) ~= "table" then
        return DeepCopy(old), (function()
            local n = 0
            for _ in pairs(old) do
                n = n + 1
            end
            return n
        end)()
    end
    local n = 0
    for k, v in pairs(old) do
        local cur = dst[k]
        local atDefault = cur == nil or SameValue(cur, defaults[k])
        if k == "log" and type(cur) == "table" and #cur == 0 then
            atDefault = true
        end
        if atDefault then
            dst[k] = DeepCopy(v)
            n = n + 1
        end
    end
    return dst, n
end

local function StandaloneLoaded()
    if type(_G.ForeverMiningEventFrame) == "table" then
        return true
    end
    return AddonLoaded("ForeverMining")
end
ns.Mining_StandaloneLoaded = StandaloneLoaded

local tookOver = false
local noticeShown = false

-- Quiet the standalone addon without touching its settings or files:
-- stop its events (so its login never builds a button, arrow or route),
-- clear its drawn route, hide anything it already made, and point /fmine
-- here. ForeverMiningDB is not changed.
local function TakeOver()
    if not StandaloneLoaded() then
        return false
    end
    local ev = _G.ForeverMiningEventFrame
    if type(ev) == "table" and type(ev.UnregisterAllEvents) == "function" then
        pcall(ev.UnregisterAllEvents, ev)
    end
    local oldMap = _G.ForeverMining_Map
    if type(oldMap) == "table" then
        if type(oldMap.SetEnabled) == "function" then
            pcall(oldMap.SetEnabled, false, false)
        end
        if type(oldMap.SetRoute) == "function" then
            pcall(oldMap.SetRoute, nil)
        end
    end
    local oldUI = _G.ForeverMining_UI
    if type(oldUI) == "table" then
        if type(oldUI.HideOreList) == "function" then
            pcall(oldUI.HideOreList)
        end
        if type(oldUI.HideMinimapTip) == "function" then
            pcall(oldUI.HideMinimapTip)
        end
        if type(oldUI.OnArrowRouteChanged) == "function" then
            pcall(oldUI.OnArrowRouteChanged)
        end
    end
    for _, name in ipairs({ "ForeverMiningMinimapButton", "ForeverMiningArrow", "ForeverMiningOreList",
        "ForeverMiningMinimapTip", "ForeverMiningFrame", "ForeverMiningMiniOverlay" }) do
        local f = _G[name]
        if type(f) == "table" and type(f.Hide) == "function" then
            pcall(f.Hide, f)
        end
    end
    -- Hidden frames run no OnUpdate; also drop the arrow's and overlay's.
    for _, name in ipairs({ "ForeverMiningArrow", "ForeverMiningMiniOverlay" }) do
        local f = _G[name]
        if type(f) == "table" and type(f.SetScript) == "function" then
            pcall(f.SetScript, f, "OnUpdate", nil)
        end
    end
    -- Write only our key. Never assign the SlashCmdList global itself:
    -- that taints it, and Forever's macro runner reads it for every
    -- non-secure macro line (RestedXP's "/tm" after "/targetexact"), so the
    -- click was blocked and blamed on Notes (lesson 62).
    local slashList = SlashCmdList
    if type(slashList) == "table" then
        slashList["FOREVERMINING"] = ns.Mining_Slash
    end
    tookOver = true
    return true
end
ns.Mining_TakeOver = TakeOver

function ns.Mining_TookOver()
    return tookOver
end

ns.MINING_STANDALONE_NOTICE = "The standalone ForeverMining addon is also enabled. Notes has taken over mining "
    .. "(one arrow, one route) and copied its settings, so ForeverMining can be disabled "
    .. "in the AddOns list. Its saved settings are left as they were."

function ns.Mining_StandaloneNotice()
    if tookOver or StandaloneLoaded() then
        return ns.MINING_STANDALONE_NOTICE
    end
    return nil
end

InitDB = function()
    if db then
        return db
    end
    if type(_G.ForeverPriceNotesDB) ~= "table" then
        _G.ForeverPriceNotesDB = {}
    end
    local root = _G.ForeverPriceNotesDB
    local old = _G.ForeverMiningDB
    if type(old) == "table" and root.miningMigrated ~= true then
        local merged, n = ns.Mining_MergeOld(root.mining, old, DEFAULTS)
        root.mining = merged
        root.miningMigrated = true
        root.miningMigratedFrom = { from = "ForeverMining", keys = n }
    end
    if type(root.mining) ~= "table" then
        root.mining = {}
    end
    db = root.mining
    CopyDefaults(db)
    return db
end
ns.Mining_InitDB = InitDB

function ns.Mining_DB()
    return db
end

function ns.Mining_BlockedLegCount(mapId)
    if not db then
        InitDB()
    end
    mapId = mapId or (Map.GetRoute() and Map.GetRoute().zone) or ActiveZone()
    local list = BlockedLegsFor(mapId)
    return list and #list or 0
end

function ns.Mining_ClearBlockedLegs(mapId)
    if not db then
        return 0
    end
    mapId = mapId or (Map.GetRoute() and Map.GetRoute().zone) or ActiveZone()
    if type(mapId) ~= "number" then
        return 0
    end
    if type(db.blockedLegs) ~= "table" then
        db.blockedLegs = {}
    end
    local n = ns.Mining_BlockedLegCount(mapId)
    db.blockedLegs[mapId] = nil
    local zname = (Map.MapName and Map.MapName(mapId)) or "this zone"
    if n > 0 then
        Build("clear-blocked")
        RefreshLists()
        Say("Cleared " .. tostring(n) .. " blocked " .. (n == 1 and "leg" or "legs") .. " in " .. zname .. ".")
    else
        Say("No blocked legs in " .. zname .. ".")
    end
    return n
end

-- Block the hop from the numbered stop (1-based route order) to the next
-- stop on the loop. map coords are the cluster centroids.
function ns.Mining_BlockLegToNext(stopIndex, mapId)
    if not db then
        return false
    end
    local route = Map.GetRoute()
    if type(route) ~= "table" or type(route.order) ~= "table" or type(route.clusters) ~= "table" then
        return false
    end
    local n = #route.order
    if n < 2 then
        return false
    end
    local i = tonumber(stopIndex)
    if type(i) ~= "number" or i < 1 or i > n or i ~= math.floor(i) then
        return false
    end
    if route.hyjalPreset or (route.open and i == n) then
        return false
    end
    local nxt = (i == n) and 1 or (i + 1)
    local a = route.clusters[route.order[i]]
    local b = route.clusters[route.order[nxt]]
    if type(a) ~= "table" or type(b) ~= "table" then
        return false
    end
    mapId = mapId or route.zone
    if type(mapId) ~= "number" then
        return false
    end
    if type(db.blockedLegs) ~= "table" then
        db.blockedLegs = {}
    end
    if type(db.blockedLegs[mapId]) ~= "table" then
        db.blockedLegs[mapId] = {}
    end
    local list = db.blockedLegs[mapId]
    local leg = { ax = a.x, ay = a.y, bx = b.x, by = b.y }
    local eps = route.matchEps
    if type(eps) ~= "number" then
        eps = Logic.BlockedMatchEps(route.clusters)
    end
    for j = 1, #list do
        if Logic.LegMatchesBlocked(a, b, list[j], eps) then
            Say("That leg is already blocked.")
            return true
        end
    end
    list[#list + 1] = leg
    local zname = (Map.MapName and Map.MapName(mapId)) or "this zone"
    Build("block-leg")
    RefreshLists()
    Say("Blocked the leg to the next stop in " .. zname .. ".")
    local rebuilt = Map.GetRoute()
    eps = rebuilt and rebuilt.matchEps
    local still = false
    if type(rebuilt) == "table" and type(rebuilt.order) == "table" and type(rebuilt.clusters) == "table" then
        for k = 1, #rebuilt.order do
            local p = rebuilt.clusters[rebuilt.order[k]]
            local q = rebuilt.clusters[rebuilt.order[(k == #rebuilt.order) and 1 or (k + 1)]]
            if Logic.LegMatchesBlocked(p, q, leg, eps) then
                still = true
                break
            end
        end
    end
    if still then
        Say("That leg is still used: there is no other way to link these stops.")
    end
    return true
end

-- Called by Core.lua (/pnotes mining ...).
function ns.Mining_Slash(msg)
    InitDB()
    return Slash(msg)
end


local function StartUp(event)
    InitDB()
    TakeOver()
    Map.OnRouteChanged = function(route)
        if ns.Map_SetMiningRoute then
            ns.Map_SetMiningRoute(route, db and db.enabled ~= false)
        end
    end
    Map.Ensure()
    if UI.EnsureArrow then
        UI.EnsureArrow()
    end
    if Map.SetMinimapAlpha then
        Map.SetMinimapAlpha(db.minimapAlpha)
    end
    Map.SetEnabled(db.showWorldMap, db.showMinimap)
    lastMapID = Map.WalkToZoneMap(Map.PlayerMapID())
    RefreshLists()
    if db.enabled and HasLinkedOre() then
        Build(event)
    else
        UI.SetStatus(StatusText(nil, ActiveZone(), db.oreId, GetGM2()))
    end
    if tookOver and not noticeShown then
        noticeShown = true
        Say(ns.MINING_STANDALONE_NOTICE)
    end
end

evFrame = _G.CreateFrame("Frame", "ForeverPriceNotesMiningEvents")
local started = false
evFrame:SetScript("OnEvent", function(_, event, ...)
    if event == "ADDON_LOADED" then
        local name = ...
        if name == addonName or name == "ForeverPriceNotes" then
            InitDB()
            TakeOver()
            return
        end
        if name == "ForeverMining" then
            -- The standalone loaded after us: quiet it before its login.
            TakeOver()
            if started and tookOver and not noticeShown then
                noticeShown = true
                Say(ns.MINING_STANDALONE_NOTICE)
            end
            return
        end
        if name == "Blizzard_WorldMap" or name == "GatherMate2" then
            if not db then
                return
            end
            Map.Ensure()
            if UI.EnsureArrow then
                UI.EnsureArrow()
            end
            if name == "GatherMate2" and HasLinkedOre() then
                RefreshLists()
            end
        end
        return
    end
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then
        if not started then
            started = true
            StartUp(event)
            -- Notes does not reopen its window at login, so the
            -- merged tab does not either (db.showWindow is kept as is).
        else
            TakeOver()
            MaybeRebuildOnZone(event)
        end
        return
    end
    if event == "ZONE_CHANGED_NEW_AREA" or event == "ZONE_CHANGED" or event == "ZONE_CHANGED_INDOORS" then
        MaybeRebuildOnZone(event)
        return
    end
    if event == "PLAYER_LOGOUT" then
        if db then
            db.showWindow = UI.IsShown() and true or false
        end
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        if MiningSpellSucceeded(...) then
            ns.Mining_OnMined()
        end
        return
    end
end)

evFrame:RegisterEvent("ADDON_LOADED")
evFrame:RegisterEvent("PLAYER_LOGIN")
evFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
evFrame:RegisterEvent("ZONE_CHANGED")
evFrame:RegisterEvent("ZONE_CHANGED_NEW_AREA")
evFrame:RegisterEvent("ZONE_CHANGED_INDOORS")
evFrame:RegisterEvent("PLAYER_LOGOUT")
evFrame:RegisterEvent("UNIT_SPELLCAST_SUCCEEDED")

-- /fmine and /forevermining keep working. If the standalone is enabled it
-- registered the same command first; TakeOver points it here.
SLASH_FOREVERMINING1 = "/fmine"
SLASH_FOREVERMINING2 = "/forevermining"
SlashCmdList["FOREVERMINING"] = ns.Mining_Slash
