-- ForeverPriceNotes 0.3.18 (0.3.41: q.o object rows): quest world logic (pure Lua 5.1; WoW reads only through W.api).
-- Replaces Questie's map, minimap, tracker, and tooltip data with Notes' own code.
-- Data: ForeverPriceNotes_QuestDB (quests) and ForeverPriceNotes_SpawnDB (NPC/object/item
-- spawns and quest relations), both generated at build time from QuestieDB Forever 1.1.6.
-- No Questie code is used. Party progress is not part of this addon (Tim, Nov 25 2026).
local _, ns = ...

local W = {}
ns.QW = W

ns.QW_SPAWN_ADDON = "ForeverPriceNotes_SpawnDB"

-- Defaults for db.questWorld. Every layer is its own on/off toggle.
W.DEFAULTS = {
  worldMap = true,          -- ! and ? quest givers on the world map
  minimap = true,           -- the same pins on the minimap
  objectives = true,        -- objective spawn dots (map and minimap); point pins only, no shaded areas on these layers
  tracker = true,           -- Notes' own quest tracker
  tooltips = true,          -- quest lines on mob, item, and object tooltips
  lowLevel = false,         -- show gray (trivial) quests too
  edgeArrows = true,        -- minimap edge arrows toward off-range objectives / turn-ins
  hideBlizzTracker = false, -- remove Blizzard quest watches while on (default OFF)
  preview = false,          -- run the layers even while Questie is loaded
  mapPinCap = 300,
  minimapPinCap = 60,
  iconSize = 16,
}
-- Hard limits (pin caps); settings can lower them, never raise past these.
W.MAP_PIN_HARD_CAP = 600
W.MINIMAP_PIN_HARD_CAP = 120
W.PER_ENTITY_POINT_CAP = 40
W.ARROW_CAP = 6
W.TRACKER_ROW_CAP = 40

-- Quest sort IDs (zoneOrSort < 0) that are seasonal or event quests: hidden from the map.
W.EVENT_SORTS = {
  [-22] = true, [-21] = true, [-41] = true, [-364] = true, [-366] = true, [-369] = true,
  [-370] = true, [-374] = true, [-375] = true, [-376] = true, [-378] = true, [-402] = true,
  [-404] = true,
}

local function isSecret(v)
  return issecretvalue and issecretvalue(v) or false
end
W.isSecret = isSecret

local function plain(v)
  if isSecret(v) then return nil end
  return v
end
W.plain = plain

