-- Notes 0.18.0: daily BG Tracker. Pure logic (no frames), shared by
-- BGTracker.lua and the tests in tests/bg_tracker/.
-- Counts, per ranked battleground and per day, BG wins and Rank Points.
-- Alterac Valley is never shown and never counted (Tim, 19 Dec 2026: "i dont care
-- about av since there is no rank").
-- Client behavior that the Forever UI source does not settle (when Rank Points are
-- credited, which events fire, whether a reload repeats PVP_MATCH_COMPLETE) is
-- handled defensively here and recorded by the read-only /pnotes bglog probe (lesson 0).
local _, ns = ...
ns = ns or {}
local B = {}
ns.BGTrackerLogic = B

B.SCHEMA = 1
B.RANK_FACTION_ID = 2800 -- Forever Camelot PVPRankFrame.lua: PVP_RANK_POINTS_FACTION_ID
B.LOG_MAX = 300
B.LOG_VERSION = 1
B.PENDING_SECONDS = 15 * 60 -- a BG left this long ago no longer receives Rank Points
-- One read that raises the season total by more than this is held, then rebased if it stays
-- that high. 1,500 is a guess, not a documented Forever maximum: bgTracker.rpJumpCap
-- (a positive number in ForeverPriceNotesDB) overrides it; confirm against bglog credit: lines.
B.RP_JUMP_CAP = 1500
B.COALESCE_SECONDS = 1     -- Rank Point reads after UPDATE_FACTION / renown changes wait this long
B.RESET_SLACK = 5          -- seconds after the daily reset before the idle rollover timer refreshes
-- Inside AV or another untracked battleground, delayed Rank Points of the previous WSG/AB/DS
-- are credited only this long after entering it, and not after its own PVP_MATCH_COMPLETE.
B.OTHER_BG_GRACE = 2 * 60

-- Forever Map.csv (InstanceType 3) ids and Forever UiMap 1.60.1 type-6 ids.
B.KNOWN = {
  wsg = { label = "WSG", name = "Warsong Gulch", map = 489, ui = 1460, order = 1 },
  ab  = { label = "AB",  name = "Arathi Basin",  map = 529, ui = 1461, order = 2 },
  ds  = { label = "DS",  name = "Darkspear Islands", map = 2997, ui = 2524, order = 3 },
}
B.ORDER = { "wsg", "ab", "ds" }
B.AV = { name = "Alterac Valley", map = 30, ui = 1459 }

-- ---------------------------------------------------------------- secret-safe reads
function B.IsSecret(v)
  local f = rawget(_G, "issecretvalue")
  if type(f) ~= "function" then return false end
  local ok, r = pcall(f, v)
  if not ok then return true end
  return r == true
end

-- Returns the value only when it is not secret; otherwise nil.
function B.Plain(v)
  if B.IsSecret(v) then return nil end
  return v
end

local function plainNumber(v)
  v = B.Plain(v)
  if type(v) ~= "number" or v ~= v then return nil end
  return v
end
B.PlainNumber = plainNumber

local function plainString(v)
  v = B.Plain(v)
  if type(v) ~= "string" then return nil end
  return v
end

local function plainBool(v)
  v = B.Plain(v)
  if type(v) ~= "boolean" then return nil end
  return v
end

-- Calls fn(...) under pcall; every return is dropped when secret.
local function callPlain(fn, ...)
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  return B.Plain(r[2]), B.Plain(r[3]), B.Plain(r[4]), B.Plain(r[5]), B.Plain(r[6]), B.Plain(r[7]), B.Plain(r[8])
end
B.CallPlain = callPlain

-- ---------------------------------------------------------------- which BG
local function lower(s)
  s = plainString(s)
  if not s then return nil end
  return s:lower()
end

-- info: { map = instanceID, name = instance name, ui = uiMapID, instanceType = string, isBG = bool }
-- Returns key, label, kind where kind is "ranked", "untracked" (AV or any other BG) or "none".
function B.Identify(info)
  if type(info) ~= "table" then return nil, nil, "none" end
  local map = plainNumber(info.map)
  local ui = plainNumber(info.ui)
  local name = lower(info.name)
  if map == B.AV.map or ui == B.AV.ui or name == B.AV.name:lower() then return nil, nil, "untracked" end -- Alterac Valley: never counted, never a row
  for _, key in ipairs(B.ORDER) do
    local k = B.KNOWN[key]
    if map == k.map or ui == k.ui or name == k.name:lower() then return key, k.label, "ranked" end
  end
  local itype = lower(info.instanceType)
  local isBG = plainBool(info.isBG)
  if (itype == "pvp") or (isBG == true) then
    -- Any other battleground (Battle for Gilneas, ...): never counted, never a row.
    return nil, nil, "untracked"
  end
  return nil, nil, "none"
end

-- Only the three ranked battlegrounds (WSG, AB, DS) are ever counted or shown.
function B.IsRanked(key)
  return type(key) == "string" and B.KNOWN[key] ~= nil
end

-- ---------------------------------------------------------------- saved state
local function num(v, d)
  v = tonumber(v)
  if not v or v ~= v or v < 0 then return d end
  return math.floor(v)
end

local function normalizeRows(src)
  local rows = {}
  if type(src) == "table" then
    for key, r in pairs(src) do
      if key == "di" then key = "ds" end -- earlier 0.18.0 key for Darkspear Islands
      if B.IsRanked(key) and type(r) == "table" then
        rows[key] = { wins = num(r.wins, 0), rp = num(r.rp, 0) }
      end
    end
  end
  return rows
end

local sameDay -- forward (used by B.MergeNameRealm below)
local CHAR_FIELDS = { "day", "baseline", "baselineAt", "lastBG", "lastBGLabel", "leftAt", "inBG", "visitKey", "counted" }

-- The character's name-realm key, known from ADDON_LOADED on.
function B.NameRealmKey()
  local name = plainString(callPlain(_G.UnitName, "player"))
  local realm = plainString(callPlain(_G.GetRealmName))
  if name and name ~= "" then return name .. "-" .. (realm or "") end
  return nil
end

local function playerGUID()
  local guid = plainString(callPlain(_G.UnitGUID, "player"))
  if guid and guid ~= "" then return guid end
  return nil
end
B.PlayerGUID = playerGUID

-- Saved records are keyed by the player's GUID. On a fresh login the GUID may not be
-- readable yet at ADDON_LOADED, so the GUID is remembered under the name-realm key
-- (t.charIds) once seen, and reused while it cannot be read. Only when neither is known
-- does the name-realm key itself become the record key.
function B.ResolveKey(t)
  local nr = B.NameRealmKey()
  local guid = playerGUID()
  if type(t) == "table" then
    if type(t.charIds) ~= "table" then t.charIds = {} end
    if nr and guid then t.charIds[nr] = guid end
    if nr and not guid and type(t.charIds[nr]) == "string" then guid = t.charIds[nr] end
  end
  return guid or nr, guid, nr
end

-- A record saved under this character's name-realm key (an earlier session where the GUID
-- was not known) is folded into its GUID record. Returns true when something moved.
function B.MergeNameRealm(t, guid, nr)
  if type(t) ~= "table" or type(t.chars) ~= "table" or not guid or not nr or guid == nr then return false end
  local old = t.chars[nr]
  if type(old) ~= "table" then return false end
  local cur = t.chars[guid]
  if type(cur) ~= "table" then
    t.chars[guid] = old
  else
    -- Both exist: keep the GUID record; take rows from the name-realm record only if the
    -- GUID record has none for the same day.
    local function hasRows(c) return type(c.rows) == "table" and next(c.rows) ~= nil end
    if not hasRows(cur) and hasRows(old) and (cur.day == nil or old.day == nil or sameDay(cur.day, old.day)) then
      cur.rows, cur.day = old.rows, old.day or cur.day
    end
  end
  t.chars[nr] = nil
  return true
