-- Lua 5.1 targeted tests for Notes 0.19.3 AH Level / Skill column.
-- Not loaded by any TOC. Run: lua5.1 tests/ah_level_0193.lua

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

local function readFile(path)
  local f = assert(io.open(root .. "/" .. path, "r"))
  local s = f:read("*a")
  f:close()
  return s
end

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local ns = {}
ns.AH_EstimateWidth = function(text) return #(text or "") * 6 + 2 end
ns.AH_WrapLines = function(text, w, measure)
  measure = measure or ns.AH_EstimateWidth
  if not text or text == "" then return 0 end
  local lines, cur = 1, ""
  for word in tostring(text):gmatch("%S+") do
    local try = (cur == "") and word or (cur .. " " .. word)
    if cur ~= "" and measure(try) > w then
      lines = lines + 1
      cur = word
    else
      cur = try
    end
  end
  return lines
end
loadAddon("ForeverPriceNotes/AHBrowse.lua", ns)
local B = ns.AH_B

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

-- Version
do
  local main = {}
  loadAddon("ForeverPriceNotes/Logic.lua", main)
  check("version 0.20.11", main.VERSION == "0.20.11", main.VERSION)
  local toc = readFile("ForeverPriceNotes/ForeverPriceNotes.toc")
  check("toc version 0.20.11", toc:find("## Version: 0.20.11", 1, true) ~= nil)
  check("toc interface 16001", toc:find("## Interface: 16001", 1, true) ~= nil)
end

-- Secret guard: a secret leftText must never be matched or concatenated.
local SECRET = { secret = true }
_G.issecretvalue = function(v) return v == SECRET or (type(v) == "table" and rawget(v, "secret") == true) end

Enum = {
  TooltipDataLineType = { UsageRequirement = 43 },
  TooltipDataUsageRequirementType = { Skill = 2, Level = 5 },
}

local function tip(lines)
  return { lines = lines }
end

-- Structured UsageRequirement / Skill
do
  local data = tip({
    { type = 43, usageRequirementType = 2, leftText = "Requires Blacksmithing (35)", requirement = 35 },
  })
  check("structured skill 35", B.ExtractRecipeSkill(data) == 35, B.ExtractRecipeSkill(data))
end

do
  local data = tip({
    { type = 43, usageRequirementType = 2, leftText = "Requires Alchemy (150)" },
  })
  check("structured skill from leftText", B.ExtractRecipeSkill(data) == 150, B.ExtractRecipeSkill(data))
end

-- Nested usageRequirement table (Forever tooltip data variant)
do
  local data = tip({
    { type = 43, usageRequirement = { type = 2, requirement = 225 }, leftText = "Requires Tailoring (225)" },
  })
  check("nested usageRequirement skill", B.ExtractRecipeSkill(data) == 225, B.ExtractRecipeSkill(data))
end

-- Forever 1.60.1 Blizzard UI field: line.requirementType (PerksProgramElements.lua)
do
  local data = tip({
    { type = 43, requirementType = 2, leftText = "Requires Blacksmithing (35)" },
  })
  check("requirementType 2 Skill", B.ExtractRecipeSkill(data) == 35, B.ExtractRecipeSkill(data))
end

do
  local data = tip({
    { type = 43, requirementType = 5, leftText = "Requires Blacksmithing (35)" },
  })
  check("requirementType 5 Level exclusion", B.ExtractRecipeSkill(data) == nil, B.ExtractRecipeSkill(data))
end

do
  local data = tip({
    { type = 43, requirementType = 5, leftText = "Requires Level 40" },
    { type = 43, requirementType = 2, leftText = "Requires Alchemy (150)" },
  })
  check("requirementType 5 skipped, later Skill kept", B.ExtractRecipeSkill(data) == 150, B.ExtractRecipeSkill(data))
end

-- Claude review probes: rank comes from parentheses, not skill-line id or line type.
do
  local data = tip({
    { type = 43, requirementType = 2, leftText = "Requires Tailoring (225)",
      args = { { field = "type", intVal = 43 } } },
  })
  check("args type 43 does not beat Tailoring 225", B.ExtractRecipeSkill(data) == 225, B.ExtractRecipeSkill(data))
end

