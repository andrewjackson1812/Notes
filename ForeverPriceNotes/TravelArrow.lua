-- Notes 0.12.0: travel waypoint arrow (TomTom-style, no TomTom needed).
-- /pnotes way 45.2 67.8 [zone] or the map's coordinate box drops the pin as
-- before and also points this arrow at that spot, with yards. It clears
-- itself within 10 yards, or with /wayp clear or its X button.
-- /wayp alone opens or closes the arrow and keeps the waypoint;
-- /wayp 45.2 67.8 [zone] points it without opening the Notes window.
--
-- Own frame on UIParent (FPNTravelArrow) and color textures only. No
-- Blizzard user-waypoint or super-track calls, nothing written to Blizzard
-- frames, never anchored to a secure button. Separate from the Mining-route
-- arrow (FPNMiningArrow): own frame, own saved keys (db.travelArrow).
--
-- Game reads, all already used elsewhere in this addon and all behind pcall
-- and issecretvalue: C_Map.GetBestMapForUnit, C_Map.GetPlayerMapPosition,
-- C_Map.GetWorldPosFromMapPos, C_Map.GetMapInfo, GetPlayerFacing.
-- With no target, or closed, the frame is hidden and has no OnUpdate.
local _, ns = ...

local TL = ns.TravelArrowLogic

