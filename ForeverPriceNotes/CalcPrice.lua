-- ForeverPriceNotes 0.3.26: calculator gold mode (pure Lua; prices injected).
-- Prices a craft in gold: reagent cost (Forever AH Prices, house 111), sell price,
-- auction-house cut, refundable deposit, and profit, plus (0.3.18) a full shopping
-- list with sub-crafts when cheaper, from items, quantities or a quest.
--
-- AH cut and deposit on WoW Forever (researched Nov 25 2026; see README):
--   cut 5% at faction houses, 15% at Blackwater (neutral), rounded down to the copper;
--   deposit 5% / 20% / 60% of vendor sell price for 2 / 8 / 24 hour listings at faction
--   houses (5x at neutral); minimum 1 copper since the Nov 17/18 2026 maintenance;
--   returned when the item sells. The cut is a settings field (default 5).
local _, ns = ...

ns.CALC_PRICE_HOUSE = 111
ns.CALC_GOLD_DEFAULTS = { on = false, ore = true, cutPct = 5, hours = 24 }
ns.CALC_DEPOSIT_RATE = { [2] = 0.05, [8] = 0.20, [24] = 0.60 }
ns.CALC_CUT_LABEL = "AH cut % (faction house 5%, Blackwater 15%)"

function ns.calcGoldSettings(db)
  if type(db) ~= "table" then return nil end
  local s = db.calcGold
  if type(s) ~= "table" then s = {}; db.calcGold = s end
  for k, v in pairs(ns.CALC_GOLD_DEFAULTS) do
    if type(v) == "boolean" then
      if s[k] ~= true and s[k] ~= false then s[k] = v end
    elseif type(s[k]) ~= "number" then
      s[k] = v
    end
  end
  if s.cutPct < 0 or s.cutPct > 50 then s.cutPct = 5 end
  if not ns.CALC_DEPOSIT_RATE[s.hours] then s.hours = 24 end
  return s
end

local function plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

-- Cheapest house-111 price in copper, or nil. Never guessed (lesson 17).
function ns.calcAhPrice(itemId)
  if type(ForeverAHPrices_GetCheapest) ~= "function" then return nil end
  local ok, p = pcall(ForeverAHPrices_GetCheapest, itemId, ns.CALC_PRICE_HOUSE)
  p = ok and tonumber(plain(p)) or nil
  if p and p > 0 then return math.floor(p) end
  return nil
end

-- Unix time of the house snapshot, or nil. ForeverAHPrices 0.1.19
-- exports ForeverAHPrices_GetScanTime(houseId) as the public API
-- (modified, else fetched, plus generated as the second return).
-- 0.1.18 does not export a timestamp. Never read another addon's
-- private ns.meta, and never invent an age.
function ns.calcAhScanTime(houseId)
  houseId = tonumber(houseId) or ns.CALC_PRICE_HOUSE
  local fn = ForeverAHPrices_GetScanTime or ForeverAHPrices_GetDataAge
  if type(fn) ~= "function" then
    local mod = ForeverAHPrices
    if type(mod) == "table" then
      fn = mod.GetScanTime or mod.GetDataAge
    end
  end
  if type(fn) ~= "function" then return nil end
  local ok, ts = pcall(fn, houseId)
  ts = ok and tonumber(ts) or nil
  if ts and ts > 0 then return math.floor(ts) end
  return nil
end

-- Same 6-hour rule as ForeverAHPrices Core.lua STALE_SECONDS.
-- A house is stale when (now - scanTime) > this many seconds.
ns.CALC_AH_STALE_SECONDS = 6 * 3600

-- Compact relative age for the Calc mats line, with "ago".
-- Under an hour: "12m ago". Under a day: "2h ago" or "1h 53m ago".
-- A day or more: "1d ago". Under a minute: "just now".
function ns.formatAhPriceAge(seconds)
  seconds = math.floor(tonumber(seconds) or 0)
  if seconds < 0 then seconds = 0 end
  if seconds < 60 then return "just now" end
  if seconds < 3600 then
    return string.format("%dm ago", math.floor(seconds / 60))
  end
  if seconds < 86400 then
    local h = math.floor(seconds / 3600)
    local m = math.floor((seconds % 3600) / 60)
    if m > 0 then
      return string.format("%dh %dm ago", h, m)
    end
    return string.format("%dh ago", h)
  end
  return string.format("%dd ago", math.floor(seconds / 86400))
