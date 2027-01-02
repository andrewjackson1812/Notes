-- Lua 5.1 all-quests pin-map test for Notes 0.20.13.
-- Loads the real Logic, QuestLogic, QuestWorldLogic, and QuestSearchLogic
-- with QuestDB and SpawnDB, the same way tests/quests_0208.lua does.
-- For every quest it runs QS.PlanQuest and asserts pickup/turn-in pin maps,
-- objective pin maps, and the map the Quests tab opens in four statuses.
-- Not loaded by any TOC. Run: lua5.1 tests/quest_map_all.lua
-- luacheck: globals ForeverPriceNotesQuestData ForeverPriceNotesSpawnData

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

local passed, failed = 0, 0
local failShown = 0
local FAIL_PRINT_CAP = 40

local function check(name, cond, detail)
  if cond then
    passed = passed + 1
  else
    failed = failed + 1
    if failShown < FAIL_PRINT_CAP then
      failShown = failShown + 1
      io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
      print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
    end
  end
end

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local ns = {}
loadAddon("ForeverPriceNotes/Logic.lua", ns)
loadAddon("ForeverPriceNotes/QuestLogic.lua", ns)
loadAddon("ForeverPriceNotes/QuestWorldLogic.lua", ns)
loadAddon("ForeverPriceNotes/QuestSearchLogic.lua", ns)

dofile(root .. "/ForeverPriceNotes_QuestDB/QuestDB.lua")
check("QuestDB adopted", ns.Quest_AdoptData(ForeverPriceNotesQuestData) == true)
dofile(root .. "/ForeverPriceNotes_SpawnDB/SpawnDB.lua")
check("SpawnDB adopted",
  ns.QW and type(ns.QW.AdoptSpawns) == "function"
    and ns.QW.AdoptSpawns(ForeverPriceNotesSpawnData) == true)

local data = ns.Quest_Data and ns.Quest_Data() or ForeverPriceNotesQuestData
local questSrc = type(ForeverPriceNotesQuestData) == "table" and ForeverPriceNotesQuestData.src
local spawnSrc = type(ForeverPriceNotesSpawnData) == "table" and ForeverPriceNotesSpawnData.src
check("QuestDB is Forever", questSrc == "QuestieDB Forever 1.1.16", questSrc)
check("SpawnDB is Forever", spawnSrc == "QuestieDB Forever 1.1.16", spawnSrc)

local function isKnownUiMap(id)
  id = tonumber(id)
  if not id or id <= 0 then return false end
  return data and data._isUiMap and data._isUiMap[id] == true
end

-- p[4] is a uiMapID. Use it when it is a known map; otherwise fall back to the area.
local function expectedPlaceMap(p, q)
  if type(p) ~= "table" then return nil end
  local m4 = tonumber(p[4])
  if m4 and isKnownUiMap(m4) then return m4 end
  return ns.Quest_UiMap(tonumber(p[7]) or (q and q.z))
end

local function placeHasPin(p)
  if type(p) ~= "table" then return false end
  return tonumber(p[5]) ~= nil and tonumber(p[6]) ~= nil
end

-- Same first-pin choice as Quests.lua refreshMapPins.
local function openedPin(plan, status, complete)
  local pins = plan and plan.pins or {}
  if #pins == 0 then return nil end
  local first
  for i = 1, #pins do if pins[i].kind == "pickup" then first = pins[i] break end end
  if status == "inlog" then
    if complete then
      for i = 1, #pins do if pins[i].kind == "turnin" then first = pins[i] break end end
    elseif plan.objMap then
      for i = 1, #pins do
        if pins[i].kind == "obj" and pins[i].mapID == plan.objMap then first = pins[i] break end
      end
    end
  elseif status == "completed" then
    for i = 1, #pins do if pins[i].kind == "turnin" then first = pins[i] break end end
  end
  first = first or pins[1]
  return first
end

