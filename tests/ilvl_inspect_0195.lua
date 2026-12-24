-- Lua 5.1 targeted tests for Notes 0.19.5: shared item-level gear compute,
-- session cache TTL/eviction, background inspect throttle/timeout/gating,
-- tooltip duplicate-line guard, and secret-value safety.
-- 0.19.7: combat hover inspect must not call CheckInteractDistance, CanInspect,
-- or NotifyInspect.
-- Not loaded by any TOC. Run: lua5.1 tests/ilvl_inspect_0195.lua

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local ns = {}
loadAddon("ForeverPriceNotes/ItemLevelLogic.lua", ns)
local IL = ns.ILVL

local passed, failed = 0, 0
local function check(name, cond, detail)
  if cond then
    passed = passed + 1
    print("OK  " .. name)
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

local function gear(level, twoHand)
  local items = {}
  for _, s in ipairs(IL.SLOTS) do
    items[s] = { level = level, loc = "INVTYPE_CHEST", cached = true }
  end
  items[4] = { level = 1, loc = "INVTYPE_BODY", cached = true }   -- shirt: never counted
  items[19] = { level = 1, loc = "INVTYPE_TABARD", cached = true } -- tabard: never counted
  if twoHand then
    items[16] = { level = level, loc = "INVTYPE_2HWEAPON", cached = true }
    items[17] = nil
  end
  return items
end

-- Shared unit gear compute: player / inspect / tooltip all use the same table shape.
local playerGear = gear(60, false)
local inspectGear = gear(60, false)
local tipGear = gear(60, false)
local pr = IL.ComputeGear(playerGear, "tacotip")
local ir = IL.ComputeGear(inspectGear, "tacotip")
local tr = IL.Compute(tipGear, "tacotip")
check("shared compute ready", pr.ready and ir.ready and tr.ready)
check("shared compute count 17", pr.count == 17 and ir.count == 17 and tr.count == 17)
check("shared compute avg 60", pr.avg == 60 and ir.avg == 60 and tr.avg == 60)
check("shared compute same across units", pr.avg == ir.avg and ir.avg == tr.avg)
check("shirt tabard ignored", IL.ComputeGear(playerGear, "tacotip").count == 17)

local two = gear(70, true)
local taco = IL.ComputeGear(two, "tacotip")
local classic = IL.ComputeGear(two, "classic")
check("2H tacotip counts once", taco.count == 16 and taco.avg == 70)
check("2H classic counts twice", classic.count == 17 and classic.avg == 70)
check("format 1 decimal", IL.Format(62.44) == "62.4" and IL.LineText({ ready = true, avg = 62.4 }, true) == "Item Level 62.4")
check("pending text", IL.LineText({ ready = false, avg = 0 }, true) == "Item Level ...")

local pending = gear(60, false)
pending[1] = { cached = false, id = 123 }
local pend = IL.ComputeGear(pending, "tacotip")
check("uncached item pending", pend.ready == false and pend.pending == 1)

-- Cache set/get/TTL/eviction
local cache = IL.CacheNew(3)
check("cache set", IL.CacheSet(cache, "Player-1", 61.5, 10) == true)
local hit = IL.CacheGet(cache, "Player-1", 20, 180)
check("cache get fresh", hit and hit.avg == 61.5)
check("cache miss", IL.CacheGet(cache, "Player-2", 20, 180) == nil)
check("cache ttl stale", IL.CacheGet(cache, "Player-1", 10 + 181, 180) == nil)
check("cache ttl still stored until evicted", cache.by["Player-1"] ~= nil)
IL.CacheSet(cache, "Player-1", 62.0, 200)
check("cache refresh", IL.CacheGet(cache, "Player-1", 201, 180).avg == 62.0)

IL.CacheSet(cache, "A", 1, 1)
IL.CacheSet(cache, "B", 2, 2)
IL.CacheSet(cache, "C", 3, 3)
-- max 3: Player-1, A, B, C cannot all fit; oldest seq evicted
check("cache max bound", cache.n <= 3)
check("cache newest kept", IL.CacheGet(cache, "C", 3, 180) ~= nil)
IL.CacheSet(cache, "D", 4, 4)
check("cache eviction drops oldest", cache.n == 3)
check("cache D present", IL.CacheGet(cache, "D", 4, 180) and IL.CacheGet(cache, "D", 4, 180).avg == 4)
check("cache reject empty guid", IL.CacheSet(cache, "", 1, 1) == false)
check("cache reject bad avg", IL.CacheSet(cache, "E", "x", 1) == false)

