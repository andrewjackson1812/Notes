-- Notes 0.20.6: Explorer guide runtime.
-- Click Explorer in an Explore Azeroth zone and the Travel Arrow walks
-- remaining unexplored subzones, nearest-first, auto-advancing on discovery.
-- Events and the 1.0s refresh run only while Explorer is active.
local _, ns = ...

local EVENTS = {
    "CRITERIA_UPDATE",
    "ACHIEVEMENT_EARNED",
    "MAP_EXPLORATION_UPDATED",
    "ZONE_CHANGED",
    "ZONE_CHANGED_INDOORS",
    "ZONE_CHANGED_NEW_AREA",
}

local REFRESH = 1.0
local cfg = {}
local active = false
local zoneMapID = nil
local zone = nil
local route = nil
local exploredIDs = {}
local doneCount, totalCount = 0, 0
local eventFrame, worldBtn, worldBtnFS, worldBtnBG
local accum = 0
local worldHooked = false
local releasing = false

local function explorerSay(msg)
    if type(cfg.say) == "function" then
        cfg.say(msg)
        return
    end
    if type(_G.print) == "function" then
        _G.print(msg)
    end
end

local function Plain(v)
    if v == nil then
        return nil
    end
    if type(_G.issecretvalue) == "function" then
        local ok, s = pcall(_G.issecretvalue, v)
        if not ok or s then
            return nil
        end
    end
    return v
end

local function PlainNum(v)
    v = Plain(v)
    if type(v) == "number" and v == v then
        return v
    end
    return nil
end

local function BestMap()
    local C = _G.C_Map
    if not C or type(C.GetBestMapForUnit) ~= "function" then
        return nil
    end
    local ok, id = pcall(C.GetBestMapForUnit, "player")
    if not ok then
        return nil
    end
    return PlainNum(id)
end

local function MapName(mapID)
    local z = ns.Explorer_GetZone(mapID)
    if z and type(z.name) == "string" and z.name ~= "" then
        return z.name
    end
    local C = _G.C_Map
    if type(mapID) == "number" and C and type(C.GetMapInfo) == "function" then
        local ok, info = pcall(C.GetMapInfo, mapID)
        if ok and type(info) == "table" then
            local name = Plain(info.name)
            if type(name) == "string" and name ~= "" then
                return name
            end
        end
    end
    return "this zone"
end

local function ZoneMapFor(mapID)
    local C = _G.C_Map
    if type(mapID) ~= "number" or not C or type(C.GetMapInfo) ~= "function" then
        return mapID
    end
    local id = mapID
    for _ = 1, 6 do
        if ns.Explorer_GetZone(id) then
            return id
        end
        local ok, info = pcall(C.GetMapInfo, id)
        if not ok or type(info) ~= "table" then
            break
        end
        local typ = PlainNum(info.mapType)
        local parent = PlainNum(info.parentMapID)
        if typ == nil or typ <= 3 or not parent or parent < 1 then
            break
        end
        id = parent
    end
    return id
end

function ns.Explorer_ResolveMapID(mapID)
    mapID = PlainNum(mapID)
    if mapID and ns.Explorer_GetZone(mapID) then
        return mapID
    end
    local walked = mapID and ZoneMapFor(mapID) or nil
    if walked and ns.Explorer_GetZone(walked) then
        return walked
    end
    local best = BestMap()
    if best and ns.Explorer_GetZone(best) then
        return best
    end
    local playerZone = best and ZoneMapFor(best) or nil
    if playerZone and ns.Explorer_GetZone(playerZone) then
        return playerZone
    end
    return mapID or best
end

local function PlayerXY(mapID)
    local C = _G.C_Map
    if type(mapID) ~= "number" or not C then
        return 0.5, 0.5
    end
    if type(C.GetPlayerMapPosition) == "function" then
        local ok, pos = pcall(C.GetPlayerMapPosition, mapID, "player")
        if ok and pos ~= nil then
            pos = Plain(pos)
            if pos == nil then
                return nil, nil
            end
            local x, y
            if type(pos) == "table" or type(pos) == "userdata" then
                if type(pos.GetXY) == "function" then
                    local ok2, px, py = pcall(pos.GetXY, pos)
                    if ok2 then
                        x, y = px, py
                    end
                end
                if x == nil then
                    local ok3, px, py = pcall(function()
                        return pos.x, pos.y
                    end)
                    if ok3 then
                        x, y = px, py
                    end
                end
            end
            x, y = PlainNum(x), PlainNum(y)
            if x and y then
                return x, y
            end
        end
    end
    return 0.5, 0.5
