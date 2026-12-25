-- ForeverPriceNotes KillTracker.lua (0.3.2): kill tracker.
--   0.3.2: the Mob box suggests mob names as you type (offline list in
--          MobNames.lua, from QuestieDB's Forever NPC data).
--   Style A: a compact bar under the tabs in the notes window, one slim row
--            per tracked mob (On/Off, mob, count / goal, progress, Set from
--            target, Reset, remove) plus an add/edit row.
--   Style C: a small floating counter (own frame on UIParent) that can be
--            dragged anywhere, stays open when the notes window is closed,
--            and remembers its position.
-- Only the addon's own frames; no Blizzard frame is touched and no protected
-- or restricted API is called (lesson 1). Data only in db.kills / db.killlog
-- (lesson 9). Client behavior that is not confirmed from the Forever UI
-- source is recorded in the kill log instead of being assumed (lesson 0):
--   /pnotes killlog on|off|clear
--
-- From the Forever 1.60.1 UI source (Blizzard_APIDocumentationGenerated):
--   * COMBAT_LOG_EVENT_UNFILTERED is HasRestrictions, and its payload is only
--     readable through C_CombatLogSecure.GetCurrentEventInfo (SecureOnly).
--     Addons cannot read the combat log, so this file never registers it.
--   * PARTY_KILL (attackerGUID, targetGUID) and UNIT_DIED (unitGUID) are
--     plain events but SecretWhenUnitIdentityRestricted; UnitGUID is too, and
--     UnitName is SecretWhenUnitNameIdentityRestricted. Every value from
--     them goes through issecretvalue before any use; a secret is never
--     compared, concatenated, indexed, or saved.
--   * CHAT_MSG_COMBAT_XP_GAIN has no secret predicate on the event.
local addonName, ns = ...

local KILLLOG_MAX = 200
local KILLLOG_VERSION = "0.3.1"
local POLL_EVERY = 0.25
local COMBAT_GRACE = 5
local GUID_CACHE_MAX = 200
local SAME_DEATH = 0.5

local K = { lastNoGuidDeath = {}, watches = {}, plates = {}, guidCache = {}, guidOrder = {}, rowsUI = {}, miniRows = {} }
local cb = {}
local merger = ns.newKillMerger and ns.newKillMerger(ns.KILL_MERGE_WINDOW) or nil

-- ---------------------------------------------------------------- client access
local function isSecret(v)
  local f = _G.issecretvalue
  if type(f) ~= "function" then return false end
  local ok, r = pcall(f, v)
  if not ok then return true end
  return r == true
end

-- Calls a client function by name. Returns value, status where status is
-- "ok", "nil", "secret", "err", or "nofn". A secret value is never returned.
local function call1(name, ...)
  local f = _G[name]
  if type(f) ~= "function" then return nil, "nofn" end
  local ok, v = pcall(f, ...)
  if not ok then return nil, "err" end
  if isSecret(v) then return nil, "secret" end
  if v == nil then return nil, "nil" end
  return v, "ok"
end

local function now()
  local v = call1("GetTime")
  return tonumber(v) or 0
end

local function getDB()
  return cb.getDB and cb.getDB() or nil
end

local function kills()
  local db = getDB()
  if type(db) ~= "table" then return nil end
  if type(db.kills) ~= "table" or db.kills.ver ~= 1 then
    ns.normalizeKills(db)
  end
  return db.kills
end

local function say(msg)
  if cb.say then cb.say(msg) else print("Notes: " .. msg) end
end

local function fillColor(tex, r, g, b, a)
  if cb.fillColor then cb.fillColor(tex, r, g, b, a) end
end

local function fontObject(fs, name)
  if cb.fontObject then cb.fontObject(fs, name) end
end

-- ---------------------------------------------------------------- kill log (diagnostic)
-- Capped ring buffer in ForeverPriceNotesDB.killlog.log, written to disk on
-- /reload or logout. Game data only (mob names from the client, event names,
-- states); never note text or anything typed.
local function logDB()
  local db = getDB()
  if type(db) ~= "table" then return nil end
  local l = db.killlog
  if type(l) ~= "table" or l.ver ~= KILLLOG_VERSION then
    l = { ver = KILLLOG_VERSION, on = true, seq = 0, max = KILLLOG_MAX, log = {} }
    db.killlog = l
  end
  if type(l.log) ~= "table" then l.log = {} end
  l.seq = tonumber(l.seq) or 0
  return l
end

local function sv(v, status)
  if status == "secret" then return "SECRET" end
  if status == "nofn" then return "nofn" end
  if status == "err" then return "err" end
  local t = type(v)
  if t == "boolean" then return v and "T" or "F" end
  if t == "nil" then return "-" end
  if t == "number" then
    if v == math.floor(v) then return tostring(v) end
    return string.format("%.2f", v)
  end
  if t == "string" then
    local s = v:gsub("[%c|]", "?")
    if #s > 60 then s = s:sub(1, 60) .. "~" end
    return s
  end
  return t
end

-- GUIDs: log only the kind and the npc ID (Creature-0-...-npcID-spawn).
local function guidInfo(guid, status)
  if status == "secret" then return "SECRET" end
  if type(guid) ~= "string" then return sv(guid, status) end
  local kind = guid:match("^(%a+)") or "?"
  local npc = guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)%-")
  return kind .. (npc and (":" .. npc) or "")
end

