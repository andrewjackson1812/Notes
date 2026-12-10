-- ForeverPriceNotes: 0.8.0 per-zone quest groups (Tim pt7216u, 11:34 steering, pt7218u).
-- Pure logic, no WoW API. Every quest a zone lists goes in exactly ONE group, first match wins:
--   1. Can't do   : the shown character can't take it (other faction, race or class, or a
--                   profession skill gate q.sk it doesn't meet). Shown dimmed with the reason.
--   2. Needs a crafted item: the only blocker is a quest item that only a profession the
--                   character doesn't have can make. Those items can be bought on the AH, so the
--                   quest is not Can't do (Tim 18:58 EST Dec 5 2026). Counted in the zone total
--                   like Main.
--   3. Holiday/Event: the quest data files it under a holiday or world event sort zone
--                   (Questie sort keys, e.g. -366 Lunar Festival). The event name is shown.
--   4. Daily      : questFlags bit 4096 (all dailies are also repeatable; they go here only).
--   5. Repeatable : specialFlags bit 1.
--   6. Main       : one-time quests.
-- Quest names with "<NYI>" (not in the game) are left out of every group.
-- NOTE: specialFlags bit 2 is CMaNGOS "exploration or event" (escorts and area triggers). It is NOT
-- a holiday and is never used here.
local _, ns = ...
ns = ns or {}

local QG = {}
ns.QG = QG

-- One switch: true = Can't do quests count in the zone header's count and done / total.
-- Tim 11:49 EST Dec 5 2026 (final, relayed by Grok Bey): Can't do stays OUT of the zone total.
-- (Supersedes pt7218u, "should count in the total".)
QG.COUNT_CANT_DO = false

QG.ORDER = { "main", "needs", "repeatable", "daily", "event", "cant" }
QG.TITLE = { main = "Main", needs = "Needs a crafted item", repeatable = "Repeatable", daily = "Daily",
  event = "Holiday / Event", cant = "Can't do" }
-- Shorter titles for a narrow list row (the full title is tried first; hover always has it).
QG.TITLE_SHORT = {
  needs = { "Needs a crafted item", "Needs crafted item", "Crafted item", "Crafted" },
}

QG.DAILY_FLAG = 4096
QG.HOLIDAY = {
  [-404] = "Feast of Winter Veil", [-402] = "Harvest Festival", [-378] = "Children's Week",
  [-376] = "Love is in the Air", [-375] = "Pilgrim's Bounty", [-374] = "Noblegarden",
  [-370] = "Brewfest", [-369] = "Midsummer Fire Festival", [-366] = "Lunar Festival",
  [-364] = "Darkmoon Faire", [-41] = "Day of the Dead", [-22] = "Seasonal", [-21] = "Hallow's End",
  [-368] = "Invasion", [-365] = "Ahn'Qiraj War",
}

-- Profession skill line ids (ProfDB profs[].skill), names for the reason text.
QG.SKILLS = {
  { id = 171, name = "Alchemy" }, { id = 164, name = "Blacksmithing" }, { id = 333, name = "Enchanting" },
  { id = 202, name = "Engineering" }, { id = 182, name = "Herbalism" }, { id = 165, name = "Leatherworking" },
  { id = 186, name = "Mining" }, { id = 393, name = "Skinning" }, { id = 197, name = "Tailoring" },
  { id = 185, name = "Cooking" }, { id = 129, name = "First Aid" }, { id = 356, name = "Fishing" },
}
QG.SKILL_NAME = {}
for _, s in ipairs(QG.SKILLS) do QG.SKILL_NAME[s.id] = s.name end

local function bitSet(v, b)
  if type(v) ~= "number" or v <= 0 then return false end
  return math.floor(v / b) % 2 == 1
end

function QG.IsNYI(q)
  return type(q) == "table" and type(q.n) == "string" and q.n:find("<NYI>", 1, true) ~= nil
end
function QG.EventName(q) return type(q) == "table" and q.z and QG.HOLIDAY[q.z] or nil end
function QG.IsDaily(q) return type(q) == "table" and bitSet(q.fl, QG.DAILY_FLAG) end
function QG.IsRepeatable(q) return type(q) == "table" and bitSet(q.sf, 1) end

-- Made item id -> { [skillId] = true }, from ProfDB recipes (r.it). Built once per ProfDB table.
local madeCache, madeSrc
function QG.MadeIndex(profdb)
  if type(profdb) ~= "table" then return nil end
  if madeSrc == profdb and madeCache then return madeCache end
  local skillOf = {}
  for _, p in ipairs(profdb.profs or {}) do if p.id and p.skill then skillOf[p.id] = p.skill end end
  local made = {}
  for pid, rows in pairs(profdb.recipes or {}) do
    local sk = skillOf[pid]
    if sk and type(rows) == "table" then
      for i = 1, #rows do
        local r = rows[i]
        local it = type(r) == "table" and tonumber(r.it)
        if it then made[it] = made[it] or {}; made[it][sk] = true end
      end
    end
  end
  madeCache, madeSrc = made, profdb
  return made
end

-- prof: { mode = "auto"|"any"|"none"|"only", skills = { [skillId] = rank }, only = skillId }
-- Returns rank the shown setting gives a skill (nil = not known).
local function rankFor(prof, sk)
  local mode = prof and prof.mode or "any"
  if mode == "any" then return 9999 end
  if mode == "none" then return nil end
  if mode == "only" then return (prof.only == sk) and 9999 or nil end
  return prof.skills and prof.skills[sk] or nil -- auto: the character's own skill lines
end

-- Why a profession skill gate (q.sk) rules the quest out, or nil. Stays in Can't do.
function QG.ProfSkillReason(q, prof)
  if not prof or prof.mode == "any" then return nil end
  if type(q.sk) == "table" and tonumber(q.sk[1]) then
    local sk, need = tonumber(q.sk[1]), tonumber(q.sk[2]) or 1
    local have = rankFor(prof, sk)
    if not have or have < need then
      local nm = QG.SKILL_NAME[sk] or ("skill " .. tostring(sk))
      if have and have > 0 then return "needs " .. nm .. " " .. tostring(need) end
      return "needs " .. nm
    end
  end
  return nil
end

-- Why the only blocker is a profession-made quest item (bought on the AH), or nil.
-- These go to "Needs a crafted item", not Can't do (Tim 18:58 EST).
function QG.CraftReason(q, prof, made)
  if not prof or prof.mode == "any" then return nil end
  if made and type(q.o) == "table" then
    local any, ok, names, seen = false, false, {}, {}
    for i = 1, #q.o do
      local o = q.o[i]
      local s = type(o) == "table" and o[1] == "i" and made[tonumber(o[2]) or -1]
      if s then
        for sk in pairs(s) do
          any = true
          if rankFor(prof, sk) then ok = true end
          if not seen[sk] then seen[sk] = true; names[#names + 1] = QG.SKILL_NAME[sk] or ("skill " .. sk) end
        end
      end
    end
    if any and not ok then
      table.sort(names)
      local list = table.concat(names, " or ")
      local art = list:match("^[AEIOUaeiou]") and "an " or "a "
      return "needs " .. art .. list .. " item"
    end
  end
  return nil
end

-- Combined profession reason (skill gate first, then a crafted item). Prefer Classify, which splits them.
function QG.ProfReason(q, prof, made)
  return QG.ProfSkillReason(q, prof) or QG.CraftReason(q, prof, made)
end

-- popts: { faction, race, classId, showOther } (Quest_MatchesPlayer). Returns why it's ruled out, or nil.
function QG.PlayerReason(q, popts)
  if not ns.Quest_MatchesPlayer or ns.Quest_MatchesPlayer(q, popts) then return nil end
  popts = popts or {}
  if not ns.Quest_MatchesFaction(q.ra, popts.faction, false) then
    return (popts.faction == "Alliance") and "Horde only" or ((popts.faction == "Horde") and "Alliance only" or "other faction")
  end
  local cls = tonumber(popts.classId)
  if cls and cls > 0 and type(q.cl) == "number" and q.cl > 0 and not ns.Quest_MaskHasBit(q.cl, cls - 1) then
    return "other class"
  end
  return "other race"
end

-- One quest -> group key, reason (cant) or event name (event). "nyi" = left out of every group.
function QG.Classify(q, popts, prof, made)
  if type(q) ~= "table" then return "nyi" end
  if QG.IsNYI(q) then return "nyi", "not in the game" end
  local why = QG.PlayerReason(q, popts)
  if why then return "cant", why end
  why = QG.ProfSkillReason(q, prof)
  if why then return "cant", why end
  why = QG.CraftReason(q, prof, made)
  if why then return "needs", why end
  local ev = QG.EventName(q)
  if ev then return "event", ev end
  if QG.IsDaily(q) then return "daily" end
  if QG.IsRepeatable(q) then return "repeatable" end
  return "main"
end

-- Does a group count in the zone header's count and done / total?
function QG.Counts(kind)
  if kind == "main" or kind == "needs" then return true end
  if kind == "cant" then return QG.COUNT_CANT_DO == true end
  return false
end

-- Profession setting stepper (Quests tab): Auto, Any, None, then one profession at a time.
QG.PROF_STEPS = { "auto", "any", "none" }
for _, s in ipairs(QG.SKILLS) do QG.PROF_STEPS[#QG.PROF_STEPS + 1] = s.id end
function QG.ProfStep(cur, dir)
  local n = #QG.PROF_STEPS
  local idx = 1
  for i = 1, n do if QG.PROF_STEPS[i] == cur then idx = i end end
  idx = ((idx - 1 + (dir or 1)) % n) + 1
  return QG.PROF_STEPS[idx]
end
function QG.ProfLabel(step)
  if step == "any" then return "Profs: any", "Professions: any (no quest is hidden for a profession)" end
  if step == "none" then return "Profs: none", "Professions: none (skill-gate quests go to Can't do; quests that only need a crafted item go to Needs a crafted item)" end
  if type(step) == "number" then
    local nm = QG.SKILL_NAME[step] or "?"
    return nm, "Professions: only " .. nm
  end
  return "Profs: auto", "Professions: auto (the shown character's own professions)"
end

QG.FACTION_STEPS = { "auto", "Alliance", "Horde", "both" }
function QG.FactionStep(cur, dir)
  local n, idx = #QG.FACTION_STEPS, 1
  for i = 1, n do if QG.FACTION_STEPS[i] == cur then idx = i end end
  idx = ((idx - 1 + (dir or 1)) % n) + 1
  return QG.FACTION_STEPS[idx]
end
-- Shown faction for a setting and the character's own faction (nil = not known yet).
function QG.FactionFor(step, mine)
  if step == "both" then return mine, true end
  if step == "Alliance" or step == "Horde" then return step, false end
  return mine, mine == nil
end
function QG.FactionLabel(step, mine)
  if step == "both" then return "Both sides", "Faction: both (other-faction quests are listed as normal)" end
  if step == "Alliance" or step == "Horde" then return step, "Faction: " .. step .. " (set by you)" end
  if not mine then return "Both sides", "Faction: not known yet, so nothing is hidden" end
  return mine .. " (auto)", "Faction: " .. mine .. " (your character)"
end

return QG