do
  local data = tip({
    { type = 43, requirementType = 2, requirement = 197, leftText = "Requires Tailoring (225)" },
  })
  check("skill-line id 197 does not beat Tailoring 225", B.ExtractRecipeSkill(data) == 225, B.ExtractRecipeSkill(data))
end

do
  local saved = Enum.TooltipDataUsageRequirementType.Skill
  Enum.TooltipDataUsageRequirementType.Skill = 7
  local data = tip({
    { type = 43, requirementType = 2, requirement = 225 },
  })
  local got = B.ExtractRecipeSkill(data)
  Enum.TooltipDataUsageRequirementType.Skill = saved
  check("live Enum Skill 7 ignores requirementType 2", got == nil, got)
end

-- Visible recipe rows are taken before the snapshot skill queue.
do
  local q = { skillQueued = {}, skillHot = {}, skillHotAt = 1, skillQ = {}, skillAt = 1 }
  B.QueueSkill(q, 101)
  B.QueueSkill(q, 202)
  B.QueueSkill(q, 303)
  B.QueueSkill(q, 202, true)
  local got = B.TakeSkills(q, 15, 64)
  local function join(t)
    local s = {}
    for i = 1, #t do s[i] = tostring(t[i]) end
    return table.concat(s, ",")
  end
  check("visible skill before snapshot", join(got) == "202,101,303", join(got))
  B.QueueSkill(q, 202, true)
  B.QueueSkill(q, 202, true)
  local again = B.TakeSkills(q, 15, 64)
  check("visible skill queued once", join(again) == "202", join(again))
end

-- Text fallback without structured type
do
  local data = tip({
    { type = 0, leftText = "Requires Blacksmithing (35)" },
  })
  check("text fallback Blacksmithing 35", B.ExtractRecipeSkill(data) == 35, B.ExtractRecipeSkill(data))
end

-- "Requires Level 40" is never a skill
do
  local data = tip({
    { type = 43, usageRequirementType = 5, leftText = "Requires Level 40", requirement = 40 },
    { type = 0, leftText = "Requires Level 40" },
  })
  check("Requires Level 40 not skill", B.ExtractRecipeSkill(data) == nil, B.ExtractRecipeSkill(data))
end

do
  local data = tip({
    { type = 0, leftText = "Requires Level 40" },
    { type = 0, leftText = "Requires Blacksmithing (35)" },
  })
  check("level line skipped, skill line kept", B.ExtractRecipeSkill(data) == 35, B.ExtractRecipeSkill(data))
end

-- issecretvalue: secret data / line / leftText must not throw
do
  local ok, result = pcall(B.ExtractRecipeSkill, SECRET)
  check("secret tooltip data no throw", ok and result == nil, tostring(result))
  local data = tip({
    { type = 43, usageRequirementType = 2, leftText = SECRET, requirement = SECRET },
    { type = SECRET, leftText = "Requires Cooking (10)" },
  })
  ok, result = pcall(B.ExtractRecipeSkill, data)
  check("secret fields no throw", ok, result)
  check("secret skill fields fall through to later text", result == 10, result)
  data = tip({ SECRET, { type = 0, leftText = SECRET } })
  ok, result = pcall(B.ExtractRecipeSkill, data)
  check("secret line no throw", ok and result == nil, tostring(result))
end

-- ReadRecipeSkill uses C_TooltipInfo.GetItemByID
do
  C_TooltipInfo = {
    GetItemByID = function(id)
      if id == 2881 then
        return tip({ { type = 43, usageRequirementType = 2, leftText = "Requires Blacksmithing (35)" } })
      end
      return tip({ { type = 0, leftText = "Requires Level 40" } })
    end,
  }
  check("ReadRecipeSkill plans", B.ReadRecipeSkill(2881) == 35)
  check("ReadRecipeSkill class book nil", B.ReadRecipeSkill(811) == nil)
end

-- Regular gear / consumable minLevel display
do
  local sword = { c = B.CLASS.Weapon, lvl = 60, skillReady = false }
  local potion = { c = B.CLASS.Consumable, lvl = 40, skillReady = false }
  check("gear minLevel display", B.DisplayLevel(sword) == 60, B.DisplayLevel(sword))
  check("consumable minLevel display", B.DisplayLevel(potion) == 40, B.DisplayLevel(potion))
