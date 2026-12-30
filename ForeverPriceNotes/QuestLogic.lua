-- ForeverPriceNotes 0.3.8: quest database access, types, tags, chains,
-- faction masks, completion, and linked-quest SavedVariables helpers.
-- Race masks include Forever Skyborne bits 32/33 and never use the 32-bit
-- bit library. The compact DB is LoadOnDemand (ForeverPriceNotes_QuestDB).
local addonName, ns = ...

ns.QUEST_DB_ADDON = "ForeverPriceNotes_QuestDB"
-- 0.3.48 (Claude review of 0.3.47, finding 3): 18 rows left the list ~100 px short at 1133x666 (the pane holds 24).
-- The tallest list pane (1400x900 window maximum) holds 37 rows; 40 covers it. Still a fixed pool, not one frame per quest.
ns.QUEST_ROW_CAP = 40
ns.QUEST_GAP_MAX = 200
ns.QUEST_LINKED_MAX = 40
ns.QUEST_SEARCH_OPEN_MIN_LETTERS = 3 -- 0.3.45: search groups auto-open from 3 letters
ns.QUEST_SEARCH_OPEN_MAX = 150 -- 0.3.45: ... or when fewer than this many quests match

-- Classic + Forever playable race bits (2^index). Do not use bit.band;
-- Lua's 32-bit bit library drops bits 32 and 33 (High Order / Windshaper Skyborne).
ns.QUEST_RACE_BIT = {
  HUMAN = 0, ORC = 1, DWARF = 2, NIGHTELF = 3, UNDEAD = 4, TAUREN = 5,
  GNOME = 6, TROLL = 7, GOBLIN = 8, BLOODELF = 9, DRAENEI = 10,
  WORGEN = 21, PANDAREN_A = 24, PANDAREN_H = 25,
  HIGH_ORDER_SKYBORNE = 32, WINDSHAPER_SKYBORNE = 33,
}

local function pow2(i)
  return 2 ^ i
end

local function maskFromBits(bits)
  local m = 0
  for i = 1, #bits do
    m = m + pow2(bits[i])
  end
  return m
end

ns.QUEST_ALLIANCE_MASK = maskFromBits({
  ns.QUEST_RACE_BIT.HUMAN, ns.QUEST_RACE_BIT.DWARF, ns.QUEST_RACE_BIT.NIGHTELF,
  ns.QUEST_RACE_BIT.GNOME, ns.QUEST_RACE_BIT.DRAENEI, ns.QUEST_RACE_BIT.WORGEN,
  ns.QUEST_RACE_BIT.PANDAREN_A, ns.QUEST_RACE_BIT.HIGH_ORDER_SKYBORNE,
})
ns.QUEST_HORDE_MASK = maskFromBits({
  ns.QUEST_RACE_BIT.ORC, ns.QUEST_RACE_BIT.UNDEAD, ns.QUEST_RACE_BIT.TAUREN,
  ns.QUEST_RACE_BIT.TROLL, ns.QUEST_RACE_BIT.GOBLIN, ns.QUEST_RACE_BIT.BLOODELF,
  ns.QUEST_RACE_BIT.PANDAREN_H, ns.QUEST_RACE_BIT.WINDSHAPER_SKYBORNE,
})

function ns.Quest_MaskHasBit(mask, bitIndex)
  if type(mask) ~= "number" or mask == 0 then return false end
  if type(bitIndex) ~= "number" or bitIndex < 0 then return false end
  local p = pow2(bitIndex)
  return (math.floor(mask / p) % 2) == 1
end

function ns.Quest_MasksOverlap(a, b)
  if type(a) ~= "number" or type(b) ~= "number" or a == 0 or b == 0 then
    return false
  end
  for i = 0, 40 do
    if ns.Quest_MaskHasBit(a, i) and ns.Quest_MaskHasBit(b, i) then
      return true
    end
  end
  return false
end

function ns.Quest_FactionMask(faction)
  if faction == "Alliance" then return ns.QUEST_ALLIANCE_MASK end
  if faction == "Horde" then return ns.QUEST_HORDE_MASK end
  return 0
end

-- A quest with no race mask is available to any faction.
-- 0.3.41: the mask math is slow in Lua 5.1 (no bit ops on 2^33 masks) and
-- ran for every quest on every filter toggle; there are only a few distinct
-- race masks, so each answer is kept per faction.
local factionMemo = {}
function ns.Quest_MatchesFaction(races, faction, showOther)
  if showOther then return true end
  if type(races) ~= "number" or races == 0 then return true end
  local fm = ns.Quest_FactionMask(faction)
  if fm == 0 then return true end
  local m = factionMemo[fm]
  if not m then m = {}; factionMemo[fm] = m end
  local v = m[races]
  if v == nil then
    v = ns.Quest_MasksOverlap(races, fm) and true or false
    m[races] = v
  end
  return v
end

-- 0.3.41 (Tim t6674u): race- and class-only quests (for example Dwarf
-- Paladin "The Tome of Divinity", ra = Dwarf, cl = Paladin) were filtered by
-- faction only. opts: { faction=, race= (UnitRace id), classId= (UnitClass
-- id), showOther= }. Unknown values do not filter; "show other faction"
-- shows everything. The race check runs only when the race belongs to the
-- detected faction, so a half-known player never hides everything.
function ns.Quest_MatchesPlayer(q, opts)
  if type(q) ~= "table" then return false end
  opts = opts or {}
  if opts.showOther then return true end
  if not ns.Quest_MatchesFaction(q.ra, opts.faction, false) then return false end
  local race = tonumber(opts.race)
  if race and race > 0 and type(q.ra) == "number" and q.ra ~= 0 then
    local fm = ns.Quest_FactionMask(opts.faction)
    if fm == 0 or ns.Quest_MaskHasBit(fm, race - 1) then
      if not ns.Quest_MaskHasBit(q.ra, race - 1) then return false end
    end
  end
  local cls = tonumber(opts.classId)
  if cls and cls > 0 and type(q.cl) == "number" and q.cl > 0 then
    if not ns.Quest_MaskHasBit(q.cl, cls - 1) then return false end
  end
  return true
end

-- ---- LoadOnDemand compact database ----

local data
local childIndex -- 0.3.41: reverse prerequisite index (Quest_Children)
local loaded, loadErr = false, nil
local attuneCache -- 0.3.35: Quest_AttuneGroups result, reset on load
local instRange -- 0.3.41: zone id -> instance level range, reset on load

function ns.Quest_IsLoaded()
  return loaded == true and type(data) == "table" and type(data.q) == "table"
end

function ns.Quest_LoadError()
  return loadErr
end

local function adopt(tbl)
  if type(tbl) ~= "table" or type(tbl.q) ~= "table" then
    return false
  end
  data = tbl
  loaded = true
  loadErr = nil
  -- Index dungeon / attune / raid sets once.
  local dSet, rSet, aSet, uSet = {}, {}, {}, {}
  if type(tbl.dungeons) == "table" then
    for i = 1, #tbl.dungeons do dSet[tbl.dungeons[i]] = true end
  end
  if type(tbl.raids) == "table" then
    for i = 1, #tbl.raids do rSet[tbl.raids[i]] = true end
  end
  if type(tbl.attuneA) == "table" then
    for i = 1, #tbl.attuneA do aSet[tbl.attuneA[i]] = true end
  end
  if type(tbl.attuneH) == "table" then
    for i = 1, #tbl.attuneH do aSet[tbl.attuneH[i]] = true end
  end
  if type(tbl.attuneUnc) == "table" then
    for i = 1, #tbl.attuneUnc do
      aSet[tbl.attuneUnc[i]] = true
      uSet[tbl.attuneUnc[i]] = true
    end
  end
  data._dungeon = dSet
  data._raid = rSet
  data._attune = aSet
  data._attuneUnc = uSet
  attuneCache = nil
  instRange = nil
  if ns.Quest_ResetBrowseCache then ns.Quest_ResetBrowseCache() end
  childIndex = nil
  data._classSort = {
    [-395] = true, [-372] = true, [-263] = true, [-262] = true, [-261] = true,
    [-162] = true, [-161] = true, [-141] = true, [-82] = true, [-81] = true, [-61] = true,
  }
  data._profSort = {
    [-398] = true, [-377] = true, [-373] = true, [-371] = true, [-324] = true,
    [-304] = true, [-264] = true, [-201] = true, [-182] = true, [-181] = true,
    [-121] = true, [-101] = true, [-24] = true, [-666] = true,
  }
  -- uiMapID -> zone name, built from Forever area-to-map tables plus
  -- data.zones. Pickup/turn-in rows store a uiMapID in slot 4 and an
  -- areaID in slot 7; q.z is an areaID. 1425 is The Hinterlands uiMapID.
  data._mapNames = {}
  data._isUiMap = {}
  if type(tbl.ui) == "table" then
    for areaId, uiMap in pairs(tbl.ui) do
      if type(uiMap) == "number" and uiMap > 0 then
        data._isUiMap[uiMap] = true
        local n = type(tbl.zones) == "table" and tbl.zones[areaId]
        if type(n) == "string" and n ~= "" and not n:match("^Zone %d+$") and not n:match("^%d+$") then
          if not data._mapNames[uiMap] then
            data._mapNames[uiMap] = n
          end
        end
      end
    end
  end
  return true
end

function ns.Quest_EnsureLoaded()
  if ns.Quest_IsLoaded() then return true end
  if type(ForeverPriceNotesQuestData) == "table" then
    return adopt(ForeverPriceNotesQuestData)
  end
  if ns.IsInCombat and ns.IsInCombat() then
    loadErr = "Quest data loads out of combat."
    return false
  end
  local loaded, reason, pcallOk, pcallErr
  if ns.CallLoadAddOn then
    loaded, reason, pcallOk, pcallErr = ns.CallLoadAddOn(ns.QUEST_DB_ADDON)
  else
    loadErr = "Quest data could not be loaded (no LoadAddOn)."
    return false
  end
  if type(ForeverPriceNotesQuestData) == "table" then
    return adopt(ForeverPriceNotesQuestData)
  end
  if not pcallOk then
    if pcallErr == "no LoadAddOn" then
      loadErr = "Quest data could not be loaded (no LoadAddOn)."
    else
      loadErr = "Quest data failed to load: " .. tostring(pcallErr)
    end
    return false
  end
  loadErr = ns.DataAddonFailMessage(ns.QUEST_DB_ADDON, loaded, reason,
    "Quest data is not installed. The ForeverPriceNotes_QuestDB folder is missing.", "Quest data")
  return false
end

-- One PLAYER_REGEN_ENABLED callback after a combat refusal, so the Quests tab
-- can load as soon as combat ends. A second call while one is waiting does
-- not register again. register(event, handler) is the client's event hook.
local questRetryArmed = false
function ns.Quest_ArmCombatRetry(register, onReady)
  if questRetryArmed then return true end
  if ns.Quest_IsLoaded() then return false end
  local err = loadErr or ""
  if type(err) ~= "string" or not err:find("out of combat", 1, true) then
    return false
  end
  if type(register) ~= "function" then return false end
  local function fire()
    if not questRetryArmed then return end
    questRetryArmed = false
    if onReady then onReady() end
  end
  local accepted = register("PLAYER_REGEN_ENABLED", fire)
  if accepted == false then return false end
  questRetryArmed = true
  return true
end

-- Test hook: inject a compact table (no LoadAddOn).
function ns.Quest_AdoptData(tbl)
  loaded, loadErr, data = false, nil, nil
  return adopt(tbl)
end