-- Background inspect throttle / timeout / combat / InspectFrame gating
local ok, why = IL.InspectGate({
  now = 10, lastAt = 0, inCombat = false, inspectShown = false, canInspect = true, inRange = true,
})
check("inspect gate open", ok == true)

ok, why = IL.InspectGate({
  now = 10, lastAt = 0, inCombat = true, inspectShown = false, canInspect = true, inRange = true,
})
check("inspect gate combat", ok == false and why == "combat")

ok, why = IL.InspectGate({
  now = 10, lastAt = 0, inCombat = false, inspectShown = true, canInspect = true, inRange = true,
})
check("inspect gate inspect frame", ok == false and why == "inspect")

ok, why = IL.InspectGate({
  now = 10, lastAt = 0, inCombat = false, inspectShown = false, canInspect = false, inRange = true,
})
check("inspect gate cannot", ok == false and why == "cannot")

ok, why = IL.InspectGate({
  now = 10, lastAt = 0, inCombat = false, inspectShown = false, canInspect = true, inRange = false,
})
check("inspect gate range", ok == false and why == "range")

ok, why = IL.InspectGate({
  now = 10, lastAt = 0, inCombat = false, inspectShown = false, canInspect = true, inRange = nil,
})
check("inspect gate range api missing", ok == true)

ok, why = IL.InspectGate({
  now = 10, lastAt = 9.0, inCombat = false, inspectShown = false, canInspect = true, inRange = true,
  throttle = 1.5,
})
check("inspect gate throttle", ok == false and why == "throttle")

ok, why = IL.InspectGate({
  now = 10.6, lastAt = 9.0, inCombat = false, inspectShown = false, canInspect = true, inRange = true,
  throttle = 1.5,
})
check("inspect gate throttle elapsed", ok == true)

ok, why = IL.InspectGate({
  now = 12, pendingGuid = "Player-9", pendingAt = 10, timeout = 5,
  lastAt = 10, inCombat = false, inspectShown = false, canInspect = true, inRange = true,
})
check("inspect gate pending", ok == false and why == "pending")

ok, why = IL.InspectGate({
  now = 16, pendingGuid = "Player-9", pendingAt = 10, timeout = 5,
  lastAt = 10, inCombat = false, inspectShown = false, canInspect = true, inRange = true,
  throttle = 1.5,
})
check("inspect gate pending timeout", ok == true)

local st = IL.InspectNew()
check("inspect start", IL.InspectStart(st, "Player-9", "mouseover", 10) == true)
check("inspect match", IL.InspectMatch(st, "Player-9") == true)
check("inspect pending live", IL.InspectPendingLive(st, 12, 5) == true)
check("inspect pending expired", IL.InspectPendingLive(st, 16, 5) == false)
check("inspect expire clears", IL.InspectExpire(st, 16, 5) == true and st.pendingGuid == nil)
IL.InspectStart(st, "Player-9", "mouseover", 20)
IL.InspectClear(st)
check("inspect clear", st.pendingGuid == nil)

check("tooltip plan show", IL.TooltipPlan({ cached = true }) == "show")
check("tooltip plan wait", IL.TooltipPlan({ pending = true }) == "wait")
check("tooltip plan request", IL.TooltipPlan({ canRequest = true }) == "request")
check("tooltip plan skip", IL.TooltipPlan({}) == "skip")

-- Duplicate-line guard
check("dup plain", IL.HasItemLevelLine({ "Level 60 Human Paladin", "Item Level 62.4" }) == true)
check("dup colored", IL.HasItemLevelLine({ "|cffffd100Item Level|r |cffffffff62.4|r" }) == true)
check("dup absent", IL.HasItemLevelLine({ "Level 60 Human Paladin", "Guild Name" }) == false)
check("dup empty", IL.HasItemLevelLine({}) == false)
check("dup bad input", IL.HasItemLevelLine(nil) == false)

