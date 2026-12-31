-- Professions tab data and filters for ForeverPriceNotes 0.3.39.
-- Catalog lives in the LoadOnDemand addon ForeverPriceNotes_ProfDB.
-- A row is confirmed only if Wowhead Forever plus one other Forever source
-- agree (baked as ok=1). Player marks are account-wide SavedVariables
-- (profMarks); the catalog is never edited.

local _, ns = ...
ns.PROF_DB_ADDON = "ForeverPriceNotes_ProfDB"

local catalog, loadErr, loaded
local profFoldCache = {}
local getRootDB
local learned = {} -- name lower -> true, filled after the player opens a profession window
local evFrame

local function rootDB()
  if type(getRootDB) == "function" then
    local db = getRootDB()
    if type(db) == "table" then
      return db
    end
  end
  if type(ForeverPriceNotesDB) == "table" then
    return ForeverPriceNotesDB
  end
  return nil
end

function ns.Prof_SetDBGetter(fn)
  getRootDB = fn
end

function ns.Prof_EnsureDB(db)
  db = db or rootDB()
  if type(db) ~= "table" then
    return nil
  end
  if type(db.profMarks) ~= "table" then
    db.profMarks = {}
  end
  if db.profFaction ~= "alliance" and db.profFaction ~= "horde" then
    db.profFaction = "auto"
  end
  if type(db.profSelected) ~= "string" or db.profSelected == "" then
    db.profSelected = "alchemy"
  end
  if type(db.profSearch) ~= "string" then
    db.profSearch = ""
  end
  if db.profFilterUnconfirmed ~= true then
    db.profFilterUnconfirmed = false
  end
  if db.profFilterLearned ~= true then
    db.profFilterLearned = false
  end
  if type(db.profRole) ~= "string" then
    db.profRole = "any"
  end
  -- 0.16.0: crafting mats on the Professions tab, and in the row tooltip.
  -- A missing key is on. A saved false stays false.
  if db.profShowMats ~= true and db.profShowMats ~= false then
    db.profShowMats = true
  end
  if db.profMatsTip ~= true and db.profMatsTip ~= false then
    db.profMatsTip = true
  end
  return db
end

-- 0.3.42 (Tim Nov 30 18:32 EST): cooking role tags. Each cooking row in ProfDB
-- carries roles = letters taken only from the food's real buff text (Wowhead
-- Forever tooltip, else the Forever client spell text; research/
-- build_cooking_roles.py): H healer, T tank, P physical DPS, S spell DPS,
-- G general / leveling (plain health / mana food, or the experience bonus).
-- A buff that fits several roles has all of them. "" = no role in the text.
ns.PROF_ROLES = {
  { key = "any", label = "Any" },
  { key = "H", label = "Healer" },
  { key = "T", label = "Tank" },
  { key = "P", label = "Physical DPS" },
  { key = "S", label = "Spell DPS" },
  { key = "G", label = "General / leveling" },
  { key = "none", label = "Untagged" },
}

function ns.Prof_RoleLabel(key)
  for i = 1, #ns.PROF_ROLES do
    if ns.PROF_ROLES[i].key == key then return ns.PROF_ROLES[i].label end
  end
  return "Any"
end

function ns.Prof_Role()
  local db = rootDB()
  local k = db and db.profRole
  for i = 1, #ns.PROF_ROLES do
    if ns.PROF_ROLES[i].key == k then return k end
  end
  return "any"
end

function ns.Prof_SetRole(key)
  local db = ns.Prof_EnsureDB()
  if type(db) ~= "table" then return end
  db.profRole = key
end

-- Next / previous role filter (wraps).
function ns.Prof_StepRole(dir)
  local cur = ns.Prof_Role()
  local n = #ns.PROF_ROLES
  for i = 1, n do
    if ns.PROF_ROLES[i].key == cur then
      local j = ((i - 1 + (dir or 1)) % n) + 1
      ns.Prof_SetRole(ns.PROF_ROLES[j].key)
      return ns.PROF_ROLES[j].key
    end
  end
  ns.Prof_SetRole("any")
  return "any"
end

