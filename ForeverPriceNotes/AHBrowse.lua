-- 0.3.37: AH tab in the style of WoW Forever's Auction House Browse page.
-- Pure logic (no frames): the category tree, the filters, sorting and the
-- layout plan. The tree mirrors Blizzard_AuctionHouseUI/Camelot/
-- Blizzard_AuctionData.lua (Forever 1.60.1); class/subclass/slot numbers are
-- Enum.ItemClass / Enum.Item*Subclass / Enum.InventoryType from
-- Blizzard_APIDocumentationGenerated/ItemConstantsDocumentation.lua.
-- Names come from the game at run time (GlobalStrings, C_Item.GetItemSubClassInfo,
-- C_Item.GetItemInventorySlotInfo) with English fallbacks; never a number.
local _, ns = ...

local B = {}
ns.AH_B = B

B.CLASS = { Consumable = 0, Container = 1, Weapon = 2, Gem = 3, Armor = 4, Reagent = 5, Projectile = 6,
  Tradegoods = 7, Recipe = 9, Quiver = 11, Questitem = 12, Key = 13, Miscellaneous = 15, Glyph = 16 }
local C_ = B.CLASS
local W = { Axe1H = 0, Axe2H = 1, Bows = 2, Guns = 3, Mace1H = 4, Mace2H = 5, Polearm = 6, Sword1H = 7,
  Sword2H = 8, Staff = 10, Unarmed = 13, Generic = 14, Dagger = 15, Thrown = 16, Crossbow = 18, Wand = 19, Fishingpole = 20 }
local AR = { Generic = 0, Cloth = 1, Leather = 2, Mail = 3, Plate = 4, Shield = 6, Libram = 7, Idol = 8, Totem = 9 }
local INV = { Head = 1, Neck = 2, Shoulder = 3, Body = 4, Chest = 5, Waist = 6, Legs = 7, Feet = 8, Wrist = 9,
  Hand = 10, Finger = 11, Trinket = 12, Cloak = 16, Robe = 20, Holdable = 23, Relic = 28 }
B.INV = INV

-- itemEquipLoc (GetItemInfoInstant 4th return) -> Enum.InventoryType.
B.EQUIP_LOC = {
  INVTYPE_HEAD = 1, INVTYPE_NECK = 2, INVTYPE_SHOULDER = 3, INVTYPE_BODY = 4, INVTYPE_CHEST = 5,
  INVTYPE_WAIST = 6, INVTYPE_LEGS = 7, INVTYPE_FEET = 8, INVTYPE_WRIST = 9, INVTYPE_HAND = 10,
  INVTYPE_FINGER = 11, INVTYPE_TRINKET = 12, INVTYPE_WEAPON = 13, INVTYPE_SHIELD = 14, INVTYPE_RANGED = 15,
  INVTYPE_CLOAK = 16, INVTYPE_2HWEAPON = 17, INVTYPE_BAG = 18, INVTYPE_TABARD = 19, INVTYPE_ROBE = 20,
  INVTYPE_WEAPONMAINHAND = 21, INVTYPE_WEAPONOFFHAND = 22, INVTYPE_HOLDABLE = 23, INVTYPE_AMMO = 24,
  INVTYPE_THROWN = 25, INVTYPE_RANGEDRIGHT = 26, INVTYPE_QUIVER = 27, INVTYPE_RELIC = 28,
}

-- English fallbacks (enUS client strings) when the game API is missing.
B.WOW_TOKEN_CLASS = 18 -- Enum.ItemClass.WoWToken (ITEM_CLASS_WOW_TOKEN)
B.CAT_FALLBACK = {
  AUCTION_CATEGORY_WEAPONS = "Weapons", AUCTION_CATEGORY_ARMOR = "Armor", AUCTION_CATEGORY_CONTAINERS = "Containers",
  AUCTION_CATEGORY_CONSUMABLES = "Consumables", AUCTION_CATEGORY_TRADE_GOODS = "Trade Goods",
  AUCTION_CATEGORY_PROJECTILE = "Projectile", AUCTION_CATEGORY_RECIPES = "Recipes",
  AUCTION_CATEGORY_QUEST_ITEMS = "Quest Items", AUCTION_CATEGORY_MISCELLANEOUS = "Miscellaneous",
  TOKEN_FILTER_LABEL = "WoW Token",
  AUCTION_SUBCATEGORY_ONE_HANDED = "One-Handed", AUCTION_SUBCATEGORY_TWO_HANDED = "Two-Handed",
  AUCTION_SUBCATEGORY_RANGED = "Ranged", AUCTION_SUBCATEGORY_MISCELLANEOUS = "Miscellaneous",
  AUCTION_SUBCATEGORY_OTHER = "Other", AUCTION_SUBCATEGORY_RELIC = "Relic", AUCTION_SUBCATEGORY_CLOAK = "Cloak",
  AUCTION_SUBCATEGORY_STANDARD_CONTAINER = "Bags", AUCTION_SUBCATEGORY_AMMO_CONTAINER = "Ammo Pouches",
  AUCTION_SUBCATEGORY_REAGENT_CONTAINER = "Profession Bags", AUCTION_SUBCATEGORY_ITEM_ENHANCEMENT = "Item Enhancement",
}
B.CLASS_FALLBACK = { [0] = "Consumable", [1] = "Container", [2] = "Weapon", [3] = "Gem", [4] = "Armor",
  [5] = "Reagent", [6] = "Projectile", [7] = "Trade Goods", [9] = "Recipe", [11] = "Quiver", [12] = "Quest",
  [13] = "Key", [15] = "Miscellaneous", [16] = "Glyph" }
