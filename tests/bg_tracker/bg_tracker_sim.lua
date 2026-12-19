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
_G.InCombatLockdown = function() return W.combat end
local function seasonTotal() local t = 0; for i = 1, W.level do t = t + LEVEL_COST[i] end; return t + W.earned end

local function outside()
  W.map, W.name, W.itype, W.isBG, W.ui = 0, "Stormwind City", "none", false, 1453
  W.complete, W.winner = false, 255
end
local BGS = {
  wsg = { map = 489, name = "Warsong Gulch", ui = 1460 },
  ab = { map = 529, name = "Arathi Basin", ui = 1461 },
  di = { map = 2997, name = "Darkspear Islands", ui = 2524 },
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
  function f:StartMoving() self.moving = true end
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
ok("rows", hasLine("BG Tracker") and hasLine("WSG: 0, 0 Rank") and hasLine("AB: 0, 0 Rank") and hasLine("DI: 0, 0 Rank") and hasLine("Total: 0, 0 Rank"),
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
-- DI two wins
visit("di", true, 150)
visit("di", true, 150)
ok("wins", hasLine("DI: 2, 300 Rank"), "DI wins not counted: " .. lines())
ok("total", hasLine("Total: 3, 485 Rank"), "total wrong: " .. lines())

-- AV never shown or counted
visit("av", true, 0)
ok("av", not lines():find("AV") and not lines():find("Alterac") and hasLine("Total: 3, 485 Rank"), "AV appeared: " .. lines())
-- AV that somehow gave RP: still not counted anywhere
visit("av", true, 50)
ok("av", hasLine("Total: 3, 485 Rank") and not lines():find("AV"), "AV RP counted: " .. lines())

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
DB.bgTracker.leftAt = DB.bgTracker.leftAt - 3600
W.earned = W.earned + 20
fire("UPDATE_FACTION")
ok("rp", hasLine("AB: 1, 185 Rank") and hasLine("Total: 5, 635 Rank"), "late non-BG RP misattributed: " .. lines())

-- rank up: season total uses points before the rank
visit("di", false, 0, false)
local beforeTotal = seasonTotal()
local need = LEVEL_COST[W.level + 1] - W.earned + 10
W.level = W.level + 1; W.earned = 10
local gained = seasonTotal() - beforeTotal
fire("MAJOR_FACTION_RENOWN_LEVEL_CHANGED", 2800, W.level, W.level - 1)
ok("rp", gained == need and hasLine("DI: 2, " .. (300 + gained) .. " Rank"), "rank-up RP not credited across the rank boundary (gained " .. gained .. "): " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- unknown ranked BG shown by name, never a number
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "Battle for Gilneas", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 700)
W.earned = W.earned + 150; fire("UPDATE_FACTION")
ok("other", hasLine("Battle for Gilneas: 1, 150 Rank"), "unknown BG not shown by name: " .. lines())
ok("other", not lines():find("3005"), "raw map id shown: " .. lines())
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
DB.bgTracker.rows.av = { wins = 3, rp = 99 }
boot()
ok("av", not lines():find("AV") and not lines():find("Alterac") and DB.bgTracker.rows.av == nil, "saved AV row kept: " .. lines())

-- Rank Points going down (season change) never subtracts or adds
local beforeDown = lines()
visit("wsg", false, 0, false)
W.earned = math.max(0, W.earned - 40)
fire("UPDATE_FACTION")
outside(); fire("PLAYER_ENTERING_WORLD")
ok("rp", lines() == beforeDown, "a Rank Point drop changed the rows: " .. beforeDown .. " -> " .. lines())

-- BG with an unreadable name: "Other BG", never the raw map id
W.map, W.name, W.itype, W.isBG, W.ui = 3005, "", "pvp", true, 0
W.complete = false
fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
fire("PVP_MATCH_COMPLETE", W.winner, 700)
W.earned = W.earned + 35; fire("UPDATE_FACTION")
ok("other", hasLine("Other BG: 1, 35 Rank") and not lines():find("3005"), "unnamed BG not shown as Other BG: " .. lines())
outside(); fire("PLAYER_ENTERING_WORLD")

-- unreadable (secret) result is not final: the next readable event counts the win once
inside("ab"); fire("PLAYER_ENTERING_WORLD"); fire("PLAYER_JOINED_PVP_MATCH")
W.complete = true; W.winner = W.myFaction
local abBefore = DB.bgTracker.rows.ab and DB.bgTracker.rows.ab.wins or 0
_G.C_PvP.GetActiveMatchWinner = function() return secret(0) end
fire("PVP_MATCH_COMPLETE", secret(0), 500)
_G.C_PvP.GetActiveMatchWinner = function() return W.winner end
fire("PVP_MATCH_COMPLETE", W.winner, 500)
fire("PVP_MATCH_COMPLETE", W.winner, 500)
local abAfter = DB.bgTracker.rows.ab and DB.bgTracker.rows.ab.wins or 0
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
visit("di", true, 150)
fire("UPDATE_BATTLEFIELD_SCORE")
local joined = table.concat(DB.bglog.log, "\n")
ok("log", joined:find("PVP_MATCH_COMPLETE", 1, true) and joined:find("rpTotal=", 1, true) and joined:find("Darkspear Islands", 1, true),
  "bglog missing events: " .. joined:sub(1, 300))
local n = #DB.bglog.log
for i = 1, 400 do fire("UPDATE_BATTLEFIELD_SCORE") end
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

print(string.format("bg_tracker_sim: %d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)
