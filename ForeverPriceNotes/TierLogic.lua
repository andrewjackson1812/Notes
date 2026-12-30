-- ForeverPriceNotes 0.8.0: Tier tab data and layout. Pure Lua (no frames), shared by Tier.lua and the
-- check kit (lessons 31/32: one planner for the UI and the tests).
-- Tim Dec 5 01:07 EST approved mockups 070_1..070_5: class picker (player's class first), tier selector
-- Dungeon Set / Dungeon Set 2 / Raid Tier 1, spec stepper, rows with slot / item / source / drop %, every
-- number marked with where it came from, and a set bonus preview (Raid Tier 1 tagged placeholder).
-- Lesson 73: TierDB stores only the set facts nobody else has. Bosses, instances, Notes drop rates and
-- quest titles come from RewardDB, professions from ProfDB, spec lists from BISDB. The indexes below are
-- built at run time and never saved.
local _, ns = ...
ns = ns or {}

local T = {}
ns.Tier = T

T.DB_ADDON = "ForeverPriceNotes_TierDB"

T.CLASSES = {
  { cls = "DRUID", label = "Druid" },
  { cls = "HUNTER", label = "Hunter" },
  { cls = "MAGE", label = "Mage" },
  { cls = "PALADIN", label = "Paladin" },
  { cls = "PRIEST", label = "Priest" },
  { cls = "ROGUE", label = "Rogue" },
  { cls = "SHAMAN", label = "Shaman" },
  { cls = "WARLOCK", label = "Warlock" },
  { cls = "WARRIOR", label = "Warrior" },
}

-- short labels are mockup 070_5's narrow-window wording.
T.TIERS = {
  { key = "t0", label = "Dungeon Set", short = "Dungeon Set" },
  { key = "t05", label = "Dungeon Set 2", short = "Set 2" },
  { key = "t1", label = "Raid Tier 1", short = "Raid T1" },
}

-- Cell colors (legend in Tier.lua uses the same table).
T.HEX = {
  wh = "1eff00",      -- Wowhead Forever tooltip rate
  rdb = "4fb4ff",     -- Notes RewardDB rate
  quest = "aaaaaa",   -- Quest reward
  craft = "c080ff",   -- crafted
  unknown = "ff9933", -- not known yet
  dim = "9d9d9d",
  boe = "ffd100",     -- Binds when equipped
  bop = "9d9d9d",     -- Binds when picked up
}

local QUALITY_HEX = {
  [0] = "9d9d9d", [1] = "ffffff", [2] = "1eff00", [3] = "0070dd",
  [4] = "a335ee", [5] = "ff8000", [6] = "e6cc80", [7] = "00ccff",
}
T.QUALITY_HEX = QUALITY_HEX

local SLOT_ORDER = { Head = 1, Shoulder = 2, Chest = 3, Wrist = 4, Hands = 5, Waist = 6, Legs = 7, Feet = 8, Raid = 9 }

-- ---------------------------------------------------------------- load

local db, loadErr = nil, nil
local idx = nil

local function inCombat()
  return ns.IsInCombat and ns.IsInCombat() or false
end

function T.Adopt(t)
  if type(t) ~= "table" or type(t.classes) ~= "table" or type(t.tiers) ~= "table" then
    loadErr = "Tier data is damaged. Reinstall the ForeverPriceNotes_TierDB folder."
    return false
  end
  db, loadErr, idx = t, nil, nil
  return true
end

function T.IsLoaded() return db ~= nil end
function T.LoadError() return loadErr end
function T.DB() return db end

-- Lessons 7/70: LoadAddOn under pcall, never in combat.
function T.Load()
  if db then return true end
  local g = rawget(_G, "ForeverPriceNotes_TierDB")
  if type(g) == "table" then return T.Adopt(g) end
  if inCombat() then
    loadErr = "Tier data loads out of combat. Open the Tier tab again after combat."
    return false
  end
  local loaded, reason, pcallOk, pcallErr
  if ns.CallLoadAddOn then
    loaded, reason, pcallOk, pcallErr = ns.CallLoadAddOn(T.DB_ADDON)
  else
    loadErr = "Tier data could not load (no LoadAddOn on this client)."
    return false
  end
  g = rawget(_G, "ForeverPriceNotes_TierDB")
  if pcallOk and type(g) == "table" then return T.Adopt(g) end
  if not pcallOk then
    loadErr = pcallErr == "no LoadAddOn" and "Tier data could not load (no LoadAddOn on this client)."
      or ("Tier data could not load (" .. tostring(pcallErr) .. ").")
    return false
  end
  local why = ns.DataAddonFailReason and ns.DataAddonFailReason(T.DB_ADDON, loaded, reason) or reason
  if why == "DISABLED" then
    loadErr = ns.AddOnDisabledMessage(T.DB_ADDON)
  elseif why == "MISSING" then
    loadErr = "Tier data is not installed. The ForeverPriceNotes_TierDB folder is missing."
  else
    loadErr = "Tier data could not load" .. (why and (" (" .. tostring(why) .. ")") or "") .. "."
  end
  return false
end

-- The other stores the Tier tab reads. Each loads only out of combat.
function T.LoadStores()
  if inCombat() then return false end
  if ns.RW and ns.RW.Load and not (ns.RW.IsLoaded and ns.RW.IsLoaded()) then pcall(ns.RW.Load) end
  if ns.BIS_Load and not (ns.BIS_DB and ns.BIS_DB()) then pcall(ns.BIS_Load) end
  if ns.Prof_Catalog then pcall(ns.Prof_Catalog) end
  idx = nil
  return true
end

function T.ResetIndex() idx = nil end

-- ---------------------------------------------------------------- run time indexes

local function eachSet(fn)
  if not db then return end
  for cls, tiers in pairs(db.classes) do
    for tk, sets in pairs(tiers) do
      for _, set in ipairs(sets) do fn(cls, tk, set) end
    end
  end
end

local function buildIndex()
  local want = {}
  eachSet(function(_, _, set)
    for _, r in ipairs(set.rows or {}) do want[r.id] = true end
  end)
  idx = { drops = {}, trash = {}, quests = {}, crafts = {}, bis = {} }
  local R = ns.RW and ns.RW.DB and ns.RW.DB()
  if type(R) == "table" then
    for _, d in pairs(R.drops or {}) do
      local inst = d[1]
      for _, b in ipairs(d.bosses or {}) do
        local ids, rates = b[2] or {}, b[3] or {}
        for i, id in ipairs(ids) do
          if want[id] then
            local l = idx.drops[id] or {}
            idx.drops[id] = l
            l[#l + 1] = { boss = b[1], inst = inst, rate10 = tonumber(rates[i]) or 0, raid = d.raid and true or false }
          end
        end
      end
      for _, id in ipairs(d.trash or {}) do
        if want[id] then
          local l = idx.trash[id] or {}
          idx.trash[id] = l
          l[#l + 1] = inst
        end
      end
    end
    for _, l in pairs(idx.drops) do
      table.sort(l, function(a, b)
        if a.rate10 ~= b.rate10 then return a.rate10 > b.rate10 end
        return tostring(a.boss) < tostring(b.boss)
      end)
    end
    for qid, q in pairs(R.q or {}) do
      for _, key in ipairs({ "r", "c" }) do
        local t = q[key]
        if type(t) == "table" then
          for i = 1, #t, 2 do
            if want[t[i]] then
              local l = idx.quests[t[i]] or {}
              idx.quests[t[i]] = l
              l[#l + 1] = qid
            end
          end
        end
      end
    end
    for _, l in pairs(idx.quests) do table.sort(l) end
  end
  local cat = ns.Prof_Catalog and (function()
    local ok, c = pcall(ns.Prof_Catalog)
    return ok and c or nil
  end)() or nil
  if type(cat) == "table" then
    local pname = {}
    for _, p in ipairs(cat.profs or {}) do pname[p.id] = p.name end
    for prof, list in pairs(cat.recipes or {}) do
      for _, r in ipairs(list) do
        if r.it and want[r.it] and not idx.crafts[r.it] then
          idx.crafts[r.it] = { prof = pname[prof] or tostring(prof), skill = tonumber(r.sk) or 0 }
        end
      end
    end
  end
  local B = ns.BIS_DB and ns.BIS_DB()
  if type(B) == "table" and type(B.lists) == "table" then
    for key, lv in pairs(B.lists) do
      local set = {}
      for _, s in pairs(lv) do
        for id in tostring(s):gmatch("%d+:(%d+):") do
          id = tonumber(id)
          if want[id] then set[id] = true end
        end
      end
      idx.bis[key] = set
    end
  end
  return idx
end

local function I() return idx or buildIndex() end
T.Index = I

-- ---------------------------------------------------------------- pickers

function T.ClassIndex(cls)
  for i, c in ipairs(T.CLASSES) do if c.cls == cls then return i end end
  return nil
end

function T.ClassLabel(cls)
  local i = T.ClassIndex(cls)
  return i and T.CLASSES[i].label or tostring(cls)
end

function T.TierIndex(key)
  for i, t in ipairs(T.TIERS) do if t.key == key then return i end end
  return nil
end

function T.TierLabel(key, short)
  local i = T.TierIndex(key)
  if not i then return tostring(key) end
  return short and T.TIERS[i].short or T.TIERS[i].label
end

function T.Sets(cls, tierKey)
  local c = db and db.classes[cls]
  return c and c[tierKey] or {}
end

local function bisSpecs(cls)
  if ns.BIS_Specs then
    local ok, s = pcall(ns.BIS_Specs, cls)
    if ok and type(s) == "table" then return s end
  end
  return {}
end

local function slugLabel(key, cls)
  for _, s in ipairs(bisSpecs(cls)) do
    if s.key == key then return s.label end
  end
  local parts = {}
  for w in tostring(key):gmatch("[^%-]+") do parts[#parts + 1] = w:sub(1, 1):upper() .. w:sub(2) end
  return table.concat(parts, " ")
end

-- Spec stepper options. t0: none (all specs share one set). t05: All variants + the class's BiS specs.
-- t1: one per set, labeled with the spec Wowhead names in the set's bonus spells.
function T.Options(cls, tierKey)
  local out = {}
  if tierKey == "t05" then
    out[1] = { key = "all", label = "All variants" }
    for _, s in ipairs(bisSpecs(cls)) do out[#out + 1] = { key = s.key, label = s.label } end
  elseif tierKey == "t1" then
    for _, set in ipairs(T.Sets(cls, "t1")) do
      local labs = {}
      for _, k in ipairs(set.specKeys or {}) do labs[#labs + 1] = slugLabel(k, cls) end
      local spec = (#labs > 0) and table.concat(labs, " / ") or nil
      out[#out + 1] = { key = set.set, label = spec and (spec .. " - " .. set.name) or set.name, spec = spec,
        specKeys = set.specKeys }
    end
  end
  return out
end

-- The default option: the player's spec where it matches, else the first one.
function T.DefaultOption(cls, tierKey, mySpec)
  local opts = T.Options(cls, tierKey)
  if #opts == 0 then return nil end
  if mySpec then
    for _, o in ipairs(opts) do
      if o.key == mySpec then return o.key end
      for _, k in ipairs(o.specKeys or {}) do if k == mySpec then return o.key end end
    end
  end
  return opts[1].key
end

function T.ValidOption(cls, tierKey, key)
  for _, o in ipairs(T.Options(cls, tierKey)) do if o.key == key then return key end end
  return nil
end

-- Wrap-around stepper helper (lesson 49: steppers, not dropdowns).
function T.Step(list, cur, dir, keyOf)
  local n = #list
  if n == 0 then return nil end
  local at = 1
  for i = 1, n do if (keyOf and keyOf(list[i]) or list[i]) == cur then at = i break end end
  at = ((at - 1 + (dir or 1)) % n) + 1
  return keyOf and keyOf(list[at]) or list[at]
end

-- ---------------------------------------------------------------- cells

local function pct10(rate10)
  return string.format("%.1f%%", rate10 / 10)
end
local function pct100(h)
  return string.format("%.2f%%", h / 100)
end
T.Pct10, T.Pct100 = pct10, pct100

local function color(hex, s) return "|cff" .. hex .. s .. "|r" end

-- One row's drop % cell: { text = colored, plain = text, kind = ..., lines = { tooltip lines } }.
function T.RateCell(row, set)
  local ix = I()
  if row.kind == "quest" then
    return { text = color(T.HEX.quest, "Quest reward"), plain = "Quest reward", kind = "quest",
      lines = { "Quest reward: no drop chance." } }
  elseif row.kind == "craft" then
    return { text = color(T.HEX.craft, "Crafted"), plain = "Crafted", kind = "craft", lines = { "Crafted: no drop chance." } }
  elseif row.kind == "raid" then
    return { text = color(T.HEX.unknown, "not known yet"), plain = "not known yet", kind = "unknown",
      lines = { "Drop chance: not known yet. " .. T.RaidOpenClause() } }
  end
  local top = ix.drops[row.id] and ix.drops[row.id][1]
  local rdb = top and top.rate10 > 0 and top.rate10 or nil
  local wh = tonumber(row.wh)
  if wh and rdb then
    local same = math.abs(wh / 10 - rdb) < 0.5 -- equal after rounding to RewardDB's tenths
    if same then
      return { text = color(T.HEX.wh, pct100(wh)), plain = pct100(wh), kind = "wh",
        lines = { "Drop chance " .. pct100(wh) .. " (Wowhead Forever tooltip).",
          "Notes RewardDB agrees: " .. pct10(rdb) .. " from " .. tostring(top.boss) .. "." } }
    end
    local plain = pct100(wh) .. " / " .. pct10(rdb)
    return { text = color(T.HEX.wh, pct100(wh)) .. color(T.HEX.dim, " / ") .. color(T.HEX.rdb, pct10(rdb)),
      plain = plain, kind = "both",
      lines = { "Wowhead Forever tooltip: " .. pct100(wh) .. ".",
        "Notes RewardDB: " .. pct10(rdb) .. " from " .. tostring(top.boss) .. ".",
        "The two sources disagree. Notes shows both and does not average them." } }
  elseif wh then
    return { text = color(T.HEX.wh, pct100(wh)), plain = pct100(wh), kind = "wh",
      lines = { "Drop chance " .. pct100(wh) .. " (Wowhead Forever tooltip). Notes RewardDB has no rate for it." } }
  elseif rdb then
    return { text = color(T.HEX.rdb, pct10(rdb)), plain = pct10(rdb), kind = "rdb",
      lines = { "Drop chance " .. pct10(rdb) .. " from " .. tostring(top.boss) .. " (Notes RewardDB). Wowhead Forever shows no rate." } }
  end
  local why = (ix.trash[row.id] and "It drops from trash; neither Wowhead Forever nor Notes RewardDB gives a rate.")
    or "Neither Wowhead Forever nor Notes RewardDB gives a rate."
  return { text = color(T.HEX.unknown, "not known yet"), plain = "not known yet", kind = "unknown", lines = { why } }
end

function T.RaidOpensText()
  local s = db and db.raidOpens or ""
  local y, m, d = tostring(s):match("^(%d+)%-(%d+)%-(%d+)$")
  local MON = { "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec" }
  if y and MON[tonumber(m)] then return MON[tonumber(m)] .. " " .. tonumber(d) .. ", " .. y end
  return "soon"
end

-- Epoch seconds when the stored raid date starts (00:00 UTC that day).
function T.RaidUnlockEpoch()
  local s = (db and db.raidOpens) or "2026-12-09"
  local y, m, d = tostring(s):match("^(%d+)%-(%d+)%-(%d+)$")
  if not y or not ns.RaidDayEpoch then return nil end
  return ns.RaidDayEpoch(tonumber(y) * 10000 + tonumber(m) * 100 + tonumber(d))
end

-- Before the unlock date: "The raids open Dec 9, 2026."
-- On or after that date: the drop is not in the data yet.
-- now is epoch seconds; nil uses ns.RaidNow. An unreadable clock keeps the date.
function T.RaidOpenClause(now)
  if now == nil and ns.RaidNow then now = ns.RaidNow() end
  now = tonumber(now) or 0
  local day = T.RaidUnlockEpoch()
  if day and now > 0 and now >= day then
    return "The drop is not in the data yet."
  end
  return "The raids open " .. T.RaidOpensText() .. "."
end

local function questTitle(qid)
  local R = ns.RW and ns.RW.DB and ns.RW.DB()
  local q = R and R.q and R.q[qid]
  local t = q and q.t
  if type(t) == "string" and t ~= "" then return t end
  return nil
end

-- Source cell: { text, lines }.
-- Bind cell after Drop %. Baked into TierDB from the Wowhead Forever tooltip (first "Binds when" line).
-- "?" when the row has no bind in the data. Wording is only the bind type, never an unverified AH claim.
function T.BindCell(row)
  local b = row.bind
  if b == "BoE" then
    return { text = color(T.HEX.boe, "BoE"), plain = "BoE", kind = "BoE",
      lines = { "BoE: Binds when equipped." } }
  elseif b == "BoP" then
    return { text = color(T.HEX.bop, "BoP"), plain = "BoP", kind = "BoP",
      lines = { "BoP: Binds when picked up." } }
  elseif b == "BoU" then
    return { text = color(T.HEX.dim, "BoU"), plain = "BoU", kind = "BoU",
      lines = { "BoU: Binds when used." } }
  end
  return { text = color(T.HEX.unknown, "?"), plain = "?", kind = "unknown",
    lines = { "Bind type is not in Notes data yet." } }
end

function T.SourceCell(row, set)
  local ix = I()
  if row.kind == "drop" then
    local l = ix.drops[row.id]
    local trash = ix.trash[row.id]
    if l and l[1] then
      local s = tostring(l[1].boss) .. ", " .. tostring(l[1].inst)
      local lines = { "Drops from " .. tostring(l[1].boss) .. " in " .. tostring(l[1].inst) .. " (Notes RewardDB)." }
      for i = 2, #l do
        lines[#lines + 1] = "Also " .. tostring(l[i].boss) .. ", " .. tostring(l[i].inst) .. ": " .. pct10(l[i].rate10)
      end
      if trash then lines[#lines + 1] = "Also trash in " .. table.concat(trash, ", ") .. "." end
      if #l > 1 then s = s .. " (+" .. (#l - 1) .. ")" end
      return { text = s, lines = lines }
    elseif trash then
      return { text = "Trash, " .. tostring(trash[1]), lines = { "Drops from trash in " .. table.concat(trash, ", ") .. " (Notes RewardDB)." } }
    end
    return { text = "Source not in Notes data", lines = { "Notes RewardDB does not list where this drops." } }
  elseif row.kind == "quest" then
    local qids = ix.quests[row.id]
    local from = "Notes RewardDB"
    if not qids and row.qids then qids, from = row.qids, "the Wowhead Forever Retribution Paladin BiS page" end
    local title
    for _, q in ipairs(qids or {}) do title = title or questTitle(q) end
    if title then
      local n = qids and #qids or 0
      local lines = { "Quest reward: " .. title .. " (" .. from .. ")." }
      if n > 1 then lines[#lines + 1] = "Offered by " .. n .. (n == 1 and " quest" or " quests") .. " (the chain has more than one step)." end
      return { text = "Quest: " .. title, lines = lines }
    end
    if qids then
      return { text = "Dungeon Set 2 quest", lines = { "Quest reward (" .. from .. "). The quest's name is not in Notes data." } }
    end
    return { text = "Dungeon Set 2 quest", lines = { "Wowhead Forever lists it as a Dungeon Set 2 quest reward; Notes data has no quest for it yet." } }
  elseif row.kind == "craft" then
    local c = ix.crafts[row.id]
    local lines = {}
    local text
    if c then
      text = c.prof .. (c.skill > 0 and (" (" .. c.skill .. ")") or "")
      lines[1] = "Crafted with " .. c.prof .. (c.skill > 0 and (" at skill " .. c.skill) or "") .. " (Notes ProfDB)."
    else
      text = "Crafted"
      lines[1] = "Crafted (Wowhead Forever tooltip). The profession is not in Notes data yet."
    end
    if row.boe then lines[#lines + 1] = "Bind on Equip." end
    if row.artisan then
      lines[#lines + 1] = "Unique-Equipped: Artisan's Tier (1)."
      if db and db.seedPod then lines[#lines + 1] = "Rousing Seed Pod (from Guardians of Hyjal) raises the limit to 2." end
    end
    return { text = text, lines = lines }
  elseif row.kind == "raid" then
    local w = db and db.raidWhere or "the raid"
    return { text = w .. ", boss not known yet",
      lines = { "Raid piece of this set (member of the set per the Wowhead Forever tooltip).",
        "Drops in " .. w .. "; the boss is not known yet. " .. T.RaidOpenClause() } }
  end
  return { text = "", lines = {} }
end

-- ---------------------------------------------------------------- view

-- env: itemInfo(id) -> name, quality, equipLoc (client, may be nil until cached); equipped = { [id] = true }.
local function nameOf(row, env)
  local n, q
  if env and env.itemInfo then n, q = env.itemInfo(row.id) end
  if type(n) ~= "string" or n == "" then
    local R = ns.RW and ns.RW.Item and ns.RW.Item(row.id)
    if R and type(R[1]) == "string" and R[1] ~= "" and not R[1]:match("^%d+$") then n, q = R[1], q or R[2] end
  end
  if (type(n) ~= "string" or n == "") and row.n then n, q = row.n, q or row.q end
  if type(n) ~= "string" or n == "" then
    if row.kind == "raid" then return "Name not published yet", 4, false end
    return "Loading item...", 1, false
  end
  return n, tonumber(q) or 4, true
end
T.NameOf = nameOf

local function sortRows(rows)
  table.sort(rows, function(a, b)
    local sa, sb = SLOT_ORDER[a.slot] or 99, SLOT_ORDER[b.slot] or 99
    if sa ~= sb then return sa < sb end
    return (a.id or 0) < (b.id or 0)
  end)
end

-- state: { cls, tier, opt }. Returns the view the UI paints and the kit checks.
function T.View(state, env)
  local cls, tk = state.cls, state.tier
  local v = { cls = cls, tier = tk, rows = {}, bonuses = {}, options = T.Options(cls, tk) }
  v.classLabel = T.ClassLabel(cls)
  v.tierLabel = T.TierLabel(tk)
  if not db then
    v.empty = loadErr or "Tier data is not loaded yet."
    return v
  end
  local sets = T.Sets(cls, tk)
  local set
  if tk == "t1" then
    local key = T.ValidOption(cls, tk, state.opt) or T.DefaultOption(cls, tk, state.mySpec)
    for _, s in ipairs(sets) do if s.set == key then set = s end end
    v.opt = key
  else
    set = sets[1]
    if tk == "t05" then v.opt = T.ValidOption(cls, tk, state.opt) or T.DefaultOption(cls, tk, state.mySpec) end
  end
  if not set then
    v.empty = "No " .. v.tierLabel .. " for " .. v.classLabel .. " in Notes data."
    return v
  end
  v.set = set
  v.title = v.classLabel .. " - " .. tostring(set.name)
  v.placeholder = set.placeholder and true or false
  local src = {}
  for _, r in ipairs(set.rows or {}) do src[#src + 1] = r end
  if tk == "t1" then
    for _, id in ipairs(set.raidIds or {}) do src[#src + 1] = { slot = "Raid", id = id, kind = "raid" } end
  end
  -- Dungeon Set 2 spec filter: the variants the spec's BiS lists (or the Wowhead Ret page) name.
  local filtered = {}
  if tk == "t05" and v.opt and v.opt ~= "all" then
    local ix = I()
    local bis = ix.bis[cls .. ":" .. v.opt] or {}
    local bySlot, hit = {}, {}
    for _, r in ipairs(src) do
      bySlot[r.slot] = bySlot[r.slot] or {}
      table.insert(bySlot[r.slot], r)
      if bis[r.id] or r.wsp == (cls .. ":" .. v.opt) then hit[r.slot] = true end
    end
    for slot, list in pairs(bySlot) do
      for _, r in ipairs(list) do
        local named = bis[r.id] or r.wsp == (cls .. ":" .. v.opt)
        if named or not hit[slot] then
          filtered[#filtered + 1] = r
          r._tag = named and "bis" or "all"
        end
      end
    end
    v.specNote = "Pieces your " .. slugLabel(v.opt, cls) .. " BiS lists name; slots they skip show every variant."
  else
    for _, r in ipairs(src) do r._tag = nil; filtered[#filtered + 1] = r end
  end
  sortRows(filtered)
  local equipped = env and env.equipped or {}
  local have, slots = 0, {}
  for _, r in ipairs(filtered) do
    local name, q, real = nameOf(r, env)
    local rate = T.RateCell(r, set)
    local srcCell = T.SourceCell(r, set)
    local bindCell = T.BindCell(r)
    local slot = r.slot
    if r.kind == "raid" and env and env.slotOf then slot = env.slotOf(r.id) or slot end
    local row = { id = r.id, slot = slot, kind = r.kind, ilvl = r.ilvl, name = name, quality = q, named = real,
      rate = rate, source = srcCell, bind = bindCell, equipped = equipped[r.id] and true or false, tag = r._tag,
      linkable = real or r.kind ~= "raid" }
    if row.equipped and not slots[r.slot .. r.id] then have = have + 1; slots[r.slot .. r.id] = true end
    v.rows[#v.rows + 1] = row
  end
  v.pieces = tonumber(set.pieces) or #filtered
  v.have = have
  v.count = have .. "/" .. v.pieces .. " equipped"
  for _, b in ipairs(set.bonuses or {}) do v.bonuses[#v.bonuses + 1] = "(" .. b[1] .. ") Set: " .. b[2] end
  if tk == "t1" then
    v.note = "Crafted pieces have real IDs. The raid pieces drop in " .. tostring(db.raidWhere)
      .. "; names, bosses and drop chances are not known yet. " .. T.RaidOpenClause()
    v.bonusTitle = "Set bonuses"
    v.bonusTag = "placeholder"
    v.bonusTagTip = "Datamined from the Wowhead Forever tooltip. Wowhead says Blizzard will likely change these."
  elseif tk == "t05" then
    v.note = v.specNote or ("Every Dungeon Set 2 variant for " .. v.classLabel .. ". Choose a spec to see its pieces.")
    v.bonusTitle = "Set bonuses"
    v.bonusTag = "Wowhead Forever"
    v.bonusTagTip = "Copied from the Wowhead Forever tooltip. The game's own tooltip is the final word."
  else
    v.note = "One set for every " .. v.classLabel .. " spec. Rates: green Wowhead Forever, blue Notes RewardDB."
    v.bonusTitle = "Set bonuses"
    v.bonusTag = "Wowhead Forever"
    v.bonusTagTip = "Copied from the Wowhead Forever tooltip. The game's own tooltip is the final word."
  end
  return v
end

-- Tooltip lines added below the game's item tooltip (hover) for one row.
function T.RowTipLines(row, v)
  local out = {}
  if v and v.set then out[#out + 1] = { tostring(v.set.name) .. " (" .. v.have .. "/" .. v.pieces .. ")", "ffd100" } end
  for _, l in ipairs(row.source.lines or {}) do out[#out + 1] = { l, "ffffff" } end
  for _, l in ipairs(row.rate.lines or {}) do out[#out + 1] = { l, "ffffff" } end
  for _, l in ipairs((row.bind and row.bind.lines) or {}) do out[#out + 1] = { l, "ffffff" } end
  if row.tag == "bis" then out[#out + 1] = { "Named in this spec's Notes BiS lists.", "1eff00" } end
  if row.tag == "all" then out[#out + 1] = { "This spec's Notes BiS lists skip this slot; every variant is shown.", "aaaaaa" } end
  if row.linkable then
    out[#out + 1] = { "Click: pin. Shift-click: link in chat. Ctrl-click: dressing room.", "9d9d9d" }
  else
    out[#out + 1] = { "Not in the game's item cache yet, so it can't be linked or previewed.", "9d9d9d" }
  end
  return out
end

-- Lesson 34/54: one click, one action. Mirrors the BiS rows and Gear Plan.
function T.ClickAction(button, shift, dress)
  if button == "RightButton" then return "share" end
  if shift then return "link" end
  if dress then return "dress" end
  if button == "LeftButton" then return "pin" end
  return nil
end

-- ---------------------------------------------------------------- layout (lessons 31/32/51)

T.ROW_H = 18
T.ROW_H_TALL = 30
T.GUTTER = 22
T.BAR_H = 20
T.LINE_H = 13

-- w, h: the panel size. st.bonusLines: how many bonus lines (wrapped) the block needs at this width.
-- Returns { mode, rows = {name = rect}, cols, rowH, visibleRows, bonusMode }. Rects are x, y from the top-left.
local function layoutOnce(w, h, st, forceCompact)
  st = st or {}
  local P = 6
  local r = {}
  local y = P
  local inner = w - 2 * P
  local tierW = { 90, 104, 90 }
  local one = 40 + 128 + 8 + (tierW[1] + tierW[2] + tierW[3] + 8) + 8 + 34 + 150
  local mode
  if inner >= one then
    mode = "wide"
    local x = P
    r.classLabel = { x = x, y = y, w = 38, h = T.BAR_H }; x = x + 40
    r.classStep = { x = x, y = y, w = 128, h = T.BAR_H }; x = x + 136
    for i = 1, 3 do r["tier" .. i] = { x = x, y = y, w = tierW[i], h = T.BAR_H }; x = x + tierW[i] + 4 end
    x = x + 8
    r.specLabel = { x = x, y = y, w = 32, h = T.BAR_H }; x = x + 34
    r.specStep = { x = x, y = y, w = w - P - x, h = T.BAR_H }
    y = y + T.BAR_H + 6
  else
    mode = (inner >= 300) and "narrow" or "tiny"
    local x = P
    if mode == "narrow" then
      local half = math.floor((inner - 8) / 2)
      r.classLabel = { x = x, y = y, w = 38, h = T.BAR_H }
      r.classStep = { x = x + 40, y = y, w = half - 40, h = T.BAR_H }
      r.specLabel = { x = x + half + 8, y = y, w = 32, h = T.BAR_H }
      r.specStep = { x = x + half + 42, y = y, w = inner - half - 42, h = T.BAR_H }
      y = y + T.BAR_H + 4
    else
      r.classLabel = { x = x, y = y, w = 38, h = T.BAR_H }
      r.classStep = { x = x + 40, y = y, w = inner - 40, h = T.BAR_H }
      y = y + T.BAR_H + 4
      r.specLabel = { x = x, y = y, w = 38, h = T.BAR_H }
      r.specStep = { x = x + 40, y = y, w = inner - 40, h = T.BAR_H }
      y = y + T.BAR_H + 4
    end
    local tw = math.floor((inner - 8) / 3)
    for i = 1, 3 do r["tier" .. i] = { x = P + (i - 1) * (tw + 4), y = y, w = tw, h = T.BAR_H } end
    y = y + T.BAR_H + 6
  end
  r.title = { x = P, y = y, w = inner - 130, h = 16 }
  r.count = { x = w - P - 126, y = y, w = 126, h = 16 }
  y = y + 18
  -- compact (tiny: map open on a narrow window, or a short window where fewer than 3 rows would fit): no note
  -- line (the title's tooltip has it), and the legend's tooltip carries the click help
  local compact = forceCompact or mode == "tiny"
  if not compact then
    r.note = { x = P, y = y, w = inner, h = T.LINE_H * 2 }
    y = y + T.LINE_H * 2 + 4
  end
  local tall = inner < 520
  local rowH = tall and T.ROW_H_TALL or T.ROW_H
  if not tall then
    r.header = { x = P, y = y, w = inner - T.GUTTER, h = T.LINE_H }
    y = y + T.LINE_H + 2
  end
  local footer = compact and 0 or T.LINE_H
  local legend = T.LINE_H
  local bonusLines = math.max(1, tonumber(st.bonusLines) or 5)
  local bonusFull = 16 + bonusLines * T.LINE_H
  local bottom = h - P - (footer > 0 and (footer + 4) or 0) - legend - 4
  local bonusMode = "full"
  local listH = bottom - bonusFull - 6 - y
  if listH < 5 * rowH then
    bonusMode = "line"
    bonusFull = 16
    listH = bottom - bonusFull - 6 - y
  end
  if listH < rowH then listH = rowH end
  r.list = { x = P, y = y, w = inner, h = listH }
  y = y + listH + 6
  r.bonus = { x = P, y = y, w = inner, h = bonusFull }
  y = y + bonusFull + 4
  r.legend = { x = P, y = y, w = inner, h = legend }
  y = y + legend + 4
  if footer > 0 then r.footer = { x = P, y = y, w = inner, h = footer } end
  -- Row columns (inside the list, minus the scroll gutter).
  local lw = inner - T.GUTTER
  local cols
  if tall then
    local rate, bind = 104, 40
    cols = { slot = { x = 0, w = 58 }, item = { x = 60, w = lw - 60 - rate - 4 },
      source = { x = 60, w = lw - 60 - rate - 4, line2 = true },
      rate = { x = lw - rate, w = rate }, bind = { x = lw - bind, w = bind, line2 = true } }
  else
    local slot, rate, bind = 64, 110, 40
    local rest = lw - slot - rate - bind - 12
    local item = math.floor(rest * 0.48)
    cols = { slot = { x = 0, w = slot }, item = { x = slot + 4, w = item },
      source = { x = slot + 8 + item, w = rest - item },
      rate = { x = lw - rate - bind - 4, w = rate }, bind = { x = lw - bind, w = bind } }
  end
  return { mode = mode, rows = r, cols = cols, rowH = rowH, tall = tall, compact = compact,
    visibleRows = math.max(1, math.floor(listH / rowH)), bonusMode = bonusMode }
end

function T.Layout(w, h, st)
  local L = layoutOnce(w, h, st, false)
  if L.visibleRows < 3 and not L.compact then L = layoutOnce(w, h, st, true) end
  return L
end

return T