end

-- One character's saved counts and visit state.
function B.NormalizeChar(c)
  if type(c) ~= "table" then c = {} end
  if type(c.day) ~= "string" then c.day = nil end
  c.rows = normalizeRows(c.rows)
  if c.lastBG == "di" then c.lastBG, c.lastBGLabel = "ds", "DS" end
  if not B.IsRanked(c.lastBG) then c.lastBG, c.lastBGLabel, c.leftAt = nil, nil, nil end
  c.lastBGLabel = c.lastBG and B.KNOWN[c.lastBG].label or nil
  if c.visitKey == "di" then c.visitKey = "ds" end
  if type(c.visitKey) ~= "string" then c.visitKey = nil end
  c.leftAt = tonumber(c.leftAt)
  c.baseline = tonumber(c.baseline)
  c.baselineAt = tonumber(c.baselineAt)
  c.counted = c.counted == true
  c.inBG = c.inBG == true
  c.otherAt = tonumber(c.otherAt)
  c.otherDone = c.otherDone == true
  c.dropFrom = tonumber(c.dropFrom)
  return c
end

-- The key of the character playing now: see B.ResolveKey (GUID, remembered GUID, else name-realm).
function B.CharKey(t)
  local key = B.ResolveKey(t)
  return key
end

-- Shared (account-wide) settings: shown, locked, pos. Counts and visit state are per
-- character in t.chars[charKey], because Rank Points are per character.
function B.Normalize(db)
  if type(db) ~= "table" then return nil end
  local t = db.bgTracker
  if type(t) ~= "table" then t = {} end
  t.ver = B.SCHEMA
  if t.shown == nil then t.shown = true end
  t.shown = t.shown == true
  t.locked = t.locked == true
  if type(t.pos) == "table" then
    local p = t.pos
    if type(p[1]) ~= "string" or type(tonumber(p[3])) ~= "number" or type(tonumber(p[4])) ~= "number" then t.pos = nil end
  else
    t.pos = nil
  end
  if type(t.chars) ~= "table" then t.chars = {} end
  -- 0.18.0 before the review fixes kept rows and visit state at the top level (account-wide).
  -- Rows move to the character that loads first; the shared baseline is dropped, never credited.
  if type(t.charIds) ~= "table" then t.charIds = {} end
  if t.rows ~= nil or t.baseline ~= nil or t.inBG ~= nil then
    local key = B.CharKey(t)
    if key and t.chars[key] == nil and type(t.rows) == "table" then
      t.chars[key] = { day = t.day, rows = t.rows }
    end
    for _, f in ipairs(CHAR_FIELDS) do t[f] = nil end
    t.rows = nil
  end
  for key, c in pairs(t.chars) do
    if type(key) == "string" then t.chars[key] = B.NormalizeChar(c) else t.chars[key] = nil end
  end
  for nr, guid in pairs(t.charIds) do
    if type(nr) ~= "string" or type(guid) ~= "string" then t.charIds[nr] = nil end
  end
  local _, guid, nr = B.ResolveKey(t)
  B.MergeNameRealm(t, guid, nr)
  db.bgTracker = t
  return t
