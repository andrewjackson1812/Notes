-- ForeverPriceNotes 0.15.0: PvP tab data and filters. Pure Lua 5.1 (no frames).
-- The load-on-demand addon is ForeverPriceNotes_PvPDB. PvP.Load never calls
-- LoadAddOn while IsInCombat is true (same rule as Quest_EnsureLoaded and BIS_Load).
-- A kit test injects a table with PvP.Adopt and never touches LoadAddOn.
local _, ns = ...
ns = ns or {}

local P = {}
ns.PvP = P

P.DB_ADDON = "ForeverPriceNotes_PvPDB"
P.VERSION = "0.15.0"

P.CLASSES = {
  { cls = "DRUID", label = "Druid" },
  { cls = "HUNTER", label = "Hunter" },
  { cls = "MAGE", label = "Mage" },
  { cls = "PALADIN", label = "Paladin" },
  { cls = "PRIEST", label = "Priest" },
  { cls = "ROGUE", label = "Rogue" },
  { cls = "SHAMAN", label = "Shaman" },
  { cls = "WARLOCK", label = "Warlock" },
  { cls = "WARRIOR", label = "Warrior" },
}

-- Armor a class may wear, including lighter types. Weapons are not filtered
-- by this list (a weapon row has no armor word).
P.ARMOR = {
  WARRIOR = { Cloth = true, Leather = true, Mail = true, Plate = true },
  PALADIN = { Cloth = true, Leather = true, Mail = true, Plate = true },
  HUNTER = { Cloth = true, Leather = true, Mail = true },
  SHAMAN = { Cloth = true, Leather = true, Mail = true },
  DRUID = { Cloth = true, Leather = true },
  ROGUE = { Cloth = true, Leather = true },
  MAGE = { Cloth = true },
  PRIEST = { Cloth = true },
  WARLOCK = { Cloth = true },
}

P.HEX = {
  wh = "1eff00",
  fbg = "ffd100",
  fdb = "4fb4ff",
  classic = "9d9d9d",
  gold = "ffd100",
  green = "1eff00",
  gray = "9d9d9d",
}

P.BG_NAME = {
  wsg = "Warsong Gulch",
  ab = "Arathi Basin",
  av = "Alterac Valley",
  di = "Darkspear Islands",
}

-- Every control in the toggle matrix. Missing keys pick up the default.
-- on/off values are booleans. faction, list, talView, gearSlot, gearSource
-- are strings. gearSearch is a string. gearUsable is a boolean.
P.TOGGLE_DEFAULTS = {
  tab = true,
  viewGear = true,
  viewBis = true,
  viewTalents = true,
  viewRanks = true,
  faction = nil, -- nil means the player's own faction, filled in at read time
  tierRare = true,
  tierEpic = true,
  tierR14 = true,
  bgWsg = true,
  bgAb = true,
  bgAv = true,
  bgDi = true,
  catWorld = true,
  catRankRewards = true,
  catConsumables = false,
  gearSlot = "all",
  gearSource = "all",
  gearSearch = "",
  gearUsable = false,
  list = "endgame",
  bisSource = true,
  bisCost = true,
  bisAlt = false,
  bisQuality = true,
  bisCompact = false,
  talView = "grid",
  talUnpicked = true,
  talCompare = false,
  talKeys = true,
  talNodes = false,
  talChanges = true,
  talNotes = true,
  talCompact = false,
  rankTitles = true,
  rankSeals = true,
  rankR14 = true,
  rankVendors = true,
  rankBoth = true,
}

-- Boolean and choice keys a Customize row can flip. Filters are persisted too.
P.TOGGLE_KEYS = {
  "tab", "viewGear", "viewBis", "viewTalents", "viewRanks",
  "faction", "tierRare", "tierEpic", "tierR14",
  "bgWsg", "bgAb", "bgAv", "bgDi",
  "catWorld", "catRankRewards", "catConsumables",
  "gearSlot", "gearSource", "gearSearch", "gearUsable",
  "list", "bisSource", "bisCost", "bisAlt", "bisQuality", "bisCompact",
  "talView", "talUnpicked", "talCompare", "talKeys", "talNodes", "talChanges", "talNotes", "talCompact",
  "rankTitles", "rankSeals", "rankR14", "rankVendors", "rankBoth",
}

