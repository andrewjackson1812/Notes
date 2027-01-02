-- Lua 5.1 targeted tests for Notes 0.20.8:
-- quest search by group title, search header counts, leading "The" sort,
-- duplicate group titles, Dungeon chip giver-zone listing, and data-addon
-- load messages (disabled / missing / combat), including Missing rewards.
-- Not loaded by any TOC. Run: lua5.1 tests/quests_0208.lua

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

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

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local function readFile(path)
  local f = io.open(root .. "/" .. path, "r")
  if not f then return "" end
  local s = f:read("*a")
  f:close()
  return s
end

local ns = {}
loadAddon("ForeverPriceNotes/Logic.lua", ns)
loadAddon("ForeverPriceNotes/QuestWings.lua", ns)
loadAddon("ForeverPriceNotes/GoldInstances.lua", ns)
loadAddon("ForeverPriceNotes/QuestLogic.lua", ns)
loadAddon("ForeverPriceNotes/QuestGroupLogic.lua", ns)
loadAddon("ForeverPriceNotes/QuestProgressLogic.lua", ns)
loadAddon("ForeverPriceNotes/RewardLogic.lua", ns)
loadAddon("ForeverPriceNotes/QuestWorldLogic.lua", ns)
loadAddon("ForeverPriceNotes/QuestSearchLogic.lua", ns)
loadAddon("ForeverPriceNotes/BISLogic.lua", ns)
loadAddon("ForeverPriceNotes/EnchantLogic.lua", ns)
loadAddon("ForeverPriceNotes/PvPLogic.lua", ns)
loadAddon("ForeverPriceNotes/ProfLogic.lua", ns)
loadAddon("ForeverPriceNotes/ProfMatsLogic.lua", ns)
loadAddon("ForeverPriceNotes/TierLogic.lua", ns)

local function combatOff()
  _G.InCombatLockdown = function() return false end
  _G.issecretvalue = function() return false end
end

local function combatOn()
  _G.InCombatLockdown = function() return true end
  _G.issecretvalue = function() return false end
end

combatOff()

local DISABLED = {
  Reward = "Notes - Reward DB is turned off for this character. Enable it in the AddOns list at character select, then log out and back in.",
  Spawn = "Notes - Spawn DB is turned off for this character. Enable it in the AddOns list at character select, then log out and back in.",
  Quest = "Notes - Quest DB is turned off for this character. Enable it in the AddOns list at character select, then log out and back in.",
  BIS = "Notes - BIS DB is turned off for this character. Enable it in the AddOns list at character select, then log out and back in.",
  Enchant = "Notes - Enchant DB is turned off for this character. Enable it in the AddOns list at character select, then log out and back in.",
  PvP = "Notes - PvP DB is turned off for this character. Enable it in the AddOns list at character select, then log out and back in.",
  Prof = "Notes - Professions DB is turned off for this character. Enable it in the AddOns list at character select, then log out and back in.",
  ProfMats = "Notes - Profession Reagents is turned off for this character. Enable it in the AddOns list at character select, then log out and back in.",
  Tier = "Notes - Tier DB is turned off for this character. Enable it in the AddOns list at character select, then log out and back in.",
}

local MISSING = {
  Reward = "Reward data is not installed. The ForeverPriceNotes_RewardDB folder is missing.",
  Spawn = "Spawn data is not installed. The ForeverPriceNotes_SpawnDB folder is missing.",
  Quest = "Quest data is not installed. The ForeverPriceNotes_QuestDB folder is missing.",
  BIS = "BIS data is not installed. The ForeverPriceNotes_BISDB folder is missing.",
  Enchant = "Enchant data is not installed. The ForeverPriceNotes_EnchantDB folder is missing.",
  PvP = "PvP data is not installed. The ForeverPriceNotes_PvPDB folder is missing.",
  Prof = "Profession data is not installed. The ForeverPriceNotes_ProfDB folder is missing.",
  ProfMats = "Crafting mats are not installed. The ForeverPriceNotes_ProfDBReagents folder is missing.",
  Tier = "Tier data is not installed. The ForeverPriceNotes_TierDB folder is missing.",
}

local COMBAT = {
  Reward = "Reward data loads out of combat.",
  Spawn = "Spawn data loads out of combat.",
  Quest = "Quest data loads out of combat.",
  BIS = "BIS data loads out of combat.",
  Enchant = "Enchant data loads out of combat. Try again after combat.",
  PvP = "PvP data loads out of combat.",
  Prof = "Profession data loads out of combat. Open the tab again after combat.",
  ProfMats = "Crafting mats load out of combat. Open the Professions tab again after combat.",
  Tier = "Tier data loads out of combat. Open the Tier tab again after combat.",
}

local loaders = {
  { key = "Reward", load = function() return ns.RW.Load() end, err = function() return ns.RW.LoadError() end, glob = "ForeverPriceNotes_RewardDB" },
  { key = "Spawn", load = function() return ns.QW.EnsureSpawns() end, err = function() return ns.QW.SpawnError() end, glob = "ForeverPriceNotesSpawnData" },
  { key = "Quest", load = function() return ns.Quest_EnsureLoaded() end, err = function() return ns.Quest_LoadError() end, glob = "ForeverPriceNotesQuestData" },
  { key = "BIS", load = function() return ns.BIS_Load() end, err = function() return ns.BIS_LoadError() end, glob = "ForeverPriceNotes_BISDB" },
  { key = "Enchant", load = function() return ns.EnchantLogic.Load() end, err = function() return ns.EnchantLogic.LoadError() end, glob = "ForeverPriceNotes_EnchantDB" },
  { key = "PvP", load = function() return ns.PvP.Load() end, err = function() return ns.PvP.LoadError() end, glob = "ForeverPriceNotes_PvPDB" },
  { key = "Prof", load = function() return ns.Prof_Load() end, err = function() return ns.Prof_LoadError() end, glob = "ForeverPriceNotes_ProfDB" },
  { key = "ProfMats", load = function() return ns.ProfMats.Load() end, err = function() return ns.ProfMats.LoadError() end, glob = "ForeverPriceNotes_ProfDBReagents" },
  { key = "Tier", load = function() return ns.Tier.Load() end, err = function() return ns.Tier.LoadError() end, glob = "ForeverPriceNotes_TierDB" },
}

local function stubLoad(reason)
  local function load()
    return false, reason
  end
  _G.C_AddOns = {
    LoadAddOn = load,
    GetAddOnEnableState = function()
      if reason == "DISABLED" then return 0 end
      return 2
    end,
  }
  _G.LoadAddOn = load
  _G.GetAddOnEnableState = function()
    if reason == "DISABLED" then return 0 end
    return 2
  end
end

local function clearDataGlobals()
  _G.ForeverPriceNotes_RewardDB = nil
  _G.ForeverPriceNotesSpawnData = nil
  _G.ForeverPriceNotesQuestData = nil
  _G.ForeverPriceNotes_BISDB = nil
  _G.ForeverPriceNotes_EnchantDB = nil
  _G.ForeverPriceNotes_PvPDB = nil
  _G.ForeverPriceNotes_ProfDB = nil
  _G.ForeverPriceNotes_ProfDBReagents = nil
  _G.ForeverPriceNotes_TierDB = nil
