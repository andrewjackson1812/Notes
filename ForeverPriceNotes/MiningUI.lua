-- Notes 0.3.35 Mining tab (merged from ForeverMining 0.1.9 UI.lua).
-- The standalone ore picker window became a fixed "Mining" tab inside the
-- Notes window, next to Gold sessions and Quests. Same UI API as the
-- standalone (Bind, Ensure, Show, Hide, Toggle, IsShown, SetLists,
-- PaintLists, SetStatus, PaintOptions, optionChecks, sliders) so Core
-- and the arrow work unchanged (0.3.44: the Mining minimap button is gone). Never takes keyboard
-- focus. Every label is a name; IDs are never shown.
local _, ns = ...
ns = ns or {}

ns.MiningUI = ns.MiningUI or {}
local UI = ns.MiningUI
local PANEL_NAME = "ForeverPriceNotesMining"

UI.PAGES = { "ore", "zone", "options" }
UI.PAGE_LABELS = { ore = "Ore", zone = "Zone", options = "Options" }
UI.ACTION_LABELS = { "Build route", "Show on map" }
UI.DIR_LABELS = { cw = "Clockwise", ccw = "Counterclockwise" }
UI.ORE_HINT = "Highest Mining skill first. Click [ ] to link ores. Click a name to pick only that ore."
UI.ZONE_HINT = "Your zone first. Click a zone for its ores."
-- 0.3.37 (Tim, Nov 29 2026 13:59 EST): Ore -> its zones ranked best first;
-- Zone -> its ores ranked best first. "~N veins/hr est." is an estimate.
UI.ORE_ZONES_HINT = "Zones: Wowhead and Icy Veins picks first, then most veins/hr (estimate):"
UI.ZONE_ORES_HINT = "Ores here, most veins/hr first. Click [ ] to link ores:"
UI.BACK_ORES = "All ores"
UI.BACK_ZONES = "All zones"
UI.SEARCH_HINT = { ore_list = "Search ores", ore_detail = "Search zones", zone_list = "Search zones", zone_detail =
    "Search ores" }
-- 0.3.38: Ore-tab control for Icy Veins' faction-specific order (Copper, Tin, Silver).
UI.FACTION_LABEL = "Faction"
UI.HYJAL_LABEL = "Hyjal route"
UI.HYJAL_PRESETS = {
    { key = "full", label = "Full Zone", tip =
        "Open road from Tainted Foothills to Summit of Eternity. "
        .. "Numbering starts at Tainted Foothills. The count can go up or down. "
        .. "The mountain wall is not drawn as a closing line." },
    { key = "southwest", label = "South & West", tip =
        "Closed loop of the south and west roads, returning to Tainted Foothills. "
        .. "Numbering starts at Tainted Foothills. The count can go up or down." },
}
UI.FACTION_MODES = {
    { key = "auto", label = "Auto", tip =
        "Use your character's faction. Icy Veins' Copper, Tin and Silver zone lists follow that side." },
    { key = "Alliance", label = "Alliance", tip =
        "Use Icy Veins' Alliance list for Copper, Tin and Silver. Other ores are not faction-specific." },
    { key = "Horde", label = "Horde", tip =
        "Use Icy Veins' Horde list for Copper, Tin and Silver. Other ores are not faction-specific." },
}
UI.ROW_H = 20
UI.ROW_GAP = 2
UI.BTN_H = 20
UI.HEADER_ROW_H = 24
UI.LINE_H = 14
UI.PAGER_H = 20
UI.CHECK_H = 22
UI.SLIDER_ROW_H = 24
UI.CHECK_BOX_W = 21 -- 13 px box + 8 px gap before the label

local COLORS = {
    bg = { 0.05, 0.06, 0.05, 0.96 },
    panel = { 0.11, 0.125, 0.09, 1 },
    edge = { 0.35, 0.30, 0.14, 1 },
    gold = { 0.84, 0.75, 0.43, 1 },
    text = { 0.90, 0.89, 0.82, 1 },
    dim = { 0.63, 0.62, 0.55, 1 },
    sel = { 0.18, 0.22, 0.12, 1 },
    selEdge = { 0.35, 0.78, 0.43, 1 },
}

local function Paint(tex, c)
    if tex and tex.SetColorTexture then
        tex:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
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

-- ------------------------------------------------------------ pure layout
-- Default text measure (GameFontHighlightSmall, conservative 6.5 px/char).
-- In game the panel passes a FontString-backed measure instead.
function UI.EstimateWidth(text)
    return #tostring(text or "") * 6.5
end

function UI.WrapLines(text, width, measure)
    measure = measure or UI.EstimateWidth
    text = tostring(text or "")
    if text == "" then
        return 1
    end
    width = tonumber(width) or 0
    local lines, cur = 1, ""
    for word in string.gmatch(text, "%S+") do
        local try = (cur == "") and word or (cur .. " " .. word)
        if cur == "" or measure(try) <= width then
            cur = try
        else
            lines = lines + 1
            cur = word
        end
    end
    return lines
end

-- Kept for the standalone header check helpers.
function UI.WrapLineCount(text, width, charW)
    charW = tonumber(charW) or 6
    return UI.WrapLines(text, width, function(t)
        return #t * charW
    end)
end

-- Prefer the full direction label; drop the "Direction: " prefix when the
-- button is too narrow. The tooltip still explains the control.
function UI.FitDirectionLabel(full, maxW, measure)
    measure = measure or UI.EstimateWidth
    full = tostring(full or "")
    maxW = tonumber(maxW) or 0
    if measure(full) + 8 <= maxW then
        return full
    end
    local short = full:gsub("^Direction: ", "")
    return short
end

