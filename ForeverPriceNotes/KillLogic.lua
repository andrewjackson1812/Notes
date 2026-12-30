-- ForeverPriceNotes KillLogic.lua (0.3.2): pure Lua 5.1 kill-tracker logic
-- (no WoW APIs). Saved data shape, row edits, and the kill-credit merger.
--
-- Saved data lives only in ForeverPriceNotesDB.kills and .killlog; nothing
-- here reads or writes tabs, notes text, or pins (lesson 9).
--
-- Kill-credit rule (what counts as Tim's kill):
--   A kill of a tracked mob counts once when the game gives Tim credit for
--   it, seen by any of these signals:
--     xp     CHAT_MSG_COMBAT_XP_GAIN "<mob> dies, you gain N experience"
--            (only Tim gets this line, solo or with group credit)
--     death  a target/nameplate/focus unit with that name that the addon saw
--            alive dies while it is not tap-denied (tagged by Tim or his
--            group) and Tim was in combat in the last few seconds
--     died   UNIT_DIED for a GUID the addon saw on such a unit
--     party  PARTY_KILL whose attacker is Tim, his pet, or a party/raid member
--   One mob death can raise several signals; they are merged into one kill:
--   same GUID (when the GUID is readable) is always one kill; without a GUID,
--   a signal joins an open kill of the same name from the last MERGE_WINDOW
--   seconds that does not yet have that kind of signal. Two mobs of the same
--   name that die together still count twice (each signal kind can join a
--   kill only once).

local _, ns = ...

ns.KILL_MAX_ROWS = 8
ns.KILL_MAX_NAME = 64
ns.KILL_MAX_GOAL = 100000
ns.KILL_DEFAULT_GOAL = 100
ns.KILL_MERGE_WINDOW = 2.5

local function trim(s)
  if type(s) ~= "string" then return "" end
  return (s:match("^%s*(.-)%s*$")) or ""
end

-- Mob names compare case-insensitively with runs of spaces folded.
function ns.killKey(name)
  if type(name) ~= "string" then return nil end
  local k = trim(name):gsub("%s+", " "):lower()
  if k == "" then return nil end
  return k
end

function ns.sanitizeMobName(name)
  name = trim(name)
  if name == "" then return nil, "Enter a mob name or target one." end
  if name:find("%c") or name:find("|", 1, true) then
    return nil, "That mob name is not allowed."
  end
  if #name > ns.KILL_MAX_NAME then name = trim(name:sub(1, ns.KILL_MAX_NAME)) end
  return name
end

function ns.sanitizeGoal(v)
  local n = tonumber(v)
  if not n then return nil, "Enter a goal number, like 300." end
  n = math.floor(n)
  if n < 1 then return nil, "The goal must be 1 or more." end
  if n > ns.KILL_MAX_GOAL then n = ns.KILL_MAX_GOAL end
  return n
end

local function normalizeMini(m)
  if type(m) ~= "table" then m = {} end
  local out = { shown = m.shown ~= false }
  if type(m.point) == "string" and m.point:match("^[%u]+$") then out.point = m.point end
  if type(m.relPoint) == "string" and m.relPoint:match("^[%u]+$") then out.relPoint = m.relPoint end
  out.x = tonumber(m.x)
  out.y = tonumber(m.y)
  if not out.point or not out.x or not out.y then
    out.point, out.relPoint, out.x, out.y = nil, nil, nil, nil
  end
  return out
end

-- Normalizes ForeverPriceNotesDB.kills in place and returns it. Touches no
-- other key of db.
function ns.normalizeKills(db)
  if type(db) ~= "table" then return nil end
  local k = db.kills
  if type(k) ~= "table" then k = {} end
  local out = {
    ver = 1,
    on = k.on ~= false,
    mini = normalizeMini(k.mini),
    rows = {},
    nextId = math.max(1, math.floor(tonumber(k.nextId) or 1)),
  }
  local seen = {}
  if type(k.rows) == "table" then
    for i = 1, #k.rows do
      local r = k.rows[i]
      if type(r) == "table" and #out.rows < ns.KILL_MAX_ROWS then
        local name = ns.sanitizeMobName(r.name)
        local id = r.id and tostring(r.id) or nil
        if name and id and id ~= "" and not seen[id] then
          seen[id] = true
          local goal = ns.sanitizeGoal(r.goal) or ns.KILL_DEFAULT_GOAL
          local count = math.floor(tonumber(r.count) or 0)
          if count < 0 then count = 0 end
          out.rows[#out.rows + 1] = {
            id = id, name = name, key = ns.killKey(name),
            on = r.on ~= false, count = count, goal = goal,
          }
          local n = tonumber(id:match("^k(%d+)$"))
          if n and n >= out.nextId then out.nextId = n + 1 end
        end
      end
    end
  end
  -- Same table kept (callers may hold it); only its fields are replaced.
  for key in pairs(k) do k[key] = nil end
  for key, v in pairs(out) do k[key] = v end
  db.kills = k
  return k
end

function ns.killGetRow(kills, id)
  if type(kills) ~= "table" or type(kills.rows) ~= "table" then return nil end
  for i = 1, #kills.rows do
    if kills.rows[i].id == id then return kills.rows[i], i end
  end
  return nil
end

function ns.killFindRowByKey(kills, key)
  if not key or type(kills) ~= "table" then return nil end
  for i = 1, #kills.rows do
    if kills.rows[i].key == key then return kills.rows[i], i end
  end
  return nil
end

function ns.killAddRow(kills, name, goal)
  local clean, err = ns.sanitizeMobName(name)
  if not clean then return nil, err end
  local g = ns.KILL_DEFAULT_GOAL
  if goal ~= nil and goal ~= "" then
    local gg, gerr = ns.sanitizeGoal(goal)
    if not gg then return nil, gerr end
    g = gg
  end
  local key = ns.killKey(clean)
  if ns.killFindRowByKey(kills, key) then return nil, "That mob is already tracked." end
  if #kills.rows >= ns.KILL_MAX_ROWS then
    return nil, "You can track up to " .. ns.KILL_MAX_ROWS .. " mobs."
  end
  local row = { id = "k" .. kills.nextId, name = clean, key = key, on = true, count = 0, goal = g }
  kills.nextId = kills.nextId + 1
  kills.rows[#kills.rows + 1] = row
  return row
end

-- Changes a row's name and/or goal. A new name keeps the count only when it
-- is the same mob (same key); a different mob starts from 0.
function ns.killEditRow(kills, id, name, goal)
  local row = ns.killGetRow(kills, id)
  if not row then return nil, "That row was not found." end
  local newName, newKey = row.name, row.key
  if name ~= nil then
    local clean, err = ns.sanitizeMobName(name)
    if not clean then return nil, err end
    newName, newKey = clean, ns.killKey(clean)
    local other = ns.killFindRowByKey(kills, newKey)
    if other and other ~= row then return nil, "That mob is already tracked." end
  end
  local newGoal = row.goal
  if goal ~= nil and goal ~= "" then
    local g, gerr = ns.sanitizeGoal(goal)
    if not g then return nil, gerr end
    newGoal = g
  end
  if newKey ~= row.key then row.count = 0 end
  row.name, row.key, row.goal = newName, newKey, newGoal
  return row
end

function ns.killRemoveRow(kills, id)
  local _, i = ns.killGetRow(kills, id)
  if not i then return false end
  table.remove(kills.rows, i)
  return true
end

function ns.killResetRow(kills, id)
  local row = ns.killGetRow(kills, id)
  if not row then return false end
  row.count = 0
  return true
end

function ns.killProgress(row)
  if type(row) ~= "table" then return 0 end
  local goal = tonumber(row.goal) or 0
  if goal <= 0 then return 0 end
  local p = (tonumber(row.count) or 0) / goal
  if p < 0 then p = 0 end
  if p > 1 then p = 1 end
  return p
end

-- ---------------------------------------------------------------- XP line
-- Builds a Lua pattern from the client's format string (for example
-- COMBATLOG_XPGAIN_FIRSTPERSON "%s dies, you gain %d experience.") that
-- captures the mob name. Matches the line as a prefix so the rested, group,
-- and raid bonus variants still match. Returns nil for a bad format.
function ns.killXPPattern(fmt)
  if type(fmt) ~= "string" or fmt == "" then return nil end
  local out, i, n, hasName = {}, 1, #fmt, false
  while i <= n do
    local c = fmt:sub(i, i)
    if c == "%" then
      -- %s, %d, %1$s, %2$d, %%
      local spec, len = fmt:match("^%%(%d*%$?[sd%%])()", i)
      if not spec then return nil end
      local kind = spec:sub(-1)
      if kind == "s" then
        out[#out + 1] = "(.+)"
        hasName = true
      elseif kind == "d" then
        out[#out + 1] = "%d+"
        break -- prefix match: stop after the first number
      else
        out[#out + 1] = "%%"
      end
      i = len
    else
      if c:find("^[%^%$%(%)%.%[%]%*%+%-%?]$") then c = "%" .. c end
      out[#out + 1] = c
      i = i + 1
    end
  end
  if not hasName then return nil end
  return "^" .. table.concat(out)
end

ns.KILL_XP_FALLBACK_PATTERN = "^(.+) dies, you gain %d+ experience"

function ns.killNameFromXP(text, patterns)
  if type(text) ~= "string" then return nil end
  for i = 1, #patterns do
    local name = type(patterns[i]) == "string" and text:match(patterns[i]) or nil
    if name and name ~= "" then return name end
  end
  return nil
end

-- ---------------------------------------------------------------- merger
-- merger:signal(kind, key, guid, now) -> isNewKill, mergedWith
--   kind: "xp" | "death" | "died" | "party"; key: ns.killKey(name);
--   guid: readable GUID string or nil.
function ns.newKillMerger(window)
  local m = { window = window or ns.KILL_MERGE_WINDOW, open = {} }
  function m:prune(now)
    local keep = {}
    for i = 1, #self.open do
      local r = self.open[i]
      if now - r.t <= self.window then keep[#keep + 1] = r end
    end
    self.open = keep
  end
  function m:signal(kind, key, guid, now)
    now = tonumber(now) or 0
    self:prune(now)
    if guid then
      for i = 1, #self.open do
        local r = self.open[i]
        if r.guid == guid then
          r.kinds[kind] = true
          return false, r
        end
      end
    end
    if key then
      for i = 1, #self.open do
        local r = self.open[i]
        if r.key == key and not r.kinds[kind] and (r.guid == nil or guid == nil) then
          r.kinds[kind] = true
          if guid then r.guid = guid end
          return false, r
        end
      end
    end
    local r = { t = now, key = key, guid = guid, kinds = { [kind] = true } }
    self.open[#self.open + 1] = r
    return true, r
  end
  return m
end

-- ---------------------------------------------------------------- mob name search (0.3.2)
-- Suggestions for the Mob box. Pure and offline: searches only the list it is
-- given (ns.MOB_NAMES from MobNames.lua, generated from QuestieDB's Forever
-- NPC data). Case-insensitive partial match; spaces are folded like killKey.
-- Order: names that start with the text, then names with a word that starts
-- with it, then names that contain it; alphabetical inside each group.
ns.MOB_SUGGEST_MAX = 8
ns.MOB_SUGGEST_MIN_CHARS = 2
ns.MOB_SUGGEST_MAX_TOTAL = 999

local lowerLists = setmetatable({}, { __mode = "k" })

local function lowerList(list)
  local low = lowerLists[list]
  if low then return low end
  low = {}
  for i = 1, #list do
    local v = list[i]
    low[i] = type(v) == "string" and ((ns.SearchNorm and ns.SearchNorm(v)) or ns.killKey(v) or "") or ""
  end
  lowerLists[list] = low
  return low
end

-- Returns up to max names (exact spelling from the list) and the number of
-- matches (capped at MOB_SUGGEST_MAX_TOTAL).
function ns.mobSearch(list, query, max)
  local out = {}
  if type(list) ~= "table" or type(query) ~= "string" then return out, 0 end
  if #query > ns.KILL_MAX_NAME then query = query:sub(1, ns.KILL_MAX_NAME) end
  if ns.SearchIsEmpty and ns.SearchIsEmpty(query) then return out, 0 end
  local q = ns.SearchQuery and ns.SearchQuery(query) or ns.killKey(query)
  if not q or #q < ns.MOB_SUGGEST_MIN_CHARS then return out, 0 end
  max = math.floor(tonumber(max) or ns.MOB_SUGGEST_MAX)
  if max < 1 then return out, 0 end
  local low = lowerList(list)
  local starts, words, contains, total = {}, {}, {}, 0
  local spaced = " " .. q
  for i = 1, #low do
    local s = low[i]
    local p = (ns.SearchFindNorm and ns.SearchFindNorm(s, q)) or s:find(q, 1, true)
    if p then
      if total < ns.MOB_SUGGEST_MAX_TOTAL then total = total + 1 end
      if (ns.SearchIsPrefix and ns.SearchIsPrefix(s, p)) or p == 1 then
        if #starts < max then starts[#starts + 1] = i end
      elseif s:find(spaced, 1, true) then
        if #words < max then words[#words + 1] = i end
      elseif #contains < max then
        contains[#contains + 1] = i
      end
    end
  end
  local groups = { starts, words, contains }
  for g = 1, 3 do
    local grp = groups[g]
    for j = 1, #grp do
      if #out >= max then return out, total end
      out[#out + 1] = list[grp[j]]
    end
  end
  return out, total
end

-- Close rules for the suggestion list (pure). KillTracker applies the result.
-- Actions: type (with the number of matches), escape, inside, outside, pick,
-- from_target, save, cancel, editor_close, notes_close.
-- Returns newShown, consume (consume = Escape was used to close the list, so
-- the add/edit row stays open).
function ns.mobSuggestHandle(shown, action, count)
  shown = shown and true or false
  if action == "type" then
    return (tonumber(count) or 0) > 0, false
  end
  if action == "escape" then
    return false, shown
  end
  if action == "inside" then
    return shown, false
  end
  if action == "outside" or action == "pick" or action == "from_target" or action == "save"
      or action == "cancel" or action == "editor_close" or action == "notes_close" then
    return false, false
  end
  return shown, false
end

-- A mouse-down over the list or the Mob box keeps the list; anything else
-- closes it.
function ns.mobSuggestClickAction(overList, overBox)
  if overList or overBox then return "inside" end
  return "outside"
end

-- Keyboard selection: 0 = nothing selected; wraps around.
function ns.mobSuggestMove(sel, n, dir)
  n = math.floor(tonumber(n) or 0)
  if n <= 0 then return 0 end
  sel = math.floor(tonumber(sel) or 0) + (dir or 1)
  if sel > n then sel = 1 elseif sel < 1 then sel = n end
  return sel
end
