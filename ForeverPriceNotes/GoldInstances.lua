-- ForeverPriceNotes GoldInstances.lua (0.3.7): Forever dungeon and raid
-- lists for the gold-session save picker, plus name formatting.
-- Sources (Wowhead /forever pages and Forever guides only):
--   https://www.wowhead.com/forever/guide/dungeons-overview-locations-details
--     (Serenal, updated Nov 15 2026)
--   https://www.wowhead.com/forever/news/explore-the-new-dungeons-of-world-of-warcraft-forever-383506
--   https://www.wowhead.com/forever/guide/raids-overview-hub-dates-locations
--     (Serenal, updated Nov 19 2026)
-- Short names are either named in those Forever guides or are standard
-- in-game usage (Tim, Nov 23 2026). New Forever dungeons have no short
-- name unless a Forever source used one. Scarlet Enclave is never listed.
local _, ns = ...

ns.GOLD_ACTIVITIES = { "Dungeon", "Raid", "Run", "Farming", "Questing", "Gathering", "Other" }
ns.GOLD_QUICK_PICKS = ns.GOLD_ACTIVITIES
ns.GOLD_RAIDS_OPEN = { year = 2026, month = 12, monthDay = 9 }

-- lo = lower level (sort key), hi = upper level (display only).
-- kind = "dungeon" | "raid". neo = Forever-only (Wowhead Type: New).
-- short = optional common short name.
local INSTANCES = {
  -- Dungeons, from the Wowhead Forever overview table, with Dire Maul and
  -- Stratholme split into the wings that same page names.
  { key = "hall_of_thanes", name = "Hall of Thanes", lo = 13, hi = 18, kind = "dungeon", neo = true },
  { key = "ragefire_chasm", name = "Ragefire Chasm", short = "RFC", lo = 13, hi = 18, kind = "dungeon" },
  { key = "ruins_of_lordaeron", name = "Ruins of Lordaeron", lo = 15, hi = 20, kind = "dungeon", neo = true },
  { key = "wailing_caverns", name = "Wailing Caverns", short = "WC", lo = 15, hi = 25, kind = "dungeon" },
  { key = "the_deadmines", name = "The Deadmines", short = "DM", lo = 18, hi = 23, kind = "dungeon" },
  { key = "shadowfang_keep", name = "Shadowfang Keep", short = "SFK", lo = 22, hi = 30, kind = "dungeon" },
  { key = "the_stockade", name = "The Stockade", short = "Stocks", lo = 22, hi = 30, kind = "dungeon" },
  { key = "excavation_site", name = "Excavation Site: Wetlands", lo = 24, hi = 29, kind = "dungeon", neo = true },
  { key = "blackfathom_deeps", name = "Blackfathom Deeps", short = "BFD", lo = 24, hi = 32, kind = "dungeon" },
  { key = "city_of_dalaran", name = "City of Dalaran", lo = 28, hi = 33, kind = "dungeon", neo = true },
  { key = "sm_graveyard", name = "Scarlet Monastery: Graveyard", short = "SM GY", lo = 28, hi = 38, kind = "dungeon" },
  { key = "gnomeregan", name = "Gnomeregan", short = "Gnomer", lo = 29, hi = 38, kind = "dungeon" },
  { key = "sm_library", name = "Scarlet Monastery: Library", short = "SM Lib", lo = 29, hi = 39, kind = "dungeon" },
  { key = "razorfen_kraul", name = "Razorfen Kraul", short = "RFK", lo = 30, hi = 40, kind = "dungeon" },
  { key = "sm_armory", name = "Scarlet Monastery: Armory", short = "SM Arm", lo = 32, hi = 42, kind = "dungeon" },
  { key = "the_drowned_city", name = "The Drowned City", lo = 35, hi = 40, kind = "dungeon", neo = true },
  { key = "sm_cathedral", name = "Scarlet Monastery: Cathedral", short = "SM Cath", lo = 35, hi = 45, kind = "dungeon" },
  { key = "kroldok", name = "Krol'dok Stronghold", lo = 40, hi = 45, kind = "dungeon", neo = true },
  { key = "razorfen_downs", name = "Razorfen Downs", short = "RFD", lo = 40, hi = 50, kind = "dungeon" },
  { key = "uldaman", name = "Uldaman", short = "Ulda", lo = 42, hi = 52, kind = "dungeon" },
  { key = "zulfarrak", name = "Zul'Farrak", short = "ZF", lo = 44, hi = 54, kind = "dungeon" },
  { key = "mara_wicked", name = "Maraudon: Wicked Grotto", short = "Mara Purple", lo = 45, hi = 53, kind = "dungeon" },
  { key = "mara_foulspore", name = "Maraudon: Foulspore Cavern", short = "Mara Orange", lo = 45, hi = 53, kind = "dungeon" },
  { key = "alcaz_prison", name = "Alcaz Prison", lo = 48, hi = 53, kind = "dungeon", neo = true },
  { key = "mara_earthsong", name = "Maraudon: Earth Song Falls", short = "Mara Inner", lo = 48, hi = 57, kind = "dungeon" },
  { key = "sunken_temple", name = "Temple of Atal'Hakkar", short = "Sunken Temple", lo = 50, hi = 60, kind = "dungeon" },
  { key = "blackrock_depths", name = "Blackrock Depths", short = "BRD", lo = 52, hi = 60, kind = "dungeon" },
  { key = "blackmaw_hold", name = "Blackmaw Hold", lo = 55, hi = 60, kind = "dungeon", neo = true },
  { key = "lbrs", name = "Lower Blackrock Spire", short = "LBRS", lo = 55, hi = 60, kind = "dungeon" },
  { key = "shapers_terrace", name = "Shaper's Terrace", lo = 58, hi = 60, kind = "dungeon", neo = true },
  { key = "ubrs", name = "Upper Blackrock Spire", short = "UBRS", lo = 58, hi = 60, kind = "dungeon" },
  { key = "dm_east", name = "Dire Maul: East", short = "DM East", lo = 58, hi = 60, kind = "dungeon" },
  { key = "dm_west", name = "Dire Maul: West", short = "DM West", lo = 58, hi = 60, kind = "dungeon" },
  { key = "dm_north", name = "Dire Maul: North", short = "DM North", lo = 58, hi = 60, kind = "dungeon" },
  { key = "scholomance", name = "Scholomance", short = "Scholo", lo = 58, hi = 60, kind = "dungeon" },
  { key = "strat_live", name = "Stratholme: Living Side", short = "Strat Live", lo = 58, hi = 60, kind = "dungeon" },
  { key = "strat_undead", name = "Stratholme: Undead Side", short = "Strat UD", lo = 58, hi = 60, kind = "dungeon" },
  -- Raids (hidden until realm/server date >= Dec 9, 2026). Scarlet Enclave
  -- is confirmed for Forever with no date, so it is not in this table.
  { key = "barrow_deeps", name = "Barrow Deeps", lo = 60, hi = 60, kind = "raid", size = "10-player" },
  { key = "hyjal_summit", name = "Hyjal Summit", lo = 60, hi = 60, kind = "raid", size = "20-player" },
  { key = "onyxias_lair", name = "Onyxia's Lair", short = "Ony", lo = 60, hi = 60, kind = "raid", size = "40-player" },
}