B.SUB_FALLBACK = {
  [2] = { [0] = "One-Handed Axes", [1] = "Two-Handed Axes", [2] = "Bows", [3] = "Guns", [4] = "One-Handed Maces",
    [5] = "Two-Handed Maces", [6] = "Polearms", [7] = "One-Handed Swords", [8] = "Two-Handed Swords", [10] = "Staves",
    [13] = "Fist Weapons", [14] = "Miscellaneous", [15] = "Daggers", [16] = "Thrown", [18] = "Crossbows",
    [19] = "Wands", [20] = "Fishing Poles" },
  [4] = { [0] = "Miscellaneous", [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shields",
    [7] = "Librams", [8] = "Idols", [9] = "Totems" },
  [1] = { [0] = "Bag", [1] = "Soul Bag", [2] = "Herb Bag", [3] = "Enchanting Bag", [4] = "Engineering Bag",
    [5] = "Gem Bag", [6] = "Mining Bag", [7] = "Leatherworking Bag", [9] = "Tackle Box", [10] = "Cooking Bag",
    [11] = "Reagent Bag" },
  [11] = { [2] = "Quiver", [3] = "Ammo Pouch" },
  [0] = { [0] = "Consumable", [1] = "Potion", [2] = "Elixir", [3] = "Flask", [4] = "Scroll", [5] = "Food & Drink",
    [6] = "Item Enhancement", [7] = "Bandage", [8] = "Other", [15] = "Item Enhancement (Temporary)" },
  [7] = { [0] = "Trade Goods", [1] = "Parts", [2] = "Explosives", [3] = "Devices", [4] = "Jewelcrafting",
    [5] = "Cloth", [6] = "Leather", [7] = "Metal & Stone", [8] = "Meat", [9] = "Herb", [10] = "Elemental",
    [11] = "Other", [12] = "Enchanting", [13] = "Materials" },
  [6] = { [2] = "Arrow", [3] = "Bullet" },
  [9] = { [0] = "Book", [1] = "Leatherworking", [2] = "Tailoring", [3] = "Engineering", [4] = "Blacksmithing",
    [5] = "Cooking", [6] = "Alchemy", [7] = "First Aid", [8] = "Enchanting", [9] = "Fishing", [10] = "Jewelcrafting" },
  [15] = { [0] = "Junk", [1] = "Reagent", [2] = "Companion Pets", [3] = "Holiday", [4] = "Other", [5] = "Mount" },
}
-- Subclass lists used when C_AuctionHouse.GetAuctionItemSubClasses is missing.
B.SUBLIST_FALLBACK = { [0] = { 0, 1, 2, 3, 4, 5, 6, 7, 8 }, [7] = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13 },
  [6] = { 2, 3 }, [9] = { 0, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10 }, [15] = { 0, 1, 2, 3, 4, 5 } }
B.SLOT_FALLBACK = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [4] = "Shirt", [5] = "Chest", [6] = "Waist",
  [7] = "Legs", [8] = "Feet", [9] = "Wrist", [10] = "Hands", [11] = "Finger", [12] = "Trinket", [16] = "Back",
  [20] = "Chest", [23] = "Held In Off-hand", [28] = "Relic" }
B.QUALITY_NAMES = { [0] = "Poor", [1] = "Common", [2] = "Uncommon", [3] = "Rare", [4] = "Epic", [5] = "Legendary" }

local function node(label, key)
  return { label = label, key = key, filters = {}, children = {} }
