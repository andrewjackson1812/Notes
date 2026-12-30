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
local lastScanAt = 0
local trailPending = false
M.SCAN_GAP = 0.25
M.COMBAT_WAIT = "Mats load after combat"

local function inCombat()
  return ns.IsInCombat and ns.IsInCombat() or false
end

-- nil when the value is secret or the secret check itself fails.
-- The secret check runs first, matching the rest of the addon.
function M.Plain(v)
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
  local didLoad, reason, pcallOk, pcallErr
  if ns.CallLoadAddOn then
    didLoad, reason, pcallOk, pcallErr = ns.CallLoadAddOn(M.DB_ADDON)
  else
    loadErr = "Crafting mats could not be loaded (no LoadAddOn)."
    return false
  end
  if type(rawget(_G, "ForeverPriceNotes_ProfDBReagents")) == "table" then
    loaded = true
    loadErr = nil
    return true
  end
  if not pcallOk then
    loadErr = pcallErr == "no LoadAddOn" and "Crafting mats could not be loaded (no LoadAddOn)."
      or "Crafting mats could not be loaded."
    return false
  end
  local why = ns.DataAddonFailReason and ns.DataAddonFailReason(M.DB_ADDON, didLoad, reason) or reason
  if why == "DISABLED" then
    loadErr = ns.AddOnDisabledMessage(M.DB_ADDON)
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
  lastScanAt = 0
  trailPending = false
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
  lastScanAt = 0
  trailPending = false
end

-- Skill line ids from ProfDB. Used when the client names a tier ("Classic Tailoring")
-- instead of the profession. parentProfessionName is preferred over professionName.
M.SKILL_IDS = {
  [171] = "alchemy", [164] = "blacksmithing", [333] = "enchanting", [202] = "engineering",
  [182] = "herbalism", [165] = "leatherworking", [186] = "mining", [393] = "skinning",
  [197] = "tailoring", [185] = "cooking", [129] = "firstaid", [356] = "fishing",
}

function M.ProfIdForSkill(skill)
  skill = tonumber(skill)
  if not skill then return nil end
  if ns.Prof_Professions then
    local profs = ns.Prof_Professions()
    if type(profs) == "table" then
      for i = 1, #profs do
        local row = profs[i]
        if type(row) == "table" and tonumber(row.skill) == skill and type(row.id) == "string" then
          return row.id
        end
      end
    end
  end
  return M.SKILL_IDS[skill]
end

-- "Classic Tailoring" and "Tailoring" both become "tailoring". "First Aid" becomes "firstaid".
function M.NormalizeProfName(name)
  name = M.Plain(name)
  if type(name) ~= "string" or name == "" then return nil end
  local key = name:lower():gsub("%s+", "")
  if key:sub(1, 7) == "classic" and #key > 7 then
    key = key:sub(8)
  end
  if key == "" then return nil end
  return key
end

-- Base profession id first (parentProfessionID), then the tier id, then names.
-- A tier skill line must not win over the base profession on a non-English client.
function M.ProfKeyFromInfo(info)
  if type(info) ~= "table" then return nil end
  local parentId = tonumber(M.Plain(info.parentProfessionID))
  local byParent = M.ProfIdForSkill(parentId)
  if byParent then return byParent end
  local skill = tonumber(M.Plain(info.professionID) or M.Plain(info.profession) or M.Plain(info.skillLine))
  local bySkill = M.ProfIdForSkill(skill)
  if bySkill then return bySkill end
  local parent = M.NormalizeProfName(info.parentProfessionName)
  if parent then return parent end
  return M.NormalizeProfName(info.professionName)
end

-- Profession plus recipe name, so two professions that share a name do not clash.
-- "First Aid" and "firstaid" are the same key.
function M.LiveKey(prof, name)
  local p = type(prof) == "string" and prof:lower():gsub("%s+", "") or ""
  local n = type(name) == "string" and name:lower() or ""
  return p .. "\0" .. n
end

