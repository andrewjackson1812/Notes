-- ForeverPriceNotes 0.10.0: the Tier 0.5 (Dungeon Set 2) quest chain search (Tim 09:52 EST Dec 6 2026, pt7322u:
-- "just default to paladin's chain"). Pure logic, no WoW API. Typing "Tier 0.5" (also "Tier .5", "T0.5", "T.5") in the
-- Quests search lists the whole chain in order, with each step's done / on log state and the reward pieces.
--
-- Where the data comes from (all checked on Dec 6 2026, see handoff REVIEW_BRIEF_0.10.0.md):
--   * step order: QuestieDB Forever 1.1.6 prerequisites (the baked QuestDB "ps" links), cross-checked with the
--     ForeverDB.net quest pages ("Next quest") and the Wowhead Classic "Series" boxes. One disagreement (ForeverDB
--     skips "Left Piece" after "Components of Importance") is flagged in the brief; QuestDB + Wowhead Classic win.
--   * names and texts of every id: Wowhead Forever quest tooltips (dataEnv 16).
--   * reward items: Wowhead Forever item tooltips 226969-226992 (the Soulforge pieces).
-- The chain is the same for every class except FOUR steps (An Earnest Proposition, Just Compensation, Anthion's Parting
-- Words, Saving the Best for Last): there the quest ids, the Tier 0 piece handed in and the reward differ per class.
-- Only the paladin chain is built (Tim: default to the paladin chain); other class words show a clear message.
-- Faction changes the NPC (Deliana / Mokvar), the sample item and five shared ids, listed per side below.
local _, ns = ...
ns = ns or {}

local TC = {}
ns.TC = TC

TC.TITLE = "Tier 0.5 · Dungeon Set 2"
TC.GROUP_KEY = "__s:tier"
TC.CLASS = "paladin"
TC.DEFAULT_SPEC = "holy" -- Tim gears his paladin Holy; hover shows the other two variants

local CLASSES = { druid = true, hunter = true, mage = true, paladin = true, priest = true, rogue = true,
  shaman = true, warlock = true, warrior = true }
local ALIAS = { pally = "paladin", pal = "paladin" }

-- A search text (already case-folded or not) -> nil when it is not a Tier 0.5 search, else { class = "paladin" } or
-- { class = <other>, unsupported = true }. "tier 0.5", "tier .5", "tier0.5", "t0.5", "t .5", "t.5", each optionally
-- followed by a class word. Anything else (for example "tier 0.55", "tier 1", "t.5x") is a normal search.
function TC.Parse(query)
  if type(query) ~= "string" then return nil end
  local f = string.lower(query):gsub("^%s+", ""):gsub("%s+$", ""):gsub("%s+", " ")
  local rest = f:match("^tier%s*0?%.5%s*(.*)$") or f:match("^t%s*0?%.5%s*(.*)$")
  if not rest then return nil end
  if rest == "" then return { class = TC.CLASS } end
  rest = ALIAS[rest] or rest
  if rest == TC.CLASS then return { class = TC.CLASS } end
  if CLASSES[rest] then return { class = rest, unsupported = true } end
  return nil
end

