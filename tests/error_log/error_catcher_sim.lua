-- Notes 0.19.4 error catcher check. Usage: lua5.1 error_catcher_sim.lua --addon <ForeverPriceNotes dir>
-- Loads ErrorLogLogic.lua and ErrorLog.lua into a stubbed client and covers the
-- Claude PR #12 review fixes. Prints FAIL lines; exit 1 on any failure.
local ADDON
for i = 1, #arg do if arg[i] == "--addon" then ADDON = arg[i + 1] end end
ADDON = ADDON or "ForeverPriceNotes"

local fails, passes = 0, 0
local function ok(kind, cond, msg)
  if cond then passes = passes + 1 else fails = fails + 1; print("FAIL [" .. kind .. "] " .. tostring(msg)) end
end

-- ---------------------------------------------------------------- client stubs
local frames = {}
local chat = {}
local timers = {}
local currentHandler = function() end
local blizzardHandler = currentHandler

local function region()
  local r = { shown = true, text = "", w = 0, h = 0, wrap = true, points = {} }
  local function fireShowHide(self, event)
    if self.scripts and self.scripts[event] then self.scripts[event](self) end
    for i = 1, #frames do
      local child = frames[i]
      if child.parent == self and child.shown then fireShowHide(child, event) end
    end
  end
  function r:Show()
    local wasVisible = self:IsVisible()
    self.shown = true
    if not wasVisible and self:IsVisible() then fireShowHide(self, "OnShow") end
  end
  function r:Hide()
    local wasVisible = self:IsVisible()
    self.shown = false
    if wasVisible then fireShowHide(self, "OnHide") end
  end
  function r:IsShown() return self.shown end
  function r:IsVisible()
    if not self.shown then return false end
    if self.parent and self.parent.IsVisible then return self.parent:IsVisible() end
    return true
  end
  function r:SetText(t) self.text = t or "" end
  function r:GetText() return self.text end
  function r:GetStringWidth() return #(tostring(self.text or "")) * 6 end
  -- Relative point on `rel`, origin at the parent's bottom-left (WoW y-up).
  local function relPointXY(rel, relPoint)
    relPoint = relPoint or "CENTER"
    local w = (rel and rel.GetWidth and rel:GetWidth()) or 0
    local h = (rel and rel.GetHeight and rel:GetHeight()) or 0
    local x, y = 0, 0
    if relPoint:find("RIGHT", 1, true) then x = w
    elseif not relPoint:find("LEFT", 1, true) then x = w / 2 end
    if relPoint:find("TOP", 1, true) then y = h
    elseif not relPoint:find("BOTTOM", 1, true) then y = h / 2 end
    return x, y
  end
  local function anchoredWidth(self)
    local pts = self.points or {}
    local leftA = pts.TOPLEFT or pts.LEFT or pts.BOTTOMLEFT
    local rightA = pts.TOPRIGHT or pts.RIGHT or pts.BOTTOMRIGHT
    if not (leftA and rightA and leftA.rel and rightA.rel) then return nil end
    local lx = relPointXY(leftA.rel, leftA.relPoint)
    local rx = relPointXY(rightA.rel, rightA.relPoint)
    local w = (rx + (rightA.x or 0)) - (lx + (leftA.x or 0))
    if w > 0 then return w end
    return nil
  end
  local function anchoredHeight(self)
    local pts = self.points or {}
    local topA = pts.TOPLEFT or pts.TOP or pts.TOPRIGHT
    local botA = pts.BOTTOMLEFT or pts.BOTTOM or pts.BOTTOMRIGHT
    if not (topA and botA and topA.rel and botA.rel) then return nil end
    local _, ty = relPointXY(topA.rel, topA.relPoint)
    local _, by = relPointXY(botA.rel, botA.relPoint)
    local h = (ty + (topA.y or 0)) - (by + (botA.y or 0))
    if h > 0 then return h end
    return nil
  end
  function r:SetPoint(point, a, b, c, d)
    point = point or "CENTER"
    local rel, relPoint, x, y
    if type(a) == "table" then
      rel = a
      if type(b) == "string" then
        relPoint, x, y = b, c or 0, d or 0
      elseif type(b) == "number" then
        relPoint, x, y = point, b, c or 0
      else
        relPoint, x, y = point, 0, 0
      end
    elseif type(a) == "string" then
      rel, relPoint, x, y = self.parent, a, b or 0, c or 0
    elseif type(a) == "number" then
      rel, relPoint, x, y = self.parent, point, a, b or 0
    else
      rel, relPoint, x, y = self.parent, point, 0, 0
    end
    self.points = self.points or {}
    self.points[point] = { rel = rel, relPoint = relPoint, x = x or 0, y = y or 0, point = point }
  end
  function r:SetAllPoints(rel)
    rel = rel or self.parent
    self.points = {}
    if rel then
      self:SetPoint("TOPLEFT", rel, "TOPLEFT", 0, 0)
      self:SetPoint("BOTTOMRIGHT", rel, "BOTTOMRIGHT", 0, 0)
    end
  end
  function r:ClearAllPoints() self.points = {} end
  function r:SetHeight(h) self.h = h end
  function r:SetWidth(w) self.w = w end
  function r:GetWidth()
    local aw = anchoredWidth(self)
    if aw then return aw end
    return self.w or 0
  end
  function r:GetHeight()
    local ah = anchoredHeight(self)
    if ah then return ah end
    return self.h or 0
  end
  function r:SetSize(w, h) self.w, self.h = w, h end
  function r:SetColorTexture() end
  function r:SetTexture() return true end
  function r:SetVertexColor() end
  function r:SetFontObject() end
  function r:SetJustifyH() end
  function r:SetTextColor() end
  function r:SetWordWrap(v) self.wrap = v and true or false end
  function r:EnableMouse() end
  function r:EnableMouseWheel() end
  function r:RegisterForClicks() end
  function r:SetFrameLevel() end
  function r:GetFrameLevel() return 1 end
  function r:SetAutoFocus(v) self.autoFocus = v and true or false end
  function r:SetFocus() self.focus = true end
  function r:ClearFocus() self.focus = false end
  function r:HasFocus() return self.focus == true end
  function r:HighlightText() end
  function r:SetCursorPosition() end
  function r:SetMultiLine() end
  function r:SetTextInsets() end
  function r:SetMaxLetters() end
  function r:SetScrollChild(c) self.scrollChild = c end
  function r:SetVerticalScroll(v) self.vscroll = v end
  function r:GetVerticalScroll() return self.vscroll or 0 end
  function r:GetVerticalScrollRange()
    local child = self.scrollChild
    local ch = (child and child.GetHeight and child:GetHeight()) or 0
    local h = self:GetHeight() or 0
    local range = ch - h
    if range < 0 then range = 0 end
    return range
  end
  function r:GetNumLines()
    local n = 1
    for _ in tostring(self.text or ""):gmatch("\n") do n = n + 1 end
    return n
  end
  function r:CreateTexture()
    local t = region(); t.parent = self; return t
  end
  function r:CreateFontString()
    local t = region(); t.parent = self; return t
  end
  function r:SetScript(name, fn) self.scripts = self.scripts or {}; self.scripts[name] = fn end
  function r:GetScript(name) return self.scripts and self.scripts[name] end
  function r:HookScript(name, fn)
    local prev = self:GetScript(name)
    self:SetScript(name, function(...)
      if prev then prev(...) end
      fn(...)
    end)
  end
  function r:RegisterEvent(ev) self.events = self.events or {}; self.events[ev] = true end
  function r:UnregisterEvent(ev) if self.events then self.events[ev] = nil end end
  return r
