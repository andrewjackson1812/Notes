-- ForeverPriceNotes 0.3.41: quest-tab search over quests, NPCs, objects,
-- quest items and places, plus map pins and shaded spawn areas for search
-- hits and for the selected quest's objectives (Tim t6658u/t6660u/t6661u).
-- Pure Lua 5.1: no frames, no WoW API calls (the Quests tab passes what it
-- needs). Data: ForeverPriceNotes_QuestDB + ForeverPriceNotes_SpawnDB, both
-- generated from QuestieDB Forever 1.1.6 (never Classic). Plain text
-- matching, no AI: case-insensitive partial match, prefix matches first.
local _, ns = ...

local QS = {}
ns.QS = QS

QS.SOURCE = "QuestieDB Forever 1.1.6"
QS.MIN_LETTERS = 2          -- NPC/object/item/place search needs 2+ letters
QS.GROUP_CAP = 8            -- hits shown per group (lesson 16)
QS.IDS_PER_NAME = 12        -- NPC/object ids merged under one name
QS.POINTS_PER_ENTITY = 40   -- pins per entity on one map (same as the world map)
QS.SEARCH_PIN_CAP = 120     -- pins for one search hit
QS.QUEST_PIN_CAP = 200      -- pins for one selected quest (all maps)
QS.CLUSTER_POINTS = 400     -- points fed to the clusterer per entity and zone
QS.SHADES_PER_ENTITY = 6
QS.SHADE_CAP = 24           -- shaded areas for one map
QS.LINK_DIST = 4.0          -- map percent: spawns closer than this share an area
QS.SHADE_PAD = 1.5          -- map percent added around a cluster
QS.SHADE_MIN = 2.0
QS.SHADE_MAX = 25.0

local function fold(s)
  if ns.SearchNorm then return ns.SearchNorm(s) end
  if type(s) ~= "string" then return "" end
  return (s:lower():gsub("^%s+", ""):gsub("%s+$", ""))
end
QS.Fold = fold

local function W() return ns.QW end
local function spawnData() local w = W(); return w and w.SpawnData and w.SpawnData() or nil end
local function questData() return ns.Quest_Data and ns.Quest_Data() or nil end

local function usableZone(name)
  return type(name) == "string" and name ~= "" and not name:match("^Zone %d+$") and not name:match("^%d+$")
end

function QS.ZoneName(area)
  local n = ns.Quest_ZoneName and ns.Quest_ZoneName(area, "area") or nil
  if not usableZone(n) then return "Unknown zone" end
  return n
end

function QS.MapFor(area)
  if not area then return nil end
  local m = ns.Quest_UiMap and ns.Quest_UiMap(area) or nil
  if type(m) == "number" and m > 0 then return m end
  return nil
end

-- ---------------------------------------------------------------- index

local index, indexFor

function QS.ResetIndex() index, indexFor = nil, nil end