-- 0.4.1: every quest ID, sorted (account probe picks a stable quest).
local allSorted
function ns.Quest_AllIdsSorted()
  if not ns.Quest_IsLoaded() then return {} end
  if allSorted and allSorted.d == data then return allSorted.ids end
  local ids = {}
  for id in pairs(data.q) do ids[#ids + 1] = id end
  table.sort(ids)
  allSorted = { d = data, ids = ids }
  return ids
end

function ns.Quest_Get(id)
  if not ns.Quest_IsLoaded() then return nil end
  id = tonumber(id)
  if not id then return nil end
  return data.q[id]
end

function ns.Quest_Data()
  return data
end

function ns.Quest_Count()
  if not ns.Quest_IsLoaded() then return 0 end
  local n = 0
  for _ in pairs(data.q) do n = n + 1 end
  return n
end

-- True when a baked or API string is a bare number or "Zone 1425".
local function zoneNamePlaceholder(name)
  if type(name) ~= "string" or name == "" then return true end
  if name:match("^Zone %d+$") or name:match("^Map %d+$") or name:match("^%d+$") then
    return true
  end
  -- 0.20.8 review: a baked name with an area id on the end ("City Of Dalaran 16560").
  if name:match("%s%d%d%d+$") then
    return true
  end
  return false
end

local function usableZoneName(name)
  if type(name) == "string" and name ~= "" and not zoneNamePlaceholder(name) then
    -- 0.3.54 (Tim): display only; QuestDB still stores "Un Goro Crater"
    if name == "Un Goro Crater" then return "Un'Goro Crater" end
    return name
  end
end

local function apiMapName(id)
  if type(C_Map) == "table" and type(C_Map.GetMapInfo) == "function" then
    local ok, info = pcall(C_Map.GetMapInfo, id)
    if ok and type(info) == "table" then
      return usableZoneName(info.name)
    end
  end
end

local function apiAreaName(id)
  if type(C_Map) == "table" and type(C_Map.GetAreaInfo) == "function" then
    local ok, name = pcall(C_Map.GetAreaInfo, id)
    if ok then
      return usableZoneName(name)
    end
  end
end

local function bakedAreaName(id)
  if data and type(data.zones) == "table" then
    return usableZoneName(data.zones[id])
  end
end

local function bakedMapName(id)
  if data and type(data._mapNames) == "table" then
    return usableZoneName(data._mapNames[id])
  end
end

local function isAreaId(id)
  if type(id) ~= "number" or not data then return false end
  if data.ui and data.ui[id] ~= nil then return true end
  if data.zones and data.zones[id] ~= nil then return true end
  return false
end

local function isUiMapId(id)
  if type(id) ~= "number" or not data or not data._isUiMap then return false end
  return data._isUiMap[id] == true
end

-- kind is "area" (q.z, p[7]) or "map" (p[4] uiMapID). When omitted, the
-- QuestDB indexes pick the kind; a colliding id (Sunken Temple area 1417
-- is also Arathi Highlands' uiMapID) must pass kind or it is treated as
-- an area, which is how browse and q.z work.
function ns.Quest_ZoneName(z, kind)
  if z == nil or z == "" then return "Unknown zone" end
  if type(z) == "string" and not tonumber(z) then
    return usableZoneName(z) or "Unknown zone"
  end
  local id = tonumber(z)
  if not id then return "Unknown zone" end

  if kind == "map" or (kind ~= "area" and isUiMapId(id) and not isAreaId(id)) then
    local name = apiMapName(id) or bakedMapName(id)
    if name then return name end
    if kind == "map" then return "Unknown zone" end
  end

  if kind == "area" or isAreaId(id) then
    local name = apiAreaName(id) or bakedAreaName(id)
    if name then return name end
    if kind == "area" and id < 0 then return "Other" end
    if kind == "area" then return "Unknown zone" end
  end

  -- Unknown kind: try both APIs, then both baked tables. Never a bare number.
  local name = apiMapName(id) or apiAreaName(id) or bakedMapName(id) or bakedAreaName(id)
  if name then return name end
  if id < 0 then return "Other" end
  return "Unknown zone"
end

-- Pickup/turn-in rows: p[4] is a uiMapID, p[7] is an areaID, q.z is an areaID.
function ns.Quest_ResolvePlaceZone(p, q)
  p = type(p) == "table" and p or {}
  q = type(q) == "table" and q or {}
  local name
  if p[7] ~= nil then
    name = ns.Quest_ZoneName(p[7], "area")
  end
  if (not name or name == "Unknown zone") and p[4] ~= nil then
    name = ns.Quest_ZoneName(p[4], "map")
  end
  if (not name or name == "Unknown zone") and q.z ~= nil then
    name = ns.Quest_ZoneName(q.z, "area")
  end
  return name or "Unknown zone"
end

function ns.Quest_PlaceLine(kind, p, q)
  kind = kind or "Pickup"
  if type(p) ~= "table" then
    return kind .. ": unknown"
  end
  local who = p[3] or "unknown"
  -- 0.3.45: a quest started by an item (A Lost Memento: Feathered Charm Necklace) has no NPC place.
  if p[1] == "i" then
    local z = q and q.z and ns.Quest_ZoneName and ns.Quest_ZoneName(q.z, "area")
    return kind .. ": " .. who .. " (an item that starts the quest" .. ((z and z ~= "" and z ~= "Unknown zone") and ("; drops in " .. z) or "") .. ")"
  end
  local zone = ns.Quest_ResolvePlaceZone(p, q)
  local xy = (p[5] and p[6]) and string.format(" (%.1f, %.1f)", p[5], p[6]) or ""
  return kind .. ": " .. who .. "  ·  " .. zone .. xy
end

function ns.Quest_FactionName(id)
  if ns.Quest_IsLoaded() and data.fac and data.fac[id] then
    return data.fac[id]
  end
  return "faction " .. tostring(id)
end

function ns.Quest_UiMap(areaId)
  areaId = tonumber(areaId)
  if not areaId or not ns.Quest_IsLoaded() or not data then return nil end
  if data.ui then
    local ui = data.ui[areaId]
    if type(ui) == "number" and ui > 0 then return ui end
  end
  -- Pass through a uiMapID that is not also an area / sort key (1425 is
  -- The Hinterlands map; 1417 is both Sunken Temple's areaID and Arathi's
  -- uiMapID, so it must not pass through).
  if isUiMapId(areaId) and not isAreaId(areaId) then
    return areaId
  end
  return nil
end

-- ---- Tags: correction table first, else C_QuestLog.GetQuestTagInfo + one retry ----

local tagCache = {}
local tagRetry = {}
local retryQueue, retryChanged, retryArmed = {}, {}, false

ns.QUEST_TAG_ELITE = 1
ns.QUEST_TAG_PVP = 41
ns.QUEST_TAG_RAID = 62
ns.QUEST_TAG_DUNGEON = 81
ns.QUEST_TAG_LEGENDARY = 83
ns.QUEST_TAG_RAID10 = 88
ns.QUEST_TAG_RAID25 = 89

local function correctionTag(id)
  if ns.Quest_IsLoaded() and data.tags then
    return data.tags[id]
  end
  return nil
end

local function clientTag(id)
  if C_QuestLog and C_QuestLog.GetQuestTagInfo then
    local ok, info = pcall(C_QuestLog.GetQuestTagInfo, id)
    if ok and type(info) == "table" then
      local tagId = tonumber(info.tagID or info.tagId)
      if tagId then return tagId end
    end
    -- Some clients return positional values from a compat wrapper; ignore here.
  end
  if GetQuestTagInfo then
    local ok, tagId = pcall(GetQuestTagInfo, id)
    if ok then return tonumber(tagId) end
  end
  return nil
end

function ns.Quest_GetTag(id, scheduleRetry)
  id = tonumber(id)
  if not id then return nil end
  local c = correctionTag(id)
  if c then
    tagCache[id] = c
    return c
  end
  if tagCache[id] ~= nil then
    -- false means "looked up, no tag"
    return tagCache[id] or nil
  end
  local t = clientTag(id)
  if t then
    tagCache[id] = t
    return t
  end
  -- One retry, matching Questie 12.10.0 (C_Timer.After 1 second). No RequestLoadQuestByID.
  -- 0.3.41 (Tim t6672u, client froze ~4 s on a filter toggle): 0.3.40 armed
  -- one timer per quest, and every timer rebuilt the whole quest list, so a
  -- browse that met N new quests cost N full rebuilds one second later. Now
  -- the retries are batched: one timer, at most TAG_RETRY_PER_TICK lookups
  -- per frame, and one list refresh at the end, only if a tag came back.
  if scheduleRetry and not tagRetry[id] then
    tagRetry[id] = true
    tagCache[id] = false
    retryQueue[#retryQueue + 1] = id
    if not retryArmed and C_Timer and C_Timer.After then
      retryArmed = true
      C_Timer.After(1, ns.Quest_FlushTagRetries)
    end
  end
  return nil
end

ns.QUEST_TAG_RETRY_PER_TICK = 400

-- Runs the queued tag retries (also a test hook). Returns lookups done.
function ns.Quest_FlushTagRetries()
  local q = retryQueue
  local n = math.min(#q, ns.QUEST_TAG_RETRY_PER_TICK)
  for i = 1, n do
    local id = q[i]
    local again = clientTag(id)
    if again then
      tagCache[id] = again
      retryChanged[#retryChanged + 1] = id
    end
  end
  local rest = {}
  for i = n + 1, #q do rest[#rest + 1] = q[i] end
  retryQueue = rest
  if #retryQueue > 0 and C_Timer and C_Timer.After then
    C_Timer.After(0, ns.Quest_FlushTagRetries)
    return n
  end
  retryArmed = false
  if #retryChanged > 0 then
    local changed = retryChanged
    retryChanged = {}
    if ns.Quest_ResetTypeCache then ns.Quest_ResetTypeCache(changed) end
    if ns.Quests_OnTagRetry then ns.Quests_OnTagRetry(#changed == 1 and changed[1] or nil, nil, changed) end
  end
  return n
end

function ns.Quest_TypeSuffix(tagId)
  if tagId == ns.QUEST_TAG_ELITE then return "+" end
  if tagId == ns.QUEST_TAG_LEGENDARY then return "++" end
  if tagId == ns.QUEST_TAG_DUNGEON then return "D" end
  if tagId == ns.QUEST_TAG_RAID or tagId == ns.QUEST_TAG_RAID10 or tagId == ns.QUEST_TAG_RAID25 then
    return "R"
  end
  -- PvP / Class / Escort: Questie leaves the suffix blank.
  return ""
end

function ns.Quest_LevelLabel(level, tagId, text)
  if type(text) == "string" and text ~= "" then
    return "[" .. text .. ns.Quest_TypeSuffix(tagId) .. "]"
  end
  local lv = tonumber(level)
  if not lv then lv = 0 end
  return "[" .. tostring(lv) .. ns.Quest_TypeSuffix(tagId) .. "]"
end

-- 0.3.41 (Tim t6673u): some dungeon and raid quests carry level 1 in the
-- data (Rocknot's Ale 4295 in Blackrock Depths: lv=1, rl=42, also "Level 1"
-- on Wowhead Forever), so they sorted and read like starter quests. Inside
-- a dungeon or raid zone a quest level below the instance's lowest level is
-- shown as the instance range from GoldInstances.lua (BRD 52-60) and
-- sorted there. The data itself is not changed.
-- 0.3.53: strip a leading "the" and a trailing "forever" so "The Shapers Terrace Forever"
-- matches GoldInstances "Shaper's Terrace". Also match a GoldInstances short name.
local function instNorm(s)
  if type(s) ~= "string" then return "" end
  s = s:lower():gsub("[^%w]", "")
  s = s:gsub("^the", ""):gsub("forever$", "")
  return s
end
local function instMatches(zoneName, inst)
  local f, n = instNorm(zoneName), instNorm(inst and inst.name)
  if f == "" or n == "" then return false end
  if n == f then return true end
  local sh = instNorm(inst.short)
  if sh ~= "" and sh == f then return true end
  if #f >= 8 and #n >= 8 and (n:find(f, 1, true) or f:find(n, 1, true)) then return true end
  return false
end
local function goldList()
  local list = {}
  if ns.goldInstanceList then
    local far = { year = 9999, month = 12, monthDay = 31 }
    for _, kind in ipairs({ "dungeon", "raid" }) do
      for _, it in ipairs(ns.goldInstanceList(kind, far)) do list[#list + 1] = it end
    end
  end
  return list
end
-- 0.3.54 (Claude review of 0.3.53, finding 1): range and display names only for
-- QuestDB dungeon/raid zones, so an open-world name contained in an instance
-- name (Wetlands in "Excavation Site: Wetlands") cannot pick up that range.
local function instZoneSet()
  local instZones = {}
  for _, key in ipairs({ "dungeons", "raids" }) do
    local arr = data and data[key]
    if type(arr) == "table" then for _, zid in ipairs(arr) do instZones[zid] = true end end
  end
  return instZones
end
function ns.Quest_InstanceRange(z)
  z = tonumber(z)
  if not z or not data or type(data.zones) ~= "table" then return nil end
  if not instRange then
    instRange = {}
    local list = goldList()
    local instZones = instZoneSet()
    for zid, name in pairs(data.zones) do
      local f = instNorm(name)
      if type(zid) == "number" and instZones[zid] and #f >= 6 then
        local lo, hi
        for i = 1, #list do
          if instMatches(name, list[i]) then
            local a, b = tonumber(list[i].lo), tonumber(list[i].hi)
            if a and (not lo or a < lo) then lo = a end
            if b and (not hi or b > hi) then hi = b end
          end
        end
        if lo then instRange[zid] = { lo = lo, hi = hi or lo } end
      end
    end
  end
  return instRange[z]
end

-- Display name for a dungeon or raid zone: unique GoldInstances name when it matches,
-- else the QuestDB zone name if that zone is in dungeons or raids.
local instName
function ns.Quest_InstanceName(z)
  z = tonumber(z)
  if not z or not data or type(data.zones) ~= "table" then return nil end
  if not instName then
    instName = {}
    local list = goldList()
    local instZones = instZoneSet()
    for zid, name in pairs(data.zones) do
      if type(zid) == "number" and instZones[zid] and type(name) == "string" and name ~= "" then
        local exact, contained = {}, {}
        local f = instNorm(name)
        for i = 1, #list do
          local n, sh = instNorm(list[i].name), instNorm(list[i].short)
          if n == f or (sh ~= "" and sh == f) then
            exact[#exact + 1] = list[i].name
          elseif #f >= 8 and #n >= 8 and (n:find(f, 1, true) or f:find(n, 1, true)) then
            contained[#contained + 1] = list[i].name
          end
        end
        if #exact == 1 then
          instName[zid] = exact[1]
        elseif #exact == 0 and #contained == 1 then
          instName[zid] = contained[1]
        else
          instName[zid] = name
        end
      end
    end
  end
  return instName[z]
end

-- Sort level and label text for the list: the quest's own level, or the
-- instance range when the quest sits in an instance below its lowest level.
function ns.Quest_ShownLevel(q)
  local lv = tonumber(q and q.lv) or 0
  local r = q and ns.Quest_InstanceRange(q.z)
  if r and lv < r.lo then
    local text = (r.hi and r.hi ~= r.lo) and (tostring(r.lo) .. "-" .. tostring(r.hi)) or tostring(r.lo)
    return r.lo, text
  end
  return lv, nil
end

-- ---- Types (a quest may have more than one) ----

local function isClass(q)
  if type(q.cl) == "number" and q.cl > 0 then return true end
  return data and data._classSort and data._classSort[q.z] == true
end

local function isProfession(q)
  if type(q.sk) == "table" then return true end
  return data and data._profSort and data._profSort[q.z] == true
end

function ns.Quest_IsAttune(id, unconfirmedOut)
  if not data then return false end
  id = tonumber(id)
  if not id then return false end
  if data._attune and data._attune[id] then
    if unconfirmedOut and data._attuneUnc and data._attuneUnc[id] then
      unconfirmedOut[1] = true
    end
    return true
  end
  return false
end

function ns.Quest_IsAttuneUnconfirmed(id)
  return data and data._attuneUnc and data._attuneUnc[tonumber(id)] == true
end

-- ---- 0.3.35: attunements grouped by raid (Tim, Nov 28 2026 19:04 EST:
-- "organize by raid, like Ony (X) x means how many total in chain then
-- list them below it 1 of x 2 of x"). Membership comes from the Forever
-- QuestDB lists (attuneA / attuneH / attuneUnc); order comes from the
-- QuestDB prerequisites (ps = any one of, pg = all of) inside each set.
-- Which raid a set unlocks is named here from the quests themselves:
-- attuneA/attuneH end in Drakefire Amulet / Blood of the Black Dragon
-- Champion (Onyxia), 7848 "Attunement to the Core" (Molten Core), 7761
-- "Blackhand's Command" (Blackwing Lair), 9121-9123 "The Dread Citadel -
-- Naxxramas". An attune quest not listed below falls into "Other".
ns.QUEST_ATTUNE_RAIDS = {
  { key = "ony_a", raid = "Onyxia", set = "attuneA", faction = "Alliance" },
  { key = "ony_h", raid = "Onyxia", set = "attuneH", faction = "Horde" },
  { key = "mc", raid = "Molten Core", ids = { 7848 } },
  { key = "bwl", raid = "Blackwing Lair", ids = { 7761 } },
  { key = "naxx", raid = "Naxxramas", ids = { 9121, 9122, 9123 } },
}

-- Order ids by prerequisites inside the set. Returns ordered ids, depth
-- per id (1 = first step), and whether the set is one connected chain.
function ns.Quest_AttuneOrder(ids, getQ)
  local inSet = {}
  for i = 1, #ids do inSet[ids[i]] = true end
  local prereq = {}
  for i = 1, #ids do
    local id = ids[i]
    local q = getQ(id)
    local p = {}
    if q then
      for _, f in ipairs({ "ps", "pg" }) do
        local v = q[f]
        if type(v) == "number" then v = { v } end
        if type(v) == "table" then for j = 1, #v do if inSet[v[j]] then p[#p + 1] = v[j] end end end
      end
    end
    prereq[id] = p
  end
  local depth = {}
  local function d(id, guard)
    if depth[id] then return depth[id] end
    if guard > 64 then return 1 end
    local best = 0
    for j = 1, #prereq[id] do
      local v = d(prereq[id][j], guard + 1)
      if v > best then best = v end
    end
    depth[id] = best + 1
    return depth[id]
  end
  for i = 1, #ids do d(ids[i], 0) end
  local out = {}
  for i = 1, #ids do out[i] = ids[i] end
  table.sort(out, function(a, b)
    if depth[a] ~= depth[b] then return depth[a] < depth[b] end
    return a < b
  end)
  local roots = 0
  for i = 1, #ids do if #prereq[ids[i]] == 0 then roots = roots + 1 end end
  return out, depth, roots == 1
end

-- Groups: { key, raid, faction, ids (ordered), step[id], total,
-- anyOrder[id] (shares its step depth with another quest), alternatives
-- (several first steps of the same name: pick one), unconfirmed, linked
-- (prerequisites join every quest into one chain) }.
function ns.Quest_AttuneGroups()
  if attuneCache then return attuneCache end
  local groups = {}
  if not data then return groups end
  local used = {}
  local function getQ(id) return data.q[id] end
  local function build(def, ids)
    local present = {}
    for i = 1, #ids do
      local id = tonumber(ids[i])
      if id and data.q[id] and data._attune and data._attune[id] and not used[id] then
        present[#present + 1] = id
        used[id] = true
      end
    end
    if #present == 0 then return end
    local ordered, depth, linked = ns.Quest_AttuneOrder(present, getQ)
    local g = { key = def.key, raid = def.raid, faction = def.faction, ids = ordered, step = {},
      total = #ordered, anyOrder = {}, unconfirmed = false, linked = linked }
    local perDepth = {}
    for i = 1, #ordered do
      local id = ordered[i]
      g.step[id] = i
      perDepth[depth[id]] = (perDepth[depth[id]] or 0) + 1
      if data._attuneUnc and data._attuneUnc[id] then g.unconfirmed = true end
    end
    for i = 1, #ordered do
      if perDepth[depth[ordered[i]]] > 1 then g.anyOrder[ordered[i]] = true end
    end
    -- Several unlinked quests with one name are choices, not steps.
    if not linked and #ordered > 1 then
      local n1 = data.q[ordered[1]].n
      local same = true
      for i = 2, #ordered do if data.q[ordered[i]].n ~= n1 then same = false end end
      g.alternatives = same
      if same then g.anyOrder = {} end
    end
    groups[#groups + 1] = g
  end
  for i = 1, #ns.QUEST_ATTUNE_RAIDS do
    local def = ns.QUEST_ATTUNE_RAIDS[i]
    local ids = def.ids or (type(data[def.set]) == "table" and data[def.set]) or {}
    build(def, ids)
  end
  local rest = {}
  for id in pairs(data._attune or {}) do if not used[id] then rest[#rest + 1] = id end end
  table.sort(rest)
  if #rest > 0 then build({ key = "other", raid = "Other attunements" }, rest) end
  for i = 1, #groups do groups[i].order = i end
  attuneCache = groups
  return groups
end

function ns.Quest_AttuneGroupOf(id)
  id = tonumber(id)
  local gs = ns.Quest_AttuneGroups()
  for i = 1, #gs do if gs[i].step[id] then return gs[i] end end
  return nil
end

-- "1 of 16" (alternatives too: their header says "pick one").
function ns.Quest_AttuneStepText(g, id)
  if not g or not g.step[id] then return "" end
  local t = tostring(g.step[id]) .. " of " .. tostring(g.total)
  return t
end

function ns.Quest_Types(id, q, tagId)
  q = q or ns.Quest_Get(id)
  local types = {}
  if not q then return types end
  tagId = tagId or ns.Quest_GetTag(id)
  if tagId == ns.QUEST_TAG_ELITE then types.Elite = true end
  if tagId == ns.QUEST_TAG_DUNGEON or (data and data._dungeon and data._dungeon[q.z]) then
    types.Dungeon = true
  end
  if tagId == ns.QUEST_TAG_RAID or tagId == ns.QUEST_TAG_RAID10 or tagId == ns.QUEST_TAG_RAID25
      or (data and data._raid and data._raid[q.z]) then
    types.Raid = true
  end
  if isClass(q) then types.Class = true end
  if isProfession(q) then types.Profession = true end
  if ns.Quest_IsAttune(id) then types.Attune = true end
  if not types.Elite and not types.Dungeon and not types.Raid
      and not types.Class and not types.Profession and not types.Attune then
    types.Normal = true
  end
  return types
end

-- 0.3.41: types per quest are cached with the tag they were built from.
local typeCache = {}
local baseCache = {}
function ns.Quest_ResetTypeCache(ids)
  baseCache = {}
  if type(ids) == "table" then
    for i = 1, #ids do typeCache[ids[i]] = nil end
  else
    typeCache = {}
  end
end

function ns.Quest_HasType(id, q, tagId, chip)
  if not chip or chip == "All" then return true end
  local c = typeCache[id]
  local tk = tagId or false
  if not c or c.tag ~= tk or c.q ~= q then
    c = { tag = tk, q = q, t = ns.Quest_Types(id, q, tagId) }
    typeCache[id] = c
  end
  return c.t[chip] == true
end

function ns.Quest_LevelBand(level)
  local lv = tonumber(level)
  if not lv or lv < 1 then return "No level", 0 end
  if lv >= 61 then return "Level 61+", 61 end
  local lo = math.floor((lv - 1) / 5) * 5 + 1
  return string.format("Level %d–%d", lo, lo + 4), lo
end

-- ---- Completion and log status ----

local completed, onLog = {}, {}
-- 0.3.41: "not completed" / "not in the log" answers from the per-quest
-- client calls are kept until the next Quest_RefreshCompletion (quest
-- events), so a filter toggle makes no per-quest game-API calls.
local notDone, notOnLog = {}, {}
-- Set when the client gave the whole completed list / a full log scan; then
-- those tables are the answer and no per-quest call is made.
local doneAll, logAll = false, false
local gapIds = {}
local gapDirty = true
-- 0.4.1: bumped whenever the completed list is re-read, so cached group counts know they are old.
local doneStamp = 0
-- 0.9.1 (Claude's 0.9.0 review 1, Tim Dec 6 2026 08:40): quests turned in this session. The game sends QUEST_REMOVED
-- right after a turn-in and a QUEST_LOG_UPDATE 0.25 s later, and each one rebuilds `completed` from the server's list,
-- which can still be stale. Quest_RefreshCompletion re-applies this set after the rebuild, and Quest_IsCompleted honors
-- it even when the full list has arrived. An entry is dropped once the server's list contains the quest.
local turnedIn = {}
function ns.Quest_CompletionStamp() return doneStamp end
function ns.Quest_HasCompletedList() return doneAll end

local function safeVal(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local function rebuildOnLog()
  onLog = {}
  notOnLog = {}
  logAll = false
  -- In-log quests. Prefer C_QuestLog; fall back to a short numeric scan.
  if C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
    local okN, n = pcall(C_QuestLog.GetNumQuestLogEntries)
    logAll = okN and tonumber(n) ~= nil and tonumber(n) <= 200
    n = okN and tonumber(n) or 0
    if n > 200 then n = 200 end
    for i = 1, n do
      local ok, info = pcall(C_QuestLog.GetInfo, i)
      if not (ok and type(info) == "table") then logAll = false end
      if ok and type(info) == "table" and not info.isHeader then
        local id = tonumber(safeVal(info.questID or info.questId))
        if id then onLog[id] = true end
      end
    end
  end
end

local function rebuildGapList()
  -- Gap log: completed or in-log IDs missing from the compact DB (IDs only).
  -- Built only when the Quests tab or /pnotes diagnostics asks (0.20.0 C6).
  gapIds = {}
  if ns.Quest_IsLoaded() then
    local function addGap(id)
      if id and not data.q[id] then
        gapIds[#gapIds + 1] = id
      end
    end
    for id in pairs(completed) do addGap(id) end
    for id in pairs(onLog) do addGap(id) end
    table.sort(gapIds)
    if #gapIds > ns.QUEST_GAP_MAX then
      local trimmed = {}
      for i = 1, ns.QUEST_GAP_MAX do trimmed[i] = gapIds[i] end
      gapIds = trimmed
    end
  end
  gapDirty = false
end

local function onLogChanged(prev)
  for id in pairs(prev) do
    if not onLog[id] then return true end
  end
  for id in pairs(onLog) do
    if not prev[id] then return true end
  end
  return false
end

function ns.Quest_RefreshCompletion()
  doneStamp = doneStamp + 1
  completed, onLog = {}, {}
  notDone, notOnLog = {}, {}
  doneAll, logAll = false, false
  -- Prefer C_QuestLog.GetAllCompletedQuestIDs; if it is missing or errors, fall back to
  -- GetQuestsCompleted() (classic table API). An empty table can mean "not sent yet": keep asking
  -- (doneAll stays false). If neither API exists or both error, leave the list unknown so the
  -- Quests tab never treats the counts as a confirmed 0/N.
  local function ingestCompleted(ids)
    if type(ids) ~= "table" then return false end
    local n = 0
    for i = 1, #ids do
      local id = tonumber(safeVal(ids[i]))
      if id then completed[id] = true; n = n + 1 end
    end
    if n == 0 then
      -- GetQuestsCompleted returns a hash keyed by quest ID, not an array.
      for k, v in pairs(ids) do
        if v then
          local id = tonumber(safeVal(k))
          if id then completed[id] = true; n = n + 1 end
        end
      end
    end
    doneAll = n > 0
    return true
  end
  local got = false
  if C_QuestLog and C_QuestLog.GetAllCompletedQuestIDs then
    local ok, ids = pcall(C_QuestLog.GetAllCompletedQuestIDs)
    if ok then got = ingestCompleted(ids) end
  end
  if not got and type(GetQuestsCompleted) == "function" then
    local ok, ids = pcall(GetQuestsCompleted)
    if ok then ingestCompleted(ids) end
  end
  -- 0.9.1: the server's list now has some of this session's turn-ins: drop those; keep the rest done.
  for id in pairs(turnedIn) do
    if completed[id] then turnedIn[id] = nil else completed[id] = true end
  end
  rebuildOnLog()
  gapDirty = true
  return completed, onLog, gapIds
end

-- 0.20.0 C6: QUEST_LOG_UPDATE can change which quests are in the log, not which
-- are completed. Once doneAll is true, rebuild only onLog.
function ns.Quest_RefreshLog()
  local prev = {}
  for id in pairs(onLog) do prev[id] = true end
  rebuildOnLog()
  if onLogChanged(prev) then
    doneStamp = doneStamp + 1
    gapDirty = true
  end
  return onLog
end

-- Test hook.
function ns.Quest_SetCompletionForTest(doneTable, logTable)
  doneStamp = doneStamp + 1
  completed, onLog = {}, {}
  notDone, notOnLog = {}, {}
  doneAll, logAll = false, false
  gapDirty = true
  turnedIn = {} -- 0.9.1: a test replaces the whole state, this session's turn-ins included
  if type(doneTable) == "table" then
    for k, v in pairs(doneTable) do
      if v then completed[tonumber(k) or k] = true end
    end
  end
  if type(logTable) == "table" then
    for k, v in pairs(logTable) do
      if v then onLog[tonumber(k) or k] = true end
    end
  end
end

function ns.Quest_IsCompleted(id)
  id = tonumber(id)
  if not id then return false end
  if completed[id] or turnedIn[id] then return true end -- 0.9.1: a turn-in stays done even when doneAll is true
  if notDone[id] or doneAll then return false end
  if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
    local ok, v = pcall(C_QuestLog.IsQuestFlaggedCompleted, id)
    if ok and v == true then
      completed[id] = true
      return true
    end
  end
  notDone[id] = true
  return false
end

-- 0.9.0: QUEST_TURNED_IN can arrive before GetAllCompletedQuestIDs lists the quest. A one-time quest that was
-- just turned in is done, so the Rep summary and the zone counts update at once (repeatables never are).
function ns.Quest_MarkTurnedIn(id)
  id = tonumber(id)
  if not id then return false end
  local q = data and data.q and data.q[id]
  if q and ns.QG and (ns.QG.IsRepeatable(q) or ns.QG.IsDaily(q)) then return false end
  completed[id] = true
  turnedIn[id] = true -- 0.9.1: re-applied by Quest_RefreshCompletion until the server's list has it
  notDone[id] = nil
  doneStamp = doneStamp + 1
  return true
end

function ns.Quest_IsOnLog(id)
  id = tonumber(id)
  if not id then return false end
  if onLog[id] then return true end
  if notOnLog[id] or logAll then return false end
  if C_QuestLog and C_QuestLog.IsOnQuest then
    local ok, v = pcall(C_QuestLog.IsOnQuest, id)
    if ok and v == true then
      onLog[id] = true
      return true
    end
  end
  notOnLog[id] = true
  return false
end

function ns.Quest_Status(id)
  if ns.Quest_IsCompleted(id) then return "completed" end
  if ns.Quest_IsOnLog(id) then return "inlog" end
  return "remaining"
end

-- 0.4.1: the completed list as the client gave it (nil until the full list arrived; lesson 9).
function ns.Quest_CompletedSet()
  if not doneAll then return nil end
  return completed
end

-- 0.4.1: the Quests tab can show another saved character (alt). Then "done" in the list, the counts, the
-- status filter and Missing rewards come from that character's saved list; the log is unknown for an alt.
local viewSet, viewKey = nil, nil
function ns.Quest_SetView(set, key)
  viewSet = type(set) == "table" and set or nil
  viewKey = viewSet and tostring(key) or nil
end
function ns.Quest_ViewKey() return viewKey end
function ns.Quest_ViewStatus(id)
  if viewSet then return viewSet[tonumber(id)] and "completed" or "remaining" end
  return ns.Quest_Status(id)
end
function ns.Quest_ViewDone(id)
  if viewSet then return viewSet[tonumber(id)] == true end
  return ns.Quest_IsCompleted(id)
end

function ns.Quest_GapIds()
  if gapDirty then rebuildGapList() end
  return gapIds
end

function ns.Quest_GapDirty()
  return gapDirty == true
end

-- ---- Chain walk (prereqs before, follow-ups after) ----


-- 0.3.41 (Tim t6665u, Onyxia attunement video): the chain pane lost every
-- step after the clicked one. Root cause, read in code: the forward walk
-- followed only q.nx (next quest), which the Forever QuestDB never packs
-- (0 of 6,084 quests have it), and q.ch (32 quests). Follow-ups exist only
-- as the later quest's prerequisites (ps = any one of, pg = all of), so a
-- quest never "saw" its follow-ups, and re-picking a step in the chain
-- rebuilt the list from that step. The fix builds a reverse prerequisite
-- index once, walks every ancestor and every follow-up, and the Quests tab
-- keeps the shown chain when a step inside it is clicked.

local function asList(v)
  if type(v) == "number" then return { v } end
  if type(v) == "table" then return v end
  return nil
end

local chParent = {} -- 0.3.41: child quest id -> parent (q.ch links)
-- 0.3.45 (Tim pt6811u): QuestDB now packs q.nx (next quest) where the next quest does not list this one
-- in ps / pg (239 quests, from QuestieDB Forever 1.1.6); nxPrev is its reverse (next id -> earlier ids).
local nxPrev = {}
local function buildChildIndex()
  childIndex = {}
  chParent = {}
  nxPrev = {}
  if not data then return childIndex end
  for qid, q in pairs(data.q) do
    for _, f in ipairs({ "ps", "pg" }) do
      local l = asList(q[f])
      if l then
        for i = 1, #l do
          local p = tonumber(l[i])
          if p then
            local c = childIndex[p]
            if not c then c = {}; childIndex[p] = c end
            c[#c + 1] = qid
          end
        end
      end
    end
    local ch = asList(q.ch)
    if ch then
      for i = 1, #ch do
        local c = childIndex[qid]
        if not c then c = {}; childIndex[qid] = c end
        c[#c + 1] = tonumber(ch[i])
        local cid = tonumber(ch[i])
        if cid and not chParent[cid] then chParent[cid] = qid end
      end
    end
    if type(q.nx) == "number" then
      local c = childIndex[qid]
      if not c then c = {}; childIndex[qid] = c end
      c[#c + 1] = q.nx
      local pv = nxPrev[q.nx]
      if not pv then pv = {}; nxPrev[q.nx] = pv end
      pv[#pv + 1] = qid
    end
  end
  for _, l in pairs(childIndex) do table.sort(l) end
  for _, l in pairs(nxPrev) do table.sort(l) end
  return childIndex
end

function ns.Quest_Children(id)
  if not data then return {} end
  if not childIndex then buildChildIndex() end
  return childIndex[tonumber(id)] or {}
end

-- 0.3.45: the direct earlier steps of a quest: ps (any one of), pg (all of) and quests whose q.nx is it.
-- Returns ids (sorted), all = true when every one is needed (pg).
function ns.Quest_Previous(id)
  id = tonumber(id)
  local q = data and id and data.q[id]
  if not q then return {}, false end
  if not childIndex then buildChildIndex() end
  local out, seen = {}, {}
  local function add(v) v = tonumber(v); if v and v > 0 and not seen[v] and data.q[v] then seen[v] = true; out[#out + 1] = v end end
  local pg, ps = asList(q.pg), asList(q.ps)
  if pg then for i = 1, #pg do add(pg[i]) end end
  if ps then for i = 1, #ps do add(ps[i]) end end
  for _, v in ipairs(nxPrev[id] or {}) do add(v) end
  if chParent[id] then add(chParent[id]) end
  table.sort(out)
  return out, (pg ~= nil and #pg > 1)
end

-- A quest that unlocks more than this many quests is a hub (for example a
-- breadcrumb board); its follow-ups are counted, not listed.
ns.QUEST_CHAIN_HUB = 8
ns.QUEST_CHAIN_CAP = 60

-- Full chain for one quest. opts: { faction=, race=, classId=, showOther= }.
-- Returns { list = { {id=, role="pre"|"this"|"follow", step=, depth=} },
--   total=, attune=group or nil, hubSkipped=n, capped=bool }.
function ns.Quest_FullChain(id, opts)
  id = tonumber(id)
  opts = opts or {}
  local res = { list = {}, total = 0, hubSkipped = 0, capped = false }
  if not id or not ns.Quest_IsLoaded() or not data.q[id] then return res end
  local function keep(qid)
    local q = data.q[qid]
    if not q then return false end
    if not ns.Quest_MatchesPlayer(q, opts) then return false end
    return true
  end
  local set, order = {}, {}
  local function put(qid)
    if set[qid] or #order >= ns.QUEST_CHAIN_CAP then
      if not set[qid] then res.capped = true end
      return false
    end
    set[qid] = true
    order[#order + 1] = qid
    return true
  end
  -- Attunements: the whole raid group, in its own step order.
  local g = ns.Quest_IsAttune(id) and ns.Quest_AttuneGroupOf and ns.Quest_AttuneGroupOf(id) or nil
  if g then
    res.attune = g
    for i = 1, #g.ids do put(g.ids[i]) end
  end
  put(id)
  -- Every ancestor (prerequisites of prerequisites).
  local guard = 0
  local function walkUp(start)
    local stack = { start }
    while #stack > 0 and guard < 4000 do
      guard = guard + 1
      local qid = table.remove(stack)
      local q = data.q[qid]
      if q then
        for _, f in ipairs({ "ps", "pg" }) do
          local l = asList(q[f])
          if l then
            for i = 1, #l do
              local p = tonumber(l[i])
              if p and not set[p] and keep(p) and put(p) then stack[#stack + 1] = p end
            end
          end
        end
        -- 0.3.45: a quest whose q.nx points here is an earlier step too.
        for _, p in ipairs(nxPrev[qid] or {}) do
          if not set[p] and keep(p) and put(p) then stack[#stack + 1] = p end
        end
      end
    end
  end
  if not childIndex then buildChildIndex() end
  walkUp(id)
  -- Every follow-up (quests that list it as a prerequisite, and child quests).
  local queue, qi = { id }, 1
  if g then for i = 1, #g.ids do queue[#queue + 1] = g.ids[i] end end
  while qi <= #queue and qi < 4000 do
    local qid = queue[qi]
    qi = qi + 1
    local kids = ns.Quest_Children(qid)
    local fit = {}
    for i = 1, #kids do if keep(kids[i]) then fit[#fit + 1] = kids[i] end end
    if #fit > ns.QUEST_CHAIN_HUB and qid ~= id then
      res.hubSkipped = res.hubSkipped + #fit
    elseif #fit > ns.QUEST_CHAIN_HUB then
      -- The selected quest itself is a hub: list only follow-ups that need
      -- nothing else, so the pane stays a chain and not a board.
      res.hubSkipped = res.hubSkipped + #fit
    else
      for i = 1, #fit do
        local c = fit[i]
        if not set[c] and put(c) then queue[#queue + 1] = c end
      end
    end
  end
  -- A follow-up that needs several quests (pg = all of) needs them all:
  -- list those side steps and what they need, too (for example The Mithril
  -- Kid, A Good Head On Your Shoulders and The World At Your Feet all lead
  -- to Did You Lose This?).
  for k = 2, #queue do
    local q = data.q[queue[k]]
    local l = q and asList(q.pg)
    if l and set[queue[k]] then
      for i = 1, #l do
        local p = tonumber(l[i])
        if p and not set[p] and keep(p) and put(p) then walkUp(p) end
      end
    end
  end
  -- Order: prerequisite depth inside the set, then id (same rule as the
  -- attunement groups). Child-quest links (q.ch) count as a dependency.
  local deps = {}
  for i = 1, #order do deps[order[i]] = {} end
  for i = 1, #order do
    local qid = order[i]
    local q = data.q[qid]
    for _, f in ipairs({ "ps", "pg" }) do
      local l = asList(q[f])
      if l then for j = 1, #l do local p = tonumber(l[j]); if p and set[p] then deps[qid][#deps[qid] + 1] = p end end end
    end
    local ch = asList(q.ch)
    if ch then for j = 1, #ch do local c = tonumber(ch[j]); if c and set[c] then deps[c][#deps[c] + 1] = qid end end end
    -- 0.3.45: q.nx counts as a dependency of the next quest.
    local nx = tonumber(q.nx)
    if nx and set[nx] and nx ~= qid then deps[nx][#deps[nx] + 1] = qid end
  end
  local depth = {}
  local function d(qid, guard2)
    if depth[qid] then return depth[qid] end
    if guard2 > 80 then return 1 end
    depth[qid] = 1
    local best = 0
    for j = 1, #deps[qid] do
      local v = d(deps[qid][j], guard2 + 1)
      if v > best then best = v end
    end
    depth[qid] = best + 1
    return depth[qid]
  end
  for i = 1, #order do d(order[i], 0) end
  if g then
    -- Keep the attunement's own step order (the list shows "k of N").
    local rest = {}
    for i = 1, #order do if not g.step[order[i]] then rest[#rest + 1] = order[i] end end
    table.sort(rest, function(a, b)
      if depth[a] ~= depth[b] then return depth[a] < depth[b] end
      return a < b
    end)
    order = {}
    for i = 1, #g.ids do order[#order + 1] = g.ids[i] end
    for i = 1, #rest do order[#order + 1] = rest[i] end
  else
    table.sort(order, function(a, b)
      if depth[a] ~= depth[b] then return depth[a] < depth[b] end
      return a < b
    end)
  end
  local myDepth = depth[id] or 1
  local selIdx
  for i = 1, #order do if order[i] == id then selIdx = i end end
  for i = 1, #order do
    local qid = order[i]
    local role
    if qid == id then role = "this"
    elseif (g and i < selIdx) or ((not g) and depth[qid] < myDepth) then role = "pre"
    elseif (not g) and depth[qid] == myDepth then role = "pre"
    else role = "follow" end
    res.list[i] = { id = qid, role = role, step = i, depth = depth[qid] }
  end
  res.total = #order
  res.deps = deps
  return res
end

-- Chain step state for the colors (Tim t6665u): "done" (completed, green),
-- "current" (in the quest log, or the next step you can take, yellow),
-- "upcoming" (gray). deps = prerequisite ids inside the chain.
function ns.Quest_ChainState(qid, deps)
  if ns.Quest_IsCompleted(qid) then return "done" end
  if ns.Quest_IsOnLog(qid) then return "current" end
  local q = data and data.q[qid]
  if not q then return "upcoming" end
  local inChain = {}
  for _, p in ipairs(deps or {}) do inChain[p] = true end
  local pg = asList(q.pg)
  if pg then
    for i = 1, #pg do
      local p = tonumber(pg[i])
      if p and inChain[p] and not ns.Quest_IsCompleted(p) then return "upcoming" end
    end
  end
  local ps = asList(q.ps)
  if ps then
    local any, need = false, false
    for i = 1, #ps do
      local p = tonumber(ps[i])
      if p and inChain[p] then
        need = true
        if ns.Quest_IsCompleted(p) then any = true end
      end
    end
    if need and not any then return "upcoming" end
  end
  -- 0.3.45: a quest whose q.nx points here must be done first.
  for _, p in ipairs(nxPrev[qid] or {}) do
    if inChain[p] and not ns.Quest_IsCompleted(p) then return "upcoming" end
  end
  -- Child-quest links: the parent must be done first.
  for _, p in ipairs(deps or {}) do
    local pq = data.q[p]
    local ch = pq and asList(pq.ch)
    if ch then
      for i = 1, #ch do
        if tonumber(ch[i]) == qid and not ns.Quest_IsCompleted(p) then return "upcoming" end
      end
    end
  end
  return "current"
end

-- 0.3.45 (Tim pt6811u): where a quest sits in its chain, for the quest text: step / total = the same
-- "k of N" the Quest chain pane shows for this quest (one numbering on screen), prev / next = direct
-- earlier / later steps in the shown chain. nil when the quest is in no chain.
function ns.Quest_ChainStep(id, opts, chain)
  id = tonumber(id)
  local r = chain or ns.Quest_FullChain(id, opts)
  if not r or not r.list or #r.list <= 1 then return nil end
  local inSet, me, total = {}, nil, 0
  for _, rec in ipairs(r.list) do
    inSet[rec.id] = true
    if (rec.depth or 0) > total then total = rec.depth end
    if rec.id == id then me = rec end
  end
  if not me then return nil end
  local prev, all = ns.Quest_Previous(id)
  local p2 = {}
  for _, v in ipairs(prev) do if inSet[v] then p2[#p2 + 1] = v end end
  local nxt = {}
  for _, v in ipairs(ns.Quest_Children(id)) do
    if inSet[v] then
      local dup = false
      for _, w in ipairs(nxt) do if w == v then dup = true end end
      if not dup then nxt[#nxt + 1] = v end
    end
  end
  return { step = me.step or 1, total = #r.list, depth = me.depth, maxDepth = total, prev = p2, prevAll = all and #p2 > 1, next = nxt }
end

-- 0.3.45: reputation standing names (requiredMinRep / requiredMaxRep values are points from Neutral 0).
ns.QUEST_REP_STANDINGS = {
  { -42000, "Hated" }, { -6000, "Hostile" }, { -3000, "Unfriendly" }, { 0, "Neutral" },
  { 3000, "Friendly" }, { 9000, "Honored" }, { 21000, "Revered" }, { 42000, "Exalted" },
}
function ns.Quest_StandingOf(v)
  v = tonumber(v) or 0
  local name, base = "Hated", -42000
  for _, row in ipairs(ns.QUEST_REP_STANDINGS) do if v >= row[1] then name, base = row[2], row[1] end end
  return name, v - base
end
local function standingExact(v)
  for _, row in ipairs(ns.QUEST_REP_STANDINGS) do if row[1] == v then return row[2] end end
  return nil
end

-- 0.3.45: the reputation requirement lines of a quest (q.mr minimum, q.xr maximum), e.g.
-- "Requires Neutral with Timbermaw Hold". {} when none.
function ns.Quest_RepLines(q)
  local out = {}
  if type(q) ~= "table" then return out end
  if type(q.mr) == "table" and q.mr[1] then
    local v = tonumber(q.mr[2]) or 0
    local fac = ns.Quest_FactionName(q.mr[1])
    local ex = standingExact(v)
    if ex then out[#out + 1] = "Requires " .. ex .. " with " .. fac
    else
      local nm, into = ns.Quest_StandingOf(v)
      out[#out + 1] = string.format("Requires %s with %s (%d into %s)", nm, fac, into, nm)
    end
  end
  if type(q.xr) == "table" and q.xr[1] then
    local v = tonumber(q.xr[2]) or 0
    local fac = ns.Quest_FactionName(q.xr[1])
    local ex = standingExact(v) or standingExact(v + 1)
    if ex then out[#out + 1] = "Only while below " .. ex .. " with " .. fac
    else
      local nm, into = ns.Quest_StandingOf(v)
      out[#out + 1] = string.format("Only while below %d into %s with %s", into, nm, fac)
    end
  end
  return out
end

-- Kept for older callers and the kit: { {id=, role=} } in chain order.
function ns.Quest_Chain(id, opts)
  local r = ns.Quest_FullChain(id, opts)
  return r.list
end

-- ---- Search / browse grouping ----

local foldCache = setmetatable({}, { __mode = "k" })
local function nameFold(s)
  if ns.SearchNorm then return ns.SearchNorm(s) end
  if type(s) ~= "string" then return "" end
  return string.lower(s)
end
-- 0.3.41: lower-case quest names once per quest record (used by every
-- keystroke filter and every sort comparison).
local function questFold(q)
  local f = foldCache[q]
  if not f then f = nameFold(q.n); foldCache[q] = f end
  return f
end
local zoneTitleCache = {}
local wingFoldCache = {}
function ns.Quest_ResetBrowseCache()
  foldCache = setmetatable({}, { __mode = "k" })
  wingFoldCache = {}
  zoneTitleCache = {}
  baseCache = {}
  if ns.Quest_ResetTypeCache then ns.Quest_ResetTypeCache() end
end

-- Sort key for a group title: ignore a leading "The " (display stays the same).
function ns.Quest_BrowseSortKey(title)
  if ns.SearchQuery then return ns.SearchQuery(title) end
  local s = tostring(title or "")
  local low = string.lower(s)
  if low:sub(1, 4) == "the " then return low:sub(5) end
  return low
end

local function wingFold(id)
  local f = wingFoldCache[id]
  if f ~= nil then return f end
  local wt = ns.Quest_WingSearchText(id)
  f = wt and nameFold(wt) or false
  wingFoldCache[id] = f
  return f
end

local function matchesQuery(id, q, query)
  if not query or query == "" then return true end
  if tonumber(query) then
    local n = tonumber(query)
    if id == n then return true end
    -- prefix on the id
    if tostring(id):sub(1, #query) == query then return true end
    return false
  end
  local qf = questFold(q)
  if (ns.SearchFindNorm and ns.SearchFindNorm(qf, query)) or qf:find(query, 1, true) then return true end
  -- 0.3.47: a wing's name or short name finds its quests ("lbrs", "ubrs", "dm north", "library"); 3+ letters only.
  if #query >= 3 then
    local wt = wingFold(id)
    if wt and ((ns.SearchFindNorm and ns.SearchFindNorm(wt, query)) or wt:find(query, 1, true)) then return true end
  end
  return false
end

local function matchesStatus(id, status)
  if not status or status == "All" then return true end
  local st = ns.Quest_ViewStatus(id)
  if status == "Completed" then return st == "completed" end
  if status == "In log" then return st == "inlog" end
  if status == "Remaining" then return st ~= "completed" end
  return true
end

-- Returns a flat list of rows for the capped scroll list:
-- { kind="zone", title=, key=, open= }, { kind="band", title= },
-- { kind="quest", id=, q=, label=, status= }, { kind="more", title= }
-- and a virtual "Raid attunements" zone first when any attune matches.
-- 0.3.41 (Tim t6675u, t6677u): the list shows chain starters only, in every
-- zone, dungeon, raid and attunement group and in search results; a group's
-- count counts chains (a standalone quest is a chain of one). A quest is a
-- later step when one of its prerequisites (ps / pg, or a q.ch parent) is in
-- the same group for this player, unless that prerequisite is a hub (more
-- than QUEST_CHAIN_HUB follow-ups, for example a breadcrumb board). Clicking
-- a starter shows the whole chain in the chain pane. While searching, a
-- later step that matches is listed under its chain's starter.
local upMemo = setmetatable({}, { __mode = "k" }) -- data.q -> { qid -> ups }
local EMPTY = {}
local function chainLinksUp(qid)
  local memo = upMemo[data.q]
  if not memo then memo = {}; upMemo[data.q] = memo end
  local hit = memo[qid]
  if hit then return hit end
  local q = data.q[qid]
  if not q then return EMPTY end
  local out = {}
  memo[qid] = out
  for _, f in ipairs({ "ps", "pg" }) do
    local l = asList(q[f])
    if l then for i = 1, #l do local p = tonumber(l[i]); if p then out[#out + 1] = p end end end
  end
  if not childIndex then buildChildIndex() end
  if chParent[qid] then out[#out + 1] = chParent[qid] end
  return out
end

local hubMemo = setmetatable({}, { __mode = "k" })
local function isHub(p)
  local memo = hubMemo[data.q]
  if not memo then memo = {}; hubMemo[data.q] = memo end
  local v = memo[p]
  if v == nil then v = #ns.Quest_Children(p) > (ns.QUEST_CHAIN_HUB or 8); memo[p] = v end
  return v
end

-- Base groups for one player/type filter (no search text, no status):
-- key -> { title=, sort=, ids = {}, set = {}, attune = g, root = {}, depth = {} }
-- 0.3.44: open-world zone of the quest giver when the quest itself is filed under a dungeon or raid
-- (q.z in QuestDB.dungeons / raids) and the giver (q.s[7], area id) is not in an instance. nil otherwise.
function ns.Quest_GiverZone(q)
  if type(q) ~= "table" or type(q.s) ~= "table" or not data then return nil end
  local z, gz = q.z, tonumber(q.s[7])
  if not gz or gz <= 0 or gz == z then return nil end
  local inst = (data._dungeon and data._dungeon[z]) or (data._raid and data._raid[z])
  if not inst then return nil end
  if (data._dungeon and data._dungeon[gz]) or (data._raid and data._raid[gz]) then return nil end
  -- an unnamed sub-area (for example Bodley's spot in Blackrock Mountain, area 10074) gets no group
  if ns.Quest_ZoneName(gz, "area") == "Unknown zone" then return nil end
  return gz
end

-- ---- Wings of multi-wing instances (0.3.47, Tim t6838u/t6839u) ----
-- ns.QUEST_WINGS (QuestWings.lua) is the ONE place that says which wing a quest is in. A parent group (Blackrock Spire)
-- lists its wings (Lower / Upper) as sub-groups; a quest no Forever source places in one wing stays directly under the
-- parent, under an "Unknown wing" (or "More than one wing") band.
function ns.Quest_WingZone(zoneId)
  local W = ns.QUEST_WINGS
  return W and W[tonumber(zoneId)] or nil
end
-- zoneId, wing key or nil, state "wing" | "multi" | "unknown"; nil when the quest's instance has no wings.
function ns.Quest_WingOf(id)
  local q = data and data.q and data.q[tonumber(id)]
  local wz = q and q.z and ns.Quest_WingZone(q.z)
  if not wz then return nil end
  local qid = tonumber(id)
  local wk = wz.quests[qid]
  if wk then return q.z, wk, "wing" end
  if wz.multi and wz.multi[qid] then return q.z, nil, "multi" end
  return q.z, nil, "unknown"
end
function ns.Quest_WingKey(zoneId, wingKey) return tostring(zoneId) .. ":" .. tostring(wingKey) end
-- { title = "Lower Blackrock Spire", short = "LBRS" } from GoldInstances (one place for instance names).
function ns.Quest_WingNames(wing)
  local inst = ns.goldInstanceByKey and ns.goldInstanceByKey(wing and wing.inst)
  if not inst then return tostring(wing and wing.key or "?"), nil end
  return inst.name, inst.short
end
-- Text the search matches for a wing quest: both names and the short name ("lbrs", "ubrs", "dm north").
function ns.Quest_WingSearchText(id)
  local z, wk, state = ns.Quest_WingOf(id)
  if not z then return nil end
  if state == "unknown" then return "unknown wing" end
  if state == "multi" then return "more than one wing" end
  for _, w in ipairs(ns.Quest_WingZone(z).wings) do
    if w.key == wk then
      local n, sh = ns.Quest_WingNames(w)
      return (n or "") .. " " .. (sh or "")
    end
  end
end
local WING_BAND = { multi = "More than one wing", unknown = "Unknown wing" }
-- One line for the quest detail: "Wing: Lower Blackrock Spire (LBRS)" / "Wing: Unknown wing (no Forever source names one)".
function ns.Quest_WingLine(id)
  local z, wk, state = ns.Quest_WingOf(id)
  if not z then return nil end
  if state == "unknown" then return "Wing: Unknown wing (no WoW Forever source names one)" end
  if state == "multi" then return "Wing: More than one wing" end
  for _, w in ipairs(ns.Quest_WingZone(z).wings) do
    if w.key == wk then
      local n, sh = ns.Quest_WingNames(w)
      return "Wing: " .. n .. (sh and (" (" .. sh .. ")") or "")
    end
  end
end

-- 0.4.1: raid attribution (QuestProgressLogic.lua), built at run time once the reward data is loaded
-- (lesson 73: computed, never stored). nil until then; the Quests tab then lists no raid groups.
local raidAttr, raidAttrDB, raidAttrQ = nil, nil, nil
ns.QUEST_RAID_WHEN_ALL = { year = 9999, month = 12, monthDay = 31 }
function ns.Quest_RaidAttribution()
  local RW = ns.RW
  if not (ns.Quest_IsLoaded() and ns.QP and RW and RW.IsLoaded and RW.IsLoaded()) then return nil end
  local rdb = RW.DB()
  if raidAttr and raidAttrDB == rdb and raidAttrQ == data then return raidAttr end
  local fr = ns.goldInstanceList and ns.goldInstanceList("raid", ns.QUEST_RAID_WHEN_ALL) or {}
  raidAttr, raidAttrDB, raidAttrQ = ns.QP.BuildRaids(data, rdb, fr), rdb, data
  baseCache = {}
  return raidAttr
end

local function buildBase(popts, chip, A)
  local groups = {}
  local function addTo(key, title, sort, id)
    local G = groups[key]
    if not G then
      G = { key = key, title = title, sort = sort, ids = {}, set = {}, root = {}, depth = {} }
      groups[key] = G
    end
    if not G.set[id] then
      G.ids[#G.ids + 1] = id
      G.set[id] = true
    end
    return G
  end
  -- 0.8.0 (Tim pt7216u, pt7218u): every quest gets ONE group (QuestGroupLogic.lua). Quests the shown
  -- character can't do are no longer dropped: they are listed under their own zone only, in that zone's
  -- "Can't do" group with the reason. G.kind[id] / G.why[id] hold the group and reason per quest.
  local QG = ns.QG
  local function mark(G, id, kind, why)
    G.kind = G.kind or {}
    G.why = G.why or {}
    G.kind[id], G.why[id] = kind, why
    return G
  end
  for id, q in pairs(data.q) do
    local kind, why = "main", nil
    if QG then kind, why = QG.Classify(q, popts, popts.prof, popts.made)
    elseif not ns.Quest_MatchesPlayer(q, popts) then kind = "cant" end
    if kind == "cant" and QG then
      local tagId = ns.Quest_GetTag(id, true)
      if ns.Quest_HasType(id, q, tagId, chip) and not (chip == "Attune" and ns.Quest_IsAttune(id)) then
        local zk = q.z or "none"
        local title = zoneTitleCache[zk]
        if not title then title = ns.Quest_ZoneName(q.z, "area"); zoneTitleCache[zk] = title end
        mark(addTo(tostring(q.z or "none"), title, title, id), id, kind, why)
      end
    elseif kind ~= "nyi" and kind ~= "cant" then
      local tagId = ns.Quest_GetTag(id, true)
      if ns.Quest_HasType(id, q, tagId, chip) then
        if ns.Quest_IsAttune(id) then
          -- 0.3.35: the Attune view lists one header per raid; other views
          -- keep one "Raid attunements" group with raid sub-headers.
          local g = ns.Quest_AttuneGroupOf(id)
          if chip == "Attune" and g then
            local G = mark(addTo("__attune:" .. g.key, g.raid, string.format("0%02d", g.order), id), id, kind, why)
            G.attune = g
          else
            mark(addTo("__attune", "Raid attunements", "0", id), id, kind, why)
          end
        end
        -- Also file under the real zone so browse-by-zone still works,
        -- unless the Attune chip is the only view.
        if chip ~= "Attune" or not ns.Quest_IsAttune(id) then
          local z = q.z
          local zk = z or "none"
          local title = zoneTitleCache[zk]
          if not title then title = ns.Quest_ZoneName(z, "area"); zoneTitleCache[zk] = title end
          mark(addTo(tostring(z or "none"), title, title, id), id, kind, why)
          -- 0.3.44 (Tim 1 Dec 2026, "Doctor Theolen Krastinov, the Butcher"): a dungeon or raid quest whose
          -- giver stands in an open-world zone (Eva Sarkhoff, Western Plaguelands) is ALSO listed under that
          -- zone. The quest is stored once (q.z); this is only a second index entry built at run time.
          -- 0.20.8: while the Dungeon chip is on, dungeon-typed quests stay only in their dungeon group.
          local gz = ns.Quest_GiverZone(q)
          if gz and chip ~= "Dungeon" then
            local gk = tostring(gz)
            local gt = zoneTitleCache[gk]
            if not gt then gt = ns.Quest_ZoneName(gz, "area"); zoneTitleCache[gk] = gt end
            mark(addTo(gk, gt, gt, id), id, kind, why)
          end
          -- 0.4.1: a quest the data ties to exactly one raid is also listed under that raid; a raid quest
          -- the data cannot tie to one raid goes to "Raids not confirmed" (never guessed).
          if A then
            local rk = A.byQuest[id]
            if rk then
              local R, rgk = A.raids[rk], A.groupOf[rk]
              local rt = R.name
              if R.area then
                rt = zoneTitleCache[R.area]
                if not rt then rt = ns.Quest_ZoneName(R.area, "area"); zoneTitleCache[R.area] = rt end
              end
              mark(addTo(rgk, rt, rt, id), id, kind, why).raidKey = rk
            elseif A.unconfirmed[id] then
              mark(addTo(ns.QP.UNCONFIRMED_KEY, ns.QP.UNCONFIRMED_TITLE, "0~", id), id, kind, why).raidUnc = true
            end
          end
        end
      end
    end
  end
  if A then
    for rk in pairs(A.raids) do
      local G = groups[A.groupOf[rk]]
      if G then G.raidKey = rk end
    end
  end
  -- 0.20.8: no two groups share a displayed title. Same baked place merges;
  -- a different baked name (area 133 "New Tinkertown Old" vs 721 "Gnomeregan")
  -- or an unnamed area gets a distinguisher.
  ns.Quest_ResolveDuplicateTitles(groups)
  return groups
end

local function bakedGroupName(key)
  local id = tonumber(key)
  if not id or not data or type(data.zones) ~= "table" then return nil end
  return usableZoneName(data.zones[id])
end

local function mergeGroupInto(keep, G)
  for i = 1, #G.ids do
    local id = G.ids[i]
    if not keep.set[id] then
      keep.ids[#keep.ids + 1] = id
      keep.set[id] = true
    end
    if G.kind then
      keep.kind = keep.kind or {}
      keep.why = keep.why or {}
      keep.kind[id] = G.kind[id]
      if G.why then keep.why[id] = G.why[id] end
    end
  end
end

local function parentZoneName(key)
  local id = tonumber(key)
  if not id or not data then return nil end
  local ui = data.ui and data.ui[id]
  if type(ui) == "number" and data._mapNames then
    return usableZoneName(data._mapNames[ui])
  end
  return nil
end

local function readableDistinguisher(G, title)
  local baked = bakedGroupName(G.key)
  if baked and baked ~= title then return baked end
  local parent = parentZoneName(G.key)
  if parent and parent ~= title then return parent end
  return nil
end

function ns.Quest_ResolveDuplicateTitles(groups)
  if type(groups) ~= "table" then return groups end
  -- Merge every unnamed area into one "Unknown zone" group. Never show a raw id.
  local unknown = {}
  for key, G in pairs(groups) do
    if G and G.title == "Unknown zone" then unknown[#unknown + 1] = G end
  end
  if #unknown > 1 then
    table.sort(unknown, function(a, b) return tostring(a.key) < tostring(b.key) end)
    local keep = unknown[1]
    keep.searchTitle = "Unknown zone"
    keep.searchFold = nameFold("Unknown zone")
    for i = 2, #unknown do
      mergeGroupInto(keep, unknown[i])
      groups[unknown[i].key] = nil
    end
  elseif #unknown == 1 then
    unknown[1].searchTitle = "Unknown zone"
    unknown[1].searchFold = nameFold("Unknown zone")
  end

  local byTitle = {}
  for _, G in pairs(groups) do
    local t = G and G.title
    if type(t) == "string" then
      G.searchTitle = G.searchTitle or t
      G.searchFold = G.searchFold or nameFold(G.searchTitle)
      byTitle[t] = byTitle[t] or {}
      local list = byTitle[t]
      list[#list + 1] = G
    end
  end
  for title, list in pairs(byTitle) do
    if #list > 1 then
      table.sort(list, function(a, b) return tostring(a.key) < tostring(b.key) end)
      local baked0 = bakedGroupName(list[1].key)
      local same = baked0 ~= nil
      if same then
        for i = 2, #list do
          if bakedGroupName(list[i].key) ~= baked0 then same = false; break end
        end
      end
      if same or title == "Unknown zone" then
        local keep = list[1]
        keep.searchTitle = title
        keep.searchFold = nameFold(title)
        for i = 2, #list do
          mergeGroupInto(keep, list[i])
          groups[list[i].key] = nil
        end
      else
        for i = 1, #list do
          local G = list[i]
          G.searchTitle = title
          G.searchFold = nameFold(title)
          local word = readableDistinguisher(G, title)
          if word then
            G.title = title .. " (" .. word .. ")"
          end
          G.sort = G.title
        end
        -- Still colliding and no readable word: merge rather than show a number.
        local still = {}
        for i = 1, #list do
          if groups[list[i].key] then
            local t = list[i].title
            still[t] = still[t] or {}
            still[t][#still[t] + 1] = list[i]
          end
        end
        for _, clash in pairs(still) do
          if #clash > 1 then
            table.sort(clash, function(a, b) return tostring(a.key) < tostring(b.key) end)
            local keep = clash[1]
            for i = 2, #clash do
              mergeGroupInto(keep, clash[i])
              groups[clash[i].key] = nil
            end
          end
        end
      end
    end
  end
  return groups
end

-- First quest of the chain that qid belongs to inside group G, and how many
-- steps up it is. Prerequisites outside the group (or hubs) end the walk.
local function rootOf(G, qid)
  local r = G.root[qid]
  if r then return r, G.depth[qid] end
  local mixed = G.key == "__attune"
  local myG = mixed and ns.Quest_AttuneGroupOf(qid) or nil
  local seen, cur, depth = { [qid] = true }, qid, 0
  while depth < 80 do
    local best
    local ups = chainLinksUp(cur)
    for i = 1, #ups do
      local p = ups[i]
      if G.set[p] and not seen[p] and (not mixed or ns.Quest_AttuneGroupOf(p) == myG) and not isHub(p) then
        if not best or p < best then best = p end
      end
    end
    if not best then break end
    seen[best] = true
    cur = best
    depth = depth + 1
  end
  G.root[qid], G.depth[qid] = cur, depth
  return cur, depth
end
ns._Quest_RootOfForTest = function(G, qid) return rootOf(G, qid) end

function ns.Quest_Browse(opts)
  opts = opts or {}
  local rows = {}
  if not ns.Quest_IsLoaded() then return rows end
  local rawQuery = type(opts.query) == "string" and opts.query or ""
  local query = ""
  if not (ns.SearchIsEmpty and ns.SearchIsEmpty(rawQuery)) then
    query = ns.SearchQuery and ns.SearchQuery(rawQuery) or nameFold(rawQuery)
  end
  -- 0.3.41 (Tim t6674u): no Horde default; an unknown faction filters nothing.
  local faction = opts.faction
  local showOther = opts.showOther == true
  local status = opts.status or "All"
  local chip = opts.chip or "All"
  local openZones = opts.openZones or {}
  local starters = opts.starters == true
  local popts = { faction = faction, race = opts.race, classId = opts.classId, showOther = showOther }
  -- 0.8.0: the Professions setting and the ProfDB made-item index (crafted quest items).
  local prof = opts.prof
  popts.prof = prof
  popts.made = ns.QG and ns.QG.MadeIndex(opts.profdb or ForeverPriceNotes_ProfDB) or nil
  local profKey = "any"
  if prof and prof.mode ~= "any" then
    local sk = {}
    for k, v in pairs(prof.skills or {}) do sk[#sk + 1] = tostring(k) .. "=" .. tostring(v) end
    table.sort(sk)
    profKey = tostring(prof.mode) .. ":" .. tostring(prof.only) .. ":" .. table.concat(sk, ",")
  end

  local A = ns.Quest_RaidAttribution()
  local bkey = table.concat({ tostring(faction), tostring(showOther), tostring(opts.race), tostring(opts.classId), chip,
    tostring(A ~= nil), profKey, tostring(popts.made ~= nil) }, "|")
  -- A few filter combinations are kept, so toggling a chip back is cheap.
  local base = baseCache[bkey]
  if not base then
    base = buildBase(popts, chip, A)
    local n = 0
    for _ in pairs(baseCache) do n = n + 1 end
    if n >= 8 then baseCache = {} end
    baseCache[bkey] = base
  end

  local byZone = {} -- key -> { title, sort, quests = { {id,q,lv,lvText} }, G }
  local function mkRec(id)
    local q = data.q[id]
    local lv, lvText = ns.Quest_ShownLevel(q)
    return { id = id, q = q, lv = lv, lvText = lvText }
  end
  for key, G in pairs(base) do
    local z
    -- 0.20.8: a query that matches the group's displayed title lists every
    -- quest in that group that still passes status (and the other filters
    -- already applied in buildBase), including Repeatable / Daily / Event /
    -- Can't do. Title and id matches still work through matchesQuery.
    local titleFold = G.searchFold or nameFold(G.searchTitle or G.title)
    -- Group titles match only at the start of a word, and only from 3 letters.
    -- Quest names still use substring matching.
    local titleHit = false
    if query ~= "" and #query >= 3 and type(titleFold) == "string" then
      titleHit = (" " .. titleFold):find(" " .. query, 1, true) ~= nil
      if not titleHit then
        local q2 = query:gsub(" ", "")
        if #q2 >= 3 then
          local pos = 1
          while true do
            local s = titleFold:find("%S", pos)
            if not s then break end
            local rest = titleFold:sub(s):gsub(" ", "")
            if rest:sub(1, #q2) == q2 then titleHit = true; break end
            pos = (titleFold:find("%s", s) or #titleFold) + 1
          end
        end
      end
    end
    for i = 1, #G.ids do
      local id = G.ids[i]
      local q = data.q[id]
      if (titleHit or matchesQuery(id, q, query)) and matchesStatus(id, status) then
        if not z then
          z = { title = G.title, sort = G.sort, quests = {}, G = G, baseG = G, attune = G.attune }
          z.sortKey = ns.Quest_BrowseSortKey(G.sort or G.title)
          byZone[key] = z
        end
        z.quests[#z.quests + 1] = mkRec(id)
      end
    end
  end

  -- 0.4.1: WoW Forever raids no quest in the data names (Hyjal Summit, The Barrow Deeps) still get a header.
  if A and query == "" and (chip == "All" or chip == "Raid") then
    for _, rk in ipairs(A.order) do
      local R, gk = A.raids[rk], A.groupOf[rk]
      if R.forever and not base[gk] and not byZone[gk] then
        local G = { key = gk, ids = {}, set = {}, root = {}, depth = {}, raidKey = rk }
        byZone[gk] = { title = R.name, sort = R.name, quests = {}, G = G, baseG = G, emptyRaid = true }
        byZone[gk].sortKey = ns.Quest_BrowseSortKey(R.name)
      end
    end
  end

  local keys = {}
  for k in pairs(byZone) do keys[#keys + 1] = k end
  table.sort(keys, function(a, b)
    local za, zb = byZone[a], byZone[b]
    local sa = za.sortKey or ns.Quest_BrowseSortKey(za.sort or za.title)
    local sb = zb.sortKey or ns.Quest_BrowseSortKey(zb.sort or zb.title)
    if sa ~= sb then return sa < sb end
    return a < b
  end)

  -- 0.3.35: both Onyxia chains shown (other faction on): name the faction.
  local bothOny = byZone["__attune:ony_a"] and byZone["__attune:ony_h"]
  if bothOny then
    byZone["__attune:ony_a"].title = "Onyxia, Alliance"
    byZone["__attune:ony_h"].title = "Onyxia, Horde"
    local oa, oh = byZone["__attune:ony_a"], byZone["__attune:ony_h"]
    oa.sortKey = ns.Quest_BrowseSortKey(oa.sort or oa.title)
    oh.sortKey = ns.Quest_BrowseSortKey(oh.sort or oh.title)
  end

  -- 0.3.44 (Tim, "Doctor Theolen Krastinov, the Butcher" not found): while searching, EVERY group with a
  -- match is open (no cap), so a hit is never hidden in a group that was collapsed before the search.
  -- opts.searchZones[key] == false: the player closed that group during this search.
  local searchZones = opts.searchZones or {}
  local matchSet, nMatch = {}, 0
  local exactId, exactKeys = tonumber(query), {}
  for zk, z in pairs(byZone) do
    for i = 1, #z.quests do
      local id = z.quests[i].id
      if not matchSet[id] then matchSet[id] = true; nMatch = nMatch + 1 end
      if exactId and id == exactId then exactKeys[zk] = true end
    end
  end
  -- 0.3.45 (Claude review 0.3.44 finding 5): open every matching group only for a query of 3+
  -- letters or fewer than ns.QUEST_SEARCH_OPEN_MAX matches. A 1- or 2-letter query that matches
  -- most quests shows the groups closed with their counts (building every row cost up to 36.5 ms).
  -- A group the player opens during that search stays open for that search (searchZones[key] == true).
  local qlen = #(tostring(query):gsub("^%s+", ""):gsub("%s+$", ""))
  local searchOpenAll = query ~= "" and (qlen >= ns.QUEST_SEARCH_OPEN_MIN_LETTERS or nMatch < ns.QUEST_SEARCH_OPEN_MAX)
  local searchShort = query ~= "" and not searchOpenAll
  -- 0.8.0 (Tim pt7216u, pt7218u): split each zone into Main and its Repeatable / Daily / Holiday-Event /
  -- Can't do groups (QuestGroupLogic.lua). Each quest is in one group only. z.quests keeps Main; the others
  -- are z.buckets[kind] = { quests, G }. Group Gs are cached on the base group (one per kind).
  local QG = ns.QG
  local function kindG(G, kind)
    G.kindG = G.kindG or {}
    local sg = G.kindG[kind]
    if not sg then
      sg = { key = G.key .. ":" .. kind, ids = {}, set = {}, root = {}, depth = {}, raidKey = G.raidKey }
      for i = 1, #G.ids do
        local id = G.ids[i]
        if (G.kind[id] or "main") == kind then sg.ids[#sg.ids + 1] = id; sg.set[id] = true end
      end
      G.kindG[kind] = sg
    end
    return sg
  end
  -- The group the zone header counts: Main, plus Needs a crafted item, plus Can't do when QG.COUNT_CANT_DO.
  local function countG(G)
    if G.countG then return G.countG end
    local cg = { key = G.key .. ":count", ids = {}, set = {}, root = {}, depth = {}, raidKey = G.raidKey,
      raidUnc = G.raidUnc } -- 0.8.0: keep the "Raids not confirmed" mark (its hover says no raid is guessed)
    for i = 1, #G.ids do
      local id = G.ids[i]
      if QG.Counts(G.kind[id] or "main") then cg.ids[#cg.ids + 1] = id; cg.set[id] = true end
    end
    G.countG = cg
    return cg
  end
  if QG then
    for key, z in pairs(byZone) do
      local G = z.G
      if G and G.kind and not z.attune and key ~= "__attune" and not z.emptyRaid then
        local main, per = {}, {}
        for i = 1, #z.quests do
          local rec = z.quests[i]
          local k = G.kind[rec.id] or "main"
          if k == "main" then main[#main + 1] = rec
          else
            per[k] = per[k] or {}
            rec.group = k
            if k == "cant" then rec.cant = true; rec.why = G.why[rec.id] end
            if k == "event" or k == "needs" then rec.why = G.why[rec.id] end
            per[k][#per[k] + 1] = rec
          end
        end
        z.quests = main
        z.G = kindG(G, "main")
        z.baseG = countG(G)
        z.mainG = z.G
        z.kindAll = {}
        for _, k in ipairs(QG.ORDER) do
          if k ~= "main" then
            local kg = kindG(G, k)
            if #kg.ids > 0 then z.kindAll[k] = #kg.ids end
            if per[k] then
              local title = QG.TITLE[k]
              if k == "event" then
                local ev = QG.HOLIDAY[tonumber(key) or 0]
                if ev then title = "Holiday / Event: " .. ev end
              end
              z.buckets = z.buckets or {}
              z.buckets[k] = { title = title, sort = z.sort, quests = per[k], G = kg, kind = k }
              for i = 1, #per[k] do if exactId and per[k][i].id == exactId then exactKeys[key .. "#" .. k] = true end end
            end
          end
        end
      end
    end
  end
  -- 0.3.47 (Tim t6838u/t6839u): split a multi-wing instance (QuestWings.lua) into its wings. byZone[parent] then holds
  -- only the quests with no confirmed wing; each wing is its own group "<zone>:<wing>" listed under the parent.
  -- 0.8.0: walk a snapshot of the keys. This loop adds the wing groups to byZone, and adding keys during pairs()
  -- is undefined in Lua: a parent could be visited twice, and the second pass blanked its wing list (a Dire Maul
  -- West quest vanished from a search once the Can't do groups changed the table's layout).
  local wingKeys = {}
  for key in pairs(byZone) do wingKeys[#wingKeys + 1] = key end
  table.sort(wingKeys)
  for _, key in ipairs(wingKeys) do
    local z = byZone[key]
    local wz = (not z.attune) and ns.Quest_WingZone(tonumber(key))
    if wz and z.G then
      local all, loose, per = z.quests, {}, {}
      for i = 1, #all do
        local rec = all[i]
        local wk = tostring(rec.q and rec.q.z or "") == key and wz.quests[rec.id] or nil
        if wk then
          per[wk] = per[wk] or {}
          per[wk][#per[wk] + 1] = rec
        else
          rec.wcat = (wz.multi and wz.multi[rec.id]) and 1 or 2
          loose[#loose + 1] = rec
        end
      end
      local G = z.G
      G.subs = G.subs or {}
      local list = {}
      for _, w in ipairs(wz.wings) do
        if per[w.key] then
          local sg = G.subs[w.key]
          if not sg then
            sg = { key = ns.Quest_WingKey(key, w.key), ids = {}, set = {}, root = {}, depth = {} }
            for i = 1, #G.ids do
              local id = G.ids[i]
              if wz.quests[id] == w.key and tostring(data.q[id] and data.q[id].z or "") == key then sg.ids[#sg.ids + 1] = id; sg.set[id] = true end
            end
            G.subs[w.key] = sg
          end
          local name, short = ns.Quest_WingNames(w)
          local wk2 = ns.Quest_WingKey(key, w.key)
          local wzr = { title = name, right = short, sort = z.sort, quests = per[w.key], G = sg, wing = w.key, parentKey = key }
          byZone[wk2] = wzr
          list[#list + 1] = { key = wk2, z = wzr }
          for i = 1, #per[w.key] do if exactId and per[w.key][i].id == exactId then exactKeys[wk2] = true end end
        end
      end
      local lg = G.subs.__loose
      if not lg then
        lg = { key = key .. ":loose", ids = {}, set = {}, root = {}, depth = {} }
        for i = 1, #G.ids do
          local id = G.ids[i]
          if not (wz.quests[id] and tostring(data.q[id] and data.q[id].z or "") == key) then lg.ids[#lg.ids + 1] = id; lg.set[id] = true end
        end
        G.subs.__loose = lg
      end
      z.quests, z.G, z.chains = loose, lg, nil
      z.wingList = list
    end
  end
  -- 0.3.47 (Tim t6840u): no group is opened for the player. 0.3.46 and older opened the first group
  -- alphabetically when none was open, which was Ahn'Qiraj (zone 3428) every time the tab opened.
  local function groupTitle(g)
    if g.key == "ony_a" and bothOny then return "Onyxia, Alliance" end
    if g.key == "ony_h" and bothOny then return "Onyxia, Horde" end
    return g.raid
  end
  local function groupRight(g)
    local t = g.alternatives and "pick one" or g.faction
    if g.unconfirmed then t = t and (t .. ", UNCONFIRMED") or "UNCONFIRMED" end
    return t
  end

  -- Chains in one group: { { rep = rec, subs = {rec}, root = id } }.
  local function chainsOf(z)
    if z.chains then return z.chains end
    local out, byRoot = {}, {}
    if not starters then
      for i = 1, #z.quests do out[i] = { rep = z.quests[i], subs = {}, root = z.quests[i].id } end
      z.chains = out
      return out
    end
    for i = 1, #z.quests do
      local rec = z.quests[i]
      local r, d = rootOf(z.G, rec.id)
      rec.depth = d
      local c = byRoot[r]
      if not c then c = { root = r, hits = {} }; byRoot[r] = c; out[#out + 1] = c end
      c.hits[#c.hits + 1] = rec
    end
    for i = 1, #out do
      local c = out[i]
      table.sort(c.hits, function(a, b)
        if a.depth ~= b.depth then return a.depth < b.depth end
        return a.id < b.id
      end)
      local rootHit = c.hits[1].id == c.root and c.hits[1] or nil
      if query ~= "" then
        -- Search: list matching steps only. A chain starter that does not
        -- match the query is not added just because a later step matched.
        if rootHit then
          c.rep = rootHit
          c.rep.depth = 0
          c.subs = {}
          for j = 1, #c.hits do if c.hits[j].id ~= c.root then c.subs[#c.subs + 1] = c.hits[j] end end
        else
          c.rep = c.hits[1]
          c.subs = {}
          for j = 2, #c.hits do c.subs[#c.subs + 1] = c.hits[j] end
        end
      else
        -- The starter, or (status filter) the first step that is left.
        c.rep = c.hits[1]
        c.subs = {}
      end
    end
    z.chains = out
    return out
  end

  local function listedQuestCount(zz)
    local n = 0
    local chains = chainsOf(zz)
    for i = 1, #chains do n = n + 1 + #chains[i].subs end
    return n
  end
  local function groupCount(zz)
    if query ~= "" then return listedQuestCount(zz) end
    return starters and #chainsOf(zz) or #zz.quests
  end
  -- 0.4.1 (Tim pt7080u): done / total of EVERY quest in the group (not the search or status matches, not
  -- chains). Cached on the base group until the completed list or the character changes.
  local doneFn = opts.doneFn or ns.Quest_ViewDone
  local pkey = tostring(opts.doneKey or viewKey or "me") .. "#" .. tostring(doneStamp)
  local function progress(G)
    if not (G and ns.QP) then return nil, nil end -- a harness or broken install without QuestProgressLogic.lua: no counts
    if G.progKey ~= pkey then
      G.progDone, G.progTotal = ns.QP.Progress(G.ids, doneFn)
      G.progKey = pkey
    end
    return G.progDone, G.progTotal
  end
  local function raidInfo(G)
    if not (A and G) then return nil end
    if G.raidUnc then return { unconfirmed = true } end
    local R = G.raidKey and A.raids[G.raidKey]
    if not R then return nil end
    return { name = R.name, forever = R.forever, key = G.raidKey }
  end
  local function emitGroup(z, key, isAttuneKey)
    local chains = chainsOf(z)
    -- 0.3.41: only open groups are sorted (closed ones show a count).
    if isAttuneKey then
      -- Chain order (raid, then step), never level.
      table.sort(chains, function(ca, cb)
        local a, b = ca.rep, cb.rep
        local ga, gb = ns.Quest_AttuneGroupOf(a.id), ns.Quest_AttuneGroupOf(b.id)
        local oa, ob = ga and ga.order or 99, gb and gb.order or 99
        if oa ~= ob then return oa < ob end
        local sa, sb = ga and ga.step[a.id] or 0, gb and gb.step[b.id] or 0
        if sa ~= sb then return sa < sb end
        return a.id < b.id
      end)
    else
      table.sort(chains, function(ca, cb)
        local a, b = ca.rep, cb.rep
        if (a.wcat or 0) ~= (b.wcat or 0) then return (a.wcat or 0) < (b.wcat or 0) end -- 0.3.47: wing bands first
        if a.lv ~= b.lv then return a.lv < b.lv end
        local na, nb = questFold(a.q), questFold(b.q)
        if na ~= nb then return na < nb end
        return a.id < b.id
      end)
    end
    local lastBand = nil
    local function emit(rec, sub, chainSize)
      local g = isAttuneKey and ns.Quest_AttuneGroupOf(rec.id) or nil
      if not sub and g and key == "__attune" then
        -- Raid sub-header inside the one-group view.
        local band = groupTitle(g) .. "  (" .. tostring(g.total) .. ")"
        if band ~= lastBand then
          rows[#rows + 1] = { kind = "band", title = band }
          lastBand = band
        end
      elseif not sub and not g then
        local band = rec.wcat and (rec.wcat == 1 and WING_BAND.multi or WING_BAND.unknown) or ns.Quest_LevelBand(rec.lv)
        if band ~= lastBand then
          rows[#rows + 1] = { kind = "band", title = band }
          lastBand = band
        end
      end
      local tagId = ns.Quest_GetTag(rec.id)
      local label = ns.Quest_LevelLabel(rec.lv, tagId, rec.lvText)
      if g then label = ns.Quest_AttuneStepText(g, rec.id) .. "  " .. label end
      if not g and rec.q and tostring(rec.q.z or "none") ~= key and not sub then
        -- 0.3.44: listed under the giver's zone; say where the quest is done.
        label = label .. "  (" .. ns.Quest_ZoneName(rec.q.z, "area") .. ")"
      end
      if sub then label = "   - " .. label end
      rows[#rows + 1] = {
        kind = "quest",
        id = rec.id,
        q = rec.q,
        label = label,
        sub = sub or nil,
        chainSize = chainSize,
        step = g and g.step[rec.id] or nil,
        stepTotal = g and g.total or nil,
        note = g and ((g.alternatives and "pick one") or (g.anyOrder[rec.id] and "any order")) or nil,
        status = ns.Quest_ViewStatus(rec.id),
        attuneUnc = ns.Quest_IsAttuneUnconfirmed(rec.id) or nil,
        isAttune = data._attune and data._attune[rec.id] or nil,
        cant = rec.cant or nil, -- 0.8.0: Can't do (shown dimmed with the reason)
        why = rec.why or nil,
        group = rec.group or nil,
      }
      if rec.cant and rec.why then rows[#rows].note = rec.why end
      if rec.group == "needs" and rec.why then rows[#rows].note = rec.why end
      if rec.group == "event" and rec.why and not (ns.QG and ns.QG.HOLIDAY[tonumber(key) or 0]) then rows[#rows].note = rec.why end
    end
    for ci = 1, #chains do
      local c = chains[ci]
      emit(c.rep, false, nil)
      for j = 1, #c.subs do emit(c.subs[j], true, nil) end
    end
  end

  for i = 1, #keys do
    local key = keys[i]
    local z = byZone[key]
    local isAttuneKey = key == "__attune" or z.attune ~= nil
    local isOpen = openZones[key] == true
    if searchOpenAll then isOpen = searchZones[key] ~= false end
    -- A short quest ID ("5", "92") still opens the group that holds that exact quest.
    if searchShort then isOpen = searchZones[key] == true or (searchZones[key] == nil and exactKeys[key] == true) end
    -- 0.3.35: in the Attune view each raid header starts open; a header the
    -- player closed stays closed (openZones[key] == false).
    if z.attune and openZones[key] == nil then isOpen = true end
    local right, count = nil, #z.quests
    if key == "__attune" then right = "by raid" end
    if z.attune then right = groupRight(z.attune); count = z.attune.total end
    if starters then count = #chainsOf(z) end
    -- 0.20.8: while searching, the header counts every quest row listed under the group.
    if query ~= "" then count = groupCount(z) end
    -- 0.3.47: wings of a multi-wing instance. The count is every quest of the instance (wings + those with no wing).
    local wingList = z.wingList
    if wingList then
      count = groupCount(z)
      for w = 1, #wingList do
        -- While searching, a closed wing still counts in the parent, like a closed group.
        count = count + groupCount(wingList[w].z)
      end
    end
    -- 0.8.0: add any other group that counts in the zone total (Can't do only when QG.COUNT_CANT_DO;
    -- "Needs a crafted item" counts like Main, Tim 18:58 EST).
    -- 0.20.8: while searching, Can't do rows are listed too, so they count in the header.
    local buckets = z.buckets
    if buckets and QG then
      for _, k in ipairs(QG.ORDER) do
        if k ~= "main" and buckets[k] and (query ~= "" or QG.Counts(k)) then
          count = count + groupCount(buckets[k])
        end
      end
    end
    local bG = z.baseG or z.G
    local pd, pt = progress(bG)
    local mG = z.mainG or bG
    -- 0.20.8: while searching, the header shows the listed quest count, not done/total.
    if query ~= "" then pd, pt = nil, nil end
    rows[#rows + 1] = { kind = "zone", key = key, title = z.title, open = isOpen, count = count, right = right,
      attune = z.attune and true or nil, unconfirmed = z.attune and z.attune.unconfirmed or nil,
      done = pd, total = pt, gids = mG and mG.ids, raid = raidInfo(bG), emptyRaid = z.emptyRaid or nil,
      groups = z.kindAll }
    -- 0.8.0 (mockup 084): a closed zone with other groups shows one line under it, e.g. "Repeatable 4  ·  Can't do 2".
    if not isOpen and z.kindAll and next(z.kindAll) and QG then
      local parts = {}
      for _, k in ipairs(QG.ORDER) do
        if z.kindAll[k] then parts[#parts + 1] = QG.TITLE[k] .. " " .. tostring(z.kindAll[k]) end
      end
      rows[#rows + 1] = { kind = "gsum", key = key, title = table.concat(parts, "  ·  "), groups = z.kindAll }
    end
    if isOpen then
      -- 0.4.1 (Tim pt7080u, "gear/rewards im missing out on"): one row that opens the group's missing rewards.
      -- 0.8.0: Missing rewards reads the counted quests (Main and Needs a crafted item), never Can't do.
      local md, mt = pd, pt
      if mG ~= bG then md, mt = progress(mG) end
      if query == "" and mt and md and mt > md then
        rows[#rows + 1] = { kind = "missing", key = key, title = z.title, gids = mG.ids, done = md, total = mt }
      end
      if z.emptyRaid then
        rows[#rows + 1] = { kind = "band", title = "No quest in the quest data names this raid yet" }
      end
      if wingList then
        for w = 1, #wingList do
          local wkey, wz = wingList[w].key, wingList[w].z
          local wOpen = openZones[wkey] == true
          if searchOpenAll then wOpen = searchZones[wkey] ~= false end
          if searchShort then wOpen = searchZones[wkey] == true or (searchZones[wkey] == nil and exactKeys[wkey] == true) end
          local wd, wt = progress(wz.G)
          if query ~= "" then wd, wt = nil, nil end
          rows[#rows + 1] = { kind = "zone", key = wkey, title = wz.title, open = wOpen, count = groupCount(wz), right = wz.right, sub = true,
            done = wd, total = wt, gids = wz.G and wz.G.ids }
          if wOpen then emitGroup(wz, key, false) end
        end
      end
      emitGroup(z, key, isAttuneKey)
      -- 0.8.0: the zone's other groups, each collapsible with its own count, in the placement order.
      if buckets and QG then
        for _, k in ipairs(QG.ORDER) do
          local bz = buckets[k]
          if bz then
            local bkey2 = key .. "#" .. k
            local bOpen = openZones[bkey2] == true
            if searchOpenAll then bOpen = searchZones[bkey2] ~= false end
            if searchShort then bOpen = searchZones[bkey2] == true or (searchZones[bkey2] == nil and exactKeys[bkey2] == true) end
            local bd, bt = progress(bz.G)
            -- Lua: `Counts(k) and nil or "..."` is always the tag, because `x and nil` is nil.
            local note
            if not QG.Counts(k) then note = "not in the total" end
            local bc = groupCount(bz)
            -- 0.8.0 (Tim 11:50 EST): "Can't do (5)": its quest count only, no done / total, no tag.
            if k == "cant" then bd, bt, note, bc = nil, nil, nil, #bz.quests end
            if query ~= "" then bd, bt = nil, nil end
            rows[#rows + 1] = { kind = "zone", key = bkey2, title = bz.title, open = bOpen, count = bc, right = note,
              sub = true, group = k, done = bd, total = bt, gids = bz.G.ids, cant = (k == "cant") or nil }
            if bOpen then emitGroup(bz, key, false) end
          end
        end
      end
    end
  end
  rows.searchShort = searchShort or nil -- 0.3.45: groups shown closed (short query, many matches)
  rows.matchCount = nMatch -- unique matching quests; Quests (N) never undercounts this
  local listed = 0
  for i = 1, #rows do
    if rows[i].kind == "quest" and rows[i].id then listed = listed + 1 end
  end
  rows.listedCount = listed
  return rows
end

-- ---- Linked quests on a note tab (additive SavedVariables) ----

function ns.normalizeLinkedQuests(v)
  if type(v) ~= "table" then return nil end
  local out, seen = {}, {}
  for i = 1, #v do
    local id = tonumber(v[i])
    if id and id > 0 and id == math.floor(id) and not seen[id] then
      seen[id] = true
      out[#out + 1] = id
      if #out >= ns.QUEST_LINKED_MAX then break end
    end
  end
  if #out == 0 then return nil end
  return out
end

function ns.Quest_LinkedIds(db, tabId)
  local tab = ns.getTab(db, tabId)
  if not tab then return {} end
  return ns.normalizeLinkedQuests(tab.linkedQuests) or {}
end

function ns.Quest_LinkToNote(db, tabId, questId)
  questId = tonumber(questId)
  if not questId then return nil, "That quest was not found." end
  local tab = ns.getTab(db, tabId)
  if not tab then return nil, "That tab was not found." end
  -- Never touch tab.text.
  local cur = ns.normalizeLinkedQuests(tab.linkedQuests) or {}
  for i = 1, #cur do
    if cur[i] == questId then
      tab.linkedQuests = cur
      return tab
    end
  end
  if #cur >= ns.QUEST_LINKED_MAX then
    return nil, "This note already tracks the maximum number of quests (40)."
  end
  cur[#cur + 1] = questId
  tab.linkedQuests = cur
  return tab
end

function ns.Quest_UnlinkFromNote(db, tabId, questId)
  questId = tonumber(questId)
  local tab = ns.getTab(db, tabId)
  if not tab then return nil, "That tab was not found." end
  local cur = ns.normalizeLinkedQuests(tab.linkedQuests) or {}
  local out = {}
  for i = 1, #cur do
    if cur[i] ~= questId then out[#out + 1] = cur[i] end
  end
  if #out == 0 then
    tab.linkedQuests = nil
  else
    tab.linkedQuests = out
  end
  return tab
end

-- Live objectives: { {text=, finished=, fulfilled=, required=} } or nil if unavailable.
function ns.Quest_LiveObjectives(id)
  id = tonumber(id)
  if not id or not C_QuestLog or not C_QuestLog.GetQuestObjectives then return nil end
  local ok, objs = pcall(C_QuestLog.GetQuestObjectives, id)
  if not ok or type(objs) ~= "table" or #objs == 0 then return nil end
  local out = {}
  for i = 1, #objs do
    local o = objs[i]
    if type(o) == "table" then
      local text = safeVal(o.text)
      local otype = safeVal(o.type)
      out[#out + 1] = {
        text = type(text) == "string" and text or nil,
        finished = o.finished == true,
        fulfilled = tonumber(o.numFulfilled),
        required = tonumber(o.numRequired),
        -- 0.4.0: kept so an item line can be matched to QuestDB by name.
        -- QuestObjectiveInfo has no item number on Forever.
        type = type(otype) == "string" and otype or nil,
      }
    end
  end
  if #out == 0 then return nil end
  return out
end

function ns.Quest_StaticObjectives(q)
  local out = {}
  if type(q) ~= "table" then return out end
  if type(q.o) == "table" then
    for i = 1, #q.o do
      local row = q.o[i]
      if type(row) == "table" then
        local typ, oid, name, cnt = row[1], row[2], row[3], row[4]
        -- 0.3.33: names only, never "ID n" (Tim t6476u). Items fall back to
        -- the client's item name; anything else to a plain kind word.
        local label = type(name) == "string" and name ~= "" and name or nil
        if not label and typ == "i" and ns.lookupItemName then
          label = ns.lookupItemName(oid)
          if not label and ns.requestItemName then ns.requestItemName(oid) end
        end
        if not label then
          label = (typ == "c" and "Unnamed creature") or (typ == "i" and "Unnamed item")
            or (typ == "o" and "Unnamed object") or "Objective"
        end
        if typ == "i" then
          label = label .. " (item)"
        end
        local entry = { text = label, required = tonumber(cnt) }
        -- 0.4.0: pass the QuestDB item number through so the detail pane
        -- can make the line a real item link (Tim t7076u). Never invented:
        -- only a positive number taken straight from the data row.
        local iid = tonumber(oid)
        if typ == "i" and iid and iid > 0 and iid == math.floor(iid) then
          entry.itemId = iid
          entry.itemName = type(name) == "string" and name ~= "" and name or nil
        end
        out[#out + 1] = entry
      end
    end
  end
  if #out == 0 and q.ot then
    if type(q.ot) == "string" then
      out[1] = { text = q.ot }
    elseif type(q.ot) == "table" then
      for i = 1, #q.ot do
        if type(q.ot[i]) == "string" then
          out[#out + 1] = { text = q.ot[i] }
        end
      end
    end
  end
  return out
end

-- 0.4.0: live quest-log objective lines carry no item number on Forever
-- (QuestObjectiveInfo: text, type, finished, numFulfilled, numRequired), so
-- an item line gets the number only when its name matches exactly one
-- QuestDB item row of the same quest. Each static row is used once.
local function foldName(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  s = s:lower():gsub("%s+", " "):gsub("^ ", ""):gsub(" $", "")
  if s == "" then return nil end
  return s
end
local function liveItemName(text)
  if type(text) ~= "string" then return nil end
  local s = text
  -- "Name: 3/8", "Name 3/8", "3/8 Name", "Name (Complete)"
  s = s:gsub("%s*%(%s*[Cc]omplete%s*%)%s*$", "")
  s = s:gsub("%s*:?%s*%d+%s*/%s*%d+%s*$", "")
  s = s:gsub("^%s*%d+%s*/%s*%d+%s*", "")
  s = s:gsub("%s*:%s*$", "")
  return foldName(s)
end
ns.Quest_LiveItemName = liveItemName

function ns.Quest_MatchLiveItems(live, static)
  if type(live) ~= "table" or type(static) ~= "table" then return live end
  local byName, dup = {}, {}
  for i = 1, #static do
    local s = static[i]
    if type(s) == "table" and s.itemId then
      local key = foldName(s.itemName or (type(s.text) == "string" and s.text:gsub("%s*%(item%)$", "")) or nil)
      if key then
        if byName[key] and byName[key] ~= s.itemId then dup[key] = true end
        byName[key] = s.itemId
      end
    end
  end
  local used = {}
  for i = 1, #live do
    local o = live[i]
    if type(o) == "table" and not o.itemId and (o.type == nil or o.type == "item") then
      local key = liveItemName(o.text)
      if key and byName[key] and not dup[key] and not used[key] then
        o.itemId = byName[key]
        used[key] = true
      end
    end
  end
  return live
end

local _ = addonName