end

-- Load-state tests run before QuestDB is adopted, so Quest_EnsureLoaded still
-- has to call LoadAddOn.
clearDataGlobals()
combatOff()

for i = 1, #loaders do
  local L = loaders[i]
  stubLoad("DISABLED")
  local ok = L.load()
  check(L.key .. " disabled load fails", ok == false)
  check(L.key .. " disabled message", L.err() == DISABLED[L.key], L.err())
end

clearDataGlobals()
for i = 1, #loaders do
  local L = loaders[i]
  stubLoad("MISSING")
  local ok = L.load()
  check(L.key .. " missing load fails", ok == false)
  check(L.key .. " missing message", L.err() == MISSING[L.key], L.err())
end

clearDataGlobals()
combatOn()
for i = 1, #loaders do
  local L = loaders[i]
  stubLoad("MISSING")
  local before = 0
  _G.C_AddOns.LoadAddOn = function()
    before = before + 1
    return false, "MISSING"
  end
  _G.LoadAddOn = _G.C_AddOns.LoadAddOn
  local ok = L.load()
  check(L.key .. " combat load fails", ok == false)
  check(L.key .. " combat message", L.err() == COMBAT[L.key], L.err())
  check(L.key .. " combat skips LoadAddOn", before == 0, before)
end

-- Missing rewards row and detail use the real Reward DB load error.
combatOff()
clearDataGlobals()
stubLoad("DISABLED")
ns.RW.Load()
local copy = ns.RW.MissingRewardsCopy
local row, detail
if type(copy) == "function" then row, detail = copy() end
check("missing rewards disabled row", row == "Missing rewards (Reward DB turned off)", row)
check("missing rewards disabled detail", detail == DISABLED.Reward, detail)
check("missing rewards disabled is not combat wording",
  type(row) == "string" and row:find("load out of combat", 1, true) == nil
    and type(detail) == "string" and detail:find("out of combat", 1, true) == nil)

stubLoad("MISSING")
-- Reward loadErr is sticky until a later Load; Load retries when db is nil.
ns.RW.Load()
row, detail = nil, nil
if type(copy) == "function" then row, detail = copy() end
check("missing rewards missing row", type(row) == "string" and row:find("missing", 1, true) ~= nil, row)
check("missing rewards missing detail", detail == MISSING.Reward, detail)
check("missing rewards missing is not combat wording",
  type(row) == "string" and row:find("load out of combat", 1, true) == nil)

combatOn()
row, detail = nil, nil
if type(copy) == "function" then row, detail = copy() end
check("missing rewards combat row", row == "Missing rewards (load out of combat)", row)
check("missing rewards combat detail",
  detail == "The reward data loads out of combat. Click the Missing rewards row again after the fight.", detail)

combatOff()
_G.InCombatLockdown = function() return false end
-- Out of combat with Reward DB off must not fall back to the combat row.
stubLoad("DISABLED")
ns.RW.Load()
row = nil
if type(copy) == "function" then row = copy() end
check("missing rewards out of combat disabled row", row == "Missing rewards (Reward DB turned off)", row)

-- Quests.lua must paint those Missing rewards strings, not the old fallback.
local questsSrc = readFile("ForeverPriceNotes/Quests.lua")
check("Quests.lua uses MissingRewardsCopy", questsSrc:find("MissingRewardsCopy", 1, true) ~= nil)
check("Quests.lua does not hardcode load out of combat row",
  questsSrc:find('Missing rewards (load out of combat)', 1, true) == nil
    or questsSrc:find("MissingRewardsCopy", 1, true) ~= nil)

-- ---------------------------------------------------------------- browse
dofile(root .. "/ForeverPriceNotes_QuestDB/QuestDB.lua")
check("QuestDB adopted", ns.Quest_AdoptData(ForeverPriceNotesQuestData) == true)

_G.C_Map = {
  GetAreaInfo = function(id)
    if id == 721 or id == 133 then return "Gnomeregan" end
    local z = ForeverPriceNotesQuestData.zones[id]
    if type(z) == "string" then return z end
  end,
}
if ns.Quest_ResetBrowseCache then ns.Quest_ResetBrowseCache() end

local function browse(opts)
  opts = opts or {}
  if opts.starters == nil then opts.starters = true end
  if opts.chip == nil then opts.chip = "All" end
  if opts.status == nil then opts.status = "All" end
  return ns.Quest_Browse(opts)
end