-- Plan the Mining tab inside a panel of w x h (pixels, y down from the
-- panel top). Returns rects for every widget; nothing overlaps and every
-- label fits its box at every window size (checked by the kit sweep).
function UI.TabPlan(w, h, opts)
    opts = opts or {}
    local measure = opts.measure or UI.EstimateWidth
    local page = opts.page or "ore"
    w = math.floor(tonumber(w) or 0)
    h = math.floor(tonumber(h) or 0)
    local P = { w = w, h = h, page = page, tabs = {}, actions = {} }

    -- Header: page tabs left, actions right; actions wrap to a new row.
    local x, row = 0, 0
    for i = 1, #UI.PAGES do
        local key = UI.PAGES[i]
        local label = UI.PAGE_LABELS[key]
        local bw = math.max(44, math.ceil(measure(label) + 16))
        P.tabs[i] = { key = key, label = label, x = x, y = 0, w = bw, h = UI.BTN_H }
        x = x + bw + 4
    end
    local tabsRight = x - 4
    local aw = {}
    local total = 0
    for i = 1, #UI.ACTION_LABELS do
        aw[i] = math.ceil(measure(UI.ACTION_LABELS[i]) + 16)
        total = total + aw[i] + (i > 1 and 4 or 0)
    end
    if tabsRight + 8 + total <= w then
        local ax = w - total
        for i = 1, #UI.ACTION_LABELS do
            P.actions[i] = { label = UI.ACTION_LABELS[i], x = ax, y = 0, w = aw[i], h = UI.BTN_H }
            ax = ax + aw[i] + 4
        end
    elseif total <= w then
        row = 1
        local ax = w - total
        for i = 1, #UI.ACTION_LABELS do
            P.actions[i] = { label = UI.ACTION_LABELS[i], x = ax, y = UI.HEADER_ROW_H, w = aw[i], h = UI.BTN_H }
            ax = ax + aw[i] + 4
        end
    else
        for i = 1, #UI.ACTION_LABELS do
            row = row + 1
            P.actions[i] = { label = UI.ACTION_LABELS[i], x = 0, y = row * UI.HEADER_ROW_H, w = math.min(w, aw[i]), h =
                UI.BTN_H }
        end
    end
    P.headerH = (row + 1) * UI.HEADER_ROW_H
    -- Ore-tab Faction sits in the header (after the page tabs, or on a
    -- second header row) so the body keeps a list row at 480x380 with the map.
    if page == "ore" then
        local function facItems(minBtn, withLabel, compact)
            local items = {}
            if withLabel then
                local lw = math.min(w, math.max(36, math.ceil(measure(UI.FACTION_LABEL) + 4)))
                items[1] = { kind = "label", key = "label", label = UI.FACTION_LABEL, w = lw }
            end
            for i = 1, #UI.FACTION_MODES do
                local m = UI.FACTION_MODES[i]
                local lab = m.label
                if compact then
                    if m.key == "Alliance" then lab = "A"
                    elseif m.key == "Horde" then lab = "H"
                    end
                end
                items[#items + 1] = {
                    kind = "btn",
                    key = m.key,
                    label = lab,
                    w = math.max(minBtn, math.ceil(measure(lab) + 12)),
                }
            end
            local facTotal = 0
            for i = 1, #items do
                facTotal = facTotal + items[i].w + (i > 1 and 4 or 0)
            end
            return items, facTotal
        end
        -- Space after the tabs on row 0 (actions may already have wrapped).
        local row0Room = w - tabsRight - 8
        if row == 0 then
            local actionLeft = w
            for i = 1, #(P.actions or {}) do
                local a = P.actions[i]
                if a.y == 0 and a.x < actionLeft then
                    actionLeft = a.x
                end
            end
            row0Room = actionLeft - 8 - (tabsRight + 8)
        end
        local items, totalF = facItems(44, true)
        local facY, facX = 0, tabsRight + 8
        if totalF > row0Room then
            items, totalF = facItems(28, false, true)
        end
        -- Prefer shrinking the three buttons on the tab row to adding a
        -- third header row (that would steal the list at 480x380 with the map).
        if totalF > row0Room and row0Room >= 72 then
            local bw = math.max(22, math.floor((row0Room - 8) / 3))
            items = facItems(bw, false, true)
            for i = 1, #items do items[i].w = bw end
            facY, facX = 0, tabsRight + 8
        elseif totalF > row0Room then
            items = facItems(36, true)
            facY, facX = P.headerH, 0
            P.headerH = P.headerH + UI.HEADER_ROW_H
        end
        local facCur, rowH = facX, 22
        P.faction = {}
        for i = 1, #items do
            local it = items[i]
            if facCur > facX and facCur + it.w > w then
                facCur = 0
                facY = facY + rowH + 2
                P.headerH = math.max(P.headerH, facY + UI.HEADER_ROW_H)
            end
            local r = { x = facCur, y = facY, w = math.min(it.w, w), h = rowH, key = it.key, label = it.label, header =
                true }
            if it.kind == "label" then
                P.factionLabel = r
            else
                P.faction[#P.faction + 1] = r
            end
            facCur = facCur + it.w + 4
        end
        -- Tests and Paint expect a Faction label; use a zero-width placeholder
        -- when the label was dropped to keep the three buttons on the tab row.
        if not P.factionLabel then
            P.factionLabel = { x = facX, y = facY, w = 0, h = 0, key = "label", label = UI.FACTION_LABEL, header = true
                }
        end
    end
    if opts.hyjal then
        local hy = P.headerH
        local lw = math.min(w, math.max(64, math.ceil(measure(UI.HYJAL_LABEL) + 4)))
        P.hyjalLabel = { x = 0, y = hy, w = lw, h = 22, label = UI.HYJAL_LABEL }
        P.hyjal = {}
        local hx = lw + 4
        for i = 1, #UI.HYJAL_PRESETS do
            local m = UI.HYJAL_PRESETS[i]
            local bw = math.max(72, math.ceil(measure(m.label) + 16))
            if hx + bw > w and hx > 0 then
                hx = 0
                hy = hy + 24
            end
            P.hyjal[i] = { x = hx, y = hy, w = math.min(bw, w), h = 22, key = m.key, label = m.label }
            hx = hx + bw + 4
        end
        P.headerH = hy + 26
    end
    local top = P.headerH

    -- Status sits at the bottom of the Ore and Zone pages.
    local bottom = h
    if page ~= "options" then
        local sw = math.max(40, w - 4)
        local lines = UI.WrapLines(opts.status or "", sw, measure)
        local sh = lines * UI.LINE_H
        P.status = { x = 2, y = h - sh, w = sw, h = sh, lines = lines }
        bottom = h - sh - 6
    end
    P.body = { x = 0, y = top, w = w, h = math.max(0, bottom - top) }

    if page == "ore" or page == "zone" then
        local y = top
        -- Top row: a back button in a ranked list ("All ores" / "All zones"),
        -- then the search box (never focused unless clicked).
        local view = (opts.view == "detail") and "detail" or "list"
        P.view = view
        if view == "detail" then
            local left = (page == "zone") and UI.BACK_ZONES or UI.BACK_ORES
            local bw = math.min(math.max(60, math.ceil(measure(left) + 16)), math.floor(w / 2))
            P.current = { x = 0, y = y, w = bw, h = 22, label = left }
            P.search = { x = bw + 4, y = y, w = math.max(0, w - bw - 4), h = 22 }
        else
            P.search = { x = 0, y = y, w = w, h = 22 }
        end
        y = y + 26
        local hint = opts.hint
        if type(hint) ~= "string" or hint == "" then
            if view == "detail" then
                hint = (page == "ore") and UI.ORE_ZONES_HINT or UI.ZONE_ORES_HINT
            else
                hint = (page == "ore") and UI.ORE_HINT or UI.ZONE_HINT
            end
        end
        local hl = UI.WrapLines(hint, w, measure)
        P.hint = { x = 0, y = y, w = w, h = hl * UI.LINE_H, text = hint, lines = hl }
        y = y + hl * UI.LINE_H + 4
        local pagerY = bottom - UI.PAGER_H
        local listH = pagerY - 4 - y
        local step = UI.ROW_H + UI.ROW_GAP
        local n = math.floor((listH + UI.ROW_GAP) / step)
        if n < 1 then
            n = 1
        end
        P.rows = {}
        for i = 1, n do
            P.rows[i] = { x = 0, y = y + (i - 1) * step, w = w, h = UI.ROW_H }
        end
        P.rowCount = n
        local pw = math.floor((w - 4) / 2)
        P.prev = { x = 0, y = pagerY, w = pw, h = UI.PAGER_H }
        P.next = { x = pw + 4, y = pagerY, w = w - pw - 4, h = UI.PAGER_H }
        P.fits = (y + UI.ROW_H) <= pagerY - 4
    else
        -- Options: two columns when every label fits, else one.
        local labels = opts.checkLabels or {}
        local widest = 0
        for i = 1, #labels do
            widest = math.max(widest, measure(labels[i]) + UI.CHECK_BOX_W + 4)
        end
        local colW = math.floor((w - 8) / 2)
        local cols = (widest <= colW) and 2 or 1
        if cols == 1 then
            colW = w
        end
        P.checks = {}
        -- Route on sits on the first row with the direction toggle beside it.
        local routeW = math.min(colW, math.ceil(measure(labels[1] or "Route on") + UI.CHECK_BOX_W + 4))
        P.checks[1] = { x = 0, y = top, w = routeW, h = UI.CHECK_H, label = labels[1] }
        local dirAvail = math.max(40, w - routeW - 4)
        local dirLabel = UI.FitDirectionLabel("Direction: Counterclockwise (default)", dirAvail, measure)
        local dirW = math.min(dirAvail, math.ceil(measure(dirLabel) + 16))
        P.dir = { x = routeW + 4, y = top, w = math.max(40, dirW), h = UI.CHECK_H, label = dirLabel }
        local restTop = top + UI.CHECK_H + 2
        local rest = {}
        for i = 2, #labels do
            rest[#rest + 1] = labels[i]
        end
        local perCol = math.max(1, math.ceil(#rest / cols))
        for i = 1, #rest do
            local c = math.floor((i - 1) / perCol)
            local r = (i - 1) % perCol
            P.checks[i + 1] = {
                x = c * (colW + 8),
                y = restTop + r * (UI.CHECK_H + 2),
                w = colW,
                h = UI.CHECK_H,
                label = rest[i],
            }
        end
        -- Minimap route opacity sits directly under the Minimap lines check.
        local miniCheck = P.checks[2]
        local insertY = miniCheck and (miniCheck.y + miniCheck.h + 4)
            or (restTop + 4)
        local shiftAfter = miniCheck and (miniCheck.y + miniCheck.h) or insertY
        for i = 2, #P.checks do
            if P.checks[i].y >= shiftAfter then
                P.checks[i].y = P.checks[i].y + UI.SLIDER_ROW_H + 4
            end
        end
        local mlw = math.ceil(measure("Minimap route opacity 100%") + 10)
        if mlw + 52 > w then
            P.miniAlphaLabel = { x = 0, y = insertY, w = w, h = UI.LINE_H }
            P.miniAlpha = { x = 0, y = insertY + UI.LINE_H + 2, w = math.max(40, w - 8), h = 14 }
            local extra = UI.LINE_H + 6
            for i = 2, #P.checks do
                if P.checks[i].y >= shiftAfter then
                    P.checks[i].y = P.checks[i].y + extra
                end
            end
        else
            P.miniAlphaLabel = { x = 0, y = insertY, w = mlw, h = UI.SLIDER_ROW_H }
            P.miniAlpha = { x = mlw + 4, y = insertY + 5, w = math.max(40, w - mlw - 12), h = 14 }
        end
        local checksBottom = insertY + UI.SLIDER_ROW_H
        if P.miniAlpha.y + P.miniAlpha.h > checksBottom then
            checksBottom = P.miniAlpha.y + P.miniAlpha.h
        end
        for i = 1, #P.checks do
            local btm = P.checks[i].y + P.checks[i].h
            if btm > checksBottom then
                checksBottom = btm
            end
        end
        local y = checksBottom + 6
        local lw = math.ceil(math.max(measure("Scale 200%"), measure("Alpha 100%")) + 10)
        P.scaleLabel = { x = 0, y = y, w = lw, h = UI.SLIDER_ROW_H }
        P.scale = { x = lw + 4, y = y + 5, w = math.max(40, w - lw - 12), h = 14 }
        y = y + UI.SLIDER_ROW_H + 4
        P.alphaLabel = { x = 0, y = y, w = lw, h = UI.SLIDER_ROW_H }
        P.alpha = { x = lw + 4, y = y + 5, w = math.max(40, w - lw - 12), h = 14 }
        y = y + UI.SLIDER_ROW_H
        P.cols = cols
        P.optionsBottom = y
        P.fits = y <= bottom
    end
    return P
end

-- ------------------------------------------------------------ widgets
local panel
local built = false
local page = "ore"
local shown = false
local callbacks = {}
local CB
local api = {}
local oreList, zoneList = {}, {}
local allZoneList, zoneOreList = {}, {}
-- per view: "ore_list", "ore_detail" (zones of the picked ore, ranked),
-- "zone_list" (every zone, yours first), "zone_detail" (ores in the zone, ranked)
local views = { ore = "list", zone = "list" }
local offsets = { ore_list = 0, ore_detail = 0, zone_list = 0, zone_detail = 0 }
local filters = { ore_list = "", ore_detail = "", zone_list = "", zone_detail = "" }
local function ViewKey()
    if page ~= "ore" and page ~= "zone" then
        return nil
    end
    return page .. "_" .. (views[page] or "list")
end
local function ViewList(key)
    if key == "ore_list" then
        return oreList
    elseif key == "ore_detail" then
        return zoneList
    elseif key == "zone_list" then
        return allZoneList
    elseif key == "zone_detail" then
        return zoneOreList
    end
    return {}
end
local function VisibleList(key)
    local L = ns.MiningLogic
    local list = ViewList(key)
    if L and L.FilterByName then
        return L.FilterByName(list, filters[key])
    end
    return list
end
local statusText = "Pick an ore, then build a route."
local W = { tabs = {}, actions = {}, rows = {} }
local optionChecks = {}
local CHECK_ORDER = { "route", "minimap", "world", "arrow", "arrowText", "lock" }
local CHECK_LABELS = {
    route = "Route on",
    minimap = "Minimap lines",
    world = "World map lines",
    arrow = "Arrow",
    arrowText = "Arrow text",
    lock = "Lock arrow",
}
local CHECK_TIPS = {
    route = "Master switch for the route. Same as /fmine on or /fmine off.",
    minimap = "Click-through route lines on the minimap.",
    world = "Route lines on the Blizzard world map. The Notes map always shows the route.",
    arrow = "On-screen arrow to the next stop on the loop.",
    arrowText = "Ore name, yards and step under the arrow.",
    lock = "Lock the arrow so it cannot be dragged.",
}
UI.CHECK_ORDER, UI.CHECK_LABELS = CHECK_ORDER, CHECK_LABELS

local function checkLabels()
    local out = {}
    for i = 1, #CHECK_ORDER do
        out[i] = CHECK_LABELS[CHECK_ORDER[i]]
    end
    return out
end

local measureFS
local function Measure(text)
    if measureFS and measureFS.GetStringWidth then
        measureFS:SetText(text or "")
        local ok, v = pcall(measureFS.GetStringWidth, measureFS)
        v = Plain(ok and v or nil)
        if type(v) == "number" and v > 0 then
            -- Small margin so a font that renders wider still fits.
            return v + 2
        end
    end
    return UI.EstimateWidth(text)
end
UI.Measure = Measure

local function Tip(owner, title, body)
    local tip = _G.GameTooltip
    if not tip or type(tip.SetOwner) ~= "function" then
        return
    end
    tip:SetOwner(owner, "ANCHOR_RIGHT")
    if tip.ClearLines then
        tip:ClearLines()
    end
    tip:AddLine(title or "", 1, 0.82, 0)
    if type(body) == "string" and body ~= "" then
        tip:AddLine(body, 0.9, 0.89, 0.82, true)
    end
    tip:Show()
end

local function HideTip()
    local tip = _G.GameTooltip
    if tip and type(tip.Hide) == "function" then
        tip:Hide()
    end
end

local function MakeButton(parent, label, center)
    local b = _G.CreateFrame("Button", nil, parent)
    b:SetHeight(UI.BTN_H)
    b:EnableMouse(true)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(b)
    Paint(bg, { 0.09, 0.11, 0.08, 1 })
    b.bg = bg
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    Paint(hl, { 1, 1, 1, 0.10 })
    local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    if center then
        fs:SetPoint("LEFT", b, "LEFT", 2, 0) -- 0.3.48: a width (the button)
        fs:SetPoint("RIGHT", b, "RIGHT", -2, 0)
        fs:SetJustifyH("CENTER")
    else
        fs:SetPoint("LEFT", b, "LEFT", 6, 0)
        fs:SetPoint("RIGHT", b, "RIGHT", -6, 0)
        fs:SetJustifyH("LEFT")
    end
    if fs.SetWordWrap then
        fs:SetWordWrap(false)
    end
    fs:SetText(label or "")
    b.text = fs
    return b
end

local function MakeRow(parent)
    local b = MakeButton(parent, "", false)
    local note = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    note:SetPoint("RIGHT", b, "RIGHT", -6, 0)
    note:SetJustifyH("RIGHT")
    if note.SetWordWrap then
        note:SetWordWrap(false)
    end
    note:SetTextColor(COLORS.dim[1], COLORS.dim[2], COLORS.dim[3])
    b.note = note
    -- 0.19.2: link box on the left of ore rows. Own button so a click
    -- does not also pick the ore. Never takes keyboard focus.
    local link = _G.CreateFrame("Button", nil, b)
    link:SetSize(22, 18)
    link:SetPoint("LEFT", b, "LEFT", 2, 0)
    link:EnableMouse(true)
    if link.RegisterForClicks then
        link:RegisterForClicks("LeftButtonUp")
    end
    local linkFS = link:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    linkFS:SetPoint("CENTER", link, "CENTER", 0, 0)
    linkFS:SetText("[ ]")
    linkFS:SetTextColor(COLORS.gold[1], COLORS.gold[2], COLORS.gold[3])
    link.text = linkFS
    link:Hide()
    link:SetScript("OnClick", function(self)
        local row = self:GetParent()
        if row and row._id then
            CB("OnToggleOreLink", row._id, row._name)
        end
    end)
    link:SetScript("OnEnter", function(self)
        Tip(self, "Link ore", "Add or remove this ore from the route. The last remaining ore stays linked.")
    end)
    link:SetScript("OnLeave", HideTip)
    b.link = link
    b:SetScript("OnEnter", function(self)
        if self._tipTitle then
            Tip(self, self._tipTitle, self._tip)
        end
    end)
    b:SetScript("OnLeave", HideTip)
    return b
end

local function StyleRow(b, selected)
    b._sel = selected and true or false
    if selected then
        Paint(b.bg, COLORS.sel)
    else
        Paint(b.bg, { 0.09, 0.11, 0.08, 1 })
    end
    b.text:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3])
end

local function MakeSlider(parent, lo, hi)
    local bar = _G.CreateFrame("Frame", nil, parent)
    bar:SetSize(120, 14)
    bar:EnableMouse(true)
    local track = bar:CreateTexture(nil, "BACKGROUND")
    track:SetAllPoints(bar)
    Paint(track, { 0.16, 0.16, 0.12, 1 })
    local fill = bar:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, 0)
    fill:SetPoint("BOTTOMLEFT", bar, "BOTTOMLEFT", 0, 0)
    fill:SetWidth(60)
    Paint(fill, COLORS.gold)
    local thumb = _G.CreateFrame("Button", nil, bar)
    thumb:SetSize(10, 18)
    thumb:EnableMouse(true)
    local tbg = thumb:CreateTexture(nil, "OVERLAY")
    tbg:SetAllPoints(thumb)
    Paint(tbg, COLORS.text)
    bar._lo, bar._hi, bar._value = lo, hi, lo
    bar._fill, bar._thumb = fill, thumb
    bar._dragging = false
    function bar:Repaint()
        local width = Plain(self:GetWidth()) or 120
        local t = 0
        if self._hi > self._lo then
            t = (self._value - self._lo) / (self._hi - self._lo)
        end
        local x = t * width
        if x < 4 then
            x = 4
        end
        if self._fill.SetWidth then
            self._fill:SetWidth(x)
        end
        if self._thumb.ClearAllPoints then
            self._thumb:ClearAllPoints()
        end
        self._thumb:SetPoint("CENTER", self, "LEFT", x, 0)
    end
    function bar:SetValue(v, silent)
        if type(v) ~= "number" then
            return
        end
        if v < self._lo then
            v = self._lo
        elseif v > self._hi then
            v = self._hi
        end
        self._value = v
        self:Repaint()
        if not silent and self.OnValueChanged then
            self:OnValueChanged(v)
        end
    end
    function bar:GetValue()
        return self._value
    end
    local function applyFromCursor()
        local left = Plain(bar:GetLeft())
        local width = Plain(bar:GetWidth()) or 120
        local scale = 1
        if bar.GetEffectiveScale then
            local ok, s = pcall(bar.GetEffectiveScale, bar)
            s = Plain(s)
            if ok and type(s) == "number" and s > 0 then
                scale = s
            end
        end
        if type(_G.GetCursorPosition) ~= "function" or type(left) ~= "number" or width <= 0 then
            return
        end
        local ok, cx = pcall(_G.GetCursorPosition)
        cx = Plain(ok and cx or nil)
        if type(cx) ~= "number" then
            return
        end
        local t = (cx / scale - left) / width
        if t < 0 then t = 0 end
        if t > 1 then t = 1 end
        bar:SetValue(bar._lo + t * (bar._hi - bar._lo))
    end
    local function stopDrag()
        bar._dragging = false
        bar:SetScript("OnUpdate", nil)
    end
    local function startDrag()
        bar._dragging = true
        bar:SetScript("OnUpdate", function()
            if not bar._dragging then
                return
            end
            if type(_G.IsMouseButtonDown) == "function" and not _G.IsMouseButtonDown("LeftButton") then
                stopDrag()
                return
            end
            applyFromCursor()
        end)
        applyFromCursor()
    end
    bar:SetScript("OnMouseDown", startDrag)
    bar:SetScript("OnMouseUp", stopDrag)
    bar:SetScript("OnHide", stopDrag)
    thumb:SetScript("OnMouseDown", startDrag)
    thumb:SetScript("OnMouseUp", stopDrag)
    bar.StopDrag = stopDrag
    return bar
end

local function StopMiningSliderDrags()
    local sliders = { UI.miniAlphaSlider, UI.scaleSlider, UI.alphaSlider }
    for i = 1, #sliders do
        local s = sliders[i]
        if s and s.StopDrag then
            s.StopDrag()
        end
    end
end

-- Checkbox drawn with textures: the fill marks the checked state so the
-- mark does not depend on a font glyph (ForeverMining 0.1.4).
local function MakeCheckbox(parent, key)
    local row = _G.CreateFrame("Button", nil, parent)
    row:SetSize(140, UI.CHECK_H)
    row:EnableMouse(true)
    local box = row:CreateTexture(nil, "ARTWORK")
    box:SetSize(13, 13)
    box:SetPoint("LEFT", row, "LEFT", 0, 0)
    Paint(box, { 0.08, 0.09, 0.07, 1 })
    local edge = row:CreateTexture(nil, "OVERLAY")
    edge:SetSize(13, 13)
    edge:SetPoint("LEFT", row, "LEFT", 0, 0)
    Paint(edge, COLORS.edge)
    local inner = row:CreateTexture(nil, "OVERLAY")
    inner:SetSize(7, 7)
    inner:SetPoint("CENTER", box, "CENTER", 0, 0)
    Paint(inner, COLORS.gold)
    inner:Hide()
    local fs = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    fs:SetPoint("LEFT", box, "RIGHT", 8, 0)
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then
        fs:SetWordWrap(false)
    end
    fs:SetText(CHECK_LABELS[key])
    fs:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3])
    row.text = fs
    row._checked = false
    row._inner, row._edge, row._box = inner, edge, box
    function row:SetChecked(v, silent)
        local on = v and true or false
        self._checked = on
        if on then
            Paint(self._edge, COLORS.gold)
            self._inner:Show()
        else
            Paint(self._edge, COLORS.edge)
            self._inner:Hide()
        end
        if not silent and self.OnValueChanged then
            self:OnValueChanged(on)
        end
    end
    function row:GetChecked()
        return self._checked == true
    end
    row:SetScript("OnClick", function(self)
        self:SetChecked(not self._checked)
    end)
    row:SetScript("OnEnter", function(self)
        Tip(self, CHECK_LABELS[key], CHECK_TIPS[key])
    end)
    row:SetScript("OnLeave", HideTip)
    return row