-- Secret-value safety
local function secretIf(mark)
  return function(v) return v == mark end
end
check("plain passes", IL.Plain("mouseover", secretIf("S")) == "mouseover")
check("plain hides secret", IL.Plain("S", secretIf("S")) == nil)
check("plain hides throw", IL.Plain("x", function() error("secret") end) == nil)
check("guid secret rejected", IL.GUIDKey("S", secretIf("S")) == nil)
check("guid empty rejected", IL.GUIDKey("", secretIf("S")) == nil)
check("guid ok", IL.GUIDKey("Player-1-ABC", secretIf("S")) == "Player-1-ABC")
check("unit secret rejected", IL.UnitToken("S", secretIf("S")) == nil)
check("unit ok", IL.UnitToken("target", secretIf("S")) == "target")
check("hidden throw is hidden", IL.IsHidden("x", function() error("no") end) == true)
check("hidden missing checker", IL.IsHidden("x", nil) == false)

-- Secret GUID must not become a cache key
local secretGuid = IL.GUIDKey("S", secretIf("S"))
check("secret guid not cached", secretGuid == nil and IL.CacheSet(cache, secretGuid, 1, 1) == false)

-- #1 GET_ITEM_INFO_RECEIVED must not cache the new mouseover under the old GUID
local guids = { mouseover = "Player-NEW", target = "Player-OLD", party1 = "Player-OLD" }
local function guidOf(unit) return guids[unit] end
local function findGuid(guid)
  for _, u in ipairs({ "mouseover", "target", "party1" }) do
    if guids[u] == guid then return u end
  end
  return nil
end
check("item load keeps matching mouseover",
  IL.UnitForGUID("mouseover", "Player-NEW", guidOf, findGuid) == "mouseover")
check("item load mouseover moved falls back to target",
  IL.UnitForGUID("mouseover", "Player-OLD", guidOf, findGuid) == "target")
guids.mouseover = nil
guids.target = nil
guids.party1 = nil
check("item load no matching unit stops",
  IL.UnitForGUID("mouseover", "Player-OLD", guidOf, findGuid) == nil)

-- #2 INSPECT_READY pending unit with nil GUID still finds target/party
guids.mouseover = nil
guids.target = "Player-OLD"
guids.party1 = "Player-OLD"
check("inspect ready nil mouseover guid falls back",
  IL.UnitForGUID("mouseover", "Player-OLD", guidOf, findGuid) == "target")
guids.target = nil
check("inspect ready nil mouseover uses party",
  IL.UnitForGUID("mouseover", "Player-OLD", guidOf, findGuid) == "party1")
check("inspect ready matching pending unit kept",
  IL.UnitForGUID("party1", "Player-OLD", guidOf, findGuid) == "party1")

-- #3 changing the 2H rule must drop cached averages
local ruleCache = IL.CacheNew()
IL.CacheSet(ruleCache, "Player-OLD", 70.0, 10)
check("rule cache primed", IL.CacheGet(ruleCache, "Player-OLD", 11, 180) ~= nil)
IL.CacheReset(ruleCache)
check("rule cache cleared", IL.CacheGet(ruleCache, "Player-OLD", 11, 180) == nil)
check("rule cache empty count", ruleCache.n == 0)
IL.CacheSet(ruleCache, "Player-OLD", 65.0, 12)
check("rule cache accepts new value", IL.CacheGet(ruleCache, "Player-OLD", 12, 180).avg == 65.0)

