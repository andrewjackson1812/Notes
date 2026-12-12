-- ForeverPriceNotes 0.3.44: one reader for "where does this item come from".
-- Pure Lua 5.1: no frames, no sends, and it never loads data. Callers pass
-- what is already loaded (0.3.44: the !item whisper reply NEVER loads; the
-- data is preloaded out of combat after login; tooltips and the BiS window
-- never load from here, lessons 60 and 74).
-- Data (0.3.43 fold-in, Tim 01 Dec 2026 "one location"): every fact has ONE home.
-- Derived here at runtime, never stored twice:
--   d<instance>.<boss#>  from RewardDB.drops (boss# 0 = trash); the rate lives only in drops
--   q<questID>           from RewardDB.q (r / c / o lists); title and level from QuestDB
--   c<prof>.<recipe#>    from ProfDB recipes[prof][#].it
--   m                    from SpawnDB.i[itemID] (open-world mob drops, QuestieDB Forever)
-- Stored in RewardDB.src[itemID] only when nothing else holds the fact:
--   v<vendor#>[:cost]    RewardDB.vendors (location in SpawnDB when the NPC has points there)
--   D drop (creature not named), N<npcID> drops from that NPC (SpawnDB), x<note#> RewardDB.notes
-- 0.3.44 world drops (Tim: "just state world drop and its % drop"): RewardDB.world[itemID] = chance in
-- thousandths of a percent (550 = 0.55%), or false. A world drop has no boss, trash or mob ref; its one line is
-- "world drop, X%". Learn refs w<itemID> point a recipe at its world-drop recipe item.
-- Recipe sources: RewardDB.learn[prof][#] = "<how>|refs|flags" (S.LearnText).
local _, ns = ...

local S = {}
ns.ISRC = S

S.MSG_MAX = 255

function S.Parse(str)
  local out = {}
  if type(str) ~= "string" then return out end
  for ref in str:gmatch("[^;]+") do
    local k = ref:sub(1, 1)
    if k == "d" then
      local inst, boss = ref:match("^d([%w_]+)%.(%d+)$")
      if inst then out[#out + 1] = { k = "d", inst = tonumber(inst) or inst, boss = tonumber(boss) } end
    elseif k == "q" then
      local id = tonumber(ref:sub(2))
      if id then out[#out + 1] = { k = "q", id = id } end
    elseif k == "c" then
      local p, i = ref:match("^c(%a+)%.(%d+)$")
      if p then out[#out + 1] = { k = "c", prof = p, i = tonumber(i) } end
    elseif k == "v" then
      local v, cost = ref:match("^v(%d+):?(.*)$")
      if v then out[#out + 1] = { k = "v", v = tonumber(v), cost = (cost ~= "" and cost) or nil } end
    elseif ref == "m" then
      out[#out + 1] = { k = "m" }
    elseif ref == "g" then
      out[#out + 1] = { k = "g" }
    elseif k == "N" then
      local id = tonumber(ref:sub(2))
      if id then out[#out + 1] = { k = "N", id = id } end
    elseif k == "x" then
      local id = tonumber(ref:sub(2))
      if id then out[#out + 1] = { k = "x", id = id } end
    elseif k == "w" and ref:match("^w%d*$") then
      out[#out + 1] = { k = "w", id = tonumber(ref:sub(2)) }
    elseif ref == "D" or ref == "V" or ref == "Q" or ref == "t" or ref == "u" then
      out[#out + 1] = { k = ref }
    elseif ref:match("^%+%d+$") then
      -- +N = N more vendors that are not named in the list. Other unknown tokens stay ignored.
      local n = tonumber(ref:sub(2))
      if n and n > 0 then out[#out + 1] = { k = "+", n = n } end
    end
  end
  return out
end

-- ---------------------------------------------------------------- derived refs (0.3.43 fold-in)
-- Built once per loaded table (weak cache), so a store update shows everywhere at once.
local refCache = setmetatable({}, { __mode = "k" })
local craftCache = setmetatable({}, { __mode = "k" })

local function addRef(idx, i, ref)
  i = tonumber(i)
  if not i then return end
  local l = idx[i]
  if not l then l = { seen = {} }; idx[i] = l end
  if not l.seen[ref] then l.seen[ref] = true; l[#l + 1] = ref end
end

-- itemID -> { "d36.1", "q123", ... } from drops and quest rewards.
function S.RefIndex(rw)
  if type(rw) ~= "table" then return {} end
  local idx = refCache[rw]
  if idx then return idx end
  idx = {}
  local insts = {}
  for inst in pairs(type(rw.drops) == "table" and rw.drops or {}) do insts[#insts + 1] = inst end
  table.sort(insts, function(a, b)
    local na, nb = type(a) == "number", type(b) == "number"
    if na ~= nb then return na end
    if na then return a < b end
    return tostring(a) < tostring(b)
  end)
  for _, inst in ipairs(insts) do
    local d = rw.drops[inst]
    if type(d) == "table" then
      for bi, b in ipairs(type(d.bosses) == "table" and d.bosses or {}) do
        for _, it in ipairs(type(b[2]) == "table" and b[2] or {}) do addRef(idx, it, "d" .. tostring(inst) .. "." .. bi) end
      end
      for _, it in ipairs(type(d.trash) == "table" and d.trash or {}) do addRef(idx, it, "d" .. tostring(inst) .. ".0") end
    end
  end
  local qids = {}
  for qid in pairs(type(rw.q) == "table" and rw.q or {}) do qids[#qids + 1] = qid end
  table.sort(qids)
  for _, qid in ipairs(qids) do
    local e = rw.q[qid]
    if type(e) == "table" then
      for _, k in ipairs({ "r", "c" }) do
        local l = e[k]
        if type(l) == "table" then for j = 1, #l, 2 do addRef(idx, l[j], "q" .. qid) end end
      end
      if type(e.o) == "table" then for _, it in ipairs(e.o) do addRef(idx, it, "q" .. qid) end end
    end
  end
  refCache[rw] = idx
  return idx
end

-- itemID -> { "calchemy.12", ... } from ProfDB it= (the made item).
function S.CraftIndex(prof)
  if type(prof) ~= "table" or type(prof.recipes) ~= "table" then return {} end
  local idx = craftCache[prof]
  if idx then return idx end
  idx = {}
  local keys = {}
  for p in pairs(prof.recipes) do keys[#keys + 1] = p end
  table.sort(keys)
  for _, p in ipairs(keys) do
    for i, row in ipairs(prof.recipes[p]) do
      if type(row) == "table" and tonumber(row.it) then addRef(idx, row.it, "c" .. p .. "." .. i) end
    end
  end
  craftCache[prof] = idx
  return idx
end

-- World drop? Returns true, chance in percent (or nil when too little data).
function S.World(rw, itemId)
  if type(rw) ~= "table" or type(rw.world) ~= "table" then return false end
  local w = rw.world[tonumber(itemId) or 0]
  if w == nil then return false end
  local p = tonumber(w)
  return true, (p and p > 0) and p / 1000 or nil
end

-- 0.3.45 (Claude review 0.3.44 finding 1): an item seen in only 1 or 2 instances is an
-- instance drop, not a world drop. RewardDB.few[itemID] = { chance x1000 or false, inst, inst }.
-- Returns nil, or { pct = percent or nil, insts = { key, ... } }.
function S.Few(rw, itemId)
  if type(rw) ~= "table" or type(rw.few) ~= "table" then return nil end
  local e = rw.few[tonumber(itemId) or 0]
  if type(e) ~= "table" then return nil end
  local p = tonumber(e[1])
  local insts = {}
  for k = 2, #e do insts[#insts + 1] = e[k] end
  return { pct = (p and p > 0) and p / 1000 or nil, insts = insts }
end

-- "drops in Ruins of Ahn'Qiraj and Ahn'Qiraj Temple (raids, not released), 1.3%".
-- cap = true -> "Drops in ...". Names come from RewardDB.drops (the one home of instance names).
function S.FewText(rw, itemId, env, cap)
  local fw = S.Few(rw, itemId)
  if not fw then return nil end
  env = env or {}
  local names, raids, nrs = {}, 0, 0
  local rows = {}
  for _, key in ipairs(fw.insts) do
    local d = type(rw.drops) == "table" and rw.drops[tonumber(key) or key] or nil
    local nr = d and d.raid and env.raidNote and env.raidNote(key) or nil
    rows[#rows + 1] = { name = d and d[1] or "an instance", raid = d and d.raid == true, nr = nr and nr.short or nil }
    if d and d.raid then raids = raids + 1 end
    if nr then nrs = nrs + 1 end
  end
  local text
  if #rows > 0 and raids == #rows and (nrs == 0 or nrs == #rows) then
    for _, r in ipairs(rows) do names[#names + 1] = r.name end
    local tag = (#rows > 1 and "raids" or "raid") .. ((nrs > 0 and rows[1].nr) and (", " .. rows[1].nr) or "")
    text = table.concat(names, " and ") .. " (" .. tag .. ")"
  else
    for _, r in ipairs(rows) do
      names[#names + 1] = r.name .. (r.raid and (r.nr and (" (raid, " .. r.nr .. ")") or " (raid)") or "")
    end
    text = table.concat(names, " and ")
  end
  local c = S.WorldChance(fw.pct)
  return (cap and "Drops in " or "drops in ") .. text .. (c and (", " .. c) or "")
end

-- "12%" / "1.5%" / "0.5%" / "0.02%" / "0.003%" for a world-drop chance (percent).
function S.WorldChance(p)
  p = tonumber(p)
  if not p or p <= 0 then return nil end
  if p >= 10 then return string.format("%d%%", math.floor(p + 0.5)) end
  if p >= 0.1 then return (string.format("%.1f", p):gsub("%.0$", "")) .. "%" end
  if p >= 0.01 then return string.format("%.2f%%", p) end
  return string.format("%.3f%%", p)
end

-- "world drop, 0.5%" (or "world drop" with no rate); cap = true -> "World drop, 0.5%".
function S.WorldText(p, cap)
  local c = S.WorldChance(p)
  return (cap and "World drop" or "world drop") .. (c and (", " .. c) or "")
end

-- All refs for one item: derived (d, q, c, m, w) + stored (v, D, N, x).
-- A world drop gets only "w" for its drop facts: no boss, trash or mob ref (one fact, one place).
function S.Refs(itemId, env)
  itemId = tonumber(itemId)
  local out = {}
  if not itemId or type(env) ~= "table" or type(env.rw) ~= "table" then return out end
  local isWorld = S.World(env.rw, itemId) or S.Few(env.rw, itemId) ~= nil
  local function push(l)
    if l then for _, r in ipairs(l) do
      if not (isWorld and r:sub(1, 1) == "d") then out[#out + 1] = r end
    end end
  end
  push(S.RefIndex(env.rw)[itemId])
  if env.prof then push(S.CraftIndex(env.prof)[itemId]) end
  if isWorld then
    out[#out + 1] = "w"
  else
    local D = env.spawn
    local it = D and type(D.i) == "table" and D.i[itemId]
    if it and type(it[2]) == "table" and #it[2] > 0 then out[#out + 1] = "m" end
  end
  -- 0.3.53: gathered from world objects (SpawnDB i[item][3], or RewardDB.gather when SpawnDB is not loaded)
  if S.HasGather(itemId, env) then out[#out + 1] = "g" end
  local stored = type(env.rw.src) == "table" and env.rw.src[itemId]
  if type(stored) == "string" then
    for ref in stored:gmatch("[^;]+") do
      local k = ref:sub(1, 1)
      if not (isWorld and (k == "N" or k == "D" or k == "w")) then out[#out + 1] = ref end
    end
  end
  return out
end

-- First zone name and point of an NPC in SpawnDB (the one home for NPC locations).
local function npcPlace(D, npc, env)
  local n = D and type(D.n) == "table" and D.n[npc]
  if not n then return nil end
  local zone, x, y
  if type(n[4]) == "table" then
    local areas = {}
    for a in pairs(n[4]) do areas[#areas + 1] = a end
    table.sort(areas, function(a, b) return tostring(a) < tostring(b) end)
    for _, a in ipairs(areas) do
      zone = env.zone and env.zone(a) or nil
      if zone then
        local pts = n[4][a]
        if type(pts) == "string" and #pts >= 8 then
          -- SpawnDB keeps xx.yy; show one decimal like the map pins
          x = math.floor((tonumber(pts:sub(1, 4)) or 0) / 10 + 0.5) / 10
          y = math.floor((tonumber(pts:sub(5, 8)) or 0) / 10 + 0.5) / 10
        end
        break
      end
    end
  end
  return n[1], zone, x, y
end
S.NpcPlace = npcPlace

-- First zone name of a world object in SpawnDB.
local function objPlace(D, oid, env)
  local o = D and type(D.o) == "table" and D.o[oid]
  if not o then return nil end
  local zone
  if type(o[2]) == "table" then
    local areas = {}
    for a in pairs(o[2]) do areas[#areas + 1] = a end
    table.sort(areas, function(a, b) return tostring(a) < tostring(b) end)
    for _, a in ipairs(areas) do
      zone = env.zone and env.zone(a) or nil
      if zone then break end
    end
  end
  return o[1], zone
end
S.ObjPlace = objPlace

-- True when this item has a gathered / world-object source in live SpawnDB or the RewardDB bake.
function S.HasGather(itemId, env)
  itemId = tonumber(itemId)
  if not itemId or type(env) ~= "table" then return false end
  local D = env.spawn
  local it = D and type(D.i) == "table" and D.i[itemId]
  if it and type(it[3]) == "table" and #it[3] > 0 then return true end
  local g = type(env.rw) == "table" and type(env.rw.gather) == "table" and env.rw.gather[itemId]
  return type(g) == "table" and #g > 0
end

-- Dungeon / raid name for a quest: live QuestDB + GoldInstances when loaded, else RewardDB.qdungeon.
function S.QuestDungeon(qid, qrec, env)
  qid = tonumber(qid)
  if qrec and qrec.z and ns.Quest_InstanceName then
    local n = ns.Quest_InstanceName(qrec.z)
    if type(n) == "string" and n ~= "" then return n end
  end
  local rw = env and env.rw
  local n = qid and type(rw) == "table" and type(rw.qdungeon) == "table" and rw.qdungeon[qid]
  if type(n) == "string" and n ~= "" then return n end
  return nil
end

-- What is loaded right now (never loads anything).
function S.Env()
  local rw = ns.RW and ns.RW.DB and ns.RW.DB() or nil
  local prof = (type(rawget(_G, "ForeverPriceNotes_ProfDB")) == "table") and rawget(_G, "ForeverPriceNotes_ProfDB") or nil
  local spawn = ns.QW and ns.QW.SpawnData and ns.QW.SpawnData() or nil
  if not spawn and type(ForeverPriceNotesSpawnData) == "table" then spawn = ForeverPriceNotesSpawnData end
  return {
    rw = rw,
    prof = prof,
    spawn = spawn,
    quest = function(qid)
      if ns.Quest_IsLoaded and ns.Quest_IsLoaded() and ns.Quest_Get then return ns.Quest_Get(qid) end
      return nil
    end,
    questLink = ns.buildQuestLink,
    zone = function(area)
      if ns.Quest_ZoneName then
        local z = ns.Quest_ZoneName(area, "area")
        if z and z ~= "Unknown zone" and z ~= "Other" then return z end
      end
      return nil
    end,
    raidNote = ns.RaidNotReleased,
  }
end

local function dropPct(d, boss, itemId)
  local b = d and d.bosses and d.bosses[boss]
  if not b then return nil end
  local ids, pct = b[2] or {}, b[3] or {}
  for k = 1, #ids do
    if ids[k] == itemId then
      local p = tonumber(pct[k]) or 0
      return p > 0 and p / 10 or nil
    end
  end
  return nil
end

local function chance(p)
  if ns.RW and ns.RW.ChanceText then return ns.RW.ChanceText(p) end
  p = tonumber(p)
  if not p or p <= 0 then return nil end
  if p >= 10 then return string.format("%d%%", math.floor(p + 0.5)) end
  return string.format("%.1f%%", p)
end
S.Chance = chance

-- Structured facts for one item: { drops, trash, quests, crafted, vendors, mobs, loaded }.
-- loaded = false when the reward store itself is not loaded (unknown, not "no source").
function S.Facts(itemId, env)
  itemId = tonumber(itemId)
  env = env or S.Env()
  local f = { drops = {}, trash = {}, quests = {}, crafted = {}, vendors = {}, mobs = {}, gathers = {}, mobTotal = 0, notes = {}, loaded = false }
  local rw = env.rw
  if not itemId or type(rw) ~= "table" then return f end
  f.loaded = true
  local refs = S.Parse(table.concat(S.Refs(itemId, env), ";"))
  local npcSeen, npcList = {}, {}
  for _, r in ipairs(refs) do
    if r.k == "d" then
      local d = type(rw.drops) == "table" and rw.drops[r.inst] or nil
      if d then
        local nr = d.raid and env.raidNote and env.raidNote(r.inst) or nil
        local row = { inst = r.inst, where = d[1] or "Unnamed instance", raid = d.raid == true,
          notReleased = nr and nr.short or nil }
        if r.boss and r.boss > 0 and d.bosses and d.bosses[r.boss] then
          row.boss = d.bosses[r.boss][1]
          row.pct = dropPct(d, r.boss, itemId)
          f.drops[#f.drops + 1] = row
        else
          f.trash[#f.trash + 1] = row
        end
      end
    elseif r.k == "q" then
      local q = env.quest and env.quest(r.id) or nil
      -- 0.3.45 (Claude review 0.3.44 finding 4): QuestDB loads only with the Quests window, so the
      -- reply takes the title / level from RewardDB.q (a build-time copy of QuestDB n / lv).
      local rq = type(rw.q) == "table" and rw.q[r.id] or nil
      local rt = type(rq) == "table" and type(rq.t) == "string" and rq.t or nil
      f.quests[#f.quests + 1] = { id = r.id, title = (q and q.n) or rt, lv = (q and tonumber(q.lv)) or (rq and tonumber(rq.l)) or 0,
        fac = q and S.QuestFaction(q.ra) or nil, q = q, dungeon = S.QuestDungeon(r.id, q, env) }
    elseif r.k == "c" then
      local cat = env.prof
      local row = cat and cat.recipes and cat.recipes[r.prof] and cat.recipes[r.prof][r.i] or nil
      local pname
      for _, p in ipairs(cat and cat.profs or {}) do if p.id == r.prof then pname = p.name end end
      if row then
        f.crafted[#f.crafted + 1] = { prof = pname or r.prof, sk = tonumber(row.sk), name = row.n, how = row.how, d = row.d }
      elseif not cat then
        f.crafted[#f.crafted + 1] = { prof = r.prof:sub(1, 1):upper() .. r.prof:sub(2), unloaded = true }
      end
    elseif r.k == "v" then
      local v = type(rw.vendors) == "table" and rw.vendors[r.v] or nil
      if v then
        local zone, x, y = v[3] or nil, v[4] or nil, v[5] or nil
        if not zone and v[2] and env.spawn then
          local _, z, px, py = npcPlace(env.spawn, v[2], env)
          zone, x, y = z, px, py
        end
        f.vendors[#f.vendors + 1] = { name = v[1], zone = zone, x = x, y = y, cost = r.cost }
      end
    elseif r.k == "m" then
      local D = env.spawn
      local it = D and D.i and D.i[itemId]
      for _, npc in ipairs(it and type(it[2]) == "table" and it[2] or {}) do
        if not npcSeen[npc] then npcSeen[npc] = true; npcList[#npcList + 1] = npc end
      end
    elseif r.k == "N" then
      if not npcSeen[r.id] then npcSeen[r.id] = true; table.insert(npcList, 1, r.id) end
    elseif r.k == "w" then
      if S.Few(rw, itemId) then
        f.few = S.FewText(rw, itemId, env, false); f.fewLong = S.FewText(rw, itemId, env, true)
      else
        local _, p = S.World(rw, itemId)
        f.world = true; f.worldPct = p
      end
    elseif r.k == "D" then
      f.unnamedDrop = true
    elseif r.k == "x" then
      local t = type(rw.notes) == "table" and rw.notes[r.id] or nil
      if type(t) == "string" and t ~= "" then f.notes[#f.notes + 1] = t end
    end
  end
  f.mobTotal = #npcList
  if #npcList > 0 then
    if not env.spawn then
      f.mobUnloaded = true
    else
      for k = 1, #npcList do
        if #f.mobs >= 3 then break end
        local name, zone = npcPlace(env.spawn, npcList[k], env)
        if name then f.mobs[#f.mobs + 1] = { name = name, zone = zone } end
      end
    end
  end
  -- 0.3.53: live SpawnDB object list first; RewardDB.gather is the !item fallback when SpawnDB is not loaded.
  do
    local seen, D = {}, env.spawn
    local it = D and D.i and D.i[itemId]
    if it and type(it[3]) == "table" then
      for _, oid in ipairs(it[3]) do
        local name, zone = objPlace(D, oid, env)
        if type(name) == "string" and name ~= "" then
          local key = name .. "\0" .. (zone or "")
          if not seen[key] and #f.gathers < 4 then
            seen[key] = true
            f.gathers[#f.gathers + 1] = { name = name, zone = zone }
          end
        end
      end
    end
    local baked = type(rw.gather) == "table" and rw.gather[itemId]
    if #f.gathers == 0 and type(baked) == "table" then
      for _, row in ipairs(baked) do
        local name, zone = row[1], row[2]
        if type(name) == "string" and name ~= "" then
          local key = name .. "\0" .. (type(zone) == "string" and zone or "")
          if not seen[key] and #f.gathers < 4 then
            seen[key] = true
            f.gathers[#f.gathers + 1] = { name = name, zone = (type(zone) == "string" and zone ~= "" and zone) or nil }
          end
        end
      end
    elseif type(baked) == "table" then
      -- live SpawnDB had the object but no zone (Quest_ZoneName not loaded): take the zone from the bake
      for _, g in ipairs(f.gathers) do
        if not g.zone then
          for _, row in ipairs(baked) do
            if row[1] == g.name and type(row[2]) == "string" and row[2] ~= "" then g.zone = row[2]; break end
          end
        end
      end
    end
  end
  table.sort(f.drops, function(a, b)
    local pa, pb = a.pct or 0, b.pct or 0
    if pa ~= pb then return pa > pb end
    return tostring(a.where) < tostring(b.where)
  end)
  return f
end

function S.HasAny(f)
  return #f.drops + #f.trash + #f.quests + #f.crafted + #f.vendors + #f.notes + #(f.gathers or {}) > 0 or f.mobTotal > 0
    or f.mobUnloaded == true or f.world == true or f.few ~= nil or f.unnamedDrop == true
end

local function placeText(row)
  local where = row.where
  if row.raid then where = where .. (row.notReleased and (" (raid, " .. row.notReleased .. ")") or " (raid)") end
  return where
end

local function vendorText(v, long)
  local s = (long and "Sold by " or "sold by ") .. v.name
  if v.zone then
    s = s .. (long and " in " or ", ") .. v.zone
    if v.x and v.y then s = s .. string.format(" (%s, %s)", tostring(v.x), tostring(v.y)) end
  end
  if v.cost then s = s .. (long and " for " or ", ") .. v.cost end
  return s
end

local function craftText(c, long)
  local s = (long and "Crafted: " or "crafted: ") .. c.prof
  if c.sk and c.sk > 0 then s = s .. " " .. c.sk end
  return s
end

local function mobText(f, long)
  local m = f.mobs[1]
  if not m then return nil end
  local s = (long and "Drops from " or "dropped by ") .. m.name .. (m.zone and (" (" .. m.zone .. ")") or "")
  if f.mobTotal > 1 then s = s .. " +" .. (f.mobTotal - 1) .. " more" end
  return s
end


-- 0.3.49 (Tim t6892u / t6893u): only show the unnamed-creature line when no
-- boss, trash, mob, vendor, quest or crafter is already named.
local function gatherText(f, long)
  local g = f.gathers and f.gathers[1]
  if not g or type(g.name) ~= "string" or g.name == "" then return nil end
  local s = (long and "Gathered from " or "gathered from ") .. g.name
  if type(g.zone) == "string" and g.zone ~= "" then
    -- 0.3.54: zone display (Un'Goro) lives in Quest_ZoneName / usableZoneName; do not change QuestDB or the bake
    local shown = (ns.Quest_ZoneName and ns.Quest_ZoneName(g.zone)) or g.zone
    if type(shown) ~= "string" or shown == "" or shown == "Unknown zone" or shown == "Other" then shown = g.zone end
    s = s .. " in " .. shown
  end
  if #f.gathers > 1 then s = s .. " +" .. (#f.gathers - 1) .. " more" end
  return s
end

local function hasNamedSource(f)
  if type(f) ~= "table" then return false end
  for _, d in ipairs(f.drops or {}) do
    if type(d.boss) == "string" and d.boss ~= "" then return true end
  end
  if f.trash and f.trash[1] then return true end
  if mobText(f, false) then return true end
  for _, v in ipairs(f.vendors or {}) do
    if type(v.name) == "string" and v.name ~= "" then return true end
  end
  for _, q in ipairs(f.quests or {}) do
    if type(q.title) == "string" and q.title ~= "" then return true end
  end
  for _, c in ipairs(f.crafted or {}) do
    if not c.unloaded then
      if (type(c.name) == "string" and c.name ~= "") or (type(c.prof) == "string" and c.prof ~= "") then
        return true
      end
    end
  end
  if f.world or f.few or f.fewLong then return true end
  if gatherText(f, false) then return true end
  return false
end

-- Parts for the one-line whisper reply, best first.
-- A world drop leads with "world drop, X%" and never names a boss, mob or instance.
function S.ShortParts(f, env)
  env = env or {}
  local parts = {}
  if f.world then parts[#parts + 1] = S.WorldText(f.worldPct) end
  if f.few then parts[#parts + 1] = f.few end
  for k = 1, math.min(2, #f.drops) do
    local d = f.drops[k]
    local c = chance(d.pct)
    parts[#parts + 1] = d.boss .. " (boss) in " .. placeText(d) .. (c and (", " .. c) or "")
  end
  if #f.quests > 0 then
    local q
    for _, qq in ipairs(f.quests) do if qq.title then q = qq; break end end
    if q and env.questLink then
      local link = env.questLink(q.id, q.lv, q.title)
      if link then
        -- 0.3.53 (Tim 18:38 EST): quest <link> (<dungeon>) when the quest is tied to a dungeon; else quest <link>
        local qpart = "quest " .. link
        if type(q.dungeon) == "string" and q.dungeon ~= "" then qpart = qpart .. " (" .. q.dungeon .. ")" end
        if #f.quests > 1 then qpart = qpart .. " +" .. (#f.quests - 1) .. " more" end
        parts[#parts + 1] = qpart
      end
    end
  end
  if f.crafted[1] then parts[#parts + 1] = craftText(f.crafted[1], false) end
  if f.vendors[1] then parts[#parts + 1] = vendorText(f.vendors[1], false) end
  local g = gatherText(f, false)
  if g then parts[#parts + 1] = g end
  if f.world or f.few then return parts end
  if f.trash[1] then parts[#parts + 1] = "trash in " .. placeText(f.trash[1]) end
  local m = mobText(f, false)
  if m then parts[#parts + 1] = m end
  if f.unnamedDrop and not hasNamedSource(f) then parts[#parts + 1] = "drops from a creature (name not known yet)" end
  if f.notes[1] then parts[#parts + 1] = f.notes[1] end
  return parts
end

-- One whisper line, never over MSG_MAX bytes (link escape text counts).
-- Returns text, or nil + "unknown" (store not loaded) / "nomatch" / "toolong".
function S.BuildReply(link, itemId, env)
  env = env or S.Env()
  local f = S.Facts(itemId, env)
  if not f.loaded then return nil, "unknown" end
  if type(link) ~= "string" or link == "" then return nil, "toolong" end
  local parts = S.ShortParts(f, env)
  if #parts == 0 then
    local text = link .. ": no drop, quest, craft, vendor or gathered source in my Forever data"
    if #text > S.MSG_MAX then return nil, "toolong" end
    return text, "nomatch"
  end
  local text = link .. ": "
  local used = 0
  for _, p in ipairs(parts) do
    local add = (used > 0 and "; " or "") .. p
    if #text + #add <= S.MSG_MAX then
      text = text .. add
      used = used + 1
    end
  end
  if used == 0 then return nil, "toolong" end
  return text
end

-- Quest faction from its QuestDB race mask: "a", "h" or nil (both / unknown).
-- Uses the Quests tab's own mask math when loaded; the plain low bits otherwise.
local A_BITS, H_BITS = { 0, 2, 3, 6, 10 }, { 1, 4, 5, 7, 8, 9 }
local facMemo = {}
function S.QuestFaction(ra)
  ra = tonumber(ra)
  if not ra or ra == 0 then return nil end
  if facMemo[ra] ~= nil then return facMemo[ra] or nil end
  local a, h
  if ns.Quest_MatchesFaction then
    a = ns.Quest_MatchesFaction(ra, "Alliance", false)
    h = ns.Quest_MatchesFaction(ra, "Horde", false)
  else
    local function has(bits) for _, b in ipairs(bits) do if math.floor(ra / 2 ^ b) % 2 == 1 then return true end end return false end
    a, h = has(A_BITS), has(H_BITS)
  end
  local v = (a and not h) and "a" or ((h and not a) and "h" or false)
  facMemo[ra] = v
  return v or nil
end

-- A quest (or a quest before it, up to 3 steps) that starts from an item
-- that drops in a raid: SpawnDB i[item][4] = the quest the item starts,
-- RewardDB drops says where the item drops. Nothing is stored twice.
local startCache = setmetatable({}, { __mode = "k" })
local function startItems(D)
  if type(D) ~= "table" or type(D.i) ~= "table" then return {} end
  local m = startCache[D]
  if m then return m end
  m = {}
  for id, it in pairs(D.i) do
    local q = type(it) == "table" and tonumber(it[4]) or nil
    if q then m[q] = id end
  end
  startCache[D] = m
  return m
end

local function itemDropsInRaid(id, env)
  for _, ref in ipairs(S.RefIndex(env.rw)[tonumber(id) or 0] or {}) do
    local inst = ref:match("^d([%w_]+)%.")
    local d = inst and env.rw.drops and env.rw.drops[tonumber(inst) or inst]
    if d and d.raid then return true end
  end
  return false
end

local function needsRaidDrop(qid, q, env, depth)
  if type(env.rw) ~= "table" or not qid then return false end
  depth = depth or 0
  local starts = startItems(env.spawn)
  if starts[qid] and itemDropsInRaid(starts[qid], env) then return true end
  if depth >= 3 or type(q) ~= "table" or type(q.ps) ~= "table" then return false end
  for _, pid in ipairs(q.ps) do
    local pq = env.quest and env.quest(pid) or nil
    if needsRaidDrop(pid, pq, env, depth + 1) then return true end
  end
  return false
end

local function questLine(f, env, want)
  local list = {}
  for _, q in ipairs(f.quests) do
    if q.title and (not want or want == "b" or not q.fac or q.fac == want) then list[#list + 1] = q end
  end
  if #list == 0 then
    if f.quests[1] and not f.quests[1].title then return "Quest reward (its name loads with the quest data)" end
    return nil
  end
  local qa, qh
  for _, q in ipairs(list) do
    if q.fac == "a" and not qa then qa = q end
    if q.fac == "h" and not qh then qh = q end
  end
  local text
  if (not want or want == "b") and qa and qh then
    text = "Quest reward: " .. qa.title .. " · Alliance / " .. qh.title .. " · Horde"
    if #list > 2 then text = text .. " (+" .. (#list - 2) .. " more)" end
    if needsRaidDrop(qa.id, qa.q, env) or needsRaidDrop(qh.id, qh.q, env) then text = text .. " (needs a raid drop)" end
    return text
  end
  local q = list[1]
  text = "Quest reward: " .. q.title
  if needsRaidDrop(q.id, q.q, env) then text = text .. " (needs a raid drop)" end
  if #list > 1 then text = text .. " (+" .. (#list - 1) .. " more)" end
  return text
end

-- One long line for the BiS window / tooltip, or nil when the store has
-- nothing it can name. want = "a" / "h" / "b" (the BiS row's faction) picks
-- the matching quest when an item has one per faction.
-- Order: boss drop (best chance) > quest > craft > vendor > world drop >
-- open-world creature > instance trash > note > unnamed creature.
function S.LongLine(itemId, env, want)
  env = env or S.Env()
  local f = S.Facts(itemId, env)
  if not f.loaded then return nil end
  local d = f.drops[1]
  if d then
    local c = chance(d.pct)
    return "Drops from " .. d.boss .. " in " .. placeText(d) .. (c and (" (" .. c .. ")") or "")
  end
  local ql = questLine(f, env, want)
  if ql then return ql end
  local c = f.crafted[1]
  if c and not c.unloaded then return craftText(c, true) end
  if c then return "Crafted (its profession loads with the profession data)" end
  if f.vendors[1] then return vendorText(f.vendors[1], true) end
  if f.world then return S.WorldText(f.worldPct, true) end
  if f.fewLong then return f.fewLong end
  local g = gatherText(f, true)
  if g then return g end
  local m = mobText(f, true)
  if m then return m end
  if f.mobUnloaded then return "Drops from a creature (its name loads with the quest data)" end
  if f.trash[1] then return "Trash drop in " .. placeText(f.trash[1]) end
  if f.notes[1] then return f.notes[1] end
  if f.unnamedDrop and not hasNamedSource(f) then return "Drops from a creature in Forever (its name isn't known yet)" end
  return nil
end

-- ---------------------------------------------------------------- recipe sources (0.3.43 fold-in)
-- RewardDB.learn[prof][#] = "<how>|ref;ref|flags" (ProfDB keeps no source text).
S.HOW = { t = "trainer", v = "vendor", d = "drop", q = "quest", o = "other" }
local FLAG_TEXT = { r = ". From a recipe item", T = ". Taught by trainers", L = ". Learned with the profession" }

-- Returns text, how ("trainer" / "vendor" / ...) or "Source loading", nil when the store is not loaded.
function S.LearnText(profId, i, env)
  env = env or S.Env()
  local rw = env.rw
  if type(rw) ~= "table" or type(rw.learn) ~= "table" then return "Source loading", nil end
  local list = rw.learn[profId]
  local e = type(list) == "table" and list[tonumber(i) or 0] or nil
  if type(e) ~= "string" then return "How to get is not listed", "other" end
  local h, refs, flags = e:match("^(%a)|([^|]*)|(%a*)$")
  local how = S.HOW[h or "o"] or "other"
  local parts, vend, drop = {}, {}, {}
  local more = 0
  for _, r in ipairs(S.Parse(refs or "")) do
    if r.k == "t" then parts[#parts + 1] = "Trainer"
    elseif r.k == "u" then parts[#parts + 1] = "How to get is not listed"
    elseif r.k == "V" then parts[#parts + 1] = "Vendor"
    elseif r.k == "D" then parts[#parts + 1] = "Drop"
    elseif r.k == "w" then
      local ft = r.id and S.FewText(rw, r.id, env, true) or nil
      if ft then
        parts[#parts + 1] = ft
      else
        local p
        if r.id then local _; _, p = S.World(rw, r.id) end
        parts[#parts + 1] = S.WorldText(p, true)
      end
    elseif r.k == "Q" then parts[#parts + 1] = "Quest"
    elseif r.k == "v" then
      local v = type(rw.vendors) == "table" and rw.vendors[r.v] or nil
      if v then
        local zone = v[3] or nil
        if not zone and v[2] and env.spawn then local _, z = npcPlace(env.spawn, v[2], env); zone = z end
        vend[#vend + 1] = v[1] .. (zone and (" (" .. zone .. ")") or "")
      end
    elseif r.k == "N" then
      if env.spawn then
        local name, zone = npcPlace(env.spawn, r.id, env)
        if name then drop[#drop + 1] = name .. (zone and (" (" .. zone .. ")") or "") end
      else
        drop[#drop + 1] = "a creature (its name loads with the quest data)"
      end
    elseif r.k == "q" then
      local q = env.quest and env.quest(r.id) or nil
      parts[#parts + 1] = "Quest" .. ((q and q.n) and (": " .. q.n) or "")
    elseif r.k == "x" then
      local t = type(rw.notes) == "table" and rw.notes[r.id] or nil
      if type(t) == "string" and t ~= "" then parts[#parts + 1] = t end
    elseif r.k == "+" then
      more = more + (tonumber(r.n) or 0)
    end
  end
  local vendLine
  if #vend > 0 then
    vendLine = "Vendor: " .. table.concat(vend, "; ")
    if more > 0 then vendLine = vendLine .. " (+" .. tostring(more) .. " more)" end
  elseif more > 0 then
    vendLine = "Vendor: " .. tostring(more) .. " vendors"
  end
  if vendLine then table.insert(parts, 1, vendLine) end
  if #drop > 0 then table.insert(parts, 1, "Drop: " .. table.concat(drop, "; ")) end
  local text = #parts > 0 and table.concat(parts, "; ") or "How to get is not listed"
  for c in (flags or ""):gmatch("%a") do
    if FLAG_TEXT[c] then text = text .. FLAG_TEXT[c] end
  end
  if (flags or ""):find("s", 1, true) then text = text .. " Seasonal (Wowhead Forever marks this unconfirmed)." end
  return text, how
end

-- True when the one store is loaded (source text can be built).
function S.StoreLoaded(env)
  env = env or S.Env()
  return type(env.rw) == "table"
end

-- ---------------------------------------------------------------- !item miss log (0.3.43)
-- ForeverPriceNotesDB.itemMiss[itemID] = { id, name, count, first, last [, asker] }:
-- items someone asked about with "!item" when the data WAS loaded and still had
-- no source. Automatic; at most 200 items (the oldest "last" goes first). The
-- asker's name is kept only when Tim turns it on (/pnotes itemlog on).
S.MISS_CAP = 200

function S.MissRecord(root, itemId, name, asker, now)
  itemId = tonumber(itemId)
  if type(root) ~= "table" or not itemId then return nil end
  if type(root.itemMiss) ~= "table" then root.itemMiss = {} end
  local log = root.itemMiss
  now = tonumber(now) or 0
  local e = log[itemId]
  if not e then
    e = { id = itemId, count = 0, first = now }
    log[itemId] = e
  end
  if type(name) == "string" and name ~= "" then e.name = name end
  e.count = (tonumber(e.count) or 0) + 1
  e.last = now
  if root.itemMissAsker == true and type(asker) == "string" and asker ~= "" then
    e.asker = asker
  else
    e.asker = nil
  end
  local n, oldestId, oldest = 0, nil, nil
  for id, v in pairs(log) do
    n = n + 1
    local t = type(v) == "table" and tonumber(v.last) or 0
    if not oldest or t < oldest or (t == oldest and id < oldestId) then oldestId, oldest = id, t end
  end
  while n > S.MISS_CAP do
    log[oldestId] = nil
    n = n - 1
    oldestId, oldest = nil, nil
    for id, v in pairs(log) do
      local t = type(v) == "table" and tonumber(v.last) or 0
      if not oldest or t < oldest or (t == oldest and id < oldestId) then oldestId, oldest = id, t end
    end
  end
  return e
end

-- Rows for /pnotes itemlog, most asked first.
function S.MissRows(root)
  local out = {}
  local log = type(root) == "table" and type(root.itemMiss) == "table" and root.itemMiss or {}
  for _, v in pairs(log) do if type(v) == "table" then out[#out + 1] = v end end
  table.sort(out, function(a, b)
    if (a.count or 0) ~= (b.count or 0) then return (a.count or 0) > (b.count or 0) end
    return (a.last or 0) > (b.last or 0)
  end)
  return out
end

-- Item name from a chat link ("|cff..|Hitem:..|h[Name]|h|r" -> "Name").
function S.LinkName(link)
  if type(link) ~= "string" then return nil end
  return link:match("|h%[(.-)%]|h")
end

-- ---------------------------------------------------------------- AH last seen (0.3.43)
-- ForeverPriceNotesDB.ah.lastSeen[itemID] = { c = cheapest copper, t = house snapshot time, h = house }:
-- written from Data.lua when it is bound (login), so a "not currently in AH"
-- reply can say what it last cost. Newest snapshot wins; same snapshot = lower price.
S.LAST_SEEN_CAP = 6000

function S.LastSeenUpdate(store, p, meta)
  if type(store) ~= "table" or type(p) ~= "table" then return 0 end
  local houses = type(meta) == "table" and type(meta.houses) == "table" and meta.houses or {}
  local n = 0
  for hid, rows in pairs(p) do
    local h = houses[hid]
    local t = h and tonumber(h.modified or h.fetched) or 0
    if type(rows) == "table" and t > 0 then
      for id, row in pairs(rows) do
        local c = type(row) == "table" and tonumber(row[1]) or nil
        if c and c > 0 and type(id) == "number" then
          local e = store[id]
          if not e or (tonumber(e.t) or 0) < t or ((tonumber(e.t) or 0) == t and c < (tonumber(e.c) or math.huge)) then
            store[id] = { c = c, t = t, h = hid }
            n = n + 1
          end
        end
      end
    end
  end
  -- cap (0.3.44, Claude review 0.3.43 finding 3): "(last seen ...)" is only ever
  -- shown for items that are NOT listed now, so those are kept. Items still listed
  -- in the current Data.lua go first (they are written again at the next login
  -- while listed); only then the oldest unlisted snapshots.
  local count = 0
  for _ in pairs(store) do count = count + 1 end
  if count > S.LAST_SEEN_CAP then
    local listed = {}
    for _, rows in pairs(p) do
      if type(rows) == "table" then
        for id, row in pairs(rows) do
          if type(row) == "table" and (tonumber(row[1]) or 0) > 0 then listed[id] = true end
        end
      end
    end
    local list = {}
    for id, e in pairs(store) do
      list[#list + 1] = { id = id, t = type(e) == "table" and tonumber(e.t) or 0, l = listed[id] and 0 or 1 }
    end
    table.sort(list, function(a, b)
      if a.l ~= b.l then return a.l < b.l end
      if a.t ~= b.t then return a.t < b.t end
      return a.id < b.id
    end)
    for i = 1, count - S.LAST_SEEN_CAP do store[list[i].id] = nil end
  end
  return n
end

-- " (last seen 1g 20s, Nov 28)" or "" (fmtMoney(c), fmtDate(t) given by the caller).
function S.LastSeenSuffix(e, fmtMoney, fmtDate)
  if type(e) ~= "table" then return "" end
  local c, t = tonumber(e.c), tonumber(e.t)
  if not c or c <= 0 or not t or t <= 0 then return "" end
  local d = fmtDate and fmtDate(t) or nil
  return " (last seen " .. (fmtMoney and fmtMoney(c) or tostring(c)) .. (d and (", " .. d) or "") .. ")"
end