end

local function bindCheck(check, getter, setter)
    check.OnValueChanged = function(_, on)
        if setter then
            setter(on)
        end
    end
    check._getter = getter
    return check
end

CB = function(name, ...)
    local fn = callbacks[name]
    if type(fn) == "function" then
        return fn(...)
    end
end

local function Place(f, r)
    if not f or not r then
        return
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", panel, "TOPLEFT", r.x, -r.y)
    f:SetWidth(r.w)
    f:SetHeight(r.h)
end

local function setPage(p)
    if p ~= "ore" and p ~= "zone" and p ~= "options" then
        p = "ore"
    end
    page = p
    if type(api.getMiningDB) == "function" then
        local db = api.getMiningDB()
        if type(db) == "table" then
            db.tabPage = p
        end
    end
    UI.Layout()
end
UI.SetPage = setPage
function UI.Page()
    return page
end

local function BuildPanel()
    if built and panel then
        return panel
    end
    local parent = (type(api.win) == "table" and api.win) or _G.UIParent
    panel = _G.CreateFrame("Frame", PANEL_NAME, parent)
    panel:Hide()
    panel:EnableMouse(true)
    local bg = panel:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(panel)
    Paint(bg, { 0.05, 0.06, 0.05, 0.85 })
    if parent == _G.UIParent then
        -- Standalone use (kit sims): a fixed size so the plan has room.
        panel:SetSize(560, 600)
        panel:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 0)
    end
    measureFS = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    measureFS:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
    measureFS:SetAlpha(0)
    if measureFS.SetWordWrap then measureFS:SetWordWrap(false) end -- 0.3.48: a ruler measures one line
    measureFS:Hide()

    for i = 1, #UI.PAGES do
        local key = UI.PAGES[i]
        local b = MakeButton(panel, UI.PAGE_LABELS[key], true)
        b._page = key
        b:SetScript("OnClick", function(self)
            setPage(self._page)
        end)
        W.tabs[i] = b
    end
    UI.tabBtns = W.tabs
    local build = MakeButton(panel, UI.ACTION_LABELS[1], true)
    Paint(build.bg, { 0.22, 0.28, 0.14, 1 })
    build:SetScript("OnClick", function()
        CB("OnBuild", "button")
    end)
    build:SetScript("OnEnter", function(self)
        Tip(self, "Build route", "Rebuild the loop for the picked ore and zone.")
    end)
    build:SetScript("OnLeave", HideTip)
    local showMap = MakeButton(panel, UI.ACTION_LABELS[2], true)
    Paint(showMap.bg, { 0.18, 0.22, 0.3, 1 })
    showMap:SetScript("OnClick", function()
        CB("OnShowOnMap")
    end)
    showMap:SetScript("OnEnter", function(self)
        Tip(self, "Show on map", "Open the route's zone on the Notes map.")
    end)
    showMap:SetScript("OnLeave", HideTip)
    W.actions = { build, showMap }
    UI.buildBtn = build
    UI.showMapBtn = showMap

    local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hint:SetJustifyH("LEFT")
    hint:SetJustifyV("TOP")
    if hint.SetWordWrap then hint:SetWordWrap(true) end -- 0.3.48: wraps in its planned box
    hint:SetTextColor(COLORS.dim[1], COLORS.dim[2], COLORS.dim[3])
    W.hint = hint
    UI.zoneHint = hint

    local current = MakeButton(panel, UI.BACK_ORES, true)
    current:SetHeight(22)
    current:SetScript("OnClick", function()
        if page == "ore" or page == "zone" then
            -- back to the whole list: drop that list's old search text
            views[page] = "list"
            filters[page .. "_list"] = ""
            offsets[page .. "_list"] = 0
            UI.Layout()
        end
    end)
    local curNote = current:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    curNote:SetPoint("RIGHT", current, "RIGHT", -6, 0)
    curNote:SetJustifyH("RIGHT")
    curNote:SetTextColor(COLORS.dim[1], COLORS.dim[2], COLORS.dim[3])
    current.note = curNote
    W.current = current
    UI.currentBtn = current
    UI.backBtn = current

    -- Search box: SetAutoFocus(false); focus only when clicked (lesson 19);
    -- Escape and Enter clear focus. Filters the list in view by name.
    local search = _G.CreateFrame("EditBox", nil, panel)
    search:SetAutoFocus(false)
    search:SetFontObject("GameFontHighlightSmall")
    if search.SetTextInsets then
        search:SetTextInsets(6, 6, 0, 0)
    end
    search:SetMaxLetters(40)
    search:EnableMouse(true)
    local sbg = search:CreateTexture(nil, "BACKGROUND")
    sbg:SetAllPoints(search)
    Paint(sbg, { 0.02, 0.02, 0.02, 1 })
    local ph = search:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    ph:SetPoint("LEFT", search, "LEFT", 6, 0)
    ph:SetJustifyH("LEFT")
    ph:SetTextColor(COLORS.dim[1], COLORS.dim[2], COLORS.dim[3])
    search.placeholder = ph
    local function syncPlaceholder(self)
        local t = self:GetText() or ""
        local focused = self.HasFocus and self:HasFocus()
        ph:SetText(UI.SEARCH_HINT[ViewKey() or "ore_list"] or "Search")
        ph:SetShown(t == "" and not focused)
    end
    search.SyncPlaceholder = syncPlaceholder
    search:SetScript("OnEscapePressed", function(self)
        self:ClearFocus()
    end)
    search:SetScript("OnEnterPressed", function(self)
        self:ClearFocus()
    end)
    search:SetScript("OnEditFocusGained", syncPlaceholder)
    search:SetScript("OnEditFocusLost", syncPlaceholder)
    search:SetScript("OnTextChanged", function(self)
        local key = ViewKey()
        if key then
            local t = self:GetText() or ""
            if filters[key] ~= t then
                filters[key] = t
                offsets[key] = 0
            end
            UI.PaintLists()
        end
        syncPlaceholder(self)
    end)
    W.search = search
    UI.searchBox = search

    local facLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    facLabel:SetJustifyH("LEFT")
    facLabel:SetJustifyV("MIDDLE")
    facLabel:SetTextColor(COLORS.dim[1], COLORS.dim[2], COLORS.dim[3])
    facLabel:SetText(UI.FACTION_LABEL)
    W.factionLabel = facLabel
    UI.factionLabel = facLabel
    W.faction = {}
    for i = 1, #UI.FACTION_MODES do
        local m = UI.FACTION_MODES[i]
        local b = MakeButton(panel, m.label, true)
        b:SetHeight(22)
        b._key = m.key
        b._tip = m.tip
        b:SetScript("OnClick", function(self)
            CB("SetGuideFaction", self._key)
        end)
        b:SetScript("OnEnter", function(self)
            Tip(self, "Faction: " .. (self.text:GetText() or ""), self._tip)
        end)
        b:SetScript("OnLeave", HideTip)
        W.faction[i] = b
    end
    UI.factionBtns = W.faction

    local hyjalLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    hyjalLabel:SetJustifyH("LEFT")
    hyjalLabel:SetJustifyV("MIDDLE")
    hyjalLabel:SetTextColor(COLORS.dim[1], COLORS.dim[2], COLORS.dim[3])
    hyjalLabel:SetText(UI.HYJAL_LABEL)
    W.hyjalLabel = hyjalLabel
    UI.hyjalLabel = hyjalLabel
    W.hyjal = {}
    for i = 1, #UI.HYJAL_PRESETS do
        local m = UI.HYJAL_PRESETS[i]
        local b = MakeButton(panel, m.label, true)
        b:SetHeight(22)
        b._key = m.key
        b._tip = m.tip
        b:SetScript("OnClick", function(self)
            CB("SetHyjalPreset", self._key)
        end)
        b:SetScript("OnEnter", function(self)
            Tip(self, self.text:GetText() or "Hyjal route", self._tip)
        end)
        b:SetScript("OnLeave", HideTip)
        W.hyjal[i] = b
    end
    UI.hyjalBtns = W.hyjal

    local prev = MakeButton(panel, "Earlier", true)
    prev:SetScript("OnClick", function()
        local key = ViewKey()
        if key then
            offsets[key] = math.max(0, (offsets[key] or 0) - (W.rowCount or 1))
        end
        UI.PaintLists()
    end)
    local nxt = MakeButton(panel, "More", true)
    nxt:SetScript("OnClick", function()
        local n = W.rowCount or 1
        local key = ViewKey()
        if key and (offsets[key] or 0) + n < #VisibleList(key) then
            offsets[key] = (offsets[key] or 0) + n
        end
        UI.PaintLists()
    end)
    W.prev, W.next = prev, nxt
    UI.orePrev, UI.oreNext = prev, nxt
    UI.zonePrev, UI.zoneNext = prev, nxt

    local status = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    status:SetJustifyH("LEFT")
    status:SetJustifyV("TOP")
    if status.SetWordWrap then status:SetWordWrap(true) end -- 0.3.48: wraps in its planned box
    status:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3])
    W.status = status

    optionChecks.route = bindCheck(MakeCheckbox(panel, "route"), function()
        return CB("RouteOn") ~= false
    end, function(on)
        CB("SetRouteOn", on)
    end)
    optionChecks.minimap = bindCheck(MakeCheckbox(panel, "minimap"), function()
        return CB("ShowMinimapLines") ~= false
    end, function(on)
        CB("SetShowMinimapLines", on)
    end)
    optionChecks.world = bindCheck(MakeCheckbox(panel, "world"), function()
        return CB("ShowWorldMapLines") ~= false
    end, function(on)
        CB("SetShowWorldMapLines", on)
    end)
    optionChecks.arrow = bindCheck(MakeCheckbox(panel, "arrow"), function()
        return CB("ShowArrow") ~= false
    end, function(on)
        CB("SetShowArrow", on)
    end)
    optionChecks.arrowText = bindCheck(MakeCheckbox(panel, "arrowText"), function()
        return CB("ArrowShowText") ~= false
    end, function(on)
        CB("SetArrowShowText", on)
    end)
    optionChecks.lock = bindCheck(MakeCheckbox(panel, "lock"), function()
        return CB("ArrowLocked") == true
    end, function(on)
        CB("SetArrowLocked", on)
    end)

    local miniAlphaLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    miniAlphaLabel:SetJustifyH("LEFT")
    miniAlphaLabel:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3])
    miniAlphaLabel:SetText("Minimap route opacity 60%")
    local miniAlphaSlider = MakeSlider(panel, 0.1, 1.0)
    miniAlphaSlider.OnValueChanged = function(_, v)
        CB("SetMinimapAlpha", v)
    end
    miniAlphaSlider:SetScript("OnEnter", function(self)
        Tip(self, "Minimap route opacity",
            "Opacity of the minimap route lines and hollow node outlines. 1 is solid.")
    end)
    miniAlphaSlider:SetScript("OnLeave", HideTip)
    local optDir = MakeButton(panel, "Direction: Clockwise (default)", true)
    optDir:SetScript("OnClick", function()
        CB("ToggleRouteDirection")
    end)
    optDir:SetScript("OnEnter", function(self)
        if CB("IsRoadRoute") then
            Tip(self, "Road count",
                "Node numbers stay the same. Up runs 1, 2, 3. Down runs 3, 2, 1.")
        else
            Tip(self, "Route direction",
                "Clockwise or Counterclockwise. The arrow, next/prev, and stop numbers follow this.")
        end
    end)
    optDir:SetScript("OnLeave", HideTip)
    UI.miniAlphaSlider, UI.miniAlphaLabel = miniAlphaSlider, miniAlphaLabel
    UI.optDirBtn = optDir

    local scaleLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    scaleLabel:SetJustifyH("LEFT")
    scaleLabel:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3])
    scaleLabel:SetText("Scale 100%")
    local scaleSlider = MakeSlider(panel, 50, 200)
    scaleSlider.OnValueChanged = function(_, v)
        CB("SetArrowScale", v)
    end
    local alphaLabel = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    alphaLabel:SetJustifyH("LEFT")
    alphaLabel:SetTextColor(COLORS.text[1], COLORS.text[2], COLORS.text[3])
    -- "Alpha", not the Greek letter (font cmap unconfirmed, ForeverMining 0.1.4).
    alphaLabel:SetText("Alpha 100%")
    local alphaSlider = MakeSlider(panel, 10, 100)
    alphaSlider.OnValueChanged = function(_, v)
        CB("SetArrowAlpha", v)
    end
    UI.scaleSlider, UI.alphaSlider = scaleSlider, alphaSlider
    UI.scaleLabel, UI.alphaLabel = scaleLabel, alphaLabel
    UI.optionChecks = optionChecks
    UI.panel = panel
    panel:SetScript("OnHide", function()
        StopMiningSliderDrags()
        local box = W.search
        if box and box.HasFocus and box:HasFocus() then box:ClearFocus() end
    end)
    built = true
    UI.PaintOptions()
    return panel
