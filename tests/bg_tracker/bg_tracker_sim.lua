-- Notes 0.18.0 BG Tracker check. Usage: lua5.1 bg_tracker_sim.lua --addon <ForeverPriceNotes dir>
-- Loads the real BGTrackerLogic.lua and BGTracker.lua into a stubbed client and
-- drives BG visits, match ends, Rank Point changes, reloads, day resets, secrets,
-- toggles and the diagnostic log. Prints FAIL lines; exit 1 on any failure.
local ADDON
for i = 1, #arg do if arg[i] == "--addon" then ADDON = arg[i + 1] end end
ADDON = ADDON or "ForeverPriceNotes"

local fails, passes = 0, 0
local function ok(kind, cond, msg)
  if cond then passes = passes + 1 else fails = fails + 1; print("FAIL [" .. kind .. "] " .. msg) end
end

-- ---------------------------------------------------------------- secret values
local secrets = setmetatable({}, { __mode = "k" })
local function secret(v) local t = {}; secrets[t] = v; return t end
_G.issecretvalue = function(v) return secrets[v] == true or (type(v) == "table" and secrets[v] ~= nil) end

-- ---------------------------------------------------------------- client model
local W = {
  map = 0, name = "Stormwind City", itype = "none", isBG = false, ui = 1453,
  winner = 255, myFaction = 0, complete = false,
  level = 8, earned = 100, combat = false,
  serverNow = 1000000, resetIn = 50000,
}
local LEVEL_COST = { 750, 900, 1050, 1200, 1350, 1500, 1650, 1800, 1950, 2100, 2350, 2500, 2650, 3000 }
_G.GetInstanceInfo = function() return W.name, W.itype, 0, "", 0, 0, false, W.map, 0, nil end
_G.GetBattlefieldArenaFaction = function() return W.myFaction end
_G.C_PvP = {
  IsBattleground = function() return W.isBG end,
  IsMatchComplete = function() return W.complete end,
  GetActiveMatchWinner = function() return W.winner end,
}
_G.C_Map = { GetBestMapForUnit = function() return W.ui end }
_G.C_MajorFactions = {
  GetMajorFactionProgressionInfo = function(id)
    if id ~= 2800 then return nil end
    return { renownLevel = W.level, renownReputationEarned = W.earned, renownLevelThreshold = 2500 }
  end,
  GetTotalReputationForRenownLevel = function(id, level)
    local t = 0
    for i = 1, level do t = t + (LEVEL_COST[i] or 0) end
    return t
  end,
}
_G.C_DateAndTime = { GetSecondsUntilDailyReset = function() return W.resetIn end }
_G.GetServerTime = function() return W.serverNow end
-- characters (per-character state, keyed by GUID)
W.guid = "Player-1-MAIN"
_G.UnitGUID = function() return W.guid end
_G.UnitName = function() return W.charName or "Gabriel", "Arch" end
_G.GetRealmName = function() return "Arch" end
-- timers: queued, run by advance()
local timers = {}
W.deferTimers = false
_G.C_Timer = { After = function(sec, fn)
  if not W.deferTimers and (sec or 0) <= 2 then fn(); return end
  timers[#timers + 1] = { at = W.serverNow + (sec or 0), fn = fn }
end }
local function runTimers(untilT)
  local ran = true
  while ran do
    ran = false
    for i, tm in ipairs(timers) do
      if tm.at <= untilT then table.remove(timers, i); tm.fn(); ran = true; break end
    end
  end
end
local function advance(sec)
  W.serverNow = W.serverNow + sec
  W.resetIn = math.max(0, W.resetIn - sec) -- the reset countdown runs down with time
  runTimers(W.serverNow)
end
local function settle() advance(2) end
_G.InCombatLockdown = function() return W.combat end
local function seasonTotal() local t = 0; for i = 1, W.level do t = t + LEVEL_COST[i] end; return t + W.earned end

local function outside()
  W.map, W.name, W.itype, W.isBG, W.ui = 0, "Stormwind City", "none", false, 1453
  W.complete, W.winner = false, 255
end
local BGS = {
  wsg = { map = 489, name = "Warsong Gulch", ui = 1460 },
  ab = { map = 529, name = "Arathi Basin", ui = 1461 },
  ds = { map = 2997, name = "Darkspear Islands", ui = 2524 },
  av = { map = 30, name = "Alterac Valley", ui = 1459 },
}
local function inside(k)
  local b = BGS[k]
  W.map, W.name, W.itype, W.isBG, W.ui = b.map, b.name, "pvp", true, b.ui
  W.complete, W.winner = false, 255
end

-- ---------------------------------------------------------------- frame stubs
local frames = {}
local function mkRegion(kind)
  local r = { kind = kind, shown = true, text = nil }
  function r:Show() self.shown = true end
  function r:Hide() self.shown = false end
  function r:IsShown() return self.shown end
  function r:SetText(t) self.text = t end
  function r:GetText() return self.text end
  function r:GetStringWidth() return #(tostring(self.text or "")) * 6 end
  function r:SetPoint(...) self.point = { ... } end
  function r:SetAllPoints() end
  function r:ClearAllPoints() end
  function r:SetHeight(h) self.h = h end
  function r:SetWidth(w) self.w = w end
  function r:SetColorTexture(...) self.color = { ... } end
  function r:SetTexture() end
  function r:SetFontObject() end
  function r:SetShadowColor() self.shadow = true end
  function r:SetShadowOffset() self.shadow = true end
  function r:SetTextColor(...) self.textColor = { ... } end
  function r:SetJustifyH() end
  return r
end
local function mkFrame(kind, name)
  local f = mkRegion(kind or "Frame")
  f.name, f.events, f.scripts, f.textures, f.strings = name, {}, {}, {}, {}
  f.mouse = true
  function f:RegisterEvent(e) self.events[e] = true end
  function f:UnregisterEvent(e) self.events[e] = nil end
  function f:UnregisterAllEvents() self.events = {} end
  function f:IsEventRegistered(e) return self.events[e] == true end
  function f:SetScript(s, fn) self.scripts[s] = fn end
  function f:GetScript(s) return self.scripts[s] end
  function f:HookScript(s, fn) end
  function f:CreateTexture() local t = mkRegion("Texture"); self.textures[#self.textures + 1] = t; return t end
  function f:CreateFontString() local t = mkRegion("FontString"); self.strings[#self.strings + 1] = t; return t end
  function f:SetFrameStrata() end
  function f:SetClampedToScreen(v) self.clamped = v end
  function f:SetMovable(v) self.movable = v end
  function f:RegisterForDrag(...) self.drag = { ... } end
  function f:EnableMouse(v) self.mouse = v and true or false end
  function f:IsMouseEnabled() return self.mouse end
  function f:StartMoving() self.moving = true; self.userPlaced = true end
  function f:SetUserPlaced(v) self.userPlaced = v end
  function f:IsUserPlaced() return self.userPlaced end
  function f:StopMovingOrSizing() self.moving = false end
  function f:SetSize(w, h) self.w, self.h = w, h end
  function f:GetPoint() return self.savedPoint or "RIGHT", UIParent, "RIGHT", -40, 60 end
  function f:EnableKeyboard() self.keyboard = true end
  frames[#frames + 1] = f
  if name then _G[name] = f end
  return f
end
_G.CreateFrame = function(kind, name) return mkFrame(kind, name) end
_G.UIParent = mkFrame("Frame", "UIParent")
_G.GameFontNormal = {}
_G.GameFontHighlight = {}

-- ---------------------------------------------------------------- load addon files
local DB = {}
_G.ForeverPriceNotesDB = DB
local ns = {}
local printed = {}
local function load(file)
  local chunk = assert(loadfile(ADDON .. "/" .. file))
  chunk("ForeverPriceNotes", ns)
end
local function boot()
  frames = {}
  load("BGTrackerLogic.lua")
  load("BGTracker.lua")
  ns.BGTracker_Init({ getDB = function() return DB end, say = function(m) printed[#printed + 1] = m end })
end
local function fire(event, ...)
  for _, f in ipairs(frames) do
    if f.events[event] and f.scripts.OnEvent then f.scripts.OnEvent(f, event, ...) end
  end
end
local function tracker()
  return _G.ForeverPriceNotesBGTracker
end
local function texts()
  local f = tracker()
  local out = {}
  if not f then return out end
  for _, s in ipairs(f.strings) do if s.shown then out[#out + 1] = tostring(s.text) end end
  return out
end
local function hasLine(t)
  for _, s in ipairs(texts()) do if s == t then return true end end
  return false
end
local function lines()
  return table.concat(texts(), " | ")
end
local function slash(s) ns.BGTracker_Slash(s) end
local function me()
  local ch = DB.bgTracker.chars
  local c = (type(ch) == "table" and ch[W.guid]) or DB.bgTracker
  if type(c.rows) ~= "table" then c.rows = {} end
  return c
end
local function registeredCount()
  local n = 0
  for _, f in ipairs(frames) do for _ in pairs(f.events) do n = n + 1 end end
  return n
end

local function visit(k, win, rpGain, leaveAfter)
  inside(k)
  fire("PLAYER_ENTERING_WORLD")
  fire("PLAYER_JOINED_PVP_MATCH")
  W.complete = true
  W.winner = win and W.myFaction or ((W.myFaction + 1) % 2)
  fire("PVP_MATCH_COMPLETE", W.winner, 600)
  if rpGain and rpGain > 0 then
    W.earned = W.earned + rpGain
    fire("UPDATE_FACTION")
  end
  if leaveAfter ~= false then outside(); fire("PLAYER_ENTERING_WORLD") end
end

-- ---------------------------------------------------------------- scenarios
outside()
boot()
ok("show", tracker() ~= nil and tracker():IsShown(), "tracker not shown by default: " .. lines())
ok("rows", hasLine("BG Tracker") and hasLine("WSG: 0, 0 Rank") and hasLine("AB: 0, 0 Rank") and hasLine("DS: 0, 0 Rank") and hasLine("Total: 0, 0 Rank"),
  "default rows wrong: " .. lines())
ok("style", tracker() and tracker().clamped == true and tracker().movable == true, "tracker not movable/clamped")
-- frameless: every texture hidden until hover
local function dividerTex()
  -- the thin divider above Total is always drawn; it is not a background
  for _, t in ipairs(tracker().textures) do if t.h == 1 and t.color and t.color[4] == 0.35 and t.color[1] == 1 then return t end end
end
local function visibleTextures()
  local n = 0
  for _, t in ipairs(tracker().textures) do if t.shown and t ~= dividerTex() then n = n + 1 end end
  return n
end
ok("style", visibleTextures() == 0, "background/border visible without hover: " .. visibleTextures())
tracker().scripts.OnEnter(tracker())
ok("style", visibleTextures() > 0, "no hover highlight on OnEnter")
tracker().scripts.OnLeave(tracker())
ok("style", visibleTextures() == 0, "hover highlight stays after OnLeave")
local shadowed = true
for _, s in ipairs(tracker().strings) do if not s.shadow then shadowed = false end end
ok("style", shadowed, "text without drop shadow")

-- WSG win +150
visit("wsg", true, 150)
ok("wins", hasLine("WSG: 1, 150 Rank"), "WSG win not counted: " .. lines())
-- AB loss +35
visit("ab", false, 35)
ok("wins", hasLine("AB: 0, 35 Rank"), "AB loss RP not counted: " .. lines())
-- DS two wins
visit("ds", true, 150)
visit("ds", true, 150)
ok("wins", hasLine("DS: 2, 300 Rank"), "DS wins not counted: " .. lines())
ok("total", hasLine("Total: 3, 485 Rank"), "total wrong: " .. lines())

-- AV never shown or counted
inside("av"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
ok("av", not lines():find("AV") and not lines():find("Alterac") and hasLine("Total: 3, 485 Rank"), "AV appeared: " .. lines())
-- Tim (Dec 19, 2026): Rank Points that arrive while in AV within 15 minutes of a
-- WSG/AB/DS match are that match's delayed points and credit it; AV gets no row.
-- (R2 minor 1: only before AV's own PVP_MATCH_COMPLETE, so the 50 arrive while AV runs.)
-- (R3 minor 1: checked inside that same AV visit, before leaving it.)
W.earned = W.earned + 50; fire("UPDATE_FACTION"); settle()
ok("av", hasLine("DS: 2, 350 Rank") and hasLine("Total: 3, 535 Rank") and not lines():find("AV"), "delayed RP arriving in AV not credited to DS: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")
ok("av", not lines():find("AV") and not lines():find("Alterac"), "AV appeared: " .. lines())

-- reload inside a finished WSG: repeated PVP_MATCH_COMPLETE must not double count
inside("wsg"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 500)
ok("wins", hasLine("WSG: 2, 150 Rank"), "second WSG win not counted: " .. lines())
boot() -- /reload: new frames, same DB
fire("PLAYER_ENTERING_WORLD")
fire("PVP_MATCH_COMPLETE", W.winner, 500)
fire("PLAYER_JOINED_PVP_MATCH")
fire("PVP_MATCH_COMPLETE", W.winner, 500)
ok("dedupe", hasLine("WSG: 2, 150 Rank"), "reload double-counted a win: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- RP credited after leaving the BG goes to the BG just left
visit("ab", true, 0, true)
W.earned = W.earned + 150
fire("UPDATE_FACTION")
ok("rp", hasLine("AB: 1, 185 Rank"), "late AB RP not credited: " .. lines())

-- RP outside any BG long after: not attributed
me().leftAt = (me().leftAt or 0) - 3600
W.earned = W.earned + 20
fire("UPDATE_FACTION")
ok("rp", hasLine("AB: 1, 185 Rank") and hasLine("Total: 5, 685 Rank"), "late non-BG RP misattributed: " .. lines())

-- rank up: season total uses points before the rank
visit("ds", false, 0, false)
local beforeTotal = seasonTotal()
local need = LEVEL_COST[W.level + 1] - W.earned + 10
W.level = W.level + 1; W.earned = 10
local gained = seasonTotal() - beforeTotal
fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED", 2800, W.level, W.level - 1)
ok("rp", gained == need and hasLine("DS: 2, " .. (350 + gained) .. " Rank"), "rank-up RP not credited across the rank boundary (gained " .. gained .. "): " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- another battleground (Battle for Gilneas, map 3005) is never counted and never gets a row
advance(16 * 60) -- past the 15-minute window of the previous DS
local beforeGilneas = lines()
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "Battle for Gilneas", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 700)
W.earned = W.earned + 150; fire("UPDATE_FACTION")
ok("other", not lines():find("Gilneas") and not lines():find("3005") and lines() == beforeGilneas, "other BG (Battle for Gilneas) was counted or shown: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- secrets: secret winner, secret faction, secret RP never error or count
inside("wsg"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
local before = lines()
W.complete = true
local okS, err = pcall(fire, "PVP_MATCH_COMPLETE", secret(0), secret(5))
_G.C_PvP.GetActiveMatchWinner = function() return secret(0) end
okS = okS and pcall(fire, "PVP_MATCH_COMPLETE")
ok("secret", okS, "secret match payload caused an error: " .. tostring(err))
_G.C_PvP.GetActiveMatchWinner = function() return W.winner end
local savedProg = _G.C_MajorFactions.GetMajorFactionProgressionInfo
_G.C_MajorFactions.GetMajorFactionProgressionInfo = function() return secret({}) end
okS = pcall(fire, "UPDATE_FACTION")
_G.C_MajorFactions.GetMajorFactionProgressionInfo = savedProg
ok("secret", okS, "secret progression info caused an error")
outside(); fire("PLAYER_ENTERING_WORLD")

-- lock: click-through; combat: click-through
slash("lock")
ok("lock", tracker().mouse == false and DB.bgTracker.locked == true, "locked tracker still takes the mouse")
slash("unlock")
ok("lock", tracker().mouse == true, "unlocked tracker not draggable")
W.combat = true; fire("PLAYER_REGEN_DISABLED")
ok("lock", tracker().mouse == false, "tracker not click-through in combat")
W.combat = false; fire("PLAYER_REGEN_ENABLED")
ok("lock", tracker().mouse == true, "tracker still click-through after combat")

-- position saved on drag stop
tracker().savedPoint = "CENTER"
tracker().GetPoint = function() return "CENTER", UIParent, "CENTER", 12, 34 end
tracker().scripts.OnDragStart(tracker())
tracker().scripts.OnDragStop(tracker())
local p = DB.bgTracker.pos
ok("pos", type(p) == "table" and p[1] == "CENTER" and p[3] == 12 and p[4] == 34, "position not saved")

-- toggle off: hidden and no events (lesson 82); on: registered and shown
slash("off")
ok("off", not tracker():IsShown(), "tracker still shown when off")
ok("off", registeredCount() == 0, "events still registered when off: " .. registeredCount())
local snap = lines()
inside("wsg"); W.complete = true; W.winner = 0
fire("PVP_MATCH_COMPLETE", 0, 1)
slash("on")
ok("on", tracker():IsShown(), "tracker not shown when turned on")
ok("on", registeredCount() > 0, "events not registered when turned on")
outside()


-- stale AV row saved by an older build is dropped and never shown
me().rows.av = { wins = 3, rp = 99 }
boot()
ok("av", not lines():find("AV") and not lines():find("Alterac") and me().rows.av == nil, "saved AV row kept: " .. lines())

-- Rank Points going down (season change) never subtracts or adds
local beforeDown = lines()
visit("wsg", false, 0, false)
W.earned = math.max(0, W.earned - 40)
fire("UPDATE_FACTION")
outside(); fire("PLAYER_ENTERING_WORLD")
ok("rp", lines() == beforeDown, "a Rank Point drop changed the rows: " .. beforeDown .. " -> " .. lines())

-- BG with an unreadable name: still never counted or shown
advance(16 * 60)
local beforeUnnamed = lines()
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 700)
W.earned = W.earned + 35; fire("UPDATE_FACTION")
ok("other", not lines():find("Other BG") and not lines():find("3005") and lines() == beforeUnnamed, "unnamed other BG was counted or shown: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- unreadable (secret) result is not final: the next readable event counts the win once
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
local abBefore = me().rows.ab and me().rows.ab.wins or 0
_G.C_PvP.GetActiveMatchWinner = function() return secret(0) end
fire("PVP_MATCH_COMPLETE", secret(0), 500)
_G.C_PvP.GetActiveMatchWinner = function() return W.winner end
fire("PVP_MATCH_COMPLETE", W.winner, 500)
fire("PVP_MATCH_COMPLETE", W.winner, 500)
local abAfter = me().rows.ab and me().rows.ab.wins or 0
ok("secret", abAfter == abBefore + 1, "unreadable result blocked or doubled the win: " .. abBefore .. " -> " .. abAfter)
outside(); fire("PLAYER_ENTERING_WORLD")

-- toggling on refreshes right away
-- reset clears today
slash("reset")
ok("reset", hasLine("WSG: 0, 0 Rank") and hasLine("Total: 0, 0 Rank"), "reset did not clear: " .. lines())

-- daily reset rollover across reload
visit("wsg", true, 150)
ok("day", hasLine("WSG: 1, 150 Rank"), "pre-reset WSG: " .. lines())
W.serverNow = W.serverNow + W.resetIn + 10
W.resetIn = 80000
boot()
ok("day", hasLine("WSG: 0, 0 Rank"), "new day did not reset after reload: " .. lines())
-- same day reload keeps counts
visit("ab", true, 150)
boot()
ok("day", hasLine("AB: 1, 150 Rank"), "same-day reload lost counts: " .. lines())

-- diagnostic log
ns.BGLog_Slash("on")
ok("log", DB.bglog and DB.bglog.on == true, "bglog not on")
visit("ds", true, 150)
fire("UPDATE_BATTLEFIELD_SCORE")
local joined = table.concat(DB.bglog.log, "\n")
ok("log", joined:find("PVP_MATCH_COMPLETE", 1, true) and joined:find("rpTotal=", 1, true) and joined:find("Darkspear Islands", 1, true),
  "bglog missing events: " .. joined:sub(1, 300))
local n = #DB.bglog.log
for i = 1, 400 do fire("PLAYER_LEAVING_WORLD") end
ok("log", #DB.bglog.log <= 300, "bglog not capped: " .. #DB.bglog.log)
ns.BGLog_Slash("clear")
ok("log", #DB.bglog.log == 0, "bglog clear failed")
ns.BGLog_Slash("off")

-- static: slash wiring, settings, TOC
local function read(p) local h = io.open(p); if not h then return "" end local s = h:read("*a"); h:close(); return s end
local core = read(ADDON .. "/Core.lua")
local toc = read(ADDON .. "/ForeverPriceNotes.toc")
local set = read(ADDON .. "/SettingsLogic.lua")
ok("wire", core:find('cmd == "bgtracker"', 1, true) and core:find('cmd == "bglog"', 1, true) and core:find("ns.BGTracker_Init", 1, true), "Core.lua slash/init wiring missing")
ok("wire", toc:find("BGTrackerLogic.lua", 1, true) and toc:find("BGTracker.lua", 1, true), "TOC missing BG tracker files")
ok("wire", set:find('id = "pn_bgtracker"', 1, true) and set:find('id = "pn_bgtracker_lock"', 1, true), "Settings entries missing")
ok("wire", toc:find("## Version: 0.18.0", 1, true) ~= nil, "TOC version is not 0.18.0")
local lg = read(ADDON .. "/BGTrackerLogic.lua")
ok("secret", lg:find("function B.Plain(v)\n  if B.IsSecret(v) then return nil end", 1, true) ~= nil, "B.Plain does not drop secret values")
ok("secret", lg:find('if type(info) ~= "table" or B.IsSecret(info) then return nil end', 1, true) ~= nil, "SeasonTotal does not drop a secret table")

local src = read(ADDON .. "/BGTracker.lua")
ok("focus", not src:find("SetFocus", 1, true) and not src:find("EditBox", 1, true), "tracker touches keyboard focus")


-- ================================================================ review fixes (Claude, PR #6)
local function fresh(guid)
  for k in pairs(DB) do DB[k] = nil end
  W.guid = guid or "Player-1-MAIN"
  W.level, W.earned = 8, 100
  W.deferTimers = false
  timers = {}
  outside()
  printed = {}
  boot()
end
local function gain(n) W.earned = W.earned + n end

-- Must-fix 1 / scenario B: another character's Rank Points are never added.
fresh()
visit("wsg", true, 150)
ok("chars", hasLine("WSG: 1, 150 Rank"), "main WSG: " .. lines())
outside()
W.guid = "Player-1-ALT"
gain(17550)
boot() -- alt logs in within 15 minutes
ok("chars", hasLine("WSG: 0, 0 Rank") and hasLine("Total: 0, 0 Rank"), "alt got the main's Rank Points: " .. lines())
visit("ab", true, 35)
ok("chars", hasLine("AB: 1, 35 Rank") and hasLine("WSG: 0, 0 Rank"), "alt rows wrong: " .. lines())
W.guid = "Player-1-MAIN"
boot()
ok("chars", hasLine("WSG: 1, 150 Rank") and hasLine("AB: 0, 0 Rank"), "main rows lost after alt: " .. lines())
-- scenario B variant: main logged out inside WSG
fresh()
inside("wsg"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 500)
gain(150); fire("UPDATE_FACTION")
W.guid = "Player-1-ALT"
gain(9000)
outside()
boot()
ok("chars", hasLine("WSG: 0, 0 Rank") and hasLine("Total: 0, 0 Rank"), "alt credited after main logged out in BG: " .. lines())

-- Must-fix 2 / scenarios A and A2: late RP belongs to the BG it came from.
fresh()
inside("wsg"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 500)
inside("ab"); gain(150) -- WSG points arrive while loading into AB
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
ok("credit_order", hasLine("WSG: 1, 150 Rank") and hasLine("AB: 0, 0 Rank"), "late WSG RP went to AB: " .. lines())
fresh()
inside("wsg"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 500)
inside("av"); gain(150)
fire("PLAYER_ENTERING_WORLD")
ok("credit_order", hasLine("WSG: 1, 150 Rank") and not lines():find("AV"), "late WSG RP lost on entering AV: " .. lines())

-- Must-fix 3 / scenario C: stale baseline after the tracker was off, or a long logout.
fresh()
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
slash("off")
outside(); gain(1000)
advance(3600)
slash("on")
ok("stale", hasLine("AB: 0, 0 Rank") and hasLine("Total: 0, 0 Rank"), "RP earned while off credited: " .. lines())
visit("ab", false, 35)
ok("stale", hasLine("AB: 0, 35 Rank"), "tracking broken after turning back on: " .. lines())
fresh()
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
outside(); gain(3000) -- logged out, RP earned elsewhere much later, login outside
advance(4 * 3600)
boot()
ok("stale", hasLine("AB: 0, 0 Rank"), "stale baseline credited after long logout: " .. lines())
-- logged out inside AB, login outside much later: stale baseline not credited
fresh()
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
outside(); gain(1000)
advance(4 * 3600)
boot()
ok("stale", hasLine("AB: 0, 0 Rank"), "stale baseline credited after logout inside a BG: " .. lines())
-- tracker off inside AB, back on 5 minutes later outside: nothing earned while off is credited
fresh()
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
slash("off")
outside(); gain(300)
advance(300)
slash("on")
ok("stale", hasLine("AB: 0, 0 Rank"), "RP earned while off credited after a short off: " .. lines())
-- a short logout still credits late RP to the BG just left
fresh()
visit("ab", true, 0, true)
gain(150)
advance(120)
boot()
ok("stale", hasLine("AB: 1, 150 Rank"), "fresh late RP lost across a short logout: " .. lines())

-- Minor 1 / scenario D: one oversized read at a rank-up is not credited.
fresh()
inside("ds"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.deferTimers = true
local trueLevel, trueEarned = W.level, W.earned
W.level = W.level + 1 -- glitch: new rank with the old points inside it
fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED", 2800, W.level, W.level - 1)
advance(1)
W.level, W.earned = trueLevel, trueEarned + 150 -- true value
fire("UPDATE_FACTION")
advance(5)
W.deferTimers = false
ok("jump", hasLine("DS: 0, 150 Rank"), "rank-up glitch read credited: " .. lines())

-- Minor 3: reload where PLAYER_JOINED_PVP_MATCH repeats and IsMatchComplete reads nil.
fresh()
inside("wsg"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 500)
ok("dedupe", hasLine("WSG: 1, 0 Rank"), "WSG win before reload: " .. lines())
boot()
local savedComplete = _G.C_PvP.IsMatchComplete
_G.C_PvP.IsMatchComplete = function() return nil end
fire("PLAYER_ENTERING_WORLD")
fire("PLAYER_JOINED_PVP_MATCH")
fire("PVP_MATCH_COMPLETE", W.winner, 500)
_G.C_PvP.IsMatchComplete = savedComplete
ok("dedupe", hasLine("WSG: 1, 0 Rank"), "reload with joined + nil IsMatchComplete double-counted: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- Minor 4: relog onto the scoreboard of a finished match, no PVP_MATCH_COMPLETE.
fresh()
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
boot() -- reconnect into the finished match
fire("PLAYER_ENTERING_WORLD")
ok("relog", hasLine("AB: 1, 0 Rank"), "relog into finished match lost the win: " .. lines())
fire("PVP_MATCH_COMPLETE", W.winner, 500)
ok("relog", hasLine("AB: 1, 0 Rank"), "late PVP_MATCH_COMPLETE after relog double-counted: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- Minor 5: resetpos, and reset says it clears today's counts.
fresh()
tracker().GetPoint = function() return "CENTER", UIParent, "CENTER", 12, 34 end
tracker().scripts.OnDragStart(tracker())
tracker().scripts.OnDragStop(tracker())
ok("pos", DB.bgTracker.pos ~= nil, "drag did not save position")
ok("pos", tracker().userPlaced == false, "frame left user-placed after drag (layout-local.txt)")
visit("wsg", true, 150)
slash("resetpos")
ok("resetpos", DB.bgTracker.pos == nil and tracker().point and tracker().point[1] == "RIGHT", "resetpos did not restore the default spot")
ok("resetpos", hasLine("WSG: 1, 150 Rank"), "resetpos cleared counts: " .. lines())
printed = {}
slash("help?")
ok("resetpos", table.concat(printed, " "):find("reset clears today's counts", 1, true) ~= nil, "usage line does not say reset clears today's counts")

-- Minor 6: score updates and outside reputation gains do not flood the log.
fresh()
ns.BGLog_Slash("on")
inside("wsg"); fire("PLAYER_ENTERING_WORLD")
local n0 = #DB.bglog.log
for i = 1, 50 do fire("UPDATE_BATTLEFIELD_SCORE") end
ok("log", #DB.bglog.log - n0 <= 1, "score updates flooded the log: " .. (#DB.bglog.log - n0))
outside(); fire("PLAYER_ENTERING_WORLD")
n0 = #DB.bglog.log
for i = 1, 50 do fire("UPDATE_FACTION") end
ok("log", #DB.bglog.log - n0 <= 1, "outside UPDATE_FACTION flooded the log: " .. (#DB.bglog.log - n0))
ns.BGLog_Slash("off")

-- Minor 7: dead code removed.
local lgSrc = read(ADDON .. "/BGTrackerLogic.lua")
local uiSrc = read(ADDON .. "/BGTracker.lua")
ok("dead", not lgSrc:find("ENTRY_GRACE", 1, true) and not uiSrc:find("enteredAt", 1, true), "dead ENTRY_GRACE / enteredAt still present")

-- Tim (Dec 19, 2026): only WSG, AB and DS. Other BG win + RP: no row, nothing counted.
fresh()
local beforeOther = lines()
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "Battle for Gilneas", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 700)
gain(150); fire("UPDATE_FACTION")
outside(); fire("PLAYER_ENTERING_WORLD")
ok("only3", lines() == beforeOther and not lines():find("Gilneas"), "other BG counted: " .. lines())
local nRows = 0
for _, x in ipairs(texts()) do if x:find(" Rank$") then nRows = nRows + 1 end end
ok("only3", nRows == 4, "expected exactly WSG, AB, DS and Total rows, got " .. nRows .. ": " .. lines())
-- only WSG, AB, DS rows exist in saved data
visit("wsg", true, 150)
local onlyKnown = true
for k in pairs(me().rows) do if k ~= "wsg" and k ~= "ab" and k ~= "ds" then onlyKnown = false end end
ok("only3", onlyKnown, "saved rows contain a key other than wsg/ab/ds")

-- Delayed RP from DS arriving after zoning into AV still credit DS; AV never counted.
fresh()
inside("ds"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 500)
inside("av")
fire("PLAYER_ENTERING_WORLD")
gain(150); fire("UPDATE_FACTION")
ok("av_late", hasLine("DS: 1, 150 Rank") and not lines():find("AV"), "DS RP arriving in AV lost or AV counted: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")
-- R3 minor 1: RP arriving after leaving AV, within 15 minutes of leaving WSG, is not credited to WSG.
fresh()
inside("wsg"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 500)
inside("av"); fire("PLAYER_ENTERING_WORLD")
outside(); fire("PLAYER_ENTERING_WORLD")
gain(150); fire("UPDATE_FACTION")
ok("av_late", hasLine("WSG: 1, 0 Rank"), "RP arriving after leaving AV credited to WSG: " .. lines())
-- Delayed RP into another untracked BG (Battle for Gilneas) credit the previous AB.
fresh()
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 500)
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "Battle for Gilneas", "pvp", true, 0
fire("PLAYER_ENTERING_WORLD")
gain(150); fire("UPDATE_FACTION")
ok("av_late", hasLine("AB: 1, 150 Rank") and not lines():find("Gilneas"), "AB RP arriving in another BG lost: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- Minor 2: missing Rank Point API says so once.
fresh()
local savedMF = _G.C_MajorFactions
_G.C_MajorFactions = nil
printed = {}
inside("wsg"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
fire("UPDATE_FACTION"); settle()
local warned = 0
for _, m in ipairs(printed) do if tostring(m):find("Rank Points could not be read", 1, true) then warned = warned + 1 end end
ok("rpapi", warned == 1, "missing Rank Point API warning count " .. warned)
_G.C_MajorFactions = savedMF
outside()

-- Nit 3: idle rollover at the daily reset without any event.
fresh()
visit("wsg", true, 150)
ok("day", hasLine("WSG: 1, 150 Rank"), "pre-reset: " .. lines())
W.deferTimers = true
boot()
advance(W.resetIn + 1)
W.resetIn = 80000
advance(10)
W.deferTimers = false
ok("day", hasLine("WSG: 0, 0 Rank"), "idle daily reset did not clear rows: " .. lines())


-- ================================================================ round 2 review fixes (Claude, PR #6 R2)
local function pendingTimers() return #timers end
local function charKeys()
  local out = {}
  for k in pairs(DB.bgTracker.chars or {}) do out[#out + 1] = k end
  table.sort(out)
  return table.concat(out, ",")
end

-- R2 must-fix 1 / scenario I: tracker off inside AB, on later outside, 400 points 5 hours later.
fresh()
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
slash("off")
outside()
advance(300)
slash("on")
advance(5 * 3600)
gain(400); fire("UPDATE_FACTION"); settle()
ok("off_inside", hasLine("AB: 0, 0 Rank") and hasLine("Total: 0, 0 Rank"), "points earned long after turning off inside a BG credited: " .. lines())
ok("off_inside", me().lastBG == nil and me().leftAt == nil, "turning off left lastBG/leftAt behind")
-- backstop: a saved lastBG without leftAt (for example from an older save) is never credited outside
fresh()
visit("wsg", true, 0, true)
me().lastBG, me().lastBGLabel, me().leftAt = "wsg", "WSG", nil
gain(100); fire("UPDATE_FACTION"); settle()
ok("off_inside", hasLine("WSG: 1, 0 Rank"), "lastBG without leftAt credited outside: " .. lines())

-- R2 must-fix 2 / scenario J: GUID not readable at ADDON_LOADED on a fresh login.
for k in pairs(DB) do DB[k] = nil end
W.level, W.earned = 8, 100
W.deferTimers = false; timers = {}
outside(); printed = {}
-- session 1: main plays a WSG (GUID record saved)
W.guid = "Player-1-MAIN"
boot()
visit("wsg", true, 150)
outside()
-- fresh login the next day-session: GUID missing at ADDON_LOADED, present from PLAYER_LOGIN on
W.guid = nil
boot()
fire("PLAYER_LOGIN")
W.guid = "Player-1-MAIN"
fire("PLAYER_ENTERING_WORLD")
ok("charkey", charKeys() == "Player-1-MAIN", "stray name-realm record created: " .. charKeys())
ok("charkey", hasLine("WSG: 1, 150 Rank"), "main rows missing after late GUID: " .. lines())
-- the deferred login read still applies the stale-baseline check: logged out inside WSG,
-- login outside 4 hours later with 1000 earned elsewhere
fresh()
inside("wsg"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 500)
outside(); gain(1000)
advance(4 * 3600)
W.guid = nil
boot()
fire("PLAYER_LOGIN")
W.guid = "Player-1-MAIN"
fire("PLAYER_ENTERING_WORLD")
ok("charkey", charKeys() == "Player-1-MAIN", "stray record after late GUID login: " .. charKeys())
ok("charkey", hasLine("WSG: 1, 0 Rank"), "stale baseline credited on late-GUID login: " .. lines())
-- a name-realm record saved by an older build is folded into the GUID record
fresh()
DB.bgTracker.chars["Gabriel-Arch"] = { day = DB.bgTracker.chars["Player-1-MAIN"] and DB.bgTracker.chars["Player-1-MAIN"].day, rows = { ab = { wins = 2, rp = 70 } } }
boot()
ok("charkey", charKeys() == "Player-1-MAIN" and hasLine("AB: 2, 70 Rank"), "name-realm record not folded in: " .. charKeys() .. " " .. lines())
-- a later session where the GUID is late again still finds the GUID record (remembered id)
W.guid = nil
boot()
ok("charkey", charKeys() == "Player-1-MAIN" and hasLine("AB: 2, 70 Rank"), "remembered GUID not reused: " .. charKeys() .. " " .. lines())
W.guid = "Player-1-MAIN"

-- R2 minor 1 / scenario E: Gilneas entered 10 minutes after a WSG gives 200 at its end.
fresh()
visit("wsg", true, 150)
advance(600)
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "Battle for Gilneas", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
advance(150) -- short match, ends within 15 minutes of the WSG but more than 2 minutes after entering
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 150)
gain(200); fire("UPDATE_FACTION"); settle()
ok("other_cutoff", hasLine("WSG: 1, 150 Rank"), "Gilneas RP credited to WSG: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")
-- Gilneas ends within 2 minutes of entering: its own reward still must not go to WSG.
fresh()
visit("wsg", true, 150)
advance(60)
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "Battle for Gilneas", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
advance(60)
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 60)
gain(200); fire("UPDATE_FACTION"); settle()
ok("other_cutoff", hasLine("WSG: 1, 150 Rank"), "Gilneas RP after its match end credited to WSG: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")
-- delayed WSG RP arriving in Gilneas within 2 minutes of entering, before Gilneas ends: credited
fresh()
visit("wsg", true, 0)
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "Battle for Gilneas", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD")
advance(60)
gain(150); fire("UPDATE_FACTION"); settle()
ok("other_cutoff", hasLine("WSG: 1, 150 Rank"), "delayed WSG RP in Gilneas within 2 minutes lost: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")
-- more than 2 minutes inside AV before AV ends: no longer credited to the previous DS
fresh()
visit("ds", true, 0)
inside("av"); fire("PLAYER_ENTERING_WORLD")
advance(150)
gain(150); fire("UPDATE_FACTION"); settle()
ok("other_cutoff", hasLine("DS: 1, 0 Rank"), "RP more than 2 minutes into AV credited to DS: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- R2 minor 2: the jump cap can be changed in the saved settings.
fresh()
DB.bgTracker.rpJumpCap = 100
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.deferTimers = true
gain(150); fire("UPDATE_FACTION"); advance(5)
W.deferTimers = false
ok("jumpcap", hasLine("AB: 0, 0 Rank"), "custom rpJumpCap not used: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- R2 minor 3: one brief low read is held; the next true read is credited normally.
fresh()
inside("ds"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.deferTimers = true
local keepLevel, keepEarned = W.level, W.earned
W.earned = W.earned - 50 -- glitch: brief low read
fire("UPDATE_FACTION"); advance(1)
W.earned = keepEarned + 150
fire("UPDATE_FACTION"); advance(5)
W.deferTimers = false
ok("lowread", hasLine("DS: 0, 150 Rank"), "brief low read lost the real gain: " .. lines())
-- a real drop (still lower on the next read) rebases, remembering the higher total (R3 minor 2)
fresh()
inside("ds"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.deferTimers = true
W.earned = W.earned - 60
fire("UPDATE_FACTION"); advance(1) -- settled read holds the drop; the recheck is still pending
fire("UPDATE_FACTION"); advance(1) -- next read still lower: rebased
ok("lowread", me().dropHeld == nil or me().dropHeld == false, "real drop still held")
W.earned = W.earned + 40
fire("UPDATE_FACTION"); advance(5)
W.deferTimers = false
ok("lowread", hasLine("DS: 0, 0 Rank"), "gain below the total from before the drop was credited: " .. lines())
W.earned = W.earned + 30 -- back to 10 above the total from before the drop
fire("UPDATE_FACTION"); advance(5)
ok("lowread", hasLine("DS: 0, 10 Rank") and me().dropFrom == nil, "gain above the total from before the drop not credited in part: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- R2 nit 1: no idle daily-reset timer while the tracker is off.
fresh()
W.deferTimers = true
slash("off")
timers = {} -- drop the timer armed while it was on
boot()
local offTimers = pendingTimers()
ok("idle_off", offTimers == 0, "idle timer armed while off: " .. offTimers)
slash("on")
ok("idle_off", pendingTimers() > 0, "idle timer not armed when turned on")
slash("off")
advance(W.resetIn + 10)
ok("idle_off", pendingTimers() == 0, "idle timer re-armed while off: " .. pendingTimers())
W.deferTimers = false
slash("on")

-- R2 nit 2: dead label code removed.
local lg2 = read(ADDON .. "/BGTrackerLogic.lua")
ok("dead", not lg2:find("LabelFor", 1, true) and not lg2:find('"bg:"', 1, true), "dead B.LabelFor still present")

-- R3 minor 1: WSG win +150, enter Gilneas, leave Gilneas, delayed +200 -> WSG stays 1, 150.
fresh()
visit("wsg", true, 150)
advance(60)
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "Battle for Gilneas", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
advance(150)
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 150)
outside(); fire("PLAYER_ENTERING_WORLD") -- Gilneas reward paid with the zone-out
gain(200); fire("UPDATE_FACTION"); settle()
ok("r3_other_leave", hasLine("WSG: 1, 150 Rank"), "Gilneas RP paid on leaving Gilneas credited to WSG: " .. lines())
-- same, reward arriving with an UPDATE_FACTION just after leaving Gilneas
fresh()
visit("wsg", true, 150)
advance(60)
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "Battle for Gilneas", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
advance(150)
outside(); fire("PLAYER_ENTERING_WORLD")
advance(5)
gain(200); fire("UPDATE_FACTION"); settle()
ok("r3_other_leave", hasLine("WSG: 1, 150 Rank"), "Gilneas RP just after leaving Gilneas credited to WSG: " .. lines())
-- leaving AV: same rule
fresh()
visit("wsg", true, 150)
inside("av"); fire("PLAYER_ENTERING_WORLD")
advance(150)
outside(); fire("PLAYER_ENTERING_WORLD")
gain(200); fire("UPDATE_FACTION"); settle()
ok("r3_other_leave", hasLine("WSG: 1, 150 Rank"), "RP after leaving AV credited to WSG: " .. lines())
-- Gilneas left straight into the next AB: the Gilneas reward does not land on the old WSG
fresh()
visit("wsg", true, 150)
advance(60)
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "Battle for Gilneas", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
advance(150)
inside("ab"); gain(200); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
ok("r3_other_leave", hasLine("WSG: 1, 150 Rank"), "Gilneas RP on entering AB credited to WSG: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")
-- late WSG RP after leaving WSG to the outside (no untracked BG) still credit WSG
fresh()
visit("wsg", true, 0)
advance(30)
gain(150); fire("UPDATE_FACTION"); settle()
ok("r3_other_leave", hasLine("WSG: 1, 150 Rank"), "late WSG RP outside lost: " .. lines())

-- R3 minor 2: DS inside, a read 500 below for 3 seconds, then the true +150 -> DS 0, 150.
fresh()
inside("ds"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.deferTimers = true
local r3Level, r3Earned = W.level, W.earned
W.earned = W.earned - 500
fire("UPDATE_FACTION"); advance(1) -- settled read holds the drop
advance(1)                        -- recheck still low: rebased
advance(2)                        -- low for 3 seconds in all
W.earned = r3Earned + 150
fire("UPDATE_FACTION"); advance(5)
W.deferTimers = false
ok("r3_lowread", hasLine("DS: 0, 150 Rank"), "low read lasting 3 seconds overcounted on return: " .. lines())
-- same with a reload while the read is low
fresh()
inside("ds"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.deferTimers = true
r3Earned = W.earned
W.earned = W.earned - 500
fire("UPDATE_FACTION"); advance(1); advance(1)
boot(); fire("PLAYER_ENTERING_WORLD")
advance(2)
W.earned = r3Earned + 150
fire("UPDATE_FACTION"); advance(5)
W.deferTimers = false
ok("r3_lowread", hasLine("DS: 0, 150 Rank"), "low read across a reload overcounted on return: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- R3 note 3: /pnotes bgtracker cap
fresh()
printed = {}
slash("cap")
ok("cap_slash", #printed > 0 and printed[#printed]:find("1500 (default)", 1, true) ~= nil, "cap without argument did not print the default: " .. tostring(printed[#printed]))
slash("cap 300")
ok("cap_slash", DB.bgTracker.rpJumpCap == 300, "cap 300 not saved: " .. tostring(DB.bgTracker.rpJumpCap))
printed = {}
slash("cap")
ok("cap_slash", printed[#printed]:find("300 (custom", 1, true) ~= nil, "cap did not print the custom value: " .. tostring(printed[#printed]))
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.deferTimers = true
gain(400); fire("UPDATE_FACTION"); advance(5)
W.deferTimers = false
ok("cap_slash", hasLine("AB: 0, 0 Rank"), "cap set by slash not used: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")
for _, bad in ipairs({ "abc", "0", "-5", "12.5", "1e999", "5x" }) do
  printed = {}
  slash("cap " .. bad)
  ok("cap_slash", DB.bgTracker.rpJumpCap == 300 and printed[#printed]:find("not changed", 1, true) ~= nil, "bad cap input accepted: " .. bad .. " -> " .. tostring(DB.bgTracker.rpJumpCap))
end
ok("cap_slash", DB.bgTracker.shown == true, "cap command toggled the tracker")
slash("cap reset")
ok("cap_slash", DB.bgTracker.rpJumpCap == nil, "cap reset did not restore the default")
slash("cap 250")
slash("cap default")
ok("cap_slash", DB.bgTracker.rpJumpCap == nil, "cap default did not restore the default")
printed = {}
slash("cap")
ok("cap_slash", printed[#printed]:find("1500 (default)", 1, true) ~= nil, "cap after reset did not print the default: " .. tostring(printed[#printed]))

print(string.format("bg_tracker_sim: %d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)