end
local function addFilter(n, c, s, inv) n.filters[#n.filters + 1] = { c = c, s = s, inv = inv } end
local function child(parent, label, key)
  local n = node(label, parent.key .. "/" .. key)
  n.parent = parent
  parent.children[#parent.children + 1] = n
  return n
end

-- env: cat(globalName) -> string, sub(c, s) -> string or nil, slot(inv) -> string or nil,
-- subclasses(c) -> list or nil, seen[c] = { [s] = sampleSubTypeName } (only a name source).
function B.BuildTree(env)
  env = env or {}
  local function cat(gname) return (env.cat and env.cat(gname)) or B.CAT_FALLBACK[gname] or gname end
  local function sub(c, s)
    local n = env.sub and env.sub(c, s)
    if type(n) == "string" and n ~= "" then return n end
    local seen = env.seen and env.seen[c] and env.seen[c][s]
    if type(seen) == "string" and seen ~= "" then return seen end
    return (B.SUB_FALLBACK[c] and B.SUB_FALLBACK[c][s]) or nil
  end
  local function slot(inv)
    local n = env.slot and env.slot(inv)
    if type(n) == "string" and n ~= "" then return n end
    return B.SLOT_FALLBACK[inv]
  end
  local function subList(c)
    local list = env.subclasses and env.subclasses(c)
    local out, have = {}, {}
    if type(list) == "table" and #list > 0 then
      for _, s in ipairs(list) do if not have[s] then have[s] = true; out[#out + 1] = s end end
    else
      for _, s in ipairs(B.SUBLIST_FALLBACK[c] or {}) do have[s] = true; out[#out + 1] = s end
    end
    return out
  end
  local roots = {}
  local function root(gname, key)
    local n = node(cat(gname), key)
    roots[#roots + 1] = n
    return n
  end
  local function subAndFilter(parent, c, s, inv, label)
    local name = label or (inv and slot(inv)) or sub(c, s)
    if not name then return nil end
    local n = child(parent, name, inv and ("i" .. inv) or ("s" .. s))
    addFilter(n, c, s, inv)
    return n
  end

  do -- Weapons
    local wp = root("AUCTION_CATEGORY_WEAPONS", "weapons")
    local one = child(wp, cat("AUCTION_SUBCATEGORY_ONE_HANDED"), "1h")
    for _, s in ipairs({ W.Axe1H, W.Mace1H, W.Sword1H, W.Dagger, W.Unarmed, W.Wand }) do subAndFilter(one, C_.Weapon, s) end
    local two = child(wp, cat("AUCTION_SUBCATEGORY_TWO_HANDED"), "2h")
    for _, s in ipairs({ W.Axe2H, W.Mace2H, W.Sword2H, W.Polearm, W.Staff }) do subAndFilter(two, C_.Weapon, s) end
    local rg = child(wp, cat("AUCTION_SUBCATEGORY_RANGED"), "ranged")
    for _, s in ipairs({ W.Bows, W.Crossbow, W.Guns, W.Thrown }) do subAndFilter(rg, C_.Weapon, s) end
    local misc = child(wp, cat("AUCTION_SUBCATEGORY_MISCELLANEOUS"), "misc")
    subAndFilter(misc, C_.Weapon, W.Fishingpole)
    local other = child(misc, cat("AUCTION_SUBCATEGORY_OTHER"), "other")
    addFilter(other, C_.Weapon, W.Generic)
  end
  do -- Armor
    local slots = { INV.Head, INV.Shoulder, INV.Chest, INV.Waist, INV.Legs, INV.Feet, INV.Wrist, INV.Hand, INV.Relic }
    local ar = root("AUCTION_CATEGORY_ARMOR", "armor")
    for _, s in ipairs({ AR.Plate, AR.Mail, AR.Leather, AR.Cloth }) do
      local t = subAndFilter(ar, C_.Armor, s)
      if t then
        for _, inv in ipairs(slots) do
          local sl = subAndFilter(t, C_.Armor, s, inv)
          if sl and inv == INV.Chest then addFilter(sl, C_.Armor, s, INV.Robe) end
        end
      end
    end
    local relic = child(ar, cat("AUCTION_SUBCATEGORY_RELIC"), "relic")
    for _, s in ipairs({ AR.Idol, AR.Libram, AR.Totem }) do subAndFilter(relic, C_.Armor, s) end
    local misc = child(ar, sub(C_.Armor, AR.Generic) or "Miscellaneous", "misc")
    subAndFilter(misc, C_.Armor, AR.Generic, INV.Neck)
    subAndFilter(misc, C_.Armor, AR.Cloth, INV.Cloak, cat("AUCTION_SUBCATEGORY_CLOAK"))
    subAndFilter(misc, C_.Armor, AR.Generic, INV.Finger)
    subAndFilter(misc, C_.Armor, AR.Generic, INV.Trinket)
    subAndFilter(misc, C_.Armor, AR.Generic, INV.Holdable)
    subAndFilter(misc, C_.Armor, AR.Shield)
    subAndFilter(misc, C_.Armor, AR.Generic, INV.Body)
  end
  do -- Containers
    local co = root("AUCTION_CATEGORY_CONTAINERS", "containers")
    local std = child(co, cat("AUCTION_SUBCATEGORY_STANDARD_CONTAINER"), "std")
    for _, s in ipairs({ 0, 1 }) do subAndFilter(std, C_.Container, s) end
    local ammo = child(co, cat("AUCTION_SUBCATEGORY_AMMO_CONTAINER"), "ammo")
    for _, s in ipairs({ 2, 3 }) do subAndFilter(ammo, C_.Quiver, s) end
    local rea = child(co, cat("AUCTION_SUBCATEGORY_REAGENT_CONTAINER"), "reagent")
    for _, s in ipairs({ 2, 3, 4, 6, 7, 9, 10, 11 }) do subAndFilter(rea, C_.Container, s) end
  end
  do -- Consumables (Item Enhancement grouped after Bandage, as in Forever)
    local cs = root("AUCTION_CATEGORY_CONSUMABLES", "consumables")
    local list = subList(C_.Consumable)
    local hasEnh = false
    for _, s in ipairs(list) do if s == 6 or s == 15 then hasEnh = true end end
    local enhDone = false
    local function enh()
      if enhDone or not hasEnh then return end
      enhDone = true
      local e = child(cs, cat("AUCTION_SUBCATEGORY_ITEM_ENHANCEMENT"), "enh")
      for _, s in ipairs(list) do if s == 6 or s == 15 then subAndFilter(e, C_.Consumable, s) end end
    end
    for _, s in ipairs(list) do
      if s ~= 6 and s ~= 15 then subAndFilter(cs, C_.Consumable, s) end
      if s == 7 then enh() end
    end
    enh()
  end
  do -- Trade Goods, Projectile
    local tg = root("AUCTION_CATEGORY_TRADE_GOODS", "tradegoods")
    for _, s in ipairs(subList(C_.Tradegoods)) do subAndFilter(tg, C_.Tradegoods, s) end
    local pr = root("AUCTION_CATEGORY_PROJECTILE", "projectile")
    for _, s in ipairs(subList(C_.Projectile)) do subAndFilter(pr, C_.Projectile, s) end
  end
  do -- Recipes: professions by name, Book last
    local rc = root("AUCTION_CATEGORY_RECIPES", "recipes")
    for _, s in ipairs(subList(C_.Recipe)) do subAndFilter(rc, C_.Recipe, s) end
    table.sort(rc.children, function(a, b)
      local ab, bb = a.key == "recipes/s0", b.key == "recipes/s0"
      if ab ~= bb then return bb end
      return a.label < b.label
    end)
  end
  do
    local q = root("AUCTION_CATEGORY_QUEST_ITEMS", "quest")
    addFilter(q, C_.Questitem)
    local m = root("AUCTION_CATEGORY_MISCELLANEOUS", "misc")
    addFilter(m, C_.Miscellaneous)
    for _, s in ipairs(subList(C_.Miscellaneous)) do subAndFilter(m, C_.Miscellaneous, s) end
  end
  do -- WoW Token (last, as in Forever; its class is ITEM_CLASS_WOW_TOKEN)
    local t = root("TOKEN_FILTER_LABEL", "token")
    addFilter(t, B.WOW_TOKEN_CLASS)
  end
  -- Nothing else: the same categories as Forever's own Auction House. Items in
  -- other classes (none sell there) are still found by a name search.
  -- Index and the union of filters per node (a parent matches what any child matches).
  local index = {}
  local function walk(n, depth)
    n.depth = depth
    index[n.key] = n
    local all = {}
    for _, f in ipairs(n.filters) do all[#all + 1] = f end
    for _, ch in ipairs(n.children) do
      walk(ch, depth + 1)
      for _, f in ipairs(ch.all) do all[#all + 1] = f end
    end
    n.all = all
  end
  for _, r in ipairs(roots) do walk(r, 0) end
  return { roots = roots, index = index }
end

-- Does an item (class c, subclass s, inventory type inv) belong to node n?
function B.NodeMatches(n, c, s, inv)
  if not n then return true end
  if c == nil then return false end
  for _, f in ipairs(n.all) do
    if f.c == c and (f.s == nil or f.s == s) and (f.inv == nil or f.inv == inv) then return true end
  end
  return false
end

-- Rows shown in the tree: every root; the children of the selected node and
-- of each of its ancestors (like the Forever AH list).
function B.VisibleTree(tree, selectedKey)
  local open = {}
  local n = selectedKey and tree.index[selectedKey]
  while n do open[n.key] = true; n = n.parent end
  local out = {}
  local function add(x)
    out[#out + 1] = x
    if open[x.key] then for _, ch in ipairs(x.children) do add(ch) end end
  end
  for _, r in ipairs(tree.roots) do add(r) end
  return out
end

-- Click on a tree row: select it; clicking the selected row again closes it
-- (selects its parent, or nothing for a top category).
function B.TreeClick(tree, selectedKey, key)
  if key == selectedKey then
    local n = tree.index[key]
    return n and n.parent and n.parent.key or nil
  end
  return key
end

-- Search text: words that must all be in the name (any case). "Exact name"
-- in double quotes matches the whole name only, like the Forever AH.
function B.ParseQuery(q, words)
  q = type(q) == "string" and q or ""
  local exact = q:match('^%s*"(.-)"%s*$')
  if exact then return { exact = exact:lower() } end
  return { words = words or {} }
end

local browseFoldCache = {}
local function browseFold(low)
  if type(low) ~= "string" then return "" end
  local f = browseFoldCache[low]
  if f then return f end
  f = ns.SearchNorm and ns.SearchNorm(low) or low
  browseFoldCache[low] = f
  return f
end

function B.NameMatches(pq, low)
  if pq.exact then
    -- Exact: both sides get the same normalization, so "The ..." names still match.
    local exact = browseFold(pq.exact)
    local name = browseFold(low)
    if name == exact then return true end
    return name:gsub(" ", "") == exact:gsub(" ", "")
  end
  local name = browseFold(low)
  for _, w in ipairs(pq.words) do
    local word = ns.SearchQuery and ns.SearchQuery(w) or w
    local hit = ns.SearchFindNorm and ns.SearchFindNorm(name, word) or name:find(word, 1, true)
    if word ~= "" and not hit then return false end
  end
  return true
end

-- 0.19.3: Min/Max filter accepts character levels and profession skill (0..300).
B.LEVEL_FILTER_MAX = 300
function B.ClampFilterLevel(v)
  local n = tonumber(v) or 0
  n = math.floor(n)
  if n < 0 then return 0 end
  if n > B.LEVEL_FILTER_MAX then return B.LEVEL_FILTER_MAX end
  return n
end

-- f: minLevel, maxLevel (0 = none), usable (bool), q = { [0..5] = bool } (all true = any).
-- info: lvl (displayed Level or Skill, or nil while loading), q (quality or nil), usable (bool or nil).
-- Returns pass, unknown (true when it can only be decided after the item loads).
function B.FilterPasses(f, info)
  local minL, maxL = tonumber(f.minLevel) or 0, tonumber(f.maxLevel) or 0
  if minL > 0 or maxL > 0 then
    if info.lvl == nil then return false, true end
    if minL > 0 and info.lvl < minL then return false end
    if maxL > 0 and info.lvl > maxL then return false end
  end
  local anyOff = false
  for qi = 0, 5 do if f.q and f.q[qi] == false then anyOff = true end end
  if anyOff then
    if info.q == nil then return false, true end
    if f.q[info.q] == false then return false end
  end
  if f.usable then
    if info.usable == nil then return false, true end
    if not info.usable then return false end
  end
  return true
end

function B.DefaultFilters()
  return { minLevel = 0, maxLevel = 0, usable = false, q = { [0] = true, true, true, true, true, true } }
end

function B.FiltersAreDefault(f)
  if (tonumber(f.minLevel) or 0) ~= 0 or (tonumber(f.maxLevel) or 0) ~= 0 or f.usable then return false end
  for qi = 0, 5 do if f.q and f.q[qi] == false then return false end end
  return true
end

-- Sort like the Browse columns: name, level, qty, price (unit), house.
B.SORT_KEYS = { name = true, level = true, qty = true, price = true, house = true }
function B.Sort(list, key, desc)
  if not B.SORT_KEYS[key] then key = "price" end
  local function cmp(a, b)
    local va, vb
    if key == "name" then va, vb = a.low, b.low
    elseif key == "level" then va, vb = a.lvl or -1, b.lvl or -1
    elseif key == "qty" then va, vb = a.qty, b.qty
    elseif key == "house" then va, vb = a.house, b.house
    else va, vb = a.min, b.min end
    if va ~= vb then
      if desc then return va > vb end
      return va < vb
    end
    if a.min ~= b.min then return a.min < b.min end
    if a.low ~= b.low then return a.low < b.low end
    if a.house ~= b.house then return a.house < b.house end
    return a.id < b.id
  end
  table.sort(list, cmp)
  return list
end

-- 0.19.3: Level / Skill detail column, matching Forever 1.60.1 Camelot AH
-- (Blizzard_AuctionHouseUI/Camelot/Blizzard_AuctionData.lua). Recipes and
-- recipe subcategories use "Skill"; Weapons, Armor, Consumables and All use
-- "Level". Displayed values: gear/consumables use minLevel; recipes use the
-- required profession skill, falling back to minLevel (class books).
B.TOOLTIP_LINE_USAGE_REQUIREMENT = 43
B.TOOLTIP_REQ_SKILL = 2
B.TOOLTIP_REQ_LEVEL = 5

local function isSecret(v)
  if issecretvalue and issecretvalue(v) then return true end
  return false
end

function B.Plain(v)
  if isSecret(v) then return nil end
  return v
end

function B.IsRecipeCategory(catKey)
  if type(catKey) ~= "string" then return false end
  return catKey == "recipes" or catKey:sub(1, 8) == "recipes/"
end

function B.DetailHeader(catKey)
  if B.IsRecipeCategory(catKey) then
    local g = B.Plain(_G and _G.AUCTION_HOUSE_BROWSE_HEADER_RECIPE_SKILL)
    if type(g) == "string" and g ~= "" then return g end
    return "Skill"
  end
  local g = B.Plain(_G and _G.AUCTION_HOUSE_BROWSE_HEADER_REQUIRED_LEVEL)
  if type(g) == "string" and g ~= "" then return g end
  return "Level"
end

function B.DetailHeaderTip(catKey)
  if B.IsRecipeCategory(catKey) then
    return "Sort by required profession skill (loads from the game a few items at a time)."
  end
  return "Sort by required level (loads from the game a few items at a time)."
end

local function enumNum(group, name, fallback)
  local e = Enum and Enum[group]
  if type(e) ~= "table" then return fallback end
  local v = B.Plain(e[name])
  if type(v) == "number" then return v end
  return fallback
end

local function skillFromText(text)
  text = B.Plain(text)
  if type(text) ~= "string" or text == "" then return nil end
  -- "Requires Level 40" has no parentheses, so it is never a skill.
  if text:find("Requires Level", 1, true) then return nil end
  local n = text:match("Requires%s+.-%((%d+)%)")
  n = tonumber(n)
  if n and n > 0 then return n end
  return nil
end

-- Rank only. field "type" is the line type (43), not the profession rank.
local RANK_ARG_FIELDS = { requirement = true, skillLevel = true, rank = true }
local function skillFromArgs(args)
  args = B.Plain(args)
  if type(args) ~= "table" then return nil end
  for i = 1, #args do
    local a = B.Plain(args[i])
    if type(a) == "table" then
      local field = B.Plain(a.field)
      if type(field) == "string" and RANK_ARG_FIELDS[field] then
        local n = tonumber(B.Plain(a.intVal) or B.Plain(a.intValue))
        if n and n > 0 then return n end
      end
    end
  end
  return nil
end

-- Locale-free number in parentheses. Used only on a line already known to be Skill.
local function parenRank(text)
  text = B.Plain(text)
  if type(text) ~= "string" or text == "" then return nil end
  local n = tonumber(text:match("%((%d+)%)"))
  if n and n > 0 then return n end
  return nil
end

local function lineReqType(line)
  -- Forever 1.60.1 Blizzard UI reads lineData.requirementType on UsageRequirement lines
  -- (Blizzard_PerksProgramElements.lua). Keep the older field names as fallbacks.
  local t = B.Plain(line.requirementType)
  if type(t) == "number" then return t end
  t = B.Plain(line.usageRequirementType)
  if type(t) == "number" then return t end
  local ur = B.Plain(line.usageRequirement)
  if type(ur) == "table" then
    t = B.Plain(ur.type)
    if type(t) == "number" then return t end
  end
  return nil
end

local function skillFromStructured(line)
  -- Forever can put the profession skill-line id in line.requirement (197 for
  -- Tailoring) while the rank is the number in parentheses (225).
  local fromText = parenRank(line.leftText)
  if fromText then return fromText end
  local n = tonumber(B.Plain(line.requirement))
  if n and n > 0 then return n end
  local ur = B.Plain(line.usageRequirement)
  if type(ur) == "table" then
    n = tonumber(B.Plain(ur.requirement))
    if n and n > 0 then return n end
  end
  return skillFromArgs(line.args)
end

-- Pure: skill number from C_TooltipInfo.GetItemByID data, or nil.
function B.ExtractRecipeSkill(data)
  local ok, skill = pcall(function()
    data = B.Plain(data)
    if type(data) ~= "table" then return nil end
    local lines = B.Plain(data.lines)
    if type(lines) ~= "table" then return nil end
    local usageType = enumNum("TooltipDataLineType", "UsageRequirement", B.TOOLTIP_LINE_USAGE_REQUIREMENT)
    local skillType = enumNum("TooltipDataUsageRequirementType", "Skill", B.TOOLTIP_REQ_SKILL)
    local levelType = enumNum("TooltipDataUsageRequirementType", "Level", B.TOOLTIP_REQ_LEVEL)
    local textSkill
    for i = 1, #lines do
      local line = B.Plain(lines[i])
      if type(line) == "table" then
        local lt = B.Plain(line.type)
        local reqType = lineReqType(line)
        if lt == usageType and reqType == skillType then
          local n = skillFromStructured(line)
          if n then return n end
        end
        if reqType ~= levelType and reqType ~= B.TOOLTIP_REQ_LEVEL then
          local n = skillFromText(line.leftText)
          if n and not textSkill then textSkill = n end
        end
      end
    end
    return textSkill
  end)
  if not ok then return nil end
  return skill
end

-- Visible recipe rows are "hot" and are taken before the snapshot queue.
-- Pops are index cursors (no table.remove), and one take scans at most maxScan entries.
function B.QueueSkill(state, id, hot)
  if type(id) ~= "number" then return end
  local flags = state.skillQueued
  if hot then
    if flags[id] == "hot" then return end
    flags[id] = "hot"
    local hotQ = state.skillHot
    hotQ[#hotQ + 1] = id
    return
  end
  if flags[id] then return end
  flags[id] = true
  local q = state.skillQ
  q[#q + 1] = id
end

function B.TakeSkills(state, maxItems, maxScan)
  maxItems = maxItems or 15
  maxScan = maxScan or 64
  local out, scanned = {}, 0
  local flags = state.skillQueued
  local function pull(list, atKey, want)
    local at = state[atKey] or 1
    local n = #list
    while at <= n and #out < maxItems and scanned < maxScan do
      local one = list[at]
      at = at + 1
      scanned = scanned + 1
      if flags[one] == want then
        flags[one] = nil
        out[#out + 1] = one
      end
    end
    if at > n then
      for i = n, 1, -1 do list[i] = nil end
      at = 1
    end
    state[atKey] = at
  end
  pull(state.skillHot, "skillHotAt", "hot")
  if #out < maxItems and scanned < maxScan then
    pull(state.skillQ, "skillAt", true)
  end
  return out
end

-- Call only from the chunked hydration pass, never from frame render.
function B.ReadRecipeSkill(itemID)
  local api = C_TooltipInfo
  if type(api) ~= "table" then return nil end
  local fn = api.GetItemByID
  if type(fn) ~= "function" then return nil end
  local ok, data = pcall(fn, itemID)
  if not ok then return nil end
  return B.ExtractRecipeSkill(data)
end

-- info: c (item class), lvl (minLevel), skill, skillReady.
-- Recipes show skill when known, else minLevel (class books). Other items show minLevel.
function B.DisplayLevel(info)
  if type(info) ~= "table" then return nil end
  local c = B.Plain(info.c)
  local lvl = B.Plain(info.lvl)
  if c == B.CLASS.Recipe then
    if not info.skillReady then return nil end
    local skill = B.Plain(info.skill)
    if type(skill) == "number" and skill > 0 then return skill end
    if type(lvl) == "number" then return lvl end
    return 0
  end
  if type(lvl) == "number" then return lvl end
  return nil
end

-- ------------------------------------------------------------------ layout
B.BTN_H, B.ROW_H, B.HEAD_H, B.LINE_H, B.BOX_H = 20, 18, 18, 14, 20
B.GUTTER = 22
B.ICON = 16
B.COL = { level = 40, qty = 44, price = 86, house = 46 }
B.HEAD_LABEL = { name = "Name", level = "Level", qty = "Qty", price = "Unit Price", house = "House" }
B.NAME_MIN = 90
B.TREE_MIN, B.TREE_MAX, B.TREE_INDENT = 120, 190, 10
B.NARROW_W = 420
B.FILTER_W, B.OPT_W = 176, 176

local function wrapLines(text, width, measure)
  if not text or text == "" then return 0 end
  return math.max(1, ns.AH_WrapLines(text, width, measure))
end
B.WrapLines = wrapLines

-- opts: measure(text) -> px, houses = { 110, 111, "all" } labels, treeRows = { { label, depth } },
-- treeOffset, treeOpen (narrow only), status, asof, hint, all (House column needed),
-- filterOpen, optionsOpen, filterRows (labels), optionRows (labels).
function B.Plan(w, h, opts)
  local measure = opts.measure or ns.AH_EstimateWidth
  local P = { w = w, h = h }
  local function btnW(label) return math.floor(measure(label) + 16) end
  P.narrow = w < B.NARROW_W
  -- Row 1: search box, [Categories], Filter, Options, Reset (wrap the buttons when tight).
  local labels = {}
  if P.narrow then labels[#labels + 1] = { id = "cats", label = opts.treeOpen and "Results" or "Categories" } end
  labels[#labels + 1] = { id = "filter", label = opts.filterLabel or "Filter" }
  labels[#labels + 1] = { id = "options", label = "Options" }
  -- 0.3.44 (Tim 1 Dec 2026): one click back to an unfiltered list.
  labels[#labels + 1] = { id = "reset", label = "Reset" }
  local bw = 0
  for _, b in ipairs(labels) do b.w = btnW(b.label); bw = bw + b.w + 4 end
  local y = 0
  P.bar = {}
  if w - bw >= 80 then
    P.box = { x = 0, y = y, w = w - bw, h = B.BOX_H }
    local x = w - bw + 4
    for _, b in ipairs(labels) do
      P.bar[#P.bar + 1] = { id = b.id, label = b.label, x = x, y = y, w = b.w, h = B.BTN_H }
      x = x + b.w + 4
    end
    y = y + B.BOX_H + 4
  else
    P.box = { x = 0, y = y, w = w, h = B.BOX_H }
    y = y + B.BOX_H + 4
    local x = 0
    for _, b in ipairs(labels) do
      if x > 0 and x + b.w > w then x = 0; y = y + B.BTN_H + 4 end
      P.bar[#P.bar + 1] = { id = b.id, label = b.label, x = x, y = y, w = math.min(b.w, w), h = B.BTN_H }
      x = x + b.w + 4
    end
    y = y + B.BTN_H + 4
  end
  -- Row 2: "House:" and one button per house, then All (flow-wrapped).
  P.houseLabel = { x = 0, y = y, w = math.ceil(measure("House:") + 6), h = B.BTN_H, label = "House:" }
  P.houses = {}
  local x = P.houseLabel.w + 4
  for _, hid in ipairs(opts.houses or {}) do
    local label = (hid == "all") and "All" or tostring(hid)
    local bwid = math.max(30, btnW(label))
    if x + bwid > w then x = P.houseLabel.w + 4; y = y + B.BTN_H + 2 end
    P.houses[#P.houses + 1] = { x = x, y = y, w = bwid, h = B.BTN_H, label = label, id = hid }
    x = x + bwid + 4
  end
  y = y + B.BTN_H + 4
  local top = y
  -- Footer: result count/status, "as of", AH hint; all wrapped (never cut).
  -- When the body would get fewer than 3 result rows, the hint gets shorter
  -- (opts.hintShort) and then goes (the same words are in the row tooltip).
  local fw = math.max(40, w - 2)
  local function footer(hint)
    local lines = {}
    local texts = { status = opts.status, asof = opts.asof, hint = hint }
    for _, k in ipairs({ "status", "asof", "hint" }) do lines[k] = wrapLines(texts[k], fw, measure) end
    local fy = h
    for _, k in ipairs({ "hint", "asof", "status" }) do
      local fh = lines[k] * B.LINE_H
      fy = fy - fh
      P[k] = { x = 0, y = fy, w = fw, h = fh, lines = lines[k] }
      if fh > 0 then fy = fy - 2 end
    end
    return fy - 2
  end
  local need = B.HEAD_H + 2 + 3 * B.ROW_H
  local bottom = footer(opts.hint)
  P.hintText = opts.hint
  if bottom - top < need and opts.hint then
    bottom = footer(opts.hintShort)
    P.hintText = opts.hintShort
    if bottom - top < need and opts.hintShort then
      bottom = footer(nil)
      P.hintText = nil
    end
  end
  -- Body: category tree on the left, results on the right (narrow: one of them).
  local bodyH = math.max(0, bottom - top)
  local showTree, showList = true, true
  local treeW
  if P.narrow then
    showTree, showList = opts.treeOpen == true, opts.treeOpen ~= true
    treeW = w
  else
    local want = 0
    for _, r in ipairs(opts.treeRows or {}) do
      local rw = measure(r.label) + r.depth * B.TREE_INDENT + 10
      if rw > want then want = rw end
    end
    treeW = math.floor(math.max(B.TREE_MIN, math.min(B.TREE_MAX, want + B.GUTTER, w * 0.4)))
    -- Leave the results room for Name, Unit Price and House at least.
    local function colW(k)
      local lab = (k == "level" and (opts.levelHeader or B.HEAD_LABEL.level)) or B.HEAD_LABEL[k]
      return math.max(B.COL[k], math.floor(measure(lab .. " ^") + 8))
    end
    local minList = B.GUTTER + 4 + B.ICON + 4 + B.NAME_MIN + colW("price") + 4 + colW("house") + 4 + 8
    treeW = math.max(B.TREE_MIN, math.min(treeW, w - 6 - minList))
  end
  if showTree then
    P.tree = { x = 0, y = top, w = treeW, h = bodyH }
    P.treeGutter = { x = treeW - B.GUTTER, y = top, w = B.GUTTER, h = bodyH }
    local textW = treeW - B.GUTTER - 4
    P.treeRows = {}
    local ty, i = top, (opts.treeOffset or 0) + 1
    local rows = opts.treeRows or {}
    P.treeTotal = #rows
    while rows[i] do
      local r = rows[i]
      local ind = r.depth * B.TREE_INDENT
      local tw = textW - ind - 6
      local nl = wrapLines(r.label, tw, measure)
      local rh = nl * B.LINE_H + 4
      if ty + rh > top + bodyH then break end
      P.treeRows[#P.treeRows + 1] = { x = 2 + ind, y = ty, w = textW - ind - 2, h = rh, textW = tw, lines = nl, index = i }
      ty = ty + rh
      i = i + 1
    end
    P.treeVisible = #P.treeRows
    -- Largest offset that still fills the tree from the last row up.
    local acc, k = 0, #rows
    while k >= 1 do
      local ind = rows[k].depth * B.TREE_INDENT
      local rh = wrapLines(rows[k].label, textW - ind - 6, measure) * B.LINE_H + 4
      if acc + rh > bodyH then break end
      acc = acc + rh
      k = k - 1
    end
    P.treeMaxOffset = math.max(0, k)
  end
  if showList then
    local lx = (P.narrow and 0) or (treeW + 6)
    local lw = w - lx
    local listW = lw - B.GUTTER
    local cols = {}
    for k, base in pairs(B.COL) do
      local lab = (k == "level" and (opts.levelHeader or B.HEAD_LABEL.level)) or B.HEAD_LABEL[k]
      cols[k] = math.max(base, math.floor(measure(lab .. " ^") + 8))
    end
    local function nameW() return listW - 4 - B.ICON - 4 - (cols.level + cols.qty + cols.price + cols.house) - 4 * 4 end
    -- Tight: drop House (one house shown), then Qty, then Level. With All the
    -- House column stays (it tells the rows apart); Unit Price always stays.
    if nameW() < B.NAME_MIN and not opts.all then cols.house = 0 end
    if nameW() < B.NAME_MIN then cols.qty = 0 end
    if nameW() < B.NAME_MIN then cols.level = 0 end
    local nw = math.max(40, nameW())
    P.cols = {}
    local cx = lx + 4
    P.cols.icon = { x = cx, w = B.ICON }
    cx = cx + B.ICON + 4
    P.cols.name = { x = cx, w = nw }
    cx = cx + nw + 4
    P.heads = { { id = "name", label = "Name", x = lx + 2, y = top, w = nw + B.ICON + 6, h = B.HEAD_H } }
    for _, k in ipairs({ "level", "qty", "price", "house" }) do
      if cols[k] > 0 then
        P.cols[k] = { x = cx, w = cols[k] }
        local label = (k == "level" and (opts.levelHeader or B.HEAD_LABEL.level)) or B.HEAD_LABEL[k]
        P.heads[#P.heads + 1] = { id = k, label = label, x = cx, y = top, w = cols[k], h = B.HEAD_H }
        cx = cx + cols[k] + 4
      end
    end
    local ly = top + B.HEAD_H + 2
    P.list = { x = lx, y = ly, w = lw, h = math.max(0, top + bodyH - ly) }
    P.rowsW = listW
    P.gutter = { x = lx + listW, y = ly, w = B.GUTTER, h = P.list.h }
    P.visibleRows = math.max(0, math.floor(P.list.h / B.ROW_H))
  end
  -- Popups (drawn over the list like the Forever AH dropdowns), under their button.
  local function popup(id, width, rowLabels, rowH)
    local btn
    for _, b in ipairs(P.bar) do if b.id == id then btn = b end end
    if not btn then return nil end
    width = math.min(width, w)
    for _, l in ipairs(rowLabels or {}) do width = math.min(w, math.max(width, measure(l) + 40)) end
    local ph = 8 + #rowLabels * rowH + 8
    local px = math.max(0, math.min(btn.x + btn.w - width, w - width))
    local py = btn.y + btn.h + 2
    if py + ph > h then py = math.max(0, h - ph) end
    local pp = { x = px, y = py, w = width, h = ph, rows = {} }
    for i, l in ipairs(rowLabels) do
      pp.rows[i] = { x = px + 8, y = py + 8 + (i - 1) * rowH, w = width - 16, h = rowH - 2, label = l }
    end
    return pp
  end
  if opts.filterOpen then P.filter = popup("filter", B.FILTER_W, opts.filterRows or {}, B.BTN_H) end
  if opts.optionsOpen then
    P.options = popup("options", B.OPT_W, opts.optionRows or {}, B.BTN_H)
    -- 0.3.40: cooldown / rate-limit switches and number boxes in the same Options popup.
    local pp = P.options
    if pp then
      local cooldownOn = opts.autoCooldown ~= false
      local rateOn = opts.autoRate ~= false
      local sec = tonumber(opts.autoCooldownSec) or 10
      local count = tonumber(opts.autoRateCount) or 5
      local window = tonumber(opts.autoRateWindow) or 60
      local block = tonumber(opts.autoBlockLimit) or 2
      local warn = (ns.AH_RATE_WARN) or "Very fast replies can get you chat-throttled by the server."
      local extras = {
        { kind = "limitToggle", id = "cooldown", label = cooldownOn and "Per-sender cooldown: On" or "Per-sender cooldown: Off" },
        { kind = "limitToggle", id = "rate", label = rateOn and "Overall rate limit: On" or "Overall rate limit: Off" },
        { kind = "limitField", id = "cooldownSec", label = "Cooldown seconds", value = tostring(math.floor(sec)) },
        { kind = "limitFields", id = "rateVals", label = "sends per",
          values = { tostring(math.floor(count)), tostring(math.floor(window)) } },
        { kind = "limitField", id = "blockLimit", label = "Block after failed sends", value = tostring(math.floor(block)) },
      }
      if not rateOn then
        extras[#extras + 1] = { kind = "limitWarn", id = "rateWarn", label = warn }
      end
      local width = pp.w
      for _, e in ipairs(extras) do
        local wantW = measure(e.label) + 40
        if e.kind == "limitField" then wantW = measure(e.label) + 56 end
        if e.kind == "limitFields" then
          wantW = 36 + 4 + measure("sends per") + 8 + 4 + 36 + 4 + measure("sec") + 8
        end
        if e.kind == "limitWarn" then wantW = measure(e.label) + 16 end
        if wantW > width then width = wantW end
      end
      width = math.min(w, math.max(width, 260))
      local function extraH(e)
        if e.kind == "limitWarn" then
          return math.max(B.BTN_H, wrapLines(e.label, math.max(40, width - 16), measure) * B.LINE_H + 4)
        end
        return B.BTN_H
      end
      local addH = 0
      for _, e in ipairs(extras) do addH = addH + extraH(e) end
      local ph = pp.h + addH
      local btn
      for _, b in ipairs(P.bar) do if b.id == "options" then btn = b end end
      local px = pp.x
      if btn then px = math.max(0, math.min(btn.x + btn.w - width, w - width)) end
      local py = (btn and (btn.y + btn.h + 2)) or pp.y
      if py + ph > h then py = math.max(0, h - ph) end
      local dx, dy = px - pp.x, py - pp.y
      for _, r in ipairs(pp.rows) do
        r.x = r.x + dx
        r.y = r.y + dy
        r.w = width - 16
      end
      pp.x, pp.y, pp.w, pp.h = px, py, width, ph
      local rowY = pp.y + 8 + #pp.rows * B.BTN_H
      for _, e in ipairs(extras) do
        local rh = extraH(e)
        local row = {
          x = px + 8, y = rowY, w = width - 16, h = (e.kind == "limitWarn") and rh or (rh - 2),
          label = e.label, kind = e.kind, id = e.id, value = e.value,
        }
        if e.kind == "limitField" then
          local boxW = 36
          row.box = { x = row.x + row.w - boxW, y = row.y, w = boxW, h = row.h }
          row.labelW = math.max(8, row.w - boxW - 4)
        elseif e.kind == "limitFields" then
          local boxW = 36
          row.box1 = { x = row.x, y = row.y, w = boxW, h = row.h }
          local midW = measure("sends per") + 8
          row.mid = { x = row.box1.x + boxW + 4, y = row.y, w = midW, h = row.h, label = "sends per" }
          row.box2 = { x = row.mid.x + midW + 4, y = row.y, w = boxW, h = row.h }
          local tailX = row.box2.x + boxW + 4
          row.tail = { x = tailX, y = row.y, w = math.max(16, row.x + row.w - tailX), h = row.h, label = "sec" }
          row.values = e.values
        elseif e.kind == "limitWarn" then
          row.lines = wrapLines(e.label, row.w, measure)
        end
        pp.rows[#pp.rows + 1] = row
        rowY = rowY + rh
      end
    end
  end
  return P
end