end

local function hideAll()
    for _, list in ipairs({ W.rows }) do
        for i = 1, #list do
            list[i]:Hide()
        end
    end
    W.current:Hide()
    W.search:Hide()
    if W.factionLabel then
        W.factionLabel:Hide()
    end
    if W.faction then
        for i = 1, #W.faction do
            W.faction[i]:Hide()
        end
    end
    if W.hyjalLabel then
        W.hyjalLabel:Hide()
    end
    if W.hyjal then
        for i = 1, #W.hyjal do
            W.hyjal[i]:Hide()
        end
    end
    W.hint:Hide()
    W.prev:Hide()
    W.next:Hide()
    W.status:Hide()
    for _, c in pairs(optionChecks) do
        c:Hide()
    end
    UI.scaleSlider:Hide()
    UI.alphaSlider:Hide()
    UI.scaleLabel:Hide()
    UI.alphaLabel:Hide()
    if UI.miniAlphaSlider then
        UI.miniAlphaSlider:Hide()
    end
    if UI.miniAlphaLabel then
        UI.miniAlphaLabel:Hide()
    end
    if UI.optDirBtn then
        UI.optDirBtn:Hide()
    end
end

function UI.PaintHyjal()
    if not W.hyjal then
        return
    end
    local mode = CB("HyjalPreset") or "full"
    for i = 1, #W.hyjal do
        local b = W.hyjal[i]
        if b._key == mode then
            Paint(b.bg, { 0.42, 0.36, 0.12, 1 })
            b.text:SetTextColor(1, 1, 1)
        else
            Paint(b.bg, { 0.16, 0.15, 0.08, 1 })
            b.text:SetTextColor(1, 0.82, 0)
        end
    end
