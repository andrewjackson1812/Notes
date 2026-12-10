-- ForeverPriceNotes 0.3.21: resolve item names from the client when the
-- baked table does not have them. Display only. Never rewrites note text.
--
-- APIs (each pcall'd; secrets dropped):
--   C_Item.GetItemNameByID
--   C_Item.GetItemName
--   C_Item.GetItemInfo / GetItemInfo (1st return)
--   C_Item.RequestLoadItemDataByID (when present)
--   Item:CreateFromItemID + ContinueOnItemLoad
--   GET_ITEM_INFO_RECEIVED (same event GoldTracker already uses)
--
-- QuestDB is a compact quest database and has no item-id name table
-- (Guardian Gloves is not in it), so it is not used as a name source.

local _, ns = ...

local pending = {}
local evFrame

local function plain(v)
  if v == nil then return nil end
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local function firstString(...)
  local n = select("#", ...)
  for i = 1, n do
    local v = plain(select(i, ...))
    if type(v) == "string" and v ~= "" and not (ns.calcIsPlaceholderName and ns.calcIsPlaceholderName(v)) then
      return v
    end
  end
  return nil
end

function ns.lookupItemName(itemId)
  itemId = tonumber(itemId)
  if not itemId then return nil end
  local ci = _G.C_Item
  if type(ci) == "table" then
    if type(ci.GetItemNameByID) == "function" then
      local ok, name = pcall(ci.GetItemNameByID, itemId)
      if ok then
        name = firstString(name)
        if name then return name end
      end
    end
    if type(ci.GetItemName) == "function" then
      local ok, name = pcall(ci.GetItemName, itemId)
      if ok then
        name = firstString(name)
        if name then return name end
      end
    end
    if type(ci.GetItemInfo) == "function" then
      local ok, name = pcall(ci.GetItemInfo, itemId)
      if ok then
        name = firstString(name)
        if name then return name end
      end
    end
  end
  local gi = _G.GetItemInfo
  if type(gi) == "function" then
    local ok, name = pcall(gi, itemId)
    if ok then
      name = firstString(name)
      if name then return name end
    end
  end
  local Item = _G.Item
  if type(Item) == "table" and type(Item.CreateFromItemID) == "function" then
    local ok, obj = pcall(Item.CreateFromItemID, Item, itemId)
    if not ok or type(obj) ~= "table" then
      ok, obj = pcall(Item.CreateFromItemID, itemId)
    end
    if ok and type(obj) == "table" and type(obj.GetItemName) == "function" then
      local cached = true
      if type(obj.IsItemEmpty) == "function" then
        local okE, empty = pcall(obj.IsItemEmpty, obj)
        if okE and empty then cached = false end
      end
      if cached and type(obj.IsItemDataCached) == "function" then
        local okC, ready = pcall(obj.IsItemDataCached, obj)
        if okC and ready == false then cached = false end
      end
      if cached then
        local okN, name = pcall(obj.GetItemName, obj)
        if okN then
          name = firstString(name)
          if name then return name end
        end
      end
    end
  end
  return nil
end

local function notify(itemId, name)
  itemId = tonumber(itemId)
  if not itemId or type(name) ~= "string" or name == "" then return end
  if ns.calcIsPlaceholderName and ns.calcIsPlaceholderName(name) then return end
  ns.calcResolvedNames = ns.calcResolvedNames or {}
  if ns.calcResolvedNames[itemId] == name then
    pending[itemId] = nil
    return
  end
  ns.calcResolvedNames[itemId] = name
  pending[itemId] = nil
  -- Update in-memory (and SavedVariables) recipe cache names only. Never
  -- rewrite tab.text / the notes box.
  if type(ns.calcRefreshCachedNames) == "function" then
    pcall(ns.calcRefreshCachedNames, itemId, name)
  end
  if type(ns.Calc_OnItemNames) == "function" then
    pcall(ns.Calc_OnItemNames, itemId, name)
  end
  if type(ns.MatTrack_OnNoteText) == "function" then
    pcall(ns.MatTrack_OnNoteText)
  end
  if type(ns.QuestTrack_OnItemName) == "function" then
    pcall(ns.QuestTrack_OnItemName, itemId, name)
  end
  if type(ns.refreshNotePrices) == "function" then
    pcall(ns.refreshNotePrices)
  end
end

function ns.requestItemName(itemId)
  itemId = tonumber(itemId)
  if not itemId or pending[itemId] then return end
  local have = ns.lookupItemName(itemId)
  if have then
    notify(itemId, have)
    return
  end
  pending[itemId] = true
  local ci = _G.C_Item
  if type(ci) == "table" and type(ci.RequestLoadItemDataByID) == "function" then
    pcall(ci.RequestLoadItemDataByID, itemId)
  end
  -- GetItemInfo with an id requests a fetch on Classic-family clients too.
  if type(ci) == "table" and type(ci.GetItemInfo) == "function" then
    pcall(ci.GetItemInfo, itemId)
  elseif type(_G.GetItemInfo) == "function" then
    pcall(_G.GetItemInfo, itemId)
  end
  local Item = _G.Item
  if type(Item) == "table" and type(Item.CreateFromItemID) == "function" then
    local ok, obj = pcall(Item.CreateFromItemID, Item, itemId)
    if not ok or type(obj) ~= "table" then
      ok, obj = pcall(Item.CreateFromItemID, itemId)
    end
    if ok and type(obj) == "table" and type(obj.ContinueOnItemLoad) == "function" then
      pcall(obj.ContinueOnItemLoad, obj, function()
        local name = ns.lookupItemName(itemId)
        if name then notify(itemId, name) end
      end)
    end
  end
  if not evFrame and CreateFrame then
    evFrame = CreateFrame("Frame")
    evFrame:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    evFrame:SetScript("OnEvent", function(_, event, id, success)
      if event ~= "GET_ITEM_INFO_RECEIVED" then return end
      id = tonumber(id)
      if not id then return end
      if success == false then
        pending[id] = nil
        return
      end
      local name = ns.lookupItemName(id)
      if name then notify(id, name) end
    end)
  end
end