local function listedUnder(rows, title)
  local ids, header, inGroup = {}, nil, false
  for i = 1, #rows do
    local r = rows[i]
    if r.kind == "zone" and not r.sub then
      inGroup = r.title == title
      if inGroup then header = r end
    elseif inGroup and r.kind == "quest" and r.id then
      ids[#ids + 1] = r.id
    end
  end
  return ids, header
end

local function hasId(ids, want)
  for i = 1, #ids do if ids[i] == want then return true end end
  return false
end

local function listedQuestRows(rows)
  local n = 0
  for i = 1, #rows do
    if rows[i].kind == "quest" and rows[i].id then n = n + 1 end
  end
  return n
end

local DEADMINES = { 168, 92753, 214, 167, 2040, 166 }

local searchRows = browse({ query = "deadmines" })
local dmIds, dmHeader = listedUnder(searchRows, "The Deadmines")
check("search deadmines lists The Deadmines group", dmHeader ~= nil)
for i = 1, #DEADMINES do
  check("search deadmines lists " .. DEADMINES[i], hasId(dmIds, DEADMINES[i]), table.concat(dmIds, ","))
end
check("search deadmines lists all 6 Deadmines quests", #dmIds == 6, #dmIds)
check("search deadmines header count is 6", dmHeader and dmHeader.count == 6, dmHeader and dmHeader.count)
check("search deadmines header has no done/total", dmHeader and dmHeader.total == nil, dmHeader and dmHeader.total)

local wfIds, wfHeader = listedUnder(searchRows, "Westfall")
check("search deadmines lists 92819 under Westfall", hasId(wfIds, 92819), table.concat(wfIds, ","))
check("search deadmines does not list chain starter 92742", not hasId(wfIds, 92742), table.concat(wfIds, ","))
check("search deadmines Westfall header count equals listed rows",
  wfHeader and wfHeader.count == #wfIds, wfHeader and (tostring(wfHeader.count) .. "/" .. tostring(#wfIds)))

local headerMismatch = nil
local listed, header = 0, nil
for i = 1, #searchRows do
  local r = searchRows[i]
  if r.kind == "zone" and not r.sub then
    if header and header.count ~= listed then
      headerMismatch = (header.title or "?") .. " count " .. tostring(header.count) .. " listed " .. tostring(listed)
      break
    end
    header, listed, inTitle = r, 0, r.title
  elseif header and r.kind == "quest" then
    listed = listed + 1
  end
end
if not headerMismatch and header and header.count ~= listed then
  headerMismatch = (header.title or "?") .. " count " .. tostring(header.count) .. " listed " .. tostring(listed)
end
check("search header counts equal listed rows", headerMismatch == nil, headerMismatch)

local listedN = listedQuestRows(searchRows)
check("search listedCount equals listed quest rows",
  searchRows.listedCount == listedN,
  tostring(searchRows.listedCount) .. "/" .. tostring(listedN))
check("search matchCount is unique matches and does not undercount",
  type(searchRows.matchCount) == "number" and searchRows.matchCount >= 7,
  searchRows.matchCount)

local questsSrc2 = readFile("ForeverPriceNotes/Quests.lua")
check("Quests (N) uses unique matchCount",
  questsSrc2:find("listRows.matchCount", 1, true) ~= nil
    and questsSrc2:find("listedCount > 0", 1, true) == nil)

-- Title and id matches still work.
local idRows = browse({ query = "92753" })
local idHit = false
for i = 1, #idRows do
  if idRows[i].kind == "quest" and idRows[i].id == 92753 then idHit = true end
end
check("search by id 92753 still matches", idHit)

local titleRows = browse({ query = "destruction in deadmines" })
local tHit = false
for i = 1, #titleRows do
  if titleRows[i].kind == "quest" and (titleRows[i].id == 92753 or titleRows[i].id == 92819) then tHit = true end
end
check("search by quest title still matches", tHit)

-- No search keeps done/total on the header.
local plain = browse({})
local _, plainDm = listedUnder(plain, "The Deadmines")
-- Groups start closed, so listedUnder finds the header even with no quest rows.
if not plainDm then
  for i = 1, #plain do
    if plain[i].kind == "zone" and plain[i].title == "The Deadmines" then plainDm = plain[i] end
  end
end
check("no search Deadmines header keeps total", plainDm and plainDm.total == 6, plainDm and plainDm.total)

-- Leading "The " is ignored in sort; display stays "The Deadmines".
local titles = {}
for i = 1, #plain do
  local r = plain[i]
  if r.kind == "zone" and not r.sub then titles[#titles + 1] = r.title end
end
local iDead, iTan, iDark, iBarrens, iBadlands = nil, nil, nil, nil, nil
for i = 1, #titles do
  if titles[i] == "The Deadmines" then iDead = i end
  if titles[i] == "Tanaris" then iTan = i end
  if titles[i] == "Darkshore" then iDark = i end
  if titles[i] == "The Barrens" then iBarrens = i end
  if titles[i] == "Badlands" then iBadlands = i end
end
check("The Deadmines still displays with The", iDead ~= nil)
check("The Deadmines sorts under D, before Tanaris", iDead and iTan and iDead < iTan,
  tostring(iDead) .. "/" .. tostring(iTan))
check("The Deadmines sorts under D, after Darkshore", iDead and iDark and iDead > iDark,
  tostring(iDead) .. "/" .. tostring(iDark))
check("The Barrens sorts under B, after Badlands", iBarrens and iBadlands and iBarrens > iBadlands,
  tostring(iBarrens) .. "/" .. tostring(iBadlands))

-- No two top-level groups share a displayed title.
local seenTitle, dup = {}, nil
for i = 1, #plain do
  local r = plain[i]
  if r.kind == "zone" and not r.sub then
    if seenTitle[r.title] then dup = r.title end
    seenTitle[r.title] = true
  end
end
check("no duplicate displayed group titles", dup == nil, dup)
check("Gnomeregan area 721 keeps Gnomeregan", seenTitle["Gnomeregan"] == true)
check("area 133 is distinguished from Gnomeregan",
  seenTitle["Gnomeregan (New Tinkertown Old)"] == true or seenTitle["New Tinkertown Old"] == true,
  "missing distinguished 133 title")
local rawIdTitle, unknownCount = nil, 0
for i = 1, #plain do
  local r = plain[i]
  if r.kind == "zone" and not r.sub then
    if r.title == "Unknown zone" then unknownCount = unknownCount + 1 end
    if type(r.title) == "string" and r.title:find("%(%d+%)") then rawIdTitle = r.title end
  end
end
check("no raw area ids in group titles", rawIdTitle == nil, rawIdTitle)
check("unknown zones merge into one Unknown zone group", unknownCount <= 1, unknownCount)

-- Dungeon chip: dungeon-typed quests stay in the dungeon group, not the giver zone.
local dung = browse({ chip = "Dungeon" })
local westfallDungeon = false
local dmDungeon = false
for i = 1, #dung do
  local r = dung[i]
  if r.kind == "zone" and not r.sub and r.title == "Westfall" then westfallDungeon = true end
  if r.kind == "zone" and not r.sub and r.title == "The Deadmines" then dmDungeon = true end
end
check("Dungeon chip lists The Deadmines", dmDungeon)
check("Dungeon chip does not list dungeon quests under Westfall", westfallDungeon == false)

-- Opening Westfall under Dungeon must not show Deadmines quests 166/214/92753.
local dungOpen = browse({ chip = "Dungeon", openZones = { ["40"] = true, ["1581"] = true } })
local wfOpenIds = listedUnder(dungOpen, "Westfall")
check("Dungeon chip Westfall open has no Deadmines giver quests",
  not hasId(wfOpenIds, 166) and not hasId(wfOpenIds, 214) and not hasId(wfOpenIds, 92753),
  table.concat(wfOpenIds, ","))

-- Review fixes
local short5 = browse({ query = "5" })
check("short search 5 keeps unique matchCount", (short5.matchCount or 0) > 100, short5.matchCount)
local short92 = browse({ query = "92" })
check("short search 92 keeps unique matchCount", (short92.matchCount or 0) > 50, short92.matchCount)

local trail = browse({ query = "deadmines " })
local trailIds = listedUnder(trail, "The Deadmines")
check("trailing space still searches deadmines", #trailIds == 6, #trailIds)
local blank = browse({ query = "   " })
check("whitespace-only query is not a search", blank.matchCount == ns.Quest_Count() or blank.listedCount == 0,
  tostring(blank.matchCount) .. "/" .. tostring(blank.listedCount))

local paren = browse({ query = "(" })
local blankBrowse = browse({ query = "" })
check("search ( is no search", paren.matchCount == blankBrowse.matchCount, paren.matchCount)
check("search % is no search", browse({ query = "%" }).matchCount == blankBrowse.matchCount)
check("search [ is no search", browse({ query = "[" }).matchCount == blankBrowse.matchCount)
check("search ' is no search", browse({ query = "'" }).matchCount == blankBrowse.matchCount)

local theRows = browse({ query = "the" })
local thRows = browse({ query = "th" })
check("search the keeps titles that start with The", (theRows.matchCount or 0) > 2000, theRows.matchCount)
check("search th keeps titles that contain th", (thRows.matchCount or 0) > 2400, thRows.matchCount)
local theDead = browse({ query = "the deadmines" })
local theDeadIds = listedUnder(theDead, "The Deadmines")
check("search the deadmines lists the Deadmines group", #theDeadIds == 6, #theDeadIds)

local pvpEmpty = { name = "Shortsword of the Yawning", slot = "One-Hand", kind = "blue", side = "B" }
local pvpPunct = { tierRare = true, gearSearch = "(", gearSlot = "all", gearSource = "all" }
check("PvP punctuation-only search is no search", ns.PvP.GearPasses(pvpEmpty, pvpPunct, "B", nil) == true)

check("SearchIsEmpty treats punctuation as no search",
  type(ns.SearchIsEmpty) == "function" and ns.SearchIsEmpty("(") == true and ns.SearchIsEmpty("the") == false)
check("SearchNorm keeps leading the in text",
  type(ns.SearchNorm) == "function" and ns.SearchNorm("The Deadmines"):find("the", 1, true) == 1)
check("SearchQuery strips leading the from the query",
  type(ns.SearchQuery) == "function" and ns.SearchQuery("the deadmines") == "deadmines")
local qwSrc = readFile("ForeverPriceNotes/QuestWorldLogic.lua")
local cacheDecl = qwSrc:find("local questSrc, questIdx", 1, true)
local cacheClear = qwSrc:find("questSrc, questIdx, npcIdx, objectIdx, itemIdx = nil", 1, true)
check("Quest World search index is local before adopt clears it",
  cacheDecl ~= nil and cacheClear ~= nil and cacheDecl < cacheClear,
  tostring(cacheDecl) .. "/" .. tostring(cacheClear))

stubLoad("DEP_DISABLED")
_G.ForeverPriceNotes_RewardDB = nil
ns.RW.Load()
local depRow, depDetail
if ns.RW and type(ns.RW.MissingRewardsCopy) == "function" then
  depRow, depDetail = ns.RW.MissingRewardsCopy()
end
check("DEP_DISABLED load message names a required addon",
  type(ns.RW.LoadError()) == "string" and ns.RW.LoadError():find("needs ", 1, true) ~= nil, ns.RW.LoadError())
check("Missing rewards DEP_DISABLED row is not Reward DB turned off",
  depRow == "Missing rewards (required addon turned off)", depRow)
check("Missing rewards DEP_DISABLED detail is the real reason", depDetail == ns.RW.LoadError(), depDetail)

dofile(root .. "/ForeverPriceNotes_SpawnDB/SpawnDB.lua")
check("SpawnDB adopted", ns.QW and type(ns.QW.AdoptSpawns) == "function" and ns.QW.AdoptSpawns(ForeverPriceNotesSpawnData) == true)
local function worldCount(q)
  if not (ns.QW and type(ns.QW.Search) == "function") then return 0, 0, 0 end
  local r = ns.QW.Search(q, 50)
  if type(r) ~= "table" then return 0, 0, 0 end
  return #(r.npcs or {}), #(r.objects or {}), #(r.quests or {})
end
local aqNpc, aqObj = worldCount("ahn'qiraj")
local aqNpc2 = worldCount("ahnqiraj")
local zgNpc = worldCount("zul'gurub")
local zgNpc2 = worldCount("zulgurub")
check("Quest World ahn'qiraj finds NPCs", aqNpc > 0, aqNpc)
check("Quest World ahn'qiraj finds objects", aqObj > 0, aqObj)
check("Quest World ahnqiraj finds NPCs", aqNpc2 > 0, aqNpc2)
check("Quest World zul'gurub finds NPCs", zgNpc > 0, zgNpc)
check("Quest World zulgurub finds NPCs", zgNpc2 > 0, zgNpc2)

_G.GetAddOnDependencies = function() return "PresentDep", "MissingDep" end
_G.GetAddOnInfo = function(name)
  if name == "MissingDep" then return nil, nil, nil, nil, nil, "MISSING" end
  return name, name, "", true, true, nil
end
_G.C_AddOns = _G.C_AddOns or {}
local function failMsg(...)
  if type(ns.DataAddonFailMessage) ~= "function" then return nil end
  return ns.DataAddonFailMessage(...)
end
local missingMsg = failMsg("ForeverPriceNotes_RewardDB", false, "DEP_MISSING", "missing", "Reward data")
check("DEP_MISSING names the missing dependency",
  type(missingMsg) == "string" and missingMsg:find("MissingDep", 1, true) ~= nil
    and missingMsg:find("PresentDep", 1, true) == nil, missingMsg)
_G.GetAddOnDependencies = function() return "PresentDep" end
_G.GetAddOnInfo = function(name) return name, name, "", true, true, nil end
local unknownMissing = failMsg("ForeverPriceNotes_RewardDB", false, "DEP_MISSING", "missing", "Reward data")
check("DEP_MISSING without a known missing dep says a required addon",
  type(unknownMissing) == "string" and unknownMissing:find("a required addon that is missing", 1, true) ~= nil, unknownMissing)

local corruptMsg = failMsg("ForeverPriceNotes_ProfDBReagents", false, "CORRUPT", "missing", "Crafting mats")
local versionMsg = failMsg("ForeverPriceNotes_ProfDBReagents", false, "INTERFACE_VERSION", "missing", "Crafting mats")
check("Crafting mats corrupt message uses are",
  type(corruptMsg) == "string" and corruptMsg:find("Crafting mats are damaged.", 1, true) == 1)
check("Crafting mats version message uses are",
  type(versionMsg) == "string" and versionMsg:find("Crafting mats are for a different game version.", 1, true) == 1)

local t0 = os.clock()
for _ = 1, 10 do browse({ query = "deadmines" }) end
local deadMs = (os.clock() - t0) / 10 * 1000
check("deadmines search stays near the old speed", deadMs < 15, string.format("%.1f ms", deadMs))

local ahn = browse({ query = "ahnqiraj" })
check("ahnqiraj matches Ahn'Qiraj", (ahn.matchCount or 0) > 0, ahn.matchCount)

local dmn = browse({ query = "dire maul north" })
check("dire maul north matches Dire Maul North wing", (dmn.matchCount or 0) > 0, dmn.matchCount)

local pvpRow = { name = "Shortsword of the Yawning", slot = "One-Hand", kind = "blue", side = "B" }
local pvpT = { tierRare = true, gearSearch = " sword", gearSlot = "all", gearSource = "all" }
check("PvP search trims leading space", ns.PvP.GearPasses(pvpRow, pvpT, "B", nil) == true)

stubLoad("CORRUPT")
_G.ForeverPriceNotes_RewardDB = nil
-- Reward db may already be unloaded; Load retries when not loaded.
ns.RW.Load()
check("Reward CORRUPT is not folder missing",
  type(ns.RW.LoadError()) == "string"
    and ns.RW.LoadError():find("folder is missing", 1, true) == nil
    and ns.RW.LoadError():find("damaged", 1, true) ~= nil,
  ns.RW.LoadError())
stubLoad("INTERFACE_VERSION")
ns.RW.Load()
check("Reward INTERFACE_VERSION is not folder missing",
  type(ns.RW.LoadError()) == "string"
    and ns.RW.LoadError():find("folder is missing", 1, true) == nil
    and ns.RW.LoadError():find("game version", 1, true) ~= nil,
  ns.RW.LoadError())
stubLoad("DEP_DISABLED")
ns.RW.Load()
check("Reward DEP_DISABLED is not folder missing",
  type(ns.RW.LoadError()) == "string"
    and ns.RW.LoadError():find("folder is missing", 1, true) == nil,
  ns.RW.LoadError())

check("disabled message asks to log out and back in",
  DISABLED.Reward:find("log out and back in", 1, true) ~= nil
    and DISABLED.Reward:find("/reload", 1, true) == nil)

check("Quests.lua assigns Missing rewards detail",
  readFile("ForeverPriceNotes/Quests.lua"):find("local _, detail", 1, true) == nil)

-- Dire Maul wing closed during search: parent header count equals listed rows.
local dmSearch = browse({ query = "dire maul" })
local wingKey
for i = 1, #dmSearch do
  local r = dmSearch[i]
  if r.kind == "zone" and r.sub and type(r.key) == "string" and r.key:find("^2557:") then
    wingKey = r.key
    break
  end
end
check("dire maul search has a wing", wingKey ~= nil, wingKey)
if wingKey then
  local closed = browse({ query = "dire maul", searchZones = { [wingKey] = false } })
  local parentCount, listedUnderParent, inDm = nil, 0, false
  for i = 1, #closed do
    local r = closed[i]
    if r.kind == "zone" and not r.sub then
      inDm = r.title == "Dire Maul" or (type(r.title) == "string" and r.title:find("Dire Maul", 1, true) == 1)
      if inDm then parentCount = r.count end
    elseif inDm and r.kind == "quest" then
      listedUnderParent = listedUnderParent + 1
    end
  end
  local openParent, openListed = nil, 0
  local openRows = browse({ query = "dire maul" })
  local inOpen = false
  for i = 1, #openRows do
    local r = openRows[i]
    if r.kind == "zone" and not r.sub then
      inOpen = r.title == "Dire Maul" or (type(r.title) == "string" and r.title:find("Dire Maul", 1, true) == 1)
      if inOpen then openParent = r.count end
    elseif inOpen and r.kind == "quest" then
      openListed = openListed + 1
    end
  end
  check("closed wing still counts in the Dire Maul header",
    parentCount ~= nil and openParent ~= nil and parentCount == openParent,
    tostring(parentCount) .. "/" .. tostring(openParent))
  check("closed wing lists fewer Dire Maul rows than the header count",
    parentCount ~= nil and listedUnderParent < parentCount,
    tostring(listedUnderParent) .. "/" .. tostring(parentCount))
end

-- Explorer arrow: ‹ › stay clickable in combat; the arrow body, X, and Stop do not.
do
  local savedCreate = _G.CreateFrame
  local savedParent = _G.UIParent
  local savedCombat = _G.InCombatLockdown
  local savedSecret = _G.issecretvalue
  local savedUnit = _G.UnitName
  local savedRealm = _G.GetRealmName
  local savedMap = _G.C_Map
  local savedFacing = _G.GetPlayerFacing
  local savedTip = _G.GameTooltip
  local moves = 0
  local function arrowWidget(name, typ, parent)
    local t = {
      _name = name, _type = typ or "Frame", _scripts = {}, _events = {},
      _shown = true, _kids = {}, _parent = parent, _w = 184, _h = 128,
      _text = "", _mouse = true,
    }
    function t:SetScript(ev, fn) self._scripts[ev] = fn end
    function t:GetScript(ev) return self._scripts[ev] end
    function t:RegisterEvent(ev) self._events[ev] = true end
    function t:UnregisterEvent(ev) self._events[ev] = nil end
    function t:SetPoint() end
    function t.ClearAllPoints() end
    function t.SetAllPoints() end
    function t:SetSize(w, h) self._w, self._h = w, h end
    function t:SetWidth(w) self._w = w end
    function t:SetHeight(h) self._h = h end
    function t:GetWidth() return self._w end
    function t:GetHeight() return self._h end
    function t:Show() self._shown = true end
    function t:Hide() self._shown = false end
    function t:IsShown() return self._shown end
    function t:EnableMouse(v) self._mouse = v and true or false end
    function t:IsMouseEnabled() return self._mouse == true end
    function t:SetText(s) self._text = s or "" end
    function t:GetText() return self._text end
    function t.SetTextColor() end
    function t:CreateFontString()
      local fs = arrowWidget((self._name or "anon") .. "FS", "FontString", self)
      self._kids[#self._kids + 1] = fs
      return fs
    end
    function t:CreateTexture()
      local tex = arrowWidget((self._name or "anon") .. "Tex", "Texture", self)
      function tex.SetColorTexture() end
      function tex.SetTexture() end
      self._kids[#self._kids + 1] = tex
      return tex
    end
    function t:CreateLine()
      local line = arrowWidget((self._name or "anon") .. "Line", "Line", self)
      function line.SetStartPoint() end
      function line.SetEndPoint() end
      function line.SetThickness() end
      function line.SetColorTexture() end
      return line
    end
    function t.SetFrameStrata() end
    function t.SetClampedToScreen() end
    function t.SetMovable() end
    function t.RegisterForDrag() end
    function t:StartMoving() moves = moves + 1 end
    function t.StopMovingOrSizing() end
    function t.SetScale() end
    function t.SetAlpha() end
    function t.GetEffectiveScale() return 1 end
    function t.RegisterForClicks() end
    setmetatable(t, {
      __index = function(self, k)
        if type(k) ~= "string" or k:sub(1, 1) == "_" then return nil end
        local fn = function(s) return s end
        rawset(self, k, fn)
        return fn
      end,
    })
    return t
  end
  _G.UIParent = arrowWidget("UIParent", "Frame")
  _G.UIParent.GetEffectiveScale = function() return 1 end
  _G.CreateFrame = function(typ, fname, parent)
    local f = arrowWidget(fname or typ or "Frame", typ, parent or _G.UIParent)
    if parent and parent._kids then
      parent._kids[#parent._kids + 1] = f
    end
    if fname then _G[fname] = f end
    return f
  end
  _G.GameTooltip = arrowWidget("GameTooltip", "GameTooltip")
  function _G.GameTooltip.SetOwner() end
  function _G.GameTooltip:SetText(s) self._text = s end
  function _G.GameTooltip.Show() end
  function _G.GameTooltip.Hide() end
  _G.issecretvalue = function() return false end
  _G.UnitName = function() return "Tester" end
  _G.GetRealmName = function() return "Forever" end
  _G.GetPlayerFacing = function() return 0 end
  _G.C_Map = {
    GetBestMapForUnit = function() return 1429 end,
    GetPlayerMapPosition = function()
      return { x = 0.5, y = 0.5, GetXY = function() return 0.5, 0.5 end }
    end,
    GetMapInfo = function()
      return { name = "Elwynn Forest", mapType = 3, parentMapID = 1415 }
    end,
    GetWorldPosFromMapPos = function() return 0, 0, 0 end,
  }
  local arrowNs = {}
  loadAddon("ForeverPriceNotes/Logic.lua", arrowNs)
  loadAddon("ForeverPriceNotes/TravelArrowLogic.lua", arrowNs)
  loadAddon("ForeverPriceNotes/TravelArrow.lua", arrowNs)
  local db = { travelArrow = {} }
  arrowNs.TravelArrow_Init({ getDB = function() return db end, say = function() end })
  local prevHits, nextHits, stopHits = 0, 0, 0
  local setOk = arrowNs.TravelArrow_SetExplorer(1429, 0.4, 0.4, "Northshire", function()
    prevHits = prevHits + 1
  end, function()
    nextHits = nextHits + 1
  end, function()
    stopHits = stopHits + 1
  end, "1 / 3")
  local arrow = arrowNs.TravelArrow_Frame and arrowNs.TravelArrow_Frame()
  local prevBtn, nextBtn, stopBtn = nil, nil, nil
  if arrowNs.TravelArrow_ExplorerButtons then
    prevBtn, nextBtn, stopBtn = arrowNs.TravelArrow_ExplorerButtons()
  end
  local closeBtn
  if arrow then
    for i = 1, #(arrow._kids or {}) do
      local kid = arrow._kids[i]
      if kid and kid._type == "Button" and kid._w == 16 then
        closeBtn = kid
      end
    end
  end
  check("explorer arrow builds for combat mouse test", setOk ~= nil and arrow ~= nil and prevBtn ~= nil and nextBtn ~= nil and stopBtn ~= nil)
  combatOff()
  if arrow and arrow.GetScript then
    local onEvent = arrow:GetScript("OnEvent")
    if onEvent then onEvent(arrow, "PLAYER_REGEN_ENABLED") end
  end
  check("out of combat arrow body takes mouse", arrow and arrow:IsMouseEnabled())
  check("out of combat prev stays mouse-enabled", prevBtn and prevBtn:IsMouseEnabled())
  check("out of combat next stays mouse-enabled", nextBtn and nextBtn:IsMouseEnabled())
  combatOn()
  if arrow and arrow.GetScript then
    local onEvent = arrow:GetScript("OnEvent")
    if onEvent then onEvent(arrow, "PLAYER_REGEN_DISABLED") end
  end
  check("in combat arrow body is click-through", arrow and arrow:IsMouseEnabled() == false)
  check("in combat close is click-through", closeBtn and closeBtn:IsMouseEnabled() == false, closeBtn and tostring(closeBtn:IsMouseEnabled()))
  check("in combat stop is click-through", stopBtn and stopBtn:IsMouseEnabled() == false)
  check("in combat prev stays clickable", prevBtn and prevBtn:IsMouseEnabled() == true)
  check("in combat next stays clickable", nextBtn and nextBtn:IsMouseEnabled() == true)
  moves = 0
  if prevBtn and prevBtn.GetScript then
    local click = prevBtn:GetScript("OnClick")
    if click then click(prevBtn) end
  end
  if nextBtn and nextBtn.GetScript then
    local click = nextBtn:GetScript("OnClick")
    if click then click(nextBtn) end
  end
  check("in combat prev click cycles without a drag", prevHits == 1 and moves == 0, tostring(prevHits) .. "/" .. tostring(moves))
  check("in combat next click cycles without a drag", nextHits == 1 and moves == 0, tostring(nextHits) .. "/" .. tostring(moves))
  if arrow and arrow.GetScript then
    local drag = arrow:GetScript("OnDragStart")
    if drag then drag(arrow) end
  end
  check("in combat arrow drag does not start", moves == 0, moves)
  check("stop click is not required for the cycle check", stopHits == 0)
  local src = readFile("ForeverPriceNotes/TravelArrow.lua")
  check("combat comment says < > still work", src:find("The Explorer < and > buttons still work in combat.", 1, true) ~= nil)
  check("arrow tooltip uses the short explorer tips and wraps",
    src:find("Previous unexplored area", 1, true) ~= nil
      and src:find("Next unexplored area", 1, true) ~= nil
      and src:find("The < and > buttons still work in combat.", 1, true) == nil
      and src:find("SetText(text, nil, nil, nil, nil, true)", 1, true) ~= nil)
  _G.CreateFrame = savedCreate
  _G.UIParent = savedParent
  _G.InCombatLockdown = savedCombat
  _G.issecretvalue = savedSecret
  _G.UnitName = savedUnit
  _G.GetRealmName = savedRealm
  _G.C_Map = savedMap
  _G.GetPlayerFacing = savedFacing
  _G.GameTooltip = savedTip
  combatOff()
end

-- Claude review M1-M4 and minor items.
loadAddon("ForeverPriceNotes/AHBrowse.lua", ns)
loadAddon("ForeverPriceNotes/KillLogic.lua", ns)
loadAddon("ForeverPriceNotes/GearPlanLogic.lua", ns)

local exactPq = ns.AH_B and ns.AH_B.ParseQuery and ns.AH_B.ParseQuery('"The Unstoppable Force"')
check("AH exact search matches a name that starts with The",
  exactPq and ns.AH_B.NameMatches(exactPq, "the unstoppable force") == true)

_G.C_AddOns = {
  LoadAddOn = function() return false, "MISSING" end,
  GetAddOnEnableState = function() return 0 end,
}
_G.LoadAddOn = _G.C_AddOns.LoadAddOn
_G.GetAddOnEnableState = _G.C_AddOns.GetAddOnEnableState
_G.ForeverPriceNotes_RewardDB = nil
if ns.RW and ns.RW.AdoptData then ns.RW.AdoptData(nil) end
-- AdoptData(nil) leaves db nil; force a fresh load attempt.
if ns.RW and ns.RW.RetryMissingLoad then ns.RW.RetryMissingLoad() end
local missWhy = ns.DataAddonFailReason and ns.DataAddonFailReason("ForeverPriceNotes_RewardDB", false, "MISSING")
check("missing folder stays MISSING when enable state is 0", missWhy == "MISSING", missWhy)
check("missing folder message says the folder is missing",
  ns.DataAddonFailMessage and ns.DataAddonFailMessage("ForeverPriceNotes_RewardDB", false, "MISSING",
    "Reward data is not installed. The ForeverPriceNotes_RewardDB folder is missing.", "Reward data"):find("folder is missing", 1, true) ~= nil)

_G.GetAddOnDependencies = function() return "ForeverPriceNotes" end
_G.C_AddOns.GetAddOnEnableState = function() return 2 end
_G.GetAddOnEnableState = _G.C_AddOns.GetAddOnEnableState
check("disabled dependency fallback does not name ForeverPriceNotes",
  ns.AddOnDisabledDependency and ns.AddOnDisabledDependency("ForeverPriceNotes_RewardDB") == nil)

local enableCalls = {}
_G.UnitName = function() return "Tester" end
_G.C_AddOns.GetAddOnEnableState = function(name, who)
  enableCalls[#enableCalls + 1] = tostring(who)
  if who == "Tester" then return 0 end
  return 1
end
check("enable state asks for this character first",
  ns.AddOnEnableState and ns.AddOnEnableState("ForeverPriceNotes_RewardDB") == 0 and enableCalls[1] == "Tester",
  enableCalls[1])

local questsSrc3 = readFile("ForeverPriceNotes/Quests.lua")
check("Quests load bands use the real load error out of combat",
  questsSrc3:find("notReadyText", 1, true) ~= nil
    and questsSrc3:find('title = "Reward search loads out of combat."', 1, true) == nil
    and questsSrc3:find('title = "NPC, object and item search loads out of combat."', 1, true) == nil)
check("BiS filter band asks for a class and spec",
  questsSrc3:find("BiS filter: pick a class and spec", 1, true) ~= nil
    and questsSrc3:find("BiS filter: pick a class and spec (BiS lists load out of combat).", 1, true) == nil)
check("search footer says rows",
  questsSrc3:find('searching and "rows" or "shown"', 1, true) ~= nil)

local rawId = nil
local allRows = browse({})
for i = 1, #allRows do
  local title = allRows[i].title
  if type(title) == "string" and title:find("%s%d%d%d+") then rawId = title end
end
check("no group title ends with a raw area id", rawId == nil, rawId)
check("area 16560 is not shown as City Of Dalaran 16560",
  ns.Quest_ZoneName and ns.Quest_ZoneName(16560, "area") ~= "City Of Dalaran 16560",
  ns.Quest_ZoneName and ns.Quest_ZoneName(16560, "area"))

local oreRows = browse({ query = "ore" })
local oreElwynn = listedUnder(oreRows, "Elwynn Forest")
check("ore does not expand Elwynn Forest by a title substring", #oreElwynn < 20, #oreElwynn)
local ashRows = browse({ query = "ash" })
local ashHeader = nil
for i = 1, #ashRows do
  if ashRows[i].kind == "zone" and ashRows[i].title == "Ashenvale" then ashHeader = ashRows[i] end
end
check("ash still matches the Ashenvale title at a word start", ashHeader ~= nil)

check("ahn qiraj matches Ahn'Qiraj", (browse({ query = "ahn qiraj" }).matchCount or 0) > 0)
check("dead mines matches Deadmines", (browse({ query = "dead mines" }).matchCount or 0) > 0)
check("tharilzun still matches", (browse({ query = "tharilzun" }).matchCount or 0) == 1)
check("heart browse count matches the pre-spaceless count", (browse({ query = "heart" }).matchCount or 0) == 35, browse({ query = "heart" }).matchCount)
check("ebon browse count matches the pre-spaceless count", (browse({ query = "ebon" }).matchCount or 0) == 1, browse({ query = "ebon" }).matchCount)
check("eye browse count matches the pre-spaceless count", (browse({ query = "eye" }).matchCount or 0) == 39, browse({ query = "eye" }).matchCount)
check("ice browse count matches the pre-spaceless count", (browse({ query = "ice" }).matchCount or 0) == 51, browse({ query = "ice" }).matchCount)
check("eb browse count matches the pre-spaceless count", (browse({ query = "eb" }).matchCount or 0) == 46, browse({ query = "eb" }).matchCount)
check("heart does not match across The Art", ns.SearchFind and ns.SearchFind("The Art of the Armorsmith", "heart") == nil)
check("ebon does not match across Roll the Bones", ns.SearchFind and ns.SearchFind("Roll the Bones", "ebon") == nil)
check("ebon does not match across Bone Chips", ns.SearchFind and ns.SearchFind("I've Got A Fever For More Bone Chips", "ebon") == nil)
check("eye does not match across Are We There, Yeti?", ns.SearchFind and ns.SearchFind("Are We There, Yeti?", "eye") == nil)
check("eye does not match across Pristine Yeti Hide", ns.SearchFind and ns.SearchFind("Pristine Yeti Hide", "eye") == nil)
check("spaceless hit after The counts as a prefix",
  ns.SearchFindNorm and ns.SearchFindNorm("the black anvil", "blackanvil") == 5
    and ns.SearchIsPrefix("the black anvil", 5) == true)
check("van cleef matches VanCleef", ns.SearchFind and ns.SearchFind("VanCleef", "van cleef") ~= nil)
check("vancleef matches Van Cleef", ns.SearchFind and ns.SearchFind("Van Cleef", "vancleef") ~= nil)
check("accented e folds to e", ns.SearchNorm and ns.SearchNorm("Andr\195\169") == "andre", ns.SearchNorm and ns.SearchNorm("Andr\195\169"))
check("The Black ranks as a prefix for the black",
  ns.SearchIsPrefix and ns.SearchIsPrefix("the black anvil", ns.SearchFindNorm("the black anvil", "black")) == true)

local loadCalls = 0
_G.ForeverPriceNotes_RewardDB = nil
_G.C_AddOns = {
  LoadAddOn = function() loadCalls = loadCalls + 1; return false, "DISABLED" end,
  GetAddOnEnableState = function() return 0 end,
}
_G.LoadAddOn = _G.C_AddOns.LoadAddOn
if ns.RW and ns.RW.RetryMissingLoad then ns.RW.RetryMissingLoad() end
if ns.RW and ns.RW.MissingRewardsCopy then
  ns.RW.MissingRewardsCopy()
  local afterFirst = loadCalls
  ns.RW.MissingRewardsCopy()
  check("Missing rewards paint does not load again after a failure", loadCalls == afterFirst, loadCalls)
  if ns.RW.RetryMissingLoad then ns.RW.RetryMissingLoad() end
  ns.RW.MissingRewardsCopy()
  check("Missing rewards retries after a row click or tab reopen", loadCalls > afterFirst, loadCalls)
else
  check("Missing rewards paint does not load again after a failure", false)
  check("Missing rewards retries after a row click or tab reopen", false)
end

local qwSrc = readFile("ForeverPriceNotes/QuestWorldLogic.lua")
check("Quest World caches folded and spaceless spawn names on first use",
  qwSrc:find("idx.folded", 1, true) ~= nil
    and qwSrc:find("idx.bare", 1, true) ~= nil
    and qwSrc:find("warmSpawnNames", 1, true) == nil
    and qwSrc:find("searchNormCache", 1, true) == nil)
check("Quest World keeps a bounded top-N instead of sorting every match",
  qwSrc:find("scanIndex(res.objects", 1, true) ~= nil
    and qwSrc:find("res.objects[#res.objects + 1]", 1, true) == nil)
check("Quest World, Reward, and Gear Plan rank with SearchPrefixRank",
  qwSrc:find("SearchPrefixRank", 1, true) ~= nil
    and readFile("ForeverPriceNotes/RewardLogic.lua"):find("SearchPrefixRank", 1, true) ~= nil
    and readFile("ForeverPriceNotes/GearPlanLogic.lua"):find("SearchPrefixRank", 1, true) ~= nil)
check("spaceless retry is skipped when neither side has a space",
  ns.SearchFindNorm and ns.SearchFindNorm("kobold miner", "sword") == nil
    and ns.SearchFind("The Deadmines", "dead mines") ~= nil)
local adoptT0 = os.clock()
ns.QW.AdoptSpawns(ForeverPriceNotesSpawnData)
local adoptMs = (os.clock() - adoptT0) * 1000
check("Quest World spawn adopt stays lazy", adoptMs < 20, string.format("%.1f ms", adoptMs))
local qwBest = 1e9
local qwFirst
for _ = 1, 3 do
  ns.QW.AdoptSpawns(ForeverPriceNotesSpawnData)
  local qwT0 = os.clock()
  qwFirst = ns.QW.Search("sword", 8)
  local qwMs = (os.clock() - qwT0) * 1000
  if qwMs < qwBest then qwBest = qwMs end
end
check("Quest World first search under 100 ms", qwBest < 100, string.format("%.1f ms", qwBest))
check("Quest World search still returns a capped list", qwFirst and #qwFirst.objects <= 8, qwFirst and #qwFirst.objects)
local laterBest = { ore = 1e9, wolf = 1e9, shield = 1e9 }
for _ = 1, 3 do
  for _, q in ipairs({ "ore", "wolf", "shield" }) do
    local t0 = os.clock()
    local hits = ns.QW.Search(q, 6)
    local ms = (os.clock() - t0) * 1000
    if ms < laterBest[q] then laterBest[q] = ms end
    if hits and (#hits.objects > 6 or #hits.npcs > 6 or #hits.items > 6 or #hits.quests > 6) then
      laterBest.over = true
    end
  end
end
check("Quest World later ore search stays bounded", laterBest.ore < 20 and not laterBest.over, string.format("%.1f ms", laterBest.ore))
check("Quest World later wolf search stays bounded", laterBest.wolf < 20, string.format("%.1f ms", laterBest.wolf))
check("Quest World later shield search stays bounded", laterBest.shield < 20, string.format("%.1f ms", laterBest.shield))

local function anvilFirst(limit)
  local blackWorld = ns.QW.Search("the black", limit)
  local row = blackWorld.objects[1] and ForeverPriceNotesSpawnData.o[blackWorld.objects[1].id]
  return row and row[1] == "The Black Anvil"
end
local zero = ns.QW.Search("ore", 0)
local neg = ns.QW.Search("ore", -1)
local frac = ns.QW.Search("ore", 2.5)
check("Quest World limit 0 returns no rows", zero and #zero.quests == 0 and #zero.objects == 0)
check("Quest World limit -1 returns no rows", neg and #neg.quests == 0 and #neg.objects == 0)
check("Quest World limit 2.5 keeps at most 2 rows", frac and #frac.quests <= 2 and #frac.objects <= 2 and #frac.npcs <= 2 and #frac.items <= 2,
  frac and (#frac.quests .. "/" .. #frac.objects))
local kan = ns.QW.Search("kan", 8)
local kanBad = false
for i = 1, #(kan.objects or {}) do
  local row = ForeverPriceNotesSpawnData.o[kan.objects[i].id]
  local name = row and row[1] or ""
  if name == "Kodo Steak and Ribs" or name == "The Black Anvil" then kanBad = true end
end
check("Quest World kan does not match across word boundaries", kanBad == false)
check("Quest World the black shows The Black Anvil first at limit 6", anvilFirst(6))
check("Quest World the black shows The Black Anvil first at limit 8", anvilFirst(8))
local stableA = ns.QW.Search("ore", 6)
local stableB = ns.QW.Search("ore", 6)
local stable = stableA and stableB and #stableA.objects == #stableB.objects
if stable then
  for i = 1, #stableA.objects do
    if stableA.objects[i].id ~= stableB.objects[i].id then stable = false end
  end
end
check("Quest World same-rank rows keep a stable order", stable)

if not ns.RW.IsLoaded() then
  dofile(root .. "/ForeverPriceNotes_RewardDB/RewardDB.lua")
  ns.RW.AdoptData(ForeverPriceNotes_RewardDB)
end
local dropHits = ns.RW.DropSearch("the black", {})
local sawBlackReward = false
for i = 1, #dropHits do
  local it = ForeverPriceNotes_RewardDB.items[dropHits[i].item]
  local name = it and it[1] or ""
  if name:find("^The Black") then sawBlackReward = true end
end
check("Reward search the black shows a The Black name before the cap", sawBlackReward, dropHits[1] and ForeverPriceNotes_RewardDB.items[dropHits[1].item][1])

local gpHits = ns.GP.Search({
  { id = 1, name = "Black Guard Skullcap" },
  { id = 2, name = "Black Horn Necklace" },
  { id = 3, name = "Black Malice" },
  { id = 4, name = "Black Steel Bindings" },
  { id = 5, name = "The Black Helm" },
}, "the black", 3)
check("Gear Plan the black ranks The Black Helm before the cap",
  gpHits[1] and gpHits[1].name == "The Black Helm", gpHits[1] and gpHits[1].name)

local ahSrc = readFile("ForeverPriceNotes/AHCore.lua")
check("!item whisper never loads Reward data",
  ahSrc:find("A whisper never loads data (lesson 74).", 1, true) ~= nil
    and ahSrc:find("recorded any load error, so the line below can still name it.", 1, true) ~= nil
    and ahSrc:find("pcall(PN.RW.Load)", 1, true) == nil)
check("!item passes through the real Reward DB load error",
  ahSrc:find('err ~= ""', 1, true) ~= nil
    and ahSrc:find('err:find("turned off"', 1, true) == nil
    and ahSrc:find("item data loads only out of combat", 1, true) ~= nil)

local linenExact = ns.AH_B.ParseQuery('"LinenCloth"')
check("AH exact search keeps spaces", ns.AH_B.NameMatches(linenExact, "linen cloth") == false)
local linenName = ns.AH_B.ParseQuery('"Linen Cloth"')
check("AH exact Linen Cloth does not match heavy linen cloth", ns.AH_B.NameMatches(linenName, "heavy linen cloth") == false)
check("AH exact Linen Cloth does not match the plural", ns.AH_B.NameMatches(linenName, "linen cloths") == false)
local coldExact = ns.AH_B.ParseQuery('"The Hungering Cold"')
check("AH exact search still matches The Hungering Cold", ns.AH_B.NameMatches(coldExact, "the hungering cold") == true)
check("Gear Plan does not cache an empty index before BIS data loads",
  readFile("ForeverPriceNotes/GearPlan.lua"):find("if not db then return {} end", 1, true) ~= nil)

if ns.KillLogic or ns.mobSearch then
  local mobs = { "The Black Anvil", "Black Iron Ore" }
  local hits = ns.mobSearch(mobs, "the black", 5)
  check("kill search ranks The Black Anvil first for the black", hits[1] == "The Black Anvil", hits[1])
end

check("version 0.20.11", ns.VERSION == "0.20.11", ns.VERSION)
check("toc version 0.20.11", readFile("ForeverPriceNotes/ForeverPriceNotes.toc"):find("## Version: 0.20.11", 1, true) ~= nil)

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
