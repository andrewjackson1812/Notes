-- Notes 0.3.35 Mining tab: merged from ForeverMining 0.1.9 Arrow.lua.
local _, ns = ...
-- Tables live on the Notes namespace (ns.Mining*); frame names use FPNMining so the standalone ForeverMining addon can stay installed.
-- ForeverMining 0.1.3 — TomTom-style on-screen direction arrow.
-- Own frames and color textures only. Never SetUserWaypoint or C_SuperTrack.
-- OnUpdate only turns the arrow and updates yards from the last built route.

ns.MiningUI = ns.MiningUI or {}
local UI = ns.MiningUI
local Logic = ns.MiningLogic
local Map = ns.MiningMap

local FRAME_NAME = "FPNMiningArrow"
local INTERVAL = 0.12
local DEFAULT_TOP = -80
local GOLD = { 0.84, 0.75, 0.43, 1 }
local ORANGE = { 0.90, 0.59, 0.27, 1 }
local TEXT = { 0.90, 0.89, 0.82, 1 }
local DIM = { 0.63, 0.62, 0.55, 1 }
local PLATE = { 0.05, 0.06, 0.04, 0.92 }

local frame, head, nameFS, yardsFS, stepFS, hintFS
local nextBtn, nextFS
local prevBtn, prevFS
local lineA, lineB, lineC
local built = false
local dragging = false
local CancelDrag
local SavePos
local accum = 0
local step = 1
local routeToken
local lastHeading = 0
local inCombat = false
-- After right-click Previous, hold this stop until the player leaves
-- the arrival radius so RefreshArrow does not auto-advance right back.
local heldStep = nil
local NEXT_W, NEXT_H = 68, 26

local function Callbacks()
    if UI.Callbacks then
        return UI.Callbacks() or {}
    end
    return {}
end

local function Call(name, ...)
    local fn = Callbacks()[name]
    if type(fn) == "function" then
        return fn(...)
    end
end

local function Plain(v)
    if v == nil then
        return nil
    end
    if type(_G.issecretvalue) == "function" and _G.issecretvalue(v) then
        return nil
    end
    return v
end

local function Paint(tex, c)
    tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end

local function InCombat()
    if type(_G.InCombatLockdown) == "function" then
        local ok, v = pcall(_G.InCombatLockdown)
        if ok and v then
            return true
        end
    end
    return inCombat
end

local function ShownSetting()
    local v = Call("ShowArrow")
    if v == false then
        return false
    end
    return true
end

local function ApplyStepButton(btn, fs)
    if not btn then
        return
    end
    local combat = InCombat()
    if btn.EnableMouse then
        btn:EnableMouse(not combat)
    end
    if btn.SetAlpha then
        pcall(btn.SetAlpha, btn, combat and 0.35 or 1)
    end
    if fs and fs.SetTextColor then
        if combat then
            fs:SetTextColor(DIM[1], DIM[2], DIM[3])
        else
            fs:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
        end
    end
end

local function ApplyNextButton()
    ApplyStepButton(nextBtn, nextFS)
    ApplyStepButton(prevBtn, prevFS)
end

local function ApplyMouse()
    if not frame then
        return
    end
    local combat = InCombat()
    if combat then
        if dragging then
            CancelDrag()
            if frame.SetScript then
                frame:SetScript("OnUpdate", function(_, elapsed)
                    UI.ArrowOnUpdate(elapsed)
                end)
            end
        end
        if frame.EnableMouse then
            frame:EnableMouse(false)
        end
        ApplyNextButton()
        return
    end
    if frame.EnableMouse then
        frame:EnableMouse(true)
    end
    ApplyNextButton()
end

local function ApplyScaleAlpha()
    if not frame then
        return
    end
    local scale = Logic.ClampArrowScale(Call("ArrowScale"))
    local alpha = Logic.ClampArrowAlpha(Call("ArrowAlpha"))
    if frame.SetScale then
        pcall(frame.SetScale, frame, scale / 100)
    end
    if frame.SetAlpha then
        pcall(frame.SetAlpha, frame, alpha / 100)
    end
end

local function ScalePair()
    local fs, us = 1, 1
    if frame and frame.GetEffectiveScale then
        local ok, s = pcall(frame.GetEffectiveScale, frame)
        s = Plain(s)
        if ok and type(s) == "number" and s > 0 then
            fs = s
        end
    end
    if _G.UIParent and _G.UIParent.GetEffectiveScale then
        local ok, s = pcall(_G.UIParent.GetEffectiveScale, _G.UIParent)
        s = Plain(s)
        if ok and type(s) == "number" and s > 0 then
            us = s
        end
    end
    return fs, us