end

function UI.PaintFaction()
    if not W.faction then
        return
    end
    local mode = CB("GuideFaction") or "auto"
    for i = 1, #W.faction do
        local b = W.faction[i]
        if b._key == mode then
            Paint(b.bg, { 0.42, 0.36, 0.12, 1 })
            b.text:SetTextColor(1, 1, 1)
        else
            Paint(b.bg, { 0.16, 0.15, 0.08, 1 })
            b.text:SetTextColor(1, 0.82, 0)
        end
    end
end

-- Lay out the panel from TabPlan using the panel's current size.
function UI.Layout()
    if not built or not panel then
        return nil
    end
    local w = Plain(panel:GetWidth()) or 0
    local h = Plain(panel:GetHeight()) or 0
    local hintText
    if (page == "ore" or page == "zone") and views[page] == "detail" then
        if page == "ore" then
            local ore = CB("SelectedOreName")
            hintText = ore and (ore .. ": Wowhead and Icy Veins picks first, then most veins/hr (estimate).") or nil
        else
            local _, zname = CB("ActiveZoneInfo")
            hintText = zname and (zname .. ": ores, most veins/hr first. Click [ ] to link ores.") or nil
        end
    end
    local zoneId = CB("ActiveZoneInfo")
    local plan = UI.TabPlan(w, h, {
        page = page,
        view = (page == "ore" or page == "zone") and views[page] or nil,
        hint = hintText,
        status = statusText,
        measure = Measure,
        checkLabels = checkLabels(),
        hyjal = (function()
            local show = CB("ShowHyjalPreset")
            if show ~= nil then
                return show == true
            end
            local L = ns.MiningLogic
            return L and L.WantsHyjalRoad and L.WantsHyjalRoad(zoneId, CB("SelectedOreIds"), nil) == true
        end)(),
    })
    UI.lastPlan = plan
    for i = 1, #W.tabs do
        local b, r = W.tabs[i], plan.tabs[i]
        Place(b, r)
        if b._page == page then
            Paint(b.bg, { 0.42, 0.36, 0.12, 1 })
            b.text:SetTextColor(1, 1, 1)
        else
            Paint(b.bg, { 0.16, 0.15, 0.08, 1 })
            b.text:SetTextColor(1, 0.82, 0)
        end
        b:Show()
    end
    for i = 1, #W.actions do
        Place(W.actions[i], plan.actions[i])
        W.actions[i]:Show()
    end
    hideAll()
    if page == "ore" or page == "zone" then
        if plan.current then
            Place(W.current, plan.current)
            W.current.text:SetText(plan.current.label or "")
            W.current:Show()
        end
        if plan.search then
            Place(W.search, plan.search)
            local want = filters[ViewKey()] or ""
            if W.search:GetText() ~= want then
                W.search:SetText(want)
            end
            W.search:Show()
            W.search.SyncPlaceholder(W.search)
        end
        if plan.factionLabel and W.factionLabel then
            W.factionLabel:ClearAllPoints()
            W.factionLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", plan.factionLabel.x, -plan.factionLabel.y)
            W.factionLabel:SetWidth(plan.factionLabel.w)
            W.factionLabel:SetHeight(plan.factionLabel.h)
            W.factionLabel:SetText(plan.factionLabel.label or UI.FACTION_LABEL)
            if (plan.factionLabel.w or 0) <= 0 or (plan.factionLabel.h or 0) <= 0 then
                W.factionLabel:Hide()
            else
                W.factionLabel:Show()
            end
        end
        if plan.faction then
            for i = 1, #W.faction do
                local b, r = W.faction[i], plan.faction[i]
                if r then
                    Place(b, r)
                    b:Show()
                else
                    b:Hide()
                end
            end
            UI.PaintFaction()
        end
        if plan.hyjalLabel and W.hyjalLabel then
            W.hyjalLabel:ClearAllPoints()
            W.hyjalLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", plan.hyjalLabel.x, -plan.hyjalLabel.y)
            W.hyjalLabel:SetWidth(plan.hyjalLabel.w)
            W.hyjalLabel:SetHeight(plan.hyjalLabel.h)
            W.hyjalLabel:SetText(plan.hyjalLabel.label or UI.HYJAL_LABEL)
            W.hyjalLabel:Show()
        end
        if plan.hyjal and W.hyjal then
            for i = 1, #W.hyjal do
                local b, r = W.hyjal[i], plan.hyjal[i]
                if r then
                    Place(b, r)
                    b:Show()
                else
                    b:Hide()
                end
            end
            UI.PaintHyjal()
        end
        W.hint:ClearAllPoints()
        W.hint:SetPoint("TOPLEFT", panel, "TOPLEFT", plan.hint.x, -plan.hint.y)
        W.hint:SetWidth(plan.hint.w)
        W.hint:SetHeight(plan.hint.h)
        W.hint:SetText(plan.hint.text)
        W.hint:Show()
        for i = 1, plan.rowCount do
            local b = W.rows[i]
            if not b then
                b = MakeRow(panel)
                b:SetScript("OnClick", function(self)
                    if not self._id then
                        return
                    end
                    local key = ViewKey()
                    if key == "ore_list" then
                        -- pick the ore, then show its zones ranked best first
                        CB("OnPickOre", self._id, self._name)
                        views.ore = "detail"
                        offsets.ore_detail = 0
                        UI.Layout()
                    elseif key == "ore_detail" then
                        if self._noData then
                            -- recommended by a guide, but nothing to route
                            CB("OnRecommendedNoData", self._id, self._name)
                        else
                            CB("OnPickZone", self._id, self._name)
                        end
                    elseif key == "zone_list" then
                        -- your own zone follows you (no fixed zone)
                        CB("OnPickZone", (not self._current) and self._id or nil, self._name)
                        views.zone = "detail"
                        offsets.zone_detail = 0
                        UI.Layout()
                    elseif key == "zone_detail" then
                        CB("OnPickOre", self._id, self._name)
                    end
                end)
                W.rows[i] = b
            end
            Place(b, plan.rows[i])
        end
        W.rowCount = plan.rowCount
        Place(W.prev, plan.prev)
        Place(W.next, plan.next)
        local zonesListed = (ViewKey() == "ore_detail" or ViewKey() == "zone_list")
        W.prev.text:SetText(zonesListed and "Earlier zones" or "Earlier ores")
        W.next.text:SetText(zonesListed and "More zones" or "More ores")
        W.status:ClearAllPoints()
        W.status:SetPoint("TOPLEFT", panel, "TOPLEFT", plan.status.x, -plan.status.y)
        W.status:SetWidth(plan.status.w)
        W.status:SetHeight(plan.status.h)
        W.status:SetText(statusText)
        W.status:Show()
        UI.PaintLists()
    else
        for i = 1, #CHECK_ORDER do
            local c = optionChecks[CHECK_ORDER[i]]
            Place(c, plan.checks[i])
            c:Show()
        end
        if plan.miniAlphaLabel and UI.miniAlphaLabel then
            UI.miniAlphaLabel:ClearAllPoints()
            UI.miniAlphaLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", plan.miniAlphaLabel.x, -plan.miniAlphaLabel.y)
            UI.miniAlphaLabel:SetWidth(plan.miniAlphaLabel.w)
            UI.miniAlphaLabel:SetHeight(plan.miniAlphaLabel.h)
            UI.miniAlphaLabel:Show()
        end
        if plan.miniAlpha and UI.miniAlphaSlider then
            Place(UI.miniAlphaSlider, plan.miniAlpha)
            UI.miniAlphaSlider:Show()
        end
        if plan.dir and UI.optDirBtn then
            Place(UI.optDirBtn, plan.dir)
            UI.optDirBtn:Show()
        end
        UI.scaleLabel:ClearAllPoints()
        UI.scaleLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", plan.scaleLabel.x, -plan.scaleLabel.y)
        UI.scaleLabel:SetWidth(plan.scaleLabel.w)
        UI.scaleLabel:SetHeight(plan.scaleLabel.h)
        UI.scaleLabel:Show()
        Place(UI.scaleSlider, plan.scale)
        UI.scaleSlider:Show()
        UI.alphaLabel:ClearAllPoints()
        UI.alphaLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", plan.alphaLabel.x, -plan.alphaLabel.y)
        UI.alphaLabel:SetWidth(plan.alphaLabel.w)
        UI.alphaLabel:SetHeight(plan.alphaLabel.h)
        UI.alphaLabel:Show()
        Place(UI.alphaSlider, plan.alpha)
        UI.alphaSlider:Show()
        if plan.hyjalLabel and W.hyjalLabel then
            W.hyjalLabel:ClearAllPoints()
            W.hyjalLabel:SetPoint("TOPLEFT", panel, "TOPLEFT", plan.hyjalLabel.x, -plan.hyjalLabel.y)
            W.hyjalLabel:SetWidth(plan.hyjalLabel.w)
            W.hyjalLabel:SetHeight(plan.hyjalLabel.h)
            W.hyjalLabel:SetText(plan.hyjalLabel.label or UI.HYJAL_LABEL)
            W.hyjalLabel:Show()
        end
        if plan.hyjal and W.hyjal then
            for i = 1, #W.hyjal do
                local b, r = W.hyjal[i], plan.hyjal[i]
                if r then
                    Place(b, r)
                    b:Show()
                else
                    b:Hide()
                end
            end
            UI.PaintHyjal()
        end
        UI.PaintOptions()
    end
    return plan
