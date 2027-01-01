-- Lua 5.1 targeted tests for Notes 0.20.10:
-- Explorer Forever coordinates, 12-field areas, and texture fallback
-- against current-art rectangles.
-- Not loaded by any TOC. Run: lua5.1 tests/explorer_coords_02010.lua

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

local passed, failed = 0, 0
local rawprint = print
local function check(name, cond, detail)
  if cond then
    passed = passed + 1
    rawprint("OK  " .. name)
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    rawprint("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

local function readFile(path)
  local f = io.open(root .. "/" .. path, "r")
  if not f then return "" end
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
loadAddon("ForeverPriceNotes/Logic.lua", ns)
loadAddon("ForeverPriceNotes/ExplorerData.lua", ns)
loadAddon("ForeverPriceNotes/ExplorerLogic.lua", ns)

check("version 0.20.10", ns.VERSION == "0.20.10", ns.VERSION)
local toc = readFile("ForeverPriceNotes/ForeverPriceNotes.toc")
check("toc version 0.20.10", toc:find("## Version: 0.20.10", 1, true) ~= nil)

local function findArea(name)
  for mapID, zone in pairs(ns.ExplorerZones or {}) do
    if type(zone) == "table" and type(zone.areas) == "table" then
      for i = 1, #zone.areas do
        local area = zone.areas[i]
        if type(area) == "table" and area[2] == name then
          return area, zone, mapID
        end
      end
    end
  end
  return nil
end

local function near(got, want)
  return type(got) == "number" and math.abs(got - want) <= 0.001
end

-- ---------------------------------------------------------------- data
local zoneCount, areaCount = 0, 0
local badFields, badCoord = 0, 0
for _, zone in pairs(ns.ExplorerZones or {}) do
  zoneCount = zoneCount + 1
  for i = 1, #(zone.areas or {}) do
    local a = zone.areas[i]
    areaCount = areaCount + 1
    if type(a) ~= "table" or #a ~= 12 then
      badFields = badFields + 1
    else
      for f = 5, 12 do
        if type(a[f]) ~= "number" then
          badFields = badFields + 1
          break
        end
      end
    end
    local x, y = a[3], a[4]
    if type(x) ~= "number" or type(y) ~= "number" or x < 0.02 or x > 0.98 or y < 0.02 or y > 0.98 then
      badCoord = badCoord + 1
    end
  end
end
check("43 Explore Azeroth zones", zoneCount == 43, zoneCount)
check("549 areas", areaCount == 549, areaCount)
check("all areas have 12 fields", badFields == 0, badFields)
check("coords in [0.02, 0.98]", badCoord == 0, badCoord)

local pestilent = findArea("Pestilent Scar")
check("Pestilent Scar present", pestilent ~= nil)
check(
  "Pestilent Scar near 0.4433, 0.6808",
  pestilent and near(pestilent[3], 0.4433) and near(pestilent[4], 0.6808),
  pestilent and (tostring(pestilent[3]) .. ", " .. tostring(pestilent[4]))
)

local scarab = findArea("The Scarab Wall")
check("The Scarab Wall present", scarab ~= nil)
check(
  "The Scarab Wall near 0.2656, 0.9014",
  scarab and near(scarab[3], 0.2656) and near(scarab[4], 0.9014),
  scarab and (tostring(scarab[3]) .. ", " .. tostring(scarab[4]))
)

local org = findArea("Orgrimmar")
check("Orgrimmar present", org ~= nil)
check(
  "Orgrimmar near 0.4673, 0.0708",
  org and near(org[3], 0.4673) and near(org[4], 0.0708),
  org and (tostring(org[3]) .. ", " .. tostring(org[4]))
)

local lordamere = findArea("Lordamere Internment Camp")
check("Lordamere Internment Camp present", lordamere ~= nil)
check(
  "Lordamere Internment Camp near 0.2022, 0.8847",
  lordamere and near(lordamere[3], 0.2022) and near(lordamere[4], 0.8847),
  lordamere and (tostring(lordamere[3]) .. ", " .. tostring(lordamere[4]))
)

local undercity = findArea("Undercity")
check(
  "Undercity current-art rect 463,361,320,256",
  undercity and undercity[9] == 463 and undercity[10] == 361 and undercity[11] == 320 and undercity[12] == 256,
  undercity and table.concat({ undercity[9], undercity[10], undercity[11], undercity[12] }, ",")
)
local timbermaw = findArea("Timbermaw Hold")
check(
  "Timbermaw Hold current-art rect 250,106,256,288",
  timbermaw and timbermaw[9] == 250 and timbermaw[10] == 106 and timbermaw[11] == 256 and timbermaw[12] == 288,
  timbermaw and table.concat({ timbermaw[9], timbermaw[10], timbermaw[11], timbermaw[12] }, ",")
)

-- ---------------------------------------------------------------- rect fallback
local epl = ns.Explorer_GetZone(1423)
check("Eastern Plaguelands zone", epl ~= nil and epl.name == "Eastern Plaguelands")
pestilent = pestilent or (epl and epl.areas and epl.areas[1])
local other = nil
if epl then
  for i = 1, #epl.areas do
    if epl.areas[i][2] ~= "Pestilent Scar" then
      other = epl.areas[i]
      break
    end
  end
end
check("another EPL area present", other ~= nil, other and other[2])

local function remainingHas(remaining, overlayID)
  for i = 1, #remaining do
    if remaining[i][1] == overlayID then
      return true
    end
  end
  return false
end

if epl and pestilent and other then
  local hasCurrent = type(pestilent[9]) == "number" and type(pestilent[10]) == "number"
    and type(pestilent[11]) == "number" and type(pestilent[12]) == "number"
  check("Pestilent Scar has current-art fields 9-12", hasCurrent)

  local currentKey = hasCurrent
    and ns.Explorer_RectKey(pestilent[9], pestilent[10], pestilent[11], pestilent[12])
    or nil
  local remCur, expCur = { pestilent }, 0
  if currentKey then
    remCur, expCur = ns.Explorer_FilterRemaining(epl, nil, { [currentKey] = true })
  end
  check("current-rect key matches Pestilent Scar", expCur == 1, expCur)
  check("current-rect key drops Pestilent Scar", not remainingHas(remCur, pestilent[1]))

  local legacyKey = ns.Explorer_RectKey(pestilent[5], pestilent[6], pestilent[7], pestilent[8])
  local remLeg, expLeg = ns.Explorer_FilterRemaining(epl, nil, { [legacyKey] = true })
  check("legacy-rect key still matches Pestilent Scar", expLeg == 1, expLeg)
  check("legacy-rect key drops Pestilent Scar", not remainingHas(remLeg, pestilent[1]))

  local otherHasCurrent = type(other[9]) == "number" and type(other[10]) == "number"
    and type(other[11]) == "number" and type(other[12]) == "number"
  local otherKey = otherHasCurrent and ns.Explorer_RectKey(other[9], other[10], other[11], other[12]) or nil
  local remOther, expOther = { pestilent, other }, 0
  if otherKey then
    remOther, expOther = ns.Explorer_FilterRemaining(epl, nil, { [otherKey] = true })
  end
  check("another area current rect does not match Pestilent Scar", remainingHas(remOther, pestilent[1]))
  check("another area current rect matches that other area", expOther == 1, expOther)
  check("another area current rect drops the other area", not remainingHas(remOther, other[1]))

  -- Exact match: a one-pixel offset must not match.
  local offKey = hasCurrent
    and ns.Explorer_RectKey(pestilent[9] + 1, pestilent[10], pestilent[11], pestilent[12])
    or nil
  local remOff, expOff = { pestilent }, 1
  if offKey then
    remOff, expOff = ns.Explorer_FilterRemaining(epl, nil, { [offKey] = true })
  end
  check("no tolerance on current-rect key", expOff == 0 and remainingHas(remOff, pestilent[1]), expOff)

  -- Table scan path: GetExploredMapTextures-style records.
  local remScan, expScan = { pestilent }, 0
  if hasCurrent then
    remScan, expScan = ns.Explorer_FilterRemaining(epl, nil, {
      {
        offsetX = pestilent[9],
        offsetY = pestilent[10],
        textureWidth = pestilent[11],
        textureHeight = pestilent[12],
      },
    })
  end
  check("table scan matches current rect", expScan == 1, expScan)
  check("table scan drops Pestilent Scar", not remainingHas(remScan, pestilent[1]))

  local remScanLeg, expScanLeg = ns.Explorer_FilterRemaining(epl, nil, {
    { ox = pestilent[5], oy = pestilent[6], tw = pestilent[7], th = pestilent[8] },
  })
  check("table scan still matches legacy rect", expScanLeg == 1, expScanLeg)
  check("table scan legacy drops Pestilent Scar", not remainingHas(remScanLeg, pestilent[1]))
end

-- Criteria stay primary: a completed criteria row wins even with no rect.
if epl and pestilent then
  local overlay = { [pestilent[1]] = true }
  local remCrit, expCrit = ns.Explorer_FilterRemaining(epl, overlay, {})
  check("criteria still marks Pestilent Scar explored", expCrit == 1, expCrit)
  check("criteria still drops Pestilent Scar", not remainingHas(remCrit, pestilent[1]))
end

-- 8-field area (no fields 9-12) still matches the legacy rect.
local eight = {
  name = "Eight Field",
  areas = {
    { 1, "Legacy Only", 0.40, 0.40, 10, 20, 30, 40 },
    { 2, "Other Legacy", 0.60, 0.60, 50, 60, 70, 80 },
  },
}
local remEight, expEight = ns.Explorer_FilterRemaining(eight, nil, {
  [ns.Explorer_RectKey(10, 20, 30, 40)] = true,
})
check("8-field area matches its legacy rect", expEight == 1, expEight)
check("8-field area is dropped when explored", not remainingHas(remEight, 1))
check("8-field other area stays remaining", remainingHas(remEight, 2))

local remEightMiss, expEightMiss = ns.Explorer_FilterRemaining(eight, nil, {
  [ns.Explorer_RectKey(11, 20, 30, 40)] = true,
})
check("8-field area ignores a different rect", expEightMiss == 0 and remainingHas(remEightMiss, 1), expEightMiss)

local remEightScan, expEightScan = ns.Explorer_FilterRemaining(eight, nil, {
  { offsetX = 10, offsetY = 20, textureWidth = 30, textureHeight = 40 },
})
check("8-field table scan matches legacy rect", expEightScan == 1, expEightScan)
check("8-field table scan drops explored area", not remainingHas(remEightScan, 1))

rawprint(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