-- One step = { name, A = {ids}, H = {ids}, cls = true when class specific, pick = true for a pick-one set,
-- reward = key into TC.REWARDS }. For a pick-one set A / H list the four alternatives.
-- Alliance ids: classic series 8905-9032 first, then the SoD-derived Forever alias (84147-84210), then Horde-only
-- Forever ids (97411-97414). Any alias that is done / on log counts for the step.
TC.STEPS = {
  { name = "An Earnest Proposition", cls = true, A = { 8908, 84150 }, H = { 97411 }, reward = "earnest",
    req = "Lightforge Bracers, 15 Winterspring Blood Samples (Horde: Silithus Venom Samples), 20 gold" },
  { name = "A Supernatural Device", A = { 8922 }, H = { 8923 } },
  { name = "The Ectoplasmic Distiller", A = { 8921 }, H = { 8921 } },
  { name = "Hunting for Ectoplasm", A = { 8924 }, H = { 8924 } },
  { name = "A Portable Power Source", A = { 8925 }, H = { 8925 } },
  { name = "A Shifty Merchant", A = { 8928 }, H = { 8928 } },
  { name = "Return to Deliana", A = { 8977 }, H = { 8978 } },
  { name = "Just Compensation", cls = true, A = { 8933, 84166 }, H = { 97412 }, reward = "compensation",
    req = "Lightforge Belt and Lightforge Gauntlets" },
  { name = "In Search of Anthion", A = { 8929 }, H = { 8930 } },
  { name = "Dead Man's Plea", A = { 8945 }, H = { 8945 } },
  { name = "Proof of Life", A = { 8946 }, H = { 8946 } },
  { name = "Anthion's Strange Request", A = { 8947 }, H = { 8947 } },
  { name = "Anthion's Old Friend", A = { 8948 }, H = { 8948 } },
  { name = "Falrin's Vendetta", A = { 8949 }, H = { 8949 } },
  { name = "The Instigator's Enchantment", A = { 8950 }, H = { 8950 } },
  { name = "The Challenge", A = { 9015 }, H = { 9015 } },
  { name = "Anthion's Parting Words", cls = true, A = { 8954, 84182 }, H = { 97413 }, reward = "parting",
    req = "Lightforge Boots, Lightforge Legplates and Lightforge Spaulders" },
  { name = "Bodley's Unfortunate Fate", A = { 8960 }, H = { 9032 } },
  { name = "Three Kings of Flame", A = { 8961 }, H = { 8961 } },
  { name = "Components of Importance", pick = true, A = { 8962, 8963, 8964, 8965 }, H = { 8962, 8963, 8964, 8965 } },
  { name = "The Left Piece of Lord Valthalak's Amulet", pick = true, A = { 8966, 8967, 8968, 8969 }, H = { 8966, 8967, 8968, 8969 } },
  { name = "I See Alcaz Island In Your Future...", A = { 8970 }, H = { 8970 } },
  { name = "More Components of Importance", pick = true, A = { 8985, 8986, 8987, 8988 }, H = { 8985, 8986, 8987, 8988 } },
  { name = "The Right Piece of Lord Valthalak's Amulet", pick = true, A = { 8989, 8990, 8991, 8992 }, H = { 8989, 8990, 8991, 8992 } },
  { name = "Final Preparations", A = { 8994 }, H = { 8994 } },
  { name = "Mea Culpa, Lord Valthalak", A = { 8995 }, H = { 8995 } },
  { name = "Return to Bodley", A = { 8996 }, H = { 8996 } },
  { name = "Back to the Beginning", A = { 8997 }, H = { 8998 } },
  { name = "Saving the Best for Last", cls = true, A = { 9002, 84198 }, H = { 97414 }, reward = "saving",
    req = "Lightforge Helm and Lightforge Breastplate" },
}