end

-- Saved x/y are UIParent units. SetPoint offsets are the arrow's units.
local function ToFrameUnits(value, frameEff, parentEff)
    if type(value) ~= "number" then
        return nil
    end
    if type(frameEff) ~= "number" or frameEff <= 0 then
        frameEff = 1
    end
    if type(parentEff) ~= "number" or parentEff <= 0 then
        parentEff = 1
    end
    return value * parentEff / frameEff
end

CancelDrag = function()
    if not dragging then
        return
    end
    if frame and frame.StopMovingOrSizing then
        pcall(frame.StopMovingOrSizing, frame)
    end
    dragging = false
    -- Keep the spot where the drag stopped. If it cannot be read, put the
    -- arrow back on the old saved place so the screen and the save match.
    if not SavePos() then
        UI.PlaceArrow()
    end
end

function UI.PlaceArrow()
    if dragging then
        return
    end
    if not frame or not _G.UIParent then
        return
    end
    local x, y = Call("ArrowPosition")
    if frame.ClearAllPoints then
        frame:ClearAllPoints()
    end
    local fs, us = ScalePair()
    if type(x) == "number" and type(y) == "number" then
        local ox = ToFrameUnits(x, fs, us)
        local oy = ToFrameUnits(y, fs, us)
        frame:SetPoint("BOTTOMLEFT", _G.UIParent, "BOTTOMLEFT", ox, oy)
    else
        -- DEFAULT_TOP is the 100% offset. Keep that screen spot when the size changes.
        local oy = ToFrameUnits(DEFAULT_TOP, fs, us)
        frame:SetPoint("TOP", _G.UIParent, "TOP", 0, oy)
    end
end

SavePos = function()
    if not frame or not frame.GetLeft or not _G.UIParent then
        return false
    end
    local left = Plain(frame:GetLeft())
    local bottom = Plain(frame:GetBottom())
    local fScale = 1
    local uScale = 1
    if frame.GetEffectiveScale then
        local ok, s = pcall(frame.GetEffectiveScale, frame)
        s = Plain(s)
        if ok and type(s) == "number" and s > 0 then
            fScale = s
        end
    end
    if _G.UIParent.GetEffectiveScale then
        local ok, s = pcall(_G.UIParent.GetEffectiveScale, _G.UIParent)
        s = Plain(s)
        if ok and type(s) == "number" and s > 0 then
            uScale = s
        end
    end
    if type(left) ~= "number" or type(bottom) ~= "number" then
        return false
    end
    Call("SetArrowPosition", left * fScale / uScale, bottom * fScale / uScale)
    return true
end

local function Rot(x, y, a)
    local c, s = math.cos(a), math.sin(a)
    return x * c - y * s, x * s + y * c
end

local function PlaceChevron(angle)
    if not lineA or not head then
        return
    end
    local a = angle or 0
    local size = 36
    local spread = 22
    local tail = 14
    local tx, ty = Rot(0, size, a)
    local lx, ly = Rot(-spread, -tail, a)
    local rx, ry = Rot(spread, -tail, a)
    if lineA.SetStartPoint then
        lineA:SetStartPoint("CENTER", head, tx, ty)
        lineA:SetEndPoint("CENTER", head, lx, ly)
        if lineA.SetThickness then
            lineA:SetThickness(4)
        end
        lineA:Show()
    end
    if lineB.SetStartPoint then
        lineB:SetStartPoint("CENTER", head, tx, ty)
        lineB:SetEndPoint("CENTER", head, rx, ry)
        if lineB.SetThickness then
            lineB:SetThickness(4)
        end
        lineB:Show()
    end
    if lineC and lineC.SetStartPoint then
        lineC:SetStartPoint("CENTER", head, lx, ly)
        lineC:SetEndPoint("CENTER", head, rx, ry)
        if lineC.SetThickness then
            lineC:SetThickness(3)
        end
        lineC:Show()
    end
end

local function SetTexts(name, yards, stepText, showText)
    local visible = showText ~= false
    if nameFS then
        if visible and name then
            nameFS:SetText(name)
            nameFS:Show()
        else
            nameFS:SetText("")
            nameFS:Hide()
        end
    end
    if yardsFS then
        if visible and yards then
            yardsFS:SetText(yards)
            yardsFS:Show()
        else
            yardsFS:SetText("")
            yardsFS:Hide()
        end
    end
    if stepFS then
        if visible and stepText then
            stepFS:SetText(stepText)
            stepFS:Show()
        else
            stepFS:SetText("")
            stepFS:Hide()
        end
    end
