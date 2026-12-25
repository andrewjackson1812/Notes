-- ForeverPriceNotes 0.3.18: quest world UI (world map and minimap pins, edge arrows,
-- own tracker, tooltip lines, options, and the Find window). Logic: QuestWorldLogic.lua.
-- Rules kept (wow-addon-lessons): no setters on Blizzard frames, no AddDataProvider, no
-- OpenWorldMap / ShowUIPanel, no C_Map.SetUserWaypoint / C_SuperTrack, no SetPoint to
-- secure buttons; post-hooks only; data loads lazily and never in combat; every read
-- goes through issecretvalue; frames update only when their inputs change.
local _, ns = ...
local W = ns.QW

local U = { worldPins = {}, miniPins = {}, arrows = {}, rows = {}, findRows = {} }
ns.QWUI = U
local api = {}
local gen = 0            -- bumps when quest state changes; frames repaint on a new value
local logCache, logGen = {}, -1
local highlight          -- {kind, id} from the Find window
local genDirty = false   -- 0.20.0 C2b: coalesce quest-event gen bumps
local loadLatched = false
local loadCombatRetry = false
local loadSerial = 0
local LOAD_DELAY = 3
-- 0.20.0 C2: last minimap scalars, compared before any table or string key.
local miniMap, miniGen, miniObj, miniLow
local miniX, miniY, miniFacing, miniRadius, miniHalf, miniArrows
U.miniPlanN, U.miniDrawN, U.miniKeyN = 0, 0, 0

local TEX = [[Interface\AddOns\ForeverPriceNotes\Textures\]]

local function say(msg)
  if api.say then api.say(msg) else print("|cff66ccffNotes|r: " .. tostring(msg)) end
end
local plain = W.plain
local function getDB() return (api.getDB and api.getDB()) or ForeverPriceNotesDB end
local function settings() return W.Settings(getDB()) end
local function fill(tex, r, g, b, a)
  if not tex then return end
  if tex.SetColorTexture then tex:SetColorTexture(r, g, b, a or 1) else tex:SetTexture(r, g, b, a or 1) end
end
local function fontObject(fs, name)
  if fs and fs.SetFontObject and _G[name] then pcall(fs.SetFontObject, fs, _G[name]) end
end
local function inCombat() return ns.IsInCombat and ns.IsInCombat() or false end
local function now() return tonumber((W.pc(GetTime))) or 0 end

function ns.QWUI_Bump() gen = gen + 1 end

local function anyLayerOn(s)
  return W.LayerOn(s, "worldMap") or W.LayerOn(s, "minimap") or W.LayerOn(s, "objectives")
    or W.LayerOn(s, "tracker") or W.LayerOn(s, "tooltips")
end

-- Delayed load runs only when a map, minimap, or tracker layer is on.
local function loadLayersOn(s)
  return s and (W.LayerOn(s, "worldMap") or W.LayerOn(s, "minimap") or W.LayerOn(s, "tracker"))
end

local function dataReady()
  return W.SpawnData() ~= nil and ns.Quest_IsLoaded and ns.Quest_IsLoaded()
end
U.dataReady = dataReady

local function combatLoadErr(err)
  return type(err) == "string" and err:find("out of combat", 1, true) ~= nil
end

local function latchLoadFailure()
  if dataReady() or inCombat() then return end
  local qerr = ns.Quest_LoadError and ns.Quest_LoadError() or nil
  local serr = W.SpawnError and W.SpawnError() or nil
  if combatLoadErr(qerr) or combatLoadErr(serr) then return end
  loadLatched = true
  U.loadLatched = true
end

-- Load quest + spawn data once, out of combat, only when a layer needs it.
-- Ticker and tooltip paths never call this (0.20.0 C1).
local function ensureData()
  if dataReady() then return true end
  if loadLatched then return false end
  if inCombat() then return false end
  local s = settings()
  if not s or not anyLayerOn(s) then return false end
  if ns.Quest_EnsureLoaded and not ns.Quest_EnsureLoaded() then
    latchLoadFailure()
    return false
  end
  if not W.EnsureSpawns() then
    if not U.warned then U.warned = true; say(W.SpawnError() or "Spawn data did not load.") end
    latchLoadFailure()
    return false
  end
  if ns.Quest_RefreshCompletion then pcall(ns.Quest_RefreshCompletion) end
  return true
end
U.ensureData = ensureData

local function inInstance()
  return W.pc(rawget(_G, "IsInInstance")) == true
end

local function tryScheduledLoad()
  if dataReady() or loadLatched then return end
  local s = settings()
  if not loadLayersOn(s) then return end
  if inInstance() then return end
  if inCombat() then
    loadCombatRetry = true
    U.loadCombatRetry = true
    return
  end
  if ensureData() then
    U.worldKey, U.trackerKey = nil, nil
    miniMap = nil
  end
end

local function scheduleDelayedLoad()
  loadSerial = loadSerial + 1
  local serial = loadSerial
  local function fire()
    if serial ~= loadSerial then return end
    tryScheduledLoad()
  end
  local timer = rawget(_G, "C_Timer")
  if timer and timer.After then
    timer.After(LOAD_DELAY, fire)
  else
    U.loadDueAt = now() + LOAD_DELAY
    U.loadFire = fire
  end
end

-- Quests tab: clear the failure latch and retry the load once.
function ns.QWUI_RetryLoad()
  loadLatched = false
  U.loadLatched = false
  U.warned = false
  return ensureData()
end

local function markGenDirty()
  genDirty = true
end

local function flushGen()
  if not genDirty then return end
  genDirty = false
  gen = gen + 1
  if ns.Map_IsArtOnly and ns.Map_IsArtOnly() and ns.Map_IsVisible and ns.Map_IsVisible() and ns.Map_PaintBossPins then
    pcall(ns.Map_PaintBossPins)
  end
end

function ns.QWUI_Gen()
  return gen
end

local function log()
  if logGen ~= gen then
    logCache = W.LogEntries()
    logGen = gen
  end
  return logCache
end

-- ---------------------------------------------------------------- pin textures

