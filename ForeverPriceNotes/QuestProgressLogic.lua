-- ForeverPriceNotes QuestProgressLogic.lua (0.4.1, Tim pt7080u / pt7089u):
-- "how many total quests there are in each zone/dungeon/raid, say how many i
-- completed and click on ones i didnt complete to show gear/rewards im missing out on".
-- Pure logic (no frames): raid attribution, done / total per group, the
-- missing-rewards list, and the account-wide per-character completed lists.
local _, ns = ...

local P = {}
ns.QP = P

-- Questie quest tags that mean "raid" (62 Raid, 88 Raid (10), 89 Raid (25)).
P.RAID_TAGS = { [62] = true, [88] = true, [89] = true }
P.UNCONFIRMED_KEY = "__raid:unconfirmed"
P.UNCONFIRMED_TITLE = "Raids not confirmed"
P.MAX_CHARS = 50

local function fold(s)
  if type(s) ~= "string" then return "" end
  return (s:lower():gsub("[^a-z0-9]", ""):gsub("^the", ""))
end
P.Fold = fold

local function single(set)
  local k, n = nil, 0
  for x in pairs(set or {}) do k = x; n = n + 1 end
  if n == 1 then return k, 1 end
  return nil, n
end

local function sortedKeys(t)
  local out = {}
  for k in pairs(t) do out[#out + 1] = k end
  table.sort(out, function(a, b) return tostring(a) < tostring(b) end)
  return out
end

-- ---------------------------------------------------------------- raids
-- Raid attribution (Tim 13:43 EST: "any raid you can't confirm gets marked
-- unconfirmed, never guessed"). A quest belongs to raid R only when the data
-- names R and no other raid:
--   zone   the quest's QuestDB zone is R (zone name equals a raid name in RewardDB.drops)
--   giver  its pickup or turn-in stands in R's zone
--   drop   an objective item, or the item that starts it, drops from a boss of R (RewardDB.drops bosses;
--          trash lists are left out: they hold common rares such as Nexus Crystal that drop in many places)
--   boss   an objective kill is a boss of R (same boss list, by name)
-- Two raids named = unconfirmed ("the data names more than one raid"). A raid-tagged quest that names no
-- raid = unconfirmed ("no raid named in the data"). Nothing else is used: no name guessing.
-- qdata = QuestDB table, rdb = RewardDB table, foreverRaids = { { name = } } (GoldInstances raid list).
function P.BuildRaids(qdata, rdb, foreverRaids)
  local A = { byQuest = {}, ev = {}, unconfirmed = {}, raids = {}, order = {}, groupOf = {} }
  if type(qdata) ~= "table" or type(qdata.q) ~= "table" or type(rdb) ~= "table" or type(rdb.drops) ~= "table" then
    return A
  end
  local zoneByFold = {}
  for z, n in pairs(qdata.zones or {}) do
    if type(z) == "number" and z > 0 then
      local f = fold(n)
      if zoneByFold[f] == nil then zoneByFold[f] = z else zoneByFold[f] = false end
    end
  end
  local fr = {}
  for _, r in ipairs(foreverRaids or {}) do if type(r) == "table" then fr[fold(r.name)] = r end end
  local raidOfArea, bossRaid, itemRaid = {}, {}, {}
  local function add(t, k, v) t[k] = t[k] or {}; t[k][v] = true end
  for _, key in ipairs(sortedKeys(rdb.drops)) do
    local inst = rdb.drops[key]
    if type(inst) == "table" and inst.raid == true and type(inst[1]) == "string" then
      local f = fold(inst[1])
      local area = zoneByFold[f] or nil
      local R = { key = key, name = inst[1], area = area, forever = fr[f] ~= nil, count = 0 }
      A.raids[key] = R
      if area then raidOfArea[area] = key end
      for _, b in ipairs(inst.bosses or {}) do
        if type(b) == "table" and type(b[1]) == "string" then
          add(bossRaid, fold(b[1]), key)
          for _, it in ipairs(type(b[2]) == "table" and b[2] or {}) do add(itemRaid, it, key) end
        end
      end
    end
  end
  -- WoW Forever raids with no drop data yet (Hyjal Summit, The Barrow Deeps) are still listed.
  for f, r in pairs(fr) do
    local found = false
    for _, R in pairs(A.raids) do if fold(R.name) == f then found = true end end
    if not found then
      local key = "forever:" .. f
      A.raids[key] = { key = key, name = r.name, forever = true, count = 0 }
    end
  end
  local tags = qdata.tags or {}
  for _, id in ipairs(sortedKeys(qdata.q)) do
    local q = qdata.q[id]
    local ev = {}
    local function vote(key, code) ev[key] = ev[key] or {}; ev[key][code] = true end
    if type(q) == "table" then
      if q.z and raidOfArea[q.z] then vote(raidOfArea[q.z], "zone") end
      for _, p in ipairs({ q.s, q.e }) do
        local a = type(p) == "table" and tonumber(p[7]) or nil
        if a and raidOfArea[a] then vote(raidOfArea[a], "giver") end
      end
      local items = {}
      for _, o in ipairs(type(q.o) == "table" and q.o or {}) do
        if type(o) == "table" then
          if o[1] == "i" and tonumber(o[2]) then items[#items + 1] = tonumber(o[2]) end
          if o[1] == "m" and type(o[3]) == "string" then
            local r = single(bossRaid[fold(o[3])])
            if r then vote(r, "boss") end
          end
        end
      end
      if type(q.s) == "table" and q.s[1] == "i" and tonumber(q.s[2]) then items[#items + 1] = tonumber(q.s[2]) end
      for _, it in ipairs(items) do
        local r = single(itemRaid[it])
        if r then vote(r, "drop") end
      end
      local tg = tags[id] or q.tg
      local r, n = single(ev)
      if r then
        A.byQuest[id] = r
        local codes = sortedKeys(ev[r])
        A.ev[id] = table.concat(codes, "+")
        A.raids[r].count = A.raids[r].count + 1
      elseif n > 1 then
        local names = {}
        for _, k in ipairs(sortedKeys(ev)) do names[#names + 1] = A.raids[k].name end
        A.unconfirmed[id] = "the data names more than one raid (" .. table.concat(names, ", ") .. ")"
      elseif P.RAID_TAGS[tonumber(tg) or 0] then
        A.unconfirmed[id] = "raid quest; no raid named in the data"
      end
    end
  end
  for key, R in pairs(A.raids) do
    A.order[#A.order + 1] = key
    A.groupOf[key] = R.area and tostring(R.area) or ("__raid:" .. tostring(key))
  end
  table.sort(A.order, function(a, b) return A.raids[a].name < A.raids[b].name end)
  return A
end

-- One line about a raid group, for its header tooltip.
function P.RaidStatusText(R, raidsOpen)
  if type(R) ~= "table" then return "" end
  if R.forever then
    return "WoW Forever raid" .. (raidsOpen and "" or " (opens Dec 9, 2026)")
  end
  return "Not on the WoW Forever raid list (Wowhead Forever raids hub)"
end

P.EV_WORDS = { zone = "quest zone", giver = "pickup or turn-in in the raid", drop = "item drops from a raid boss", boss = "raid boss kill" }
function P.EvidenceText(ev)
  if type(ev) ~= "string" or ev == "" then return "" end
  local out = {}
  for code in ev:gmatch("[^+]+") do out[#out + 1] = P.EV_WORDS[code] or code end
  return table.concat(out, ", ")
end

-- ---------------------------------------------------------------- counts
-- done, total for a list of quest IDs. doneFn(id) -> bool.
function P.Progress(ids, doneFn)
  local done, total = 0, 0
  for i = 1, #(ids or {}) do
    total = total + 1
    if doneFn(ids[i]) then done = done + 1 end
  end
  return done, total
end

function P.ProgressText(done, total, short)
  if short then return tostring(done) .. "/" .. tostring(total) end
  return tostring(done) .. " / " .. tostring(total) .. " done"
end

-- ---------------------------------------------------------------- missing rewards
-- Reward items of the quests in ids that doneFn says are not done, filtered like the reward search
-- (category, type, slot, BiS). RW = RewardLogic (loaded). Returns
-- { quests = { { qid =, always = { r }, choice = { r } } }, items = N, questCount = N }, sorted by level then name.
function P.MissingRewards(ids, doneFn, RW, filters, questGet)
  local out = { quests = {}, items = 0, questCount = 0, unfinished = 0 }
  if not (RW and RW.IsLoaded and RW.IsLoaded()) then out.notLoaded = true; return out end
  local want = {}
  for i = 1, #(ids or {}) do
    local id = ids[i]
    if not doneFn(id) then want[id] = true; out.unfinished = out.unfinished + 1 end
  end
  local byQ = {}
  for _, r in ipairs(RW.BuildIndex()) do
    if want[r.qid] and RW.Matches(r, filters) then
      local e = byQ[r.qid]
      if not e then e = { qid = r.qid, always = {}, choice = {} }; byQ[r.qid] = e; out.quests[#out.quests + 1] = e end
      local l = r.choice and e.choice or e.always
      l[#l + 1] = r
      out.items = out.items + 1
    end
  end
  local function lv(e) local q = questGet and questGet(e.qid); return tonumber(q and q.lv) or 0 end
  local function nm(e) local q = questGet and questGet(e.qid); return (q and q.n) or "" end
  table.sort(out.quests, function(a, b)
    local la, lb = lv(a), lv(b)
    if la ~= lb then return la < lb end
    local na, nb = nm(a), nm(b)
    if na ~= nb then return na < nb end
    return a.qid < b.qid
  end)
  out.questCount = #out.quests
  return out
end

-- ---------------------------------------------------------------- characters (alts)
-- db.questDone["Name-Realm"] = { t = epoch, faction =, race =, classId =, class =, ids = { sorted IDs } }.
-- Saved only from a real completed list (never an empty list over a saved one), at login and on turn-in.
function P.CharKey(name, realm)
  if type(name) ~= "string" or name == "" then return nil end
  if type(realm) ~= "string" or realm == "" then return name end
  return name .. "-" .. realm
end

local function validRec(rec)
  return type(rec) == "table" and type(rec.ids) == "table" and tonumber(rec.t) ~= nil
end

function P.Store(db)
  if type(db) ~= "table" then return nil end
  if type(db.questDone) ~= "table" then db.questDone = {} end
  return db.questDone
end

-- ids: table of quest IDs (array or set). Returns true when saved.
function P.SaveChar(db, key, info, ids, now)
  local store = P.Store(db)
  if not store or not key or type(ids) ~= "table" then return false end
  local list, seen = {}, {}
  local function put(v)
    local id = tonumber(v)
    if id and id > 0 and id == math.floor(id) and not seen[id] then seen[id] = true; list[#list + 1] = id end
  end
  if #ids > 0 then for i = 1, #ids do put(ids[i]) end
  else for k, v in pairs(ids) do if v then put(k) end end end
  if #list == 0 then return false end
  table.sort(list)
  info = info or {}
  local n = 0
  for k in pairs(store) do if k ~= key then n = n + 1 end end
  if store[key] == nil and n >= P.MAX_CHARS then return false end
  -- 0.8.0: the character's profession ranks (skill line id -> rank) for the Quests Can't do group.
  local skills
  if type(info.skills) == "table" then
    skills = {} -- an empty table = no profession (saved), unlike nil = not known (saved by 0.7 or older)
    for k, v in pairs(info.skills) do
      local sk, r = tonumber(k), tonumber(v)
      if sk and r and r > 0 then skills[sk] = r end
    end
  end
  store[key] = { t = tonumber(now) or 0, faction = info.faction, race = info.race, classId = info.classId,
    class = info.class, ids = list, skills = skills }
  return true
end

function P.AddTurnIn(db, key, id, now)
  local store = P.Store(db)
  local rec = store and key and store[key]
  id = tonumber(id)
  if not validRec(rec) or not id then return false end
  for i = 1, #rec.ids do if rec.ids[i] == id then rec.t = tonumber(now) or rec.t; return true end end
  rec.ids[#rec.ids + 1] = id
  table.sort(rec.ids)
  rec.t = tonumber(now) or rec.t
  return true
end

-- Saved characters, this one first, then by name: { { key =, rec = } }.
function P.Chars(db, myKey)
  local out = {}
  local store = type(db) == "table" and type(db.questDone) == "table" and db.questDone or {}
  for k, rec in pairs(store) do
    if type(k) == "string" and validRec(rec) then out[#out + 1] = { key = k, rec = rec } end
  end
  table.sort(out, function(a, b)
    if a.key == myKey then return true end
    if b.key == myKey then return false end
    return a.key < b.key
  end)
  return out
end

function P.DoneSet(db, key)
  local store = type(db) == "table" and type(db.questDone) == "table" and db.questDone or {}
  local rec = store[key]
  if not validRec(rec) then return nil end
  local set = {}
  for i = 1, #rec.ids do set[rec.ids[i]] = true end
  return set, rec
end

function P.AgeText(sec)
  sec = tonumber(sec) or 0
  if sec < 0 then sec = 0 end
  if sec < 60 then return "saved just now" end
  if sec < 3600 then local m = math.floor(sec / 60); return "saved " .. m .. " min ago" end
  if sec < 86400 then local h = math.floor(sec / 3600); return "saved " .. h .. " h ago" end
  local d = math.floor(sec / 86400)
  return "saved " .. d .. (d == 1 and " day ago" or " days ago")
end

-- ---------------------------------------------------------------- account-wide probe
-- One line for /pnotes quests account. api = C_QuestLog (or a stub). Never used for any count.
function P.AccountProbeLine(api, doneId, openId, nameOf)
  local f = type(api) == "table" and api.IsQuestFlaggedCompletedOnAccount or nil
  if type(f) ~= "function" then
    return "Account-wide completion: C_QuestLog.IsQuestFlaggedCompletedOnAccount is not in this client."
  end
  local function ask(id)
    if not id then return "no quest to test" end
    local ok, v = pcall(f, id)
    if not ok then return "error" end
    if v == true then return "true" elseif v == false then return "false" end
    return "no answer"
  end
  local function nm(id)
    if not id then return "none" end
    local n = nameOf and nameOf(id)
    return (type(n) == "string" and n ~= "") and n or "Unnamed quest"
  end
  return "Account-wide completion probe: done here (" .. nm(doneId) .. ") -> " .. ask(doneId)
    .. "; not done here (" .. nm(openId) .. ") -> " .. ask(openId)
    .. ". Notes does not use this API for any count."
end