local BY_KEY = {}
for i = 1, #INSTANCES do BY_KEY[INSTANCES[i].key] = INSTANCES[i] end

local function isSecret(v)
  local f = _G.issecretvalue
  if type(f) ~= "function" then return false end
  local ok, r = pcall(f, v)
  if not ok then return true end
  return r == true
end

local function num(v)
  v = tonumber(v)
  if not v or v ~= v then return nil end
  return v
end

-- Test hook: a table { year, month, monthDay } overrides the client clock.
-- Production reads C_DateAndTime.GetCurrentCalendarTime() (Forever
-- DateAndTimeDocumentation; fields year, month, monthDay used by the
-- Forever calendar UI). That clock is realm time.
-- If the API is missing, throws, or a field is secret, goldServerDate falls
-- back to time() via ns.RaidNow and reads that epoch as a UTC date. time()
-- is the local computer clock, not realm time, so near midnight the raid
-- list can be one day off until the calendar is readable again. If that
-- fallback is also unreadable, raids stay hidden.
local function dateFromClock()
  if not ns.RaidNow or not ns.EpochToUTCDate then return nil end
  local epoch = ns.RaidNow()
  if not epoch or epoch <= 0 then return nil end
  local d = ns.EpochToUTCDate(epoch)
  if type(d) ~= "table" or not d.year or not d.month or not d.monthDay then return nil end
  return { year = d.year, month = d.month, monthDay = d.monthDay }
end

function ns.goldServerDate()
  local hook = ns._goldNow
  if type(hook) == "table" then
    return { year = num(hook.year), month = num(hook.month), monthDay = num(hook.monthDay) }
  end
  local api = _G.C_DateAndTime
  local fn = type(api) == "table" and api.GetCurrentCalendarTime
  if type(fn) ~= "function" then return dateFromClock() end
  local ok, t = pcall(fn)
  if not ok or type(t) ~= "table" then return dateFromClock() end
  local y, m, d = t.year, t.month, t.monthDay
  if isSecret(y) or isSecret(m) or isSecret(d) then return dateFromClock() end
  y, m, d = num(y), num(m), num(d)
  if not y or not m or not d then return dateFromClock() end
  return { year = y, month = m, monthDay = d }
end

function ns.goldRaidsOpen(when)
  when = when or ns.goldServerDate()
  if type(when) ~= "table" then return false end
  local y, m, d = num(when.year), num(when.month), num(when.monthDay)
  if not y or not m or not d then return false end
  local open = ns.GOLD_RAIDS_OPEN
  if y > open.year then return true end
  if y < open.year then return false end
  if m > open.month then return true end
  if m < open.month then return false end
  return d >= open.monthDay
end

function ns.goldInstanceLabel(inst)
  if type(inst) ~= "table" or type(inst.name) ~= "string" then return "" end
  if type(inst.short) == "string" and inst.short ~= "" then
    return inst.name .. " (" .. inst.short .. ")"
  end
  return inst.name
