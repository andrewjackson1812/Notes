-- Notes 0.20.14: keep the Notes window place across close, /reload, and logout.
-- Default ON (Tim, Jan 2, 2027). Off restores the 0.3.48 clean open.
-- Pure validation plus small save/restore hooks. No protected frames.
local _, ns = ...

ns.KEEP_PLACE_DEFAULT = true
ns.KEEP_PLACE_SEARCH_MAX = 100 -- saved search is cut here; the box itself still allows 80 typed letters
ns.KEEP_PLACE_KEY_CAP = 500

local VIEWS = {
  notes = true, Quests = true, Sessions = true, Mining = true, AH = true,
  Prof = true, Settings = true, GearPlan = true, Tier = true, PvP = true, Errors = true,
}
local STATUS = { All = true, Remaining = true, ["In log"] = true, Completed = true }
local CHIP = {
  All = true, Normal = true, Dungeon = true, Raid = true, Class = true,
  Attune = true, Profession = true, Elite = true,
}
local FACTION_STEP = { auto = true, Alliance = true, Horde = true, both = true }
local PROF_STEP_WORD = { auto = true, any = true, none = true }
local PROF_SKILL = {
  [171] = true, [164] = true, [333] = true, [202] = true, [182] = true, [165] = true,
  [186] = true, [393] = true, [197] = true, [185] = true, [129] = true, [356] = true,
}
local RW_CAT = {
  any = true, armor = true, weapon = true, recipe = true, container = true,
  consumable = true, trade = true, projectile = true, quest = true, other = true,
}
local TIER_CLASS = {
  DRUID = true, HUNTER = true, MAGE = true, PALADIN = true, PRIEST = true,
  ROGUE = true, SHAMAN = true, WARLOCK = true, WARRIOR = true,
}
local TIER_KEY = { t0 = true, t05 = true, t1 = true }

local function dbNow()
  return _G.ForeverPriceNotesDB
end

function ns.KeepPlace_On()
  local db = dbNow()
  if type(db) ~= "table" then return ns.KEEP_PLACE_DEFAULT == true end
  if db.keepPlace == true then return true end
  if db.keepPlace == false then return false end
  return ns.KEEP_PLACE_DEFAULT == true
end

local function copyTrueKeys(src)
  local out, n = {}, 0
  if type(src) ~= "table" then return out end
  for k, v in pairs(src) do
    if type(k) == "string" and v == true then
      n = n + 1
      if n > ns.KEEP_PLACE_KEY_CAP then break end
      out[k] = true
    end
  end
  return out
end

local function questExists(id)
  id = tonumber(id)
  if not id then return nil, false end
  if ns.Quest_IsLoaded and ns.Quest_IsLoaded() then
    if ns.Quest_Get and ns.Quest_Get(id) then return id, true end
    return nil, true
  end
  -- QuestDB is not loaded yet (combat, or first open). Keep the id pending.
  return id, false
end

local function factionExists(fid)
  fid = tonumber(fid)
  if not fid then return nil end
  if ns.Quest_IsLoaded and ns.Quest_IsLoaded() then
    local data = ns.Quest_Data and ns.Quest_Data()
    if data and type(data.fac) == "table" and data.fac[fid] then return fid end
    if ns.Quest_FactionName then
      local name = ns.Quest_FactionName(fid)
      if type(name) == "string" and name ~= "" and not name:find("^faction ") then return fid end
    end
    return nil
  end
  return fid
end

local function viewCharExists(key, db)
  if type(key) ~= "string" or key == "" then return nil end
  if ns.Quests_MyCharKey then
    local me = ns.Quests_MyCharKey()
    if me and key == me then return key end
  end
  if ns.QP and ns.QP.Chars then
    local list = ns.QP.Chars(db, nil)
    for i = 1, #list do
      if list[i].key == key then return key end
    end
  end
  return nil
end

local function normProfStep(v)
  if type(v) == "string" and PROF_STEP_WORD[v] then return v end
  local n = tonumber(v)
  if n and PROF_SKILL[n] then return n end
  return "auto"
end

local function normTierOpts(opts)
  local out = {}
  if type(opts) ~= "table" then return out end
  for k, v in pairs(opts) do
    if type(k) == "string" then
      local cls, tier = k:match("^([A-Z]+):(%w+)$")
      if cls and TIER_CLASS[cls] and TIER_KEY[tier] and (type(v) == "string" or type(v) == "number") then
        out[k] = v
      end
    end
  end
  return out
end