local INTERVAL = 0.1
local DEFAULT_TOP = -260
local W, H = 184, 128
-- Burnt orange (#BF5700) arrow and border (Tim, Dec 7 12:23 EST), white zone name.
local ORANGE = { 0.749, 0.341, 0.0, 1 }
local LABEL = { 1.00, 1.00, 1.00, 1 }
local TEXT = { 0.90, 0.89, 0.82, 1 }
local DIM = { 0.63, 0.62, 0.55, 1 }
local WARN = { 1.00, 0.55, 0.35, 1 }
local PLATE = { 0.05, 0.06, 0.08, 0.90 }

local cfg = {}
local frame, head, labelFS, yardsFS, coordFS, hintFS, closeBtn
local entry, entryBox, entryErr -- right-click "type a waypoint" box
local entryOpen = false
local Ensure -- defined below; used by the typing box
local lineA, lineB, lineC, lineD
local dragging = false
local accum = 0
local inCombat = false
local lastHeading
local lastState -- "ok", "noposition", "continent", "nosize"
local basis -- cached world basis for the current target
local basisFor
-- 0.20.5 Explorer mode: in-memory target, no 10-yard auto-clear.
local explorerMode = false
local explorerTarget = nil
local explorerLabel = nil
local explorerOnPrev, explorerOnNext, explorerOnStop
local explorerProgress = nil
local prevBtn, nextBtn, stopBtn
local H_EXPLORER = 148
local EXPLORER_GROW = 20
-- 0.20.9: button tooltips sit outside the arrow so they never cover the
-- chevron, the label, or the yards line. Gap is in GameTooltip units.
local TIP_GAP = 4

local function say(msg)
    if type(cfg.say) == "function" then
        cfg.say(msg)
    elseif type(_G.print) == "function" then
        _G.print("|cff66ccffNotes|r: " .. msg)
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

local function getDB()
    if type(cfg.getDB) == "function" then
        return cfg.getDB()
    end
    return nil
end

local function Saved()
    local db = getDB()
    if type(db) ~= "table" then
        return nil
    end
    db.travelArrow = TL.NormalizeSaved(db.travelArrow)
    return db.travelArrow
end

local function CharKey()
    local name, realm
    if type(_G.UnitName) == "function" then
        local ok, n = pcall(_G.UnitName, "player")
        if ok then
            name = Plain(n)
        end
    end
    if type(_G.GetRealmName) == "function" then
        local ok, r = pcall(_G.GetRealmName)
        if ok then
            realm = Plain(r)
        end
    end
    return TL.CharKey(name, realm)
end

local function Target()
    if explorerMode and explorerTarget then
        return explorerTarget
    end
    local sv = Saved()
    if not sv then
        return nil
    end
    return sv.targets[CharKey()]
end

local function InCombat()
    if type(_G.InCombatLockdown) == "function" then
        local ok, v = pcall(_G.InCombatLockdown)
        if ok and Plain(v) then
            return true
        end
    end
    return inCombat
end

-- ---- game reads (pcall + issecretvalue on every value) ----

local function XY(pos)
    pos = Plain(pos)
    if pos == nil then
        return nil, nil
    end
    local x, y
    if type(pos) == "table" or type(pos) == "userdata" then
        if type(pos.GetXY) == "function" then
            local ok, px, py = pcall(pos.GetXY, pos)
            if ok then
                x, y = px, py
            end
        end
        if x == nil then
            local ok, px, py = pcall(function()
                return pos.x, pos.y
            end)
            if ok then
                x, y = px, py
            end
        end
    end
    return PlainNum(x), PlainNum(y)
end

local function Vec(x, y)
    if type(_G.CreateVector2D) == "function" then
        local ok, v = pcall(_G.CreateVector2D, x, y)
        if ok and v then
            return v
        end
    end
    return { x = x, y = y }
end

-- World position of a map point: continent id and {x, y} in yards.
local function WorldPos(mapID, x, y)
    local C = _G.C_Map
    if type(mapID) ~= "number" or not C or type(C.GetWorldPosFromMapPos) ~= "function" then
        return nil, nil
    end
    local ok, cont, world = pcall(C.GetWorldPosFromMapPos, mapID, Vec(x, y))
    if not ok then
        return nil, nil
    end
    cont = PlainNum(cont)
    local wx, wy = XY(world)
    if not wx then
        return nil, nil
    end
    return cont, { x = wx, y = wy }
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

local function PlayerOn(mapID)
    local C = _G.C_Map
    if type(mapID) ~= "number" or not C or type(C.GetPlayerMapPosition) ~= "function" then
        return nil, nil
    end
    local ok, pos = pcall(C.GetPlayerMapPosition, mapID, "player")
    if not ok then
        return nil, nil
    end
    return XY(pos)
end

local function Facing()
    if type(_G.GetPlayerFacing) ~= "function" then
        return nil
    end
    local ok, f = pcall(_G.GetPlayerFacing)
    if not ok then
        return nil
    end
    return PlainNum(f)
end

local function ZoneName(mapID)
    local C = _G.C_Map
    if type(mapID) ~= "number" or not C or type(C.GetMapInfo) ~= "function" then
        return nil
    end
    local ok, info = pcall(C.GetMapInfo, mapID)
    if not ok or type(info) ~= "table" then
        return nil
    end
    local name = Plain(info.name)
    if type(name) == "string" and name ~= "" then
        return name
    end
    return nil
end

-- The target map's corners in world yards, read once per target.
local function Basis(t)
    local key = t.mapID
    if basis and basisFor == key then
        return basis
    end
    local c0, O = WorldPos(t.mapID, 0, 0)
    local c1, EX = WorldPos(t.mapID, 1, 0)
    local c2, EY = WorldPos(t.mapID, 0, 1)
    if not (O and EX and EY) then
        return nil
    end
    local w, h = TL.MapSizeYards(O, EX, EY)
    if not w then
        return nil
    end
    basis = { cont = c0 or c1 or c2, O = O, EX = EX, EY = EY, w = w, h = h }
    basisFor = key
    return basis
end

-- Where the player is on the target map. Returns px, py, width, height,
-- or nil and a state ("noposition", "continent", "nosize").
function ns.TravelArrow_ReadPlayer(t)
    local best = BestMap()
    if not best then
        return nil, "noposition"
    end
    local b = Basis(t)
    if best == t.mapID then
        local px, py = PlayerOn(best)
        if not px then
            return nil, "noposition"
        end
        if not b then
            return nil, "nosize"
        end
        return px, py, b.w, b.h
    end
    local mx, my = PlayerOn(best)
    if not mx then
        return nil, "noposition"
    end
    local pcont, P = WorldPos(best, mx, my)
    if not P then
        return nil, "noposition"
    end
    if not b then
        return nil, "nosize"
    end
    if b.cont and pcont and b.cont ~= pcont then
        return nil, "continent"
    end
    local px, py = TL.SolveMapPos(P, b.O, b.EX, b.EY)
    if not px then
        return nil, "nosize"
    end
    return px, py, b.w, b.h
end

-- ---- frame ----

local function Paint(tex, c)
    tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
end

local function Rot(x, y, a)
    local c, s = math.cos(a), math.sin(a)
    return x * c - y * s, x * s + y * c
end

local function ShowChevron(show)
    for _, l in ipairs({ lineA, lineB, lineC, lineD }) do
        if l then
            if show then
                l:Show()
            else
                l:Hide()
            end
        end
    end
end

local function PlaceChevron(angle)
    if not lineA or not head or not lineA.SetStartPoint then
        return
    end
    -- Notched arrowhead: tip, left wing, notch, right wing. The notch makes
    -- the direction plain at a glance (a plain triangle reads both ways).
    local a = angle or 0
    local tx, ty = Rot(0, 24, a)
    local lx, ly = Rot(-15, -16, a)
    local nx, ny = Rot(0, -6, a)
    local rx, ry = Rot(15, -16, a)
    lineA:SetStartPoint("CENTER", head, tx, ty)
    lineA:SetEndPoint("CENTER", head, lx, ly)
    lineB:SetStartPoint("CENTER", head, tx, ty)
    lineB:SetEndPoint("CENTER", head, rx, ry)
    lineC:SetStartPoint("CENTER", head, lx, ly)
    lineC:SetEndPoint("CENTER", head, nx, ny)
    lineD:SetStartPoint("CENTER", head, rx, ry)
    lineD:SetEndPoint("CENTER", head, nx, ny)
    if lineA.SetThickness then
        lineA:SetThickness(4)
        lineB:SetThickness(4)
        lineC:SetThickness(4)
        lineD:SetThickness(4)
    end
    ShowChevron(true)
end

local function ApplyMouse()
    if not frame then
        return
    end
    local combat = InCombat()
    if combat and dragging then
        pcall(frame.StopMovingOrSizing, frame)
        dragging = false
    end
    -- Click-through in combat so it never blocks a click on the world.
    -- The Explorer < and > buttons still work in combat.
    frame:EnableMouse(not combat)
    if closeBtn then
        closeBtn:EnableMouse(not combat)
    end
    -- Non-secure cycle buttons stay mouse-enabled in and out of combat.
    -- EnableMouse on these buttons is not a protected call.
    if prevBtn then
        prevBtn:EnableMouse(true)
    end
    if nextBtn then
        nextBtn:EnableMouse(true)
    end
    if stopBtn then
        stopBtn:EnableMouse(not combat)
    end
end

local sizeFS, alphaFS -- value text in the typing box
local Place -- 0.12.1: defined below; ApplyScale re-places after a size change

local function ApplyScale()
    local sv = Saved()
    if frame and sv then
        pcall(frame.SetScale, frame, TL.ClampScale(sv.scale) / 100)
        pcall(frame.SetAlpha, frame, TL.ClampAlpha(sv.alpha) / 100)
    end
    if sizeFS and sv then
        sizeFS:SetText(tostring(TL.ClampScale(sv.scale)) .. "%")
    end
    if alphaFS and sv then
        alphaFS:SetText(tostring(TL.ClampAlpha(sv.alpha)) .. "%")
    end
    -- 0.12.1: size changes the arrow's coordinate units. Re-place from the saved UIParent position.
    if frame then
        Place()
    end
end

local function ScalePair()
    local fs, us = 1, 1
    if frame and frame.GetEffectiveScale then
        local ok, s = pcall(frame.GetEffectiveScale, frame)
        s = ok and PlainNum(s)
        if s and s > 0 then
            fs = s
        end
    end
    if _G.UIParent and _G.UIParent.GetEffectiveScale then
        local ok, s = pcall(_G.UIParent.GetEffectiveScale, _G.UIParent)
        s = ok and PlainNum(s)
        if s and s > 0 then
            us = s
        end
    end
    return fs, us
end

function Place()
    if dragging then
        return
    end
    if not frame or not _G.UIParent then
        return
    end
    local sv = Saved()
    local fs, us = ScalePair()
    frame:ClearAllPoints()
    if sv and sv.x and sv.y then
        -- Saved x/y are UIParent units. SetPoint offsets are the arrow's units.
        local ox = TL.ToFrameUnits(sv.x, fs, us)
        local oy = TL.ToFrameUnits(sv.y, fs, us)
        -- Explorer grows the frame 20 px. Shift BOTTOMLEFT down so the top edge stays put.
        if explorerMode then
            oy = oy - EXPLORER_GROW
        end
        frame:SetPoint("BOTTOMLEFT", _G.UIParent, "BOTTOMLEFT", ox, oy)
    else
        -- DEFAULT_TOP is the 100% offset (UIParent units). Keep that screen spot when the size changes.
        local oy = TL.ToFrameUnits(DEFAULT_TOP, fs, us)
        frame:SetPoint("TOP", _G.UIParent, "TOP", 0, oy)
    end
end

local function SavePos()
    local sv = Saved()
    if not frame or not sv or not _G.UIParent then
        return
    end
    local left, bottom = PlainNum(frame:GetLeft()), PlainNum(frame:GetBottom())
    if not left or not bottom then
        return
    end
    -- Explorer grows the box 20 px downward. Save the normal 128 px bottom
    -- so Place() can subtract EXPLORER_GROW and land on the same drop spot.
    if explorerMode then
        bottom = bottom + EXPLORER_GROW
    end
    local fs, us = ScalePair()
    -- GetLeft/GetBottom are in the arrow's units. Store UIParent units so a later size change can restore the same screen spot.
    sv.x = TL.ToParentUnits(left, fs, us)
    sv.y = TL.ToParentUnits(bottom, fs, us)
end

local function SetHint()
    if not hintFS then
        return
    end
    if explorerMode then
        hintFS:SetText("")
        hintFS:Hide()
        return
    end
    hintFS:Show()
    local sv = Saved()
    if TL.CanDrag(sv and sv.locked, false) then
        hintFS:SetText("drag  ·  right-click to type")
    else
        hintFS:SetText("locked  ·  right-click to type")
    end
end

local function ShowExplorerButtons(show)
    local btns = { prevBtn, nextBtn, stopBtn }
    for i = 1, #btns do
        if btns[i] then
            if show then
                btns[i]:Show()
            else
                btns[i]:Hide()
            end
        end
    end
    if closeBtn then
        if show then
            closeBtn:Hide()
        else
            closeBtn:Show()
        end
    end
    if frame then
        local want = show and H_EXPLORER or H
        if PlainNum(frame:GetHeight()) ~= want then
            frame:SetHeight(want)
            if not dragging then
                Place()
            end
        end
    end
end

local function LeaveExplorerMode()
    explorerMode = false
    explorerTarget = nil
    explorerLabel = nil
    explorerProgress = nil
    explorerOnPrev, explorerOnNext, explorerOnStop = nil, nil, nil
    ShowExplorerButtons(false)
end

local function StopUpdates()
    if frame then
        frame:SetScript("OnUpdate", nil)
    end
end

local function StartUpdates()
    if frame then
        accum = INTERVAL
        frame:SetScript("OnUpdate", function(_, elapsed)
            ns.TravelArrow_OnUpdate(elapsed)
        end)
    end
end

local STATE_TEXT = {
    noposition = TL.MSG_NO_POSITION,
    continent = TL.MSG_OTHER_CONTINENT,
    nosize = TL.MSG_NO_SIZE,
}
-- Short lines for the arrow's own box (it is 184 px wide); chat gets the long ones.
local STATE_PLATE = {
    noposition = "No position here",
    continent = "On another continent",
    nosize = "Distance unknown here",
}

local function NoteState(state)
    if state == lastState then
        return
    end
    lastState = state
    if STATE_TEXT[state] then
        say("Waypoint arrow: " .. STATE_TEXT[state])
    end
end

function ns.TravelArrow_OnUpdate(elapsed)
    if dragging then
        return
    end
    accum = accum + (elapsed or 0)
    if accum < INTERVAL then
        return
    end
    accum = 0
    ns.TravelArrow_Refresh()
end

function ns.TravelArrow_Refresh()
    if not frame then
        return
    end
    ApplyMouse()
    local t = Target()
    local sv = Saved()
    if sv and sv.hidden and not explorerMode then
        ns.TravelArrow_CloseEntry()
        frame:Hide()
        StopUpdates()
        return
    end
    ShowExplorerButtons(explorerMode)
    if not t then
        StopUpdates()
        if entryOpen then
            -- Empty arrow, waiting for a typed waypoint. Nothing to update.
            ShowChevron(false)
            labelFS:SetText("No waypoint")
            yardsFS:SetText("Type one below")
            yardsFS:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
            coordFS:SetText("")
            SetHint()
            frame:Show()
        else
            frame:Hide()
        end
        return
    end
    if explorerMode and explorerLabel then
        labelFS:SetText(explorerLabel)
    else
        labelFS:SetText(t.zone or "Waypoint")
    end
    if explorerMode and explorerProgress then
        coordFS:SetText(TL.FormatCoords(t) .. "  " .. explorerProgress)
    else
        coordFS:SetText(TL.FormatCoords(t))
    end
    SetHint()
    local px, py, w, h = ns.TravelArrow_ReadPlayer(t)
    if not px then
        local state = py
        ShowChevron(false)
        yardsFS:SetText(STATE_PLATE[state] or STATE_PLATE.noposition)
        yardsFS:SetTextColor(WARN[1], WARN[2], WARN[3])
        NoteState(state)
        frame:Show()
        return
    end
    NoteState("ok")
    local yards, heading = TL.YardsAndHeading(px, py, t.x, t.y, w, h, Facing())
    -- Explorer advances when the area is explored, or on Next/Stop.
    if (not explorerMode) and TL.Arrived(yards) then
        say("Arrived at " .. TL.FormatTarget(t) .. ". Waypoint arrow cleared.")
        ns.TravelArrow_Clear(true)
        return
    end
    if heading then
        lastHeading = heading
    end
    if lastHeading then
        PlaceChevron(lastHeading)
    else
        ShowChevron(false)
    end
    if explorerMode and type(yards) == "number" and yards < 15 then
        yardsFS:SetText("Look around here")
    else
        yardsFS:SetText(TL.FormatYards(yards) or "")
    end
    yardsFS:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
    frame:Show()
end

-- Screen pixels for one edge. GetLeft/GetBottom/GetTop/GetRight are in the
-- region's units; times GetEffectiveScale includes /wayp size. 0 is valid.
local function EdgePx(obj, method)
    if not obj or type(obj[method]) ~= "function" then
        return nil
    end
    local ok, v = pcall(obj[method], obj)
    v = ok and PlainNum(v)
    if v == nil then
        return nil
    end
    local scale = 1
    if type(obj.GetEffectiveScale) == "function" then
        local okScale, s = pcall(obj.GetEffectiveScale, obj)
        s = okScale and PlainNum(s)
        if s and s > 0 then
            scale = s
        end
    end
    return v * scale
end

local function SizePx(obj, method)
    if not obj or type(obj[method]) ~= "function" then
        return 0, 1
    end
    local ok, v = pcall(obj[method], obj)
    v = ok and PlainNum(v)
    if not v or v < 0 then
        v = 0
    end
    local scale = 1
    if type(obj.GetEffectiveScale) == "function" then
        local okScale, s = pcall(obj.GetEffectiveScale, obj)
        s = okScale and PlainNum(s)
        if s and s > 0 then
            scale = s
        end
    end
    return v * scale, scale
end

local function ParentBoxPx()
    local p = _G.UIParent
    local left = EdgePx(p, "GetLeft") or 0
    local bottom = EdgePx(p, "GetBottom") or 0
    local right = EdgePx(p, "GetRight")
    local top = EdgePx(p, "GetTop")
    if not right then
        local w, scale = SizePx(p, "GetWidth")
        right = left + w
        if scale <= 0 then
            right = left
        end
    end
    if not top then
        local h = SizePx(p, "GetHeight")
        top = bottom + h
    end
    return left, bottom, right, top
end

-- Keep one edge of a span inside [lo, hi]. If the span is wider than the
-- screen, pin it to lo.
local function ClampStart(start, size, lo, hi)
    if size >= (hi - lo) then
        return lo
    end
    if start < lo then
        return lo
    end
    if start + size > hi then
        return hi - size
    end
    return start
end

local function OverlapArea(aLeft, aBottom, aRight, aTop, bLeft, bBottom, bRight, bTop)
    local w = math.min(aRight, bRight) - math.max(aLeft, bLeft)
    local h = math.min(aTop, bTop) - math.max(aBottom, bBottom)
    if w <= 0 or h <= 0 then
        return 0
    end
    return w * h
end

-- ClampStart returns hi - size, and (hi - size) + size can land a hair past
-- hi in floating point. Allow half a pixel so a clamped fit still counts.
local FIT_EPS = 0.5

local function FullyOnScreen(left, bottom, w, h, pLeft, pBottom, pRight, pTop)
    return w <= (pRight - pLeft) + FIT_EPS and h <= (pTop - pBottom) + FIT_EPS
        and left >= pLeft - FIT_EPS and bottom >= pBottom - FIT_EPS
        and (left + w) <= pRight + FIT_EPS and (bottom + h) <= pTop + FIT_EPS
end

-- Natural placement, then the same on-screen clamp the client uses.
local function Candidate(side, tipLeft, tipBottom, tipW, tipH, box, arrow)
    local left = ClampStart(tipLeft, tipW, box.left, box.right)
    local bottom = ClampStart(tipBottom, tipH, box.bottom, box.top)
    local right = left + tipW
    local top = bottom + tipH
    local overlap = OverlapArea(
        left, bottom, right, top,
        arrow.left, arrow.bottom, arrow.right, arrow.top
    )
    local fits = FullyOnScreen(left, bottom, tipW, tipH, box.left, box.bottom, box.right, box.top)
        and overlap == 0
    return {
        side = side,
        left = left,
        bottom = bottom,
        overlap = overlap,
        fits = fits,
    }
end

local function ApplyCandidate(tip, choice, tipW, tipH, tipScale, frameLeft, frameRight, frameBottom, frameTop)
    if not choice or not tipScale or tipScale <= 0 then
        tip:SetPoint("TOP", frame, "BOTTOM", 0, -TIP_GAP)
        return
    end
    local frameCX = (frameLeft + frameRight) / 2
    local frameCY = (frameBottom + frameTop) / 2
    local tipCX = choice.left + tipW / 2
    local tipCY = choice.bottom + tipH / 2
    if choice.side == "below" then
        local xOff = (tipCX - frameCX) / tipScale
        local yOff = ((choice.bottom + tipH) - frameBottom) / tipScale
        tip:SetPoint("TOP", frame, "BOTTOM", xOff, yOff)
    elseif choice.side == "above" then
        local xOff = (tipCX - frameCX) / tipScale
        local yOff = (choice.bottom - frameTop) / tipScale
        tip:SetPoint("BOTTOM", frame, "TOP", xOff, yOff)
    elseif choice.side == "left" then
        local xOff = ((choice.left + tipW) - frameLeft) / tipScale
        local yOff = (tipCY - frameCY) / tipScale
        tip:SetPoint("RIGHT", frame, "LEFT", xOff, yOff)
    else
        local xOff = (choice.left - frameRight) / tipScale
        local yOff = (tipCY - frameCY) / tipScale
        tip:SetPoint("LEFT", frame, "RIGHT", xOff, yOff)
    end
end

-- Anchor a non-secure GameTooltip outside the arrow frame. Try below,
-- then above, then left, then right. Use the first placement that fits
-- fully on screen without overlapping the arrow. If none fits, use the
-- clamped placement that overlaps the arrow the least. Offsets keep the
-- tip on screen. GameTooltip clamp state is left unchanged.
-- SetOwner, ClearAllPoints, and SetPoint on GameTooltip are not protected.
local function PlaceArrowButtonTip()
    local tip = _G.GameTooltip
    if not tip or not frame or type(tip.SetPoint) ~= "function" then
        return
    end
    if type(tip.ClearAllPoints) == "function" then
        tip:ClearAllPoints()
    end
    local parentLeft, parentBottom, parentRight, parentTop = ParentBoxPx()
    local frameLeft = EdgePx(frame, "GetLeft")
    local frameRight = EdgePx(frame, "GetRight")
    local frameBottom = EdgePx(frame, "GetBottom")
    local frameTop = EdgePx(frame, "GetTop")
    local tipW, tipScale = SizePx(tip, "GetWidth")
    local tipH = SizePx(tip, "GetHeight")
    if not (frameLeft and frameRight and frameBottom and frameTop) then
        tip:SetPoint("TOP", frame, "BOTTOM", 0, -TIP_GAP)
        return
    end
    local gapPx = TIP_GAP * tipScale
    local box = { left = parentLeft, bottom = parentBottom, right = parentRight, top = parentTop }
    local arrow = { left = frameLeft, bottom = frameBottom, right = frameRight, top = frameTop }
    local frameCX = (frameLeft + frameRight) / 2
    local frameCY = (frameBottom + frameTop) / 2
    local choices = {
        Candidate("below", frameCX - tipW / 2, frameBottom - gapPx - tipH, tipW, tipH, box, arrow),
        Candidate("above", frameCX - tipW / 2, frameTop + gapPx, tipW, tipH, box, arrow),
        Candidate("left", frameLeft - gapPx - tipW, frameCY - tipH / 2, tipW, tipH, box, arrow),
        Candidate("right", frameRight + gapPx, frameCY - tipH / 2, tipW, tipH, box, arrow),
    }
    local chosen = nil
    for i = 1, #choices do
        if choices[i].fits then
            chosen = choices[i]
            break
        end
    end
    if not chosen then
        chosen = choices[1]
        for i = 2, #choices do
            if choices[i].overlap < chosen.overlap then
                chosen = choices[i]
            end
        end
    end
    ApplyCandidate(tip, chosen, tipW, tipH, tipScale, frameLeft, frameRight, frameBottom, frameTop)
end

local tipSerial = 0
local tipOwner = nil

local function TipStillOurs(tip, owner)
    if not tip or not owner then
        return false
    end
    if type(tip.IsShown) == "function" then
        local ok, shown = pcall(tip.IsShown, tip)
        if ok and not shown then
            return false
        end
    end
    if type(tip.GetOwner) == "function" then
        local ok, current = pcall(tip.GetOwner, tip)
        if ok and current ~= owner then
            return false
        end
    end
    return true
end

local function RecheckArrowButtonTip(serial, owner)
    if serial ~= tipSerial or owner ~= tipOwner then
        return
    end
    local tip = _G.GameTooltip
    if not TipStillOurs(tip, owner) then
        return
    end
    PlaceArrowButtonTip()
    if tip.Show then
        tip:Show()
    end
end

local function ShowArrowButtonTip(owner, text, wrap)
    local tip = _G.GameTooltip
    if not tip or not owner then
        return
    end
    tipSerial = tipSerial + 1
    local serial = tipSerial
    tipOwner = owner
    tip:SetOwner(owner, "ANCHOR_NONE")
    if wrap then
        tip:SetText(text, nil, nil, nil, nil, true)
    else
        tip:SetText(text)
    end
    tip:Show()
    PlaceArrowButtonTip()
    tip:Show()
    -- Height and width can settle a frame after Show. Recheck once.
    -- C_Timer.After does not hook GameTooltip, so other addons keep their
    -- own tooltip scripts. The serial and owner guards drop a stale pass.
    local timer = _G.C_Timer
    if type(timer) == "table" and type(timer.After) == "function" then
        pcall(timer.After, 0, function()
            RecheckArrowButtonTip(serial, owner)
        end)
    end
end

local function HideArrowButtonTip(owner)
    tipSerial = tipSerial + 1
    tipOwner = nil
    local tip = _G.GameTooltip
    if not tip then
        return
    end
    -- Hide only our own tip, so another addon's tooltip is left alone.
    if owner and type(tip.GetOwner) == "function" then
        local ok, current = pcall(tip.GetOwner, tip)
        if ok and current ~= owner then
            return
        end
    end
    tip:Hide()
end

local function Build()
    if frame or type(_G.CreateFrame) ~= "function" or not _G.UIParent then
        return frame
    end
    local ok, f = pcall(_G.CreateFrame, "Frame", TL.FRAME_NAME, _G.UIParent)
    if not ok or not f then
        return nil
    end
    frame = f
    frame:SetSize(W, H)
    pcall(frame.SetFrameStrata, frame, "MEDIUM")
    pcall(frame.SetClampedToScreen, frame, true)
    pcall(frame.SetMovable, frame, true)
    pcall(frame.RegisterForDrag, frame, "LeftButton")
    frame:EnableMouse(true)
    frame:Hide()

    local plate = frame:CreateTexture(nil, "BACKGROUND")
    plate:SetAllPoints()
    Paint(plate, PLATE)
    local function edge(a, b, ew, eh)
        local e = frame:CreateTexture(nil, "BORDER")
        e:SetPoint(a)
        e:SetPoint(b)
        if ew then e:SetWidth(ew) end
        if eh then e:SetHeight(eh) end
        Paint(e, ORANGE)
    end
    edge("TOPLEFT", "TOPRIGHT", nil, 2)
    edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 2)
    edge("TOPLEFT", "BOTTOMLEFT", 2, nil)
    edge("TOPRIGHT", "BOTTOMRIGHT", 2, nil)

    head = _G.CreateFrame("Frame", nil, frame)
    head:SetSize(64, 56)
    head:SetPoint("TOP", 0, -4)
    lineA, lineB, lineC, lineD = head:CreateLine(), head:CreateLine(), head:CreateLine(), head:CreateLine()
    for _, l in ipairs({ lineA, lineB, lineC, lineD }) do
        if l.SetColorTexture then
            l:SetColorTexture(ORANGE[1], ORANGE[2], ORANGE[3], 1)
        end
    end
    PlaceChevron(0)

    labelFS = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    labelFS:SetPoint("TOP", head, "BOTTOM", 0, 0)
    labelFS:SetWidth(W - 12)
    pcall(labelFS.SetWordWrap, labelFS, false)
    labelFS:SetTextColor(LABEL[1], LABEL[2], LABEL[3])

    yardsFS = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    yardsFS:SetPoint("TOP", labelFS, "BOTTOM", 0, -2)
    yardsFS:SetWidth(W - 12)
    pcall(yardsFS.SetWordWrap, yardsFS, false)
    yardsFS:SetTextColor(TEXT[1], TEXT[2], TEXT[3])

    coordFS = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    coordFS:SetPoint("TOP", yardsFS, "BOTTOM", 0, -2)
    coordFS:SetWidth(W - 12)
    pcall(coordFS.SetWordWrap, coordFS, false)
    coordFS:SetTextColor(DIM[1], DIM[2], DIM[3])

    hintFS = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hintFS:SetPoint("BOTTOM", 0, 6)
    hintFS:SetTextColor(DIM[1], DIM[2], DIM[3])

    closeBtn = _G.CreateFrame("Button", nil, frame)
    closeBtn:SetSize(16, 16)
    closeBtn:SetPoint("TOPRIGHT", -4, -4)
    local cx = closeBtn:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    cx:SetPoint("CENTER", 0, 0)
    cx:SetText("x")
    cx:SetTextColor(DIM[1], DIM[2], DIM[3])
    closeBtn:SetScript("OnClick", function()
        if explorerMode then
            if type(explorerOnStop) == "function" then
                explorerOnStop()
            else
                ns.TravelArrow_ClearExplorer()
            end
            return
        end
        ns.TravelArrow_Clear()
        say("Waypoint arrow cleared.")
    end)
    closeBtn:SetScript("OnEnter", function(self)
        cx:SetTextColor(1, 1, 1)
        ShowArrowButtonTip(self, "Clear the waypoint arrow")
    end)
    closeBtn:SetScript("OnLeave", function(self)
        cx:SetTextColor(DIM[1], DIM[2], DIM[3])
        HideArrowButtonTip(self)
    end)

    local function explorerBtn(name, label, x, onClick, tip)
        local b = _G.CreateFrame("Button", name, frame)
        b:SetSize(28, 18)
        b:SetPoint("BOTTOM", frame, "BOTTOM", x, 6)
        local bg = b:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints()
        bg:SetColorTexture(0.18, 0.22, 0.30, 1)
        local fs = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        fs:SetPoint("CENTER", 0, 0)
        fs:SetText(label)
        fs:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
        b:SetScript("OnClick", onClick)
        b:SetScript("OnEnter", function(self)
            ShowArrowButtonTip(self, tip, true)
        end)
        b:SetScript("OnLeave", function(self)
            HideArrowButtonTip(self)
        end)
        b:Hide()
        return b
    end
    prevBtn = explorerBtn("FPNTravelArrowPrev", "<", -36, function()
        -- Cycle only. No protected API and no drag, including in combat.
        if type(explorerOnPrev) == "function" then
            explorerOnPrev()
        end
    end, "Previous unexplored area")
    nextBtn = explorerBtn("FPNTravelArrowNext", ">", 0, function()
        -- Cycle only. No protected API and no drag, including in combat.
        if type(explorerOnNext) == "function" then
            explorerOnNext()
        end
    end, "Next unexplored area")
    stopBtn = explorerBtn("FPNTravelArrowStop", "X", 36, function()
        if type(explorerOnStop) == "function" then
            explorerOnStop()
        else
            ns.TravelArrow_ClearExplorer()
        end
    end, "Stop Explorer")

    -- Right-click (out of combat; the arrow body is click-through in combat,
    -- and the < > buttons still work in combat)
    -- opens or closes the typing box. Drag stays on the left button.
    frame:SetScript("OnMouseUp", function(_, button)
        if button == "RightButton" then
            ns.TravelArrow_ToggleEntry()
        end
    end)

    frame:SetScript("OnDragStart", function(self)
        local sv = Saved()
        if not TL.CanDrag(sv and sv.locked, InCombat()) then
            return
        end
        dragging = true
        pcall(self.StartMoving, self)
    end)
    frame:SetScript("OnDragStop", function(self)
        local was = dragging
        pcall(self.StopMovingOrSizing, self)
        dragging = false
        if was then
            SavePos()
            Place()
        end
    end)
    frame:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" then
            inCombat = true
        elseif event == "PLAYER_REGEN_ENABLED" then
            inCombat = false
        end
        ApplyMouse()
    end)
    pcall(frame.RegisterEvent, frame, "PLAYER_REGEN_DISABLED")
    pcall(frame.RegisterEvent, frame, "PLAYER_REGEN_ENABLED")
    return frame