local function expectedOpenedMap(q, plan, status, complete)
  local pins = {}
  if placeHasPin(q.s) then
    pins[#pins + 1] = { kind = "pickup", mapID = expectedPlaceMap(q.s, q) }
  end
  if placeHasPin(q.e) then
    pins[#pins + 1] = { kind = "turnin", mapID = expectedPlaceMap(q.e, q) }
  end
  local src = plan and plan.pins or {}
  for i = 1, #src do
    if src[i].kind == "obj" then pins[#pins + 1] = src[i] end
  end
  local fake = { pins = pins, objMap = plan and plan.objMap }
  local first = openedPin(fake, status, complete)
  return first and first.mapID or nil
end

local ids = ns.Quest_AllIdsSorted()
local questCount = #ids
local placePins, objPins = 0, 0
local wrongPlace, wrongObj = 0, 0
local wrongOpen = { notlog = 0, inlog = 0, inlog_complete = 0, completed = 0 }
local questsWrongPlace, questsWrongOpen = {}, {}
local namedFail = 0

local STATUSES = {
  { key = "notlog", status = "notlog", complete = false },
  { key = "inlog", status = "inlog", complete = false },
  { key = "inlog_complete", status = "inlog", complete = true },
  { key = "completed", status = "completed", complete = false },
}

for i = 1, #ids do
  local qid = ids[i]
  local q = ns.Quest_Get(qid)
  if type(q) == "table" then
    local plan = ns.QS.PlanQuest(q, qid, nil, nil)
    local pins = plan and plan.pins or {}
    local sawPickup, sawTurnin = false, false
    local questPlaceWrong = false

    for p = 1, #pins do
      local pin = pins[p]
      if pin.kind == "pickup" or pin.kind == "turnin" then
        placePins = placePins + 1
        local row = (pin.kind == "pickup") and q.s or q.e
        if pin.kind == "pickup" then sawPickup = true else sawTurnin = true end
        local want = expectedPlaceMap(row, q)
        if pin.mapID ~= want then
          wrongPlace = wrongPlace + 1
          questPlaceWrong = true
          check(string.format("quest %d %s pin map", qid, pin.kind), false,
            string.format("got %s want %s", tostring(pin.mapID), tostring(want)))
        end
      elseif pin.kind == "obj" then
        objPins = objPins + 1
        local want = ns.Quest_UiMap(pin.area)
        if pin.mapID ~= want then
          wrongObj = wrongObj + 1
          check(string.format("quest %d obj pin map", qid), false,
            string.format("got %s want %s area %s", tostring(pin.mapID), tostring(want), tostring(pin.area)))
        end
      end
    end

    if placeHasPin(q.s) and not sawPickup then
      wrongPlace = wrongPlace + 1
      questPlaceWrong = true
      check(string.format("quest %d missing pickup pin", qid), false)
    end
    if placeHasPin(q.e) and not sawTurnin then
      wrongPlace = wrongPlace + 1
      questPlaceWrong = true
      check(string.format("quest %d missing turnin pin", qid), false)
    end
    if questPlaceWrong then questsWrongPlace[qid] = true end

    local questOpenWrong = false
    for s = 1, #STATUSES do
      local st = STATUSES[s]
      local gotPin = openedPin(plan, st.status, st.complete)
      local got = gotPin and gotPin.mapID or nil
      local want = expectedOpenedMap(q, plan, st.status, st.complete)
      if got ~= want then
        wrongOpen[st.key] = wrongOpen[st.key] + 1
        questOpenWrong = true
        check(string.format("quest %d opens map (%s)", qid, st.key), false,
          string.format("got %s want %s", tostring(got), tostring(want)))
      end
    end
    if questOpenWrong then questsWrongOpen[qid] = true end
  end
end

local function countKeys(t)
  local n = 0
  for _ in pairs(t) do n = n + 1 end
  return n
end

local function namedOpens(qid)
  local q = ns.Quest_Get(qid)
  check(string.format("quest %d exists", qid), type(q) == "table")
  if type(q) ~= "table" then
    namedFail = namedFail + 4
    return
  end
  local plan = ns.QS.PlanQuest(q, qid, nil, nil)
  for s = 1, #STATUSES do
    local st = STATUSES[s]
    local pin = openedPin(plan, st.status, st.complete)
    local mapID = pin and pin.mapID or nil
    local name = mapID and ns.Quest_ZoneName and ns.Quest_ZoneName(mapID, "map") or nil
    local ok = mapID == 1437
    if not ok then namedFail = namedFail + 1 end
    check(string.format("quest %d opens 1437 Wetlands (%s)", qid, st.key), ok,
      string.format("got %s %s", tostring(mapID), tostring(name)))
  end
end

namedOpens(303)
namedOpens(378)

local nWrongPlaceQuests = countKeys(questsWrongPlace)
local nWrongOpenQuests = countKeys(questsWrongOpen)
local nWrongOpenTotal = wrongOpen.notlog + wrongOpen.inlog + wrongOpen.inlog_complete + wrongOpen.completed
local affected = {}
for qid in pairs(questsWrongPlace) do affected[qid] = true end
for qid in pairs(questsWrongOpen) do affected[qid] = true end
local nAffected = countKeys(affected)

print(string.format("quests %d", questCount))
print(string.format("pickup/turn-in pins %d", placePins))
print(string.format("objective pins %d", objPins))
print(string.format("wrong pickup/turn-in pins %d", wrongPlace))
print(string.format("wrong objective pins %d", wrongObj))
print(string.format("wrong opened maps notlog %d", wrongOpen.notlog))
print(string.format("wrong opened maps inlog %d", wrongOpen.inlog))
print(string.format("wrong opened maps inlog complete %d", wrongOpen.inlog_complete))
print(string.format("wrong opened maps completed %d", wrongOpen.completed))
print(string.format("wrong opened maps total %d", nWrongOpenTotal))
print(string.format("quests with wrong pickup/turn-in pins %d", nWrongPlaceQuests))
print(string.format("quests with wrong opened map %d", nWrongOpenQuests))
print(string.format("quests affected %d", nAffected))
print(string.format("named-case failures %d", namedFail))

if failed == 0 then
  passed = passed + 1
  print("OK  all quest pin maps and opened maps")
end

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