end

local function CurrentStops()
    if not Map or not Map.GetRoute then
        return nil
    end
    local route = Map.GetRoute()
    if type(route) ~= "table" or type(route.order) ~= "table" or #route.order < 1 then
        return nil
    end
    if type(route.clusters) ~= "table" then
        return nil
    end
    return route
end

local function TokenFor(route)
    if not route then
        return nil
    end
    local oreKey = route.oreKey or route.oreId
    return tostring(route.zone) .. ":" .. tostring(oreKey) .. ":" .. tostring(route.clusterCount) .. ":" .. tostring(#route.order)
        .. ":" .. tostring(route.hyjalPreset or "") .. ":" .. tostring(route.open and true or false)
end

local function DistFn(route)
    local w, h = route.width, route.height
    return function(a, b)
        return Logic.MapDistance(a, b, w, h)
    end
end

local function ClusterPoints(route)
    local pts = {}
    for i = 1, #route.order do
        pts[i] = route.clusters[route.order[i]]
    end
    return pts
end

local function ResetStep(route)
    heldStep = nil
    if not route then
        step = 1
        routeToken = nil
        return
    end
    routeToken = TokenFor(route)
    local zone = route.zone
    local px, py
    if Map.PlayerMapPos then
        px, py = Map.PlayerMapPos(zone)
    end
    local pts = ClusterPoints(route)
    step = Logic.ArrowStartStep(pts, px, py, DistFn(route))
end

function UI.ArrowOnUpdate(elapsed)
    if dragging then
        return
    end
    accum = accum + (elapsed or 0)
    if accum < INTERVAL then
        return
    end
    accum = 0
    UI.RefreshArrow()
end

function UI.RefreshArrow()
    if not frame then
        return
    end
    ApplyScaleAlpha()
    ApplyMouse()
    if not ShownSetting() then
        CancelDrag()
        frame:Hide()
        return
    end
    local route = CurrentStops()
    if not route then
        CancelDrag()
        frame:Hide()
        return
    end
    local tok = TokenFor(route)
    if tok ~= routeToken then
        ResetStep(route)
    end
    local n = #route.order
    if step < 1 or step > n then
        step = 1
    end
    local cluster = route.clusters[route.order[step]]
    if not cluster then
        CancelDrag()
        frame:Hide()
        return
    end
    local zone = route.zone
    local px, py = nil, nil
    if Map.PlayerMapPos then
        px, py = Map.PlayerMapPos(zone)
    end
    if type(px) ~= "number" or type(py) ~= "number" then
        -- Keep the last heading if we already had a reading; otherwise hide.
        if not frame:IsShown() then
            CancelDrag()
            frame:Hide()
            return
        end
        frame:Show()
        return
    end
    local facing
    if type(_G.GetPlayerFacing) == "function" then
        local ok, f = pcall(_G.GetPlayerFacing)
        if ok then
            facing = Plain(f)
        end
    end
    local yards, heading = Logic.ArrowYardsAndHeading(px, py, cluster.x, cluster.y, route.width, route.height, facing)
    if not yards then
        CancelDrag()
        frame:Hide()
        return
    end
    if heldStep ~= nil then
        if step ~= heldStep then
            heldStep = nil
        elseif type(yards) == "number" and yards > (Logic.ARROW_ARRIVE_YARDS or 10) then
            heldStep = nil
        end
    end
    local before = step
    if heldStep == nil then
        local nxt
        if Logic.IsRoadRoute and Logic.IsRoadRoute(route) and Logic.AdvanceRoadStep then
            local count = Call("RoadCount")
            nxt = Logic.AdvanceRoadStep(step, n, yards, Logic.ARROW_ARRIVE_YARDS, false, count)
            if nxt ~= step and Logic.SkipSameRoadStop then
                local delta = (Logic.NormalizeRoadCount(count) == "down") and -1 or 1
                nxt = Logic.SkipSameRoadStop(route, step, nxt, delta)
            end
        else
            nxt = Logic.AdvanceArrowStep(step, n, yards, Logic.ARROW_ARRIVE_YARDS, false)
        end
        if nxt ~= step then
            step = nxt
            cluster = route.clusters[route.order[step]]
            if cluster then
                yards, heading = Logic.ArrowYardsAndHeading(
                    px, py, cluster.x, cluster.y, route.width, route.height, facing)
            end
            Call("LogArrow", "advance", { from = before, to = step, yards = yards })
        end
    end
    if type(heading) == "number" then
        lastHeading = heading
        PlaceChevron(heading)
    elseif type(lastHeading) == "number" then
        PlaceChevron(lastHeading)
    end
    local showText = Call("ArrowShowText")
    if showText == nil then
        showText = true
    end
    local oreName = Call("ArrowOreName") or "Ore"
    local yardText
    if type(yards) == "number" then
        local yd = math.floor(yards + 0.5)
        yardText = string.format("%d %s", yd, yd == 1 and "yard" or "yards")
    end
    SetTexts(oreName, yardText, string.format("%d / %d", step, n), showText)
    if hintFS then
        if Logic.CanDragArrow(Call("ArrowLocked") == true, false) then
            hintFS:SetText("unlocked  ·  drag to move")
        else
            hintFS:SetText("locked")
        end
        if showText then
            hintFS:Show()
        else
            hintFS:Hide()
        end
    end
    frame:Show()
end

function UI.ApplyArrowSettings()
    if not frame then
        return
    end
    ApplyScaleAlpha()
    ApplyMouse()
    UI.PlaceArrow()
    UI.RefreshArrow()
    if UI.PaintArrowControls then
        UI.PaintArrowControls()
    end
end

function UI.SkipArrowStep()
    local route = CurrentStops()
    if not route then
        return
    end
    local n = #route.order
    heldStep = nil
    if Logic.IsRoadRoute and Logic.IsRoadRoute(route) and Logic.AdvanceRoadStep then
        local count = Call("RoadCount")
        local nxt = Logic.AdvanceRoadStep(step, n, 0, Logic.ARROW_ARRIVE_YARDS, true, count)
        if Logic.SkipSameRoadStop then
            local delta = (Logic.NormalizeRoadCount(count) == "down") and -1 or 1
            nxt = Logic.SkipSameRoadStop(route, step, nxt, delta)
        end
        step = nxt
    else
        step = Logic.AdvanceArrowStep(step, n, 0, Logic.ARROW_ARRIVE_YARDS, true)
    end
    UI.RefreshArrow()
end

function UI.PrevArrowStep()
    local route = CurrentStops()
    if not route then
        return
    end
    local n = #route.order
    if Logic.IsRoadRoute and Logic.IsRoadRoute(route) and Logic.RetreatRoadStep then
        local count = Call("RoadCount")
        local nxt = Logic.RetreatRoadStep(step, n, count)
        if Logic.SkipSameRoadStop then
            local delta = (Logic.NormalizeRoadCount(count) == "down") and 1 or -1
            nxt = Logic.SkipSameRoadStop(route, step, nxt, delta)
        end
        step = nxt
    else
        step = Logic.RetreatArrowStep(step, n)
    end
    heldStep = step
    UI.RefreshArrow()
end

function UI.OnArrowRouteChanged()
    ResetStep(CurrentStops())
    if built then
        UI.RefreshArrow()
    end
end

local function BuildArrow()
    if frame or type(_G.CreateFrame) ~= "function" or not _G.UIParent then
        return frame
    end
    local ok, f = pcall(_G.CreateFrame, "Frame", FRAME_NAME, _G.UIParent)
    if not ok or not f then
        return nil
    end
    frame = f
    -- 0.20.7: Prev/Next sit on their own row below the chevron so they never
    -- cover the tip at any rotation. Original 0.20.6 size was 220x168.
    frame:SetSize(220, 210)
    if frame.SetFrameStrata then
        pcall(frame.SetFrameStrata, frame, "MEDIUM")
    end
    if frame.SetClampedToScreen then
        pcall(frame.SetClampedToScreen, frame, true)
    end
    if frame.SetMovable then
        pcall(frame.SetMovable, frame, true)
    end
    pcall(frame.RegisterForDrag, frame, "LeftButton")
    frame:EnableMouse(true)
    frame:Hide()

    local plate = frame:CreateTexture(nil, "BACKGROUND")
    plate:SetAllPoints()
    Paint(plate, PLATE)
    -- Gold 2px edge bars around the plate.
    local function edgeBar(pointA, pointB, w, h)
        local e = frame:CreateTexture(nil, "BORDER")
        e:SetPoint(pointA)
        e:SetPoint(pointB)
        if w then e:SetWidth(w) end
        if h then e:SetHeight(h) end
        Paint(e, GOLD)
        return e
    end
    edgeBar("TOPLEFT", "TOPRIGHT", nil, 2)
    edgeBar("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
    edgeBar("TOPLEFT", "BOTTOMLEFT", 2, nil)
    edgeBar("TOPRIGHT", "BOTTOMRIGHT", 2, nil)

    head = _G.CreateFrame("Frame", nil, frame)
    head:SetSize(90, 80)
    head:SetPoint("TOP", 0, -8)
    lineA = head:CreateLine()
    lineB = head:CreateLine()
    lineC = head:CreateLine()
    if lineA.SetColorTexture then
        lineA:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        lineB:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
        lineC:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    elseif lineA.SetColor then
        lineA:SetColor(GOLD[1], GOLD[2], GOLD[3], 1)
        lineB:SetColor(GOLD[1], GOLD[2], GOLD[3], 1)
        lineC:SetColor(GOLD[1], GOLD[2], GOLD[3], 1)
    end
    PlaceChevron(0)

    nameFS = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nameFS:SetPoint("TOP", frame, "TOP", 0, -124)
    nameFS:SetTextColor(ORANGE[1], ORANGE[2], ORANGE[3])
    yardsFS = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    yardsFS:SetPoint("TOP", nameFS, "BOTTOM", 0, -2)
    yardsFS:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
    stepFS = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    stepFS:SetPoint("TOP", yardsFS, "BOTTOM", 0, -2)
    stepFS:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    hintFS = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hintFS:SetPoint("BOTTOM", 0, 8)
    hintFS:SetTextColor(DIM[1], DIM[2], DIM[3])
    hintFS:SetText("unlocked  ·  drag to move")

    prevBtn = _G.CreateFrame("Button", "FPNMiningArrowPrev", frame)
    prevBtn:SetSize(NEXT_W, NEXT_H)
    prevBtn:SetPoint("TOP", frame, "TOP", -(NEXT_W / 2 + 2), -92)
    if prevBtn.SetFrameLevel and frame.GetFrameLevel then
        local okLvl, lvl = pcall(frame.GetFrameLevel, frame)
        if okLvl and type(lvl) == "number" then
            pcall(prevBtn.SetFrameLevel, prevBtn, lvl + 5)
        end
    end
    prevBtn:EnableMouse(true)
    if prevBtn.RegisterForClicks then
        pcall(prevBtn.RegisterForClicks, prevBtn, "LeftButtonUp")
    end
    if prevBtn.SetAutoFocus then
        pcall(prevBtn.SetAutoFocus, prevBtn, false)
    end
    local prevBg = prevBtn:CreateTexture(nil, "BACKGROUND")
    prevBg:SetAllPoints()
    Paint(prevBg, { 0.12, 0.10, 0.05, 1 })
    local function prevEdge(pointA, pointB, w, h)
        local e = prevBtn:CreateTexture(nil, "BORDER")
        e:SetPoint(pointA)
        e:SetPoint(pointB)
        if w then e:SetWidth(w) end
        if h then e:SetHeight(h) end
        Paint(e, GOLD)
        return e
    end
    prevEdge("TOPLEFT", "TOPRIGHT", nil, 1)
    prevEdge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    prevEdge("TOPLEFT", "BOTTOMLEFT", 1, nil)
    prevEdge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
    prevFS = prevBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    prevFS:SetPoint("CENTER", prevBtn, "CENTER", 0, 0)
    prevFS:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    prevFS:SetText("< Prev")
    prevBtn:SetScript("OnClick", function()
        if InCombat() then
            return
        end
        UI.PrevArrowStep()
    end)
    prevBtn:SetScript("OnEnter", function(self)
        local tip = _G.GameTooltip
        if not tip or type(tip.SetOwner) ~= "function" then
            return
        end
        tip:SetOwner(self, "ANCHOR_RIGHT")
        if tip.ClearLines then
            tip:ClearLines()
        end
        if tip.SetText then
            tip:SetText("< Prev")
        end
        if tip.AddLine then
            tip:AddLine("Left-click: Previous stop", 0.9, 0.89, 0.82, true)
        end
        tip:Show()
    end)
    prevBtn:SetScript("OnLeave", function()
        local tip = _G.GameTooltip
        if tip and type(tip.Hide) == "function" then
            tip:Hide()
        end
    end)

    nextBtn = _G.CreateFrame("Button", "FPNMiningArrowNext", frame)
    nextBtn:SetSize(NEXT_W, NEXT_H)
    nextBtn:SetPoint("TOP", frame, "TOP", NEXT_W / 2 + 2, -92)
    if nextBtn.SetFrameLevel and frame.GetFrameLevel then
        local okLvl, lvl = pcall(frame.GetFrameLevel, frame)
        if okLvl and type(lvl) == "number" then
            pcall(nextBtn.SetFrameLevel, nextBtn, lvl + 5)
        end
    end
    nextBtn:EnableMouse(true)
    if nextBtn.RegisterForClicks then
        pcall(nextBtn.RegisterForClicks, nextBtn, "LeftButtonUp", "RightButtonUp")
    end
    if nextBtn.SetAutoFocus then
        pcall(nextBtn.SetAutoFocus, nextBtn, false)
    end
    local nextBg = nextBtn:CreateTexture(nil, "BACKGROUND")
    nextBg:SetAllPoints()
    Paint(nextBg, { 0.12, 0.10, 0.05, 1 })
    local function nextEdge(pointA, pointB, w, h)
        local e = nextBtn:CreateTexture(nil, "BORDER")
        e:SetPoint(pointA)
        e:SetPoint(pointB)
        if w then e:SetWidth(w) end
        if h then e:SetHeight(h) end
        Paint(e, GOLD)
        return e
    end
    nextEdge("TOPLEFT", "TOPRIGHT", nil, 1)
    nextEdge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
    nextEdge("TOPLEFT", "BOTTOMLEFT", 1, nil)
    nextEdge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)
    nextFS = nextBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    nextFS:SetPoint("CENTER", nextBtn, "CENTER", 0, 0)
    nextFS:SetTextColor(GOLD[1], GOLD[2], GOLD[3])
    nextFS:SetText("Next >")
    nextBtn:SetScript("OnClick", function(_, button)
        if InCombat() then
            return
        end
        if button == "RightButton" then
            UI.PrevArrowStep()
        else
            UI.SkipArrowStep()
        end
    end)
    nextBtn:SetScript("OnEnter", function(self)
        local tip = _G.GameTooltip
        if not tip or type(tip.SetOwner) ~= "function" then
            return
        end
        tip:SetOwner(self, "ANCHOR_RIGHT")
        if tip.ClearLines then
            tip:ClearLines()
        end
        if tip.SetText then
            tip:SetText("Next >")
        end
        if tip.AddLine then
            tip:AddLine("Left-click: Next stop | Right-click: Previous stop", 0.9, 0.89, 0.82, true)
        end
        tip:Show()
    end)
    nextBtn:SetScript("OnLeave", function()
        local tip = _G.GameTooltip
        if tip and type(tip.Hide) == "function" then
            tip:Hide()
        end
    end)
    ApplyNextButton()

    frame:SetScript("OnDragStart", function(self)
        if not Logic.CanDragArrow(Call("ArrowLocked") == true, InCombat()) then
            return
        end
        dragging = true
        if self.StartMoving then
            pcall(self.StartMoving, self)
        end
    end)
    frame:SetScript("OnHide", function()
        CancelDrag()
    end)
    frame:SetScript("OnDragStop", function(self)
        local was = dragging
        if self.StopMovingOrSizing then
            pcall(self.StopMovingOrSizing, self)
        end
        dragging = false
        if was then
            SavePos()
            UI.PlaceArrow()
        end
    end)
    frame:SetScript("OnUpdate", function(_, elapsed)
        UI.ArrowOnUpdate(elapsed)
    end)
    frame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            inCombat = true
            ApplyMouse()
        elseif event == "PLAYER_REGEN_ENABLED" then
            inCombat = false
            ApplyMouse()
        end
    end)
    if frame.RegisterEvent then
        pcall(frame.RegisterEvent, frame, "PLAYER_REGEN_DISABLED")
        pcall(frame.RegisterEvent, frame, "PLAYER_REGEN_ENABLED")
    end
    return frame
end

function UI.EnsureArrow()
    if not built then
        BuildArrow()
        built = frame ~= nil
    end
    if frame then
        UI.PlaceArrow()
        UI.ApplyArrowSettings()
    end
    return frame
end

function UI.ArrowFrame()
    return frame
end

function UI.NextButton()
    return nextBtn
end

function UI.PrevButton()
    return prevBtn
end

function UI.SetArrowStep(s)
    if type(s) == "number" then
        step = math.floor(s)
        heldStep = nil
    end
end

function UI.ArrowStep()
    return step
end

function UI.SetArrowStepForTest(s)
    UI.SetArrowStep(s)
end