local function pinTexture(p)
  if p.kind == "turnin" then return TEX .. "QWTurnin" end
  if p.kind == "avail" then
    if p.low then return TEX .. "QWLow" end
    if p.rep then return TEX .. "QWRepeat" end
    return TEX .. "QWAvail"
  end
  return TEX .. "QWDot"
end

local function pinColor(p)
  if p.kind == "find" then return 0.3, 0.8, 1 end
  if p.kind == "obj" then
    local q = p.quest or 0
    local hue = (q * 0.618) % 1
    -- simple hue to rgb, bright
    local r = math.abs(hue * 6 - 3) - 1
    local g = 2 - math.abs(hue * 6 - 2)
    local b = 2 - math.abs(hue * 6 - 4)
    local function c(v) return math.max(0.25, math.min(1, v)) end
    return c(r), c(g), c(b)
  end
  return 1, 1, 1
end

local function questTitle(qid)
  local lg = log()
  for i = 1, #lg do if lg[i].id == qid and lg[i].title then return lg[i].title end end
  local q = ns.Quest_Get and ns.Quest_Get(qid)
  return (q and q.n) or "Unnamed quest"
end

local function pinTooltip(self)
  local p = self.fpnQW
  if not p or not GameTooltip then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  local who = p.entity and W.Name(p.entity[1], p.entity[2]) or "?"
  if GameTooltip.SetText then GameTooltip:SetText(who) end
  if p.kind == "avail" then
    for i = 1, math.min(#p.quests, 8) do
      local q = ns.Quest_Get and ns.Quest_Get(p.quests[i])
      GameTooltip:AddLine("! " .. ((q and q.n) or "Unnamed quest") .. ((q and q.lv) and (" (" .. q.lv .. ")") or ""), 1, 0.82, 0)
    end
  elseif p.kind == "turnin" then
    GameTooltip:AddLine("? " .. questTitle(p.quest) .. " — ready to turn in", 1, 0.82, 0)
  elseif p.kind == "obj" then
    GameTooltip:AddLine(questTitle(p.quest), 1, 0.82, 0)
    if p.label then GameTooltip:AddLine("   " .. p.label, 1, 1, 1) end
  elseif p.kind == "find" then
    GameTooltip:AddLine("Find result", 0.3, 0.8, 1)
  end
  GameTooltip:AddLine("Notes", 0.4, 0.8, 1)
  GameTooltip:Show()
end

local function newPin(parent, size)
  local b = CreateFrame("Frame", nil, parent)
  b:SetWidth(size); b:SetHeight(size)
  local t = b:CreateTexture(nil, "OVERLAY")
  t:SetAllPoints(b)
  b.fpnTex = t
  b:EnableMouse(true)
  b:SetScript("OnEnter", pinTooltip)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return b
end

local function paintPin(b, p, size)
  if b.fpnQW == p and b.fpnSize == size then return end
  b.fpnQW, b.fpnSize = p, size
  local s = (p.kind == "obj" or p.kind == "find") and math.floor(size * 0.6) or size
  b:SetWidth(s); b:SetHeight(s)
  local path = pinTexture(p)
  if b.fpnPath ~= path then b.fpnTex:SetTexture(path); b.fpnPath = path end
  local r, g, bl = pinColor(p)
  if b.fpnTex.SetVertexColor then b.fpnTex:SetVertexColor(r, g, bl, 1) end
end

-- ---------------------------------------------------------------- world map

local function worldCanvas()
  local wm = rawget(_G, "WorldMapFrame")
  local sc = wm and rawget(wm, "ScrollContainer")
  return sc and rawget(sc, "Child"), wm, sc
end

local function worldMapID(wm)
  local id = tonumber(plain(rawget(wm, "mapID")))
  if id then return id end
  if wm.GetMapID then
    local v = W.pc(wm.GetMapID, wm)
    return tonumber(v)
  end
  return nil
end

local function hideAll(pool) for i = 1, #pool do pool[i]:Hide() end end

function U.RefreshWorld(force)
  flushGen()
  local s = settings()
  local canvas, wm, sc = worldCanvas()
  local on = s and (W.LayerOn(s, "worldMap") or W.LayerOn(s, "objectives"))
  if not on or not canvas or not wm or not (W.pc(wm.IsShown, wm)) then
    hideAll(U.worldPins); U.worldKey = nil
    return
  end
  local mapID = worldMapID(wm)
  local cs = tonumber((W.pc(sc.GetCanvasScale, sc))) or 1
  if cs <= 0 then cs = 1 end
  local w = tonumber((W.pc(canvas.GetWidth, canvas))) or 0
  local h = tonumber((W.pc(canvas.GetHeight, canvas))) or 0
  local key = table.concat({ tostring(mapID), cs, w, h, gen, s.iconSize, s.mapPinCap,
    tostring(s.worldMap), tostring(s.objectives), tostring(s.lowLevel), highlight and (highlight[1] .. highlight[2]) or "" }, ":")
  if key == U.worldKey and not force then return end
  if not mapID or w <= 0 or h <= 0 or not ensureData() then hideAll(U.worldPins); return end
  U.worldKey = key
  local ctx = W.Context()
  local pins, stats = W.PlanMap(mapID, ctx, s, {
    log = log(), objectives = W.LayerOn(s, "objectives"), givers = W.LayerOn(s, "worldMap"),
    highlight = highlight, cap = s.mapPinCap,
  })
  U.lastWorldStats = stats
  local inv = 1 / cs
  for i = 1, math.max(#pins, #U.worldPins) do
    local p = pins[i]
    local b = U.worldPins[i]
    if p then
      if not b then b = newPin(canvas, s.iconSize); U.worldPins[i] = b end
      paintPin(b, p, s.iconSize)
      if b.SetScale then b:SetScale(inv) end
      b:ClearAllPoints()
      b:SetPoint("CENTER", canvas, "TOPLEFT", (p.x / 100 * w) / inv, -(p.y / 100 * h) / inv)
      if b.SetFrameStrata then b:SetFrameStrata("HIGH") end
      b:Show()
    elseif b then
      b:Hide(); b.fpnQW = nil
    end
  end
end

-- ---------------------------------------------------------------- minimap

local function playerPos()
  if not C_Map then return nil end
  local m = tonumber((W.pc(C_Map.GetBestMapForUnit, "player")))
  if not m then return nil end
  local pos = W.pc(C_Map.GetPlayerMapPosition, m, "player")
  if not pos or W.isSecret(pos) then return nil end
  local x, y
  if pos.GetXY then x, y = W.pc(pos.GetXY, pos) else x, y = plain(pos.x), plain(pos.y) end
  x, y = tonumber(x), tonumber(y)
  if not x or not y or (x == 0 and y == 0) then return nil end
  return m, x * 100, y * 100
end

local function rotateOn()
  local v = W.pc(GetCVar, "rotateMinimap")
  return v == "1" or v == 1
end

function U.RefreshMinimap()
  flushGen()
  local s = settings()
  local mm = rawget(_G, "Minimap")
  local on = s and mm and (W.LayerOn(s, "minimap"))
  if not on then hideAll(U.miniPins); hideAll(U.arrows); U.miniKey = nil; miniMap = nil; return end
  local m, px, py = playerPos()
  -- 0.20.0 C1: read-only. Never LoadAddOn from the 0.1 s ticker.
  if not m or not dataReady() then hideAll(U.miniPins); hideAll(U.arrows); U.miniKey = nil; miniMap = nil; return end
  local radius = tonumber((W.pc(C_Minimap and C_Minimap.GetViewRadius)))
  local halfPx = (tonumber((W.pc(mm.GetWidth, mm))) or 140) / 2   -- the Minimap's own size (lesson 30)
  local rotate = rotateOn()
  local facing = rotate and tonumber((W.pc(GetPlayerFacing))) or 0
  local objectives, lowLevel, edgeArrows = s.objectives, s.lowLevel, s.edgeArrows
  -- 0.20.0 C2: compare scalars before allocating a plan table or a string key.
  if miniMap == m and miniGen == gen and miniObj == objectives and miniLow == lowLevel
      and miniX == px and miniY == py and miniFacing == facing
      and miniRadius == radius and miniHalf == halfPx and miniArrows == edgeArrows then
    return
  end
  U.miniKeyN = (U.miniKeyN or 0) + 1
  local planChanged = miniMap ~= m or miniGen ~= gen or miniObj ~= objectives or miniLow ~= lowLevel
  miniMap, miniGen, miniObj, miniLow = m, gen, objectives, lowLevel
  miniX, miniY, miniFacing = px, py, facing
  miniRadius, miniHalf, miniArrows = radius, halfPx, edgeArrows
  if planChanged or not U.miniPins_plan then
    U.miniPlanN = (U.miniPlanN or 0) + 1
    U.miniPins_plan = W.PlanMap(m, W.Context(), s, { log = log(), objectives = W.LayerOn(s, "objectives"), cap = W.MAP_PIN_HARD_CAP })
    local ww, wh = W.pc(C_Map.GetMapWorldSize, m)
    U.miniWorld = { tonumber(ww), tonumber(wh) }
  end
  U.miniDrawN = (U.miniDrawN or 0) + 1
  if not radius or not U.miniWorld or not U.miniWorld[1] then hideAll(U.miniPins); hideAll(U.arrows); return end
  local inside, arrows = W.PlanMinimap(U.miniPins_plan, { x = px, y = py },
    { worldW = U.miniWorld[1], worldH = U.miniWorld[2], radius = radius, halfPx = halfPx, rotate = rotate, facing = facing },
    s, s.edgeArrows == true)
  local size = math.max(10, s.iconSize - 4)
  for i = 1, math.max(#inside, #U.miniPins) do
    local e = inside[i]
    local b = U.miniPins[i]
    if e then
      if not b then b = newPin(mm, size); U.miniPins[i] = b end
      paintPin(b, e.pin, size)
      b:ClearAllPoints()
      b:SetPoint("CENTER", mm, "CENTER", e.dx, e.dy)
      b:Show()
    elseif b then
      b:Hide(); b.fpnQW = nil
    end
  end
  for i = 1, W.ARROW_CAP do
    local a = arrows[i]
    local b = U.arrows[i]
    if a then
      if not b then
        b = newPin(mm, 14)
        b.fpnTex:SetTexture(TEX .. "QWArrow")
        U.arrows[i] = b
      end
      b.fpnQW = a.pin
      local r, g, bl = pinColor(a.pin)
      if a.pin.kind == "turnin" then r, g, bl = 1, 0.82, 0 end
      if b.fpnTex.SetVertexColor then b.fpnTex:SetVertexColor(r, g, bl, 1) end
      if b.fpnTex.SetRotation then b.fpnTex:SetRotation(a.angle) end
      b:ClearAllPoints()
      b:SetPoint("CENTER", mm, "CENTER", a.ax, a.ay)
      b:Show()
    elseif b then
      b:Hide()
    end
  end
end

-- ---------------------------------------------------------------- tracker

local function saveTrackerPos(f)
  local s = settings()
  if not s or not f.GetPoint then return end
  local point, _, rel, x, y = f:GetPoint(1)
  if type(point) == "string" and type(x) == "number" then s.trackerPos = { point, rel, x, y } end
end

local function buildTracker()
  if U.tracker then return U.tracker end
  local f = CreateFrame("Frame", "ForeverPriceNotesQuestTracker", UIParent)
  f:SetWidth(260); f:SetHeight(60)
  f:SetFrameStrata("MEDIUM")
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:SetMovable(true)
  local s = settings()
  local pos = s and s.trackerPos
  if type(pos) == "table" and type(pos[1]) == "string" then
    f:SetPoint(pos[1], UIParent, pos[2] or pos[1], tonumber(pos[3]) or 0, tonumber(pos[4]) or 0)
  else
    f:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -60, -260)
  end
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fill(bg, 0, 0, 0, 0.35)
  local titleBar = CreateFrame("Frame", "ForeverPriceNotesQuestTrackerTitle", f)
  titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
  titleBar:SetHeight(20)
  titleBar:EnableMouse(true)
  titleBar:RegisterForDrag("LeftButton")
  titleBar:SetScript("OnDragStart", function() f:StartMoving() end)
  titleBar:SetScript("OnDragStop", function() f:StopMovingOrSizing(); saveTrackerPos(f) end)
  local tbg = titleBar:CreateTexture(nil, "BORDER")
  tbg:SetAllPoints(titleBar)
  fill(tbg, 0.15, 0.15, 0.2, 0.9)
  local title = titleBar:CreateFontString(nil, "OVERLAY")
  fontObject(title, "GameFontNormalSmall")
  title:SetPoint("LEFT", titleBar, "LEFT", 6, 0)
  title:SetText("Quests")
  U.trackerTitle = title
  local function tbtn(text, x, tip, onClick)
    -- Parented to the title bar at a higher frame level, so the bar never eats the click (lesson 36).
    local b = CreateFrame("Button", nil, titleBar)
    b:SetWidth(18); b:SetHeight(18)
    b:SetPoint("RIGHT", titleBar, "RIGHT", x, 0)
    if b.SetFrameLevel then b:SetFrameLevel((titleBar:GetFrameLevel() or 1) + 5) end
    local fs = b:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontNormalSmall")
    fs:SetPoint("CENTER")
    fs:SetText(text)
    b.fpnLabel = fs
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      if GameTooltip.SetText then GameTooltip:SetText(tip) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return b
  end
  U.trackerClose = tbtn("X", -2, "Hide the tracker (/pnotes tracker to show it again)", function()
    local st = settings()
    if st then st.tracker = false end
    f:Hide()
    say("Tracker hidden. /pnotes tracker shows it again.")
  end)
  U.trackerGear = tbtn("*", -22, "Quest options", function() ns.QWUI_ToggleOptions() end)
  U.trackerCollapse = tbtn("-", -42, "Collapse or expand", function()
    local st = settings()
    if st then st.trackerCollapsed = not st.trackerCollapsed end
    U.trackerKey = nil
    U.RefreshTracker()
  end)
  f.fpnTitleBar = titleBar
  U.tracker = f
  return f
end

local function trackerRow(i)
  local r = U.rows[i]
  if r then return r end
  local f = U.tracker
  r = CreateFrame("Button", nil, f)
  r:SetHeight(14)
  r:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -22 - (i - 1) * 14)
  r:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -22 - (i - 1) * 14)
  local fs = r:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontHighlightSmall")
  fs:SetPoint("LEFT", r, "LEFT", 0, 0)
  fs:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  fs:SetJustifyH("LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  r.fpnLabel = fs
  if r.RegisterForClicks then r:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  r:SetScript("OnClick", function(self, button)
    local qid = self.fpnQuest
    if not qid then return end
    if button == "RightButton" or (IsShiftKeyDown and (W.pc(IsShiftKeyDown))) then
      local st = settings()
      if st then st.untracked[qid] = true end
      U.trackerKey = nil
      U.RefreshTracker()
      say("Untracked " .. questTitle(qid) .. ". /pnotes tracker reset tracks all again.")
    elseif ns.Quests_OpenTo then
      ns.Quests_OpenTo(qid)
    end
  end)
  U.rows[i] = r
  return r
end

function U.RefreshTracker()
  flushGen()
  local s = settings()
  if not s or not W.LayerOn(s, "tracker") then
    if U.tracker then U.tracker:Hide() end
    U.trackerKey = nil
    return
  end
  -- 0.20.0 C1: read-only. Never LoadAddOn from the 0.5 s ticker.
  if not dataReady() then return end
  local f = buildTracker()
  local key = table.concat({ gen, tostring(s.trackerCollapsed), tostring(next(s.untracked)) }, ":")
  if key == U.trackerKey and f:IsShown() then return end
  U.trackerKey = key
  local lg = log()
  local rows = s.trackerCollapsed and {} or W.TrackerRows(lg, s, W.Context())
  U.trackerTitle:SetText(string.format("Quests (%d)", #lg))
  if U.trackerCollapse.fpnLabel then U.trackerCollapse.fpnLabel:SetText(s.trackerCollapsed and "+" or "-") end
  for i = 1, math.max(#rows, #U.rows) do
    local row = rows[i]
    if row then
      local r = trackerRow(i)
      r.fpnQuest = row.quest
      local txt = row.kind == "quest" and row.text or ("  " .. row.text)
      r.fpnLabel:SetText(txt)
      r.fpnLabel:SetTextColor(row.color[1], row.color[2], row.color[3])
      r:Show()
    elseif U.rows[i] then
      U.rows[i]:Hide(); U.rows[i].fpnQuest = nil
    end
  end
  f:SetHeight(24 + #rows * 14)
  f:Show()
end

-- ---------------------------------------------------------------- tooltips

local function lineTypes()
  local e = rawget(_G, "Enum")
  local lt = e and rawget(e, "TooltipDataLineType")
  if type(lt) ~= "table" then return {} end
  local t = {}
  for _, k in ipairs({ "QuestTitle", "QuestObjective", "QuestPlayer" }) do
    local v = rawget(lt, k)
    if v ~= nil then t[v] = true end
  end
  return t
end

-- Returns readable, hasNative. Any secret line or field: unreadable (skip entirely).
local function scanLines(data)
  local lines = rawget(data, "lines")
  if lines == nil then return true, false end
  if W.isSecret(lines) or type(lines) ~= "table" then return false, false end
  local native = lineTypes()
  local has = false
  for i = 1, #lines do
    local l = lines[i]
    if W.isSecret(l) then return false, false end
    if type(l) == "table" then
      local ty = rawget(l, "type")
      if W.isSecret(ty) then return false, false end
      if ty ~= nil and native[ty] then has = true end
    end
  end
  return true, has
end

-- Per-tooltip "already added" state lives in our own weak table, never as
-- fields on Blizzard's GameTooltip (lessons 1 and 62).
local tipDone = setmetatable({}, { __mode = "k" })

local function addLines(tip, data, lines)
  if #lines == 0 then return end
  -- One block per tooltip build: the client rebuilds tooltips from scratch, so a repeat
  -- call on the same data and line count is a duplicate (lesson 2).
  local n = tonumber((W.pc(tip.NumLines, tip))) or 0
  local last = tipDone[tip]
  if last and last.data == data and last.n == n then return end
  for i = 1, #lines do
    local l = lines[i]
    tip:AddLine(l[1], l[2], l[3], l[4])
  end
  tipDone[tip] = { data = data, n = tonumber((W.pc(tip.NumLines, tip))) or 0 }
  -- No tip:Show() here: TooltipDataHandler.lua:298-300 calls self:Show() right
  -- after the post-calls; showing it from addon code would run the tooltip's
  -- OnShow (padding, narration fields) tainted (lesson 62).
end

local function tooltipOK(tip, data)
  if tip ~= rawget(_G, "GameTooltip") then return false end
  if type(data) ~= "table" or W.isSecret(data) then return false end
  local inInst = W.pc(IsInInstance)
  if inInst == true then return false end   -- instance unit data is secret on Forever
  local s = settings()
  if not s or not W.LayerOn(s, "tooltips") then return false end
  -- 0.20.0 C1: tooltips never LoadAddOn. Draw nothing until data is already in memory.
  if not dataReady() then return false end
  return true
end

function U.OnUnitTooltip(tip, data)
  if not tooltipOK(tip, data) then return end
  local guid = rawget(data, "guid")
  if W.isSecret(guid) then return end
  local npcId = W.NpcIdFromGuid(guid)
  if not npcId then return end
  local readable, native = scanLines(data)
  if not readable then return end
  addLines(tip, data, W.UnitLines(npcId, log(), native))
end

function U.OnItemTooltip(tip, data)
  if not tooltipOK(tip, data) then return end
  local id = rawget(data, "id")
  if W.isSecret(id) then return end
  id = tonumber(id)
  if not id then return end
  local D = W.SpawnData()
  if not (D and D.i and D.i[id]) then return end
  addLines(tip, data, W.ItemLines(id, log()))
end

function U.OnObjectTooltip(tip, data)
  if not tooltipOK(tip, data) then return end
  local readable, native = scanLines(data)
  if not readable or native then return end
  local lines = rawget(data, "lines")
  local first = type(lines) == "table" and lines[1]
  local name = type(first) == "table" and plain(rawget(first, "leftText")) or nil
  if type(name) ~= "string" then return end
  local m = playerPos()
  addLines(tip, data, W.ObjectLines(name, log(), m))
end

local function installTooltips()
  if U.tipsInstalled then return end
  local tdp = rawget(_G, "TooltipDataProcessor")
  local e = rawget(_G, "Enum")
  local tt = e and rawget(e, "TooltipDataType")
  if type(tdp) ~= "table" or type(tdp.AddTooltipPostCall) ~= "function" or type(tt) ~= "table" then return end
  U.tipsInstalled = true
  local function reg(kind, fn)
    local v = rawget(tt, kind)
    if v ~= nil then
      pcall(tdp.AddTooltipPostCall, v, function(tip, data) pcall(fn, tip, data) end)
    end
  end
  reg("Unit", U.OnUnitTooltip)
  reg("Item", U.OnItemTooltip)
  reg("Object", U.OnObjectTooltip)
end

-- ---------------------------------------------------------------- windows (options, find)

local function buildWindow(name, titleText, w, h)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetWidth(w); f:SetHeight(h)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 60)
  f:SetFrameStrata("DIALOG")
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:SetMovable(true)
  f:EnableMouse(true)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fill(bg, 0.04, 0.04, 0.06, 0.96)
  local titleBar = CreateFrame("Frame", name .. "Title", f)
  titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
  titleBar:SetHeight(24)
  titleBar:EnableMouse(true)
  titleBar:RegisterForDrag("LeftButton")
  titleBar:SetScript("OnDragStart", function() f:StartMoving() end)
  titleBar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)
  local tbg = titleBar:CreateTexture(nil, "BORDER")
  tbg:SetAllPoints(titleBar)
  fill(tbg, 0.15, 0.15, 0.2, 1)
  local title = titleBar:CreateFontString(nil, "OVERLAY")
  fontObject(title, "GameFontNormal")
  title:SetPoint("LEFT", titleBar, "LEFT", 10, 0)
  title:SetText(titleText)
  local close = CreateFrame("Button", nil, titleBar)
  close:SetWidth(24); close:SetHeight(24)
  close:SetPoint("TOPRIGHT", titleBar, "TOPRIGHT", 0, 0)
  if close.SetFrameLevel then close:SetFrameLevel((titleBar:GetFrameLevel() or 1) + 5) end
  local cfs = close:CreateFontString(nil, "OVERLAY")
  fontObject(cfs, "GameFontNormal")
  cfs:SetPoint("CENTER")
  cfs:SetText("X")
  close:SetScript("OnClick", function() f:Hide() end)
  f.fpnClose = close
  f.fpnTitleBar = titleBar
  if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = name end
  f:Hide()
  return f
end

local OPTION_ROWS = {
  { "worldMap", "Quest givers on the world map (! and ?)" },
  { "minimap", "Quest pins on the minimap" },
  { "objectives", "Objective spawns (mobs, objects, item drops)" },
  { "edgeArrows", "Minimap edge arrows (up to 6)" },
  { "lowLevel", "Show gray (low-level) quests" },
  { "tracker", "Notes quest tracker" },
  { "tooltips", "Quest lines in mob, item, and object tooltips" },
  { "hideBlizzTracker", "Hide Blizzard's quest tracker (restores its watches when off)" },
  { "preview", "Run these even while Questie is loaded (preview)" },
}
U.OPTION_ROWS = OPTION_ROWS

local function applyAll()
  U.worldKey, U.miniKey, U.miniPlanKey, U.trackerKey = nil, nil, nil, nil
  miniMap = nil
  genDirty = false
  gen = gen + 1
  U.RefreshWorld(true)
  U.RefreshMinimap()
  U.RefreshTracker()
end

function ns.QWUI_SetOption(key, value)
  local s = settings()
  if not s or W.DEFAULTS[key] == nil then return false end
  if type(W.DEFAULTS[key]) == "boolean" then value = value and true or false end
  if s[key] == value then return true end
  s[key] = value
  if key == "hideBlizzTracker" then
    if inCombat() then
      U.watchPending = true
      say("Blizzard tracker change waits until combat ends.")
    else
      W.ApplyBlizzWatches(s)
    end
  end
  if U.opts and U.opts:IsShown() then U.PaintOptions() end
  -- 0.20.0 S1: turning a map/minimap/tracker layer on mid-session loads data
  -- with the same combat, instance, and failure-latch rules as the delayed load.
  if value == true and (key == "worldMap" or key == "minimap" or key == "tracker") then
    tryScheduledLoad()
  end
  applyAll()
  return true
end

function U.PaintOptions()
  local s = settings()
  if not s or not U.opts then return end
  for i = 1, #OPTION_ROWS do
    local cb = U.optChecks[i]
    if cb and cb.SetChecked then cb:SetChecked(s[OPTION_ROWS[i][1]] == true) end
  end
  local cg = ns.calcGoldSettings and ns.calcGoldSettings(getDB())
  if cg and U.cutBox then
    if not (U.cutBox.HasFocus and U.cutBox:HasFocus()) then U.cutBox:SetText(tostring(cg.cutPct)) end
    U.oreCheck:SetChecked(cg.ore == true)
    U.hoursBtn.fpnLabel:SetText("Deposit: " .. cg.hours .. "h")
  end
  U.capLabel:SetText("Map pin cap: " .. s.mapPinCap .. " (max " .. W.MAP_PIN_HARD_CAP .. ")")
  local q = W.QuestieLoaded()
  U.questieNote:SetText(q and (s.preview and "Questie is loaded: preview on (both draw)." or "Questie is loaded: these stay paused until you remove it.") or "Questie is not loaded.")
end

local function buildOptions()
  if U.opts then return U.opts end
  local f = buildWindow("ForeverPriceNotesQuestOptions", "Notes - Quest options", 440, 24 + #OPTION_ROWS * 24 + 150)
  U.opts = f
  U.optChecks = {}
  for i = 1, #OPTION_ROWS do
    local key, label = OPTION_ROWS[i][1], OPTION_ROWS[i][2]
    local cb = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
    cb:SetWidth(22); cb:SetHeight(22)
    cb:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -28 - (i - 1) * 24)
    local fs = f:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", cb, "RIGHT", 4, 0)
    fs:SetPoint("RIGHT", f, "RIGHT", -10, 0)
    fs:SetJustifyH("LEFT")
    fs:SetText(label)
    cb:SetScript("OnClick", function(self) ns.QWUI_SetOption(key, self:GetChecked() and true or false) end)
    U.optChecks[i] = cb
  end
  local y = -28 - #OPTION_ROWS * 24 - 4
  local capL = f:CreateFontString(nil, "OVERLAY")
  fontObject(capL, "GameFontHighlightSmall")
  capL:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y - 4)
  U.capLabel = capL
  local function small(text, x, yy, w, onClick)
    local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    b:SetWidth(w); b:SetHeight(20)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", x, yy)
    b:SetText(text)
    b.fpnLabel = { SetText = function(_, t) b:SetText(t) end }
    b:SetScript("OnClick", onClick)
    return b
  end
  small("-50", 250, y, 50, function()
    local s = settings(); s.mapPinCap = math.max(20, s.mapPinCap - 50); W.Settings(getDB()); applyAll(); U.PaintOptions()
  end)
  small("+50", 304, y, 50, function()
    local s = settings(); s.mapPinCap = s.mapPinCap + 50; W.Settings(getDB()); applyAll(); U.PaintOptions()
  end)
  y = y - 30
  local hdr = f:CreateFontString(nil, "OVERLAY")
  fontObject(hdr, "GameFontNormal")
  hdr:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)
  hdr:SetText("Calculator gold prices (house 111)")
  y = y - 22
  local cutL = f:CreateFontString(nil, "OVERLAY")
  fontObject(cutL, "GameFontHighlightSmall")
  cutL:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y - 4)
  cutL:SetText(ns.CALC_CUT_LABEL or "AH cut %")
  local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  box:SetWidth(40); box:SetHeight(20)
  box:SetPoint("TOPLEFT", f, "TOPLEFT", 330, y)
  if box.SetAutoFocus then box:SetAutoFocus(false) end   -- lesson 19
  if box.SetNumeric then box:SetNumeric(false) end
  box:SetScript("OnEnterPressed", function(self)
    local cg = ns.calcGoldSettings(getDB())
    local v = tonumber(self:GetText())
    if v and v >= 0 and v <= 50 then cg.cutPct = v else say("The AH cut must be a number from 0 to 50.") end
    self:ClearFocus()
    U.PaintOptions()
    if ns.Calc_Refresh then pcall(ns.Calc_Refresh) end
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus(); U.PaintOptions() end)
  U.cutBox = box
  y = y - 26
  local ore = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
  ore:SetWidth(22); ore:SetHeight(22)
  ore:SetPoint("TOPLEFT", f, "TOPLEFT", 10, y)
  local oreL = f:CreateFontString(nil, "OVERLAY")
  fontObject(oreL, "GameFontHighlightSmall")
  oreL:SetPoint("LEFT", ore, "RIGHT", 4, 0)
  oreL:SetText("Make sub-parts when cheaper (bars from ore, stones)")
  ore:SetScript("OnClick", function(self)
    local cg = ns.calcGoldSettings(getDB()); cg.ore = self:GetChecked() and true or false
    if ns.Calc_Refresh then pcall(ns.Calc_Refresh) end
  end)
  U.oreCheck = ore
  U.hoursBtn = small("Deposit: 24h", 300, y, 120, function()
    local cg = ns.calcGoldSettings(getDB())
    cg.hours = (cg.hours == 2) and 8 or ((cg.hours == 8) and 24 or 2)
    U.PaintOptions()
    if ns.Calc_Refresh then pcall(ns.Calc_Refresh) end
  end)
  y = y - 28
  local note = f:CreateFontString(nil, "OVERLAY")
  fontObject(note, "GameFontDisableSmall")
  note:SetPoint("TOPLEFT", f, "TOPLEFT", 14, y)
  note:SetPoint("RIGHT", f, "RIGHT", -10, 0)
  note:SetJustifyH("LEFT")
  U.questieNote = note
  f:SetScript("OnShow", function() U.PaintOptions() end)
  f:SetScript("OnHide", function()
    local cutBox = U.cutBox
    if cutBox and cutBox.HasFocus and cutBox:HasFocus() then cutBox:ClearFocus() end
  end)
  return f
