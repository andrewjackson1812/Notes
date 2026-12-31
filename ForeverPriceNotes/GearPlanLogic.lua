-- ForeverPriceNotes 0.6.0 GearPlanLogic.lua: the Gear Plan tab's pure logic (no frames).
-- Tim, Dec 4 2026 18:46-18:54 EST: a Gear Plan tab with the character sheet's slot layout (8 left, 8 right,
-- 3 bottom); the default plan is the BiS list for his class and spec, read-only, pre-filled with the real
-- items (icon in quality color, name, item level, stats); "Copy plan" makes editable copies (rename, delete
-- with confirmation, switch), each with its own notes box; fill a slot from that slot's BiS list, by item
-- name, or by shift-clicking an item link; per slot a hover tooltip, a clear button and the equipped piece
-- with an "equipped" mark; plan average item level next to the equipped one (0.5.0 rule); a stats summary
-- (whatever GetItemStats returns) next to the equipped totals with differences; a Non-Raid BiS / Raid BiS
-- toggle (remembered per character); per slot the WoWSims pick where the Dec 3 sweep has one for his spec
-- ("Sim"), else the guide BISDB pick ("Guide"); known sim artifacts flagged, never trusted; saved per character.
local _, ns = ...

local GP = {}
ns.GP = GP

-- ------------------------------------------------------------------ slots (Tim's sheet, tim_charsheet_1846.jpg)
GP.LEFT = { 1, 2, 3, 15, 5, 4, 19, 9 }        -- head, neck, shoulders, back, chest, shirt, tabard, wrist
GP.RIGHT = { 10, 6, 7, 8, 11, 12, 13, 14 }    -- hands, waist, legs, feet, ring 1, ring 2, trinket 1, trinket 2
GP.BOTTOM = { 16, 17, 18 }                    -- main hand, off hand, ranged / relic
GP.ALL = {}
for _, t in ipairs({ GP.LEFT, GP.RIGHT, GP.BOTTOM }) do for _, s in ipairs(t) do GP.ALL[#GP.ALL + 1] = s end end
GP.SLOT_LABEL = {
  [1] = "Head", [2] = "Neck", [3] = "Shoulders", [15] = "Back", [5] = "Chest", [4] = "Shirt", [19] = "Tabard",
  [9] = "Wrist", [10] = "Hands", [6] = "Waist", [7] = "Legs", [8] = "Feet", [11] = "Ring 1", [12] = "Ring 2",
  [13] = "Trinket 1", [14] = "Trinket 2", [16] = "Main Hand", [17] = "Off Hand", [18] = "Ranged / Relic",
}
-- Which INVTYPE_* a slot takes (GetItemInfoInstant's equipLoc).
GP.SLOT_LOCS = {
  [1] = { INVTYPE_HEAD = true }, [2] = { INVTYPE_NECK = true }, [3] = { INVTYPE_SHOULDER = true },
  [15] = { INVTYPE_CLOAK = true }, [5] = { INVTYPE_CHEST = true, INVTYPE_ROBE = true }, [4] = { INVTYPE_BODY = true },
  [19] = { INVTYPE_TABARD = true }, [9] = { INVTYPE_WRIST = true }, [10] = { INVTYPE_HAND = true },
  [6] = { INVTYPE_WAIST = true }, [7] = { INVTYPE_LEGS = true }, [8] = { INVTYPE_FEET = true },
  [11] = { INVTYPE_FINGER = true }, [12] = { INVTYPE_FINGER = true },
  [13] = { INVTYPE_TRINKET = true }, [14] = { INVTYPE_TRINKET = true },
  [16] = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true, INVTYPE_2HWEAPON = true },
  [17] = { INVTYPE_WEAPON = true, INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true },
  [18] = { INVTYPE_RANGED = true, INVTYPE_RANGEDRIGHT = true, INVTYPE_THROWN = true, INVTYPE_RELIC = true },
}
GP.PAIR = { [11] = 12, [12] = 11, [13] = 14, [14] = 13 }
-- 0.13.0: slots that take a permanent enchant (Enchant.lua / EnchantLogic.lua). No waist, ring, trinket, shirt or tabard enchants in the Forever data.
GP.ENCH_SLOT = { [1] = true, [2] = true, [3] = true, [15] = true, [5] = true, [9] = true, [10] = true, [7] = true, [8] = true, [16] = true, [17] = true, [18] = true }
-- BISDB slot names -> inventory slots.
GP.BIS_SLOT = {
  Head = { 1 }, Neck = { 2 }, Shoulder = { 3 }, Back = { 15 }, Chest = { 5 }, Wrist = { 9 }, Hands = { 10 },
  Waist = { 6 }, Legs = { 7 }, Feet = { 8 }, Finger = { 11, 12 }, Trinket = { 13, 14 },
  ["Main Hand"] = { 16 }, ["Two-Hand"] = { 16 }, ["Off Hand"] = { 17 }, Ranged = { 18 },
}

GP.SIDES = { "nonraid", "raid" }
GP.SIDE_LABEL = { nonraid = "Non-Raid BiS", raid = "Raid BiS" }
GP.SRC_LABEL = { sim = "Sim", guide = "Guide", user = "" }
GP.NAME_MAX = 40
GP.NOTES_MAX = 4000
GP.PLANS_MAX = 20

-- Is an item for this slot? equipLoc nil = not known yet (accepted; checked again when it loads).
function GP.SlotTakes(slot, equipLoc)
  local t = GP.SLOT_LOCS[slot]
  if not t then return false end
  if equipLoc == nil or equipLoc == "" then return true end
  return t[equipLoc] == true
end

-- First slot an item goes to (shift-click with no slot picked): empty ring / trinket first.
function GP.SlotForLoc(equipLoc, plan)
  if type(equipLoc) ~= "string" or equipLoc == "" then return nil end
  if equipLoc == "INVTYPE_FINGER" or equipLoc == "INVTYPE_TRINKET" then
    local a = equipLoc == "INVTYPE_FINGER" and 11 or 13
    if plan and plan.slots and plan.slots[a] and not plan.slots[a + 1] then return a + 1 end
    return a
  end
  for _, s in ipairs(GP.ALL) do
    if GP.SLOT_LOCS[s][equipLoc] and not GP.PAIR[s] then return s end
  end
  return nil
end

-- ------------------------------------------------------------------ the BiS plan (read-only, built, never saved)
-- rows = ns.BIS_Rows(key, 60, side, faction) (already ordered by slot then rank).
-- Weapons: BISDB lists "Main Hand" and "Two-Hand" separately; the side whose top row more sources agree on
-- wins (ties: two-hand when the list has no off hand). A two-hand weapon leaves the off hand empty.
function GP.GuidePicks(rows)
  local by = {}
  for _, r in ipairs(rows or {}) do
    if type(r) == "table" and r.id and r.slot then
      by[r.slot] = by[r.slot] or {}
      table.insert(by[r.slot], r)
    end
  end
  local picks, alts = {}, {}
  local function put(slot, r, twoHand)
    picks[slot] = { id = r.id, name = r.name, quality = r.quality, src = "guide", twoHand = twoHand or nil, row = r }
  end
  for name, slots in pairs(GP.BIS_SLOT) do
    local list = by[name]
    if list and name ~= "Main Hand" and name ~= "Two-Hand" then
      if #slots == 2 then
        local seen, n = {}, 0
        for _, r in ipairs(list) do
          if not seen[r.id] then
            seen[r.id] = true
            n = n + 1
            if n <= 2 then put(slots[n], r) end
          end
        end
        alts[slots[1]] = list
        alts[slots[2]] = list
      else
        put(slots[1], list[1])
        alts[slots[1]] = list
      end
    end
  end
  local mh, th = by["Main Hand"], by["Two-Hand"]
  local useTwo = false
  if th and not mh then useTwo = true
  elseif th and mh then
    local a, b = tonumber(mh[1].nsrc) or 0, tonumber(th[1].nsrc) or 0
    if b > a then useTwo = true elseif b == a and not by["Off Hand"] then useTwo = true end
  end
  if useTwo then
    put(16, th[1], true)
    picks[17] = { empty = true, why = "two-hand weapon in the main hand" }
  elseif mh then
    put(16, mh[1])
  end
  alts[16] = {}
  for _, l in ipairs({ mh or {}, th or {} }) do for _, r in ipairs(l) do alts[16][#alts[16] + 1] = r end end
  return picks, alts
end

local function copyFlags(f)
  if type(f) ~= "table" then return nil end
  local out = {}
  for i, x in ipairs(f) do out[i] = { id = x.id, name = x.name, why = x.why, rank = x.rank } end
  return out
end

-- sim = ns.GP_SIM (GearPlanSimData.lua). Returns the read-only plan for (key, side).
function GP.BuildBiS(key, side, rows, sim)
  side = side == "raid" and "raid" or "nonraid"
  local picks, alts = GP.GuidePicks(rows)
  local simSpec = type(sim) == "table" and type(key) == "string" and sim[key] or nil
  local simSide = simSpec and simSpec[side] or nil
  if simSide then
    for slot, e in pairs(simSide) do
      if e.id then
        local guide = picks[slot]
        picks[slot] = { id = e.id, name = e.name, quality = e.q, ilvl = e.ilvl, src = "sim", gain = e.gain,
          simRank = e.rank, twoHand = e.twoHand or nil, flags = copyFlags(e.flags),
          guideId = guide and guide.id or nil }
      elseif e.flags then
        picks[slot] = picks[slot] or { empty = true, why = "no guide pick" }
        picks[slot].flags = copyFlags(e.flags)
      end
    end
  end
  -- A two-hand main hand leaves the off hand empty (the sim's 2H + off-hand pairs are flagged, not used).
  local mh = picks[16]
  if mh and mh.twoHand and picks[17] and not picks[17].empty then
    picks[17] = { empty = true, why = "two-hand weapon in the main hand", flags = picks[17].flags }
  elseif mh and not mh.twoHand and picks[17] and picks[17].empty and picks[17].why == "two-hand weapon in the main hand" then
    -- sim one-hand main hand over a guide two-hander: the guide off hand comes back
    local list = rows and {} or nil
    for _, r in ipairs(rows or {}) do if r.slot == "Off Hand" then list[#list + 1] = r end end
    if list and list[1] then
      local fl = picks[17].flags
      picks[17] = { id = list[1].id, name = list[1].name, quality = list[1].quality, src = "guide", flags = fl, row = list[1] }
    end
  end
  -- Never the same ring / trinket twice: the second slot takes the next guide piece.
  for _, a in ipairs({ 11, 13 }) do
    local p1, p2 = picks[a], picks[a + 1]
    if p1 and p2 and p1.id and p1.id == p2.id then
      local nextR
      for _, r in ipairs(alts[a] or {}) do if r.id ~= p1.id then nextR = r break end end
      local fl = p2.flags
      if nextR then
        picks[a + 1] = { id = nextR.id, name = nextR.name, quality = nextR.quality, src = "guide", flags = fl, row = nextR }
      else
        picks[a + 1] = { empty = true, why = "no second piece on the list", flags = fl }
      end
    end
  end
  local nSim = 0
  for _, p in pairs(picks) do if p.src == "sim" then nSim = nSim + 1 end end
  return {
    id = "bis", kind = "bis", readOnly = true, side = side, key = key,
    name = GP.SIDE_LABEL[side], slots = picks, alts = alts, simmed = simSpec ~= nil, nSim = nSim,
  }
end

-- ------------------------------------------------------------------ saved plans (per character)
-- db.gearPlans[charKey] = { side = "nonraid"|"raid", active = "bis"|plan id, seq = n,
--   plans = { { id = "p1", name, notes, from = side, slots = { [slot] = { id = itemId, src = "sim"|"guide"|"user" } } } } }
function GP.Store(db, charKey)
  if type(db) ~= "table" or type(charKey) ~= "string" or charKey == "" then return nil end
  if type(db.gearPlans) ~= "table" then db.gearPlans = {} end
  local st = db.gearPlans[charKey]
  if type(st) ~= "table" then
    st = { side = "nonraid", active = "bis", seq = 0, plans = {} }
    db.gearPlans[charKey] = st
  end
  return st
end

local function trim(s)
  if type(s) ~= "string" then return "" end
  s = s:gsub("|", ""):gsub("[%c]", " ")
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- SavedVariables check (Logic.lua normalizeDB calls this).
function GP.Normalize(db)
  if type(db) ~= "table" then return end
  if type(db.gearPlans) ~= "table" then db.gearPlans = nil return end
  for ck, st in pairs(db.gearPlans) do
    if type(ck) ~= "string" or type(st) ~= "table" then
      db.gearPlans[ck] = nil
    else
      if st.side ~= "raid" then st.side = "nonraid" end
      st.seq = math.max(0, math.floor(tonumber(st.seq) or 0))
      if type(st.plans) ~= "table" then st.plans = {} end
      local keep, ids = {}, {}
      for _, p in ipairs(st.plans) do
        if type(p) == "table" and type(p.id) == "string" and not ids[p.id] and #keep < GP.PLANS_MAX then
          ids[p.id] = true
          p.name = trim(p.name)
          if p.name == "" then p.name = "My plan" end
          if #p.name > GP.NAME_MAX then p.name = p.name:sub(1, GP.NAME_MAX) end
          if type(p.notes) ~= "string" then p.notes = "" end
          if #p.notes > GP.NOTES_MAX then p.notes = p.notes:sub(1, GP.NOTES_MAX) end
          if type(p.slots) ~= "table" then p.slots = {} end
          for s, v in pairs(p.slots) do
            if not GP.SLOT_LOCS[s] or type(v) ~= "table" or not tonumber(v.id) then p.slots[s] = nil
            else
              v.id = math.floor(tonumber(v.id))
              if type(v.name) ~= "string" then v.name = nil end
              v.quality, v.ilvl = tonumber(v.quality), tonumber(v.ilvl)
            end
          end
          local n = tonumber(p.id:match("^p(%d+)$"))
          if n and n > st.seq then st.seq = n end
          keep[#keep + 1] = p
        end
      end
      st.plans = keep
      if st.active ~= "bis" and not ids[st.active] then st.active = "bis" end
      st.pendingDelete = nil
    end
  end
end

function GP.Find(st, id)
  if not st then return nil end
  for i, p in ipairs(st.plans) do if p.id == id then return p, i end end
  return nil
end

function GP.UniqueName(st, base)
  base = trim(base)
  if base == "" then base = "My plan" end
  if #base > GP.NAME_MAX then base = base:sub(1, GP.NAME_MAX) end
  local taken = {}
  for _, p in ipairs(st and st.plans or {}) do taken[p.name:lower()] = true end
  if not taken[base:lower()] then return base end
  for n = 2, 99 do
    local suffix = " (" .. n .. ")"
    local cand = base:sub(1, GP.NAME_MAX - #suffix) .. suffix
    if not taken[cand:lower()] then return cand end
  end
  return base
end

-- Copy plan: from the BiS plan showing (its side) or from another saved plan. Returns the new plan.
function GP.Copy(st, src, name)
  if not st or type(src) ~= "table" then return nil, "nothing to copy" end
  if #st.plans >= GP.PLANS_MAX then return nil, "you have " .. GP.PLANS_MAX .. " plans; delete one first" end
  st.seq = (tonumber(st.seq) or 0) + 1
  local p = { id = "p" .. st.seq, notes = "", slots = {}, from = src.side or src.from }
  for slot, v in pairs(src.slots or {}) do
    if type(v) == "table" and v.id then
      -- the display comes along (name / quality / item level show while the client loads the item)
      p.slots[slot] = { id = v.id, src = v.src or "user", twoHand = v.twoHand or nil, name = v.name, quality = v.quality, ilvl = v.ilvl }
    end
  end
  if src.kind ~= "bis" and type(src.notes) == "string" then p.notes = src.notes end
  local base = name
  if not base or trim(base) == "" then
    base = (src.kind == "bis") and ("My plan (" .. (GP.SIDE_LABEL[src.side] or "BiS") .. ")") or ((src.name or "My plan") .. " copy")
  end
  p.name = GP.UniqueName(st, base)
  st.plans[#st.plans + 1] = p
  st.active = p.id
  st.pendingDelete = nil
  return p
end

function GP.Rename(st, id, name)
  local p = GP.Find(st, id)
  if not p then return false, "that plan is read-only (copy it first)" end
  name = trim(name)
  if name == "" then return false, "a plan needs a name" end
  if #name > GP.NAME_MAX then name = name:sub(1, GP.NAME_MAX) end
  for _, q in ipairs(st.plans) do
    if q ~= p and q.name:lower() == name:lower() then return false, "you already have a plan called " .. q.name end
  end
  p.name = name
  return true
end

-- Delete needs two steps: DeleteAsk (shows the confirmation) then DeleteConfirm with the same id.
function GP.DeleteAsk(st, id)
  local p = GP.Find(st, id)
  if not p then return nil end
  st.pendingDelete = id
  return "Delete the plan \"" .. p.name .. "\" and its notes? This cannot be undone."
end

function GP.DeleteConfirm(st, id)
  if not st or st.pendingDelete ~= id then return false end
  st.pendingDelete = nil
  local p, i = GP.Find(st, id)
  if not p then return false end
  table.remove(st.plans, i)
  if st.active == id then
    local nextP = st.plans[i] or st.plans[i - 1]
    st.active = nextP and nextP.id or "bis"
  end
  return true
end

function GP.DeleteCancel(st)
  if st then st.pendingDelete = nil end
end

function GP.Switch(st, id)
  if not st then return false end
  if id == "bis" or GP.Find(st, id) then
    st.active = id
    st.pendingDelete = nil
    return true
  end
  return false
end

function GP.SetSide(st, side)
  if not st then return false end
  st.side = side == "raid" and "raid" or "nonraid"
  return true
end

-- Fill a slot (editable plans only). equipLoc from GetItemInfoInstant (nil = not known yet).
function GP.SetSlot(plan, slot, itemId, equipLoc, src, name)
  if type(plan) ~= "table" or plan.readOnly or plan.kind == "bis" then return false, "the BiS plan is read-only: Copy plan to change it" end
  itemId = tonumber(itemId)
  if not itemId or not GP.SLOT_LOCS[slot] then return false, "no item" end
  if not GP.SlotTakes(slot, equipLoc) then
    return false, "that item does not go in the " .. GP.SLOT_LABEL[slot] .. " slot"
  end
  plan.slots[slot] = { id = math.floor(itemId), src = src or "user", name = type(name) == "string" and name or nil }
  -- A two-hand weapon clears the off hand; an off hand next to a planned two-hander clears it.
  if slot == 16 and equipLoc == "INVTYPE_2HWEAPON" then plan.slots[17] = nil end
  if slot == 17 and plan.slots[16] and plan.slots[16].twoHand then plan.slots[16] = nil end
  if slot == 16 then plan.slots[16].twoHand = equipLoc == "INVTYPE_2HWEAPON" or nil end
  return true
end

function GP.ClearSlot(plan, slot)
  if type(plan) ~= "table" or plan.readOnly or plan.kind == "bis" then return false end
  if not plan.slots[slot] then return false end
  plan.slots[slot] = nil
  return true
end

function GP.SetNotes(plan, text)
  if type(plan) ~= "table" or plan.readOnly or plan.kind == "bis" then return false end
  text = type(text) == "string" and text or ""
  if #text > GP.NOTES_MAX then text = text:sub(1, GP.NOTES_MAX) end
  plan.notes = text
  return true
end

-- ------------------------------------------------------------------ equipped
-- equipped[slot] = item id. Rings / trinkets match in either slot (worn order does not matter).
function GP.IsEquipped(slot, itemId, equipped)
  if not itemId or type(equipped) ~= "table" then return false end
  if equipped[slot] == itemId then return true end
  local o = GP.PAIR[slot]
  return o ~= nil and equipped[o] == itemId
end

-- ------------------------------------------------------------------ stats (whatever GetItemStats returns)
GP.STAT_ORDER = {
  "ITEM_MOD_STRENGTH_SHORT", "ITEM_MOD_AGILITY_SHORT", "ITEM_MOD_STAMINA_SHORT", "ITEM_MOD_INTELLECT_SHORT",
  "ITEM_MOD_SPIRIT_SHORT", "RESISTANCE0_NAME", "ITEM_MOD_ATTACK_POWER_SHORT", "ITEM_MOD_RANGED_ATTACK_POWER_SHORT",
  "ITEM_MOD_HIT_RATING_SHORT", "ITEM_MOD_CRIT_RATING_SHORT", "ITEM_MOD_SPELL_POWER_SHORT",
  "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "ITEM_MOD_HIT_SPELL_RATING_SHORT",
  "ITEM_MOD_CRIT_SPELL_RATING_SHORT", "ITEM_MOD_MANA_REGENERATION_SHORT", "ITEM_MOD_POWER_REGEN0_SHORT",
  "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", "ITEM_MOD_DODGE_RATING_SHORT", "ITEM_MOD_PARRY_RATING_SHORT",
  "ITEM_MOD_BLOCK_RATING_SHORT", "ITEM_MOD_BLOCK_VALUE_SHORT", "RESISTANCE1_NAME", "RESISTANCE2_NAME",
  "RESISTANCE3_NAME", "RESISTANCE4_NAME", "RESISTANCE5_NAME", "RESISTANCE6_NAME",
}
GP.STAT_FALLBACK = {
  ITEM_MOD_STRENGTH_SHORT = "Strength", ITEM_MOD_AGILITY_SHORT = "Agility", ITEM_MOD_STAMINA_SHORT = "Stamina",
  ITEM_MOD_INTELLECT_SHORT = "Intellect", ITEM_MOD_SPIRIT_SHORT = "Spirit", RESISTANCE0_NAME = "Armor",
  ITEM_MOD_ATTACK_POWER_SHORT = "Attack Power", ITEM_MOD_RANGED_ATTACK_POWER_SHORT = "Ranged Attack Power",
  ITEM_MOD_HIT_RATING_SHORT = "Hit", ITEM_MOD_CRIT_RATING_SHORT = "Crit", ITEM_MOD_SPELL_POWER_SHORT = "Spell Power",
  ITEM_MOD_SPELL_DAMAGE_DONE_SHORT = "Spell Damage", ITEM_MOD_SPELL_HEALING_DONE_SHORT = "Healing",
  ITEM_MOD_HIT_SPELL_RATING_SHORT = "Spell Hit", ITEM_MOD_CRIT_SPELL_RATING_SHORT = "Spell Crit",
  ITEM_MOD_MANA_REGENERATION_SHORT = "Mana per 5 sec.", ITEM_MOD_POWER_REGEN0_SHORT = "Mana per 5 sec.",
  ITEM_MOD_DEFENSE_SKILL_RATING_SHORT = "Defense", ITEM_MOD_DODGE_RATING_SHORT = "Dodge",
  ITEM_MOD_PARRY_RATING_SHORT = "Parry", ITEM_MOD_BLOCK_RATING_SHORT = "Block", ITEM_MOD_BLOCK_VALUE_SHORT = "Block Value",
  RESISTANCE1_NAME = "Holy Resistance", RESISTANCE2_NAME = "Fire Resistance", RESISTANCE3_NAME = "Nature Resistance",
  RESISTANCE4_NAME = "Frost Resistance", RESISTANCE5_NAME = "Shadow Resistance", RESISTANCE6_NAME = "Arcane Resistance",
}
local ORDER_IX = {}
for i, k in ipairs(GP.STAT_ORDER) do ORDER_IX[k] = i end

function GP.StatLabel(key, globals)
  local g = globals and globals[key]
  if type(g) == "string" and g ~= "" and not g:find("%%") then return g end
  if GP.STAT_FALLBACK[key] then return GP.STAT_FALLBACK[key] end
  local s = tostring(key):gsub("^ITEM_MOD_", ""):gsub("_SHORT$", ""):gsub("_", " "):lower()
  return (s:gsub("^%l", string.upper))
end

-- statsList = { statTable, ... } (GetItemStats results; nil entries skipped). Sums every numeric key.
function GP.Totals(statsList)
  local t = {}
  for _, st in pairs(statsList or {}) do
    if type(st) == "table" then
      for k, v in pairs(st) do
        v = tonumber(v)
        if type(k) == "string" and v and v == v then t[k] = (t[k] or 0) + v end
      end
    end
  end
  return t
end

-- Rows for the summary / the pinned compare: every key either side has, known keys in a fixed order.
function GP.Compare(planT, eqT, globals)
  planT, eqT = planT or {}, eqT or {}
  local keys, seen = {}, {}
  for _, t in ipairs({ planT, eqT }) do
    for k in pairs(t) do if not seen[k] then seen[k] = true; keys[#keys + 1] = k end end
  end
  table.sort(keys, function(a, b)
    local ia, ib = ORDER_IX[a] or 1000, ORDER_IX[b] or 1000
    if ia ~= ib then return ia < ib end
    return a < b
  end)
  local rows = {}
  for _, k in ipairs(keys) do
    local p, e = planT[k] or 0, eqT[k] or 0
    if p ~= 0 or e ~= 0 then
      rows[#rows + 1] = { key = k, label = GP.StatLabel(k, globals), plan = p, eq = e, diff = p - e }
    end
  end
  return rows
end

local function fmtNum(x)
  if x == math.floor(x) then return tostring(math.floor(x)) end
  return string.format("%.1f", x)
end
GP.FmtNum = fmtNum

-- "+5" green, "-3" red, "0" gray (plan minus equipped: more of a stat is better).
function GP.Diff(d)
  d = tonumber(d) or 0
  if d > 0 then return "+" .. fmtNum(d), "1eff00" end
  if d < 0 then return "-" .. fmtNum(-d), "ff2020" end
  return "0", "9d9d9d"
end

-- ------------------------------------------------------------------ item level (0.5.0 rule, ItemLevelLogic)
-- infos[slot] = { level = n|nil, loc = equipLoc, cached = bool } for the plan's items.
function GP.AvgItemLevel(infos, rule)
  local IL = ns.ILVL
  if not IL then return nil end
  return IL.Compute(infos, rule)
end

-- ------------------------------------------------------------------ source line + guide link
-- r = the BIS_Rows row (guide picks carry it). Returns the text and what a click opens.
function GP.SourceText(pick)
  if type(pick) ~= "table" then return nil end
  if pick.row and ns.BIS_SourceLine then
    local ok, t = pcall(ns.BIS_SourceLine, pick.row)
    if ok and type(t) == "string" and t ~= "" then return t end
  end
  if ns.ItemSource_Line and pick.id then
    local ok, t = pcall(ns.ItemSource_Line, pick.id)
    if ok and type(t) == "string" and t ~= "" then return t end
  end
  return nil
end

-- 0.8.0 (Tim 11:33 brief): where each planned item comes from, for every slot. Text only from the data
-- Notes already has (ISRC / BiS source line: boss, place and the drop chance where the data has one).
-- Returns text, known (false = orange "Source not known yet"). Empty slots return nil.
GP.SRC_UNKNOWN = "Source not known yet"
GP.SRC_UNKNOWN_HEX = "ff9933"
function GP.SlotSource(pick)
  if type(pick) ~= "table" or not pick.id then return nil, nil end
  local t = GP.SourceText(pick)
  if type(t) ~= "string" or t == "" or t:find("^Source not known yet") then return GP.SRC_UNKNOWN, false end
  return t, true
end

-- How the sources are shown at this size (Tim 11:33): "line" = on each slot's second line (wide),
-- "switch" = a Stats | Sources switch in the middle panel (medium), "button" = a Sources button that
-- opens the overlay (narrow), "overlay" = a Stats | Sources switch inside the Stats overlay (narrowest).
GP.SRC_LINE_COLW = 240
function GP.SourcesMode(L)
  if type(L) ~= "table" then return "button" end
  if L.mode == "narrow" then return L.srcInOverlay and "overlay" or "button" end
  if (L.colW or 0) >= GP.SRC_LINE_COLW and (L.slotH or 0) - 2 >= 26 then return "line" end
  return "switch"
end

-- ------------------------------------------------------------------ item search by name
-- index = { { id, name }, ... } (BISDB items + names the client already knows). Case-insensitive,
-- every word must match; starts-with first, then shorter names; at most max results.
function GP.Search(index, query, max)
  max = max or 30
  if ns.SearchIsEmpty and ns.SearchIsEmpty(query) then return {} end
  local raw = ns.SearchNorm and ns.SearchNorm(trim(query)) or trim(query):lower()
  query = ns.SearchQuery and ns.SearchQuery(trim(query)) or trim(query):lower()
  if #query < 2 then return {} end
  local words = {}
  for w in query:gmatch("%S+") do words[#words + 1] = w end
  local hits = {}
  for _, it in ipairs(index or {}) do
    local n = it.searchFold
    if not n and type(it.name) == "string" then
      n = ns.SearchNorm and ns.SearchNorm(it.name) or it.name:lower()
      it.searchFold = n
    end
    if n then
      local ok = true
      for _, w in ipairs(words) do
        if not ((ns.SearchFindNorm and ns.SearchFindNorm(n, w)) or n:find(w, 1, true)) then ok = false break end
      end
      if ok then
        local at = (ns.SearchFindNorm and ns.SearchFindNorm(n, query)) or n:find(query, 1, true)
        local starts = (ns.SearchIsPrefix and ns.SearchIsPrefix(n, at)) or n:sub(1, #query) == query
        local typed = raw ~= "" and n:sub(1, #raw) == raw
        hits[#hits + 1] = { id = it.id, name = it.name, starts = starts, typed = typed }
      end
    end
  end
  table.sort(hits, function(a, b)
    if a.typed ~= b.typed then return a.typed end
    if a.starts ~= b.starts then return a.starts end
    if #a.name ~= #b.name then return #a.name < #b.name end
    return a.name < b.name
  end)
  local out = {}
  for i = 1, math.min(max, #hits) do out[i] = hits[i] end
  return out
end

-- ------------------------------------------------------------------ click modes (Tim 18:48)
-- shift: chat box open -> link into chat; else the pinned stats window with the equipped compare.
-- ctrl (his Windows key; IsModifiedClick("DRESSUP")): the dressing room. Plain left: pick an item (editable
-- plans) or nothing (BiS plan). Right: the item's source in the Quests search. Read at click time.
function GP.ClickAction(button, shift, dress, chatOpen, editable)
  if button == "RightButton" then return "source" end
  if shift then return chatOpen and "chat" or "pin" end
  if dress then return "dress" end
  if editable then return "pick" end
  return "none"
end

-- ------------------------------------------------------------------ layout (pure; the UI and the kit use it)
GP.BAR_H, GP.TOGGLE_H, GP.ROW_GAP = 22, 20, 4
GP.SLOT_MIN, GP.SLOT_MAX = 17, 36
GP.MID_MIN, GP.MID_WIDE = 170, 230
GP.NAME_MIN = 64
GP.ENCH_GUTTER = 16 -- 0.13.0: the "E" (enchants) button next to the x on enchantable slots
GP.PIN_W = 300

-- w, h = the Gear Plan panel; state = { editable = bool, nPlans = n }. Rects use panel coordinates.
-- Wide: left slots | stats + notes | right slots, weapons below. Narrow (< 2 slot columns + MID_MIN):
-- the middle column becomes an overlay opened by the Stats / Notes buttons, slots use the full width.
function GP.Layout(w, h, state)
  state = state or {}
  local rects = {}
  local function add(r) rects[#rects + 1] = r; return r end
  add({ name = "gearPanel", x = 0, y = 0, w = w, h = h, role = "root" })
  local y = 0
  -- plan bar: picker | Copy plan | Rename | Delete (Rename / Delete only for saved plans). Narrow panels:
  -- no "Plan:" label and shorter buttons so the picker keeps at least ~70 px (its tooltip has the name).
  local full = 72 + 4 + (state.editable and (60 + 4 + 54 + 4) or 0)
  local compact = w - full - 34 < 100
  local btnW = compact and { copy = 40, rename = 52, delete = 48 } or { copy = 72, rename = 60, delete = 54 }
  local right = w
  local function barBtn(name, bw, label)
    right = right - bw
    add({ name = name, x = right, y = y, w = bw, h = GP.BAR_H, role = "button", label = label, textW = #label * 6, clipW = bw - 8,
      clipped = #label * 6 > bw - 8 })
    right = right - 4
  end
  if state.editable then
    barBtn("gpDelete", btnW.delete, "Delete")
    barBtn("gpRename", btnW.rename, "Rename")
  end
  barBtn("gpCopy", btnW.copy, compact and "Copy" or "Copy plan")
  local px = compact and 0 or 34
  if not compact then add({ name = "gpPlanLabel", x = 0, y = y + 4, w = 30, h = 14, role = "label", label = "Plan:" }) end
  add({ name = "gpPicker", x = px, y = y, w = math.max(40, right - px), h = GP.BAR_H, role = "button", tooltip = true,
    label = state.planName or "Non-Raid BiS" })
  y = y + GP.BAR_H + GP.ROW_GAP
  -- toggle (BiS view only) + avg item level line. Narrow panels: the Stats / Notes buttons sit at the left
  -- of this row and the toggle buttons use short labels (their tooltip has the full name).
  local body0 = y + GP.TOGGLE_H + GP.ROW_GAP
  local slotH0 = math.floor((h - body0 - GP.ROW_GAP * 2) / 9)
  if slotH0 > GP.SLOT_MAX then slotH0 = GP.SLOT_MAX end
  if slotH0 < GP.SLOT_MIN then slotH0 = GP.SLOT_MIN end
  local colW0 = (slotH0 - 4) + 4 + GP.NAME_MIN + 18
  local narrow = w < 2 * colW0 + GP.MID_MIN + 16
  local left = 0
  local srcInOverlay = false
  if narrow then
    add({ name = "gpStatsBtn", x = 0, y = y, w = 48, h = GP.TOGGLE_H, role = "button", label = "Stats" })
    if state.editable then add({ name = "gpNotesBtn", x = 52, y = y, w = 48, h = GP.TOGGLE_H, role = "button", label = "Notes" }) end
    left = state.editable and 104 or 52
    -- 0.8.0: narrow panels get a Sources button (opens the sources list as the overlay). When the row has no
    -- room for it (the item level line would get under 40 px), the Stats overlay carries a Stats | Sources
    -- switch instead (same as medium widths).
    local togW = state.editable and 0 or (62 + 44 + 8)
    if w - (left + 64) - togW >= 40 then
      add({ name = "gpSourcesBtn", x = left, y = y, w = 60, h = GP.TOGGLE_H, role = "button", label = "Sources" })
      left = left + 64
    else
      srcInOverlay = true
    end
  end
  local togRight = w
  if not state.editable then
    local short = narrow or w < 2 * 92 + 4 + 120
    local t1, t2 = short and "Non-Raid" or "Non-Raid BiS", short and "Raid" or "Raid BiS"
    local w1, w2 = short and 62 or 92, short and 44 or 92
    add({ name = "gpToggleNonRaid", x = w - w1 - w2 - 4, y = y, w = w1, h = GP.TOGGLE_H, role = "button", label = t1, tooltip = true,
      textW = #t1 * 6, clipW = w1 - 8, clipped = #t1 * 6 > w1 - 8 })
    add({ name = "gpToggleRaid", x = w - w2, y = y, w = w2, h = GP.TOGGLE_H, role = "button", label = t2, tooltip = true,
      textW = #t2 * 6, clipW = w2 - 8, clipped = #t2 * 6 > w2 - 8 })
    togRight = w - w1 - w2 - 8
  end
  -- 0.13.1 (Tim 14:28 EST, Claude question 3): an "Enchants" button on the toggle row, left of the Non-Raid / Raid
  -- toggles (at the right edge on editable plans). It opens the enchant panel with the slot list at the top.
  -- Only place it when the item-level line still has at least 40 px (same room rule as the narrow Sources button).
  do
    local ew = 66
    if togRight - left - ew - 4 >= 40 then
      add({ name = "gpEnchantsBtn", x = togRight - ew, y = y, w = ew, h = GP.TOGGLE_H, role = "button", label = "Enchants", tooltip = true })
      togRight = togRight - ew - 4
    end
  end
  add({ name = "gpIlvl", x = left, y = y, w = math.max(10, togRight - left), h = GP.TOGGLE_H, role = "label", tooltip = true,
    label = state.ilvlText or "Item Level  plan 62.4  equipped 61.3" })
  y = body0
  -- body
  local bodyH = h - y
  local slotH = math.floor((bodyH - GP.ROW_GAP * 2) / 9) -- 8 rows + the weapon row
  if slotH > GP.SLOT_MAX then slotH = GP.SLOT_MAX end
  if slotH < GP.SLOT_MIN then slotH = GP.SLOT_MIN end
  -- Narrow panels: three weapon slots in one row would leave < 60 px for a name, so main hand + off hand
  -- share a row and ranged / relic gets the row below (one more row; slots shrink to fit).
  local twoRows = narrow and (math.floor((w - 8) / 3) - (slotH - 4) - 26 < 60)
  if twoRows then
    slotH = math.floor((bodyH - GP.ROW_GAP * 2) / 10)
    if slotH > GP.SLOT_MAX then slotH = GP.SLOT_MAX end
    if slotH < GP.SLOT_MIN then slotH = GP.SLOT_MIN end
  end
  -- Narrow panels: the icon grows with the row height, so cap the rows to keep >= 60 px for the name.
  if narrow then
    local cw = math.floor((w - 8) / 2)
    if slotH - 4 > cw - 86 then slotH = math.max(GP.SLOT_MIN, cw - 82) end
  end
  local icon = slotH - 4
  local colW -- icon, name (>= NAME_MIN), clear button
  local midW = narrow and 0 or math.min(GP.MID_WIDE + 80, math.max(GP.MID_MIN, math.floor(w * 0.36)), w - 16 - 2 * colW0)
  if not narrow then colW = math.floor((w - midW - 16) / 2) else colW = math.floor((w - 8) / 2) end
  -- 0.13.0: where the "E" (enchants) button goes: "gutter" = its own 16 px next to the x (the name keeps >= 60 px),
  -- "shared" = the x's spot (shown only while the x is hidden: BiS plan or empty slot).
  local function enchMode(slot, sw)
    if not GP.ENCH_SLOT[slot] then return nil end
    return (sw - icon - 8 - 18 - GP.ENCH_GUTTER >= 60) and "gutter" or "shared"
  end
  local function slotRect(slot, x, yy, rightSide)
    add({ name = "slot" .. slot, x = x, y = yy, w = colW, h = slotH - 2, role = "slot", tooltip = true,
      label = GP.SLOT_LABEL[slot], slot = slot, icon = icon, rightSide = rightSide, ench = enchMode(slot, colW) })
  end
  for i, s in ipairs(GP.LEFT) do slotRect(s, 0, y + (i - 1) * slotH, false) end
  for i, s in ipairs(GP.RIGHT) do slotRect(s, w - colW, y + (i - 1) * slotH, true) end
  local wy = y + 8 * slotH + GP.ROW_GAP
  if twoRows then
    add({ name = "slot16", x = 0, y = wy, w = colW, h = slotH - 2, role = "slot", tooltip = true, label = GP.SLOT_LABEL[16], slot = 16, icon = icon, ench = enchMode(16, colW) })
    add({ name = "slot17", x = w - colW, y = wy, w = colW, h = slotH - 2, role = "slot", tooltip = true, label = GP.SLOT_LABEL[17], slot = 17, icon = icon, rightSide = true, ench = enchMode(17, colW) })
    wy = wy + slotH
    add({ name = "slot18", x = 0, y = wy, w = colW, h = slotH - 2, role = "slot", tooltip = true, label = GP.SLOT_LABEL[18], slot = 18, icon = icon, ench = enchMode(18, colW) })
  else
    local wW = math.min(colW, math.floor((w - 8) / 3))
    for i, s in ipairs(GP.BOTTOM) do
      add({ name = "slot" .. s, x = math.floor((w - 3 * wW - 8) / 2) + (i - 1) * (wW + 4), y = wy, w = wW, h = slotH - 2,
        role = "slot", tooltip = true, label = GP.SLOT_LABEL[s], slot = s, icon = icon, ench = enchMode(s, wW) })
    end
  end
  local midH = 8 * slotH - 2
  if narrow then
    if state.overlay then
      add({ name = "gpOverlay", x = 0, y = y, w = w, h = midH, role = "overlay", label = state.overlay })
      if srcInOverlay and (state.overlay == "Stats" or state.overlay == "Sources") then
        add({ name = "gpSrcSwitch", x = w - 62, y = y + 2, w = 58, h = 16, role = "button", tooltip = true, parent = "gpOverlay",
          label = state.overlay == "Sources" and "Stats" or "Sources" })
      end
    end
  else
    local mx = colW + 8
    local statsH = state.editable and math.floor(midH * 0.55) or midH
    add({ name = "gpStats", x = mx, y = y, w = midW, h = statsH, role = "panel", label = "Plan vs equipped" })
    -- 0.8.0: medium widths (slot columns too narrow for a source line) switch the panel between Stats and Sources.
    if colW < GP.SRC_LINE_COLW or slotH - 2 < 26 then
      add({ name = "gpSrcSwitch", x = mx + midW - 62, y = y + 2, w = 58, h = 16, role = "button", tooltip = true, parent = "gpStats",
        label = state.srcView and "Stats" or "Sources" })
    end
    if state.editable then
      add({ name = "gpNotes", x = mx, y = y + statsH + 4, w = midW, h = midH - statsH - 4, role = "edit", label = "Plan notes" })
    end
  end
  local need = wy + slotH
  return { rects = rects, winW = w, winH = h, mode = narrow and "narrow" or "wide", slotH = slotH, colW = colW, weaponRows = twoRows and 2 or 1,
    midW = midW, need = need, fits = need <= h + 0.5, srcInOverlay = srcInOverlay or nil }
end

-- Pinned stats window position: inside the screen (UI units), never off an edge.
function GP.PinPlace(anchorX, anchorY, pinW, pinH, screenW, screenH)
  local x, y = anchorX + 8, anchorY
  if x + pinW > screenW then x = anchorX - pinW - 8 end
  if x < 0 then x = 0 end
  if x + pinW > screenW then x = math.max(0, screenW - pinW) end
  if y + pinH > screenH then y = screenH - pinH end
  if y < 0 then y = 0 end
  return x, y
end