P.VIEW_KEYS = { "viewGear", "viewBis", "viewTalents", "viewRanks" }

P.SLOTS = {
  "all", "Head", "Neck", "Shoulder", "Back", "Chest", "Wrist", "Hands", "Waist",
  "Legs", "Feet", "Finger", "Trinket", "Weapon", "Off Hand", "Ranged", "Other",
}
P.SOURCES = { "all", "honor", "rank", "rep", "other" }

local db, loadErr
local retryArmed = false

local function inCombat()
  return ns.IsInCombat and ns.IsInCombat() or false
end

local function plain(v)
  if v == nil then return nil end
  local sec = rawget(_G, "issecretvalue")
  if type(sec) == "function" then
    local ok, s = pcall(sec, v)
    if not ok or s == true then return nil end
  end
  return v
end

function P.IsLoaded() return db ~= nil end
function P.LoadError() return loadErr end
function P.DB() return db end

function P.Adopt(tbl)
  if type(tbl) ~= "table" or type(tbl.trees) ~= "table" or type(tbl.talents) ~= "table"
      or type(tbl.ranks) ~= "table" or tbl.version ~= P.VERSION then
    loadErr = "PvP data is damaged. Reinstall the ForeverPriceNotes_PvPDB folder."
    db = nil
    return false
  end
  db = tbl
  loadErr = nil
  return true
end

-- Fail closed. A table already in memory is used even during combat, because
-- that does not call LoadAddOn. Same shape as Quest_EnsureLoaded / BIS_Load.
function P.Load()
  if db then return true end
  if type(ForeverPriceNotes_PvPDB) == "table" then
    return P.Adopt(ForeverPriceNotes_PvPDB)
  end
  if inCombat() then
    loadErr = "PvP data loads out of combat."
    return false
  end
  local loaded, reason, pcallOk, pcallErr
  if ns.CallLoadAddOn then
    loaded, reason, pcallOk, pcallErr = ns.CallLoadAddOn(P.DB_ADDON)
  else
    loadErr = "PvP data could not be loaded (no LoadAddOn)."
    return false
  end
  if type(ForeverPriceNotes_PvPDB) == "table" then
    return P.Adopt(ForeverPriceNotes_PvPDB)
  end
  if not pcallOk then
    if pcallErr == "no LoadAddOn" then
      loadErr = "PvP data could not be loaded (no LoadAddOn)."
    else
      loadErr = "PvP data failed to load: " .. tostring(pcallErr)
    end
    return false
  end
  loadErr = ns.DataAddonFailMessage(P.DB_ADDON, loaded, reason,
    "PvP data is not installed. The ForeverPriceNotes_PvPDB folder is missing.", "PvP data")
  return false
end

-- One PLAYER_REGEN_ENABLED callback after a combat refusal.
function P.ArmCombatRetry(register, onReady)
  if retryArmed then return true end
  if db then return false end
  local err = loadErr or ""
  if type(err) ~= "string" or not err:find("out of combat", 1, true) then
    return false
  end
  if type(register) ~= "function" then return false end
  local function fire()
    if not retryArmed then return end
    retryArmed = false
    if onReady then onReady() end
  end
  local accepted = register("PLAYER_REGEN_ENABLED", fire)
  if accepted == false then return false end
  retryArmed = true
  return true
end

function P.RetryArmed() return retryArmed == true end

-- Test hook: drop a loaded table so a later Load has to call LoadAddOn again.
function P.Reset()
  db, loadErr = nil, nil
  retryArmed = false
end