-- "Tank, Physical DPS" from "TP"; nil when the row has no role data.
function ns.Prof_RoleNames(roles)
  if type(roles) ~= "string" then return nil end
  local out = {}
  for i = 2, #ns.PROF_ROLES - 1 do
    local r = ns.PROF_ROLES[i]
    if roles:find(r.key, 1, true) then out[#out + 1] = r.label end
  end
  return table.concat(out, ", ")
end

function ns.Prof_RowHasRole(row, key)
  if not key or key == "any" then return true end
  local roles = row and row.roles
  if key == "none" then return type(roles) ~= "string" or roles == "" end
  return type(roles) == "string" and roles:find(key, 1, true) ~= nil
end

local function adopt(t)
  if type(t) ~= "table" then
    return false
  end
  catalog = t
  loaded = true
  loadErr = nil
  profFoldCache = {}
  return true
end

function ns.Prof_Load()
  if loaded and type(catalog) == "table" then
    return true
  end
  if type(ForeverPriceNotes_ProfDB) == "table" then
    return adopt(ForeverPriceNotes_ProfDB)
  end
  -- 0.3.44 (Claude review 0.3.43 finding 7, lesson 70): never LoadAddOn in combat.
  if ns.IsInCombat and ns.IsInCombat() then
    loadErr = "Profession data loads out of combat. Open the tab again after combat."
    return false
  end
  loadErr = nil
  local loaded, reason, pcallOk, pcallErr
  if ns.CallLoadAddOn then
    loaded, reason, pcallOk, pcallErr = ns.CallLoadAddOn(ns.PROF_DB_ADDON)
  else
    loadErr = "Profession data could not be loaded (no LoadAddOn)."
    return false
  end
  if type(ForeverPriceNotes_ProfDB) == "table" then
    return adopt(ForeverPriceNotes_ProfDB)
  end
  if not pcallOk then
    loadErr = pcallErr == "no LoadAddOn" and "Profession data could not be loaded (no LoadAddOn)."
      or "Profession data could not be loaded."
    return false
  end
  loadErr = ns.DataAddonFailMessage(ns.PROF_DB_ADDON, loaded, reason,
    "Profession data is not installed. The ForeverPriceNotes_ProfDB folder is missing.", "Profession data")
  return false
end

-- Test hook: inject a compact table (no LoadAddOn).
function ns.Prof_Inject(t)
  return adopt(t)
end

function ns.Prof_LoadError()
  return loadErr
end

-- 0.3.43 fold-in: recipe source text and its kind (trainer / vendor / drop /
-- quest / other) from the one store, RewardDB.learn[prof][#] (ns.ISRC.LearnText).
-- "Source loading" until the store is loaded (Professions tab open, out of combat).
local rowIndex = setmetatable({}, { __mode = "k" })
function ns.Prof_RowIndex(profId, row)
  local list = type(catalog) == "table" and type(catalog.recipes) == "table" and catalog.recipes[profId]
  if type(list) ~= "table" or type(row) ~= "table" then return nil end
  local m = rowIndex[list]
  if not m then
    m = {}
    for i = 1, #list do m[list[i]] = i end
    rowIndex[list] = m
  end
  return m[row]
end

function ns.Prof_LearnText(profId, row, i)
  i = i or ns.Prof_RowIndex(profId, row)
  if not ns.ISRC or not i then return "Source loading", nil end
  return ns.ISRC.LearnText(profId, i)
end

-- Out of combat only (lesson 7): the store the recipe source lines read.
function ns.Prof_LoadSources()
  if ns.IsInCombat and ns.IsInCombat() then return false end
  if ns.RW and ns.RW.Load and not (ns.RW.IsLoaded and ns.RW.IsLoaded()) then pcall(ns.RW.Load) end
  if ns.Quest_EnsureLoaded and not (ns.Quest_IsLoaded and ns.Quest_IsLoaded()) then pcall(ns.Quest_EnsureLoaded) end
  if ns.QW and ns.QW.EnsureSpawns and not (ns.QW.SpawnData and ns.QW.SpawnData()) then pcall(ns.QW.EnsureSpawns) end
  return ns.RW and ns.RW.IsLoaded and ns.RW.IsLoaded() or false
end

function ns.Prof_Catalog()
  if not loaded then
    ns.Prof_Load()
  end
  return catalog
end

function ns.Prof_Professions()
  local cat = ns.Prof_Catalog()
  if type(cat) ~= "table" or type(cat.profs) ~= "table" then
    return {}
  end
  return cat.profs
end

function ns.Prof_Selected()
  local db = ns.Prof_EnsureDB()
  return (db and db.profSelected) or "alchemy"
end

function ns.Prof_SetSelected(id)
  local db = ns.Prof_EnsureDB()
  if type(db) ~= "table" or type(id) ~= "string" then
    return
  end
  db.profSelected = id
end

function ns.Prof_Faction()
  local db = ns.Prof_EnsureDB()
  return (db and db.profFaction) or "auto"
end

function ns.Prof_SetFaction(mode)
  local db = ns.Prof_EnsureDB()
  if type(db) ~= "table" then
    return
  end
  if mode ~= "alliance" and mode ~= "horde" then
    mode = "auto"
  end
  db.profFaction = mode
end

function ns.Prof_PlayerFaction()
  if ns.Mining_PlayerFaction then
    local f = ns.Mining_PlayerFaction()
    if f == "alliance" or f == "horde" then
      return f
    end
  end
  -- UnitFactionGroup is safe and read-only; never write Blizzard globals.
  if type(UnitFactionGroup) == "function" then
    local ok, name = pcall(UnitFactionGroup, "player")
    if ok and type(name) == "string" then
      local low = string.lower(name)
      if low == "alliance" or low == "horde" then
        return low
      end
    end
  end
  return "alliance" -- Tim mainly plays Alliance; Auto falls back here if unknown
end

function ns.Prof_EffectiveFaction()
  local mode = ns.Prof_Faction()
  if mode == "alliance" or mode == "horde" then
    return mode
  end
  return ns.Prof_PlayerFaction()
end

local function facOK(letter, want)
  if not letter or letter == "N" or letter == "AH" or letter == "" then
    return true
  end
  if want == "alliance" then
    return letter == "A" or letter == "AH"
  end
  if want == "horde" then
    return letter == "H" or letter == "AH"
  end
  return true
end

function ns.Prof_MarkKey(kind, profId, idOrName)
  kind = kind or "r"
  profId = profId or ""
  idOrName = tostring(idOrName or "")
  return kind .. ":" .. profId .. ":" .. idOrName
end

function ns.Prof_GetMark(key)
  local db = ns.Prof_EnsureDB()
  if type(db) ~= "table" or type(db.profMarks) ~= "table" or type(key) ~= "string" then
    return nil
  end
  local v = db.profMarks[key]
  if v == "confirmed" or v == "hidden" then
    return v
  end
  return nil
end

function ns.Prof_SetMark(key, state)
  local db = ns.Prof_EnsureDB()
  if type(db) ~= "table" or type(key) ~= "string" then
    return
  end
  if type(db.profMarks) ~= "table" then
    db.profMarks = {}
  end
  if state ~= "confirmed" and state ~= "hidden" then
    db.profMarks[key] = nil
    return
  end
  db.profMarks[key] = state
end

function ns.Prof_IsPlayerConfirmed(key)
  return ns.Prof_GetMark(key) == "confirmed"
end

function ns.Prof_IsHidden(key)
  return ns.Prof_GetMark(key) == "hidden"
end

-- Display confirmed: catalog ok (Wowhead + one other) or the player marked it.
function ns.Prof_IsConfirmed(row, key)
  if type(row) == "table" and row.ok == 1 then
    return true
  end
  return ns.Prof_IsPlayerConfirmed(key)
end

function ns.Prof_Search()
  local db = ns.Prof_EnsureDB()
  return (db and db.profSearch) or ""
end

function ns.Prof_SetSearch(text)
  local db = ns.Prof_EnsureDB()
  if type(db) ~= "table" then
    return
  end
  if type(text) ~= "string" then
    text = ""
  end
  db.profSearch = text
end

local function profFold(hay)
  hay = tostring(hay or "")
  local f = profFoldCache[hay]
  if f then return f end
  f = ns.SearchNorm and ns.SearchNorm(hay) or string.lower(hay)
  profFoldCache[hay] = f
  return f
end

local function matchesSearch(hay, q)
  if not q or q == "" or (ns.SearchIsEmpty and ns.SearchIsEmpty(q)) then
    return true
  end
  hay = profFold(hay)
  q = ns.SearchQuery and ns.SearchQuery(q) or string.lower(q)
  if q == "" then return true end
  for word in string.gmatch(q, "%S+") do
    if not ((ns.SearchFindNorm and ns.SearchFindNorm(hay, word)) or string.find(hay, word, 1, true)) then
      return false
    end
  end
  return true
end

function ns.Prof_Tiers(profId)
  local cat = ns.Prof_Catalog()
  if type(cat) ~= "table" or type(cat.tiers) ~= "table" then
    return {}
  end
  return cat.tiers[profId] or {}
end

function ns.Prof_Specs(profId)
  local cat = ns.Prof_Catalog()
  if type(cat) ~= "table" or type(cat.specs) ~= "table" then
    return {}
  end
  return cat.specs[profId] or {}
end

local function trainerKey(profId, row)
  if row and row.id then
    return ns.Prof_MarkKey("t", profId, row.id)
  end
  return ns.Prof_MarkKey("t", profId, row and row.n or "")
end

local function recipeKey(profId, row)
  return ns.Prof_MarkKey("r", profId, row and row.n or "")
end

function ns.Prof_TrainerKey(profId, row)
  return trainerKey(profId, row)
end

function ns.Prof_RecipeKey(profId, row)
  return recipeKey(profId, row)
end

function ns.Prof_Trainers(profId, opts)
  opts = opts or {}
  local cat = ns.Prof_Catalog()
  if type(cat) ~= "table" or type(cat.trainers) ~= "table" then
    return {}
  end
  local list = cat.trainers[profId] or {}
  local want = opts.faction or ns.Prof_EffectiveFaction()
  local q = opts.search
  if q == nil then
    q = ns.Prof_Search()
  end
  local onlyUnc = opts.onlyUnconfirmed
  local out = {}
  for i = 1, #list do
    local row = list[i]
    local key = trainerKey(profId, row)
    if not ns.Prof_IsHidden(key) or opts.includeHidden then
      if facOK(row.f, want) then
        local hay = (row.n or "") .. " " .. (row.z or "") .. " " .. (row.job or "")
        if matchesSearch(hay, q) then
          local confirmed = ns.Prof_IsConfirmed(row, key)
          if not onlyUnc or not confirmed then
            out[#out + 1] = row
          end
        end
      end
    end
  end
  return out
end

function ns.Prof_Recipes(profId, opts)
  opts = opts or {}
  local cat = ns.Prof_Catalog()
  if type(cat) ~= "table" or type(cat.recipes) ~= "table" then
    return {}
  end
  local list = cat.recipes[profId] or {}
  local q = opts.search
  if q == nil then
    q = ns.Prof_Search()
  end
  local onlyUnc = opts.onlyUnconfirmed
  local onlyLearned = opts.onlyLearned
  local how = opts.how
  local role = opts.role
  local out = {}
  for i = 1, #list do
    local row = list[i]
    local key = recipeKey(profId, row)
    if not ns.Prof_IsHidden(key) or opts.includeHidden then
      -- 0.3.43 fold-in: where a recipe is learned lives in RewardDB.learn (ProfDB keeps no source text)
      local ltext, lhow = ns.Prof_LearnText(profId, row, i)
      local hay = (row.n or "") .. " " .. (ltext or "") .. " " .. (lhow or "")
      if matchesSearch(hay, q) then
        if not how or how == "all" or lhow == how then
          local confirmed = ns.Prof_IsConfirmed(row, key)
          if not onlyUnc or not confirmed then
            local isLearned = learned[string.lower(row.n or "")] == true
            if (not onlyLearned or isLearned) and ns.Prof_RowHasRole(row, role) then
              out[#out + 1] = row
            end
          end
        end
      end
    end
  end
  return out
end

-- Recipes per role for a profession (any filter off), for the status line and checks.
function ns.Prof_RoleCounts(profId)
  local cat = ns.Prof_Catalog()
  local list = (type(cat) == "table" and type(cat.recipes) == "table" and cat.recipes[profId]) or {}
  local out = { total = #list }
  for i = 2, #ns.PROF_ROLES do out[ns.PROF_ROLES[i].key] = 0 end
  for i = 1, #list do
    for j = 2, #ns.PROF_ROLES do
      local k = ns.PROF_ROLES[j].key
      if ns.Prof_RowHasRole(list[i], k) then out[k] = out[k] + 1 end
    end
  end
  return out
end

function ns.Prof_IsLearned(name)
  return learned[string.lower(name or "")] == true
end

function ns.Prof_NoteLearned(name)
  if type(name) == "string" and name ~= "" then
    learned[string.lower(name)] = true
  end
end

-- Read-only scan after the player has opened a profession window once.
-- Never calls OpenTradeSkill or CraftRecipe.
function ns.Prof_ScanLearned()
  local api = C_TradeSkillUI
  if type(api) ~= "table" then
    return
  end
  if type(api.GetRecipeInfo) ~= "function" then
    return
  end
  local ids
  if type(api.GetAllRecipeIDs) == "function" then
    local ok, res = pcall(api.GetAllRecipeIDs)
    if ok then
      ids = res
    end
  end
  if type(ids) ~= "table" then
    return
  end
  for i = 1, #ids do
    local ok, info = pcall(api.GetRecipeInfo, ids[i])
    if ok and type(info) == "table" and info.learned and type(info.name) == "string" then
      learned[string.lower(info.name)] = true
    end
  end
end

function ns.Prof_BindLearnedEvents()
  if evFrame then
    return
  end
  evFrame = CreateFrame("Frame")
  evFrame:RegisterEvent("TRADE_SKILL_SHOW")
  evFrame:RegisterEvent("TRADE_SKILL_DATA_SOURCE_CHANGED")
  evFrame:RegisterEvent("TRADE_SKILL_LIST_UPDATE")
  evFrame:SetScript("OnEvent", function(_, event)
    ns.Prof_ScanLearned()
    -- Scan while the profession window is open, even if Notes is closed.
    -- Paint only while the Professions tab is on screen.
    local visible = ns.ProfUI and ns.ProfUI.PanelVisible and ns.ProfUI.PanelVisible()
    local db = ns.Prof_EnsureDB and ns.Prof_EnsureDB()
    local want = not ns.ProfMats or not ns.ProfMats.WantsData or ns.ProfMats.WantsData(db)
    local combat = ns.IsInCombat and ns.IsInCombat()
    if ns.ProfMats and ns.ProfMats.ShouldScanEvent and ns.ProfMats.ShouldScanEvent(event, want, combat) then
      if ns.ProfMats.ScanLive then ns.ProfMats.ScanLive() end
    end
    if visible and ns.ProfUI and ns.ProfUI.Paint then
      ns.ProfUI.Paint()
    end
  end)
end

function ns.Prof_Counts(profId)
  local cat = ns.Prof_Catalog()
  local out = { trainers = 0, trainersConfirmed = 0, recipes = 0, recipesConfirmed = 0 }
  if type(cat) ~= "table" then
    return out
  end
  local t = (cat.trainers and cat.trainers[profId]) or {}
  local r = (cat.recipes and cat.recipes[profId]) or {}
  out.trainers = #t
  out.recipes = #r
  for i = 1, #t do
    if t[i].ok == 1 then
      out.trainersConfirmed = out.trainersConfirmed + 1
    end
  end
  for i = 1, #r do
    if r[i].ok == 1 then
      out.recipesConfirmed = out.recipesConfirmed + 1
    end
  end
  out.trainersUnconfirmed = out.trainers - out.trainersConfirmed
  out.recipesUnconfirmed = out.recipes - out.recipesConfirmed
  return out
end

function ns.Prof_ShowTrainerOnMap(row)
  if type(row) ~= "table" or not row.m or not row.x or not row.y then
    return false
  end
  if ns.Map_SetProfPins then
    ns.Map_SetProfPins({
      { mapID = row.m, x = row.x, y = row.y, name = row.n or "Trainer" },
    })
  end
  if ns.Map_ShowAt then
    ns.Map_ShowAt(row.m, row.x, row.y, true)
    return true
  end
  return false
end

-- Confirmation rule used by tests: catalog ok means Wowhead + one other.
function ns.Prof_CatalogConfirmed(row)
  return type(row) == "table" and row.ok == 1
end