end

local function CriteriaMap(achID)
    achID = PlainNum(achID)
    if not achID then
        return nil
    end
    if type(_G.GetAchievementNumCriteria) ~= "function" then
        return nil
    end
    if type(_G.GetAchievementCriteriaInfo) ~= "function" then
        return nil
    end
    local okN, n = pcall(_G.GetAchievementNumCriteria, achID)
    n = okN and PlainNum(n) or nil
    if not n or n < 1 then
        return nil
    end
    local map = {}
    local any = false
    for k = 1, n do
        local ok, a, _, c, _, _, _, _, h = pcall(_G.GetAchievementCriteriaInfo, achID, k)
        if ok then
            local completed, assetID
            if type(a) == "table" then
                completed = Plain(a.completed)
                if completed == nil then
                    completed = Plain(a.done)
                end
                assetID = PlainNum(a.assetID)
            else
                completed = Plain(c)
                assetID = PlainNum(h)
            end
            if assetID then
                any = true
                map[assetID] = completed == true or completed == 1
            end
        end
    end
    if not any then
        return nil
    end
    return map
end

local function TextureMap(mapID)
    local C = _G.C_MapExplorationInfo
    if type(mapID) ~= "number" or not C then
        return nil
    end
    if type(C.GetExploredMapTextures) ~= "function" then
        return nil
    end
    local ok, list = pcall(C.GetExploredMapTextures, mapID)
    if not ok then
        return nil
    end
    list = Plain(list)
    if type(list) ~= "table" then
        return nil
    end
    local map = {}
    for i = 1, #list do
        local rec = Plain(list[i])
        if type(rec) == "table" then
            local ox = PlainNum(rec.offsetX or rec.ox or rec[1])
            local oy = PlainNum(rec.offsetY or rec.oy or rec[2])
            local tw = PlainNum(rec.textureWidth or rec.tw or rec[3])
            local th = PlainNum(rec.textureHeight or rec.th or rec[4])
            local key = ns.Explorer_RectKey(ox, oy, tw, th)
            if key then
                map[key] = true
            end
        end
    end
    return map
end

local function ReadExplored(z, mapID)
    -- Always read textures too: a missing criteria row falls back per area.
    return CriteriaMap(z and z.achID), TextureMap(mapID)
end

local function PaintButtons()
    if type(ns.Map_PaintExplorer) == "function" then
        pcall(ns.Map_PaintExplorer)
    end
    if worldBtnFS then
        if active then
            worldBtnFS:SetText("Explorer: On")
        else
            worldBtnFS:SetText("Explorer")
        end
    end
    if worldBtnBG and worldBtnBG.SetColorTexture then
        if active then
            worldBtnBG:SetColorTexture(0.12, 0.42, 0.2, 1)
        else
            worldBtnBG:SetColorTexture(0.18, 0.22, 0.3, 1)
        end
    end
end

local function PointArrow()
    local area = ns.Explorer_RouteCurrent(route)
    if not area or not zoneMapID then
        return
    end
    local label = ns.Explorer_AreaName(area)
    local progress = ns.Explorer_Progress(doneCount, totalCount)
    if type(ns.TravelArrow_SetExplorer) == "function" then
        ns.TravelArrow_SetExplorer(
            zoneMapID,
            area[3],
            area[4],
            label,
            function()
                ns.Explorer_Prev()
            end,
            function()
                ns.Explorer_Next()
            end,
            function()
                ns.Explorer_Stop()
            end,
            progress
        )
    end
end

local function Unregister()
    if not eventFrame then
        return
    end
    pcall(eventFrame.UnregisterAllEvents, eventFrame)
    eventFrame:SetScript("OnEvent", nil)
    eventFrame:SetScript("OnUpdate", nil)
    eventFrame:Hide()
end

local function Register()
    if type(_G.CreateFrame) ~= "function" then
        return
    end
    if not eventFrame then
        local ok, f = pcall(_G.CreateFrame, "Frame", "FPNExplorerEvents")
        if not ok or not f then
            return
        end
        eventFrame = f
    end
    for i = 1, #EVENTS do
        pcall(eventFrame.RegisterEvent, eventFrame, EVENTS[i])
    end
    eventFrame:SetScript("OnEvent", function(_, event)
        ns.Explorer_OnEvent(event)
    end)
    accum = REFRESH
    eventFrame:SetScript("OnUpdate", function(_, elapsed)
        ns.Explorer_OnUpdate(elapsed)
    end)
    eventFrame:Show()
