-- Notes 0.16.0: crafting materials for the Professions tab.
-- Pure Lua 5.1. The reagent tables live in ForeverPriceNotes_ProfDBReagents
-- and load out of combat only. A profession window that is open wins over
-- the static list (CalcCache first, then a scan of C_TradeSkillUI).

local _, ns = ...
local M = {}
ns.ProfMats = M

M.DB_ADDON = "ForeverPriceNotes_ProfDBReagents"
M.LINE_H = 16
M.MAT_H = 14
M.NOT_KNOWN = "Mats: not known yet"

local loaded, loadErr, retryArmed
local liveByName = {}

local function inCombat()
  return ns.IsInCombat and ns.IsInCombat() or false
end

-- nil when the value is secret or the secret check itself fails.
function M.Plain(v)
  if v == nil then return nil end
  local sec = rawget(_G, "issecretvalue")
  if type(sec) == "function" then
    local ok, secret = pcall(sec, v)
    if not ok or secret == true then return nil end
  end
  return v
end

function M.LoadError()
  return loadErr
end

function M.IsLoaded()
  return loaded == true and type(rawget(_G, "ForeverPriceNotes_ProfDBReagents")) == "table"
end

function M.DB()
  local t = rawget(_G, "ForeverPriceNotes_ProfDBReagents")
  if type(t) == "table" then return t end
  return nil
end

function M.Names()
  local t = rawget(_G, "ForeverPriceNotes_ProfDBReagentNames")
  if type(t) == "table" then return t end
  return nil
end

-- A table already in memory is used even during combat (no LoadAddOn).
function M.Load()
  if M.IsLoaded() then
    loadErr = nil
    return true
  end
  if type(rawget(_G, "ForeverPriceNotes_ProfDBReagents")) == "table" then
    loaded = true
    loadErr = nil
    return true
  end
  if inCombat() then
    loadErr = "Crafting mats load out of combat. Open the Professions tab again after combat."
    return false
  end
  loadErr = nil
  local ok, res
  if C_AddOns and C_AddOns.LoadAddOn then
    ok, res = pcall(C_AddOns.LoadAddOn, M.DB_ADDON)
  elseif LoadAddOn then
    ok, res = pcall(LoadAddOn, M.DB_ADDON)
  else
    loadErr = "Crafting mats could not be loaded (no LoadAddOn)."
    return false
  end
  if type(rawget(_G, "ForeverPriceNotes_ProfDBReagents")) == "table" then
    loaded = true
    loadErr = nil
    return true
  end
  if not ok then
    loadErr = "Crafting mats could not be loaded."
    return false
  end
  loadErr = "Crafting mats are not installed. The ForeverPriceNotes_ProfDBReagents folder is missing."
  return false
end

-- One PLAYER_REGEN_ENABLED callback after a combat refusal.
-- Fires only once. The ready function decides whether the tab is still open.
function M.ArmCombatRetry(register, onReady)
  if retryArmed then return true end
  if type(register) ~= "function" then return false end
  local matsWait = type(loadErr) == "string" and loadErr:find("out of combat", 1, true) ~= nil
  local profErr = ns.Prof_LoadError and ns.Prof_LoadError() or nil
  local profWait = type(profErr) == "string" and profErr:find("out of combat", 1, true) ~= nil
  if not matsWait and not profWait then return false end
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

function M.RetryArmed()
  return retryArmed == true
end

-- The retry may repaint only while the Professions tab is the one showing
-- and the Notes window is still open. It must not open a closed window.
function M.RetryStillCurrent(shown, windowOpen)
  return shown == true and windowOpen == true
end

function M.RunRetry(state, loadFn, paintFn)
  state = type(state) == "table" and state or {}
  if not M.RetryStillCurrent(state.shown, state.windowOpen) then
    return false
  end
  if type(loadFn) == "function" then loadFn() end
  if type(paintFn) == "function" then paintFn() end
  return true
end

function M.Reset()
  loaded, loadErr, retryArmed = nil, nil, false
  liveByName = {}
end

