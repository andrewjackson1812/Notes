-- Lua 5.1 tests for Notes 0.16.0 crafting mats and recipe sources. Not loaded by any TOC.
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
here("ForeverPriceNotes/ItemSourceLogic.lua")("ForeverPriceNotes", ns)
here("ForeverPriceNotes/ProfMatsLogic.lua")("ForeverPriceNotes", ns)
here("ForeverPriceNotes/ProfLogic.lua")("ForeverPriceNotes", ns)
here("ForeverPriceNotes/SettingsLogic.lua")("ForeverPriceNotes", ns)
here("ForeverPriceNotes/ProfUI.lua")("ForeverPriceNotes", ns)
here("ForeverPriceNotes_ProfDBReagents/ProfDB_reagents.lua")()
here("ForeverPriceNotes_ProfDBReagents/ProfDB_reagent_names.lua")()
here("ForeverPriceNotes_RewardDB/RewardDB.lua")()
here("ForeverPriceNotes_RewardDB/RewardDB_learn.lua")()

local M = ns.ProfMats
local S = ns.ISRC
local passed, failed = 0, 0
local function check(name, cond)
  if cond then
    passed = passed + 1
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. "\n")
  end
end

check("version", ns.VERSION == "0.20.14")

-- Reagent strings.
local parsed = M.Parse("2996:1,2320:1,2324:1")
check("parse three", #parsed == 3 and parsed[1].id == 2996 and parsed[1].count == 1 and parsed[3].id == 2324)
check("parse skips junk", #M.Parse("nope,12:2,x:1") == 1 and M.Parse("nope,12:2,x:1")[1].count == 2)
check("parse empty", #M.Parse("") == 0 and #M.Parse(nil) == 0)
check("unknown count", M.MatsLine({ { id = 1, name = "Silk Cloth" } }) == "Mats: ?x Silk Cloth")
check("unknown name", M.MatsLine({ { id = 1, count = 3 } }, function() return nil end) == "Mats: 3x ?")
check("not known", M.MatsLine(nil) == "Mats: not known yet" and M.MatsLine({}) == "Mats: not known yet")
check("named line", M.MatsLine({ { id = 2320, count = 1, name = "Coarse Thread" }, { id = 2324, count = 2, name = "Bleach" } })
  == "Mats: 1x Coarse Thread, 2x Bleach")

local reagentN = 0
for _, list in pairs(ForeverPriceNotes_ProfDBReagents) do
  if type(list) == "table" then
    for _, v in pairs(list) do
      if type(v) == "string" then reagentN = reagentN + 1 end
    end
  end
end
check("2058 verified", reagentN == 2058)
local function heldCount(group)
  local n = 0
  local t = ForeverPriceNotes_ProfDBReagentHeld and ForeverPriceNotes_ProfDBReagentHeld[group]
  if type(t) ~= "table" then return -1 end
  for _, list in pairs(t) do n = n + #list end
  return n
end
check("207 conflicts", heldCount("conflicts") == 207)
check("3 client only", heldCount("client_only") == 3)
check("27 no data", heldCount("no_data") == 27)
check("1 non craft", heldCount("non_craft") == 1 and ForeverPriceNotes_ProfDBReagentHeld.non_craft.comprehension[1] == 1)
check("2296 total", reagentN + 207 + 3 + 27 + 1 == 2296)
check("names fallback table", type(ForeverPriceNotes_ProfDBReagentNames[2320]) == "string")
check("loaded from memory", M.Load() == true and M.IsLoaded())
local staticMats, staticSrc = M.Resolve("tailoring", 1, "Bolt of Linen Cloth", nil)
check("static tailoring 1", staticSrc == "static" and staticMats and staticMats[1].id == 2996 and staticMats[1].count == 1)
local missingMats, missingSrc = M.Resolve("tailoring", 99999, "No Such Pattern", nil)
check("missing recipe", missingMats == nil and missingSrc == "none")

-- Live profession-window data wins over the static list. CalcCache wins over a name scan.
check("note live", M.NoteLive("tailoring", "Bolt of Linen Cloth", { { id = 4306, count = 5, name = "Silk Cloth" } }) == true)
local liveMats, liveSrc = M.Resolve("tailoring", 1, "Bolt of Linen Cloth", nil)
check("live beats static", liveSrc == "live" and liveMats[1].id == 4306 and liveMats[1].count == 5)
ns.calcCachedCraft = function(id)
  if id == 4241 then return { { id = 2589, qty = 2, name = "Linen Cloth" } } end
  return nil
end
local cacheMats, cacheSrc = M.Resolve("tailoring", 1, "Bolt of Linen Cloth", 4241)
check("cache beats live name", cacheSrc == "live" and cacheMats[1].id == 2589 and cacheMats[1].count == 2)
ns.calcCachedCraft = function(id)
  if id ~= 8067 then return nil end
  return {
    { id = 4357, qty = 1 / 200, name = "Rough Blasting Powder" },
    { id = 2840, qty = 1 / 200, name = "Copper Bar" },
  }, "cache", 200
end
local shot = M.FromCalcCache(8067)
check("cache per craft", shot and shot[1].count == 1 and shot[1].id == 4357 and shot[2].count == 1 and shot[2].id == 2840)
local _, shotEnough = M.BagLabel(shot[1].count, 1)
local _, shotShort = M.BagLabel(shot[1].count, 0)
check("bag compares per craft", shotEnough == true and shotShort == false)
local shotLive = M.ReagentsFromSchematic({
  quantityMin = 200,
  reagentSlotSchematics = {
    { required = true, reagentType = 1, quantityRequired = 1, reagents = { { itemID = 4357, name = "Rough Blasting Powder" } } },
    { required = true, reagentType = 1, quantityRequired = 1, reagents = { { itemID = 2840, name = "Copper Bar" } } },
    { required = true, reagentType = 2, quantityRequired = 1, reagents = { { itemID = 999, name = "Finishing" } } },
  },
})
check("schematic per craft", #shotLive == 2 and shotLive[1].count == 1 and shotLive[2].count == 1)
check("not a fraction", shotLive[1].count ~= 0.005)
ns.calcCachedCraft = nil
M.NoteLive("alchemy", "Shared Name", { { id = 1, count = 2, name = "A" } })
M.NoteLive("mining", "Shared Name", { { id = 9, count = 4, name = "B" } })
local sharedA, sharedASrc = M.Resolve("alchemy", 99999, "Shared Name", nil)
local sharedB, sharedBSrc = M.Resolve("mining", 99999, "Shared Name", nil)
check("profession name key", sharedASrc == "live" and sharedA[1].id == 1 and sharedBSrc == "live" and sharedB[1].id == 9)

local api = {
  GetRecipeInfo = function(id)
    if id == 77 then return { name = "Adaptive Helm", reagents = { { itemID = 14047, count = 8, name = "Runecloth" } } } end
    return nil
  end,
  GetRecipeSchematic = function()
    return {
      quantityMin = 1,
      reagentSlotSchematics = {
        { required = true, quantityRequired = 6, reagents = { { itemID = 14342, name = "Mooncloth" } } },
        { required = false, quantityRequired = 1, reagents = { { itemID = 1, name = "Optional" } } },
      },
    }
  end,
  GetBaseProfessionInfo = function() return { professionName = "Tailoring" } end,
}
check("capture schematic", M.CaptureRecipe(api, 77) == true)
local capMats, capSrc = M.Resolve("tailoring", 99999, "Adaptive Helm", nil)
check("schematic fills a gap", capSrc == "live" and capMats[1].id == 14342 and capMats[1].count == 6 and #capMats == 1)

_G.C_TradeSkillUI = {
  GetAllRecipeIDs = function() return { 77 } end,
  GetRecipeInfo = api.GetRecipeInfo,
  GetRecipeSchematic = api.GetRecipeSchematic,
}
_G.InCombatLockdown = function() return true end
check("scan skipped in combat", M.ScanLive() == 0)
_G.InCombatLockdown = function() return false end
check("scan out of combat", M.ScanLive() == 1)

_G.issecretvalue = function(v) return v == "S" end
local secretMats = M.ReagentsFromSchematic({
  reagentSlotSchematics = {
    { required = true, quantityRequired = "S", reagents = { { itemID = 5 } } },
  },
})
check("secret reagent dropped", #secretMats == 0)
_G.issecretvalue = function() return false end

-- Bag counts.
_G.InCombatLockdown = function() return true end
_G.GetItemCount = function() return 9 end
check("bag hidden in combat", M.BagCount(2589) == nil)
_G.InCombatLockdown = function() return false end
_G.C_Item = { GetItemCount = function() return nil end }
check("bag nil", M.BagCount(2589) == nil)
_G.C_Item.GetItemCount = function() return "S" end
_G.issecretvalue = function(v) return v == "S" end
check("bag secret", M.BagCount(2589) == nil)
_G.issecretvalue = function() return false end
_G.C_Item.GetItemCount = function() return 4 end
check("bag from C_Item", M.BagCount(2589) == 4)
local bagText, enough = M.BagLabel(3, 4)
check("bag enough", bagText == "4" and enough == true)
bagText, enough = M.BagLabel(5, 4)
check("bag short", bagText == "4" and enough == false)
bagText = M.BagLabel(1, nil)
check("bag label hidden", bagText == nil)
_G.C_Item = nil
_G.GetItemCount = function() return 2 end
check("bag from GetItemCount", M.BagCount(2589) == 2)
check("client name", (function()
  _G.C_Item = { GetItemNameByID = function() return "Silk Cloth" end }
  local n = M.ItemName(2320)
  _G.C_Item = nil
  return n == "Silk Cloth"
end)())
check("name table fallback", M.ItemName(2320) == "Coarse Thread")

-- +N vendor token. Unknown tokens stay ignored.
local refs = S.Parse("v12;nope;+4;+0;+;zzz")
local plus, vend = 0, 0
for i = 1, #refs do
  if refs[i].k == "+" then plus = plus + refs[i].n
  elseif refs[i].k == "v" then vend = vend + 1 end
end
check("plus token", plus == 4 and vend == 1 and #refs == 2)
local rw = ForeverPriceNotes_RewardDB
check("reward version", rw.version == "0.4.3")
check("vendor append start", rw.vendors[114] and rw.vendors[114][1] == "Alexandra Bolero")
check("vendor append end", rw.vendors[257] ~= nil and rw.vendors[258] == nil)
check("note append", type(rw.notes[130]) == "string" and type(rw.notes[243]) == "string" and rw.notes[244] == nil)
check("learn replaced", rw.learn.tailoring[3] == "v|v114;v115;v116;+33|r")
local text, how = S.LearnText("tailoring", 3, { rw = rw })
check("more vendors text", type(text) == "string" and text:find("(+33 more)", 1, true) ~= nil and how == "vendor")
check("named vendor shown", text:find("Alexandra Bolero", 1, true) ~= nil)
check("recipe flag kept", text:find("From a recipe item", 1, true) ~= nil)
local moreAt = text:find("(+33 more)", 1, true)
local flagAt = text:find("From a recipe item", 1, true)
check("more before recipe flag", moreAt and flagAt and moreAt < flagAt)
local namedMore = S.LearnText("x", 1, { rw = { learn = { x = { "v|v1;v2;+33|r" } }, vendors = { { "A" }, { "B" } } } })
check("more on the vendor line", namedMore == "Vendor: A; B (+33 more). From a recipe item")
local bareMore = S.LearnText("x", 1, { rw = { learn = { x = { "v|+33|" } }, vendors = {} } })
check("unnamed vendor count", bareMore == "Vendor: 33 vendors")
check("red linen keeps drop", rw.learn.tailoring[35] == "v|D;v123;v124;v125;+1|r")
check("red wool keeps drop", rw.learn.tailoring[91] == "v|D;v85;v115;v116;+8|r")
check("murloc belt keeps drop", rw.learn.leatherworking[64] == "v|D;v123;v125;v238|r")
check("murloc chest keeps drop", rw.learn.leatherworking[66] == "v|D;v123;v125;v238|r")
check("thick murloc keeps drop", rw.learn.leatherworking[165] == "v|D;v199;v165;v245|r")
check("warbear keeps drop", rw.learn.leatherworking[334] == "v|D;v36|r")
check("ornate breastplate kept", rw.learn.blacksmithing[271] == "q|Q|T")
check("ornate boots kept", rw.learn.blacksmithing[277] == "q|Q|T")
check("ornate helm kept", rw.learn.blacksmithing[278] == "q|Q|T")
check("mooncloth boots kept", rw.learn.tailoring[361] == "q|Q|T")
check("dumplings kept", rw.learn.cooking[131] == "q|Q|T")
check("yeti kept", rw.learn.engineering[270] == "q|Q|T")
check("water walking kept", rw.learn.alchemy[70] == "d|w|T")
local plain = S.LearnText("tailoring", 90, { rw = rw })
check("no plus when absent", type(plain) == "string" and plain:find("more)", 1, true) == nil)

-- Conflict marker stays off unless a row is flagged. Live rows say Live.
check("no shipped conflict", M.IsConflict("tailoring", 1) == false)
check("static mark empty", M.RowMark("static", false) == nil)
check("from game mark", M.RowMark("live", false) == "From game")
M.conflicts.tailoring = { [3] = true }
check("flagged conflict", M.IsConflict("tailoring", 3) == true and M.RowMark("static", true) == "?")
M.conflicts.tailoring = nil

-- Settings.
local saved = {}
local which, on = M.ApplySlash(saved, "mats off")
check("mats off", which == "mats" and on == false and saved.profShowMats == false)
which, on = M.ApplySlash(saved, "matstip off")
check("tip off", which == "matstip" and on == false and saved.profMatsTip == false)
which, on = M.ApplySlash(saved, "mats on")
check("mats on", on == true and saved.profShowMats == true)
M.ApplySlash(saved, "mats")
check("mats flip off", saved.profShowMats == false)
check("bad slash", M.ApplySlash(saved, "nope on") == nil)
ns.Prof_EnsureDB(saved)
check("saved false stays", saved.profShowMats == false and saved.profMatsTip == false)
local fresh = {}
ns.Prof_EnsureDB(fresh)
check("ensure defaults on", fresh.profShowMats == true and fresh.profMatsTip == true)
fresh.profShowMats = false
ns.Prof_EnsureDB(fresh)
check("ensure keeps off", fresh.profShowMats == false)
check("show helpers", M.ShowMats(fresh) == false and M.ShowMatsTip(fresh) == true and M.ShowMats({}) == true)
local sawMats, sawTip = false, false
for i = 1, #ns.SettingsLogic.ENTRIES do
  local e = ns.SettingsLogic.ENTRIES[i]
  if e.id == "pn_prof_mats" then sawMats = e.key == "profShowMats" and e.def == true and e.cmd == "profs mats" end
  if e.id == "pn_prof_matstip" then sawTip = e.key == "profMatsTip" and e.def == true and e.cmd == "profs matstip" end
end
check("settings entries", sawMats and sawTip)

-- Dynamic viewport. Expanded rows are taller, so fewer fit, and a resize reclamps.
local heights = {}
for i = 1, 20 do heights[i] = 16 end
local off, maxOff, vis = M.ListWindow(heights, 48, 0)
check("three visible", off == 0 and vis == 3 and maxOff == 17)
off = M.ListWindow(heights, 48, 5)
local prev = M.ListWindow(heights, 48, 4)
check("scroll step 1", off == prev + 1)
heights[5] = M.RowHeight(true, 4, true)
check("expanded height", heights[5] == 16 + 14 * 4)
off, maxOff, vis = M.ListWindow(heights, 48, 4)
check("expanded row fills the view", off == 4 and vis == 1)
off, maxOff, vis = M.ListWindow(heights, 48, 0)
check("collapsed head still fits three", vis == 3)
off, maxOff, vis = M.ListWindow(heights, 400, 17)
check("resize reclamps", off == 0 and maxOff == 0 and vis == 20)
check("pool grows", M.PoolNeed(2, 8) == 8)
check("pool keeps extra", M.PoolNeed(10, 4) == 10)
check("empty window", M.ListWindow({}, 48, 3) == 0)
check("row height collapsed", M.RowHeight(true, 5, false) == 16)
check("unknown mats still one line", M.RowHeight(true, 0, true) == 16 + 14)

-- Item-info throttle keeps a trailing repaint instead of dropping the last batch.
local allow, _, wait = M.ShouldRepaintItems(1.0, 0.95, 0.1)
check("throttle waits", allow == false and wait > 0 and wait < 0.1)
allow = M.ShouldRepaintItems(1.2, 0.95, 0.1)
check("throttle allows", allow == true)
local paints, trail, last, due = 0, false, -100000, nil
local function queue(now)
  local ok, at, delay = M.ShouldRepaintItems(now, last, 0.1)
  if not ok then
    if not trail then
      trail = true
      due = now + delay
    end
    return
  end
  last = at
  paints = paints + 1
  trail = false
  due = nil
end
queue(0)
queue(0.02)
queue(0.04)
check("burst kept one trail", trail == true and paints == 1 and due ~= nil)
queue(due)
check("trailing repaint kept", paints == 2 and trail == false)

-- Combat load does not call LoadAddOn. The retry runs only while the tab
-- and the window are still open.
local savedDb = ForeverPriceNotes_ProfDBReagents
local loads = 0
_G.C_AddOns = {
  LoadAddOn = function()
    loads = loads + 1
    _G.ForeverPriceNotes_ProfDBReagents = savedDb
    return true
  end,
}
_G.LoadAddOn = _G.C_AddOns.LoadAddOn
M.Reset()
_G.ForeverPriceNotes_ProfDBReagents = nil
_G.InCombatLockdown = function() return true end
_G.issecretvalue = function() return false end
check("combat load refused", M.Load() == false and loads == 0)
check("combat error", (M.LoadError() or ""):find("out of combat", 1, true) ~= nil)
check("combat mats line", M.MissingLine() == "Mats load after combat")
local registered, readyRan
local armed = M.ArmCombatRetry(function(event, fn)
  check("retry event", event == "PLAYER_REGEN_ENABLED")
  registered = fn
  return true
end, function() readyRan = true end)
check("retry armed", armed == true and M.RetryArmed() == true)
check("retry stays one", M.ArmCombatRetry(function() return true end, function() end) == true)
local state = { shown = false, windowOpen = false }
local work = 0
if registered then registered() end
check("ready fired", readyRan == true)
check("closed skips work", M.RunRetry(state, function() work = work + 1 end, function() work = work + 1 end) == false and work == 0)
check("tab without window skips", M.RunRetry({ shown = true, windowOpen = false }, function() work = 1 end, function() end) == false)
check("open runs", M.RunRetry({ shown = true, windowOpen = true }, function() work = work + 1 end, function() work = work + 1 end) == true and work == 2)
_G.InCombatLockdown = function() return false end
_G.ForeverPriceNotes_ProfDBReagents = nil
local before = loads
check("load out of combat", M.Load() == true and loads == before + 1)
_G.InCombatLockdown = function() return true end
local beforeMem = loads
check("already loaded skips LoadAddOn", M.Load() == true and loads == beforeMem)
_G.InCombatLockdown = function() return false end
_G.ForeverPriceNotes_ProfDBReagents = savedDb

-- Right-click share passes the row, the button, and the item id.
local got
local opened = M.OnRowClick({ row = true }, "RightButton", 2589, function(frame, button, id)
  got = { frame = frame, button = button, id = id }
  return true
end)
check("share args", opened == true and got.frame.row == true and got.button == "RightButton" and got.id == 2589)
check("share ignores left", M.OnRowClick({}, "LeftButton", 2589, function() return true end) == false)
check("share ignores no id", M.OnRowClick({}, "RightButton", nil, function() return true end) == false)
local shareCalled = false
check("key opens the mark menu", M.OnRowClick({}, "RightButton", 2589, function()
  shareCalled = true
  return true
end, "r:tailoring:Linen") == false and shareCalled == false)
check("text beside icon", M.MatTextLeft(true) == 32)
check("text without icon", M.MatTextLeft(false) == 16)
local scanWait = M.ShouldRepaintItems(0.1, 0, 0.25)
local scanAllow = M.ShouldRepaintItems(0.3, 0, 0.25)
check("scan throttle", scanWait == false and scanAllow == true)
local ui = io.open(root .. "/ForeverPriceNotes/ProfUI.lua", "r")
local uiSrc = ui:read("*a")
ui:close()
check("ui share call", uiSrc:find("ItemShare_OnRowClick(self, button, self.fpnItem)", 1, true) ~= nil)
check("ui mark menu first", uiSrc:find("if self.fpnKey then", 1, true) ~= nil
  and uiSrc:find("UI.ShowRowMenu(self, self.fpnKey)", 1, true) ~= nil)
check("ui scroll step", uiSrc:find("widgets.listSlider.scrollStep = 1", 1, true) ~= nil)
check("ui mat offset", uiSrc:find("M.MatTextLeft(iconShown)", 1, true) ~= nil)
check("ui tooltip hint", uiSrc:find("RecipeClickHint(b.fpnItem)", 1, true) ~= nil)
check("ui mat right click", uiSrc:find("ForwardRightClick", 1, true) ~= nil)
local coreFile = io.open(root .. "/ForeverPriceNotes/Core.lua", "r")
local coreBody = coreFile:read("*a")
coreFile:close()
check("slash refreshes mats", coreBody:find("RefreshIfShown", 1, true) ~= nil)
check("ui visible fill", uiSrc:find("UI.FillMats(b, e.mats, showMats and e.open)", 1, true) ~= nil)
local core = io.open(root .. "/ForeverPriceNotes/Core.lua", "r")
local coreSrc = core:read("*a")
core:close()
check("toggle off does not open", coreSrc:find('a1 == "mats" or a1 == "matstip"', 1, true) ~= nil
  and coreSrc:find("does not open a closed window", 1, true) ~= nil)

-- Layout plan includes the mats lines at the sizes the tab is checked at.
local sizes = { { 480, 380 }, { 720, 440 }, { 1133, 666 }, { 1400, 900 } }
for i = 1, #sizes do
  local w, h = sizes[i][1], sizes[i][2]
  local plan = ns.ProfUI.TabPlan(w, h)
  local sawDetail, sawChevron, sawTooltip = false, false, false
  for r = 1, #plan.rows do
    local row = plan.rows[r]
    if row.kind == "mat" and row.h == 14 and row.text:find("1x Linen Cloth", 1, true) then sawDetail = true end
    if row.text:find("+  Linen Bandage", 1, true) then sawChevron = true end
    if row.text:find("Mats:", 1, true) then sawTooltip = true end
    local box = plan.listBox
    check(w .. "x" .. h .. " row " .. r .. " inside", row.x >= box.x and row.y >= box.y
      and row.x + row.w <= box.x + box.w + 1 and row.w > 8)
  end
  check(w .. "x" .. h .. " mats line", sawDetail and sawChevron and not sawTooltip)
end

-- Turning mats on while the tab is open loads and scans, except in combat.
local keptReagents = ForeverPriceNotes_ProfDBReagents
M.Reset()
_G.ForeverPriceNotes_ProfDBReagents = nil
local refreshLoads = 0
_G.C_AddOns = {
  LoadAddOn = function()
    refreshLoads = refreshLoads + 1
    _G.ForeverPriceNotes_ProfDBReagents = keptReagents
    return true
  end,
}
_G.LoadAddOn = _G.C_AddOns.LoadAddOn
_G.InCombatLockdown = function() return false end
local onDb = { profShowMats = true, profMatsTip = false }
local offDb = { profShowMats = false, profMatsTip = false }
check("refresh while closed", M.RefreshIfShown(false, onDb) == "closed" and refreshLoads == 0)
check("refresh while off", M.RefreshIfShown(true, offDb) == "off" and refreshLoads == 0)
_G.InCombatLockdown = function() return true end
check("refresh in combat", M.RefreshIfShown(true, onDb) == "combat" and refreshLoads == 0)
check("combat error armed", (M.LoadError() or ""):find("out of combat", 1, true) ~= nil)
_G.InCombatLockdown = function() return false end
check("refresh while shown", M.RefreshIfShown(true, onDb) == "loaded" and refreshLoads == 1)
_G.ForeverPriceNotes_ProfDBReagents = keptReagents

-- A tier name must not hide a live recipe. Parent name, skill id, then "Classic " prefix.
M.ClearLive()
local tierApi = {
  GetRecipeInfo = function() return { name = "Tiered Bolt" } end,
  GetRecipeSchematic = function()
    return { reagentSlotSchematics = { { required = true, quantityRequired = 2, reagents = { { itemID = 2996, name = "Bolt of Linen" } } } } }
  end,
  GetProfessionInfoByRecipeID = function()
    return { professionName = "Classic Tailoring", parentProfessionName = "Tailoring" }
  end,
}
check("capture parent name", M.CaptureRecipe(tierApi, 9) == true)
local tierMats, tierSrc = M.Resolve("tailoring", 99999, "Tiered Bolt", nil)
check("parent name is the key", tierSrc == "live" and tierMats and tierMats[1].count == 2)
M.ClearLive()
tierApi.GetProfessionInfoByRecipeID = function()
  return { professionName = "Classic Tailoring", professionID = 197 }
end
check("capture skill id", M.CaptureRecipe(tierApi, 9) == true)
tierMats, tierSrc = M.Resolve("tailoring", 99999, "Tiered Bolt", nil)
check("skill id is the key", tierSrc == "live" and tierMats and tierMats[1].id == 2996)
M.ClearLive()
tierApi.GetProfessionInfoByRecipeID = function()
  return { professionName = "Classic Tailoring" }
end
check("capture classic prefix", M.CaptureRecipe(tierApi, 9) == true)
tierMats, tierSrc = M.Resolve("tailoring", 99999, "Tiered Bolt", nil)
check("classic prefix stripped", tierSrc == "live")
check("list update scans while closed", M.ShouldScanEvent("TRADE_SKILL_LIST_UPDATE", true, false) == true)
check("show scans while closed", M.ShouldScanEvent("TRADE_SKILL_SHOW", true, false) == true)
check("no scan in combat", M.ShouldScanEvent("TRADE_SKILL_LIST_UPDATE", true, true) == false)
check("no scan when off", M.ShouldScanEvent("TRADE_SKILL_SHOW", false, false) == false)

-- A throttled scan keeps one trailing run after the gap.
M.ClearLive()
local scanNow, scanCalls = 40, 0
local trails = {}
_G.GetTime = function() return scanNow end
_G.C_Timer = { After = function(delay, fn) trails[#trails + 1] = { delay = delay, fn = fn } end }
_G.C_TradeSkillUI = {
  GetAllRecipeIDs = function() scanCalls = scanCalls + 1; return { 3 } end,
  GetRecipeInfo = function() return { name = "Timed Bolt" } end,
  GetRecipeSchematic = function()
    return { reagentSlotSchematics = { { required = true, quantityRequired = 1, reagents = { { itemID = 1, name = "X" } } } } }
  end,
  GetBaseProfessionInfo = function() return { professionName = "Alchemy" } end,
}
check("leading scan", M.ScanLive() == 1 and scanCalls == 1)
scanNow = 40.05
check("gap skips", M.ScanLive() == 0 and scanCalls == 1 and M.TrailPending() == true)
M.ScanLive()
check("one trailing scan", #trails == 1)
scanNow = 40.05 + (trails[1].delay or 0)
trails[1].fn()
check("trail ran", scanCalls == 2 and M.TrailPending() == false)
local trailed = M.Resolve("alchemy", 99999, "Timed Bolt", nil)
check("trail stored reagents", trailed and trailed[1].count == 1)
_G.GetTime = nil
_G.C_Timer = nil

local forwarded
check("mat line right click", M.ForwardRightClick("RightButton", function(button) forwarded = button end) == true and forwarded == "RightButton")
check("mat line left click", M.ForwardRightClick("LeftButton", function() forwarded = "left" end) == false and forwarded == "RightButton")
local withItem = M.RecipeClickHint(2996)
local noItem = M.RecipeClickHint(nil)
check("share hint with item", withItem:find("/ share", 1, true) ~= nil and withItem:find("Mark confirmed", 1, true) ~= nil)
check("no share hint without item", noItem:find("/ share", 1, true) == nil and noItem:find("Mark confirmed", 1, true) ~= nil)

-- Combat end must read the saved toggles. A missing db would load anyway.
M.Reset()
_G.ForeverPriceNotes_ProfDBReagents = nil
local regenLoads = 0
_G.C_AddOns = {
  LoadAddOn = function()
    regenLoads = regenLoads + 1
    _G.ForeverPriceNotes_ProfDBReagents = keptReagents
    return true
  end,
}
_G.LoadAddOn = _G.C_AddOns.LoadAddOn
_G.InCombatLockdown = function() return false end
_G.C_TradeSkillUI = nil
local regenOff = { profShowMats = false, profMatsTip = false }
ns.Prof_SetDBGetter(function() return regenOff end)
ns.ProfUI.OnItemEvent("PLAYER_REGEN_ENABLED", true)
check("regen with toggles off does not load", regenLoads == 0)
local regenOn = { profShowMats = true, profMatsTip = false }
ns.Prof_SetDBGetter(function() return regenOn end)
ns.ProfUI.OnItemEvent("PLAYER_REGEN_ENABLED", true)
check("regen with mats on does load", regenLoads == 1)
ns.Prof_SetDBGetter(nil)
_G.ForeverPriceNotes_ProfDBReagents = keptReagents

local tierId = M.ProfKeyFromInfo({
  professionID = 171,
  parentProfessionID = 197,
  professionName = "Couture classique",
  parentProfessionName = "Couture",
})
check("parent profession id wins", tierId == "tailoring")

-- A trailing scan repaints only while the Professions panel is visible.
local trailPaints = 0
local panelOpen = false
local savedVisible = ns.ProfUI.PanelVisible
local savedQueue = ns.ProfUI.QueueItemRepaint
ns.ProfUI.PanelVisible = function() return panelOpen == true end
ns.ProfUI.QueueItemRepaint = function() trailPaints = trailPaints + 1 end
local function armTrail(at, recipe)
  M.ClearLive()
  trailPaints = 0
  local clock = at
  local bag = {}
  _G.GetTime = function() return clock end
  _G.C_Timer = { After = function(_, fn) bag[#bag + 1] = fn end }
  _G.C_TradeSkillUI = {
    GetAllRecipeIDs = function() return { 1 } end,
    GetRecipeInfo = function() return { name = recipe } end,
    GetRecipeSchematic = function()
      return { reagentSlotSchematics = { { required = true, quantityRequired = 3, reagents = { { itemID = 2320, name = "Coarse Thread" } } } } }
    end,
    GetBaseProfessionInfo = function() return { parentProfessionID = 197, professionName = "Couture" } end,
  }
  M.ScanLive()
  clock = at + 0.05
  _G.GetTime = function() return clock end
  M.ScanLive()
  clock = at + 0.05 + 0.25
  _G.GetTime = function() return clock end
  bag[1]()
end
panelOpen = true
armTrail(100, "Visible Bolt")
check("visible trail repaints", trailPaints == 1)
local visibleBolt = M.Resolve("tailoring", 99999, "Visible Bolt", nil)
check("visible trail captured", visibleBolt and visibleBolt[1].count == 3)
panelOpen = false
armTrail(120, "Closed Bolt")
check("closed trail does not paint", trailPaints == 0)
local closedBolt = M.Resolve("tailoring", 99999, "Closed Bolt", nil)
check("closed trail still scanned", closedBolt and closedBolt[1].count == 3)
ns.ProfUI.PanelVisible = savedVisible
ns.ProfUI.QueueItemRepaint = savedQueue
_G.GetTime = nil
_G.C_Timer = nil

io.write("passed " .. passed .. " failed " .. failed .. "\n")
if failed > 0 then os.exit(1) end