end

-- Recipe skill display, class book fallback, All view still uses recipe skill
do
  local plan = { c = B.CLASS.Recipe, lvl = 0, skill = 35, skillReady = true }
  local book = { c = B.CLASS.Recipe, lvl = 40, skill = nil, skillReady = true }
  local pending = { c = B.CLASS.Recipe, lvl = 0, skillReady = false }
  check("recipe skill display", B.DisplayLevel(plan) == 35, B.DisplayLevel(plan))
  check("class book falls back to minLevel", B.DisplayLevel(book) == 40, B.DisplayLevel(book))
  check("recipe skill pending is nil", B.DisplayLevel(pending) == nil)
end

-- Column header switching
do
  check("header All is Level", B.DetailHeader(nil) == "Level", B.DetailHeader(nil))
  check("header Armor is Level", B.DetailHeader("armor") == "Level", B.DetailHeader("armor"))
  check("header Weapons is Level", B.DetailHeader("weapons") == "Level")
  check("header Consumables is Level", B.DetailHeader("consumables") == "Level")
  check("header Recipes is Skill", B.DetailHeader("recipes") == "Skill", B.DetailHeader("recipes"))
  check("header Blacksmithing is Skill", B.DetailHeader("recipes/s4") == "Skill")
  check("header Alchemy is Skill", B.DetailHeader("recipes/s6") == "Skill")
  check("header Book is Skill", B.DetailHeader("recipes/s0") == "Skill")
  check("header Cooking is Skill", B.DetailHeader("recipes/s5") == "Skill")
  check("header Enchanting is Skill", B.DetailHeader("recipes/s8") == "Skill")
  check("header Engineering is Skill", B.DetailHeader("recipes/s3") == "Skill")
  check("header First Aid is Skill", B.DetailHeader("recipes/s7") == "Skill")
  check("header Leatherworking is Skill", B.DetailHeader("recipes/s1") == "Skill")
  check("header Tailoring is Skill", B.DetailHeader("recipes/s2") == "Skill")
  check("tip Level mentions required level", B.DetailHeaderTip("armor"):find("required level", 1, true) ~= nil)
  check("tip Skill mentions profession skill", B.DetailHeaderTip("recipes"):find("profession skill", 1, true) ~= nil)

  local planLevel = B.Plan(640, 400, {
    measure = ns.AH_EstimateWidth, houses = { 111 }, treeRows = {},
    status = "1 result", asof = "", hint = "", all = false, levelHeader = B.DetailHeader("armor"),
  })
  local planSkill = B.Plan(640, 400, {
    measure = ns.AH_EstimateWidth, houses = { 111 }, treeRows = {},
    status = "1 result", asof = "", hint = "", all = false, levelHeader = B.DetailHeader("recipes"),
  })
  local function headLabel(P, id)
    for _, h in ipairs(P.heads or {}) do if h.id == id then return h.label end end
  end
  check("plan Armor header Level", headLabel(planLevel, "level") == "Level", headLabel(planLevel, "level"))
  check("plan Recipes header Skill", headLabel(planSkill, "level") == "Skill", headLabel(planSkill, "level"))
end

-- Sort ascending / descending on recipes and gear, using displayed values
local function idsOf(list)
  local t = {}
  for i = 1, #list do t[i] = list[i].id end
  return table.concat(t, ",")
end

do
  local gear = {
    { id = 3, low = "c", lvl = B.DisplayLevel({ c = 2, lvl = 60 }), min = 1, house = 111 },
    { id = 1, low = "a", lvl = B.DisplayLevel({ c = 2, lvl = 40 }), min = 1, house = 111 },
    { id = 2, low = "b", lvl = B.DisplayLevel({ c = 4, lvl = 50 }), min = 1, house = 111 },
  }
  B.Sort(gear, "level", false)
  check("gear sort ascending", idsOf(gear) == "1,2,3", idsOf(gear))
  B.Sort(gear, "level", true)
  check("gear sort descending", idsOf(gear) == "3,2,1", idsOf(gear))

  local recipes = {
    { id = 30, low = "plan c", lvl = B.DisplayLevel({ c = 9, lvl = 0, skill = 300, skillReady = true }), min = 1, house = 111 },
    { id = 10, low = "plan a", lvl = B.DisplayLevel({ c = 9, lvl = 0, skill = 35, skillReady = true }), min = 1, house = 111 },
    { id = 20, low = "book", lvl = B.DisplayLevel({ c = 9, lvl = 40, skillReady = true }), min = 1, house = 111 },
  }
  B.Sort(recipes, "level", false)
  check("recipe sort ascending", idsOf(recipes) == "10,20,30", idsOf(recipes))
  B.Sort(recipes, "level", true)
  check("recipe sort descending", idsOf(recipes) == "30,20,10", idsOf(recipes))