-- "itemID:count,itemID:count" -> { {id=, count=}, ... }. Broken pairs are skipped.
function M.Parse(str)
  local out = {}
  if type(str) ~= "string" or str == "" then return out end
  for part in str:gmatch("[^,]+") do
    local id, count = part:match("^(%d+):(%d+)$")
    if id then
      out[#out + 1] = { id = tonumber(id), count = tonumber(count) }
    end
  end
  return out
end

function M.CountText(n)
  n = tonumber(n)
  if not n then return "?" end
  if n < 0 then n = 0 end
  if n == math.floor(n) then return tostring(math.floor(n)) end
  return tostring(n)
end

function M.Static(prof, index)
  local db = M.DB()
  if not db or type(prof) ~= "string" then return nil end
  local list = db[prof]
  index = tonumber(index)
  if type(list) ~= "table" or not index then return nil end
  local raw = list[index]
  if type(raw) ~= "string" or raw == "" then return nil end
  local mats = M.Parse(raw)
  if #mats == 0 then return nil end
  return mats
end

function M.ClearLive()
  liveByName = {}
end

function M.NoteLive(name, mats)
  if type(name) ~= "string" or name == "" or type(mats) ~= "table" or #mats == 0 then
    return false
  end
  local copy = {}
  for i = 1, #mats do
    local m = mats[i]
    if type(m) == "table" and tonumber(m.id) then
      copy[#copy + 1] = {
        id = tonumber(m.id),
        count = tonumber(m.count) or tonumber(m.qty) or 0,
        name = type(m.name) == "string" and m.name or nil,
      }
    end
  end
  if #copy == 0 then return false end
  liveByName[name:lower()] = copy
  return true
end

function M.Live(name)
  if type(name) ~= "string" then return nil end
  return liveByName[name:lower()]
end

-- Basic reagent slots from a profession-window schematic. Same quantities
-- CalcCache stores: quantityRequired divided by how many the craft makes.
function M.ReagentsFromSchematic(schematic)
  local out = {}
  if type(schematic) ~= "table" then return out end
  local slots = schematic.reagentSlotSchematics
  if type(slots) ~= "table" then return out end
  local made = tonumber(M.Plain(schematic.quantityMin))
  if not made or made < 1 then made = tonumber(M.Plain(schematic.quantityMax)) end
  if not made or made < 1 then made = 1 end
  for i = 1, #slots do
    local slot = slots[i]
    if type(slot) == "table" and slot.hiddenInCraftingForm ~= true then
      local required = slot.required
      if required == nil then required = true end
      if required then
        local need = tonumber(M.Plain(slot.quantityRequired)) or 0
        local reagents = slot.reagents
        local first = type(reagents) == "table" and reagents[1] or nil
        local id, name
        if type(first) == "table" then
          id = tonumber(M.Plain(first.itemID))
          name = M.Plain(first.name or first.itemName)
          if type(name) ~= "string" or name == "" then name = nil end
        end
        if id and need > 0 then
          out[#out + 1] = { id = id, count = need / made, name = name }
        end
      end
    end
  end
  return out
end

local function matsFromInfoList(list)
  local out = {}
  if type(list) ~= "table" then return out end
  for i = 1, #list do
    local r = list[i]
    if type(r) == "table" then
      local id = tonumber(M.Plain(r.itemID or r.id))
      local count = tonumber(M.Plain(r.count or r.qty or r.quantityRequired))
      local name = M.Plain(r.name)
      if type(name) ~= "string" or name == "" then name = nil end
      if id and count and count > 0 then
        out[#out + 1] = { id = id, count = count, name = name }
      end
    end
  end
  return out
end

function M.CaptureRecipe(api, recipeID)
  recipeID = tonumber(M.Plain(recipeID))
  if not recipeID or type(api) ~= "table" or type(api.GetRecipeInfo) ~= "function" then
    return false
  end
  local ok, info = pcall(api.GetRecipeInfo, recipeID)
  if not ok or type(info) ~= "table" then return false end
  local name = M.Plain(info.name)
  if type(name) ~= "string" or name == "" then return false end
  local mats
  if type(api.GetRecipeSchematic) == "function" then
    local okS, schematic = pcall(api.GetRecipeSchematic, recipeID, false)
    if okS then mats = M.ReagentsFromSchematic(schematic) end
  end
  if not mats or #mats == 0 then
    mats = matsFromInfoList(info.reagents)
  end
  if not mats or #mats == 0 then return false end
  liveByName[name:lower()] = mats
  return true
end

-- Read the open profession window. Skipped in combat. Returns how many
-- recipes gained a live reagent list.
function M.ScanLive()
  if inCombat() then return 0 end
  local api = rawget(_G, "C_TradeSkillUI")
  if type(api) ~= "table" then return 0 end
  if type(ns.calcScanOpenProfession) == "function" then
    pcall(ns.calcScanOpenProfession)
  end
  local ids
  if type(api.GetFilteredRecipeIDs) == "function" then
    local ok, res = pcall(api.GetFilteredRecipeIDs)
    if ok and type(res) == "table" then ids = res end
  end
  if type(ids) ~= "table" and type(api.GetAllRecipeIDs) == "function" then
    local ok, res = pcall(api.GetAllRecipeIDs)
    if ok and type(res) == "table" then ids = res end
  end
  if type(ids) ~= "table" then return 0 end
  local n = 0
  for i = 1, #ids do
    if M.CaptureRecipe(api, ids[i]) then n = n + 1 end
  end
  return n
end

function M.FromCalcCache(itemId)
  itemId = tonumber(itemId)
  if not itemId or type(ns.calcCachedCraft) ~= "function" then return nil end
  local ok, regs = pcall(ns.calcCachedCraft, itemId)
  if not ok or type(regs) ~= "table" or #regs == 0 then return nil end
  local mats = {}
  for i = 1, #regs do
    local r = regs[i]
    if type(r) == "table" and tonumber(r.id) then
      local name = r.name
      if type(name) ~= "string" or name == "" then name = nil end
      mats[#mats + 1] = {
        id = tonumber(r.id),
        count = tonumber(r.qty) or tonumber(r.count) or 0,
        name = name,
      }
    end
  end
  if #mats == 0 then return nil end
  return mats
end

-- CalcCache (open profession window) wins, then a live scan by recipe name,
-- then the static verified list. source is "live", "static", or "none".
function M.Resolve(prof, index, name, itemId)
  local cached = M.FromCalcCache(itemId)
  if cached then return cached, "live" end
  if type(name) == "string" and name ~= "" then
    local live = liveByName[name:lower()]
    if live then return live, "live" end
  end
  local static = M.Static(prof, index)
  if static then return static, "static" end
  return nil, "none"
end

-- Held conflicts are not shipped. A later in-game check can set
-- conflicts[prof][index] = true to mark a static row with "?".
M.conflicts = {}

function M.IsConflict(prof, index)
  local t = type(prof) == "string" and M.conflicts[prof] or nil
  index = tonumber(index)
  return type(t) == "table" and index and t[index] == true or false
end

-- "Live" when the profession window supplied the reagents. "?" only for a
-- static row that is flagged as one of the held conflicts.
function M.RowMark(source, conflict)
  if source == "live" then return "Live" end
  if source == "static" and conflict then return "?" end
  return nil
end

function M.ItemName(id)
  id = tonumber(id)
  if not id then return nil end
  if not inCombat() then
    local item = rawget(_G, "C_Item")
    local fn = type(item) == "table" and item.GetItemNameByID or nil
    if type(fn) == "function" then
      local ok, name = pcall(fn, id)
      name = ok and M.Plain(name) or nil
      if type(name) == "string" and name ~= "" then return name end
    end
    if type(rawget(_G, "GetItemInfo")) == "function" then
      local ok, name = pcall(_G.GetItemInfo, id)
      name = ok and M.Plain(name) or nil
      if type(name) == "string" and name ~= "" then return name end
    end
  end
  local names = M.Names()
  local saved = names and names[id]
  if type(saved) == "string" and saved ~= "" then return saved end
  return nil
end

function M.ItemIcon(id)
  if inCombat() then return nil end
  id = tonumber(id)
  if not id then return nil end
  local item = rawget(_G, "C_Item")
  local fn = type(item) == "table" and item.GetItemIconByID or nil
  if type(fn) ~= "function" then fn = rawget(_G, "GetItemIcon") end
  if type(fn) ~= "function" then return nil end
  local ok, icon = pcall(fn, id)
  if not ok then return nil end
  icon = M.Plain(icon)
  if type(icon) == "number" or (type(icon) == "string" and icon ~= "") then return icon end
  return nil
end

-- Bags only, out of combat. nil when the count is missing or secret, so the
-- row hides the bag number instead of showing a wrong 0.
function M.BagCount(id)
  if inCombat() then return nil end
  id = tonumber(id)
  if not id then return nil end
  local fn
  local item = rawget(_G, "C_Item")
  if type(item) == "table" and type(item.GetItemCount) == "function" then
    fn = item.GetItemCount
  elseif type(rawget(_G, "GetItemCount")) == "function" then
    fn = _G.GetItemCount
  else
    return nil
  end
  local ok, n = pcall(fn, id)
  if not ok then return nil end
  n = tonumber(M.Plain(n))
  if not n then return nil end
  if n < 0 then n = 0 end
  return math.floor(n)
end

-- have text and whether the player has enough. nil text hides the bag count.
function M.BagLabel(need, have)
  if have == nil then return nil, nil end
  have = tonumber(have)
  if not have then return nil, nil end
  need = tonumber(need) or 0
  return tostring(math.floor(have)), have >= need
end

function M.MatText(mat, name)
  if type(mat) ~= "table" then return "?x ?" end
  if type(name) ~= "string" or name == "" then name = "?" end
  local count = mat.count
  if count == nil then count = mat.qty end
  return M.CountText(count) .. "x " .. name
end

function M.MatsLine(mats, nameFn)
  if type(mats) ~= "table" or #mats == 0 then return M.NOT_KNOWN end
  local parts = {}
  for i = 1, #mats do
    local mat = mats[i]
    local name = type(mat) == "table" and mat.name or nil
    if (type(name) ~= "string" or name == "") and type(nameFn) == "function" and type(mat) == "table" then
      name = nameFn(mat.id)
    end
    parts[#parts + 1] = M.MatText(mat, name)
  end
  return "Mats: " .. table.concat(parts, ", ")
end

-- Right-click on a row that has an item id is the share path.
-- share(frame, button, id) is ns.ItemShare_OnRowClick.
function M.OnRowClick(frame, button, id, share)
  if button ~= "RightButton" or not id or type(share) ~= "function" then
    return false
  end
  return share(frame, button, id) and true or false
end

function M.ShowMats(db)
  if type(db) ~= "table" then return true end
  return db.profShowMats ~= false
end

function M.ShowMatsTip(db)
  if type(db) ~= "table" then return true end
  return db.profMatsTip ~= false
end

-- "mats on|off" and "matstip on|off". An empty word flips the saved value.
function M.ApplySlash(db, rest)
  if type(db) ~= "table" then return nil end
  rest = type(rest) == "string" and rest:lower() or ""
  local which, word = rest:match("^(%S+)%s*(%S*)")
  local key
  if which == "mats" then key = "profShowMats"
  elseif which == "matstip" then key = "profMatsTip"
  else return nil end
  if word == "on" then db[key] = true
  elseif word == "off" then db[key] = false
  elseif word == "" or word == nil then db[key] = (db[key] == false)
  else return nil end
  return which, db[key] == true
end

function M.Normalize(db)
  if type(db) ~= "table" then return db end
  if db.profShowMats ~= true and db.profShowMats ~= false then db.profShowMats = true end
  if db.profMatsTip ~= true and db.profMatsTip ~= false then db.profMatsTip = true end
  return db
end

-- Expanded recipe rows are taller, so fewer of them fit. A row with no mat
-- lines still keeps one detail line ("not known yet") while it is open.
function M.RowHeight(expanded, matCount, show)
  if not show or not expanded then return M.LINE_H end
  local n = tonumber(matCount) or 0
  if n < 1 then n = 1 end
  return M.LINE_H + n * M.MAT_H
end

-- Entry-index window for a variable-height list.
-- Returns offset, maxOffset, visibleCount. offset is 0-based.
function M.ListWindow(heights, viewH, offset)
  viewH = tonumber(viewH) or 0
  if viewH < 1 then viewH = 1 end
  local n = type(heights) == "table" and #heights or 0
  offset = tonumber(offset) or 0
  if offset < 0 then offset = 0 end
  local maxOff = 0
  if n > 0 then
    local acc = 0
    maxOff = n
    for i = n, 1, -1 do
      local h = tonumber(heights[i]) or 1
      if h < 1 then h = 1 end
      if acc > 0 and (acc + h) > viewH then
        maxOff = i
        break
      end
      acc = acc + h
      maxOff = i - 1
    end
    if maxOff < 0 then maxOff = 0 end
    if maxOff > n then maxOff = n end
  end
  if offset > maxOff then offset = maxOff end
  local visible, used = 0, 0
  local i = offset + 1
  while i <= n do
    local h = tonumber(heights[i]) or 1
    if h < 1 then h = 1 end
    if used > 0 and (used + h) > viewH then break end
    used = used + h
    visible = visible + 1
    i = i + 1
    if used >= viewH then break end
  end
  if visible < 1 and n > 0 then visible = 1 end
  return offset, maxOff, visible
end

-- Grow the row pool up to the number of rows on screen. Never shrinks.
function M.PoolNeed(have, visible)
  have = tonumber(have) or 0
  visible = tonumber(visible) or 0
  if visible < 1 then return have end
  if have >= visible then return have end
  return visible
end

-- True when enough time has passed. The third value is the wait for a
-- trailing repaint so the last item-info batch is not dropped.
function M.ShouldRepaintItems(now, last, gap)
  now = tonumber(now) or 0
  last = tonumber(last) or -100000
  gap = tonumber(gap) or 0.1
  local wait = (last + gap) - now
  if wait > 0 then return false, last, wait end
  return true, now, 0
end
