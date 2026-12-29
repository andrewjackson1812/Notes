-- Notes 0.3.35 Mining tab: merged from ForeverMining 0.1.9 Map.lua.
local _, ns = ...
-- Tables live on the Notes namespace (ns.Mining*); frame names use FPNMining
-- so the standalone ForeverMining addon can stay installed.
-- ForeverMining 0.1.2 — world-map MapCanvas pins/lines and a click-through minimap overlay.
-- Does not call SetUserWaypoint, C_SuperTrack, OpenWorldMap, or write fields on Blizzard frames.

ns.MiningMap = ns.MiningMap or {}
local Map = ns.MiningMap
local Logic = ns.MiningLogic

local RAW_PIN_CAP = 400
local MINI_INTERVAL = 0.12

local route -- latest built route table
local miniFrame
local miniDots = {}
local miniLines = {}
local usedDots = 0
local usedLines = 0
local miniAccum = 0
local miniEnabled = true
local worldEnabled = true
local miniIdle = false -- 0.20.0 C5: HideMiniKids once on the idle transition
local miniAlpha = 0.6 -- 0.20.7: ForeverPriceNotesDB.mining.minimapAlpha

local Secret = function(v)
    return Logic.Secret(v, _G.issecretvalue)
end

local function Plain(v)
    return Logic.Plain(v, _G.issecretvalue)
end

local function GetXY(pos)
    if pos == nil or Secret(pos) then
        return nil, nil
    end
    local x, y
    if type(pos.GetXY) == "function" then
        local ok, px, py = pcall(pos.GetXY, pos)
        if ok then
            x, y = px, py
        end
    end
    if x == nil then
        x, y = pos.x, pos.y
    end
    x, y = Plain(x), Plain(y)
    if type(x) ~= "number" or type(y) ~= "number" then
        return nil, nil
    end
    return x, y
end

function Map.ZoneSize(mapID)
    mapID = Plain(mapID)
    if type(mapID) ~= "number" or not _G.C_Map or type(_G.C_Map.GetWorldPosFromMapPos) ~= "function" then
        return nil, nil
    end
    local function pos(nx, ny)
        local vec
        if type(_G.CreateVector2D) == "function" then
            vec = _G.CreateVector2D(nx, ny)
        else
            vec = { x = nx, y = ny }
        end
        local ok, continent, world = pcall(_G.C_Map.GetWorldPosFromMapPos, mapID, vec)
        if not ok or Secret(continent) or Secret(world) then
            return nil, nil
        end
        return GetXY(world)
    end
    local x1, y1 = pos(0, 0)
    local x2, y2 = pos(1, 1)
    if not x1 or not x2 then
        return nil, nil
    end
    -- WoW world x is North-South and world y is East-West. Callers
    -- (toOffset, ArrowOffsetYards, route yards) expect (EW, NS).
    return math.abs(y2 - y1), math.abs(x2 - x1)
end

function Map.MapName(mapID)
    mapID = Plain(mapID)
    if type(mapID) ~= "number" or not _G.C_Map or type(_G.C_Map.GetMapInfo) ~= "function" then
        return nil
    end
    local ok, info = pcall(_G.C_Map.GetMapInfo, mapID)
    if not ok or type(info) ~= "table" then
        return nil
    end
    local name = Plain(info.name)
    if type(name) == "string" and name ~= "" then
        return name
    end
    return nil
end

function Map.PlayerMapID()
    if not _G.C_Map or type(_G.C_Map.GetBestMapForUnit) ~= "function" then
        return nil
    end
    local ok, id = pcall(_G.C_Map.GetBestMapForUnit, "player")
    if not ok then
        return nil
    end
    return Plain(id)
end

function Map.PlayerMapPos(mapID)
    mapID = Plain(mapID)
    if type(mapID) ~= "number" or not _G.C_Map or type(_G.C_Map.GetPlayerMapPosition) ~= "function" then
        return nil, nil
    end
    local ok, pos = pcall(_G.C_Map.GetPlayerMapPosition, mapID, "player")
    if not ok or pos == nil or Secret(pos) then
        return nil, nil
    end
    return GetXY(pos)
end

