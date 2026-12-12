-- 0.3.37: AH tab (merged ForeverAHPrices 0.1.19). Pure helpers, no frames:
-- settings home and the one-time copy of ForeverAHPricesDB, the check for an
-- old standalone that still runs its own Core.lua, the "prices as of" line,
-- and the AH tab layout plan (shared by AHUI.lua and the kit's ah_tab check).
local _, ns = ...

-- ForeverAHPrices 0.1.19 Core.lua DEFAULTS (house nil = first house in Data.lua).
ns.AH_OLD_DEFAULTS = {
  mode = "all", replyhouse = 111, auto = true, bnAuto = true, trigger = "!price",
  showMin = true, showMarket = true, showQuantity = true, showAge = true,
  searchHouse = 111, searchSort = "price", minimapAngle = 220, minimapHide = false,
  vendorDot = true, vendorDotMargin = 10,
  -- 0.3.40: !price auto-reply limits (defaults match the old hardcoded values)
  autoCooldown = true, autoCooldownSec = 10,
  autoRate = true, autoRateCount = 5, autoRateWindow = 60, autoBlockLimit = 2,
}
ns.AH_STALE_SECONDS = 6 * 3600 -- same as ForeverAHPrices STALE_SECONDS (strictly older)

-- One-line note when the overall rate limit is off (possible, not certain).
ns.AH_RATE_WARN = "Very fast replies can get you chat-throttled by the server."
ns.AH_LIMIT_BOUNDS = {
  autoCooldownSec = { 0, 3600, 10 },
  autoRateCount = { 1, 100, 5 },
  autoRateWindow = { 1, 3600, 60 },
  autoBlockLimit = { 1, 20, 2 },
}

-- Floor a number into [lo, hi]; nil or non-numeric -> default. Used for
-- SavedVariables migration and for slash / Options number boxes.
function ns.AH_ClampLimit(key, value)
  local b = ns.AH_LIMIT_BOUNDS[key]
  if not b then return nil end
  local n = tonumber(value)
  if not n then return b[3] end
  n = math.floor(n)
  if n < b[1] then return b[1] end
  if n > b[2] then return b[2] end
  return n
end

-- True if value is a finite number inside the key's min/max (inclusive).
function ns.AH_ValidLimit(key, value)
  local b = ns.AH_LIMIT_BOUNDS[key]
  if not b then return false end
  local n = tonumber(value)
  if not n then return false end
  n = math.floor(n)
  return n >= b[1] and n <= b[2]
end

-- Fill missing keys and clamp stored numbers on an existing ah db table.
-- Old saves without these keys get the 10s / 5 per 60s / 2 defaults.
function ns.AH_ApplyLimits(d)
  if type(d) ~= "table" then return d end
  if d.autoCooldown ~= false then d.autoCooldown = true end
  if d.autoRate ~= false then d.autoRate = true end
  d.autoCooldownSec = ns.AH_ClampLimit("autoCooldownSec", d.autoCooldownSec)
  d.autoRateCount = ns.AH_ClampLimit("autoRateCount", d.autoRateCount)
  d.autoRateWindow = ns.AH_ClampLimit("autoRateWindow", d.autoRateWindow)
  d.autoBlockLimit = ns.AH_ClampLimit("autoBlockLimit", d.autoBlockLimit)
  return d
end

local function deepCopy(v, seen)
  if type(v) ~= "table" then return v end
  seen = seen or {}
  if seen[v] then return seen[v] end
  local out = {}
  seen[v] = out
  for k, x in pairs(v) do out[deepCopy(k, seen)] = deepCopy(x, seen) end
  return out
end
ns.AH_DeepCopy = deepCopy

local function sameValue(a, b)
  if type(a) ~= type(b) then return false end
  if type(a) ~= "table" then return a == b end
  for k, x in pairs(a) do if not sameValue(x, b[k]) then return false end end
  for k in pairs(b) do if a[k] == nil then return false end end
  return true
end

-- Pure: copy the old standalone settings into the Notes copy.
-- dst nil: every old key is deep-copied. dst exists: an old value replaces
-- a key that is missing or still at its default; keys the player already
-- changed in Notes are kept. The old table is never written.
-- Returns the merged table and how many keys came from the old table.
function ns.AH_MergeOld(dst, old, defaults)
  defaults = defaults or ns.AH_OLD_DEFAULTS
  if type(old) ~= "table" then return dst, 0 end
  if type(dst) ~= "table" then
    local n = 0
    for _ in pairs(old) do n = n + 1 end
    return deepCopy(old), n
  end
  local n = 0
  for k, v in pairs(old) do
    local cur = dst[k]
    if cur == nil or sameValue(cur, defaults[k]) then
      dst[k] = deepCopy(v)
      n = n + 1
    end
  end
  return dst, n
end

-- Settings live in ForeverPriceNotesDB.ah. ForeverAHPricesDB (still declared
-- by the data-only ForeverAHPrices 0.2.0, so it stays on disk) is read once.
function ns.AH_InitDB()
  if type(_G.ForeverPriceNotesDB) ~= "table" then _G.ForeverPriceNotesDB = {} end
  local root = _G.ForeverPriceNotesDB
  local old = _G.ForeverAHPricesDB
  if type(old) == "table" and root.ahMigrated ~= true then
    local merged, n = ns.AH_MergeOld(root.ah, old, ns.AH_OLD_DEFAULTS)
    root.ah = merged
    root.ahMigrated = true
    root.ahMigratedFrom = { from = "ForeverAHPrices", keys = n }
  end
  if type(root.ah) ~= "table" then root.ah = {} end
  return root.ah
end

-- True when the old standalone ForeverAHPrices (0.1.x, with its own Core.lua)
-- is running: its /ahp, its minimap button or search window exist, or the
-- price API is there without the 0.2.0 data-only marker.
function ns.AH_LegacyLoaded()
  local sl = type(SlashCmdList) == "table" and SlashCmdList.FOREVERAHPRICES or nil
  if type(sl) == "function" and sl ~= ns.AH_SlashFn then return true end
  if _G.ForeverAHPricesMinimapButton ~= nil or _G.ForeverAHPricesSearchFrame ~= nil then return true end
  if type(_G.ForeverAHPrices_GetCheapest) == "function" and _G.ForeverAHPrices_DataOnly == nil then return true end
  return false
end

ns.AH_LEGACY_NOTICE = "The old Forever AH Prices (0.1.x) is still installed with its own code, so it keeps "
  .. "the tooltip lines, bag dots, replies and /ahp for now. Install the data-only ForeverAHPrices 0.2.0 "
  .. "folder that came with this Notes (it keeps the helper's Data.lua) to finish the move."
ns.AH_NODATA_NOTICE = "No AH prices loaded. Notes reads them from the ForeverAHPrices "
  .. "data addon (the helper writes its Data.lua). Enable it in the AddOns list, then /reload."

-- "Prices as of 14:20 (2h ago)"; stale when strictly older than 6 hours.
-- fmtTime(ts) gives the 24-hour clock text. Returns text, stale.
-- Same wording as the Calc mats "AH prices as of" line (CalcPrice.lua).
function ns.AH_AgeText(seconds)
  if ns.formatAhPriceAge then return ns.formatAhPriceAge(seconds) end
  seconds = math.max(0, math.floor(tonumber(seconds) or 0))
  if seconds < 3600 then return math.floor(seconds / 60) .. "m ago" end
  return math.floor(seconds / 3600) .. "h ago"
end

function ns.AH_AsOfLine(houseId, scanTs, now, fmtTime)
  if type(scanTs) ~= "number" or scanTs <= 0 then
    return "House " .. tostring(houseId) .. ": no snapshot time in the loaded data", false
  end
  local stale = (now - scanTs) > ns.AH_STALE_SECONDS
  local when = fmtTime and fmtTime(scanTs) or tostring(scanTs)
  local s = "House " .. tostring(houseId) .. " prices as of " .. when .. " (" .. ns.AH_AgeText(now - scanTs) .. ")"
  if stale then s = s .. " - stale" end
  return s, stale
end

-- ---------------------------------------------------------------- layout plan
ns.AH_BTN_H = 18
ns.AH_ROW_GAP = 4
ns.AH_LIST_ROW_H = 18
ns.AH_HEAD_H = 18
ns.AH_LINE_H = 14
ns.AH_BOX_H = 20
ns.AH_COL_PRICE = 86
ns.AH_COL_QTY = 46
ns.AH_COL_HOUSE = 44
ns.AH_NAME_MIN = 90

local function estimate(text) return #(text or "") * 6 + 2 end
ns.AH_EstimateWidth = estimate

-- Word-wrapped line count for text in width w.
function ns.AH_WrapLines(text, w, measure)
  measure = measure or estimate
  if not text or text == "" then return 0 end
  local lines, cur = 1, ""
  for word in tostring(text):gmatch("%S+") do
    local try = (cur == "") and word or (cur .. " " .. word)
    if cur ~= "" and measure(try) > w then
      lines = lines + 1
      cur = word
    else
      cur = try
    end
  end
  return lines
end

-- 0.3.37 Browse look: the tab layout plan is AH_B.Plan in AHBrowse.lua.

-- True only when the item-ref tooltip is on screen. Reply buttons are parented
-- to UIParent, so a deferred show must not run after the tooltip has closed.
-- A missing tooltip, a throw, or a secret result counts as not shown.
function ns.AH_ItemRefShown(tip)
  if not (tip and type(tip.IsShown) == "function") then return false end
  local ok, shown = pcall(tip.IsShown, tip)
  if not ok then return false end
  local sec = _G.issecretvalue
  if type(sec) == "function" then
    local oks, s = pcall(sec, shown)
    if not oks or s == true then return false end
  end
  return shown == true
end