-- One record per (kind, folded name): { kind="n"|"o"|"i"|"z", name=, fold=, ids={...} }.
function QS.BuildIndex()
  local D, Qd = spawnData(), questData()
  local key = tostring(D) .. "|" .. tostring(Qd)
  if index and indexFor == key then return index end
  index, indexFor = {}, key
  local byKey = {}
  local function add(kind, id, name)
    if type(name) ~= "string" or name == "" then return end
    local f = fold(name)
    if f == "" then return end
    local k = kind .. "\1" .. f
    local r = byKey[k]
    if not r then
      r = { kind = kind, name = name, fold = f, ids = {} }
      byKey[k] = r
      index[#index + 1] = r
    end
    if #r.ids < QS.IDS_PER_NAME then r.ids[#r.ids + 1] = id end
  end
  if D then
    for id, row in pairs(D.n or {}) do if type(row) == "table" then add("n", id, row[1]) end end
    for id, row in pairs(D.o or {}) do if type(row) == "table" then add("o", id, row[1]) end end
    for id, row in pairs(D.i or {}) do if type(row) == "table" then add("i", id, row[1]) end end
  end
  if Qd and type(Qd.zones) == "table" then
    for area, name in pairs(Qd.zones) do
      if type(area) == "number" and area > 0 and usableZone(name) then add("z", area, name) end
    end
  end
  for i = 1, #index do table.sort(index[i].ids) end
  table.sort(index, function(a, b)
    if a.fold ~= b.fold then return a.fold < b.fold end
    return a.kind < b.kind
  end)
  return index
end

-- ---------------------------------------------------------------- points

local function addAll(dst, src, cap)
  for i = 1, #src - 1, 2 do
    if #dst / 2 >= cap then return end
    dst[#dst + 1] = src[i]; dst[#dst + 1] = src[i + 1]
  end
end

local function spawnZones(kind, id)
  local D = spawnData()
  if not D then return nil end
  local row = (kind == "o") and D.o[id] or D.n[id]
  if type(row) ~= "table" then return nil end
  local sp = (kind == "o") and row[2] or row[4]
  return type(sp) == "table" and sp or nil
end

-- Spawn entities behind a hit: NPCs and objects as themselves, quest items
-- through their dropper NPCs and container objects. { {k, id}, ... }
function QS.Entities(kind, ids)
  local out = {}
  local D = spawnData()
  if kind == "n" or kind == "o" then
    for i = 1, #ids do out[#out + 1] = { kind, ids[i] } end
  elseif kind == "i" and D then
    for i = 1, #ids do
      local it = D.i and D.i[ids[i]]
      if type(it) == "table" then
        if type(it[2]) == "table" then for j = 1, #it[2] do out[#out + 1] = { "n", it[2][j] } end end
        if type(it[3]) == "table" then for j = 1, #it[3] do out[#out + 1] = { "o", it[3][j] } end end
      end
    end
  end
  return out
end

-- area -> flat {x1,y1,...} for a list of entities (capped per area).
function QS.PointsByArea(ents)
  local w = W()
  local by, total = {}, {}
  for i = 1, #ents do
    local k, id = ents[i][1], ents[i][2]
    local sp = spawnZones(k, id)
    if sp then
      for area in pairs(sp) do
        local pts = w.PointsIn(k, id, area)
        if pts and #pts >= 2 then
          local l = by[area]
          if not l then l = {}; by[area] = l end
          total[area] = (total[area] or 0) + #pts / 2
          addAll(l, pts, QS.CLUSTER_POINTS)
        end
      end
    end
  end
  return by, total
end

-- Best zone: one the player prefers (current map) when the hit spawns
-- there, else the zone with the most spawns that has a map, else the most
-- spawns. Ties: lower area id.
function QS.BestArea(by, total, prefer)
  if type(prefer) == "table" then
    for i = 1, #prefer do if by[prefer[i]] then return prefer[i] end end
  end
  local best, bestN, bestMap
  for area in pairs(by) do
    local n = total[area] or 0
    local hasMap = QS.MapFor(area) ~= nil
    local better
    if not best then better = true
    elseif hasMap ~= bestMap then better = hasMap
    elseif n ~= bestN then better = n > bestN
    else better = area < best end
    if better then best, bestN, bestMap = area, n, hasMap end
  end
  return best
end

-- ---------------------------------------------------------------- clusters

-- Single-linkage clusters of spawn points (map percent). Returns
-- { {cx=, cy=, rx=, ry=, n=, px=, py=} } largest first; px/py is the real
-- spawn nearest the center (what the coordinates line shows).
function QS.Clusters(pts, linkDist)
  linkDist = tonumber(linkDist) or QS.LINK_DIST
  local n = math.floor(#pts / 2)
  if n == 0 then return {} end
  local parent = {}
  for i = 1, n do parent[i] = i end
  local function find(i)
    while parent[i] ~= i do parent[i] = parent[parent[i]]; i = parent[i] end
    return i
  end
  local cell = {}
  local function key(cx, cy) return cx * 1000 + cy end
  local d2 = linkDist * linkDist
  for i = 1, n do
    local x, y = pts[i * 2 - 1], pts[i * 2]
    local gx, gy = math.floor(x / linkDist), math.floor(y / linkDist)
    for dx = -1, 1 do
      for dy = -1, 1 do
        local l = cell[key(gx + dx, gy + dy)]
        if l then
          for _, j in ipairs(l) do
            local ex, ey = pts[j * 2 - 1] - x, pts[j * 2] - y
            if ex * ex + ey * ey <= d2 then
              local a, b = find(i), find(j)
              if a ~= b then parent[a] = b end
            end
          end
        end
      end
    end
    local k = key(gx, gy)
    local l = cell[k]
    if not l then l = {}; cell[k] = l end
    l[#l + 1] = i
  end
  local groups, order = {}, {}
  for i = 1, n do
    local r = find(i)
    local g = groups[r]
    if not g then g = {}; groups[r] = g; order[#order + 1] = r end
    g[#g + 1] = i
  end
  local out = {}
  for _, r in ipairs(order) do
    local g = groups[r]
    local sx, sy = 0, 0
    for _, i in ipairs(g) do sx = sx + pts[i * 2 - 1]; sy = sy + pts[i * 2] end
    local cx, cy = sx / #g, sy / #g
    local mx, my, best, bestD = 0, 0, g[1], math.huge
    for _, i in ipairs(g) do
      local ex, ey = pts[i * 2 - 1] - cx, pts[i * 2] - cy
      if math.abs(ex) > mx then mx = math.abs(ex) end
      if math.abs(ey) > my then my = math.abs(ey) end
      local dd = ex * ex + ey * ey
      if dd < bestD then best, bestD = i, dd end
    end
    local function clampR(v)
      v = v + QS.SHADE_PAD
      if v < QS.SHADE_MIN then v = QS.SHADE_MIN end
      if v > QS.SHADE_MAX then v = QS.SHADE_MAX end
      return v
    end
    out[#out + 1] = { cx = cx, cy = cy, rx = clampR(mx), ry = clampR(my), n = #g,
      px = pts[best * 2 - 1], py = pts[best * 2] }
  end
  table.sort(out, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    if a.px ~= b.px then return a.px < b.px end
    return a.py < b.py
  end)
  return out
end

-- Shaded areas for one entity's points: clusters of 2+ spawns only (a
-- single spawn gets a pin, never an invented area).
function QS.Shades(pts, mapID, label, cap, kind)
  local out = {}
  local cl = QS.Clusters(pts)
  for i = 1, #cl do
    if #out >= (cap or QS.SHADES_PER_ENTITY) then break end
    local c = cl[i]
    if c.n >= 2 then
      out[#out + 1] = { x = c.cx, y = c.cy, rx = c.rx, ry = c.ry, n = c.n, mapID = mapID, label = label, kind = kind or "obj" }
    end
  end
  return out
end

-- ---------------------------------------------------------------- locate

-- Where a hit is: { area=, map=, zone=, x=, y=, count=, zones= } or nil.
-- 0.3.44 (Tim, Doctor Theolen Krastinov): an NPC or object with no spawn spot that is a quest objective of a
-- dungeon/raid quest is "inside" that instance. Built once from QuestDB objectives (run time, nothing stored).
local instOf, instFor
function QS.InstanceOf(kind, id)
  local qd = questData()
  if not qd or type(qd.q) ~= "table" then return nil end
  if instFor ~= qd then
    instOf, instFor = { n = {}, o = {} }, qd
    local dset, rset = {}, {}
    for _, z in ipairs(qd.dungeons or {}) do dset[z] = true end
    for _, z in ipairs(qd.raids or {}) do rset[z] = true end
    for _, q in pairs(qd.q) do
      local z = q.z
      local word = (dset[z] and "dungeon") or (rset[z] and "raid") or nil
      if word and type(q.o) == "table" then
        for _, o in ipairs(q.o) do
          local k = (o[1] == "c" and "n") or (o[1] == "o" and "o") or nil
          local oid = tonumber(o[2])
          if k and oid and not instOf[k][oid] then instOf[k][oid] = { z, word } end
        end
      end
    end
  end
  local t = instOf[kind == "n" and "n" or (kind == "o" and "o") or "x"]
  local v = t and t[tonumber(id)]
  if v then return v[1], v[2] end
  return nil
end

function QS.Locate(kind, ids, prefer)
  if kind == "z" then
    local area = ids[1]
    return { area = area, map = QS.MapFor(area), zone = QS.ZoneName(area), place = true }
  end
  local ents = QS.Entities(kind, ids)
  local by, total = QS.PointsByArea(ents)
  local area = QS.BestArea(by, total, prefer)
  if not area then
    for i = 1, #(ids or {}) do
      local z, word = QS.InstanceOf(kind, ids[i])
      if z then return { area = z, map = QS.MapFor(z), zone = QS.ZoneName(z), inst = word } end
    end
    return nil
  end
  local cl = QS.Clusters(by[area])
  local c = cl[1]
  local nz = 0
  for _ in pairs(by) do nz = nz + 1 end
  return { area = area, map = QS.MapFor(area), zone = QS.ZoneName(area),
    x = c and c.px, y = c and c.py, count = total[area] or 0, zones = nz }
end

function QS.FormatLoc(loc)
  if not loc then return "No known location" end
  if loc.inst then return loc.zone .. " (" .. loc.inst .. ")" end
  if loc.place then
    return loc.map and (loc.zone .. "  ·  zone map") or (loc.zone .. "  ·  no map in this client")
  end
  local s = loc.zone
  if loc.x and loc.y then s = s .. string.format("  %.1f, %.1f", loc.x, loc.y) end
  if (loc.count or 0) > 1 then s = s .. string.format("  ·  %d spots", loc.count) end
  if (loc.zones or 0) > 1 then s = s .. string.format(" (+%d %s)", loc.zones - 1, loc.zones == 2 and "zone" or "zones") end
  if not loc.map then s = s .. "  ·  no map in this client" end
  return s
end

-- ---------------------------------------------------------------- search

QS.GROUPS = {
  { kind = "n", key = "__s:n", title = "NPCs" },
  { kind = "o", key = "__s:o", title = "Objects" },
  { kind = "i", key = "__s:i", title = "Quest items" },
  { kind = "z", key = "__s:z", title = "Places" },
}
QS.KIND_WORD = { n = "NPC", o = "Object", i = "Quest item", z = "Place" }

-- Returns { {kind, key, title, hits = { {kind, ids, name, prefix} }, total } }
-- (groups with no hit are left out). Quests are searched by Quest_Browse.
function QS.Search(query, opts)
  opts = opts or {}
  local q = ns.SearchQuery and ns.SearchQuery(query) or fold(query)
  local out = {}
  if (ns.SearchIsEmpty and ns.SearchIsEmpty(query)) or #q < QS.MIN_LETTERS or tonumber(q) then return out end
  local idx = QS.BuildIndex()
  local pre, sub, count = {}, {}, {}
  for _, g in ipairs(QS.GROUPS) do pre[g.kind] = {}; sub[g.kind] = {}; count[g.kind] = 0 end
  for i = 1, #idx do
    local r = idx[i]
    local at = (ns.SearchFindNorm and ns.SearchFindNorm(r.fold, q)) or r.fold:find(q, 1, true)
    if at then
      count[r.kind] = count[r.kind] + 1
      if (ns.SearchIsPrefix and ns.SearchIsPrefix(r.fold, at)) or at == 1 then
        if #pre[r.kind] < QS.GROUP_CAP then pre[r.kind][#pre[r.kind] + 1] = r end
      elseif #sub[r.kind] < QS.GROUP_CAP then
        sub[r.kind][#sub[r.kind] + 1] = r
      end
    end
  end
  for _, g in ipairs(QS.GROUPS) do
    local hits = {}
    for _, r in ipairs(pre[g.kind]) do hits[#hits + 1] = { kind = r.kind, ids = r.ids, name = r.name, prefix = true } end
    for _, r in ipairs(sub[g.kind]) do
      if #hits >= QS.GROUP_CAP then break end
      hits[#hits + 1] = { kind = r.kind, ids = r.ids, name = r.name }
    end
    if #hits > 0 then
      for _, h in ipairs(hits) do h.loc = QS.Locate(h.kind, h.ids, opts.prefer) end
      out[#out + 1] = { kind = g.kind, key = g.key, title = g.title, hits = hits, total = count[g.kind] }
    end
  end
  return out
end

-- ---------------------------------------------------------------- pins

-- Pins + shades for one search hit on its best zone (Notes map).
-- pinKind "find" (search) is labeled "Search result" on the map.
function QS.PlanHit(kind, ids, name, prefer)
  local res = { pins = {}, shades = {} }
  if kind == "z" then
    res.map = QS.MapFor(ids[1]); res.area = ids[1]
    return res
  end
  local ents = QS.Entities(kind, ids)
  local by, total = QS.PointsByArea(ents)
  local area = QS.BestArea(by, total, prefer)
  if not area then return res end
  local m = QS.MapFor(area)
  res.area, res.map = area, m
  local w = W()
  for i = 1, #ents do
    local pts = w.PointsIn(ents[i][1], ents[i][2], area)
    if pts then
      pts = w.CapPoints(pts, QS.POINTS_PER_ENTITY)
      for p = 1, #pts / 2 do
        if #res.pins >= QS.SEARCH_PIN_CAP then break end
        res.pins[#res.pins + 1] = { x = pts[p * 2 - 1], y = pts[p * 2], mapID = m, area = area,
          kind = "find", label = name, what = QS.KIND_WORD[kind], source = QS.SOURCE }
      end
    end
  end
  res.shades = QS.Shades(by[area], m, name, QS.SHADES_PER_ENTITY, "find")
  local c = QS.Clusters(by[area])[1]
  if c then res.x, res.y = c.px, c.py end
  return res
end

-- Objective targets of a quest grouped by label: { {label=, ents={ {k,id} }} }.
function QS.QuestTargets(qid, live)
  local w = W()
  local out, byLabel = {}, {}
  if not w or not w.OpenTargets then return out end
  local targets = w.OpenTargets(qid, live)
  for i = 1, #targets do
    local t = targets[i]
    local lb = t.label or (QS.KIND_WORD[t.kind] or "Objective")
    local g = byLabel[lb]
    if not g then g = { label = lb, ents = {}, item = t.item }; byLabel[lb] = g; out[#out + 1] = g end
    g.ents[#g.ents + 1] = { t.kind, t.id }
  end
  return out
end

-- Pins (pickup, turn-in, objectives on every zone) and shades for one quest.
-- Returns { pins, shades, where = { {label, loc} }, objMap, objArea }.
function QS.PlanQuest(q, qid, live, prefer)
  local res = { pins = {}, shades = {}, where = {} }
  local function place(p, kind)
    if type(p) ~= "table" then return end
    local x, y = tonumber(p[5]), tonumber(p[6])
    if not x or not y then return end
    local area = tonumber(p[7]) or q.z
    -- p[4] is already a uiMapID; p[7] and q.z are areaIDs. Quest_UiMap looks up
    -- areaIDs first, and 65 data.ui keys are also uiMap values (1 of those
    -- maps to itself). 1437 is the Wetlands map, while area 1437 maps to
    -- 1419 Blasted Lands.
    local m4 = tonumber(p[4])
    res.pins[#res.pins + 1] = {
      x = x, y = y,
      mapID = (m4 and m4 > 0) and m4 or ns.Quest_UiMap(area),
      area = area, kind = kind, label = p[3] or kind, source = QS.SOURCE,
    }
  end
  place(q.s, "pickup")
  place(q.e, "turnin")
  if not spawnData() then
    res.noSpawns = true
    return res
  end
  local w = W()
  local groups = QS.QuestTargets(qid, live)
  local bestArea, bestN = nil, -1
  for gi = 1, #groups do
    local g = groups[gi]
    local by, total = QS.PointsByArea(g.ents)
    local area = QS.BestArea(by, total, prefer)
    local loc
    if area then
      local c = QS.Clusters(by[area])[1]
      local nz = 0
      for _ in pairs(by) do nz = nz + 1 end
      loc = { area = area, map = QS.MapFor(area), zone = QS.ZoneName(area), x = c and c.px, y = c and c.py,
        count = total[area] or 0, zones = nz }
      if (total[area] or 0) > bestN and loc.map then bestArea, bestN = area, total[area] end
    end
    res.where[#res.where + 1] = { label = g.label, loc = loc, item = g.item }
    -- Pins and shades on every zone the target spawns in (each map shows its own).
    for a, pts in pairs(by) do
      local m = QS.MapFor(a)
      if m then
        for e = 1, #g.ents do
          local ep = w.PointsIn(g.ents[e][1], g.ents[e][2], a)
          if ep then
            ep = w.CapPoints(ep, QS.POINTS_PER_ENTITY)
            for p = 1, #ep / 2 do
              if #res.pins >= QS.QUEST_PIN_CAP then break end
              res.pins[#res.pins + 1] = { x = ep[p * 2 - 1], y = ep[p * 2], mapID = m, area = a,
                kind = "obj", label = g.label, source = QS.SOURCE }
            end
          end
        end
        local sh = QS.Shades(pts, m, g.label, QS.SHADES_PER_ENTITY, "obj")
        for s = 1, #sh do
          if #res.shades >= QS.SHADE_CAP * 3 then break end
          res.shades[#res.shades + 1] = sh[s]
        end
      end
    end
  end
  res.objArea = bestArea
  res.objMap = bestArea and QS.MapFor(bestArea) or nil
  return res
end

-- Shades drawn on one map, largest first, capped (performance).
function QS.ShadesForMap(shades, mapID)
  local out = {}
  if type(shades) ~= "table" then return out end
  for i = 1, #shades do
    local s = shades[i]
    if not s.mapID or not mapID or s.mapID == mapID then out[#out + 1] = s end
  end
  table.sort(out, function(a, b)
    if (a.n or 0) ~= (b.n or 0) then return (a.n or 0) > (b.n or 0) end
    if a.x ~= b.x then return a.x < b.x end
    return a.y < b.y
  end)
  while #out > QS.SHADE_CAP do table.remove(out) end
  return out
end
