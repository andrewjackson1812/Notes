-- Lua 5.1 tests for Notes 0.15.0 PvP tab. Not loaded by any TOC.
local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end
local function here(path)
  local src = root .. "/" .. path
  local chunk, err = loadfile(src)
  if not chunk then error(err) end
  return chunk
end

local ns = {}
here("ForeverPriceNotes/Logic.lua")("ForeverPriceNotes", ns)
here("ForeverPriceNotes/PvPLogic.lua")("ForeverPriceNotes", ns)
here("ForeverPriceNotes_PvPDB/PvPDB.lua")()

local P = ns.PvP
local passed, failed = 0, 0
local function check(name, cond)
  if cond then
    passed = passed + 1
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. "\n")
  end
end

local data = ForeverPriceNotes_PvPDB
check("db version", data and data.version == "0.15.0")
check("addon version", ns.VERSION == "0.15.0")
check("28 specs", data.specs and #data.specs == 28)

local loads = 0
_G.C_AddOns = {
  LoadAddOn = function()
    loads = loads + 1
    _G.ForeverPriceNotes_PvPDB = data
    return true
  end,
}
_G.LoadAddOn = _G.C_AddOns.LoadAddOn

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
  end
end

-- Combat refusal before anything is adopted. The global is cleared so Load
-- would have to call LoadAddOn.
_G.ForeverPriceNotes_PvPDB = nil
for _, mode in ipairs({ "on", "throw", "secret" }) do
  combat(mode)
  local before = loads
  local ok = P.Load()
  check("load " .. mode .. " false", ok == false)
  check("load " .. mode .. " no LoadAddOn", loads == before)
  local err = P.LoadError() or ""
  check("load " .. mode .. " out of combat", err:find("out of combat", 1, true) ~= nil)
end

local fired = false
local registered
combat("on")
local armed = P.ArmCombatRetry(function(event, fn)
  check("retry event", event == "PLAYER_REGEN_ENABLED")
  registered = fn
  return true
end, function()
  fired = true
end)
check("retry armed", armed == true)
check("retry once", P.ArmCombatRetry(function() return true end, function() end) == true)
combat("off")
_G.ForeverPriceNotes_PvPDB = nil
if registered then registered() end
check("retry fired", fired == true)
-- The ready callback does not itself load. Loading out of combat does.
local beforeOut = loads
check("load out of combat", P.Load() == true)
check("load out of combat once", loads == beforeOut + 1)
check("adopted version", P.DB() and P.DB().version == "0.15.0")

combat("on")
local beforeMem = loads
check("already loaded in combat", P.Load() == true)
check("already loaded skips LoadAddOn", loads == beforeMem)
combat("off")

-- Ranks
local ranks = P.RankRows()
check("14 ranks", #ranks == 14)
check("rank 1 titles", ranks[1].a == "Private" and ranks[1].h == "Scout" and ranks[1].rp == 750)
check("rank 14 titles", ranks[14].a == "Grand Marshal" and ranks[14].h == "High Warlord")
check("rank point total", ranks[14].cum == 24750)

local db = P.DB()
check("boots marks are Darkspear", db.blue[8].slot == "Feet" and db.blue[8].bg == "di" and db.blue[8].marks == 10)
local headSeal
for i = 1, #db.seals do
  if db.seals[i].slot == "Head" then headSeal = db.seals[i] end
end
check("head seal id", headSeal and headSeal.id == 275241 and headSeal.rank == 13)
check("eight seals", #db.seals == 8)

-- Every build is 51 points and no rank exceeds its max.
local specCount = 0
local buildCount = 0
for i = 1, #db.specs do
  local s = db.specs[i]
  local list = P.Builds(s.cls, s.key)
  if #list > 0 then specCount = specCount + 1 end
  for b = 1, #list do
    buildCount = buildCount + 1
    local exp = P.Expand(s.cls, list[b])
    check(s.cls .. ":" .. s.key .. " #" .. b .. " expands", exp ~= nil and exp.sum == 51)
    if exp then
      for ti = 1, 3 do
        check(s.cls .. ":" .. s.key .. " tree " .. ti, exp.totals[ti] == (list[b].totals[ti] or -1))
      end
    end
  end
end
check("28 specs have a build", specCount == 28)
check("at least 28 builds", buildCount >= 28)

local holy = P.Builds("PALADIN", "holy")[1]
local holyExp = P.Expand("PALADIN", holy)
check("holy split", holyExp and holyExp.totals[1] == 32 and holyExp.totals[2] == 7 and holyExp.totals[3] == 12)
local focus
for i = 1, #holyExp.trees[1].nodes do
  local n = holyExp.trees[1].nodes[i]
  if n.name == "Spiritual Focus" then focus = n end
end
check("spiritual focus", focus and focus.pts == 5 and focus.max == 5 and focus.row == 0 and focus.col == 1 and focus.state == "gold")
local strength
for i = 1, #holyExp.trees[1].nodes do
  if holyExp.trees[1].nodes[i].name == "Divine Strength" then strength = holyExp.trees[1].nodes[i] end
end
check("divine strength unpicked", strength and strength.pts == 0 and strength.state == "gray")

-- Learn orders that matched the decoded build are present. Others are absent on purpose.
check("arms learn order", db.orders["WARRIOR:arms"] and #db.orders["WARRIOR:arms"] > 0)
local armsSum = 0
for i = 1, #db.orders["WARRIOR:arms"] do armsSum = armsSum + db.orders["WARRIOR:arms"][i][2] end
check("arms learn order is 51", armsSum == 51)

-- Toggles
local saved = {}
P.Normalize(saved)
check("default tab on", saved.pvpToggles.tab == true)
check("default consumables off", saved.pvpToggles.catConsumables == false)
check("default compare off", saved.pvpToggles.talCompare == false)
check("default grid", saved.pvpToggles.talView == "grid")
check("default endgame", saved.pvpToggles.list == "endgame")
saved.pvpToggles.tab = false
saved.pvpToggles.viewGear = false
P.Normalize(saved)
check("false stays false", saved.pvpToggles.tab == false and saved.pvpToggles.viewGear == false)
check("missing key filled", saved.pvpToggles.viewBis == true)
check("tab hidden when off", P.TabVisible(saved) == false)
local hidden = P.HiddenReason(saved)
check("hidden reason", type(hidden) == "string" and hidden:find("Settings", 1, true) ~= nil)
saved.pvpToggles.tab = true
saved.pvpToggles.viewGear = false
saved.pvpToggles.viewBis = false
saved.pvpToggles.viewTalents = false
saved.pvpToggles.viewRanks = false
check("all views off hides tab", P.TabVisible(saved) == false)
saved.pvpToggles.viewRanks = true
check("one view shows tab", P.TabVisible(saved) == true)

local keys = {}
for i = 1, #P.TOGGLE_KEYS do keys[P.TOGGLE_KEYS[i]] = true end
local need = {
  "tab", "viewGear", "viewBis", "viewTalents", "viewRanks", "faction",
  "tierRare", "tierEpic", "tierR14", "bgWsg", "bgAb", "bgAv", "bgDi",
  "catWorld", "catRankRewards", "catConsumables", "gearSlot", "gearSource", "gearSearch", "gearUsable",
  "list", "bisSource", "bisCost", "bisAlt", "bisQuality", "bisCompact",
  "talView", "talUnpicked", "talCompare", "talKeys", "talNodes", "talChanges", "talNotes", "talCompact",
  "rankTitles", "rankSeals", "rankR14", "rankVendors", "rankBoth",
}
check("toggle key count", #need >= 37)
for i = 1, #need do
  check("toggle " .. need[i], keys[need[i]] == true)
end

-- Faction and battleground filters.
local filt = {}
P.Normalize(filt)
P.Set(filt, "faction", "H")
P.Set(filt, "gearSearch", "Grand Marshal")
local hordeRows = P.GearRows(filt, "H", "WARRIOR")
local sawAlliance = false
for i = 1, #hordeRows do
  if hordeRows[i].side == "A" then sawAlliance = true end
end
check("horde filter drops alliance", sawAlliance == false)
P.Set(filt, "gearSearch", "")
P.Set(filt, "faction", "B")
P.Set(filt, "bgWsg", false)
P.Set(filt, "bgAb", true)
P.Set(filt, "bgAv", true)
P.Set(filt, "bgDi", true)
local noWsg = P.GearRows(filt, "A", nil)
local sawWsg = false
for i = 1, #noWsg do
  if noWsg[i].bg == "wsg" then sawWsg = true end
end
check("wsg toggle hides wsg rows", sawWsg == false)

-- BiS rows exist for the two example classes.
check("ret endgame", #P.BisRows("PALADIN", "retribution", "endgame") > 0)
check("enhancement endgame", #P.BisRows("SHAMAN", "enhancement", "endgame") > 0)
local ret = P.BisRows("PALADIN", "retribution", "endgame")
local named = false
for i = 1, #ret do
  if ret[i].aname and ret[i].aname:find("Sunderer", 1, true) and ret[i].a then named = true end
end
check("sunderer has an id", named == true)

-- Compare guard: a secret talent read fails closed.
_G.GetTalentInfo = function() return "S", nil, nil, nil, "S" end
_G.issecretvalue = function(v) return v == "S" end
local mine, why = P.ReadTalents()
check("secret talent read", mine == nil and type(why) == "string")
_G.GetTalentInfo = function() error("talent boom") end
local boom = P.ReadTalents()
check("talent throw", boom == nil)

-- American spelling in the new sources. Talent text is normalized at build time.
local files = {
  "ForeverPriceNotes/PvP.lua",
  "ForeverPriceNotes/PvPLogic.lua",
  "ForeverPriceNotes_PvPDB/PvPDB.lua",
  "ForeverPriceNotes_PvPDB/README.md",
  "CHANGELOG.md",
  "HANDOFF.md",
}
local bad = { "colour", "grey", "favourite", "honour", "armour", "defence", "cancelled", "centre" }
for i = 1, #files do
  local f = io.open(root .. "/" .. files[i], "r")
  if f then
    local text = f:read("*a") or ""
    f:close()
    local lower = text:lower()
    for w = 1, #bad do
      check("spelling " .. files[i] .. " " .. bad[w], lower:find(bad[w], 1, true) == nil)
    end
    check("no home path " .. files[i], text:find("/Users/", 1, true) == nil and text:find("/Volumes/", 1, true) == nil)
  else
    check("open " .. files[i], false)
  end
end

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("ok %d", passed))