-- SavedVariables. Missing keys become defaults. A saved false stays false.
-- Older saves with no pvpToggles table gain the defaults and nothing else moves.
function P.Normalize(root)
  if type(root) ~= "table" then return root end
  local t = root.pvpToggles
  if type(t) ~= "table" then
    t = {}
    root.pvpToggles = t
  end
  local d = P.TOGGLE_DEFAULTS
  for i = 1, #P.TOGGLE_KEYS do
    local k = P.TOGGLE_KEYS[i]
    if t[k] == nil and d[k] ~= nil then
      t[k] = d[k]
    end
  end
  if t.faction ~= "A" and t.faction ~= "H" and t.faction ~= "B" then
    t.faction = nil
  end
  if t.list ~= "endgame" and t.list ~= "prebis" then t.list = "endgame" end
  if t.talView ~= "grid" and t.talView ~= "list" then t.talView = "grid" end
  if type(t.gearSearch) ~= "string" then t.gearSearch = "" end
  if type(t.gearSlot) ~= "string" or t.gearSlot == "" then t.gearSlot = "all" end
  if type(t.gearSource) ~= "string" or t.gearSource == "" then t.gearSource = "all" end
  if t.gearUsable ~= true then t.gearUsable = false end
  return root
end

function P.Toggles(root)
  if type(root) ~= "table" then root = {} end
  P.Normalize(root)
  return root.pvpToggles
end

function P.Get(root, key)
  local t = P.Toggles(root)
  local v = t[key]
  if v == nil then return P.TOGGLE_DEFAULTS[key] end
  return v
end

function P.Set(root, key, value)
  local t = P.Toggles(root)
  if P.TOGGLE_DEFAULTS[key] == nil and key ~= "faction" then return false end
  t[key] = value
  P.Normalize(root)
  return true
end

function P.AnyView(root)
  local t = P.Toggles(root)
  for i = 1, #P.VIEW_KEYS do
    if t[P.VIEW_KEYS[i]] == true then return true end
  end
  return false
end

-- The tab button is shown only when the tab toggle is on and at least one
-- sub-view is on. Data is never deleted.
function P.TabVisible(root)
  local t = P.Toggles(root)
  if t.tab ~= true then return false end
  return P.AnyView(root)
end

function P.HiddenReason(root)
  local t = P.Toggles(root)
  if t.tab ~= true then
    return "The PvP tab is hidden. Turn it on in Settings, or type /pnotes pvp tab on."
  end
  if not P.AnyView(root) then
    return "The PvP tab is hidden because Gear, BiS, Talents, and Ranks are off. Turn one on in Settings, or type /pnotes pvp gear on."
  end
  return nil
end

function P.Faction(root, playerSide)
  local t = P.Toggles(root)
  if t.faction == "A" or t.faction == "H" or t.faction == "B" then return t.faction end
  if playerSide == "H" then return "H" end
  return "A"
end

function P.ClassIndex(cls)
  for i = 1, #P.CLASSES do
    if P.CLASSES[i].cls == cls then return i end
  end
  return nil
end

function P.ClassLabel(cls)
  local i = P.ClassIndex(cls)
  return i and P.CLASSES[i].label or "Unknown class"
end

