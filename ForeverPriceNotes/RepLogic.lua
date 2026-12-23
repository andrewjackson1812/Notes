-- ForeverPriceNotes 0.10.2 (0.10.1 plus Claude's 0.10.1 review: one left-out table, breadcrumb links, Dec 6 2026): the Rep filter.
-- Pure logic, no WoW API. Pick a faction (Argent Dawn, Timbermaw Hold, ...) and the Quests tab lists every quest
-- in every zone whose reward raises or lowers that faction, with a summary:
--   * Totals count ONE-TIME quests the shown character can do (QuestGroupLogic Main + Needs a crafted item).
--     Repeatable, daily and holiday/event quests are listed apart with their per-turn-in amount; Can't do is
--     listed apart too. None of those are in the totals.
--   * Pick-one quests (q.ex, only one of the set can be done): only ONE quest (or, when the alternatives are
--     chains, one path) is counted, chosen by the chain's total (most rep, then most xp, then lowest id). When a
--     quest is left out as an alternative, follow-ups that require it (ps/pg, in this faction's One-time list)
--     are left out too. The others stay listed, tagged "pick one, not counted". The set is done when any quest
--     in it is done. A reward this side cannot earn is listed under Can't do, not in the totals (0.10.1).
--     A one-way ex link that is only a breadcrumb (RL.BREADCRUMB, 0.10.2) is not a pick-one link: both quests count.
--   * Rivals: a counted quest that also LOWERS another faction says so; a quest that lowers the picked faction is
--     listed and totaled apart from the gains (gains and losses are never netted).
--   * Done / left: done count, XP left and rep left, from the shown character's completed list. Quests.lua builds
--     the view inside refreshList, so QUEST_TURNED_IN / ACCEPTED / REMOVED update it live (no /reload).
-- Reputation amounts are QuestDB's (QuestieDB Forever 1.1.6). 8 quests carry the game's own numbers from Tim's
-- client cache (questcache.wdb, build 71309) and are marked rg=1 in QuestDB (tools/apply_rep_0900.py).
-- Minus signs are ASCII "-" (the game font may lack U+2212).
local _, ns = ...
ns = ns or {}

local RL = {}
ns.RL = RL

-- Picker groups (UI order). The faction list itself comes from the data (every faction a quest rewards);
-- a faction missing here still shows, under "Other factions".
RL.GROUPS = {
  { title = "Alliance cities", ids = { 72, 47, 69, 54 } },
  { title = "Horde cities", ids = { 76, 68, 81, 530 } },
  { title = "Alliance and Horde", ids = { 469, 67 } },
  { title = "Other factions", ids = { 529, 609, 576, 910, 270, 59, 809, 87, 93, 92, 349, 70, 471, 589, 630, 749, 909 } },
  { title = "Steamwheedle Cartel", ids = { 21, 470, 369, 577, 169, 2827 } },
  { title = "Battlegrounds", ids = { 509, 510, 890, 889, 730, 729, 2799, 2798 } },
  { title = "New in Forever", ids = { 2641, 2586, 2587, 2778, 2826, 2779, 2782, 2787, 2740, 2747, 2758, 2765, 2819 } },
  { title = "Professions", ids = { 549, 83, 86, 551, 550 } },
}
-- Extra lines for one faction (Tim 00:47 brief: Hydraxian Waterlords).
RL.NOTE = {
  [749] = { "Most Hydraxian Waterlords rep comes from kills, not quests.", "Most of its rep comes from kills.", "Rep mostly from kills" },
}
-- Who can earn each faction (wiki faction pages, checked for the 0.9.0 mockups). A = Alliance, H = Horde, B = both.
RL.SIDE = { [72]="A", [76]="H", [68]="H", [47]="A", [69]="A", [81]="H", [530]="H", [529]="B", [54]="A", [609]="B", [2586]="A", [2587]="H", [21]="B", [910]="B", [470]="B", [270]="B", [2778]="H", [369]="B", [2826]="A", [2779]="A", [87]="B", [169]="B", [577]="B", [2641]="B", [2827]="B", [576]="B", [510]="H", [509]="A", [890]="A", [889]="H", [909]="B", [729]="H", [730]="A", [59]="B", [2782]="H", [93]="B", [92]="B", [471]="A", [2787]="H", [2740]="A", [2747]="B", [809]="B", [2758]="B", [2798]="H", [349]="B", [2799]="A", [2765]="B", [589]="A", [749]="B", [70]="B", [630]="H" }
local SIDE_TEXT = { A = "Alliance", H = "Horde", B = "Alliance and Horde" }
-- 0.10.2 (Claude's 0.10.1 review, finding C): one-way ex links ("A can't be taken once B is done or in the log") that are
-- BREADCRUMBS, not choices. The lead-in A closes when the target B is done, but doing A does not block B, so both can be done and
-- both count. [A] = { B, ... }. QuestDB has 90 one-way links, 34 of them with rep; every one is classified in the kit's
-- fixtures/rep_filter/oneway_rep_links.tsv with its evidence (Questie 1.0.16 breadcrumb fields, Wowhead Classic / Forever pages and
-- comments). A one-way link that is not listed here (the Gnomish / Goblin pledges, the Ahn'Qiraj paths, 7670 -> 7638, and the
-- unconfirmed 854 -> 844) stays a real either-or choice. The kit fails on any new one-way rep link that is not classified.
--   282 Senir's Observations -> 287 Frostmane Hold (Questie: 287 is only disabled while 420 is active; Wowhead comments)
--   841 Another Power Source? -> 654 Tanaris Field Sampling (the retry that restarts 654; no rep of its own)
--   861 The Hunter's Way -> 844 Plainstrider Menace (Questie: 861 -> 860, and 860 is a breadcrumb for 844)
--   98391 The Sisterhood of Elune -> 2518 Tears of the Moon (Questie: 98391 -> 2519 -> 2518 are breadcrumbs)
RL.BREADCRUMB = { [282] = { 287 }, [841] = { 654 }, [861] = { 844 }, [98391] = { 2518 } }
function RL.IsBreadcrumb(aId, bId)
  local L = RL.BREADCRUMB[tonumber(aId)]
  if not L then return false end
  for i = 1, #L do if L[i] == tonumber(bId) then return true end end
  return false
end
-- True when q (id) has an ex link that is a real choice (not a breadcrumb): only those quests are tagged "pick one".
function RL.HasChoiceEx(q, id)
  if type(q) ~= "table" or type(q.ex) ~= "table" then return false end
  for i = 1, #q.ex do
    if not RL.IsBreadcrumb(id, q.ex[i]) then return true end
  end
  return false
end
-- 0.9.1 (Claude's 0.9.0 review, quest 97169): the Alliance and Horde faction-wide reps have no RL.SIDE entry (that table
-- feeds the band's side text), so the "can this side earn it" test below adds them.
local EARN_EXTRA = { [469] = "A", [67] = "H" }
RL.UNEARNABLE = "game cache; can't be earned by this side"
RL.UNEARNABLE_DB = "can't be earned by this side"
-- The label for such a reward line (nil when it can be earned). A game-cache number (rg) says so; a QuestDB number does not.
function RL.UnearnNote(q, fid)
  if not RL.UnearnableFor(q, fid) then return nil end
  return (type(q) == "table" and q.rg) and RL.UNEARNABLE or RL.UNEARNABLE_DB
end
-- True when a quest's rep reward is for a faction only one side can earn and the quest is not open to that side
-- (for example The Darkreaver Menace: an Alliance-only quest whose game-cache reward is +200 Horde).
function RL.UnearnableFor(q, fid)
  if type(q) ~= "table" or not ns.Quest_MatchesFaction then return false end
  local side = RL.SIDE[tonumber(fid)] or EARN_EXTRA[tonumber(fid)]
  if side == "H" then return not ns.Quest_MatchesFaction(q.ra, "Horde", false) end
  if side == "A" then return not ns.Quest_MatchesFaction(q.ra, "Alliance", false) end
  return false
end
RL.SOURCE = "QuestieDB Forever 1.1.6"

local SECTIONS = { "main", "repeat", "event", "cant" }
RL.SECTIONS = SECTIONS
RL.SEC_TITLES = {
  main = { "One-time, counted in the totals", "One-time, counted", "One-time" },
  ["repeat"] = { "Repeatable and daily, not in the totals", "Repeatable, not counted", "Repeatable" },
  event = { "Holiday / Event, not in the totals", "Event, not counted", "Event" },
  cant = { "Can't do (this character), not counted", "Can't do, not counted", "Can't do" },
}
local SEC_OF = { main = "main", needs = "main", repeatable = "repeat", daily = "repeat", event = "event", cant = "cant" }
RL.SEC_OF = SEC_OF

local function num(n)
  n = math.floor((tonumber(n) or 0) + 0.5)
  local neg = n < 0
  local s = tostring(neg and -n or n)
  local out = s:reverse():gsub("(%d%d%d)", "%1,"):reverse()
  if out:sub(1, 1) == "," then out = out:sub(2) end
  return (neg and "-" or "") .. out
end
RL.Num = num
local function signed(n)
  n = tonumber(n) or 0
  if n > 0 then return "+" .. num(n) end
  return num(n)
end
RL.Signed = signed

-- Short faction name for tight tags: no leading "The ", and at most ~14 letters ("Bloodsail", "Gelkis Clan").
function RL.Short(name)
  name = tostring(name or ""):gsub("^The ", "")
  if #name <= 12 then return name end
  local a, b = name:match("^(%S+)%s+(%S+)")
  if a and b and #a + 1 + #b <= 14 then return a .. " " .. b end
  return name:match("^(%S+)") or name
end

-- ---------------------------------------------------------------- index (built once per QuestDB table)
local idx, idxSrc
function RL.Index(data)
  if type(data) ~= "table" or type(data.q) ~= "table" then return nil end
  if idxSrc == data and idx then return idx end
  local QG = ns.QG
  local by, game = {}, {}
  for id, q in pairs(data.q) do
    if type(q) == "table" and type(q.rp) == "table" and not (QG and QG.IsNYI(q)) then
      for i = 1, #q.rp do
        local r = q.rp[i]
        local f, a = type(r) == "table" and tonumber(r[1]), type(r) == "table" and tonumber(r[2])
        if f and a and a ~= 0 then
          local L = by[f]
          if not L then L = {}; by[f] = L end
          L[#L + 1] = { id = id, amt = a }
          if q.rg then game[f] = (game[f] or 0) + 1 end
        end
      end
    end
  end
  local list = {}
  for f in pairs(by) do list[#list + 1] = f end
  table.sort(list)
  idx = { by = by, list = list, game = game, n = #list }
  idxSrc = data
  return idx
end
function RL.ResetIndex() idx, idxSrc = nil, nil end

function RL.Name(data, fid)
  local f = data and data.fac and data.fac[fid]
  if type(f) == "string" and f ~= "" then return f end
  return "Unnamed faction"
end

-- Picker entries: { kind = "head", title } and { kind = "fac", fid, name, one, rpt } in RL.GROUPS order.
-- one = one-time quests with this rep (any side), rpt = repeatable + daily ones (same counts as the mockup picker).
function RL.PickerList(data)
  local I = RL.Index(data)
  if not I then return {} end
  local QG = ns.QG
  local placed, out = {}, {}
  local function entry(fid)
    local one, rpt = 0, 0
    for _, e in ipairs(I.by[fid] or {}) do
      local q = data.q[e.id]
      if QG and (QG.IsDaily(q) or QG.IsRepeatable(q)) then rpt = rpt + 1
      elseif not (QG and QG.EventName(q)) then one = one + 1 end
    end
    return { kind = "fac", fid = fid, name = RL.Name(data, fid), one = one, rpt = rpt }
  end
  local other
  for _, g in ipairs(RL.GROUPS) do
    local rows = {}
    for _, fid in ipairs(g.ids) do
      if I.by[fid] and not placed[fid] then placed[fid] = true; rows[#rows + 1] = entry(fid) end
    end
    if g.title == "Other factions" then other = rows end
    if #rows > 0 then
      out[#out + 1] = { kind = "head", title = g.title, rows = rows }
    end
  end
  -- Anything the groups do not name (a new faction in a later QuestDB) goes under Other factions.
  for _, fid in ipairs(I.list) do
    if not placed[fid] then
      placed[fid] = true
      local e = entry(fid)
      if not other then
        other = {}
        out[#out + 1] = { kind = "head", title = "Other factions", rows = other }
      end
      other[#other + 1] = e
    end
  end
  local flat = {}
  for _, h in ipairs(out) do
    flat[#flat + 1] = { kind = "head", title = h.title }
    for _, e in ipairs(h.rows) do flat[#flat + 1] = e end
  end
  return flat
end

-- Ordered faction ids for the < > stepper (picker order).
function RL.Order(data)
  local out = {}
  for _, e in ipairs(RL.PickerList(data)) do if e.kind == "fac" then out[#out + 1] = e.fid end end
  return out
end
function RL.Step(data, cur, dir)
  local o = RL.Order(data)
  if #o == 0 then return nil end
  if not cur then return dir < 0 and o[#o] or o[1] end
  local at
  for i = 1, #o do if o[i] == cur then at = i end end
  if not at then return o[1] end
  local n = at + dir
  if n < 1 or n > #o then return nil end -- past either end = Off
  return o[n]
end

-- ---------------------------------------------------------------- one faction's view
-- ctx: { popts, prof, made, zoneName = fn(z) -> title, level = fn(q) -> lv, lvText }
-- Cached per faction + filter key; done / left are recomputed by RL.Progress on every refresh.
local viewCache = {}
function RL.ResetViews() viewCache = {} end

function RL.Build(data, fid, ctx, key)
  local I = RL.Index(data)
  if not I or not I.by[fid] then return nil end
  local ck = tostring(fid) .. "|" .. tostring(key)
  if key and viewCache[ck] then return viewCache[ck] end
  local QG = ns.QG
  ctx = ctx or {}
  local V = { fid = fid, name = RL.Name(data, fid), sec = { main = {}, ["repeat"] = {}, event = {}, cant = {} },
    rivals = {}, raisers = {}, game = 0 }
  for _, e0 in ipairs(I.by[fid]) do
    local q = data.q[e0.id]
    local kind, why = "main", nil
    if QG then kind, why = QG.Classify(q, ctx.popts or {}, ctx.prof, ctx.made) end
    -- QuestGroupLogic files "needs a crafted item" before the event / daily / repeatable checks (zone groups);
    -- for rep totals a repeatable or event quest is never one-time, whatever item it needs.
    local needs
    if kind == "needs" and QG then
      if QG.EventName(q) then kind, needs = "event", why
      elseif QG.IsDaily(q) then kind, needs = "daily", why
      elseif QG.IsRepeatable(q) then kind, needs = "repeatable", why end
    end
    local sec = SEC_OF[kind]
    -- 0.10.1 (Claude's 0.9.1 finding B): a reward this side cannot earn goes under Can't do, with that
    -- reason, so it is out of the counted totals, rivals and progress. Same-side views are unchanged
    -- (those quests were already Can't do for the other reason). Repeatable / event / needs rows move too.
    if sec and sec ~= "cant" and RL.UnearnableFor(q, fid) then
      kind, why, sec = "cant", "can't be earned by this side", "cant"
    end
    if sec then
      local lv, lvText
      if ctx.level then lv, lvText = ctx.level(q) else lv = tonumber(q.lv) or 0 end
      local others = {}
      for i = 1, #q.rp do
        local r = q.rp[i]
        local f, a = tonumber(r[1]), tonumber(r[2])
        if f and a and a ~= 0 and f ~= fid then others[#others + 1] = { fid = f, amt = a } end
      end
      local e = { id = e0.id, q = q, amt = e0.amt, kind = kind, why = why, lv = tonumber(lv) or 0, lvText = lvText,
        others = others, unearn = RL.UnearnNote(q, fid), pick = RL.HasChoiceEx(q, e0.id) or nil, game = q.rg and true or nil, needs = needs,
        zk = tostring(q.z or "none") }
      local L = V.sec[sec]
      L[#L + 1] = e
      if q.rg then V.game = V.game + 1 end
    end
  end
  -- 0.9.1 (Claude 0.9.0 review 2, Tim Dec 6 2026 08:40): only one quest of a pick-one set counts. Members are the quests
  -- in the One-time section that name each other in q.ex (either direction).
  -- 0.10.1 (Claude's 0.9.1 finding A): the choice is chain-aware, and general (not a faction-910 special case).
  -- Greedy by the chain's total (root plus follow-ups in this One-time list: most rep, then most xp, then lowest
  -- id): take the best, mark its exclusive neighbors and every follow-up that requires a left-out neighbor
  -- (ps / pg, walked on a reverse prerequisite index) as alternatives, take the next unmarked one. For a plain
  -- clique the chain total is the quest's own amount, so those sets stay as they were; if two quests of a
  -- chain are not exclusive with each other, both still count, because both can be done.
  do
    local main, byId = V.sec.main, {}
    for _, e in ipairs(main) do byId[e.id] = e; e.counted = true end
    -- undirected links between listed quests (QuestDB's ex is not always written on both sides)
    local nb = {}
    for _, e in ipairs(main) do
      if type(e.q.ex) == "table" then
        for i = 1, #e.q.ex do
          local o = byId[tonumber(e.q.ex[i])]
          -- a breadcrumb link (RL.BREADCRUMB) does not make the two quests alternatives
          if o and o ~= e and not RL.IsBreadcrumb(e.id, o.id) then
            nb[e] = nb[e] or {}; nb[e][o] = true
            nb[o] = nb[o] or {}; nb[o][e] = true
          end
        end
      end
    end
    -- Prerequisites among this One-time list. ps is any-of, pg is all-of: a follow-up is left out
    -- only when it cannot be done without a left-out quest (every ps option is left out, or a pg
    -- requirement is left out). Shared follow-ups that still have an open option stay counted.
    local function collectIds(raw, acc)
      if type(raw) == "number" then acc[#acc + 1] = raw
      elseif type(raw) == "table" then for i = 1, #raw do collectIds(raw[i], acc) end end
      return acc
    end
    -- True when o cannot be completed if every id in leftOut is unavailable.
    local function blocked(o, leftOut)
      if o.q.pg then
        local acc = collectIds(o.q.pg, {})
        for i = 1, #acc do if leftOut[acc[i]] then return true end end
      end
      if o.q.ps then
        local acc = collectIds(o.q.ps, {})
        if #acc > 0 then
          local open = false
          for i = 1, #acc do if not leftOut[acc[i]] then open = true break end end
          if not open then return true end
        end
      end
      return false
    end
    -- Unique dependents of e: quests that cannot be done if e is not done (and the closure of those).
    local function uniqueDeps(e)
      local left = { [e.id] = true }
      local out, changed = {}, true
      while changed do
        changed = false
        for _, o in ipairs(main) do
          if o ~= e and not left[o.id] and blocked(o, left) then
            left[o.id] = true
            out[#out + 1] = o
            changed = true
          end
        end
      end
      return out
    end
    local order = {}
    for _, e in ipairs(main) do if nb[e] then e.pick = true; order[#order + 1] = e end end
    local chainRep, chainXp = {}, {}
    for _, e in ipairs(order) do
      local rep, xp = e.amt, tonumber(e.q.xp) or 0
      local fu = uniqueDeps(e)
      for i = 1, #fu do rep = rep + fu[i].amt; xp = xp + (tonumber(fu[i].q.xp) or 0) end
      chainRep[e], chainXp[e] = rep, xp
    end
    table.sort(order, function(a, b)
      if chainRep[a] ~= chainRep[b] then return chainRep[a] > chainRep[b] end
      if chainXp[a] ~= chainXp[b] then return chainXp[a] > chainXp[b] end
      return a.id < b.id
    end)
    -- 0.10.2 (Claude's 0.10.1 review): ONE left-out table for every pick-one set, so a follow-up whose any-of
    -- prerequisites are left out across two different sets is left out too.
    local leftAll = {}
    for _, e in ipairs(order) do
      if e.counted then
        local alts, seen = {}, {}
        local function mark(o)
          if o and o ~= e and o.counted and not seen[o] then
            seen[o] = true
            leftAll[o.id] = true
            alts[#alts + 1] = o
          end
        end
        for o in pairs(nb[e] or {}) do mark(o) end
        local changed = true
        while changed do
          changed = false
          for _, o in ipairs(main) do
            if o.counted and not seen[o] and o ~= e and blocked(o, leftAll) then
              mark(o)
              changed = true
            end
          end
        end
        table.sort(alts, function(a, b) return a.id < b.id end)
        for _, o in ipairs(alts) do
          o.counted, o.altOf, o.pick = false, e.id, true
          e.alts = e.alts or {}
          e.alts[#e.alts + 1] = o
        end
      end
    end
    -- rivals / raisers follow the counted quests only
    for _, e in ipairs(main) do
      if e.counted then
        for _, o in ipairs(e.others) do
          if e.amt > 0 and o.amt < 0 then
            local R = V.rivals[o.fid] or { fid = o.fid, n = 0, amt = 0 }
            R.n, R.amt = R.n + 1, R.amt + o.amt
            V.rivals[o.fid] = R
          elseif e.amt < 0 and o.amt > 0 then
            local R = V.raisers[o.fid] or { fid = o.fid, n = 0, amt = 0 }
            R.n, R.amt = R.n + 1, R.amt + o.amt
            V.raisers[o.fid] = R
          end
        end
      end
    end
  end
  -- zones: sorted by their lowest quest level, then name; quests by level, name, id
  local zn = {}
  local function zoneTitle(zk, q)
    local t = zn[zk]
    if not t then t = ctx.zoneName and ctx.zoneName(q.z) or tostring(q.z or "Unknown zone"); zn[zk] = t end
    return t
  end
  V.zones = {}
  for _, sec in ipairs(SECTIONS) do
    local L = V.sec[sec]
    local byZ, order = {}, {}
    for _, e in ipairs(L) do
      local Z = byZ[e.zk]
      if not Z then
        Z = { key = e.zk, title = zoneTitle(e.zk, e.q), min = e.lv, list = {} }
        byZ[e.zk] = Z
        order[#order + 1] = Z
      end
      if e.lv < Z.min then Z.min = e.lv end
      Z.list[#Z.list + 1] = e
    end
    table.sort(order, function(a, b)
      if a.min ~= b.min then return a.min < b.min end
      if a.title ~= b.title then return a.title < b.title end
      return a.key < b.key
    end)
    for _, Z in ipairs(order) do
      table.sort(Z.list, function(a, b)
        if a.lv ~= b.lv then return a.lv < b.lv end
        local na, nb = tostring(a.q.n or ""), tostring(b.q.n or "")
        if na ~= nb then return na < nb end
        return a.id < b.id
      end)
    end
    V.zones[sec] = order
  end
  -- totals (counted = main section)
  -- 0.9.1: one quest per pick-one set (e.counted); pick = sets where another listed quest was left out, skipped = those quests.
  local t = { n = 0, xp = 0, gain = 0, loss = 0, nGain = 0, nLoss = 0, pick = 0, skipped = 0, needs = 0 }
  for _, e in ipairs(V.sec.main) do
    if e.counted then
      t.n = t.n + 1
      t.xp = t.xp + (tonumber(e.q.xp) or 0)
      if e.amt > 0 then t.gain = t.gain + e.amt; t.nGain = t.nGain + 1
      else t.loss = t.loss + e.amt; t.nLoss = t.nLoss + 1 end
      if e.alts then t.pick = t.pick + 1; t.skipped = t.skipped + #e.alts end
      if e.kind == "needs" then t.needs = t.needs + 1 end
    end
  end
  V.t = t
  local rmin, rmax
  for _, e in ipairs(V.sec["repeat"]) do
    if e.amt > 0 then
      if not rmin or e.amt < rmin then rmin = e.amt end
      if not rmax or e.amt > rmax then rmax = e.amt end
    end
  end
  V.apart = { rpt = #V.sec["repeat"], event = #V.sec.event, cant = #V.sec.cant, rmin = rmin, rmax = rmax }
  local function sorted(m)
    local out = {}
    for _, R in pairs(m) do out[#out + 1] = R end
    table.sort(out, function(a, b) if a.amt ~= b.amt then return math.abs(a.amt) > math.abs(b.amt) end return a.fid < b.fid end)
    for _, R in ipairs(out) do R.name = RL.Name(data, R.fid) end
    return out
  end
  V.rivalList, V.raiserList = sorted(V.rivals), sorted(V.raisers)
  -- 0.9.0: the side comes from who can earn the faction, not from which races its quests allow
  -- (Stormwind has a few any-race quests, which made it read "Alliance and Horde").
  V.side = SIDE_TEXT[RL.SIDE[fid] or ""]
  for _, g in ipairs(RL.GROUPS) do
    for _, f in ipairs(g.ids) do if f == fid then V.group = g.title end end
  end
  if key then
    local n = 0
    for _ in pairs(viewCache) do n = n + 1 end
    if n >= 16 then viewCache = {} end
    viewCache[ck] = V
  end
  return V
end

-- A counted quest is done when the character did it, or did one of the quests it excludes (pick-one set, 0.9.1).
function RL.EntryDone(e, doneFn)
  if not doneFn or not e then return false end
  if doneFn(e.id) then return true end
  if e.alts then
    for _, o in ipairs(e.alts) do if doneFn(o.id) then return true end end
  end
  return false
end

-- Done / left for the counted quests (one per pick-one set). doneFn(id) -> true when the shown character completed it.
function RL.Progress(V, doneFn)
  local p = { done = 0, n = 0, xpLeft = 0, gainLeft = 0, lossLeft = 0 }
  if not V then return p end
  for _, e in ipairs(V.sec.main) do
    if e.counted then
      p.n = p.n + 1
      if RL.EntryDone(e, doneFn) then
        p.done = p.done + 1
      else
        p.xpLeft = p.xpLeft + (tonumber(e.q.xp) or 0)
        if e.amt > 0 then p.gainLeft = p.gainLeft + e.amt else p.lossLeft = p.lossLeft + e.amt end
      end
    end
  end
  return p
end

-- Right-hand tag variants for one quest row, longest first; the last one is the amount alone.
function RL.Tags(V, e, sec)
  local amt = signed(e.amt) .. ((sec == "repeat") and " each" or "")
  local rivalFull, rivalShort
  for _, o in ipairs(e.others) do
    if e.amt > 0 and o.amt < 0 then
      rivalFull = "lowers " .. RL.Short(RL.NameOf(V, o.fid)) .. " " .. signed(o.amt)
      rivalShort = "rival " .. signed(o.amt)
      break
    elseif e.amt < 0 and o.amt > 0 then
      rivalFull = "raises " .. RL.Short(RL.NameOf(V, o.fid)) .. " " .. signed(o.amt)
      rivalShort = "rival " .. signed(o.amt)
      break
    end
  end
  local xp = tonumber(e.q.xp)
  local xpT = (xp and xp > 0) and (num(xp) .. " xp") or nil
  local pick = e.pick and "pick one" or nil
  -- 0.9.1: a quest left out of the totals says so in the longer variants (the narrow ones keep "pick one").
  local pickFull = (e.pick and e.counted == false) and "pick one, not counted" or pick
  -- 0.9.1: a reward the quest's side cannot earn (Claude's 0.9.0 review, quest 97169) says so in the longer variants.
  local un = e.unearn and (e.q.rg and "game cache, can't earn" or "can't earn") or nil
  local why = (e.kind == "needs" or sec == "cant") and e.why or e.needs
  local function join(...)
    local parts = {}
    for i = 1, select("#", ...) do local v = select(i, ...); if v and v ~= "" then parts[#parts + 1] = v end end
    return table.concat(parts, "  ·  ")
  end
  local out, seen = {}, {}
  local function add(s) if s ~= "" and not seen[s] then seen[s] = true; out[#out + 1] = s end end
  add(join(why, pickFull, un, rivalFull, xpT, amt))
  add(join(why, pickFull, un, rivalFull, amt))
  add(join(why, pick, rivalFull, amt))
  add(join(pick, rivalFull, amt))
  add(join(pick, rivalShort, amt))
  add(join(rivalShort, amt))
  add(amt)
  add(signed(e.amt)) -- narrowest: the amount alone (the section header says "Repeatable")
  return out
end
-- Faction name through the view's data (set by Quests.lua as V.data).
function RL.NameOf(V, fid)
  if V and V.data then return RL.Name(V.data, fid) end
  return "Unnamed faction"
end

-- List rows for the Quests list (same row kinds Quests_PaintList draws).
-- o: { open = openZones table, match = fn(id, q) -> true to list, status = fn(id), label = fn(e) -> "[60]" text,
--      done = fn(id) }
function RL.Rows(V, o)
  local rows = {}
  if not V then return rows end
  o = o or {}
  local open = o.open or {}
  for _, sec in ipairs(SECTIONS) do
    local zones = V.zones[sec]
    local total = #V.sec[sec]
    if total > 0 then
      local key = "__rep:" .. sec
      local isOpen
      if sec == "main" then isOpen = open[key] ~= false else isOpen = open[key] == true end
      local head = { kind = "zone", key = key, title = RL.SEC_TITLES[sec][1], titles = RL.SEC_TITLES[sec], open = isOpen,
        count = total, rep = sec, cant = (sec == "cant") or nil }
      if sec == "main" then
        local d, tot = 0, 0
        for _, e in ipairs(V.sec.main) do
          if e.counted then
            tot = tot + 1
            if RL.EntryDone(e, o.done) then d = d + 1 end
          end
        end
        head.done, head.total = d, tot
      end
      rows[#rows + 1] = head
      if isOpen then
        for _, Z in ipairs(zones) do
          local zkey = key .. ":" .. Z.key
          local zOpen = open[zkey] ~= false
          local shownList = {}
          for _, e in ipairs(Z.list) do
            if not o.match or o.match(e.id, e.q) then shownList[#shownList + 1] = e end
          end
          if #shownList > 0 then
            local zr = { kind = "zone", key = zkey, title = Z.title, open = zOpen, count = #Z.list, sub = true, rep = sec,
              cant = (sec == "cant") or nil }
            if sec == "main" then
              local d, tot = 0, 0
              for _, e in ipairs(Z.list) do
                if e.counted then
                  tot = tot + 1
                  if RL.EntryDone(e, o.done) then d = d + 1 end
                end
              end
              if tot > 0 then zr.done, zr.total = d, tot end -- a zone of only left-out pick-one quests shows no count
            end
            rows[#rows + 1] = zr
            if zOpen then
              for _, e in ipairs(shownList) do
                rows[#rows + 1] = { kind = "quest", id = e.id, q = e.q, label = o.label and o.label(e) or ("[" .. tostring(e.lv) .. "]"),
                  status = o.status and o.status(e.id) or nil, cant = (sec == "cant") or nil, why = e.why,
                  group = e.kind, repTags = RL.Tags(V, e, sec), repAmt = e.amt, repSec = sec }
              end
            end
          end
        end
      end
    end
  end
  return rows
end

-- Summary band: a list of lines; each line = { pri = n (1 = keep longest), variants = { long, ..., short } }.
-- p = RL.Progress(V, done). Lines keep this order on screen; when the band is short the highest pri numbers go first.
function RL.Band(V, p)
  local L = {}
  if not V then return L end
  local t, a = V.t, V.apart
  local function line(pri, ...) L[#L + 1] = { pri = pri, variants = { ... } } end
  local side = V.side and (" · " .. V.side) or ""
  line(6, V.name .. side .. (V.group and (" · " .. V.group) or ""), V.name .. side, V.name)
  if t.n == 0 then
    line(1, "No one-time quests with this rep for this character (see the groups below).", "No one-time quests for this character.",
      "No one-time quests")
  else
    local qs = t.n == 1 and "quest" or "quests"
    local gainT = (t.gain ~= 0) and (signed(t.gain) .. " rep") or "no rep gain"
    -- 0.9.1: one quest per pick-one set is counted; the tag says how many sets there are.
    local sets = t.pick == 1 and "1 pick-one group" or string.format("%d pick-one groups", t.pick)
    local pickT = t.pick > 0 and string.format(" (%s, one counted from each)", sets) or ""
    line(1, string.format("%s one-time %s: %s xp and %s%s", num(t.n), qs, num(t.xp), gainT, pickT),
      string.format("%s one-time: %s xp, %s%s", num(t.n), num(t.xp), gainT, t.pick > 0 and string.format(" (%s)", sets) or ""),
      string.format("%s quests · %s", num(t.n), gainT),
      string.format("%s · %s", num(t.n), signed(t.gain)))
        if p and p.done >= p.n and p.n > 0 then
      line(2, string.format("All %s done.", num(p.n)), string.format("All %s done", num(p.n)), "All done")
    elseif p then
      line(2, string.format("Done %s of %s · left: %s xp and %s rep", num(p.done), num(p.n), num(p.xpLeft), signed(p.gainLeft)),
        string.format("Done %s/%s · %s xp, %s rep left", num(p.done), num(p.n), num(p.xpLeft), signed(p.gainLeft)),
        string.format("Done %s/%s · %s rep left", num(p.done), num(p.n), signed(p.gainLeft)),
        string.format("Done %s/%s", num(p.done), num(p.n)))
    end
  end
  if RL.NOTE[V.fid] then line(3, RL.NOTE[V.fid][1], RL.NOTE[V.fid][2], RL.NOTE[V.fid][3]) end
  for i, R in ipairs(V.rivalList) do
    if i <= 2 then
      line(4, string.format("Rival: %d of these %s lower %s by %s in total.", R.n, R.n == 1 and "quest" or "quests", R.name, num(R.amt)),
        string.format("Rival: %d lower %s by %s", R.n, RL.Short(R.name), num(R.amt)),
        string.format("Rival: %s %s", RL.Short(R.name), num(R.amt)))
    end
  end
  if t.nLoss > 0 then
    local by = V.raiserList[1]
    line(4, string.format("%d %s lower %s by %s in total%s.", t.nLoss, t.nLoss == 1 and "quest" or "quests", V.name, num(t.loss),
        by and (" (they raise " .. by.name .. ")") or ""),
      string.format("%d lower %s: %s", t.nLoss, RL.Short(V.name), num(t.loss)),
      string.format("Losses: %s", num(t.loss)))
  end
  local parts, short = {}, {}
  if a.rpt > 0 then
    local range = ""
    if a.rmin and a.rmax then range = (a.rmin == a.rmax) and (" (" .. signed(a.rmin) .. " each)") or (" (" .. signed(a.rmin) .. " to " .. signed(a.rmax) .. " each)") end
    parts[#parts + 1] = num(a.rpt) .. " repeatable" .. range
    short[#short + 1] = num(a.rpt) .. " repeatable"
  end
  if a.event > 0 then parts[#parts + 1] = num(a.event) .. " event"; short[#short + 1] = num(a.event) .. " event" end
  if a.cant > 0 then parts[#parts + 1] = num(a.cant) .. " can't do"; short[#short + 1] = num(a.cant) .. " can't do" end
  if #parts > 0 then
    line(5, "Listed apart, not in the totals: " .. table.concat(parts, ", "), "Apart, not counted: " .. table.concat(short, ", "),
      "Apart: " .. table.concat(short, ", "), "Apart: " .. num(a.rpt + a.event + a.cant))
  end
  if V.game > 0 then
    line(7, string.format("Rep amounts: %s; %d of these use the game's own numbers.", RL.SOURCE, V.game),
      string.format("Rep: QuestieDB; %d use the game's numbers", V.game), string.format("%d use game numbers", V.game))
  else
    line(7, "Rep amounts: " .. RL.SOURCE .. ".", "Rep: QuestieDB data", "Rep: QuestieDB")
  end
  return L
end

-- Which band lines show in `fit` lines: drops the highest pri first, keeps screen order.
function RL.BandPick(lines, fit)
  local n = #lines
  if fit >= n then return lines, false end
  if fit <= 0 then return {}, n > 0 end
  local order = {}
  for i = 1, n do order[i] = i end
  table.sort(order, function(a, b)
    if lines[a].pri ~= lines[b].pri then return lines[a].pri < lines[b].pri end
    return a < b
  end)
  local keep = {}
  for i = 1, fit do keep[order[i]] = true end
  local out = {}
  for i = 1, n do if keep[i] then out[#out + 1] = lines[i] end end
  return out, true
end

