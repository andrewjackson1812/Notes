-- ForeverPriceNotes ItemLevelLogic.lua (0.5.0, Tim, Dec 4 2026 17:49 / 17:53 EST): "show my average
-- equipped item level on the character sheet ... Item Level 62.4 centered just under the Level 60
-- Human Paladin line", "match TacoTip's math unless it's wrong for Forever".
-- Pure logic (no frames, no client calls): the counting rule, the shown text, the drag clamp.
--
-- THE RULE (written down, also in README.md and docs/TACOTIP_COMPARISON_0.5.0.md):
--   * Counted slots: Head, Neck, Shoulder, Back, Chest, Wrist, Hands, Waist, Legs, Feet, both
--     Rings, both Trinkets, Main Hand, Off Hand, Ranged/Relic (inventory slots 1-3 and 5-18).
--     Shirt (4) and Tabard (19) never count. Ammo (0) never counts.
--   * An empty slot is skipped (it does not count as 0), like TacoTip.
--   * Two-hand weapon with an empty off-hand: counted ONCE by default, like TacoTip
--     ("tacotip" rule). "/pnotes ilvl rule classic" counts it twice (Tim's "usual Classic way");
--     the hover always shows both numbers.
--   * Each item's level is GetItemInfo's 4th return (the item's level), the same value TacoTip reads.
--     Poor and common items count at their real level.
--   * Average = sum / count, shown with one decimal (rounded half up), e.g. "Item Level 62.4".
--     TacoTip shows floor(sum / count) as a whole number; floor of our unrounded average is
--     always TacoTip's number (the kit proves it on sample gear with TacoTip's own code).
--   * While any equipped item's data is not loaded yet, the line says "Item Level ..." (TacoTip
--     shows 0 until then) and fills in when the client sends the item.
--   * Deviations from TacoTip, because they are wrong for Forever: TacoTip returns 0 when the total
--     GearScore is 0 (all gray/white gear at low level: its 0.005 quality scale floors every item to
--     0), and it counts heirloom (7) and artifact (6) items as level 0. We always show the real
--     average. (No heirlooms or artifacts are known on Forever: unconfirmed.)
local _, ns = ...
ns = ns or {}
local IL = {}
ns.ILVL = IL