end

-- This character's state inside the normalized tracker table t.
function B.Char(t, key)
  if type(t) ~= "table" then return nil end
  key = key or B.CharKey()
  if not key then return nil end
  if type(t.chars) ~= "table" then t.chars = {} end
  local c = t.chars[key]
  if type(c) ~= "table" then c = B.NormalizeChar({}); t.chars[key] = c end
  if type(c.rows) ~= "table" then c.rows = {} end
  return c, key
end

-- ---------------------------------------------------------------- daily reset
-- Day key: the server time at which the next daily reset happens (stable through the day,
-- changes at the reset). Falls back to the local date when the API is missing.
function B.DayKey(serverNow, secondsUntilReset, localDate)
  serverNow = tonumber(serverNow)
  secondsUntilReset = tonumber(secondsUntilReset)
  if serverNow and secondsUntilReset and secondsUntilReset >= 0 then
    return "r" .. tostring(math.floor(serverNow + secondsUntilReset + 0.5)), secondsUntilReset
  end
  if type(localDate) == "string" and localDate ~= "" then return "d" .. localDate, nil end
  return nil, nil
end

sameDay = function(old, new)
  if old == new then return true end
  if type(old) ~= "string" or type(new) ~= "string" then return false end
  -- Small clock drift: two reset epochs within 5 minutes are the same day.
  local a, b = tonumber(old:match("^r(%d+)$")), tonumber(new:match("^r(%d+)$"))
  if a and b and math.abs(a - b) <= 300 then return true end
  return false
end
B.SameDay = sameDay

-- Returns true when the day rolled over (rows cleared).
function B.RollDay(t, dayKey)
  if not t or not dayKey then return false end
  if t.day == nil then t.day = dayKey; return false end
  if sameDay(t.day, dayKey) then
    if t.day ~= dayKey and dayKey:sub(1, 1) == "r" then t.day = dayKey end
    return false
  end
  -- Switching between the reset-based key and the date fallback is not a new day by itself.
  if t.day:sub(1, 1) ~= dayKey:sub(1, 1) then t.day = dayKey; return false end
  t.rows = {}
  t.day = dayKey
  return true
