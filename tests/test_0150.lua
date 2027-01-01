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
check("addon version", ns.VERSION == "0.20.11")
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

-- Scroll math: pooled rows stay at the top of the viewport. The grid clamps.
local off, maxOff = P.ClampOffset(5, 40, P.LIST_VISIBLE)
check("list offset kept", off == 5 and maxOff == 40 - P.LIST_VISIBLE)
check("list row 1 at top", P.ListRowTop(1, 34) == 0)
check("list row 2 under row 1", P.ListRowTop(2, 34) == -34)
check("list data index", P.ListDataIndex(1, off) == 6)
local clamped = P.ClampOffset(100, 40, P.LIST_VISIBLE)
check("list offset clamps high", clamped == 40 - P.LIST_VISIBLE)
check("list offset clamps low", P.ClampOffset(-3, 40, 18) == 0)
check("list offset empty", P.ClampOffset(4, 3, 18) == 0)
check("six rows see sixteen", P.VisibleRows(6 * 34, 34) == 6)
local smallOff, smallMax = P.ClampOffset(0, 16, 6)
check("small viewport can scroll", smallMax == 10 and smallOff == 0)
check("small viewport clamps", P.ClampOffset(99, 16, 6) == 10)
local fitWide = P.GridLayout(668)
local fitNarrow = P.GridLayout(400)
local fitMin = P.GridLayout(440)
check("grid fits wide", fitWide.width <= 668 and fitWide.treeW * 3 + fitWide.gap * 2 <= 668)
check("grid fits narrow", fitNarrow.width <= 400)
check("grid fits minimum", fitMin.width <= 440)
local narrowMax, narrowH = P.GridScrollRange(400, 180)
local _, oldGridMax = P.ClampScroll(0, P.GRID_H, 180)
check("scaled grid scroll max", narrowMax == math.max(0, narrowH - 180) and narrowH < P.GRID_H and narrowMax < oldGridMax)
check("main hand is weapon", P.SlotKey("Main Hand") == "Weapon" and P.SlotKey("Two-Hand") == "Weapon")
check("off hand stays off hand", P.SlotKey("Off Hand") == "Off Hand" and P.SlotKey("Held In Off-hand") == "Off Hand")
check("weapon filter keeps main hand", P.GearPasses({
  kind = "epic", slot = "Main Hand", source = "honor", side = "B",
}, { tierEpic = true, gearSlot = "Weapon", gearSource = "all" }, "B", nil) == true)
check("off hand filter keeps a shield", P.GearPasses({
  kind = "r14", slot = "Off Hand", source = "rank", side = "H",
}, { tierR14 = true, gearSlot = "Off Hand", gearSource = "all" }, "B", nil) == true)
do
  local weapons, hands = 0, 0
  local items = P.DB() and P.DB().items or {}
  for _, item in pairs(items) do
    local key = P.SlotKey(item.slot)
    if key == "Weapon" then weapons = weapons + 1
    elseif key == "Off Hand" then hands = hands + 1 end
  end
  check("weapon list is not empty", weapons > 0)
  check("off hand list is not empty", hands > 0)
end
check("head stays head", P.SlotKey("Head") == "Head")
local allow, at, wait = P.ShouldRepaintItems(1.0, 0.95, 0.1)
check("item repaint waits", allow == false and at == 0.95 and wait > 0 and wait <= 0.1)
local allow2, at2 = P.ShouldRepaintItems(1.2, 0.95, 0.1)
check("item repaint allows", allow2 == true and at2 == 1.2)
local gOff, gMax = P.ClampScroll(500, P.GRID_H, 230)
check("grid scroll clamps", gOff == P.GRID_H - 230 and gMax == P.GRID_H - 230)
check("grid scroll low", P.ClampScroll(-10, P.GRID_H, 230) == 0)
check("grid fits", P.ClampScroll(20, 100, 230) == 0)

-- BiS cost is separate from the source line.
local sample = "Blue Premier piece plus the Emboldened Seal for this slot (head, rank 13)"
local srcOnly = P.BisLineText(sample, true, false)
local costOnly = P.BisLineText(sample, false, true)
check("bis source hides rank", srcOnly:find("rank", 1, true) == nil and srcOnly:find("Premier", 1, true) ~= nil)
check("bis cost keeps rank", costOnly:find("rank", 1, true) ~= nil and costOnly:find("Premier", 1, true) == nil)

-- Gear rows stay in kind order across two reads.
local orderRoot = {}
P.Normalize(orderRoot)
local gearA = P.GearRows(orderRoot, "A", nil)
local gearB = P.GearRows(orderRoot, "A", nil)
local gearSame = #gearA == #gearB
local kindRank = { blue = 1, seal = 2, epic = 3, r14cost = 4, r14 = 5, reward = 6, consumable = 7, rep = 8, world = 9 }
local prevKind = 0
local kindOk = true
for i = 1, #gearA do
  if gearA[i].id ~= gearB[i].id or gearA[i].name ~= gearB[i].name or gearA[i].kind ~= gearB[i].kind then
    gearSame = false
  end
  local kr = kindRank[gearA[i].kind] or 50
  if kr < prevKind then kindOk = false end
  prevKind = kr
