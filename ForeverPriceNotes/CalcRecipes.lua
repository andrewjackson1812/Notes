-- ForeverPriceNotes 0.3.26 (recipes Forever-checked in 0.3.18): baked Blacksmithing recipes and smelting table.
-- Pure Lua 5.1, no WoW APIs. Output itemID -> reagents { {id=, qty=, name=}, ... }.
-- Tools (hammer, anvil) are not counted. Sources are named on each group.
-- Do not invent a recipe; unverified counts stay out of this table.

local _, ns = ...

-- Item names used when a link is not on hand (display and insert text).
ns.CALC_ITEM_NAMES = {
  [2770] = "Copper Ore",
  [2840] = "Copper Bar",
  [2771] = "Tin Ore",
  [3576] = "Tin Bar",
  [2841] = "Bronze Bar",
  [2775] = "Silver Ore",
  [2842] = "Silver Bar",
  [2772] = "Iron Ore",
  [3575] = "Iron Bar",
  [2776] = "Gold Ore",
  [3577] = "Gold Bar",
  [3857] = "Coal",
  [3859] = "Steel Bar",
  [3858] = "Mithril Ore",
  [3860] = "Mithril Bar",
  [7911] = "Truesilver Ore",
  [6037] = "Truesilver Bar",
  [10620] = "Thorium Ore",
  [12359] = "Thorium Bar",
  [7971] = "Black Pearl",
  [7966] = "Solid Grinding Stone",
  [7912] = "Solid Stone",
  [4304] = "Thick Leather",
  [7909] = "Aquamarine",
  [3864] = "Citrine",
  [5966] = "Guardian Gloves",
  [7077] = "Heart of Fire",
  [4338] = "Mageweave Cloth",
  [7926] = "Ornate Mithril Pants",
  [7928] = "Ornate Mithril Shoulder",
  [7927] = "Ornate Mithril Gloves",
  [7936] = "Ornate Mithril Boots",
  [7937] = "Ornate Mithril Helm",
  [7935] = "Ornate Mithril Breastplate",
}

local function R(id, qty)
  return { id = id, qty = qty, name = ns.CALC_ITEM_NAMES[id] }
end

-- Smelting (trainer recipes; 1 ore = 1 bar except bronze and steel). Mithril and
-- Truesilver confirmed for Forever on ahledger.com/wow-forever (Nov 25 2026).
-- Used by "Break bars into ore". Bronze becomes 1 Copper Ore + 1 Tin Ore;
-- Steel becomes 1 Iron Ore + 1 Coal (the iron bar is broken as well).
ns.CALC_SMELT = {
  -- GENERATED from ForeverPriceNotes_ProfDB r= rows by research043/patch_profdb.py (0.3.43). Edit ProfDB, not this.
  [2840] = { R(2770, 1) },   -- Smelt Copper
  [3576] = { R(2771, 1) },   -- Smelt Tin
  [2841] = { R(2840, 1), R(3576, 1) },   -- Smelt Bronze
  [2842] = { R(2775, 1) },   -- Smelt Silver
  [3575] = { R(2772, 1) },   -- Smelt Iron
  [3577] = { R(2776, 1) },   -- Smelt Gold
  [3859] = { R(3575, 1), R(3857, 1) },   -- Smelt Steel
  [3860] = { R(3858, 1) },   -- Smelt Mithril
  [6037] = { R(7911, 1) },   -- Smelt Truesilver
  [12359] = { R(10620, 1) },   -- Smelt Thorium
}

-- Blacksmithing craft outputs. 0.3.18: every row re-checked for WoW Forever on
-- Nov 25 2026 against sites built from the Forever client's game data:
--   outof.games/realms/forever (game data 1.60.1; item 7937 and the Mithril Bar
--   "Reagent for" table listing all six), metabot.gg/en/wow-forever (client
--   1.60.1.71037; boots, Solid Grinding Stone, Mithril Bar), wowforever.gameslantern.com
--   (reagent counts), ahledger.com/wow-forever (smelts, Solid Grinding Stone; build
--   1.60.1.71139 "unchanged from Classic Era"). They agree with each other.
-- Forever fix: Ornate Mithril Pants DO need 1 Aquamarine (0.3.12-0.3.17 left it out
-- because Classic sources disagreed).
-- The live profession-window cache always wins over this table (calcRecipeFor).
ns.CALC_RECIPE_SOURCE = "Forever game data (outof.games 1.60.1, metabot.gg 1.60.1.71037), checked Nov 25 2026"
ns.CALC_RECIPES = {
  -- GENERATED from ForeverPriceNotes_ProfDB r= rows by research043/patch_profdb.py (0.3.43). Edit ProfDB, not this.
  [7937] = { R(3860, 16), R(6037, 2), R(7971, 1), R(7966, 1) },   -- Ornate Mithril Helm
  [7936] = { R(3860, 14), R(6037, 2), R(4304, 4), R(7966, 1), R(7909, 1) },   -- Ornate Mithril Boots
  [7926] = { R(3860, 12), R(6037, 1), R(7966, 1), R(7909, 1) },   -- Ornate Mithril Pants
  [7928] = { R(3860, 12), R(6037, 1), R(4304, 6) },   -- Ornate Mithril Shoulders
  [7927] = { R(3860, 10), R(4338, 6), R(6037, 1), R(7966, 1) },   -- Ornate Mithril Gloves
  [7935] = { R(3860, 16), R(6037, 6), R(7077, 1), R(7966, 1) },   -- Ornate Mithril Breastplate
}