end

-- ---- right-click typing box ----

local function EntryError(msg)
    if not entryErr then
        return
    end
    if msg and msg ~= "" then
        entryErr:SetText(msg)
        entryErr:Show()
    else
        entryErr:SetText("")
        entryErr:Hide()
    end
end

local function SubmitEntry()
    if not entryBox then
        return
    end
    local text = Plain(entryBox:GetText()) or ""
    local t, err = ns.TravelArrow_SetFromText(text)
    if not t then
        EntryError(err or "That waypoint could not be set.")
        return
    end
    say("Waypoint arrow: " .. TL.FormatTarget(t) .. ". /wayp closes it; /wayp clear removes it.")
    ns.TravelArrow_CloseEntry()
end

local function BuildEntry()
    if entry or not frame then
        return entry
    end
    entry = _G.CreateFrame("Frame", nil, frame)
    entry:SetSize(W, 98)
    -- The box stays fully readable even when the arrow is see-through.
    pcall(entry.SetIgnoreParentAlpha, entry, true)
    entry:SetPoint("TOP", frame, "BOTTOM", 0, -2)
    entry:EnableMouse(true)
    entry:Hide()
    local bg = entry:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    Paint(bg, PLATE)
    local top = entry:CreateTexture(nil, "BORDER")
    top:SetPoint("TOPLEFT")
    top:SetPoint("TOPRIGHT")
    top:SetHeight(1)
    Paint(top, ORANGE)

    local setBtn = _G.CreateFrame("Button", nil, entry)
    setBtn:SetSize(40, 20)
    setBtn:SetPoint("TOPRIGHT", -6, -6)
    local sbg = setBtn:CreateTexture(nil, "BACKGROUND")
    sbg:SetAllPoints()
    sbg:SetColorTexture(0.18, 0.22, 0.30, 1)
    local sfs = setBtn:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    sfs:SetPoint("CENTER", 0, 0)
    sfs:SetText("Set")
    setBtn:SetScript("OnClick", SubmitEntry)

    entryBox = _G.CreateFrame("EditBox", "FPNTravelArrowBox", entry)
    entryBox:SetHeight(20)
    entryBox:SetPoint("TOPLEFT", 6, -6)
    entryBox:SetPoint("RIGHT", setBtn, "LEFT", -4, 0)
    pcall(entryBox.SetAutoFocus, entryBox, false)
    pcall(entryBox.SetMaxLetters, entryBox, 80)
    pcall(entryBox.SetTextInsets, entryBox, 4, 4, 0, 0)
    if entryBox.SetFontObject and _G.GameFontHighlightSmall then
        pcall(entryBox.SetFontObject, entryBox, _G.GameFontHighlightSmall)
    end
    local ebg = entryBox:CreateTexture(nil, "BACKGROUND")
    ebg:SetAllPoints()
    ebg:SetColorTexture(0.12, 0.12, 0.16, 1)
    local hint = entryBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetPoint("LEFT", 6, 0)
    hint:SetTextColor(0.5, 0.5, 0.55)
    hint:SetText("45.2 60.1 or Zone 45.2 60.1")
    entryBox:SetScript("OnEnterPressed", SubmitEntry)
    entryBox:SetScript("OnEscapePressed", function()
        ns.TravelArrow_CloseEntry()
    end)
    entryBox:SetScript("OnTextChanged", function(self)
        local txt = Plain(self:GetText()) or ""
        if txt == "" then hint:Show() else hint:Hide() end
    end)

    entryErr = entry:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    -- Size and opacity steppers (- / +), 10 points a click.
    local function stepper(y, name, onStep)
        local lab = entry:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        lab:SetPoint("TOPLEFT", 8, y - 4)
        lab:SetText(name)
        lab:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
        local plus = _G.CreateFrame("Button", nil, entry)
        plus:SetSize(22, 18)
        plus:SetPoint("TOPRIGHT", -6, y)
        local minus = _G.CreateFrame("Button", nil, entry)
        minus:SetSize(22, 18)
        minus:SetPoint("RIGHT", plus, "LEFT", -4, 0)
        for _, pair in ipairs({ { minus, "-", -1 }, { plus, "+", 1 } }) do
            local b, glyph, dir = pair[1], pair[2], pair[3]
            local bbg = b:CreateTexture(nil, "BACKGROUND")
            bbg:SetAllPoints()
            bbg:SetColorTexture(0.18, 0.22, 0.30, 1)
            local g = b:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            g:SetPoint("CENTER", 0, 0)
            g:SetText(glyph)
            b:SetScript("OnClick", function()
                onStep(dir)
            end)
        end
        local val = entry:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
        val:SetPoint("RIGHT", minus, "LEFT", -8, 0)
        val:SetTextColor(TEXT[1], TEXT[2], TEXT[3])
        return val
    end
    sizeFS = stepper(-32, "Size", function(dir)
        local sv = Saved()
        if sv then
            ns.TravelArrow_SetScale(TL.ClampScale(sv.scale) + dir * TL.SCALE_STEP)
        end
    end)
    alphaFS = stepper(-54, "Opacity", function(dir)
        local sv = Saved()
        if sv then
            ns.TravelArrow_SetAlpha(TL.ClampAlpha(sv.alpha) + dir * TL.ALPHA_STEP)
        end
    end)
    ApplyScale()

    entryErr:SetPoint("TOPLEFT", 6, -76)
    entryErr:SetPoint("TOPRIGHT", -6, -76)
    pcall(entryErr.SetWordWrap, entryErr, true)
    entryErr:SetTextColor(WARN[1], WARN[2], WARN[3])
    entryErr:Hide()
    return entry