end
check("gear order stable", gearSame and #gearA > 0)
check("gear kinds grouped", kindOk)

-- Horde chain legs and leather boots do not reuse an Alliance id.
local function scanBis(pred)
  local hits = 0
  for i = 1, #db.specs do
    local s = db.specs[i]
    for _, which in ipairs({ "endgame", "prebis" }) do
      local rows = P.BisRows(s.cls, s.key, which)
      for r = 1, #rows do
        if pred(rows[r]) then hits = hits + 1 end
      end
    end
  end
  return hits
end
check("outrider legs unverified", scanBis(function(row)
  return row.hname == "Outrider's Chain Leggings" and row.h ~= nil
end) == 0)
check("sentinel legs kept", scanBis(function(row)
  return row.aname == "Sentinel's Chain Leggings" and row.a == 22748
end) > 0)
check("defiler boots unverified", scanBis(function(row)
  return row.hname == "Defiler's Leather Boots" and row.hIds ~= nil
end) == 0)
check("highlander boot ids stay alliance", scanBis(function(row)
  return row.aname == "Highlander's Leather Boots" and type(row.aIds) == "table" and row.aIds[1] == 20112
end) > 0)

here("ForeverPriceNotes/PvP.lua")("ForeverPriceNotes", ns)

-- First open in combat, before the panel exists, still arms the retry.
P.Reset()
_G.ForeverPriceNotes_PvPDB = nil
if ns.PvP_ResetUI then ns.PvP_ResetUI() end
combat("on")
local made = {}
local function fakeFrame()
  local f = { events = {}, scripts = {}, text = "", vscroll = 0 }
  function f:RegisterEvent(event) self.events[event] = true return true end
  function f:UnregisterEvent(event) self.events[event] = nil end
  function f:SetScript(name, fn) self.scripts[name] = fn end
  function f:GetScript(name) return self.scripts[name] end
  function f:SetText(text) self.text = text end
  function f:GetText() return self.text or "" end
  function f:SetVerticalScroll(v) self.vscroll = v end
  function f:GetVerticalScroll() return self.vscroll or 0 end
  function f:GetHeight() return 230 end
  function f:IsShown() return true end
  function f:CreateTexture() return fakeFrame() end
  function f:CreateFontString() return fakeFrame() end
  return setmetatable(f, {
    __index = function(self, key)
      return function() return self end
    end,
  })
end
_G.CreateFrame = function()
  local f = fakeFrame()
  made[#made + 1] = f
  return f
end
local beforeCombatLoad = loads
check("first combat open returns", ns.PvP_SetShown(true) == nil)
check("first combat open stays hidden", ns.PvP_IsShown() == false)
check("first combat open skips panel", ns.PvP_State.built ~= true)
check("first combat open arms regen", ns.PvP_State.ev and ns.PvP_State.ev.events and ns.PvP_State.ev.events.PLAYER_REGEN_ENABLED == true)
check("first combat open does not load", loads == beforeCombatLoad)
combat("off")
_G.ForeverPriceNotes_PvPDB = data
local handler = ns.PvP_State.ev.scripts.OnEvent
handler(ns.PvP_State.ev, "PLAYER_REGEN_ENABLED")
check("regen retry loaded", P.IsLoaded() == true)
check("regen retry still needs a window", ns.PvP_IsShown() == false)

-- /pnotes pvp before the Notes window exists builds it, then works again.
ns.PvP_ResetUI()
_G.ForeverPriceNotesDB = {}
P.Normalize(_G.ForeverPriceNotesDB)
local opens = 0
local said = {}
ns.Notes_ShowWindow = function()
  opens = opens + 1
  local win = _G.CreateFrame()
  function win:IsShown() return true end
  ns.PvP_Build(win, {
    getDB = function() return _G.ForeverPriceNotesDB end,
    layout = function() end,
    say = function(msg) said[#said + 1] = msg end,
    open = function() opens = opens + 1 end,
  })
end
ns.PvP_Open()
check("first slash builds the window", opens >= 1 and ns.PvP_IsShown() == true and ns.PvP_State.built == true)
ns.PvP_Open()
check("second slash stays open", ns.PvP_IsShown() == true and ns.PvP_State.built == true)

P.Set(_G.ForeverPriceNotesDB, "gearSearch", "magus")
ns.PvP_SyncSearch()
check("search box matches save", ns.PvP_State.search and ns.PvP_State.search:GetText() == "magus")

P.Set(_G.ForeverPriceNotesDB, "viewGear", false)
P.Set(_G.ForeverPriceNotesDB, "viewBis", false)
P.Set(_G.ForeverPriceNotesDB, "viewTalents", false)
P.Set(_G.ForeverPriceNotesDB, "viewRanks", false)
P.Set(_G.ForeverPriceNotesDB, "tab", false)
said = {}
ns.PvP_Slash("on")
local joined = table.concat(said, " ")
check("pvp on with views off", joined:find("Gear", 1, true) ~= nil and P.TabVisible(_G.ForeverPriceNotesDB) == false)

-- Grid wheel uses the same clamp and SetVerticalScroll.
ns.PvP_State.gridScroll = _G.CreateFrame()
ns.PvP_State.gridOffset = 0
local scrolled = ns.PvP_WheelGrid(-4)
check("grid wheel scrolls", scrolled == P.ClampScroll(4 * 48, P.GRID_H, 230) and ns.PvP_State.gridScroll.vscroll == scrolled)
local topped = ns.PvP_WheelGrid(100)
check("grid wheel stops at top", topped == 0)

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("ok %d", passed))