function Map.WalkToZoneMap(mapID)
    -- Walk up from a subzone/micro map to a Zone-type map when possible.
    mapID = Plain(mapID)
    if type(mapID) ~= "number" or not _G.C_Map or type(_G.C_Map.GetMapInfo) ~= "function" then
        return mapID
    end
    local guard = 0
    local id = mapID
    while id and guard < 8 do
        guard = guard + 1
        local ok, info = pcall(_G.C_Map.GetMapInfo, id)
        if not ok or type(info) ~= "table" then
            break
        end
        local typ = Plain(info.mapType)
        local parent = Plain(info.parentMapID)
        local zoneType = _G.Enum and _G.Enum.UIMapType and _G.Enum.UIMapType.Zone
        if zoneType ~= nil and typ == zoneType then
            return id
        end
        if typ == 3 then -- Enum.UIMapType.Zone is 3 in this client family
            return id
        end
        if type(parent) ~= "number" or parent == 0 or parent == id then
            return id
        end
        id = parent
    end
    return mapID
end

-- Notes 0.3.35: world-map route without AddDataProvider (Notes
-- never calls a Blizzard map setter; lessons 1 and 35, quest_world_taint).
-- Our own click-through frame is parented and anchored TO the world map
-- canvas; dots and lines are drawn on it. Refreshed by a light ticker when
-- the map is open on the route's zone.
local worldFrame
local worldDots, worldStops, worldLines = {}, {}, {}
local worldKey
local worldTicker

local function WorldCanvas()
    local wm = _G.WorldMapFrame
    local sc = type(wm) == "table" and wm.ScrollContainer or nil
    return type(sc) == "table" and sc.Child or nil
end

local function WorldShown()
    local wm = _G.WorldMapFrame
    if type(wm) ~= "table" or type(wm.IsShown) ~= "function" then
        return false
    end
    local ok, v = pcall(wm.IsShown, wm)
    return ok and Plain(v) == true
end

local function CurrentMapID()
    local wm = _G.WorldMapFrame
    if type(wm) == "table" and type(wm.GetMapID) == "function" then
        local ok, id = pcall(wm.GetMapID, wm)
        if ok then
            return Plain(id)
        end
    end
    return nil
end

local function HideWorld()
    for i = 1, #worldDots do
        worldDots[i]:Hide()
    end
    for i = 1, #worldStops do
        worldStops[i]:Hide()
    end
    for i = 1, #worldLines do
        worldLines[i]:Hide()
    end
end