end

-- 3-digit Min/Max filtering on displayed Level / Skill
do
  local fGear = { minLevel = 40, maxLevel = 60, q = B.DefaultFilters().q }
  check("gear 40-60 keeps 40", B.FilterPasses(fGear, { lvl = 40, q = 2 }) == true)
  check("gear 40-60 keeps 60", B.FilterPasses(fGear, { lvl = 60, q = 2 }) == true)
  check("gear 40-60 drops 39", B.FilterPasses(fGear, { lvl = 39, q = 2 }) == false)
  check("gear 40-60 drops 61", B.FilterPasses(fGear, { lvl = 61, q = 2 }) == false)

  local fRec = { minLevel = 150, maxLevel = 300, q = B.DefaultFilters().q }
  local skill150 = B.DisplayLevel({ c = 9, lvl = 0, skill = 150, skillReady = true })
  local skill300 = B.DisplayLevel({ c = 9, lvl = 0, skill = 300, skillReady = true })
  local skill35 = B.DisplayLevel({ c = 9, lvl = 0, skill = 35, skillReady = true })
  check("recipe 150-300 keeps 150", B.FilterPasses(fRec, { lvl = skill150, q = 1 }) == true)
  check("recipe 150-300 keeps 300", B.FilterPasses(fRec, { lvl = skill300, q = 1 }) == true)
  check("recipe 150-300 drops 35", B.FilterPasses(fRec, { lvl = skill35, q = 1 }) == false)
  check("clamp 300", B.ClampFilterLevel(300) == 300)
  check("clamp 999 to 300", B.ClampFilterLevel(999) == 300)
  check("clamp 40 stays 40", B.ClampFilterLevel(40) == 40)
end

-- AHUI.lua: 3-digit boxes, hydration off the paint path, no AuctionHouseFrame
do
  local ui = readFile("ForeverPriceNotes/AHUI.lua")
  check("AHUI SetMaxLetters(3)", ui:find("SetMaxLetters(3)", 1, true) ~= nil)
  check("AHUI no SetMaxLetters(2) on level boxes", ui:find("SetMaxLetters(2)", 1, true) == nil)
  check("AHUI ClampFilterLevel", ui:find("B.ClampFilterLevel", 1, true) ~= nil)
  check("AHUI tick hydrates skill", ui:find("hydrateSkill", 1, true) ~= nil)
  check("AHUI never mentions AuctionHouseFrame call", ui:find("AuctionHouseFrame:", 1, true) == nil)
  -- GetItemByID is documented in the header comment; the live call lives in AHBrowse.
  local browse = readFile("ForeverPriceNotes/AHBrowse.lua")
  check("AHBrowse ReadRecipeSkill calls GetItemByID", browse:find("C_TooltipInfo", 1, true) ~= nil
    and browse:find("GetItemByID", 1, true) ~= nil)
  check("AHBrowse issecretvalue guard", browse:find("if issecretvalue and issecretvalue(v)", 1, true) ~= nil)
  local paint = ui:match("local function paint%(%)(.-)\nlocal function update")
  check("paint found", paint ~= nil)
  if paint then
    check("paint does not call GetItemByID", paint:find("GetItemByID", 1, true) == nil)
    check("paint does not call ReadRecipeSkill", paint:find("ReadRecipeSkill", 1, true) == nil)
  end
  local run = ui:match("local function run%(%)(.-)\nA%.run = run")
  check("run found", run ~= nil)
  if run then
    check("run does not call GetItemByID", run:find("GetItemByID", 1, true) == nil)
    check("run does not call ReadRecipeSkill", run:find("ReadRecipeSkill", 1, true) == nil)
  end
end

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