end

-- "AH prices as of 14:42 (2h ago)" (same local day) or
-- "AH prices as of Nov 27 14:42 (1d ago)". Appends ", stale"
-- when the snapshot is older than ForeverAHPrices' 6-hour rule.
-- nil when the public API has no timestamp.
function ns.calcAhPriceAgeText(houseId, nowFn, dateFn)
  local ts = ns.calcAhScanTime(houseId)
  if not ts then return nil end
  -- WoW provides date/time globals; lua5.1 tests use os.date / os.time.
  dateFn = dateFn or date or (os and os.date)
  nowFn = nowFn or GetServerTime or time or (os and os.time)
  if type(dateFn) ~= "function" then return nil end
  local now
  if type(nowFn) == "function" then
    local ok, v = pcall(nowFn)
    if ok then now = tonumber(v) end
  end
  local stamp
  if now and dateFn("%Y-%m-%d", ts) == dateFn("%Y-%m-%d", now) then
    stamp = dateFn("%H:%M", ts)
  else
    stamp = dateFn("%b %d %H:%M", ts)
  end
  if type(stamp) ~= "string" or stamp == "" then return nil end
  local line = "AH prices as of " .. stamp
  if not now then return line end
  local ageSec = now - ts
  line = line .. " (" .. ns.formatAhPriceAge(ageSec)
  if ageSec > ns.CALC_AH_STALE_SECONDS then
    line = line .. ", stale"
  end
  return line .. ")"
end

-- Vendor sell price: 11th return of GetItemInfo; nil when not cached yet.
function ns.calcVendorPrice(itemId)
  local f = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if type(f) ~= "function" then return nil end
  local r = { pcall(f, itemId) }
  if not r[1] then return nil end
  local v = tonumber(plain(r[12]))
  return v
end

function ns.calcCut(sell, cutPct)
  sell = math.floor(tonumber(sell) or 0)
  cutPct = tonumber(cutPct) or 5
  if sell <= 0 or cutPct <= 0 then return 0 end
  return math.floor(sell * cutPct / 100)
end

function ns.calcDeposit(vendorEach, qty, hours)
  local rate = ns.CALC_DEPOSIT_RATE[hours or 24] or ns.CALC_DEPOSIT_RATE[24]
  vendorEach = tonumber(vendorEach)
  if not vendorEach then return nil end
  local d = math.floor(vendorEach * (tonumber(qty) or 1) * rate)
  if d < 1 then d = 1 end
  return d
end

-- ---- 0.3.18 shopping plan ----
-- Every output is crafted with its recipe (live cache first, then the baked
-- Forever-checked table). Each reagent is then either bought at house 111 or,
-- when "use sub-crafts when cheaper" is on, made from its own sub-recipe
-- (smelt bars from ore, Solid Grinding Stone from Solid Stone, or a cached
-- craft), whichever is cheaper, down to MAX_DEPTH levels. A reagent with no
-- price and no sub-recipe is flagged and the total is marked incomplete.
local MAX_DEPTH = 4

local function subRecipe(id)
  local s = ns.calcSmeltFor and select(1, ns.calcSmeltFor(id))
  if type(s) ~= "table" then s = ns.CALC_SMELT and ns.CALC_SMELT[id] end
  if type(s) == "table" and #s > 0 then return s, "smelt" end
  local c = ns.CALC_SUBCRAFT and ns.CALC_SUBCRAFT[id]
  if type(c) == "table" and #c > 0 then return c, "craft" end
  local r = ns.calcRecipeFor and select(1, ns.calcRecipeFor(id))
  if type(r) == "table" and #r > 0 then return r, "craft" end
  return nil
end

local function newPlan()
  return { cost = 0, complete = true, buy = {}, make = {} }
end