local function restrictions()
  local ra = _G.C_RestrictedActions
  local en = _G.Enum and _G.Enum.AddOnRestrictionType
  if type(ra) ~= "table" or type(ra.IsAddOnRestrictionActive) ~= "function" or type(en) ~= "table" then
    return "r=nofn"
  end
  local out = {}
  local names = { { "Combat", "c" }, { "Encounter", "e" }, { "Map", "m" }, { "PvPMatch", "p" } }
  for i = 1, #names do
    local v = en[names[i][1]]
    local ok, r = false, nil
    if v ~= nil then ok, r = pcall(ra.IsAddOnRestrictionActive, v) end
    if not ok then out[#out + 1] = names[i][2] .. "?"
    elseif isSecret(r) then out[#out + 1] = names[i][2] .. "S"
    else out[#out + 1] = names[i][2] .. (r and "1" or "0") end
  end
  return "r=" .. table.concat(out)
end

local function klog(ev, detail)
  local l = logDB()
  if not l or not l.on then return end
  local t = now()
  local same = ev .. " " .. (detail or "")
  local last = K.logLast
  local max = tonumber(l.max) or KILLLOG_MAX
  if last and last.same == same and last.seq == l.seq and l.log[last.idx] then
    last.n = last.n + 1
    l.log[last.idx] = string.format("%06d %.2f %s %s x%d (last %.2f)", last.seq, last.t, ev, detail or "", last.n, t)
    return
  end
  l.seq = l.seq + 1
  local idx = ((l.seq - 1) % max) + 1
  l.log[idx] = string.format("%06d %.2f %s %s", l.seq, t, ev, detail or "")
  K.logLast = { same = same, seq = l.seq, idx = idx, n = 1, t = t }
end
ns.Kill_Log = klog

-- ---------------------------------------------------------------- XP patterns
local function xpPatterns()
  if K.xpPatterns then return K.xpPatterns end
  local pats = {}
  local names = {
    "COMBATLOG_XPGAIN_FIRSTPERSON", "COMBATLOG_XPGAIN_FIRSTPERSON_GROUP",
    "COMBATLOG_XPGAIN_FIRSTPERSON_RAID", "COMBATLOG_XPGAIN_EXHAUSTION1",
    "COMBATLOG_XPGAIN_EXHAUSTION1_GROUP", "COMBATLOG_XPGAIN_EXHAUSTION1_RAID",
  }
  local seen = {}
  for i = 1, #names do
    local fmt = _G[names[i]]
    if type(fmt) == "string" and not isSecret(fmt) then
      local p = ns.killXPPattern(fmt)
      if p and not seen[p] then seen[p] = true; pats[#pats + 1] = p end
    end
  end
  K.xpFromClient = #pats
  if not seen[ns.KILL_XP_FALLBACK_PATTERN] then pats[#pats + 1] = ns.KILL_XP_FALLBACK_PATTERN end
  K.xpPatterns = pats
  return pats
end

-- ---------------------------------------------------------------- state helpers
local function active()
  local k = kills()
  if not k or not k.on then return false end
  return #k.rows > 0
end

local function trackedRow(key)
  local k = kills()
  if not k or not key then return nil end
  return (ns.killFindRowByKey(k, key))
end

local function inCombatRecently()
  local c = call1("UnitAffectingCombat", "player")
  if c == true then K.lastCombat = now(); return true, "T" end
  if K.lastCombat and now() - K.lastCombat <= COMBAT_GRACE then return true, "recent" end
  return false, "F"
end

local function cacheGUID(guid, entry)
  if type(guid) ~= "string" then return end
  if not K.guidCache[guid] then
    K.guidOrder[#K.guidOrder + 1] = guid
    if #K.guidOrder > GUID_CACHE_MAX then
      local old = table.remove(K.guidOrder, 1)
      K.guidCache[old] = nil
    end
  end
  K.guidCache[guid] = entry
end

local refreshAll -- forward
local hideSuggest -- forward (0.3.2 Mob name suggestions)

local function credit(kind, key, guid, detail)
  local row = trackedRow(key)
  if not row or not merger then return end
  local isNew = merger:signal(kind, key, guid, now())
  local counted = false
  if isNew and row.on then
    row.count = (tonumber(row.count) or 0) + 1
    counted = true
  end
  klog("credit", string.format("%s row=%s new=%s counted=%s count=%s %s", kind, row.id,
    isNew and "T" or "F", counted and "T" or "F", tostring(row.count), detail or ""))
  if counted and refreshAll then refreshAll() end
end

-- ---------------------------------------------------------------- unit watch
local function readUnit(token)
  local u = {}
  u.exists, u.sExists = call1("UnitExists", token)
  u.guid, u.sGuid = call1("UnitGUID", token)
  u.name, u.sName = call1("UnitName", token)
  u.player, u.sPlayer = call1("UnitIsPlayer", token)
  u.dead, u.sDead = call1("UnitIsDead", token)
  u.denied, u.sDenied = call1("UnitIsTapDenied", token)
  if type(u.guid) ~= "string" then u.guid = nil end
  if type(u.name) ~= "string" or u.name == "" or u.name == (_G.UNKNOWNOBJECT or "Unknown") then u.name = nil end
  if not u.name and u.guid and K.guidCache[u.guid] then u.name = K.guidCache[u.guid].name end
  return u
end

local function unitDetail(token, u)
  return string.format("u=%s guid=%s name=%s dead=%s denied=%s", token, guidInfo(u.guid, u.sGuid),
    sv(u.name, u.name and "ok" or u.sName), sv(u.dead, u.sDead), sv(u.denied, u.sDenied))
end

local function onDeath(token, w, u, why)
  local deniedNow = u.denied == true
  local denied = w.denied or deniedNow
  local fight, fightWhy = inCombatRecently()
  local row = trackedRow(w.key)
  if not row and w.key then return end -- an untracked mob: not logged (keeps the log short)
  klog("death", string.format("%s via=%s tracked=%s wasDenied=%s fight=%s %s", unitDetail(token, u), why,
    row and row.id or "-", w.denied and "T" or "F", fightWhy, restrictions()))
  if not row then return end
  if denied then return end
  if not fight then return end
  if not w.guid then
    -- No readable GUID: the same mob can be on target and a nameplate at
    -- once. A second no-GUID death of the same name on another token within
    -- SAME_DEATH seconds is the same mob unless UnitIsUnit says it is not.
    -- (Two different mobs dying together still get their own XP lines, and
    -- each XP line can start its own kill in the merger.)
    local prev = K.lastNoGuidDeath[w.key]
    local t = now()
    if prev and prev.token ~= token and t - prev.t <= SAME_DEATH then
      local same, st = call1("UnitIsUnit", token, prev.token)
      if same ~= false then
        klog("deathDup", "u=" .. token .. " prev=" .. prev.token .. " isUnit=" .. sv(same, st))
        return
      end
    end
    K.lastNoGuidDeath[w.key] = { t = t, token = token }
  end
  credit("death", w.key, w.guid, "u=" .. token)
end

local function updateUnit(token, why)
  if not active() then return end
  local u = readUnit(token)
  local w = K.watches[token]
  if u.exists ~= true or u.player == true then
    K.watches[token] = nil
    return
  end
  local newUnit = (w == nil) or why == "changed" or why == "added"
  if w and not newUnit then
    if u.guid and w.guid and u.guid ~= w.guid then newUnit = true end
    if not newUnit and u.name and w.name and u.name ~= w.name then newUnit = true end
  end
  if newUnit then
    w = { guid = u.guid, name = u.name, key = ns.killKey(u.name), alive = (u.dead == false), denied = (u.denied == true) }
    K.watches[token] = w
    if w.key and trackedRow(w.key) then
      klog("watch", unitDetail(token, u) .. " via=" .. why .. " " .. restrictions())
      if w.guid then cacheGUID(w.guid, { name = w.name, key = w.key, denied = w.denied }) end
    elseif not w.key then
      -- unreadable name: log once per token change so a secret UnitName shows up
      klog("watchNoName", unitDetail(token, u) .. " via=" .. why .. " " .. restrictions())
    end
    return
  end
  if u.name and not w.name then w.name, w.key = u.name, ns.killKey(u.name) end
  if u.guid and not w.guid then w.guid = u.guid end
  if u.dead == false then
    w.alive = true
    if u.denied ~= nil then w.denied = (u.denied == true) end
    if w.guid and w.key and trackedRow(w.key) then
      cacheGUID(w.guid, { name = w.name, key = w.key, denied = w.denied })
    end
  elseif u.dead == true and w.alive then
    w.alive = false
    if w.guid and K.guidCache[w.guid] then K.guidCache[w.guid].reported = true end
    onDeath(token, w, u, why)
  end
end

local function pollUnits()
  updateUnit("target", "poll")
  updateUnit("focus", "poll")
  for token in pairs(K.plates) do updateUnit(token, "poll") end
end

-- ---------------------------------------------------------------- events
local function groupGUIDs()
  local set = {}
  local function add(unit)
    local g = call1("UnitGUID", unit)
    if type(g) == "string" then set[g] = unit end
  end
  add("player"); add("pet")
  for i = 1, 4 do add("party" .. i); add("partypet" .. i) end
  local inRaid = call1("IsInRaid")
  if inRaid == true then
    for i = 1, 40 do add("raid" .. i) end
  end
  return set
end

local function onXP(text)
  if isSecret(text) then
    klog("xp", "text=SECRET " .. restrictions())
    return
  end
  if type(text) ~= "string" then klog("xp", "text=" .. type(text)); return end
  local name = ns.killNameFromXP(text, xpPatterns())
  local key = ns.killKey(name)
  local row = trackedRow(key)
  klog("xp", string.format("matched=%s name=%s tracked=%s len=%d", name and "T" or "F", sv(name, name and "ok" or "nil"),
    row and row.id or "-", #text))
  if row then credit("xp", key, nil, "") end
end

local function onDied(guid)
  if isSecret(guid) then klog("unitDied", "guid=SECRET " .. restrictions()); return end
  if type(guid) ~= "string" then return end
  local c = K.guidCache[guid]
  if not c then return end -- not a unit we watched for a tracked mob
  for _, w in pairs(K.watches) do
    if w.guid == guid then w.alive = false end
  end
  local fight, fightWhy = inCombatRecently()
  klog("unitDied", string.format("guid=%s name=%s denied=%s fight=%s seenDeath=%s", guidInfo(guid, "ok"),
    sv(c.name, "ok"), c.denied and "T" or "F", fightWhy, c.reported and "T" or "F"))
  if c.denied or not fight then return end
  credit("died", c.key, guid, "")
end

local function onPartyKill(attacker, target)
  local sa, st = isSecret(attacker), isSecret(target)
  if sa or st then
    klog("partyKill", string.format("attacker=%s target=%s %s", sa and "SECRET" or "ok", st and "SECRET" or "ok", restrictions()))
    if st then return end
  end
  if type(target) ~= "string" then return end
  local c = K.guidCache[target]
  local who = "-"
  if not sa and type(attacker) == "string" then
    who = groupGUIDs()[attacker] or "other"
  end
  klog("partyKill", string.format("attacker=%s target=%s name=%s", who, guidInfo(target, "ok"), c and sv(c.name, "ok") or "-"))
  if not c or who == "other" or who == "-" then return end
  credit("party", c.key, target, "by=" .. who)
end

local eventFrame
-- 0.20.0 C4: regen and restriction events stay registered for the whole session.
local ALWAYS_EVENTS = {
  "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
  "ADDON_RESTRICTION_STATE_CHANGED",
}
-- Hot events run only while the tracker is on and at least one row exists.
local HOT_EVENTS = {
  "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED", "UNIT_HEALTH",
  "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "UNIT_DIED", "PARTY_KILL",
  "CHAT_MSG_COMBAT_XP_GAIN",
}
local registered = {}
local hotOn = false

local function seedPlates()
  for token in pairs(K.plates) do K.plates[token] = nil end
  local apiNP = _G.C_NamePlate
  if type(apiNP) ~= "table" or type(apiNP.GetNamePlates) ~= "function" then return end
  local ok, plates = pcall(apiNP.GetNamePlates)
  if not ok or type(plates) ~= "table" then return end
  for i = 1, #plates do
    local plate = plates[i]
    if type(plate) == "table" then
      local unit = plate.namePlateUnitToken
      if type(unit) ~= "string" then
        local uf = plate.UnitFrame
        unit = type(uf) == "table" and uf.unit or nil
      end
      if type(unit) == "string" and not isSecret(unit) then
        K.plates[unit] = true
      end
    end
  end
end

-- One place for every add/remove/on/off path (UI, slash, Settings, import).
local function syncEvents()
  if not eventFrame then return end
  local failed = {}
  for i = 1, #ALWAYS_EVENTS do
    local e = ALWAYS_EVENTS[i]
    if not registered[e] then
      local ok = pcall(eventFrame.RegisterEvent, eventFrame, e)
      if ok then registered[e] = true else failed[#failed + 1] = e end
    end
  end
  local wantHot = active()
  if wantHot and not hotOn then
    for i = 1, #HOT_EVENTS do
      local e = HOT_EVENTS[i]
      local ok = pcall(eventFrame.RegisterEvent, eventFrame, e)
      if ok then registered[e] = true else failed[#failed + 1] = e end
    end
    hotOn = true
    seedPlates()
  elseif not wantHot and hotOn then
    for i = 1, #HOT_EVENTS do
      local e = HOT_EVENTS[i]
      pcall(eventFrame.UnregisterEvent, eventFrame, e)
      registered[e] = nil
    end
    hotOn = false
    for token in pairs(K.plates) do K.plates[token] = nil end
    K.watches = {}
    K.lastNoGuidDeath = {}
  end
  if #failed > 0 then klog("registerFailed", table.concat(failed, ",")) end
end
K.syncEvents = syncEvents

local function onEvent(_, event, a1, a2)
  if event == "ADDON_RESTRICTION_STATE_CHANGED" then
    klog("restriction", "type=" .. sv(a1, isSecret(a1) and "secret" or "ok") .. " state=" .. sv(a2, isSecret(a2) and "secret" or "ok"))
    return
  end
  if event == "PLAYER_REGEN_DISABLED" then K.lastCombat = now(); return end
  if event == "PLAYER_REGEN_ENABLED" then K.lastCombat = now(); return end
  if not active() then return end
  if event == "CHAT_MSG_COMBAT_XP_GAIN" then onXP(a1); return end
  if event == "UNIT_DIED" then onDied(a1); return end
  if event == "PARTY_KILL" then onPartyKill(a1, a2); return end
  if event == "PLAYER_TARGET_CHANGED" then updateUnit("target", "changed"); return end
  if event == "PLAYER_FOCUS_CHANGED" then updateUnit("focus", "changed"); return end
  if isSecret(a1) or type(a1) ~= "string" then return end
  if event == "NAME_PLATE_UNIT_ADDED" then
    K.plates[a1] = true
    updateUnit(a1, "added")
  elseif event == "NAME_PLATE_UNIT_REMOVED" then
    -- the token may still answer during this event (unconfirmed): one last look
    updateUnit(a1, "removed")
    K.plates[a1] = nil
    K.watches[a1] = nil
  elseif event == "UNIT_HEALTH" then
    if a1 == "target" or a1 == "focus" or K.plates[a1] then updateUnit(a1, "health") end
  end
end

local function sessionEnv()
  local cl = _G.C_CombatLog
  local clr, clrS = "nofn", nil
  if type(cl) == "table" and type(cl.IsCombatLogRestricted) == "function" then
    local ok, v = pcall(cl.IsCombatLogRestricted)
    if ok then clr, clrS = v, isSecret(v) and "secret" or "ok" else clr = "err" end
  end
  local cleu = type(_G.CombatLogGetCurrentEventInfo) == "function" and "fn" or "nofn"
  local cleu2 = (type(cl) == "table" and type(cl.GetCurrentEventInfo) == "function") and "fn" or "nofn"
  xpPatterns()
  local fmt = _G.COMBATLOG_XPGAIN_FIRSTPERSON
  klog("session", string.format("v=%s issecret=%s clRestricted=%s CombatLogGetCurrentEventInfo=%s C_CombatLog.GetCurrentEventInfo=%s xpFmt=%s xpPats=%d %s",
    ns.VERSION or "?", type(_G.issecretvalue) == "function" and "fn" or "nofn",
    clrS and sv(clr, clrS) or tostring(clr), cleu, cleu2,
    type(fmt) == "string" and not isSecret(fmt) and sv(fmt, "ok") or type(fmt), K.xpFromClient or 0, restrictions()))
end

-- ---------------------------------------------------------------- UI helpers
local ROW_H = 18
local HEADER_H = 20
local EDITOR_H = 22

local function makeButton(parent, width, text, onClick, tooltip)
  local b = CreateFrame("Button", nil, parent)
  b:SetWidth(width)
  b:SetHeight(16)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  fillColor(bg, 0.18, 0.22, 0.3, 1)
  b.fpnBg = bg
  local fs = b:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontNormalSmall")
  fs:SetPoint("CENTER")
  fs:SetText(text)
  b.fpnLabel = fs
  b:SetScript("OnClick", onClick)
  if tooltip then
    b:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      if GameTooltip.SetText then GameTooltip:SetText(tooltip) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
  end
  return b
end

local function setSwitch(b, on, onText, offText)
  if not b then return end
  if b.fpnLabel then b.fpnLabel:SetText(on and (onText or "On") or (offText or "Off")) end
  if on then fillColor(b.fpnBg, 0.16, 0.42, 0.2, 1) else fillColor(b.fpnBg, 0.25, 0.25, 0.28, 1) end
end

local function makeProgress(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetHeight(6)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fillColor(bg, 0.1, 0.1, 0.12, 1)
  local fill = f:CreateTexture(nil, "ARTWORK")
  fill:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  fill:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 0, 0)
  fill:SetWidth(1)
  fillColor(fill, 0.85, 0.65, 0.13, 1)
  f.fpnFill = fill
  f.fpnW = 0
  return f
end

local function setProgress(f, p)
  if not f then return end
  local w = (f.fpnW or 0) * (p or 0)
  if w < 1 then
    f.fpnFill:Hide()
  else
    f.fpnFill:SetWidth(w)
    f.fpnFill:Show()
  end
end

local function countText(row)
  return string.format("%d / %d", tonumber(row.count) or 0, tonumber(row.goal) or 0)
end

local function targetName()
  local exists = call1("UnitExists", "target")
  if exists ~= true then return nil, "Target a mob first." end
  local isPlayer = call1("UnitIsPlayer", "target")
  if isPlayer == true then return nil, "Target a mob, not a player." end
  local name, st = call1("UnitName", "target")
  if st == "secret" then return nil, "The game is hiding the target's name right now; type it instead." end
  if type(name) ~= "string" or name == "" then return nil, "Could not read the target's name." end
  return name
end

-- ---------------------------------------------------------------- mini window (style C)
local function saveMiniPos()
  local k, m = kills(), K.mini
  if not k or not m or not m.GetPoint then return end
  local ok, point, _, relPoint, x, y = pcall(m.GetPoint, m, 1)
  if not ok then return end
  if isSecret(point) or isSecret(relPoint) or isSecret(x) or isSecret(y) then return end
  if type(point) ~= "string" or type(x) ~= "number" or type(y) ~= "number" then return end
  k.mini.point, k.mini.relPoint, k.mini.x, k.mini.y = point, type(relPoint) == "string" and relPoint or point, x, y
end

local function placeMini()
  local k, m = kills(), K.mini
  if not k or not m then return end
  m:ClearAllPoints()
  local p = k.mini
  if p.point and p.x and p.y then
    m:SetPoint(p.point, UIParent, p.relPoint or p.point, p.x, p.y)
  else
    m:SetPoint("RIGHT", UIParent, "RIGHT", -80, 120)
  end
end

local function buildMini()
  if K.mini then return K.mini end
  local m = CreateFrame("Frame", "ForeverPriceNotesKillMini", UIParent)
  m:SetWidth(200)
  m:SetHeight(60)
  m:SetFrameStrata("MEDIUM")
  if m.SetClampedToScreen then m:SetClampedToScreen(true) end
  m:SetMovable(true)
  m:EnableMouse(true)
  m:RegisterForDrag("LeftButton")
  m:SetScript("OnDragStart", function(self) self:StartMoving() end)
  m:SetScript("OnDragStop", function(self)
    self:StopMovingOrSizing()
    saveMiniPos()
  end)
  local bg = m:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(m)
  fillColor(bg, 0.04, 0.04, 0.06, 0.9)
  local bar = m:CreateTexture(nil, "BORDER")
  bar:SetPoint("TOPLEFT", m, "TOPLEFT", 0, 0)
  bar:SetPoint("TOPRIGHT", m, "TOPRIGHT", 0, 0)
  bar:SetHeight(18)
  fillColor(bar, 0.15, 0.15, 0.2, 1)
  local title = m:CreateFontString(nil, "OVERLAY")
  fontObject(title, "GameFontNormalSmall")
  title:SetPoint("TOPLEFT", m, "TOPLEFT", 6, -3)
  title:SetText("Kill Tracker")
  local close = makeButton(m, 16, "x", function()
    local k = kills()
    if k then k.mini.shown = false end
    if refreshAll then refreshAll() end
  end, "Hide the floating counter (show it again from the notes window)")
  close:SetPoint("TOPRIGHT", m, "TOPRIGHT", -1, -1)
  local empty = m:CreateFontString(nil, "OVERLAY")
  fontObject(empty, "GameFontHighlightSmall")
  empty:SetPoint("TOPLEFT", m, "TOPLEFT", 8, -24)
  empty:SetText("No mobs are being tracked.")
  m.fpnEmpty = empty
  m:Hide()
  K.mini = m
  placeMini()
  return m
end

local function miniRow(i)
  local r = K.miniRows[i]
  if r then return r end
  local m = K.mini
  r = {}
  r.name = m:CreateFontString(nil, "OVERLAY")
  fontObject(r.name, "GameFontHighlightSmall")
  r.name:SetJustifyH("LEFT")
  r.name:SetWidth(130)
  r.count = m:CreateFontString(nil, "OVERLAY")
  fontObject(r.count, "GameFontNormalSmall")
  r.count:SetJustifyH("RIGHT")
  r.bar = makeProgress(m)
  r.bar.fpnW = 186
  r.bar:SetWidth(186)
  K.miniRows[i] = r
  return r
end

local function refreshMini()
  local k = kills()
  local m = K.mini or buildMini()
  if not k then m:Hide(); return end
  local shown = {}
  if k.on then
    for i = 1, #k.rows do
      if k.rows[i].on then shown[#shown + 1] = k.rows[i] end
    end
  end
  local goldOn = ns.Gold_IsOn and ns.Gold_IsOn() or false
  for i = 1, #shown do
    local r, row = miniRow(i), shown[i]
    local y = -22 - (i - 1) * 28
    r.name:ClearAllPoints()
    r.name:SetPoint("TOPLEFT", m, "TOPLEFT", 7, y)
    r.name:SetText(row.name)
    r.count:ClearAllPoints()
    r.count:SetPoint("TOPRIGHT", m, "TOPRIGHT", -7, y)
    r.count:SetText(countText(row))
    r.bar:ClearAllPoints()
    r.bar:SetPoint("TOPLEFT", m, "TOPLEFT", 7, y - 14)
    setProgress(r.bar, ns.killProgress(row))
    r.name:Show(); r.count:Show(); r.bar:Show()
  end
  for i = #shown + 1, #K.miniRows do
    local r = K.miniRows[i]
    r.name:Hide(); r.count:Hide(); r.bar:Hide()
  end
  if #shown == 0 and k.on then m.fpnEmpty:Show() else m.fpnEmpty:Hide() end
  local slots = k.on and math.max(1, #shown) or 0
  local goldH = ns.Gold_MiniLine and ns.Gold_MiniLine(m, -22 - slots * 28) or 0
  local h = 24 + slots * 28 + goldH
  if K.miniH ~= h then K.miniH = h; m:SetHeight(h) end
  if (k.on or goldOn) and k.mini.shown then m:Show() else m:Hide() end
end

-- ---------------------------------------------------------------- notes bar (style A)
local function editorOpen(mode, rowId)
  local bar = K.bar
  if not bar then return end
  local k = kills()
  K.editMode, K.editRow = mode, rowId
  local name, goal = "", tostring(ns.KILL_DEFAULT_GOAL)
  if mode == "edit" then
    local row = ns.killGetRow(k, rowId)
    if not row then K.editMode = nil; return end
    name, goal = row.name, tostring(row.goal)
  else
    local tn = targetName()
    if tn then name = tn end
  end
  if hideSuggest then hideSuggest("editor_close") end
  K.suggestQuery = ns.killKey(name) or ""
  bar.fpnNameBox:SetText(name)
  bar.fpnGoalBox:SetText(goal)
  bar.fpnSave.fpnLabel:SetText(mode == "edit" and "Save" or "Add")
  -- 0.3.4: do not SetFocus when the add/edit row opens; type after a click in the box.
  if refreshAll then refreshAll() end
end

local function editorClose()
  if hideSuggest then hideSuggest("editor_close") end
  K.editMode, K.editRow = nil, nil
  local bar = K.bar
  if bar then
    if bar.fpnNameBox.ClearFocus then bar.fpnNameBox:ClearFocus() end
    if bar.fpnGoalBox.ClearFocus then bar.fpnGoalBox:ClearFocus() end
  end
  if refreshAll then refreshAll() end
end

local function editorSave()
  local bar, k = K.bar, kills()
  if not bar or not k then return end
  if hideSuggest then hideSuggest("save") end
  local okN, name = pcall(bar.fpnNameBox.GetText, bar.fpnNameBox)
  local okG, goal = pcall(bar.fpnGoalBox.GetText, bar.fpnGoalBox)
  if not okN or isSecret(name) then name = "" end
  if not okG or isSecret(goal) then goal = "" end
  local row, err
  if K.editMode == "edit" then
    row, err = ns.killEditRow(k, K.editRow, name, goal)
  else
    row, err = ns.killAddRow(k, name, goal)
  end
  if not row then say(err or "Could not save that row."); return end
  editorClose()
end

local function makeEditBox(parent, width, numeric, maxLetters, isNameBox)
  local e = CreateFrame("EditBox", nil, parent)
  e:SetWidth(width)
  e:SetHeight(16)
  e:SetAutoFocus(false)
  if e.SetMultiLine then e:SetMultiLine(false) end
  if e.SetMaxLetters then e:SetMaxLetters(maxLetters) end
  if numeric and e.SetNumeric then e:SetNumeric(true) end
  if e.SetFontObject and _G.ChatFontNormal then pcall(e.SetFontObject, e, _G.ChatFontNormal) end
  if e.SetTextInsets then e:SetTextInsets(3, 3, 0, 0) end
  local bg = e:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(e)
  fillColor(bg, 0.02, 0.02, 0.03, 1)
  if not isNameBox then
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus(); editorClose() end)
    e:SetScript("OnEnterPressed", function() editorSave() end)
  end
  return e
end

-- ---------------------------------------------------------------- Mob name suggestions (0.3.2)
-- Follows Blizzard's own single-line search box autocomplete in the Forever
-- UI source (Blizzard_GroupFinder LFGList.lua: OnTabPressed with
-- IsShiftKeyDown, OnArrowPressed "UP"/"DOWN", OnEnterPressed takes the
-- selected entry). Only the addon's own edit box and frames; the list is
-- rebuilt only when the typed text really changes (lesson 13) and nothing is
-- written to the box except when a suggestion is picked.
local SUGGEST_ROW_H = 16

local function suggestShown()
  local l = K.suggest
  return l and l:IsShown() and true or false
end

local function mouseOver(frame)
  if not frame then return false end
  if frame.IsMouseOver then
    local ok, v = pcall(frame.IsMouseOver, frame)
    if ok and v == true then return true end
  end
  return false
end

local function paintSelection()
  local l = K.suggest
  if not l then return end
  for i = 1, #l.fpnRows do
    local r = l.fpnRows[i]
    if i == K.suggestSel then fillColor(r.fpnHi, 0.25, 0.35, 0.55, 1) else fillColor(r.fpnHi, 0, 0, 0, 0) end
  end
end

hideSuggest = function(action)
  local l = K.suggest
  local shown = suggestShown()
  local newShown, consume = ns.mobSuggestHandle(shown, action or "outside", 0)
  if l and shown and not newShown then
    l:Hide()
  end
  if not newShown then
    K.suggestSel = 0
    if K.suggestDismiss and K.suggestDismissOn then
      pcall(K.suggestDismiss.UnregisterEvent, K.suggestDismiss, "GLOBAL_MOUSE_DOWN")
      K.suggestDismissOn = false
    end
  end
  return consume
end

local function pickSuggestion(i)
  local bar, l = K.bar, K.suggest
  if not bar or not l then return end
  local name = K.suggestNames and K.suggestNames[i]
  if type(name) ~= "string" then return end
  hideSuggest("pick")
  -- Remember the picked text so the box's own OnTextChanged for this
  -- SetText does not search (and reopen the list) again.
  K.suggestQuery = ns.killKey(name) or ""
  local okT, cur = pcall(bar.fpnNameBox.GetText, bar.fpnNameBox)
  if not (okT and not isSecret(cur) and cur == name) then
    bar.fpnNameBox:SetText(name)
  end
  -- 0.3.4: do not move focus to the goal box after a suggestion pick.
end

local function showSuggest(names, total)
  local bar = K.bar
  local l = K.suggest
  if not bar or not l then return end
  K.suggestNames, K.suggestSel = names, 0
  local n = #names
  for i = 1, #l.fpnRows do
    local r = l.fpnRows[i]
    if i <= n then
      r.fpnText:SetText(names[i])
      r:Show()
    else
      r:Hide()
    end
  end
  local more = (total or n) - n
  if more > 0 then
    local capped = (total or 0) >= ns.MOB_SUGGEST_MAX_TOTAL
    l.fpnMore:SetText(string.format("%d%s more: keep typing", more, capped and "+" or ""))
    l.fpnMore:ClearAllPoints()
    l.fpnMore:SetPoint("TOPLEFT", l, "TOPLEFT", 6, -2 - n * SUGGEST_ROW_H)
    l.fpnMore:Show()
  else
    l.fpnMore:Hide()
  end
  local h = 4 + n * SUGGEST_ROW_H + (more > 0 and 14 or 0)
  if K.suggestH ~= h then K.suggestH = h; l:SetHeight(h) end
  local w = K.nameBoxW or 150
  if K.suggestW ~= w then K.suggestW = w; l:SetWidth(w + 40) end
  paintSelection()
  if not l:IsShown() then l:Show() end
  if ns.RaiseMenu then ns.RaiseMenu(l) end
  if K.suggestDismiss and not K.suggestDismissOn then
    local ok = pcall(K.suggestDismiss.RegisterEvent, K.suggestDismiss, "GLOBAL_MOUSE_DOWN")
    K.suggestDismissOn = ok and true or false
  end
end

-- Called from the Mob box's OnTextChanged. Searches only on a real user edit
-- whose folded text differs from the last search.
local function onNameChanged(box, userInput)
  if not userInput then return end
  local ok, text = pcall(box.GetText, box)
  if not ok or isSecret(text) or type(text) ~= "string" then return end
  local q = ns.killKey(text) or ""
  if q == K.suggestQuery then return end
  K.suggestQuery = q
  local names, total = ns.mobSearch(ns.MOB_NAMES, text, ns.MOB_SUGGEST_MAX)
  local newShown = ns.mobSuggestHandle(suggestShown(), "type", #names)
  if newShown then showSuggest(names, total) else hideSuggest("type") end
end

local function buildSuggest(ed, box)
  local l = CreateFrame("Frame", "ForeverPriceNotesMobSuggest", ed)
  l:SetFrameStrata("DIALOG")
  if l.SetToplevel then l:SetToplevel(true) end
  l:EnableMouse(true)
  l:SetPoint("TOPLEFT", box, "BOTTOMLEFT", 0, -1)
  l:SetWidth(190)
  l:SetHeight(4)
  local bg = l:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(l)
  fillColor(bg, 0.05, 0.05, 0.08, 0.97)
  l.fpnRows = {}
  for i = 1, ns.MOB_SUGGEST_MAX do
    local r = CreateFrame("Button", nil, l)
    r:SetHeight(SUGGEST_ROW_H)
    r:SetPoint("TOPLEFT", l, "TOPLEFT", 2, -2 - (i - 1) * SUGGEST_ROW_H)
    r:SetPoint("TOPRIGHT", l, "TOPRIGHT", -2, -2 - (i - 1) * SUGGEST_ROW_H)
    local hi = r:CreateTexture(nil, "BACKGROUND")
    hi:SetAllPoints(r)
    fillColor(hi, 0, 0, 0, 0)
    r.fpnHi = hi
    local fs = r:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", r, "LEFT", 4, 0)
    fs:SetJustifyH("LEFT")
    r.fpnText = fs
    r:SetScript("OnEnter", function() K.suggestSel = i; paintSelection() end)
    r:SetScript("OnClick", function() pickSuggestion(i) end)
    r:Hide()
    l.fpnRows[i] = r
  end
  local more = l:CreateFontString(nil, "OVERLAY")
  fontObject(more, "GameFontDisableSmall")
  more:Hide()
  l.fpnMore = more
  l:Hide()
  K.suggest = l

  -- Outside click closes the list. GLOBAL_MOUSE_DOWN is registered only while
  -- the list is shown (no idle work); the Map zone list uses the same event.
  local dismiss = CreateFrame("Frame")
  dismiss:SetScript("OnEvent", function(_, event)
    if event ~= "GLOBAL_MOUSE_DOWN" or not suggestShown() then return end
    local action = ns.mobSuggestClickAction(mouseOver(l), mouseOver(box))
    if action == "outside" then hideSuggest("outside") end
  end)
  K.suggestDismiss = dismiss
  -- Notes window closed, tracker turned off, or row closed: the list goes too
  -- and stays closed when the row shows again.
  ed:SetScript("OnHide", function() hideSuggest("notes_close") end)

  box:SetScript("OnTextChanged", onNameChanged)
  box:SetScript("OnEscapePressed", function(self)
    if hideSuggest("escape") then return end
    self:ClearFocus(); editorClose()
  end)
  box:SetScript("OnEnterPressed", function()
    if suggestShown() and (K.suggestSel or 0) > 0 then pickSuggestion(K.suggestSel); return end
    editorSave()
  end)
  box:SetScript("OnTabPressed", function()
    if not suggestShown() then return end
    local dir = (_G.IsShiftKeyDown and _G.IsShiftKeyDown()) and -1 or 1
    K.suggestSel = ns.mobSuggestMove(K.suggestSel, #(K.suggestNames or {}), dir)
    paintSelection()
  end)
  box:SetScript("OnArrowPressed", function(_, key)
    if not suggestShown() then return end
    if key == "UP" or key == "DOWN" then
      K.suggestSel = ns.mobSuggestMove(K.suggestSel, #(K.suggestNames or {}), key == "UP" and -1 or 1)
      paintSelection()
    end
  end)
end

local function rowUI(i)
  local r = K.rowsUI[i]
  if r then return r end
  local bar = K.bar
  r = CreateFrame("Frame", nil, bar)
  r:SetHeight(ROW_H)
  r.fpnSwitch = makeButton(r, 30, "On", function()
    local k = kills()
    local row = k and ns.killGetRow(k, r.fpnId)
    if row then row.on = not row.on end
    if refreshAll then refreshAll() end
  end, "Count this mob on or off")
  r.fpnSwitch:SetPoint("LEFT", r, "LEFT", 0, 0)
  r.fpnName = r:CreateFontString(nil, "OVERLAY")
  fontObject(r.fpnName, "GameFontHighlightSmall")
  r.fpnName:SetJustifyH("LEFT")
  r.fpnName:SetPoint("LEFT", r.fpnSwitch, "RIGHT", 6, 0)
  r.fpnCount = makeButton(r, 70, "0 / 0", function() editorOpen("edit", r.fpnId) end, "Click to change the mob name or goal")
  fillColor(r.fpnCount.fpnBg, 0.08, 0.08, 0.1, 1)
  r.fpnRemove = makeButton(r, 16, "x", function()
    local k = kills()
    if k then ns.killRemoveRow(k, r.fpnId) end
    if K.editRow == r.fpnId then K.editMode, K.editRow = nil, nil end
    if refreshAll then refreshAll() end
  end, "Stop tracking this mob (removes the row and its count)")
  r.fpnRemove:SetPoint("RIGHT", r, "RIGHT", 0, 0)
  r.fpnReset = makeButton(r, 40, "Reset", function()
    local k = kills()
    if k then ns.killResetRow(k, r.fpnId) end
    if refreshAll then refreshAll() end
  end, "Set the count back to 0")
  r.fpnReset:SetPoint("RIGHT", r.fpnRemove, "LEFT", -3, 0)
  r.fpnTarget = makeButton(r, 92, "Set from target", function()
    local k = kills()
    local name, err = targetName()
    if not name then say(err); return end
    local row, e2 = ns.killEditRow(k, r.fpnId, name, nil)
    if not row then say(e2) end
    if refreshAll then refreshAll() end
  end, "Track your current target in this row (a different mob starts at 0)")
  r.fpnTarget:SetPoint("RIGHT", r.fpnReset, "LEFT", -3, 0)
  r.fpnBar = makeProgress(r)
  K.rowsUI[i] = r
  return r
end

local function buildBar(win)
  if K.bar then return K.bar end
  local bar = CreateFrame("Frame", "ForeverPriceNotesKillBar", win)
  bar:SetHeight(HEADER_H)
  local bg = bar:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(bar)
  fillColor(bg, 0.08, 0.08, 0.11, 1)
  K.bar = bar

  local master = makeButton(bar, 30, "On", function()
    local k = kills()
    if k then k.on = not k.on end
    if k and not k.on then K.watches = {} end
    klog("master", "on=" .. tostring(k and k.on))
    if refreshAll then refreshAll() end
  end, "Turn the kill tracker on or off")
  master:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, -2)
  bar.fpnMaster = master
  local label = bar:CreateFontString(nil, "OVERLAY")
  fontObject(label, "GameFontNormalSmall")
  label:SetPoint("LEFT", master, "RIGHT", 6, 0)
  label:SetText("Kill tracker")
  bar.fpnLabel = label
  local add = makeButton(bar, 64, "+ Add mob", function()
    if K.editMode == "add" then editorClose() else editorOpen("add") end
  end, "Track a mob: target it, or type its name")
  add:SetPoint("LEFT", label, "RIGHT", 8, 0)
  bar.fpnAdd = add
  local mini = makeButton(bar, 136, "Floating counter: On", function()
    local k = kills()
    if k then k.mini.shown = not k.mini.shown end
    if refreshAll then refreshAll() end
  end, "Show or hide the small counter you can drag anywhere on screen")
  mini:SetPoint("LEFT", add, "RIGHT", 6, 0)
  bar.fpnMini = mini
  if ns.Gold_BuildBar then ns.Gold_BuildBar(bar, mini) end

  -- add/edit row
  local ed = CreateFrame("Frame", nil, bar)
  ed:SetHeight(EDITOR_H)
  local mobLabel = ed:CreateFontString(nil, "OVERLAY")
  fontObject(mobLabel, "GameFontNormalSmall")
  mobLabel:SetPoint("LEFT", ed, "LEFT", 4, 0)
  mobLabel:SetText("Mob")
  bar.fpnNameBox = makeEditBox(ed, 150, false, ns.KILL_MAX_NAME, true)
  bar.fpnNameBox:SetPoint("LEFT", mobLabel, "RIGHT", 4, 0)
  local goalLabel = ed:CreateFontString(nil, "OVERLAY")
  fontObject(goalLabel, "GameFontNormalSmall")
  goalLabel:SetPoint("LEFT", bar.fpnNameBox, "RIGHT", 6, 0)
  goalLabel:SetText("Goal")
  bar.fpnGoalBox = makeEditBox(ed, 48, true, 6)
  bar.fpnGoalBox:SetPoint("LEFT", goalLabel, "RIGHT", 4, 0)
  local fromT = makeButton(ed, 72, "From target", function()
    local name, err = targetName()
    if not name then say(err); return end
    hideSuggest("from_target")
    K.suggestQuery = ns.killKey(name) or ""
    bar.fpnNameBox:SetText(name)
  end, "Fill in your current target's name")
  fromT:SetPoint("LEFT", bar.fpnGoalBox, "RIGHT", 6, 0)
  bar.fpnFromTarget = fromT
  local save = makeButton(ed, 40, "Add", function() editorSave() end)
  save:SetPoint("LEFT", fromT, "RIGHT", 4, 0)
  bar.fpnSave = save
  local cancel = makeButton(ed, 46, "Cancel", function() editorClose() end)
  bar.fpnCancel = cancel
  cancel:SetPoint("LEFT", save, "RIGHT", 4, 0)
  buildSuggest(ed, bar.fpnNameBox)
  ed:Hide()
  bar.fpnEditor = ed
  return bar
end

-- Called by Core's layout with the y offset below the tabs. Returns the
-- height the bar takes (including the 4 px gap), 0 when there is no bar.
function ns.Kill_Layout(top)
  local bar, win = K.bar, cb.getWin and cb.getWin()
  if not bar or not win then return 0 end
  local k = kills()
  if not k then bar:Hide(); return 0 end
  local winW = tonumber(cb.safe and cb.safe(win:GetWidth()) or 560) or 560
  local barW = winW - 20
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -top)
  bar:SetPoint("TOPRIGHT", win, "TOPRIGHT", -10, -top)
  -- 0.3.9: wrap the kill / gold header buttons when they don't fit on one row.
  local hdrH = HEADER_H
  if ns.Layout_TrackerHeader then
    local goldOn = ns.Gold_IsOn and ns.Gold_IsOn() or false
    local goldHasLast = false
    if ns.Gold_HasLast then
      goldHasLast = ns.Gold_HasLast() and true or false
    end
    local hdr = ns.Layout_TrackerHeader(barW, {
      killOn = k.on, miniOn = k.mini and k.mini.shown, goldOn = goldOn, goldHasLast = goldHasLast or goldOn,
    })
    local map = {
      killMaster = bar.fpnMaster, killLabel = bar.fpnLabel, killAdd = bar.fpnAdd,
      killMini = bar.fpnMini, goldBtn = nil,
    }
    if ns.Gold_HeaderButtons then
      local gb = ns.Gold_HeaderButtons()
      if gb then
        map.goldBtn, map.goldReset, map.goldEnd = gb.btn, gb.resetBtn, gb.endBtn
      end
    end
    for i = 1, #hdr.buttons do
      local b = hdr.buttons[i]
      local f = map[b.id]
      if f and f.ClearAllPoints then
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", bar, "TOPLEFT", b.x, -b.y)
        if f.SetWidth and b.w then f:SetWidth(b.w) end
        f:Show()
      end
    end
    hdrH = hdr.height or HEADER_H
  end
  local y = -hdrH
  local goldInset = 4
  if ns.Layout_HeaderRightInset then
    local mapVis = ns.Map_IsVisible and ns.Map_IsVisible() or false
    goldInset = ns.Layout_HeaderRightInset(winW, {
      mapVisible = mapVis,
      calcOpen = ns.Calc_IsOpen and ns.Calc_IsOpen() or false,
      questsShown = ns.Quests_IsShown and ns.Quests_IsShown() or false,
    }) or 4
  end
  if ns.Gold_BarRow then y = ns.Gold_BarRow(bar, y, goldInset) end
  local n = k.on and #k.rows or 0
  local nameW = math.floor(barW - 30 - 6 - 70 - 92 - 40 - 16 - 3 * 3 - 6 - 8 - 40)
  if nameW > 170 then nameW = 170 end
  if nameW < 50 then nameW = 50 end
  for i = 1, n do
    local r, row = rowUI(i), k.rows[i]
    r.fpnId = row.id
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, y)
    r:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -4, y)
    r.fpnName:SetWidth(nameW)
    r.fpnName:SetText(row.name)
    r.fpnCount:ClearAllPoints()
    r.fpnCount:SetPoint("LEFT", r.fpnName, "RIGHT", 4, 0)
    r.fpnCount.fpnLabel:SetText(countText(row))
    local bw = math.floor(barW - 8 - 30 - 6 - nameW - 4 - 70 - 6 - 92 - 3 - 40 - 3 - 16 - 6)
    if bw < 10 then bw = 10 end
    r.fpnBar:ClearAllPoints()
    r.fpnBar:SetPoint("LEFT", r.fpnCount, "RIGHT", 6, 0)
    r.fpnBar:SetWidth(bw)
    r.fpnBar.fpnW = bw
    setProgress(r.fpnBar, ns.killProgress(row))
    setSwitch(r.fpnSwitch, row.on)
    if row.on then r.fpnName:SetTextColor(1, 1, 1) else r.fpnName:SetTextColor(0.55, 0.55, 0.55) end
    r:Show()
    y = y - ROW_H
  end
  for i = n + 1, #K.rowsUI do K.rowsUI[i]:Hide() end
  setSwitch(bar.fpnMaster, k.on)
  setSwitch(bar.fpnMini, k.mini.shown, "Floating counter: On", "Floating counter: Off")
  if k.on then bar.fpnAdd:Show(); bar.fpnMini:Show() else bar.fpnAdd:Hide(); bar.fpnMini:Hide() end
  if k.on and K.editMode then
    local boxW = math.floor(barW - 292)
    if boxW > 170 then boxW = 170 end
    if boxW < 60 then boxW = 60 end
    if K.nameBoxW ~= boxW then K.nameBoxW = boxW; bar.fpnNameBox:SetWidth(boxW) end
    bar.fpnEditor:ClearAllPoints()
    bar.fpnEditor:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, y)
    bar.fpnEditor:SetPoint("TOPRIGHT", bar, "TOPRIGHT", 0, y)
    bar.fpnEditor:Show()
    y = y - EDITOR_H
  else
    bar.fpnEditor:Hide()
  end
  local h = -y + 2
  if K.barH ~= h then K.barH = h; bar:SetHeight(h) end
  bar:Show()
  return h + 4
end

refreshAll = function()
  local k = kills()
  if not k then return end
  syncEvents()
  local rows = k.on and #k.rows or 0
  local shape = rows .. ":" .. tostring(k.on) .. ":" .. tostring(K.editMode)
    .. ":" .. tostring(ns.Gold_RowShown and ns.Gold_RowShown())
  if K.bar then
    if K.barShape ~= shape and cb.layout then
      K.barShape = shape
      cb.layout() -- height changed: Core re-runs its layout, which calls Kill_Layout
    elseif K.lastTop then
      ns.Kill_Layout(K.lastTop)
    end
  end
  refreshMini()
end
ns.Kill_Refresh = function() refreshAll() end

-- ---------------------------------------------------------------- slash
function ns.Kill_Slash(rest)
  local k = kills()
  if not k then say("The kill tracker is not ready yet."); return end
  rest = type(rest) == "string" and rest or ""
  local sub, arg = rest:match("^(%S*)%s*(.-)%s*$")
  sub = (sub or ""):lower()
  if sub == "on" or sub == "off" then
    k.on = (sub == "on")
    say("Kill tracker " .. sub .. ".")
  elseif sub == "mini" or sub == "counter" then
    if arg == "on" then k.mini.shown = true elseif arg == "off" then k.mini.shown = false else k.mini.shown = not k.mini.shown end
    say("Floating counter " .. (k.mini.shown and "shown" or "hidden") .. ".")
  elseif sub == "add" then
    local name = arg
    if name == "" then
      local tn, err = targetName()
      if not tn then say(err); return end
      name = tn
    end
    local goal = name:match("%s(%d+)$")
    if goal then name = name:gsub("%s%d+$", "") end
    local row, err = ns.killAddRow(k, name, goal)
    if not row then say(err); return end
    say("Tracking " .. row.name .. " (goal " .. row.goal .. ").")
  elseif sub == "resetpos" then
    k.mini.point, k.mini.relPoint, k.mini.x, k.mini.y = nil, nil, nil, nil
    placeMini()
    say("Floating counter moved back to its starting spot.")
  elseif sub == "list" or sub == "" then
    say("Kill tracker is " .. (k.on and "on" or "off") .. ", floating counter " .. (k.mini.shown and "shown" or "hidden") .. ".")
    if #k.rows == 0 then say("No mobs are tracked. /pnotes kills add [name] [goal], or + Add mob in the notes window.") end
    for i = 1, #k.rows do
      local r = k.rows[i]
      say(string.format("%s: %s%s", r.name, countText(r), r.on and "" or " (off)"))
    end
  else
    say("/pnotes kills [list] | on | off | mini [on|off] | add [name] [goal] | resetpos")
  end
  refreshAll()
end

function ns.KillLog_Slash(rest)
  local l = logDB()
  if not l then say("The kill log is not ready yet."); return end
  local arg = (type(rest) == "string" and rest:match("^(%S*)") or ""):lower()
  if arg == "on" then
    l.on = true
    klog("logOn", "v=" .. tostring(ns.VERSION))
    sessionEnv()
    say("Kill log on (" .. (tonumber(l.max) or KILLLOG_MAX) .. " entries kept; written on /reload).")
  elseif arg == "off" then
    klog("logOff", "")
    l.on = false
    say("Kill log off.")
  elseif arg == "clear" then
    l.log, l.seq = {}, 0
    K.logLast = nil
    klog("logClear", "v=" .. tostring(ns.VERSION))
    sessionEnv()
    say("Kill log cleared.")
  else
    say("Kill log is " .. (l.on and "on" or "off") .. ", " .. tostring(l.seq) .. (l.seq == 1 and " entry so far." or " entries so far.") .. " /pnotes killlog on|off|clear")
  end
end

-- ---------------------------------------------------------------- init
-- Core calls this from ADDON_LOADED after ForeverPriceNotesDB is ready.
function ns.Kill_Init(callbacks)
  cb = callbacks or {}
  local db = getDB()
  if type(db) ~= "table" then return end
  ns.normalizeKills(db)
  logDB()
  buildMini()
  eventFrame = CreateFrame("Frame")
  eventFrame:SetScript("OnEvent", onEvent)
  syncEvents()
  local acc = 0
  eventFrame:SetScript("OnUpdate", function(_, elapsed)
    acc = acc + (tonumber(elapsed) or 0)
    if acc < POLL_EVERY then return end
    acc = 0
    if active() then pollUnits() end
  end)
  sessionEnv()
  if ns.Gold_Init then
    local okG, errG = pcall(ns.Gold_Init, {
      getDB = cb.getDB, say = cb.say, fontObject = cb.fontObject,
      makeButton = makeButton, setSwitch = setSwitch,
    })
    if not okG then say("Gold tracker failed to start: " .. tostring(errG)) end
  end
  refreshMini()
end

-- Core calls this from buildWindow.
function ns.Kill_BuildBar(win)
  buildBar(win)
end

-- Core passes the top offset each layout so refreshes can re-place rows.
function ns.Kill_SetTop(top)
  K.lastTop = top
end

-- test access
ns._Kill = K
ns._KillEvent = function(event, ...) onEvent(eventFrame, event, ...) end
ns._KillPoll = function() pollUnits() end
local _ = addonName