-- Must-fix 1: never cache 0.0 / partial / wrong readyGuid; inspect shows placeholder
check("no cache without readyGuid", IL.CanCacheOther(nil, "Player-OLD", { ready = true, count = 16, avg = 60 }) == false)
check("no cache readyGuid mismatch", IL.CanCacheOther("Player-NEW", "Player-OLD", { ready = true, count = 16, avg = 60 }) == false)
check("no cache not ready", IL.CanCacheOther("Player-OLD", "Player-OLD", { ready = false, count = 16, avg = 60 }) == false)
check("no cache zero count", IL.CanCacheOther("Player-OLD", "Player-OLD", { ready = true, count = 0, avg = 0 }) == false)
check("cache when readyGuid matches", IL.CanCacheOther("Player-OLD", "Player-OLD", { ready = true, count = 16, avg = 60 }) == true)
check("inspect placeholder before ready", IL.InspectLine({ ready = true, count = 16, avg = 60 }, nil, "Player-OLD", true) == "Item Level ...")
check("inspect placeholder zero count", IL.InspectLine({ ready = true, count = 0, avg = 0 }, "Player-OLD", "Player-OLD", true) == "Item Level ...")
check("inspect shows settled line", IL.InspectLine({ ready = true, count = 16, avg = 61.5 }, "Player-OLD", "Player-OLD", true) == "Item Level 61.5")

-- Must-fix 2: ClearInspectPlayer only for our background inspect, never while Inspect is shown
check("clear ours and inspect closed", IL.ShouldClearInspect(true, false) == true)
check("no clear if not ours", IL.ShouldClearInspect(false, false) == false)
check("no clear while inspect shown", IL.ShouldClearInspect(true, true) == false)

-- Must-fix 3: combat refresh returns before adding a line
check("refresh blocked in combat", IL.RefreshTooltipOK(true, "Player-OLD", "Player-OLD") == false)
check("refresh ok out of combat", IL.RefreshTooltipOK(false, "Player-OLD", "Player-OLD") == true)

-- Must-fix 4: tooltip refresh requires the tooltip's own unit GUID
check("refresh rejects missing tip guid", IL.RefreshTooltipOK(false, nil, "Player-OLD") == false)
check("refresh rejects other tip guid", IL.RefreshTooltipOK(false, "Player-NEW", "Player-OLD") == false)
check("refresh accepts matching tip guid", IL.RefreshTooltipOK(false, "Player-OLD", "Player-OLD") == true)

-- Should-fix 5: release our inspect on failure / timeout
check("release ours when incomplete", IL.ShouldReleaseInspect(true, false) == true)
check("completed owned inspect can clear", IL.ShouldClearInspect(true, false) == true)
check("never release someone else's inspect", IL.ShouldReleaseInspect(false, false) == false)
check("ours when pending ready", IL.OwnsBackgroundReady(true, false, nil, "Player-OLD") == true)
check("ours when loadOurs and guid match", IL.OwnsBackgroundReady(false, true, "Player-OLD", "Player-OLD") == true)
check("not ours when guid differs", IL.OwnsBackgroundReady(false, true, "Player-OLD", "Player-NEW") == false)
check("foreign ready drops ownership", IL.ForeignInspectReady(true, "Player-OLD", "Player-NEW") == true)
check("matching ready is not foreign", IL.ForeignInspectReady(true, "Player-OLD", "Player-OLD") == false)

-- Should-fix 6: wanted item filter and debounce
local wanted = { [19019] = true }
check("wanted item accepted", IL.WantedItem(wanted, 19019) == true)
check("unwanted AH item ignored", IL.WantedItem(wanted, 2589) == false)
check("wanted nil id ignored", IL.WantedItem(wanted, nil) == false)
check("debounce not ready", IL.DebounceReady(10.00, 10.05, 0.1) == false)
check("debounce ready", IL.DebounceReady(10.00, 10.10, 0.1) == true)

-- Should-fix 7: two-read stability before cache
local first = { ready = true, count = 16, pending = 0, avg = 60 }
local same = { ready = true, count = 16, pending = 0, avg = 60 }
local partial = { ready = true, count = 8, pending = 0, avg = 55 }
local pendingRead = { ready = false, count = 10, pending = 2, avg = 60 }
check("first read not settled", IL.ReadSettled(nil, first, false) == false)
check("two matching reads settle", IL.ReadSettled(first, same, false) == true)
check("partial mismatch not settled", IL.ReadSettled(first, partial, false) == false)
check("pending read not settled", IL.ReadSettled(first, pendingRead, false) == false)
check("confirm read settles", IL.ReadSettled(first, same, true) == true)
check("confirm zero count does not settle", IL.ReadSettled(first, { ready = true, count = 0, pending = 0 }, true) == false)
local prevA = { guid = "Player-A", ready = true, count = 17, pending = 0 }
local firstB = { guid = "Player-B", ready = true, count = 17, pending = 0 }
check("other guid first read not settled", IL.ReadSettled(prevA, firstB, false) == false)
check("other guid confirm not settled", IL.ReadSettled(prevA, firstB, true) == false)
check("same guid second read settles", IL.ReadSettled(prevA, { guid = "Player-A", ready = true, count = 17, pending = 0 }, false) == true)

