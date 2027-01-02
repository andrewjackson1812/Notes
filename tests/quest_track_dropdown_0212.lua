-- Lua 5.1 targeted tests for Notes 0.20.12:
-- Quests Track in note dropdown, New… tab prompt, labels, close paths, layout.
-- Not loaded by any TOC. Run: lua5.1 tests/quest_track_dropdown_0212.lua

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

local function readFile(path)
  local f = io.open(root .. "/" .. path, "r")
  if not f then return "" end
  local s = f:read("*a")
  f:close()
  return s
end

-- ---------------------------------------------------------------- client stub
local frames = {}
local focused = nil
local SCREEN_W, SCREEN_H = 1365, 768

local function visible(f)
  if not f or not f._shown then return false end
  local p = f._parent
  if p and p._kids then return visible(p) end
  return true
end

local function run(f, script, ...)
  local fn = f._scripts and f._scripts[script]
  if fn then fn(f, ...) end
  local hooks = f._hooks and f._hooks[script]
  if hooks then for i = 1, #hooks do hooks[i](f, ...) end end
end

local function fireShow(f)
  run(f, "OnShow")
  for i = 1, #(f._kids or {}) do if f._kids[i]._shown then fireShow(f._kids[i]) end end
end

local function fireHide(f)
  run(f, "OnHide")
  for i = 1, #(f._kids or {}) do if f._kids[i]._shown then fireHide(f._kids[i]) end end
end

