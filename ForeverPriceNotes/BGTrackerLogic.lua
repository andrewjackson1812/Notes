-- Notes 0.19.0: daily BG Tracker. Pure logic (no frames), shared by
-- BGTracker.lua and the tests in tests/bg_tracker/.
-- Counts, per ranked battleground and per day, BG wins, losses (0.19.0) and Rank Points,
-- and works out the active Call to Arms battleground week (0.19.0).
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
        -- 0.19.0: 0.18.0 rows have no losses; nil counts as 0.
        rows[key] = { wins = num(r.wins, 0), losses = num(r.losses, 0), rp = num(r.rp, 0) }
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
    r = { wins = 0, losses = 0, rp = 0 }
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

function B.AddLoss(t, key)
  if not t or not B.IsRanked(key) then return false end
  local r = row(t, key)
  r.losses = (tonumber(r.losses) or 0) + 1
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
  local tw, tl, tr = 0, 0, 0
  for _, key in ipairs(B.ORDER) do
    local r = rows[key] or { wins = 0, losses = 0, rp = 0 }
    out[#out + 1] = { key = key, text = B.RowText(B.KNOWN[key].label, r.wins, r.losses, r.rp) }
    tw = tw + (tonumber(r.wins) or 0)
    tl = tl + (tonumber(r.losses) or 0)
    tr = tr + (tonumber(r.rp) or 0)
  end
  return out, B.RowText("Total", tw, tl, tr), tw, tr, tl
end

-- Thousands separator for Rank Points of 1,000 or more (Tim's approved mockup: "1,520 Rank").
function B.Comma(n)
  n = math.floor(tonumber(n) or 0)
  local neg = n < 0
  local s = tostring(math.abs(n))
  while true do
    local k
    s, k = s:gsub("^(%d+)(%d%d%d)", "%1,%2")
    if k == 0 then break end
  end
  return (neg and "-" or "") .. s
end

-- 0.19.0: "WSG: 7-0, 740 Rank", "Total: 13-3, 1,520 Rank".
function B.RowText(label, wins, losses, rp)
  return string.format("%s: %d-%d, %s Rank", tostring(label), math.floor(tonumber(wins) or 0),
    math.floor(tonumber(losses) or 0), B.Comma(rp))
end

-- ---------------------------------------------------------------- match result
-- winner and myFaction are faction indexes. Forever Camelot PVPMatchResults.lua:
-- winner equal to the player's faction index is a win; a winner that is neither side is a draw.
function B.IsWin(winner, myFaction)
  winner, myFaction = plainNumber(winner), plainNumber(myFaction)
  if winner == nil or myFaction == nil then return nil end
  return winner == myFaction
end

-- 0.19.0 match outcome: "win", "loss", "draw" or nil (unreadable).
-- A loss is only counted when the winner is a real faction (0 or 1) other than the player's.
-- A draw or no winner (255, or any value that is not 0 or 1) is neither a win nor a loss.
function B.Outcome(winner, myFaction)
  winner, myFaction = plainNumber(winner), plainNumber(myFaction)
  if winner == nil or myFaction == nil then return nil end
  if winner == myFaction then return "win" end
  if winner == 0 or winner == 1 then return "loss" end
  return "draw"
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


-- ---------------------------------------------------------------- Call to Arms (0.19.0)
-- WoW Forever Call to Arms weeks (ForeverDB, client Holidays table, build 1.60.1.71542,
-- read 19 Dec 2026): each runs 7 days from Tuesday 08:00 realm time and repeats every
-- 21 days. Darkspear Islands from Tue 21 Apr 2026 08:00, Arathi Basin from Tue 28 Apr 2026
-- 08:00, Warsong Gulch from Tue 5 May 2026 08:00. Realm-time minutes are counted from
-- 1970-01-01 00:00 as a plain calendar (no time zone conversion).
B.CTA_WEEK_MIN = 7 * 24 * 60
B.CTA_CYCLE_MIN = 21 * 24 * 60

-- Days since 1970-01-01 for a proleptic Gregorian date (Howard Hinnant's algorithm).
function B.DaysFromCivil(y, m, d)
  y, m, d = tonumber(y), tonumber(m), tonumber(d)
  if not y or not m or not d then return nil end
  if m <= 2 then y = y - 1 end
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local mp = (m > 2) and (m - 3) or (m + 9)
  local doy = math.floor((153 * mp + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return era * 146097 + doe - 719468
end

-- Realm-time minutes for a calendar table { year, month, monthDay, hour, minute }.
-- Missing hour/minute count as 00:00.
function B.RealmMinutes(c)
  if type(c) ~= "table" or B.IsSecret(c) then return nil end
  local y, m, d = plainNumber(c.year), plainNumber(c.month), plainNumber(c.monthDay)
  if not y or not m or not d or m < 1 or m > 12 or d < 1 or d > 31 then return nil end
  local h = plainNumber(c.hour) or 0
  local mi = plainNumber(c.minute) or 0
  local days = B.DaysFromCivil(y, m, d)
  if not days then return nil end
  return days * 1440 + h * 60 + mi
end

B.CTA_ANCHOR = {
  ds  = B.DaysFromCivil(2026, 4, 21) * 1440 + 8 * 60,
  ab  = B.DaysFromCivil(2026, 4, 28) * 1440 + 8 * 60,
  wsg = B.DaysFromCivil(2026, 5, 5) * 1440 + 8 * 60,
}

-- Fallback: the active Call to Arms BG at realm-time minute t, from the fixed schedule.
-- Returns key or nil (before the first anchor, or unreadable time).
function B.FallbackCtA(t)
  t = tonumber(t)
  if not t then return nil end
  for _, key in ipairs(B.ORDER) do
    local a = B.CTA_ANCHOR[key]
    if t >= a and ((t - a) % B.CTA_CYCLE_MIN) < B.CTA_WEEK_MIN then return key end
  end
  return nil
end

-- Minutes until the next Tuesday 08:00 realm-time changeover after t (at least 1).
function B.MinutesToCtAChange(t)
  t = tonumber(t)
  if not t then return nil end
  local a = B.CTA_ANCHOR.ds
  local since = (t - a) % B.CTA_WEEK_MIN
  return B.CTA_WEEK_MIN - since
end

-- Which tracked BG a calendar title names: "Call to Arms: Warsong Gulch" etc.
-- Case-insensitive. Alterac Valley or anything else returns nil.
function B.CtAKeyFromTitle(title)
  title = plainString(title)
  if not title then return nil end
  local low = title:lower()
  if not low:find("call to arms", 1, true) then return nil end
  if low:find("warsong", 1, true) then return "wsg" end
  if low:find("arathi", 1, true) then return "ab" end
  if low:find("darkspear", 1, true) then return "ds" end
  return nil
end

-- Is one Call to Arms calendar entry active at realm-time minute now?
-- e = { seq = sequenceType, startMin = , endMin = }
-- ONGOING: active. START (changeover day, starts 08:00): active from its start time.
-- END (changeover day, ends 08:00): active before its end time.
function B.CtAEntryActive(e, now)
  if type(e) ~= "table" then return false end
  local seq = plainString(e.seq)
  seq = seq and seq:upper() or nil
  local st, en = tonumber(e.startMin), tonumber(e.endMin)
  if seq == "ONGOING" then
    if st and now < st then return false end
    if en and now >= en then return false end
    return true
  elseif seq == "START" then
    if st then return now >= st and (not en or now < en) end
    return false
  elseif seq == "END" then
    if en then return now < en and (not st or now >= st) end
    return false
  end
  if st and en then return now >= st and now < en end
  return false
end

-- entries: list of { key = , seq = , startMin = , endMin = } for today's Call to Arms events
-- of the three tracked BGs. Returns the active entry, or nil when none is active.
function B.CtAActiveEntry(entries, now)
  now = tonumber(now)
  if type(entries) ~= "table" or not now then return nil end
  local found
  for _, e in ipairs(entries) do
    if type(e) == "table" and B.IsRanked(e.key) and B.CtAEntryActive(e, now) then
      -- Prefer the one that started most recently if two read as active.
      if not found or (tonumber(e.startMin) or -math.huge) > (tonumber(found.startMin) or -math.huge) then found = e end
    end
  end
  return found
end

-- Returns the active key, or nil when none is active. The 21-day schedule is the fallback
-- whenever this returns nil, including when entries were returned but none is active now.
function B.CtAFromEntries(entries, now)
  local found = B.CtAActiveEntry(entries, now)
  return found and found.key or nil
end

-- ---------------------------------------------------------------- record editor (validated W/L edit)
-- Tim, 23 Dec 2026: "give me option to edit the tracker, but make it not save if record doesnt
-- agree with the honor gained"; "non holiday bgs are 100 and 25, holiday are 150 35".
-- A row can be edited only when wins * winRP + losses * lossRP equals today's recorded Rank
-- Points for that BG (row.rp). The active Call to Arms BG (the tracker's ctaKey) pays 150/35;
-- the other tracked BGs pay 100/25. On a Tuesday changeover day, the BG that joined or left
-- Call to Arms may mix those rates across the 08:00 switch. Alterac Valley is never tracked,
-- so it can never be edited.
B.RP_WIN_NORMAL, B.RP_LOSS_NORMAL = 100, 25
B.RP_WIN_CTA, B.RP_LOSS_CTA = 150, 35
B.EDIT_MAX = 999 -- largest wins or losses accepted for one day (sanity cap)

-- Slash names for the three tracked BGs (case-insensitive): wsg, ab and ds only.
local EDIT_ALIASES = { wsg = "wsg", ab = "ab", ds = "ds" }

-- Returns "wsg" / "ab" / "ds" for a typed BG name, or nil (AV and anything else are rejected).
function B.EditKey(name)
  name = plainString(name)
  if not name then return nil end
  local key = EDIT_ALIASES[name:lower()]
  if key and B.IsRanked(key) then return key end
  return nil
end

-- Rank Points per win and per loss for BG key while ctaKey is the active Call to Arms BG.
-- splitKeys (optional) marks BGs that joined or left Call to Arms during today's daily row.
-- Returns winRP, lossRP, isCallToArms, isChangeoverSplit.
function B.EditRates(key, ctaKey, splitKeys)
  local split = type(splitKeys) == "table" and B.IsRanked(key) and splitKeys[key] == true
  if B.IsRanked(key) and ctaKey ~= nil and key == ctaKey then
    return B.RP_WIN_CTA, B.RP_LOSS_CTA, true, split
  end
  return B.RP_WIN_NORMAL, B.RP_LOSS_NORMAL, false, split
end

-- Weekday of a civil date: 0 = Sunday, 2 = Tuesday. 1970-01-01 was a Thursday.
local function weekdayFromDays(days)
  days = tonumber(days)
  if not days then return nil end
  return (days + 4) % 7
end

-- True when today's daily row includes the Tuesday 08:00 realm-time Call to Arms switch.
-- now is a calendar table; secondsUntilReset is C_DateAndTime.GetSecondsUntilDailyReset.
-- The daily row runs from daily reset, so a Tuesday window can mix 150/35 and 100/25 games
-- for the BG that joined or left Call to Arms.
function B.EditChangeoverKeys(now, secondsUntilReset)
  local nowMin = B.RealmMinutes(now)
  if not nowMin then return nil end
  local days = B.DaysFromCivil(now.year, now.month, now.monthDay)
  if not days then return nil end
  local secs = tonumber(secondsUntilReset)
  local dayStartMin, dayEndMin
  if secs and secs >= 0 then
    if secs > 86400 then secs = 86400 end
    dayStartMin = nowMin - math.floor((86400 - secs) / 60)
    dayEndMin = dayStartMin + 1440
  else
    -- No reset clock: treat the realm calendar day as the daily row.
    dayStartMin = days * 1440
    dayEndMin = dayStartMin + 1440
  end
  local changeMin
  for _, d in ipairs({ days - 1, days, days + 1 }) do
    if weekdayFromDays(d) == 2 then
      local tue0800 = d * 1440 + 8 * 60
      -- A reset that lands on 08:00 starts a fresh row after the switch, so that is not a mix.
      if tue0800 > dayStartMin and tue0800 < dayEndMin then
        changeMin = tue0800
        break
      end
    end
  end
  if not changeMin then return nil end
  local before = B.FallbackCtA(changeMin - 1)
  local after = B.FallbackCtA(changeMin)
  if before == after then return nil end
  local keys = {}
  if B.IsRanked(before) then keys[before] = true end
  if B.IsRanked(after) then keys[after] = true end
  return keys
end

-- True when some Call to Arms / normal split of wins and losses produces rp.
-- wc Call to Arms wins at 150 and lc Call to Arms losses at 35; the rest at 100/25.
-- rem = rp - (wins*100 + losses*25) = 50*wc + 10*lc, so rem must be a non-negative
-- multiple of 10. Then d = rem/10 = 5*wc + lc is reachable iff some wc in 0..wins
-- leaves lc = d - 5*wc in 0..losses.
local function changeoverSplitMatch(wins, losses, rp)
  local rem = rp - (wins * 100 + losses * 25)
  if rem < 0 or (rem % 10) ~= 0 then return false end
  local d = rem / 10
  local lo = math.max(0, math.ceil((d - losses) / 5))
  local hi = math.min(wins, math.floor(d / 5))
  return lo <= hi
end

-- Whole number 0..EDIT_MAX from a typed string or a number. Returns n, or nil plus a reason
-- ("empty", "negative", "notwhole", "toobig").
function B.ParseCount(v)
  v = B.Plain(v)
  if type(v) == "number" then
    if v ~= v then return nil, "notwhole" end
    if v < 0 then return nil, "negative" end
    if v ~= math.floor(v) then return nil, "notwhole" end
    if v > B.EDIT_MAX then return nil, "toobig" end
    return v
  end
  if type(v) ~= "string" then return nil, "empty" end
  local s = v:match("^%s*(.-)%s*$")
  if s == "" then return nil, "empty" end
  if s:match("^%-%d") then return nil, "negative" end
  if not s:match("^%d+$") then return nil, "notwhole" end
  local n = tonumber(s)
  if not n then return nil, "notwhole" end
  if n > B.EDIT_MAX then return nil, "toobig" end
  return n
end

local function rowOf(c, key)
  local r = (type(c) == "table" and type(c.rows) == "table") and c.rows[key] or nil
  if type(r) ~= "table" then return 0, 0, 0 end
  return num(r.wins, 0), num(r.losses, 0), num(r.rp, 0)
end

-- Today's saved record for one BG: wins, losses, rp (0 when the row does not exist yet).
function B.EditRow(c, key)
  if not B.IsRanked(key) then return nil end
  return rowOf(c, key)
end


-- Checks one proposed record without changing anything.
-- splitKeys (optional) is B.EditChangeoverKeys for today.
-- Returns ok (boolean), message (string), info { key, label, wins, losses, rp, expect, cta, winRP, lossRP, split }.
function B.ValidateEdit(c, key, winsIn, lossesIn, ctaKey, splitKeys)
  local info = { key = key }
  if type(key) ~= "string" or not B.IsRanked(key) then
    local shown = plainString(key)
    return false, "Not saved: unknown battleground" .. (shown and shown ~= "" and (" \"" .. shown .. "\"") or "")
      .. ". Use wsg, ab or ds (Alterac Valley is never tracked).", info
  end
  local label = B.KNOWN[key].label
  info.label = label
  local wins, wWhy = B.ParseCount(winsIn)
  local losses, lWhy = B.ParseCount(lossesIn)
  if not wins or not losses then
    local why = (not wins) and wWhy or lWhy
    local which = (not wins) and "wins" or "losses"
    local reason
    if why == "empty" then reason = which .. " is empty"
    elseif why == "negative" then reason = which .. " cannot be negative"
    elseif why == "toobig" then reason = which .. " cannot be more than " .. tostring(B.EDIT_MAX)
    else reason = which .. " must be a whole number" end
    return false, "Not saved: " .. label .. " " .. reason .. ".", info
  end
  local _, _, rp = rowOf(c, key)
  local winRP, lossRP, cta, split = B.EditRates(key, ctaKey, splitKeys)
  local expect = wins * winRP + losses * lossRP
  info.wins, info.losses, info.rp, info.expect, info.cta, info.winRP, info.lossRP, info.split =
    wins, losses, rp, expect, cta, winRP, lossRP, split
  local where = label .. (cta and " (Call to Arms)" or "")
  if split then
    local matched = changeoverSplitMatch(wins, losses, rp)
    if matched then
      return true, tostring(wins) .. "-" .. tostring(losses) .. " in " .. where
        .. " matches " .. B.Comma(rp) .. " Rank Points.", info
    end
    return false, "Not saved: " .. tostring(wins) .. "-" .. tostring(losses) .. " in " .. label
      .. " does not match today's recorded Rank Points (" .. B.Comma(rp)
      .. ") for a Call to Arms changeover day.", info
  end
  if expect ~= rp then
    return false, "Not saved: " .. tostring(wins) .. "-" .. tostring(losses) .. " in " .. where .. " expects "
      .. B.Comma(expect) .. " Rank Points, but today's recorded Rank Points is " .. B.Comma(rp) .. ".", info
  end
  return true, tostring(wins) .. "-" .. tostring(losses) .. " in " .. where .. " matches " .. B.Comma(rp) .. " Rank Points.", info
end

-- Short status for the edit popup (no "Not saved:" prefix).
function B.EditStatusText(c, key, winsIn, lossesIn, ctaKey, splitKeys)
  local ok, msg, info = B.ValidateEdit(c, key, winsIn, lossesIn, ctaKey, splitKeys)
  if ok then return true, info end
  return false, info, (msg:gsub("^Not saved: ", ""))
end

-- Concise popup line for one invalid row, e.g. "WSG 3-2 needs 520 RP, recorded 1,150".
function B.EditPopupWhy(c, key, winsIn, lossesIn, ctaKey, splitKeys)
  local ok, msg, info = B.ValidateEdit(c, key, winsIn, lossesIn, ctaKey, splitKeys)
  if ok then return true, info end
  if info and info.wins and info.losses and info.rp ~= nil then
    if info.split then
      return false, info, tostring(info.label) .. " " .. tostring(info.wins) .. "-" .. tostring(info.losses)
        .. " does not match recorded " .. B.Comma(info.rp) .. " RP"
    end
    return false, info, tostring(info.label) .. " " .. tostring(info.wins) .. "-" .. tostring(info.losses)
      .. " needs " .. B.Comma(info.expect) .. " RP, recorded " .. B.Comma(info.rp)
  end
  local why = (msg or ""):gsub("^Not saved: ", ""):gsub("%.$", "")
  return false, info, why
end

-- Validates every entry in edits ({ { key = , wins = , losses = } ... }) first; only when all
-- pass are the wins and losses written. Rank Points are never changed by an edit.
-- Returns ok, messages (list), savedKeys (list).
function B.ApplyEdits(c, edits, ctaKey, splitKeys)
  local msgs, infos = {}, {}
  if type(c) ~= "table" or type(edits) ~= "table" or #edits == 0 then
    return false, { "Not saved: nothing to change." }, {}
  end
  local allOk = true
  for i, e in ipairs(edits) do
    local key = type(e) == "table" and e.key or nil
    local ok, msg, info = B.ValidateEdit(c, key, type(e) == "table" and e.wins or nil,
      type(e) == "table" and e.losses or nil, ctaKey, splitKeys)
    if not ok then allOk = false; msgs[#msgs + 1] = msg end
    infos[i] = { ok = ok, info = info }
  end
  if not allOk then return false, msgs, {} end
  if type(c.rows) ~= "table" then c.rows = {} end
  local saved = {}
  for _, x in ipairs(infos) do
    local info = x.info
    local r = c.rows[info.key]
    if type(r) ~= "table" then r = { wins = 0, losses = 0, rp = 0 }; c.rows[info.key] = r end
    r.wins, r.losses = info.wins, info.losses
    saved[#saved + 1] = info.key
    msgs[#msgs + 1] = "BG Tracker: " .. info.label .. " set to " .. tostring(info.wins) .. "-" .. tostring(info.losses)
      .. " (" .. B.Comma(info.rp) .. " Rank Points" .. (info.cta and ", Call to Arms" or "") .. ")."
  end
  return true, msgs, saved
end

return B