-- UnitForGUID secret guard
local function secretGuidOf(unit)
  if unit == "mouseover" then return "S" end
  if unit == "target" then return "Player-OLD" end
  return nil
end
check("secret guid ignored on saved unit",
  IL.UnitForGUID("mouseover", "Player-OLD", secretGuidOf, function() return "target" end, secretIf("S")) == "target")
check("secret event guid rejected",
  IL.UnitForGUID("target", "S", secretGuidOf, function() return "target" end, secretIf("S")) == nil)

-- Timeout callback: only fire for the same waiting guid after loadUntil
check("timeout not waiting", IL.ItemLoadTimedOut(false, "Player-OLD", "Player-OLD", 20, 15) == false)
check("timeout wrong guid", IL.ItemLoadTimedOut(true, "Player-NEW", "Player-OLD", 20, 15) == false)
check("timeout not yet", IL.ItemLoadTimedOut(true, "Player-OLD", "Player-OLD", 14.9, 15) == false)
check("timeout reached", IL.ItemLoadTimedOut(true, "Player-OLD", "Player-OLD", 15, 15) == true)

-- Forward declaration: timeout callback must close over locals, not nil globals
local srcFile = assert(io.open(root .. "/ForeverPriceNotes/ItemLevel.lua", "r"))
local src = srcFile:read("*a")
srcFile:close()
local declAt = src:find("local stopItemLoads, paintInspect", 1, true)
local watchAt = src:find("local function watchItemLoads", 1, true)
check("forward declare before watchItemLoads", declAt ~= nil and watchAt ~= nil and declAt < watchAt)
check("timeout callback calls stopItemLoads", src:find("stopItemLoads()", 1, true) ~= nil)
check("timeout callback calls paintInspect", src:find("paintInspect()", 1, true) ~= nil)

-- Repeated watchItemLoads for the same GUID must not push the 5s deadline.
local clock = 10
local timers = {}
_G.GetTime = function() return clock end
_G.CreateFrame = function()
  local f = {}
  function f:RegisterEvent() end
  function f:UnregisterEvent() end
  function f:RegisterUnitEvent() end
  function f:SetScript() end
  function f:Hide() end
  function f:Show() end
  return f