local function addTo(list, id, qty, extra)
  local row = list[id]
  if not row then
    row = { id = id, qty = 0 }
    list[id] = row
    list[#list + 1] = id
  end
  row.qty = row.qty + qty
  if extra then for k, v in pairs(extra) do row[k] = v end end
end

local function mergePlan(into, p)
  into.cost = into.cost + p.cost
  if not p.complete then into.complete = false end
  for i = 1, #p.buy do local id = p.buy[i]; local r = p.buy[id]; addTo(into.buy, id, r.qty, { each = r.each, missing = r.missing }) end
  for i = 1, #p.make do local id = p.make[i]; local r = p.make[id]; addTo(into.make, id, r.qty, { how = r.how }) end
end

-- Cheapest way to get qty of id. path guards against recipe loops.
local function planNeed(id, qty, opts, depth, path)
  local p = newPlan()
  local each = opts.price(id)
  local recipe, how
  if opts.ore and depth <= MAX_DEPTH and not path[id] then recipe, how = subRecipe(id) end
  local made
  if recipe then
    path[id] = true
    made = newPlan()
    for _, r in ipairs(recipe) do
      mergePlan(made, planNeed(r.id, (tonumber(r.qty) or 0) * qty, opts, depth + 1, path))
    end
    path[id] = nil
    addTo(made.make, id, qty, { how = how })
  end
  local buyCost = each and math.floor(each * qty + 0.5) or nil
  if made and (made.complete and (not buyCost or made.cost < buyCost) or (not buyCost)) then
    return made
  end
  if buyCost then
    p.cost = buyCost
    addTo(p.buy, id, qty, { each = each })
    return p
  end
  p.complete = false
  addTo(p.buy, id, qty, { missing = true })
  return p
end

-- Price an expression: items, "4 [Helm] 2 [Boots]", a quest link or title.
-- opts: {price=fn(id), vendor=fn(id), ore=bool (sub-crafts when cheaper), cutPct=n, hours=2|8|24}
-- Returns {kind="price", outputs, shopping, crafts, quests, cost, sell, cut, net,
--   profit, deposit, depositKnown, incomplete, missing={names}, crafted, questOnly}
-- or the evaluateCalc result when the text is not an item expression.
function ns.calcPriceText(text, opts)
  opts = opts or {}
  opts.price = opts.price or ns.calcAhPrice
  opts.vendor = opts.vendor or ns.calcVendorPrice
  if opts.ore == nil then opts.ore = true end
  local outs = ns.evaluateCalc(text, { noRecipes = true })
  if type(outs) ~= "table" or outs.kind ~= "items" then return outs end
  local res = { kind = "price", outputs = {}, shopping = {}, crafts = {}, reagents = {},
    quests = outs.quests, cost = 0, sell = 0, missing = {} }
  local plan = newPlan()
  local crafted, unknownOut = false, {}
  for _, r in ipairs(outs.lines or {}) do
    if r.qty > 0 then
      local recipe = ns.calcRecipeFor and select(1, ns.calcRecipeFor(r.id))
      if type(recipe) == "table" and #recipe > 0 then
        crafted = true
        local path = { [r.id] = true }
        for _, g in ipairs(recipe) do
          mergePlan(plan, planNeed(g.id, (tonumber(g.qty) or 0) * r.qty, opts, 1, path))
        end
        res.outputs[#res.outputs + 1] = { id = r.id, name = r.name, qty = r.qty }
      else
        -- No recipe: a material on the list (e.g. "16 [Mithril Bar]"), bought or sub-crafted.
        mergePlan(plan, planNeed(r.id, r.qty, opts, 1, {}))
        if r.unknown then unknownOut[#unknownOut + 1] = r.name end
      end
    end
  end
  local function nameOf(id) return ns.calcItemName(id) end
  for i = 1, #plan.buy do
    local id = plan.buy[i]
    local b = plan.buy[id]
    local row = { id = id, name = nameOf(id), qty = b.qty, each = b.each }
    if b.each then row.total = math.floor(b.each * b.qty + 0.5) else row.missing = true end
    if not b.each then res.missing[#res.missing + 1] = row.name end
    res.shopping[#res.shopping + 1] = row
  end
  table.sort(res.shopping, function(a, b)
    if (a.missing or false) ~= (b.missing or false) then return not a.missing end
    return (a.name or "") < (b.name or "")
  end)
  for i = 1, #plan.make do
    local id = plan.make[i]
    local m = plan.make[id]
    res.crafts[#res.crafts + 1] = { id = id, name = nameOf(id), qty = m.qty, how = m.how }
  end
  res.reagents = res.shopping
  res.cost = plan.cost
  res.incomplete = not plan.complete
  res.unknownOutputs = unknownOut
  res.crafted = crafted
  res.questOnly = (outs.quests ~= nil)
  if crafted then
    local depKnown, dep, sellOk = true, 0, true
    for _, o in ipairs(res.outputs) do
      local each = opts.price(o.id)
      o.each = each
      if each then
        o.total = math.floor(each * o.qty + 0.5)
        res.sell = res.sell + o.total
      else
        sellOk = false
      end
      local v = opts.vendor(o.id)
      local d = v and ns.calcDeposit(v, o.qty, opts.hours)
      if d then dep = dep + d else depKnown = false end
    end
    res.sellKnown = sellOk
    res.cut = ns.calcCut(res.sell, opts.cutPct)
    res.net = res.sell - res.cut
    res.profit = res.net - res.cost
    res.deposit = depKnown and dep or nil
    res.depositKnown = depKnown
    if not sellOk and not res.questOnly then
      res.incomplete = true
      for _, o in ipairs(res.outputs) do
        if not o.each then res.missing[#res.missing + 1] = o.name end
      end
    end
  end
  return res
end

local function qtyText(q)
  if q == math.floor(q) then return tostring(math.floor(q)) end
  return tostring(math.ceil(q))
end

-- Human-readable lines for the calculator panel.
function ns.calcPriceLines(res, opts)
  opts = opts or {}
  local M = ns.formatCalcMoney
  local out = {}
  if type(res) ~= "table" or res.kind ~= "price" then return out end
  if type(res.quests) == "table" then
    for _, q in ipairs(res.quests) do
      local parts, unsure = {}, false
      for _, it in ipairs(q.items or {}) do
        parts[#parts + 1] = qtyText(it.qty) .. " " .. (it.name or "?")
        if it.src == "count unknown" then unsure = true end
      end
      out[#out + 1] = "Quest " .. (q.title or "?") .. ": " .. table.concat(parts, ", ")
      if unsure then out[#out + 1] = "  (a count was not in the quest text; assumed 1. Open the quest in your log for exact counts.)" end
    end
  end
  if #res.outputs > 0 then
    local parts = {}
    for _, o in ipairs(res.outputs) do parts[#parts + 1] = qtyText(o.qty) .. " " .. (o.name or "?") end
    out[#out + 1] = "Make: " .. table.concat(parts, ", ")
  end
  if #res.crafts > 0 then
    local parts = {}
    for _, c in ipairs(res.crafts) do
      parts[#parts + 1] = (c.how == "smelt" and "smelt " or "") .. qtyText(c.qty) .. " " .. (c.name or "?")
    end
    out[#out + 1] = "Craft first (cheaper): " .. table.concat(parts, ", ")
  end
  out[#out + 1] = "Shopping list (AH " .. tostring(ns.CALC_PRICE_HOUSE) .. "):"
  for _, r in ipairs(res.shopping) do
    if r.missing then
      out[#out + 1] = string.format("  %s x %s: NO PRICE", qtyText(r.qty), r.name or ("item " .. r.id))
    else
      out[#out + 1] = string.format("  %s x %s: %s (%s each)", qtyText(r.qty), r.name or ("item " .. r.id), M(r.total), M(r.each))
    end
  end
  out[#out + 1] = "Total cost: " .. M(res.cost) .. (res.incomplete and " (incomplete: missing price)" or "")
  if res.crafted and not res.questOnly then
    out[#out + 1] = "Sell price: " .. (res.sellKnown and M(res.sell) or "no price")
    out[#out + 1] = string.format("AH cut %s%%: -%s", tostring(opts.cutPct or 5), M(res.cut or 0))
    out[#out + 1] = "Profit: " .. M(res.profit or 0) .. (res.incomplete and " (incomplete: missing price)" or "")
    if res.deposit then
      out[#out + 1] = string.format("Deposit %dh: %s (returned when it sells)", opts.hours or 24, M(res.deposit))
    else
      out[#out + 1] = "Deposit: unknown (item info not loaded yet)"
    end
  end
  if res.incomplete and #res.missing > 0 then
    out[#out + 1] = "No AH price: " .. table.concat(res.missing, ", ")
  end
  if res.unknownOutputs and #res.unknownOutputs > 0 then
    out[#out + 1] = "No recipe seen yet (priced as bought): " .. table.concat(res.unknownOutputs, ", ")
  end
  return out
end
