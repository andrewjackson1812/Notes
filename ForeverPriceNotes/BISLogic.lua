-- ForeverPriceNotes 0.3.32b/c: Best in Slot lists (pure logic, no WoW frames).
-- Data lives in the load-on-demand addon ForeverPriceNotes_BISDB
-- (ForeverPriceNotes_BISDB global). Nothing is loaded at login: BIS_Load()
-- is only called when the player opens the BIS window.
--
-- Entry format in the generated lists (one string per spec and level):
--   "slot:itemID:mask:faction;..."
--   slot     index into db.slots
--   mask     1 Wowhead Forever, 2 Zockify, 4 Timesaver, 8 ForeverDB,
--            16 = the item's source is a raid (or needs a raid drop)
--   faction  a = Alliance only, h = Horde only, b = both
-- items[id] = { name, quality (-1 unknown), srcIndex, evidence }
--   evidence (ForeverDB label for the source): 0 none, 1 Seen in Forever,
--   2 Forever client, 3 Classic data, 4 Not known, 5 Clue (unconfirmed)
local _, ns = ...

ns.BIS_DB_ADDON = "ForeverPriceNotes_BISDB"

ns.BIS_SRC_WH, ns.BIS_SRC_ZK, ns.BIS_SRC_TS, ns.BIS_SRC_FDB = 1, 2, 4, 8
ns.BIS_RAID = 16
ns.BIS_SOURCES = {
  { bit = 1, short = "Wowhead", long = "Wowhead Forever class BIS guides (level 60)" },
  { bit = 2, short = "Zockify", long = "Zockify Forever pre-raid BiS (level 60)" },
  { bit = 4, short = "Timesaver", long = "Timesaver.gg Forever leveling gear (5-60)" },
  { bit = 8, short = "ForeverDB", long = "ForeverDB best in slot (5-60)" },
}
ns.BIS_EVIDENCE = {
  [1] = "Seen in Forever",
  [2] = "Forever client data",
  [3] = "Classic data",
  [4] = "source not known yet",
  [5] = "clue, unconfirmed",
}
-- Evidence labels that mean the *source* is not confirmed for Forever.
local WEAK_EVIDENCE = { [3] = true, [4] = true, [5] = true }

ns.BIS_CLASSES = {
  { cls = "DRUID", label = "Druid" },
  { cls = "HUNTER", label = "Hunter" },
  { cls = "MAGE", label = "Mage" },
  { cls = "PALADIN", label = "Paladin" },
  { cls = "PRIEST", label = "Priest" },
  { cls = "ROGUE", label = "Rogue" },
  { cls = "SHAMAN", label = "Shaman" },
  { cls = "WARLOCK", label = "Warlock" },
  { cls = "WARRIOR", label = "Warrior" },
}