end

-- Open the typing box under the arrow. Typing was asked for (right-click or
-- /wayp with no waypoint), so the box takes focus; Escape, Enter, Set and
-- closing the arrow all close it and give the keyboard back.
function ns.TravelArrow_OpenEntry()
    if not Ensure() or not BuildEntry() then
        return false
    end
    local sv = Saved()
    if sv then
        sv.hidden = false
    end
    entryOpen = true
    EntryError(nil)
    entryBox:SetText("")
    entry:Show()
    pcall(entryBox.SetFocus, entryBox)
    ns.TravelArrow_Refresh()
    return true
end

function ns.TravelArrow_CloseEntry()
    if not entryOpen and not (entry and entry:IsShown()) then
        return
    end
    entryOpen = false
    if entryBox then
        pcall(entryBox.ClearFocus, entryBox)
    end
    if entry then
        entry:Hide()
    end
    if frame and not Target() then
        frame:Hide()
    end
end

function ns.TravelArrow_ToggleEntry()
    if entryOpen then
        ns.TravelArrow_CloseEntry()
    else
        ns.TravelArrow_OpenEntry()
    end
end

function ns.TravelArrow_EntryOpen()
    return entryOpen
end

Ensure = function()
    if not frame then
        Build()
    end
    if frame then
        ApplyScale()
        Place()
    end
    return frame