function M.NoteLive(prof, name, mats)
  if type(name) ~= "string" or name == "" or type(mats) ~= "table" or #mats == 0 then
    return false
  end
  local copy = {}
  for i = 1, #mats do
    local m = mats[i]
    if type(m) == "table" and tonumber(m.id) then
      local count = tonumber(m.count) or tonumber(m.qty) or 0
      count = math.floor(count + 0.5)
      copy[#copy + 1] = {
        id = tonumber(m.id),
        count = count,
        name = type(m.name) == "string" and m.name or nil,
      }
    end
  end
  if #copy == 0 then return false end
  liveByName[M.LiveKey(prof, name)] = copy
  return true
end

function M.Live(prof, name)
  if type(name) ~= "string" then return nil end
  return liveByName[M.LiveKey(prof, name)]
end

local function basicReagentType()
  local enum = rawget(_G, "Enum")
  if type(enum) == "table" and type(enum.CraftingReagentType) == "table" and enum.CraftingReagentType.Basic ~= nil then
    return enum.CraftingReagentType.Basic
  end
  return 1
end

-- Basic required slots only. Counts stay per craft: quantityRequired is not
-- divided by how many items the craft makes (CalcCache divides; we undo that
-- in FromCalcCache).
function M.ReagentsFromSchematic(schematic)
  local out = {}
  if type(schematic) ~= "table" then return out end
  local slots = schematic.reagentSlotSchematics
  if type(slots) ~= "table" then return out end
  local basic = basicReagentType()
  for i = 1, #slots do
    local slot = slots[i]
    if type(slot) == "table" then
      local hidden = M.Plain(slot.hiddenInCraftingForm)
      local required = M.Plain(slot.required)
      if required == nil then required = true end
      local rtype = M.Plain(slot.reagentType)
      local isBasic = (rtype == nil) or (rtype == basic)
      if hidden ~= true and required and isBasic then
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
          out[#out + 1] = { id = id, count = need, name = name }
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
  local prof
  if type(api.GetProfessionInfoByRecipeID) == "function" then
    local okP, pinfo = pcall(api.GetProfessionInfoByRecipeID, recipeID)
    if okP then prof = M.ProfKeyFromInfo(pinfo) end
  end
  if type(prof) ~= "string" and type(api.GetBaseProfessionInfo) == "function" then
    local okP, pinfo = pcall(api.GetBaseProfessionInfo)
    if okP then prof = M.ProfKeyFromInfo(pinfo) end
  end
  liveByName[M.LiveKey(prof, name)] = mats
  return true
end

function M.TrailPending()
  return trailPending == true
end

-- One trailing scan after a throttled call. A second skip does not schedule another.
function M.ArmScanTrail(wait)
  if trailPending then return false end
  trailPending = true
  local function fire()
    if not trailPending then return end
    trailPending = false
    if inCombat() then return end
    local n = M.ScanLive(true)
    if not n or n < 1 then return end
    local ui = ns.ProfUI
    if not (ui and ui.PanelVisible and ui.PanelVisible()) then return end
    if ui.QueueItemRepaint then ui.QueueItemRepaint()
    elseif ui.Paint then ui.Paint() end
  end
  local delay = tonumber(wait) or M.SCAN_GAP
  if delay < 0 then delay = 0 end
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    local ok = pcall(C_Timer.After, delay, fire)
    if ok then return true end
  end
  trailPending = false
  return false
end

-- Read the open profession window. Skipped in combat. Throttled to SCAN_GAP,
-- with one trailing scan so a list update that arrives during the gap is not
-- dropped. Does not call CalcCache. force skips the gap (the trailing timer).
-- Returns how many recipes gained a live reagent list (0 when the throttle skips).
function M.ScanLive(force)
  if inCombat() then return 0 end
  local now = 0
  if type(GetTime) == "function" then
    local okT, t = pcall(GetTime)
    if okT and tonumber(t) then now = tonumber(t) end
  end
  if not force and now > 0 then
    local allow, _, wait = M.ShouldRepaintItems(now, lastScanAt, M.SCAN_GAP)
    if not allow then
      M.ArmScanTrail(wait)
      return 0
    end
    lastScanAt = now
  elseif now > 0 then
    lastScanAt = now
  end
  local api = rawget(_G, "C_TradeSkillUI")
  if type(api) ~= "table" then return 0 end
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

-- CalcCache stores a per-item fraction (quantityRequired / qtyMade). The
-- Professions tab shows the per-craft count, so multiply back by qtyMade
-- and round to the nearest integer.
function M.FromCalcCache(itemId)
  itemId = tonumber(itemId)
  if not itemId or type(ns.calcCachedCraft) ~= "function" then return nil end
  local ok, regs, _, qtyMade = pcall(ns.calcCachedCraft, itemId)
  if not ok or type(regs) ~= "table" or #regs == 0 then return nil end
  qtyMade = tonumber(qtyMade) or 1
  if qtyMade < 1 then qtyMade = 1 end
  local mats = {}
  for i = 1, #regs do
    local r = regs[i]
    if type(r) == "table" and tonumber(r.id) then
      local name = r.name
      if type(name) ~= "string" or name == "" then name = nil end
      local qty = tonumber(r.qty) or tonumber(r.count) or 0
      mats[#mats + 1] = {
        id = tonumber(r.id),
        count = math.floor(qty * qtyMade + 0.5),
        name = name,
      }
    end
  end
  if #mats == 0 then return nil end
  return mats
end

-- CalcCache (open profession window) wins, then a live scan keyed by
-- profession and recipe name, then the static verified list.
-- source is "live", "static", or "none".
function M.Resolve(prof, index, name, itemId)
  local cached = M.FromCalcCache(itemId)
  if cached then return cached, "live" end
  if type(name) == "string" and name ~= "" then
    local live = liveByName[M.LiveKey(prof, name)]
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

-- "From game" when the profession window or CalcCache supplied the reagents.
-- "?" only for a static row that is flagged as one of the held conflicts.
function M.RowMark(source, conflict)
  if source == "live" then return "From game" end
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

function M.MissingLine()
  if inCombat() and type(loadErr) == "string" and loadErr:find("out of combat", 1, true) then
    return M.COMBAT_WAIT
  end
  return M.NOT_KNOWN
end

function M.MatTip(mat, name, have)
  local line = M.MatText(mat, name)
  if have ~= nil then
    local label = M.BagLabel(type(mat) == "table" and (mat.count or mat.qty) or 0, have)
    if label then line = line .. "  (" .. label .. " in bags)" end
  end
  return line
end

-- Left edge of the mat name. 32 when the icon is shown (icon at 16, 12 wide,
-- 4 px gap). 16 when the icon is hidden, so the name does not sit on the icon.
function M.MatTextLeft(iconShown)
  if iconShown then return 32 end
  return 16
end

function M.WantsData(db)
  return M.ShowMats(db) or M.ShowMatsTip(db)
end

-- Turning mats on while the tab is already open. "loaded" means Load and
-- ScanLive ran. "combat" means they were refused until combat ends. "off"
-- and "closed" do nothing.
function M.RefreshIfShown(shown, db)
  if shown ~= true then return "closed" end
  if not M.WantsData(db) then return "off" end
  if inCombat() then
    M.Load()
    return "combat"
  end
  M.Load()
  M.ScanLive()
  return "loaded"
end

-- Trade-skill events scan even when Notes is closed. Combat and both toggles
-- off do not. Other events do not.
function M.ShouldScanEvent(event, wants, combat)
  if combat then return false end
  if wants == false then return false end
  return event == "TRADE_SKILL_SHOW" or event == "TRADE_SKILL_LIST_UPDATE"
    or event == "TRADE_SKILL_DATA_SOURCE_CHANGED"
end

-- Right-click on a mat line. Left-clicks stay on the line (the tooltip).
function M.ForwardRightClick(button, click)
  if button ~= "RightButton" or type(click) ~= "function" then return false end
  click("RightButton")
  return true
end

function M.RecipeClickHint(hasItem)
  if hasItem then
    return "Right-click: Mark confirmed / Not here (hide) / Reset / share"
  end
  return "Right-click: Mark confirmed / Not here (hide) / Reset"
end

function M.MatsLine(mats, nameFn)
  if type(mats) ~= "table" or #mats == 0 then return M.MissingLine() end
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

-- Right-click. A recipe or trainer key opens the mark menu (that menu already
-- paints Whisper / Party / Guild). Share runs only when there is an item and
-- no key. share(frame, button, id) is ns.ItemShare_OnRowClick.
-- Returns true when the share menu opened.
function M.OnRowClick(frame, button, id, share, key)
  if button ~= "RightButton" then return false end
  if key then return false end
  if not id or type(share) ~= "function" then return false end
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