-- Player's class first, then the rest in the usual order. Nothing is saved.
function P.ClassOrder(playerCls)
  local out = {}
  if P.ClassIndex(playerCls) then
    out[1] = playerCls
  end
  for i = 1, #P.CLASSES do
    local c = P.CLASSES[i].cls
    if c ~= playerCls then out[#out + 1] = c end
  end
  return out
end

function P.Specs(cls)
  local out = {}
  if not db or type(db.specs) ~= "table" then return out end
  for i = 1, #db.specs do
    local s = db.specs[i]
    if s.cls == cls then out[#out + 1] = s end
  end
  return out
end

function P.SpecKey(cls, index)
  local specs = P.Specs(cls)
  index = tonumber(index) or 1
  if index < 1 then index = 1 end
  if index > #specs then index = #specs end
  return specs[index] and specs[index].key or nil, index, #specs
end

-- How many rows fit in a viewport. At least one, even in a tiny window.
function P.VisibleRows(viewH, rowH)
  viewH = tonumber(viewH) or 0
  rowH = tonumber(rowH) or 34
  if rowH < 1 then rowH = 1 end
  local n = math.floor(viewH / rowH)
  if n < 1 then n = 1 end
  return n
end

-- Three trees side by side, sized so the row of trees is not wider than viewW.
function P.GridLayout(viewW)
  viewW = tonumber(viewW) or 400
  if viewW < 96 then viewW = 96 end
  local gap = 6
  local treeW = math.floor((viewW - gap * 2) / 3)
  if treeW < 64 then treeW = 64 end
  while treeW * 3 + gap * 2 > viewW and treeW > 48 do
    treeW = treeW - 1
  end
  local cellW = math.floor(treeW / 4)
  if cellW < 14 then cellW = 14 end
  local cellH = cellW
  if cellH > 44 then cellH = 44 end
  if cellH < 20 then cellH = 20 end
  local rowStep = cellH + 2
  local titleH = 14
  local height = titleH + 7 * rowStep + 2
  local width = treeW * 3 + gap * 2
  if width > viewW then width = viewW end
  return {
    treeW = treeW, cellW = cellW, cellH = cellH, rowStep = rowStep,
    gap = gap, titleH = titleH, height = height, width = width,
  }
end

-- Scroll range for a grid laid out at viewW, inside a viewport of viewH.
-- The max is the laid-out height minus the viewport, never the old fixed height.
function P.GridScrollRange(viewW, viewH)
  local plan = P.GridLayout(viewW)
  local _, maxOff = P.ClampScroll(0, plan.height, viewH)
  return maxOff, plan.height
end

-- Main-hand and two-hand weapons share Weapon. Shields and held-in-off-hand stay Off Hand.
function P.SlotKey(slot)
  if type(slot) ~= "string" then return "" end
  if slot == "Off Hand" or slot == "Held In Off-hand" or slot == "Shield" then
    return "Off Hand"
  end
  if slot == "Main Hand" or slot == "One-Hand" or slot == "Two-Hand"
    or slot:find("^Main Hand") or slot:find("^One%-Hand") or slot:find("^Two%-Hand") then
    return "Weapon"
  end
  return slot
end

-- True when enough time has passed to repaint after item data arrives.
-- The third value is how long to wait before a trailing repaint.
function P.ShouldRepaintItems(now, last, gap)
  now = tonumber(now) or 0
  last = tonumber(last) or -100000
  gap = tonumber(gap) or 0.1
  local wait = (last + gap) - now
  if wait > 0 then return false, last, wait end
  return true, now, 0
end

local function digitsToRanks(digs, count)
  local ranks = {}
  digs = digs or ""
  -- A short Wowhead string omits trailing zeros. The missing ranks are 0.
  for i = 1, count do
    local ch = digs:sub(i, i)
    ranks[i] = tonumber(ch) or 0
  end
  return ranks
end

-- Expand one build onto the three trees. Each cell is a real talent.
-- pts over max is rejected (returns nil). Sum is the three tree totals.
function P.Expand(cls, build)
  if not db or type(build) ~= "table" or type(build.digits) ~= "table" then return nil end
  local trees = db.trees and db.trees[cls]
  if type(trees) ~= "table" or #trees ~= 3 then return nil end
  local out = { trees = {}, totals = {}, sum = 0, label = build.label, note = build.note,
    keys = build.keys, warn = build.warn, full = build.full == true }
  for ti = 1, 3 do
    local src = trees[ti]
    local ranks = digitsToRanks(build.digits[ti], #src.nodes)
    local nodes = {}
    local total = 0
    for i = 1, #src.nodes do
      local n = src.nodes[i]
      local pts = ranks[i]
      if pts < 0 or pts > n.max then return nil end
      total = total + pts
      local state = "gray"
      if pts > 0 and pts < n.max then state = "green"
      elseif pts == n.max and pts > 0 then state = "gold" end
      local reqMet = true
      if n.req then
        local need = n.reqPts or 1
        reqMet = (ranks[n.req] or 0) >= need
      end
      nodes[i] = {
        name = n.name, row = n.row, col = n.col, max = n.max, icon = n.icon,
        desc = n.desc, pts = pts, state = state, req = n.req, reqPts = n.reqPts,
        reqMet = reqMet, index = i,
      }
    end
    out.trees[ti] = { name = src.name, nodes = nodes, total = total }
    out.totals[ti] = total
    out.sum = out.sum + total
  end
  return out
end

function P.Builds(cls, spec)
  if not db or not db.talents then return {} end
  local list = db.talents[cls .. ":" .. spec]
  if type(list) ~= "table" then return {} end
  return list
end

function P.Order(cls, spec)
  if not db or not db.orders then return nil end
  return db.orders[cls .. ":" .. spec]
end

function P.Change(name)
  if not db or not db.changes or type(name) ~= "string" then return nil end
  return db.changes[name]
end

-- Sum a digit string. Used by tests without expanding icons.
function P.SumDigits(digs)
  local n = 0
  digs = digs or ""
  for i = 1, #digs do
    n = n + (tonumber(digs:sub(i, i)) or 0)
  end
  return n
end

function P.RankRows()
  if not db or type(db.ranks) ~= "table" then return {} end
  local out = {}
  local cum = 0
  for i = 1, #db.ranks do
    local r = db.ranks[i]
    cum = cum + (tonumber(r.rp) or 0)
    out[i] = {
      rank = r.rank, a = r.a, h = r.h, rp = r.rp, cum = cum, reward = r.reward,
    }
  end
  return out
end

function P.PlayerSide()
  local fn = rawget(_G, "UnitFactionGroup")
  if type(fn) ~= "function" then return nil end
  local ok, side = pcall(fn, "player")
  side = ok and plain(side) or nil
  if side == "Horde" then return "H" end
  if side == "Alliance" then return "A" end
  return nil
end

function P.PlayerClass()
  local fn = rawget(_G, "UnitClass")
  if type(fn) ~= "function" then return nil end
  local ok, _, token = pcall(fn, "player")
  token = ok and plain(token) or nil
  if type(token) == "string" and P.ClassIndex(token) then return token end
  return nil
end

-- A nil API value is "empty". A secret, or a comparison that throws, is "secret".
-- The check itself stays inside pcall so a secret is never touched outside it.
local function valueKind(v)
  local ok, kind, out = pcall(function()
    if v == nil then return "empty", nil end
    local sec = rawget(_G, "issecretvalue")
    if type(sec) == "function" then
      local oks, s = pcall(sec, v)
      if not oks or s == true then return "secret", nil end
    end
    return "ok", v
  end)
  if not ok then return "secret", nil end
  return kind, out
end

-- Live talents for Compare. GetTalentInfo is not verified on Forever 16001.
-- A throw, a secret, or a non-string name stops the read. Returns name -> rank.
function P.ReadTalents()
  local fn = rawget(_G, "GetTalentInfo")
  if type(fn) ~= "function" then return nil, "Talent API is not available." end
  local mine = {}
  for tab = 1, 3 do
    for index = 1, 40 do
      local ok, name, _, _, _, rank = pcall(fn, tab, index)
      if not ok then return nil, "Talent read failed." end
      local nameKind, plainName = valueKind(name)
      if nameKind == "secret" then return nil, "Talent name was not readable." end
      if nameKind == "empty" or type(plainName) ~= "string" or plainName == "" then break end
      local rankKind, plainRank = valueKind(rank)
      if rankKind == "secret" then return nil, "Talent rank was not a number." end
      plainRank = tonumber(plainRank)
      if not plainRank then return nil, "Talent rank was not a number." end
      mine[plainName] = plainRank
    end
  end
  return mine
end

function P.Compare(expanded, mine)
  if type(expanded) ~= "table" or type(mine) ~= "table" then return nil end
  local same, fewer, more, missing = 0, 0, 0, 0
  for ti = 1, #expanded.trees do
    local nodes = expanded.trees[ti].nodes
    for i = 1, #nodes do
      local n = nodes[i]
      local have = mine[n.name]
      if have == nil then
        missing = missing + 1
        n.diff = "unread"
      elseif have == n.pts then
        same = same + 1
        n.diff = "same"
      elseif have < n.pts then
        fewer = fewer + 1
        n.diff = "fewer"
        n.have = have
      else
        more = more + 1
        n.diff = "more"
        n.have = have
      end
    end
  end
  return { same = same, fewer = fewer, more = more, missing = missing }
end

local function classMatches(itemCls, playerCls)
  if not itemCls or itemCls == "" or not playerCls then return true end
  local label = P.ClassLabel(playerCls)
  if itemCls:find(label, 1, true) then return true end
  -- "Classes: Mage" style. A list that names other classes and not ours fails.
  if itemCls:find(",", 1, true) or itemCls:find(" ", 1, true) then
    return itemCls:find(label, 1, true) ~= nil
  end
  return itemCls == label
end

local function armorMatches(armor, playerCls)
  if not armor or armor == "" or not playerCls then return true end
  local allow = P.ARMOR[playerCls]
  if not allow then return true end
  return allow[armor] == true
end

local function bgOn(t, bg)
  if bg == "wsg" then return t.bgWsg == true end
  if bg == "ab" then return t.bgAb == true end
  if bg == "av" then return t.bgAv == true end
  if bg == "di" then return t.bgDi == true end
  return true
end

local function sideOn(faction, side)
  if faction == "B" or not side or side == "B" then return true end
  return faction == side
end

-- One gear row the view can show. kind selects which toggle group it belongs to.
function P.GearPasses(row, t, faction, playerCls)
  if type(row) ~= "table" then return false end
  if not sideOn(faction, row.side) then return false end
  local kind = row.kind
  if kind == "blue" and t.tierRare ~= true then return false end
  if kind == "epic" and t.tierEpic ~= true then return false end
  if kind == "seal" and t.tierEpic ~= true then return false end
  if kind == "r14" and t.tierR14 ~= true then return false end
  if kind == "reward" and t.catRankRewards ~= true then return false end
  if kind == "consumable" and t.catConsumables ~= true then return false end
  if kind == "world" and t.catWorld ~= true then return false end
  if kind == "rep" and not bgOn(t, row.bg) then return false end
  if (kind == "blue" or kind == "r14cost") and row.bg and not bgOn(t, row.bg) then return false end
  if t.gearSlot and t.gearSlot ~= "all" and t.gearSlot ~= "" then
    if P.SlotKey(row.slot) ~= t.gearSlot then return false end
  end
  if t.gearSource and t.gearSource ~= "all" and t.gearSource ~= "" then
    if row.source ~= t.gearSource then return false end
  end
  if t.gearUsable == true and playerCls then
    if not armorMatches(row.armor, playerCls) then return false end
    if not classMatches(row.cls, playerCls) then return false end
  end
  local q = t.gearSearch
  if type(q) == "string" and not (ns.SearchIsEmpty and ns.SearchIsEmpty(q)) and q ~= "" then
    local hay = (row.name or "") .. " " .. (row.slot or "") .. " " .. (row.note or "")
    if ns.SearchFind then
      if not ns.SearchFind(hay, q) then return false end
    else
      local nq = ns.SearchQuery and ns.SearchQuery(q) or q:lower():gsub("^%s+", ""):gsub("%s+$", "")
      local nh = ns.SearchNorm and ns.SearchNorm(hay) or hay:lower()
      if nq ~= "" and not nh:find(nq, 1, true) then return false end
    end
  end
  return true
end

function P.Item(id)
  if not db or not db.items then return nil end
  return db.items[tonumber(id)]
end

-- List and grid scroll. The pooled list keeps visible row i at the top of the
-- viewport; the data row is i + offset. The talent grid scrolls by pixels.
P.LIST_VISIBLE = 18
P.GRID_H = 352

function P.ClampOffset(offset, total, visible)
  offset = tonumber(offset) or 0
  total = tonumber(total) or 0
  visible = tonumber(visible) or 0
  if visible < 0 then visible = 0 end
  local maxOff = total - visible
  if maxOff < 0 then maxOff = 0 end
  if offset < 0 then offset = 0 end
  if offset > maxOff then offset = maxOff end
  return offset, maxOff
end

function P.ListRowTop(index, rowH)
  index = tonumber(index) or 1
  rowH = tonumber(rowH) or 0
  return -((index - 1) * rowH)
end

function P.ListDataIndex(index, offset)
  return (tonumber(index) or 1) + (tonumber(offset) or 0)
end

function P.ClampScroll(offset, contentH, viewH)
  offset = tonumber(offset) or 0
  contentH = tonumber(contentH) or 0
  viewH = tonumber(viewH) or 0
  local maxOff = contentH - viewH
  if maxOff < 0 then maxOff = 0 end
  if offset < 0 then offset = 0 end
  if offset > maxOff then offset = maxOff end
  return offset, maxOff
end

-- Split a BiS source line into where it comes from and what it costs.
-- Rank, Honor, marks, and tickets are the cost. The rest is the source.
function P.BisLineText(source, showSource, showCost)
  source = type(source) == "string" and source or ""
  local cost, kept = {}, {}
  local function take(sentence)
    if sentence == nil or sentence == "" then return end
    local isCost = sentence:find("[Hh]onor") or sentence:find("[Mm]ark")
      or sentence:find("[Rr]ank") or sentence:find("[Tt]icket")
    if isCost then cost[#cost + 1] = sentence
    else kept[#kept + 1] = sentence end
  end
  local body = source:gsub("%s*%(([^)]*)%)", function(inner)
    take(inner)
    return ""
  end)
  for sentence in (body .. ". "):gmatch("(.-)%.%s+") do
    take(sentence)
  end
  local parts = {}
  if showSource then
    for i = 1, #kept do parts[#parts + 1] = kept[i] end
  end
  if showCost then
    for i = 1, #cost do parts[#parts + 1] = cost[i] end
  end
  return table.concat(parts, ". ")
end

local GEAR_KIND_ORDER = {
  blue = 1, seal = 2, epic = 3, r14cost = 4, r14 = 5,
  reward = 6, consumable = 7, rep = 8, world = 9,
}

function P.GearSort(rows)
  table.sort(rows, function(a, b)
    local ka = GEAR_KIND_ORDER[a.kind] or 50
    local kb = GEAR_KIND_ORDER[b.kind] or 50
    if ka ~= kb then return ka < kb end
    local ra, rb = tonumber(a.rank) or 0, tonumber(b.rank) or 0
    if ra ~= rb then return ra < rb end
    local ha, hb = tonumber(a.honor) or 0, tonumber(b.honor) or 0
    if ha ~= hb then return ha < hb end
    local ia, ib = tonumber(a.id) or 0, tonumber(b.id) or 0
    if ia ~= ib then return ia < ib end
    local na, nb = a.name or "", b.name or ""
    if na ~= nb then return na < nb end
    return (a.slot or "") < (b.slot or "")
  end)
  return rows
end

-- Built-in cost and vendor rows, plus every verified item in db.items.
function P.GearRows(root, playerSide, playerCls)
  if not db then return {} end
  local t = P.Toggles(root)
  local faction = P.Faction(root, playerSide)
  local rows = {}
  local function add(row)
    if P.GearPasses(row, t, faction, playerCls) then
      rows[#rows + 1] = row
    end
  end
  local marks = {
    wsg = "Warsong Gulch Mark of Honor",
    ab = "Arathi Basin Mark of Honor",
    av = "Alterac Valley Mark of Honor",
    di = "Darkspear Islands Mark of Honor",
  }
  for i = 1, #(db.blue or {}) do
    local b = db.blue[i]
    add({
      kind = "blue", source = "honor", slot = b.slot, bg = b.bg, side = "B",
      name = "Blue Premier " .. b.slot,
      note = string.format("%d Honor + %d %s. Item level %d, requires level %d, no rank.",
        b.honor, b.marks, marks[b.bg] or "Marks", b.ilvl or 60, b.level or 55),
      honor = b.honor, marks = b.marks, src = "wh",
    })
  end
  for i = 1, #(db.seals or {}) do
    local s = db.seals[i]
    add({
      kind = "seal", source = "rank", slot = s.slot, side = "B",
      name = "Premier Emboldened " .. s.slot .. " Seal",
      id = s.id, rank = s.rank,
      note = string.format("Rank %d, %d Honor, item level %d.", s.rank, s.honor, s.ilvl or 65),
      honor = s.honor, src = "wh",
    })
  end
  for i = 1, #(db.rank14 or {}) do
    local r = db.rank14[i]
    add({
      kind = "r14cost", source = "rank", slot = "Weapon", bg = r.bg, side = "B",
      name = "Rank 14 " .. r.kind,
      note = string.format("%d Honor + %d %s. Requires rank 14.", r.honor, r.marks, marks[r.bg] or "Marks"),
      honor = r.honor, marks = r.marks, src = "wh",
    })
  end
  local rankRows = P.RankRows()
  for i = 1, #rankRows do
    local r = rankRows[i]
    local kind = "reward"
    if r.rank == 5 or r.rank == 7 then kind = "consumable" end
    add({
      kind = kind, source = "rank", slot = "Other", side = "B", rank = r.rank,
      name = string.format("Rank %d reward", r.rank),
      note = string.format("%s / %s. %s. %d Rank Points (%d total).", r.a, r.h, r.reward, r.rp, r.cum),
      src = "wh",
    })
  end
  if db.items then
    for id, item in pairs(db.items) do
      local kind = item.tier
      if kind == "rare" then kind = "blue"
      elseif kind == "epic" then kind = "epic"
      elseif kind == "seal" then kind = "seal"
      elseif kind == "r14" then kind = "r14"
      elseif kind == "reward" then kind = "reward"
      else kind = "blue" end
      -- Seals are already listed from db.seals with the verified rank cost.
      if item.tier ~= "seal" then
        add({
          kind = kind, source = item.source or "honor", slot = item.slot, side = item.side,
          name = item.name, id = id, armor = item.armor, cls = item.cls,
          rank = item.rank, ilvl = item.ilvl, src = item.src or "wh",
          note = item.cls ~= "" and item.cls or nil,
        })
      end
    end
  end
  for i = 1, #(db.extra or {}) do
    add(db.extra[i])
  end
  return P.GearSort(rows)
end

function P.BisRows(cls, spec, which)
  if not db or type(db.bis) ~= "table" then return {} end
  local block = db.bis[cls .. ":" .. spec]
  if type(block) ~= "table" then return {} end
  if which == "prebis" then return block.prebis or {} end
  return block.endgame or {}
end

-- Group label for the gear view, stable order.
function P.GearGroup(kind)
  if kind == "blue" then return "Blue Premier set" end
  if kind == "seal" then return "Emboldened Seals" end
  if kind == "epic" then return "Epic Premier armor" end
  if kind == "r14" or kind == "r14cost" then return "Rank 14 weapons" end
  if kind == "reward" then return "Rank rewards" end
  if kind == "consumable" then return "Consumables" end
  if kind == "rep" then return "Battleground reputation" end
  if kind == "world" then return "World PvP and other" end
  return "Other"
end

return P