IL.SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
IL.SLOT_NAMES = {
  [1] = "Head", [2] = "Neck", [3] = "Shoulder", [4] = "Shirt", [5] = "Chest", [6] = "Waist", [7] = "Legs",
  [8] = "Feet", [9] = "Wrist", [10] = "Hands", [11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1",
  [14] = "Trinket 2", [15] = "Back", [16] = "Main Hand", [17] = "Off Hand", [18] = "Ranged", [19] = "Tabard",
}
IL.EXCLUDED = { [4] = true, [19] = true }
IL.DEFAULT_RULE = "tacotip"
IL.RULE_TEXT = {
  tacotip = "two-hand weapon counted once (as TacoTip does)",
  classic = "two-hand weapon counted twice when the off-hand is empty (Classic way)",
}
IL.LABEL = "Item Level"
IL.PENDING = "..."

-- items[slot] = nil (empty) or { level = number|nil, loc = "INVTYPE_...", cached = bool }
function IL.Compute(items, rule)
  items = items or {}
  local total, count, pending = 0, 0, 0
  for _, s in ipairs(IL.SLOTS) do
    local it = items[s]
    if it ~= nil then
      if not it.cached or type(it.level) ~= "number" then
        pending = pending + 1
      else
        total = total + it.level
        count = count + 1
      end
    end
  end
  local mh, oh = items[16], items[17]
  local twoHandAlone = mh ~= nil and mh.cached and mh.loc == "INVTYPE_2HWEAPON" and oh == nil
    and type(mh.level) == "number"
  local doubled = false
  if rule == "classic" and twoHandAlone then
    total = total + mh.level
    count = count + 1
    doubled = true
  end
  return {
    total = total, count = count, pending = pending, ready = pending == 0,
    avg = count > 0 and (total / count) or 0, twoHandAlone = twoHandAlone, doubled = doubled,
    rule = rule == "classic" and "classic" or "tacotip",
  }
end

function IL.Round1(x)
  return math.floor((tonumber(x) or 0) * 10 + 0.5) / 10
end

function IL.Format(x)
  return string.format("%.1f", IL.Round1(x))
end

-- TacoTip's whole number for the same items (floor of sum / count, 2H once); nil when nothing counts.
function IL.TacoTipNumber(items)
  local r = IL.Compute(items, "tacotip")
  if not r.ready or r.count == 0 then return nil end
  return math.floor(r.total / r.count)
end

-- The line's text: label gold (font color), value white.
function IL.Text(res, plain)
  local v = (res and res.ready) and IL.Format(res.avg) or IL.PENDING
  if plain then return IL.LABEL .. " " .. v end
  return IL.LABEL .. " |cffffffff" .. v .. "|r"
end

-- Keep a dragged line inside the character sheet's left pane. dx/dy are the offset from the
-- default spot (centered, top edge `top` px below the pane's top); w/h the line's size.
function IL.Clamp(dx, dy, w, h, paneW, paneH, top)
  dx, dy = tonumber(dx) or 0, tonumber(dy) or 0
  local maxX = math.max(0, (paneW - w) / 2)
  if dx > maxX then dx = maxX elseif dx < -maxX then dx = -maxX end
  local up = top                   -- moving up by `top` reaches the pane's top edge
  local down = paneH - top - h     -- moving down by this reaches the pane's bottom edge
  if dy > up then dy = up elseif dy < -down then dy = -down end
  return math.floor(dx + 0.5), math.floor(dy + 0.5)
end

-- 0.19.5: Inspect window, hover tooltips, session cache, and background inspect
-- queue. Still pure Lua (no frames, no client calls). The UI in ItemLevel.lua
-- feeds already-plain values in.

IL.CACHE_TTL = 180
IL.CACHE_MAX = 200
IL.INSPECT_THROTTLE = 1.5
IL.INSPECT_TIMEOUT = 5
IL.ITEM_DEBOUNCE = 0.1
IL.SETTLE_DELAY = 0.3

-- isSecret(v) is optional; a throw from it counts as secret / hidden.
function IL.IsHidden(v, isSecret)
  if type(isSecret) ~= "function" then return false end
  local ok, s = pcall(isSecret, v)
  return (not ok) or s == true
end

function IL.Plain(v, isSecret)
  if IL.IsHidden(v, isSecret) then return nil end
  return v
end

function IL.GUIDKey(guid, isSecret)
  guid = IL.Plain(guid, isSecret)
  if type(guid) ~= "string" or guid == "" then return nil end
  return guid
end

function IL.UnitToken(unit, isSecret)
  unit = IL.Plain(unit, isSecret)
  if type(unit) ~= "string" or unit == "" then return nil end
  return unit
end

-- Same math as the character sheet, for any unit's already-read gear table.
function IL.ComputeGear(items, rule)
  return IL.Compute(items, rule)
end

function IL.LineText(res, plain)
  return IL.Text(res, plain)
end

-- Strip WoW color codes so a duplicate-line scan sees the visible text.
function IL.PlainLine(text)
  if type(text) ~= "string" then return nil end
  text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  return text
end

-- True when any tooltip line already shows the item-level label.
-- Case-insensitive: Blizzard, TacoTip, and other addons may use "Item Level"
-- or the ITEM_LEVEL token.
function IL.HasItemLevelLine(texts, label)
  label = label or IL.LABEL
  if type(texts) ~= "table" then return false end
  local needles = {}
  local function addNeedle(s)
    if type(s) ~= "string" or s == "" then return end
    s = s:gsub("%%d", ""):gsub("%s+$", "")
    if s == "" then return end
    needles[#needles + 1] = string.lower(s)
  end
  addNeedle(label)
  addNeedle(IL.LABEL)
  local loc
  if type(_G) == "table" then loc = rawget(_G, "ITEM_LEVEL") end
  if type(loc) == "string" and loc ~= "" then
    addNeedle(loc)
  else
    addNeedle("ITEM_LEVEL")
  end
  for i = 1, #texts do
    local t = IL.PlainLine(texts[i])
    if type(t) == "string" then
      local low = string.lower(t)
      for n = 1, #needles do
        if low:find(needles[n], 1, true) then return true end
      end
    end
  end
  return false
end

function IL.CacheNew(max)
  return { max = tonumber(max) or IL.CACHE_MAX, n = 0, seq = 0, by = {} }
end

-- Drop every cached average. Used when the two-hand counting rule changes.
function IL.CacheReset(cache)
  if type(cache) ~= "table" then return IL.CacheNew() end
  cache.max = tonumber(cache.max) or IL.CACHE_MAX
  cache.n = 0
  cache.seq = 0
  cache.by = {}
  return cache
end

-- Pick a unit token that still belongs to guid.
-- guidOf(unit) -> guid or nil. findByGUID(guid) -> unit or nil.
-- A saved token such as "mouseover" is kept only while its GUID still matches.
-- A nil or mismatched GUID falls back to findByGUID. No match returns nil.
function IL.UnitForGUID(savedUnit, guid, guidOf, findByGUID, isSecret)
  savedUnit = IL.UnitToken(savedUnit, isSecret)
  if guid == nil then return savedUnit end
  local plain = IL.GUIDKey(guid, isSecret)
  if not plain then
    if not IL.IsHidden(guid, isSecret) and guid == "" then return savedUnit end
    return nil
  end
  guid = plain
  local function guidMatches(unit)
    unit = IL.UnitToken(unit, isSecret)
    if not unit or type(guidOf) ~= "function" then return false end
    local ok, g = pcall(guidOf, unit)
    if not ok then return false end
    g = IL.GUIDKey(g, isSecret)
    return g == guid
  end
  if guidMatches(savedUnit) then return savedUnit end
  if type(findByGUID) == "function" then
    local ok, found = pcall(findByGUID, guid)
    if ok and guidMatches(found) then return IL.UnitToken(found, isSecret) end
  end
  return nil
end

-- Other-player cache writes need the client's current inspect GUID, a ready
-- read, and at least one counted slot. Never cache 0.0 or a partial average.
function IL.CanCacheOther(readyGuid, guid, res)
  if type(readyGuid) ~= "string" or readyGuid == "" then return false end
  if type(guid) ~= "string" or guid == "" or readyGuid ~= guid then return false end
  if type(res) ~= "table" or res.ready ~= true then return false end
  return (tonumber(res.count) or 0) >= 1
end

-- Inspect window text: placeholder until inspect data for this GUID is ready.
function IL.InspectLine(res, readyGuid, guid, plain)
  if type(guid) ~= "string" or guid == "" or readyGuid ~= guid then
    return IL.Text({ ready = false }, plain)
  end
  if type(res) ~= "table" or res.ready ~= true or (tonumber(res.count) or 0) < 1 then
    return IL.Text({ ready = false }, plain)
  end
  return IL.Text(res, plain)
end

function IL.ShouldClearInspect(loadOurs, inspectShown)
  return loadOurs == true and inspectShown ~= true
end

-- Delayed tooltip refresh: skip entirely in combat, and require the tooltip's
-- own unit GUID to match. No mouseover fallback.
function IL.RefreshTooltipOK(inCombat, tipGuid, guid)
  if inCombat then return false end
  if type(tipGuid) ~= "string" or tipGuid == "" then return false end
  if type(guid) ~= "string" or guid == "" then return false end
  return tipGuid == guid
end

function IL.WantedItem(wanted, itemID)
  itemID = tonumber(itemID)
  if not itemID or type(wanted) ~= "table" then return false end
  return wanted[itemID] == true
end

function IL.DebounceReady(lastAt, now, delay)
  lastAt = tonumber(lastAt) or 0
  now = tonumber(now) or 0
  delay = tonumber(delay) or IL.ITEM_DEBOUNCE
  return (now - lastAt) + 1e-9 >= delay
end

-- Two consecutive ready reads with the same count, or a confirm read that settled.
function IL.ReadSettled(prev, cur, confirmed)
  if type(cur) ~= "table" or cur.ready ~= true then return false end
  if (tonumber(cur.count) or 0) < 1 or (tonumber(cur.pending) or 0) ~= 0 then return false end
  if type(prev) == "table" and prev.guid ~= nil and cur.guid ~= nil and prev.guid ~= cur.guid then
    return false
  end
  if confirmed then return true end
  if type(prev) ~= "table" or prev.ready ~= true then return false end
  if (tonumber(prev.pending) or 0) ~= 0 then return false end
  return (tonumber(prev.count) or 0) == (tonumber(cur.count) or 0) and (tonumber(prev.count) or 0) >= 1
end

-- Background INSPECT_READY belongs to Notes only for our pending GUID.
function IL.OwnsBackgroundReady(pending, loadOurs, ourGuid, guid)
  if pending == true then return true end
  return loadOurs == true and type(ourGuid) == "string" and ourGuid ~= "" and ourGuid == guid
end

function IL.ForeignInspectReady(loadOurs, ourGuid, guid)
  return loadOurs == true and ourGuid ~= guid
end

function IL.ShouldReleaseInspect(loadOurs, completed)
  return loadOurs == true and completed ~= true
end

-- True when a pending item-load watch for guid has reached its timeout.
function IL.ItemLoadTimedOut(waiting, loadGuid, guid, now, loadUntil)
  if waiting ~= true then return false end
  if type(guid) ~= "string" or guid == "" or loadGuid ~= guid then return false end
  now = tonumber(now) or 0
  loadUntil = tonumber(loadUntil) or 0
  return now + 1e-9 >= loadUntil
end

local function cacheEvictOldest(cache)
  local oldestKey, oldestSeq
  for guid, e in pairs(cache.by) do
    if type(e) == "table" then
      local seq = tonumber(e.seq) or 0
      if not oldestSeq or seq < oldestSeq then
        oldestKey, oldestSeq = guid, seq
      end
    end
  end
  if oldestKey then
    cache.by[oldestKey] = nil
    cache.n = math.max(0, (cache.n or 1) - 1)
  end
end

-- Store a ready average. guid must already be a plain non-empty string.
function IL.CacheSet(cache, guid, avg, now)
  if type(cache) ~= "table" or type(cache.by) ~= "table" then return false end
  if type(guid) ~= "string" or guid == "" then return false end
  avg = tonumber(avg)
  now = tonumber(now) or 0
  if not avg then return false end
  local existed = cache.by[guid] ~= nil
  cache.seq = (cache.seq or 0) + 1
  cache.by[guid] = { avg = avg, at = now, seq = cache.seq }
  if not existed then cache.n = (cache.n or 0) + 1 end
  local max = tonumber(cache.max) or IL.CACHE_MAX
  while (cache.n or 0) > max do cacheEvictOldest(cache) end
  return true
end

-- Fresh entry or nil. Stale entries stay until overwritten or evicted.
function IL.CacheGet(cache, guid, now, ttl)
  if type(cache) ~= "table" or type(cache.by) ~= "table" then return nil end
  if type(guid) ~= "string" or guid == "" then return nil end
  local e = cache.by[guid]
  if type(e) ~= "table" then return nil end
  now = tonumber(now) or 0
  ttl = tonumber(ttl) or IL.CACHE_TTL
  local at = tonumber(e.at) or 0
  if (now - at) > ttl then return nil end
  return e
end

function IL.InspectNew()
  return { lastAt = 0, pendingGuid = nil, pendingUnit = nil, pendingAt = 0 }
end

function IL.InspectPendingLive(state, now, timeout)
  if type(state) ~= "table" or type(state.pendingGuid) ~= "string" then return false end
  now = tonumber(now) or 0
  timeout = tonumber(timeout) or IL.INSPECT_TIMEOUT
  local at = tonumber(state.pendingAt) or 0
  return (now - at) < timeout
end

function IL.InspectExpire(state, now, timeout)
  if type(state) ~= "table" then return false end
  if IL.InspectPendingLive(state, now, timeout) then return false end
  if state.pendingGuid then
    state.pendingGuid, state.pendingUnit, state.pendingAt = nil, nil, 0
    return true
  end
  return false
end

-- Whether a background NotifyInspect is allowed. opts fields are already plain.
-- inRange nil means the range API was missing: do not block on range.
function IL.InspectGate(opts)
  opts = opts or {}
  if opts.inCombat then return false, "combat" end
  if opts.inspectShown then return false, "inspect" end
  if opts.canInspect ~= true then return false, "cannot" end
  if opts.inRange == false then return false, "range" end
  local now = tonumber(opts.now) or 0
  local timeout = tonumber(opts.timeout) or IL.INSPECT_TIMEOUT
  if type(opts.pendingGuid) == "string" and opts.pendingGuid ~= "" then
    local pendingAt = tonumber(opts.pendingAt) or 0
    if (now - pendingAt) < timeout then return false, "pending" end
  end
  local lastAt = tonumber(opts.lastAt) or 0
  local throttle = tonumber(opts.throttle) or IL.INSPECT_THROTTLE
  if lastAt > 0 and (now - lastAt) < throttle then return false, "throttle" end
  return true
end

function IL.InspectStart(state, guid, unit, now)
  if type(state) ~= "table" then return false end
  if type(guid) ~= "string" or guid == "" then return false end
  state.pendingGuid = guid
  state.pendingUnit = (type(unit) == "string" and unit ~= "") and unit or nil
  state.pendingAt = tonumber(now) or 0
  state.lastAt = state.pendingAt
  return true
end

function IL.InspectMatch(state, guid)
  if type(state) ~= "table" then return false end
  if type(guid) ~= "string" or guid == "" then return false end
  return state.pendingGuid == guid
end

function IL.InspectClear(state)
  if type(state) ~= "table" then return end
  state.pendingGuid, state.pendingUnit, state.pendingAt = nil, nil, 0
end

-- Hover decision for another player: "show" (fresh cache), "wait" (already
-- pending), "request" (queue a background inspect), or "skip".
function IL.TooltipPlan(opts)
  opts = opts or {}
  if opts.cached then return "show" end
  if opts.pending then return "wait" end
  if opts.canRequest then return "request" end
  return "skip"
end

-- Cursor in UIParent units, or nil when the read fails or any value is secret.
-- getCursor() -> x, y (screen pixels). getScale() -> effective scale.
-- isSecret(v) is optional; a throw from it counts as secret.
function IL.CursorUI(getCursor, getScale, isSecret)
  if type(getCursor) ~= "function" then return nil end
  local ok, x, y = pcall(getCursor)
  if not ok then return nil end
  local function hidden(v)
    if type(isSecret) ~= "function" then return false end
    local oks, s = pcall(isSecret, v)
    return (not oks) or s == true
  end
  if hidden(x) or hidden(y) then return nil end
  x, y = tonumber(x), tonumber(y)
  if not x or not y then return nil end
  local scale = 1
  if type(getScale) == "function" then
    local oks, sc = pcall(getScale)
    if not oks or hidden(sc) then return nil end
    sc = tonumber(sc)
    if not sc or sc <= 0 then return nil end
    scale = sc
  end
  return x / scale, y / scale
end

-- 0.19.6: per-item item level on gear tooltips, character / inspect slots,
-- and bag buttons. Still pure Lua (no frames, no client calls).

IL.PAPERDOLL_SLOTS = {
  { id = 1, suffix = "HeadSlot" },
  { id = 2, suffix = "NeckSlot" },
  { id = 3, suffix = "ShoulderSlot" },
  { id = 5, suffix = "ChestSlot" },
  { id = 6, suffix = "WaistSlot" },
  { id = 7, suffix = "LegsSlot" },
  { id = 8, suffix = "FeetSlot" },
  { id = 9, suffix = "WristSlot" },
  { id = 10, suffix = "HandsSlot" },
  { id = 11, suffix = "Finger0Slot" },
  { id = 12, suffix = "Finger1Slot" },
  { id = 13, suffix = "Trinket0Slot" },
  { id = 14, suffix = "Trinket1Slot" },
  { id = 15, suffix = "BackSlot" },
  { id = 16, suffix = "MainHandSlot" },
  { id = 17, suffix = "SecondaryHandSlot" },
  { id = 18, suffix = "RangedSlot" },
}

IL.SKIP_EQUIP_LOC = {
  INVTYPE_BODY = true,
  INVTYPE_TABARD = true,
  INVTYPE_BAG = true,
  INVTYPE_AMMO = true,
  INVTYPE_QUIVER = true,
}

IL.GEAR_EQUIP_LOC = {
  INVTYPE_HEAD = true,
  INVTYPE_NECK = true,
  INVTYPE_SHOULDER = true,
  INVTYPE_CHEST = true,
  INVTYPE_ROBE = true,
  INVTYPE_WAIST = true,
  INVTYPE_LEGS = true,
  INVTYPE_FEET = true,
  INVTYPE_WRIST = true,
  INVTYPE_HAND = true,
  INVTYPE_FINGER = true,
  INVTYPE_TRINKET = true,
  INVTYPE_CLOAK = true,
  INVTYPE_WEAPON = true,
  INVTYPE_SHIELD = true,
  INVTYPE_2HWEAPON = true,
  INVTYPE_WEAPONMAINHAND = true,
  INVTYPE_WEAPONOFFHAND = true,
  INVTYPE_HOLDABLE = true,
  INVTYPE_RANGED = true,
  INVTYPE_THROWN = true,
  INVTYPE_RANGEDRIGHT = true,
  INVTYPE_RELIC = true,
}

-- Classic item classes that are never gear badges: container, projectile, quiver.
IL.SKIP_CLASS = { [1] = true, [6] = true, [11] = true }

IL.QUALITY_COLOR = {
  [0] = { 0.62, 0.62, 0.62 },
  [1] = { 1.00, 1.00, 1.00 },
  [2] = { 0.12, 1.00, 0.00 },
  [3] = { 0.00, 0.44, 0.87 },
  [4] = { 0.64, 0.21, 0.93 },
  [5] = { 1.00, 0.50, 0.00 },
  [6] = { 0.90, 0.80, 0.50 },
  [7] = { 0.00, 0.80, 1.00 },
}

-- Keep marks use bottom-left; AH Prices uses top-right; RestedXP uses top-left.
IL.BAG_CORNER = "BOTTOMRIGHT"
IL.SLOT_CORNER = "BOTTOM"

function IL.IsPaperdollSlot(slot)
  slot = tonumber(slot)
  if not slot then return false end
  if IL.EXCLUDED[slot] then return false end
  for i = 1, #IL.PAPERDOLL_SLOTS do
    if IL.PAPERDOLL_SLOTS[i].id == slot then return true end
  end
  return false
end

function IL.IsGearEquipLoc(loc)
  if type(loc) ~= "string" or loc == "" then return false end
  if IL.SKIP_EQUIP_LOC[loc] then return false end
  return IL.GEAR_EQUIP_LOC[loc] == true
end

-- True when this item should show its own item level.
-- loc / classID / level are already plain values.
function IL.ShowItemLevel(loc, classID, level)
  classID = tonumber(classID)
  if classID and IL.SKIP_CLASS[classID] then return false end
  if not IL.IsGearEquipLoc(loc) then return false end
  level = tonumber(level)
  return level ~= nil and level > 0
end

function IL.ItemLevelInt(level)
  level = tonumber(level)
  if not level or level <= 0 then return nil end
  return math.floor(level + 0.5)
end

-- Tooltip line for one item: "Item Level 62".
function IL.ItemLevelLine(level)
  local n = IL.ItemLevelInt(level)
  if not n then return nil end
  return IL.LABEL .. " " .. tostring(n)
end

-- Overlay text for a slot or bag button: "62".
function IL.BadgeText(level)
  local n = IL.ItemLevelInt(level)
  if not n then return nil end
  return tostring(n)
end

function IL.QualityRGB(quality)
  local c = IL.QUALITY_COLOR[tonumber(quality)]
  if c then return c[1], c[2], c[3] end
  return 1, 0.82, 0
end

-- Inspect slot badges need Inspect open and INSPECT_READY for this GUID.
function IL.InspectSlotsOK(inspectShown, readyGuid, guid)
  if inspectShown ~= true then return false end
  if type(readyGuid) ~= "string" or readyGuid == "" then return false end
  if type(guid) ~= "string" or guid == "" then return false end
  return readyGuid == guid
end

-- Prefer a detailed item level when the client returned one; else GetItemInfo.
function IL.PickItemLevel(detailed, infoLevel)
  detailed = tonumber(detailed)
  if detailed and detailed > 0 then return detailed end
  infoLevel = tonumber(infoLevel)
  if infoLevel and infoLevel > 0 then return infoLevel end
  return nil
end

-- Deferred / async tooltip updates: the tip must still show the queued item.
function IL.SameTooltipItem(queuedId, queuedLink, currentId, currentLink)
  queuedId = tonumber(queuedId)
  currentId = tonumber(currentId)
  if queuedId and currentId then return queuedId == currentId end
  if type(queuedLink) == "string" and queuedLink ~= ""
      and type(currentLink) == "string" and currentLink ~= "" then
    if queuedLink == currentLink then return true end
    local qid = tonumber(queuedLink:match("item:(%d+)"))
    local cid = tonumber(currentLink:match("item:(%d+)"))
    if qid and cid then return qid == cid end
  end
  return false
end

-- tip:Show() after an async add is allowed only out of combat.
function IL.CanResizeTooltip(inCombat)
  return inCombat ~= true
end

-- Uncached hover: paint when the loaded id matches and the tip still shows it.
-- success false means the client failed to load the item.
function IL.UncachedTipReady(pendingId, loadedId, success, tipShown, currentId)
  if success == false then return false end
  pendingId = tonumber(pendingId)
  loadedId = tonumber(loadedId)
  currentId = tonumber(currentId)
  if not pendingId or not loadedId or pendingId ~= loadedId then return false end
  if tipShown ~= true then return false end
  if not currentId or currentId ~= pendingId then return false end
  return true
end

-- GET_ITEM_INFO_RECEIVED is useful only for a requested id or the pending tip.
function IL.ItemInfoWanted(wanted, pendingId, loadedId)
  loadedId = tonumber(loadedId)
  if not loadedId then return false end
  if IL.WantedItem(wanted, loadedId) then return true end
  return tonumber(pendingId) == loadedId
end

function IL.CanRequestItem(failed, id)
  id = tonumber(id)
  if not id then return false end
  if type(failed) == "table" and failed[id] then return false end
  return true
end

-- Async tooltip lines need a resize; skip the add entirely in combat.
function IL.AsyncTipAddOK(inCombat)
  return IL.CanResizeTooltip(inCombat)
end

-- Bag overlays stay only on a shown slot that is still in the active list.
function IL.BagSlotLive(slotShown, inActiveList)
  return slotShown == true and inActiveList == true
end

function IL.ShouldDropAddonLoaded(installed, tipsInstalled, inspectHooked)
  return installed == true and tipsInstalled == true and inspectHooked == true
end

return IL

