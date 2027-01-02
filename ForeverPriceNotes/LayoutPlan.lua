-- ForeverPriceNotes 0.3.26: pure layout planner (no WoW APIs).
-- Quests_Layout, Kill header wrap, Map fit, and the layout QC check all use
-- these numbers so a pass/fail is computed from the same plan the UI applies.
local _, ns = ...

ns.WINDOW_MIN_W = 480
ns.WINDOW_MIN_H = 380
ns.WINDOW_DEFAULT_W = 720
ns.WINDOW_DEFAULT_H = 440
ns.WINDOW_MAX_W = 1400
ns.WINDOW_MAX_H = 900

ns.LIST_SHARE_MIN = 0.28
ns.LIST_SHARE_MAX = 0.62
ns.LIST_SHARE_DEFAULT = 0.40

ns.LAYOUT_TITLE_H = 24
ns.LAYOUT_TAB_ROW_H = 22
ns.LAYOUT_GOLD_LINE_H = 18
ns.LAYOUT_CALC_BTN_W = 52
ns.LAYOUT_CALC_BTN_H = 18
ns.LAYOUT_BIS_BTN_W = 40
ns.LAYOUT_MAP_BTN_W = 76 -- 0.3.49: "Map: On" / "Map: Off" (was 48 for "Map" / "Notes")
ns.LAYOUT_SHARE_BTN_W = 50 -- 0.3.35 Share (notes view only)
ns.LAYOUT_CHAT_BTN_W = 44 -- 0.17.0 Chat (copy chat, notes view only)
ns.LAYOUT_CALC_W = 360
ns.LAYOUT_FOOTER_H = 42
ns.LAYOUT_GRIP = 18
ns.LAYOUT_SPLITTER = 6
ns.LAYOUT_FILTER_H = 18
ns.LAYOUT_FILTER_GAP = 4
ns.LAYOUT_SEARCH_H = 22

-- Forever UIPanelScrollBarTemplate (SecureScrollTemplates.xml, measured
-- in the 1.60.1 UI source): the track is 16 px wide; ScrollUpButton and
-- ScrollDownButton are 18x16 and sit *outside* the track (up is BOTTOM
-- to the track's TOP; down is TOP to the track's BOTTOM). The thumb is
-- 18x24. A reserved gutter keeps those parts off content and neighbors.
ns.LAYOUT_SCROLL_TRACK_W = 16
ns.LAYOUT_SCROLL_BTN_W = 18
ns.LAYOUT_SCROLL_BTN_H = 16
ns.LAYOUT_SCROLL_GUTTER = 22

-- 0.3.20: reserved strip above the notes scroll for Track mats / Include bank.
-- 0.3.25: also holds Calc mats and the AH prices toggle. Lives in the notes column only
-- so it never covers the map or the scroll bar.
ns.LAYOUT_MAT_TRACK_ROW_H = 22
ns.LAYOUT_MAT_TRACK_BANK_W = 118
ns.LAYOUT_MAT_TRACK_TOGGLE_W = 114
ns.LAYOUT_MAT_TRACK_CALC_W = 84
ns.LAYOUT_MAT_TRACK_AH_W = 96
ns.LAYOUT_MAT_TRACK_PRICES_W = 84 -- 0.8.0: "Prices: On" / "Prices: Off"

-- Classic 4x3 world-map tile grid (256 px tiles). Used when the client
-- has not yet reported layerWidth / layerHeight. The fitted art rect
-- keeps this aspect and is letterboxed inside the canvas.
ns.LAYOUT_MAP_ART_W = 1024
ns.LAYOUT_MAP_ART_H = 768
ns.LAYOUT_MAP_TITLE_H = 22
ns.LAYOUT_MAP_COORD_H = 24
ns.LAYOUT_MAP_EXPLORER_W = 78
ns.LAYOUT_MAP_RESET_W = 48
ns.LAYOUT_MAP_ADDPIN_W = 58

-- Map coord-bar buttons. Labels shorten on a narrow map so Explorer,
-- Reset, and Add pin never overlap the coordinate box.
function ns.Layout_MapBarPlan(mapW, explorerOn)
  mapW = tonumber(mapW) or 0
  local gap = 4
  local plan = { gap = gap }
  if mapW >= 300 then
    plan.explorerLabel = explorerOn and "Explorer: On" or "Explorer"
    plan.explorerW = explorerOn and 88 or 72
    plan.resetLabel, plan.pinLabel = "Reset", "Add pin"
    plan.resetW, plan.addPinW = 48, 58
  elseif mapW >= 260 then
    plan.explorerLabel = explorerOn and "Explore: On" or "Explore"
    plan.explorerW = explorerOn and 76 or 64
    plan.resetLabel, plan.pinLabel = "Reset", "Add pin"
    plan.resetW, plan.addPinW = 44, 52
  elseif mapW >= 200 then
    plan.explorerLabel = explorerOn and "Expl: On" or "Expl"
    plan.explorerW = explorerOn and 56 or 38
    plan.resetLabel, plan.pinLabel = "Rst", "Pin"
    plan.resetW, plan.addPinW = 36, 36
  else
    plan.explorerLabel = explorerOn and "On" or "Expl"
    plan.explorerW = explorerOn and 30 or 38
    plan.resetLabel, plan.pinLabel = "Rst", "Pin"
    plan.resetW, plan.addPinW = 36, 36
  end
  local reserved = plan.explorerW + plan.resetW + plan.addPinW + gap * 3
  plan.coordW = mapW - reserved
  if plan.coordW < 8 then
    plan.coordW = 8
  end
  return plan
end

