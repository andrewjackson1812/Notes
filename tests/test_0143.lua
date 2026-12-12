-- Lua 5.1 tests for Notes 0.14.3 audit fixes. Not loaded by any TOC.
local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end
local function here(path)
  local src = root .. "/" .. path
  local chunk, err = loadfile(src)
  if not chunk then error(err) end
  return chunk
end

local ns = {}
local files = {
  "ForeverPriceNotes/Logic.lua",
  "ForeverPriceNotes/QuestLogic.lua",
  "ForeverPriceNotes/RewardLogic.lua",
  "ForeverPriceNotes/QuestWorldLogic.lua",
  "ForeverPriceNotes/BISLogic.lua",
  "ForeverPriceNotes/ProfLogic.lua",
  "ForeverPriceNotes/TierLogic.lua",
  "ForeverPriceNotes/GoldInstances.lua",
  "ForeverPriceNotes/ItemLevelLogic.lua",
  "ForeverPriceNotes/MapZoomLogic.lua",
  "ForeverPriceNotes/GearPlan.lua",
  "ForeverPriceNotes/AHLogic.lua",
}
for i = 1, #files do
  here(files[i])("ForeverPriceNotes", ns)
end

local passed, failed = 0, 0
local function check(name, cond)
  if cond then
    passed = passed + 1
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. "\n")
  end
end

local loads = 0
local function armLoad(name, fill)
  _G.C_AddOns = {
    LoadAddOn = function(addon)
      loads = loads + 1
      if fill then fill(addon) end
      return true
    end,
  }
  _G.LoadAddOn = _G.C_AddOns.LoadAddOn
end

local function combat(mode)
  if mode == "off" then
    _G.InCombatLockdown = function() return false end
    _G.issecretvalue = function() return false end
  elseif mode == "on" then
    _G.InCombatLockdown = function() return true end
    _G.issecretvalue = function() return false end
  elseif mode == "throw" then
    _G.InCombatLockdown = function() error("combat check failed") end
    _G.issecretvalue = function() return false end
  elseif mode == "secret" then
    _G.InCombatLockdown = function() return "S" end
    _G.issecretvalue = function(v) return v == "S" end
  elseif mode == "missing" then
    _G.InCombatLockdown = nil
    _G.issecretvalue = nil
  end
end

-- helper
combat("off")
check("not combat", ns.IsInCombat() == false)
combat("on")
check("in combat", ns.IsInCombat() == true)
combat("throw")
check("combat throw", ns.IsInCombat() == true)
combat("secret")
check("combat secret", ns.IsInCombat() == true)
combat("missing")
check("no combat api", ns.IsInCombat() == false)

local function refuse(name, fn, errFn)
  for _, mode in ipairs({ "on", "throw", "secret" }) do
    combat(mode)
    local before = loads
    local ok = fn()
    check(name .. " " .. mode .. " returns false", ok == false)
    check(name .. " " .. mode .. " does not LoadAddOn", loads == before)
    if errFn then
      local err = errFn()
      check(name .. " " .. mode .. " says out of combat", type(err) == "string" and err:find("out of combat", 1, true) ~= nil)
    end
  end
end

armLoad("ForeverPriceNotes_QuestDB")
_G.ForeverPriceNotesQuestData = nil
refuse("Quest_EnsureLoaded", ns.Quest_EnsureLoaded, ns.Quest_LoadError)

armLoad("ForeverPriceNotes_RewardDB")
_G.ForeverPriceNotes_RewardDB = nil
refuse("RW.Load", function() return ns.RW.Load() end, ns.RW.LoadError)

armLoad("ForeverPriceNotes_SpawnDB")
_G.ForeverPriceNotesSpawnData = nil
refuse("EnsureSpawns", function() return ns.QW.EnsureSpawns() end, ns.QW.SpawnError)

armLoad("ForeverPriceNotes_BISDB")
_G.ForeverPriceNotes_BISDB = nil
refuse("BIS_Load", ns.BIS_Load, ns.BIS_LoadError)

combat("on")
local beforeProf = loads
check("Prof_LoadSources combat", ns.Prof_LoadSources() == false)
check("Prof_LoadSources combat no load", loads == beforeProf)
combat("throw")
check("Prof_LoadSources throw", ns.Prof_LoadSources() == false)
check("Prof_LoadSources throw no load", loads == beforeProf)
combat("secret")
check("Prof_LoadSources secret", ns.Prof_LoadSources() == false)
check("Prof_LoadSources secret no load", loads == beforeProf)

combat("on")
check("GearPlan_MayLoad combat", ns.GearPlan_MayLoad() == false)
combat("throw")
check("GearPlan_MayLoad throw", ns.GearPlan_MayLoad() == false)
combat("secret")
check("GearPlan_MayLoad secret", ns.GearPlan_MayLoad() == false)
combat("off")
check("GearPlan_MayLoad clear", ns.GearPlan_MayLoad() == true)

-- already in memory: combat must not call LoadAddOn
combat("on")
local beforeMem = loads
_G.ForeverPriceNotesQuestData = { q = {} }
check("quest data in memory", ns.Quest_EnsureLoaded() == true)
check("quest data in memory no load", loads == beforeMem)

-- out of combat, a loader that is not yet in memory does call LoadAddOn
combat("off")
_G.ForeverPriceNotes_RewardDB = nil
local beforeOut = loads
armLoad("ForeverPriceNotes_RewardDB", function()
  _G.ForeverPriceNotes_RewardDB = { items = {}, q = {} }
end)
check("reward loads out of combat", ns.RW.Load() == true)
check("reward LoadAddOn once", loads == beforeOut + 1)