function Map.RefreshWorld()
    if not worldEnabled or not route or not route.order or #route.order == 0 or not WorldShown() then
        HideWorld()
        return
    end
    if route.zone and CurrentMapID() ~= route.zone then
        HideWorld()
        return
    end
    local canvas = WorldCanvas()
    if not canvas then
        HideWorld()
        return
    end
    if not worldFrame then
        worldFrame = _G.CreateFrame("Frame", "FPNMiningWorldOverlay", canvas)
        worldFrame:SetAllPoints(canvas)
        worldFrame:EnableMouse(false)
        if worldFrame.SetFrameStrata then
            pcall(worldFrame.SetFrameStrata, worldFrame, "HIGH")
        end
    end
    local w = Plain(canvas.GetWidth and canvas:GetWidth()) or 0
    local h = Plain(canvas.GetHeight and canvas:GetHeight()) or 0
    if type(w) ~= "number" or type(h) ~= "number" or w <= 0 or h <= 0 then
        HideWorld()
        return
    end
    local cs = 1
    local wm = _G.WorldMapFrame
    local sc = wm and wm.ScrollContainer
    if sc and type(sc.GetCanvasScale) == "function" then
        local ok, v = pcall(sc.GetCanvasScale, sc)
        v = Plain(ok and v or nil)
        if type(v) == "number" and v > 0 then
            cs = v
        end
    end
    local inv = 1 / cs
    worldFrame:Show()
    local nodes = route.nodes or {}
    local n = 0
    for i = 1, math.min(#nodes, RAW_PIN_CAP) do
        local nd = nodes[i]
        if type(nd) == "table" and type(nd.x) == "number" then
            n = n + 1
            local t = worldDots[n]
            if not t then
                t = worldFrame:CreateTexture(nil, "ARTWORK")
                worldDots[n] = t
            end
            if nd.unconfirmed and not nd.playerConfirmed then
                t:SetColorTexture(0.62, 0.62, 0.68, 0.95)
            elseif nd.playerConfirmed then
                t:SetColorTexture(0.95, 0.70, 0.15, 1)
            else
                t:SetColorTexture(0.70, 0.35, 0.12, 1)
            end
            t:SetSize(8 * inv, 8 * inv)
            t:ClearAllPoints()
            t:SetPoint("CENTER", worldFrame, "TOPLEFT", nd.x * w, -nd.y * h)
            t:Show()
        end
    end
    for i = n + 1, #worldDots do
        worldDots[i]:Hide()
    end
    local pts = {}
    for i = 1, #route.order do
        local c = route.clusters and route.clusters[route.order[i]]
        if c then
            pts[#pts + 1] = { x = c.x * w, y = c.y * h, i = i }
        end
    end
    local stopLabels = Logic and Logic.CombinedStopLabels and Logic.CombinedStopLabels(route)
    for i = 1, #pts do
        local s = worldStops[i]
        if not s then
            s = _G.CreateFrame("Frame", nil, worldFrame)
            s:EnableMouse(false)
            local bg = s:CreateTexture(nil, "ARTWORK")
            bg:SetAllPoints(s)
            bg:SetColorTexture(0.16, 0.11, 0.04, 1)
            local fs = s:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            fs:SetPoint("CENTER", s, "CENTER", 0, 0)
            fs:SetTextColor(1, 0.77, 0.31)
            s.Index = fs
            worldStops[i] = s
        end
        local label = stopLabels and stopLabels[pts[i].i] or (not stopLabels and tostring(pts[i].i) or nil)
        if not label then
            s:Hide()
        else
            local wide = math.max(18, 6 * #label + 6)
            s:SetSize(wide, 18)
            if s.SetScale then
                pcall(s.SetScale, s, inv)
            end
            s:ClearAllPoints()
            s:SetPoint("CENTER", worldFrame, "TOPLEFT", pts[i].x / inv, -pts[i].y / inv)
            s.Index:SetText(label)
            s:Show()
        end
    end
    for i = #pts + 1, #worldStops do
        worldStops[i]:Hide()
    end
    local nl = 0
    if #pts >= 2 and worldFrame.CreateLine then
        local lastSeg = route.open and (#pts - 1) or #pts
        for i = 1, lastSeg do
            local a, b = pts[i], pts[(i == #pts) and 1 or (i + 1)]
            nl = nl + 1
            local line = worldLines[nl]
            if not line then
                line = worldFrame:CreateLine(nil, "ARTWORK")
                if line.SetColorTexture then
                    line:SetColorTexture(1, 0.77, 0.31, 0.95)
                end
                worldLines[nl] = line
            end
            if line.SetThickness then
                line:SetThickness(3 * inv)
            end
            line:SetStartPoint("TOPLEFT", worldFrame, a.x, -a.y)
            line:SetEndPoint("TOPLEFT", worldFrame, b.x, -b.y)
            line:Show()
        end
    end
    for i = nl + 1, #worldLines do
        worldLines[i]:Hide()
    end
end

function Map.SetRoute(newRoute)
    route = newRoute
    miniIdle = false
    -- Notes: the same route is drawn on the Notes Map (Map.lua).
    if type(Map.OnRouteChanged) == "function" then
        pcall(Map.OnRouteChanged, route)
    end
    worldKey = nil
    if WorldShown() then
        pcall(Map.RefreshWorld)
    end
end

function Map.GetRoute()
    return route
end

function Map.SetMinimapAlpha(a)
    if Logic and Logic.ClampMinimapAlpha then
        miniAlpha = Logic.ClampMinimapAlpha(a)
    elseif type(a) == "number" then
        miniAlpha = a
    end
    if miniFrame and not miniIdle then
        pcall(Map.RefreshMinimap)
    end
end

function Map.GetMinimapAlpha()
    return miniAlpha
end

function Map.SetEnabled(world, mini)
    if world ~= nil then
        worldEnabled = world and true or false
    end
    if mini ~= nil then
        miniEnabled = mini and true or false
    end
    miniIdle = false
    worldKey = nil
    if WorldShown() then
        pcall(Map.RefreshWorld)
    end
    if miniFrame then
        if not (miniEnabled and route and route.order and #route.order > 0) then
            miniFrame:SetAlpha(0)
        end
    end
end

function Map.AttachWorldMap()
    if worldTicker then
        return true
    end
    worldTicker = _G.CreateFrame("Frame", "FPNMiningWorldTicker")
    local acc = 0
    worldTicker:SetScript("OnUpdate", function(_, elapsed)
        acc = acc + (elapsed or 0)
        if acc < 0.15 then
            return
        end
        acc = 0
        if not WorldShown() then
            if worldKey then
                worldKey = nil
                HideWorld()
            end
            return
        end
        local sc = _G.WorldMapFrame and _G.WorldMapFrame.ScrollContainer
        local cs = sc and type(sc.GetCanvasScale) == "function" and Plain(sc:GetCanvasScale()) or 1
        local key = tostring(CurrentMapID()) .. ":" .. tostring(cs) .. ":"
            .. tostring(route) .. ":" .. tostring(worldEnabled)
        if key ~= worldKey then
            worldKey = key
            pcall(Map.RefreshWorld)
        end
    end)
    return true
end

-- Minimap overlay: our own frame on UIParent, click-through. No Minimap setters.
local function EnsureMini()
    if miniFrame then
        return miniFrame
    end
    miniFrame = _G.CreateFrame("Frame", "FPNMiningMiniOverlay", _G.UIParent)
    miniFrame:SetFrameStrata("MEDIUM")
    miniFrame:EnableMouse(false)
    miniFrame:SetAlpha(0)
    miniFrame:SetScript("OnUpdate", function(_, elapsed)
        miniAccum = miniAccum + (elapsed or 0)
        if miniAccum < MINI_INTERVAL then
            return
        end
        miniAccum = 0
        Map.RefreshMinimap()
    end)
    return miniFrame
end

local function MiniNodeSize()
    return (Logic and Logic.MINI_NODE_SIZE) or 12
end

local function MiniNodeStroke()
    return (Logic and Logic.MINI_NODE_STROKE) or 2
end

-- Hollow square outline: four edge textures, fully transparent center so
-- WoW's gold Find Minerals blip stays visible under the route node.
local function MakeMiniOutline(parent)
    local size = MiniNodeSize()
    local stroke = MiniNodeStroke()
    local f = _G.CreateFrame("Frame", nil, parent)
    f:EnableMouse(false)
    f:SetSize(size, size)
    local function bar()
        local t = f:CreateTexture(nil, "OVERLAY")
        t:SetColorTexture(1, 0.77, 0.31, miniAlpha)
        return t
    end
    -- Four non-overlapping bars: top and bottom span the full width;
    -- left and right sit between them so corners are not drawn twice.
    local top = bar()
    top:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
    top:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
    top:SetHeight(stroke)
    local bot = bar()
    bot:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
    bot:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
    bot:SetHeight(stroke)
    local left = bar()
    left:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -stroke)
    left:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, stroke)
    left:SetWidth(stroke)
    local right = bar()
    right:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, -stroke)
    right:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, stroke)
    right:SetWidth(stroke)
    f._edges = { top, bot, left, right }
    f._hollow = true
    return f
end

local function PaintMiniOutline(dot, alpha)
    if not dot then
        return
    end
    local size = MiniNodeSize()
    local stroke = MiniNodeStroke()
    dot:SetSize(size, size)
    local edges = dot._edges
    if type(edges) == "table" then
        for i = 1, #edges do
            local t = edges[i]
            if t and t.SetColorTexture then
                t:SetColorTexture(1, 0.77, 0.31, alpha)
            end
        end
        if edges[1] and edges[1].SetHeight then
            edges[1]:SetHeight(stroke)
        end
        if edges[2] and edges[2].SetHeight then
            edges[2]:SetHeight(stroke)
        end
        if edges[3] and edges[3].SetWidth then
            edges[3]:SetWidth(stroke)
        end
        if edges[4] and edges[4].SetWidth then
            edges[4]:SetWidth(stroke)
        end
    end
end

local function AcquireMiniDot()
    usedDots = usedDots + 1
    local i = usedDots
    if not miniDots[i] then
        miniDots[i] = MakeMiniOutline(miniFrame)
    end
    return miniDots[i]
end

local function AcquireMiniLine()
    usedLines = usedLines + 1
    local i = usedLines
    if not miniLines[i] then
        local line = miniFrame:CreateLine()
        if line.SetColorTexture then
            line:SetColorTexture(1, 0.77, 0.31, miniAlpha)
        elseif line.SetVertexColor then
            line:SetVertexColor(1, 0.77, 0.31, miniAlpha)
        end
        if line.SetThickness then
            line:SetThickness(2)
        end
        miniLines[i] = line
    end
    return miniLines[i]
end

local function HideMiniKids()
    usedDots = 0
    usedLines = 0
    for i = 1, #miniDots do
        local dot = miniDots[i]
        if dot then
            dot:Hide()
        end
    end
    for i = 1, #miniLines do
        local line = miniLines[i]
        if line then
            if line.SetStartPoint then
                pcall(line.SetStartPoint, line, "CENTER", miniFrame, 0, 0)
                pcall(line.SetEndPoint, line, "CENTER", miniFrame, 0, 0)
            end
            line:Hide()
        end
    end
end

local function idleMini(frame)
    -- Keep the click-through overlay shown (alpha 0). Do not Hide() it.
    frame:SetAlpha(0)
    if miniIdle then
        return
    end
    HideMiniKids()
    miniIdle = true
end

function Map.RefreshMinimap()
    local frame = EnsureMini()
    local minimap = _G.Minimap
    if not miniEnabled or not route or not route.order or #route.order == 0 or not minimap or not minimap.GetLeft then
        idleMini(frame)
        return
    end
    if minimap.IsVisible and not minimap:IsVisible() then
        idleMini(frame)
        return
    end
    local left = minimap:GetLeft()
    local bottom = minimap:GetBottom()
    local width = minimap:GetWidth()
    local height = minimap:GetHeight()
    local scale = (minimap.GetEffectiveScale and minimap:GetEffectiveScale()) or 1
    local uiScale = (_G.UIParent and _G.UIParent.GetEffectiveScale and _G.UIParent:GetEffectiveScale()) or 1
    left = Plain(left)
    bottom = Plain(bottom)
    width = Plain(width)
    height = Plain(height)
    if type(left) ~= "number" or type(bottom) ~= "number" or type(width) ~= "number" then
        idleMini(frame)
        return
    end

    local mapID = route.zone
    local px, py = Map.PlayerMapPos(mapID)
    if not px then
        idleMini(frame)
        return
    end
    local zw, zh = route.width, route.height
    if not zw or not zh then
        zw, zh = Map.ZoneSize(mapID)
    end
    local view
    if _G.C_Minimap and type(_G.C_Minimap.GetViewRadius) == "function" then
        local ok, yards = pcall(_G.C_Minimap.GetViewRadius)
        if ok then
            view = Plain(yards)
        end
    end
    if type(view) ~= "number" or view <= 0 then
        idleMini(frame)
        return
    end
    -- Position our overlay over the minimap in UIParent space.
    local factor = scale / uiScale
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", _G.UIParent, "BOTTOMLEFT", left * factor, bottom * factor)
    frame:SetSize(width * factor, height * factor)
    frame:SetAlpha(1)
    miniIdle = false
    local rotate = false
    local facing = 0
    if type(_G.GetCVar) == "function" then
        local ok, v = pcall(_G.GetCVar, "rotateMinimap")
        if ok and Plain(v) == "1" then
            rotate = true
        end
    end
    if rotate and type(_G.GetPlayerFacing) == "function" then
        local ok, f = pcall(_G.GetPlayerFacing)
        if ok then
            facing = Plain(f)
            if type(facing) ~= "number" then
                rotate = false
                facing = 0
            end
        else
            rotate = false
        end
    end

    local fw, fh = frame:GetWidth(), frame:GetHeight()
    local cx, cy = fw / 2, fh / 2
    local radiusPx = math.min(fw, fh) / 2 - 2

    local function toOffset(nx, ny)
        if not zw or not zh or zw <= 0 or zh <= 0 then
            return nil, nil
        end
        local dx = (nx - px) * zw
        local dy = (ny - py) * zh
        -- Map y grows south; world/minimap y is typically inverted vs screen.
        -- Place "north" (smaller map y) toward the top of the minimap.
        local wx, wy = dx, -dy
        if rotate then
            local c, s = math.cos(-facing), math.sin(-facing)
            wx, wy = wx * c - wy * s, wx * s + wy * c
        end
        local sx = cx + (wx / view) * radiusPx
        local sy = cy + (wy / view) * radiusPx
        return sx, sy
    end

    local function inside(sx, sy)
        local dx, dy = sx - cx, sy - cy
        return (dx * dx + dy * dy) <= (radiusPx * radiusPx)
    end

    HideMiniKids()
    local pts = {}
    local seenMini = {}
    for i = 1, #route.order do
        local c = route.clusters[route.order[i]]
        if c then
            local sx, sy = toOffset(c.x, c.y)
            if sx and inside(sx, sy) then
                local key = Logic and Logic.CoordKey and Logic.CoordKey(c.x, c.y)
                -- Hide the outline when any corner of the 12 px square
                -- would stick out past the round minimap edge.
                local half = MiniNodeSize() / 2
                local fits = true
                if Logic and Logic.MiniNodeSquareFits then
                    fits = Logic.MiniNodeSquareFits(sx, sy, half, cx, cy, radiusPx)
                end
                if not (key and seenMini[key]) then
                    if key then
                        seenMini[key] = true
                    end
                    if fits then
                        local dot = AcquireMiniDot()
                        dot:ClearAllPoints()
                        dot:SetPoint("CENTER", frame, "BOTTOMLEFT", sx, sy)
                        PaintMiniOutline(dot, miniAlpha)
                        dot:Show()
                    end
                end
                pts[#pts + 1] = { x = sx, y = sy, i = i, trim = fits }
            elseif sx then
                pts[#pts + 1] = { x = sx, y = sy, i = i, out = true }
            end
        end
    end
    -- Clip every segment to the current minimap circle (radiusPx already
    -- follows the overlay size; node projection uses C_Minimap.GetViewRadius).
    -- CreateLine is not reliably clipped by SetClipsChildren, so clip in
    -- math, including both-outside chords that cross the disk.
    if #route.order >= 2 and Logic and Logic.ClipSegmentToCircle then
        local lastSeg = route.open and (#route.order - 1) or #route.order
        for i = 1, lastSeg do
            local a = pts[i]
            local b = pts[i == #route.order and 1 or (i + 1)]
            if a and b then
                local x1, y1, x2, y2 = Logic.ClipSegmentToCircle(a.x, a.y, b.x, b.y, cx, cy, radiusPx)
                if x1 then
                    -- Stop at the hollow square edge so the node center stays empty.
                    local rA, rB = 0, 0
                    local dx, dy = x2 - x1, y2 - y1
                    local len = math.sqrt(dx * dx + dy * dy)
                    if len > 1e-6 and Logic.SquareOutlineTrim then
                        local ux, uy = dx / len, dy / len
                        local half = MiniNodeSize() / 2
                        if not a.out and a.trim ~= false then
                            rA = Logic.SquareOutlineTrim(ux, uy, half)
                        end
                        if not b.out and b.trim ~= false then
                            rB = Logic.SquareOutlineTrim(-ux, -uy, half)
                        end
                    end
                    if Logic.ShortenSegmentAtNodes then
                        x1, y1, x2, y2 = Logic.ShortenSegmentAtNodes(x1, y1, x2, y2, rA, rB)
                    end
                end
                if x1 then
                    local line = AcquireMiniLine()
                    line:SetStartPoint("BOTTOMLEFT", frame, x1, y1)
                    line:SetEndPoint("BOTTOMLEFT", frame, x2, y2)
                    if line.SetThickness then
                        line:SetThickness(2)
                    end
                    if line.SetColorTexture then
                        line:SetColorTexture(1, 0.77, 0.31, miniAlpha)
                    elseif line.SetVertexColor then
                        line:SetVertexColor(1, 0.77, 0.31, miniAlpha)
                    end
                    line:Show()
                end
            end
        end
    end
end

function Map.Ensure()
    EnsureMini()
    Map.AttachWorldMap()
end