-- Sub-crafts used only by the gold shopping list (never by the quantity result):
-- Solid Grinding Stone = 4 Solid Stone (Blacksmithing; ahledger and metabot.gg Forever).
ns.CALC_SUBCRAFT = {
  [7966] = { R(7912, 4) },
}

-- Known raw mats and smelting products: counted as themselves, no "unknown recipe" flag.
ns.CALC_KNOWN_MATS = {}
local function mark(id)
  if id then ns.CALC_KNOWN_MATS[id] = true end
end
for id, reagents in pairs(ns.CALC_SMELT) do
  mark(id)
  for i = 1, #reagents do mark(reagents[i].id) end
end
for _, reagents in pairs(ns.CALC_RECIPES) do
  for i = 1, #reagents do mark(reagents[i].id) end
end
for id, reagents in pairs(ns.CALC_SUBCRAFT) do
  mark(id)
  for i = 1, #reagents do mark(reagents[i].id) end
end

-- Optional live overlay: Core may fill ns.calcLiveRecipes[itemId] = { {id=, qty=, name=}, ... }
-- when a profession window has been open. Lookup prefers that row when present.
ns.calcLiveRecipes = ns.calcLiveRecipes or {}

function ns.calcRecipeFor(itemId)
  itemId = tonumber(itemId)
  if not itemId then return nil end
  -- Account cache (and any recipe just read from the open profession window)
  -- wins. The baked Blacksmithing table is only a fallback.
  if ns.calcCachedCraft then
    local rec, src = ns.calcCachedCraft(itemId)
    if type(rec) == "table" and #rec > 0 then return rec, src or "cache" end
  end
  local live = ns.calcLiveRecipes[itemId]
  if type(live) == "table" and #live > 0 then return live, "live" end
  local baked = ns.CALC_RECIPES[itemId]
  if type(baked) == "table" and #baked > 0 then return baked, "baked" end
  return nil, nil
end

function ns.calcSmeltFor(itemId)
  itemId = tonumber(itemId)
  if not itemId then return nil end
  if ns.calcCachedSmelt then
    local rec, src = ns.calcCachedSmelt(itemId)
    if type(rec) == "table" and #rec > 0 then return rec, src or "cache" end
  end
  local baked = ns.CALC_SMELT and ns.CALC_SMELT[itemId]
  if type(baked) == "table" and #baked > 0 then return baked, "baked" end
  return nil, nil
end

-- Item id for a plain item name: the baked names first, then the game's item
-- cache (GetItemInfo accepts a name for items this client has seen).
local nameIndex = nil

-- Resolve a typed craft name to an output item id, only when that item is a
-- known crafted output (cache, live profession overlay, or baked table).
-- Does not treat smelt bars as crafts (same as calcRecipeFor).

-- Visible labels on profession recipe links and recipe-scroll items.
-- Forever colors recipe links |cffffd000 and shows text like
-- "Blacksmithing: Truesilver Gauntlets" (ItemRef.lua colors "enchant").
-- Plan/pattern item names use "Plans: X", "Pattern: X", etc.
ns.CALC_CRAFT_LABEL_PREFIXES = {
  alchemy = true, blacksmithing = true, enchanting = true, engineering = true,
  leatherworking = true, tailoring = true, jewelcrafting = true, inscription = true,
  cooking = true, ["first aid"] = true, mining = true, herbalism = true,
  skinning = true, fishing = true, poisons = true,
  plans = true, pattern = true, schematic = true, formula = true,
  manual = true, design = true, recipe = true,
}

