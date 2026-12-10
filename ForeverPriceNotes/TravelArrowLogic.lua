-- Notes 0.12.0: travel waypoint arrow, pure logic (no frames, no game calls).
-- Type coordinates, and an on-screen arrow points from the character to that
-- spot with the distance in yards. Separate from the Mining-route arrow
-- (MiningArrow.lua / FPNMiningArrow): own frame name, own saved keys.
local _, ns = ...

ns.TravelArrowLogic = ns.TravelArrowLogic or {}
local TL = ns.TravelArrowLogic

TL.FRAME_NAME = "FPNTravelArrow"
TL.ARRIVE_YARDS = 10
TL.SCALE_MIN = 50
TL.SCALE_MAX = 200
TL.SCALE_DEFAULT = 100
TL.SCALE_STEP = 10
-- Opacity in percent (Tim, 12:25 EST: "allow me to control size and transparency").
TL.ALPHA_MIN = 10
TL.ALPHA_MAX = 100
TL.ALPHA_DEFAULT = 100
TL.ALPHA_STEP = 10

TL.MSG_NO_POSITION = "No position here. The arrow comes back when your position is known again."
TL.MSG_OTHER_CONTINENT = "This waypoint is on another continent."
TL.MSG_NO_SIZE = "Can't measure distance on this map."
TL.MSG_NO_TARGET = "No waypoint set. Type /wayp 45.2 60.1 [zone]."
TL.MSG_NO_ZONE = "Your zone is not known here. Type a zone name, like /wayp Elwynn Forest 45.2 60.1."

local function isNum(v)
    return type(v) == "number" and v == v and v ~= math.huge and v ~= -math.huge
end

local function trim(s)
    if type(s) ~= "string" then
        return ""
    end
    return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- /pnotes way <rest> and /wayp <rest>. Single control words only; anything
-- else is coordinate text for the existing parser (ns.parseWaypointText).
-- /wayp with nothing after it opens or closes the arrow (keeps the waypoint);
-- /pnotes way with nothing after it prints the status.
local WORDS = {
    clear = "clear", remove = "clear", stop = "clear", delete = "clear",
    on = "show", show = "show", open = "show",
    off = "hide", hide = "hide", close = "hide",
    toggle = "toggle", status = "status",
    lock = "lock", unlock = "unlock", reset = "reset",
}

function TL.ParseCommand(rest, isWayp)
    local t = trim(rest)
    local lower = t:lower()
    if lower == "" then
        return { action = isWayp and "toggle" or "status" }
    end
    if WORDS[lower] then
        return { action = WORDS[lower] }
    end
    local n = lower:match("^scale%s+(%-?[%d%.]+)%%?$")
    if n then
        return { action = "scale", value = tonumber(n) }
    end
    if lower == "scale" or lower == "size" then
        return { action = "scale", value = nil }
    end
    n = lower:match("^size%s+(%-?[%d%.]+)%%?$")
    if n then
        return { action = "scale", value = tonumber(n) }
    end
    n = lower:match("^alpha%s+(%-?[%d%.]+)%%?$") or lower:match("^opacity%s+(%-?[%d%.]+)%%?$")
        or lower:match("^transparency%s+(%-?[%d%.]+)%%?$")
    if n then
        return { action = "alpha", value = tonumber(n) }
    end
    if lower == "alpha" or lower == "opacity" or lower == "transparency" then
        return { action = "alpha", value = nil }
    end
    return { action = "set", text = t }
end

function TL.ClampScale(n)
    if not isNum(n) then
        return TL.SCALE_DEFAULT
    end
    if n < TL.SCALE_MIN then
        return TL.SCALE_MIN
    end
    if n > TL.SCALE_MAX then
        return TL.SCALE_MAX
    end
    return math.floor(n + 0.5)
end

function TL.ClampAlpha(n)
    if not isNum(n) then
        return TL.ALPHA_DEFAULT
    end
    if n < TL.ALPHA_MIN then
        return TL.ALPHA_MIN
    end
    if n > TL.ALPHA_MAX then
        return TL.ALPHA_MAX
    end
    return math.floor(n + 0.5)
end

function TL.CanDrag(locked, inCombat)
    return locked ~= true and inCombat ~= true
end

-- A saved target: uiMapID plus 0-1 map position. Anything else is dropped.
function TL.NormalizeTarget(t)
    if type(t) ~= "table" then
        return nil
    end
    local mapID = tonumber(t.mapID)
    local x, y = tonumber(t.x), tonumber(t.y)
    if not isNum(mapID) or mapID < 1 or mapID ~= math.floor(mapID) then
        return nil
    end
    if not isNum(x) or not isNum(y) or x < 0 or x > 1 or y < 0 or y > 1 then
        return nil
    end
    local out = { mapID = mapID, x = x, y = y }
    if type(t.zone) == "string" and t.zone ~= "" then
        out.zone = t.zone
    end
    return out
end

-- db.travelArrow = { targets = { [charKey] = target }, hidden, locked, x, y, scale, alpha }
-- Targets are per character; shown/hidden, place, lock and scale are shared.
-- hidden = the player closed the arrow (/wayp); the waypoint is kept.
function TL.NormalizeSaved(sv)
    if type(sv) ~= "table" then
        sv = {}
    end
    local targets = {}
    if type(sv.targets) == "table" then
        for k, v in pairs(sv.targets) do
            if type(k) == "string" and k ~= "" then
                local t = TL.NormalizeTarget(v)
                if t then
                    targets[k] = t
                end
            end
        end
    end
    sv.targets = targets
    sv.locked = sv.locked == true
    sv.hidden = sv.hidden == true
    if not (isNum(sv.x) and isNum(sv.y)) then
        sv.x, sv.y = nil, nil
    end
    sv.scale = TL.ClampScale(sv.scale)
    sv.alpha = TL.ClampAlpha(sv.alpha)
    return sv