end

_G.CreateFrame = function(_, name, parent)
  local f = region()
  f.name, f.parent = name, parent
  f.vscroll = 0
  frames[#frames + 1] = f
  if name then _G[name] = f end
  if parent then
    parent.children = parent.children or {}
    parent.children[#parent.children + 1] = f
  end
  return f
end
_G.UIParent = region()
_G.UIParent:SetSize(1920, 1080)
_G.DEFAULT_CHAT_FRAME = { AddMessage = function(_, msg) chat[#chat + 1] = msg end }
_G.issecretvalue = function() return false end
_G.time = function() return 1700000000 end
_G.GetTime = function() return 100 end
_G.date = os.date
_G.debugstack = function() return "Stack:\nInterface/AddOns/OtherAddon/Other.lua:1: in function x" end
_G.seterrorhandler = function(h)
  local prev = currentHandler
  currentHandler = h
  return prev
end
_G.geterrorhandler = function() return currentHandler end
_G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }
_G.C_AddOns = { IsAddOnLoaded = function(name) return name == "!BugGrabber" and _G.BugGrabber ~= nil end }

local function flushTimers()
  local q = timers
  timers = {}
  for i = 1, #q do q[i]() end
end

local function fire(event, a1, a2)
  for i = 1, #frames do
    local f = frames[i]
    if f.events and f.events[event] and f.scripts and f.scripts.OnEvent then
      f.scripts.OnEvent(f, event, a1, a2)
    end
  end
end

local function named(name)
  return _G[name]
end

-- ---------------------------------------------------------------- load addon files
local ns = {}
assert(loadfile(ADDON .. "/Logic.lua"))("ForeverPriceNotes", ns)
assert(loadfile(ADDON .. "/LayoutPlan.lua"))("ForeverPriceNotes", ns)
assert(loadfile(ADDON .. "/ErrorLogLogic.lua"))("ForeverPriceNotes", ns)
assert(loadfile(ADDON .. "/ErrorLog.lua"))("ForeverPriceNotes", ns)

local L = ns.ErrorLogLogic
local E = ns.ErrorLog
ok("load", L and E and E.S, "ErrorLog modules loaded")
ok("toc-order", type(ns.Layout_ScrollParts) == "function", "LayoutPlan is available before Plan()")

-- Early error before SavedVariables / Init.
_G.ForeverPriceNotesDB = { errorLog = { on = true } }
E.Record("lua", "Interface/AddOns/EarlyAddon/Early.lua:3: early boom", "Stack:\nInterface/AddOns/EarlyAddon/Early.lua:3", nil)
ok("early", E.S.early and #E.S.early.entries == 1, "early error stored before Init")

ns.ErrorLog_Init({
  getDB = function() return _G.ForeverPriceNotesDB end,
  say = function() end,
})
ok("init-merge", #E.S.store.entries == 1 and E.S.early == nil, "Init merges early errors when capture is on")
ok("init-save", _G.ForeverPriceNotesDB.errorLog.saved and #_G.ForeverPriceNotesDB.errorLog.saved.entries == 1, "Init writes SavedVariables")

-- Build a fake Notes window, minimap button, and Errors tab.
local win = CreateFrame("Frame", "ForeverPriceNotesWin", UIParent)
win:SetSize(480, 380)
win:Show()
local minimapBtn = CreateFrame("Button", "ForeverPriceNotesMinimapButton", UIParent)
minimapBtn:SetSize(32, 32)
minimapBtn:Show()
ns.Views_ShowOnly = function() end
ns.Views_HideOthers = function() end
ns.Errors_CreateTab(win, { state = {} })
ns.Errors_Build(win, {
  getDB = function() return _G.ForeverPriceNotesDB end,
  layout = function() ns.Errors_Layout(78) end,
  say = function() end,
  showWindow = function() win:Show() end,
  onShownChanged = function() end,
})
local tab = named("ForeverPriceNotesErrorsTab")
ok("fpnLabel", tab and tab.fpnLabel and tostring(tab.fpnLabel:GetText()):find("^Errors"), "Errors tab sets fpnLabel")

ns.Errors_SetShown(true)
ns.Errors_Layout(78)
flushTimers()
local panel = named("ForeverPriceNotesErrorsPanel")
ok("panel", panel and panel:IsVisible(), "Errors panel is visible")

-- 1. Closed Notes window still alerts while shown stays true.
-- Reopening Notes on the Errors tab must clear the dot and reset alertSaid.
local function errorDotShown()
  local btn = named("ForeverPriceNotesMinimapButton")
  return btn and btn.fpnErrorDot and btn.fpnErrorDot.IsShown and btn.fpnErrorDot:IsShown()
end
win:Hide()
ok("closed-flag", ns.Errors_IsShown() == true, "closing Notes leaves the Errors shown flag true")
ok("closed-hidden", panel and not panel:IsVisible(), "Errors panel is not visible when Notes is closed")
chat = {}
E.S.alertSaid = false
E.S.alertPending = false
E.Record("lua", "Interface/AddOns/ClosedWin/Closed.lua:1: hidden window", "", nil)
ok("closed-alert", E.S.alertPending == true, "alert pending after error with Notes closed")
ok("closed-chat", chat[1] and chat[1]:find("<<check error log>>", 1, true), "chat alert printed with Notes closed")
ok("closed-dot", errorDotShown() == true, "red minimap dot shows after error with Notes closed")
ok("closed-said", E.S.alertSaid == true, "alertSaid is set after the first closed-window error")
win:Show()
ns.Errors_SetShown(true)
ns.Errors_Layout(78)
ok("reopen-visible", panel and panel:IsVisible(), "Errors panel is visible after Notes reopens")
ok("reopen-dot", errorDotShown() ~= true, "reopening Notes on the Errors tab clears the red dot")
ok("reopen-said", E.S.alertSaid == false, "reopening Notes resets alertSaid")
ok("reopen-pending", E.S.alertPending == false, "reopening Notes clears alertPending")
win:Hide()
chat = {}
E.Record("lua", "Interface/AddOns/ClosedWin/Closed.lua:2: second hidden window", "", nil)
ok("reclose-chat", #chat == 1 and chat[1]:find("<<check error log>>", 1, true), "a later closed-window error prints one new chat line")
ok("reclose-dot", errorDotShown() == true, "red dot returns for a later closed-window error")
win:Show()
ns.Errors_SetShown(true)
ns.Errors_Layout(78)

-- 2. Detail box: S.detailText is written first; programmatic SetText does not revert.
local longStack = "Stack:\n" .. string.rep("Interface/AddOns/LongAddon/Long.lua:9: in function foo\n", 40)
E.Record("lua", "Interface/AddOns/LongAddon/Long.lua:9: long stack", longStack, nil)
E.Record("lua", "Interface/AddOns/ShortAddon/Short.lua:2: short", "Stack:\nInterface/AddOns/ShortAddon/Short.lua:2", nil)
flushTimers()
ns.Errors_Layout(78)
local items = L.List(E.S.store, "session", "all")
ok("two-rows", #items >= 2, "session list has rows to click")
local shortId, longId
for _, e in ipairs(items) do
  if e.addon == "ShortAddon" then shortId = e.id end
  if e.addon == "LongAddon" then longId = e.id end
end
ok("ids", shortId and longId, "found short and long entries")

local edit = named("ForeverPriceNotesErrorsDetailEdit")
local detailScroll = named("ForeverPriceNotesErrorsDetailScroll")
-- click short then long through the row buttons if present; otherwise drive state through refresh after select via Record order
-- Use the live select path: find a row with fpnId.
local function clickId(id)
  for i = 1, #frames do
    local f = frames[i]
    if f.fpnId == id and f.scripts and f.scripts.OnClick then
      f.scripts.OnClick(f)
      return true
    end
  end
  return false
end
ok("click-short", clickId(shortId), "clicked short row")
ok("detail-short", E.S.detailText and E.S.detailText:find("short", 1, true), "detail text is the short entry")
local shortH = edit and edit:GetHeight() or 0
if detailScroll then detailScroll:SetVerticalScroll(40) end
ok("click-long", clickId(longId), "clicked long row")
ok("detail-long", E.S.detailText and E.S.detailText:find("long stack", 1, true), "detail text is the long entry")
ok("detail-not-reverted", edit and edit:GetText() == E.S.detailText, "edit box matches S.detailText after click")
local longH = edit and edit:GetHeight() or 0
ok("stack-height", longH > shortH, "long stack grows the detail edit height (" .. tostring(longH) .. " > " .. tostring(shortH) .. ")")
ok("scroll-reset", detailScroll and (detailScroll:GetVerticalScroll() or 0) == 0, "detail scroll resets to top on row click")

-- Programmatic SetText must not be rewritten by OnTextChanged.
if edit and edit.scripts and edit.scripts.OnTextChanged then
  edit:SetText("programmatic overwrite")
  edit.scripts.OnTextChanged(edit, false)
  ok("userinput-false", edit:GetText() == "programmatic overwrite", "OnTextChanged ignores programmatic SetText")
  edit:SetText("typed")
  edit.scripts.OnTextChanged(edit, true)
  ok("userinput-true", edit:GetText() == E.S.detailText, "OnTextChanged restores typed edits")
end
if edit and edit.scripts and edit.scripts.OnHide then
  edit:SetFocus()
  edit.scripts.OnHide(edit)
  ok("onhide-focus", edit:HasFocus() == false, "detail OnHide clears focus")
end

-- 4. Addon filter label comes from the 480 px layout plan.
E.Record("lua", "Interface/AddOns/ForeverQuestieHelperLongName/X.lua:1: x", "", nil)
flushTimers()
E.S.addon = "ForeverQuestieHelperLongName"
ns.Errors_Layout(78)
local plan = E.S.plan
local addonRect
if plan then
  for _, r in ipairs(plan.header) do if r.name == "addonFilter" then addonRect = r end end
end
ok("plan-480", plan and plan.w >= 200, "layout plan exists at 480 px window")
ok("plan-label", addonRect and addonRect.label and addonRect.label ~= ("Addon: ForeverQuestieHelperLongName"),
  "plan shortens the Addon label at 480 px: " .. tostring(addonRect and addonRect.label))
local filter = named("ForeverPriceNotesErrors_addonFilter")
ok("filter-label", addonRect and addonRect.label and filter and filter.fpnLabel and filter.fpnLabel:GetText() == addonRect.label,
  "refresh uses plan label, got " .. tostring(filter and filter.fpnLabel and filter.fpnLabel:GetText())
    .. " plan=" .. tostring(addonRect and addonRect.label))
ok("filter-wrap", filter and filter.fpnLabel and filter.fpnLabel.wrap == false, "header fontstring does not wrap")
ok("filter-width", filter and filter.fpnLabel and (filter.fpnLabel.w or 0) > 0, "header fontstring has an explicit width")
if filter and filter.scripts and filter.scripts.OnClick then
  filter.scripts.OnClick(filter, "LeftButton")
  local plan2 = E.S.plan
  local rect2
  if plan2 then
    for _, r in ipairs(plan2.header) do if r.name == "addonFilter" then rect2 = r end end
  end
  ok("cycle-layout", rect2 and filter.fpnLabel:GetText() == rect2.label, "cycleAddon re-layouts and keeps the plan label")
end

-- List scroll lower bound and filter reset.
local list = named("ForeverPriceNotesErrorsList")
if list and list.scripts and list.scripts.OnMouseWheel then
  list:SetVerticalScroll(10)
  list.scripts.OnMouseWheel(list, 1)
  ok("wheel-floor", (list:GetVerticalScroll() or 0) >= 0, "list mouse wheel does not scroll above 0")
  local range = (list.GetVerticalScrollRange and list:GetVerticalScrollRange()) or 0
  list:SetVerticalScroll(range)
  list.scripts.OnMouseWheel(list, -1)
  ok("wheel-ceil", (list:GetVerticalScroll() or 0) <= range, "list mouse wheel does not scroll past the last row")
end
if list then list:SetVerticalScroll(24) end
local sessionBtn = named("ForeverPriceNotesErrors_scopeSession")
if sessionBtn and sessionBtn.scripts and sessionBtn.scripts.OnClick then
  sessionBtn.scripts.OnClick(sessionBtn)
  ok("filter-scroll", (list:GetVerticalScroll() or 0) == 0, "filter reset sets list scroll to 0")
end

-- Empty stack on blocked / warning events.
local before = #E.S.store.entries
fire("ADDON_ACTION_BLOCKED", "TaintAddon", "CastSpell")
flushTimers()
local taint
for _, e in ipairs(E.S.store.entries) do if e.kind == "taint" then taint = e end end
ok("taint-stack", taint and (taint.stack or "") == "", "blocked action stores an empty stack")
fire("LUA_WARNING", 0, "something warned")
flushTimers()
local warn
for _, e in ipairs(E.S.store.entries) do if e.kind == "warning" and e.message == "something warned" then warn = e end end
ok("warn-stack", warn and (warn.stack or "") == "", "Lua warning stores an empty stack")
ok("event-added", #E.S.store.entries >= before, "event errors were recorded")

-- 6. Persist on logout, not on every record; refreshes coalesce.
local savedBefore = _G.ForeverPriceNotesDB.errorLog.saved
local nSaved = savedBefore and savedBefore.entries and #savedBefore.entries or 0
timers = {}
E.Record("lua", "Interface/AddOns/LaterSave/Later.lua:1: not yet saved", "", nil)
E.Record("lua", "Interface/AddOns/LaterSave/Later.lua:1: not yet saved", "", nil)
local nAfter = _G.ForeverPriceNotesDB.errorLog.saved and #_G.ForeverPriceNotesDB.errorLog.saved.entries or 0
ok("no-sync-save", nAfter == nSaved, "record does not rewrite SavedVariables")
ok("coalesce", #timers == 1, "two records queue one C_Timer refresh, got " .. tostring(#timers))
flushTimers()
fire("PLAYER_LOGOUT")
local foundLater = false
for _, e in ipairs((_G.ForeverPriceNotesDB.errorLog.saved or {}).entries or {}) do
  if e.message and e.message:find("not yet saved", 1, true) then foundLater = true end
end
ok("logout-save", foundLater, "PLAYER_LOGOUT writes the new error to SavedVariables")

ns.Errors_Slash("clear")
ok("clear-save", _G.ForeverPriceNotesDB.errorLog.saved and #_G.ForeverPriceNotesDB.errorLog.saved.entries == 0, "Clear writes an empty SavedVariables copy")

-- 5. !BugGrabber after Notes: do not restore Blizzard's handler over BugGrabber.
local notesHandler = E.Handler
ok("notes-handler", currentHandler == notesHandler, "Notes owns the error handler before BugGrabber")
local bugHandler = function() end
_G.BugGrabber = {}
seterrorhandler(bugHandler)
fire("ADDON_LOADED", "!BugGrabber")
ok("bug-keeps", currentHandler == bugHandler, "BugGrabber handler stays after ADDON_LOADED")
ok("bug-aside", E.S.steppedAside == true, "Notes steps aside when BugGrabber loads")
ok("bug-not-blizzard", currentHandler ~= blizzardHandler, "Blizzard handler was not restored over BugGrabber")

-- Restore a clean handler state for the Capture Off case: reload modules.
_G.BugGrabber = nil
currentHandler = blizzardHandler
frames = {}
timers = {}
chat = {}
ns = {}
_G.ForeverPriceNotesDB = { errorLog = { on = true } }
assert(loadfile(ADDON .. "/Logic.lua"))("ForeverPriceNotes", ns)
assert(loadfile(ADDON .. "/LayoutPlan.lua"))("ForeverPriceNotes", ns)
assert(loadfile(ADDON .. "/ErrorLogLogic.lua"))("ForeverPriceNotes", ns)
assert(loadfile(ADDON .. "/ErrorLog.lua"))("ForeverPriceNotes", ns)
E = ns.ErrorLog
E.Record("lua", "Interface/AddOns/OffAddon/Off.lua:1: should drop", "", nil)
ok("off-early", E.S.early and #E.S.early.entries == 1, "early error captured while DB still says on")
E.S.alertPending = true
E.S.alertSaid = true
_G.ForeverPriceNotesDB.errorLog.on = false
ns.ErrorLog_Init({ getDB = function() return _G.ForeverPriceNotesDB end, say = function() end })
ok("off-drop", E.S.early == nil, "Init drops S.early when Capture is Off")
local kept = false
for _, e in ipairs(E.S.store.entries) do
  if e.message and e.message:find("should drop", 1, true) then kept = true end
end
ok("off-not-merged", kept == false, "Capture Off does not merge early errors")
ok("off-ack", E.S.alertPending == false and E.S.alertSaid == false, "Capture Off acks the alert")

print(string.format("error_catcher_sim: %d passed, %d failed", passes, fails))
if fails > 0 then os.exit(1) end