-- If name is "Profession: X" or "Plans: X", return X; otherwise the original name.
function ns.calcCraftLabelName(name)
  if type(name) ~= "string" or name == "" then return name end
  local prefix, body = name:match("^([^:]+):%s*(.+)$")
  if not prefix or not body or body == "" then return name end
  local prefixes = ns.CALC_CRAFT_LABEL_PREFIXES
  if prefixes and prefixes[string.lower(prefix)] then
    return body
  end
  return name
end

function ns.calcCraftIdByName(name)
  if type(name) ~= "string" or name == "" then return nil end
  if ns.calcCraftLabelName then
    local labeled = ns.calcCraftLabelName(name)
    if type(labeled) == "string" and labeled ~= "" and labeled ~= name then
      local via = ns.calcCraftIdByName(labeled)
      if via then return via end
    end
  end
  local folded = name:lower()
  local function ifCraft(id)
    id = tonumber(id)
    if not id then return nil end
    local rec = ns.calcRecipeFor and select(1, ns.calcRecipeFor(id))
    if type(rec) == "table" and #rec > 0 then return id end
    return nil
  end
  local hit = ifCraft(ns.calcItemIdByName and ns.calcItemIdByName(name))
  if hit then return hit end
  if ns.calcCachedItemIdByName then
    hit = ifCraft(ns.calcCachedItemIdByName(name))
    if hit then return hit end
  end
  if type(ns.calcLiveRecipes) == "table" then
    for itemId, rec in pairs(ns.calcLiveRecipes) do
      if type(rec) == "table" and #rec > 0 then
        local n = ns.calcItemName and ns.calcItemName(itemId)
        if type(n) == "string" and n:lower() == folded then
          return tonumber(itemId)
        end
      end
    end
  end
  if type(ns.CALC_RECIPES) == "table" then
    for itemId, rec in pairs(ns.CALC_RECIPES) do
      if type(rec) == "table" and #rec > 0 then
        local n = ns.CALC_ITEM_NAMES and ns.CALC_ITEM_NAMES[itemId]
        if type(n) == "string" and n:lower() == folded then return itemId end
        n = ns.calcItemName and ns.calcItemName(itemId)
        if type(n) == "string" and n:lower() == folded then return itemId end
      end
    end
  end
  return nil
end

function ns.calcItemIdByName(name)
  if type(name) ~= "string" or name == "" then return nil end
  if not nameIndex then
    nameIndex = {}
    for id, n in pairs(ns.CALC_ITEM_NAMES) do nameIndex[n:lower()] = id end
  end
  local id = nameIndex[name:lower()]
  if id then return id end
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if type(f) ~= "function" then return nil end
  local ok, _, link = pcall(f, name)
  if not ok or type(link) ~= "string" then return nil end
  if issecretvalue and issecretvalue(link) then return nil end
  return tonumber(link:match("item:(%d+)"))
end

ns.calcResolvedNames = ns.calcResolvedNames or {}

-- "item 3864" is a last-resort placeholder, not a real item name.
function ns.calcIsPlaceholderName(name)
  if type(name) ~= "string" or name == "" then return true end
  if name == "item" then return true end
  if name:match("^[Ii]tem%s+%d+$") then return true end
  return false
end

-- Resolve a display name. Never return "item N" when a real name is
-- available from the baked table, a previous lookup, a non-placeholder
-- fallback, or ns.lookupItemName (client / injected). Request a client
-- load when still unknown; callers must refresh when the name arrives.
function ns.calcItemName(itemId, fallback)
  itemId = tonumber(itemId)
  if itemId and ns.CALC_ITEM_NAMES[itemId] then
    ns.calcResolvedNames[itemId] = ns.CALC_ITEM_NAMES[itemId]
    return ns.CALC_ITEM_NAMES[itemId]
  end
  local cached = itemId and ns.calcResolvedNames[itemId]
  if type(cached) == "string" and not ns.calcIsPlaceholderName(cached) then
    return cached
  end
  if type(fallback) == "string" and fallback ~= "" and not ns.calcIsPlaceholderName(fallback) then
    if itemId then ns.calcResolvedNames[itemId] = fallback end
    return fallback
  end
  if itemId and type(ns.lookupItemName) == "function" then
    local ok, name = pcall(ns.lookupItemName, itemId)
    if ok and type(name) == "string" and name ~= "" and not ns.calcIsPlaceholderName(name) then
      ns.calcResolvedNames[itemId] = name
      return name
    end
  end
  if itemId and type(ns.requestItemName) == "function" then
    pcall(ns.requestItemName, itemId)
  end
  if itemId then return "item " .. tostring(itemId) end
  return "item"
end
