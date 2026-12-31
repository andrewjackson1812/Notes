-- Notes 0.20.6: Explorer guide, pure logic (no frames, no game calls).
-- Remaining unexplored subzones, nearest-first order, and route wrap.
local _, ns = ...

local function isNum(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function areaId(area)
    if type(area) ~= "table" then
        return nil
    end
    return area[1]
end

local function areaXY(area)
    if type(area) ~= "table" then
        return nil, nil
    end
    return area[3], area[4]
end

function ns.Explorer_RectKey(ox, oy, tw, th)
    if not (isNum(ox) and isNum(oy) and isNum(tw) and isNum(th)) then
        return nil
    end
    return string.format("%d,%d,%d,%d", ox, oy, tw, th)
end

function ns.Explorer_GetZone(mapID)
    mapID = tonumber(mapID)
    if not isNum(mapID) then
        return nil
    end
    local zones = ns.ExplorerZones
    if type(zones) ~= "table" then
        return nil
    end
    local zone = zones[mapID]
    if type(zone) ~= "table" or type(zone.areas) ~= "table" then
        return nil
    end
    return zone
end

local function overlayExplored(exploredByOverlayID, overlayID)
    if type(exploredByOverlayID) ~= "table" or overlayID == nil then
        return false
    end
    local v = exploredByOverlayID[overlayID]
    return v == true or v == 1
end

local function rectExplored(exploredByRect, area)
    if type(exploredByRect) ~= "table" or type(area) ~= "table" then
        return false
    end
    local hasCurrent = isNum(area[9]) and isNum(area[10]) and isNum(area[11]) and isNum(area[12])
    if hasCurrent then
        local currentKey = ns.Explorer_RectKey(area[9], area[10], area[11], area[12])
        if currentKey and (exploredByRect[currentKey] == true or exploredByRect[currentKey] == 1) then
            return true
        end
    end
    local key = ns.Explorer_RectKey(area[5], area[6], area[7], area[8])
    if key and (exploredByRect[key] == true or exploredByRect[key] == 1) then
        return true
    end
    -- Also accept a list of { ox, oy, tw, th } or texture tables.
    for _, rec in pairs(exploredByRect) do
        if type(rec) == "table" then
            local ox = rec.ox or rec.offsetX or rec[1]
            local oy = rec.oy or rec.offsetY or rec[2]
            local tw = rec.tw or rec.textureWidth or rec[3]
            local th = rec.th or rec.textureHeight or rec[4]
            if hasCurrent and ox == area[9] and oy == area[10] and tw == area[11] and th == area[12] then
                return true
            end
            if ox == area[5] and oy == area[6] and tw == area[7] and th == area[8] then
                return true
            end
        end
    end
    return false
end

-- remaining, exploredCount, totalCount.
-- Primary: exploredByOverlayID[overlayID] from GetAchievementCriteriaInfo.
-- Fallback: exploredByRect from GetExploredMapTextures (ox, oy, tw, th).
function ns.Explorer_FilterRemaining(zone, exploredByOverlayID, exploredByRect)
    local remaining = {}
    if type(zone) ~= "table" or type(zone.areas) ~= "table" then
        return remaining, 0, 0
    end
    local exploredCount = 0
    local overlayHas = type(exploredByOverlayID) == "table"
        and next(exploredByOverlayID) ~= nil
    local totalCount = #zone.areas
    for i = 1, totalCount do
        local area = zone.areas[i]
        local explored = false
        local overlayID = areaId(area)
        if overlayHas and exploredByOverlayID[overlayID] ~= nil then
            explored = overlayExplored(exploredByOverlayID, overlayID)
        elseif type(exploredByRect) == "table" then
            -- No criteria row for this overlay: fall back to map textures.
            explored = rectExplored(exploredByRect, area)
        elseif overlayHas then
            explored = overlayExplored(exploredByOverlayID, overlayID)
        end
        if explored then
            exploredCount = exploredCount + 1
        elseif type(area) == "table" then
            remaining[#remaining + 1] = area
        end
    end
    return remaining, exploredCount, totalCount
end

local function dist2(ax, ay, bx, by)
    local dx = (ax or 0) - (bx or 0)
    local dy = (ay or 0) - (by or 0)
    return dx * dx + dy * dy
end

-- Greedy nearest-neighbor from (px or 0.5, py or 0.5).
function ns.Explorer_OrderNearest(remaining, px, py)
    local ordered = {}
    if type(remaining) ~= "table" then
        return ordered
    end
    if not isNum(px) then
        px = 0.5
    end
    if not isNum(py) then
        py = 0.5
    end
    local pool = {}
    for i = 1, #remaining do
        pool[i] = remaining[i]
    end
    local cx, cy = px, py
    while #pool > 0 do
        local bestI, bestD = 1, nil
        for i = 1, #pool do
            local x, y = areaXY(pool[i])
            local d = dist2(cx, cy, x or 0.5, y or 0.5)
            if bestD == nil or d < bestD then
                bestD = d
                bestI = i
            end
        end
        local pick = table.remove(pool, bestI)
        ordered[#ordered + 1] = pick
        cx, cy = areaXY(pick)
        if not isNum(cx) then
            cx = px
        end
        if not isNum(cy) then
            cy = py
        end
    end
    return ordered
end

function ns.Explorer_RouteCurrent(route)
    if type(route) ~= "table" or type(route.stops) ~= "table" then
        return nil
    end
    local n = #route.stops
    if n < 1 then
        return nil
    end
    local i = tonumber(route.index) or 1
    if i < 1 or i > n then
        i = 1
        route.index = 1
    end
    return route.stops[i], i, n
end

function ns.Explorer_RouteNext(route)
    if type(route) ~= "table" or type(route.stops) ~= "table" then
        return nil
    end
    local n = #route.stops
    if n < 1 then
        route.index = 1
        return nil
    end
    local i = tonumber(route.index) or 1
    i = i + 1
    if i > n then
        i = 1
    end
    route.index = i
    return route.stops[i], i, n
end

function ns.Explorer_RoutePrev(route)
    if type(route) ~= "table" or type(route.stops) ~= "table" then
        return nil
    end
    local n = #route.stops
    if n < 1 then
        route.index = 1
        return nil
    end
    local i = tonumber(route.index) or 1
    i = i - 1
    if i < 1 then
        i = n
    end
    route.index = i
    return route.stops[i], i, n
end

-- Drop explored stops and point at the nearest remaining from (px, py).
function ns.Explorer_RouteRemoveExplored(route, remaining, px, py)
    if type(route) ~= "table" then
        return nil
    end
    remaining = remaining or {}
    route.stops = ns.Explorer_OrderNearest(remaining, px, py)
    route.index = 1
    return ns.Explorer_RouteCurrent(route)
end

function ns.Explorer_MakeRoute(remaining, px, py)
    local route = { stops = {}, index = 1 }
    ns.Explorer_RouteRemoveExplored(route, remaining, px, py)
    return route
end

function ns.Explorer_AreaName(area)
    if type(area) ~= "table" then
        return "Area"
    end
    if type(area[2]) == "string" and area[2] ~= "" then
        return area[2]
    end
    return "Area"
end

function ns.Explorer_Progress(done, total)
    done = tonumber(done) or 0
    total = tonumber(total) or 0
    return string.format("(%d/%d)", done, total)
end

function ns.Explorer_Label(area, done, total)
    local name = ns.Explorer_AreaName(area)
    return name .. " " .. ns.Explorer_Progress(done, total)
end

-- World Map Explorer button layer. MapCanvas pins sit well above
-- WorldMapFrame's own MEDIUM level, so the button uses DIALOG (or a
-- higher strata when the map itself is fullscreen or tooltip).
function ns.Explorer_WorldButtonLayer(wmStrata, wmLevel)
    local lvl = tonumber(wmLevel)
    if not isNum(lvl) then
        lvl = 0
    end
    local raised = lvl + 20
    if wmStrata == "FULLSCREEN" or wmStrata == "FULLSCREEN_DIALOG" then
        return "FULLSCREEN_DIALOG", math.max(raised, 5000)
    end
    if wmStrata == "TOOLTIP" then
        return "TOOLTIP", math.max(raised, 5000)
    end
    -- Unknown strata, or BACKGROUND / LOW / MEDIUM / HIGH / DIALOG.
    return "DIALOG", math.max(raised, 500)
end