end

function ns.QWUI_ToggleOptions()
  local f = buildOptions()
  if f:IsShown() then f:Hide() else f:Show(); U.PaintOptions() end
end

-- Find window
local FIND_ROWS = 16

local function showEntity(kind, id)
  if kind == "q" then
    if ns.Quests_OpenTo then ns.Quests_OpenTo(id) end
    return
  end
  -- 0.3.41: one pin path for Find and the Quests-tab search (ns.QS), with
  -- honest kinds: these are "Search result" pins, never "Pickup" (0.3.40
  -- labeled every Find spawn "Pickup"). Items pin all droppers/containers.
  local QS = ns.QS
  local name = W.Name(kind, id) or "That"
  local plan = QS and QS.PlanHit(kind, { id }, name) or nil
  if not plan or #plan.pins == 0 or not plan.area then say(name .. " has no known spawn."); return end
  highlight = (kind == "i") and nil or { kind, id }
  applyAll()
  local m = plan.map
  if m and api.showWindow then pcall(api.showWindow) end
  if m and ns.Map_ShowAt then pcall(ns.Map_ShowAt, m, plan.x, plan.y, true) end
  if m and ns.Map_SetQuestPins then pcall(ns.Map_SetQuestPins, plan.pins, plan.shades) end
  local zname = QS.ZoneName(plan.area)
  say(string.format("%s: %s %.1f %.1f (pinned on the Notes map; your world map shows it on that zone).", name, zname, plan.x or 0, plan.y or 0))