end

-- ---- public ----

function ns.TravelArrow_Init(opts)
    cfg = type(opts) == "table" and opts or {}
    Saved()
end

-- Point the arrow at a map spot (0-1 coordinates). Saved per character.
function ns.TravelArrow_Set(mapID, x, y)
    if explorerMode then
        LeaveExplorerMode()
        if type(ns.Explorer_OnArrowReleased) == "function" then
            pcall(ns.Explorer_OnArrowReleased)
        end
    end
    local sv = Saved()
    if not sv then
        return nil, "Notes is not ready yet."
    end
    local t = TL.NormalizeTarget({ mapID = mapID, x = x, y = y, zone = ZoneName(tonumber(mapID)) })
    if not t then
        return nil, "That waypoint is not a map spot."
    end
    sv.targets[CharKey()] = t
    sv.hidden = false
    basis, basisFor = nil, nil
    lastHeading, lastState = nil, nil
    if not Ensure() then
        return nil, "Could not make the arrow."
    end
    StartUpdates()
    ns.TravelArrow_Refresh()
    return t
end

function ns.TravelArrow_Clear()
    if explorerMode then
        LeaveExplorerMode()
        if type(ns.Explorer_OnArrowReleased) == "function" then
            pcall(ns.Explorer_OnArrowReleased)
        end
    end
    local sv = Saved()
    local had = false
    if sv then
        local k = CharKey()
        had = sv.targets[k] ~= nil
        sv.targets[k] = nil
    end
    basis, basisFor = nil, nil
    lastHeading, lastState = nil, nil
    ns.TravelArrow_CloseEntry()
    if frame then
        StopUpdates()
        frame:Hide()
    end
    return had
