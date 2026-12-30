-- Notes 0.13.0 EnchantLogic.lua: enchant lists for the Gear Plan slots (Tim, Dec 9 2026 11:17 EST).
-- Pure logic (no frames). Data: the load-on-demand ForeverPriceNotes_EnchantDB (generated from the R3 rankings,
-- Claude R2 review Dec 6 2026 17:08 EST). Prices are never stored or guessed: each mat is priced live with
-- ns.calcAhPrice (ForeverAHPrices_GetCheapest, house 111); a mat with no AH price is "no price" (lesson 17).
-- Lessons: 7/70 (no LoadAddOn in combat), 17/41/42 (one price source, no guesses), 38 (names from the client).
local _, ns = ...
local EL = {}
ns.EnchantLogic = EL

EL.DB_ADDON = "ForeverPriceNotes_EnchantDB"
EL.NO_PRICE = "no price"

local db, loadErr = nil, nil

local function adopt(t)
  if type(t) ~= "table" or type(t.entries) ~= "table" or type(t.specs) ~= "table" then return false end
  db = t
  loadErr = nil
  return true
end

function EL.Load()
  if db then return true end
  if type(ForeverPriceNotes_EnchantDB) == "table" then return adopt(ForeverPriceNotes_EnchantDB) end
  if ns.IsInCombat and ns.IsInCombat() then
    loadErr = "Enchant data loads out of combat. Try again after combat."
    return false
  end
  local loaded, reason, pcallOk, pcallErr
  if ns.CallLoadAddOn then
    loaded, reason, pcallOk, pcallErr = ns.CallLoadAddOn(EL.DB_ADDON)
  else
    loadErr = "Enchant data could not be loaded (no LoadAddOn)."
    return false
  end
  if type(ForeverPriceNotes_EnchantDB) == "table" and adopt(ForeverPriceNotes_EnchantDB) then return true end
  if not pcallOk then
    loadErr = pcallErr == "no LoadAddOn" and "Enchant data could not be loaded (no LoadAddOn)."
      or "Enchant data could not be loaded."
    return false
  end
  local why = ns.DataAddonFailReason and ns.DataAddonFailReason(EL.DB_ADDON, loaded, reason) or reason
  if why == "DISABLED" then
    loadErr = ns.AddOnDisabledMessage(EL.DB_ADDON)
    return false
  end
  loadErr = "Enchant data is not installed. The ForeverPriceNotes_EnchantDB folder is missing."
  return false
end

function EL.Inject(t) return adopt(t) end -- test hook
function EL.LoadError() return loadErr end
function EL.Data() return db end

EL.CLASS_LABEL = { DRUID = "Druid", HUNTER = "Hunter", MAGE = "Mage", PALADIN = "Paladin", PRIEST = "Priest",
  ROGUE = "Rogue", SHAMAN = "Shaman", WARLOCK = "Warlock", WARRIOR = "Warrior" }

function EL.SpecLabel(key)
  local s = db and db.specs[key]
  if not s then return tostring(key or "?") end
  return (s.l or "?") .. " " .. (EL.CLASS_LABEL[s.c] or s.c or "")
end