-- Estimated label pixel width (GameFontNormalSmall / HighlightSmall ≈ 6 px
-- per character plus a little padding). Used by the QC check and to decide
-- when a list name needs a tooltip.
-- 0.3.41: Quests search hint, longest first; the plan picks the longest
-- one that fits the box (the full text is in the box's tooltip).
ns.QUEST_SEARCH_HINTS = {
  "Search quests, NPCs, objects, items, places",
  "Search quests, NPCs, items, places",
  "Search quests, NPCs, places",
  "Search quests, NPCs",
  "Search",
}
ns.QUEST_PIN_BTN_W = 34
ns.QUEST_CHAIN_ROW_H = 18
ns.QUEST_CHAIN_POOL = 30

function ns.Layout_SearchHint(w)
  for i = 1, #ns.QUEST_SEARCH_HINTS do
    local h = ns.QUEST_SEARCH_HINTS[i]
    if ns.Layout_TextWidth(h, 6) <= (tonumber(w) or 0) - 6 then return h end
  end
  return ns.QUEST_SEARCH_HINTS[#ns.QUEST_SEARCH_HINTS]
end

function ns.Layout_TextWidth(text, pxPerChar)
  if type(text) ~= "string" then return 0 end
  pxPerChar = pxPerChar or 6
  return math.floor(#text * pxPerChar)
end


-- Place a vertical scroll bar in a right-hand gutter *inside* frame so
-- the track and its 18x16 arrow buttons stay in the frame and never
-- cover content rows or neighboring controls.
function ns.Layout_ScrollParts(frame, prefix)
  prefix = prefix or "scroll"
  local g = ns.LAYOUT_SCROLL_GUTTER
  local tw = ns.LAYOUT_SCROLL_TRACK_W
  local bw = ns.LAYOUT_SCROLL_BTN_W
  local bh = ns.LAYOUT_SCROLL_BTN_H
  local fw = tonumber(frame.w) or 0
  local fh = tonumber(frame.h) or 0
  if fw < g + 8 then g = math.max(0, fw - 8) end
  local gutter = { name = prefix .. ":gutter", x = frame.x + fw - g, y = frame.y, w = g, h = fh, role = "scrollgutter" }
  local content = { name = prefix .. ":content", x = frame.x, y = frame.y, w = math.max(1, fw - g), h = fh, role = "scrollcontent" }
  local trackX = gutter.x + math.floor((g - tw) / 2)
  if trackX < gutter.x then trackX = gutter.x end
  local btnX = trackX + math.floor((tw - bw) / 2)
  local tall = fh >= (2 * bh + 4)
  local trackY, trackH
  if tall then
    trackY = frame.y + bh
    trackH = math.max(1, fh - 2 * bh)
  else
    trackY = frame.y + 1
    trackH = math.max(1, fh - 2)
  end
  local track = { name = prefix .. ":track", x = trackX, y = trackY, w = tw, h = trackH, role = "scrollbar" }
  local up, down
  if tall then
    up = { name = prefix .. ":up", x = btnX, y = frame.y, w = bw, h = bh, role = "scrollbtn" }
    down = { name = prefix .. ":down", x = btnX, y = frame.y + fh - bh, w = bw, h = bh, role = "scrollbtn" }
  end
  return content, gutter, track, up, down
end

-- Fit the full map art (not a cropped zoom) inside a canvas, keeping
-- aspect ratio. x/y are offsets inside the canvas.
function ns.Layout_MapFit(canvasW, canvasH, artW, artH)
  canvasW = tonumber(canvasW) or 0
  canvasH = tonumber(canvasH) or 0
  artW = tonumber(artW) or ns.LAYOUT_MAP_ART_W
  artH = tonumber(artH) or ns.LAYOUT_MAP_ART_H
  if artW < 1 then artW = ns.LAYOUT_MAP_ART_W end
  if artH < 1 then artH = ns.LAYOUT_MAP_ART_H end
  local scale = 0
  if canvasW > 0 and canvasH > 0 and artW > 0 and artH > 0 then
    scale = math.min(canvasW / artW, canvasH / artH)
  end
  local w = artW * scale
  local h = artH * scale
  return {
    x = (canvasW - w) / 2,
    y = (canvasH - h) / 2,
    w = w,
    h = h,
    scale = scale,
    artW = artW,
    artH = artH,
  }
end

-- 0.5.0 (Tim, Dec 4 2026 18:42 EST): a draggable divider between the map and the notes /
-- quests column. The split is saved as a share of the window width (map width / window
-- width), so it stays proportional when the window is resized. nil = the default split.
-- Minimum widths (each already proven by the layout sweeps): the map keeps 220 px on the
-- notes view (180 on Quests, the old floors); the left column keeps 250 px on the notes
-- view (note box 214 px, the 480 px-window width) and 288 px on Quests (panel 260 px).
ns.MAP_SPLIT_DIVIDER_W = 6
ns.MAP_SPLIT_MIN_MAP = 220
ns.MAP_SPLIT_MIN_MAP_QUESTS = 180
ns.MAP_SPLIT_MIN_LEFT = 250
ns.MAP_SPLIT_MIN_LEFT_QUESTS = 288
ns.MAP_SPLIT_SHARE_MIN = 0.05
ns.MAP_SPLIT_SHARE_MAX = 0.95

-- A saved share is used only when it is a plain number inside (0.05, 0.95).
function ns.MapSplit_ValidShare(v)
  v = tonumber(v)
  if not v or v ~= v then return nil end
  if v < ns.MAP_SPLIT_SHARE_MIN or v > ns.MAP_SPLIT_SHARE_MAX then return nil end
  return v
end

function ns.MapSplit_Limits(winW, questsShown)
  winW = tonumber(winW) or ns.WINDOW_DEFAULT_W
  local minMap = questsShown and ns.MAP_SPLIT_MIN_MAP_QUESTS or ns.MAP_SPLIT_MIN_MAP
  local minLeft = questsShown and ns.MAP_SPLIT_MIN_LEFT_QUESTS or ns.MAP_SPLIT_MIN_LEFT
  local maxMap = math.floor(winW - minLeft)
  if maxMap < minMap then maxMap = minMap end
  return minMap, maxMap
end

local function defaultMapWidth(winW, questsShown)
  local frac = questsShown and 0.40 or 0.48
  local mapW = math.floor(winW * frac)
  local floorW = questsShown and 180 or 220
  local cap = questsShown and 380 or 420
  if mapW < floorW then mapW = floorW end
  if mapW > cap then mapW = cap end
  -- Leave at least 220 px for the notes / quests column.
  local maxMap = winW - 220
  if maxMap < 140 then maxMap = 140 end
  if mapW > maxMap then mapW = maxMap end
  return mapW
end
ns.MapSplit_DefaultWidth = defaultMapWidth

-- share: the saved split (nil = default). When the caller passes nil, the live split
-- (ns.mapSplitShare, set by MapSplit.lua from SavedVariables) is used.
-- 0.6.0: the fixed tabs (Gear Plan, Settings, Profs, AH, Mining, Quests, Gold sessions) leave noteW px for
-- the note tabs on the first row; under 60 px the note tabs start on the second row (full width).
function ns.Layout_TabRowBase(noteW)
  if (tonumber(noteW) or 0) < 60 then return 1 end
  return 0
end

-- 0.7.0 (mockup 070_5): the fixed tabs (right to left: Gold sessions ... Gear Plan, Tier) chain left from
-- + (offset 34 from the right edge). When they do not all fit (left edge under 8 px), a More... button
-- takes the first place next to + and the tabs that do not fit go into its menu. Kept first: the tab of
-- the view showing, then PvP, then Tier, then Gear Plan, then the rest in chain order.
-- tabs = { { w = width, view = name }, ... }. Returns { overflow, offsets[i] (nil = in More...), moreOffset, used }.
ns.FIXED_TABS_START = 34
ns.FIXED_TABS_LEFT_MIN = 8
function ns.Layout_FixedTabs(winW, tabs, active, moreW)
  winW = tonumber(winW) or ns.WINDOW_DEFAULT_W or 520
  moreW = tonumber(moreW) or 56
  tabs = tabs or {}
  local start, total = ns.FIXED_TABS_START, 0
  for _, t in ipairs(tabs) do total = total + (tonumber(t.w) or 0) + 4 end
  local plan = { tabs = tabs, offsets = {}, overflow = false, used = total }
  local avail = winW - start - ns.FIXED_TABS_LEFT_MIN
  if total <= avail then
    local off = start
    for i, t in ipairs(tabs) do
      plan.offsets[i] = off
      off = off + (tonumber(t.w) or 0) + 4
    end
    return plan
  end
  plan.overflow = true
  plan.moreOffset = start
  local budget = avail - (moreW + 4)
  local keep, used = {}, 0
  local function try(i)
    local w = (tonumber(tabs[i].w) or 0) + 4
    if not keep[i] and used + w <= budget then keep[i] = true; used = used + w end
  end
  if active then
    for i, t in ipairs(tabs) do if t.view == active then try(i) end end
  end
  for _, want in ipairs({ "PvP", "Tier", "GearPlan" }) do
    for i, t in ipairs(tabs) do if t.view == want then try(i) end end
  end
  for i = 1, #tabs do try(i) end
  local off = start + moreW + 4
  for i, t in ipairs(tabs) do
    if keep[i] then
      plan.offsets[i] = off
      off = off + (tonumber(t.w) or 0) + 4
    end
  end
  plan.used = off - start
  return plan
end

function ns.Layout_MapWidth(winW, mapVisible, questsShown, share)
  winW = tonumber(winW) or ns.WINDOW_DEFAULT_W
  if not mapVisible then
    return 0
  end
  if share == nil then share = ns.mapSplitShare end
  share = ns.MapSplit_ValidShare(share)
  if not share then
    return defaultMapWidth(winW, questsShown)
  end
  local minMap, maxMap = ns.MapSplit_Limits(winW, questsShown)
  local mapW = math.floor(winW * share + 0.5)
  if mapW < minMap then mapW = minMap end
  if mapW > maxMap then mapW = maxMap end
  return mapW
end

-- A drag of the divider by dx UI units (right = positive). The map is the right pane, so
-- moving the divider right (toward the map) makes the map smaller and the notes bigger.
-- Returns the new share and the clamped map width.
function ns.MapSplit_FromDrag(winW, questsShown, startMapW, dx)
  winW = tonumber(winW) or ns.WINDOW_DEFAULT_W
  local minMap, maxMap = ns.MapSplit_Limits(winW, questsShown)
  local mapW = math.floor((tonumber(startMapW) or minMap) - (tonumber(dx) or 0) + 0.5)
  if mapW < minMap then mapW = minMap end
  if mapW > maxMap then mapW = maxMap end
  return mapW / winW, mapW
end

-- The divider sits in the 6 px gap between the left column and the map.
function ns.MapSplit_DividerRect(winW, mapW, top, bottom)
  return { x = winW - 10 - mapW - ns.MAP_SPLIT_DIVIDER_W, y = top, w = ns.MAP_SPLIT_DIVIDER_W, h = bottom - top }
end

-- Flow a list of {w=, label=} into rows. Returns rows and the height used.
-- 0.3.42: the Quests-tab reward filter row (ids match Quests.lua).
ns.LAYOUT_REWARD_MIN_BODY = 120
-- 0.9.0 Rep row and summary band.
ns.LAYOUT_REP_ARROW_W = 20
ns.LAYOUT_REP_PICK_W = 260
ns.LAYOUT_REP_OFF_W = 36
ns.LAYOUT_REP_LINE_H = 13
ns.LAYOUT_REP_MIN_BODY = 96
ns.LAYOUT_REP_OWN_MIN_BODY = 140
ns.LAYOUT_REP_INLINE_PICK_W = 150
ns.LAYOUT_CLEAR_W = 52 -- 0.3.47: the Quests "Clear" button
ns.LAYOUT_REWARD_ITEMS = {
  { id = "cat", w = 96, label = "Any reward" },
  { id = "sub", w = 118, label = "Any type" },
  { id = "slot", w = 104, label = "Any slot" },
  { id = "bis", w = 60, label = "BiS: Off" },
  { id = "cls", w = 74, label = "Paladin" },
  { id = "spec", w = 98, label = "Holy" },
}

function ns.Layout_Flow(items, innerW, startX, gap, rowH)
  gap = gap or ns.LAYOUT_FILTER_GAP
  rowH = rowH or (ns.LAYOUT_FILTER_H + 2)
  startX = startX or 0
  local x, y, rows = startX, 0, 1
  local placed = {}
  if innerW < 40 then innerW = 40 end
  for i = 1, #items do
    local it = items[i]
    local bw = it.w or 60
    if x > startX and x + bw > innerW then
      x = startX
      y = y + rowH
      rows = rows + 1
    end
    placed[#placed + 1] = { x = x, y = y, w = bw, h = it.h or ns.LAYOUT_FILTER_H, label = it.label, id = it.id }
    x = x + bw + gap
  end
  return placed, rows, y + rowH
end

-- Kill / gold header packing. Returns {buttons=, height=}.
function ns.Layout_TrackerHeader(barW, state)
  state = state or {}
  local items = {}
  local function add(id, w, label, shown)
    if shown == false then return end
    items[#items + 1] = { id = id, w = w, label = label, h = 18 }
  end
  add("killMaster", 30, "On", true)
  add("killLabel", 80, "Kill tracker", true)
  add("killAdd", 64, "+ Add mob", state.killOn ~= false)
  add("killMini", 136, state.miniOn and "Floating counter: On" or "Floating counter: Off", state.killOn ~= false)
  add("goldBtn", 64, state.goldOn and "Gold: On" or "Gold: Off", true)
  add("goldReset", 44, "Reset", state.goldOn or state.goldHasLast)
  add("goldEnd", 70, "End & save", state.goldOn)
  local packed, rows, h = ns.Layout_Flow(items, barW - 8, 4, 6, 20)
  if h < 20 then h = 20 end
  return { buttons = packed, height = h, rows = rows }
end

-- Full window plan for the QC check and for Quests_Layout.
-- state: { mapVisible, questsShown, goldShown, tabRows, killBarExtra,
--          listShare, selectedId, labels = {quest names in the list},
--          killOn, miniOn, goldOn, goldHasLast }
function ns.Layout_Plan(winW, winH, state)
  state = state or {}
  winW = tonumber(winW) or ns.WINDOW_DEFAULT_W
  winH = tonumber(winH) or ns.WINDOW_DEFAULT_H
  if winW < ns.WINDOW_MIN_W then winW = ns.WINDOW_MIN_W end
  if winH < ns.WINDOW_MIN_H then winH = ns.WINDOW_MIN_H end
  if winW > ns.WINDOW_MAX_W then winW = ns.WINDOW_MAX_W end
  if winH > ns.WINDOW_MAX_H then winH = ns.WINDOW_MAX_H end

  local rects = {}
  local function add(r)
    if not r then return end
    r.x = math.floor((r.x or 0) + 0.5)
    r.y = math.floor((r.y or 0) + 0.5)
    r.w = math.floor((r.w or 0) + 0.5)
    r.h = math.floor((r.h or 0) + 0.5)
    rects[#rects + 1] = r
    return r
  end

  add({ name = "window", x = 0, y = 0, w = winW, h = winH, role = "root" })
  add({ name = "titleBar", x = 0, y = 0, w = winW, h = ns.LAYOUT_TITLE_H, role = "chrome", label = "Notes - Quests" })
  add({ name = "close", x = winW - 24, y = 0, w = 24, h = 24, role = "chrome", label = "X" })
  -- Title-bar chrome on the right: Map + Add my location, left of close.
  add({ name = "addLoc", x = winW - 28 - 110, y = 3, w = 110, h = 18, role = "chrome", label = "Add my location" })
  local mapBtnW = ns.LAYOUT_MAP_BTN_W or 76
  add({ name = "mapToggle", x = winW - 28 - 110 - 4 - mapBtnW, y = 3, w = mapBtnW, h = 18, role = "chrome",
    label = (state.showMap and "Map: On") or "Map: Off" })
  local calcX = winW - 28 - 110 - 4 - mapBtnW - 4 - ns.LAYOUT_CALC_BTN_W
  add({ name = "calcBtn", x = calcX, y = 3, w = ns.LAYOUT_CALC_BTN_W, h = ns.LAYOUT_CALC_BTN_H, role = "chrome", label = "Calc" })
  -- 0.3.32b: BIS toggle left of Calc. Role "filter" so the overlap check
  -- sees it against the title text (titleText rect below).
  add({ name = "bisBtn", x = calcX - 4 - ns.LAYOUT_BIS_BTN_W, y = 3, w = ns.LAYOUT_BIS_BTN_W, h = ns.LAYOUT_CALC_BTN_H, role = "filter", label = "BIS" })
  add({ name = "titleText", x = 10, y = 4, w = ns.Layout_TextWidth(state.titleText or "Notes - Quests", 7), h = 16, role = "detail", label = state.titleText or "Notes - Quests" })
  add({ name = "grip", x = winW - 4 - ns.LAYOUT_GRIP, y = winH - 4 - ns.LAYOUT_GRIP, w = ns.LAYOUT_GRIP, h = ns.LAYOUT_GRIP, role = "grip", label = "Resize" })
  add({ name = "resizeRight", x = winW - 6, y = ns.LAYOUT_TITLE_H, w = 6, h = winH - ns.LAYOUT_TITLE_H - 22, role = "chrome" })
  add({ name = "resizeBottom", x = 0, y = winH - 6, w = winW - 22, h = 6, role = "chrome" })

  local tabRows = tonumber(state.tabRows) or 1
  local tabTop = ns.LAYOUT_TITLE_H + 4
  local tabH = tabRows * ns.LAYOUT_TAB_ROW_H
  add({ name = "tabs", x = 10, y = tabTop, w = winW - 20 - 22 - 4 - 92 - 60, h = tabH, role = "chrome" })
  add({ name = "plus", x = winW - 8 - 22, y = 28, w = 22, h = 20, role = "chrome", label = "+" })
  add({ name = "goldTab", x = winW - 8 - 22 - 4 - 92, y = 28, w = 92, h = 20, role = "chrome", label = "Gold sessions" })
  add({ name = "questTab", x = winW - 8 - 22 - 4 - 92 - 4 - 60, y = 28, w = 60, h = 20, role = "chrome", label = "Quests" })

  local top = 28 + tabH + 4
  local barW = winW - 20
  local hdr = ns.Layout_TrackerHeader(barW, state)
  add({ name = "trackerBar", x = 10, y = top, w = barW, h = hdr.height, role = "chrome" })
  for i = 1, #hdr.buttons do
    local b = hdr.buttons[i]
    add({
      name = "tracker:" .. (b.id or i),
      x = 10 + b.x, y = top + b.y, w = b.w, h = b.h,
      role = "chrome", label = b.label,
    })
  end
  top = top + hdr.height + 4
  -- 0.3.16: reserve the gold session row whenever a last/live session is
  -- shown, even if the caller did not pass the text. Calc_Layout used to
  -- omit goldLine, raise the notes scroll, and slice the first line of the
  -- note (Tim, 25 Nov 2026, "Nick - 20g for mount, 24 November").
  if ns.Layout_GoldRowShown(state) then
    local inset = ns.Layout_HeaderRightInset(winW, state)
    local goldW = barW - 8 - (inset - 4)
    if goldW < 80 then goldW = 80 end
    local goldLabel = state.goldLine
    if type(goldLabel) ~= "string" or goldLabel == "" then
      goldLabel = "Last gold session 20m | coin 58s 11c | vendor 62s 52c | AH 54s 8c | 1s 75c/h"
    end
    add({
      name = "goldLine",
      x = 14, y = top, w = goldW, h = ns.LAYOUT_GOLD_LINE_H or 18,
      role = "chrome", label = goldLabel, tooltip = true, wrap = false,
    })
    top = top + (ns.LAYOUT_GOLD_LINE_H or 18)
  end

  if tonumber(state.contentTop) then
    top = tonumber(state.contentTop) - 4
  end

  local mapVisible = state.mapVisible == true
  local questsShown = state.questsShown ~= false
  -- 0.5.0: Layout_NotesPlan probes this plan with questsShown = true; a saved split uses the
  -- notes-view limits there (mapNotesView), the default split keeps its old numbers.
  local splitQuests = questsShown
  if state.mapNotesView == true and ns.MapSplit_ValidShare(state.mapShare == nil and ns.mapSplitShare or state.mapShare) then
    splitQuests = false
  end
  local mapW = ns.Layout_MapWidth(winW, mapVisible, splitQuests, state.mapShare)
  local mapRight = (mapVisible and (mapW + 16)) or 16
  local mapRect
  if mapVisible then
    mapRect = { x = winW - 10 - mapW, y = top, w = mapW, h = winH - top - ns.LAYOUT_FOOTER_H }
    add({ name = "map", x = mapRect.x, y = mapRect.y, w = mapRect.w, h = mapRect.h, role = "map" })
    -- 0.5.0: the map / notes divider (grab handle) in the gap left of the map.
    local dv = ns.MapSplit_DividerRect(winW, mapW, mapRect.y, mapRect.y + mapRect.h)
    add({ name = "mapDivider", x = dv.x, y = dv.y, w = dv.w, h = dv.h, role = "splitter", axis = "v",
      label = "Drag to resize the map and notes", tooltip = true }) -- the label is the handle's hover tooltip
    add({ name = "mapTitle", x = mapRect.x, y = mapRect.y, w = mapRect.w, h = ns.LAYOUT_MAP_TITLE_H, role = "map", label = state.mapName or "Duskwood" })
    local canvasH = mapRect.h - ns.LAYOUT_MAP_TITLE_H - ns.LAYOUT_MAP_COORD_H
    if canvasH < 8 then canvasH = 8 end
    local canvas = { x = mapRect.x, y = mapRect.y + ns.LAYOUT_MAP_TITLE_H, w = mapRect.w, h = canvasH }
    add({ name = "mapCanvas", x = canvas.x, y = canvas.y, w = canvas.w, h = canvas.h, role = "map" })
    local artW = tonumber(state.mapArtW) or ns.LAYOUT_MAP_ART_W
    local artH = tonumber(state.mapArtH) or ns.LAYOUT_MAP_ART_H
    local fit = ns.Layout_MapFit(canvas.w, canvas.h, artW, artH)
    add({
      name = "mapArt",
      x = canvas.x + fit.x, y = canvas.y + fit.y, w = fit.w, h = fit.h,
      role = "mapart", artW = artW, artH = artH, scale = fit.scale,
    })
    -- 0.3.55: Reset and Add pin live in the coord bar. 0.20.5 adds Explorer.
    -- Shrink mapCoord so the plan does not overlap those buttons (layout QC).
    local bar = ns.Layout_MapBarPlan(mapRect.w, state.explorerOn == true)
    local addPinW, resetW, explorerW, gap = bar.addPinW, bar.resetW, bar.explorerW, bar.gap
    local coordY = mapRect.y + mapRect.h - ns.LAYOUT_MAP_COORD_H
    add({
      name = "mapCoord",
      x = mapRect.x, y = coordY,
      w = bar.coordW, h = ns.LAYOUT_MAP_COORD_H, role = "map",
      label = state.coordLabel or "45.2  60.1  or  Zone  45.2  60.1",
    })
    add({
      name = "mapExplorer",
      x = mapRect.x + mapRect.w - addPinW - gap - resetW - gap - explorerW, y = coordY,
      w = explorerW, h = ns.LAYOUT_MAP_COORD_H, role = "map",
      label = bar.explorerLabel, tooltip = true,
    })
    add({
      name = "mapReset",
      x = mapRect.x + mapRect.w - addPinW - gap - resetW, y = coordY,
      w = resetW, h = ns.LAYOUT_MAP_COORD_H, role = "map",
      label = bar.resetLabel, tooltip = true,
    })
    add({
      name = "mapAddPin",
      x = mapRect.x + mapRect.w - addPinW, y = coordY,
      w = addPinW, h = ns.LAYOUT_MAP_COORD_H, role = "map",
      label = bar.pinLabel, tooltip = true,
    })
  end

  local panelX = 12
  local panelY = top + 4
  local panelW = winW - panelX - mapRight
  local panelH = winH - panelY - ns.LAYOUT_FOOTER_H
  if panelW < 80 then panelW = 80 end
  if panelH < 80 then panelH = 80 end
  add({ name = "questsPanel", x = panelX, y = panelY, w = panelW, h = panelH, role = "root" })

  -- Filter stack (wraps).
  -- 0.8.0: a Professions picker ("profs") sits between Clear and the Faction picker. Both narrow to 88 px
  -- first; when stacked under the search box they share the row after Clear (never wider than the panel).
  local innerW = panelW - 8
  local facW, profW = 100, 100
  local clearW = ns.LAYOUT_CLEAR_W
  local searchW = innerW - facW - profW - clearW - 18
  if searchW < 120 then facW, profW = 88, 88; searchW = innerW - facW - profW - clearW - 18 end
  local topF
  -- A narrow panel that would have to stack the pickers under the search box (one more row, which 0.7 never
  -- needed) keeps ONE row instead: search, Clear and two narrow pickers with short labels ("Profs", "Faction";
  -- each tooltip shows the full choice), so the quest list keeps its 0.7 room (map_split / quest_progress 480x380).
  local compact = false
  if searchW < 74 then
    local pw = math.floor((innerW - 74 - clearW - 18) / 2)
    if pw >= 44 then
      compact = true
      profW, facW = math.min(pw, 60), math.min(pw, 60)
      searchW = innerW - facW - profW - clearW - 18
    end
  end
  if searchW < 74 and not compact then
    local rowY = panelY + 4 + ns.LAYOUT_SEARCH_H + 2
    local room = innerW - clearW - 12
    if facW + profW > room then
      facW = math.floor(room / 2)
      profW = room - facW
    end
    add({ name = "search", x = panelX + 4, y = panelY + 4, w = innerW, h = ns.LAYOUT_SEARCH_H, role = "filter", label = ns.Layout_SearchHint(innerW) })
    add({ name = "clear", x = panelX + 4, y = rowY, w = clearW, h = 18, role = "filter", label = "Clear", tooltip = true })
    add({ name = "profs", x = panelX + 4 + clearW + 6, y = rowY, w = profW, h = 18, role = "filter", label = state.profLabel or "Profs: auto", tooltip = true })
    add({ name = "faction", x = panelX + 4 + clearW + 6 + profW + 6, y = rowY, w = facW, h = 18, role = "filter", label = state.factionLabel or "Faction", tooltip = true })
    topF = 4 + ns.LAYOUT_SEARCH_H + 2 + 18 + 4
  else
    local x = panelX + 4
    add({ name = "search", x = x, y = panelY + 4, w = searchW, h = ns.LAYOUT_SEARCH_H, role = "filter", label = ns.Layout_SearchHint(searchW) })
    x = x + searchW + 6
    add({ name = "clear", x = x, y = panelY + 4, w = clearW, h = ns.LAYOUT_SEARCH_H, role = "filter", label = "Clear", tooltip = true })
    x = x + clearW + 6
    add({ name = "profs", x = x, y = panelY + 4, w = profW, h = ns.LAYOUT_SEARCH_H, role = "filter", label = compact and "Profs" or state.profLabel or "Profs: auto", short = compact or nil, tooltip = true })
    x = x + profW + 6
    add({ name = "faction", x = x, y = panelY + 4, w = facW, h = ns.LAYOUT_SEARCH_H, role = "filter", label = compact and "Faction" or state.factionLabel or "Faction", short = compact or nil, tooltip = true })
    topF = 4 + ns.LAYOUT_SEARCH_H + 4
  end

  local statusItems = {
    { id = "stAll", w = 44, label = "All" },
    { id = "stRem", w = 78, label = "Remaining" },
    { id = "stLog", w = 54, label = "In log" },
    { id = "stDone", w = 80, label = "Completed" },
  }
  local chipItems = {
    { id = "chN", w = 58, label = "Normal" },
    { id = "chD", w = 68, label = "Dungeon" },
    { id = "chR", w = 44, label = "Raid" },
    { id = "chC", w = 48, label = "Class" },
    { id = "chA", w = 54, label = "Attune" },
    { id = "chP", w = 80, label = "Profession" },
    { id = "chE", w = 44, label = "Elite" },
  }
  local statusTop = topF
  local stPlaced, _, stH = ns.Layout_Flow(statusItems, innerW, 0, 4, 18)
  for i = 1, #stPlaced do
    local b = stPlaced[i]
    add({ name = "status:" .. b.label, x = panelX + 4 + b.x, y = panelY + topF + b.y, w = b.w, h = b.h, role = "filter", label = b.label })
  end
  topF = topF + stH + 2
  -- 0.9.0 (Tim pt7301u): the Rep picker [<] [Rep: Argent Dawn] [>] [Off] has its own row under the filters.
  -- A short window (the list would drop under ns.LAYOUT_REP_OWN_MIN_BODY) puts it at the end of the type-chip
  -- row instead, so the list keeps its 0.8.0 room. While a faction is picked the reward row is left out (reward
  -- filters do not change the Rep list) and the summary band takes its place.
  local repOn = state.repOn and true or false
  local repAW = ns.LAYOUT_REP_ARROW_W
  local repOffW = repOn and ns.LAYOUT_REP_OFF_W or 0
  local function repItemW(pickW) return 2 * repAW + 4 + pickW + (repOffW > 0 and (repOffW + 4) or 0) end
  local repRowH = ns.LAYOUT_FILTER_H + 2
  local chPlaced, _, chH = ns.Layout_Flow(chipItems, innerW, 0, 4, 18)
  -- reward row items (natural widths, scaled into one row)
  local rl = state.rewardLabels or {}
  local rewardItems = {}
  for i = 1, #ns.LAYOUT_REWARD_ITEMS do
    local it = ns.LAYOUT_REWARD_ITEMS[i]
    rewardItems[#rewardItems + 1] = { id = it.id, w = it.w, label = rl[it.id] or it.label }
  end
  -- 0.3.42 (Tim t6689u-t6692u): reward filters, AH style, as stepper
  -- buttons (left-click next, right-click previous; lesson 49). Labels can
  -- be cut, so every one has a tooltip with the full value.
  -- Always ONE row: when the natural widths do not fit, every button
  -- shrinks by the same factor (labels may cut; each has a tooltip), so a
  -- short window keeps its list and detail room (layout_qc at 480x380).
  local natural = 4 * (#rewardItems - 1)
  for i = 1, #rewardItems do natural = natural + rewardItems[i].w end
  if natural > innerW and #rewardItems > 0 then
    local avail = innerW - 4 * (#rewardItems - 1)
    local f = avail / (natural - 4 * (#rewardItems - 1))
    for i = 1, #rewardItems do rewardItems[i].w = math.max(30, math.floor(rewardItems[i].w * f)) end
  end
  local rwPlaced, _, rwH = ns.Layout_Flow(rewardItems, innerW, 0, 4, 18)
  -- A window too short for the extra row (the list and quest text would
  -- get under ~100 px) leaves the reward row out; the count line then says
  -- so (Quests.lua), and the filters keep working when the window grows.
  local topChips = topF
  local rewardHidden = (panelH - (topChips + chH + 2 + rwH + 4 + repRowH) - 16) < ns.LAYOUT_REWARD_MIN_BODY
  local rwUsed = rewardHidden and -2 or rwH
  if repOn then rwUsed = -2 end
  local repInline = false
  local repAt, repAtTop
  local inlinePick = math.min(ns.LAYOUT_REP_PICK_W, ns.LAYOUT_REP_INLINE_PICK_W)
  if (panelH - (topChips + chH + 2 + rwUsed + 4 + repRowH) - 16) < ns.LAYOUT_REP_OWN_MIN_BODY then
    -- short window: the end of the status row, else the end of the type-chip row, when a 70 px name button fits there
    local function tail(placed)
      local last = placed[#placed]
      if not last then return nil end
      local lx = last.x + last.w + 4
      local pw = math.min(inlinePick, innerW - lx - repItemW(0))
      if pw >= 70 then return lx, last.y, pw end
      return nil
    end
    local lx, ly, pw = tail(stPlaced)
    if lx then
      repInline, repAt, repAtTop, inlinePick = true, { x = lx, y = ly }, statusTop, pw
    else
      lx, ly, pw = tail(chPlaced)
      if lx then repInline, repAt, repAtTop, inlinePick = true, { x = lx, y = ly }, topChips, pw end
    end
  end
  for i = 1, #chPlaced do
    local b = chPlaced[i]
    add({ name = "chip:" .. b.label, x = panelX + 4 + b.x, y = panelY + topF + b.y, w = b.w, h = b.h, role = "filter", label = b.label })
  end
  topF = topF + chH + 2
  if rewardHidden or repOn then rwPlaced, rwH = {}, -2 end -- same packing as 0.3.41
  for i = 1, #rwPlaced do
    local b = rwPlaced[i]
    local tw = ns.Layout_TextWidth(b.label or "", 6)
    add({ name = "reward:" .. b.id, x = panelX + 4 + b.x, y = panelY + topF + b.y, w = b.w, h = b.h, role = "filter",
      label = b.label, textW = tw, clipW = b.w - 6, clipped = tw > b.w - 6, tooltip = true })
  end
  topF = topF + rwH + 4
  -- 0.9.0 Rep row rects
  do
    local x, y, pickW
    if repAt then
      x, y = panelX + 4 + repAt.x, panelY + repAtTop + repAt.y
      pickW = inlinePick
    else
      x, y = panelX + 4, panelY + topF
      pickW = math.min(ns.LAYOUT_REP_PICK_W, innerW - repItemW(0))
      if pickW < 40 then pickW = 40 end
      topF = topF + repRowH
    end
    add({ name = "repPrev", x = x, y = y, w = repAW, h = ns.LAYOUT_FILTER_H, role = "filter", label = "<" })
    add({ name = "repPick", x = x + repAW + 2, y = y, w = pickW, h = ns.LAYOUT_FILTER_H, role = "filter", label = state.repLabel or "Rep: Off", tooltip = true, inline = repInline or nil })
    add({ name = "repNext", x = x + repAW + 2 + pickW + 2, y = y, w = repAW, h = ns.LAYOUT_FILTER_H, role = "filter", label = ">" })
    if repOffW > 0 then
      add({ name = "repOff", x = x + 2 * repAW + pickW + 8, y = y, w = repOffW, h = ns.LAYOUT_FILTER_H, role = "filter", label = "Off" })
    end
  end
  -- 0.9.0 summary band (only while a faction is picked): as many lines as fit while the list and quest text keep
  -- ns.LAYOUT_REP_MIN_BODY; RepLogic.BandPick drops the least important lines first (hover shows them all).
  local repBandLines = 0
  if state.repOn then
    local want = math.max(1, tonumber(state.repLines) or 1)
    local lh = ns.LAYOUT_REP_LINE_H
    local room = panelH - topF - 16 - ns.LAYOUT_REP_MIN_BODY - 6
    local fit = math.floor(room / lh)
    -- no room for one line (a very short window with the map open): no band; the Rep button's tooltip and the
    -- count line carry the summary (Quests.lua)
    repBandLines = math.max(0, math.min(want, fit))
    if repBandLines > 0 then
      local bh = repBandLines * lh + 6
      add({ name = "repBand", x = panelX + 4, y = panelY + topF, w = innerW, h = bh, role = "filter", lines = repBandLines, want = want })
      topF = topF + bh + 2
    end
  end

  local bodyX, bodyY = panelX + 4, panelY + topF
  local bodyW, bodyH = panelW - 8, panelH - topF - 16
  if bodyH < 60 then bodyH = 60 end
  add({ name = "questsBody", x = bodyX, y = bodyY, w = bodyW, h = bodyH, role = "root" })
  add({ name = "count", x = panelX + 8, y = panelY + panelH - 14, w = panelW - 16, h = 12, role = "filter", label = "shown" })

  local share = tonumber(state.listShare) or ns.LIST_SHARE_DEFAULT
  if share < ns.LIST_SHARE_MIN then share = ns.LIST_SHARE_MIN end
  if share > ns.LIST_SHARE_MAX then share = ns.LIST_SHARE_MAX end
  local split = ns.LAYOUT_SPLITTER
  local mode, list, detail, chain, splitter
  if bodyW >= 400 then
    mode = "side"
    local listW = math.floor(bodyW * share)
    if listW < 180 then listW = 180 end
    if listW > bodyW - 200 then listW = bodyW - 200 end
    list = { x = bodyX, y = bodyY, w = listW, h = bodyH }
    splitter = { x = bodyX + listW, y = bodyY, w = split, h = bodyH, axis = "v" }
    local restX = bodyX + listW + split
    local restW = bodyX + bodyW - restX
    if restW >= 300 then
      local detW = math.floor(restW * 0.58)
      detail = { x = restX, y = bodyY, w = detW, h = bodyH }
      chain = { x = restX + detW + 4, y = bodyY, w = restW - detW - 4, h = bodyH }
    else
      -- Detail on top, chain below, in the right-hand pane.
      local detH = math.floor(bodyH * 0.58)
      detail = { x = restX, y = bodyY, w = restW, h = detH }
      chain = { x = restX, y = bodyY + detH + 4, w = restW, h = bodyH - detH - 4 }
    end
  else
    mode = "stack"
    -- One list pane and one detail pane (chain lives inside the detail
    -- scroll when height is tight; a compact chain strip appears if there
    -- is at least 70 px left after a readable detail area).
    local listH = math.floor(bodyH * (share < 0.55 and 0.48 or share))
    local minDetail = 90
    if bodyH < 170 then minDetail = math.max(36, math.min(80, bodyH - 36 - split)) end
    if listH > bodyH - minDetail - split then listH = bodyH - minDetail - split end
    if listH < 36 then listH = math.max(24, math.floor(bodyH * 0.40)) end
    if listH + split + 36 > bodyH then
      listH = math.max(24, bodyH - split - 36)
    end
    list = { x = bodyX, y = bodyY, w = bodyW, h = listH }
    splitter = { x = bodyX, y = bodyY + listH, w = bodyW, h = split, axis = "h" }
    local restY = bodyY + listH + split
    local restH = bodyY + bodyH - restY
    if restH < 0 then restH = 0 end
    if restH >= 160 then
      local chainH = 70
      detail = { x = bodyX, y = restY, w = bodyW, h = restH - chainH - 4 }
      chain = { x = bodyX, y = restY + detail.h + 4, w = bodyW, h = chainH }
    else
      detail = { x = bodyX, y = restY, w = bodyW, h = restH }
      chain = nil
    end
  end

  add({ name = "list", x = list.x, y = list.y, w = list.w, h = list.h, role = "list" })
  local listContent, listGutter, listTrack, listUp, listDown = ns.Layout_ScrollParts(list, "scroll:list")
  add(listGutter)
  add(listTrack)
  add(listUp)
  add(listDown)
  add({ name = "splitter", x = splitter.x, y = splitter.y, w = splitter.w, h = splitter.h, role = "splitter", axis = splitter.axis, label = "Drag to resize" })
  add({ name = "detail", x = detail.x, y = detail.y, w = detail.w, h = detail.h, role = "detail" })
  -- 0.3.30: title, meta, and the link button each get their own row so the
  -- button never covers header text, at any title length or wrap. The
  -- button is never placed on the title row, even in a short pane.
  local titleText = state.detailTitle or "Select a quest"
  local metaText = state.detailMeta or "ID"
  local linkLabel = state.linkLabel or "Link to note"
  local innerX = detail.x + 6
  local headerInnerW = math.max(1, detail.w - 12)
  local titleH = 16
  local titleTw = ns.Layout_TextWidth(titleText, 7)
  if titleTw > headerInnerW and headerInnerW > 0 then
    local lines = math.ceil(titleTw / headerInnerW)
    if lines > 3 then lines = 3 end
    titleH = lines * 16
  end
  local padTop, gapTM, gapMB, gapBB = 4, 2, 4, 4
  local metaH, btnH = 14, 20
  local function headerH()
    return padTop + titleH + gapTM + metaH + gapMB + btnH + gapBB
  end
  if headerH() > detail.h then
    titleH = 16
  end
  while headerH() > detail.h do
    if gapBB > 0 then gapBB = gapBB - 1
    elseif padTop > 0 then padTop = padTop - 1
    elseif gapTM > 1 then gapTM = gapTM - 1
    elseif gapMB > 1 then gapMB = gapMB - 1
    elseif titleH > 12 then titleH = titleH - 1
    elseif btnH > 14 then btnH = btnH - 1
    elseif metaH > 10 then metaH = metaH - 1
    elseif gapTM > 0 then gapTM = gapTM - 1
    elseif gapMB > 0 then gapMB = gapMB - 1
    else break end
  end
  local y = detail.y + padTop
  add({ name = "detailTitle", x = innerX, y = y, w = headerInnerW, h = titleH, role = "detail", label = titleText, wrap = true })
  y = y + titleH + gapTM
  add({ name = "detailMeta", x = innerX, y = y, w = headerInnerW, h = metaH, role = "detail", label = metaText, wrap = true })
  y = y + metaH + gapMB
  -- Width follows the full label, including the trailing arrow. If the pane is
  -- narrower, Quests.lua cuts the name and keeps the arrow.
  local btnW = math.min(headerInnerW, math.max(130, ns.Layout_TextWidth(linkLabel, 6) + 24))
  add({ name = "linkBtn", x = innerX, y = y, w = btnW, h = btnH, role = "detail", label = linkLabel })
  local detailBodyY = y + btnH + gapBB
  if detail.y + detail.h - detailBodyY > 0 then
    local db = { x = innerX, y = detailBodyY, w = headerInnerW, h = detail.y + detail.h - detailBodyY }
    add({ name = "detailBody", x = db.x, y = db.y, w = db.w, h = db.h, role = "detail", wrap = true, scroll = true })
    local _, dg, dt, du, dd = ns.Layout_ScrollParts(db, "scroll:detail")
    add(dg) add(dt) add(du) add(dd)
  end
  if chain and chain.h > 24 and chain.w > 40 then
    add({ name = "chain", x = chain.x, y = chain.y, w = chain.w, h = chain.h, role = "chain" })
    add({ name = "chainTitle", x = chain.x + 6, y = chain.y + 4, w = chain.w - 12, h = 14, role = "chain", label = "Quest chain (17)" })
    -- 0.3.41: color key, scrolling step rows (full chain), and a "more" line.
    local keyLabel = "Done  Current  Upcoming"
    local keyW = chain.w - 12
    local keyTw = ns.Layout_TextWidth(keyLabel, 6)
    add({ name = "chainKey", x = chain.x + 6, y = chain.y + 19, w = keyW, h = 12, role = "chain", label = keyLabel,
      textW = keyTw, clipW = keyW, clipped = keyTw > keyW, tooltip = true })
    local rowsY = chain.y + 33
    local moreH = 12
    local rowsH = chain.y + chain.h - rowsY - moreH - 2
    if rowsH >= ns.QUEST_CHAIN_ROW_H then
      local rr = { x = chain.x + 4, y = rowsY, w = chain.w - 8, h = rowsH }
      add({ name = "chainRows", x = rr.x, y = rr.y, w = rr.w, h = rr.h, role = "chain",
        rows = math.floor(rowsH / ns.QUEST_CHAIN_ROW_H) })
      local cc, cg, ct, cu, cd = ns.Layout_ScrollParts(rr, "scroll:chain")
      add(cg) add(ct) add(cu) add(cd)
      local sample = state.chainSample or "16 of 17  [60]  Blood of the Black Dragon Champion"
      local n = math.floor(rowsH / ns.QUEST_CHAIN_ROW_H)
      if n > 3 then n = 3 end
      for i = 1, n do
        local tw = ns.Layout_TextWidth(sample, 6)
        local cw = cc.w - 10
        add({ name = "chainRow:" .. i, x = cc.x, y = rr.y + (i - 1) * ns.QUEST_CHAIN_ROW_H, w = cc.w,
          h = ns.QUEST_CHAIN_ROW_H, role = "chain", label = sample, textW = tw, clipW = cw, clipped = tw > cw, tooltip = true })
      end
      add({ name = "chainMore", x = chain.x + 6, y = rr.y + rr.h + 1, w = chain.w - 12, h = moreH, role = "chain",
        label = "+9 side quests not listed", tooltip = true })
    end
  end

  -- Sample list labels (for clip / tooltip proofs). Include a long
  -- attune name so a missing gutter would clip it against the bar.
  local labels = state.labels
  if type(labels) ~= "table" or #labels == 0 then
    labels = {
      "▾  Riverglades  (3)",
      "Level 35–39",
      "[36]  A Message in Blood",
      "[35]  Food for the Taking",
      "[36]  Show Them How It's Done",
      "▾  Burning Steppes  (1)",
      "[60R]  The Test of Skulls, Onyxia",
    }
  end
  local rowH, rowY = 18, list.y + 2
  local textW = listContent.w - 6
  for i = 1, #labels do
    if rowY + rowH > list.y + list.h then break end
    local tw = ns.Layout_TextWidth(labels[i], 6)
    local clipped = tw > textW
    add({
      name = "row:" .. i,
      x = listContent.x, y = rowY, w = listContent.w, h = rowH,
      role = "list", label = labels[i],
      textW = tw, clipW = textW, clipped = clipped, tooltip = clipped,
    })
    rowY = rowY + rowH
  end
  -- 0.3.41: a search hit's Pin button sits inside its row, left of the
  -- list gutter; the name is cut before it (tooltip shows it in full).
  if list.h >= 22 then
    local pw = ns.QUEST_PIN_BTN_W
    add({ name = "listPin", x = listContent.x + listContent.w - pw - 2, y = list.y + 3, w = pw, h = 16,
      role = "list", label = "Pin" })
  end

  return {
    winW = winW, winH = winH, mode = mode, mapW = mapW,
    listShare = share, panel = { x = panelX, y = panelY, w = panelW, h = panelH },
    header = hdr, rects = rects, rewardHidden = rewardHidden, repBandLines = repBandLines,
  }
end

-- Return overlapping pairs (ignore parent/child containment and chrome
-- resize strips that are meant to sit on an edge).

-- Notes tab packing: same window chrome and map fit, plus a reserved
-- gutter on the note box and (when the map is hidden) the cost column.

-- Extra width (calculator panel + 8 px gap) to reserve in the notes row
-- when the calculator is docked. 0 means the calc overlays the note instead.
function ns.Layout_CalcDockReserve(winW, mapVisible, notesW)
  winW = tonumber(winW) or (ns.WINDOW_DEFAULT_W or 720)
  notesW = tonumber(notesW) or 0
  local calcW = ns.LAYOUT_CALC_W or 360
  local dock
  if not mapVisible then
    dock = winW >= (ns.WINDOW_DEFAULT_W or 720)
  else
    dock = (notesW - 8 - calcW) >= 200
  end
  if dock then
    return calcW + 8
  end
  return 0
end

-- True when the kill/gold bar shows the last-session or live gold line.
function ns.Layout_GoldRowShown(state)
  state = state or {}
  if state.goldRow == true then return true end
  if state.goldLine and state.goldLine ~= false then return true end
  if state.goldHasLast == true then return true end
  if state.goldOn == true then return true end
  return false
end

-- Inset from the tracker bar's right edge so the gold line does not run
-- under a docked calculator or the in-window map.
function ns.Layout_HeaderRightInset(winW, state)
  state = state or {}
  winW = tonumber(winW) or (ns.WINDOW_DEFAULT_W or 720)
  local inset = 4
  local mapW = 0
  if state.mapVisible == true and ns.Layout_MapWidth then
    mapW = ns.Layout_MapWidth(winW, true, state.questsShown, state.mapShare) or 0
  end
  if mapW > 0 then
    inset = inset + mapW + 8
  end
  if state.calcOpen == true then
    local notesW
    if state.mapVisible == true then
      notesW = winW - 10 - mapW - 16 - 10
    else
      notesW = winW - 20
    end
    local reserve = ns.Layout_CalcDockReserve(winW, state.mapVisible, notesW) or 0
    if reserve > 0 then
      inset = inset + reserve
    end
  end
  return inset
end


-- Height of the reserved mat-track control row on the notes tab.
function ns.Layout_NotesContentOffset(state)
  if state and (state.questsShown == true or state.sessionsShown == true) then
    return 0
  end
  return ns.LAYOUT_MAT_TRACK_ROW_H or 22
end

-- Button widths for Include bank / Track mats / Calc mats / AH prices / Track quest / Prices.
-- Scales to fit in the notes column left of the reserved scroll gutter.
function ns.Layout_MatTrackButtonSizes(notesW)
  local bankW = ns.LAYOUT_MAT_TRACK_BANK_W or 118
  local trackW = ns.LAYOUT_MAT_TRACK_TOGGLE_W or 114
  local calcW = ns.LAYOUT_MAT_TRACK_CALC_W or 84
  local ahW = ns.LAYOUT_MAT_TRACK_AH_W or 96
  local questW = ns.LAYOUT_MAT_TRACK_QUEST_W or 84
  local pricesW = ns.LAYOUT_MAT_TRACK_PRICES_W or 84
  local gap = 8
  notesW = tonumber(notesW) or 80
  if notesW < 80 then notesW = 80 end
  local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
  local avail = notesW - gutter
  if avail < 80 then avail = notesW end
  local N = 6
  local need = bankW + trackW + calcW + ahW + questW + pricesW + (N - 1) * gap
  if need > avail then
    -- 0.3.33: five buttons (0.8.0: six, with Prices); tighten the gap first, then scale.
    local minW = ns.LAYOUT_MAT_TRACK_MIN_W or 36
    -- 0.8.0: six buttons need smaller floors than five did (a map plus a docked calculator leaves a 222 px note
    -- column). Each floor holds that button's shortest label (Bank, Mats, Calc, AH, Quest, Pri) plus 2 px.
    local mins = { 34, 34, 34, 20, 38, 26 }
    if minW < 34 then for k = 1, N do mins[k] = math.min(mins[k], minW) end end
    local minSum = 0
    for k = 1, N do minSum = minSum + mins[k] end
    gap = 4
    if minSum + (N - 1) * gap > avail then gap = 2 end -- the narrowest columns: even the floors need the tighter gap
    need = bankW + trackW + calcW + ahW + questW + pricesW + (N - 1) * gap
    local scale = avail / need
    if scale > 1 then scale = 1 end
    local w = {
      math.max(mins[1], math.floor(bankW * scale)), math.max(mins[2], math.floor(trackW * scale)),
      math.max(mins[3], math.floor(calcW * scale)), math.max(mins[4], math.floor(ahW * scale)),
      math.max(mins[5], math.floor(questW * scale)), math.max(mins[6], math.floor(pricesW * scale)),
    }
    -- The minimums can push the row past the gutter: take the excess back
    -- from the widest buttons, one pixel at a time, never below minW.
    local function total()
      local t = (N - 1) * gap
      for k = 1, N do t = t + w[k] end
      return t
    end
    local guard = 0
    while total() > avail and guard < 2000 do
      guard = guard + 1
      local wi = 1
      for k = 2, N do if w[k] - mins[k] > w[wi] - mins[wi] then wi = k end end
      if w[wi] <= mins[wi] then break end
      w[wi] = w[wi] - 1
    end
    bankW, trackW, calcW, ahW, questW, pricesW = w[1], w[2], w[3], w[4], w[5], w[6]
  end
  return bankW, trackW, calcW, ahW, gap, questW, pricesW
end

-- 0.3.33: button labels give way to shorter ones when a button is narrow
-- (every button also has a tooltip with the full meaning). measure(text)
-- returns a pixel width; the default is the 6 px/char estimate.
ns.LAYOUT_MAT_TRACK_QUEST_W = 84
ns.LAYOUT_MAT_TRACK_MIN_W = 36
ns.MAT_TRACK_LABELS = {
  bank = { on = { "Include bank: On", "Bank: On", "Bank" }, off = { "Include bank: Off", "Bank: Off", "Bank" } },
  track = {
    on = { "Track mats: On", "Mats: On", "Mats" },
    off = { "Track mats: Off", "Mats: Off", "Mats" },
    sel = { "Track mats: Sel", "Mats: Sel", "Mats" },
  },
  calc = { on = { "Calc mats", "Calc" }, off = { "Calc mats", "Calc" } },
  ah = { on = { "AH prices: On", "AH: On", "AH" }, off = { "AH prices: Off", "AH: Off", "AH" } },
  quest = { on = { "Track quest", "Quests", "Quest" }, off = { "Track quest", "Quests", "Quest" } },
  prices = { on = { "Prices: On", "Pri: On", "Pri" }, off = { "Prices: Off", "Pri: Off", "Pri" } }, -- 0.8.0
}

function ns.Layout_MatTrackLabel(kind, on, w, measure)
  local set = ns.MAT_TRACK_LABELS[kind]
  if not set then return "" end
  local list
  if on == "sel" and set.sel then
    list = set.sel
  elseif on == true or on == "on" then
    list = set.on
  else
    -- false, nil, "off", and any other value are Off. "off" is truthy in Lua.
    list = set.off
  end
  measure = measure or function(t) return ns.Layout_TextWidth(t, 6) end
  w = tonumber(w) or 0
  for i = 1, #list do
    if measure(list[i]) <= w - 6 then return list[i], i > 1 end
  end
  return list[#list], true
end

-- 0.8.0 (Tim 15:29): toolbar geometry that never clips. Each button needs its shortest label's width plus 2 px
-- (never less than its floor). When every button's need fits one row the row is sized as before (at 1x that is
-- always the case); otherwise the buttons wrap onto more rows, so nothing is clipped or overflows at any text size.
local MT_KINDS = { "bank", "track", "calc", "ah", "quest", "prices" }
local MT_MINS = { 34, 34, 34, 20, 38, 26 }

local function mtIdeals()
  return {
    ns.LAYOUT_MAT_TRACK_BANK_W or 118, ns.LAYOUT_MAT_TRACK_TOGGLE_W or 114, ns.LAYOUT_MAT_TRACK_CALC_W or 84,
    ns.LAYOUT_MAT_TRACK_AH_W or 96, ns.LAYOUT_MAT_TRACK_QUEST_W or 84, ns.LAYOUT_MAT_TRACK_PRICES_W or 84,
  }
end

-- Shrink one row of buttons into avail px (same rules the single row always used).
local function mtFitRow(ideal, mins, avail)
  local n = #ideal
  local sum = 0
  for k = 1, n do sum = sum + ideal[k] end
  local gap = 8
  if sum + (n - 1) * gap <= avail then
    local w = {}
    for k = 1, n do w[k] = ideal[k] end
    return w, gap
  end
  local minSum = 0
  for k = 1, n do minSum = minSum + mins[k] end
  gap = 4
  if minSum + (n - 1) * gap > avail then gap = 2 end
  local scale = avail / (sum + (n - 1) * gap)
  if scale > 1 then scale = 1 end
  local w = {}
  for k = 1, n do w[k] = math.max(mins[k], math.floor(ideal[k] * scale)) end
  local function total()
    local t = (n - 1) * gap
    for k = 1, n do t = t + w[k] end
    return t
  end
  local guard = 0
  while total() > avail and guard < 2000 do
    guard = guard + 1
    local wi = 1
    for k = 2, n do if w[k] - mins[k] > w[wi] - mins[wi] then wi = k end end
    if w[wi] <= mins[wi] then break end
    w[wi] = w[wi] - 1
  end
  return w, gap
end

-- Returns { rows = n, items = { { kind, w, x, row }... six, in order }, gap = n }. x is relative to the row start.
function ns.Layout_MatTrackGeometry(notesW, measure)
  measure = measure or function(t) return ns.Layout_TextWidth(t, 6) end
  notesW = tonumber(notesW) or 80
  if notesW < 80 then notesW = 80 end
  local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
  local avail = notesW - gutter
  if avail < 80 then avail = notesW end
  local ideal = mtIdeals()
  local N = #MT_KINDS
  local need = {}
  for k = 1, N do
    local set = ns.MAT_TRACK_LABELS[MT_KINDS[k]]
    local a = measure(set.on[#set.on]) or 0
    local b = measure(set.off[#set.off]) or 0
    need[k] = math.max(MT_MINS[k], math.ceil(math.max(a, b)) + 2)
    if ideal[k] < need[k] then ideal[k] = need[k] end
  end
  -- Pack in order: a row takes buttons while their needs plus 2 px gaps fit.
  local rowsOf, cur, curSum, r = {}, {}, 0, 1
  for k = 1, N do
    local add = need[k] + (#cur > 0 and 2 or 0)
    if #cur > 0 and curSum + add > avail then
      rowsOf[r] = cur
      r = r + 1
      cur, curSum, add = {}, 0, need[k]
    end
    cur[#cur + 1] = k
    curSum = curSum + add
  end
  rowsOf[r] = cur
  local items, gapOut = {}, 8
  for ri = 1, #rowsOf do
    local idx = rowsOf[ri]
    local id, mn = {}, {}
    for j = 1, #idx do id[j] = ideal[idx[j]]; mn[j] = need[idx[j]] end
    local w, gap = mtFitRow(id, mn, avail)
    if gap < gapOut then gapOut = gap end
    local x = 0
    for j = 1, #idx do
      items[idx[j]] = { kind = MT_KINDS[idx[j]], w = w[j], x = x, row = ri }
      x = x + w[j] + gap
    end
  end
  return { rows = #rowsOf, items = items, gap = gapOut }
end

-- Place the toolbar buttons in the notes column, left-aligned, above the notes scroll and left of the gutter.
-- Returns the height it reserves (one 22 px row per toolbar row). forceRows: the live toolbar's row count.
function ns.Layout_PlaceMatTrack(add, notesX, top, notesW, measure, pricesOn, forceRows)
  local rowH = ns.LAYOUT_MAT_TRACK_ROW_H or 22
  local geo = ns.Layout_MatTrackGeometry(notesW, measure)
  local rows = math.max(geo.rows, tonumber(forceRows) or 1)
  local btnH = 18
  notesX = tonumber(notesX) or 10
  top = tonumber(top) or 0
  notesW = tonumber(notesW) or 80
  if notesW < 80 then notesW = 80 end
  add({ name = "matTrackRow", x = notesX, y = top, w = notesW, h = rowH * rows, role = "chrome" })
  local names = { "matTrackBank", "matTrackToggle", "matTrackCalc", "matTrackAh", "matTrackQuest", "matTrackPrices" }
  local ons = { false, false, true, false, true, pricesOn ~= false }
  for k = 1, #names do
    local it = geo.items[k]
    add({
      name = names[k], x = notesX + it.x, y = top + 2 + (it.row - 1) * rowH, w = it.w, h = btnH,
      role = "chrome", label = (ns.Layout_MatTrackLabel(it.kind, ons[k], it.w, measure)), tooltip = true,
    })
  end
  return rowH * rows
end

-- 0.3.33: the tracked-quests block docked at the bottom of the notes
-- column (notes = the notes scroll rect before the block is cut out).
-- Returns the block height and adds its rects; the caller shrinks notes.
function ns.Layout_PlaceQuestTrack(add, notes, availH, nRows, collapsed, opts)
  nRows = tonumber(nRows) or 0
  if nRows <= 0 or not ns.QT_Plan then return 0 end
  opts = opts or {}
  local p = ns.QT_Plan(nRows, availH, collapsed)
  if p.h <= 0 then return 0 end
  local b = { x = notes.x, y = notes.y + notes.h - p.h, w = notes.w, h = p.h }
  add({ name = "trackBlock", x = b.x, y = b.y, w = b.w, h = b.h, role = "detail", scroll = p.slider or nil })
  add({ name = "trackHide", x = b.x + b.w - 6 - 44, y = b.y + 3, w = 44, h = 16, role = "chrome",
    label = "Hide", parent = "trackBlock" })
  add({ name = "trackAdd", x = b.x + b.w - 6 - 44 - 6 - 64, y = b.y + 3, w = 64, h = 16, role = "chrome",
    label = "Add quest", parent = "trackBlock" })
  add({ name = "trackTitle", x = b.x + 8, y = b.y + 4, w = (b.w - 6 - 44 - 6 - 64 - 6) - 8, h = 14,
    role = "text", label = ns.QT_HeaderTitle and ns.QT_HeaderTitle(opts.nQuests or 1, (b.w - 6 - 44 - 6 - 64 - 6) - 8,
      function(t) return ns.Layout_TextWidth(t, 7) end) or "Tracked quests", tooltip = true,
    parent = "trackBlock" })
  if p.slider then
    local list = { x = b.x, y = b.y + ns.QT_HEAD_H, w = b.w, h = b.h - ns.QT_HEAD_H - ns.QT_PAD }
    local _, g, t, u, d = ns.Layout_ScrollParts(list, "scroll:track")
    add(g) add(t) add(u) add(d)
  end
  return p.h, p
end

function ns.Layout_NotesPlan(winW, winH, state)
  state = state or {}
  state = {
    mapVisible = state.mapVisible == true,
    questsShown = false,
    notesShown = true,
    tab = "notes",
    calcOpen = state.calcOpen == true,
    killOn = state.killOn, miniOn = state.miniOn, goldOn = state.goldOn,
    goldHasLast = state.goldHasLast, tabRows = state.tabRows, goldLine = state.goldLine,
    mapName = state.mapName, mapArtW = state.mapArtW, mapArtH = state.mapArtH,
    coordLabel = state.coordLabel, contentTop = state.contentTop,
    titleText = state.titleText, showMap = state.showMap == true or state.mapVisible == true,
    trackRows = state.trackRows, trackCollapsed = state.trackCollapsed,
    trackQuests = state.trackQuests, mapShare = state.mapShare,
    pricesOff = state.pricesOff == true, -- 0.8.0: this tab hides the price list
    explorerOn = state.explorerOn == true,
  }
  -- Reuse header / map by building a quests plan and then replacing the
  -- quests widgets with the notes scroll. Simpler: compute chrome via
  -- Layout_Plan with a flag. We drop quests rects and add notes rects.
  local probe = {}
  for k, v in pairs(state) do probe[k] = v end
  probe.questsShown = true
  probe.mapNotesView = true
  probe.notesShown = false
  probe.tab = nil
  probe.titleText = probe.titleText or "Notes"
  local plan = ns.Layout_Plan(winW, winH, probe)
  -- 0.3.35: Share sits left of BIS on the notes view only.
  for i = 1, #plan.rects do
    local r = plan.rects[i]
    if r.name == "bisBtn" then
      plan.rects[#plan.rects + 1] = { name = "shareBtn", x = r.x - 4 - ns.LAYOUT_SHARE_BTN_W, y = r.y,
        w = ns.LAYOUT_SHARE_BTN_W, h = r.h, role = "filter", label = "Share" }
      -- 0.17.0: Chat sits left of Share on the notes view only.
      plan.rects[#plan.rects + 1] = { name = "chatBtn", x = r.x - 4 - ns.LAYOUT_SHARE_BTN_W - 4 - ns.LAYOUT_CHAT_BTN_W,
        y = r.y, w = ns.LAYOUT_CHAT_BTN_W, h = r.h, role = "filter", label = "Chat" }
      break
    end
  end
  local kept, mapW = {}, plan.mapW
  local top
  for i = 1, #plan.rects do
    local r = plan.rects[i]
    local n = r.name or ""
    local drop = n == "questsPanel" or n == "questsBody" or n == "search" or n == "faction" or n == "profs" or n == "clear"
      or n == "count" or n == "list" or n == "splitter" or n == "detail" or n == "chain"
      or n == "detailTitle" or n == "detailMeta" or n == "detailBody" or n == "linkBtn" or n == "chainTitle"
      or n == "chainKey" or n == "chainRows" or n == "chainMore" or n == "listPin"
      or n:find("^chainRow:") or n:find("^scroll:chain")
      or n:find("^status:") or n:find("^chip:") or n:find("^reward:") or n:find("^row:") or n:find("^scroll:list")
      or n:find("^scroll:detail")
      or n == "repPrev" or n == "repPick" or n == "repNext" or n == "repOff" or n == "repBand" -- 0.9.0 Rep row (Quests only)
    if not drop then
      kept[#kept + 1] = r
    end
    if r.name == "map" then
      top = r.y
    elseif r.name == "titleBar" or r.name == "tabs" or r.name == "trackerBar"
        or r.name == "goldLine" or (r.name and r.name:find("^tracker:")) then
      local bottom = (r.y or 0) + (r.h or 0) + 4
      if not top or bottom > top then top = bottom end
    end
  end
  if not top then
    top = 28 + (tonumber(state.tabRows) or 1) * ns.LAYOUT_TAB_ROW_H + 4
  end
  local notesH = winH - top - ns.LAYOUT_FOOTER_H
  if notesH < 40 then notesH = 40 end
  local notesX = 10
  local notesW
  local function add(r)
    if r then kept[#kept + 1] = r end
  end
  if state.mapVisible then
    notesW = (winW - 10 - (mapW or 0) - 16) - notesX
  elseif state.pricesOff then
    -- 0.8.0: Prices: Off. No cost column; the note takes its width (right edge 16 px in, as Core anchors it).
    notesW = (winW - 16) - notesX
  else
    local costW = 150
    local cost = { x = winW - 10 - costW, y = top, w = costW, h = notesH }
    add({ name = "costScroll", x = cost.x, y = cost.y, w = cost.w, h = cost.h, role = "detail", scroll = true })
    local _, cg, ct, cu, cd = ns.Layout_ScrollParts(cost, "scroll:cost")
    add(cg) add(ct) add(cu) add(cd)
    notesW = cost.x - 8 - notesX
  end
  if notesW < 80 then notesW = 80 end
  -- 0.3.20: reserve the Track mats row in the notes column only. Map and
  -- cost keep `top`; the notes scroll starts below the row.
  local matH = ns.Layout_PlaceMatTrack(add, notesX, top, notesW, state.matMeasure, not state.pricesOff, state.matRows)
  local notes = { x = notesX, y = top + matH, w = notesW, h = notesH - matH }
  if notes.h < 40 then notes.h = 40 end
  -- 0.3.33: tracked quests sit under the typed note, inside the column.
  local trackAvail = notes.h
  local trackH = 0
  local function placeTrack()
    if (tonumber(state.trackRows) or 0) <= 0 then return end
    trackH = ns.Layout_PlaceQuestTrack(add, notes, trackAvail, state.trackRows, state.trackCollapsed,
      { nQuests = state.trackQuests })
    notes.h = notes.h - trackH
  end
  if not (state.calcOpen == true and (ns.Layout_CalcDockReserve(winW, state.mapVisible, notes.w) or 0) > 0) then
    placeTrack()
  end
  plan.trackH = trackH
  add({ name = "notesScroll", x = notes.x, y = notes.y, w = notes.w, h = notes.h, role = "detail", scroll = true })
  local _, ng, nt, nu, nd = ns.Layout_ScrollParts(notes, "scroll:notes")
  add(ng) add(nt) add(nu) add(nd)

  -- Calculator panel. Dock at 720+ with the map hidden, or at 1100+ beside a
  -- map when the notes column would stay at least 200 px. Otherwise overlay
  -- the note (and the cost column when the map is hidden).
  if state.calcOpen == true then
    local calcW = ns.LAYOUT_CALC_W
    local dock = (ns.Layout_CalcDockReserve(winW, state.mapVisible, notes.w) or 0) > 0
    local calc, mode
    if dock then
      mode = "dock"
      if state.mapVisible then
        -- Sit between the note and the map.
        local mapX = nil
        for i = 1, #kept do
          if kept[i].name == "map" then mapX = kept[i].x break end
        end
        local right = (mapX or (winW - 10)) - 8
        calc = { x = right - calcW, y = top, w = calcW, h = notesH }
        notes.w = calc.x - 8 - notes.x
      else
        -- Replace the cost column with a wider calc panel.
        calc = { x = winW - 10 - calcW, y = top, w = calcW, h = notesH }
        notes.w = calc.x - 8 - notes.x
        -- Drop the cost column and its scroll parts; the calc takes that side.
        local dropped = {}
        for i = 1, #kept do
          local n = kept[i].name or ""
          if n ~= "costScroll" and not n:find("^scroll:cost") and n ~= "notesScroll"
              and not n:find("^scroll:notes") then
            dropped[#dropped + 1] = kept[i]
          end
        end
        kept = dropped
      end
      if notes.w < 80 then notes.w = 80 end
      -- Rebuild the notes pane and mat-track row at the new width.
      local trimmed = {}
      for i = 1, #kept do
        local n = kept[i].name or ""
        if n ~= "notesScroll" and not n:find("^scroll:notes") and not (n:find("^matTrack")) then
          trimmed[#trimmed + 1] = kept[i]
        end
      end
      kept = trimmed
      ns.Layout_PlaceMatTrack(add, notes.x, top, notes.w, state.matMeasure, not state.pricesOff, state.matRows)
      placeTrack()
      plan.trackH = trackH
      add({ name = "notesScroll", x = notes.x, y = notes.y, w = notes.w, h = notes.h, role = "detail", scroll = true })
      local _, ng2, nt2, nu2, nd2 = ns.Layout_ScrollParts(notes, "scroll:notes")
      add(ng2) add(nt2) add(nu2) add(nd2)
      add({ name = "calcPanel", x = calc.x, y = calc.y, w = calc.w, h = calc.h, role = "detail", scroll = true })
      local _, cg, ct, cu, cd = ns.Layout_ScrollParts(calc, "scroll:calc")
      add(cg) add(ct) add(cu) add(cd)
    else
      mode = "overlay"
      local inset = 4
      local coverCost = not state.mapVisible
      local right
      if coverCost then
        right = winW - 10 - inset
      else
        -- Leave the notes gutter visible when the map is open.
        right = notes.x + notes.w - (ns.LAYOUT_SCROLL_GUTTER or 22) - inset
      end
      calc = {
        x = notes.x + inset,
        y = notes.y + inset,
        w = right - (notes.x + inset),
        h = notes.h - 2 * inset,
      }
      if calc.w < 80 then calc.w = 80 end
      add({ name = "calcPanel", x = calc.x, y = calc.y, w = calc.w, h = calc.h, role = "overlay", scroll = true })
      local _, cg, ct, cu, cd = ns.Layout_ScrollParts(calc, "scroll:calc")
      if cg then cg.role = "overlay" end
      if ct then ct.role = "overlay" end
      if cu then cu.role = "overlay" end
      if cd then cd.role = "overlay" end
      add(cg) add(ct) add(cu) add(cd)
    end
    plan.calcMode = mode
    plan.calc = calc
  end

  plan.rects = kept
  plan.mode = "notes"
  return plan
end

function ns.Layout_Overlaps(rects)
  local hits = {}
  local function contains(a, b)
    return a.x <= b.x and a.y <= b.y and a.x + a.w >= b.x + b.w and a.y + a.h >= b.y + b.h
  end
  local function intersects(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
  end
  for i = 1, #rects do
    local a = rects[i]
    local function isMatTrack(n)
      return type(n) == "string" and n:find("^matTrack") ~= nil
    end
    if a.role ~= "root" and a.role ~= "chrome" or (a.role == "chrome" and a.name and (a.name:find("tracker:", 1, true) or isMatTrack(a.name))) then
      for j = i + 1, #rects do
        local b = rects[j]
        if b.role ~= "root" then
          -- Resize strips may overlap the grip / footer on purpose.
          local function notesContent(n)
            n = n or ""
            return n == "notesScroll" or n == "costScroll"
              or n:find("^scroll:notes") or n:find("^scroll:cost")
          end
          local function calcOverlay(r)
            if r.role == "overlay" then return true end
            local n = r.name or ""
            return n == "calcPanel" and r.role == "overlay" or (r.role == "overlay" and n:find("^scroll:calc"))
          end
          local skip = (a.role == "chrome" and (a.name == "resizeRight" or a.name == "resizeBottom" or a.name == "grip"))
            or (b.role == "chrome" and (b.name == "resizeRight" or b.name == "resizeBottom" or b.name == "grip"))
            or (a.role == "chrome" and b.role == "chrome" and (a.name == "titleBar" or b.name == "titleBar" or a.name == "tabs" or b.name == "tabs" or a.name == "trackerBar" or b.name == "trackerBar"))
            or (calcOverlay(a) and notesContent(b.name))
            or (calcOverlay(b) and notesContent(a.name))
            or contains(a, b) or contains(b, a)
          if not skip and intersects(a, b) then
            -- Allow 1 px shared edge.
            local overlapW = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
            local overlapH = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
            if overlapW > 1 and overlapH > 1 then
              hits[#hits + 1] = { a.name, b.name, overlapW, overlapH }
            end
          end
        end
      end
    end
  end
  return hits
end

function ns.Layout_OutOfBounds(rects, winW, winH)
  local hits = {}
  for i = 1, #rects do
    local r = rects[i]
    if r.name ~= "window" then
      if r.x < -0.5 or r.y < -0.5 or r.x + r.w > winW + 0.5 or r.y + r.h > winH + 0.5 then
        hits[#hits + 1] = { r.name, r.x, r.y, r.w, r.h }
      end
    end
  end
  return hits
end

function ns.Layout_ClippedLabels(rects)
  local hits = {}
  for i = 1, #rects do
    local r = rects[i]
    if r.clipped and not r.tooltip and not r.wrap then
      hits[#hits + 1] = { r.name, r.label, r.textW, r.clipW }
    elseif r.label and r.w and not r.wrap and not r.tooltip and r.role == "filter" then
      local tw = ns.Layout_TextWidth(r.label, 6)
      if tw > r.w - 6 then
        hits[#hits + 1] = { r.name, r.label, tw, r.w - 6 }
      end
    end
  end
  return hits
end

function ns.Layout_ScrollIssues(rects)
  local issues = {}
  local by = {}
  for i = 1, #rects do
    by[rects[i].name] = rects[i]
  end
  local function inside(inner, outer, slop)
    slop = slop or 0.5
    return inner.x >= outer.x - slop and inner.y >= outer.y - slop
      and inner.x + inner.w <= outer.x + outer.w + slop
      and inner.y + inner.h <= outer.y + outer.h + slop
  end
  local function intersects(a, b)
    return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
  end
  -- Every scroll frame we laid out must have a gutter, track, and buttons.
  local prefixes = {}
  for i = 1, #rects do
    local n = rects[i].name or ""
    local pref = n:match("^(scroll:[^:]+)")
    if pref then prefixes[pref] = true end
  end
  for pref in pairs(prefixes) do
    if not by[pref .. ":gutter"] or not by[pref .. ":track"] then
      issues[#issues + 1] = { kind = "scrollgutter", name = pref, message = "scroll frame is missing a reserved gutter" }
    else
      local g, tr = by[pref .. ":gutter"], by[pref .. ":track"]
      if not inside(tr, g) then
        issues[#issues + 1] = { kind = "scrollgutter", name = pref, message = "scroll bar sits outside the reserved gutter" }
      end
      local up, dn = by[pref .. ":up"], by[pref .. ":down"]
      if g.h >= (2 * ns.LAYOUT_SCROLL_BTN_H + 4) then
        if not up or not dn then
          issues[#issues + 1] = { kind = "scrollgutter", name = pref, message = "scroll frame is missing arrow buttons in a tall gutter" }
        elseif not inside(up, g) or not inside(dn, g) then
          issues[#issues + 1] = { kind = "scrollgutter", name = pref, message = "scroll bar buttons sit outside the reserved gutter" }
        end
      end
    end
  end
  -- Scroll bars / buttons may not cover content rows, filter chips, or
  -- neighboring panes. They are allowed to sit inside their own frame.
  local ownerName = {
    ["scroll:list"] = { list = true },
    ["scroll:detail"] = { detail = true, detailBody = true, detailTitle = true, linkBtn = true },
    ["scroll:notes"] = { notesScroll = true },
    ["scroll:track"] = { trackBlock = true },
    ["scroll:cost"] = { costScroll = true },
    ["scroll:calc"] = { calcPanel = true },
    ["scroll:chain"] = { chain = true, chainRows = true },
  }
  local blocked = {
    list = true, filter = true, detail = true, chain = true, map = true, mapart = true, splitter = true,
  }
  for i = 1, #rects do
    local a = rects[i]
    if a.role == "scrollbar" or a.role == "scrollbtn" then
      local pref = a.name and a.name:match("^(scroll:[^:]+)")
      local own = pref and ownerName[pref]
      for j = 1, #rects do
        local b = rects[j]
        if b ~= a and (blocked[b.role] or (b.name and b.name:find("^row:"))) then
          local skipBar = (own and own[b.name]) or (b.role == "splitter" and pref == "scroll:list")
          if not skipBar and intersects(a, b) then
            local ow = math.min(a.x + a.w, b.x + b.w) - math.max(a.x, b.x)
            local oh = math.min(a.y + a.h, b.y + b.h) - math.max(a.y, b.y)
            if ow > 1 and oh > 1 then
              issues[#issues + 1] = { kind = "scrolloverlap", a = a.name, b = b.name, w = ow, h = oh }
            end
          end
        end
      end
    end
  end
  return issues
end

function ns.Layout_MapFitIssues(plan)
  local issues = {}
  local by = {}
  for i = 1, #(plan.rects or {}) do
    by[plan.rects[i].name] = plan.rects[i]
  end
  if not by.map then return issues end
  if not by.mapArt or not by.mapCanvas or not by.mapCoord or not by.mapTitle then
    issues[#issues + 1] = { kind = "mapfit", name = "map", message = "map panel is missing a fitted art rect, canvas, title, or coordinate line" }
    return issues
  end
  local function inside(inner, outer, slop)
    slop = slop or 0.6
    return inner.x >= outer.x - slop and inner.y >= outer.y - slop
      and inner.x + inner.w <= outer.x + outer.w + slop
      and inner.y + inner.h <= outer.y + outer.h + slop
  end
  if not inside(by.mapArt, by.mapCanvas) then
    issues[#issues + 1] = { kind = "mapfit", name = "mapArt", message = "map art overflows its canvas" }
  end
  if not inside(by.mapCanvas, by.map) or not inside(by.mapCoord, by.map) or not inside(by.mapTitle, by.map) then
    issues[#issues + 1] = { kind = "mapfit", name = "mapCanvas", message = "map canvas, title, or coordinate line sits outside the map panel" }
  end
  if by.mapExplorer and not inside(by.mapExplorer, by.map) then
    issues[#issues + 1] = {
      kind = "mapfit",
      name = "mapExplorer",
      message = "Explorer button sits outside the map panel",
    }
  end
  if not inside(by.map, { x = 0, y = 0, w = plan.winW, h = plan.winH }) then
    issues[#issues + 1] = { kind = "mapfit", name = "map", message = "map panel is cut off by the window edge" }
  end
  local artW = tonumber(by.mapArt.artW) or ns.LAYOUT_MAP_ART_W
  local artH = tonumber(by.mapArt.artH) or ns.LAYOUT_MAP_ART_H
  if by.mapArt.w > 1 and by.mapArt.h > 1 and artW > 0 and artH > 0 then
    local got = by.mapArt.w / by.mapArt.h
    local want = artW / artH
    if math.abs(got - want) > 0.02 then
      issues[#issues + 1] = { kind = "mapfit", name = "mapArt", message = "map art aspect was not kept" }
    end
  end
  return issues
end

function ns.Layout_Issues(plan)
  local issues = {}
  local ov = ns.Layout_Overlaps(plan.rects)
  for i = 1, #ov do
    issues[#issues + 1] = { kind = "overlap", a = ov[i][1], b = ov[i][2], w = ov[i][3], h = ov[i][4] }
  end
  local oo = ns.Layout_OutOfBounds(plan.rects, plan.winW, plan.winH)
  for i = 1, #oo do
    issues[#issues + 1] = { kind = "oob", name = oo[i][1], x = oo[i][2], y = oo[i][3], w = oo[i][4], h = oo[i][5] }
  end
  local cl = ns.Layout_ClippedLabels(plan.rects)
  for i = 1, #cl do
    issues[#issues + 1] = { kind = "clip", name = cl[i][1], label = cl[i][2], textW = cl[i][3], clipW = cl[i][4] }
  end
  local sc = ns.Layout_ScrollIssues(plan.rects)
  for i = 1, #sc do
    issues[#issues + 1] = sc[i]
  end
  local mf = ns.Layout_MapFitIssues(plan)
  for i = 1, #mf do
    issues[#issues + 1] = mf[i]
  end
  return issues
end

-- 0.3.14: fixed-size calculator keypad. Keys no longer stretch to fill
-- leftover height; leftover goes to the mats list. Edge padding is 12 px.
ns.LAYOUT_CALC_PAD = 12
ns.LAYOUT_CALC_KEY_GAP = 3
ns.LAYOUT_CALC_KEY_COLS = 5
ns.LAYOUT_CALC_KEY_ROWS = 5
ns.LAYOUT_CALC_KEYS_SETTING_H = 18
ns.LAYOUT_CALC_KEYS_SETTING_W = 126
ns.LAYOUT_CALC_KEY_DEFAULT = "Small"

function ns.Layout_CalcKeySizeName(name)
  if name == "Normal" then
    return "Normal"
  end
  return "Small"
end

function ns.Layout_CalcKeyCell(sizeName)
  if ns.Layout_CalcKeySizeName(sizeName) == "Normal" then
    return 26, 22
  end
  return 20, 18
end

-- Pack the keypad and mats list inside a calculator panel of size
-- panelW x panelH. chrome.yy is the y offset under the header / input /
-- result / action buttons (from the panel top). chrome.histH is any
-- history strip reserved under the mats list (0 when empty).
-- Key cell size is fixed; leftover height is assigned to the mats list.
function ns.Layout_CalcKeypad(panelW, panelH, sizeName, chrome)
  chrome = chrome or {}
  panelW = tonumber(panelW) or (ns.LAYOUT_CALC_W or 360)
  panelH = tonumber(panelH) or 200
  local pad = ns.LAYOUT_CALC_PAD or 12
  local gap = ns.LAYOUT_CALC_KEY_GAP or 3
  local cols = ns.LAYOUT_CALC_KEY_COLS or 5
  local rows = ns.LAYOUT_CALC_KEY_ROWS or 5
  local settingH = ns.LAYOUT_CALC_KEYS_SETTING_H or 18
  local size = ns.Layout_CalcKeySizeName(sizeName)
  local kw, kh = ns.Layout_CalcKeyCell(size)
  local keyW = kw * cols + gap * (cols - 1)
  local keysH = kh * rows + gap * (rows - 1)
  local eqW = kw * 2 + gap
  local eqH = kh
  if panelW < 80 then panelW = 80 end
  local innerX = pad
  local innerW = panelW - pad * 2
  if innerW < 40 then innerW = 40 end
  local yy = tonumber(chrome.yy) or 0
  local histH = tonumber(chrome.histH) or 0
  if histH < 0 then histH = 0 end
  local bottom = panelH - pad
  local remaining = bottom - yy
  if remaining < 60 then remaining = 60 end
  local minMats = 24
  local twoCol = (panelW >= 330)
    and (remaining >= (keysH + settingH + minMats))
    and ((innerW - keyW - 6) >= 80)
  local keysX, keysY, leftW, leftX, brY, brH, settingY, settingX
  leftX = innerX
  if twoCol then
    local settingW = ns.LAYOUT_CALC_KEYS_SETTING_W or 126
    local rightW = keyW
    if rightW < settingW then rightW = settingW end
    leftW = innerW - rightW - 6
    if leftW < 80 then leftW = 80 end
    -- Right-align the keypad and the Keys chips in the right column so
    -- they stay out of the mats list and inside the 12 px edge padding.
    settingX = panelW - pad - settingW
    if settingX < innerX + leftW + 6 then
      settingX = innerX + leftW + 6
    end
    keysX = panelW - pad - keyW
    if keysX < innerX + leftW + 6 then
      keysX = innerX + leftW + 6
    end
    settingY = yy
    keysY = yy + settingH
    brY = yy
    brH = remaining - histH - 3
    if brH < minMats then brH = minMats end
  else
    leftW = innerW
    keysX = innerX
    settingX = innerX
    brY = yy
    brH = remaining - histH - settingH - keysH - 6
    if brH < minMats then brH = minMats end
    settingY = yy + brH + 2 + histH
    keysY = settingY + settingH
  end
  -- Keep the keypad inside the 12 px edge padding even if the panel is short.
  if keysY + keysH > bottom then
    keysY = bottom - keysH
    if keysY < pad then keysY = pad end
    settingY = keysY - settingH
    if settingY < yy then settingY = yy end
  end
  if keysX + keyW > panelW - pad then
    keysX = panelW - pad - keyW
    if keysX < pad then keysX = pad end
  end
  return {
    pad = pad,
    gap = gap,
    size = size,
    kw = kw,
    kh = kh,
    eqW = eqW,
    eqH = eqH,
    keyW = keyW,
    keysH = keysH,
    cols = cols,
    rows = rows,
    twoCol = twoCol and true or false,
    innerX = innerX,
    innerW = innerW,
    keysX = keysX,
    keysY = keysY,
    leftX = leftX,
    leftW = leftW,
    brY = brY,
    brH = brH,
    settingH = settingH,
    settingX = settingX,
    settingY = settingY,
    remaining = remaining,
  }
end