end

-- After login or /reload: show the saved waypoint again.
function ns.TravelArrow_Restore()
    local sv = Saved()
    if not Target() or (sv and sv.hidden) then
        if frame then
            StopUpdates()
            frame:Hide()
        end
        return false
    end
    if Ensure() then
        lastState = nil
        StartUpdates()
        ns.TravelArrow_Refresh()
        return true
    end
    return false
end

-- Open or close the arrow. The waypoint is kept either way. Closed means
-- hidden with no OnUpdate (nothing runs until it is opened again).
function ns.TravelArrow_SetShown(show)
    local sv = Saved()
    if not sv then
        return nil
    end
    -- /wayp close while Explorer is guiding stops Explorer, same as X.
    if show ~= true and explorerMode then
        if type(explorerOnStop) == "function" then
            explorerOnStop()
        elseif type(ns.Explorer_Stop) == "function" then
            ns.Explorer_Stop()
        else
            ns.TravelArrow_ClearExplorer()
        end
    end
    sv.hidden = show ~= true
    if sv.hidden then
        ns.TravelArrow_CloseEntry()
        if frame then
            StopUpdates()
            frame:Hide()
        end
        return false
    end
    return ns.TravelArrow_Restore()
end

function ns.TravelArrow_Shown()
    local sv = Saved()
    return Target() ~= nil and not (sv and sv.hidden)