-- Spec keys sorted by class then label.
function EL.SpecKeys()
  local out = {}
  if not db then return out end
  for k in pairs(db.specs) do out[#out + 1] = k end
  table.sort(out, function(a, b)
    local sa, sb = db.specs[a], db.specs[b]
    if sa.c ~= sb.c then return sa.c < sb.c end
    return (sa.l or a) < (sb.l or b)
  end)
  return out
end

-- Gear Plan inventory slot -> dataset slot names (in display order).
EL.INV = { [1] = "Head", [2] = "Neck", [3] = "Shoulder", [15] = "Back", [5] = "Chest", [9] = "Wrist",
  [10] = "Hands", [7] = "Legs", [8] = "Feet" }
EL.OIL = "Weapon oil (temporary)"

-- ctx: { twoHand = bool, equipLoc = "INVTYPE_..." or nil }
function EL.SlotLists(spec, inv, ctx)
  ctx = ctx or {}
  local s = db and db.specs[spec]
  if not s then return {} end
  local have = s.s
  local out = {}
  local function add(n) if have[n] then out[#out + 1] = n end end
  if EL.INV[inv] then
    add(EL.INV[inv])
  elseif inv == 16 then
    add(ctx.twoHand and "2H Weapon" or "1H Weapon")
    add(EL.OIL)
  elseif inv == 17 then
    local loc = ctx.equipLoc
    if loc == "INVTYPE_SHIELD" then add("Shield")
    elseif loc == "INVTYPE_HOLDABLE" then add("Off-Hand (held)")
    elseif loc == "INVTYPE_WEAPON" or loc == "INVTYPE_WEAPONOFFHAND" then add("1H Weapon")
    else add("Shield"); add("Off-Hand (held)") end
  elseif inv == 18 then
    add("Ranged")
  end
  return out
end

-- "Enchant Chest - Major Intellect" -> "Major Intellect"; kits, arcanums and oils keep their name.
function EL.ShortName(n)
  if type(n) ~= "string" then return "?" end
  local short = n:match("^Enchant .-%s%-%s(.+)$")
  return short or n
end

-- Cost of one entry. priceFn(itemId) -> copper or nil. nameFn(itemId) -> client name or nil.
-- Returns { quest = bool, lines = { { id, qty, name, unit, total } }, total, priced, missing }.
function EL.Cost(e, priceFn, nameFn)
  local c = { quest = e and e.q == true, lines = {}, total = 0, priced = 0, missing = 0 }
  if not e or c.quest then return c end
  local mats = e.m or {}
  if #mats == 0 and e.buy then mats = { { e.buy, 1, e.n } } end
  for _, m in ipairs(mats) do
    local id, qty = tonumber(m[1]), tonumber(m[2]) or 1
    local unit = id and priceFn and priceFn(id) or nil
    if type(unit) ~= "number" or unit <= 0 then unit = nil end
    local nm = (id and nameFn and nameFn(id)) or m[3] or ("item " .. tostring(id))
    local line = { id = id, qty = qty, name = nm, unit = unit, total = unit and unit * qty or nil }
    c.lines[#c.lines + 1] = line
    if unit then c.total = c.total + unit * qty; c.priced = c.priced + 1 else c.missing = c.missing + 1 end
  end
  return c
end

-- Rough gold for the list: "12g", "<1g". Whole gold, rounded down.
function EL.RoughGold(copper)
  copper = tonumber(copper) or 0
  if copper < 10000 then return "<1g" end
  return string.format("%dg", math.floor(copper / 10000))
end

-- "(12g)", "(12g + no price)", "(no price)", "(quest)".
function EL.PriceTag(c)
  if not c then return "(" .. EL.NO_PRICE .. ")" end
  if c.quest then return "(quest)" end
  if #c.lines == 0 then return "(" .. EL.NO_PRICE .. ")" end
  if c.priced == 0 then return "(" .. EL.NO_PRICE .. ")" end
  if c.missing > 0 then return "(" .. EL.RoughGold(c.total) .. " + " .. EL.NO_PRICE .. ")" end
  return "(" .. EL.RoughGold(c.total) .. ")"
end

-- Rows for one inventory slot: headers and entries in display order.
-- { kind = "head", text } / { kind = "entry", id, rank, e, cost, text, group } / { kind = "nr", text }
function EL.Rows(spec, inv, ctx, priceFn, nameFn)
  local rows = {}
  local s = db and db.specs[spec]
  if not s then return rows end
  local lists = EL.SlotLists(spec, inv, ctx)
  local multi = #lists > 1
  for _, sl in ipairs(lists) do
    local L = s.s[sl]
    if multi then rows[#rows + 1] = { kind = "head", text = sl } end
    local function entry(id, rank, group)
      local e = db.entries[id]
      if not e then return end
      local c = EL.Cost(e, priceFn, nameFn)
      local lead = rank and (tostring(rank) .. ". ") or "- "
      local tags = ""
      if e.util then tags = tags .. " [utility]" end
      if e.unk then tags = tags .. " [unknown source]" end
      rows[#rows + 1] = { kind = "entry", id = id, rank = rank, e = e, cost = c, group = group, list = sl,
        text = lead .. EL.ShortName(e.n) .. " " .. EL.PriceTag(c) .. tags, stats = e.st or "" }
    end
    for i, id in ipairs(L.r or {}) do entry(id, (not L.fb) and i or nil, "ranked") end
    if L.p and #L.p > 0 then
      rows[#rows + 1] = { kind = "head", text = "Procs (not ranked)" }
      for _, id in ipairs(L.p) do entry(id, nil, "proc") end
    end
    if L.u and #L.u > 0 then
      rows[#rows + 1] = { kind = "head", text = "No stat this spec values" }
      for _, id in ipairs(L.u) do entry(id, nil, "unvalued") end
    end
    if L.nr and #L.nr > 0 then
      rows[#rows + 1] = { kind = "head", text = "Not released yet" }
      for _, x in ipairs(L.nr) do rows[#rows + 1] = { kind = "nr", text = "- " .. EL.ShortName(x.n), stats = x.st or "", why = x.why } end
    end
  end
  return rows
end

-- Flags and confidence lines for the slot (ties, close calls, Wowhead differences).
function EL.SlotNotes(spec, inv, ctx)
  local out = {}
  local s = db and db.specs[spec]
  if not s then return out end
  if s.ws == "estimated" then out[#out + 1] = "Ranked by estimated weights (not simulated)."
  else out[#out + 1] = "Ranked by simulated weights (" .. tostring(s.ws) .. ")." end
  if s.cn then out[#out + 1] = s.cn end
  for _, sl in ipairs(EL.SlotLists(spec, inv, ctx)) do
    for _, f in ipairs(s.s[sl].f or {}) do out[#out + 1] = f end
  end
  return out
end

-- Detail / Calc mats lines for an entry. fmt(copper) -> "1g 2s 3c". ageText: "AH prices as of ..." or nil.
function EL.DetailLines(e, c, fmt, ageText, hasPriceSource)
  local out = {}
  if not e then return out end
  fmt = fmt or function(x) return tostring(x) .. "c" end
  out[#out + 1] = e.n
  out[#out + 1] = "Stats: " .. tostring(e.st or "?")
  if e.src then out[#out + 1] = "Source: " .. e.src end
  if e.note then out[#out + 1] = "Note: " .. e.note end
  if c.quest then
    out[#out + 1] = "Quest reward: no AH price."
    return out
  end
  if #c.lines == 0 then
    out[#out + 1] = "Mats: none listed."
    return out
  end
  if hasPriceSource == false then out[#out + 1] = "Forever AH Prices is not loaded; mats show no price." end
  out[#out + 1] = "Mats:"
  for _, l in ipairs(c.lines) do
    if l.unit then
      out[#out + 1] = string.format("  %d x %s: %s each = %s", l.qty, l.name, fmt(l.unit), fmt(l.total))
    else
      out[#out + 1] = string.format("  %d x %s: %s", l.qty, l.name, EL.NO_PRICE)
    end
  end
  if c.priced == 0 then
    out[#out + 1] = "Total: " .. EL.NO_PRICE
  elseif c.missing > 0 then
    out[#out + 1] = string.format("Total: %s + %d mat(s) with %s", fmt(c.total), c.missing, EL.NO_PRICE)
  else
    out[#out + 1] = "Total: " .. fmt(c.total)
  end
  if type(ageText) == "string" and ageText ~= "" then out[#out + 1] = ageText end
  return out
end

-- 0.13.1 (Tim, Dec 9 2026 14:28 EST, Claude question 4): Calc mats for an enchant writes a marked block into the
-- current note, in exactly the recipe Calc mats block format: heading, "  -- Calc mats", mat lines
-- "  qty [Item] have/need — price", "  Total: ... (n items, m without price)", the AH age line, "  -- end Calc mats".
-- The heading is "Enchant: <name> (<slot>)" so a later note open can find the enchant again and refresh the block.
EL.NOTE_HEADING_PREFIX = "Enchant: "

function EL.NoteHeading(e, slotLabel)
  return EL.NOTE_HEADING_PREFIX .. tostring(e and e.n or "?") .. " (" .. tostring(slotLabel or "slot") .. ")"
end

local function noteItemLink(id, name)
  name = name or "Item"
  if id then
    return string.format("|cffffffff|Hitem:%d::::::::::::::::|h[%s]|h|r", tonumber(id) or 0, name)
  end
  return string.format("[%s]", name)
end

-- Same price suffix as the recipe block: " — no price" or " — qty x unit = line total".
local function notePriceSuffix(qty, unit, fmt)
  if type(unit) ~= "number" or unit < 0 then return " — no price" end
  return string.format(" — %dx %s = %s", qty, fmt(unit), fmt(qty * unit))
end

-- opts: includePrices, getPrice(itemId), bags / getCount, priceAgeText, priceSourceMissing. priceFn of EL.Cost is used
-- for the unit price when opts.getPrice is missing.
function EL.NoteBlockLines(e, slotLabel, opts)
  opts = opts or {}
  local fmt = ns.formatMoney or function(c) return tostring(c) .. "c" end
  local mark = ns.MAT_TRACK_CALC_MARK or "-- Calc mats"
  local endMark = ns.MAT_TRACK_CALC_END or "-- end Calc mats"
  local out = { EL.NoteHeading(e, slotLabel), "  " .. mark }
  local withPrices = opts.includePrices == true
  if e and e.q == true then
    out[#out + 1] = "  Quest reward: no AH price."
  else
    local c = EL.Cost(e, opts.getPrice, nil)
    if #c.lines == 0 then
      out[#out + 1] = "  Mats: none listed."
    else
      local total, priced, missing = 0, 0, 0
      for _, l in ipairs(c.lines) do
        local qty = l.qty
        if type(qty) == "number" and qty == math.floor(qty) then qty = math.floor(qty) end
        local have = 0
        if type(opts.getCount) == "function" then
          local ok, n = pcall(opts.getCount, l.id, l.name)
          if ok and type(n) == "number" and n >= 0 then have = math.floor(n) end
        elseif type(opts.bags) == "table" and ns.matTrackCountFor then
          have = ns.matTrackCountFor({ id = l.id, name = l.name, qty = qty }, opts.bags) or 0
        end
        local line = string.format("  %s %s %d/%d", tostring(qty), noteItemLink(l.id, l.name), have, qty)
        if withPrices then
          line = line .. notePriceSuffix(qty, l.unit, fmt)
          if l.unit then total = total + qty * l.unit; priced = priced + 1 else missing = missing + 1 end
        end
        out[#out + 1] = line
      end
      if withPrices then
        if opts.priceSourceMissing == true then
          out[#out + 1] = "  Forever AH Prices is not loaded; items show no price."
        end
        out[#out + 1] = string.format("  Total: %s (%d %s, %d without price)",
          fmt(total), priced, priced == 1 and "item" or "items", missing)
        if type(opts.priceAgeText) == "string" and opts.priceAgeText ~= "" then
          out[#out + 1] = "  " .. opts.priceAgeText
        end
      end
    end
  end
  out[#out + 1] = "  " .. endMark
  return out
end