end

-- Fit a row: name on the left, short note on the right only when both fit.
-- leftPad leaves room for the ore-link box on ore rows.
local function FillRow(b, label, note, rowW, shortNote, leftPad)
    leftPad = tonumber(leftPad) or 6
    b.text:SetText(label or "")
    local avail = (rowW or 0) - leftPad - 6
    local lw = Measure(label or "")
    if note and note ~= "" and shortNote and lw + 8 + Measure(note) > avail then
        note = shortNote
    end
    if note and note ~= "" and lw + 8 + Measure(note) <= avail then
        b.note:SetText(note)
        b.note:Show()
        b.text:ClearAllPoints()
        b.text:SetPoint("LEFT", b, "LEFT", leftPad, 0)
        b.text:SetPoint("RIGHT", b.note, "LEFT", -8, 0)
    else
        b.note:SetText("")
        b.note:Hide()
        b.text:ClearAllPoints()
        b.text:SetPoint("LEFT", b, "LEFT", leftPad, 0)
        b.text:SetPoint("RIGHT", b, "RIGHT", -6, 0)
    end
end

local function PaintOreLink(b, oreId, show)
    if not b or not b.link then
        return
    end
    if not show then
        b.link:Hide()
        return
    end
    local linked = CB("OreLinked", oreId) == true
    b.link.text:SetText(linked and "[x]" or "[ ]")
    b.link:Show()
