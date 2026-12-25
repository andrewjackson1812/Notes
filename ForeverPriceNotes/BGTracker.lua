-- Notes 0.19.0: daily BG Tracker (Questie-style floating text, one row per ranked BG,
-- wins-losses, and the active Call to Arms row in bold green).
-- Logic: BGTrackerLogic.lua.
-- Rules kept (wow-addon-lessons): only the addon's own frames; no Blizzard frame is
-- touched; no protected or restricted API; every event payload and API return goes
-- through issecretvalue before use; off unregisters every event (lesson 82); never
-- takes keyboard focus (lesson 19); slash keys are written, never the SlashCmdList
-- global itself (lesson 62).
local _, ns = ...
local B = ns.BGTrackerLogic

local api = {}
local ev                 -- event frame (registered only while on or while the log is on)
local frame, hoverBG, hoverEdges, header, divider, totalFS
local rowFS = {}
local registered = {}
local refresh -- forward (also used by the Call to Arms changeover timer)
local dragging = false
local root        -- normalized ForeverPriceNotesDB.bgTracker (Normalize runs at Init and on slash changes)
local logDB       -- normalized ForeverPriceNotesDB.bglog

local S = {
  curKey = nil, curLabel = nil, curKind = "none",  -- BG the player is in now (session only)
  charKey = nil,      -- character whose state is loaded (GUID, else name-realm)
  loginPending = false, -- Init ran before the player GUID could be read: login handling waits
  rpWarned = false,   -- one chat line when Rank Points cannot be read in a ranked BG
  scoreSig = nil,     -- last logged UPDATE_BATTLEFIELD_SCORE winner/complete
  rpLogged = nil,     -- last logged rpTotal for UPDATE_FACTION outside a BG
  resetToken = 0,     -- idle daily-reset timer generation
  calOpened = false,  -- C_Calendar.OpenCalendar() requested once this session
  calPewRetry = false, -- OpenCalendar asked again on the first PLAYER_ENTERING_WORLD
  calLoads = 0,       -- calendar data requests made (re-requested on a calendar date change)
  calDate = nil,      -- last realm date read ("y-m-d")
  calKey = nil,       -- active Call to Arms BG from the calendar, nil = use the fallback
  calNote = "not read", -- why the calendar did or did not decide (diagnostic)
  ctaKey = nil, ctaSource = nil, -- active Call to Arms BG shown, and "calendar" / "schedule"
  ctaEndMin = nil,    -- realm-time end minute of the active calendar entry, if it has one
  ctaToken = 0,       -- Call to Arms changeover timer generation
}

local TRACK_EVENTS = {
  "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_JOINED_PVP_MATCH", "PVP_MATCH_COMPLETE",
  "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
  "CALENDAR_UPDATE_EVENT_LIST",
}
local LOG_EVENTS = {
  "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "PLAYER_JOINED_PVP_MATCH", "PVP_MATCH_COMPLETE", "UPDATE_BATTLEFIELD_SCORE",
  "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED", "PLAYER_LEAVING_WORLD",
}

local WIDTH, PAD, LINE_H, HEADER_H = 150, 6, 14, 16

local function say(msg)
  if api.say then api.say(msg) else print("|cff66ccffNotes|r: " .. tostring(msg)) end
end

local function getDB()
  local db = api.getDB and api.getDB() or _G.ForeverPriceNotesDB
  return db
end

local function state(force)
  local db = getDB()
  if type(db) ~= "table" then return nil end
  if force or not root or db.bgTracker ~= root then
    root = B.Normalize(db)
    logDB = nil
  end
  return root
end

local function logState()
  local db = getDB()
  if type(db) ~= "table" then return nil end
  if not logDB or db.bglog ~= logDB then logDB = B.LogDB(db) end
  return logDB
end

-- This character's counts and visit state. Rank Points are per character, and the
-- saved variables are account-wide, so each character keeps its own.
local function charState(t)
  t = t or state()
  if not t then return nil end
  local key, guid, nr = B.ResolveKey(t)
  if guid and nr then B.MergeNameRealm(t, guid, nr) end
  if not key then return nil end
  if S.charKey and S.charKey ~= key then
    -- Another character is playing now: nothing from the old session place carries over.
    S.curKey, S.curLabel, S.curKind = nil, nil, "none"
  end
  S.charKey = key
  return B.Char(t, key)
end

local function inCombat()
  if type(_G.InCombatLockdown) == "function" then
    local ok, v = pcall(_G.InCombatLockdown)
    if ok and v == true then return true end
  end
  return false
end

local function stamp()
  if type(_G.date) == "function" then
    local ok, s = pcall(_G.date, "%H:%M:%S")
    if ok and type(s) == "string" then return s end
  end
  return ""
end

-- ---------------------------------------------------------------- client reads (secret-safe)
local function readInstance()
  local info = {}
  local name, itype, _, _, _, _, _, instanceID = B.CallPlain(_G.GetInstanceInfo)
  info.name, info.instanceType, info.map = name, itype, instanceID
  local C = _G.C_PvP
  if type(C) == "table" then info.isBG = B.CallPlain(C.IsBattleground) end
  local M = _G.C_Map
  if type(M) == "table" then info.ui = B.CallPlain(M.GetBestMapForUnit, "player") end
  return info
end

local function readTotal()
  local C = _G.C_MajorFactions
  if type(C) ~= "table" or type(C.GetMajorFactionProgressionInfo) ~= "function" then return nil end
  local ok, info = pcall(C.GetMajorFactionProgressionInfo, B.RANK_FACTION_ID)
  if not ok then return nil end
  return B.SeasonTotal(info, C.GetTotalReputationForRenownLevel)
end

local function readDayKey()
  local secs, now
  local D = _G.C_DateAndTime
  if type(D) == "table" then secs = B.CallPlain(D.GetSecondsUntilDailyReset) end
  now = B.CallPlain(_G.GetServerTime)
  local localDate
  if type(_G.date) == "function" then
    local ok, s = pcall(_G.date, "%Y-%m-%d")
    if ok then localDate = s end
  end
  return B.DayKey(now, secs, localDate)
end

local function clock()
  return tonumber(B.CallPlain(_G.GetServerTime)) or (type(_G.time) == "function" and _G.time()) or 0
end