local function pc(fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  for i = 2, #r do
    if isSecret(r[i]) then r[i] = nil end
  end
  return unpack(r, 2, 4)
end
W.pc = pc

-- ---------------------------------------------------------------- settings

function W.Settings(db)
  if type(db) ~= "table" then return nil end
  local s = db.questWorld
  if type(s) ~= "table" then s = {}; db.questWorld = s end
  for k, v in pairs(W.DEFAULTS) do
    if type(v) == "boolean" then
      if s[k] ~= true and s[k] ~= false then s[k] = v end
    elseif type(v) == "number" then
      if type(s[k]) ~= "number" then s[k] = v end
    end
  end
  if s.mapPinCap > W.MAP_PIN_HARD_CAP then s.mapPinCap = W.MAP_PIN_HARD_CAP end
  if s.mapPinCap < 20 then s.mapPinCap = 20 end
  if s.minimapPinCap > W.MINIMAP_PIN_HARD_CAP then s.minimapPinCap = W.MINIMAP_PIN_HARD_CAP end
  if s.minimapPinCap < 10 then s.minimapPinCap = 10 end
  if s.iconSize < 10 then s.iconSize = 10 end
  if s.iconSize > 28 then s.iconSize = 28 end
  if type(s.untracked) ~= "table" then s.untracked = {} end
  if type(s.removedWatches) ~= "table" then s.removedWatches = {} end
  if type(s.trackerPos) ~= "table" then s.trackerPos = nil end
  return s
end

-- ---------------------------------------------------------------- Questie coexistence

function W.QuestieLoaded()
  local f = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  local v = pc(f, "Questie")
  return v == true
end

-- A layer runs only when its toggle is on and Questie is not loaded (unless preview).
function W.LayerOn(s, key)
  if type(s) ~= "table" or s[key] ~= true then return false end
  if W.QuestieLoaded() and s.preview ~= true then return false end
  return true
end

-- ---------------------------------------------------------------- spawn data

local D, spawnErr
local giverIndex, enderIndex, zonesByMap, dropIndex
local decoded = setmetatable({}, { __mode = "k" })
-- Search text uses SearchNorm, cached per name string. Declared before adopt()
-- so a spawn reload clears this local cache instead of writing a global.
local searchNormCache = {}
local searchBareCache = {}
local searchSpaceCache = {}
local questSrc, questRows, npcRows, objectRows, itemRows

function W.SpawnData() return D end
function W.SpawnError() return spawnErr end

local function adopt(tbl)
  if type(tbl) ~= "table" or type(tbl.n) ~= "table" or type(tbl.o) ~= "table" then return false end
  D = tbl
  searchNormCache = {}
  searchBareCache = {}
  searchSpaceCache = {}
  questSrc, questRows, npcRows, objectRows, itemRows = nil, nil, nil, nil, nil
  giverIndex, enderIndex, zonesByMap, dropIndex = nil, nil, nil, nil
  spawnErr = nil
  return true
end

-- Test hook: inject a spawn table without LoadAddOn.
function W.AdoptSpawns(tbl) return adopt(tbl) end

function W.EnsureSpawns()
  if D then return true end
  if type(ForeverPriceNotesSpawnData) == "table" then return adopt(ForeverPriceNotesSpawnData) end
  if ns.IsInCombat and ns.IsInCombat() then
    spawnErr = "Spawn data loads out of combat."
    return false
  end
  local loaded, reason, pcallOk, pcallErr
  if ns.CallLoadAddOn then
    loaded, reason, pcallOk, pcallErr = ns.CallLoadAddOn(ns.QW_SPAWN_ADDON)
  else
    spawnErr = "no LoadAddOn"
    return false
  end
  if type(ForeverPriceNotesSpawnData) == "table" then return adopt(ForeverPriceNotesSpawnData) end
  if not pcallOk then
    spawnErr = "Spawn data did not load (" .. tostring(pcallErr or "error") .. ")."
    return false
  end
  spawnErr = ns.DataAddonFailMessage(ns.QW_SPAWN_ADDON, loaded, reason,
    "Spawn data is not installed. The ForeverPriceNotes_SpawnDB folder is missing.", "Spawn data")
  return false
end

-- Decode an "xxxxyyyy..." string into {x1, y1, x2, y2, ...} (map percent).
function W.DecodePoints(s)
  if type(s) ~= "string" then return {} end
  local out = {}
  local n = math.floor(#s / 8)
  for i = 0, n - 1 do
    local x = tonumber(s:sub(i * 8 + 1, i * 8 + 4))
    local y = tonumber(s:sub(i * 8 + 5, i * 8 + 8))
    if x and y then
      out[#out + 1] = x / 100
      out[#out + 1] = y / 100
    end
  end
  return out
end

local function spawnsOf(kind, id)
  if not D then return nil end
  local row = (kind == "o") and D.o[id] or D.n[id]
  if type(row) ~= "table" then return nil end
  if kind == "o" then return row[2] end
  return row[4]
end

-- Points of one NPC ("n") or object ("o") in one zone (areaId), cached per row.
function W.PointsIn(kind, id, zone)
  local sp = spawnsOf(kind, id)
  if type(sp) ~= "table" then return nil end
  local s = sp[zone]
  if type(s) ~= "string" then return nil end
  local row = (kind == "o") and D.o[id] or D.n[id]
  local cache = decoded[row]
  if not cache then cache = {}; decoded[row] = cache end
  local pts = cache[zone]
  if not pts then pts = W.DecodePoints(s); cache[zone] = pts end
  return pts
end

function W.Name(kind, id)
  if not D then return nil end
  local row = (kind == "o") and D.o[id] or (kind == "i" and D.i[id]) or D.n[id]
  if type(row) == "table" and type(row[1]) == "string" and row[1] ~= "" then return row[1] end
  return nil
end

function W.NpcLevels(id)
  local row = D and D.n[id]
  if type(row) ~= "table" then return nil end
  return tonumber(row[2]), tonumber(row[3])
end

-- uiMapID -> list of areaIds whose spawn coordinates are drawn on that map.
function W.ZonesForMap(uiMap)
  if not zonesByMap then
    zonesByMap = {}
    local qd = ns.Quest_Data and ns.Quest_Data()
    local ui = type(qd) == "table" and qd.ui or nil
    if type(ui) == "table" then
      for area, m in pairs(ui) do
        if type(m) == "number" and m > 0 and type(area) == "number" and area > 0 then
          local l = zonesByMap[m]
          if not l then l = {}; zonesByMap[m] = l end
          l[#l + 1] = area
        end
      end
      for _, l in pairs(zonesByMap) do table.sort(l) end
    end
  end
  return zonesByMap[uiMap] or {}
end

local function buildIndexes()
  giverIndex, enderIndex, dropIndex = { n = {}, o = {}, byZone = {} }, {}, {}
  if not D then return end
  for id, row in pairs(D.n) do
    if type(row[5]) == "table" and #row[5] > 0 then giverIndex.n[#giverIndex.n + 1] = id end
    if type(row[6]) == "table" then
      for i = 1, #row[6] do
        local q = row[6][i]
        local l = enderIndex[q]; if not l then l = {}; enderIndex[q] = l end
        l[#l + 1] = { "n", id }
      end
    end
  end
  for id, row in pairs(D.o) do
    if type(row[3]) == "table" and #row[3] > 0 then giverIndex.o[#giverIndex.o + 1] = id end
    if type(row[4]) == "table" then
      for i = 1, #row[4] do
        local q = row[4][i]
        local l = enderIndex[q]; if not l then l = {}; enderIndex[q] = l end
        l[#l + 1] = { "o", id }
      end
    end
  end
  table.sort(giverIndex.n); table.sort(giverIndex.o)
  -- zone -> giver list {kind, id}, so a map only looks at its own givers.
  for _, k in ipairs({ "n", "o" }) do
    local list = giverIndex[k]
    for gi = 1, #list do
      local id = list[gi]
      local sp = spawnsOf(k, id)
      if type(sp) == "table" then
        for z in pairs(sp) do
          local l = giverIndex.byZone[z]
          if not l then l = {}; giverIndex.byZone[z] = l end
          l[#l + 1] = { k, id }
        end
      end
    end
  end
  -- npc id -> list of quest-item ids it drops (for tooltips).
  for iid, row in pairs(D.i or {}) do
    if type(row[2]) == "table" then
      for i = 1, #row[2] do
        local nid = row[2][i]
        local l = dropIndex[nid]; if not l then l = {}; dropIndex[nid] = l end
        l[#l + 1] = iid
      end
    end
  end
end

function W.Enders(qid)
  if not enderIndex then buildIndexes() end
  return enderIndex[qid] or {}
end
function W.Givers()
  if not giverIndex then buildIndexes() end
  return giverIndex
end
function W.DropsFrom(npcId)
  if not dropIndex then buildIndexes() end
  return dropIndex[npcId] or {}
end

-- ---------------------------------------------------------------- player context

function W.Context(over)
  local c = {}
  c.level = tonumber((pc(UnitLevel, "player"))) or 1
  c.faction = (pc(UnitFactionGroup, "player"))
  local _, _, classId = pc(UnitClass, "player")
  c.classId = tonumber(classId)
  local _, _, raceId = pc(UnitRace, "player")
  c.raceId = tonumber(raceId) -- 0.3.41: race-only quests (Tim t6674u)
  c.trivial = tonumber((pc(UnitQuestTrivialLevelRange, "player")))
  c.completed = ns.Quest_IsCompleted
  c.onLog = ns.Quest_IsOnLog
  if type(over) == "table" then for k, v in pairs(over) do c[k] = v end end
  if type(c.trivial) ~= "number" then c.trivial = 5 end
  return c
end

local function maskHas(mask, bitIndex)
  if ns.Quest_MaskHasBit then return ns.Quest_MaskHasBit(mask, bitIndex) end
  return false
end

-- Gray (trivial) = playerLevel - questLevel > UnitQuestTrivialLevelRange("player")
-- (same rule as Blizzard's GetQuestDifficultyColor in the Forever UI source).
function W.IsTrivial(q, ctx)
  local lv = tonumber(q and q.lv)
  if not lv or lv <= 0 then return false end
  return (ctx.level - lv) > (ctx.trivial or 5)
end

-- Can the player pick this quest up now? Returns ok, reasonOrFlag.
function W.IsAvailable(qid, q, ctx, s)
  if type(q) ~= "table" then return false, "nodata" end
  if ctx.completed(qid) then return false, "done" end
  if ctx.onLog(qid) then return false, "log" end
  if q.z and W.EVENT_SORTS[q.z] then return false, "event" end
  if q.ra and ns.Quest_MatchesFaction and not ns.Quest_MatchesFaction(q.ra, ctx.faction, false) then
    return false, "faction"
  end
  if type(q.cl) == "number" and q.cl > 0 and ctx.classId and not maskHas(q.cl, ctx.classId - 1) then
    return false, "class"
  end
  if ns.Quest_MatchesPlayer and ctx.raceId and not ns.Quest_MatchesPlayer(q, { faction = ctx.faction, race = ctx.raceId }) then
    return false, "race"
  end
  if type(q.sk) == "table" then return false, "skill" end
  local rl = tonumber(q.rl) or 0
  if rl > ctx.level then return false, "level" end
  if type(q.pg) == "table" then
    for i = 1, #q.pg do if not ctx.completed(q.pg[i]) then return false, "prereq" end end
  end
  if type(q.ps) == "table" and #q.ps > 0 then
    local any = false
    for i = 1, #q.ps do if ctx.completed(q.ps[i]) then any = true; break end end
    if not any then return false, "prereq" end
  end
  local ex = D and D.qx and D.qx[qid]
  if type(ex) == "table" then
    for i = 1, #ex do
      if ctx.completed(ex[i]) or ctx.onLog(ex[i]) then return false, "exclusive" end
    end
  end
  if W.IsTrivial(q, ctx) then
    if not (s and s.lowLevel) then return false, "low" end
    return true, "low"
  end
  return true, (type(q.sf) == "number" and q.sf % 2 == 1) and "repeat" or nil
end

-- ---------------------------------------------------------------- quest log (live)

-- Live log entries: { {id=, title=, level=, complete=, objectives={...}} }
function W.LogEntries()
  local out = {}
  if not C_QuestLog then return out end
  local n = tonumber((pc(C_QuestLog.GetNumQuestLogEntries))) or 0
  if n > 200 then n = 200 end
  for i = 1, n do
    local info = pc(C_QuestLog.GetInfo, i)
    if type(info) == "table" and not isSecret(info) then
      local hdr = plain(info.isHeader)
      local id = tonumber(plain(info.questID))
      if not hdr and id then
        local e = { id = id, title = plain(info.title), level = tonumber(plain(info.level)), logIndex = i }
        e.complete = (pc(C_QuestLog.IsComplete, id)) == true
        e.objectives = ns.Quest_LiveObjectives and ns.Quest_LiveObjectives(id) or nil
        out[#out + 1] = e
      end
    end
  end
  return out
end

local function fold(s) return type(s) == "string" and s:lower() or "" end

-- The query uses SearchQuery. searchNormCache is declared above adopt().
local function searchFold(s)
  if type(s) ~= "string" then return "" end
  local f = searchNormCache[s]
  if not f then
    f = ns.SearchNorm and ns.SearchNorm(s) or fold(s)
    searchNormCache[s] = f
    local bare = f:gsub(" ", "")
    searchBareCache[s] = bare
    searchSpaceCache[s] = bare ~= f
  end
  return f
end

-- Static objective targets that are still unfinished. Matches live objective
-- text by name; if live objectives are unreadable, every static target counts.
function W.OpenTargets(qid, live)
  local q = ns.Quest_Get and ns.Quest_Get(qid)
  local out = {}
  if type(q) ~= "table" then return out end
  local function unfinished(name)
    if type(live) ~= "table" or #live == 0 then return true end
    local n = fold(name)
    for i = 1, #live do
      local t = fold(live[i].text)
      if n ~= "" and t:find(n, 1, true) then return not live[i].finished end
    end
    -- No line names this target: unfinished unless every live objective is finished.
    for i = 1, #live do if not live[i].finished then return true end end
    return false
  end
  if type(q.o) == "table" then
    for i = 1, #q.o do
      local row = q.o[i]
      if type(row) == "table" and unfinished(row[3]) then
        if row[1] == "c" then
          out[#out + 1] = { kind = "n", id = row[2], label = row[3], quest = qid }
        elseif row[1] == "o" then
          -- 0.3.41: object rows in q.o (none in the 1.1.6 pack today; object
          -- objectives live in SpawnDB.qo) are pinned instead of skipped.
          out[#out + 1] = { kind = "o", id = row[2], label = row[3] or W.Name("o", row[2]), quest = qid }
        elseif row[1] == "i" then
          local it = D and D.i and D.i[row[2]]
          if type(it) == "table" then
            if type(it[2]) == "table" then
              for j = 1, #it[2] do out[#out + 1] = { kind = "n", id = it[2][j], label = row[3], item = row[2], quest = qid } end
            end
            if type(it[3]) == "table" then
              for j = 1, #it[3] do out[#out + 1] = { kind = "o", id = it[3][j], label = row[3], item = row[2], quest = qid } end
            end
          end
        end
      end
    end
  end
  local qo = D and D.qo and D.qo[qid]
  if type(qo) == "table" then
    for j = 1, #qo do
      local nm = W.Name("o", qo[j])
      local dup = false
      for k = 1, #out do if out[k].kind == "o" and out[k].id == qo[j] then dup = true; break end end
      if not dup and unfinished(nm) then out[#out + 1] = { kind = "o", id = qo[j], label = nm, quest = qid } end
    end
  end
  return out
end

-- ---------------------------------------------------------------- pin planning

local function capPoints(pts, cap)
  -- pts = {x1,y1,...}; keep an even stride so a dense area keeps its shape.
  local n = #pts / 2
  if n <= cap then return pts end
  local out, step = {}, n / cap
  for k = 0, cap - 1 do
    local i = math.floor(k * step) * 2 + 1
    out[#out + 1] = pts[i]; out[#out + 1] = pts[i + 1]
  end
  return out
end
W.CapPoints = capPoints

-- Pins for one uiMap: { {x=,y=,kind="avail"|"turnin"|"obj",quest=,entity={k,id},label=,low=,rep=} }
-- Givers and turn-ins are placed first, then objectives, up to cap. opts: {objectives=bool, cap=n}
function W.PlanMap(uiMap, ctx, s, opts)
  opts = opts or {}
  local pins = {}
  local cap = math.min(tonumber(opts.cap) or (s and s.mapPinCap) or 300, opts.hardCap or W.MAP_PIN_HARD_CAP)
  local stats = { dropped = 0, givers = 0, turnins = 0, objectives = 0 }
  if not D or not uiMap then return pins, stats end
  local zones = W.ZonesForMap(uiMap)
  if #zones == 0 then return pins, stats end
  local function add(p)
    if #pins >= cap then stats.dropped = stats.dropped + 1; return false end
    pins[#pins + 1] = p
    return true
  end
  local log = opts.log or W.LogEntries()
  -- Find-window highlight first (one entity, capped).
  if type(opts.highlight) == "table" then
    local hk, hid = opts.highlight[1], opts.highlight[2]
    for z = 1, #zones do
      local pts = W.PointsIn(hk, hid, zones[z])
      if pts then
        pts = capPoints(pts, W.PER_ENTITY_POINT_CAP)
        for p = 1, #pts / 2 do
          add({ x = pts[p * 2 - 1], y = pts[p * 2], kind = "find", entity = { hk, hid }, label = W.Name(hk, hid) })
        end
      end
    end
  end
  -- turn-ins first (complete quests on the log), then available givers.
  for i = 1, (opts.givers == false) and 0 or #log do
    local e = log[i]
    if e.complete then
      local enders = W.Enders(e.id)
      for j = 1, #enders do
        local k, id = enders[j][1], enders[j][2]
        for z = 1, #zones do
          local pts = W.PointsIn(k, id, zones[z])
          if pts then
            for p = 1, math.min(#pts / 2, 4) do
              if add({ x = pts[p * 2 - 1], y = pts[p * 2], kind = "turnin", quest = e.id, entity = { k, id } }) then
                stats.turnins = stats.turnins + 1
              end
            end
          end
        end
      end
    end
  end
  local g = W.Givers()
  local seenGiver = {}
  for z0 = 1, (opts.givers == false) and 0 or #zones do
    local list = g.byZone[zones[z0]] or {}
    for gi = 1, #list do
      local k, id = list[gi][1], list[gi][2]
      local gkey = k .. id
      if not seenGiver[gkey] then
        seenGiver[gkey] = true
        local row = (k == "o") and D.o[id] or D.n[id]
        local qs = (k == "o") and row[3] or row[5]
        local avail, low, rep = {}, false, false
        for qi = 1, #qs do
          local qid = qs[qi]
          local q = ns.Quest_Get and ns.Quest_Get(qid)
          local ok, flag = W.IsAvailable(qid, q, ctx, s)
          if ok then
            avail[#avail + 1] = qid
            if flag == "low" then low = true end
            if flag == "repeat" then rep = true end
          end
        end
        if #avail > 0 then
          for z = 1, #zones do
            local pts = W.PointsIn(k, id, zones[z])
            if pts then
              for p = 1, math.min(#pts / 2, 4) do
                if add({ x = pts[p * 2 - 1], y = pts[p * 2], kind = "avail", quests = avail, entity = { k, id }, low = low, rep = rep }) then
                  stats.givers = stats.givers + 1
                end
              end
            end
          end
        end
      end
    end
  end
  if opts.objectives ~= false then
    for i = 1, #log do
      local e = log[i]
      if not e.complete then
        local targets = W.OpenTargets(e.id, e.objectives)
        for t = 1, #targets do
          local tg = targets[t]
          for z = 1, #zones do
            local pts = W.PointsIn(tg.kind, tg.id, zones[z])
            if pts then
              pts = capPoints(pts, W.PER_ENTITY_POINT_CAP)
              for p = 1, #pts / 2 do
                if add({ x = pts[p * 2 - 1], y = pts[p * 2], kind = "obj", quest = e.id, entity = { tg.kind, tg.id }, label = tg.label, item = tg.item }) then
                  stats.objectives = stats.objectives + 1
                end
              end
            end
          end
        end
      end
    end
  end
  return pins, stats
end

-- ---------------------------------------------------------------- minimap math

-- Offset in minimap pixels of a map point from the player.
-- px,py and x,y are map percent on the same uiMap; worldW/worldH in yards;
-- radiusYards = C_Minimap.GetViewRadius(); halfPx = Minimap:GetWidth()/2.
-- facing = GetPlayerFacing() (radians, 0 = north, counterclockwise) when rotating.
function W.MinimapOffset(px, py, x, y, worldW, worldH, radiusYards, halfPx, rotate, facing)
  if not (px and py and x and y and worldW and worldH and radiusYards and halfPx) then return nil end
  if radiusYards <= 0 or worldW <= 0 or worldH <= 0 then return nil end
  local east = (x - px) / 100 * worldW
  local north = -(y - py) / 100 * worldH
  if rotate and type(facing) == "number" then
    local c, sn = math.cos(facing), math.sin(facing)
    east, north = east * c + north * sn, -east * sn + north * c
  end
  local dist = math.sqrt(east * east + north * north)
  local k = halfPx / radiusYards
  return east * k, north * k, dist, dist <= radiusYards
end

-- Edge arrow position: clamp to the ring. Returns dx, dy, angle (radians, 0 = up/north).
function W.EdgeArrow(dx, dy, halfPx)
  local d = math.sqrt(dx * dx + dy * dy)
  if d == 0 then return 0, halfPx - 8, 0 end
  local r = halfPx - 8
  return dx / d * r, dy / d * r, math.atan2(-dx, dy)
end

-- Minimap plan: the closest pins inside the view up to cap; plus up to ARROW_CAP arrows
-- for the nearest off-view objective / turn-in per quest. Input pins from PlanMap.
function W.PlanMinimap(pins, player, view, s, edgeArrows)
  local inside, arrows = {}, {}
  if type(pins) ~= "table" or not player or not view then return inside, arrows end
  local cap = math.min((s and s.minimapPinCap) or 60, W.MINIMAP_PIN_HARD_CAP)
  local bestPerQuest = {}
  for i = 1, #pins do
    local p = pins[i]
    local dx, dy, dist, inView = W.MinimapOffset(player.x, player.y, p.x, p.y, view.worldW, view.worldH,
      view.radius, view.halfPx, view.rotate, view.facing)
    if dx then
      if inView then
        inside[#inside + 1] = { pin = p, dx = dx, dy = dy, dist = dist }
      elseif edgeArrows and (p.kind == "obj" or p.kind == "turnin") and p.quest then
        local b = bestPerQuest[p.quest]
        if not b or dist < b.dist then bestPerQuest[p.quest] = { pin = p, dx = dx, dy = dy, dist = dist } end
      end
    end
  end
  table.sort(inside, function(a, b) return a.dist < b.dist end)
  while #inside > cap do inside[#inside] = nil end
  for _, b in pairs(bestPerQuest) do arrows[#arrows + 1] = b end
  table.sort(arrows, function(a, b) return a.dist < b.dist end)
  while #arrows > W.ARROW_CAP do arrows[#arrows] = nil end
  for i = 1, #arrows do
    local a = arrows[i]
    a.ax, a.ay, a.angle = W.EdgeArrow(a.dx, a.dy, view.halfPx)
  end
  return inside, arrows
end

-- ---------------------------------------------------------------- tracker rows

-- Rows for the tracker: only Tim's own log, untracked ones skipped. Each row
-- {kind="quest"|"obj"|"done", text=, quest=, color={r,g,b}}.
function W.TrackerRows(log, s, ctx)
  local rows = {}
  local untracked = s and s.untracked or {}
  for i = 1, #log do
    local e = log[i]
    if not untracked[e.id] and not untracked[tostring(e.id)] then
      local q = ns.Quest_Get and ns.Quest_Get(e.id)
      local lv = e.level or (q and q.lv)
      local title = e.title or (q and q.n) or "Unnamed quest"
      local col = e.complete and { 0.2, 1, 0.2 } or W.LevelColor(lv, ctx)
      rows[#rows + 1] = { kind = "quest", quest = e.id, text = (lv and ("[" .. lv .. "] ") or "") .. title, color = col }
      if e.complete then
        local ender = W.Enders(e.id)[1]
        local who = ender and W.Name(ender[1], ender[2])
        rows[#rows + 1] = { kind = "done", quest = e.id, text = "Ready to turn in" .. (who and (" — " .. who) or ""), color = { 0.2, 1, 0.2 } }
      elseif type(e.objectives) == "table" then
        for j = 1, #e.objectives do
          local o = e.objectives[j]
          local t = o.text or ""
          rows[#rows + 1] = { kind = "obj", quest = e.id, text = t, color = o.finished and { 0.2, 1, 0.2 } or { 1, 0.9, 0.3 } }
        end
      end
      if #rows >= W.TRACKER_ROW_CAP then break end
    end
  end
  while #rows > W.TRACKER_ROW_CAP do rows[#rows] = nil end
  return rows
end

function W.LevelColor(lv, ctx)
  lv = tonumber(lv)
  if not lv or not ctx then return { 1, 0.82, 0 } end
  local d = lv - ctx.level
  if d >= 5 then return { 1, 0.1, 0.1 } end
  if d >= 3 then return { 1, 0.5, 0.25 } end
  if d >= -2 then return { 1, 0.82, 0 } end
  if -d <= (ctx.trivial or 5) then return { 0.25, 0.75, 0.25 } end
  return { 0.6, 0.6, 0.6 }
end

-- ---------------------------------------------------------------- tooltip lines

-- NPC id from a creature/vehicle GUID string; nil for secret or other GUIDs.
function W.NpcIdFromGuid(guid)
  if isSecret(guid) or type(guid) ~= "string" then return nil end
  local kind, id = guid:match("^(%a+)%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
  if kind == "Creature" or kind == "Vehicle" then return tonumber(id) end
  return nil
end

local function progressFor(live, name)
  if type(live) ~= "table" then return nil end
  local n = fold(name)
  for i = 1, #live do
    local t = fold(live[i].text)
    if n ~= "" and t:find(n, 1, true) then return live[i] end
  end
  return nil
end

-- Lines for a unit tooltip: {text, r, g, b}. skipProgress when the client already shows
-- its own quest rows on this tooltip (Forever native quest lines).
function W.UnitLines(npcId, log, skipProgress)
  local lines = {}
  if not D or not npcId then return lines end
  local byQuest = {}
  for i = 1, #log do byQuest[log[i].id] = log[i] end
  if not skipProgress then
    local drops = W.DropsFrom(npcId)
    for i = 1, #log do
      local e = log[i]
      if not e.complete then
        local q = ns.Quest_Get and ns.Quest_Get(e.id)
        if type(q) == "table" and type(q.o) == "table" then
          local added = false
          for j = 1, #q.o do
            local row = q.o[j]
            local hit = (row[1] == "c" and row[2] == npcId)
            if not hit and row[1] == "i" then
              for d = 1, #drops do if drops[d] == row[2] then hit = true; break end end
            end
            if hit then
              if not added then
                lines[#lines + 1] = { e.title or q.n or "Unnamed quest", 1, 0.82, 0 }
                added = true
              end
              local pr = progressFor(e.objectives, row[3])
              local text = pr and pr.text or ((row[3] or "?") .. (row[1] == "i" and " (drops)" or ""))
              if row[1] == "i" and pr and pr.text then text = pr.text .. " (drops)" end
              lines[#lines + 1] = { "   " .. text, 1, 0.9, 0.3 }
            end
          end
        end
      end
    end
  end
  local row = D.n[npcId]
  if type(row) == "table" then
    local ctx = W.Context()
    if type(row[5]) == "table" then
      for i = 1, #row[5] do
        local qid = row[5][i]
        local q = ns.Quest_Get and ns.Quest_Get(qid)
        if q and W.IsAvailable(qid, q, ctx, { lowLevel = true }) then
          lines[#lines + 1] = { "! " .. (q.n or "Unnamed quest"), 1, 0.82, 0 }
        end
      end
    end
    if type(row[6]) == "table" then
      for i = 1, #row[6] do
        local qid = row[6][i]
        local e = byQuest[qid]
        if e then
          lines[#lines + 1] = { "? " .. (e.title or "Unnamed quest") .. (e.complete and " — ready to turn in" or ""), e.complete and 1 or 0.7, e.complete and 0.82 or 0.7, e.complete and 0 or 0.7 }
        end
      end
    end
  end
  return lines
end

function W.ItemLines(itemId, log)
  local lines = {}
  if not D or not itemId then return lines end
  local it = D.i and D.i[itemId]
  for i = 1, #log do
    local e = log[i]
    local q = ns.Quest_Get and ns.Quest_Get(e.id)
    if type(q) == "table" and type(q.o) == "table" then
      for j = 1, #q.o do
        local row = q.o[j]
        if row[1] == "i" and row[2] == itemId then
          local pr = progressFor(e.objectives, row[3])
          lines[#lines + 1] = { (e.title or q.n or "Quest") .. ": " .. (pr and pr.text or (row[3] or "")), 1, 0.9, 0.3 }
        end
      end
    end
  end
  if type(it) == "table" then
    if #lines > 0 and type(it[2]) == "table" and #it[2] > 0 then
      local names = {}
      for k = 1, math.min(2, #it[2]) do names[#names + 1] = W.Name("n", it[2][k]) or ("NPC " .. it[2][k]) end
      local more = #it[2] - #names
      lines[#lines + 1] = { "Drops from: " .. table.concat(names, ", ") .. (more > 0 and (" and " .. more .. " more (" .. #it[2] .. " NPCs)") or ""), 0.7, 0.7, 0.7 }
    end
    if type(it[4]) == "number" then
      local q = ns.Quest_Get and ns.Quest_Get(it[4])
      local st = ns.Quest_Status and ns.Quest_Status(it[4]) or "remaining"
      lines[#lines + 1] = { "Starts quest: " .. ((q and q.n) or "Unnamed quest") .. (st == "completed" and " (done)" or (st == "inlog" and " (in log)" or "")), 1, 0.82, 0 }
    end
  end
  return lines
end

-- Object tooltips carry no reliable ID; match the title against quest-relevant objects in the zone.
function W.ObjectLines(name, log, uiMap)
  local lines = {}
  if not D or type(name) ~= "string" or name == "" then return lines end
  local zones = uiMap and W.ZonesForMap(uiMap) or {}
  local ids = {}
  for id, row in pairs(D.o) do
    if row[1] == name then
      local inZone = (#zones == 0)
      for z = 1, #zones do if type(row[2]) == "table" and row[2][zones[z]] then inZone = true; break end end
      if inZone then ids[#ids + 1] = id end
    end
  end
  if #ids == 0 then return lines end
  local idset = {}
  for i = 1, #ids do idset[ids[i]] = true end
  for i = 1, #log do
    local e = log[i]
    if not e.complete then
      local targets = W.OpenTargets(e.id, e.objectives)
      for t = 1, #targets do
        if targets[t].kind == "o" and idset[targets[t].id] then
          local pr = progressFor(e.objectives, targets[t].label)
          lines[#lines + 1] = { (e.title or "Quest") .. ": " .. (pr and pr.text or (targets[t].label or "")), 1, 0.9, 0.3 }
          break
        end
      end
    end
  end
  return lines
end

-- ---------------------------------------------------------------- search

-- Case-insensitive partial search over quests, NPCs, objects, and quest items.
function W.Search(text, limit)
  limit = tonumber(limit) or 10
  local res = { quests = {}, npcs = {}, objects = {}, items = {} }
  if ns.SearchIsEmpty and ns.SearchIsEmpty(text) then return res end
  local q = (ns.SearchQuery and ns.SearchQuery(text)) or fold(text):gsub("^%s+", ""):gsub("%s+$", "")
  if #q < 2 then return res end
  local raw = (ns.SearchNorm and ns.SearchNorm(text)) or q
  local qBare = q:gsub(" ", "")
  local qHasSpace = qBare ~= q
  local function rankOf(name)
    local folded = searchFold(name)
    -- Common miss: neither side has a space, so a plain find is enough.
    if not qHasSpace and searchSpaceCache[name] ~= true then
      local at = folded:find(q, 1, true)
      if not at then return nil end
      if raw ~= "" and folded:sub(1, #raw) == raw then return 2 end
      if at == 1 or (at == 5 and folded:sub(1, 4) == "the ") then return 1 end
      return 0
    end
    if ns.SearchPrefixRank then
      return ns.SearchPrefixRank(folded, q, raw, searchBareCache[name], qBare, searchSpaceCache[name])
    end
    local at = folded:find(q, 1, true)
    if not at then return nil end
    if at == 1 then return 1 end
    return 0
  end
  -- Keep only the best `limit` rows. Same rank keeps the lower id.
  local function offer(list, row, limitN)
    if #list < limitN then
      list[#list + 1] = row
      return
    end
    local worst = 1
    for i = 2, limitN do
      local a, b = list[i], list[worst]
      if a.rank < b.rank or (a.rank == b.rank and a.id > b.id) then worst = i end
    end
    local w = list[worst]
    if row.rank > w.rank or (row.rank == w.rank and row.id < w.id) then
      list[worst] = row
    end
  end
  local function finish(list)
    table.sort(list, function(a, b)
      if a.rank ~= b.rank then return a.rank > b.rank end
      return a.id < b.id
    end)
  end
  local function scanRows(list, rows, extraKey)
    for i = 1, #rows do
      local src = rows[i]
      local name = src[2]
      local folded = searchNormCache[name]
      if not folded then folded = searchFold(name) end
      local at = folded:find(q, 1, true)
      local rank
      if not at and (qHasSpace or searchSpaceCache[name]) then
        local bare = searchBareCache[name]
        if bare and bare:find(qBare, 1, true) then rank = rankOf(name) end
      elseif at then
        if raw ~= "" and folded:sub(1, #raw) == raw then rank = 2
        elseif at == 1 or (at == 5 and folded:sub(1, 4) == "the ") then rank = 1
        else rank = 0 end
      end
      if rank then
        local hit = { id = src[1], rank = rank }
        if extraKey then hit[extraKey] = src[3] end
        offer(list, hit, limit)
      end
    end
  end
  local function rowsOf(src, nameAt, extraAt)
    local rows = {}
    if type(src) == "table" then
      for id, row in pairs(src) do
        rows[#rows + 1] = { id, row[nameAt], extraAt and row[extraAt] or nil }
      end
    end
    return rows
  end
  local qd = ns.Quest_Data and ns.Quest_Data()
  if type(qd) == "table" and qd.q ~= questSrc then
    questSrc = qd.q
    questRows = rowsOf(qd.q, "n")
  end
  if questRows then scanRows(res.quests, questRows) end
  local function points(sp)
    local n = 0
    if type(sp) == "table" then for _, s in pairs(sp) do n = n + math.floor(#s / 8) end end
    return n
  end
  if D then
    if not npcRows then
      npcRows = rowsOf(D.n, 1, 4)
      objectRows = rowsOf(D.o, 1, 2)
      itemRows = rowsOf(D.i, 1, 2)
    end
    scanRows(res.npcs, npcRows, "sp")
    scanRows(res.objects, objectRows, "sp")
    scanRows(res.items, itemRows, "drop")
  end
  finish(res.quests)
  finish(res.npcs)
  finish(res.objects)
  finish(res.items)
  for i = 1, #res.quests do res.quests[i] = res.quests[i].id end
  for i = 1, #res.npcs do
    local row = res.npcs[i]
    res.npcs[i] = { id = row.id, spawns = points(row.sp) }
  end
  for i = 1, #res.objects do
    local row = res.objects[i]
    res.objects[i] = { id = row.id, spawns = points(row.sp) }
  end
  for i = 1, #res.items do
    local row = res.items[i]
    res.items[i] = { id = row.id, droppers = type(row.drop) == "table" and #row.drop or 0 }
  end
  return res
end

-- First spawn of an entity: zone, x, y (for a Notes map pin).
function W.FirstSpawn(kind, id)
  local sp = spawnsOf(kind, id)
  if type(sp) ~= "table" then return nil end
  local best
  for z in pairs(sp) do if not best or z < best then best = z end end
  if not best then return nil end
  local pts = W.PointsIn(kind, id, best)
  if not pts or #pts < 2 then return nil end
  return best, pts[1], pts[2]
end

-- ---------------------------------------------------------------- Blizzard tracker (watch list)

-- Hiding Blizzard's quest tracker never writes to ObjectiveTrackerFrame: it removes the
-- quest watches (C_QuestLog.RemoveQuestWatch) and restores them when turned off.
-- Out of combat only. Returns the number of watches changed.
function W.ApplyBlizzWatches(s)
  if type(s) ~= "table" or not C_QuestLog then return 0 end
  if (pc(InCombatLockdown)) == true then return 0 end
  local changed = 0
  if s.hideBlizzTracker == true then
    local n = tonumber((pc(C_QuestLog.GetNumQuestWatches))) or 0
    local ids = {}
    for i = 1, math.min(n, 50) do
      local id = tonumber((pc(C_QuestLog.GetQuestIDForQuestWatchIndex, i)))
      if id then ids[#ids + 1] = id end
    end
    for i = 1, #ids do
      if pcall(C_QuestLog.RemoveQuestWatch, ids[i]) then
        s.removedWatches[ids[i]] = true
        changed = changed + 1
      end
    end
  else
    for id in pairs(s.removedWatches) do
      local nid = tonumber(id)
      if nid and ns.Quest_IsOnLog and ns.Quest_IsOnLog(nid) then
        pcall(C_QuestLog.AddQuestWatch, nid)
        changed = changed + 1
      end
      s.removedWatches[id] = nil
    end
  end
  return changed
end

-- ---------------------------------------------------------------- dungeon floors
-- 0.3.35: quest pins on Notes' dungeon floor maps. Positions come from
-- ns.MAP_DUNGEON_PRIVATE_SPAWNS (private-server data, MapDungeonPrivate.lua),
-- keyed by floor ui; quest logic (log targets, turn-ins, givers) is the same
-- as on zone maps. Returns pins with x, y in 0..1.
W.DUNGEON_PIN_CAP = 120
function W.PlanDungeonFloor(ui, ctx, s, opts)
  opts = opts or {}
  local pins = {}
  local sp = ui and ns.MAP_DUNGEON_PRIVATE_SPAWNS and ns.MAP_DUNGEON_PRIVATE_SPAWNS[ui]
  if type(sp) ~= "table" or not D then return pins end
  local cap = math.min(tonumber(opts.cap) or W.DUNGEON_PIN_CAP, W.DUNGEON_PIN_CAP)
  local seen = {}
  local function add(k, id, p)
    local str = sp[k] and sp[k][id]
    if type(str) ~= "string" then return end
    local pts = capPoints(W.DecodePoints(str), W.PER_ENTITY_POINT_CAP)
    for i = 1, #pts / 2 do
      if #pins >= cap then return end
      local key = k .. id .. ":" .. i
      if not seen[key] then
        seen[key] = true
        pins[#pins + 1] = { x = pts[i * 2 - 1] / 100, y = pts[i * 2] / 100, kind = p.kind, quest = p.quest,
          quests = p.quests, entity = { k, id }, label = p.label }
      end
    end
  end
  local log = opts.log or W.LogEntries()
  if opts.givers ~= false then
    for i = 1, #log do
      local e = log[i]
      if e.complete then
        local enders = W.Enders(e.id)
        for j = 1, #enders do add(enders[j][1], enders[j][2], { kind = "turnin", quest = e.id }) end
      end
    end
  end
  if opts.objectives ~= false then
    for i = 1, #log do
      local e = log[i]
      if not e.complete then
        local targets = W.OpenTargets(e.id, e.objectives)
        for t = 1, #targets do
          local tg = targets[t]
          add(tg.kind, tg.id, { kind = "obj", quest = e.id, label = tg.label })
        end
      end
    end
  end
  if opts.givers ~= false then
    for _, k in ipairs({ "n", "o" }) do
      local ids = {}
      for id in pairs(sp[k] or {}) do ids[#ids + 1] = id end
      table.sort(ids)
      for i = 1, #ids do
        local id = ids[i]
        local row = (k == "o") and D.o[id] or D.n[id]
        local qs = type(row) == "table" and ((k == "o") and row[3] or row[5]) or nil
        if type(qs) == "table" then
          local avail = {}
          for qi = 1, #qs do
            local q = ns.Quest_Get and ns.Quest_Get(qs[qi])
            if W.IsAvailable(qs[qi], q, ctx, s) then avail[#avail + 1] = qs[qi] end
          end
          if #avail > 0 then add(k, id, { kind = "avail", quests = avail, quest = avail[1] }) end
        end
      end
    end
  end
  return pins
end