end

function TL.CharKey(name, realm)
    if type(name) ~= "string" or name == "" then
        return "default"
    end
    if type(realm) ~= "string" or realm == "" then
        return name
    end
    return name .. "-" .. realm
end

-- Player's position on the target map from world positions.
-- O, EX, EY: world positions of the target map's (0,0), (1,0) and (0,1).
-- P: player's world position. Returns the player's 0-1 position on the
-- target map (it may be outside 0-1 when the player is in another zone).
-- Uses only the map's own basis, so it does not depend on which world axis
-- points north.
function TL.SolveMapPos(P, O, EX, EY)
    if type(P) ~= "table" or type(O) ~= "table" or type(EX) ~= "table" or type(EY) ~= "table" then
        return nil, nil
    end
    local ax, ay = EX.x - O.x, EX.y - O.y
    local bx, by = EY.x - O.x, EY.y - O.y
    local dx, dy = P.x - O.x, P.y - O.y
    local det = ax * by - ay * bx
    if not isNum(det) or math.abs(det) < 1e-9 then
        return nil, nil
    end
    local u = (dx * by - dy * bx) / det
    local v = (ax * dy - ay * dx) / det
    if not isNum(u) or not isNum(v) then
        return nil, nil
    end
    return u, v
end

-- Map width and height in yards from the same three world points.
function TL.MapSizeYards(O, EX, EY)
    if type(O) ~= "table" or type(EX) ~= "table" or type(EY) ~= "table" then
        return nil, nil
    end
    local w = math.sqrt((EX.x - O.x) ^ 2 + (EX.y - O.y) ^ 2)
    local h = math.sqrt((EY.x - O.x) ^ 2 + (EY.y - O.y) ^ 2)
    if not isNum(w) or not isNum(h) or w <= 0 or h <= 0 then
        return nil, nil
    end
    return w, h
end

-- Map positions (y grows south) to yards and a screen heading in radians.
-- The chevron points up at rest and turns counter-clockwise. Facing comes
-- from GetPlayerFacing: 0 = north, counter-clockwise (pi/2 = west).
-- Same convention as the Mining arrow and the quest map player dot.
function TL.YardsAndHeading(px, py, tx, ty, width, height, facing)
    if not (isNum(px) and isNum(py) and isNum(tx) and isNum(ty)) then
        return nil, nil
    end
    if not (isNum(width) and isNum(height)) or width <= 0 or height <= 0 then
        return nil, nil
    end
    local east = (tx - px) * width
    local north = -((ty - py) * height)
    local yards = math.sqrt(east * east + north * north)
    if not isNum(facing) then
        return yards, nil
    end
    local bearing = math.atan2(-east, north)
    local heading = bearing - facing
    -- Keep it in -pi..pi so it is easy to read in logs and tests.
    while heading > math.pi do
        heading = heading - 2 * math.pi
    end
    while heading < -math.pi do
        heading = heading + 2 * math.pi
    end
    return yards, heading
end

function TL.Arrived(yards)
    return isNum(yards) and yards <= TL.ARRIVE_YARDS
end

function TL.FormatYards(yards)
    if not isNum(yards) then
        return nil
    end
    local yd = math.floor(yards + 0.5)
    if yd >= 10000 then
        return string.format("%.1fk yards", yd / 1000)
    end
    return string.format("%d %s", yd, yd == 1 and "yard" or "yards")
end

function TL.FormatCoords(t)
    if type(t) ~= "table" then
        return ""
    end
    return string.format("%.1f, %.1f", (t.x or 0) * 100, (t.y or 0) * 100)
end

function TL.FormatTarget(t)
    if type(t) ~= "table" then
        return ""
    end
    local coords = string.format("%.1f, %.1f", (t.x or 0) * 100, (t.y or 0) * 100)
    if type(t.zone) == "string" and t.zone ~= "" then
        return t.zone .. " " .. coords
    end
    return coords
end

-- 0.12.1: saved place (db.travelArrow.x/y) is in UIParent units.
-- GetLeft/GetBottom and SetPoint offsets are in the arrow's own units.
-- Blizzard converts GetLeft into another frame's units by multiplying by
-- frameEffectiveScale / targetEffectiveScale (SpellBookFrameTutorials).
-- PixelUtil snaps SetPoint offsets with the positioned region's effective scale.
function TL.ToParentUnits(value, frameEff, parentEff)
    if not isNum(value) then
        return nil
    end
    if not isNum(frameEff) or frameEff <= 0 then
        frameEff = 1
    end
    if not isNum(parentEff) or parentEff <= 0 then
        parentEff = 1
    end
    return value * frameEff / parentEff
end

function TL.ToFrameUnits(value, frameEff, parentEff)
    if not isNum(value) then
        return nil
    end
    if not isNum(frameEff) or frameEff <= 0 then
        frameEff = 1
    end
    if not isNum(parentEff) or parentEff <= 0 then
        parentEff = 1
    end
    return value * parentEff / frameEff
end