end

local function SnapshotExplored(remaining, z)
    exploredIDs = {}
    if type(z) ~= "table" or type(z.areas) ~= "table" then
        return
    end
    local still = {}
    for i = 1, #remaining do
        still[remaining[i][1]] = true
    end
    for i = 1, #z.areas do
        local id = z.areas[i][1]
        if not still[id] then
            exploredIDs[id] = true
        end
    end
end

local function RefreshProgress(announce)
    if not active or not zone or not zoneMapID then
        return
    end
    local overlay, rects = ReadExplored(zone, zoneMapID)
    local remaining, explored, total = ns.Explorer_FilterRemaining(zone, overlay, rects)
    doneCount, totalCount = explored, total
    local newly = {}
    if type(zone.areas) == "table" then
        local still = {}
        for i = 1, #remaining do
            still[remaining[i][1]] = true
        end
        for i = 1, #zone.areas do
            local area = zone.areas[i]
            local id = area[1]
            if not still[id] and not exploredIDs[id] then
                newly[#newly + 1] = area
            end
            if not still[id] then
                exploredIDs[id] = true
            end
        end
    end
    if announce then
        for i = 1, #newly do
            explorerSay(string.format(
                "Notes Explorer: Discovered %s (%d/%d in %s)",
                ns.Explorer_AreaName(newly[i]),
                doneCount,
                totalCount,
                zone.name or MapName(zoneMapID)
            ))
        end
    end
    if #remaining < 1 then
        explorerSay(string.format(
            "Notes Explorer: %s fully explored (%d/%d)!",
            zone.name or MapName(zoneMapID),
            totalCount,
            totalCount
        ))
        ns.Explorer_Stop(true)
        return
    end
    local current = ns.Explorer_RouteCurrent(route)
    local keepID = current and current[1]
    local still = {}
    for i = 1, #remaining do
        still[remaining[i][1]] = remaining[i]
    end
    local keptStops = {}
    local keepIndex = nil
    if route and type(route.stops) == "table" then
        for i = 1, #route.stops do
            local stop = route.stops[i]
            local id = stop and stop[1]
            if id and still[id] then
                keptStops[#keptStops + 1] = still[id]
                if id == keepID then
                    keepIndex = #keptStops
                end
            end
        end
    end
    local resort = (announce and #newly > 0)
        or keepIndex == nil
        or #keptStops ~= #remaining
    if resort then
        local px, py = PlayerXY(zoneMapID)
        ns.Explorer_RouteRemoveExplored(route, remaining, px, py)
    else
        route.stops = keptStops
        route.index = keepIndex
    end
    PointArrow()
    PaintButtons()
end

function ns.Explorer_OnEvent(_)
    if not active then
        return
    end
    -- Coalesce criteria bursts: refresh once on the next 1s tick.
    accum = REFRESH
end

function ns.Explorer_OnUpdate(elapsed)
    if not active then
        return
    end
    accum = accum + (tonumber(elapsed) or 0)
    if accum < REFRESH then
        return
    end
    accum = 0
    RefreshProgress(true)
end

function ns.Explorer_Start(mapID)
    mapID = ns.Explorer_ResolveMapID(mapID)
    local z = ns.Explorer_GetZone(mapID)
    if not z then
        explorerSay("Notes Explorer: No Explore Azeroth areas in " .. MapName(mapID) .. ".")
        return false
    end
    local overlay, rects = ReadExplored(z, mapID)
    local remaining, explored, total = ns.Explorer_FilterRemaining(z, overlay, rects)
    if #remaining < 1 then
        explorerSay(string.format(
            "Notes Explorer: %s is already 100%% explored (%d/%d).",
            z.name or MapName(mapID),
            total,
            total
        ))
        return false
    end
    if active then
        ns.Explorer_Stop(true)
    end
    active = true
    zoneMapID = mapID
    zone = z
    doneCount, totalCount = explored, total
    local px, py = PlayerXY(mapID)
    route = ns.Explorer_MakeRoute(remaining, px, py)
    SnapshotExplored(remaining, z)
    Register()
    PointArrow()
    PaintButtons()
    local area = ns.Explorer_RouteCurrent(route)
    explorerSay(string.format(
        "Notes Explorer: %s, %d left (%d/%d). Next: %s.",
        z.name or MapName(mapID),
        #remaining,
        explored,
        total,
        ns.Explorer_AreaName(area)
    ))
    return true
end

function ns.Explorer_Stop(silent)
    local was = active
    active = false
    zoneMapID = nil
    zone = nil
    route = nil
    exploredIDs = {}
    doneCount, totalCount = 0, 0
    Unregister()
    if not releasing and type(ns.TravelArrow_ClearExplorer) == "function" then
        pcall(ns.TravelArrow_ClearExplorer)
    end
    PaintButtons()
    if was and not silent then
        explorerSay("Notes Explorer: stopped.")
    end
    return was
end

function ns.Explorer_Toggle(mapID)
    mapID = ns.Explorer_ResolveMapID(mapID)
    if active and (mapID == nil or mapID == zoneMapID) then
        ns.Explorer_Stop()
        return false
    end
    return ns.Explorer_Start(mapID)
end

function ns.Explorer_Next()
    if not active or not route then
        return nil
    end
    local area = ns.Explorer_RouteNext(route)
    PointArrow()
    PaintButtons()
    return area
end

function ns.Explorer_Prev()
    if not active or not route then
        return nil
    end
    local area = ns.Explorer_RoutePrev(route)
    PointArrow()
    PaintButtons()
    return area
end

function ns.Explorer_GetStatus()
    local area = route and ns.Explorer_RouteCurrent(route) or nil
    local left = 0
    if route and type(route.stops) == "table" then
        left = #route.stops
    end
    return {
        active = active,
        mapID = zoneMapID,
        zone = zone and zone.name or nil,
        done = doneCount,
        total = totalCount,
        left = left,
        area = area and ns.Explorer_AreaName(area) or nil,
        label = area and ns.Explorer_Label(area, doneCount, totalCount) or nil,
    }
end

function ns.Explorer_Active()
    return active == true
end

function ns.Explorer_EventFrame()
    return eventFrame
end

-- TravelArrow_Set took the arrow for a typed waypoint.
function ns.Explorer_OnArrowReleased()
    if not active then
        return
    end
    releasing = true
    ns.Explorer_Stop(true)
    releasing = false
end

local function WorldMapID()
    local wm = _G.WorldMapFrame
    if not wm or type(wm.GetMapID) ~= "function" then
        return BestMap()
    end
    local ok, id = pcall(wm.GetMapID, wm)
    if not ok then
        return BestMap()
    end
    return PlainNum(id) or BestMap()
end

local function PlaceWorldButton()
    if not worldBtn or not _G.WorldMapFrame then
        return
    end
    worldBtn:ClearAllPoints()
    -- Bottom-left of the world map, 32 px up so the Player: coordinates stay visible.
    worldBtn:SetPoint("BOTTOMLEFT", _G.WorldMapFrame, "BOTTOMLEFT", 12, 32)
    local wm = _G.WorldMapFrame
    local strata, lvl
    if type(wm.GetFrameStrata) == "function" then
        local ok, s = pcall(wm.GetFrameStrata, wm)
        strata = ok and Plain(s) or nil
        if type(strata) ~= "string" or strata == "" then
            strata = nil
        end
    end
    if type(wm.GetFrameLevel) == "function" then
        local ok, n = pcall(wm.GetFrameLevel, wm)
        lvl = ok and PlainNum(n) or nil
    end
    local btnStrata, btnLevel = "DIALOG", 500
    if type(ns.Explorer_WorldButtonLayer) == "function" then
        local pickedStrata, pickedLevel = ns.Explorer_WorldButtonLayer(strata, lvl)
        if type(pickedStrata) == "string" and pickedStrata ~= "" then
            btnStrata = pickedStrata
        end
        if type(pickedLevel) == "number" then
            btnLevel = pickedLevel
        end
    elseif lvl then
        btnLevel = math.max(lvl + 20, 500)
    end
    pcall(worldBtn.SetFrameStrata, worldBtn, btnStrata)
    pcall(worldBtn.SetFrameLevel, worldBtn, btnLevel)
end

local function ShowWorldButton()
    if not worldBtn then
        return
    end
    PlaceWorldButton()
    PaintButtons()
    worldBtn:Show()
end

local function ClearWorldButtonUpdate()
    if worldBtn and type(worldBtn.SetScript) == "function" then
        pcall(worldBtn.SetScript, worldBtn, "OnUpdate", nil)
    end
end

local function HideWorldButton()
    if worldBtn then
        ClearWorldButtonUpdate()
        worldBtn:Hide()
    end
end

-- OnSizeChanged can fire before WorldMapFrame strata updates. Re-place
-- once on the next drawn frame, then drop the one-shot OnUpdate.
local function ScheduleWorldButtonReplace()
    if not worldBtn or type(worldBtn.SetScript) ~= "function" then
        return
    end
    pcall(worldBtn.SetScript, worldBtn, "OnUpdate", function(self)
        pcall(self.SetScript, self, "OnUpdate", nil)
        local wm = _G.WorldMapFrame
        if type(self.IsShown) == "function" and self:IsShown()
            and wm and type(wm.IsShown) == "function" and wm:IsShown() then
            PlaceWorldButton()
        end
    end)
end

local function BuildWorldButton()
    if worldBtn or type(_G.CreateFrame) ~= "function" or not _G.UIParent then
        return worldBtn
    end
    local ok, b = pcall(_G.CreateFrame, "Button", "FPNExplorerWorldBtn", _G.UIParent)
    if not ok or not b then
        return nil
    end
    worldBtn = b
    worldBtn:SetSize(88, 20)
    pcall(worldBtn.SetFrameStrata, worldBtn, "HIGH")
    worldBtnBG = worldBtn:CreateTexture(nil, "BACKGROUND")
    worldBtnBG:SetAllPoints()
    worldBtnBG:SetColorTexture(0.18, 0.22, 0.3, 1)
    worldBtnFS = worldBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    worldBtnFS:SetPoint("CENTER", 0, 0)
    worldBtnFS:SetText("Explorer")
    worldBtn:SetScript("OnClick", function()
        ns.Explorer_Toggle(WorldMapID())
    end)
    worldBtn:SetScript("OnEnter", function(self)
        local tip = _G.GameTooltip
        if not tip then
            return
        end
        tip:SetOwner(self, "ANCHOR_TOP")
        local st = ns.Explorer_GetStatus()
        if st.active and st.zone then
            tip:SetText(string.format("%s: %d left (%d/%d)", st.zone, st.left, st.done, st.total))
        else
            tip:SetText("Explorer")
            if tip.AddLine then
                tip:AddLine("Guide remaining unexplored subzones with the Travel Arrow.", 0.8, 0.8, 0.8, true)
            end
        end
        tip:Show()
    end)
    worldBtn:SetScript("OnLeave", function()
        if _G.GameTooltip then
            _G.GameTooltip:Hide()
        end
    end)
    worldBtn:Hide()
    return worldBtn
end

local function HookWorldMap()
    if worldHooked then
        return
    end
    local wm = _G.WorldMapFrame
    if not wm or type(wm.HookScript) ~= "function" then
        return
    end
    worldHooked = true
    pcall(wm.HookScript, wm, "OnShow", function()
        BuildWorldButton()
        ShowWorldButton()
    end)
    pcall(wm.HookScript, wm, "OnHide", function()
        HideWorldButton()
    end)
    -- Windowed vs maximized changes size while the map stays open.
    pcall(wm.HookScript, wm, "OnSizeChanged", function()
        if worldBtn and type(worldBtn.IsShown) == "function" and worldBtn:IsShown() then
            PlaceWorldButton()
            ScheduleWorldButtonReplace()
        end
    end)
    if wm.IsShown and wm:IsShown() then
        BuildWorldButton()
        ShowWorldButton()
    end
end

function ns.Explorer_Init(opts)
    cfg = type(opts) == "table" and opts or {}
    BuildWorldButton()
    HookWorldMap()
    if not worldHooked and type(_G.CreateFrame) == "function" then
        local waiter = _G.CreateFrame("Frame")
        waiter:RegisterEvent("ADDON_LOADED")
        waiter:SetScript("OnEvent", function(self)
            HookWorldMap()
            if worldHooked then
                self:UnregisterEvent("ADDON_LOADED")
                self:SetScript("OnEvent", nil)
            end
        end)
    end
end

function ns.Explorer_Command(rest)
    rest = type(rest) == "string" and rest:gsub("^%s+", ""):gsub("%s+$", "") or ""
    local word = rest:lower()
    if word == "stop" or word == "off" or word == "clear" then
        if ns.Explorer_Stop() then
            return "stop"
        end
        explorerSay("Notes Explorer: not running.")
        return "stop"
    end
    ns.Explorer_Toggle(nil)
    return "toggle"
end