end

function B.ResetToday(t)
  if t then t.rows = {}; end
end

-- ---------------------------------------------------------------- rows
local function row(t, key)
  local r = t.rows[key]
  if not r then
    r = { wins = 0, rp = 0 }
    t.rows[key] = r
  end
  return r
end

function B.AddWin(t, key, label)
  if not t or not B.IsRanked(key) then return false end
  local r = row(t, key)
  r.wins = r.wins + 1
  return true
end

function B.AddRP(t, key, label, amount)
  amount = tonumber(amount)
  if not t or not B.IsRanked(key) or not amount or amount <= 0 then return false end
  local r = row(t, key)
  r.rp = r.rp + math.floor(amount)
  return true
end

-- Ordered display rows: WSG, AB, DS, then Total. No other battleground is ever shown.
function B.DisplayRows(t)
  local out = {}
  local rows = (t and type(t.rows) == "table") and t.rows or {}
  local tw, tr = 0, 0
  for _, key in ipairs(B.ORDER) do
    local r = rows[key] or { wins = 0, rp = 0 }
    out[#out + 1] = { key = key, text = B.RowText(B.KNOWN[key].label, r.wins, r.rp) }
    tw, tr = tw + (r.wins or 0), tr + (r.rp or 0)
  end
  return out, B.RowText("Total", tw, tr), tw, tr
end

function B.RowText(label, wins, rp)
  return string.format("%s: %d, %d Rank", tostring(label), math.floor(tonumber(wins) or 0), math.floor(tonumber(rp) or 0))
end

-- ---------------------------------------------------------------- match result
-- winner and myFaction are faction indexes. Forever Camelot PVPMatchResults.lua:
-- winner equal to the player's faction index is a win; a winner that is neither side is a draw.
function B.IsWin(winner, myFaction)
  winner, myFaction = plainNumber(winner), plainNumber(myFaction)
  if winner == nil or myFaction == nil then return nil end
  return winner == myFaction
end

-- ---------------------------------------------------------------- rank points
-- Season total for faction 2800 = points before the current rank + points inside it.
function B.SeasonTotal(info, totalForLevel)
  if type(info) ~= "table" or B.IsSecret(info) then return nil end
  local level = plainNumber(info.renownLevel)
  local earned = plainNumber(info.renownReputationEarned)
  if not level or not earned then return nil end
  local before = 0
  if level > 0 then
    before = plainNumber(callPlain(totalForLevel, B.RANK_FACTION_ID, level))
    if not before then return nil end
  end
  return before + earned, level, earned
end

-- ---------------------------------------------------------------- diagnostic log
function B.LogDB(db)
  if type(db) ~= "table" then return nil end
  local l = db.bglog
  if type(l) ~= "table" or l.ver ~= B.LOG_VERSION then
    l = { ver = B.LOG_VERSION, on = false, seq = 0, max = B.LOG_MAX, log = {} }
    db.bglog = l
  end
  if type(l.log) ~= "table" then l.log = {} end
  l.seq = tonumber(l.seq) or 0
  l.on = l.on == true
  return l
end

function B.LogValue(v)
  if B.IsSecret(v) then return "SECRET" end
  local ty = type(v)
  if ty == "boolean" then return v and "T" or "F" end
  if ty == "nil" then return "-" end
  if ty == "number" then
    if v == math.floor(v) then return tostring(v) end
    return string.format("%.2f", v)
  end
  if ty == "string" then
    local s = v:gsub("[%c|]", "?")
    if #s > 60 then s = s:sub(1, 60) .. "~" end
    return s
  end
  if ty == "table" then return "table" end
  return ty
end

function B.LogAdd(l, stamp, tag, text)
  if not l or not l.on then return end
  local max = tonumber(l.max) or B.LOG_MAX
  l.seq = (tonumber(l.seq) or 0) + 1
  local line = string.format("%d %s %s %s", l.seq, tostring(stamp or ""), tostring(tag or ""), tostring(text or ""))
  l.log[#l.log + 1] = line
  while #l.log > max do table.remove(l.log, 1) end
end

return B
