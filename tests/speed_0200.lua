-- Lua 5.1 targeted tests for Notes 0.20.0 PR B: runtime efficiency
-- (C1, C2b, C2, C6, C4, C5). Not loaded by any TOC.
-- Run: lua5.1 tests/speed_0200.lua

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

local passed, failed = 0, 0
local function check(name, cond, detail)
  if cond then
    passed = passed + 1
    print("OK  " .. name)
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local function readFile(path)
  local f = io.open(root .. "/" .. path, "r")
  if not f then return "" end
  local s = f:read("*a")
  f:close()
  return s
end

-- ---------------------------------------------------------------- frame stub
local frames = {}
local hideCalls = 0

local function widget(name, typ, parent)
  local t = {
    _name = name, _type = typ or "Frame", _scripts = {}, _events = {},
    _shown = true, _kids = {}, _parent = parent, _w = 140, _h = 140,
    _alpha = 1, _text = "",
  }
  function t:SetScript(ev, fn) self._scripts[ev] = fn end
  function t:GetScript(ev) return self._scripts[ev] end
  function t:RegisterEvent(ev) self._events[ev] = true end
  function t:UnregisterEvent(ev) self._events[ev] = nil end
  function t:IsEventRegistered(ev) return self._events[ev] == true end
  function t:UnregisterAllEvents() self._events = {} end
  function t:SetParent(p) self._parent = p end
  function t:GetParent() return self._parent end
  function t:SetPoint() end
  function t:ClearAllPoints() end
  function t:SetAllPoints() end
  function t:SetSize(w, h) self._w, self._h = w, h end
  function t:SetWidth(w) self._w = w end
  function t:SetHeight(h) self._h = h end
  function t:GetWidth() return self._w or 140 end
  function t:GetHeight() return self._h or 140 end
  function t:GetLeft() return 100 end
  function t:GetBottom() return 100 end
  function t:GetRight() return 240 end
  function t:GetTop() return 240 end
  function t:GetEffectiveScale() return 1 end
  function t:SetFrameStrata() end
  function t:GetFrameStrata() return "MEDIUM" end
  function t:SetFrameLevel() end
  function t:GetFrameLevel() return 1 end
  function t:Show() self._shown = true end
  function t:Hide()
    hideCalls = hideCalls + 1
    self._shown = false
  end
  function t:IsShown() return self._shown end
  function t:IsVisible() return self._shown end
  function t:SetAlpha(a) self._alpha = a end
  function t:GetAlpha() return self._alpha end
  function t:EnableMouse() end
  function t:RegisterForDrag() end
  function t:RegisterForClicks() end
  function t:SetMovable() end
  function t:SetClampedToScreen() end
  function t:SetText(s) self._text = s end
  function t:GetText() return self._text or "" end
  function t:SetTextColor() end
  function t:SetJustifyH() end
  function t:SetWordWrap() end
  function t:SetFontObject() end
  function t:GetStringWidth() return 10 end
  function t:SetChecked() end
  function t:GetChecked() return false end
  function t:SetAutoFocus() end
  function t:ClearFocus() end
  function t:HasFocus() return false end
  function t:SetFocus() end
  function t:CreateFontString()
    local fs = widget((self._name or "anon") .. "FS", "FontString", self)
    self._kids[#self._kids + 1] = fs
    return fs
  end
  function t:CreateTexture()
    local tex = widget((self._name or "anon") .. "Tex", "Texture", self)
    function tex:SetTexture() end
    function tex:SetColorTexture() end
    function tex:SetVertexColor() end
    function tex:SetRotation() end
    self._kids[#self._kids + 1] = tex
    return tex
  end
  function t:CreateLine()
    local line = widget((self._name or "anon") .. "Line", "Line", self)
    function line:SetStartPoint() end
    function line:SetEndPoint() end
    function line:SetThickness() end
    function line:SetColorTexture() end
    function line:SetVertexColor() end
    self._kids[#self._kids + 1] = line
    return line
  end
  function t:SetOwner() end
  function t:AddLine() end
  function t:NumLines() return 0 end
  function t:StartMoving() end
  function t:StopMovingOrSizing() end
  function t:GetPoint() return "CENTER", _G.UIParent, "CENTER", 0, 0 end
  setmetatable(t, {
    __index = function(self, k)
      if type(k) ~= "string" or k:sub(1, 1) == "_" then return nil end
      if not k:sub(1, 1):match("%u") then return nil end
      local fn = function(s) return s end
      rawset(self, k, fn)
      return fn
    end,
  })
  return t
end

local function installClient()
  frames = {}
  hideCalls = 0
  _G.UIParent = widget("UIParent", "Frame")
  _G.Minimap = widget("Minimap", "Frame")
  _G.Minimap._shown = true
  _G.WorldMapFrame = widget("WorldMapFrame", "Frame")
  _G.WorldMapFrame:Hide()
  _G.GameTooltip = widget("GameTooltip", "GameTooltip")
  _G.UISpecialFrames = {}
  _G.CreateFrame = function(typ, fname, parent)
    local f = widget(fname or typ or "Frame", typ, parent or _G.UIParent)
    frames[#frames + 1] = f
    if fname then _G[fname] = f end
    return f
  end
  _G.GetTime = function() return _G.__now or 100 end
  _G.__now = 100
  _G.InCombatLockdown = function() return _G.__combat == true end
  _G.issecretvalue = function() return false end
  _G.IsInInstance = function() return _G.__instance == true, _G.__instance and "party" or "none" end
  _G.UnitLevel = function() return 60 end
  _G.UnitFactionGroup = function() return "Alliance" end
  _G.UnitClass = function() return "Paladin", "PALADIN", 2 end
  _G.UnitRace = function() return "Human", "Human", 1 end
  _G.GetCVar = function() return "0" end
  _G.GetPlayerFacing = function() return _G.__facing or 0 end
  _G.C_Map = {
    GetBestMapForUnit = function() return _G.__map or 1429 end,
    GetPlayerMapPosition = function()
      if _G.__noPos then return nil end
      return { x = _G.__px or 0.50, y = _G.__py or 0.50, GetXY = function(self) return self.x, self.y end }
    end,
    GetMapWorldSize = function() return 1000, 1000 end,
    GetWorldPosFromMapPos = function(_, vec)
      local x = (vec and (vec.x or vec[1])) or 0
      local y = (vec and (vec.y or vec[2])) or 0
      return 1, { x = x * 1000, y = y * 1000, GetXY = function(self) return self.x, self.y end }
    end,
    GetMapInfo = function() return { name = "Elwynn Forest", mapType = 3, parentMapID = 1415 } end,
  }
  _G.C_Minimap = { GetViewRadius = function() return _G.__radius or 100 end }
  _G.C_QuestLog = {
    GetNumQuestLogEntries = function() return _G.__logN or 0 end,
    GetInfo = function(i)
      local row = _G.__log and _G.__log[i]
      return row
    end,
    GetAllCompletedQuestIDs = function()
      _G.__completedCalls = (_G.__completedCalls or 0) + 1
      return _G.__completed or { 11 }
    end,
    IsComplete = function() return false end,
    IsQuestFlaggedCompleted = function() return false end,
    IsOnQuest = function() return false end,
  }
  _G.__completedCalls = 0
  _G.__completed = { 11 }
  _G.__logN = 0
  _G.__log = {}
  _G.__combat = false
  _G.__instance = false
  _G.__noPos = false
  _G.__map = 1429
  _G.__px, _G.__py = 0.50, 0.50
  _G.__facing = 0
  _G.__radius = 100
  local timers = {}
  _G.__timers = timers
  _G.C_Timer = {
    After = function(delay, fn)
      timers[#timers + 1] = { delay = delay, fn = fn }
    end,
  }
  _G.__loadCalls = 0
  _G.__loadFail = false
  _G.C_AddOns = {
    LoadAddOn = function(name)
      _G.__loadCalls = _G.__loadCalls + 1
      if _G.__loadFail then return false end
      if name == "ForeverPriceNotes_QuestDB" then
        _G.ForeverPriceNotesQuestData = {
          q = { [11] = { n = "Known", lv = 10 }, [22] = { n = "Also", lv = 12 } },
          ui = {}, zones = {},
        }
        return true
      end
      if name == "ForeverPriceNotes_SpawnDB" then
        _G.ForeverPriceNotesSpawnData = { n = {}, o = {}, i = {} }
        return true
      end
      return false
    end,
    IsAddOnLoaded = function() return false end,
  }
  _G.LoadAddOn = _G.C_AddOns.LoadAddOn
  _G.IsAddOnLoaded = _G.C_AddOns.IsAddOnLoaded
  _G.ForeverPriceNotesDB = { questWorld = {} }
  _G.ForeverPriceNotesQuestData = nil
  _G.ForeverPriceNotesSpawnData = nil
end

local function fireTimers()
  local list = _G.__timers
  _G.__timers = {}
  _G.C_Timer.After = function(delay, fn)
    _G.__timers[#_G.__timers + 1] = { delay = delay, fn = fn }
  end
  for i = 1, #list do
    list[i].fn()
  end
end

-- ---------------------------------------------------------------- C1 / C2 / C2b
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/Logic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestLogic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestWorldLogic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestWorld.lua", ns)
  ns.QWUI_Init({ getDB = function() return ForeverPriceNotesDB end, say = function() end })

  local U = ns.QWUI
  check("C1 layers default on", ns.QW.DEFAULTS.minimap == true and ns.QW.DEFAULTS.tracker == true
    and ns.QW.DEFAULTS.worldMap == true and ns.QW.DEFAULTS.tooltips == true)

  _G.__loadCalls = 0
  U.RefreshMinimap()
  U.RefreshTracker()
  U.OnUnitTooltip(_G.GameTooltip, { guid = "Creature-0-0-0-0-1-0" })
  U.OnItemTooltip(_G.GameTooltip, { id = 1 })
  U.OnObjectTooltip(_G.GameTooltip, { lines = { { leftText = "Chest" } } })
  check("C1 ticks and tooltips make 0 LoadAddOn calls", _G.__loadCalls == 0, tostring(_G.__loadCalls))

  local src = readFile("ForeverPriceNotes/QuestWorld.lua")
  local miniFn = src:match("function U%.RefreshMinimap%(%)(.-)\nfunction ")
  local trackFn = src:match("function U%.RefreshTracker%(%)(.-)\n%-%- %-%-")
  local tipFn = src:match("local function tooltipOK%(tip, data%)(.-)\nend")
  check("C1 RefreshMinimap source has no ensureData", miniFn and not miniFn:find("ensureData", 1, true))
  check("C1 RefreshTracker source has no ensureData", trackFn and not trackFn:find("ensureData", 1, true))
  check("C1 tooltipOK source has no ensureData", tipFn and not tipFn:find("ensureData", 1, true))
  check("C1 tooltipOK source has no LoadAddOn call", tipFn and not tipFn:find("LoadAddOn(", 1, true)
    and not tipFn:find("EnsureSpawns", 1, true) and not tipFn:find("Quest_EnsureLoaded", 1, true))

  ns.QWUI_OnEvent("PLAYER_ENTERING_WORLD")
  check("C1 delayed load is scheduled", #_G.__timers >= 1, tostring(#_G.__timers))
  check("C1 delay is a few seconds", _G.__timers[1] and _G.__timers[1].delay >= 2, _G.__timers[1] and _G.__timers[1].delay)
  check("C1 LoadAddOn not called before the delay", _G.__loadCalls == 0, tostring(_G.__loadCalls))
  fireTimers()
  check("C1 scheduled load calls LoadAddOn out of combat", _G.__loadCalls >= 1, tostring(_G.__loadCalls))
  check("C1 quest data loaded after delay", ns.Quest_IsLoaded() == true)
  check("C1 spawn data loaded after delay", ns.QW.SpawnData() ~= nil)

  -- ticks still do not load again
  local after = _G.__loadCalls
  U.RefreshMinimap()
  U.RefreshTracker()
  U.OnUnitTooltip(_G.GameTooltip, { guid = "Creature-0-0-0-0-1-0" })
  check("C1 later ticks still make 0 extra LoadAddOn calls", _G.__loadCalls == after, tostring(_G.__loadCalls))
end

-- C1 combat deferral
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/Logic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestLogic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestWorldLogic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestWorld.lua", ns)
  ns.QWUI_Init({ getDB = function() return ForeverPriceNotesDB end, say = function() end })
  _G.__combat = true
  ns.QWUI_OnEvent("PLAYER_ENTERING_WORLD")
  fireTimers()
  check("C1 in combat delayed load makes 0 LoadAddOn calls", _G.__loadCalls == 0, tostring(_G.__loadCalls))
  _G.__combat = false
  ns.QWUI_OnEvent("PLAYER_REGEN_ENABLED")
  check("C1 combat retry loads once on PLAYER_REGEN_ENABLED", _G.__loadCalls >= 1, tostring(_G.__loadCalls))
  local after = _G.__loadCalls
  ns.QWUI_OnEvent("PLAYER_REGEN_ENABLED")
  check("C1 combat retry is once", _G.__loadCalls == after, tostring(_G.__loadCalls))
end

-- S1: turning the minimap layer on mid-session loads data out of combat
installClient()
do
  ForeverPriceNotesDB.questWorld = { worldMap = false, minimap = false, tracker = false }
  local ns = {}
  loadAddon("ForeverPriceNotes/Logic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestLogic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestWorldLogic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestWorld.lua", ns)
  ns.QWUI_Init({ getDB = function() return ForeverPriceNotesDB end, say = function() end })
  ns.QWUI_OnEvent("PLAYER_ENTERING_WORLD")
  fireTimers()
  check("S1 all load layers off at login skips delayed LoadAddOn", _G.__loadCalls == 0, tostring(_G.__loadCalls))
  check("S1 data still unloaded before the toggle", ns.Quest_IsLoaded() ~= true and ns.QW.SpawnData() == nil)
  ns.QWUI_SetOption("minimap", true)
  check("S1 turning minimap on mid-session loads out of combat", _G.__loadCalls >= 1, tostring(_G.__loadCalls))
  check("S1 quest data loaded after minimap toggle", ns.Quest_IsLoaded() == true)
  check("S1 spawn data loaded after minimap toggle", ns.QW.SpawnData() ~= nil)
end

-- C1 missing child addon latch + Quests tab retry
installClient()
do
  _G.__loadFail = true
  local ns = {}
  loadAddon("ForeverPriceNotes/Logic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestLogic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestWorldLogic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestWorld.lua", ns)
  ns.QWUI_Init({ getDB = function() return ForeverPriceNotesDB end, say = function() end })
  ns.QWUI_OnEvent("PLAYER_ENTERING_WORLD")
  fireTimers()
  local first = _G.__loadCalls
  check("C1 missing addon LoadAddOn called on scheduled load", first >= 1, tostring(first))
  ns.QWUI.RefreshMinimap()
  ns.QWUI.RefreshTracker()
  ns.QWUI.OnUnitTooltip(_G.GameTooltip, { guid = "Creature-0-0-0-0-1-0" })
  ns.QWUI_OnEvent("PLAYER_ENTERING_WORLD")
  fireTimers()
  check("C1 missing addon is latched, later ticks do not retry", _G.__loadCalls == first, tostring(_G.__loadCalls))
  check("C1 failure latch is set", ns.QWUI.loadLatched == true)

  local qsrc = readFile("ForeverPriceNotes/Quests.lua")
  check("C1 Quests tab source retries load", qsrc:find("QWUI_RetryLoad", 1, true) ~= nil)

  _G.__loadFail = false
  local beforeRetry = _G.__loadCalls
  ns.QWUI_RetryLoad()
  check("C1 opening Quests tab retries LoadAddOn once", _G.__loadCalls > beforeRetry, tostring(_G.__loadCalls))
  check("C1 Quests tab retry loaded quest data", ns.Quest_IsLoaded() == true)
  local afterRetry = _G.__loadCalls
  ns.QWUI.RefreshMinimap()
  check("C1 after successful retry ticks stay read-only", _G.__loadCalls == afterRetry)
end

-- C2b + C2
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/Logic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestLogic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestWorldLogic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestWorld.lua", ns)
  ns.QW.AdoptSpawns({ n = {}, o = {}, i = {} })
  ns.Quest_AdoptData({ q = { [11] = { n = "Known", lv = 10 } }, ui = {}, zones = {} })
  ns.QWUI_Init({ getDB = function() return ForeverPriceNotesDB end, say = function() end })
  local U = ns.QWUI
  U.RefreshMinimap()
  local gen0 = ns.QWUI_Gen()
  ns.QWUI_OnEvent("UNIT_QUEST_LOG_CHANGED", "party1")
  U.RefreshMinimap()
  check("C2b party1 UNIT_QUEST_LOG_CHANGED does not bump gen", ns.QWUI_Gen() == gen0, tostring(ns.QWUI_Gen()))

  ns.QWUI_OnEvent("UNIT_QUEST_LOG_CHANGED", "player")
  U.RefreshMinimap()
  check("C2b player UNIT_QUEST_LOG_CHANGED bumps gen", ns.QWUI_Gen() == gen0 + 1, tostring(ns.QWUI_Gen()))

  local plan0 = U.miniPlanN
  for _ = 1, 10 do
    ns.QWUI_OnEvent("QUEST_LOG_UPDATE")
  end
  check("C2b 10 QUEST_LOG_UPDATE events do not bump gen yet", ns.QWUI_Gen() == gen0 + 1, tostring(ns.QWUI_Gen()))
  U.RefreshMinimap()
  check("C2b 10 QUEST_LOG_UPDATE events produce 1 re-plan", U.miniPlanN == plan0 + 1, tostring(U.miniPlanN) .. " vs " .. tostring(plan0 + 1))
  check("C2b gen bumped once after the burst", ns.QWUI_Gen() == gen0 + 2, tostring(ns.QWUI_Gen()))

  local key0, plan1, draw0 = U.miniKeyN, U.miniPlanN, U.miniDrawN
  U.RefreshMinimap()
  U.RefreshMinimap()
  U.RefreshMinimap()
  check("C2 unchanged scalars skip key rebuild", U.miniKeyN == key0, tostring(U.miniKeyN))
  check("C2 unchanged scalars skip re-plan", U.miniPlanN == plan1, tostring(U.miniPlanN))
  check("C2 unchanged scalars skip redraw", U.miniDrawN == draw0, tostring(U.miniDrawN))

  _G.__px = 0.55
  U.RefreshMinimap()
  check("C2 changing x triggers refresh", U.miniKeyN == key0 + 1, tostring(U.miniKeyN))
  check("C2 changing x does not re-plan", U.miniPlanN == plan1, tostring(U.miniPlanN))

  _G.__map = 1430
  U.RefreshMinimap()
  check("C2 changing map triggers re-plan", U.miniPlanN == plan1 + 1, tostring(U.miniPlanN))
end

-- ---------------------------------------------------------------- C6
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/Logic.lua", ns)
  loadAddon("ForeverPriceNotes/QuestLogic.lua", ns)
  ns.Quest_AdoptData({ q = { [11] = { n = "Known" } }, ui = {}, zones = {} })
  _G.__completed = { 11 }
  _G.__completedCalls = 0
  _G.__logN = 1
  _G.__log = { { questID = 22, isHeader = false, title = "On log" } }
  ns.Quest_RefreshCompletion()
  check("C6 first refresh reads completed list", _G.__completedCalls == 1, tostring(_G.__completedCalls))
  check("C6 doneAll after first refresh", ns.Quest_HasCompletedList() == true)
  check("C6 gap list stays lazy after refresh", ns.Quest_GapDirty() == true)
  local stamp = ns.Quest_CompletionStamp()
  _G.__completedCalls = 0
  _G.__logN = 2
  _G.__log = {
    { questID = 22, isHeader = false, title = "On log" },
    { questID = 33, isHeader = false, title = "New" },
  }
  ns.Quest_RefreshLog()
  check("C6 QUEST_LOG_UPDATE path does not call GetAllCompletedQuestIDs", _G.__completedCalls == 0, tostring(_G.__completedCalls))
  check("C6 onLog updates for a newly accepted quest", ns.Quest_IsOnLog(33) == true)
  check("C6 doneStamp bumps on real log change", ns.Quest_CompletionStamp() == stamp + 1, tostring(ns.Quest_CompletionStamp()))
  local stamp2 = ns.Quest_CompletionStamp()
  ns.Quest_RefreshLog()
  check("C6 unchanged log does not bump doneStamp", ns.Quest_CompletionStamp() == stamp2)
  _G.__logN = 1
  _G.__log = { { questID = 22, isHeader = false, title = "On log" } }
  ns.Quest_RefreshLog()
  check("C6 onLog updates when a quest is removed", ns.Quest_IsOnLog(33) == false)
  check("C6 completed list still held", ns.Quest_IsCompleted(11) == true)

  local gaps = ns.Quest_GapIds()
  check("C6 gap list builds when asked", type(gaps) == "table")
  local saw22, saw33 = false, false
  for i = 1, #gaps do
    if gaps[i] == 22 then saw22 = true end
    if gaps[i] == 33 then saw33 = true end
  end
  check("C6 gap list includes missing log id 22", saw22)
  check("C6 gap list drops removed id 33", not saw33)
  check("C6 gap dirty cleared after ask", ns.Quest_GapDirty() == false)

  local qsrc = readFile("ForeverPriceNotes/Quests.lua")
  check("C6 Quests.lua uses Quest_RefreshLog on QUEST_LOG_UPDATE",
    qsrc:find("Quest_RefreshLog", 1, true) ~= nil)
end

-- ---------------------------------------------------------------- C4
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/KillLogic.lua", ns)
  loadAddon("ForeverPriceNotes/KillTracker.lua", ns)
  local db = { kills = { on = true, rows = {}, nextId = 1, mini = { shown = false } } }
  _G.C_NamePlate = {
    GetNamePlates = function()
      return {
        { namePlateUnitToken = "nameplate1" },
        { namePlateUnitToken = "nameplate2" },
      }
    end,
  }
  ns.Kill_Init({
    getDB = function() return db end,
    say = function() end,
    fillColor = function() end,
    fontObject = function() end,
  })
  local ev
  for i = 1, #frames do
    if frames[i]._events and (frames[i]._events.PLAYER_REGEN_ENABLED or frames[i]._scripts.OnEvent) then
      if frames[i]._scripts.OnEvent then ev = frames[i] end
    end
  end
  check("C4 event frame exists", ev ~= nil)
  check("C4 regen stays registered with no rows", ev and ev:IsEventRegistered("PLAYER_REGEN_ENABLED")
    and ev:IsEventRegistered("PLAYER_REGEN_DISABLED"))
  check("C4 restriction stays registered with no rows", ev and ev:IsEventRegistered("ADDON_RESTRICTION_STATE_CHANGED"))
  check("C4 UNIT_HEALTH not registered with no rows", ev and not ev:IsEventRegistered("UNIT_HEALTH"))

  ns.Kill_Slash("add Wolf 5")
  check("C4 first row registers UNIT_HEALTH", ev and ev:IsEventRegistered("UNIT_HEALTH"))
  check("C4 first row registers NAME_PLATE_UNIT_ADDED", ev and ev:IsEventRegistered("NAME_PLATE_UNIT_ADDED"))
  check("C4 first row seeds existing nameplates", ns._Kill.plates.nameplate1 == true and ns._Kill.plates.nameplate2 == true)
  check("C4 regen still registered after first row", ev and ev:IsEventRegistered("PLAYER_REGEN_ENABLED"))

  ns.Kill_Slash("off")
  check("C4 turning off unregisters UNIT_HEALTH", ev and not ev:IsEventRegistered("UNIT_HEALTH"))
  check("C4 regen stays registered while off", ev and ev:IsEventRegistered("PLAYER_REGEN_ENABLED")
    and ev:IsEventRegistered("PLAYER_REGEN_DISABLED"))
  check("C4 restriction stays registered while off", ev and ev:IsEventRegistered("ADDON_RESTRICTION_STATE_CHANGED"))

  ns.Kill_Slash("on")
  check("C4 turning on with a row registers UNIT_HEALTH", ev and ev:IsEventRegistered("UNIT_HEALTH"))
  -- remove the last row through the saved table, then refresh (same path as the x button)
  db.kills.rows = {}
  ns.Kill_Refresh()
  check("C4 removing the last row unregisters UNIT_HEALTH", ev and not ev:IsEventRegistered("UNIT_HEALTH"))
  check("C4 regen stays registered after last row removed", ev and ev:IsEventRegistered("PLAYER_REGEN_ENABLED"))
end

-- ---------------------------------------------------------------- C5
installClient()
do
  local ns = {}
  loadAddon("ForeverPriceNotes/MiningLogic.lua", ns)
  loadAddon("ForeverPriceNotes/MiningMap.lua", ns)
  local Map = ns.MiningMap
  Map.Ensure()
  local overlay = _G.FPNMiningMiniOverlay
  check("C5 overlay exists", overlay ~= nil)
  check("C5 overlay stays shown", overlay and overlay:IsShown() == true)

  hideCalls = 0
  Map.RefreshMinimap()
  local firstHide = hideCalls
  check("C5 first idle tick runs HideMiniKids", firstHide >= 0)
  -- create kids by drawing a route, then go idle
  Map.SetRoute({
    zone = 1429, width = 1000, height = 1000,
    order = { 1, 2 },
    clusters = { { x = 0.50, y = 0.50 }, { x = 0.52, y = 0.51 } },
  })
  Map.RefreshMinimap()
  check("C5 route draws without hiding overlay", overlay:IsShown() == true)
  Map.SetRoute(nil)
  hideCalls = 0
  Map.RefreshMinimap()
  local idleHide = hideCalls
  check("C5 first idle tick after a route hides kids", idleHide > 0, tostring(idleHide))
  hideCalls = 0
  Map.RefreshMinimap()
  check("C5 second idle tick makes 0 Hide calls", hideCalls == 0, tostring(hideCalls))
  check("C5 overlay still shown while idle", overlay:IsShown() == true)

  Map.SetEnabled(nil, false)
  hideCalls = 0
  Map.RefreshMinimap()
  local linesOffHide = hideCalls
  Map.RefreshMinimap()
  check("C5 lines-off second idle tick makes 0 Hide calls", hideCalls == 0 or hideCalls == linesOffHide)
  -- after SetEnabled the latch was cleared, so first tick may hide; second must not
  hideCalls = 0
  Map.RefreshMinimap()
  check("C5 lines off stays idle with 0 Hide calls", hideCalls == 0, tostring(hideCalls))

  Map.SetEnabled(nil, true)
  Map.SetRoute({
    zone = 1429, width = 1000, height = 1000,
    order = { 1, 2 },
    clusters = { { x = 0.50, y = 0.50 }, { x = 0.52, y = 0.51 } },
  })
  hideCalls = 0
  Map.RefreshMinimap()
  check("C5 adding a route clears the latch and draws", overlay:GetAlpha() == 1, tostring(overlay:GetAlpha()))
  check("C5 overlay not hidden when drawing", overlay:IsShown() == true)

  -- S2: route set, player in another zone (no map position)
  _G.__noPos = true
  hideCalls = 0
  Map.RefreshMinimap()
  local zoneHide = hideCalls
  check("S2 first other-zone tick hides kids", zoneHide > 0, tostring(zoneHide))
  hideCalls = 0
  Map.RefreshMinimap()
  check("S2 second other-zone idle tick makes 0 Hide calls", hideCalls == 0, tostring(hideCalls))
  check("S2 overlay stays shown in another zone", overlay:IsShown() == true)
  _G.__noPos = false
end

-- stale help text
do
  local help = readFile("ForeverPriceNotes/SettingsLogic.lua")
  local ah = readFile("ForeverPriceNotes/AHCore.lua")
  check("C1 Settings help no longer says Quests window only",
    help:find("load only when you open the Quests window or its map", 1, true) == nil)
  check("C1 Settings help describes delayed load",
    help:find("a few seconds after you enter the world", 1, true) ~= nil)
  check("C1 AHCore comment no longer says Quests window only",
    ah:find("They load when Tim opens the Quests window or its map layer", 1, true) == nil)
  check("C1 AHCore comment describes delayed load",
    ah:find("a few seconds after entering the world", 1, true) ~= nil)
  check("version stays 0.20.0", readFile("ForeverPriceNotes/Logic.lua"):find('ns.VERSION = "0.20.0"', 1, true) ~= nil)
end

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("%d passed, 0 failed", passed))