end

function UI.PaintLists()
    if not built then
        return
    end
    local selectedOre = CB("SelectedOre")
    local selectedIds = CB("SelectedOreIds") or {}
    local selectedZone = CB("SelectedZone")
    local key = ViewKey()
    local n = W.rowCount or 0
    local list = key and VisibleList(key) or {}
    local offset = key and (offsets[key] or 0) or 0
    if offset >= #list then
        offset = 0
        if key then
            offsets[key] = 0
        end
    end
    local Logic = ns.MiningLogic
    local _, activeZoneName = CB("ActiveZoneInfo")
    local oreName = CB("SelectedOreName")
    for i = 1, #W.rows do
        local b = W.rows[i]
        local item = (i <= n) and list[offset + i] or nil
        if item and key then
            b._id, b._name, b._current = item.id, item.name, item.current and true or false
            b._noData = nil
            local rowW = (UI.lastPlan and UI.lastPlan.rows and UI.lastPlan.rows[i] and UI.lastPlan.rows[i].w) or 200
            if key == "ore_list" then
                local label = item.name or "Unknown ore"
                if Logic and Logic.FormatOreName then
                    label = Logic.FormatOreName(label, item.skill)
                end
                local zones = Logic and Logic.OreZoneList and Logic.OreZoneList(item.name) or {}
                local note = (#zones == 1) and "1 zone" or ((#zones > 1) and (tostring(#zones) .. " zones") or nil)
                FillRow(b, label, note, rowW, nil, 26)
                PaintOreLink(b, item.id, true)
                b._tipTitle = item.name or "Ore"
                b._tip = item.zoneTooltip or item.zoneText
                StyleRow(b, selectedIds[item.id] == true or selectedOre == item.id)
            elseif key == "ore_detail" then
                -- guide picks show their tag (Wowhead / Icy Veins); the rest the estimate
                local note = Logic.GuideNote and Logic.GuideNote(item) or nil
                local short = Logic.GuideNote and Logic.GuideNote(item, true) or nil
                if note and item.est then
                    note = note .. ", " .. Logic.RankNote(item)
                end
                PaintOreLink(b, item.id, false)
                FillRow(b, item.name or "Unknown zone", note or Logic.RankNote(item), rowW, short or
                    Logic.RankNote(item, true))
                b._tipTitle = item.name or "Zone"
                local tip = Logic.EstimateTooltip(item.est, oreName, item.name) or UI.NoEstimateTip(item)
                if item.noData then
                    tip = nil
                end
                local gtip = Logic.GuideTooltip and Logic.GuideTooltip(item, oreName) or nil
                b._tip = (gtip and tip) and (gtip .. "\n" .. tip) or gtip or tip
                b._noData = item.noData and true or false
                StyleRow(b, selectedZone == item.id)
                if item.noData then
                    b.text:SetTextColor(0.6, 0.6, 0.6)
                end
            elseif key == "zone_list" then
                local note = item.current and "your zone" or ((item.ores or 0) == 1 and "1 ore" or (tostring(item.ores
                    or 0) .. " ores"))
                PaintOreLink(b, item.id, false)
                FillRow(b, item.name or "Unknown zone", note, rowW)
                b._tipTitle = item.name or "Zone"
                b._tip = item.current and "The zone you are in. The route follows you when you change zones."
                    or "Click to see the ores here, best estimate first."
                if item.current then
                    StyleRow(b, selectedZone == nil or selectedZone == item.id)
                else
                    StyleRow(b, selectedZone == item.id)
                end
            else
                local label = item.name or "Unknown ore"
                if Logic and Logic.FormatOreName then
                    label = Logic.FormatOreName(label, item.skill)
                end
                FillRow(b, label, Logic.RankNote(item), rowW, Logic.RankNote(item, true), 26)
                PaintOreLink(b, item.id, true)
                b._tipTitle = item.name or "Ore"
                b._tip = Logic.EstimateTooltip(item.est, item.name, activeZoneName) or UI.NoEstimateTip(item)
                if Logic.GuideTooltip then
                    b._tip = Logic.GuideTooltip(item, item.name) .. "\n" .. (b._tip or "")
                end
                StyleRow(b, selectedIds[item.id] == true or selectedOre == item.id)
            end
            b:Show()
        else
            b._id, b._name, b._tip, b._tipTitle, b._current, b._noData = nil, nil, nil, nil, nil, nil
            if b.link then
                b.link:Hide()
            end
            b:Hide()
        end
    end
    if key then
        W.prev:SetShown(offset > 0)
        W.next:SetShown(offset + n < #list)
    end
end

-- Tooltip for a row with no veins/hr estimate (says why; never guesses).
function UI.NoEstimateTip(item)
    if type(item) ~= "table" then
        return nil
    end
    if (item.count or 0) > 0 then
        return tostring(item.count) .. " node(s) recorded by GatherMate2. No estimate: Notes ranks only zones "
            .. "with vein locations confirmed by two Forever sources."
    end
    if item.hasCoords then
        return "Route data from one source only, so no veins/hr estimate. Ranked below the estimated zones."
    end
    return "Zones only: no confirmed vein locations here yet, so no route and no estimate."
end

function UI.SetZoneLists(zones, ores)
    allZoneList = zones or {}
    zoneOreList = ores or {}
    if built then
        UI.PaintLists()
    end
end

-- Kit / harness access to the list in view and the view state.
function UI.View(p)
    return views[p or page]
end
function UI.SetView(p, v)
    if (p == "ore" or p == "zone") and (v == "list" or v == "detail") then
        views[p] = v
        UI.Layout()
    end
end
function UI.rowButtons()
    return W.rows
end
function UI.VisibleRows()
    local key = ViewKey()
    return key and VisibleList(key) or {}, key
end

function UI.PaintOptions()
    if not built then
        return
    end
    for _, check in pairs(optionChecks) do
        if check and check.SetChecked and check._getter then
            check:SetChecked(check._getter() and true or false, true)
        end
    end
    local scale, alpha = 100, 100
    local v = CB("ArrowScale")
    if type(v) == "number" then
        scale = v
    end
    v = CB("ArrowAlpha")
    if type(v) == "number" then
        alpha = v
    end
    if ns.MiningLogic then
        scale = ns.MiningLogic.ClampArrowScale(scale)
        alpha = ns.MiningLogic.ClampArrowAlpha(alpha)
    end
    UI.scaleSlider:SetValue(scale, true)
    UI.alphaSlider:SetValue(alpha, true)
    UI.scaleLabel:SetText(string.format("Scale %d%%", scale))
    UI.alphaLabel:SetText(string.format("Alpha %d%%", alpha))
    local miniA = 0.6
    v = CB("MinimapAlpha")
    if type(v) == "number" then
        miniA = v
    end
    if ns.MiningLogic and ns.MiningLogic.ClampMinimapAlpha then
        miniA = ns.MiningLogic.ClampMinimapAlpha(miniA)
    end
    if UI.miniAlphaSlider then
        UI.miniAlphaSlider:SetValue(miniA, true)
    end
    if UI.miniAlphaLabel then
        UI.miniAlphaLabel:SetText(string.format("Minimap route opacity %d%%", math.floor(miniA * 100 + 0.5)))
    end
    local dirLabel
    if CB("IsRoadRoute") then
        local count = CB("RoadCount")
        dirLabel = (count == "down") and "Count: Down" or "Count: Up"
    else
        local dir = CB("RouteDirectionEffective")
        if dir ~= "cw" and dir ~= "ccw" then
            dir = CB("RouteDirection")
        end
        if dir ~= "cw" and dir ~= "ccw" then
            dirLabel = "Direction: Not set"
        else
            local name = UI.DIR_LABELS[dir] or "Clockwise"
            if CB("RouteDirectionIsDefault") ~= false then
                dirLabel = "Direction: " .. name .. " (default)"
            else
                dirLabel = "Direction: " .. name
            end
        end
    end
    local dirW = UI.lastPlan and UI.lastPlan.dir and UI.lastPlan.dir.w
    if dirW then
        dirLabel = UI.FitDirectionLabel(dirLabel, dirW, Measure)
    end
    if UI.optDirBtn and UI.optDirBtn.text then
        UI.optDirBtn.text:SetText(dirLabel)
    end
end

function UI.PaintArrowControls()
    UI.PaintOptions()
end

function UI.Bind(cbs)
    callbacks = cbs or {}
end

function UI.Callbacks()
    return callbacks
end

function UI.Ensure()
    return BuildPanel()
end

-- Show / Hide / Toggle open the Notes window on the Mining tab.
function UI.Show()
    if type(api.open) == "function" then
        api.open()
        return
    end
    BuildPanel()
    shown = true
    panel:Show()
    UI.Layout()
    UI.PaintOptions()
end

function UI.Hide()
    if type(api.close) == "function" then
        api.close()
        return
    end
    shown = false
    if panel then
        panel:Hide()
    end
end

function UI.IsShown()
    if type(api.isOpen) == "function" then
        return api.isOpen() and true or false
    end
    return (panel and panel:IsShown()) and true or false
end

function UI.Toggle()
    if UI.IsShown() then
        UI.Hide()
    else
        UI.Show()
    end
end

function UI.SetLists(ores, zones)
    oreList = ores or {}
    zoneList = zones or {}
    UI.PaintLists()
end

function UI.SetStatus(text)
    statusText = text or ""
    if built and shown then
        UI.Layout()
    end
end

function UI.StatusText()
    return statusText
end

function UI.FrameName()
    return PANEL_NAME
end

-- ------------------------------------------------------------ Notes tab
-- Built from Core.lua buildWindow (fixed tab, never in db.tabs).
function ns.Mining_Build(win, pnApi)
    api = pnApi or {}
    api.win = win
    if type(api.getMiningDB) == "function" then
        local db = api.getMiningDB()
        if type(db) == "table" and (db.tabPage == "ore" or db.tabPage == "zone" or db.tabPage == "options") then
            page = db.tabPage
        end
    end
    BuildPanel()
    return panel
end

function ns.Mining_IsShown()
    return shown == true
end

function ns.Mining_SetShown(want)
    want = want == true
    if want == shown then
        if want and api.layout then
            api.layout()
        end
        return
    end
    shown = want
    if want then
        if ns.Views_HideOthers then ns.Views_HideOthers("Mining") end -- 0.3.48: one place (Logic.lua)
        BuildPanel()
        panel:Show()
        if type(callbacks.OnWindowShown) == "function" then
            callbacks.OnWindowShown()
        end
    else
        if panel then
            panel:Hide()
        end
        HideTip()
    end
    if api.onShownChanged then
        api.onShownChanged(shown)
    end
    if api.layout then
        api.layout()
    end
end

-- Core.lua layoutTabs calls this with the content top (below tabs and the
-- kill bar). The panel fills the notes column; the map keeps the right side.
function ns.Mining_Layout(top)
    if not panel or not api.win then
        return
    end
    if not shown then
        panel:Hide()
        return
    end
    if type(top) == "number" then
        W.lastTop = top
    end
    top = W.lastTop or top or 78
    local right = 10
    if ns.Map_IsVisible and ns.Map_IsVisible() and ns.Map_ReservedWidth then
        right = (ns.Map_ReservedWidth() or 0) + 16
    end
    panel:ClearAllPoints()
    panel:SetPoint("TOPLEFT", api.win, "TOPLEFT", 10, -(top + 4))
    panel:SetPoint("BOTTOMRIGHT", api.win, "BOTTOMRIGHT", -right, 42)
    panel:Show()
    UI.Layout()
end