-- Tier date text
check("tier adopt", ns.Tier.Adopt({ classes = {}, tiers = {}, raidOpens = "2026-12-09" }) == true)
local unlock = ns.RaidDayEpoch(20261209)
check("tier before", ns.Tier.RaidOpenClause(unlock - 10) == "The raids open Dec 9, 2026.")
check("tier on day", ns.Tier.RaidOpenClause(unlock) == "The drop is not in the data yet.")
check("tier after", ns.Tier.RaidOpenClause(unlock + 86400) == "The drop is not in the data yet.")

-- Gold calendar fallback
local function at(ymd)
  _G.time = function() return ns.RaidDayEpoch(ymd) + 3600 end
end
_G.issecretvalue = function(v) return v == "S" end
_G.C_DateAndTime = {
  GetCurrentCalendarTime = function()
    return { year = "S", month = "S", monthDay = "S" }
  end,
}
ns._goldNow = nil
at(20261212)
local secretDate = ns.goldServerDate()
check("secret calendar falls back", secretDate and secretDate.year == 2026 and secretDate.month == 12 and secretDate.monthDay == 12)
check("secret calendar raids open", ns.goldRaidsOpen() == true)
at(20261208)
check("secret calendar before unlock", ns.goldRaidsOpen() == false)
_G.C_DateAndTime = nil
at(20261212)
check("missing calendar falls back", ns.goldRaidsOpen() == true)
local round = ns.EpochToUTCDate(ns.RaidDayEpoch(20261209))
check("epoch date roundtrip", round and round.year == 2026 and round.month == 12 and round.monthDay == 9)

-- Item level cursor
local x, y = ns.ILVL.CursorUI(function() return 100, 200 end, function() return 2 end, function() return false end)
check("cursor scale", x == 50 and y == 100)
local hidden = ns.ILVL.CursorUI(function() return 100, 200 end, function() return 2 end, function(v) return v == 100 end)
check("cursor secret", hidden == nil)
local thrown = ns.ILVL.CursorUI(function() error("cursor") end, function() return 1 end, function() return false end)
check("cursor throw", thrown == nil)
local badScale = ns.ILVL.CursorUI(function() return 10, 20 end, function() error("scale") end, function() return false end)
check("scale throw", badScale == nil)

-- Map dot cache and secret map id
local move, st = ns.MapDot_Move(nil, 3, 4, 1)
check("dot first move", move == true and st and st.x == 3 and st.y == 4 and st.facing == 1)
local again = ns.MapDot_Move(st, 3, 4, 1)
check("dot cached", again == false)
local turned, st2 = ns.MapDot_Move(st, 3, 4, 2)
check("dot facing change", turned == true and st2.facing == 2)
local key = ns.MapWorld_Key(42, 1.5, 7, function() return false end)
check("map key", key == "42:1.5:7")
local secretKey = ns.MapWorld_Key(42, 1.5, 7, function(v) return v == 42 end)
check("secret map id", secretKey == nil)
local thrownKey = ns.MapWorld_Key(42, 1, 0, function() error("secret") end)
check("secret throw map id", thrownKey == nil)

-- Reply buttons: do not show after the tooltip has closed.
check("reply tooltip missing", ns.AH_ItemRefShown(nil) == false)
check("reply tooltip hidden", ns.AH_ItemRefShown({ IsShown = function() return false end }) == false)
check("reply tooltip shown", ns.AH_ItemRefShown({ IsShown = function() return true end }) == true)
check("reply tooltip throw", ns.AH_ItemRefShown({ IsShown = function() error("closed") end }) == false)

-- normalizeDB still runs if QuestLogic did not define normalizeLinkedQuests.
local savedNorm = ns.normalizeLinkedQuests
ns.normalizeLinkedQuests = nil
local bare = ns.normalizeDB({
  tabs = { { id = "1", name = "Notes", text = "keep me", linkedQuests = { 5 } } },
})
check("normalize without linker", type(bare) == "table" and bare.tabs and bare.tabs[1].text == "keep me" and bare.tabs[1].linkedQuests == nil)
ns.normalizeLinkedQuests = savedNorm
local kept = ns.normalizeDB({
  tabs = { { id = "1", name = "Notes", text = "keep me", linkedQuests = { 5, 5, 0 } } },
})
check("normalize keeps quest id", kept.tabs[1].linkedQuests and kept.tabs[1].linkedQuests[1] == 5 and #kept.tabs[1].linkedQuests == 1)

-- Quests tab: one PLAYER_REGEN_ENABLED retry after a combat refusal.
ns.Quest_AdoptData(nil)
_G.ForeverPriceNotesQuestData = nil
combat("on")
check("retry setup refused", ns.Quest_EnsureLoaded() == false)
local events, handler, ready = {}, nil, 0
local armed = ns.Quest_ArmCombatRetry(function(ev, fn)
  events[#events + 1] = ev
  handler = fn
end, function()
  ready = ready + 1
  combat("off")
  _G.ForeverPriceNotesQuestData = { q = {} }
  ns.Quest_EnsureLoaded()
end)
check("retry armed", armed == true)
check("retry event", events[1] == "PLAYER_REGEN_ENABLED" and #events == 1)
local again = ns.Quest_ArmCombatRetry(function()
  events[#events + 1] = "again"
end, function() end)
check("retry stays one shot", again == true and #events == 1)
check("retry handler", type(handler) == "function")
handler()
check("retry loaded", ready == 1 and ns.Quest_IsLoaded() == true)
handler()
check("retry handler once", ready == 1)
combat("off")
check("retry not armed when loaded", ns.Quest_ArmCombatRetry(function()
  events[#events + 1] = "late"
end, function() end) == false)
check("retry no late register", #events == 1)

if failed > 0 then
  io.stderr:write(string.format("%d passed, %d failed\n", passed, failed))
  os.exit(1)
end
print(string.format("%d passed, %d failed", passed, failed))