-- ---------------------------------------------------------------- diagnostic log
local function logSnapshot(tag, extra)
  local l = logState()
  if not l or not l.on then return end
  local info = readInstance()
  local C = type(_G.C_PvP) == "table" and _G.C_PvP or {}
  local total, level, earned = readTotal()
  local parts = {
    "inst=" .. B.LogValue(info.name), "type=" .. B.LogValue(info.instanceType), "map=" .. B.LogValue(info.map),
    "ui=" .. B.LogValue(info.ui), "isBG=" .. B.LogValue(info.isBG),
    "winner=" .. B.LogValue(B.CallPlain(C.GetActiveMatchWinner)),
    "myFaction=" .. B.LogValue(B.CallPlain(_G.GetBattlefieldArenaFaction)),
    "complete=" .. B.LogValue(B.CallPlain(C.IsMatchComplete)),
    "rpTotal=" .. B.LogValue(total), "rank=" .. B.LogValue(level), "rpInRank=" .. B.LogValue(earned),
  }
  local c = charState()
  if c then
    parts[#parts + 1] = "lastBG=" .. B.LogValue(c.lastBG)
    parts[#parts + 1] = "baseline=" .. B.LogValue(c.baseline)
    parts[#parts + 1] = "counted=" .. B.LogValue(c.counted)
  end
  parts[#parts + 1] = "cta=" .. tostring(S.ctaKey or "none") .. "/" .. tostring(S.ctaSource or "none") .. " (" .. tostring(S.calNote) .. ")"
  if extra then parts[#parts + 1] = extra end
  B.LogAdd(l, stamp(), tag, table.concat(parts, " "))
  return total, B.CallPlain(C.GetActiveMatchWinner), B.CallPlain(C.IsMatchComplete), info
end

-- Frequent events are logged only when something they report changed, so the capped
-- log keeps the entry and match-end lines.
local function logEvent(event, a1, a2)
  local l = logState()
  if not l or not l.on then return end
  if event == "UPDATE_BATTLEFIELD_SCORE" then
    local C = type(_G.C_PvP) == "table" and _G.C_PvP or {}
    local sig = B.LogValue(B.CallPlain(C.GetActiveMatchWinner)) .. "/" .. B.LogValue(B.CallPlain(C.IsMatchComplete))
    if sig == S.scoreSig then return end
    S.scoreSig = sig
  elseif event == "UPDATE_FACTION" then
    local info = readInstance()
    local _, _, kind = B.Identify(info)
    if kind == "none" then
      local total = readTotal()
      if total ~= nil and total == S.rpLogged then return end
      S.rpLogged = total
    end
  end
  local extra
  if event == "PVP_MATCH_COMPLETE" then
    extra = "argWinner=" .. B.LogValue(a1) .. " argDuration=" .. B.LogValue(a2)
  end
  logSnapshot("ev:" .. tostring(event), extra)
end


-- ---------------------------------------------------------------- Call to Arms (0.19.0)
-- Primary source: the client's own calendar (C_Calendar), read only. C_Calendar.OpenCalendar()
-- asks the server for calendar data; it is the call Blizzard's CalendarFrame_OnShow and the
-- guild news frame make, and it does not show CalendarFrame (ToggleCalendar does that).
-- GetNumDayEvents / GetDayEvent offsets are relative to the selected calendar month
-- (C_Calendar.GetMonthInfo(0)), not to today. Before the calendar UI is opened that
-- selected month is C_Calendar.GetMinDate (November 2004), so today's offset can be
-- hundreds of months. The viewed month is never changed by this addon (no SetMonth /
-- SetAbsMonth).
-- Fallback: the fixed 21-day Forever schedule in BGTrackerLogic.lua, used whenever the
-- calendar has no currently active Call to Arms entry for WSG, AB or DS (including when
-- entries were returned but none is active now).
local function realmNow()
  local D = _G.C_DateAndTime
  if type(D) ~= "table" or type(D.GetCurrentCalendarTime) ~= "function" then return nil end
  local ok, c = pcall(D.GetCurrentCalendarTime)
  if not ok or type(c) ~= "table" or B.IsSecret(c) then return nil end
  local out = {
    year = B.PlainNumber(c.year), month = B.PlainNumber(c.month), monthDay = B.PlainNumber(c.monthDay),
    hour = B.PlainNumber(c.hour), minute = B.PlainNumber(c.minute),
  }
  if not out.year or not out.month or not out.monthDay then return nil end
  return out
end

local function field(tbl, k)
  local ok, v = pcall(function() return tbl[k] end)
  if not ok then return nil end
  return B.Plain(v)
end

local function timeMinutes(t)
  if type(t) ~= "table" or B.IsSecret(t) then return nil end
  return B.RealmMinutes({ year = field(t, "year"), month = field(t, "month"), monthDay = field(t, "monthDay"),
    hour = field(t, "hour"), minute = field(t, "minute") })
end

local function openCalendar(C)
  if type(C.OpenCalendar) ~= "function" then return end
  S.calOpened = true
  S.calLoads = S.calLoads + 1
  pcall(C.OpenCalendar)
end

-- Reads today's calendar events. Returns entries (possibly empty) and a note, or nil entries.
local function readCalendarCtA(now)
  local C = _G.C_Calendar
  if type(C) ~= "table" then return nil, "no C_Calendar" end
  if type(C.GetNumDayEvents) ~= "function" or type(C.GetDayEvent) ~= "function" then return nil, "no day event API" end
  if not S.calOpened then openCalendar(C) end
  local offset = 0
  if type(C.GetMonthInfo) == "function" then
    local ok, mi = pcall(C.GetMonthInfo, 0)
    if ok and type(mi) == "table" and not B.IsSecret(mi) then
      local vm, vy = B.PlainNumber(field(mi, "month")), B.PlainNumber(field(mi, "year"))
      if vm and vy then offset = (now.year - vy) * 12 + (now.month - vm) end
    end
  end
  -- A fresh session starts on November 2004, so |offset| is often > 1. Cap only absurd values.
  if offset < -24 or offset > 400 then return nil, "calendar month offset out of range" end
  local n = B.CallPlain(C.GetNumDayEvents, offset, now.monthDay)
  n = tonumber(n)
  if not n or n <= 0 then return nil, "no events for today yet" end
  local entries, seen = {}, 0
  for i = 1, math.min(n, 60) do
    local ok, e = pcall(C.GetDayEvent, offset, now.monthDay, i)
    if ok and type(e) == "table" and not B.IsSecret(e) then
      local calType = field(e, "calendarType") -- secret calendarType is dropped by field()
      -- Player and guild events can reuse a Call to Arms title; only holidays count.
      if not (type(calType) == "string" and calType ~= "HOLIDAY") then
        local title = field(e, "title")
        if type(title) == "string" and field(e, "isCustomTitle") == false and type(rawget(_G, title)) == "string" then
          title = rawget(_G, title) -- some events pass a global string key
        end
        local key = B.CtAKeyFromTitle(title)
        if key then
          seen = seen + 1
          entries[#entries + 1] = {
            key = key, seq = field(e, "sequenceType"),
            startMin = timeMinutes(field(e, "startTime")), endMin = timeMinutes(field(e, "endTime")),
          }
        end
      end
    end
  end
  if seen == 0 then return nil, "no Call to Arms event today" end
  return entries, "calendar events=" .. tostring(seen)
end

local updateCtA -- forward
local slashSet -- forward (record editor, defined below)
updateCtA = function()
  local now = realmNow()
  local nowMin = now and B.RealmMinutes(now) or nil
  local calKey, note = nil, "realm time unreadable"
  if now and nowMin then
    local dateKey = string.format("%d-%d-%d", now.year, now.month, now.monthDay)
    if S.calDate and S.calDate ~= dateKey and S.calLoads < 8 then
      -- Realm date changed (for example the Tuesday changeover day): ask for fresh data.
      openCalendar(_G.C_Calendar or {})
    end
    S.calDate = dateKey
    local entries
    entries, note = readCalendarCtA(now)
    if entries then
      local active = B.CtAActiveEntry(entries, nowMin)
      calKey = active and active.key or nil
      S.ctaEndMin = active and tonumber(active.endMin) or nil
      if not calKey then note = note .. ", none active now" end
    else
      S.ctaEndMin = nil
    end
  else
    S.ctaEndMin = nil
  end
  S.calKey, S.calNote = calKey, note
  if calKey then
    S.ctaKey, S.ctaSource = calKey, "calendar"
  else
    S.ctaKey = nowMin and B.FallbackCtA(nowMin) or nil
    S.ctaSource = S.ctaKey and "schedule" or nil
    S.ctaEndMin = nil
  end
  return S.ctaKey
end

local scheduleCtA
scheduleCtA = function()
  S.ctaToken = S.ctaToken + 1
  local t0 = state()
  if not t0 or not t0.shown then return end
  local T = _G.C_Timer
  if type(T) ~= "table" or type(T.After) ~= "function" then return end
  local now = realmNow()
  local nowMin = now and B.RealmMinutes(now) or nil
  if not nowMin then return end
  updateCtA()
  local mins = B.MinutesToCtAChange(nowMin)
  if not mins then return end
  local delay = mins * 60 + 60
  -- A calendar entry can end off the Tuesday 08:00 boundary: wake a minute after that end too.
  if S.ctaSource == "calendar" and S.ctaEndMin and S.ctaEndMin > nowMin then
    local endDelay = (S.ctaEndMin - nowMin) * 60 + 60
    if endDelay < delay then delay = endDelay end
  end
  local token = S.ctaToken
  -- Realm minutes have no seconds: wake a minute after the changeover.
  pcall(T.After, delay, function()
    if token ~= S.ctaToken then return end
    local t = state()
    if not t or not t.shown then return end
    refresh()
    scheduleCtA()
  end)
end

-- ---------------------------------------------------------------- counting

local function rollDay(c)
  local key, secs = readDayKey()
  local rolled = B.RollDay(c, key)
  return rolled, secs
end

local function setBaseline(c, total)
  c.baseline = total
  c.baselineAt = total ~= nil and clock() or nil
  c.jumpFrom, c.dropHeld = nil, nil
  -- A drop high-water mark only matters while the baseline is below it.
  if c.dropFrom and (total == nil or total >= c.dropFrom) then c.dropFrom = nil end
end

local function jumpCap(t)
  local v = t and tonumber(t.rpJumpCap)
  if v and v > 0 then return v end
  return B.RP_JUMP_CAP
end

local function warnNoRP()
  if S.rpWarned then return end
  if S.curKind == "ranked" then
    S.rpWarned = true
    say("BG Tracker: Rank Points could not be read (C_MajorFactions). Rank numbers stay 0; /pnotes bglog on records what the client returns.")
  end
end

-- Credit a positive Rank Point change to the BG it belongs to.
-- opts.freshOnly: only credit when the baseline was read within PENDING_SECONDS (login, turning on).
-- Returns true when a row changed.
local function creditDelta(c, why, opts)
  opts = opts or {}
  local t = state()
  local total = readTotal()
  if total == nil then warnNoRP(); return false end
  local base = tonumber(c.baseline)
  if base == nil then setBaseline(c, total); return false end
  if opts.freshOnly then
    local at = tonumber(c.baselineAt)
    local age = at and (clock() - at) or nil
    if not age or age < 0 or age > B.PENDING_SECONDS then
      setBaseline(c, total)
      logSnapshot("rebase:stale:" .. tostring(why), "age=" .. tostring(age or "none"))
      return false
    end
  end
  local changed = false
  local delta = total - base
  -- After a drop rebase, dropFrom is the higher total from before the drop. A read back
  -- at or below it is a return, never a jump; above it, the jump is measured from it.
  local jumpRef = base
  local dropFrom = tonumber(c.dropFrom)
  if dropFrom and dropFrom > jumpRef then jumpRef = dropFrom end
  if total - jumpRef > jumpCap(t) then
    c.dropHeld = nil
    if c.jumpFrom == nil then
      -- First oversized read: keep the old baseline in case this read is a transient
      -- rank-up glitch (new rank with the old points inside it).
      c.jumpFrom = base
      logSnapshot("jump:held:" .. tostring(why), "delta=" .. tostring(delta))
      return false
    end
    -- Still oversized on the next read: rebase without crediting.
    logSnapshot("jump:rebase:" .. tostring(why), "delta=" .. tostring(delta))
    c.dropFrom = nil
    setBaseline(c, total)
    return false
  end
  if delta < 0 then
    -- One read below the baseline may be a transient rank-up glitch (old rank with the
    -- new points): hold it once. Only if the next read is still lower is it rebased.
    c.jumpFrom = nil
    if not c.dropHeld then
      c.dropHeld = true
      logSnapshot("drop:held:" .. tostring(why), "delta=" .. tostring(delta))
      return false
    end
    logSnapshot("drop:rebase:" .. tostring(why), "delta=" .. tostring(delta))
    -- Remember the higher total from before the drop: if the low read was a glitch and
    -- the true total comes back, only what goes above it is a real gain (round 3 minor 2).
    if not dropFrom or base > dropFrom then c.dropFrom = base end
    setBaseline(c, total)
    return false
  end
  if dropFrom then
    if total <= dropFrom then
      -- Still at or below the total from before the drop: nothing is credited. The
      -- baseline follows the read, so a real drop's later gains count from here.
      c.jumpFrom, c.dropHeld = nil, nil
      c.baseline = total
      c.baselineAt = clock()
      if total == dropFrom then c.dropFrom = nil end
      if delta > 0 then logSnapshot("drop:return:" .. tostring(why), "delta=" .. tostring(delta) .. " below=" .. tostring(dropFrom)) end
      return false
    end
    -- Above the total from before the drop: credit only the part above it.
    delta = total - dropFrom
    c.dropFrom = nil
    logSnapshot("drop:above:" .. tostring(why), "credited=" .. tostring(delta))
  end
  c.jumpFrom, c.dropHeld = nil, nil
  c.baseline = total
  c.baselineAt = clock()
  if delta <= 0 then return false end
  local key, label
  if S.curKind == "ranked" then
    key, label = S.curKey, S.curLabel
  elseif c.lastBG and c.leftAt and clock() - c.leftAt >= 0 and clock() - c.leftAt <= B.PENDING_SECONDS then
    -- Only a battleground the player actually left (leftAt set) receives later Rank
    -- Points, and only within PENDING_SECONDS. Never when leftAt is nil.
    local allow = true
    if S.curKind == "untracked" then
      -- Inside AV or another untracked battleground: only its first OTHER_BG_GRACE
      -- seconds, and never after that battleground's own match completed.
      local since = c.otherAt and (clock() - c.otherAt) or nil
      if c.otherDone or not since or since < 0 or since > B.OTHER_BG_GRACE then allow = false end
    end
    if allow then key, label = c.lastBG, c.lastBGLabel end
  end
  if key then changed = B.AddRP(c, key, label, delta) or changed end
  logSnapshot("credit:" .. tostring(why), "delta=" .. tostring(delta) .. " to=" .. tostring(key or "none"))
  return changed
end

-- Count a finished match once. winnerArg is the PVP_MATCH_COMPLETE argument, if any.
local function matchComplete(c, winnerArg)
  if c.counted then
    logSnapshot("match:dup")
    return false
  end
  local info = readInstance()
  local key, label, kind = B.Identify(info)
  if kind == "none" then
    key, label, kind = S.curKey, S.curLabel, S.curKind
  end
  local C = type(_G.C_PvP) == "table" and _G.C_PvP or {}
  local winner = B.PlainNumber(winnerArg)
  if winner == nil then winner = B.CallPlain(C.GetActiveMatchWinner) end
  local mine = B.CallPlain(_G.GetBattlefieldArenaFaction)
  local win = B.IsWin(winner, mine)
  local outcome = B.Outcome(winner, mine)
  -- A result that cannot be read (secret) is not final: a later readable event may count it.
  if win == nil and (kind == "ranked") then
    logSnapshot("match:unreadable", "bg=" .. tostring(key or "none"))
    return false
  end
  if kind == "untracked" or S.curKind == "untracked" then
    -- This untracked battleground's own reward must not land on the previous WSG/AB/DS.
    c.otherDone = true
  end
  c.counted = true
  local changed = false
  if (kind == "ranked") and win == true then
    changed = B.AddWin(c, key, label) or false
  elseif (kind == "ranked") and outcome == "loss" then
    -- 0.19.0: the other faction won. A draw (winner 255 or neither side) counts neither.
    changed = B.AddLoss(c, key) or false
  end
  logSnapshot("match", "win=" .. B.LogValue(win) .. " outcome=" .. B.LogValue(outcome) .. " bg=" .. tostring(key or "none"))
  changed = creditDelta(c, "match") or changed
  return changed
end

-- Relog or reload onto the scoreboard of a finished match: PVP_MATCH_COMPLETE may not
-- fire again, so count it here when the match is complete and the winner is readable.
local function countFinishedIfNeeded(c)
  if c.counted then return false end
  local C = type(_G.C_PvP) == "table" and _G.C_PvP or {}
  if B.CallPlain(C.IsMatchComplete) ~= true then return false end
  return matchComplete(c, nil)
end

-- how: "world" (PLAYER_ENTERING_WORLD), "joined" (PLAYER_JOINED_PVP_MATCH),
-- "login" (Init) or "on" (turned on). The last two only credit a fresh baseline.
local function enterWorld(c, how)
  local info = readInstance()
  local key, label, kind = B.Identify(info)
  local wasIn = c.inBG
  local prevKey = c.visitKey
  local freshOnly = (how == "login" or how == "on")
  -- Leaving Alterac Valley or another untracked battleground (to the outside, to a ranked
  -- battleground, or to a different untracked one) forgets the previous WSG/AB/DS, so a
  -- reward paid on leaving it or just after can never land on that WSG/AB/DS (round 3 minor 1).
  local prevUntracked = wasIn and type(prevKey) == "string" and prevKey:sub(1, 10) == "untracked:"
  local function forgetAfterUntracked()
    if prevUntracked then
      c.lastBG, c.lastBGLabel, c.leftAt = nil, nil, nil
    end
  end
  if kind == "none" or kind == "untracked" then
    -- Outside, or in Alterac Valley / another untracked battleground: nothing here is
    -- counted, but delayed Rank Points from the previous WSG/AB/DS still go to it.
    if wasIn and c.lastBG and B.IsRanked(prevKey) then c.leftAt = c.leftAt or clock() end
    -- Credit while the last BG is still known; Rank Points credited after leaving
    -- still go to the last BG (pending window).
    if kind == "untracked" then
      local visit = "untracked:" .. tostring(info.map or info.name or "?")
      local sameOther = wasIn and prevKey == visit
      S.curKey, S.curLabel, S.curKind = nil, nil, "untracked"
      if not sameOther then
        forgetAfterUntracked()
        c.otherAt, c.otherDone = clock(), false
        c.counted = false
      elseif c.otherAt == nil then
        c.otherAt = clock()
      end
      c.inBG = true
      c.visitKey = visit
      if sameOther then
        local C = type(_G.C_PvP) == "table" and _G.C_PvP or {}
        if B.CallPlain(C.IsMatchComplete) == true then c.otherDone = true end
      end
    else
      S.curKey, S.curLabel, S.curKind = nil, nil, "none"
      c.inBG = false
      c.visitKey = nil
      c.otherAt, c.otherDone = nil, nil
      forgetAfterUntracked()
    end
    -- Credit after the place is known, so the untracked-battleground limits apply.
    creditDelta(c, "left", { freshOnly = freshOnly })
    return
  end
  -- A reload or login inside the same BG is the same visit (saved c.inBG / c.visitKey),
  -- even when PLAYER_JOINED_PVP_MATCH fires again on the reload.
  local sameVisit = wasIn and prevKey == key
  local newVisit = not sameVisit
  if newVisit then
    -- Credit anything earned since the last read to the previous place first,
    -- while S.cur* and c.lastBG still describe it.
    forgetAfterUntracked()
    creditDelta(c, "enter", { freshOnly = freshOnly })
  elseif freshOnly then
    creditDelta(c, how, { freshOnly = true })
  end
  S.curKey, S.curLabel, S.curKind = key, label, kind
  c.inBG = true
  c.visitKey = key
  c.lastBG, c.lastBGLabel, c.leftAt = key, label, nil
  c.otherAt, c.otherDone = nil, nil
  if newVisit then
    -- New visit: a finished match from an earlier visit no longer blocks counting.
    local C = type(_G.C_PvP) == "table" and _G.C_PvP or {}
    if B.CallPlain(C.IsMatchComplete) ~= true then c.counted = false end
    -- A new ranked battleground starts fresh: a drop high-water mark from an earlier
    -- visit (for example a real season change drop) no longer holds back its gains.
    c.dropFrom = nil
    local total = readTotal()
    if total ~= nil then setBaseline(c, total) elseif c.baseline == nil then warnNoRP() end
  else
    countFinishedIfNeeded(c)
  end
end

-- ---------------------------------------------------------------- frame
local function fill(tex, r, g, b, a)
  if not tex then return end
  if tex.SetColorTexture then tex:SetColorTexture(r, g, b, a or 1) else tex:SetTexture(r, g, b, a or 1) end
end

local function fontObject(fs, name)
  if fs and fs.SetFontObject and _G[name] then pcall(fs.SetFontObject, fs, _G[name]) end
end

local function shadow(fs)
  if not fs then return end
  if fs.SetShadowColor then pcall(fs.SetShadowColor, fs, 0, 0, 0, 1) end
  if fs.SetShadowOffset then pcall(fs.SetShadowOffset, fs, 1, -1) end
end

local function savePos(f)
  local t = state()
  if not t or not f or not f.GetPoint then return end
  local ok, point, _, rel, x, y = pcall(f.GetPoint, f, 1)
  if not ok then return end
  point, rel, x, y = B.Plain(point), B.Plain(rel), B.PlainNumber(x), B.PlainNumber(y)
  if type(point) == "string" and x and y then t.pos = { point, type(rel) == "string" and rel or point, x, y } end
end

local function place(f)
  local t = state()
  f:ClearAllPoints()
  local p = t and t.pos
  if type(p) == "table" then
    f:SetPoint(p[1], UIParent, p[2] or p[1], tonumber(p[3]) or 0, tonumber(p[4]) or 0)
  else
    f:SetPoint("RIGHT", UIParent, "RIGHT", -40, 60)
  end
end

local function applyMouse()
  if not frame then return end
  local t = state()
  local passThrough = (t and t.locked) or inCombat()
  if passThrough and dragging then
    pcall(frame.StopMovingOrSizing, frame)
    if frame.SetUserPlaced then pcall(frame.SetUserPlaced, frame, false) end
    dragging = false
  end
  frame:EnableMouse(not passThrough)
  if passThrough and hoverBG then
    hoverBG:Hide()
    for _, e in ipairs(hoverEdges) do e:Hide() end
  end
end

local function showHover(on)
  if not hoverBG then return end
  if on then
    hoverBG:Show()
    for _, e in ipairs(hoverEdges) do e:Show() end
  else
    hoverBG:Hide()
    for _, e in ipairs(hoverEdges) do e:Hide() end
  end
end

local function strWidth(fs)
  if not fs or not fs.GetStringWidth then return 0 end
  local ok, w = pcall(fs.GetStringWidth, fs)
  w = ok and B.PlainNumber(w) or nil
  return w or 0
end

local function newText(parent, font)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fontObject(fs, font)
  shadow(fs)
  fs:SetJustifyH("LEFT")
  return fs
end

-- 0.19.0 Option A: the active Call to Arms row is bold green (outlined, with the drop
-- shadow); every other row is set back to the normal white font on every refresh, so the
-- previous week's row returns to white when the week changes.
local CTA_R, CTA_G, CTA_B = 0.18, 1.0, 0.36
local function styleRow(fs, active)
  if not fs then return end
  if active then
    local path, size
    if fs.GetFont then
      local ok, p, sz = pcall(fs.GetFont, fs)
      if ok then path, size = B.Plain(p), B.PlainNumber(sz) end
    end
    if not path and _G.GameFontHighlight and _G.GameFontHighlight.GetFont then
      local ok, p, sz = pcall(_G.GameFontHighlight.GetFont, _G.GameFontHighlight)
      if ok then path, size = B.Plain(p), B.PlainNumber(sz) end
    end
    if path and fs.SetFont then pcall(fs.SetFont, fs, path, size or 12, "OUTLINE") end
    if fs.SetTextColor then fs:SetTextColor(CTA_R, CTA_G, CTA_B) end
  else
    fontObject(fs, "GameFontHighlight")
    if fs.SetTextColor then fs:SetTextColor(1, 1, 1) end
  end
end

local function build()
  if frame then return frame end
  if type(_G.CreateFrame) ~= "function" or not _G.UIParent then return nil end
  local f = CreateFrame("Frame", "ForeverPriceNotesBGTracker", UIParent)
  frame = f
  f:SetWidth(WIDTH)
  f:SetHeight(HEADER_H + 4 * LINE_H + 8 + 2 * PAD)
  f:SetFrameStrata("MEDIUM")
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:SetMovable(true)
  if f.SetDontSavePosition then pcall(f.SetDontSavePosition, f, true) end
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  place(f)

  -- Hover only: subtle dark tint and a faint gold edge. Hidden otherwise (frameless).
  hoverBG = f:CreateTexture(nil, "BACKGROUND")
  hoverBG:SetAllPoints(f)
  fill(hoverBG, 0, 0, 0, 0.35)
  hoverBG:Hide()
  hoverEdges = {}
  local function edge(p1, p2, w, h)
    local e = f:CreateTexture(nil, "BORDER")
    e:SetPoint(p1, f, p1, 0, 0)
    e:SetPoint(p2, f, p2, 0, 0)
    if w then e:SetWidth(w) end
    if h then e:SetHeight(h) end
    fill(e, 1, 0.82, 0, 0.45)
    e:Hide()
    hoverEdges[#hoverEdges + 1] = e
  end
  edge("TOPLEFT", "TOPRIGHT", nil, 1)
  edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, 1)
  edge("TOPLEFT", "BOTTOMLEFT", 1, nil)
  edge("TOPRIGHT", "BOTTOMRIGHT", 1, nil)

  header = newText(f, "GameFontNormal")
  header:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, -PAD)
  header:SetText("BG Tracker")

  divider = f:CreateTexture(nil, "ARTWORK")
  divider:SetHeight(1)
  fill(divider, 1, 0.82, 0, 0.35)

  f:SetScript("OnEnter", function() showHover(true) end)
  f:SetScript("OnLeave", function() showHover(false) end)
  f:SetScript("OnDragStart", function(self)
    local t = state()
    if (t and t.locked) or inCombat() then return end
    dragging = true
    self:StartMoving()
  end)
  f:SetScript("OnDragStop", function(self)
    local was = dragging
    pcall(self.StopMovingOrSizing, self)
    -- StartMoving marks the frame user-placed; only bgTracker.pos decides where it goes.
    if self.SetUserPlaced then pcall(self.SetUserPlaced, self, false) end
    dragging = false
    if was then savePos(self); place(self) end
  end)
  f:Hide()
  applyMouse()
  return f
end

local scheduleReset -- forward

refresh = function()
  local t = state()
  if not t then return end
  local c = charState(t)
  if c then rollDay(c) end
  if not t.shown then
    if frame then frame:Hide() end
    return
  end
  local f = build()
  if not f then return end
  local rows, totalText = B.DisplayRows(c)
  local cta = updateCtA()
  local y = -(PAD + HEADER_H)
  local widest = strWidth(header)
  for i, r in ipairs(rows) do
    local fs = rowFS[i]
    if not fs then
      fs = newText(f, "GameFontHighlight")
      rowFS[i] = fs
    end
    styleRow(fs, cta ~= nil and r.key == cta)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
    fs:SetText(r.text)
    fs:Show()
    widest = math.max(widest, strWidth(fs))
    y = y - LINE_H
  end
  for i = #rows + 1, #rowFS do rowFS[i]:Hide() end
  y = y - 3
  divider:ClearAllPoints()
  divider:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
  divider:SetPoint("TOPRIGHT", f, "TOPRIGHT", -PAD, y)
  y = y - 4
  if not totalFS then
    totalFS = newText(f, "GameFontNormal")
  end
  totalFS:ClearAllPoints()
  totalFS:SetPoint("TOPLEFT", f, "TOPLEFT", PAD, y)
  totalFS:SetText(totalText)
  widest = math.max(widest, strWidth(totalFS))
  y = y - LINE_H
  f:SetWidth(math.max(WIDTH, math.ceil(widest) + 2 * PAD))
  f:SetHeight(-y + PAD)
  applyMouse()
  f:Show()
end
ns.BGTracker_Refresh = refresh

-- Idle rollover: refresh shortly after the server daily reset even with no events.
scheduleReset = function()
  S.resetToken = S.resetToken + 1 -- any earlier timer is now stale
  local t0 = state()
  if not t0 or not t0.shown then return end -- off: no idle timer
  local T = _G.C_Timer
  if type(T) ~= "table" or type(T.After) ~= "function" then return end
  local D = _G.C_DateAndTime
  local secs = type(D) == "table" and B.CallPlain(D.GetSecondsUntilDailyReset) or nil
  secs = tonumber(secs)
  if not secs or secs < 0 then return end
  local token = S.resetToken
  pcall(T.After, secs + B.RESET_SLACK, function()
    if token ~= S.resetToken then return end
    local t = state()
    if not t or not t.shown then return end
    refresh()
    scheduleReset() -- re-arm; does nothing while the tracker is off
  end)
end

-- ---------------------------------------------------------------- events
local function wantedEvents()
  local want = {}
  local t = state()
  local l = logState()
  if t and t.shown then for _, e in ipairs(TRACK_EVENTS) do want[e] = true end end
  if l and l.on then for _, e in ipairs(LOG_EVENTS) do want[e] = true end end
  return want
end

local function syncEvents()
  if not ev then return end
  local want = wantedEvents()
  for e in pairs(registered) do
    if not want[e] then pcall(ev.UnregisterEvent, ev, e); registered[e] = nil end
  end
  for e in pairs(want) do
    if not registered[e] then
      local ok = pcall(ev.RegisterEvent, ev, e)
      if ok then registered[e] = true end
    end
  end
  if next(registered) == nil and ev.UnregisterAllEvents then pcall(ev.UnregisterAllEvents, ev) end
end

-- Rank Point reads after UPDATE_FACTION / renown changes are coalesced: one read
-- B.COALESCE_SECONDS later, so a transient rank-up read is not credited.
local rpPending = false
local function settleRP()
  rpPending = false
  local t = state()
  if not t or not t.shown then return end
  local c = charState(t)
  if not c then return end
  rollDay(c)
  local changed = creditDelta(c, "settled")
  if c.jumpFrom ~= nil or c.dropHeld then
    -- An oversized jump or a lower read was held: read once more before deciding to rebase.
    local T = _G.C_Timer
    if type(T) == "table" and type(T.After) == "function" then
      pcall(T.After, B.COALESCE_SECONDS, function()
        local c2 = charState()
        if c2 and (c2.jumpFrom ~= nil or c2.dropHeld) then
          local ch = creditDelta(c2, "jumpRecheck")
          if ch then refresh() end
        end
      end)
    end
  end
  if changed then refresh() end
end

local function queueRP()
  local T = _G.C_Timer
  if type(T) ~= "table" or type(T.After) ~= "function" then settleRP(); return end
  if rpPending then return end
  rpPending = true
  local ok = pcall(T.After, B.COALESCE_SECONDS, settleRP)
  if not ok then settleRP() end
end

-- Init's per-character work (day rollover and the login read with its stale-baseline
-- check). Runs at Init when the player GUID is readable, otherwise on the first event
-- after it is (the GUID is readable from PLAYER_LOGIN on).
local function startCharacter(t, c)
  if c then rollDay(c) end
  if t.shown and c then
    enterWorld(c, "login")
    refresh()
  end
  scheduleReset() -- arms only while the tracker is on
  scheduleCtA()
end

local function onEvent(_, event, a1, a2)
  local t = state()
  if not t then return end
  logEvent(event, a1, a2)
  -- OpenCalendar during the loading screen may not return; ask once more after the world is in.
  -- Do this before the loginPending early return, which also fires on PLAYER_ENTERING_WORLD.
  if event == "PLAYER_ENTERING_WORLD" and t.shown and not S.calPewRetry then
    S.calPewRetry = true
    if S.calLoads < 8 then openCalendar(_G.C_Calendar or {}) end
  end
  if S.loginPending and (event == "PLAYER_LOGIN" or B.PlayerGUID() or event == "PLAYER_ENTERING_WORLD") then
    S.loginPending = false
    startCharacter(t, charState(t))
    -- The login read already looked at where the player is.
    if event == "PLAYER_LOGIN" or event == "PLAYER_ENTERING_WORLD" then return end
  end
  if not t.shown then return end
  local c = charState(t)
  if not c then return end
  local rolled = rollDay(c)
  local changed = rolled
  if event == "PLAYER_ENTERING_WORLD" then
    enterWorld(c, "world")
    changed = true
  elseif event == "CALENDAR_UPDATE_EVENT_LIST" then
    changed = true
  elseif event == "PLAYER_JOINED_PVP_MATCH" then
    enterWorld(c, "joined")
    changed = true
  elseif event == "PVP_MATCH_COMPLETE" then
    matchComplete(c, a1)
    changed = true
  elseif event == "UPDATE_FACTION" or event == "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" then
    if a1 ~= nil and event == "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" then
      local id = B.PlainNumber(a1)
      if id ~= nil and id ~= B.RANK_FACTION_ID then
        if changed then refresh() end
        return
      end
    end
    queueRP()
    if changed then refresh() end
    return
  elseif event == "PLAYER_REGEN_DISABLED" or event == "PLAYER_REGEN_ENABLED" then
    applyMouse()
    return
  end
  -- Refresh only when a row or the day changed, or on a visit/match event.
  if changed then refresh() end
end

-- ---------------------------------------------------------------- slash
local function clearVisit(c)
  if not c then return end
  c.inBG = false
  c.visitKey = nil
  c.baseline, c.baselineAt, c.jumpFrom, c.dropHeld, c.dropFrom = nil, nil, nil, nil, nil
  -- Also forget the last battleground, so nothing earned later can be credited to it.
  c.lastBG, c.lastBGLabel, c.leftAt = nil, nil, nil
  c.otherAt, c.otherDone = nil, nil
end

-- /pnotes bgtracker [on|off|lock|unlock|reset|resetpos|cap [<n>|reset]]
function ns.BGTracker_Slash(rest)
  local t = state(true)
  if not t then say("The BG Tracker is not ready yet."); return end
  if S.loginPending and B.PlayerGUID() then
    S.loginPending = false
    startCharacter(t, charState(t))
  end
  local c = charState(t)
  local arg = (type(rest) == "string" and rest:match("^(%S*)") or ""):lower()
  local wasShown = t.shown
  if arg == "" then
    t.shown = not t.shown
  elseif arg == "on" then
    t.shown = true
  elseif arg == "off" then
    t.shown = false
  elseif arg == "lock" then
    t.locked = true
  elseif arg == "unlock" then
    t.locked = false
  elseif arg == "reset" or arg == "clear" then
    B.ResetToday(c)
    say("BG Tracker: today's counts cleared.")
  elseif arg == "resetpos" then
    t.pos = nil
    if frame then place(frame) end
    say("BG Tracker moved back to its starting spot.")
  elseif arg == "cap" then
    -- /pnotes bgtracker cap [ <n> | reset | default ]: the Rank Points jump cap (bgTracker.rpJumpCap).
    local val = (type(rest) == "string" and rest:match("^%s*%S+%s+(%S+)") or ""):lower()
    local custom = tonumber(t.rpJumpCap)
    if val == "" then
      if custom and custom > 0 then
        say("BG Tracker Rank Points jump cap: " .. tostring(custom) .. " (custom; default " .. tostring(B.RP_JUMP_CAP) .. "). /pnotes bgtracker cap <n>|reset")
      else
        say("BG Tracker Rank Points jump cap: " .. tostring(B.RP_JUMP_CAP) .. " (default). /pnotes bgtracker cap <n>|reset")
      end
    elseif val == "reset" or val == "default" then
      t.rpJumpCap = nil
      say("BG Tracker Rank Points jump cap reset to the default " .. tostring(B.RP_JUMP_CAP) .. ".")
    else
      local n = tonumber(val)
      if n and n == n and n > 0 and n < math.huge and n == math.floor(n) then
        t.rpJumpCap = n
        say("BG Tracker Rank Points jump cap set to " .. tostring(n) .. ".")
      else
        say("BG Tracker Rank Points jump cap not changed: use a whole number above 0, or reset. /pnotes bgtracker cap <n>|reset")
      end
    end
  elseif arg == "set" then
    slashSet(rest)
  else
    say("Use /pnotes bgtracker on|off|lock|unlock|reset|resetpos|cap [<n>|reset]|set <wsg|ab|ds> <wins> <losses> (reset clears today's counts; resetpos moves it back; cap sets the Rank Points jump cap; set edits today's wins and losses only when they match the recorded Rank Points)")
  end
  if not t.shown then
    -- Turning off: forget the visit and the baseline, so turning it on later never
    -- credits Rank Points earned while it was off.
    if wasShown then clearVisit(c) end
    S.resetToken = S.resetToken + 1 -- cancel the idle daily-reset timer
    S.ctaToken = S.ctaToken + 1 -- cancel the Call to Arms changeover timer
    if frame then
      if dragging then pcall(frame.StopMovingOrSizing, frame); dragging = false end
      showHover(false)
      frame:Hide()
    end
  elseif not wasShown and (arg == "" or arg == "on") then
    -- Turning on: read where the player is and refresh right away.
    if c then rollDay(c); enterWorld(c, "on") end
    scheduleReset()
    scheduleCtA()
  end
  syncEvents()
  refresh()
  if arg == "" or arg == "on" or arg == "off" then
    say("BG Tracker " .. (t.shown and "on" or "off") .. ".")
  elseif arg == "lock" or arg == "unlock" then
    say("BG Tracker " .. (t.locked and "locked (click-through)" or "unlocked (it takes mouse clicks; lock it to let clicks pass through)") .. ".")
  end
end

-- /pnotes bglog [on|off|clear]
function ns.BGLog_Slash(rest)
  local l = logState()
  if not l then say("The BG log is not ready yet."); return end
  local arg = (type(rest) == "string" and rest:match("^(%S*)") or ""):lower()
  if arg == "on" then
    l.on = true
    syncEvents()
    logSnapshot("logOn", "v=" .. tostring(ns.VERSION))
    say("BG log on (" .. tostring(l.max or B.LOG_MAX) .. " entries kept; written on /reload). Play one BG to the end, then /reload. Compare rpTotal= with the season total on the Rank frame.")
  elseif arg == "off" then
    logSnapshot("logOff")
    l.on = false
    syncEvents()
    say("BG log off.")
  elseif arg == "clear" then
    l.log, l.seq = {}, 0
    say("BG log cleared.")
  else
    say("BG log is " .. (l.on and "on" or "off") .. ", " .. tostring(#l.log) .. " entries kept. /pnotes bglog on|off|clear")
  end
end

function ns.BGTracker_Init(a)
  api = a or {}
  root, logDB = nil, nil
  local t = state(true)
  if not t then return end
  logState()
  ev = CreateFrame("Frame")
  ev:SetScript("OnEvent", onEvent)
  syncEvents()
  S.loginPending = false
  if not B.PlayerGUID() and B.NameRealmKey() then
    -- Fresh login before the player GUID can be read: do the character work later, on
    -- the GUID record, not on a second name-realm record.
    S.loginPending = true
    syncEvents()
    if t.shown then scheduleReset(); scheduleCtA() end
    return
  end
  startCharacter(t, charState(t))
end

-- Test/diagnostic view of what is registered (never used by the UI).
function ns.BGTracker_RegisteredEvents()
  local out = {}
  for e in pairs(registered) do out[#out + 1] = e end
  table.sort(out)
  return out
end

-- ---------------------------------------------------------------- minimap right-click menu (0.18.0)
-- Tim, 19 Dec 2026: "I want to right click the Notes mini map icon, and see the option to turn on/off bg tracker".
-- Right-click on the Notes minimap button used to hide the button. It now opens this small menu of our own
-- frames (never a Blizzard dropdown, own color textures, no template), with:
--   "BG Tracker: On" / "BG Tracker: Off"  (the current state; a click toggles it through the same
--                                          ns.BGTracker_Slash("") path that /pnotes bgtracker uses)
--   "Edit BG Tracker..."
--   "Hide minimap button"                (the old right-click action, kept as a menu option)
-- 0.20.0: quick-jump rows that call the existing open or toggle paths:
--   Quests, BIS, Mining route: On/Off, Errors, Settings.
-- Closes on: picking an item, a second right-click on the button, a click outside (GLOBAL_MOUSE_DOWN,
-- registered only while shown), Escape (listed in UISpecialFrames, appended), and when the button hides.
-- 0.19.1: a press on the menu or a menu row must not hide the menu before LeftButtonUp OnClick.
-- Never takes keyboard focus (no edit box) and calls no protected API.
local MM_NAME = "ForeverPriceNotesMinimapMenu"
local MM_W, MM_ROW_H, MM_PAD = 176, 20, 6
local mm, mmRows, mmDismiss, mmOwner, mmClosedByOwner = nil, {}, nil, nil, false
local mmClosedByOwnerAt = nil
local MM_REOPEN_GUARD = 0.5

local function mmPlain(v)
  if B.IsSecret and B.IsSecret(v) then return nil end
  return v
end

local function mmShown()
  local t = state()
  return (t and t.shown) == true
end

local function mmMiningOn()
  local d = ns.Mining_DB and ns.Mining_DB()
  if type(d) ~= "table" and ns.Mining_InitDB then
    pcall(ns.Mining_InitDB)
    d = ns.Mining_DB and ns.Mining_DB()
  end
  if type(d) ~= "table" then return true end
  return d.enabled ~= false
end

function ns.BGTracker_IsShown()
  return mmShown()
end

local function mmOver(f)
  if not f then return false end
  -- Prefer the frame's own IsMouseOver: on Forever / 12.0.1, MouseIsOver can be
  -- missing or return false while the cursor is still over our menu row.
  if type(f.IsMouseOver) == "function" then
    local ok, v = pcall(f.IsMouseOver, f)
    if ok and mmPlain(v) == true then return true end
  end
  if type(_G.MouseIsOver) ~= "function" then return false end
  local ok, v = pcall(_G.MouseIsOver, f)
  return ok and mmPlain(v) == true
end

-- Cursor inside f:GetRect() after dividing GetCursorPosition by f:GetEffectiveScale().
-- Used when IsMouseOver / MouseIsOver miss a press on our own menu.
local function mmCursorIn(f)
  if not f then return false end
  if type(_G.GetCursorPosition) ~= "function" then return false end
  local okC, cx, cy = pcall(_G.GetCursorPosition)
  if not okC then return false end
  cx, cy = tonumber(mmPlain(cx)), tonumber(mmPlain(cy))
  if not cx or not cy then return false end
  if type(f.GetEffectiveScale) ~= "function" then return false end
  local okS, scale = pcall(f.GetEffectiveScale, f)
  scale = okS and tonumber(mmPlain(scale)) or nil
  if not scale or scale <= 0 then return false end
  cx, cy = cx / scale, cy / scale
  if type(f.GetRect) ~= "function" then return false end
  local okR, left, bottom, width, height = pcall(f.GetRect, f)
  if not okR then return false end
  left = tonumber(mmPlain(left))
  bottom = tonumber(mmPlain(bottom))
  width = tonumber(mmPlain(width))
  height = tonumber(mmPlain(height))
  if not (left and bottom and width and height) then return false end
  return cx >= left and cx <= (left + width) and cy >= bottom and cy <= (bottom + height)
end

-- True when the press is on the menu frame, any menu row, or inside the menu rect.
-- GLOBAL_MOUSE_DOWN must not hide the menu before the row's LeftButtonUp OnClick.
local function mmOverMenu(f)
  if mmOver(f) then return true end
  for i = 1, #mmRows do
    if mmOver(mmRows[i]) then return true end
  end
  return mmCursorIn(f)
end

local function mmNow()
  if type(_G.GetTime) == "function" then
    local ok, t = pcall(_G.GetTime)
    t = ok and tonumber(mmPlain(t)) or nil
    if t then return t end
  end
  return 0
end

local function mmClearClosedByOwner()
  mmClosedByOwner = false
  mmClosedByOwnerAt = nil
end

local function mmMarkClosedByOwner()
  mmClosedByOwner = true
  mmClosedByOwnerAt = mmNow()
  if mmDismiss then pcall(mmDismiss.RegisterEvent, mmDismiss, "GLOBAL_MOUSE_UP") end
end

-- Same-click reopen guard expires after MM_REOPEN_GUARD seconds, so a drag-off
-- that never delivers OnClick cannot swallow the next right-click.
local function mmClosedByOwnerActive()
  if not mmClosedByOwner then return false end
  local at = tonumber(mmClosedByOwnerAt)
  local now = mmNow()
  if at and now and (now - at) > MM_REOPEN_GUARD then
    mmClearClosedByOwner()
    return false
  end
  return true
end

local function mmClose()
  if mm and mm:IsShown() then mm:Hide() end
end

local function mmListen(on)
  if not mmDismiss then return end
  if on then
    pcall(mmDismiss.RegisterEvent, mmDismiss, "GLOBAL_MOUSE_DOWN")
  else
    pcall(mmDismiss.UnregisterEvent, mmDismiss, "GLOBAL_MOUSE_DOWN")
  end
end

local function mmItems()
  return {
    { id = "bgtracker", label = "BG Tracker: " .. (mmShown() and "On" or "Off"), on = mmShown() },
    { id = "bgedit", label = "Edit BG Tracker..." },
    { id = "quests", label = "Quests" },
    { id = "bis", label = "BIS" },
    { id = "mining", label = "Mining route: " .. (mmMiningOn() and "On" or "Off"), on = mmMiningOn() },
    { id = "errors", label = "Errors" },
    { id = "settings", label = "Settings" },
    { id = "hide", label = "Hide minimap button" },
  }
end

local function mmPaint()
  for i, it in ipairs(mmItems()) do
    local row = mmRows[i]
    if row then
      row.fpnId = it.id
      row.fs:SetText(it.label)
      if row.fs.SetTextColor then
        if (it.id == "bgtracker" or it.id == "mining") and it.on then
          pcall(row.fs.SetTextColor, row.fs, 0.3, 1, 0.3)
        else
          pcall(row.fs.SetTextColor, row.fs, 1, 1, 1)
        end
      end
    end
  end
end

local function mmPick(id)
  local owner = mmOwner
  mmClose()
  if id == "bgtracker" then
    -- Same toggle path as /pnotes bgtracker with no argument (and the Settings row).
    ns.BGTracker_Slash("")
  elseif id == "bgedit" then
    if ns.BGTracker_OpenEditor then ns.BGTracker_OpenEditor() end
  elseif id == "hide" then
    if owner and owner.fpnHideSelf then owner.fpnHideSelf() end
  elseif id == "quests" then
    -- Quests_Open uses the tab's showWindow hook, which exists after the Notes
    -- window is built. Build/show Notes first so a minimap jump works even if
    -- the window was never opened this session.
    if ns.Notes_ShowWindow then ns.Notes_ShowWindow("quests") end
    if ns.Quests_Open then ns.Quests_Open() end
  elseif id == "bis" then
    if ns.BIS_Show then ns.BIS_Show() end
  elseif id == "mining" then
    -- Same on/off path as /fmine on|off (and the Settings mining route row).
    if ns.Mining_Slash then ns.Mining_Slash(mmMiningOn() and "off" or "on") end
  elseif id == "errors" then
    if ns.Notes_ShowWindow then ns.Notes_ShowWindow("errors") end
    if ns.Errors_Open then ns.Errors_Open() end
  elseif id == "settings" then
    if ns.Settings_Open then ns.Settings_Open() end
  end
end

-- Keep the menu on screen: sit just below the minimap button, then clamp.
-- Prefer owner:GetRect() so the menu does not cover the button and swallow a
-- second right-click. Fall back to the cursor only when GetRect is nil or secret.
local function mmPlace(owner)
  mm:ClearAllPoints()
  local cx, cy
  local scale = 1
  if _G.UIParent and _G.UIParent.GetEffectiveScale then
    local ok, s = pcall(_G.UIParent.GetEffectiveScale, _G.UIParent)
    s = ok and tonumber(mmPlain(s)) or nil
    if s and s > 0 then scale = s end
  end
  if owner and type(owner.GetRect) == "function" then
    local ok, left, bottom = pcall(owner.GetRect, owner)
    if ok then
      left, bottom = tonumber(mmPlain(left)), tonumber(mmPlain(bottom))
      if left and bottom then
        local ownerScale = scale
        if type(owner.GetEffectiveScale) == "function" then
          local okS, s = pcall(owner.GetEffectiveScale, owner)
          s = okS and tonumber(mmPlain(s)) or nil
          if s and s > 0 then ownerScale = s end
        end
        cx = left * ownerScale / scale
        cy = bottom * ownerScale / scale
      end
    end
  end
  if not (cx and cy) then
    if type(_G.GetCursorPosition) == "function" then
      local ok, x, y = pcall(_G.GetCursorPosition)
      if ok then cx, cy = tonumber(mmPlain(x)), tonumber(mmPlain(y)) end
    end
    if cx and cy then cx, cy = cx / scale, cy / scale end
  end
  if cx and cy and _G.UIParent then
    local sw = _G.UIParent.GetWidth and tonumber(mmPlain(_G.UIParent:GetWidth())) or nil
    local sh = _G.UIParent.GetHeight and tonumber(mmPlain(_G.UIParent:GetHeight())) or nil
    local w, h = mm:GetWidth() or MM_W, mm:GetHeight() or 0
    if not (sw and sw > 0) then sw = nil end
    if not (sh and sh > 0) then sh = nil end
    if sw and cx + w > sw then cx = math.max(0, sw - w) end
    if sh and cy > sh then cy = sh end
    if cy - h < 0 then cy = h end
    if cx < 0 then cx = 0 end
    mm:SetPoint("TOPLEFT", _G.UIParent, "BOTTOMLEFT", cx, cy)
  elseif owner then
    mm:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, 0)
  end
end

local function mmBuild(owner)
  if mm then return mm end
  local f = CreateFrame("Frame", MM_NAME, _G.UIParent)
  local items = mmItems()
  f:SetWidth(MM_W)
  f:SetHeight(2 * MM_PAD + #items * MM_ROW_H)
  if f.SetFrameStrata then pcall(f.SetFrameStrata, f, "FULLSCREEN_DIALOG") end
  if f.SetClampedToScreen then pcall(f.SetClampedToScreen, f, true) end
  if f.EnableMouse then f:EnableMouse(true) end
  f:Hide()
  local border = f:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints(f)
  fill(border, 0.45, 0.38, 0.2, 1)
  local bg = f:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  fill(bg, 0.08, 0.08, 0.10, 0.97)
  for i = 1, #items do
    local row = CreateFrame("Button", nil, f)
    row:SetHeight(MM_ROW_H)
    row:SetPoint("TOPLEFT", f, "TOPLEFT", MM_PAD, -MM_PAD - (i - 1) * MM_ROW_H)
    row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -MM_PAD, -MM_PAD - (i - 1) * MM_ROW_H)
    if row.RegisterForClicks then pcall(row.RegisterForClicks, row, "LeftButtonUp", "RightButtonUp") end
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(row)
    fill(hl, 1, 1, 1, 0.12)
    local fs = row:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", row, "LEFT", 6, 0)
    if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
    row.fs = fs
    row:SetScript("OnClick", function(self)
      if self.fpnId then mmPick(self.fpnId) end
    end)
    mmRows[i] = row
  end
  mmDismiss = CreateFrame("Frame")
  mmDismiss:SetScript("OnEvent", function(_, event, button)
    if event == "GLOBAL_MOUSE_UP" then
      -- Release off the button: the matching OnClick will not fire, so drop the guard.
      if mmClosedByOwner and not mmOver(mmOwner) then mmClearClosedByOwner() end
      if not mmClosedByOwner then pcall(mmDismiss.UnregisterEvent, mmDismiss, "GLOBAL_MOUSE_UP") end
      return
    end
    if event ~= "GLOBAL_MOUSE_DOWN" or not f:IsShown() then return end
    if mmOverMenu(f) then return end
    -- A right press on the minimap button itself: remember it, so the right-click that
    -- follows (OnClick on mouse up) closes the menu instead of opening it again.
    -- A left press must not leave that flag set, or the next right-click cannot open.
    local btn = mmPlain(button)
    if (btn == nil or btn == "RightButton") and mmOver(mmOwner) then
      mmMarkClosedByOwner()
    else
      mmClearClosedByOwner()
    end
    mmClose()
  end)
  f:SetScript("OnShow", function() mmListen(true) end)
  f:SetScript("OnHide", function() mmListen(false) end)
  if owner and owner.HookScript then
    pcall(owner.HookScript, owner, "OnHide", function() mmClose() end)
    -- Drag-off after a right press: OnClick never fires, so clear the reopen guard.
    pcall(owner.HookScript, owner, "OnLeave", function() mmClearClosedByOwner() end)
  end
  if type(_G.UISpecialFrames) == "table" then
    local present = false
    for i = 1, #_G.UISpecialFrames do
      if _G.UISpecialFrames[i] == MM_NAME then present = true end
    end
    if not present then _G.UISpecialFrames[#_G.UISpecialFrames + 1] = MM_NAME end
  end
  mm = f
  return f
end

-- Right-button press on the minimap button (Core.lua OnMouseDown). If the menu is open, this press
-- closes it, and the right-click that follows on mouse up must not open it again.
function ns.MinimapMenu_OwnerMouseDown(button)
  if button ~= nil and button ~= "RightButton" then return end
  if mm and mm:IsShown() then
    mmMarkClosedByOwner()
    mmClose()
  end
end

-- Called by the Notes minimap button on right-click (Core.lua). Returns true when handled;
-- false lets Core.lua fall back to the old right-click action (hide the button).
function ns.MinimapMenu_Toggle(owner)
  if not owner then return false end
  local ok, err = pcall(function()
    mmOwner = owner
    local f = mmBuild(owner)
    if mmClosedByOwnerActive() then
      mmClearClosedByOwner()
      mmClose()
      return
    end
    if f:IsShown() then
      mmClose()
      return
    end
    mmPaint()
    mmPlace(owner)
    f:Show()
    if _G.GameTooltip and _G.GameTooltip.Hide then pcall(_G.GameTooltip.Hide, _G.GameTooltip) end
    if ns.RaiseMenu then ns.RaiseMenu(f) end
  end)
  if not ok then
    say("Notes minimap menu failed: " .. tostring(err))
    return false
  end
  return true
end

function ns.MinimapMenu_IsShown()
  return (mm and mm:IsShown()) == true
end

function ns.MinimapMenu_Close()
  -- Left-click on the button closes the menu through this path. Clear the right-click
  -- reopen guard so a later right-click can open the menu again.
  mmClearClosedByOwner()
  mmClose()
end

-- Test view of the menu's item labels (never used by the UI).
function ns.MinimapMenu_Labels()
  local out = {}
  for i, row in ipairs(mmRows) do if row.fs then out[i] = row.fs:GetText() end end
  return out
end

-- ---------------------------------------------------------------- record editor (validated W/L edit)
-- Tim, 23 Dec 2026: edit the BG Tracker record, but do not save it when the record does not agree
-- with the Rank Points gained. Two ways in: /pnotes bgtracker set <wsg|ab|ds> <wins> <losses>, and
-- "Edit BG Tracker..." in the Notes minimap right-click menu, which opens this small popup.
-- Validation lives in BGTrackerLogic.lua (B.ValidateEdit / B.ApplyEdits): non-Call to Arms 100 per
-- win and 25 per loss, active Call to Arms BG 150 / 35, must equal today's recorded Rank Points.
-- On a Tuesday changeover day the BG that joined or left Call to Arms may mix those rates.
-- Rules kept: own frames only; every EditBox SetAutoFocus(false); SetFocus only from a box's own
-- OnMouseDown (lesson 19); Escape on a box clears focus, Escape again closes (UISpecialFrames);
-- closes on Cancel, Save, and Escape; no protected API; edit box text read through issecretvalue.

-- Seconds until the next daily reset, or nil when the API is missing.
local function editResetSeconds()
  local D = _G.C_DateAndTime
  if type(D) ~= "table" then return nil end
  return B.CallPlain(D.GetSecondsUntilDailyReset)
end

-- Today's character record with the daily rollover applied, the active Call to Arms key,
-- and the Tuesday changeover split keys (nil on a normal day).
local function editContext()
  local t = state()
  if not t then return nil end
  local c = charState(t)
  local rolled = false
  if c then rolled = rollDay(c) end
  local cta = updateCtA()
  local split = B.EditChangeoverKeys(realmNow(), editResetSeconds())
  return c, cta, t, rolled, split
end

-- /pnotes bgtracker set <wsg|ab|ds> <wins> <losses>
slashSet = function(rest)
  local tokens = {}
  for tok in tostring(rest or ""):gmatch("%S+") do tokens[#tokens + 1] = tok end
  -- tokens[1] is "set"
  local usage = "Use /pnotes bgtracker set <wsg|ab|ds> <wins> <losses>"
  if #tokens ~= 4 then
    say("Not saved: " .. usage)
    return
  end
  local c, cta, _, _, split = editContext()
  if not c then say("The BG Tracker is not ready yet."); return end
  local key = B.EditKey(tokens[2])
  if not key then
    local shown = tokens[2]:gsub("[^%w]", ""):sub(1, 20)
    say("Not saved: unknown battleground \"" .. shown .. "\". Use wsg, ab or ds (Alterac Valley is never tracked).")
    return
  end
  local ok, msgs = B.ApplyEdits(c, { { key = key, wins = tokens[3], losses = tokens[4] } }, cta, split)
  for _, m in ipairs(msgs) do say(m) end
  if ok then refresh() end
end

local ED_NAME = "ForeverPriceNotesBGTrackerEdit"
local ED_W, ED_H = 380, 278
local ED_ROW_H = 28
local ED_STATUS_H = 60 -- three concise invalid-row lines above Save/Cancel
local ed, edRows, edStatus, edSave, edCancel, edTitle
local edLoaded = {}   -- [key] = { wins = , losses = , rp = } as loaded when the popup opened
local edLoading = false
local edCta, edSplit -- Call to Arms read once on load (and again on Save), not on every keystroke
local edLoad -- forward: daily reset while the popup is open reloads the rows

local function edText(box)
  if not box or not box.GetText then return "" end
  local ok, v = pcall(box.GetText, box)
  if not ok then return "" end
  v = B.Plain(v)
  if type(v) ~= "string" then return "" end
  return v
end

local function edColor(fs, r, g, b)
  if fs and fs.SetTextColor then pcall(fs.SetTextColor, fs, r, g, b) end
end

local function edButton(parent, label, w)
  local b = CreateFrame("Button", nil, parent)
  b:SetWidth(w)
  b:SetHeight(22)
  if b.RegisterForClicks then pcall(b.RegisterForClicks, b, "LeftButtonUp") end
  local border = b:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints(b)
  fill(border, 0.45, 0.38, 0.2, 1)
  local bg = b:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
  fill(bg, 0.16, 0.16, 0.19, 1)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetPoint("TOPLEFT", b, "TOPLEFT", 1, -1)
  hl:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -1, 1)
  fill(hl, 1, 1, 1, 0.12)
  local fs = b:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontHighlightSmall")
  fs:SetPoint("CENTER", b, "CENTER", 0, 0)
  fs:SetText(label)
  b.fs = fs
  return b
end

local function edSetEnabled(b, on)
  if not b then return end
  if on then
    if b.Enable then b:Enable() end
    edColor(b.fs, 1, 0.82, 0)
  else
    if b.Disable then b:Disable() end
    edColor(b.fs, 0.5, 0.5, 0.5)
  end
end

local function edBox(parent)
  local holder = CreateFrame("Frame", nil, parent)
  holder:SetWidth(46)
  holder:SetHeight(20)
  local border = holder:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints(holder)
  fill(border, 0.40, 0.36, 0.26, 1)
  local bg = holder:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", holder, "TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -1, 1)
  fill(bg, 0.03, 0.03, 0.04, 1)
  local box = CreateFrame("EditBox", nil, holder)
  box:SetPoint("TOPLEFT", holder, "TOPLEFT", 4, -1)
  box:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -4, 1)
  box:SetAutoFocus(false) -- lesson 19: never take keyboard focus on open
  if box.SetNumeric then pcall(box.SetNumeric, box, true) end
  if box.SetMaxLetters then pcall(box.SetMaxLetters, box, 3) end
  fontObject(box, "GameFontHighlightSmall")
  if box.SetJustifyH then pcall(box.SetJustifyH, box, "CENTER") end
  if box.EnableMouse then box:EnableMouse(true) end
  holder.box = box
  return holder, box
end

-- Rows whose typed wins or losses differ from what was loaded.
local function edChangedRows()
  local out = {}
  for _, key in ipairs(B.ORDER) do
    local row = edRows[key]
    local loaded = edLoaded[key]
    if row and loaded then
      local w, l = edText(row.winBox), edText(row.lossBox)
      local wn, ln = B.ParseCount(w), B.ParseCount(l)
      local same = wn ~= nil and ln ~= nil and wn == loaded.wins and ln == loaded.losses
      if not same then out[#out + 1] = { key = key, wins = w, losses = l } end
    end
  end
  return out
end

-- Character record with the daily rollover applied. Does not re-read Call to Arms.
local function edChar()
  local t = state()
  if not t then return nil end
  local c = charState(t)
  if not c then return nil end
  local rolled = rollDay(c)
  return c, rolled
end

-- Live status line and Save state. Returns the changed rows and whether every one is valid.
local function edValidate()
  local c, rolled = edChar()
  if rolled and not edLoading and ed and ed.IsShown and ed:IsShown() then
    -- Daily reset while the popup is open: reload Saved / Rank Points from the new day.
    edLoad()
    return edChangedRows(), true
  end
  local changed = edChangedRows()
  local lines, allOk = {}, true
  for _, e in ipairs(changed) do
    local ok, info, why = B.EditPopupWhy(c, e.key, e.wins, e.losses, edCta, edSplit)
    if ok then
      local _, _, rp = B.EditRow(c, e.key)
      local _, _, isCta = B.EditRates(e.key, edCta, edSplit)
      local wins = info and info.wins or B.ParseCount(e.wins)
      local losses = info and info.losses or B.ParseCount(e.losses)
      lines[#lines + 1] = "|cff33ff33" .. B.KNOWN[e.key].label .. " " .. tostring(wins) .. "-" .. tostring(losses)
        .. (isCta and " (Call to Arms)" or "") .. " matches " .. B.Comma(rp) .. " Rank Points.|r"
    else
      allOk = false
      lines[#lines + 1] = "|cffff4040" .. tostring(why) .. "|r"
    end
  end
  if edStatus then
    if #changed == 0 then
      edStatus:SetText("|cffaaaaaaChange wins or losses. A record saves only when it matches today's Rank Points.|r")
    else
      edStatus:SetText(table.concat(lines, "\n"))
    end
  end
  edSetEnabled(edSave, #changed > 0 and allOk)
  return changed, allOk
end

edLoad = function()
  local c, cta, _, _, split = editContext()
  edCta, edSplit = cta, split
  edLoading = true
  edLoaded = {}
  for _, key in ipairs(B.ORDER) do
    local row = edRows[key]
    local w, l, rp = B.EditRow(c, key)
    w, l, rp = w or 0, l or 0, rp or 0
    edLoaded[key] = { wins = w, losses = l, rp = rp }
    local _, _, isCta = B.EditRates(key, cta, split)
    row.name:SetText(B.KNOWN[key].label .. (isCta and "  (Call to Arms)" or ""))
    if isCta then edColor(row.name, CTA_R, CTA_G, CTA_B) else edColor(row.name, 1, 1, 1) end
    row.record:SetText(tostring(w) .. "-" .. tostring(l))
    row.rp:SetText(B.Comma(rp))
    if row.winBox:GetText() ~= tostring(w) then row.winBox:SetText(tostring(w)) end
    if row.lossBox:GetText() ~= tostring(l) then row.lossBox:SetText(tostring(l)) end
    if row.winBox.SetCursorPosition then pcall(row.winBox.SetCursorPosition, row.winBox, 0) end
    if row.lossBox.SetCursorPosition then pcall(row.lossBox.SetCursorPosition, row.lossBox, 0) end
  end
  edLoading = false
  edValidate()
end

local function edClose()
  if ed and ed:IsShown() then ed:Hide() end
end

local function edSaveClick()
  local changed = edValidate()
  if #changed == 0 then return end
  local c, cta, _, _, split = editContext()
  if not c then say("The BG Tracker is not ready yet."); return end
  edCta, edSplit = cta, split
  local ok, msgs = B.ApplyEdits(c, changed, cta, split)
  if not ok then
    for _, m in ipairs(msgs) do say(m) end
    edValidate()
    return
  end
  for _, m in ipairs(msgs) do say(m) end
  edClose()
  refresh() -- HUD updates right away
end

local function edBuild()
  if ed then return ed end
  if type(_G.CreateFrame) ~= "function" or not _G.UIParent then return nil end
  local f = CreateFrame("Frame", ED_NAME, _G.UIParent)
  f:SetWidth(ED_W)
  f:SetHeight(ED_H)
  f:SetPoint("CENTER", _G.UIParent, "CENTER", 0, 80)
  if f.SetFrameStrata then pcall(f.SetFrameStrata, f, "DIALOG") end
  if f.SetClampedToScreen then pcall(f.SetClampedToScreen, f, true) end
  if f.EnableMouse then f:EnableMouse(true) end
  if f.SetMovable then f:SetMovable(true) end
  f:Hide()
  local border = f:CreateTexture(nil, "BACKGROUND")
  border:SetAllPoints(f)
  fill(border, 0.45, 0.38, 0.2, 1)
  local bg = f:CreateTexture(nil, "BORDER")
  bg:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  bg:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  fill(bg, 0.08, 0.08, 0.10, 0.97)

  -- Title bar: drag handle only.
  local titleBar = CreateFrame("Frame", nil, f)
  titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -1, -1)
  titleBar:SetHeight(24)
  if titleBar.EnableMouse then titleBar:EnableMouse(true) end
  if titleBar.RegisterForDrag then titleBar:RegisterForDrag("LeftButton") end
  titleBar:SetScript("OnDragStart", function() pcall(f.StartMoving, f) end)
  titleBar:SetScript("OnDragStop", function() pcall(f.StopMovingOrSizing, f) end)
  edTitle = titleBar:CreateFontString(nil, "OVERLAY")
  fontObject(edTitle, "GameFontNormal")
  edTitle:SetPoint("LEFT", titleBar, "LEFT", 11, 0)
  edTitle:SetText("Edit BG Tracker (today)")

  local hint = f:CreateFontString(nil, "OVERLAY")
  fontObject(hint, "GameFontHighlightSmall")
  hint:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -28)
  hint:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -28)
  if hint.SetJustifyH then hint:SetJustifyH("LEFT") end
  edColor(hint, 0.7, 0.7, 0.7)
  hint:SetText("Normal: 100 per win, 25 per loss. Call to Arms: 150 per win, 35 per loss.")

  -- Column headers
  local cols = {
    { text = "BG", x = 12 },
    { text = "Saved", x = 150 },
    { text = "Rank Points", x = 200 },
    { text = "Wins", x = 278 },
    { text = "Losses", x = 328 },
  }
  for _, col in ipairs(cols) do
    local fs = f:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontNormalSmall")
    fs:SetPoint("TOPLEFT", f, "TOPLEFT", col.x, -50)
    fs:SetText(col.text)
  end

  edRows = {}
  local boxes = {}
  for i, key in ipairs(B.ORDER) do
    local y = -66 - (i - 1) * ED_ROW_H
    local row = {}
    row.name = f:CreateFontString(nil, "OVERLAY")
    fontObject(row.name, "GameFontHighlight")
    row.name:SetPoint("TOPLEFT", f, "TOPLEFT", 12, y - 4)
    row.record = f:CreateFontString(nil, "OVERLAY")
    fontObject(row.record, "GameFontHighlightSmall")
    row.record:SetPoint("TOPLEFT", f, "TOPLEFT", 150, y - 5)
    row.rp = f:CreateFontString(nil, "OVERLAY")
    fontObject(row.rp, "GameFontHighlightSmall")
    row.rp:SetPoint("TOPLEFT", f, "TOPLEFT", 200, y - 5)
    local wh, wb = edBox(f)
    wh:SetPoint("TOPLEFT", f, "TOPLEFT", 274, y)
    local lh, lb = edBox(f)
    lh:SetPoint("TOPLEFT", f, "TOPLEFT", 324, y)
    row.winBox, row.lossBox = wb, lb
    boxes[#boxes + 1] = wb
    boxes[#boxes + 1] = lb
    edRows[key] = row
  end

  for _, box in ipairs(boxes) do
    box:SetScript("OnTextChanged", function()
      if not edLoading then edValidate() end
    end)
    box:SetScript("OnEscapePressed", function(self)
      if self.ClearFocus then self:ClearFocus() end
    end)
    box:SetScript("OnEnterPressed", function(self)
      if self.ClearFocus then self:ClearFocus() end
    end)
    -- Clicking the box is the only way it takes focus (lesson 19).
    box:SetScript("OnMouseDown", function(self)
      if self.SetFocus then self:SetFocus() end
    end)
  end

  edStatus = f:CreateFontString(nil, "OVERLAY")
  fontObject(edStatus, "GameFontHighlightSmall")
  edStatus:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -156)
  edStatus:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -156)
  edStatus:SetHeight(ED_STATUS_H)
  if edStatus.SetJustifyH then edStatus:SetJustifyH("LEFT") end
  if edStatus.SetJustifyV then pcall(edStatus.SetJustifyV, edStatus, "TOP") end
  if edStatus.SetWordWrap then pcall(edStatus.SetWordWrap, edStatus, true) end

  edSave = edButton(f, "Save", 80)
  edSave:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -100, 12)
  edSave:SetScript("OnClick", edSaveClick)
  edCancel = edButton(f, "Cancel", 80)
  edCancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 12)
  edCancel:SetScript("OnClick", function() edClose() end)
  edColor(edCancel.fs, 1, 1, 1)

  f:SetScript("OnHide", function()
    for _, box in ipairs(boxes) do
      if box.ClearFocus then pcall(box.ClearFocus, box) end
    end
  end)

  if type(_G.UISpecialFrames) == "table" then
    local present = false
    for i = 1, #_G.UISpecialFrames do
      if _G.UISpecialFrames[i] == ED_NAME then present = true end
    end
    if not present then _G.UISpecialFrames[#_G.UISpecialFrames + 1] = ED_NAME end
  end
  ed = f
  return f
end

function ns.BGTracker_OpenEditor()
  local ok, err = pcall(function()
    local c = editContext()
    if not c then say("The BG Tracker is not ready yet."); return end
    local f = edBuild()
    if not f then return end
    edLoad()
    f:Show()
  end)
  if not ok then say("BG Tracker editor failed: " .. tostring(err)) end
end

function ns.BGTracker_EditorShown()
  return (ed and ed:IsShown()) == true
end

