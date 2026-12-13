-- ForeverPriceNotes 0.3.12: live profession recipe cache.
--
-- Forever 1.60.1 (Camelot) has no classic GetTradeSkillReagentInfo /
-- GetTradeSkillNumReagents / GetTradeSkillItemLink / GetTradeSkillNumMade
-- (zero matches under wow-ui-forever/Interface). The profession UI is
-- C_TradeSkillUI, documented in
-- Blizzard_APIDocumentationGenerated/TradeSkillUIDocumentation.lua.
--
-- APIs used (all SecretArguments AllowedWhenUntainted; every call is pcall'd):
--   GetRecipeInfo            TradeSkillUIDocumentation.lua:639
--   GetRecipeSchematic       TradeSkillUIDocumentation.lua:753
--     CraftingRecipeSchematic.quantityMin / quantityMax are the NumMade
--     equivalent (TradeSkillUITypesDocumentation.lua:281-288).
--   GetRecipeOutputItemData  TradeSkillUIDocumentation.lua:687
--   GetProfessionInfoByRecipeID  TradeSkillUIDocumentation.lua:473
--   GetBaseProfessionInfo    TradeSkillUIDocumentation.lua:130
--
-- Official UI, not in the generated docs (still pcall'd):
--   GetFilteredRecipeIDs     Blizzard_ProfessionsTemplates/Blizzard_Professions.lua:847
--   GetRecipeLink            Blizzard_ProfessionsTemplates/Blizzard_ProfessionsRecipeList.lua:53
--     Shift-click of a recipe calls HandleModifiedItemClick on that link.
--
-- Events: TRADE_SKILL_SHOW (docs:1402) and TRADE_SKILL_LIST_UPDATE (docs:1390).
-- There is no TRADE_SKILL_UPDATE event in the Forever docs.
--
-- Never call OpenTradeSkill, CloseTradeSkill, CraftRecipe, or any filter setter.

local _, ns = ...

local MINING_ENUM = 6
local REAGENT_BASIC = 1
local SCAN_GAP = 0.25
local lastScanAt = 0

local getDB = nil
local safeFn = nil

local function safe(v)
  if safeFn then return safeFn(v) end
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local function api()
  return _G.C_TradeSkillUI
end

local function call(obj, name, ...)
  if type(obj) ~= "table" then return nil end
  local fn = obj[name]
  if type(fn) ~= "function" then return nil end
  local r = { pcall(fn, ...) }
  if not r[1] then return nil end
  return unpack(r, 2)
end

local function cacheTable()
  local db = getDB and getDB() or nil
  if type(db) ~= "table" then return nil end
  if type(db.calcRecipes) ~= "table" then
    db.calcRecipes = {}
  end
  return db.calcRecipes
end

function ns.calcAttachDB(getter, safeFunc)
  if type(getter) == "function" then
    getDB = getter
  elseif type(getter) == "table" then
    local db = getter
    getDB = function() return db end
  end
  if type(safeFunc) == "function" then safeFn = safeFunc end
end

function ns.recipeIdFromLink(link)
  if type(link) ~= "string" then return nil end
  local n = link:match("[Hh]enchant:(%d+)")
  return tonumber(n)
end

-- Item and enchant/recipe links, in document order, with start/stop spans.
function ns.findCalcLinks(s)
  local links = {}
  if type(s) ~= "string" then return links end
  local pos = 1
  local len = #s
  while pos <= len do
    local hsItem, heItem = s:find("|Hitem:[^|]+|h%[[^%]]+%]|h", pos)
    local hsEnc, heEnc = s:find("|H[Ee]nchant:[^|]+|h%[[^%]]+%]|h", pos)
    -- 0.3.18: quest links (shift-click in the quest log) expand to their item objectives.
    local hsQ, heQ = s:find("|Hquest:[^|]+|h%[[^%]]+%]|h", pos)
    local hs, he, kind
    local best = nil
    if hsItem then best = hsItem; hs, he, kind = hsItem, heItem, "item" end
    if hsEnc and (not best or hsEnc < best) then best = hsEnc; hs, he, kind = hsEnc, heEnc, "enchant" end
    if hsQ and (not best or hsQ < best) then best = hsQ; hs, he, kind = hsQ, heQ, "quest" end
    if not best then
      break
    end
    local finish = he
    if s:sub(he + 1, he + 2) == "|r" then
      finish = he + 2
    end
    local before = s:sub(1, hs - 1)
    local cstart = before:find("|cn[%w]+:?$")
    if not cstart then
      cstart = before:find("|[cC]%x%x%x%x%x%x%x%x$")
    end
    local startAt = cstart or hs
    local link = s:sub(startAt, finish)
    links[#links + 1] = {
      link = link,
      start = startAt,
      stop = finish,
      kind = kind,
      id = (kind == "item") and ns.itemIdFromLink(link) or nil,
      recipeID = (kind == "enchant") and ns.recipeIdFromLink(link) or nil,
      questID = (kind == "quest") and tonumber(link:match("|Hquest:(%d+)")) or nil,
      name = ns.itemNameFromLink and ns.itemNameFromLink(link) or nil,
    }
    if kind == "quest" then
      links[#links].name = link:match("|h%[(.-)%]|h")
    end
    pos = finish + 1
  end
  return links
end

local function miningEnum()
  if Enum and Enum.Profession and Enum.Profession.Mining then
    return Enum.Profession.Mining
  end
  return MINING_ENUM
end

local function basicReagentType()
  if Enum and Enum.CraftingReagentType and Enum.CraftingReagentType.Basic then
    return Enum.CraftingReagentType.Basic
  end
  return REAGENT_BASIC
end

local function isMiningProfession(info)
  if type(info) ~= "table" then return false end
  local prof = safe(info.profession)
  if prof ~= nil and prof == miningEnum() then return true end
  local name = safe(info.professionName) or safe(info.parentProfessionName)
  if type(name) == "string" and name:lower() == "mining" then return true end
  return false
end

local function professionName(info)
  if type(info) ~= "table" then return nil end
  local name = safe(info.professionName) or safe(info.parentProfessionName)
  if type(name) == "string" and name ~= "" then return name end
  return nil
end

local function outputFromInfo(recipeID, info, schematic)
  local itemID, itemLink, itemName
  if type(schematic) == "table" then
    itemID = tonumber(safe(schematic.outputItemID))
    itemName = safe(schematic.name)
  end
  if type(info) == "table" then
    if not itemName then itemName = safe(info.name) end
    local hl = safe(info.hyperlink)
    if type(hl) == "string" and hl:find("item:", 1, true) then
      itemLink = hl
      if not itemID then itemID = ns.itemIdFromLink(hl) end
      if not itemName then itemName = ns.itemNameFromLink(hl) end
    end
  end
  local ui = api()
  if not itemID or not itemLink then
    local out = call(ui, "GetRecipeOutputItemData", recipeID)
    if type(out) == "table" then
      if not itemID then itemID = tonumber(safe(out.itemID)) end
      local hl = safe(out.hyperlink)
      if type(hl) == "string" and hl ~= "" then
        itemLink = hl
        if not itemID then itemID = ns.itemIdFromLink(hl) end
        if not itemName then itemName = ns.itemNameFromLink(hl) end
      end
    end
  end
  return itemID, itemLink, itemName
end

local function qtyMadeOf(schematic)
  if type(schematic) ~= "table" then return 1 end
  local lo = tonumber(safe(schematic.quantityMin))
  local hi = tonumber(safe(schematic.quantityMax))
  local n = lo
  if not n or n < 1 then n = hi end
  if not n or n < 1 then n = 1 end
  return n
end

local function reagentsFromSchematic(schematic, qtyMade)
  local out = {}
  if type(schematic) ~= "table" then return out end
  local slots = schematic.reagentSlotSchematics
  if type(slots) ~= "table" then return out end
  qtyMade = tonumber(qtyMade) or 1
  if qtyMade < 1 then qtyMade = 1 end
  local basic = basicReagentType()
  for i = 1, #slots do
    local slot = slots[i]
    if type(slot) == "table" then
      local required = slot.required
      if required == nil then required = true end
      local rtype = slot.reagentType
      local isBasic = (rtype == nil) or (rtype == basic)
      if required and isBasic and slot.hiddenInCraftingForm ~= true then
        local need = tonumber(safe(slot.quantityRequired)) or 0
        local itemID, first
        local reagents = slot.reagents
        if type(reagents) == "table" then
          first = reagents[1]
          if type(first) == "table" then
            itemID = tonumber(safe(first.itemID))
          end
        end
        if itemID and need ~= 0 then
          local qty = need / qtyMade
          local slotName
          if type(first) == "table" then
            slotName = first.name or first.itemName
          end
          slotName = slotName or slot.name or slot.itemName
          out[#out + 1] = { id = itemID, qty = qty, name = ns.calcItemName and ns.calcItemName(itemID, slotName) or slotName }
        end
      end
    end
  end
  return out
end

-- Capture one recipe from the open profession window (or from a shift-clicked
-- recipe link). Returns the stored row, or nil if there is no item output.
function ns.calcCaptureRecipe(recipeID)
  recipeID = tonumber(recipeID)
  if not recipeID then return nil end
  local ui = api()
  if not ui then return nil end
  local info = call(ui, "GetRecipeInfo", recipeID)
  local schematic = call(ui, "GetRecipeSchematic", recipeID, false)
  local itemID, itemLink, itemName = outputFromInfo(recipeID, info, schematic)
  if not itemID then return nil end
  local qtyMade = qtyMadeOf(schematic)
  local reagents = reagentsFromSchematic(schematic, qtyMade)
  if #reagents == 0 then return nil end
  local prof = call(ui, "GetProfessionInfoByRecipeID", recipeID)
  if type(prof) ~= "table" then
    prof = call(ui, "GetBaseProfessionInfo")
  end
  local row = {
    itemID = itemID,
    name = itemName or (ns.calcItemName and ns.calcItemName(itemID)),
    recipeID = recipeID,
    qtyMade = qtyMade,
    profession = professionName(prof),
    professionID = type(prof) == "table" and tonumber(safe(prof.profession)) or nil,
    isSmelt = isMiningProfession(prof) and true or false,
    reagents = reagents,
  }
  if type(itemLink) == "string" then row.link = itemLink end
  local cache = cacheTable()
  if cache then
    cache[itemID] = row
    if not cache.byRecipe then cache.byRecipe = {} end
    cache.byRecipe[recipeID] = itemID
  end
  -- Known-mat mark: reagents (and smelt outputs) are not flagged unknown.
  if ns.CALC_KNOWN_MATS then
    for i = 1, #reagents do
      if reagents[i].id then ns.CALC_KNOWN_MATS[reagents[i].id] = true end
    end
    if row.isSmelt then
      ns.CALC_KNOWN_MATS[itemID] = true
    end
  end
  return row
end

function ns.calcScanOpenProfession()
  local ui = api()
  if not ui then return 0 end
  local ids = call(ui, "GetFilteredRecipeIDs")
  if type(ids) ~= "table" then return 0 end
  local n = 0
  for i = 1, #ids do
    local id = tonumber(safe(ids[i]))
    if id and ns.calcCaptureRecipe(id) then
      n = n + 1
    end
  end
  return n
end

local function rowForItem(itemId)
  itemId = tonumber(itemId)
  if not itemId then return nil end
  local cache = cacheTable()
  if type(cache) ~= "table" then return nil end
  local row = cache[itemId]
  if type(row) == "table" and type(row.reagents) == "table" and #row.reagents > 0 then
    return row
  end
  return nil
end


-- When a client name arrives, fill it in on cached recipe rows. Does not
-- touch note text.
function ns.calcRefreshCachedNames(itemId, name)
  itemId = tonumber(itemId)
  if not itemId or type(name) ~= "string" or name == "" then return end
  if ns.calcIsPlaceholderName and ns.calcIsPlaceholderName(name) then return end
  local cache = cacheTable()
  if type(cache) ~= "table" then return end
  local function fix(row)
    if type(row) ~= "table" then return end
    if tonumber(row.itemID) == itemId or tonumber(row.id) == itemId then
      if not row.name or (ns.calcIsPlaceholderName and ns.calcIsPlaceholderName(row.name)) then
        row.name = name
      end
    end
    local reagents = row.reagents
    if type(reagents) == "table" then
      for i = 1, #reagents do
        local r = reagents[i]
        if type(r) == "table" and tonumber(r.id) == itemId then
          r.name = name
        end
      end
    end
  end
  for _, row in pairs(cache) do
    fix(row)
  end
end


-- Output item id for a typed name, from the profession-window cache only
-- (non-smelt crafts). Used by the notes overlay to expand a recipe line
-- typed as [Name] after the window has been opened once.
function ns.calcCachedItemIdByName(name)
  if type(name) ~= "string" or name == "" then return nil end
  local folded = name:lower()
  local cache = cacheTable()
  if type(cache) ~= "table" then return nil end
  for k, row in pairs(cache) do
    if type(row) == "table" and not row.isSmelt and type(row.reagents) == "table" and #row.reagents > 0 then
      local n = row.name
      if type(n) == "string" and n:lower() == folded then
        return tonumber(row.itemID) or tonumber(k)
      end
    end
  end
  return nil
end

function ns.calcCachedCraft(itemId)
  local row = rowForItem(itemId)
  if not row or row.isSmelt then return nil end
  return row.reagents, "cache", tonumber(row.qtyMade) or 1
end

function ns.calcCachedSmelt(itemId)
  local row = rowForItem(itemId)
  if row and row.isSmelt then
    return row.reagents, "cache"
  end
  return nil
end

function ns.calcOutputForRecipe(recipeID)
  recipeID = tonumber(recipeID)
  if not recipeID then return nil end
  local cache = cacheTable()
  if type(cache) == "table" and type(cache.byRecipe) == "table" then
    local itemID = tonumber(cache.byRecipe[recipeID])
    if itemID and type(cache[itemID]) == "table" then
      return cache[itemID]
    end
  end
  if type(cache) == "table" then
    for k, row in pairs(cache) do
      if type(row) == "table" and tonumber(row.recipeID) == recipeID then
        return row
      end
    end
  end
  return ns.calcCaptureRecipe(recipeID)
end

-- If a shift-clicked profession link has a known output item, return that
-- item's link so the calculator expression holds an item, not an enchant link.
function ns.calcItemLinkForClick(link)
  if type(link) ~= "string" then return nil end
  local recipeID = ns.recipeIdFromLink(link)
  if not recipeID then return link end
  local row = ns.calcOutputForRecipe(recipeID)
  if not row then return link end
  if type(row.link) == "string" and row.link ~= "" then return row.link end
  local name = row.name or (ns.calcItemName and ns.calcItemName(row.itemID)) or "item"
  return string.format("|cffffffff|Hitem:%d::::::::::::::::|h[%s]|h|r", row.itemID, name)
end

function ns.calcItemIdForRecipeLink(link)
  local recipeID = ns.recipeIdFromLink(link)
  if not recipeID then return nil end
  local row = ns.calcOutputForRecipe(recipeID)
  return row and row.itemID or nil
end

function ns.normalizeCalcRecipes(db)
  if type(db) ~= "table" then return end
  if type(db.calcRecipes) ~= "table" then
    db.calcRecipes = {}
    return
  end
  local src = db.calcRecipes
  local out = { byRecipe = {} }
  for key, row in pairs(src) do
    if key ~= "byRecipe" and type(row) == "table" then
      local itemID = tonumber(row.itemID) or tonumber(key)
      local reagents = row.reagents
      if itemID and type(reagents) == "table" and #reagents > 0 then
        local clean = {}
        for i = 1, #reagents do
          local r = reagents[i]
          if type(r) == "table" then
            local id = tonumber(r.id)
            local qty = tonumber(r.qty)
            if id and qty and qty ~= 0 then
              local name = r.name
              if type(name) ~= "string" then name = nil end
              clean[#clean + 1] = { id = id, qty = qty, name = name }
            end
          end
        end
        if #clean > 0 then
          local rec = {
            itemID = itemID,
            name = (type(row.name) == "string" and row.name) or nil,
            recipeID = tonumber(row.recipeID),
            qtyMade = tonumber(row.qtyMade) or 1,
            profession = (type(row.profession) == "string" and row.profession) or nil,
            professionID = tonumber(row.professionID),
            isSmelt = row.isSmelt == true,
            reagents = clean,
          }
          if type(row.link) == "string" then rec.link = row.link end
          out[itemID] = rec
          if rec.recipeID then out.byRecipe[rec.recipeID] = itemID end
          if ns.CALC_KNOWN_MATS then
            for i = 1, #clean do ns.CALC_KNOWN_MATS[clean[i].id] = true end
            if rec.isSmelt then ns.CALC_KNOWN_MATS[itemID] = true end
          end
        end
      end
    end
  end
  db.calcRecipes = out
end

local function maybeScan()
  local now
  if GetTime then
    local ok, v = pcall(GetTime)
    if ok then now = tonumber(v) end
  end
  if now and lastScanAt > 0 and (now - lastScanAt) < SCAN_GAP then
    return
  end
  if now then lastScanAt = now end
  ns.calcScanOpenProfession()
end

function ns.CalcCache_OnEvent(event)
  if event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE"
      or event == "TRADE_SKILL_DATA_SOURCE_CHANGED" then
    maybeScan()
  end
end

function ns.CalcCache_Init(opts)
  opts = opts or {}
  if opts.getDB or opts.db then
    ns.calcAttachDB(opts.getDB or opts.db, opts.safe)
  end
  local db = getDB and getDB() or nil
  if db then ns.normalizeCalcRecipes(db) end
  if opts.skipEvents then return end
  if not CreateFrame then return end
  if ns._fpnCalcCacheFrame then return end
  local f = CreateFrame("Frame", "ForeverPriceNotesCalcCache", UIParent)
  f:Hide()
  f:RegisterEvent("TRADE_SKILL_SHOW")
  f:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
  f:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED")
  f:SetScript("OnEvent", function(_, event)
    ns.CalcCache_OnEvent(event)
  end)
  ns._fpnCalcCacheFrame = f
end
