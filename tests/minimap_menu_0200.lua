-- Lua 5.1 targeted tests for Notes 0.20.0 B4: minimap right-click menu shortcuts.
-- Keeps the existing 3 rows and checks Quests, BIS, Mining route, Errors, Settings
-- call the existing open/toggle paths and close the menu.
-- Run: lua5.1 tests/minimap_menu_0200.lua

local here = (arg[0] or ""):match("^(.*)/[^/]+$") or "."
local root = here:match("^(.*)/tests$") or "."
if root == "" then root = "." end

local C = dofile(here .. "/bg_tracker/minimap_menu_stub.lua")
local ADDON = root .. "/ForeverPriceNotes"

local fails, passes = 0, 0
local function ok(kind, cond, msg)
  if cond then
    passes = passes + 1
    print("OK  [" .. kind .. "]")
  else
    fails = fails + 1
    print("FAIL [" .. kind .. "] " .. (msg or kind))
  end
end

local ns, err = C.load({ folder = ADDON })
ok("load", ns ~= nil, "addon failed to load: " .. tostring(err))
if not ns then os.exit(1) end

-- The fallback stub returns the frame from unknown getters. BIS paint needs a numeric GetValue.
local function patchFrame(f)
  if not f then return end
  f.GetValue = function(self) return self._value or 0 end
  f.SetValue = function(self, v) self._value = tonumber(v) or 0 end
  f.SetMinMaxValues = function(self, a, b) self._minv, self._maxv = a, b end
  f.GetMinMaxValues = function(self) return self._minv or 0, self._maxv or 0 end
  f.GetStringWidth = function(self) return #(tostring(self._text or "")) * 6 end
  f.GetStringHeight = function() return 12 end
end
for _, f in ipairs(C.Stubs.frames) do patchFrame(f) end
local oldCreate = _G.CreateFrame
_G.CreateFrame = function(...)
  local f = oldCreate(...)
  patchFrame(f)
  return f
end

_G.IsShiftKeyDown = function() return false end
_G.MouseIsOver = function() return false end
_G.GetCursorPosition = function() return 1500, 900 end
_G.UIParent.GetWidth = function() return 1920 end
_G.UIParent.GetHeight = function() return 1080 end
_G.UIParent.GetEffectiveScale = function() return 1 end
_G.GetTime = function() return 100 end
_G.InCombatLockdown = function() return false end
_G.C_AddOns = _G.C_AddOns or {}
_G.C_AddOns.LoadAddOn = function(name)
  if name == "ForeverPriceNotes_BISDB" then
    local chunk = loadfile(root .. "/ForeverPriceNotes_BISDB/BISDB.lua")
    if chunk then chunk() end
    return true
  end
  return false
end
_G.LoadAddOn = _G.C_AddOns.LoadAddOn

local btn = _G.ForeverPriceNotesMinimapButton
ok("button", btn ~= nil, "Notes minimap button missing")
if not btn then os.exit(1) end

local function down(button) if btn._scripts.OnMouseDown then btn._scripts.OnMouseDown(btn, button) end end
local function click(button) btn._scripts.OnClick(btn, button) end
local function rightClick()
  C.deliver("GLOBAL_MOUSE_DOWN", "RightButton")
  down("RightButton")
  click("RightButton")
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
local function focusedEdit()
  for _, f in ipairs(C.Stubs.frames) do
    if f._type == "EditBox" and f.HasFocus and f:HasFocus() then return true end
  end
  return false
end

rightClick()
ok("opens", menuShown(), "right-click did not open the menu")
ok("keep_bg", label("bgtracker") ~= nil, "existing BG Tracker row missing")
ok("keep_edit", label("bgedit") == "Edit BG Tracker...", "existing Edit BG Tracker row missing")
ok("keep_hide", label("hide") == "Hide minimap button", "existing Hide minimap button row missing")
ok("quests_row", label("quests") == "Quests", "Quests row missing: " .. tostring(label("quests")))
ok("bis_row", label("bis") == "BIS", "BIS row missing: " .. tostring(label("bis")))
ok("mining_row", label("mining") == "Mining route: On" or label("mining") == "Mining route: Off",
  "Mining route row missing: " .. tostring(label("mining")))