end

-- 0.3.41: the Quests-tab search highlights the same entity on the world map
-- and minimap layer (when that layer is on). nil clears it.
function ns.QWUI_Highlight(kind, id)
  if kind == "n" or kind == "o" then highlight = { kind, id } else highlight = nil end
  applyAll()
end

local function paintFind()
  local f = U.find
  if not f then return end
  local res = U.findRes or { quests = {}, npcs = {}, objects = {}, items = {} }
  local list = {}
  for _, id in ipairs(res.quests) do
    local q = ns.Quest_Get(id)
    list[#list + 1] = { "q", id, string.format("Quest: %s (%s)  [%s]", q and q.n or "Unnamed quest", q and q.lv or "?", ns.Quest_Status and ns.Quest_Status(id) or "") }
  end
  for _, e in ipairs(res.npcs) do list[#list + 1] = { "n", e.id, string.format("NPC: %s  (%d %s)", W.Name("n", e.id) or "Unnamed creature", e.spawns, e.spawns == 1 and "spawn" or "spawns") } end
  for _, e in ipairs(res.objects) do list[#list + 1] = { "o", e.id, string.format("Object: %s  (%d %s)", W.Name("o", e.id) or "Unnamed object", e.spawns, e.spawns == 1 and "spawn" or "spawns") } end
  for _, e in ipairs(res.items) do list[#list + 1] = { "i", e.id, string.format("Quest item: %s  (drops from %d %s)", W.Name("i", e.id) or "Unnamed item", e.droppers, e.droppers == 1 and "NPC" or "NPCs") } end
  for i = 1, FIND_ROWS do
    local r = U.findRows[i]
    local e = list[i]
    if e then
      r.fpnLabel:SetText(e[3])
      r.fpnEntry = e
      r:Show()
    else
      r.fpnEntry = nil
      r:Hide()
    end
  end
  U.findCount:SetText(#list == 0 and "No matches." or (#list .. " shown"))
end

local function buildFind()
  if U.find then return U.find end
  local f = buildWindow("ForeverPriceNotesFind", "Notes - Find", 460, 70 + FIND_ROWS * 18 + 10)
  U.find = f
  local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
  box:SetWidth(300); box:SetHeight(20)
  box:SetPoint("TOPLEFT", f, "TOPLEFT", 16, -32)
  if box.SetAutoFocus then box:SetAutoFocus(false) end   -- lesson 19: focus only on click
  box:SetScript("OnEnterPressed", function(self) ns.QWUI_Find(self:GetText()); self:ClearFocus() end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  U.findBox = box
  local count = f:CreateFontString(nil, "OVERLAY")
  fontObject(count, "GameFontDisableSmall")
  count:SetPoint("LEFT", box, "RIGHT", 10, 0)
  U.findCount = count
  for i = 1, FIND_ROWS do
    local r = CreateFrame("Button", nil, f)
    r:SetHeight(18)
    r:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -58 - (i - 1) * 18)
    r:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -58 - (i - 1) * 18)
    local hl = r:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(r)
    fill(hl, 1, 1, 1, 0.1)
    local fs = r:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", r, "LEFT", 4, 0)
    fs:SetPoint("RIGHT", r, "RIGHT", -4, 0)
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    r.fpnLabel = fs
    r:SetScript("OnClick", function(self)
      local e = self.fpnEntry
      if not e then return end
      showEntity(e[1], e[2])
    end)
    r:Hide()
    U.findRows[i] = r
  end
  return f
end

function ns.QWUI_Find(text)
  if not ensureData() then
    if inCombat() then say("Find opens after combat.") else say("Quest data is not available.") end
    return
  end
  local f = buildFind()
  f:Show()
  if type(text) == "string" and text ~= "" then
    if U.findBox:GetText() ~= text then U.findBox:SetText(text) end
    U.findRes = W.Search(text, 6)
  end
  paintFind()
end

function ns.QWUI_ClearHighlight()
  highlight = nil
  applyAll()
end

-- ---------------------------------------------------------------- events and ticker

function ns.QWUI_OnEvent(event, unit)
  if event == "UNIT_QUEST_LOG_CHANGED" and unit ~= "player" then return end
  if event == "PLAYER_REGEN_ENABLED" then
    if U.watchPending then U.watchPending = false; W.ApplyBlizzWatches(settings()) end
    if U.wantLoad then U.wantLoad = false; applyAll() end
    if loadCombatRetry then
      loadCombatRetry = false
      U.loadCombatRetry = false
      tryScheduledLoad()
    end
    return
  end
  if event == "PLAYER_ENTERING_WORLD" then
    scheduleDelayedLoad()
  end
  if event == "QUEST_ACCEPTED" then
    local s = settings()
    if s and s.hideBlizzTracker == true and not inCombat() then
      -- Blizzard auto-watches new quests; remove the new watch too.
      if C_Timer and C_Timer.After then C_Timer.After(0.2, function() W.ApplyBlizzWatches(settings()) end) end
    end
  end
  -- 0.20.0 C2b: mark dirty; gen bumps at most on the next tick that needs it.
  markGenDirty()
end

local function status()
  local s = settings()
  if not s then return end
  local D = W.SpawnData()
  say(string.format("Quest world %s. Questie %s. Spawn data %s.", ns.VERSION or "",
    W.QuestieLoaded() and ("loaded (layers paused" .. (s.preview and ", preview on" or "") .. ")") or "not loaded",
    D and (D.counts and (D.counts.npcs .. " NPCs, " .. D.counts.objects .. " objects") or "loaded") or "not loaded yet"))
  local on = {}
  for i = 1, #OPTION_ROWS do
    local k = OPTION_ROWS[i][1]
    on[#on + 1] = k .. "=" .. (s[k] and "on" or "off")
  end
  say(table.concat(on, ", "))
  if U.lastWorldStats then
    local st = U.lastWorldStats
    say(string.format("Last world map: %d givers, %d turn-ins, %d objective dots, %d over the cap.", st.givers, st.turnins, st.objectives, st.dropped))
  end
end

function ns.QWUI_Slash(cmd, rest)
  rest = rest or ""
  if cmd == "find" then
    ns.QWUI_Find(rest)
  elseif cmd == "questopts" or cmd == "qopts" then
    ns.QWUI_ToggleOptions()
  elseif cmd == "tracker" then
    local s = settings()
    if rest == "reset" then
      s.untracked = {}
      s.trackerPos = nil
      if U.tracker then U.tracker:ClearAllPoints(); U.tracker:SetPoint("TOPRIGHT", UIParent, "TOPRIGHT", -60, -260) end
      say("Tracker reset: every quest tracked again.")
      applyAll()
    else
      ns.QWUI_SetOption("tracker", not s.tracker)
      say("Notes tracker " .. (s.tracker and "on" or "off") .. ".")
    end
  elseif cmd == "questworld" or cmd == "qw" then
    local key, val = rest:match("^(%S+)%s*(%S*)$")
    if key and W.DEFAULTS[key] ~= nil and type(W.DEFAULTS[key]) == "boolean" then
      local s = settings()
      local v = (val == "on") or (val ~= "off" and not s[key])
      ns.QWUI_SetOption(key, v)
      say(key .. " " .. (v and "on" or "off") .. ".")
    else
      status()
    end
  end
end

function ns.QWUI_Init(a)
  api = a or {}
  local s = settings()
  if not s then return end
  installTooltips()
  local ev = CreateFrame("Frame")
  for _, e in ipairs({ "QUEST_LOG_UPDATE", "QUEST_ACCEPTED", "QUEST_TURNED_IN", "QUEST_REMOVED", "PLAYER_LEVEL_UP",
    "ZONE_CHANGED_NEW_AREA", "PLAYER_REGEN_ENABLED", "PLAYER_ENTERING_WORLD", "UNIT_QUEST_LOG_CHANGED" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  ev:SetScript("OnEvent", function(_, event, unit) ns.QWUI_OnEvent(event, unit) end)
  U.eventFrame = ev
  local tick = CreateFrame("Frame")
  local accW, accM, accT = 0, 0, 0
  tick:SetScript("OnUpdate", function(_, elapsed)
    elapsed = tonumber(elapsed) or 0
    accW, accM, accT = accW + elapsed, accM + elapsed, accT + elapsed
    if U.loadDueAt and now() >= U.loadDueAt and U.loadFire then
      local fire = U.loadFire
      U.loadDueAt, U.loadFire = nil, nil
      pcall(fire)
    end
    flushGen()
    if accM >= 0.1 then accM = 0; pcall(U.RefreshMinimap) end
    if accW >= 0.2 then accW = 0; pcall(U.RefreshWorld) end
    if accT >= 0.5 then accT = 0; pcall(U.RefreshTracker) end
  end)
  U.ticker = tick
  U.startedAt = now()
end

-- 0.3.35: quest pins for Notes' dungeon floor maps (Map.lua draws
-- them in the private-server pin style). Names only, never IDs.
function ns.QWUI_DungeonPins(ui)
  local s = settings()
  if not s or not (W.LayerOn(s, "objectives") or W.LayerOn(s, "worldMap")) then return {} end
  if not ensureData() then return {} end
  local pins = W.PlanDungeonFloor(ui, W.Context(), s, {
    log = log(), objectives = W.LayerOn(s, "objectives"), givers = W.LayerOn(s, "worldMap"),
  })
  local names = ns.MAP_DUNGEON_PRIVATE_NAMES or {}
  for i = 1, #pins do
    local p = pins[i]
    local k, id = p.entity[1], p.entity[2]
    p.name = W.Name(k, id) or (names[k] and names[k][id]) or nil
    p.questTitle = p.quest and questTitle(p.quest) or nil
  end
  return pins
end
