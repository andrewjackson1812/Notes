-- BG Tracker validated record editor check (Tim, 23 Dec 2026: "give me option to edit the tracker,
-- but make it not save if record doesnt agree with the honor gained"; "non holiday bgs are 100 and 25,
-- holiday are 150 35"; edit from both the slash command and the minimap right-click menu).
-- Usage: lua5.1 bg_editor_sim.lua --addon <ForeverPriceNotes dir>
-- Loads the whole addon from its TOC with the bg_tracker stub, then drives the slash command and the
-- Edit popup. Also checks the popup geometry and that the 3-row minimap menu stays on screen.
local function kitSim()
  local roots = { os.getenv("WOW_ADDON_CHECKS_ROOT"), "/workspace/wow_addon_checks" }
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
local C = dofile(kitSim() or (here .. "/minimap_menu_stub.lua"))
local ADDON
for i = 1, #arg do if arg[i] == "--addon" then ADDON = arg[i + 1] end end
ADDON = ADDON or "ForeverPriceNotes"

local fails, passes = 0, 0
local function ok(kind, cond, msg)
  if cond then passes = passes + 1 else fails = fails + 1; print("FAIL [" .. kind .. "] " .. msg) end
end

local printed = {}
local FS = {}
_G.UnitGUID = function() return "Player-1-AAAA" end
_G.UnitName = function() return "Gabriel" end
_G.GetRealmName = function() return "Arch" end
local realm = { year = 2026, month = 12, monthDay = 23, hour = 12, minute = 0 } -- WSG Call to Arms week
_G.C_DateAndTime = { GetCurrentCalendarTime = function() return realm end,
  GetSecondsUntilDailyReset = function() return 50000 end }
local ns, err = C.load({ folder = ADDON, client = function()
-- Record what the kit stubs ignore: SetAutoFocus, Enable/Disable, focus, and font strings per owner.
local realCreateFrame = _G.CreateFrame
local function instrument(f)
  if f._instr then return f end
  f._instr = true
  f.SetAutoFocus = function(self, v) self._autoFocus = v end
  f.Enable = function(self) self._enabled = true end
  f.Disable = function(self) self._enabled = false end
  f.IsEnabled = function(self) return self._enabled ~= false end
  f.SetFocus = function(self) self._focused = true end
  f.ClearFocus = function(self) self._focused = false end
  f.HasFocus = function(self) return self._focused == true end
  local cfs = f.CreateFontString
  f.CreateFontString = function(self, ...) local fs = cfs(self, ...); fs._owner = self; FS[#FS + 1] = fs; return fs end
  return f
end
_G.CreateFrame = function(...) return instrument(realCreateFrame(...)) end
  local p = print
  print = function(...)
    local t = {}
    for i = 1, select("#", ...) do t[#t + 1] = tostring((select(i, ...))) end
    printed[#printed + 1] = table.concat(t, " ")
  end
end })
ok("load", ns ~= nil, "addon failed to load: " .. tostring(err))
if not ns then os.exit(1) end

local screen = { 1920, 1080 }
_G.UIParent.GetWidth = function() return screen[1] end
_G.UIParent.GetHeight = function() return screen[2] end
_G.UIParent.GetEffectiveScale = function() return 1 end
_G.GetCursorPosition = function() return 1500, 900 end

local B = ns.BGTrackerLogic
local DB = _G.ForeverPriceNotesDB
local slash = _G.SlashCmdList and _G.SlashCmdList.FOREVERPRICENOTES
ok("slash", type(slash) == "function", "Notes slash command missing")

local function char()
  local t = DB.bgTracker
  if not (t and t.chars) then return nil end
  for _, c in pairs(t.chars) do return c end
end
local function setRows(rows)
  local c = char()
  c.rows = rows
end
local function snap()
  local c = char()
  local out = {}
  for _, k in ipairs({ "wsg", "ab", "ds" }) do
    local r = c.rows[k]
    out[#out + 1] = k .. ":" .. (r and (tostring(r.wins) .. "-" .. tostring(r.losses) .. "/" .. tostring(r.rp)) or "none")
  end
  return table.concat(out, " ")
end
local function row(k) local r = char().rows[k] or {}; return r.wins, r.losses, r.rp end
local function last() return printed[#printed] or "" end
local function run(cmd) printed = {}; slash(cmd); return table.concat(printed, "\n") end

-- ---------------------------------------------------------------- logic: rates from ctaKey
local w, l, cta = B.EditRates("wsg", "wsg")
ok("rates", w == 150 and l == 35 and cta == true, "WSG on WSG Call to Arms rates " .. tostring(w) .. "/" .. tostring(l))
w, l, cta = B.EditRates("ab", "wsg")
ok("rates", w == 100 and l == 25 and cta == false, "AB while WSG is Call to Arms rates " .. tostring(w) .. "/" .. tostring(l))
w, l = B.EditRates("ds", nil)
ok("rates", w == 100 and l == 25, "DS with no Call to Arms rates " .. tostring(w) .. "/" .. tostring(l))

-- ---------------------------------------------------------------- slash set, WSG is Call to Arms (Dec 23, 2026)
DB.bgTracker.shown = true
ns.BGTracker_Refresh()
setRows({ wsg = { wins = 0, losses = 3, rp = 255 }, ab = { wins = 2, losses = 1, rp = 225 }, ds = { wins = 0, losses = 1, rp = 25 } })
local out = run("bgtracker set wsg 1 3")
local a, b, rp = row("wsg")
ok("slash_valid", a == 1 and b == 3 and rp == 255, "valid WSG 1-3 (Call to Arms, 255) not saved: " .. snap())
ok("slash_confirm", out:find("BG Tracker: WSG set to 1-3 (255 Rank Points, Call to Arms).", 1, true) ~= nil, "confirm message: " .. out)
local hud = _G.ForeverPriceNotesBGTracker
local hudText = {}
if hud then for _, k in ipairs(FS) do if k._owner == hud then hudText[#hudText + 1] = k:GetText() or "" end end end
local joined = table.concat(hudText, " | ")
ok("hud_refresh", joined:find("WSG: 1-3, 255 Rank", 1, true) ~= nil, "HUD did not refresh to WSG: 1-3, 255 Rank: " .. joined)

local function refused(cmd, expectMsg, kind)
  local before = snap()
  local o = run(cmd)
  ok(kind or "refuse", snap() == before, cmd .. " changed the saved record: " .. before .. " -> " .. snap())
  ok(kind or "refuse", o:find(expectMsg, 1, true) ~= nil, cmd .. " message: " .. o)
end
refused("bgtracker set wsg 0 3", "Not saved: 0-3 in WSG (Call to Arms) expects 105 Rank Points, but today's recorded Rank Points is 255.", "mismatch")
refused("bgtracker set wsg -1 3", "wins cannot be negative", "negative")
refused("bgtracker set wsg 1 -3", "losses cannot be negative", "negative")
refused("bgtracker set wsg 1.5 3", "wins must be a whole number", "noninteger")
refused("bgtracker set wsg 1 3.0", "losses must be a whole number", "noninteger")
refused("bgtracker set wsg abc 3", "wins must be a whole number", "noninteger")
refused("bgtracker set wsg 1", "Use /pnotes bgtracker set <wsg|ab|ds> <wins> <losses>", "empty")
refused("bgtracker set wsg", "Use /pnotes bgtracker set", "empty")
refused("bgtracker set av 1 0", 'unknown battleground "av"', "av")
refused("bgtracker set AV 0 0", 'unknown battleground "AV"', "av")
refused("bgtracker set xy 0 0", 'unknown battleground "xy"', "unknown")
-- Non-Call to Arms rows use 100/25: AB 2-1 = 225.
refused("bgtracker set ab 1 1", "Not saved: 1-1 in AB expects 125 Rank Points, but today's recorded Rank Points is 225.", "mismatch")
refused("bgtracker set ab 2 1 9", "Use /pnotes bgtracker set", "extra")
out = run("bgtracker set AB 2 1")
a, b = row("ab")
ok("slash_valid", a == 2 and b == 1 and out:find("BG Tracker: AB set to 2-1 (225 Rank Points).", 1, true) ~= nil, "AB 2-1 normal: " .. out .. " " .. snap())
out = run("bgtracker set ds 0 1")
a, b = row("ds")
ok("slash_valid", a == 0 and b == 1 and out:find("DS set to 0-1 (25 Rank Points)", 1, true) ~= nil, "DS 0-1 normal: " .. out)

-- Call to Arms moves to AB (Dec 16, 2026): AB uses 150/35, WSG uses 100/25.
realm = { year = 2026, month = 12, monthDay = 16, hour = 12, minute = 0 }
setRows({ wsg = { wins = 1, losses = 1, rp = 125 }, ab = { wins = 0, losses = 0, rp = 185 } })
refused("bgtracker set ab 1 0", "Not saved: 1-0 in AB (Call to Arms) expects 150 Rank Points, but today's recorded Rank Points is 185.", "rates")
refused("bgtracker set wsg 1 0", "Not saved: 1-0 in WSG expects 100 Rank Points, but today's recorded Rank Points is 125.", "rates")
setRows({ wsg = { wins = 0, losses = 0, rp = 125 }, ab = { wins = 0, losses = 0, rp = 185 } })
out = run("bgtracker set wsg 1 1")
a, b = row("wsg")
ok("rates", a == 1 and b == 1, "WSG 1-1 at normal 100/25 = 125 not saved while AB is Call to Arms: " .. out)
out = run("bgtracker set ab 1 1")
a, b = row("ab")
ok("rates", a == 1 and b == 1 and out:find("(185 Rank Points, Call to Arms)", 1, true) ~= nil, "AB 1-1 at Call to Arms 150/35 = 185 not saved: " .. out)
realm = { year = 2026, month = 12, monthDay = 23, hour = 12, minute = 0 }

-- Tuesday Dec 22, 2026 12:00: AB left Call to Arms and WSG joined at 08:00.
-- Daily reset is still hours away (GetSecondsUntilDailyReset = 50000), so today's row
-- includes both sides of 08:00. 2 Call to Arms wins + 1 normal win = 400 Rank Points.
realm = { year = 2026, month = 12, monthDay = 22, hour = 12, minute = 0 }
local split = B.EditChangeoverKeys(realm, 50000)
ok("changeover", split and split.wsg and split.ab and not split.ds, "Tuesday 12:00 daily row did not mark WSG/AB as changeover BGs")
setRows({ wsg = { wins = 0, losses = 0, rp = 400 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
out = run("bgtracker set wsg 3 0")
a, b, rp = row("wsg")
ok("changeover", a == 3 and b == 0 and rp == 400, "Tuesday split WSG 3-0 (2 CtA wins + 1 normal win = 400) not saved: " .. out .. " " .. snap())
-- A refused mismatch that no split can make: 3-0 with 399 RP.
setRows({ wsg = { wins = 0, losses = 0, rp = 399 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 1, losses = 0, rp = 150 } })
refused("bgtracker set wsg 3 0", "does not match today's recorded Rank Points (399)", "changeover")
-- DS did not join or leave, so Tuesday still uses strict 100/25.
refused("bgtracker set ds 1 0", "Not saved: 1-0 in DS expects 100 Rank Points, but today's recorded Rank Points is 150.", "changeover")

-- Tuesday changeover split edge cases (O(1) rem / d / lo / hi check).
-- wins == 0, losses == 0, exact all-normal match (rem == 0).
setRows({ wsg = { wins = 0, losses = 0, rp = 0 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
out = run("bgtracker set wsg 0 0")
a, b, rp = row("wsg")
ok("changeover_edge", a == 0 and b == 0 and rp == 0, "Tuesday 0-0 with 0 Rank Points not saved: " .. out .. " " .. snap())
-- wins == 0: 0-3 all Call to Arms losses = 105.
setRows({ wsg = { wins = 0, losses = 0, rp = 105 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
out = run("bgtracker set wsg 0 3")
a, b, rp = row("wsg")
ok("changeover_edge", a == 0 and b == 3 and rp == 105, "Tuesday 0-3 (Call to Arms losses, 105) not saved: " .. out .. " " .. snap())
-- losses == 0: 3-0 all Call to Arms wins = 450.
setRows({ wsg = { wins = 0, losses = 0, rp = 450 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
out = run("bgtracker set wsg 3 0")
a, b, rp = row("wsg")
ok("changeover_edge", a == 3 and b == 0 and rp == 450, "Tuesday 3-0 (Call to Arms wins, 450) not saved: " .. out .. " " .. snap())
-- rem < 0: 3-0 cannot produce 299 (all-normal is 300).
setRows({ wsg = { wins = 0, losses = 0, rp = 299 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
refused("bgtracker set wsg 3 0", "does not match today's recorded Rank Points (299)", "changeover_edge")
-- rem % 10 ~= 0: 3-0 with 401 (all-normal 300, rem 101).
setRows({ wsg = { wins = 0, losses = 0, rp = 401 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
refused("bgtracker set wsg 3 0", "does not match today's recorded Rank Points (401)", "changeover_edge")
-- exact mixed match: 2-2 with 1 Call to Arms win and 1 Call to Arms loss = 310.
setRows({ wsg = { wins = 0, losses = 0, rp = 310 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
out = run("bgtracker set wsg 2 2")
a, b, rp = row("wsg")
ok("changeover_edge", a == 2 and b == 2 and rp == 310, "Tuesday 2-2 mixed split (310) not saved: " .. out .. " " .. snap())
-- 999 wins / 999 losses: all-normal 124,875 is valid; 124,876 is not.
setRows({ wsg = { wins = 0, losses = 0, rp = 124875 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
out = run("bgtracker set wsg 999 999")
a, b, rp = row("wsg")
ok("changeover_999", a == 999 and b == 999 and rp == 124875, "Tuesday 999-999 all-normal (124875) not saved: " .. out .. " " .. snap())
setRows({ wsg = { wins = 0, losses = 0, rp = 124876 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
refused("bgtracker set wsg 999 999", "does not match today's recorded Rank Points (124,876)", "changeover_999")
-- 999-999 all Call to Arms = 184,815 is valid; one Rank Point over is not.
setRows({ wsg = { wins = 0, losses = 0, rp = 184815 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
out = run("bgtracker set wsg 999 999")
a, b, rp = row("wsg")
ok("changeover_999", a == 999 and b == 999 and rp == 184815, "Tuesday 999-999 all Call to Arms (184815) not saved: " .. out .. " " .. snap())
setRows({ wsg = { wins = 0, losses = 0, rp = 184816 }, ab = { wins = 0, losses = 0, rp = 0 }, ds = { wins = 0, losses = 0, rp = 0 } })
refused("bgtracker set wsg 999 999", "does not match today's recorded Rank Points (184,816)", "changeover_999")
realm = { year = 2026, month = 12, monthDay = 23, hour = 12, minute = 0 }

-- help text
printed = {}
slash("help")
local help = table.concat(printed, "\n")
ok("help", help:find("/pnotes bgtracker set <wsg|ab|ds> <wins> <losses>", 1, true) ~= nil, "slash help does not list set")
ok("help", help:find("1-0 and 0-4 for 100 RP", 1, true) ~= nil, "slash help does not note that different records with the same Rank Points are both valid")

-- ---------------------------------------------------------------- popup
local btn = _G.ForeverPriceNotesMinimapButton
local function rightClick()
  C.deliver("GLOBAL_MOUSE_DOWN", "RightButton")
  if btn._scripts.OnMouseDown then btn._scripts.OnMouseDown(btn, "RightButton") end
  btn._scripts.OnClick(btn, "RightButton")
end
local function menu() return _G.ForeverPriceNotesMinimapMenu end
local function menuRows()
  local out2 = {}
  if menu() then for _, k in ipairs(menu()._kids or {}) do if k._type == "Button" then out2[#out2 + 1] = k end end end
  return out2
end
rightClick()
local editRow
for _, r in ipairs(menuRows()) do if r.fpnId == "bgedit" then editRow = r end end
ok("menu_item", editRow ~= nil and editRow.fs and editRow.fs:GetText() == "Edit BG Tracker...", "Edit BG Tracker... not in the minimap menu")
setRows({ wsg = { wins = 0, losses = 3, rp = 255 }, ab = { wins = 2, losses = 1, rp = 225 }, ds = { wins = 0, losses = 0, rp = 0 } })
if editRow then editRow._scripts.OnClick(editRow, "LeftButton") end
local ed = _G.ForeverPriceNotesBGTrackerEdit
ok("popup_open", ed ~= nil and ed:IsShown() and ns.BGTracker_EditorShown(), "menu item did not open the Edit popup")
ok("menu_closed", menu() and not menu():IsShown(), "minimap menu stayed open after Edit BG Tracker...")
if not ed then io.stdout:write(string.format("bg_editor_sim: %d passed, %d failed\n", passes, fails)); os.exit(1) end

-- collect popup widgets
local boxes, buttons, texts = {}, {}, {}
local function walk(f)
  for _, k in ipairs(f._kids or {}) do
    if k._type == "EditBox" then boxes[#boxes + 1] = k end
    if k._type == "Button" then buttons[#buttons + 1] = k end
    if k._type == "FontString" then texts[#texts + 1] = k end
    walk(k)
  end
end
walk(ed)
local inPopup = { [ed] = true }
local function mark(f) for _, k in ipairs(f._kids or {}) do inPopup[k] = true; mark(k) end end
mark(ed)
for _, fs in ipairs(FS) do if fs._owner and inPopup[fs._owner] then texts[#texts + 1] = fs end end
ok("boxes", #boxes == 6, "expected 6 edit boxes (Wins/Losses x WSG/AB/DS), got " .. #boxes)
-- Order of creation: WSG wins, WSG losses, AB wins, AB losses, DS wins, DS losses.
local W = { wsg = { boxes[1], boxes[2] }, ab = { boxes[3], boxes[4] }, ds = { boxes[5], boxes[6] } }
local save, cancel
for _, b in ipairs(buttons) do
  local t = b.fs and b.fs:GetText()
  if t == "Save" then save = b elseif t == "Cancel" then cancel = b end
end
ok("buttons", save ~= nil and cancel ~= nil, "Save / Cancel buttons missing")
local function status()
  for _, t in ipairs(texts) do
    local s = t._text or ""
    if s ~= "Rank Points" and (s:find("Rank Points", 1, true) or s:find("Change wins or losses", 1, true) or s:find("Not saved", 1, true)
      or s:find(" recorded ", 1, true) or s:find(" needs ", 1, true)
      or s:find("whole number", 1, true) or s:find("negative", 1, true) or s:find("empty", 1, true)) then
      if not s:find("^Normal:") then return s end
    end
  end
  return ""
end
local function typeIn(box, text)
  box._text = text
  if box._scripts.OnTextChanged then box._scripts.OnTextChanged(box, true) end
end
local function allText()
  local o = {}
  for _, t in ipairs(texts) do o[#o + 1] = t._text or "" end
  return table.concat(o, " | ")
end

-- no autofocus on open
local focused = false
for _, bx in ipairs(boxes) do
  ok("no_autofocus", bx._autoFocus == false, "an editor box does not set SetAutoFocus(false)")
  if bx._focused then focused = true end
end
ok("no_autofocus", not focused, "an editor box has focus right after opening")
ok("loaded", W.wsg[1]:GetText() == "0" and W.wsg[2]:GetText() == "3", "WSG boxes not loaded with 0 / 3: " .. W.wsg[1]:GetText() .. "/" .. W.wsg[2]:GetText())
ok("cta_green", allText():find("WSG  (Call to Arms)", 1, true) ~= nil, "active Call to Arms BG not marked: " .. allText())
ok("rp_shown", allText():find("255", 1, true) ~= nil and allText():find("225", 1, true) ~= nil, "recorded Rank Points not shown")
ok("save_disabled_initial", save and save._enabled == false, "Save enabled with no changes")
ok("escape_listed", (function() for _, v in ipairs(_G.UISpecialFrames or {}) do if v == "ForeverPriceNotesBGTrackerEdit" then return true end end return false end)(), "popup not in UISpecialFrames (Escape)")

-- live status: mismatch -> red, Save disabled
typeIn(W.wsg[1], "2")
local st = status()
ok("live_mismatch", st:find("|cffff4040", 1, true) ~= nil and st:find("WSG 2-3 needs 405 RP, recorded 255", 1, true) ~= nil, "mismatch status: " .. st)
ok("save_disabled_mismatch", save._enabled == false, "Save enabled on a mismatch")
local before = snap()
save._scripts.OnClick(save, "LeftButton")
ok("save_refuses", snap() == before and ed:IsShown(), "Save click on a mismatch changed the record or closed the popup")

-- invalid input
typeIn(W.wsg[1], "")
ok("live_empty", status():find("wins is empty", 1, true) ~= nil and save._enabled == false, "empty status: " .. status())
typeIn(W.wsg[1], "1.5")
ok("live_noninteger", status():find("whole number", 1, true) ~= nil and save._enabled == false, "non-integer status: " .. status())

-- valid -> green, Save enabled
typeIn(W.wsg[1], "1")
st = status()
ok("live_valid", st:find("|cff33ff33", 1, true) ~= nil and st:find("WSG 1-3 (Call to Arms) matches 255 Rank Points.", 1, true) ~= nil, "valid status: " .. st)
ok("save_enabled_valid", save._enabled == true, "Save not enabled on a valid change")

-- a second changed row that mismatches disables Save again (all-or-nothing)
typeIn(W.ab[1], "1")
ok("multi_mismatch", save._enabled == false and status():find("AB 1-1 needs 125 RP, recorded 225", 1, true) ~= nil, "second bad row did not block Save: " .. status())
before = snap()
save._scripts.OnClick(save, "LeftButton")
ok("multi_refuse", snap() == before, "Save with one bad row changed the record: " .. snap())
typeIn(W.ab[1], "2")
ok("multi_valid", save._enabled == true, "Save not enabled after fixing the second row")

-- Cancel discards
cancel._scripts.OnClick(cancel, "LeftButton")
ok("cancel_closes", not ed:IsShown(), "Cancel did not close the popup")
a, b = row("wsg")
ok("cancel_discards", a == 0 and b == 3, "Cancel saved changes: " .. snap())

-- reopen, change, Save
ns.BGTracker_OpenEditor()
ok("reopen", ed:IsShown(), "popup did not reopen")
ok("reopen_loaded", W.wsg[1]:GetText() == "0", "reopen did not reload saved WSG wins: " .. W.wsg[1]:GetText())
typeIn(W.wsg[1], "1")
printed = {}
save._scripts.OnClick(save, "LeftButton")
a, b, rp = row("wsg")
ok("popup_save", a == 1 and b == 3 and rp == 255, "popup Save did not save WSG 1-3: " .. snap())
ok("popup_save_closes", not ed:IsShown(), "popup stayed open after Save")
ok("popup_confirm", table.concat(printed, "\n"):find("BG Tracker: WSG set to 1-3 (255 Rank Points, Call to Arms).", 1, true) ~= nil, "popup confirm: " .. table.concat(printed, "\n"))
hudText = {}
if hud then for _, k in ipairs(FS) do if k._owner == hud then hudText[#hudText + 1] = k:GetText() or "" end end end
ok("popup_hud_refresh", table.concat(hudText, " | "):find("WSG: 1-3, 255 Rank", 1, true) ~= nil, "HUD not refreshed after popup Save")

-- Escape: UISpecialFrames hides the popup; typed changes are discarded
ns.BGTracker_OpenEditor()
typeIn(W.ds[1], "5")
ed:Hide() -- what the client does for a UISpecialFrames frame on Escape
a = row("ds")
ok("escape_discards", not ed:IsShown() and a == 0, "Escape close saved changes: " .. snap())
local esc = W.ds[1]._scripts.OnEscapePressed
ok("escape_box", type(esc) == "function", "edit box has no OnEscapePressed")

-- ---------------------------------------------------------------- geometry
local function rectOf(f, parent)
  local p = f._points and f._points[1]
  if not p then return nil end
  local point, rel, relPoint, x, y = p[1], p[2], p[3], p[4], p[5]
  if type(rel) ~= "table" then relPoint, x, y = rel, relPoint, x end
  x, y = tonumber(x) or 0, tonumber(y) or 0
  local pw, ph = parent:GetWidth(), parent:GetHeight()
  local w2, h2 = f:GetWidth(), f:GetHeight()
  if f._type == "FontString" and (not w2 or w2 == 0) then
    -- Unsized FontString: conservative 7 px per character (color codes not counted), 12 px tall.
    local txt = tostring(f.GetText and f:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    w2, h2 = math.max(1, #txt * 7), 12
  end
  local left, top
  if f._type == "FontString" and type(rel) == "table" and rel ~= parent then
    -- Resolve against the anchor's owner (title bar / button): only LEFT and CENTER anchors are used.
    local owner = rel
    local ol, ot, ow, oh = rectOf(owner, owner._parent == parent and parent or parent)
    if owner._parent ~= parent then
      -- owner is nested (button label): owner is the button, whose parent is the popup
      ol, ot, ow, oh = rectOf(owner, parent)
    end
    if not ol then return nil end
    ow, oh = owner:GetWidth(), owner:GetHeight()
    -- Conservative text width: 7 px per character (wider than the game font), color codes not counted.
    local txt = tostring(f.GetText and f:GetText() or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    w2 = math.max(1, #txt * 7); h2 = 12
    if not h2 or h2 == 0 then h2 = 12 end
    if point == "LEFT" then return ol + x, ot + oh / 2 - h2 / 2 - y, w2, h2 end
    if point == "CENTER" then return ol + ow / 2 + x - w2 / 2, ot + oh / 2 - h2 / 2 - y, w2, h2 end
    return nil
  end
  if point == "TOPLEFT" and f._type == "FontString" and f._points[2] and f._points[2][1] == "TOPRIGHT" then
    -- Anchored on both sides: width is fixed and the text wraps inside it (hint and status lines).
    local p2 = f._points[2]
    local x2 = tonumber(type(p2[2]) == "table" and p2[4] or p2[3]) or 0
    w2 = pw + x2 - x
  end
  if point == "TOPLEFT" then left, top = x, -y
  elseif point == "BOTTOMRIGHT" then left, top = pw + x - w2, ph - (y + h2)
  elseif point == "LEFT" then left, top = x, nil
  elseif point == "CENTER" then left, top = pw / 2 + x - w2 / 2, nil
  end
  return left, top, w2, h2
end
local ew, eh = ed:GetWidth(), ed:GetHeight()
ok("geom_size", ew == 380 and eh == 278, "popup size " .. tostring(ew) .. "x" .. tostring(eh))
local names = {}
local widgets = {}
local function collect(f)
  for _, k in ipairs(f._kids or {}) do
    if k._parent == ed and (k._type == "Button" or k._type == "Frame") then widgets[#widgets + 1] = k end
    if k._type == "Frame" and k._parent == ed then
      for _, kk in ipairs(k._kids or {}) do if kk._type == "EditBox" then kk._holder = k end end
    end
  end
end
collect(ed)
for _, fs in ipairs(FS) do if fs._owner and inPopup[fs._owner] then fs._type = "FontString"; widgets[#widgets + 1] = fs end end
local rects = {}
for _, k in ipairs(widgets) do
  local l, t, w2, h2 = rectOf(k, ed)
  if not (l and t) then __log:write("unplaced " .. tostring(k._type) .. " '" .. tostring(k.GetText and k:GetText() or "") .. "'\n") end
  if l and t and w2 > 0 and h2 > 0 then
    rects[#rects + 1] = { l = l, t = t, r = l + w2, b = t + h2, k = k }
    ok("geom_inside", l >= 0 and t >= 0 and l + w2 <= ew and t + h2 <= eh,
      k._type .. " '" .. tostring(k.GetText and k:GetText() or (k.fs and k.fs:GetText()) or "") .. "' outside popup: " .. l .. "," .. t .. " " .. w2 .. "x" .. h2)
  end
end
local overlaps = 0
for i = 1, #rects do
  for j = i + 1, #rects do
    local A, B2 = rects[i], rects[j]
    local labelOfOwnButton = (A.k._type == "FontString" and A.k._owner == B2.k) or (B2.k._type == "FontString" and B2.k._owner == A.k)
    if not labelOfOwnButton and A.l < B2.r and B2.l < A.r and A.t < B2.b and B2.t < A.b then
      overlaps = overlaps + 1
      __log:write("overlap: " .. A.k._type .. " '" .. tostring(A.k._text or (A.k.fs and A.k.fs:GetText()) or "") .. "' with " .. B2.k._type .. " '" .. tostring(B2.k._text or (B2.k.fs and B2.k.fs:GetText()) or "") .. "'\n")
    end
  end
end
ok("geom_overlap", overlaps == 0, overlaps .. " overlapping widget pair(s) in the popup")
ok("geom_counted", #rects >= 12, "only " .. #rects .. " popup widgets measured")

-- 3-row minimap menu stays on screen at the corners
for _, cur in ipairs({ { 1915, 5 }, { 5, 5 }, { 1915, 1075 }, { 5, 1075 } }) do
  _G.GetCursorPosition = function() return cur[1], cur[2] end
  if menu() and menu():IsShown() then ns.MinimapMenu_Close() end
  -- place from cursor when the button rect is unknown: stub GetRect of button is nil
  ns.MinimapMenu_Toggle(btn)
  local m = menu()
  local p = m and m._points and m._points[1]
  local x, y = p and tonumber(p[4]), p and tonumber(p[5])
  local mw, mh = m and m:GetWidth() or 0, m and m:GetHeight() or 0
  ok("menu_on_screen", m and m:IsShown() and mh == 72 and x and y and x >= 0 and x + mw <= screen[1] and y <= screen[2] and y - mh >= 0,
    "3-row menu off screen at cursor " .. cur[1] .. "," .. cur[2] .. ": " .. tostring(x) .. "," .. tostring(y) .. " " .. mw .. "x" .. mh)
  ns.MinimapMenu_Close()
end

io.stdout:write(string.format("bg_editor_sim: %d passed, %d failed\n", passes, fails))
os.exit(fails == 0 and 0 or 1)