-- Soulforge pieces (item id, name, quality) per spec, by the step that gives them. Quality 3 = rare, 4 = epic.
TC.SPECS = { "holy", "ret", "prot" }
TC.SPEC_LABEL = { holy = "Holy", ret = "Retribution", prot = "Protection" }
TC.REWARDS = {
  earnest = { { slot = "Wrist",
    holy = { 226977, "Soulforge Bindings", 3 }, ret = { 226970, "Soulforge Bracers", 3 }, prot = { 226985, "Soulforge Wristguards", 3 } } },
  compensation = {
    { slot = "Waist", holy = { 226978, "Soulforge Cord", 3 }, ret = { 226971, "Soulforge Belt", 3 }, prot = { 226986, "Soulforge Waistguard", 3 } },
    { slot = "Hands", holy = { 226982, "Soulforge Fists", 4 }, ret = { 226975, "Soulforge Gauntlets", 4 }, prot = { 226990, "Soulforge Handguards", 4 } } },
  parting = {
    { slot = "Shoulder", holy = { 226979, "Soulforge Epaulets", 3 }, ret = { 226969, "Soulforge Spaulders", 3 }, prot = { 226987, "Soulforge Pauldrons", 3 } },
    { slot = "Legs", holy = { 226980, "Soulforge Leggings", 3 }, ret = { 226972, "Soulforge Legplates", 3 }, prot = { 226988, "Soulforge Legguards", 3 } },
    { slot = "Feet", holy = { 226983, "Soulforge Treads", 4 }, ret = { 226974, "Soulforge Warboots", 4 }, prot = { 226991, "Soulforge Sabatons", 4 } } },
  saving = {
    { slot = "Head", holy = { 226981, "Soulforge Crown", 4 }, ret = { 226976, "Soulforge Greathelm", 4 }, prot = { 226989, "Soulforge Faceguard", 4 } },
    { slot = "Chest", holy = { 226984, "Soulforge Embrace", 4 }, ret = { 226973, "Soulforge Breastplate", 4 }, prot = { 226992, "Soulforge Chestguards", 4 } } },
}