end

function ns.goldInstanceByKey(key)
  return type(key) == "string" and BY_KEY[key] or nil
end

local function copyInst(src)
  return {
    key = src.key, name = src.name, short = src.short,
    lo = src.lo, hi = src.hi, kind = src.kind, neo = src.neo, size = src.size,
    label = ns.goldInstanceLabel(src),
  }
end

local function sortInst(a, b)
  if a.lo ~= b.lo then return a.lo < b.lo end
  return a.name < b.name
end

-- kind = "dungeon" or "raid". Raid rows are omitted until goldRaidsOpen().
-- when (optional) is a calendar table for tests.
function ns.goldInstanceList(kind, when)
  local out = {}
  if kind ~= "dungeon" and kind ~= "raid" then return out end
  if kind == "raid" and not ns.goldRaidsOpen(when) then return out end
  for i = 1, #INSTANCES do
    local src = INSTANCES[i]
    if src.kind == kind then out[#out + 1] = copyInst(src) end
  end
  table.sort(out, sortInst)
  return out
end

local function fold(s)
  if type(s) ~= "string" then return "" end
  return s:lower()
end

-- Match a typed or saved label against an instance (official name, short
-- name, or "Name (Short)").
function ns.goldMatchInstance(text, kind)
  if type(text) ~= "string" or text == "" then return nil end
  local want = fold(text)
  local list = ns.goldInstanceList(kind or "dungeon", { year = 9999, month = 12, monthDay = 31 })
  if kind == "raid" then list = ns.goldInstanceList("raid", { year = 9999, month = 12, monthDay = 31 }) end
  if not kind then
    list = ns.goldInstanceList("dungeon", { year = 9999, month = 12, monthDay = 31 })
    local raids = ns.goldInstanceList("raid", { year = 9999, month = 12, monthDay = 31 })
    for i = 1, #raids do list[#list + 1] = raids[i] end
  end
  for i = 1, #list do
    local it = list[i]
    if fold(it.name) == want or fold(it.label) == want or (it.short and fold(it.short) == want) then
      return it
    end
  end
  return nil
end

local function isActivity(s)
  if type(s) ~= "string" then return false end
  for i = 1, #ns.GOLD_ACTIVITIES do
    if ns.GOLD_ACTIVITIES[i] == s then return true end
  end
  return false
end

-- Compose the saved display name: "Activity: Instance — note".
-- Dungeon/Raid with an instance uses the instance label; other activities
-- use the note as the second part ("Farming: Felwood herbs"). An empty
-- result is left for the caller to replace with the zone name.
local EM = "—"

function ns.goldFormatSessionName(activity, instanceLabel, note)
  activity = type(activity) == "string" and activity:match("^%s*(.-)%s*$") or ""
  instanceLabel = type(instanceLabel) == "string" and instanceLabel:match("^%s*(.-)%s*$") or ""
  note = type(note) == "string" and note:match("^%s*(.-)%s*$") or ""
  if not isActivity(activity) then activity = "" end
  local name
  if activity == "Dungeon" or activity == "Raid" then
    if instanceLabel ~= "" then
      name = activity .. ": " .. instanceLabel
    else
      name = activity
    end
    if note ~= "" then name = name .. " " .. EM .. " " .. note end
  elseif activity ~= "" then
    if note ~= "" then
      name = activity .. ": " .. note
    else
      name = activity
    end
  else
    name = note
  end
  return ns.goldCleanName(name, ns.MAX_SESSION_NAME) or nil
end

-- Parse a saved name back into activity, instance key/label, and note.
-- Understands the 0.3.7 format and the older "Activity - rest" quick-pick
-- names. Unparsed names return nil activity so a rename can keep the text.
function ns.goldParseSessionName(name)
  local out = { activity = nil, instanceKey = nil, instanceLabel = nil, note = nil, raw = name }
  if type(name) ~= "string" then return out end
  local text = name:match("^%s*(.-)%s*$") or ""
  if text == "" then return out end
  local act, rest
  -- Prefer an em dash note first: "Activity: Instance — note"
  local left, right = text:match("^(.-)%s*" .. EM .. "%s*(.-)$")
  if left then
    text, out.note = left, right
  end
  act, rest = text:match("^([^:]+):%s*(.-)$")
  if not act then
    act, rest = text:match("^(%S+)%s+%-%s+(.-)$")
  end
  if act and isActivity(act) then
    out.activity = act
    rest = rest or ""
    if act == "Dungeon" or act == "Raid" then
      local inst = ns.goldMatchInstance(rest, act == "Raid" and "raid" or "dungeon")
      if inst then
        out.instanceKey, out.instanceLabel = inst.key, inst.label
      elseif rest ~= "" then
        -- Instance not in the list (or a raid named before the list opened):
        -- keep the words as the instance label so a rename can show them.
        out.instanceLabel = rest
      end
    else
      if not out.note or out.note == "" then out.note = rest end
    end
  elseif isActivity(text) then
    out.activity = text
  else
    out.note = text
  end
  return out
end

function ns.goldIsActivity(s) return isActivity(s) end