end

-- The zone map for a player map (walk up from a micro or sub map).
local function ZoneMapFor(mapID)
    local C = _G.C_Map
    if type(mapID) ~= "number" or not C or type(C.GetMapInfo) ~= "function" then
        return mapID
    end
    local id = mapID
    for _ = 1, 6 do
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

-- /wayp 45.2 67.8 [zone]: arrow only (no pin, no Notes window). With no
-- zone name the coordinates are in the zone you are standing in.
function ns.TravelArrow_SetFromText(text)
    if type(ns.parseWaypointText) ~= "function" then
        return nil, "Notes is not ready yet."
    end
    local parsed, err = ns.parseWaypointText(text)
    if not parsed then
        return nil, err
    end
    local mapID
    if parsed.zoneName then
        local maps = (type(ns.Map_ZoneList) == "function" and ns.Map_ZoneList()) or {}
        local id, zerr = ns.resolveZoneName(parsed.zoneName, maps)
        if not id then
            return nil, zerr
        end
        mapID = id
    else
        mapID = ZoneMapFor(BestMap())
        if type(mapID) ~= "number" then
            return nil, TL.MSG_NO_ZONE
        end
    end
    return ns.TravelArrow_Set(mapID, parsed.x, parsed.y)
end

function ns.TravelArrow_SetLocked(locked)
    local sv = Saved()
    if not sv then
        return
    end
    sv.locked = locked == true
    SetHint()
end

function ns.TravelArrow_ResetPosition()
    local sv = Saved()
    if not sv then
        return
    end
    sv.x, sv.y = nil, nil
    if frame then
        Place()
    end
end