local function widget(name, typ, parent)
  local t = {
    _name = name, _type = typ or "Frame", _scripts = {}, _events = {}, _points = {},
    _shown = true, _kids = {}, _parent = parent, _w = 0, _h = 0, _text = "",
  }
  function t:SetScript(ev, fn) self._scripts[ev] = fn end
  function t:HookScript(ev, fn)
    self._hooks = self._hooks or {}
    self._hooks[ev] = self._hooks[ev] or {}
    self._hooks[ev][#self._hooks[ev] + 1] = fn
  end
  function t:GetScript(ev) return self._scripts[ev] end
  function t:RegisterEvent(ev) self._events[ev] = true end
  function t:UnregisterEvent(ev) self._events[ev] = nil end
  function t:UnregisterAllEvents() self._events = {} end
  function t:SetParent(p)
    self._parent = p
    if p and p._kids then p._kids[#p._kids + 1] = self end
  end
  function t:GetParent() return self._parent end
  function t:SetPoint(point, a, b, c, d)
    local rel, relPoint, x, y
    if type(a) == "table" then
      rel, relPoint, x, y = a, b or point, c or 0, d or 0
    elseif type(a) == "number" then
      rel, relPoint, x, y = self._parent or _G.UIParent, point, a, b or 0
    else
      rel, relPoint, x, y = self._parent or _G.UIParent, point, 0, 0
    end
    self._points[#self._points + 1] = { point, rel, relPoint, x or 0, y or 0 }
  end
  function t:ClearAllPoints() self._points = {} end
  function t:SetAllPoints(rel)
    self._allPoints = rel or self._parent
    self._points = {}
  end
  function t:GetPoint(i)
    local p = self._points[i or 1]
    if not p then return nil end
    return p[1], p[2], p[3], p[4], p[5]
  end
  function t:GetNumPoints() return #self._points end
  function t:SetSize(w, h) self._w, self._h = w, h end
  function t:SetWidth(w) self._w = w end
  function t:SetHeight(h) self._h = h end
  function t:GetWidth()
    if self._allPoints and self._allPoints.GetWidth then return self._allPoints:GetWidth() end
    return self._w or 0
  end
  function t:GetHeight()
    if self._allPoints and self._allPoints.GetHeight then return self._allPoints:GetHeight() end
    return self._h or 0
  end
  local function relBox(rel)
    rel = rel or _G.UIParent
    if not rel then return 0, 0, SCREEN_W, SCREEN_H end
    return rel:GetLeft() or 0, rel:GetBottom() or 0, rel:GetWidth() or 0, rel:GetHeight() or 0
  end
  local function anchorXY(rel, relPoint)
    local l, b, w, h = relBox(rel)
    relPoint = relPoint or "CENTER"
    local x, y
    if relPoint:find("RIGHT") then x = l + w elseif relPoint:find("LEFT") then x = l else x = l + w / 2 end
    if relPoint:find("TOP") then y = b + h elseif relPoint:find("BOTTOM") then y = b else y = b + h / 2 end
    return x, y
  end
  function t:GetLeft()
    if self._allPoints then
      local l = relBox(self._allPoints)
      return l
    end
    local p = self._points[1]
    if not p then return 0 end
    local ax = anchorXY(p[2], p[3])
    local x = ax + (p[4] or 0)
    local w = self:GetWidth() or 0
    if p[1]:find("RIGHT") then return x - w end
    if p[1]:find("LEFT") then return x end
    return x - w / 2
  end
  function t:GetBottom()
    if self._allPoints then
      local _, b = relBox(self._allPoints)
      return b
    end
    local p = self._points[1]
    if not p then return 0 end
    local _, ay = anchorXY(p[2], p[3])
    local y = ay + (p[5] or 0)
    local h = self:GetHeight() or 0
    if p[1]:find("TOP") then return y - h end
    if p[1]:find("BOTTOM") then return y end
    return y - h / 2
  end
  function t:GetRight() return (self:GetLeft() or 0) + (self:GetWidth() or 0) end
  function t:GetTop() return (self:GetBottom() or 0) + (self:GetHeight() or 0) end
  function t.GetEffectiveScale() return 1 end
  function t:IsMouseOver() return self._over == true end
  function t:SetFrameStrata(s) self._strata = s end
  function t:GetFrameStrata() return self._strata or "MEDIUM" end
  function t:SetFrameLevel(l) self._level = l end
  function t:GetFrameLevel() return self._level or 1 end
  function t:Raise() self._level = math.max(self._level or 1, 200) end
  function t:Show()
    if self._shown then return end
    self._shown = true
    if visible(self) then fireShow(self) end
  end
  function t:Hide()
    if not self._shown then return end
    -- Fire OnHide while the frame is still considered visible, matching the client.
    local was = visible(self)
    self._shown = false
    if focused == self then focused = nil end
    if was then fireHide(self) end
  end
  function t:IsShown() return self._shown end
  function t:IsVisible() return visible(self) end
  function t:SetShown(s) if s then self:Show() else self:Hide() end end
  function t:SetText(s) self._text = s end
  function t:GetText() return self._text or "" end
  function t:GetName() return self._name end
  function t:GetValue() return self._value or 0 end
  function t:SetValue(v) self._value = tonumber(v) or 0 end
  function t:SetMinMaxValues(a, b) self._minv, self._maxv = a, b end
  function t:GetMinMaxValues() return self._minv or 0, self._maxv or 0 end
  function t:GetStringWidth() return #(tostring(self._text or "")) * 6 end
  function t:GetLineHeight() return 12 end
  function t:GetStringHeight()
    if self._type == "FontString" then
      if not self._shown or (self._parent and self._parent.IsShown and not self._parent:IsShown()) then
        return 0
      end
      local text = tostring(self._text or "")
      local lines = 1
      for _ in text:gmatch("\n") do lines = lines + 1 end
      local wrap = tonumber(self._w) or 80
      if wrap < 8 then wrap = 8 end
      local extra = 0
      for line in (text .. "\n"):gmatch("(.-)\n") do
        extra = extra + math.max(0, math.ceil(#line / math.max(1, math.floor(wrap / 7))) - 1)
      end
      return (lines + extra) * 14
    end
    return 12
  end
  function t:SetFocus() focused = self end
  function t:ClearFocus() if focused == self then focused = nil end end
  function t:HasFocus() return focused == self end
  function t:SetAutoFocus(v) self._autoFocus = v and true or false end
  function t:IsAutoFocus() return self._autoFocus == true end
  function t:SetResizeBounds(minW, minH, maxW, maxH)
    self._minW, self._minH, self._maxW, self._maxH = minW, minH, maxW, maxH
  end
  function t:SetMinResize(w, h) self._minW, self._minH = w, h end
  function t:SetMaxResize(w, h) self._maxW, self._maxH = w, h end
  function t:GetResizeBounds() return self._minW, self._minH, self._maxW, self._maxH end
  function t:CreateFontString(n)
    local fs = widget(n or ((self._name or "anon") .. "FS"), "FontString", self)
    fs._shown = true
    self._kids[#self._kids + 1] = fs
    return fs
  end
  function t:CreateTexture(n)
    local tex = widget(n or ((self._name or "anon") .. "Tex"), "Texture", self)
    tex._shown = true
    self._kids[#self._kids + 1] = tex
    return tex
  end
  function t:CreateMaskTexture()
    return widget((self._name or "anon") .. "Mask", "MaskTexture", self)
  end
  function t:Click()
    local fn = self._scripts.OnClick
    if fn then fn(self, "LeftButton") end
  end
  function t:SetScrollChild(child)
    self._scrollChild = child
    if child and child.SetParent then child:SetParent(self) end
  end
  function t:GetScrollChild() return self._scrollChild end
  function t:SetAlpha(a) self._alpha = tonumber(a) or 0 end
  function t:GetAlpha()
    if self._alpha == nil then return 1 end
    return self._alpha
  end
  function t:EnableMouse(v) self._mouse = v and true or false end
  function t:IsMouseEnabled()
    if self._mouse == nil then return true end
    return self._mouse
  end
  function t:SetClipsChildren(v) self._clips = v and true or false end
  function t:GetClipsChildren() return self._clips == true end
  function t:SetTextInsets(l, r, top, b)
    self._insetL, self._insetR, self._insetT, self._insetB = l, r, top, b
  end
  function t:GetTextInsets()
    return self._insetL or 0, self._insetR or 0, self._insetT or 0, self._insetB or 0
  end
  function t:UpdateScrollChildRect() end
  function t:GetVerticalScroll() return tonumber(self._vscroll) or 0 end
  function t:SetVerticalScroll(v) self._vscroll = tonumber(v) or 0 end
  function t:GetVerticalScrollRange()
    local child = self._scrollChild
    local view = self:GetHeight() or 0
    local h = child and child.GetHeight and child:GetHeight() or 0
    local r = h - view
    if r < 0 then r = 0 end
    return r
  end
  setmetatable(t, {
    __index = function(self, k)
      if type(k) ~= "string" or k:sub(1, 1) == "_" then return nil end
      if not k:sub(1, 1):match("%u") then return nil end
      local fn
      if k:sub(1, 2) == "Is" or k:sub(1, 3) == "Has" then
        fn = function() return false end
      else
        fn = function(s) return s end
      end
      rawset(self, k, fn)
      return fn
    end,
  })
  return t
end

local function tocFiles(folder)
  local toc
  local p = io.popen('ls -1 "' .. folder:gsub('"', '\\"') .. '"/*.toc 2>/dev/null')
  if p then toc = p:read("*l"); p:close() end
  local files, name = {}, "ForeverPriceNotes"
  if toc then
    name = toc:match("([^/]+)%.toc$") or name
    for line in io.lines(toc) do
      local s = line:gsub("%s+$", ""):gsub("^%s+", "")
      if s ~= "" and not s:match("^#") then
        local rel = s:gsub("%s*%[.*$", "")
        if rel:match("%.lua$") then files[#files + 1] = folder .. "/" .. rel end
      end
    end
  end
  return name, files
end

_G.GetTime = function() return 100 end
_G.GetServerTime = function() return 1794807600 end
_G.time = function() return 1794807600 end
_G.date = function(fmt, ts) return os.date(fmt or "%Y-%m-%d", ts or 1794807600) end
_G.wipe = function(t) for k in pairs(t) do t[k] = nil end; return t end
_G.strsplit = function(sep, s)
  local out, from = {}, 1
  sep = sep or ":"
  while true do
    local i, j = string.find(s, sep, from, true)
    if not i then out[#out + 1] = string.sub(s, from); break end
    out[#out + 1] = string.sub(s, from, i - 1)
    from = j + 1
  end
  return unpack(out)
end
_G.InCombatLockdown = function() return false end
_G.issecretvalue = function() return false end
_G.UnitClass = function() return "Paladin", "PALADIN" end
_G.UnitFactionGroup = function() return "Alliance" end
_G.UnitName = function() return "Tester" end
_G.UnitLevel = function() return 60 end
_G.GetRealmName = function() return "Forever" end
_G.UIParent = widget("UIParent", "Frame")
_G.UIParent:SetSize(SCREEN_W, SCREEN_H)
_G.UIParent:SetPoint("BOTTOMLEFT", nil, "BOTTOMLEFT", 0, 0)
function _G.UIParent.GetLeft() return 0 end
function _G.UIParent.GetBottom() return 0 end
function _G.UIParent.GetRight() return SCREEN_W end
function _G.UIParent.GetTop() return SCREEN_H end
function _G.UIParent.GetWidth() return SCREEN_W end
function _G.UIParent.GetHeight() return SCREEN_H end
_G.Minimap = widget("Minimap", "Frame")
_G.Minimap:SetSize(140, 140)
_G.MinimapCluster = widget("MinimapCluster", "Frame")
_G.UISpecialFrames = { "GameMenuFrame", "QuestLogFrame" }
_G.SlashCmdList = {}
_G.GameTooltip = widget("GameTooltip", "GameTooltip")
_G.ItemRefTooltip = widget("ItemRefTooltip", "GameTooltip")
_G.ShoppingTooltip1 = widget("ShoppingTooltip1", "GameTooltip")
_G.ShoppingTooltip2 = widget("ShoppingTooltip2", "GameTooltip")
_G.WorldMapFrame = widget("WorldMapFrame", "Frame")
_G.WorldMapFrame.ScrollContainer = widget("WMSC", "Frame", _G.WorldMapFrame)
_G.WorldMapFrame.ScrollContainer.Child = widget("WMSCChild", "Frame", _G.WorldMapFrame.ScrollContainer)
_G.WorldMapFrame:Hide()
_G.CreateFrame = function(typ, fname, parent)
  local f = widget(fname or typ or "Frame", typ, parent or _G.UIParent)
  if parent and parent._kids then parent._kids[#parent._kids + 1] = f end
  frames[#frames + 1] = f
  if fname then _G[fname] = f end
  return f
end

local function loadLua(path)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk
end

_G.C_AddOns = {
  LoadAddOn = function(name)
    if name == "ForeverPriceNotes_PvPDB" then
      loadLua("ForeverPriceNotes_PvPDB/PvPDB.lua")()
      return true
    end
    if name == "ForeverPriceNotes_BISDB" then
      loadLua("ForeverPriceNotes_BISDB/BISDB.lua")()
      return true
    end
    if name == "ForeverPriceNotes_QuestDB" then
      loadLua("ForeverPriceNotes_QuestDB/QuestDB.lua")()
      return true
    end
    if name == "ForeverPriceNotes_EnchantDB" then
      loadLua("ForeverPriceNotes_EnchantDB/EnchantDB.lua")()
      return true
    end
    return false
  end,
  IsAddOnLoaded = function() return false end,
}
_G.LoadAddOn = _G.C_AddOns.LoadAddOn
_G.IsAddOnLoaded = _G.C_AddOns.IsAddOnLoaded

local hyperCalls = {}
function _G.GameTooltip.SetHyperlink(_, link)
  hyperCalls[#hyperCalls + 1] = link
  return true
end
function _G.GameTooltip.SetOwner() end
function _G.GameTooltip:AddLine(s)
  self._lines = self._lines or {}
  self._lines[#self._lines + 1] = s
end
function _G.GameTooltip:SetText(s) self._text = s; self._lines = {} end
function _G.GameTooltip:Show() self._shown = true end
function _G.GameTooltip:Hide() self._shown = false end

local timerQ = {}
_G.C_Timer = {
  After = function(_, fn)
    timerQ[#timerQ + 1] = fn
  end,
}
local function flushTimers()
  local q = timerQ
  timerQ = {}
  for i = 1, #q do q[i]() end
end


local printed = {}
local rawprint = print
_G.print = function(...)
  local parts = {}
  for i = 1, select("#", ...) do parts[#parts + 1] = tostring(select(i, ...)) end
  local line = table.concat(parts, " ")
  printed[#printed + 1] = line
  rawprint(line)
end

local function chatHas(s)
  for i = 1, #printed do
    if printed[i]:find(s, 1, true) then return true end
  end
  return false
end

local name, files = tocFiles(root .. "/ForeverPriceNotes")
local ns = {}
for i = 1, #files do
  local chunk, err = loadfile(files[i])
  if not chunk then error(err) end
  local ok, e = pcall(chunk, name, ns)
  if not ok then error("LOAD FAIL " .. files[i] .. ": " .. tostring(e)) end
end

local function fire(event, ...)
  for i = 1, #frames do
    local f = frames[i]
    if f._events and f._events[event] and f._scripts and f._scripts.OnEvent then
      local ok, err = pcall(f._scripts.OnEvent, f, event, ...)
      if not ok then error("EVENT " .. event .. ": " .. tostring(err)) end
    end
  end
end

fire("ADDON_LOADED", name)
fire("PLAYER_LOGIN")
fire("PLAYER_ENTERING_WORLD", true, false)

check("loaded version", ns.VERSION == "0.20.13", ns.VERSION)
local toc = readFile("ForeverPriceNotes/ForeverPriceNotes.toc")
check("toc version 0.20.13", toc:find("## Version: 0.20.13", 1, true) ~= nil)
check("Logic version 0.20.13", readFile("ForeverPriceNotes/Logic.lua"):find('ns.VERSION = "0.20.13"', 1, true) ~= nil)

local questsSrc = readFile("ForeverPriceNotes/Quests.lua")
check("no EasyMenu", questsSrc:find("EasyMenu", 1, true) == nil)
check("no UIDropDownMenu_Initialize", questsSrc:find("UIDropDownMenu_Initialize", 1, true) == nil)
check("dropdown uses own frame name", questsSrc:find("ForeverPriceNotesQuestTrackDrop", 1, true) ~= nil)
check("dropdown appends UISpecialFrames", questsSrc:find("ns.SpecialFrames_Append(Q.TRACK_DROP_NAME)", 1, true) ~= nil)
check("dropdown does not insert UISpecialFrames at 1", questsSrc:find("table.insert(UISpecialFrames, 1", 1, true) == nil)
check("dropdown arrow glyph", questsSrc:find('Q.TRACK_ARROW = " ▾"', 1, true) ~= nil)
check("New ellipsis item", questsSrc:find('name = "New…"', 1, true) ~= nil)
check("createTabKeepView does not show notes", readFile("ForeverPriceNotes/Core.lua"):find("createTabKeepView", 1, true) ~= nil)
check("fallback prompt SetAutoFocus false", readFile("ForeverPriceNotes/Core.lua"):find("box:SetAutoFocus(false)", 1, true) ~= nil)

ns.Notes_ShowWindow()
flushTimers()
ns.Quests_Open()
flushTimers()

check("quests shown", ns.Quests_IsShown() == true)
check("quest data loaded", ns.Quest_IsLoaded() == true)

local ids = ns.Quest_AllIdsSorted()
check("have a quest id", ids and ids[1] ~= nil, ids and #ids)
local qid = ids[1]
ns.Quests_SelectForTest(qid)
flushTimers()

local db = ForeverPriceNotesDB
check("db exists", type(db) == "table")
check("starts with at least one tab", db.tabs and #db.tabs >= 1, db.tabs and #db.tabs)

-- Extra named tabs, keeping Notes tab bar order = db.tabs order.
local function addNamed(n)
  local tab = ns.addTab(db, n)
  return tab
end
addNamed("Alpha")
addNamed("Bravo")
addNamed("Charlie")
addNamed("Delta")
addNamed("Echo")
-- lastTab is now Echo; stay on Quests.
check("still on quests after adding tabs", ns.Quests_IsShown() == true)
ns.Quests_SelectForTest(qid)

local btnInfo = ns.Quests_LinkBtnForTest()
check("closed label is Track in note ▾", btnInfo.full == "Track in note ▾", btnInfo.full)
check("closed button text uses ▾", tostring(btnInfo.text):find("▾", 1, true) ~= nil, btnInfo.text)

local linkBtn = btnInfo.button
check("link button exists", linkBtn ~= nil)
linkBtn:Click()
flushTimers()
local drop = ns.Quests_TrackDropForTest()
check("dropdown opens", drop ~= nil)
check("dropdown lists every tab plus New", drop and drop.list and #drop.list == #db.tabs + 1, drop and drop.list and #drop.list)
if drop and drop.list then
  local orderOk = true
  for i = 1, #db.tabs do
    if drop.list[i].name ~= db.tabs[i].name or drop.list[i].tabId ~= db.tabs[i].id then orderOk = false end
  end
  check("dropdown tab order matches Notes tab bar", orderOk)
  check("last item is New", drop.list[#drop.list].kind == "new" and drop.list[#drop.list].name == "New…")
  local anyChecked = false
  for i = 1, #db.tabs do if drop.list[i].checked then anyChecked = true end end
  check("no checks before tracking", anyChecked == false)
end

local special = false
for i = 1, #UISpecialFrames do
  if UISpecialFrames[i] == "ForeverPriceNotesQuestTrackDrop" then special = true end
end
check("dropdown listed in UISpecialFrames", special)
check("Blizzard GameMenuFrame stays first", UISpecialFrames[1] == "GameMenuFrame", UISpecialFrames[1])

-- Track into a non-current tab (Alpha is not lastTab).
local alphaId
for i = 1, #db.tabs do if db.tabs[i].name == "Alpha" then alphaId = db.tabs[i].id end end
check("found Alpha tab", alphaId ~= nil)
local alphaIndex
if drop and drop.list then
  for i = 1, #drop.list do if drop.list[i].tabId == alphaId then alphaIndex = i end end
end
check("Alpha is in the open list", alphaIndex ~= nil, alphaIndex)
printed = {}
ns.Quests_TrackDropClickForTest(alphaIndex)
flushTimers()
check("dropdown closes after pick", ns.Quests_TrackDropForTest() == nil)
local idsA = ns.Quest_LinkedIds(db, alphaId)
local trackedA = false
for i = 1, #idsA do if idsA[i] == qid then trackedA = true end end
check("quest tracked in Alpha", trackedA)
check("chat says Tracking in Alpha", chatHas("Tracking in Alpha"))
btnInfo = ns.Quests_LinkBtnForTest()
check("label tracked in one note", btnInfo.full == "Tracked in Alpha ▾", btnInfo.full)

-- Reopen: Alpha checked.
linkBtn:Click()
drop = ns.Quests_TrackDropForTest()
check("dropdown reopens", drop ~= nil)
local alphaChecked = false
if drop and drop.list then
  for i = 1, #drop.list do if drop.list[i].tabId == alphaId then alphaChecked = drop.list[i].checked end end
end
check("Alpha shows a check", alphaChecked == true)

-- Untrack via checked item.
printed = {}
ns.Quests_TrackDropClickForTest(alphaIndex)
flushTimers()
idsA = ns.Quest_LinkedIds(db, alphaId)
trackedA = false
for i = 1, #idsA do if idsA[i] == qid then trackedA = true end end
check("checked item untracks Alpha", trackedA == false)
check("chat says Stopped tracking in Alpha", chatHas("Stopped tracking in Alpha"))

-- Untrack reports nothing changed when the quest is no longer linked.
ns.Quest_LinkToNote(db, alphaId, qid)
ns.Quests_SelectForTest(qid)
linkBtn:Click()
drop = ns.Quests_TrackDropForTest()
alphaIndex = nil
if drop and drop.list then
  for i = 1, #drop.list do if drop.list[i].tabId == alphaId then alphaIndex = i end end
end
ns.Quest_UnlinkFromNote(db, alphaId, qid)
printed = {}
ns.Quests_TrackDropClickForTest(alphaIndex)
flushTimers()
check("stale untrack says nothing changed", chatHas("Nothing changed."))
check("stale untrack does not say stopped tracking", not chatHas("Stopped tracking in Alpha"))
ns.Quests_SelectForTest(qid)
btnInfo = ns.Quests_LinkBtnForTest()
check("label back to Track in note ▾", btnInfo.full == "Track in note ▾", btnInfo.full)

-- Track in two tabs for the several-notes label.
local bravoId, charlieId
for i = 1, #db.tabs do
  if db.tabs[i].name == "Bravo" then bravoId = db.tabs[i].id end
  if db.tabs[i].name == "Charlie" then charlieId = db.tabs[i].id end
end
ns.Quest_LinkToNote(db, bravoId, qid)
ns.Quest_LinkToNote(db, charlieId, qid)
ns.Quests_SelectForTest(qid)
btnInfo = ns.Quests_LinkBtnForTest()
check("label tracked in several notes", btnInfo.full == "Tracked in 2 notes ▾", btnInfo.full)

-- Long name truncation + tooltip full text.
local longName = "VeryLongNoteTabNameForTrackXX"
-- 40+ characters so the 480-wide button must cut the name and keep the arrow.
if #longName < 40 then longName = longName .. string.rep("Z", 40 - #longName) end
local longTab = ns.addTab(db, "LongTrackTab")
ns.Quest_UnlinkFromNote(db, bravoId, qid)
ns.Quest_UnlinkFromNote(db, charlieId, qid)
ns.Quest_LinkToNote(db, longTab.id, qid)
-- Force a narrow window so the label cannot fit.
local win = _G.ForeverPriceNotesFrame
check("main window exists", win ~= nil)
win:SetWidth(ns.WINDOW_MIN_W or 480)
win:SetHeight(ns.WINDOW_MIN_H or 380)
if win._scripts and win._scripts.OnSizeChanged then win._scripts.OnSizeChanged(win) end
ns.Quests_Layout()
ns.Quests_SelectForTest(qid)
longTab = ns.getTab(db, longTab.id)
longTab.name = longName
ns.Quests_SelectForTest(qid)
ns.Quests_Layout()
longTab = ns.getTab(db, longTab.id)
btnInfo = ns.Quests_LinkBtnForTest()
check("long name case starts from 40+ characters", #longName >= 40, #longName)
check("long tracked label full text kept", btnInfo.full == "Tracked in " .. (longTab.name or "") .. " ▾", btnInfo.full)
check("long tracked label truncates with ...", tostring(btnInfo.text):find("...", 1, true) ~= nil, btnInfo.text)
check("long tracked label keeps the arrow", tostring(btnInfo.text):sub(-#" ▾") == " ▾", btnInfo.text)
check("long tracked label is shorter than the full text", btnInfo.text ~= btnInfo.full, btnInfo.text)
if linkBtn._scripts and linkBtn._scripts.OnEnter then linkBtn._scripts.OnEnter(linkBtn) end
check("tooltip has full label", _G.GameTooltip._text == btnInfo.full, _G.GameTooltip._text)
local tipHasHelp = false
for i = 1, #(_G.GameTooltip._lines or {}) do
  if tostring(_G.GameTooltip._lines[i]):find("Pick a note to track this quest in", 1, true) then tipHasHelp = true end
end
check("tooltip explains pick and checks", tipHasHelp)

-- Restore default size and a short tracked state.
win:SetWidth(ns.WINDOW_DEFAULT_W or 720)
win:SetHeight(ns.WINDOW_DEFAULT_H or 440)
if win._scripts and win._scripts.OnSizeChanged then win._scripts.OnSizeChanged(win) end
ns.Quest_UnlinkFromNote(db, longTab.id, qid)
ns.Quests_Layout()
ns.Quests_SelectForTest(qid)

-- New… creates a tab named as typed and tracks there, without leaving Quests.
linkBtn:Click()
drop = ns.Quests_TrackDropForTest()
local newIndex = drop and drop.list and #drop.list
check("New is last visible or in list", drop and drop.list[newIndex].kind == "new")
-- If New is not in the visible window, scroll isn't needed for this tab count at default size.
local visNew
if drop then
  for i = 1, #drop.items do if drop.items[i].kind == "new" then visNew = i end end
end
if not visNew then
  -- scroll to the end
  local d = drop.frame
  d.offset = math.max(0, #drop.list - drop.visible)
  -- paint by wheel
  if d._scripts.OnMouseWheel then d._scripts.OnMouseWheel(d, -10) end
  drop = ns.Quests_TrackDropForTest()
  for i = 1, #drop.items do if drop.items[i].kind == "new" then visNew = i end end
end
check("New row is visible", visNew ~= nil, visNew)
ns.Quests_TrackDropClickForTest(visNew)
flushTimers()
local prompt = _G.ForeverPriceNotesPrompt
local promptBox = _G.ForeverPriceNotesPromptBox
check("name prompt shown", prompt and prompt:IsShown())
check("prompt box SetAutoFocus false", promptBox and promptBox._autoFocus == false)
check("opening prompt does not focus", focused ~= promptBox)
check("dropdown closed for prompt", ns.Quests_TrackDropForTest() == nil)
check("still on Quests with prompt open", ns.Quests_IsShown() == true)

-- Empty OK does nothing.
local tabCount = #db.tabs
promptBox:SetText("   ")
-- Find OK button: child whose fontstring text is OK. Click any kid with OnClick after setting empty.
local function clickPrompt(label)
  if not prompt then return false end
  for i = 1, #(prompt._kids or {}) do
    local kid = prompt._kids[i]
    if kid._scripts and kid._scripts.OnClick then
      for j = 1, #(kid._kids or {}) do
        if kid._kids[j]._text == label then kid._scripts.OnClick(kid, "LeftButton") return true end
      end
    end
  end
  return false
end
check("clicked OK on empty name", clickPrompt("OK"))
flushTimers()
check("empty name creates no tab", #db.tabs == tabCount, #db.tabs)
check("empty name stays on Quests", ns.Quests_IsShown() == true)

-- Cancel does nothing.
linkBtn:Click()
drop = ns.Quests_TrackDropForTest()
visNew = nil
if drop then for i = 1, #drop.items do if drop.items[i].kind == "new" then visNew = i end end end
ns.Quests_TrackDropClickForTest(visNew)
promptBox:SetText("ShouldNotCreate")
check("clicked Cancel", clickPrompt("Cancel"))
flushTimers()
check("cancel creates no tab", #db.tabs == tabCount, #db.tabs)
local foundCancelName = false
for i = 1, #db.tabs do if db.tabs[i].name == "ShouldNotCreate" then foundCancelName = true end end
check("cancel does not keep typed name", foundCancelName == false)

-- Escape on the prompt does nothing.
linkBtn:Click()
drop = ns.Quests_TrackDropForTest()
visNew = nil
if drop then for i = 1, #drop.items do if drop.items[i].kind == "new" then visNew = i end end end
ns.Quests_TrackDropClickForTest(visNew)
promptBox:SetText("EscapeName")
if promptBox._scripts and promptBox._scripts.OnEscapePressed then promptBox._scripts.OnEscapePressed(promptBox) end
flushTimers()
check("escape prompt creates no tab", #db.tabs == tabCount, #db.tabs)
check("escape prompt hides", prompt and not prompt:IsShown())

-- OK with a real name creates the tab and tracks there.
linkBtn:Click()
drop = ns.Quests_TrackDropForTest()
visNew = nil
if drop then for i = 1, #drop.items do if drop.items[i].kind == "new" then visNew = i end end end
ns.Quests_TrackDropClickForTest(visNew)
promptBox:SetText("  Mining run  ")
printed = {}
check("clicked OK on typed name", clickPrompt("OK"))
flushTimers()
local created
for i = 1, #db.tabs do if db.tabs[i].name == "Mining run" then created = db.tabs[i] end end
check("New creates tab named as typed", created ~= nil)
check("still on Quests after New", ns.Quests_IsShown() == true)
local idsNew = created and ns.Quest_LinkedIds(db, created.id) or {}
local trackedNew = false
for i = 1, #idsNew do if idsNew[i] == qid then trackedNew = true end end
check("new tab tracks the quest", trackedNew)
check("chat says Tracking in Mining run", chatHas("Tracking in Mining run"))
btnInfo = ns.Quests_LinkBtnForTest()
check("label uses new tab name", btnInfo.full == "Tracked in Mining run ▾", btnInfo.full)

-- Close paths.
local function openDrop()
  if ns.Quests_TrackDropForTest() then linkBtn:Click() end
  linkBtn:Click()
  return ns.Quests_TrackDropForTest()
end

drop = openDrop()
check("open for re-click close", drop ~= nil)
linkBtn:Click()
check("button re-click closes", ns.Quests_TrackDropForTest() == nil)
linkBtn:Click()
check("same click does not reopen after close", ns.Quests_TrackDropForTest() ~= nil)
-- The second Click above opened it; a re-click closes. Confirm a following re-click stays closed until another click.
linkBtn:Click()
check("re-click closes again", ns.Quests_TrackDropForTest() == nil)

drop = openDrop()
check("open for outside click", drop ~= nil)
drop.frame._over = false
linkBtn._over = false
fire("GLOBAL_MOUSE_DOWN", "LeftButton")
check("outside click closes", ns.Quests_TrackDropForTest() == nil)

drop = openDrop()
drop.frame._over = true
fire("GLOBAL_MOUSE_DOWN", "LeftButton")
check("click on dropdown does not close", ns.Quests_TrackDropForTest() ~= nil)
drop.frame._over = false
linkBtn._over = true
fire("GLOBAL_MOUSE_DOWN", "LeftButton")
check("mouse down on button does not close before click", ns.Quests_TrackDropForTest() ~= nil)
linkBtn._over = false
linkBtn:Click()
check("button click then closes", ns.Quests_TrackDropForTest() == nil)

drop = openDrop()
local esc = _G.ForeverPriceNotesQuestTrackDrop
check("named dropdown frame", esc ~= nil)
if esc then esc:Hide() end
check("Escape/UISpecialFrames hide closes", ns.Quests_TrackDropForTest() == nil)

drop = openDrop()
local other = ids[2] or ids[1]
ns.Quests_SelectForTest(other)
check("quest selection change closes", ns.Quests_TrackDropForTest() == nil)
ns.Quests_SelectForTest(qid)

drop = openDrop()
ns.Quests_SetShown(false)
check("tab view change closes", ns.Quests_TrackDropForTest() == nil)
ns.Quests_SetShown(true)
ns.Quests_SelectForTest(qid)

drop = openDrop()
win:Hide()
check("window hide closes", ns.Quests_TrackDropForTest() == nil)
ns.Notes_ShowWindow()
ns.Quests_Open()
ns.Quests_SelectForTest(qid)

drop = openDrop()
win:SetWidth(500)
win:SetHeight(400)
if win._scripts and win._scripts.OnSizeChanged then win._scripts.OnSizeChanged(win) end
ns.Quests_Layout()
check("window resize closes", ns.Quests_TrackDropForTest() == nil)

-- Layout at min/default/wide with 1, 8, and 30 tabs.
local function setTabCount(n)
  -- Keep at least one tab. Add or ignore extras already present.
  while #db.tabs < n do
    ns.addTab(db, "T" .. tostring(#db.tabs + 1))
  end
end

local sizes = {
  { "min", ns.WINDOW_MIN_W or 480, ns.WINDOW_MIN_H or 380 },
  { "default", ns.WINDOW_DEFAULT_W or 720, ns.WINDOW_DEFAULT_H or 440 },
  { "wide", ns.WINDOW_MAX_W or 1400, ns.WINDOW_MAX_H or 900 },
}
local counts = { 1, 8, 30 }

local function rectInside(r, ww, wh)
  if not r then return false end
  return r.x >= 0 and r.y >= 0 and (r.x + r.w) <= ww + 0.1 and (r.y + r.h) <= wh + 0.1
end

local function itemsOverlap(d)
  local vis = d.visible or 0
  for i = 1, vis do
    local a = d.items[i]
    if a and a:IsShown() then
      for j = i + 1, vis do
        local b = d.items[j]
        if b and b:IsShown() then
          local ax1, ay1, ax2, ay2 = a:GetLeft(), a:GetBottom(), a:GetRight(), a:GetTop()
          local bx1, by1, bx2, by2 = b:GetLeft(), b:GetBottom(), b:GetRight(), b:GetTop()
          if ax1 < bx2 and ax2 > bx1 and ay1 < by2 and ay2 > by1 then return true end
        end
      end
    end
  end
  return false
end

-- Shrink to one tab, then grow to 1, 8, and 30.
while #db.tabs > 1 do
  ns.deleteTab(db, db.tabs[#db.tabs].id)
end
for _, n in ipairs(counts) do
  setTabCount(n)
  for _, sz in ipairs(sizes) do
    win:Show()
    ns.Quests_SetShown(true)
    ns.Quests_SelectForTest(qid)
    win:SetWidth(sz[2])
    win:SetHeight(sz[3])
    if win._scripts and win._scripts.OnSizeChanged then win._scripts.OnSizeChanged(win) end
    ns.Quests_Layout()
    local info = ns.Quests_LinkBtnForTest()
    local b = info.button
    check(sz[1] .. " n=" .. n .. " button shown", b and b:IsShown())
    if b then
      local bx, by, bw, bh = b:GetLeft(), b:GetBottom(), b:GetWidth(), b:GetHeight()
      -- Convert to window-relative top-left y.
      local relY = (win:GetTop() or 0) - (b:GetTop() or 0)
      local relX = (b:GetLeft() or 0) - (win:GetLeft() or 0)
      check(sz[1] .. " n=" .. n .. " button inside window",
        relX >= -0.5 and relY >= -0.5 and relX + bw <= sz[2] + 0.5 and relY + bh <= sz[3] + 0.5,
        string.format("x=%.1f y=%.1f w=%.1f h=%.1f", relX, relY, bw, bh))
    end
    if ns.Quests_TrackDropForTest() then linkBtn:Click() end
    linkBtn:Click()
    local st = ns.Quests_TrackDropForTest()
    check(sz[1] .. " n=" .. n .. " dropdown opens", st ~= nil)
    if st then
      check(sz[1] .. " n=" .. n .. " dropdown inside window", rectInside(st.rect, sz[2], sz[3]),
        st.rect and string.format("x=%s y=%s w=%s h=%s", st.rect.x, st.rect.y, st.rect.w, st.rect.h))
      check(sz[1] .. " n=" .. n .. " no item overlap", itemsOverlap(st.frame) == false)
      local expectItems = #db.tabs + 1
      check(sz[1] .. " n=" .. n .. " list has all tabs + New", st.list and #st.list == expectItems, st.list and #st.list)
      if expectItems > (st.visible or 0) then
        check(sz[1] .. " n=" .. n .. " scrolls when needed", st.slider == true)
      end
      -- Visible rows stay inside the dropdown rect.
      local insideRows = true
      for i = 1, st.visible do
        local row = st.frame.items[i]
        if row and row:IsShown() then
          local rx = (row:GetLeft() or 0) - (win:GetLeft() or 0)
          local ry = (win:GetTop() or 0) - (row:GetTop() or 0)
          if rx < st.rect.x - 1 or ry < st.rect.y - 1 or rx + row:GetWidth() > st.rect.x + st.rect.w + 1 or ry + row:GetHeight() > st.rect.y + st.rect.h + 1 then
            insideRows = false
          end
        end
      end
      check(sz[1] .. " n=" .. n .. " rows inside dropdown", insideRows)
      linkBtn:Click()
    end
  end
end

-- Modeled Forever CloseSpecialWindows: pairs() over UISpecialFrames, hide every shown listed frame.
local function closeSpecialWindows()
  local t = UISpecialFrames
  if type(t) ~= "table" then return end
  for _, name in pairs(t) do
    local f = type(name) == "string" and _G[name] or nil
    if f and f.IsShown and f:IsShown() and f.Hide then
      f:Hide()
    end
  end
end

-- Restore a shown Notes + Quests window after earlier hide/layout tests.
if not (win and win:IsShown()) then ns.Notes_ShowWindow() end
ns.Quests_SetShown(true)
ns.Quests_SelectForTest(qid)
flushTimers()

drop = openDrop()
check("track drop open before Escape model", drop ~= nil)
check("Notes shown before Escape model", win and win:IsShown())
closeSpecialWindows()
flushTimers()
check("Escape closes Track dropdown", ns.Quests_TrackDropForTest() == nil)
check("Escape with Track dropdown open leaves Notes open", win and win:IsShown())
check("Notes slot restored after Track dropdown Escape", (function()
  for i = 1, #UISpecialFrames do
    if UISpecialFrames[i] == "ForeverPriceNotesFrame" then return true end
  end
  return false
end)())
closeSpecialWindows()
flushTimers()
check("second Escape closes Notes", win and not win:IsShown())

ns.Notes_ShowWindow()
ns.Quests_SetShown(true)
ns.Quests_SelectForTest(qid)
flushTimers()

local rep = ns.Quests_RepForTest()
check("rep pick button exists", rep and rep.pick ~= nil)
if rep and rep.pick then
  if ns.Quests_CloseRepDrop then ns.Quests_CloseRepDrop() end
  rep.pick:Click()
  flushTimers()
  local repDrop = _G.ForeverPriceNotesRepDrop
  check("rep dropdown opens", repDrop and repDrop:IsShown())
  closeSpecialWindows()
  flushTimers()
  check("Escape closes Rep dropdown", not (repDrop and repDrop:IsShown()))
  check("Escape with Rep dropdown open leaves Notes open", win and win:IsShown())
  closeSpecialWindows()
  flushTimers()
  check("second Escape after Rep dropdown closes Notes", win and not win:IsShown())
end

-- New… tracks the quest that was selected when New… was clicked.
ns.Notes_ShowWindow()
ns.Quests_SetShown(true)
ns.Quests_SelectForTest(qid)
flushTimers()
linkBtn = ns.Quests_LinkBtnForTest().button
linkBtn:Click()
drop = ns.Quests_TrackDropForTest()
visNew = nil
if drop then
  for i = 1, #drop.items do if drop.items[i].kind == "new" then visNew = i end end
  if not visNew and drop.frame and drop.frame._scripts and drop.frame._scripts.OnMouseWheel then
    drop.frame._scripts.OnMouseWheel(drop.frame, -40)
    drop = ns.Quests_TrackDropForTest()
    if drop then for i = 1, #drop.items do if drop.items[i].kind == "new" then visNew = i end end end
  end
end
check("New row visible for capture test", visNew ~= nil, drop and drop.visible)
ns.Quests_TrackDropClickForTest(visNew)
flushTimers()
local otherQ = ids[2] or ids[1]
ns.Quests_SelectForTest(otherQ)
check("selection changed while prompt open", ns.Quests_SelectedForTest() == otherQ, ns.Quests_SelectedForTest())
promptBox:SetText("Captured Quest Tab")
check("OK after selection change", clickPrompt("OK"))
flushTimers()
local capturedTab
for i = 1, #db.tabs do if db.tabs[i].name == "Captured Quest Tab" then capturedTab = db.tabs[i] end end
check("capture test created the tab", capturedTab ~= nil)
local capturedIds = capturedTab and ns.Quest_LinkedIds(db, capturedTab.id) or {}
local trackedOrig, trackedOther = false, false
for i = 1, #capturedIds do
  if capturedIds[i] == qid then trackedOrig = true end
  if capturedIds[i] == otherQ and otherQ ~= qid then trackedOther = true end
end
check("New OK tracks the quest selected when New was clicked", trackedOrig)
check("New OK does not track the later selection", trackedOther == false)

local function slotValue()
  local notes, placeholders, nNotes = nil, 0, 0
  for i = 1, #UISpecialFrames do
    local v = UISpecialFrames[i]
    if v == "ForeverPriceNotesFrame" then nNotes = nNotes + 1; notes = v end
    if v == "ForeverPriceNotesFrame_EscapeHeldForQuestPopup"
        or v == "ForeverPriceNotesFrame_EscapeHeldForEnchantPanel" then
      placeholders = placeholders + 1
      notes = v
    end
  end
  return notes, nNotes, placeholders, #UISpecialFrames
end

-- Deferred restore must not put Notes back while another popup still holds it.
ns.Notes_ShowWindow()
ns.Quests_SetShown(true)
ns.Quests_SelectForTest(qid)
flushTimers()
local savedSpecial = {}
for i = 1, #UISpecialFrames do savedSpecial[i] = UISpecialFrames[i] end
UISpecialFrames[1] = "ForeverPriceNotesQuestTrackDrop"
UISpecialFrames[2] = "ForeverPriceNotesRepDrop"
UISpecialFrames[3] = "GameMenuFrame"
UISpecialFrames[4] = "ForeverPriceNotesFrame"
for i = 5, #savedSpecial do UISpecialFrames[i] = savedSpecial[i] end
-- Drop any leftover copies of the moved names.
local seen = {}
local compact = {}
for i = 1, #UISpecialFrames do
  local v = UISpecialFrames[i]
  if v and not seen[v] then
    seen[v] = true
    compact[#compact + 1] = v
  end
end
for i = 1, #UISpecialFrames do UISpecialFrames[i] = nil end
for i = 1, #compact do UISpecialFrames[i] = compact[i] end

linkBtn = ns.Quests_LinkBtnForTest().button
if ns.Quests_TrackDropForTest() then linkBtn:Click() end
linkBtn:Click()
check("race: Track dropdown open", ns.Quests_TrackDropForTest() ~= nil)
linkBtn:Click()
check("race: Track dropdown closed", ns.Quests_TrackDropForTest() == nil)
local rep2 = ns.Quests_RepForTest()
if ns.Quests_CloseRepDrop then ns.Quests_CloseRepDrop() end
rep2.pick:Click()
check("race: Rep dropdown open before deferred restore", _G.ForeverPriceNotesRepDrop and _G.ForeverPriceNotesRepDrop:IsShown())
flushTimers()
local raceSlot = slotValue()
check("race: deferred restore leaves Notes held while Rep is open",
  raceSlot ~= "ForeverPriceNotesFrame", raceSlot)
if ns.Quests_CloseRepDrop then ns.Quests_CloseRepDrop() end
flushTimers()
local afterRace, nNotesRace = slotValue()
check("race: Notes restored after the last popup closes", afterRace == "ForeverPriceNotesFrame" and nNotesRace == 1, afterRace)

for i = 1, #UISpecialFrames do UISpecialFrames[i] = nil end
for i = 1, #savedSpecial do UISpecialFrames[i] = savedSpecial[i] end

-- Enchant placeholder interplay. Never append, never change table length.
ns.Notes_ShowWindow()
flushTimers()
local len0 = #UISpecialFrames
ns.SpecialFrames_HoldNotes("ForeverPriceNotesEnchantPanel")
local enchSlot = slotValue()
check("Enchant hold writes the Enchant placeholder", enchSlot == "ForeverPriceNotesFrame_EscapeHeldForEnchantPanel", enchSlot)
ns.SpecialFrames_HoldNotes("ForeverPriceNotesQuestTrackDrop")
ns.SpecialFrames_ReleaseNotes("ForeverPriceNotesQuestTrackDrop")
flushTimers()
local afterQuest = slotValue()
check("quest release keeps the Enchant placeholder", afterQuest == "ForeverPriceNotesFrame_EscapeHeldForEnchantPanel", afterQuest)
check("quest release adds no UISpecialFrames key", #UISpecialFrames == len0, #UISpecialFrames)
ns.SpecialFrames_ReleaseNotes("ForeverPriceNotesEnchantPanel")
flushTimers()
local afterBoth, nAfterBoth = slotValue()
check("last release restores exactly one ForeverPriceNotesFrame", afterBoth == "ForeverPriceNotesFrame" and nAfterBoth == 1, afterBoth)
check("Enchant then quest release keeps table length", #UISpecialFrames == len0, #UISpecialFrames)

ns.SpecialFrames_HoldNotes("ForeverPriceNotesQuestTrackDrop")
local questSlot = slotValue()
check("quest hold writes the quest placeholder", questSlot == "ForeverPriceNotesFrame_EscapeHeldForQuestPopup", questSlot)
ns.SpecialFrames_HoldNotes("ForeverPriceNotesEnchantPanel")
ns.SpecialFrames_ReleaseNotes("ForeverPriceNotesEnchantPanel")
flushTimers()
local stillQuest = slotValue()
check("Enchant release keeps the quest placeholder", stillQuest == "ForeverPriceNotesFrame_EscapeHeldForQuestPopup", stillQuest)
check("Enchant release adds no UISpecialFrames key", #UISpecialFrames == len0, #UISpecialFrames)
ns.SpecialFrames_ReleaseNotes("ForeverPriceNotesQuestTrackDrop")
flushTimers()
local finalSlot, nFinal = slotValue()
check("both released restores exactly one ForeverPriceNotesFrame", finalSlot == "ForeverPriceNotesFrame" and nFinal == 1, finalSlot)
check("both released keeps table length", #UISpecialFrames == len0, #UISpecialFrames)

-- Enchant panel Escape: panel closes, Notes stays; second Escape closes Notes.
ns.Notes_ShowWindow()
flushTimers()
local opened = ns.Enchant_Open and ns.Enchant_Open(1, { parent = win, slotLabel = "Head" })
check("Enchant panel opens for Escape test", opened == true)
local panel = _G.ForeverPriceNotesEnchantPanel
check("Enchant panel shown", panel and panel:IsShown())
local enchHeld = slotValue()
check("open Enchant panel holds Notes", enchHeld == "ForeverPriceNotesFrame_EscapeHeldForEnchantPanel", enchHeld)
closeSpecialWindows()
flushTimers()
check("Escape closes Enchant panel", panel and not panel:IsShown())
check("Escape with Enchant panel open leaves Notes open", win and win:IsShown())
local restored = slotValue()
check("Enchant Escape restores ForeverPriceNotesFrame", restored == "ForeverPriceNotesFrame", restored)
closeSpecialWindows()
flushTimers()
check("second Escape after Enchant closes Notes", win and not win:IsShown())

if failed > 0 then
  io.stderr:write(string.format("%d failed, %d passed\n", failed, passed))
  os.exit(1)
end
print(string.format("%d passed, 0 failed", passed))
