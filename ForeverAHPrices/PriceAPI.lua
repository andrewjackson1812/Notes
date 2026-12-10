-- Public read-only lookups for other addons (Forever Price Notes).
-- 0.2.0: ForeverAHPrices is a data-only addon. Its TOC loads Data.lua (written
-- by the ahprices helper; on Tim's Mac a symlink to the helper's live file)
-- and this file. Every feature (tooltip lines, /ahp, replies, auto-reply,
-- vendor dots, search) now lives in Forever Price Notes (AH tab). The helper
-- is unchanged. ForeverAHPricesDB stays declared so the old settings stay on
-- disk; nothing here writes it (Price Notes copies it once).
-- GetCheapest returns the cheapest copper price at houseId (default 111),
-- plus median and listed quantity, or nil if there is no listing.
-- GetScanTime returns the house snapshot time (modified, else fetched) and
-- the Data.lua generated time, or nil, generated when that house is missing.
-- Never invents a price or a timestamp.
local _, ns = ...

-- 0.2.0: marks the data-only build. Price Notes treats a ForeverAHPrices
-- without this (0.1.x, which still has its own Core.lua) as the old
-- standalone and stays out of its way.
ForeverAHPrices_DataOnly = "0.2.0"

function ForeverAHPrices_GetCheapest(itemId, houseId)
  itemId = tonumber(itemId)
  houseId = tonumber(houseId) or 111
  if not itemId or not ns or not ns.p then return nil end
  local row = ns.p[houseId] and ns.p[houseId][itemId]
  if type(row) ~= "table" then return nil end
  local minPrice = row[1]
  if type(minPrice) ~= "number" then return nil end
  return minPrice, row[2], row[3]
end

local function metaGenerated()
  local meta = ns and ns.meta
  local g = meta and tonumber(meta.generated) or nil
  if g and g > 0 then return math.floor(g) end
  return nil
end

-- House snapshot epoch (modified, else fetched), then Data.lua generated.
-- Same order Core.lua uses for the tooltip age (modified or fetched).
function ForeverAHPrices_GetScanTime(houseId)
  houseId = tonumber(houseId) or 111
  local generated = metaGenerated()
  local houses = ns and ns.meta and ns.meta.houses
  local house = houses and houses[houseId]
  if type(house) ~= "table" then
    return nil, generated
  end
  local ts = tonumber(house.modified) or tonumber(house.fetched)
  if not ts or ts <= 0 then
    return nil, generated
  end
  return math.floor(ts), generated
end

-- 0.2.0: read-only view of the loaded snapshot for Forever Price Notes:
-- meta (region, ruleset, generated, houses), p[house][item] = { min, median,
-- quantity, listings }, and the optional item names n[item] / qualities q[item].
-- The tables are the loaded ones (no copy, so a search stays fast); callers must
-- not write to them. Returns nil when Data.lua did not load.
function ForeverAHPrices_GetData()
  if type(ns) ~= "table" or type(ns.p) ~= "table" or type(ns.meta) ~= "table" then
    return nil
  end
  return {
    meta = ns.meta,
    p = ns.p,
    n = type(ns.n) == "table" and ns.n or nil,
    q = type(ns.q) == "table" and ns.q or nil,
  }
end
