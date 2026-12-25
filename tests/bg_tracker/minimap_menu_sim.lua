
-- Notes 0.18.0 minimap right-click menu check (Tim, 19 Dec 2026: "I want to right click the Notes
-- mini map icon, and see the option to turn on/off bg tracker").
-- Usage: lua5.1 minimap_menu_sim.lua --addon <ForeverPriceNotes dir>
-- Loads the whole addon from its TOC. Uses the shared check kit when present;
-- otherwise a self-contained stub in this folder, so the check runs standalone.
local function kitSim()
  -- ipairs() stops at a nil first slot, so an unset WOW_ADDON_CHECKS_ROOT
  -- would skip later roots. Walk the list by index instead.
  local roots = {
    os.getenv("WOW_ADDON_CHECKS_ROOT"),
    "/workspace/wow_addon_checks",
  }
  for i = 1, 2 do
    local root = roots[i]
    if type(root) == "string" and root ~= "" then
      local p = root .. "/lua/sim_common.lua"
      local f = io.open(p, "r")
      if f then f:close(); return p end
    end
  end
end
local here = (arg[0] or ""):match("^(.*)/[^/]+$") or "."
local kit = kitSim()
local C = dofile(kit or (here .. "/minimap_menu_stub.lua"))
local ADDON
for i = 1, #arg do if arg[i] == "--addon" then ADDON = arg[i + 1] end end
ADDON = ADDON or "ForeverPriceNotes"

local fails, passes = 0, 0
local function ok(kind, cond, msg)
  if cond then passes = passes + 1 else fails = fails + 1; print("FAIL [" .. kind .. "] " .. msg) end
end

local printed = {}
local ns, err = C.load({ folder = ADDON, client = function()
  local p = print
  print = function(...)
    local t = {}
    for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
    printed[#printed + 1] = table.concat(t, " ")
    p(...)
  end
end })
ok("load", ns ~= nil, "addon failed to load: " .. tostring(err))
if not ns then os.exit(1) end

local shift = false
_G.IsShiftKeyDown = function() return shift end
local over = {}
_G.MouseIsOver = function(f) return over[f] == true end
local cursor = { 1500, 900 }
_G.GetCursorPosition = function() return cursor[1], cursor[2] end
local screen = { 1920, 1080 }
_G.UIParent.GetWidth = function() return screen[1] end
_G.UIParent.GetHeight = function() return screen[2] end
_G.UIParent.GetEffectiveScale = function() return 1 end
local now = 100
_G.GetTime = function() return now end

local btn = _G.ForeverPriceNotesMinimapButton
ok("button", btn ~= nil and btn._scripts and btn._scripts.OnClick ~= nil, "Notes minimap button missing")
if not btn then os.exit(1) end
local DB = _G.ForeverPriceNotesDB

local function down(button) if btn._scripts.OnMouseDown then btn._scripts.OnMouseDown(btn, button) end end
local function click(button) btn._scripts.OnClick(btn, button) end
local function rightClick()
  C.deliver("GLOBAL_MOUSE_DOWN", "RightButton")
  down("RightButton")
  click("RightButton")
end
local function leftClick()
  C.deliver("GLOBAL_MOUSE_DOWN", "LeftButton")
  down("LeftButton")
  click("LeftButton")
end
local function menu() return _G.ForeverPriceNotesMinimapMenu end
local function menuShown() local m = menu(); return m ~= nil and m._shown == true end
local function rows()
  local out = {}
  local m = menu()
  if m then for _, k in ipairs(m._kids or {}) do if k._type == "Button" then out[#out + 1] = k end end end
  return out
end
local function rowById(id)
  for _, r in ipairs(rows()) do if r.fpnId == id then return r end end
end
local function label(id)
  local r = rowById(id)
  return r and r.fs and r.fs.GetText and r.fs:GetText() or nil
end
local function pick(id)
  local r = rowById(id)
  if r and r._scripts.OnClick then r._scripts.OnClick(r, "LeftButton") end
  return r ~= nil
end
local function gmdRegistered()
  for _, f in ipairs(C.Stubs.frames) do if f._events and f._events.GLOBAL_MOUSE_DOWN then return true end end
  return false
end
local function trackerShown() return DB.bgTracker and DB.bgTracker.shown == true end
local function trackerFrameShown() local f = _G.ForeverPriceNotesBGTracker; return f ~= nil and f._shown == true end
local function lastPrint() return printed[#printed] or "" end
local function leaveBtn()
  if btn._scripts.OnLeave then btn._scripts.OnLeave(btn) end
  if btn._hooks and btn._hooks.OnLeave then
    for _, h in ipairs(btn._hooks.OnLeave) do h(btn) end
  end
end

-- 1. Right-click opens our own menu with the BG Tracker option; the button stays visible.
ok("default_on", trackerShown(), "BG Tracker should start on")
rightClick()
ok("right_opens", menuShown(), "right-click on the Notes minimap button did not open the menu")
ok("right_keeps_button", btn._shown == true and DB.minimapHide ~= true, "right-click hid the minimap button instead of opening the menu")
ok("own_menu", menu() ~= nil and menu()._type == "Frame", "menu is not our own Frame")
ok("bg_option", label("bgtracker") == "BG Tracker: On", "BG Tracker option missing or wrong state: " .. tostring(label("bgtracker")))
ok("hide_option", label("hide") == "Hide minimap button", "old right-click action (hide button) not kept as a menu option: " .. tostring(label("hide")))
ok("edit_option", label("bgedit") == "Edit BG Tracker...", "Edit BG Tracker... option missing: " .. tostring(label("bgedit")))
local ids = {}
for _, r in ipairs(rows()) do ids[#ids + 1] = tostring(r.fpnId) end
ok("eight_rows", #rows() == 8 and ids[1] == "bgtracker" and ids[2] == "bgedit" and ids[3] == "hide"
  and ids[4] == "quests" and ids[5] == "bis" and ids[6] == "mining" and ids[7] == "errors" and ids[8] == "settings",
  "menu rows are " .. table.concat(ids, ","))
ok("menu_height", menu() and menu():GetHeight() == 172, "8-row menu height is " .. tostring(menu() and menu():GetHeight()) .. ", expected 172")
ok("strata", menu() and menu()._strata == "FULLSCREEN_DIALOG", "menu not on FULLSCREEN_DIALOG")
local special = 0
for _, v in ipairs(_G.UISpecialFrames or {}) do if v == "ForeverPriceNotesMinimapMenu" then special = special + 1 end end
ok("escape_close", special == 1, "menu listed in UISpecialFrames " .. special .. " times (Escape close)")
ok("outside_listen", gmdRegistered(), "GLOBAL_MOUSE_DOWN not registered while the menu is shown")

-- 2. Picking the BG Tracker option turns it off, closes the menu, uses the slash toggle path.
ok("bg_option", pick("bgtracker"), "BG Tracker row not found")
ok("toggle_off", not trackerShown(), "clicking the option did not turn BG Tracker off")
ok("toggle_off_frame", not trackerFrameShown(), "BG Tracker frame still shown after turning off from the menu")
ok("toggle_off_events", ns.BGTracker_RegisteredEvents and #ns.BGTracker_RegisteredEvents() == 0, "BG Tracker events still registered after turning off from the menu")
ok("toggle_chat", lastPrint():find("BG Tracker off.", 1, true) ~= nil, "toggle did not print the slash-path message: " .. lastPrint())
ok("closes_on_pick", not menuShown(), "menu stayed open after picking an option")
ok("outside_unlisten", not gmdRegistered(), "GLOBAL_MOUSE_DOWN still registered after the menu closed")

-- 3. Reopen shows Off; picking again turns it on.
rightClick()
ok("right_opens", menuShown(), "right-click did not reopen the menu")
ok("state_off_label", label("bgtracker") == "BG Tracker: Off", "menu does not show Off: " .. tostring(label("bgtracker")))
pick("bgtracker")
ok("toggle_on", trackerShown(), "clicking the option did not turn BG Tracker back on")
ok("toggle_on_frame", trackerFrameShown(), "BG Tracker frame not shown after turning on from the menu")
ok("closes_on_pick", not menuShown(), "menu stayed open after picking an option")

-- 4. The slash command and the menu agree (same state).
if _G.SlashCmdList and _G.SlashCmdList.FOREVERPRICENOTES then _G.SlashCmdList.FOREVERPRICENOTES("bgtracker off") end
ok("slash_off", not trackerShown(), "/pnotes bgtracker off did not turn it off")
rightClick()
ok("state_follows_slash", label("bgtracker") == "BG Tracker: Off", "menu state did not follow /pnotes bgtracker off: " .. tostring(label("bgtracker")))
pick("bgtracker")
ok("toggle_on", trackerShown(), "menu did not turn on a tracker turned off by slash")

-- 5. Second right-click on the button closes the menu and does not reopen it.
rightClick()
ok("right_opens", menuShown(), "menu did not open")
over[btn] = true
rightClick()
over[btn] = nil
ok("second_right_closes", not menuShown(), "second right-click on the button did not close the menu (reopened)")
rightClick()
down("RightButton")
click("RightButton")
ok("second_right_closes", not menuShown(), "second right-click (mouse down path) did not close the menu")
rightClick()
ok("right_opens", menuShown(), "right-click after closing did not open the menu again")

-- 5b. Right-press, drag off, release elsewhere: the next right-click must open the menu.
rightClick()
ok("right_opens", menuShown(), "menu did not open before drag-off")
over[btn] = true
C.deliver("GLOBAL_MOUSE_DOWN", "RightButton")
down("RightButton")
ok("second_right_closes", not menuShown(), "right-press did not close the menu before drag-off")
over[btn] = nil
leaveBtn()
C.deliver("GLOBAL_MOUSE_UP", "RightButton")
ok("drag_off_closed", not menuShown(), "menu reopened during drag-off release")
rightClick()
ok("drag_off_reopen", menuShown(), "right-click after drag-off did not open the menu")

-- 6. Outside click closes; a click inside the menu does not.
if menu() then over[menu()] = true end
C.deliver("GLOBAL_MOUSE_DOWN", "LeftButton")
if menu() then over[menu()] = nil end
ok("inside_click_keeps", menuShown(), "a mouse down inside the menu closed it")
C.deliver("GLOBAL_MOUSE_DOWN", "LeftButton")
ok("outside_closes", not menuShown(), "click outside did not close the menu")

-- 6b. 0.19.1: MouseIsOver can be missing or false while the cursor is still on the
-- menu. GLOBAL_MOUSE_DOWN must not hide the menu before LeftButtonUp OnClick.
-- Hover must update both harnesses: the fallback stub reads frame._over, and the
-- shared kit's MouseIsOver / IsMouseOver read C.model.mouseOver.
local function setFrameOver(f, on)
  if not f then return end
  on = on == true
  f._over = on
  if type(f.IsMouseOver) ~= "function" or f._fpnHoverPatched ~= true then
    f.IsMouseOver = function(self) return self._over == true end
    f._fpnHoverPatched = true
  end
  if type(C.model) == "table" then
    if on then
      C.model.mouseOver = f
    elseif C.model.mouseOver == f then
      C.model.mouseOver = nil
    end
  end
end
local function clearMenuOver()
  over = {}
  if type(C.model) == "table" then C.model.mouseOver = nil end
  local m = menu()
  if m then
    setFrameOver(m, false)
    m.GetRect = nil
  end
  for _, r in ipairs(rows()) do setFrameOver(r, false) end
end
local function setMenuRect()
  local m = menu()
  if not m then return end
  -- Menu is placed at the open cursor (1500, 900) as TOPLEFT; height is 172 (8 rows in 0.20.0).
  m.GetRect = function() return 1500, 728, 176, m:GetHeight() or 172 end
end
local function clickToggle(kind, setup)
  if not menuShown() then rightClick() end
  ok("right_opens", menuShown(), "menu did not open before " .. kind)
  local wasOn = trackerShown()
  local wantLabel = wasOn and "BG Tracker: On" or "BG Tracker: Off"
  ok("bg_option", label("bgtracker") == wantLabel, kind .. ": unexpected label " .. tostring(label("bgtracker")))
  clearMenuOver()
  setup()
  C.deliver("GLOBAL_MOUSE_DOWN", "LeftButton")
  ok("inside_click_keeps", menuShown(), kind .. ": GLOBAL_MOUSE_DOWN closed the menu before OnClick")
  ok("bg_option", pick("bgtracker"), kind .. ": BG Tracker row not found")
  ok("toggle", trackerShown() ~= wasOn, kind .. ": OnClick did not toggle BG Tracker")
  ok("toggle_chat", lastPrint():find(wasOn and "BG Tracker off." or "BG Tracker on.", 1, true) ~= nil,
    kind .. ": toggle did not print the slash-path message: " .. lastPrint())
  ok("closes_on_pick", not menuShown(), kind .. ": menu stayed open after picking an option")
  clearMenuOver()
  _G.MouseIsOver = function(f) return over[f] == true end
  cursor = { 1500, 900 }
end

clickToggle("MouseIsOver nil, menu IsMouseOver", function()
  _G.MouseIsOver = nil
  setFrameOver(menu(), true)
end)
clickToggle("MouseIsOver false, menu IsMouseOver", function()
  _G.MouseIsOver = function() return false end
  setFrameOver(menu(), true)
end)
clickToggle("MouseIsOver nil, row IsMouseOver", function()
  _G.MouseIsOver = nil
  setFrameOver(rowById("bgtracker"), true)
end)
clickToggle("MouseIsOver false, row IsMouseOver", function()
  _G.MouseIsOver = function() return false end
  setFrameOver(rowById("bgtracker"), true)
end)
clickToggle("MouseIsOver nil, cursor in GetRect", function()
  _G.MouseIsOver = nil
  setMenuRect()
  cursor = { 1510, 880 }
end)
clickToggle("MouseIsOver false, cursor in GetRect", function()
  _G.MouseIsOver = function() return false end
  setMenuRect()
  cursor = { 1510, 880 }
end)

-- Outside still closes when MouseIsOver is missing and the cursor is not in the menu.
if not menuShown() then rightClick() end
ok("right_opens", menuShown(), "menu did not open before outside-click with MouseIsOver nil")
clearMenuOver()
setMenuRect()
_G.MouseIsOver = nil
cursor = { 10, 10 }
C.deliver("GLOBAL_MOUSE_DOWN", "LeftButton")
ok("outside_closes", not menuShown(), "click outside did not close the menu when MouseIsOver was nil")
_G.MouseIsOver = function(f) return over[f] == true end
cursor = { 1500, 900 }
if menu() then menu().GetRect = nil end

-- 6c. UI scale: GetCursorPosition is in screen units; GetRect is in frame units.
-- A cursor inside the scaled rect must keep the menu open. A screen cursor that
-- would land inside the rect only if scale were ignored must close it.
if not menuShown() then rightClick() end
ok("right_opens", menuShown(), "menu did not open before UI scale checks")
clearMenuOver()
setMenuRect()
_G.MouseIsOver = nil
if menu() then menu().GetEffectiveScale = function() return 0.75 end end
cursor = { 1510 * 0.75, 880 * 0.75 }
C.deliver("GLOBAL_MOUSE_DOWN", "LeftButton")
ok("inside_click_keeps", menuShown(), "scaled inside cursor closed the menu")
if ns.MinimapMenu_Close then ns.MinimapMenu_Close() end
rightClick()
ok("right_opens", menuShown(), "menu did not reopen for unscaled-looking cursor")
clearMenuOver()
setMenuRect()
_G.MouseIsOver = nil
if menu() then menu().GetEffectiveScale = function() return 0.75 end end
cursor = { 1510, 880 }
C.deliver("GLOBAL_MOUSE_DOWN", "LeftButton")
ok("outside_closes", not menuShown(), "screen cursor that is inside only if unscaled did not close the menu")
_G.MouseIsOver = function(f) return over[f] == true end
cursor = { 1500, 900 }
if menu() then
  menu().GetRect = nil
  menu().GetEffectiveScale = function() return 1 end
end

-- 7. Escape (UISpecialFrames hides the frame) closes it and stops listening.
rightClick()
if menu() then menu():Hide() end
ok("escape_close", not menuShown() and not gmdRegistered(), "Escape hide did not close cleanly")

-- 8. Left-click still opens/closes notes and closes the menu; Shift+click still opens Gold sessions.
rightClick()
over[btn] = true
leftClick()
over[btn] = nil
local win = _G.ForeverPriceNotesFrame
ok("left_click", win ~= nil and win._shown == true, "left-click no longer opens the notes window")
ok("left_click_closes_menu", not menuShown(), "left-click on the button left the menu open")
rightClick()
ok("right_opens", menuShown(), "right-click after a left-click close did not reopen the menu")
if ns.MinimapMenu_Close then ns.MinimapMenu_Close() end
leftClick()
ok("left_click", win ~= nil and win._shown == false, "second left-click no longer closes the notes window")
shift = true
leftClick()
shift = false
local sess = _G.ForeverPriceNotesGoldSessionsPanel
ok("shift_click", sess ~= nil and sess._shown == true, "Shift+click no longer opens Gold sessions")

-- 9. "Hide minimap button" keeps the old right-click action.
rightClick()
pick("hide")
ok("hide_option", btn._shown == false and DB.minimapHide == true, "Hide minimap button did not hide the button")
ok("closes_on_pick", not menuShown(), "menu stayed open after Hide minimap button")
DB.minimapHide = false
btn:Show()

-- 10. Tooltip mentions the right-click menu.
local tip = {}
local gt = _G.GameTooltip
if gt then
  local oa, os_ = gt.AddLine, gt.SetText
  gt.AddLine = function(self, t, ...) tip[#tip + 1] = tostring(t); if oa then return oa(self, t, ...) end end
  gt.SetText = function(self, t, ...) tip[#tip + 1] = tostring(t); if os_ then return os_(self, t, ...) end end
  if btn._scripts.OnEnter then btn._scripts.OnEnter(btn) end
  gt.AddLine, gt.SetText = oa, os_
end
local tipText = table.concat(tip, " | ")
ok("tooltip", tipText:find("Right-click: menu", 1, true) ~= nil and tipText:find("BG Tracker", 1, true) ~= nil, "tooltip does not mention the right-click menu: " .. tipText)
ok("tooltip", tipText:find("Right-click: hide", 1, true) == nil, "tooltip still says right-click hides")
local tipHidden = 0
if gt then
  local oh = gt.Hide
  gt.Hide = function(self, ...)
    tipHidden = tipHidden + 1
    if oh then return oh(self, ...) end
  end
  if btn._scripts.OnEnter then btn._scripts.OnEnter(btn) end
  rightClick()
  gt.Hide = oh
end
ok("tooltip_hide", tipHidden >= 1, "GameTooltip:Hide was not called when the menu opened")
if ns.MinimapMenu_Close then ns.MinimapMenu_Close() end

-- 11. Menu stays on screen near the bottom-right corner.
cursor = { 1915, 5 }
rightClick()
local pt = menu() and menu()._points and menu()._points[1]
ok("clamped", pt ~= nil and type(pt[4]) == "number" and type(pt[5]) == "number"
  and pt[4] >= 0 and pt[4] + (menu():GetWidth() or 0) <= screen[1]
  and pt[5] <= screen[2] and pt[5] - (menu():GetHeight() or 0) >= 0,
  "menu not clamped to the screen: " .. tostring(pt and pt[4]) .. "," .. tostring(pt and pt[5]))
if ns.MinimapMenu_Close then ns.MinimapMenu_Close() end
cursor = { 1500, 900 }

-- 12. Static: no Blizzard dropdown, no protected calls, no focus in the menu code or the addon.
local function read(p) local f = io.open(p, "r"); if not f then return "" end local s = f:read("*a"); f:close(); return s end
local src = read(ADDON .. "/BGTracker.lua")
-- The record editor popup (with its own edit boxes) follows the menu code, so stop before it.
local menuSrc = src:match("minimap right%-click menu %(0%.18%.0%)(.-)" .. "\n" .. "-- " .. string.rep("-", 64) .. " record editor") or ""
ok("static", #menuSrc > 0, "menu code marker missing in BGTracker.lua")
for _, bad in ipairs({ "UIDropDownMenu", "EasyMenu", "ToggleDropDownMenu", "SetFocus", "EnableKeyboard", "SetPropagateKeyboardInput",
  "RegisterGameMenuEscHandler", "BackdropTemplate", "CopyToClipboard" }) do
  ok("no_taint", menuSrc:find(bad, 1, true) == nil, "menu code uses " .. bad)
end
local core = read(ADDON .. "/Core.lua")
ok("no_taint", core:find("UIDropDownMenu", 1, true) == nil and src:find("UIDropDownMenu", 1, true) == nil, "UIDropDownMenu used")
ok("wired", core:find("ns.MinimapMenu_Toggle(self)", 1, true) ~= nil, "Core.lua right-click does not open the menu")
ok("same_toggle", menuSrc:find('ns.BGTracker_Slash("")', 1, true) ~= nil, "menu does not use the /pnotes bgtracker toggle path")
ok("static", menuSrc:find("f.IsMouseOver", 1, true) ~= nil, "mmOver does not call f:IsMouseOver first")
ok("static", menuSrc:find("mmOverMenu(f)", 1, true) ~= nil, "GLOBAL_MOUSE_DOWN does not use mmOverMenu")
ok("static", menuSrc:find('row:RegisterForClicks("LeftButtonUp", "RightButtonUp")', 1, true) ~= nil
  or menuSrc:find('RegisterForClicks, row, "LeftButtonUp", "RightButtonUp"', 1, true) ~= nil,
  "menu rows no longer register LeftButtonUp / RightButtonUp")

-- 13. The menu never took keyboard focus.
local focused = false
for _, f in ipairs(C.Stubs.frames) do if f._type == "EditBox" and f.HasFocus and f:HasFocus() and f._shown then focused = true end end
ok("no_focus", not focused, "an edit box has keyboard focus")

print(string.format("minimap_menu_sim: %d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)