ns.BIS_QUALITY_HEX = {
  [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd",
  [4] = "a335ee", [5] = "ff8000", [6] = "e6cc80", [7] = "00ccff",
}

local db, loadErr = nil, nil
local parsed = {}

local function adopt(tbl)
  if type(tbl) ~= "table" or type(tbl.lists) ~= "table" or type(tbl.items) ~= "table"
    or type(tbl.specs) ~= "table" or type(tbl.slots) ~= "table" or type(tbl.levels) ~= "table" then
    loadErr = "BIS data is damaged."
    db = nil
    return false
  end
  db = tbl
  parsed = {}
  loadErr = nil
  return true
end

function ns.BIS_IsLoaded() return db ~= nil end
function ns.BIS_LoadError() return loadErr end
function ns.BIS_DB() return db end

-- Only called from the BIS window's first open (lazy).
function ns.BIS_Load()
  if db then return true end
  if type(ForeverPriceNotes_BISDB) == "table" then
    return adopt(ForeverPriceNotes_BISDB)
  end
  if ns.IsInCombat and ns.IsInCombat() then
    loadErr = "BIS data loads out of combat."
    return false
  end
  local loaded, reason, pcallOk, pcallErr
  if ns.CallLoadAddOn then
    loaded, reason, pcallOk, pcallErr = ns.CallLoadAddOn(ns.BIS_DB_ADDON)
  else
    loadErr = "BIS data could not be loaded (no LoadAddOn)."
    return false
  end
  if type(ForeverPriceNotes_BISDB) == "table" then
    return adopt(ForeverPriceNotes_BISDB)
  end
  if not pcallOk then
    if pcallErr == "no LoadAddOn" then
      loadErr = "BIS data could not be loaded (no LoadAddOn)."
    else
      loadErr = "BIS data failed to load: " .. tostring(pcallErr)
    end
    return false
  end
  local why = ns.DataAddonFailReason and ns.DataAddonFailReason(ns.BIS_DB_ADDON, loaded, reason) or reason
  if why == "DISABLED" then
    loadErr = ns.AddOnDisabledMessage(ns.BIS_DB_ADDON)
    return false
  end
  loadErr = "BIS data is not installed. The ForeverPriceNotes_BISDB folder is missing."
  return false
end

-- Test hook: inject a table without LoadAddOn.
function ns.BIS_AdoptData(tbl)
  db, loadErr, parsed = nil, nil, {}
  return adopt(tbl)
end

function ns.BIS_ClassLabel(cls)
  for i = 1, #ns.BIS_CLASSES do
    if ns.BIS_CLASSES[i].cls == cls then return ns.BIS_CLASSES[i].label end
  end
  return "Unknown class"
end

function ns.BIS_ClassIndex(cls)
  for i = 1, #ns.BIS_CLASSES do
    if ns.BIS_CLASSES[i].cls == cls then return i end
  end
  return nil
end

function ns.BIS_Specs(cls)
  local out = {}
  if not db then return out end
  for i = 1, #db.specs do
    local s = db.specs[i]
    if s.cls == cls then out[#out + 1] = s end
  end
  return out
end

function ns.BIS_DefaultSpec(cls, wanted)
  local specs = ns.BIS_Specs(cls)
  for i = 1, #specs do
    if specs[i].key == wanted then return specs[i].key end
  end
  return specs[1] and specs[1].key or nil
end

-- ---------------------------------------------------------------- my spec (0.3.42)
-- Tim Nov 30 16:20: the BiS view showed Holy for his paladin. Cause: nothing
-- read his talents, BIS_DefaultSpec fell back to the first spec in BISDB
-- (Holy for a paladin), and the window saved that fallback into
-- ForeverPriceNotesDB.bis.spec on every refresh, so it looked "chosen".
-- Now each character has its own saved choice (bis.my["Name-Realm"]), set only
-- by "Save as my spec"; browsing any class/spec for a guildie never writes it.
-- Order: saved choice -> talents (most points) -> first spec, marked a guess.
function ns.BIS_CharKey(name, realm)
  if type(name) ~= "string" or name == "" then return nil end
  if type(realm) ~= "string" or realm == "" then realm = "?" end
  return name .. "-" .. realm
end

-- mine = bis.my[charKey] ({ cls, spec }) or nil; detected = spec key from talents.
-- Returns key, how ("saved" | "talents" | "guess" | nil).
function ns.BIS_ResolveMySpec(cls, mine, detected)
  local specs = ns.BIS_Specs(cls)
  if #specs == 0 then return nil, nil end
  local function valid(k)
    for i = 1, #specs do if specs[i].key == k then return true end end
    return false
  end
  if type(mine) == "table" and mine.cls == cls and valid(mine.spec) then return mine.spec, "saved" end
  if detected and valid(detected) then return detected, "talents" end
  return specs[1].key, "guess"
end

-- Short words for the "how" (window, tooltips, Quests tab).
function ns.BIS_MySpecHowText(how)
  if how == "saved" then return "your saved spec" end
  if how == "talents" then return "from your talents, not saved yet" end
  if how == "guess" then return "no spec saved or found in talents" end
  return "no BiS list"
end

-- Runtime helpers (called on open / click only, never at file load).
local function plain(v)
  if v == nil then return nil end
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

-- Spec from the talent tree with the most points
-- (C_SpecializationInfo.GetSpecializationInfo: 2nd return name, 7th
-- pointsSpent, per the Forever 1.60.1 Vanilla deprecation wrapper of
-- GetTalentTabInfo). Unconfirmed in game; nil when it gives nothing.
local talentCache = { t = -100 }
local function talentSpecRaw(cls)
  local C = C_SpecializationInfo
  if not (C and C.GetSpecializationInfo) then return nil, "no talent API" end
  local bestName, bestPts = nil, 0
  for i = 1, 4 do
    local ok, _, name, _, _, _, _, pts = pcall(C.GetSpecializationInfo, i)
    if not ok then break end
    name, pts = plain(name), tonumber(plain(pts))
    if type(name) ~= "string" then break end
    if pts and pts > bestPts then bestName, bestPts = name, pts end
  end
  if not bestName then return nil, "no talent points spent" end
  local key = ns.RW and ns.RW.SpecKeyForTree and ns.RW.SpecKeyForTree(cls, bestName) or nil
  if not key then return nil, "talent tree " .. bestName .. " has no BiS list" end
  return key, string.format("%d %s in %s", bestPts, bestPts == 1 and "point" or "points", bestName)
end

-- Cached for 5 s so tooltip refreshes (lesson 2) do not re-read talents.
function ns.BIS_TalentSpec(cls)
  local now = GetTime and tonumber((GetTime())) or 0
  if talentCache.cls == cls and now - talentCache.t < 5 and now >= talentCache.t then
    return talentCache.key, talentCache.why
  end
  local key, why = talentSpecRaw(cls)
  talentCache.cls, talentCache.t, talentCache.key, talentCache.why = cls, now, key, why
  return key, why
end
function ns.BIS_TalentCacheClear() talentCache.t = -100 end

function ns.BIS_PlayerClass()
  if not UnitClass then return nil end
  local ok, _, cls = pcall(UnitClass, "player")
  cls = ok and plain(cls) or nil
  if type(cls) == "string" and ns.BIS_ClassIndex(cls) then return cls end
  return nil
end

function ns.BIS_PlayerCharKey()
  local name, realm
  if UnitName then
    local ok, n = pcall(UnitName, "player")
    name = ok and plain(n) or nil
  end
  if GetRealmName then
    local ok, r = pcall(GetRealmName)
    realm = ok and plain(r) or nil
  end
  return ns.BIS_CharKey(name, realm)
end

local function bisSaved()
  local db = ForeverPriceNotesDB
  if type(db) ~= "table" then return nil end
  if type(db.bis) ~= "table" then db.bis = {} end
  if type(db.bis.my) ~= "table" then db.bis.my = {} end
  return db.bis
end

-- The character's own BiS class and spec: cls, key, how, detail, charKey.
function ns.BIS_MySpec()
  local cls = ns.BIS_PlayerClass()
  if not cls then return nil end
  local ck = ns.BIS_PlayerCharKey()
  local s = bisSaved()
  local mine = s and ck and s.my[ck] or nil
  local detected, detail = nil, nil
  if not (type(mine) == "table" and mine.cls == cls) then detected, detail = ns.BIS_TalentSpec(cls) end
  local key, how = ns.BIS_ResolveMySpec(cls, mine, detected)
  return cls, key, how, detail, ck
end

-- Save the character's own choice (only from the "Save as my spec" button).
function ns.BIS_SaveMySpec(cls, key)
  local s = bisSaved()
  local ck = ns.BIS_PlayerCharKey()
  if not (s and ck) or cls ~= ns.BIS_PlayerClass() then return false end
  local k = ns.BIS_ResolveMySpec(cls, { cls = cls, spec = key }, nil)
  if k ~= key then return false end
  s.my[ck] = { cls = cls, spec = key }
  return true
end

function ns.BIS_Levels()
  return db and db.levels or { 5, 10, 15, 20, 25, 30, 35, 40, 45, 50, 55, 60 }
end

-- A player's level maps to the highest bracket start at or below it.
function ns.BIS_BracketForLevel(level)
  level = tonumber(level)
  local levels = ns.BIS_Levels()
  if not level or level < 1 then return levels[#levels] end
  local pick = levels[1]
  for i = 1, #levels do
    if levels[i] <= level then pick = levels[i] end
  end
  return pick
end

function ns.BIS_BracketLabel(L)
  L = tonumber(L)
  if not L then return "Pick a level" end
  local levels = ns.BIS_Levels()
  if L >= levels[#levels] then return "Level " .. L .. " (max)" end
  for i = 1, #levels - 1 do
    if levels[i] == L then
      return "Level " .. L .. "-" .. (levels[i + 1] - 1)
    end
  end
  return "Level " .. L
end

local function decode(key, L)
  local ck = key .. "@" .. tostring(L)
  if parsed[ck] then return parsed[ck] end
  local out = {}
  local lists = db and db.lists[key]
  local s = lists and lists[L]
  if type(s) == "string" then
    -- 0.3.32c: optional 5th field = index into db.notes (a rule note).
    for entry in s:gmatch("[^;]+") do
      local slot, id, mask, fac, note = entry:match("^(%d+):(%d+):(%d+):([abh]):?(%d*)$")
      if slot then
        out[#out + 1] = { slot = tonumber(slot), id = tonumber(id), mask = tonumber(mask), fac = fac,
                          note = tonumber(note) }
      end
    end
  end
  parsed[ck] = out
  return out
end

local function bitCount(mask)
  local n = 0
  for i = 1, #ns.BIS_SOURCES do
    local b = ns.BIS_SOURCES[i].bit
    if math.floor(mask / b) % 2 == 1 then n = n + 1 end
  end
  return n
end
ns.BIS_SourceCount = bitCount

function ns.BIS_SourceNames(mask)
  local t = {}
  for i = 1, #ns.BIS_SOURCES do
    local b = ns.BIS_SOURCES[i].bit
    if math.floor((mask or 0) / b) % 2 == 1 then t[#t + 1] = ns.BIS_SOURCES[i].short end
  end
  return t
end

function ns.BIS_IsRaid(mask)
  return math.floor((mask or 0) / ns.BIS_RAID) % 2 == 1
end

-- Why an entry is unconfirmed for Forever (empty table = confirmed by at
-- least two sources and the source is not Classic-only / unknown).
function ns.BIS_Unconfirmed(mask, evidence, note)
  local why = {}
  if bitCount(mask or 0) < 2 then why[#why + 1] = "only 1 source lists it" end
  if WEAK_EVIDENCE[evidence or 0] then why[#why + 1] = "source is " .. ns.BIS_EVIDENCE[evidence] end
  if type(note) == "string" and note ~= "" then why[#why + 1] = note end
  return why
end

-- 0.3.32c: a row always shows a real name. The generated data has a name for
-- every item (checked by the kit); this guard only keeps a damaged table from
-- ever showing an item number, "nil", or "item:123".
function ns.BIS_CleanName(n)
  if type(n) ~= "string" then return "Unnamed item" end
  n = n:gsub("^%s+", ""):gsub("%s+$", "")
  if n == "" or n:match("^%d+$") or n:match("^item[: ]%d+") or n == "?" then return "Unnamed item" end
  return n
end

-- Two-Hand rows replace Main Hand + Off Hand; Off Hand rows need a one-hand Main Hand.
function ns.BIS_SlotNote(slot)
  if slot == "Two-Hand" then return "Two-Hand: uses both hands (no Off Hand with it)." end
  if slot == "Off Hand" then return "Off Hand: pair it with a Main Hand pick, not a Two-Hand." end
  return nil
end

-- The source line under an item (same text in the row and its tooltip).
-- 0.3.43 fold-in (Tim 01 Dec 2026: one location): BISDB keeps no source text.
-- The line is always built from the one store (RewardDB drops with rates, q,
-- vendors, notes + QuestDB / ProfDB / SpawnDB). Before the store is loaded (it
-- loads with the BiS window, out of combat) the line says "Source loading".
-- Never loads anything (tooltips call this too).
function ns.BIS_SourceLine(r)
  local live = ns.ISRC and r and r.id and ns.ISRC.LongLine(r.id, nil, r.faction) or nil
  local src = live
  if not src then
    src = (ns.ISRC and ns.ISRC.StoreLoaded and ns.ISRC.StoreLoaded()) and "Source not known yet" or "Source loading"
  end
  -- ForeverDB already ends faction quests with "· Alliance"; don't say it twice.
  if r.faction == "a" and not src:find("Alliance", 1, true) then src = src .. " (Alliance)" end
  if r.faction == "h" and not src:find("Horde", 1, true) then src = src .. " (Horde)" end
  return src
end

-- 0.3.42 (Tim t6690u/t6691u): every item on a spec's lists at any level
-- bracket (raid and non-raid), for the Quests-tab reward BiS filter.
-- Returns { [itemID] = { bracket starts, ascending } } (cached per key).
local specItemCache = {}
function ns.BIS_SpecItemLevels(key)
  if not db or type(key) ~= "string" then return {} end
  if specItemCache[key] and specItemCache[key].db == db then return specItemCache[key].set end
  local set = {}
  local levels = ns.BIS_Levels()
  for li = 1, #levels do
    local L = levels[li]
    local entries = decode(key, L)
    for i = 1, #entries do
      local id = entries[i].id
      local l = set[id]
      if not l then l = {}; set[id] = l end
      if l[#l] ~= L then l[#l + 1] = L end
    end
  end
  specItemCache[key] = { db = db, set = set }
  return set
end

-- faction: "Alliance", "Horde", or nil/"Both" for no filter.
-- split: "raid" or "nonraid".
function ns.BIS_Rows(key, L, split, faction)
  local rows = {}
  if not db then return rows end
  local raidWanted = split == "raid"
  local fwant = (faction == "Alliance" and "a") or (faction == "Horde" and "h") or nil
  local entries = decode(key, L)
  for i = 1, #entries do
    local e = entries[i]
    local isRaid = ns.BIS_IsRaid(e.mask)
    local facOk = (fwant == nil) or e.fac == "b" or e.fac == fwant
    if isRaid == raidWanted and facOk then
      local it = db.items[e.id] or {}
      local q = tonumber(it[2])
      local ev = tonumber(it[4]) or 0
      local note = e.note and db.notes and db.notes[e.note] or nil
      local why = ns.BIS_Unconfirmed(e.mask, ev, note)
      rows[#rows + 1] = {
        slot = db.slots[e.slot] or "Other slot",
        slotIndex = e.slot,
        id = e.id,
        name = ns.BIS_CleanName(it[1]),
        quality = (q and q >= 0) and q or nil,
        src = "", -- 0.3.43 fold-in: no source text in BISDB; ns.BIS_SourceLine builds it from the store
        evidence = ev,
        mask = e.mask,
        sources = ns.BIS_SourceNames(e.mask),
        nsrc = bitCount(e.mask),
        raid = isRaid,
        faction = e.fac,
        hordeAlt = db.hordeAlt and db.hordeAlt[e.id] or nil,
        unconfirmed = #why > 0,
        why = why,
        pos = i,
      }
      -- 0.3.36 (Tim, Nov 29 2026): raid rows say when the raid item is not the best.
      if isRaid then rows[#rows].raidNote = ns.BIS_RaidNote(key, L, faction, rows[#rows]) end
    end
  end
  -- The generated lists are already ordered by slot, then rank.
  return rows
end

-- ------------------------------------------------------------ raid notes (0.3.36)
-- (a) Source ranking. The generated list for a spec and level is ONE ranking per
-- slot for raid and non-raid items together (build_db2.py: more sources first,
-- then the best rank any source gives). A raid item is "not top pick" when a
-- piece the player can get (any faction filter, raid or not) is ranked above it
-- in the same slot. Rings and trinkets: you wear two, so it takes two above it.
-- (b) Stats: precomputed at build time (statcmp in BISDB, see README) from item
-- stats both Forever sources agree on and two Forever stat-weight sources.
ns.BIS_TWO_WORN = { Finger = true, Trinket = true }

local function facCompatible(a, b)
  return a == "b" or b == "b" or a == b
end

local function specLabel(key)
  if db and db.specs then
    for i = 1, #db.specs do
      local s = db.specs[i]
      if (s.cls .. ":" .. s.key) == key then return s.label end
    end
  end
  return "this spec"
end
ns.BIS_SpecLabelForKey = specLabel

local function itemName(id)
  local it = db and db.items and db.items[id]
  return ns.BIS_CleanName(it and it[1])
end

-- The first `need` pieces of `list` one character can wear together: rings and
-- trinkets need two, and an Alliance-only and a Horde-only piece never pair up
-- (the "Both" view tries the Alliance side, then the Horde side).
local function pickWearable(list, need, fwant, rowFac)
  local sides
  if fwant then sides = { fwant }
  elseif rowFac == "a" or rowFac == "h" then sides = { rowFac }
  else sides = { "a", "h" } end
  for _, side in ipairs(sides) do
    local got, seen = {}, {}
    for i = 1, #list do
      local h = list[i]
      if (h.fac == "b" or h.fac == side) and not seen[h.id] then
        seen[h.id] = true
        got[#got + 1] = h
        if #got >= need then return got end
      end
    end
  end
  return nil
end
ns.BIS_PickWearable = pickWearable

function ns.BIS_RaidRank(key, L, faction, row)
  local out = { higher = {}, need = ns.BIS_TWO_WORN[row.slot] and 2 or 1 }
  local fwant = (faction == "Alliance" and "a") or (faction == "Horde" and "h") or nil
  local entries = decode(key, L)
  local pos = row.pos or 0
  for j = 1, pos - 1 do
    local e = entries[j]
    if e and e.slot == row.slotIndex and e.id ~= row.id
      and ((fwant == nil) or e.fac == "b" or e.fac == fwant)
      and facCompatible(e.fac, row.faction) then
      out.higher[#out.higher + 1] = {
        id = e.id, name = itemName(e.id), sources = ns.BIS_SourceNames(e.mask),
        nsrc = bitCount(e.mask), raid = ns.BIS_IsRaid(e.mask), fac = e.fac,
      }
    end
  end
  out.shown = pickWearable(out.higher, out.need, fwant, row.faction)
  out.notTop = out.shown ~= nil
  return out
end

-- (b) build-time verdicts: db.raidcmp[key][L][raidId] =
--   { ok = 1, c = { {nonRaidId, v, msNonRaid, msRaid, why}, ... } }  v: 1 better, 0 not better, -1 unconfirmed
--   { ok = 0, why = "reason" }                                         no comparison possible
function ns.BIS_RaidStats(key, L, faction, row)
  local fwant = (faction == "Alliance" and "a") or (faction == "Horde" and "h") or nil
  local spec = specLabel(key)
  local t = db and db.raidcmp and db.raidcmp[key] and db.raidcmp[key][L] and db.raidcmp[key][L][row.id]
  if type(t) ~= "table" then
    return { kind = "unconfirmed", spec = spec, why = "no stat data for this item" }
  end
  if t.ok ~= 1 then
    return { kind = "unconfirmed", spec = spec, why = t.why or "stats or spec weights not confirmed for Forever" }
  end
  local betters, compared, unconf, firstWhy = {}, 0, 0, nil
  local need = ns.BIS_TWO_WORN[row.slot] and 2 or 1
  local entries = decode(key, L)
  local facOf = {}
  for j = 1, #entries do
    local e = entries[j]
    if e.slot == row.slotIndex and not ns.BIS_IsRaid(e.mask) then facOf[e.id] = e.fac end
  end
  for i = 1, #(t.c or {}) do
    local c = t.c[i]
    local f = facOf[c[1]]
    if f and ((fwant == nil) or f == "b" or f == fwant) and facCompatible(f, row.faction) then
      if c[2] == -1 then
        unconf = unconf + 1
        firstWhy = firstWhy or c[5]
      else
        compared = compared + 1
        if c[2] == 1 then
          betters[#betters + 1] = { id = c[1], fac = f, name = itemName(c[1]), ms = c[3], msRaid = c[4], surv = c[5] }
        end
      end
    end
  end
  table.sort(betters, function(x, y)
    if x.ms ~= y.ms then return x.ms > y.ms end
    return x.id < y.id
  end)
  local pick = pickWearable(betters, need, fwant, row.faction)
  if pick then
    return { kind = "better", spec = spec, best = pick[1], pick = pick, need = need, compared = compared, unconf = unconf }
  end
  if compared == 0 then
    return { kind = "unconfirmed", spec = spec, compared = 0, unconf = unconf,
             why = firstWhy or "no non-raid piece is listed for this slot" }
  end
  return { kind = "none", spec = spec, compared = compared, unconf = unconf, need = need,
           oneBetter = (#betters > 0) and betters[1] or nil, why = firstWhy }
end

function ns.BIS_RaidNote(key, L, faction, row)
  return { rank = ns.BIS_RaidRank(key, L, faction, row), stats = ns.BIS_RaidStats(key, L, faction, row) }
end

local function srcList(h)
  return table.concat(h.sources, ", ")
end

-- The note under a raid row: parts with their own color (same text in the row and
-- the first tooltip line, so a cut row still shows in full on hover).
-- 0.3.36: one palette for raid-note colors, shared by the notes and the color key
-- (Tim Nov 29: "a key somewhere in it so I know the color meanings").
ns.BIS_NOTE_COLORS = {
  top = { 0.4, 0.87, 0.4 },
  rank = { 1, 0.6, 0.2 },
  stats = { 1, 0.45, 0.45 },
  unconfirmed = { 0.7, 0.7, 0.7 },
}
-- Shown on the Raid tab, in this order; long text goes in the tooltips.
ns.BIS_KEY = {
  { kind = "top", label = "Top pick", long = "Green: top pick in these lists (nothing ranks higher for this slot)." },
  { kind = "rank", label = "Not top pick", long = "Orange: not top pick (the sources rank another piece higher)." },
  { kind = "stats", label = "Better non-raid stats", long = "Red: a non-raid piece has better stats for this spec." },
  { kind = "unconfirmed", label = "Stats unconfirmed", long = "Gray: stat comparison unconfirmed (the sources do not cover it or disagree)." },
}
ns.BIS_KEY_TAGS = {
  { label = "N sources", color = { 0.4, 0.87, 0.4 }, long = "Tag \"N sources\" (green): that many sources list the item." },
  { label = "unconfirmed", color = { 1, 0.6, 0.2 }, long = "Tag \"unconfirmed\" (orange): only one source lists it, or its source is Classic data or not known yet." },
}
ns.BIS_KEY_LINE_H = 14
ns.BIS_KEY_SWATCH = 10
ns.BIS_KEY_GAP = 12

-- Flow the key items (prefix first) into lines of at most availW px.
-- widths[i] = text width of item i; returns { {line=, x=, w=}, ... }, nLines.
function ns.BIS_KeyFlow(prefixW, widths, availW)
  local pw = math.ceil(tonumber(prefixW) or 0)
  local out, line, x = {}, 1, pw + 6
  out[0] = { line = 1, x = 0, w = pw }
  for i = 1, #widths do
    local w = ns.BIS_KEY_SWATCH + 4 + math.ceil(tonumber(widths[i]) or 0)
    if x + w > availW and x > pw + 6 then
      line = line + 1
      x = pw + 6
    end
    out[i] = { line = line, x = x, w = w }
    x = x + w + ns.BIS_KEY_GAP
  end
  return out, line
end

function ns.BIS_RaidNoteParts(note)
  local parts = {}
  if not note then return parts end
  local r = note.rank
  if r and r.notTop then
    local a = r.shown[1]
    if r.need == 2 then
      local b = r.shown[2]
      parts[#parts + 1] = { text = "Not top pick: " .. a.name .. " (" .. srcList(a) .. ") and " .. b.name
        .. " (" .. srcList(b) .. ") ranked higher", color = ns.BIS_NOTE_COLORS.rank, kind = "rank" }
    else
      parts[#parts + 1] = { text = "Not top pick: " .. a.name .. " ranked higher (" .. srcList(a) .. ")",
        color = ns.BIS_NOTE_COLORS.rank, kind = "rank" }
    end
  end
  local st = note.stats
  if st and st.kind == "better" then
    local txt
    if #st.pick >= 2 then
      txt = "Non-raid " .. st.pick[1].name .. " and " .. st.pick[2].name .. " have better stats for " .. st.spec
    else
      txt = "Non-raid " .. st.best.name .. " has better stats for " .. st.spec
    end
    parts[#parts + 1] = { text = txt, color = ns.BIS_NOTE_COLORS.stats, kind = "stats" }
  elseif st and st.kind == "unconfirmed" then
    parts[#parts + 1] = { text = "stat comparison unconfirmed", color = ns.BIS_NOTE_COLORS.unconfirmed, kind = "unconfirmed" }
  elseif st and st.kind == "none" and (st.unconf or 0) > 0 then
    local n = st.compared + st.unconf
    parts[#parts + 1] = { text = "stat comparison unconfirmed for " .. st.unconf .. " of " .. n
      .. (n == 1 and " piece" or " pieces"), color = ns.BIS_NOTE_COLORS.unconfirmed, kind = "unconfirmed" }
  end
  if not (r and r.notTop) then
    table.insert(parts, 1, { text = "Top pick in these lists", color = ns.BIS_NOTE_COLORS.top, kind = "top" })
  end
  return parts
end

function ns.BIS_RaidNoteText(note)
  local parts = ns.BIS_RaidNoteParts(note)
  local t = {}
  for i = 1, #parts do t[#t + 1] = parts[i].text end
  return table.concat(t, " · "), parts
end

-- The row text with each part in its own key color (Tim: the key must match the
-- note colors, so "better stats" is red even after an orange "Not top pick").
local function hex2(c)
  return string.format("%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
ns.BIS_ColorHex = hex2
function ns.BIS_RaidNoteColored(note)
  local parts = ns.BIS_RaidNoteParts(note)
  local t = {}
  for i = 1, #parts do t[#t + 1] = "|cff" .. hex2(parts[i].color) .. parts[i].text .. "|r" end
  return table.concat(t, "|cff999999 · |r"), parts
end

-- Tooltip lines for a raid row: { text, r, g, b } (wrapped).
function ns.BIS_RaidNoteTooltip(note)
  local lines = {}
  if not note then return lines end
  local text, parts = ns.BIS_RaidNoteText(note)
  local c = parts[1] and parts[1].color or { 1, 1, 1 }
  lines[#lines + 1] = { text, c[1], c[2], c[3] }
  local r = note.rank
  if r and #r.higher > 0 then
    lines[#lines + 1] = { "Ranked higher for this slot:", 1, 0.82, 0 }
    for i = 1, math.min(4, #r.higher) do
      local h = r.higher[i]
      lines[#lines + 1] = { "  " .. h.name .. (h.raid and " (raid)" or "") .. ": " .. srcList(h)
        .. " (" .. h.nsrc .. (h.nsrc == 1 and " source)" or " sources)"), 0.85, 0.85, 0.85 }
    end
    if #r.higher > 4 then lines[#lines + 1] = { "  and " .. (#r.higher - 4) .. " more", 0.85, 0.85, 0.85 } end
  end
  lines[#lines + 1] = { "Ranking: pieces that more sources list come first, then the best rank a source gives.", 0.6, 0.6, 0.6 }
  if r and r.need == 2 then
    lines[#lines + 1] = { "You wear two of these, so it counts as a top pick unless two pieces rank higher.", 0.6, 0.6, 0.6 }
  end
  local st = note.stats
  if st then
    if st.kind == "better" then
      for i = 1, #st.pick do
        local b = st.pick[i]
        lines[#lines + 1] = { "Non-raid " .. b.name .. ": MythicSim score " .. string.format("%.1f", b.ms) .. " vs "
          .. string.format("%.1f", b.msRaid) .. " for this item, and Wowhead's " .. st.spec
          .. " stat priority also favors it.", 1, 0.45, 0.45 }
        if type(b.surv) == "string" and b.surv ~= "" then
          lines[#lines + 1] = { "  Not counted: " .. b.surv .. ".", 0.85, 0.85, 0.85 }
        end
      end
      if st.need == 2 then
        lines[#lines + 1] = { "You wear two of these, so it takes two better non-raid pieces.", 0.6, 0.6, 0.6 }
      end
    elseif st.kind == "none" then
      lines[#lines + 1] = { "Stats: no listed non-raid piece is better for " .. st.spec .. " (" .. st.compared
        .. " compared" .. ((st.unconf or 0) > 0 and (", " .. st.unconf .. " unconfirmed") or "") .. ").", 0.4, 0.87, 0.4 }
      if (st.unconf or 0) > 0 and st.why then
        lines[#lines + 1] = { "Not compared: " .. tostring(st.why) .. ".", 0.7, 0.7, 0.7 }
      end
      if st.oneBetter and st.need == 2 then
        lines[#lines + 1] = { "Only one wearable non-raid piece (" .. st.oneBetter.name .. ") scores higher; you wear two, so the raid piece still has a place.", 0.85, 0.85, 0.85 }
      end
    else
      lines[#lines + 1] = { "Stat comparison unconfirmed: " .. tostring(st.why) .. ".", 0.7, 0.7, 0.7 }
    end
    lines[#lines + 1] = { "Better stats = the MythicSim score (simulated stat values for the spec, whole item) is more than 5% higher AND Wowhead Forever's stat priority, read top-down, favors the same piece; if they disagree it says unconfirmed. Damage stats only: Stamina, armor, resistances and other survival stats are not counted (MythicSim leaves them out). Item stats must match on Wowhead Forever and ForeverDB (Forever client data).", 0.6, 0.6, 0.6 }
  end
  return lines
end

-- Which sources cover a (spec, level, split): used for the info line.
function ns.BIS_CoverageText(key, L, split)
  local levels = ns.BIS_Levels()
  local maxL = levels[#levels]
  if split == "raid" then
    return "Raid: no Forever raid list is out yet (raids open Dec 9, 2026). "
      .. "Shown: ForeverDB raid picks (Classic data, unconfirmed)."
  end
  if L == maxL then
    if key == "ROGUE:assassination" then
      return "Level 60: Zockify, Timesaver, ForeverDB. Wowhead's Assassination list is still empty."
    end
    if key == "ROGUE:subtlety" or key == "MAGE:frost" then
      return "Level 60: Wowhead, Timesaver, ForeverDB. Zockify has no list for this spec."
    end
    if key == "DRUID:feral-tank" then
      return "Level 60: Wowhead (tank) and Zockify (Guardian). Timesaver and ForeverDB have no tank list."
    end
    return "Level 60 pre-raid: Wowhead, Zockify, Timesaver and ForeverDB."
  end
  if key == "DRUID:feral-tank" then
    return "No source has a leveling list for Feral tank. Pick Feral (DPS)."
  end
  return "Leveling: Timesaver and ForeverDB. Wowhead and Zockify only list level 60."
end

-- What the list says when a pick has no rows.
function ns.BIS_EmptyText(key, L, split)
  if split == "raid" then
    return "No raid items for this pick. No source lists Forever raid gear here yet; try Non-Raid."
  end
  if key == "DRUID:feral-tank" and L ~= ns.BIS_Levels()[#ns.BIS_Levels()] then
    return "No leveling list for Feral tank. Pick Feral (DPS) or Level 60."
  end
  return "No items from these sources for this pick."
end

-- ------------------------------------------------------------ item check (0.3.36)
-- Tim Nov 29 2026: (1) hover an item in bags / on the character page and get a
-- short Notes line saying what is better for your level and spec; (2) the
-- BiS window takes a shift-clicked item and checks it for any class, spec, level
-- and faction. Both use ns.BIS_ItemCheck; the client gives the slot through
-- C_Item.GetItemInfoInstant (itemEquipLoc), which needs no item cache.
ns.BIS_EQUIP_SLOTS = {
  INVTYPE_HEAD = { "Head" }, INVTYPE_NECK = { "Neck" }, INVTYPE_SHOULDER = { "Shoulder" },
  INVTYPE_CLOAK = { "Back" }, INVTYPE_CHEST = { "Chest" }, INVTYPE_ROBE = { "Chest" },
  INVTYPE_WRIST = { "Wrist" }, INVTYPE_HAND = { "Hands" }, INVTYPE_WAIST = { "Waist" },
  INVTYPE_LEGS = { "Legs" }, INVTYPE_FEET = { "Feet" }, INVTYPE_FINGER = { "Finger" },
  INVTYPE_TRINKET = { "Trinket" },
  INVTYPE_WEAPON = { "Main Hand", "Off Hand" }, INVTYPE_WEAPONMAINHAND = { "Main Hand" },
  INVTYPE_WEAPONOFFHAND = { "Off Hand" }, INVTYPE_2HWEAPON = { "Two-Hand" },
  INVTYPE_SHIELD = { "Off Hand" }, INVTYPE_HOLDABLE = { "Off Hand" },
  INVTYPE_RANGED = { "Ranged" }, INVTYPE_RANGEDRIGHT = { "Ranged" }, INVTYPE_THROWN = { "Ranged" },
  INVTYPE_RELIC = { "Ranged" },
}
-- Worn but no list covers them (shirt, tabard, bags, ammo, quivers).
ns.BIS_EQUIP_UNLISTED = {
  INVTYPE_BODY = "Shirt", INVTYPE_TABARD = "Tabard", INVTYPE_BAG = "Bag", INVTYPE_AMMO = "Ammo",
  INVTYPE_QUIVER = "Quiver",
}

-- "Level 20-24" -> "L20-24", "Level 60 (max)" -> "L60" (Tim: "for Fury L60").
function ns.BIS_BracketShort(L)
  local s = ns.BIS_BracketLabel(L)
  return (s:gsub("^Level ", "L"):gsub(" %(max%)$", ""))
end

local function slotIndexOf(name)
  if not db then return nil end
  for i = 1, #db.slots do if db.slots[i] == name then return i end end
  return nil
end

local function pieceOf(e)
  local it = db.items[e.id] or {}
  local q = tonumber(it[2])
  local ev = tonumber(it[4]) or 0
  local note = e.note and db.notes and db.notes[e.note] or nil
  local why = ns.BIS_Unconfirmed(e.mask, ev, note)
  return {
    id = e.id, name = ns.BIS_CleanName(it[1]), quality = (q and q >= 0) and q or nil,
    sources = ns.BIS_SourceNames(e.mask), nsrc = bitCount(e.mask), raid = ns.BIS_IsRaid(e.mask),
    fac = e.fac, faction = e.fac, mask = e.mask, evidence = ev,
    -- 0.3.43 fold-in: no source text in BISDB; ns.BIS_SourceLine builds it from the store
    src = "", unconfirmed = #why > 0, why = why,
  }
end
ns.BIS_PieceOf = function(e) return db and pieceOf(e) or nil end

-- res.state: "ok" (one or more slots), "nodata", "notgear", "noslot" (res.unlisted = "Shirt").
-- res.slots[i] = { slot, need, total, listed, rank, piece, otherFaction, above, shown, notTop, stats }
function ns.BIS_ItemCheck(key, L, faction, itemId, equipLoc)
  itemId = tonumber(itemId)
  local res = { id = itemId, equipLoc = equipLoc, spec = specLabel(key), slots = {}, state = "ok" }
  if not db then res.state = "nodata"; return res end
  local fwant = (faction == "Alliance" and "a") or (faction == "Horde" and "h") or nil
  local entries = decode(key, L)
  local names, seen = {}, {}
  local function addSlot(n) if n and not seen[n] then seen[n] = true; names[#names + 1] = n end end
  for _, n in ipairs(ns.BIS_EQUIP_SLOTS[equipLoc or ""] or {}) do addSlot(n) end
  for j = 1, #entries do
    if entries[j].id == itemId then addSlot(db.slots[entries[j].slot]) end
  end
  if #names == 0 then
    local un = ns.BIS_EQUIP_UNLISTED[equipLoc or ""]
    res.state = un and "noslot" or "notgear"
    res.unlisted = un
    return res
  end
  for _, name in ipairs(names) do
    local idx = slotIndexOf(name)
    local need = ns.BIS_TWO_WORN[name] and 2 or 1
    local ranked, own, ownAny = {}, nil, nil
    for j = 1, #entries do
      local e = entries[j]
      if e.slot == idx then
        local facOk = (fwant == nil) or e.fac == "b" or e.fac == fwant
        if e.id == itemId and not ownAny then ownAny = e end
        if facOk then
          ranked[#ranked + 1] = e
          if e.id == itemId and not own then own = { e = e, rank = #ranked } end
        end
      end
    end
    local s = { slot = name, need = need, total = #ranked, listed = own ~= nil }
    if own then
      s.rank = own.rank
      s.piece = pieceOf(own.e)
      local above = {}
      for k = 1, own.rank - 1 do
        local e = ranked[k]
        if e.id ~= itemId and facCompatible(e.fac, own.e.fac) then above[#above + 1] = pieceOf(e) end
      end
      s.above = above
      s.shown = pickWearable(above, need, fwant, own.e.fac)
      s.notTop = s.shown ~= nil
      if s.piece.raid then
        s.stats = ns.BIS_RaidStats(key, L, faction, { id = itemId, slot = name, slotIndex = idx, faction = own.e.fac })
      else
        s.stats = { kind = "unconfirmed", spec = res.spec, nonRaid = true,
                    why = "stats are compared only for raid items against the listed non-raid pieces" }
      end
    else
      s.otherFaction = ownAny and ownAny.fac or nil
      local all = {}
      for k = 1, #ranked do all[#all + 1] = pieceOf(ranked[k]) end
      s.above = all
      s.shown = pickWearable(all, need, fwant, nil) or ((#all > 0) and { all[1] } or nil)
      s.stats = { kind = "unconfirmed", spec = res.spec, unlisted = true,
                  why = "this item is not on the list, so no stat comparison was made" }
    end
    res.slots[#res.slots + 1] = s
  end
  -- Primary slot: the best listed rank, else the first slot.
  local best = 1
  for i = 2, #res.slots do
    local a, b = res.slots[i], res.slots[best]
    if a.listed and (not b.listed or a.rank < b.rank) then best = i end
  end
  res.primary = res.slots[best]
  return res
end

local function srcNames(p)
  return table.concat(p.sources, ", ")
end
local function nSources(n)
  return n .. (n == 1 and " source" or " sources")
end
local GRAY, WHITE, GOLD = { 0.7, 0.7, 0.7 }, { 0.9, 0.9, 0.9 }, { 1, 0.82, 0 }
ns.BIS_CHECK_NEUTRAL = WHITE

local function statsPart(st)
  if not st then return nil end
  local C = ns.BIS_NOTE_COLORS
  if st.kind == "better" then
    local txt
    if #st.pick >= 2 then
      txt = "Non-raid " .. st.pick[1].name .. " and " .. st.pick[2].name .. " have better stats for " .. st.spec
    else
      txt = "Non-raid " .. st.best.name .. " has better stats for " .. st.spec
    end
    return { text = txt, color = C.stats, kind = "stats" }
  elseif st.kind == "none" then
    if (st.unconf or 0) > 0 then
      local n = st.compared + st.unconf
      return { text = "Stat comparison unconfirmed for " .. st.unconf .. " of " .. n .. (n == 1 and " piece" or " pieces"),
               color = C.unconfirmed, kind = "unconfirmed" }
    end
    return { text = "No listed non-raid piece has better stats for " .. st.spec, color = C.top, kind = "top" }
  end
  return { text = "Stat comparison unconfirmed: " .. tostring(st.why or "not covered by the sources"),
           color = C.unconfirmed, kind = "unconfirmed" }
end
ns.BIS_StatsPart = statsPart

-- Status of one slot: { text, color, kind }.
local function statusPart(s, multi)
  local C = ns.BIS_NOTE_COLORS
  if s.listed then
    local wear = (s.need == 2) and " (you wear two)" or ""
    if s.notTop then
      return { text = "Not top pick for " .. s.slot .. ": rank " .. s.rank .. " of " .. s.total, color = C.rank, kind = "rank" }
    end
    return { text = "Top pick for " .. s.slot .. wear .. ": rank " .. s.rank .. " of " .. s.total, color = C.top, kind = "top" }
  end
  if s.otherFaction == "a" or s.otherFaction == "h" then
    return { text = "Not on this list for " .. s.slot .. ": " .. (s.otherFaction == "a" and "Alliance" or "Horde")
             .. " only", color = WHITE, kind = "neutral" }
  end
  if s.total == 0 then
    return { text = "No pieces are listed for " .. s.slot .. " at this level", color = WHITE, kind = "neutral" }
  end
  return { text = "Not on this list for " .. s.slot .. " (" .. s.total .. (s.total == 1 and " piece" or " pieces")
           .. " listed)", color = WHITE, kind = "neutral" }
end

-- Item-check panel lines: { parts = { {text, color, kind}, ... }, text = plain }.
-- The first line (item name and slot) is drawn by the window with the Clear button.
function ns.BIS_ItemCheckLines(res)
  local lines = {}
  local function add(parts, indent)
    local t = {}
    for i = 1, #parts do t[#t + 1] = parts[i].text end
    lines[#lines + 1] = { parts = parts, text = table.concat(t, " · "), indent = indent }
  end
  if res.state == "nodata" then
    add({ { text = "BIS data is not loaded.", color = WHITE } })
    return lines
  elseif res.state == "notgear" then
    add({ { text = "Not gear: this item has no equipment slot.", color = WHITE } })
    return lines
  elseif res.state == "noslot" then
    add({ { text = "No list covers this slot (" .. tostring(res.unlisted) .. ").", color = WHITE } })
    return lines
  end
  local C = ns.BIS_NOTE_COLORS
  for si = 1, #res.slots do
    local s = res.slots[si]
    add({ statusPart(s, #res.slots > 1) })
    if s.listed then
      local p = s.piece
      local d = { { text = nSources(p.nsrc) .. " (" .. srcNames(p) .. ")", color = C.top, kind = "sources" },
                  { text = p.raid and "Raid" or "Non-raid", color = WHITE } }
      if p.unconfirmed then
        d[#d + 1] = { text = "unconfirmed: " .. table.concat(p.why, "; "), color = ns.BIS_KEY_TAGS[2].color, kind = "tagunconfirmed" }
      end
      add(d, true)
    end
    -- The verdict lines come before the (long) list of better picks, so they
    -- stay on screen at the smallest window size.
    local sp = statsPart(s.stats)
    if sp then add({ sp }) end
    local note = ns.BIS_SlotNote(s.slot)
    if note then add({ { text = note, color = GRAY } }) end
    if #s.above > 0 then
      if s.listed then
        add({ { text = (s.need == 2 and "Ranked higher (you wear two):" or "Ranked higher:"), color = GOLD } })
      else
        add({ { text = (s.need == 2 and "Top picks (you wear two):" or "Top picks:"), color = GOLD } })
      end
    end
    for k = 1, #s.above do
      local h = s.above[k]
      add({ { text = h.name, color = nil, quality = h.quality, kind = "item" },
            { text = srcNames(h) .. (h.raid and ", raid" or ""), color = GRAY },
            { text = ns.BIS_SourceLine(h), color = GRAY } }, true)
    end
  end
  return lines
end

-- Item tooltip lines (bags, character page): at most 4, { text, r, g, b }.
function ns.BIS_ItemTipLines(res, L)
  local out = {}
  if res.state ~= "ok" or not res.primary then return out end
  local C = ns.BIS_NOTE_COLORS
  local s = res.primary
  local who = res.spec .. " " .. ns.BIS_BracketShort(L)
  local slotTxt = (#res.slots > 1) and (", " .. s.slot) or ""
  local function add(t, c) if #out < 4 then out[#out + 1] = { t, c[1], c[2], c[3] } end end
  if s.listed then
    local p = s.piece
    local unc = p.unconfirmed and ", unconfirmed" or ""
    if not s.notTop then
      add("BiS pick for " .. who .. slotTxt .. " (" .. nSources(p.nsrc) .. unc .. ")", C.top)
    else
      add("BiS rank " .. s.rank .. " for " .. who .. " " .. s.slot .. " (" .. nSources(p.nsrc) .. unc .. ")", C.rank)
      for k = 1, #s.shown do
        add("Better: " .. s.shown[k].name .. " (" .. srcNames(s.shown[k]) .. ")", C.rank)
      end
    end
    local sp = statsPart(s.stats)
    if sp and sp.kind == "stats" then
      if #out >= 4 then out[4] = nil end
      add(sp.text, sp.color)
    end
  else
    local top = s.shown and s.shown[1]
    if top then
      add("Not on " .. who .. " BiS list. Top: " .. top.name .. " (" .. nSources(top.nsrc) .. ")", GRAY)
    else
      add("Not on " .. who .. " BiS list (none listed for " .. s.slot .. ")", GRAY)
    end
  end
  return out
end

-- Is an item worth a tooltip line for this class? Listed items always are;
-- otherwise it must fit a listed slot and be armor / a weapon the class can use.
local ARMOR_MAX = { MAGE = 1, PRIEST = 1, WARLOCK = 1, DRUID = 2, ROGUE = 2, HUNTER = 3, SHAMAN = 3,
                    PALADIN = 4, WARRIOR = 4 }
local WEAPONS = {
  WARRIOR = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18 },
  PALADIN = { 0, 1, 4, 5, 6, 7, 8 },
  HUNTER = { 0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18 },
  ROGUE = { 2, 3, 4, 7, 13, 15, 16, 18 },
  PRIEST = { 4, 10, 15, 19 },
  SHAMAN = { 0, 1, 4, 5, 10, 13, 15 },
  MAGE = { 7, 10, 15, 19 },
  WARLOCK = { 7, 10, 15, 19 },
  DRUID = { 4, 5, 10, 13, 15 },
}
local RELIC = { [7] = "PALADIN", [8] = "DRUID", [9] = "SHAMAN" }
local SHIELD_CLASSES = { WARRIOR = true, PALADIN = true, SHAMAN = true }
function ns.BIS_TipRelevant(cls, equipLoc, classID, subID, listed)
  if listed then return true end
  if not ns.BIS_EQUIP_SLOTS[equipLoc or ""] then return false end
  classID, subID = tonumber(classID), tonumber(subID)
  if classID == 4 and subID then
    if subID == 6 then return SHIELD_CLASSES[cls] == true end
    if RELIC[subID] then return RELIC[subID] == cls end
    if subID >= 1 and subID <= 4 and equipLoc ~= "INVTYPE_CLOAK" then
      return subID <= (ARMOR_MAX[cls] or 4)
    end
    return true
  end
  if classID == 2 and subID then
    local ok = WEAPONS[cls]
    if not ok then return true end
    for i = 1, #ok do if ok[i] == subID then return true end end
    return false
  end
  return true
end

-- Is the item on this spec's list at this level (any slot)?
function ns.BIS_ItemListed(key, L, itemId)
  if not db then return false end
  itemId = tonumber(itemId)
  local entries = decode(key, L)
  for j = 1, #entries do if entries[j].id == itemId then return true end end
  return false
end

-- Shift-click policy for the BiS window's item check: take an item link only
-- when the window is open, nothing has keyboard focus, no chat box is open and
-- the click is not the window's own Shift-click-to-chat. Otherwise the default
-- shift-click behavior is untouched (the hook is a post-hook either way).
function ns.BIS_ShouldTakeLink(shown, focused, chatOpen, own, link)
  if not shown or focused or chatOpen or own then return false end
  if type(link) ~= "string" then return false end
  return link:find("|Hitem:%d+") ~= nil or link:find("^item:%d+") ~= nil
end

function ns.BIS_ItemIdFromLink(link)
  if type(link) ~= "string" then return nil end
  return tonumber(link:match("|Hitem:(%d+)") or link:match("^item:(%d+)"))
end

-- -------------------------------------------------------------- layout plan
ns.BIS_WIN_MIN_W, ns.BIS_WIN_MIN_H = 470, 340
ns.BIS_WIN_DEFAULT_W, ns.BIS_WIN_DEFAULT_H = 640, 460
ns.BIS_WIN_MAX_W, ns.BIS_WIN_MAX_H = 1200, 900
ns.BIS_ROW_H = 30
-- 0.3.36: raid rows carry a third line (the raid note), so the Raid list uses taller rows.
ns.BIS_ROW_H_RAID = 44
function ns.BIS_RowH(split)
  return split == "raid" and ns.BIS_ROW_H_RAID or ns.BIS_ROW_H
end
ns.BIS_SLOT_COL_W = 72
ns.BIS_PICKER_W = { class = 132, spec = 160, level = 140 }
ns.BIS_CHIP_W = { nonraid = 78, raid = 56, faction = 120, me = 74, save = 112 }

ns.BIS_INFO_LINE_H = 12
ns.BIS_INFO_MAX_LINES = 3

-- infoLines: how many lines the info text needs at this width (the window
-- measures it with GetStringHeight); the plan reserves that many, up to 3.
function ns.Layout_BISPlan(w, h, infoLines, split, keyLines, checkMode)
  w = tonumber(w) or ns.BIS_WIN_DEFAULT_W
  h = tonumber(h) or ns.BIS_WIN_DEFAULT_H
  infoLines = math.max(1, math.min(ns.BIS_INFO_MAX_LINES, math.floor(tonumber(infoLines) or 2)))
  if w < ns.BIS_WIN_MIN_W then w = ns.BIS_WIN_MIN_W end
  if h < ns.BIS_WIN_MIN_H then h = ns.BIS_WIN_MIN_H end
  if w > ns.BIS_WIN_MAX_W then w = ns.BIS_WIN_MAX_W end
  if h > ns.BIS_WIN_MAX_H then h = ns.BIS_WIN_MAX_H end
  local rects = {}
  local by = {}
  local function add(r)
    r.x = math.floor(r.x + 0.5); r.y = math.floor(r.y + 0.5)
    r.w = math.floor(r.w + 0.5); r.h = math.floor(r.h + 0.5)
    rects[#rects + 1] = r
    by[r.name] = r
    return r
  end
  add({ name = "window", x = 0, y = 0, w = w, h = h, role = "root" })
  add({ name = "titleBar", x = 0, y = 0, w = w, h = 24, role = "chrome", label = "Notes - Best in Slot" })
  add({ name = "close", x = w - 24, y = 0, w = 24, h = 24, role = "chrome", label = "X" })
  local x, y = 10, 30
  local pw = ns.BIS_PICKER_W
  -- Pickers wrap onto a second row when the window is narrow.
  local function place(name, width, label)
    if x + width > w - 10 then
      x = 10
      y = y + 24
    end
    add({ name = name, x = x, y = y, w = width, h = 20, role = "filter", label = label, tooltip = true })
    x = x + width + 6
  end
  place("pickClass", pw.class, "Class: Warrior")
  place("pickSpec", pw.spec, "Spec: Protection")
  place("pickLevel", pw.level, "< Level 55-59 >")
  x, y = 10, y + 24
  local cw = ns.BIS_CHIP_W
  place("chipNonRaid", cw.nonraid, "Non-Raid")
  place("chipRaid", cw.raid, "Raid")
  place("chipFaction", cw.faction, "Faction: Alliance")
  place("chipMe", cw.me, "My char")
  place("chipSave", cw.save, "Save as my spec")
  y = y + 24
  local infoH = infoLines * ns.BIS_INFO_LINE_H + 4
  add({ name = "info", x = 10, y = y, w = w - 20, h = infoH, role = "detail", label = "info", wrap = true,
        lines = infoLines })
  y = y + infoH + 2
  -- 0.3.36: color key for the raid notes, Raid tab only (one or more lines).
  -- 0.3.36: also shown in item-check mode (the panel uses the same colors).
  keyLines = (split == "raid" or checkMode) and math.max(1, math.min(4, math.floor(tonumber(keyLines) or 1))) or 0
  if keyLines > 0 then
    local keyH = keyLines * ns.BIS_KEY_LINE_H
    add({ name = "key", x = 10, y = y, w = w - 20, h = keyH, role = "detail", label = "Key", tooltip = true,
          lines = keyLines })
    y = y + keyH + 2
  end
  local footerH = 16
  local listH = h - y - footerH - 8
  local frame = { x = 10, y = y, w = w - 20, h = listH }
  add({ name = "list", x = frame.x, y = frame.y, w = frame.w, h = frame.h, role = "chrome" })
  local content, gutter, track, up, down = ns.Layout_ScrollParts(frame, "scroll:list")
  add(content); add(gutter); add(track)
  if up then add(up) end
  if down then add(down) end
  local rowW = content.w
  local rowH = ns.BIS_RowH(split)
  local nRows = math.max(1, math.floor(listH / rowH))
  for i = 1, nRows do
    add({ name = "row:" .. i, x = content.x, y = content.y + (i - 1) * rowH, w = rowW,
          h = rowH, role = "list" })
  end
  add({ name = "footer", x = 10, y = h - footerH - 4, w = w - 20 - 22, h = footerH, role = "detail",
        label = "Sources", tooltip = true })
  add({ name = "grip", x = w - 4 - 18, y = h - 4 - 18, w = 18, h = 18, role = "chrome", label = "Resize" })
  return { rects = rects, by = by, winW = w, winH = h, rows = nRows, listY = frame.y, listH = listH,
           infoLines = infoLines, rowH = rowH, split = split == "raid" and "raid" or "nonraid", keyLines = keyLines,
           check = checkMode and true or false }
end

-- Biggest window that still fits on screen (UIParent units), never above the max.
function ns.BIS_ScreenMax()
  local w, h = ns.BIS_WIN_MAX_W, ns.BIS_WIN_MAX_H
  local up = UIParent
  if up and up.GetWidth and up.GetHeight then
    local ok1, sw = pcall(up.GetWidth, up)
    local ok2, sh = pcall(up.GetHeight, up)
    if ok1 and tonumber(sw) and sw > 0 then w = math.min(w, math.floor(sw - 40)) end
    if ok2 and tonumber(sh) and sh > 0 then h = math.min(h, math.floor(sh - 40)) end
  end
  return math.max(ns.BIS_WIN_MIN_W, w), math.max(ns.BIS_WIN_MIN_H, h)
end

local MONTHS = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
-- "2026-11-28" -> "Nov 28, 2026" (American date, never a raw ISO string or "?").
function ns.BIS_DateLabel(iso)
  local y, m, d = tostring(iso or ""):match("^(%d%d%d%d)%-(%d%d)%-(%d%d)$")
  if not y then return "date unknown" end
  return MONTHS[tonumber(m)] .. " " .. tonumber(d) .. ", " .. y
end

function ns.Layout_BISIssues(plan)
  local issues = {}
  if not ns.Layout_Overlaps then return issues end
  -- Rows overlap their own list/content rects by design.
  local rects = {}
  for i = 1, #plan.rects do
    local r = plan.rects[i]
    if r.name ~= "list" and r.name ~= "scroll:list:content" and r.name ~= "scroll:list:gutter" then
      rects[#rects + 1] = r
    end
  end
  local ov = ns.Layout_Overlaps(rects)
  for i = 1, #ov do
    issues[#issues + 1] = { kind = "overlap", a = ov[i][1], b = ov[i][2] }
  end
  local oo = ns.Layout_OutOfBounds(plan.rects, plan.winW, plan.winH)
  for i = 1, #oo do
    issues[#issues + 1] = { kind = "oob", name = oo[i][1] }
  end
  local sc = ns.Layout_ScrollIssues(plan.rects)
  for i = 1, #sc do issues[#issues + 1] = sc[i] end
  if plan.listH < (plan.rowH or ns.BIS_ROW_H) * 3 then
    issues[#issues + 1] = { kind = "listtoosmall", name = "list" }
  end
  return issues
end