end
_G.C_Timer = {
  After = function(delay, fn)
    timers[#timers + 1] = { at = clock + delay, fn = fn }
  end,
}
loadAddon("ForeverPriceNotes/Logic.lua", ns)
loadAddon("ForeverPriceNotes/ItemLevel.lua", ns)
check("watchItemLoads exported", type(ns.ItemLevel_WatchItemLoads) == "function")
ns.ItemLevel_WatchItemLoads("Player-OLD", "mouseover")
local X = ns.ItemLevel_InspectState
local firstUntil = X and X.loadUntil
check("first watch sets 5s deadline", firstUntil == 15 and X.waitingItems == true)
check("first watch schedules one timer", #timers == 1 and timers[1].at == 15)
clock = 12
ns.ItemLevel_WatchItemLoads("Player-OLD", "target")
check("repeat watch keeps original deadline", X.loadUntil == firstUntil)
check("repeat watch does not stack timers", #timers == 1)
clock = 15
timers[1].fn()
check("original timer clears wait at 5s", X.waitingItems == false and X.loadUntil == 0)

-- 0.19.7: combat hover must not call restricted inspect APIs.
local calls = { dist = 0, can = 0, notify = 0 }
local tipLines = {}
local combatLockdown = false
local playerInCombat = false
local inspectOpen = false
local hoverGuid = "Player-FRIEND"

_G.InCombatLockdown = function() return combatLockdown end
_G.UnitAffectingCombat = function(unit) return unit == "player" and playerInCombat end
_G.UnitGUID = function(unit)
  if unit == "party1" then return hoverGuid end
  if unit == "player" then return "Player-SELF" end
  return nil
end
_G.UnitIsPlayer = function(unit) return unit == "party1" or unit == "player" end
_G.UnitIsUnit = function(a, b) return a == b end
_G.CanInspect = function()
  calls.can = calls.can + 1
  return true
end
_G.CheckInteractDistance = function()
  calls.dist = calls.dist + 1
  return true
end
_G.NotifyInspect = function()
  calls.notify = calls.notify + 1
end
_G.InspectFrame = {
  IsShown = function() return inspectOpen end,
}

local tip = {
  lines = tipLines,
  GetUnit = function() return "Friendly", "party1" end,
  NumLines = function() return #tipLines end,
  GetName = function() return "GameTooltip" end,
  AddLine = function(_, text) tipLines[#tipLines + 1] = text end,
}
_G.GameTooltip = tip

local function resetHover()
  calls.dist, calls.can, calls.notify = 0, 0, 0
  for i = #tipLines, 1, -1 do tipLines[i] = nil end
  inspectOpen = false
  combatLockdown = false
  playerInCombat = false
  IL.InspectClear(X.inspect)
  X.inspect.lastAt = 0
  X.cache = IL.CacheReset(X.cache)
  X.loadOurs = false
  X.ourGuid = nil
  X.readyGuid = nil
end

local function hover()
  ns.ItemLevel_OnUnitTooltip(tip, { guid = hoverGuid })
end

local function noRestricted(prefix)
  check(prefix .. " CheckInteractDistance 0", calls.dist == 0, calls.dist)
  check(prefix .. " CanInspect 0", calls.can == 0, calls.can)
  check(prefix .. " NotifyInspect 0", calls.notify == 0, calls.notify)
end

check("OnUnitTooltip exported", type(ns.ItemLevel_OnUnitTooltip) == "function")

resetHover()
combatLockdown = true
hover()
noRestricted("lockdown uncached hover")

resetHover()
playerInCombat = true
hover()
noRestricted("UnitAffectingCombat uncached hover")

resetHover()
combatLockdown = true
IL.CacheSet(X.cache, hoverGuid, 62.4, clock)
hover()
noRestricted("lockdown cached hover")
check("lockdown cached hover shows Item Level",
  tipLines[1] ~= nil and tostring(tipLines[1]):find("Item Level", 1, true) ~= nil,
  tipLines[1])

resetHover()
playerInCombat = true
IL.CacheSet(X.cache, hoverGuid, 61.5, clock)
hover()
noRestricted("UnitAffectingCombat cached hover")
check("UnitAffectingCombat cached hover shows Item Level",
  tipLines[1] ~= nil and tostring(tipLines[1]):find("Item Level", 1, true) ~= nil,
  tipLines[1])

resetHover()
X.inspect.lastAt = clock
hover()
check("out of combat cooldown CheckInteractDistance 0", calls.dist == 0, calls.dist)
check("out of combat cooldown CanInspect 0", calls.can == 0, calls.can)
check("out of combat cooldown NotifyInspect 0", calls.notify == 0, calls.notify)

resetHover()
IL.InspectStart(X.inspect, "Player-OTHER", "party2", clock)
hover()
check("out of combat pending CheckInteractDistance 0", calls.dist == 0, calls.dist)
check("out of combat pending CanInspect 0", calls.can == 0, calls.can)
check("out of combat pending NotifyInspect 0", calls.notify == 0, calls.notify)

resetHover()
inspectOpen = true
hover()
check("out of combat inspectShown CheckInteractDistance 0", calls.dist == 0, calls.dist)
check("out of combat inspectShown CanInspect 0", calls.can == 0, calls.can)
check("out of combat inspectShown NotifyInspect 0", calls.notify == 0, calls.notify)

resetHover()
hover()
check("out of combat uncached hover calls CheckInteractDistance", calls.dist >= 1, calls.dist)
check("out of combat uncached hover calls CanInspect", calls.can >= 1, calls.can)
check("out of combat uncached hover calls NotifyInspect", calls.notify >= 1, calls.notify)

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