local function normQuests(q, db)
  if type(q) ~= "table" then q = {} end
  local search = q.search
  if type(search) ~= "string" then search = "" end
  if #search > ns.KEEP_PLACE_SEARCH_MAX then
    search = search:sub(1, ns.KEEP_PLACE_SEARCH_MAX)
  end
  local status = STATUS[q.status] and q.status or "All"
  local chip = CHIP[q.chip] and q.chip or "All"
  local other = q.other == true
  local factionStep = FACTION_STEP[q.factionStep] and q.factionStep or "auto"
  local profStep = normProfStep(q.profStep)
  local selected = questExists(q.selected)
  local chainAnchor = questExists(q.chainAnchor)
  local offset = tonumber(q.offset)
  if not offset or offset ~= offset or offset < 0 then offset = 0 end
  offset = math.floor(offset)
  local rw = type(q.rw) == "table" and q.rw or {}
  local cat = rw.cat
  if type(cat) ~= "string" or not RW_CAT[cat] then cat = "any" end
  return {
    search = search,
    status = status,
    chip = chip,
    other = other,
    factionStep = factionStep,
    profStep = profStep,
    repFid = factionExists(q.repFid),
    rw = {
      cat = cat,
      sub = type(rw.sub) == "string" and rw.sub or nil,
      slot = type(rw.slot) == "string" and rw.slot or nil,
      bis = rw.bis == true,
      cls = type(rw.cls) == "string" and rw.cls or (type(rw.cls) == "number" and rw.cls or nil),
      spec = (type(rw.spec) == "string" or type(rw.spec) == "number") and rw.spec or nil,
    },
    open = copyTrueKeys(q.open),
    searchClosed = copyTrueKeys(q.searchClosed),
    searchZones = copyTrueKeys(q.searchZones),
    selected = selected,
    chainAnchor = chainAnchor,
    offset = offset,
    viewChar = viewCharExists(q.viewChar, db),
  }
end

local function pvpVisible(db)
  if ns.PvP and ns.PvP.TabVisible then
    local ok, vis = pcall(ns.PvP.TabVisible, db)
    if ok then return vis == true end
  end
  return true
end

function ns.KeepPlace_Normalize(db)
  if type(db) ~= "table" then return db end
  if db.keepPlace ~= true and db.keepPlace ~= false then
    db.keepPlace = nil -- missing or invalid: KeepPlace_On uses the default
  end
  -- Off: do not write or clear db.place, including validation fields.
  if db.keepPlace == false then return db end
  if db.place ~= nil and type(db.place) ~= "table" then
    db.place = nil
    return db
  end
  if type(db.place) ~= "table" then return db end
  local p = db.place
  local view = p.view
  if type(view) ~= "string" or not VIEWS[view] then view = "notes" end
  if view == "PvP" and not pvpVisible(db) then view = "notes" end
  p.view = view
  p.quests = normQuests(p.quests, db)
  if p.sessionsView ~= "detail" then p.sessionsView = "list" end
  local sid = tonumber(p.sessionsDetailId)
  p.sessionsDetailId = sid
  local tier = type(p.tier) == "table" and p.tier or {}
  local toff = tonumber(tier.offset)
  if not toff or toff ~= toff or toff < 0 then toff = 0 end
  p.tier = {
    cls = (type(tier.cls) == "string" and TIER_CLASS[tier.cls]) and tier.cls or nil,
    tier = (type(tier.tier) == "string" and TIER_KEY[tier.tier]) and tier.tier or nil,
    opts = normTierOpts(tier.opts),
    offset = math.floor(toff),
  }
  local map = type(p.map) == "table" and p.map or {}
  local shownFor = questExists(map.shownFor)
  p.map = { shownFor = shownFor }
  return db
end

function ns.KeepPlace_Save()
  -- Window build hides views before the first restore. Saving then would
  -- overwrite the place loaded from SavedVariables.
  if ns.KeepPlace_Ready ~= true then return end
  -- Off: leave the last place saved while the option was on. Reopen still
  -- lands on Notes and Quests still starts clean.
  if not ns.KeepPlace_On() then return end
  local db = dbNow()
  if type(db) ~= "table" then return end
  local covered, name = false, nil
  if ns.Views_NotesCovered then covered, name = ns.Views_NotesCovered() end
  local view = (covered and name) or "notes"
  local place = type(db.place) == "table" and db.place or {}
  place.view = view
  -- Only rewrite a view's saved section after that view's live state has been
  -- loaded or applied this session. Otherwise a save from Sessions or Tier
  -- would replace Quests, viewChar, and the other untouched views with defaults.
  if ns.Quests_PlaceLive and ns.Quests_PlaceLive() and ns.Quests_SavePlace then
    place.quests = ns.Quests_SavePlace()
    if ns.Quests_MapShownFor then
      place.map = { shownFor = ns.Quests_MapShownFor() }
    end
  end
  if ns.Sessions_PlaceLive and ns.Sessions_PlaceLive() and ns.Sessions_SavePlace then
    local sessionsView, detailId = ns.Sessions_SavePlace()
    place.sessionsView = sessionsView
    place.sessionsDetailId = detailId
  end
  if ns.Tier_PlaceLive and ns.Tier_PlaceLive() and ns.Tier_SavePlace then
    place.tier = ns.Tier_SavePlace()
  end
  db.place = place
end

function ns.KeepPlace_RestoreView()
  if not ns.KeepPlace_On() then return nil end
  local db = dbNow()
  if type(db) ~= "table" or type(db.place) ~= "table" then return "notes" end
  local view = db.place.view
  if type(view) ~= "string" or not VIEWS[view] then return "notes" end
  if view == "PvP" and not pvpVisible(db) then return "notes" end
  return view
end

function ns.KeepPlace_Quests()
  local db = dbNow()
  if type(db) ~= "table" or type(db.place) ~= "table" then return nil end
  local q = db.place.quests
  if type(q) ~= "table" then return nil end
  return q
end

function ns.KeepPlace_Set(on)
  local db = dbNow()
  if type(db) ~= "table" then return ns.KeepPlace_On() end
  if on == true then db.keepPlace = true
  elseif on == false then db.keepPlace = false end
  return ns.KeepPlace_On()
end
