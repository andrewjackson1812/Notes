-- ForeverPriceNotes GoldLogic.lua (0.3.2, sessions 0.3.6): pure Lua 5.1 gold-tracker logic
-- (no WoW APIs). Saved data shape, chat-line parsing, and session math.
--
-- What a session counts (GoldTracker.lua feeds it):
--   coin   copper from Tim's own money-loot lines (CHAT_MSG_MONEY matched
--          against the client's YOU_LOOT_MONEY / LOOT_MONEY_SPLIT formats).
--          Money from vendors, the auction house, mail and trade never shows
--          up as a money-loot line, so it is never counted as gathered.
--   vend   vendor value of items Tim loots (CHAT_MSG_LOOT matched against
--          LOOT_ITEM_SELF / LOOT_ITEM_SELF_MULTIPLE, x the item's sellPrice).
--          "You receive item" (pushed: quest rewards, purchases, mail) and
--          "You create" lines are not loot and are not counted.
--   ah     cheapest current listing from Forever AH Prices (house 111) x
--          count, only for items that have a listing; the rest are counted
--          as unpriced, never guessed. No auction house cut is taken off.
--   sold   money gained while a vendor window is open (shown separately,
--          not part of the gathered total).
-- Saved data lives only in ForeverPriceNotesDB.gold, .goldlog and (0.3.6)
-- .goldSessions (the saved, named sessions).

local _, ns = ...

ns.GOLD_MIN_RATE_SECS = 60
ns.GOLD_MAX_COPPER = 2 ^ 50

local function num(v)
  v = tonumber(v)
  if not v or v ~= v or v < 0 or v > ns.GOLD_MAX_COPPER then return 0 end
  return math.floor(v)
end

-- Turns a client format string ("You receive loot: %sx%d.") into an anchored
-- Lua pattern plus the capture order. Handles %s, %d and positional %1$s.
function ns.goldFmtToPattern(fmt)
  if type(fmt) ~= "string" or fmt == "" then return nil end
  local out, order = { "^" }, {}
  local i, n, auto = 1, #fmt, 0
  while i <= n do
    local c = fmt:sub(i, i)
    if c == "%" then
      local pos, kind, len
      local a, b = fmt:match("^%%(%d+)%$([sd])", i)
      if a then
        pos, kind, len = tonumber(a), b, #a + 3
      else
        local k = fmt:match("^%%([sd%%])", i)
        if k == "%" then
          out[#out + 1] = "%%"; i = i + 2
        elseif k then
          auto = auto + 1
          pos, kind, len = auto, k, 2
        else
          return nil
        end
      end
      if kind then
        out[#out + 1] = kind == "d" and "(%d+)" or "(.-)"
        order[#order + 1] = { kind = kind, pos = pos }
        i = i + len
      end
    else
      if c:find("[%^%$%(%)%%%.%[%]%*%+%-%?]") then out[#out + 1] = "%" .. c else out[#out + 1] = c end
      i = i + 1
    end
  end
  out[#out + 1] = "$"
  return { pat = table.concat(out), order = order }
end

-- Applies a compiled format; returns the captures in format position order.
function ns.goldMatch(text, compiled)
  if type(text) ~= "string" or type(compiled) ~= "table" then return nil end
  local caps = { text:match(compiled.pat) }
  if #caps == 0 then return nil end
  local byPos = {}
  for j = 1, #compiled.order do
    local o = compiled.order[j]
    byPos[o.pos] = o.kind == "d" and tonumber(caps[j]) or caps[j]
  end
  return byPos
end

-- Item loot line -> itemID, count, link (nil if not Tim's own loot line).
-- pats: list of { compiled, multiple = bool }, MULTIPLE first.
function ns.goldParseLoot(text, pats)
  if type(text) ~= "string" or type(pats) ~= "table" then return nil end
  for i = 1, #pats do
    local p = pats[i]
    local caps = ns.goldMatch(text, p.compiled)
    if caps then
      local link = caps[1]
      local count = p.multiple and tonumber(caps[2]) or 1
      local id = type(link) == "string" and tonumber(link:match("|Hitem:(%d+)")) or nil
      if id and count and count >= 1 and count < 100000 then return id, math.floor(count), link end
      return nil
    end
  end
  return nil
end

-- "1 Gold, 2 Silver, 3 Copper" -> 10203 using the client's GOLD_AMOUNT /
-- SILVER_AMOUNT / COPPER_AMOUNT formats (units = { gold=, silver=, copper= }
-- unanchored patterns). nil if no unit matched.
function ns.goldParseCoins(s, units)
  if type(s) ~= "string" or type(units) ~= "table" then return nil end
  local total, any = 0, false
  local mult = { gold = 10000, silver = 100, copper = 1 }
  for unit, m in pairs(mult) do
    local p = units[unit]
    if p then
      local v = tonumber(s:match(p))
      if v then total = total + v * m; any = true end
    end
  end
  if not any then return nil end
  return total
end

-- Money loot line -> copper (nil if not Tim's own money loot line).
function ns.goldParseMoney(text, pats, units)
  if type(text) ~= "string" or type(pats) ~= "table" then return nil end
  for i = 1, #pats do
    local caps = ns.goldMatch(text, pats[i])
    if caps then return ns.goldParseCoins(caps[1], units) end
  end
  return nil
end

-- Unanchored unit pattern from "%d Gold".
function ns.goldUnitPattern(fmt)
  local c = ns.goldFmtToPattern(fmt)
  if not c then return nil end
  return (c.pat:gsub("^%^", ""):gsub("%$$", ""))
end

ns.GOLD_SESSIONS_MAX = 500
ns.MAX_SESSION_NAME = 80
ns.GOLD_BYITEM_MAX = 300
ns.GOLD_TOP_N = 5
ns.GOLD_RECENT_MAX = 3
-- GOLD_QUICK_PICKS / GOLD_ACTIVITIES are set in GoldInstances.lua (0.3.7).
-- Keep a fallback so older load orders still have the 0.3.6 picks.
ns.GOLD_QUICK_PICKS = ns.GOLD_QUICK_PICKS or { "Dungeon", "Raid", "Run", "Farming", "Questing", "Gathering", "Other" }
ns.GOLD_MIGRATED_NAME = "Last session (0.3.5)"

function ns.goldNewSession()
  return { secs = 0, coin = 0, vend = 0, ah = 0, ahItems = 0, unpriced = 0, items = 0, sold = 0, pending = {}, byItem = {} }
end

-- Plain text only (no control characters or | escapes), at most
-- MAX_SESSION_NAME bytes (80 since 0.3.7), never cut inside a UTF-8 character.
function ns.goldCleanName(name, maxLen)
  if type(name) ~= "string" then return nil end
  maxLen = maxLen or ns.MAX_SESSION_NAME
  name = name:gsub("[%c|]", ""):match("^%s*(.-)%s*$") or ""
  if #name > maxLen then
    local cut = maxLen
    -- step back over UTF-8 continuation bytes so a character is never split
    while cut > 0 do
      local b = name:byte(cut + 1)
      if not b or b < 128 or b >= 192 then break end
      cut = cut - 1
    end
    name = name:sub(1, cut):match("^%s*(.-)%s*$") or ""
  end
  if name == "" then return nil end
  return name
end

local function normByItem(t)
  local out, n = {}, 0
  if type(t) ~= "table" then return out end
  for id, v in pairs(t) do
    id = tonumber(id)
    if id and id > 0 and id == math.floor(id) and type(v) == "table" and n < ns.GOLD_BYITEM_MAX then
      local e = { n = num(v.n), ah = num(v.ah), vend = num(v.vend) }
      if e.n > 0 then out[id] = e; n = n + 1 end
    end
  end
  return out
end

local function normSession(s)
  if type(s) ~= "table" then return nil end
  local out = ns.goldNewSession()
  for _, f in ipairs({ "secs", "coin", "vend", "ah", "ahItems", "unpriced", "items", "sold" }) do out[f] = num(s[f]) end
  if type(s.pending) == "table" then
    for id, c in pairs(s.pending) do
      id = tonumber(id)
      if id and num(c) > 0 then out.pending[id] = num(c) end
    end
  end
  out.started = tonumber(s.started)
  out.ended = tonumber(s.ended)
  out.byItem = normByItem(s.byItem)
  out.zoneID = tonumber(s.zoneID)
  out.zone = ns.goldCleanName(s.zone, 64)
  return out
end
ns.goldNormSession = normSession

-- Normalizes ForeverPriceNotesDB.gold in place. Touches no other key of db.
-- A running segment start is never saved: GoldTracker adds it into secs on
-- logout or /reload.
function ns.normalizeGold(db)
  if type(db) ~= "table" then return nil end
  local g = db.gold
  if type(g) ~= "table" then g = {} end
  local out = { ver = 1, on = g.on == true, cur = normSession(g.cur), last = normSession(g.last) }
  if out.on and not out.cur then out.cur = ns.goldNewSession() end
  if not out.on then out.cur = nil end
  for key in pairs(g) do g[key] = nil end
  for key, v in pairs(out) do g[key] = v end
  db.gold = g
  return g
end

-- Adds looted items. sellPrice nil = not known yet (kept pending);
-- ahPrice nil or <= 0 = no listing (unpriced, never guessed).
function ns.goldAddItem(s, itemID, count, sellPrice, ahPrice)
  if type(s) ~= "table" then return end
  count = num(count)
  if count < 1 then return end
  s.items = s.items + count
  -- 0.3.6: per-item totals for "top items" (at most GOLD_BYITEM_MAX items).
  if type(s.byItem) ~= "table" then s.byItem = {} end
  local e
  if itemID then
    e = s.byItem[itemID]
    if not e then
      local n = 0
      for _ in pairs(s.byItem) do n = n + 1 end
      if n < ns.GOLD_BYITEM_MAX then e = { n = 0, ah = 0, vend = 0 }; s.byItem[itemID] = e end
    end
  end
  if e then e.n = e.n + count end
  if type(sellPrice) == "number" and sellPrice >= 0 then
    s.vend = s.vend + num(sellPrice) * count
    if e then e.vend = e.vend + num(sellPrice) * count end
  elseif itemID then
    s.pending[itemID] = (s.pending[itemID] or 0) + count
  end
  if type(ahPrice) == "number" and ahPrice > 0 then
    s.ah = s.ah + num(ahPrice) * count
    s.ahItems = s.ahItems + count
    if e then e.ah = e.ah + num(ahPrice) * count end
  else
    s.unpriced = s.unpriced + count
  end
end

-- A sell price became known (GET_ITEM_INFO_RECEIVED or a later lookup).
function ns.goldResolvePending(s, itemID, sellPrice)
  if type(s) ~= "table" or type(s.pending) ~= "table" then return false end
  local c = s.pending[itemID]
  if not c or type(sellPrice) ~= "number" or sellPrice < 0 then return false end
  s.vend = s.vend + num(sellPrice) * c
  local e = type(s.byItem) == "table" and s.byItem[itemID]
  if e then e.vend = e.vend + num(sellPrice) * c end
  s.pending[itemID] = nil
  return true
end

function ns.goldAddCoin(s, copper)
  if type(s) ~= "table" then return end
  s.coin = s.coin + num(copper)
end

function ns.goldAddSold(s, copper)
  if type(s) ~= "table" then return end
  s.sold = s.sold + num(copper)
end

function ns.goldElapsed(s, now, segStart)
  if type(s) ~= "table" then return 0 end
  local e = num(s.secs)
  if segStart and now and now > segStart then e = e + (now - segStart) end
  return math.floor(e)
end

-- Copper per hour; nil before GOLD_MIN_RATE_SECS.
function ns.goldRate(copper, secs)
  secs = tonumber(secs) or 0
  if secs < ns.GOLD_MIN_RATE_SECS then return nil end
  return math.floor(num(copper) * 3600 / secs)
end

function ns.goldMoney(c)
  c = num(c)
  local g, s, cc = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  if g > 0 then return string.format("%dg %ds %dc", g, s, cc) end
  if s > 0 then return string.format("%ds %dc", s, cc) end
  return string.format("%dc", cc)
end

function ns.goldTime(secs)
  secs = math.floor(tonumber(secs) or 0)
  if secs < 60 then return secs .. "s" end
  local h, m = math.floor(secs / 3600), math.floor(secs / 60) % 60
  if h > 0 then return string.format("%dh %02dm", h, m) end
  return m .. "m"
end

-- One-line and detailed texts. secs = elapsed seconds.
function ns.goldLine(s, secs, label)
  if type(s) ~= "table" then return "" end
  local base = s.coin + s.vend
  local rate = ns.goldRate(base, secs)
  local ahRate = ns.goldRate(s.coin + s.ah, secs)
  local parts = {
    (label or "Gold") .. " " .. ns.goldTime(secs),
    "coin " .. ns.goldMoney(s.coin),
    "vendor " .. ns.goldMoney(s.vend),
    "AH " .. ns.goldMoney(s.ah) .. (s.unpriced > 0 and (" (" .. s.unpriced .. " unpriced)") or ""),
    (rate and (ns.goldMoney(rate) .. "/h") or "--/h") .. (ahRate and (" (AH " .. ns.goldMoney(ahRate) .. "/h)") or ""),
  }
  return table.concat(parts, " | ")
end

function ns.goldMiniLine(s, secs)
  if type(s) ~= "table" then return "" end
  local rate = ns.goldRate(s.coin + s.vend, secs)
  return string.format("Gold %s: %s", ns.goldTime(secs), rate and (ns.goldMoney(rate) .. "/h") or ns.goldMoney(s.coin + s.vend))
end

function ns.goldDetail(s, secs)
  if type(s) ~= "table" then return {} end
  local pend = 0
  for _, c in pairs(s.pending or {}) do pend = pend + c end
  local lines = {
    "Time: " .. ns.goldTime(secs),
    "Coin looted: " .. ns.goldMoney(s.coin),
    "Items looted: " .. s.items .. " (vendor value " .. ns.goldMoney(s.vend) .. (pend > 0 and (", " .. pend .. " waiting for a sell price") or "") .. ")",
    "AH value: " .. ns.goldMoney(s.ah) .. " for " .. s.ahItems .. (s.ahItems == 1 and " item with a listing; " or " items with a listing; ") .. s.unpriced .. " unpriced",
    "Coin + vendor value: " .. ns.goldMoney(s.coin + s.vend) .. (ns.goldRate(s.coin + s.vend, secs) and (" (" .. ns.goldMoney(ns.goldRate(s.coin + s.vend, secs)) .. "/h)") or ""),
    "Coin + AH value: " .. ns.goldMoney(s.coin + s.ah) .. (ns.goldRate(s.coin + s.ah, secs) and (" (" .. ns.goldMoney(ns.goldRate(s.coin + s.ah, secs)) .. "/h)") or ""),
    "Sold to vendors (not in the totals): " .. ns.goldMoney(s.sold),
  }
  return lines
end

-- ---------------------------------------------------------------- 0.3.6 saved sessions
-- ForeverPriceNotesDB.goldSessions = { ver = 1, nextId, migrated, recent = {names}, list = {entries} }
-- Entries (plain numbers and strings only): id, name, started, ended, secs,
-- coin, vend, ah, ahItems, unpriced, items, sold, zoneID, zone,
-- top = { { id, n, ah, vend } x <= GOLD_TOP_N }. list is oldest first.

function ns.goldEarned(s)
  if type(s) ~= "table" then return false end
  return (num(s.coin) + num(s.vend) + num(s.ah) + num(s.sold) + num(s.items)) > 0
end

-- Gold off / End & save: skip the prompt for a session under a minute that
-- earned nothing.
function ns.goldWantsPrompt(s, secs)
  if type(s) ~= "table" then return false end
  if ns.goldEarned(s) then return true end
  return (tonumber(secs) or num(s.secs)) >= ns.GOLD_MIN_RATE_SECS
end

function ns.goldSig(s)
  if type(s) ~= "table" then return nil end
  return table.concat({ tostring(tonumber(s.started) or "-"), tostring(tonumber(s.ended) or "-"), num(s.secs),
    num(s.coin), num(s.vend), num(s.ah), num(s.items), num(s.sold) }, ":")
end

local function normTop(t)
  local out = {}
  if type(t) ~= "table" then return out end
  for i = 1, math.min(#t, ns.GOLD_TOP_N) do
    local v = t[i]
    if type(v) == "table" and tonumber(v.id) and num(v.n) > 0 then
      out[#out + 1] = { id = math.floor(tonumber(v.id)), n = num(v.n), ah = num(v.ah), vend = num(v.vend) }
    end
  end
  return out
end

local function normEntry(e)
  if type(e) ~= "table" or not tonumber(e.id) then return nil end
  local out = { id = math.floor(tonumber(e.id)), name = ns.goldCleanName(e.name, ns.MAX_SESSION_NAME) or "Session" }
  for _, f in ipairs({ "secs", "coin", "vend", "ah", "ahItems", "unpriced", "items", "sold" }) do out[f] = num(e[f]) end
  out.started = tonumber(e.started)
  out.ended = tonumber(e.ended)
  out.zoneID = tonumber(e.zoneID)
  out.zone = ns.goldCleanName(e.zone, 64)
  out.top = normTop(e.top)
  out.sig = type(e.sig) == "string" and #e.sig < 200 and e.sig or nil
  -- 0.3.7 structured fields (optional). Missing on 0.3.6 rows; never invent them.
  out.activity = ns.goldIsActivity and ns.goldIsActivity(e.activity) and e.activity or nil
  if type(e.instance) == "string" and e.instance ~= "" and #e.instance < 80 then
    out.instance = e.instance
  end
  out.note = ns.goldCleanName(e.note, ns.MAX_SESSION_NAME)
  return out
end

-- Trims the list to GOLD_SESSIONS_MAX (oldest dropped). Returns the dropped entries.
function ns.goldSessionsCap(gs)
  local dropped = {}
  while #gs.list > ns.GOLD_SESSIONS_MAX do
    dropped[#dropped + 1] = table.remove(gs.list, 1)
  end
  return dropped
end

-- Normalizes ForeverPriceNotesDB.goldSessions in place. Touches no other key of db.
function ns.normalizeGoldSessions(db)
  if type(db) ~= "table" then return nil end
  local g = db.goldSessions
  if type(g) ~= "table" then g = {} end
  local list, seen, maxId = {}, {}, 0
  if type(g.list) == "table" then
    for i = 1, #g.list do
      local e = normEntry(g.list[i])
      if e and not seen[e.id] then
        seen[e.id] = true
        list[#list + 1] = e
        if e.id > maxId then maxId = e.id end
      end
    end
  end
  local recent = {}
  if type(g.recent) == "table" then
    for i = 1, #g.recent do
      local n = ns.goldCleanName(g.recent[i])
      if n and #recent < ns.GOLD_RECENT_MAX then recent[#recent + 1] = n end
    end
  end
  local nextId = tonumber(g.nextId) or 1
  if nextId <= maxId then nextId = maxId + 1 end
  local out = { ver = 1, nextId = math.floor(nextId), migrated = g.migrated == true, recent = recent, list = list }
  for key in pairs(g) do g[key] = nil end
  for key, v in pairs(out) do g[key] = v end
  db.goldSessions = g
  ns.goldSessionsCap(g)
  return g
end

-- Top items by AH value, then vendor value, then count.
function ns.goldTopItems(s, n)
  local rows = {}
  if type(s) == "table" and type(s.byItem) == "table" then
    for id, e in pairs(s.byItem) do
      if type(e) == "table" and num(e.n) > 0 then rows[#rows + 1] = { id = id, n = num(e.n), ah = num(e.ah), vend = num(e.vend) } end
    end
  end
  table.sort(rows, function(a, b)
    if a.ah ~= b.ah then return a.ah > b.ah end
    if a.vend ~= b.vend then return a.vend > b.vend end
    if a.n ~= b.n then return a.n > b.n end
    return a.id < b.id
  end)
  local out = {}
  for i = 1, math.min(#rows, n or ns.GOLD_TOP_N) do out[i] = rows[i] end
  return out
end

-- Adds a finished session under a name. Returns entry, dropped entries.
function ns.goldApplyNameMeta(e, name, meta)
  if type(e) ~= "table" then return e end
  meta = type(meta) == "table" and meta or nil
  local activity = meta and meta.activity or nil
  local instKey = meta and (meta.instanceKey or meta.instance) or nil
  local instLabel = meta and meta.instanceLabel or nil
  local note = meta and meta.note or nil
  if (not instLabel or instLabel == "") and type(instKey) == "string" and ns.goldInstanceByKey then
    local inst = ns.goldInstanceByKey(instKey)
    if inst then instLabel = ns.goldInstanceLabel(inst) end
  end
  local composed
  if ns.goldFormatSessionName and (activity or instLabel or note) then
    composed = ns.goldFormatSessionName(activity, instLabel, note)
  end
  e.name = composed or ns.goldCleanName(name, ns.MAX_SESSION_NAME) or e.name
  if type(e.name) ~= "string" or e.name == "" then
    e.name = ns.goldCleanName(name, ns.MAX_SESSION_NAME) or "Session"
  end
  if ns.goldIsActivity and ns.goldIsActivity(activity) then e.activity = activity else e.activity = nil end
  e.instance = type(instKey) == "string" and instKey ~= "" and instKey or nil
  e.note = ns.goldCleanName(note, ns.MAX_SESSION_NAME)
  return e
end

function ns.goldSessionsAdd(gs, s, name, meta)
  if type(gs) ~= "table" or type(s) ~= "table" then return nil, {} end
  local e = { id = gs.nextId }
  for _, f in ipairs({ "secs", "coin", "vend", "ah", "ahItems", "unpriced", "items", "sold" }) do e[f] = num(s[f]) end
  e.started, e.ended = tonumber(s.started), tonumber(s.ended)
  e.zoneID, e.zone = tonumber(s.zoneID), ns.goldCleanName(s.zone, 64)
  e.top = ns.goldTopItems(s, ns.GOLD_TOP_N)
  e.sig = ns.goldSig(s)
  ns.goldApplyNameMeta(e, name or s.zone, meta)
  if not e.name or e.name == "" then e.name = ns.goldCleanName(s.zone, 64) or "Session" end
  gs.nextId = gs.nextId + 1
  gs.list[#gs.list + 1] = e
  return e, ns.goldSessionsCap(gs)
end

function ns.goldSessionsFind(gs, id)
  if type(gs) ~= "table" or type(gs.list) ~= "table" then return nil end
  for i = 1, #gs.list do if gs.list[i].id == id then return gs.list[i], i end end
  return nil
end

function ns.goldSessionsRename(gs, id, name, meta)
  local e = ns.goldSessionsFind(gs, id)
  if not e then return nil, "That session was not found." end
  local before = e.name
  ns.goldApplyNameMeta(e, name, meta)
  if not e.name or e.name == "" then
    return nil, "Please enter a name."
  end
  -- If nothing structured was supplied, keep the cleaned free-text name.
  if not meta and name then
    e.name = ns.goldCleanName(name, ns.MAX_SESSION_NAME) or before
  end
  if not e.name then return nil, "Please enter a name." end
  return e
end

function ns.goldSessionsDelete(gs, id)
  local e, i = ns.goldSessionsFind(gs, id)
  if not e then return nil, "That session was not found." end
  table.remove(gs.list, i)
  return e
end

-- True when this finished session is already in the list.
function ns.goldIsSaved(gs, s)
  local sig = ns.goldSig(s)
  if not sig or type(gs) ~= "table" or type(gs.list) ~= "table" then return false end
  for i = 1, #gs.list do if gs.list[i].sig == sig then return true end end
  return false
end

function ns.goldRecentAdd(gs, name)
  name = ns.goldCleanName(name)
  if not name or type(gs) ~= "table" then return end
  local out = { name }
  for i = 1, #(gs.recent or {}) do
    if gs.recent[i] ~= name and #out < ns.GOLD_RECENT_MAX then out[#out + 1] = gs.recent[i] end
  end
  gs.recent = out
end

-- Once, on the first load of 0.3.6: the 0.3.5 "last gold session" becomes
-- the first saved session. db.gold is only read, never changed. Returns the
-- new entry or nil.
function ns.goldMigrateLast(db)
  local gs = ns.normalizeGoldSessions(db)
  if not gs or gs.migrated then return nil end
  gs.migrated = true
  local last = type(db.gold) == "table" and db.gold.last or nil
  if type(last) ~= "table" or ns.goldIsSaved(gs, last) then return nil end
  local e = ns.goldSessionsAdd(gs, last, ns.GOLD_MIGRATED_NAME)
  return e
end

-- Filter word (an activity) or nil for all; case-insensitive.
-- 0.3.7 rows with a stored activity match that exactly. Older rows with
-- no activity field still match a substring of the display name, so a
-- 0.3.6 "Dungeon - BRD" session still shows under Dungeon.
function ns.goldSessionMatches(e, word)
  if not word or word == "" then return true end
  if type(e) ~= "table" then return false end
  if ns.SearchIsEmpty and ns.SearchIsEmpty(tostring(word)) then return true end
  local want = ns.SearchQuery and ns.SearchQuery(tostring(word)) or tostring(word):lower()
  if want == "" then return true end
  if type(e.activity) == "string" and e.activity ~= "" then
    local act = ns.SearchNorm and ns.SearchNorm(e.activity) or e.activity:lower()
    return act == want
  end
  if type(e.name) ~= "string" then return false end
  if ns.SearchFind then return ns.SearchFind(e.name, want) ~= nil end
  return e.name:lower():find(want, 1, true) ~= nil
end

-- Sorted view. sortKey: "newest" (default), "rate", "gold".
function ns.goldSessionsView(gs, word, sortKey)
  local out = {}
  if type(gs) ~= "table" or type(gs.list) ~= "table" then return out end
  for i = 1, #gs.list do
    local e = gs.list[i]
    if ns.goldSessionMatches(e, word) then out[#out + 1] = e end
  end
  local function rate(e) return ns.goldRate(e.coin + e.vend, e.secs) or 0 end
  table.sort(out, function(a, b)
    if sortKey == "rate" then
      local ra, rb = rate(a), rate(b)
      if ra ~= rb then return ra > rb end
    elseif sortKey == "gold" then
      local ga, gb = a.coin + a.vend, b.coin + b.vend
      if ga ~= gb then return ga > gb end
    end
    local ta, tb = a.started or 0, b.started or 0
    if ta ~= tb then return ta > tb end
    return a.id > b.id
  end)
  return out
end

function ns.goldSessionsTotals(view)
  local t = { n = #view, secs = 0, gold = 0, ah = 0 }
  for i = 1, #view do
    local e = view[i]
    t.secs = t.secs + e.secs
    t.gold = t.gold + e.coin + e.vend
    t.ah = t.ah + e.ah
  end
  t.rate = ns.goldRate(t.gold, t.secs)
  return t
end