-- Class limits on pick-one alternatives, from the Wowhead Classic quest pages ("Classes:" in each quest's info box,
-- read Dec 6 2026). Neither the QuestDB nor the Wowhead Forever tooltips carry a class on these quests, so this is
-- Classic data that is NOT confirmed for Forever: the row only says what Classic says. A paladin (Tim's character) is
-- on none of these lists, so the unlisted alternatives are the ones Classic lets a paladin take.
TC.CLASSIC_LIMIT = {
  [8962] = "Warrior, Mage", [8963] = "Warlock, Druid", [8964] = "Hunter, Rogue", [8968] = "Hunter, Rogue",
  [8985] = "Warrior, Rogue", [8990] = "Warrior, Rogue",
}

local QUALITY_HEX = { [3] = "0070dd", [4] = "a335ee" }

local function sideKey(faction)
  if faction == "Horde" then return "H" end
  return "A" -- unknown faction: Alliance (the default chain)
end

-- The creature (or item) names a pick-one alternative asks for, e.g. "Druidical Remains" or "Mor Grayhoof".
local function detailOf(q)
  if type(q) ~= "table" or type(q.o) ~= "table" then return nil end
  local names, items = {}, {}
  for _, o in ipairs(q.o) do
    local nm = type(o) == "table" and o[3] or nil
    local kind = type(o) == "table" and o[1] or nil
    if type(nm) == "string" and nm ~= "" then
      if kind == "c" then names[#names + 1] = nm
      elseif kind == "i" then items[#items + 1] = nm end
    end
  end
  local use = #names > 0 and names or items
  if #use == 0 then return nil end
  return table.concat(use, ", ")
end

local function aggregate(opts, ids)
  local status = "remaining"
  for _, id in ipairs(ids) do
    local s = opts.statusOf and opts.statusOf(id) or "remaining"
    if s == "completed" then return "completed" end
    if s == "inlog" then status = "inlog" end
  end
  return status
end

local function firstKnown(opts, ids)
  for _, id in ipairs(ids) do
    local q = opts.getQ and opts.getQ(id)
    if q then return id, q end
  end
  return ids[1], nil
end

local function labelOf(opts, q, id, prefix)
  local lv = q and q.lv or 60
  local lab = opts.levelLabel and opts.levelLabel(lv, id, q) or ("[" .. tostring(lv) .. "]")
  return prefix .. lab
end

-- The list rows for the Tier 0.5 search group. opts: faction ("Alliance" / "Horde"), spec, open (group expanded),
-- getQ(id), statusOf(id), levelLabel(level, id, q). Returns rows (zone header first) or, for a class word we
-- have no chain for, one message row. Rows use the same kinds the Quests list paints: zone, quest, tierreward, band.
function TC.Rows(parsed, opts)
  opts = opts or {}
  local rows = {}
  local side = sideKey(opts.faction)
  local spec = opts.spec
  if not (spec == "holy" or spec == "ret" or spec == "prot") then spec = TC.DEFAULT_SPEC end
  if parsed and parsed.unsupported then
    rows[1] = { kind = "zone", key = TC.GROUP_KEY, tier = true, search = true, open = true, count = 0,
      title = TC.TITLE .. " · " .. (parsed.class:gsub("^%l", string.upper)) }
    rows[2] = { kind = "band", tier = true, text = "Only the paladin chain is built so far (the class steps differ per class).",
      title = "Only the paladin chain is built so far (the class steps differ per class)." }
    return rows
  end
  local total = #TC.STEPS
  local done = 0
  local body = {}
  for i, st in ipairs(TC.STEPS) do
    local ids = st[side]
    local nm = st.name
    local prefix = string.format("%d of %d  ", i, total)
    local status = aggregate(opts, ids)
    if status == "completed" then done = done + 1 end
    local pid, pq = firstKnown(opts, ids)
    local rec = { kind = "quest", tier = true, step = i, stepTotal = total, id = pid, aliases = ids,
      q = pq or { n = nm }, status = status, classStep = st.cls and true or nil,
      note = st.cls and "class step" or (st.pick and "pick one" or nil), req = st.req }
    if not pq then rec.noDetail = true; rec.id = nil end
    if st.pick then
      -- Header row = the step; one row per alternative under it (each its own quest id).
      rec.q = { n = nm, lv = pq and pq.lv }
      rec.noDetail = true
      rec.id = nil
      rec.label = labelOf(opts, pq, pid, prefix)
      body[#body + 1] = rec
      for _, id in ipairs(ids) do
        local q = opts.getQ and opts.getQ(id)
        local d = detailOf(q)
        local shown = { n = nm .. (d and (": " .. d) or ""), lv = q and q.lv }
        local srec = { kind = "quest", tier = true, sub = true, step = i, stepTotal = total, id = q and id or nil,
          aliases = { id }, q = shown, status = opts.statusOf and opts.statusOf(id) or "remaining",
          label = labelOf(opts, q, id, "      "), noDetail = (not q) or nil,
          note = TC.CLASSIC_LIMIT[id] and ("Classic: " .. TC.CLASSIC_LIMIT[id] .. " only") or nil }
        body[#body + 1] = srec
      end
    else
      rec.label = labelOf(opts, pq, pid, prefix)
      body[#body + 1] = rec
      local rw = st.reward and TC.REWARDS[st.reward]
      if rw then
        for _, r in ipairs(rw) do
          local pick = r[spec]
          local others = {}
          for _, sp in ipairs(TC.SPECS) do
            if sp ~= spec then others[#others + 1] = TC.SPEC_LABEL[sp] .. ": " .. r[sp][2] end
          end
          body[#body + 1] = { kind = "tierreward", tier = true, step = i, slot = r.slot, item = pick[1], name = pick[2],
            quality = pick[3], hex = QUALITY_HEX[pick[3]] or "ffffff", specLabel = TC.SPEC_LABEL[spec],
            others = table.concat(others, "  ·  "), qid = pid, done = status == "completed",
            choiceSeen = (st.reward == "earnest") or nil }
        end
      end
    end
  end
  local who = (opts.faction == "Horde") and "Horde" or "Alliance"
  local zone = { kind = "zone", key = TC.GROUP_KEY, tier = true, search = true, open = opts.open ~= false,
    count = total, done = done, total = total, side = who,
    title = TC.TITLE .. " · Paladin (" .. who .. ")",
    titles = { TC.TITLE .. " · Paladin (" .. who .. ")", "Tier 0.5 · Paladin", "Tier 0.5" } }
  rows[1] = zone
  if zone.open then for _, r in ipairs(body) do rows[#rows + 1] = r end end
  return rows
end