function ns.TravelArrow_SetScale(n)
    local sv = Saved()
    if not sv then
        return nil
    end
    sv.scale = TL.ClampScale(n)
    ApplyScale()
    return sv.scale
end

function ns.TravelArrow_SetAlpha(n)
    local sv = Saved()
    if not sv then
        return nil
    end
    sv.alpha = TL.ClampAlpha(n)
    ApplyScale()
    return sv.alpha
end

function ns.TravelArrow_Target()
    return Target()
end

function ns.TravelArrow_Locked()
    local sv = Saved()
    return sv and sv.locked == true or false
end

function ns.TravelArrow_Frame()
    return frame
end

function ns.TravelArrow_YardsText()
    return yardsFS and yardsFS.GetText and yardsFS:GetText() or nil
end

function ns.TravelArrow_CoordText()
    return coordFS and coordFS.GetText and coordFS:GetText() or nil
end

function ns.TravelArrow_LabelText()
    return labelFS and labelFS.GetText and labelFS:GetText() or nil
end

function ns.TravelArrow_ExplorerMode()
    return explorerMode == true
end

function ns.TravelArrow_ExplorerButtons()
    return prevBtn, nextBtn, stopBtn
end

-- Point the arrow at an Explorer stop. Does not save a waypoint.
function ns.TravelArrow_SetExplorer(mapID, x, y, label, onPrev, onNext, onStop, progress)
    local t = TL.NormalizeTarget({
        mapID = mapID,
        x = x,
        y = y,
        zone = ZoneName(tonumber(mapID)),
    })
    if not t then
        return nil, "That Explorer stop is not a map spot."
    end
    local same = explorerMode and explorerTarget ~= nil
        and explorerTarget.mapID == t.mapID
        and explorerTarget.x == t.x
        and explorerTarget.y == t.y
    explorerMode = true
    explorerTarget = t
    explorerLabel = (type(label) == "string" and label ~= "") and label or (t.zone or "Explorer")
    explorerProgress = (type(progress) == "string" and progress ~= "") and progress or nil
    explorerOnPrev = onPrev
    explorerOnNext = onNext
    explorerOnStop = onStop
    -- Keep the saved waypoint hidden flag. Explorer shows its own arrow
    -- without rewriting that flag, so stopping Explorer restores it.
    if not same then
        basis, basisFor = nil, nil
        lastHeading, lastState = nil, nil
    end
    if not Ensure() then
        return nil, "Could not make the arrow."
    end
    ShowExplorerButtons(true)
    StartUpdates()
    ns.TravelArrow_Refresh()
    return t
end

function ns.TravelArrow_ClearExplorer()
    if not explorerMode and not explorerTarget then
        ShowExplorerButtons(false)
        return false
    end
    LeaveExplorerMode()
    basis, basisFor = nil, nil
    lastHeading, lastState = nil, nil
    ns.TravelArrow_CloseEntry()
    local sv = Saved()
    if Target() and not (sv and sv.hidden) then
        if Ensure() then
            StartUpdates()
            ns.TravelArrow_Refresh()
        end
        return true
    end
    if frame then
        StopUpdates()
        frame:Hide()
    end
    return true
end

-- One chat command for /wayp and /pnotes way: set, clear, open, close,
-- lock, unlock, reset, scale and status. addPin(text) is ns.Map_AddWaypoint
-- (/pnotes way keeps its pin-on-map behavior and calls TravelArrow_Set
-- itself); /wayp passes nil and sets the arrow only.
function ns.TravelArrow_Command(rest, addPin, isWayp)
    local c = TL.ParseCommand(rest, isWayp)
    local a = c.action
    if a == "toggle" then
        a = (ns.TravelArrow_Shown() or entryOpen) and "hide" or "show"
    end
    if a == "clear" then
        if ns.TravelArrow_Clear() then
            say("Waypoint arrow cleared.")
        else
            say("No waypoint arrow to clear.")
        end
    elseif a == "show" then
        if not Target() then
            -- Nothing to point at yet: open the empty arrow with its typing box.
            ns.TravelArrow_OpenEntry()
            say("Type a waypoint in the box under the arrow, like 45.2 60.1 or Elwynn Forest 45.2 60.1.")
        else
            ns.TravelArrow_SetShown(true)
            say("Waypoint arrow open: " .. TL.FormatTarget(Target()) .. ". /wayp to close it.")
        end
    elseif a == "hide" then
        ns.TravelArrow_SetShown(false)
        if Target() then
            say("Waypoint arrow closed. The waypoint is kept; /wayp opens it again.")
        else
            say("Waypoint arrow closed.")
        end
    elseif a == "lock" then
        ns.TravelArrow_SetLocked(true)
        say("Waypoint arrow locked.")
    elseif a == "unlock" then
        ns.TravelArrow_SetLocked(false)
        say("Waypoint arrow unlocked. Drag it to move it (not in combat).")
    elseif a == "reset" then
        ns.TravelArrow_ResetPosition()
        say("Waypoint arrow moved back to its starting place.")
    elseif a == "scale" then
        if c.value == nil then
            local sv = Saved()
            say("Waypoint arrow size: " .. tostring(sv and sv.scale or TL.SCALE_DEFAULT) .. "% (50-200).")
        else
            say("Waypoint arrow size: " .. tostring(ns.TravelArrow_SetScale(c.value)) .. "%.")
        end
    elseif a == "alpha" then
        if c.value == nil then
            local sv = Saved()
            say("Waypoint arrow opacity: " .. tostring(sv and sv.alpha or TL.ALPHA_DEFAULT) .. "% (10-100).")
        else
            say("Waypoint arrow opacity: " .. tostring(ns.TravelArrow_SetAlpha(c.value)) .. "%.")
        end
    elseif a == "status" then
        local t = Target()
        if t then
            local open = ns.TravelArrow_Shown() and "open" or "closed"
            say("Waypoint arrow (" .. open .. "): " .. TL.FormatTarget(t) .. ". /wayp opens or closes it; /wayp clear removes it.")
        else
            say(TL.MSG_NO_TARGET)
        end
    else
        local pin, err
        if type(addPin) == "function" then
            pin, err = addPin(c.text)
        else
            pin, err = ns.TravelArrow_SetFromText(c.text)
        end
        if not pin then
            say(err or "That waypoint could not be set.")
            return nil, err
        end
        local t = Target()
        local where = t and TL.FormatTarget(t) or (ns.formatCoords and ns.formatCoords(pin.x, pin.y)) or ""
        if type(addPin) == "function" then
            say("Pinned " .. where .. ". The arrow points there; /wayp clear to stop.")
        else
            say("Waypoint arrow: " .. where .. ". /wayp closes it; /wayp clear removes it.")
        end
        return pin
    end
    return a
end