ok("errors_row", label("errors") == "Errors", "Errors row missing: " .. tostring(label("errors")))
ok("settings_row", label("settings") == "Settings", "Settings row missing: " .. tostring(label("settings")))
local ids = {}
for _, r in ipairs(rows()) do ids[#ids + 1] = tostring(r.fpnId) end
ok("row_order", table.concat(ids, ",") == "bgtracker,bgedit,quests,bis,mining,errors,settings,hide",
  "menu rows are " .. table.concat(ids, ","))

-- Escape / outside click still close cleanly, before other windows register their own listeners.
ok("outside_listen", gmdRegistered(), "GLOBAL_MOUSE_DOWN not registered while shown")
C.deliver("GLOBAL_MOUSE_DOWN", "LeftButton")
ok("outside_closes", not menuShown(), "outside click did not close the menu")
ok("outside_unlisten", not gmdRegistered(), "GLOBAL_MOUSE_DOWN still registered after outside close")
rightClick()
if menu() then menu():Hide() end
ok("escape_close", not menuShown() and not gmdRegistered(), "Escape hide did not close cleanly")
rightClick()
ok("reopen_after_escape", menuShown(), "menu did not reopen after Escape")

-- Quests opens Notes on the Quests tab and closes the menu.
ok("pick_quests", pick("quests"), "Quests row not found")
ok("quests_closes", not menuShown(), "menu stayed open after Quests")
ok("quests_open", ns.Quests_IsShown and ns.Quests_IsShown() == true, "Quests tab did not open")
ok("quests_window", _G.ForeverPriceNotesFrame and _G.ForeverPriceNotesFrame:IsShown() == true, "Notes window did not open for Quests")
ok("quests_no_focus", not focusedEdit(), "Quests jump took keyboard focus")

-- BIS opens the BIS window.
rightClick()
ok("pick_bis", pick("bis"), "BIS row not found")
ok("bis_closes", not menuShown(), "menu stayed open after BIS")
ok("bis_open", ns.BIS_IsShown and ns.BIS_IsShown() == true, "BIS window did not open")
ok("bis_no_focus", not focusedEdit(), "BIS jump took keyboard focus")

-- Mining route toggles through /fmine on|off and shows state like BG Tracker.
local function miningOn()
  local d = ns.Mining_DB and ns.Mining_DB()
  if type(d) ~= "table" then return true end
  return d.enabled ~= false
end
rightClick()
local before = miningOn()
ok("mining_label_before", label("mining") == ("Mining route: " .. (before and "On" or "Off")),
  "Mining route label did not match state: " .. tostring(label("mining")))
ok("pick_mining", pick("mining"), "Mining route row not found")
ok("mining_closes", not menuShown(), "menu stayed open after Mining route")
ok("mining_toggled", miningOn() ~= before, "Mining route did not toggle")
rightClick()
ok("mining_label_after", label("mining") == ("Mining route: " .. (miningOn() and "On" or "Off")),
  "Mining route label did not follow the toggle: " .. tostring(label("mining")))
pick("mining")
ok("mining_restored", miningOn() == before, "second Mining route click did not restore the original state")

-- Errors opens Notes on the Errors tab.
rightClick()
ok("pick_errors", pick("errors"), "Errors row not found")
ok("errors_closes", not menuShown(), "menu stayed open after Errors")
ok("errors_open", ns.Errors_IsShown and ns.Errors_IsShown() == true, "Errors tab did not open")
ok("errors_no_focus", not focusedEdit(), "Errors jump took keyboard focus")

-- Settings opens Notes on the Settings tab.
rightClick()
ok("pick_settings", pick("settings"), "Settings row not found")
ok("settings_closes", not menuShown(), "menu stayed open after Settings")
ok("settings_open", ns.Settings_IsShown and ns.Settings_IsShown() == true, "Settings tab did not open")
ok("settings_no_focus", not focusedEdit(), "Settings jump took keyboard focus")

-- Existing rows still work and close the menu.
rightClick()
local bgBefore = ns.BGTracker_IsShown and ns.BGTracker_IsShown()
ok("pick_bg", pick("bgtracker"), "BG Tracker row not found")
ok("bg_closes", not menuShown(), "menu stayed open after BG Tracker")
ok("bg_toggled", ns.BGTracker_IsShown and ns.BGTracker_IsShown() ~= bgBefore, "BG Tracker row no longer toggles")

-- Source: new rows call existing paths, no SetFocus, no new saved keys.
local function read(p) local f = io.open(p, "r"); if not f then return "" end local s = f:read("*a"); f:close(); return s end
local src = read(ADDON .. "/BGTracker.lua")
local menuSrc = src:match("minimap right%-click menu %(0%.18%.0%)(.-)" .. "\n" .. "-- " .. string.rep("-", 64) .. " record editor") or ""
ok("src_quests", menuSrc:find("ns.Quests_Open", 1, true) ~= nil, "Quests row does not call Quests_Open")
ok("src_show_quests", menuSrc:find('ns.Notes_ShowWindow("quests")', 1, true) ~= nil, "Quests row does not open the Notes window first")
ok("src_bis", menuSrc:find("ns.BIS_Show", 1, true) ~= nil, "BIS row does not call BIS_Show")
ok("src_mining", menuSrc:find("ns.Mining_Slash", 1, true) ~= nil, "Mining route row does not call Mining_Slash")
ok("src_errors", menuSrc:find("ns.Errors_Open", 1, true) ~= nil, "Errors row does not call Errors_Open")
ok("src_settings", menuSrc:find("ns.Settings_Open", 1, true) ~= nil, "Settings row does not call Settings_Open")
ok("src_close", menuSrc:find("mmClose()", 1, true) ~= nil, "pick path does not close the menu")
ok("src_nofocus", menuSrc:find("SetFocus", 1, true) == nil, "menu code calls SetFocus")

print(string.format("minimap_menu_0200: %d passed, %d failed", passes, fails))
os.exit(fails == 0 and 0 or 1)
