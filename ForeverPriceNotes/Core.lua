-- ForeverPriceNotes: account-wide notes with shift-click item and quest links,
-- auction prices from Forever AH Prices (house 111, read-only, never guessed),
-- and an in-window zone map with pins, typed coordinates, and location links (0.3.0),
-- and a kill tracker bar plus floating counter (0.3.1, KillTracker.lua),
-- and a gold tracker with a fixed "Gold sessions" tab (0.3.6, GoldSessions.lua),
-- and a built-in Forever quests tab (0.3.9, QuestLogic.lua / Quests.lua),
-- and a notes calculator for item quantities, Blacksmithing crafts, and gold math (0.3.13).
-- Target client: WoW Forever 1.60.1 (Interface 16001). Classic-era APIs only;
-- anything uncertain is pcall'd or existence-checked.
local addonName, ns = ...
local ADDON_VERSION = ns.VERSION or "0.15.0"
local DEFAULT_HOUSE = ns.DEFAULT_HOUSE or 111
local DEFAULT_ANGLE = 250
-- 0.3.9: width and height are both resizable. Bounds come from LayoutPlan
-- so the layout QC check uses the same numbers.
local MIN_W = ns.WINDOW_MIN_W or 480
local MIN_H = ns.WINDOW_MIN_H or 380
local MAX_W = ns.WINDOW_MAX_W or 1400
local MAX_H = ns.WINDOW_MAX_H or 900
local DEFAULT_W = ns.WINDOW_DEFAULT_W or 720
local DEFAULT_H = ns.WINDOW_DEFAULT_H or 440
local COST_W = 150
local TAB_ROW_H = 22
local MAX_TAB_ROWS = 3

local db
local S = {}
local EDIT_INSET = 4
local CARET_DEFAULT_H = 14
local buildCaret, caretFocus, caretMove, placeCursorAtClick, ensureLineBelow
local showWindow, hideWindow, toggleWindow

-- Values from the client may be "secret" on newer builds.
local function safe(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local function say(msg)
  print("|cff66ccffNotes|r: " .. msg)
end

-- ---------------------------------------------------------------- 0.2.8: key log (diagnostic)
-- 0.2.6 and 0.2.7 guessed which events the client sends to a multi-line
-- edit box for the arrow keys, and both failed in game. This log records
-- what really happens on our own notes box: events, keys (named keys only;
-- letters are written as "char"), lengths, positions and state. Never any
-- note text. Ring buffer in ForeverPriceNotesDB.keylog.log, written to disk
-- on /reload or logout. /pnotes keylog on|off|clear.
local KEYLOG_MAX = 300
local KEYLOG_VERSION = "0.3.0"

local function keylogDB()
  if type(db) ~= "table" then return nil end
  local k = db.keylog
  if type(k) ~= "table" or k.ver ~= KEYLOG_VERSION then
    k = { ver = KEYLOG_VERSION, on = true, seq = 0, max = KEYLOG_MAX, log = {} }
    db.keylog = k
  end
  if type(k.log) ~= "table" then k.log = {} end
  k.seq = tonumber(k.seq) or 0
  return k
end

local function fmtv(v)
  v = safe(v)
  local t = type(v)
  if t == "number" then
    if v == math.floor(v) then return tostring(v) end
    return string.format("%.1f", v)
  elseif t == "boolean" then
    return v and "T" or "F"
  elseif t == "nil" then
    return "-"
  elseif t == "string" then
    return "s" .. #v
  end
  return t
end

local function callOn(obj, name)
  if not obj or type(obj[name]) ~= "function" then return nil end
  local ok, v = pcall(obj[name], obj)
  if ok then return safe(v) end
  return "err"
end

-- Key names: named keys (DOWN, UP, ENTER, LSHIFT ...) as they are; a single
-- character (a typed letter) is only "char".
local function keyName(key)
  key = safe(key)
  if type(key) ~= "string" then return fmtv(key) end
  if #key <= 1 then return "char" end
  if not key:match("^[%a%d%-]+$") then return "char" .. #key end
  return key
end

local function keylogState()
  local e = S.edit
  if not e then return "noedit" end
  local text = callOn(e, "GetText")
  local len, lines = "-", "-"
  if type(text) == "string" then
    len = #text
    local n = 1
    for _ in text:gmatch("\n") do n = n + 1 end
    lines = n
  end
  local cur = callOn(e, "GetCursorPosition")
  local lastLine = "-"
  if type(text) == "string" and type(cur) == "number" then
    lastLine = text:find("\n", cur + 1, true) == nil and "T" or "F"
  end
  local tk = S.caretTicker
  return string.format("cur=%s len=%s lines=%s last=%s foc=%s kb=%s ml=%s alt=%s tick=%s tkShown=%s tkVis=%s pad=%s pb=%s",
    fmtv(cur), tostring(len), tostring(lines), lastLine,
    fmtv(callOn(e, "HasFocus")), fmtv(callOn(e, "IsKeyboardEnabled")),
    fmtv(callOn(e, "IsMultiLine")), fmtv(callOn(e, "GetAltArrowKeyMode")),
    tostring(S.tickCount or 0), fmtv(callOn(tk, "IsShown")), fmtv(callOn(tk, "IsVisible")),
    fmtv(S.autoPad), type(S.padBase) == "string" and tostring(#S.padBase) or "-")
end

-- 0.2.9: an entry identical to the one before it (same event, detail and
-- state, apart from time and tick count) is not written again; the earlier
-- entry gets " xN" (repeat count) and the time of the last repeat instead.
-- The 0.2.8 log was filled by one OnTextChanged per frame (Tim, Nov 18 2026
-- 09:58 EST).
local function keylog(ev, detail)
  local k = keylogDB()
  if not k or not k.on then return end
  local t = 0
  local ok, state = pcall(function()
    t = tonumber(GetTime and safe(GetTime()) or 0) or 0
    return keylogState()
  end)
  if not ok then state = "logerr " .. tostring(state) end
  local same = string.format("%s %s | %s", ev, detail or "", (state:gsub(" tick=%d+", "")))
  local max = tonumber(k.max) or KEYLOG_MAX
  local last = S.keylogLast
  if last and last.same == same and last.seq == k.seq and k.log[last.idx] then
    last.n = last.n + 1
    k.log[last.idx] = string.format("%06d %s %.3f %s x%d (last %.3f) | %s", last.seq, ev, last.t, detail or "",
      last.n, t, state)
    return
  end
  k.seq = k.seq + 1
  local idx = ((k.seq - 1) % max) + 1
  k.log[idx] = string.format("%06d %s %.3f %s | %s", k.seq, ev, t, detail or "", state)
  S.keylogLast = { same = same, seq = k.seq, idx = idx, n = 1, t = t }
end
S.keylog = keylog

local function fillColor(tex, r, g, b, a)
  if not tex then return end
  if tex.SetColorTexture and pcall(tex.SetColorTexture, tex, r, g, b, a) then
    return
  end
  if tex.SetTexture then
    pcall(tex.SetTexture, tex, r, g, b, a)
  end
end

local function fontObject(fs, name)
  if not fs or not fs.SetFontObject then return end
  local obj = name and _G[name]
  if obj then pcall(fs.SetFontObject, fs, obj) end
end

local function addonIsLoaded(name)
  if IsAddOnLoaded then
    local ok, v = pcall(IsAddOnLoaded, name)
    if ok and v then return true end
  end
  if C_AddOns and C_AddOns.IsAddOnLoaded then
    local ok, v = pcall(C_AddOns.IsAddOnLoaded, name)
    if ok and v then return true end
  end
  return false
end

-- Read-only cheapest price from ForeverAHPrices. Returns copper or nil; never guesses.
-- ForeverAHPrices keeps prices on a private ns table, so this calls a small public
-- lookup (ForeverAHPrices_GetCheapest) if the installed AH Prices addon provides it.
local function getCheapest(itemId)
  itemId = tonumber(itemId)
  if not itemId then return nil end
  local fn = ForeverAHPrices_GetCheapest
  if type(fn) ~= "function" then
    local mod = ForeverAHPrices
    if type(mod) == "table" and type(mod.GetCheapest) == "function" then
      fn = function(id, house)
        return mod.GetCheapest(id, house)
      end
    end
  end
  if type(fn) ~= "function" then return nil end
  local ok, price = pcall(fn, itemId, DEFAULT_HOUSE)
  if not ok then return nil end
  if type(price) ~= "number" or price < 0 then return nil end
  return price
end

local function priceStatus()
  if type(ForeverAHPrices_GetCheapest) == "function" then return "ok" end
  if type(ForeverAHPrices) == "table" and type(ForeverAHPrices.GetCheapest) == "function" then
    return "ok"
  end
  if addonIsLoaded("ForeverAHPrices") then
    return "noapi"
  end
  return "missing"
end

local function noteHasFocus()
  local e = S.edit
  if not e then return false end
  if e.IsShown and not e:IsShown() then return false end
  if S.win and S.win.IsShown and not S.win:IsShown() then return false end
  if e.HasFocus and e:HasFocus() then return true end
  return false
end

local function calcHasFocus()
  return ns.Calc_EditHasFocus and ns.Calc_EditHasFocus() or false
end

-- True when a shift-click should land in this window (note or calculator).
local function editHasFocus()
  return noteHasFocus() or calcHasFocus()
end

-- ---------------------------------------------------------------- window layout save/restore

-- Biggest Notes window that still fits on screen (UIParent units minus 40), never above the max.
-- Same rule as ns.BIS_ScreenMax.
local function screenMaxSize()
  local maxW, maxH = MAX_W, MAX_H
  local up = UIParent
  if up and up.GetWidth and up.GetHeight then
    local ok1, sw = pcall(up.GetWidth, up)
    local ok2, sh = pcall(up.GetHeight, up)
    sw, sh = tonumber(safe(ok1 and sw or nil)), tonumber(safe(ok2 and sh or nil))
    if sw and sw > 0 then maxW = math.min(maxW, math.floor(sw - 40)) end
    if sh and sh > 0 then maxH = math.min(maxH, math.floor(sh - 40)) end
  end
  return math.max(MIN_W, maxW), math.max(MIN_H, maxH)
end

local function setResizeBounds(win)
  if not win then return end
  local maxW, maxH = screenMaxSize()
  if win.SetMinResize then pcall(win.SetMinResize, win, MIN_W, MIN_H) end
  if win.SetMaxResize then pcall(win.SetMaxResize, win, maxW, maxH) end
  if win.SetResizeBounds then pcall(win.SetResizeBounds, win, MIN_W, MIN_H, maxW, maxH) end
end

local function titleBarOnScreen(win)
  if not win or not UIParent then return true end
  local okT, top = pcall(function() return win.GetTop and win:GetTop() end)
  local okU, upTop = pcall(function() return UIParent.GetTop and UIParent:GetTop() end)
  top = tonumber(safe(okT and top or nil))
  upTop = tonumber(safe(okU and upTop or nil))
  if not top or not upTop then return true end
  return top <= upTop
end

local function saveLayout()
  if not db or not S.win then return end
  local win = S.win
  local w, h = safe(win:GetWidth()), safe(win:GetHeight())
  w, h = tonumber(w), tonumber(h)
  local point, relPoint, x, y = "CENTER", "CENTER", 0, 40
  if win.GetPoint then
    local ok, p, _, rp, px, py = pcall(win.GetPoint, win, 1)
    p, rp, px, py = safe(p), safe(rp), safe(px), safe(py)
    if ok and type(p) == "string" then point = p end
    if ok and type(rp) == "string" then relPoint = rp end
    if ok and type(px) == "number" then x = px end
    if ok and type(py) == "number" then y = py end
  end
  db.window = {
    point = point,
    relPoint = relPoint,
    x = x,
    y = y,
    width = w,
    height = h,
  }
end

local function restoreLayout()
  if not db or not S.win or type(db.window) ~= "table" then return end
  local w = db.window
  local maxW, maxH = screenMaxSize()
  local width, height = tonumber(w.width), tonumber(w.height)
  if width then
    if width < MIN_W then width = MIN_W end
    if width > maxW then width = maxW end
    S.win:SetWidth(width)
  end
  if height then
    if height < MIN_H then height = MIN_H end
    if height > maxH then height = maxH end
    S.win:SetHeight(height)
  end
  setResizeBounds(S.win)
  local point = w.point or "CENTER"
  local relPoint = w.relPoint or "CENTER"
  local x, y = tonumber(w.x) or 0, tonumber(w.y) or 40
  if S.win.ClearAllPoints then S.win:ClearAllPoints() end
  S.win:SetPoint(point, UIParent, relPoint, x, y)
  -- After clamping, keep the title bar on screen. A saved point that would
  -- push the top off-screen is replaced with CENTER.
  if not titleBarOnScreen(S.win) then
    if S.win.ClearAllPoints then S.win:ClearAllPoints() end
    S.win:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
end

-- ---------------------------------------------------------------- note text / prices

local function currentTab()
  if not db then return nil end
  return ns.currentTab(db)
end

-- 0.20.2: drop the remembered highlight and the last drag range together.
-- A later right-click must not refill S.selA / S.selB from a stale drag.
local function clearNoteSelection()
  S.selA, S.selB = nil, nil
  S.dragAnchor, S.dragNat, S.dragLast = nil, nil, nil
  S.noteSelCaret = nil
end

local function rightButtonDown()
  local isDown = rawget(_G, "IsMouseButtonDown")
  if type(isDown) ~= "function" then return false end
  local ok, down = pcall(isDown, "RightButton")
  if not ok then return false end
  local d = safe(down)
  -- Forever 1.60.1 may return 1 instead of true.
  return d ~= nil and d ~= false and d ~= 0
end

-- Keyboard caret moves (arrows, Home/End, Shift+arrows) drop a remembered
-- drag selection. Right-click OnCursorChanged, including the moment the
-- button is released, and our own HighlightText restore, must keep the range.
local function maybeClearSelectionOnCaretMove(edit)
  if not S.selA or not S.selB or S.selA == S.selB then return end
  if S.dragging or S.dragWriting or S.padBusy then return end
  if S.rightClicking or rightButtonDown() then return end
  if not edit or not edit.GetCursorPosition then return end
  local cur = tonumber(safe(edit:GetCursorPosition()))
  if not cur then return end
  if S.noteSelCaret and cur ~= S.noteSelCaret then
    clearNoteSelection()
    return
  end
  S.noteSelCaret = cur
end

-- 0.20.1: last non-empty note highlight (0-based EditBox bytes). Survives
-- focus loss so Track mats / the right-click menu can still read it.
function ns.Notes_GetSelection()
  local a, b = S.selA, S.selB
  if type(a) == "number" and type(b) == "number" and a ~= b then
    if b < a then a, b = b, a end
    return a, b
  end
  return nil
end

function ns.Notes_SetSelection(a, b)
  a, b = tonumber(a), tonumber(b)
  if not a or not b or a == b then
    clearNoteSelection()
    return
  end
  if b < a then a, b = b, a end
  S.selA, S.selB = a, b
  local edit = S.edit
  if edit and edit.GetCursorPosition then
    S.noteSelCaret = tonumber(safe(edit:GetCursorPosition())) or b
  else
    S.noteSelCaret = b
  end
end

function ns.Notes_SnapshotSelection()
  local a, b = S.selA, S.selB
  if type(a) == "number" and type(b) == "number" and a ~= b then
    if b < a then S.selA, S.selB = b, a end
    return
  end
  if S.dragAnchor and (S.dragNat or S.dragAnchor) then
    local lo, hi = S.dragAnchor, S.dragNat or S.dragAnchor
    if type(lo) == "number" and type(hi) == "number" and lo ~= hi then
      if hi < lo then lo, hi = hi, lo end
      S.selA, S.selB = lo, hi
    end
  end
end

-- 0.20.2: WoW 1.60.1 right-click collapses the EditBox highlight and moves
-- the caret. Re-apply the remembered range now and on the next frame.
local function restoreNoteHighlight()
  local a, b = S.selA, S.selB
  if type(a) ~= "number" or type(b) ~= "number" or a >= b then return end
  local function apply()
    local sa, sb = S.selA, S.selB
    if type(sa) ~= "number" or type(sb) ~= "number" or sa == sb then return end
    if sb < sa then sa, sb = sb, sa end
    local edit = S.edit
    if not edit or not edit.HighlightText then return end
    S.dragWriting = true
    pcall(edit.HighlightText, edit, sa, sb)
    S.dragWriting = false
  end
  apply()
  local timer = rawget(_G, "C_Timer")
  if timer and timer.After then
    timer.After(0, apply)
  end
end

-- Right-click in the note box or scroll backdrop. Keep the highlight and
-- open the Notes menu unless an item-share menu actually opened.
local function noteRightUp(box, button)
  if button ~= "RightButton" then return end
  if ns.Notes_SnapshotSelection then ns.Notes_SnapshotSelection() end
  restoreNoteHighlight()
  local edit = box or S.edit
  if edit and edit.GetCursorPosition then
    local cur = tonumber(safe(edit:GetCursorPosition()))
    if cur then S.noteSelCaret = cur end
  end
  local ate = S.itemShareAteRight
  S.itemShareAteRight = nil
  local shareShown = false
  if ate and ns.ItemShare_MenuState then
    local ok, st = pcall(ns.ItemShare_MenuState)
    shareShown = ok and type(st) == "table" and st.shown == true
  end
  if not shareShown and ns.NotesEdit_OnRightUp then
    ns.NotesEdit_OnRightUp(edit, button)
  end
  S.rightClicking = false
end

-- 0.2.4: only save the box into the tab it was loaded from. Before 0.2.4,
-- building the window ended with win:Hide(); the client fires OnHide, and
-- OnHide saved the still-empty box over the note restored from
-- SavedVariables, so every note looked lost after /reload (and the next
-- logout wrote the empty text to disk). A box that was never loaded, or a
-- text the client will not give us, never overwrites a saved note.
local function saveCurrentText()
  if not db or not S.edit or not S.edit.GetText then return end
  local tab = currentTab()
  if not tab or S.loadedTabId == nil or tab.id ~= S.loadedTabId then return end
  local text = safe(S.edit:GetText())
  if type(text) ~= "string" then return end
  -- 0.2.8: the one blank line kept below the last line is never saved.
  if S.autoPad and text:sub(-1) == "\n" then text = text:sub(1, -2) end
  local stillPadded
  text, stillPadded = ns.savedTextFor(text, S.padBase)
  if not stillPadded then S.padBase = nil end
  if type(text) ~= "string" then return end
  tab.text = text
end

-- 0.8.0 (Tim 14:39): per-tab switch for the right-hand price list (cost column + Total footer). On unless the tab says off.
function ns.Prices_On()
  return ns.tabPricesOn(currentTab())
end

-- 0.8.0: kit hook (price_toggle check): the live frames and the state of the right-hand price list.
function ns.Prices_ForTest()
  return { on = ns.Prices_On(), applied = S.pricesApplied, win = S.win, scroll = S.scroll, edit = S.edit,
    scrollChild = S.scrollChild, costScroll = S.costScroll, costText = S.costText, footer = S.footer, contentTop = S.contentTop }
end

local function refreshPrices()
  if not S.costText or not S.footer then return end
  if not ns.Prices_On() then
    -- Off: nothing to price, nothing shown (turning it back on repaints from the note).
    if S.costText.SetText then S.costText:SetText("") end
    if S.footer.SetText then S.footer:SetText("") end
    return
  end
  local text = ""
  if S.edit and S.edit.GetText then
    text = safe(S.edit:GetText()) or ""
  else
    local tab = currentTab()
    if tab then text = tab.text or "" end
  end
  if type(text) ~= "string" then text = "" end
  local summary = ns.summarizeNote(text, getCheapest)
  local lines = {}
  for i = 1, #summary.lines do
    local row = summary.lines[i]
    local name = (ns.calcItemName and ns.calcItemName(row.itemId, row.name)) or row.name or ("item " .. tostring(row.itemId))
    lines[#lines + 1] = name
    lines[#lines + 1] = "  " .. row.label
  end
  if S.costText.SetText then
    S.costText:SetText(table.concat(lines, "\n"))
  end
  local footer = summary.footer
  local status = priceStatus()
  if status == "missing" then
    footer = footer .. "\nForever AH Prices is not loaded; items show no price."
  elseif status == "noapi" then
    footer = footer .. "\nPrice lookup needs the Forever AH Prices PriceAPI file."
  end
  if S.footer.SetText then
    S.footer:SetText(footer)
  end
  -- 0.20.1 audit: the price list child stayed 200 px tall, so a long list
  -- could not scroll. Size it from the wrapped text, then refresh the range.
  if S.costChild and S.costScroll and S.costText then
    local measured = 0
    if S.costText.GetStringHeight then
      measured = tonumber(safe(S.costText:GetStringHeight())) or 0
    end
    local body = ""
    if S.costText.GetText then body = safe(S.costText:GetText()) or "" end
    local nLines = 1
    if type(body) == "string" and body ~= "" then
      for _ in body:gmatch("\n") do nLines = nLines + 1 end
    end
    local floorH = nLines * 14
    local textH = measured
    if floorH > textH then textH = floorH end
    local view = tonumber(safe(S.costScroll.GetHeight and S.costScroll:GetHeight())) or 200
    local childH = math.max(view, math.ceil(textH) + 8)
    local curH = tonumber(safe(S.costChild.GetHeight and S.costChild:GetHeight())) or 0
    if curH ~= childH then S.costChild:SetHeight(childH) end
    if S.costScroll.UpdateScrollChildRect then
      pcall(S.costScroll.UpdateScrollChildRect, S.costScroll)
    end
    if S.costScroll.GetVerticalScroll and S.costScroll.SetVerticalScroll then
      local cur = tonumber(safe(S.costScroll:GetVerticalScroll())) or 0
      local range
      if S.costScroll.GetVerticalScrollRange then
        range = tonumber(safe(S.costScroll:GetVerticalScrollRange())) or 0
      else
        range = childH - view
        if range < 0 then range = 0 end
      end
      if cur > range then S.costScroll:SetVerticalScroll(range) end
    end
  end
end

-- 0.3.5: every note opens at the top (Tim, Nov 22 2026 23:38 EST: "when i
-- open it the note open in the middle of the text"). Up to 0.3.4 nothing set
-- the cursor or the scroll on open: SetText leaves the box's cursor where the
-- client puts it (Blizzard's own boxes follow SetText with SetCursorPosition(0)
-- and SetVerticalScroll(0) to show the top, Blizzard_ScriptErrorsFrame.lua:
-- 209-215, GuildInfo.lua:143), our OnCursorChanged then scrolled the box to
-- keep that cursor in view, and the ScrollFrame kept its old offset from the
-- last time the window was open. Now: cursor 0 and scroll 0 right after
-- SetText, and again on the next two frames (C_Timer.After, Forever
-- UITimerDocumentation, Environment All) in case the client reports the
-- SetText cursor or a new scroll range a frame late. Never SetFocus (0.3.4);
-- write only when the value really differs (lesson 13); a click, focus, typing
-- or a map-pin highlight cancels the later passes.
local TOP_PASSES = 2

function ns.refreshNotePrices()
  refreshPrices()
end

local function applyTop(why)
  local edit, scroll = S.edit, S.scroll
  if not edit or not scroll then return end
  local curBefore, scrollBefore
  if edit.GetCursorPosition and edit.SetCursorPosition then
    curBefore = tonumber(safe(edit:GetCursorPosition()))
    if curBefore ~= 0 then edit:SetCursorPosition(0) end
  end
  if scroll.GetVerticalScroll and scroll.SetVerticalScroll then
    scrollBefore = tonumber(safe(scroll:GetVerticalScroll()))
    if scrollBefore ~= 0 then scroll:SetVerticalScroll(0) end
  end
  local slider = S.scrollSlider
  if slider and slider.GetValue and slider.SetValue then
    local sv = tonumber(safe(slider:GetValue()))
    if sv and sv ~= 0 then slider:SetValue(0) end
  end
  keylog("openTop", "via=" .. tostring(why) .. " cur=" .. tostring(curBefore) .. " scroll=" .. tostring(scrollBefore))
end

S.showTop = function(why)
  S.topGen = (S.topGen or 0) + 1
  local gen = S.topGen
  S.topWant = gen
  applyTop(why)
  local timer = rawget(_G, "C_Timer")
  if type(timer) ~= "table" or type(timer.After) ~= "function" then return end
  local text = S.edit and S.edit.GetText and safe(S.edit:GetText())
  local pass = 0
  local function later()
    pass = pass + 1
    if S.topWant ~= gen then return end
    local now = S.edit and S.edit.GetText and safe(S.edit:GetText())
    if now ~= text then S.topWant = nil; return end -- typed or loaded since
    applyTop(tostring(why) .. "+" .. pass)
    if pass < TOP_PASSES then
      timer.After(0, later)
    else
      S.topWant = nil
    end
  end
  timer.After(0, later)
end

local function loadTabIntoEdit()
  local tab = currentTab()
  local text = (tab and tab.text) or ""
  -- 0.3.26: when this note already has a marked Calc mats block, rewrite
  -- it from the currently loaded AH data (same writer as the button)
  -- before the text is shown. No-op if nothing changed (do not write
  -- tab.text). Notes with no block are left alone. Never SetFocus.
  if type(text) == "string" and ns.MatTrack_RefreshTextOnOpen then
    local ok, newText, _, changed = pcall(ns.MatTrack_RefreshTextOnOpen, text)
    if ok and changed == true and type(newText) == "string" and newText ~= text then
      if not (issecretvalue and issecretvalue(newText)) then
        -- Refresh can rebuild tab records, so fetch the live tab before writing.
        tab = currentTab() or tab
        if tab then
          local oldLines, newLines = 1, 1
          for _ in text:gmatch("\n") do oldLines = oldLines + 1 end
          for _ in newText:gmatch("\n") do newLines = newLines + 1 end
          tab.text = newText
          if oldLines ~= newLines then tab.matTrackSelection = nil end
        end
        text = newText
      end
    end
  end
  -- 0.13.1: enchant Calc mats blocks ("Enchant: <name> (<slot>)" heading) are refreshed the same way on open.
  if type(text) == "string" and ns.Enchant_RefreshNoteBlocks then
    local ok, newText, changed = pcall(ns.Enchant_RefreshNoteBlocks, text)
    if ok and changed == true and type(newText) == "string" and newText ~= text then
      if not (issecretvalue and issecretvalue(newText)) then
        local prevText = text
        text = newText
        if tab then
          -- Refresh can rebuild tab records, so fetch the live tab before writing.
          tab = currentTab() or tab
          local oldLines, newLines = 1, 1
          for _ in prevText:gmatch("\n") do oldLines = oldLines + 1 end
          for _ in newText:gmatch("\n") do newLines = newLines + 1 end
          tab.text = newText
          if oldLines ~= newLines then tab.matTrackSelection = nil end
        end
      end
    end
  end
  S.suppressSave = true
  S.loadedTabId = nil
  S.padBase = nil
  S.autoPad = false
  clearNoteSelection()
  if S.edit and S.edit.SetText then
    S.edit:SetText(text)
    S.loadedTabId = tab and tab.id or nil
  end
  S.suppressSave = false
  if S.edit and ns.NotesEdit_ResetBox then
    ns.NotesEdit_ResetBox(S.edit, text)
  end
  refreshPrices()
  if S.relayoutPrices then S.relayoutPrices() end -- 0.8.0
  if S.title and tab and S.title.SetText then
    S.title:SetText("Notes")
  end
  -- 0.3.5: every load (open, tab switch, new or deleted tab) starts at the top.
  if S.showTop then S.showTop("load") end
  if ns.MatTrack_OnTabLoaded then ns.MatTrack_OnTabLoaded() end
  if ns.QuestTrack_OnTabLoaded then ns.QuestTrack_OnTabLoaded() end
end

-- ---------------------------------------------------------------- popups (StaticPopup when present, otherwise a small built-in dialog)

local function popupEditBox(popup)
  if not popup then return nil end
  if popup.GetEditBox then
    local ok, eb = pcall(popup.GetEditBox, popup)
    if ok and eb then return eb end
  end
  if popup.editBox then return popup.editBox end
  local name = popup.GetName and popup:GetName()
  if type(name) == "string" and _G[name .. "EditBox"] then
    return _G[name .. "EditBox"]
  end
  return nil
end

local function popupEditText(popup)
  local eb = popupEditBox(popup)
  if eb and eb.GetText then
    local t = safe(eb:GetText())
    if type(t) == "string" then return t end
  end
  return ""
end

local fallbackPrompt

local function ensureFallbackPrompt()
  if fallbackPrompt then return fallbackPrompt end
  local f = CreateFrame("Frame", "ForeverPriceNotesPrompt", UIParent)
  f:SetWidth(320)
  f:SetHeight(120)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 80)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:Hide()
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fillColor(bg, 0.05, 0.05, 0.07, 0.96)
  local title = f:CreateFontString(nil, "OVERLAY")
  fontObject(title, "GameFontNormal")
  title:SetPoint("TOP", f, "TOP", 0, -12)
  title:SetWidth(300)
  f.fpnTitle = title
  local box = CreateFrame("EditBox", "ForeverPriceNotesPromptBox", f)
  fontObject(box, "GameFontHighlight")
  box:SetWidth(280)
  box:SetHeight(20)
  box:SetPoint("TOP", f, "TOP", 0, -40)
  -- 0.3.4: never auto-focus; the name is typed only after a click in the box.
  box:SetAutoFocus(false)
  if box.SetMaxLetters then box:SetMaxLetters(ns.MAX_TAB_NAME or 32) end
  local bbg = box:CreateTexture(nil, "BACKGROUND")
  bbg:SetAllPoints(box)
  fillColor(bbg, 0.15, 0.15, 0.18, 1)
  f.fpnBox = box
  local function accept()
    local cb = f.fpnAccept
    local text = box.GetText and (safe(box:GetText()) or "") or ""
    f:Hide()
    if cb then cb(text) end
  end
  local okBtn = CreateFrame("Button", nil, f)
  okBtn:SetWidth(80)
  okBtn:SetHeight(20)
  okBtn:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 40, 14)
  local okfs = okBtn:CreateFontString(nil, "OVERLAY")
  fontObject(okfs, "GameFontNormal")
  okfs:SetPoint("CENTER")
  okfs:SetText("OK")
  okBtn:SetScript("OnClick", accept)
  local cancel = CreateFrame("Button", nil, f)
  cancel:SetWidth(80)
  cancel:SetHeight(20)
  cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -40, 14)
  local cfs = cancel:CreateFontString(nil, "OVERLAY")
  fontObject(cfs, "GameFontNormal")
  cfs:SetPoint("CENTER")
  cfs:SetText("Cancel")
  cancel:SetScript("OnClick", function() f:Hide() end)
  box:SetScript("OnEnterPressed", accept)
  box:SetScript("OnEscapePressed", function() f:Hide() end)
  fallbackPrompt = f
  return f
end

local function promptForName(title, defaultText, onAccept)
  if StaticPopupDialogs and StaticPopup_Show then
    local key = "FOREVERPRICENOTES_NAME"
    StaticPopupDialogs[key] = {
      text = title or "Enter a name:",
      button1 = "OK",
      button2 = "Cancel",
      hasEditBox = true,
      maxLetters = ns.MAX_TAB_NAME or 32,
      timeout = 0,
      whileDead = 1,
      hideOnEscape = 1,
      OnShow = function(self)
        local eb = popupEditBox(self)
        if eb then
          if eb.SetText then eb:SetText(defaultText or "") end
          if eb.HighlightText and defaultText and defaultText ~= "" then
            pcall(eb.HighlightText, eb)
          end
        end
      end,
      OnAccept = function(self)
        if onAccept then onAccept(popupEditText(self)) end
      end,
      EditBoxOnEnterPressed = function(self)
        local parent = self.GetParent and self:GetParent() or self
        local text
        if self.GetText then
          text = safe(self:GetText()) or ""
        else
          text = popupEditText(parent)
        end
        if onAccept then onAccept(text) end
        if parent and parent.Hide then parent:Hide() end
      end,
      EditBoxOnEscapePressed = function(self)
        local parent = self.GetParent and self:GetParent()
        if parent and parent.Hide then parent:Hide() end
      end,
    }
    pcall(StaticPopup_Show, key)
    return
  end
  local f = ensureFallbackPrompt()
  f.fpnTitle:SetText(title or "Enter a name:")
  f.fpnAccept = onAccept
  f.fpnBox:SetText(defaultText or "")
  f:Show()
end

local function confirmDelete(tabName, onAccept)
  local text = string.format("Delete tab \"%s\"? This cannot be undone.", tabName or "")
  if StaticPopupDialogs and StaticPopup_Show then
    local key = "FOREVERPRICENOTES_DELETE"
    StaticPopupDialogs[key] = {
      text = text,
      button1 = "Delete",
      button2 = "Cancel",
      timeout = 0,
      whileDead = 1,
      hideOnEscape = 1,
      OnAccept = function()
        if onAccept then onAccept() end
      end,
    }
    pcall(StaticPopup_Show, key)
    return
  end
  -- Fallback: a yes/no using the name prompt's frame layout is awkward; use two prints
  -- and a tiny confirm frame.
  local f = ensureFallbackPrompt()
  f.fpnTitle:SetText(text)
  f.fpnBox:SetText("")
  if f.fpnBox.ClearFocus then f.fpnBox:ClearFocus() end
  f.fpnBox:Hide()
  f.fpnAccept = function()
    f.fpnBox:Show()
    if onAccept then onAccept() end
  end
  f:Show()
end

-- ---------------------------------------------------------------- tabs UI

local function hideTabMenu()
  if S.tabMenu then S.tabMenu:Hide() end
end


function ns.ApplyNotesScrollBar()
  local scroll = S.scroll
  if not scroll then return end
  local bar = S.scrollSlider
  local sb = scroll.ScrollBar
  if type(sb) == "table" and sb.ClearAllPoints then
    bar = sb
  end
  if type(bar) ~= "table" or not bar.ClearAllPoints then return end
  local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
  local btnH = ns.LAYOUT_SCROLL_BTN_H or 16
  local trackW = ns.LAYOUT_SCROLL_TRACK_W or 16
  local inset = -math.floor(((gutter - trackW) / 2) + 0.5)
  bar:ClearAllPoints()
  if bar.SetWidth then bar:SetWidth(trackW) end
  -- Keep Forever's 16 px arrow buttons inside the notes pane, in the gutter,
  -- never hanging over the zone map.
  bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", inset, -btnH)
  bar:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", inset, btnH)
end

local function overlayFrame()
  if not ns.MatTrack_OverlayFrame then return nil end
  return ns.MatTrack_OverlayFrame()
end

local function updateEditHeight()
  local edit, scroll = S.edit, S.scroll
  if not edit or not scroll then return end
  local scrollChild = S.scrollChild
  local sh = safe(scroll:GetHeight()) or 120
  sh = tonumber(sh) or 120
  local fontH = 14
  local text = ""
  if edit.GetText then text = safe(edit:GetText()) or "" end
  local lines = 1
  for _ in string.gmatch(text, "\n") do
    lines = lines + 1
  end
  local h = lines * fontH + 24
  -- 0.20.4: newline count alone underestimates wrapped EditBox text, so the
  -- plain scroll child must also cover the wrapped height.
  if ns.matTrackEstimateOverlayHeight then
    local wsw = tonumber(safe(scroll:GetWidth())) or 200
    local wrapW = wsw - (ns.LAYOUT_SCROLL_GUTTER or 22) - 4 - EDIT_INSET * 2
    if wrapW >= 40 then
      local wrapH = (tonumber(ns.matTrackEstimateOverlayHeight(text, wrapW, fontH)) or 0) + 24
      if wrapH > h then h = wrapH end
    end
  end
  if h < sh then h = sh end
  -- 0.3.20: colored overlay can wrap taller than the plaintext (have/need
  -- and PART n READY). The scroll child must be at least that tall or the
  -- overlay is clipped mid-note or, if parented wrong, draws off the window.
  local overlayH = 0
  if ns.MatTrack_ContentHeight then
    overlayH = tonumber(ns.MatTrack_ContentHeight()) or 0
    if overlayH > h then h = overlayH end
  end
  -- 0.2.9: only when the size really changes. Setting a multi-line box's
  -- size (even to the same value) made the client fire OnTextChanged on the
  -- next frame, whose script set the size again: one OnTextChanged every
  -- frame, forever (Tim's 0.2.8 key log, Nov 18 2026 09:58 EST). Compared
  -- with the size we set last, not GetHeight (the client may size the box
  -- itself). Blizzard's own scrolling edit boxes set the width once
  -- (Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua:90) and never
  -- from OnTextChanged.
  -- 0.20.4: size the plain scroll child, the EditBox, and the overlay
  -- together so they stay the same height while the note scrolls.
  local wrote = false
  if S.editSetH ~= h then
    S.editSetH = h
    edit:SetHeight(h)
    if scrollChild and scrollChild.SetHeight then scrollChild:SetHeight(h) end
    S.scrollChildGrowH = nil
    local overlay = overlayFrame()
    if overlay and overlay.SetHeight then overlay:SetHeight(h) end
    wrote = true
  end
  local sw = safe(scroll:GetWidth()) or 200
  sw = tonumber(sw) or 200
  local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
  local inner = sw - gutter - 4
  if inner < 20 then inner = math.max(8, sw - 8) end
  if sw > 20 and S.editSetW ~= inner then
    S.editSetW = inner
    -- scrollChild width is the source of truth. edit and overlay are
    -- anchored TOPLEFT+TOPRIGHT to it, but the Lua test stubs read GetWidth
    -- from the last SetWidth, so keep the explicit widths in sync.
    if scrollChild and scrollChild.SetWidth then scrollChild:SetWidth(inner) end
    edit:SetWidth(inner)
    local overlay = overlayFrame()
    if overlay and overlay.SetWidth then overlay:SetWidth(inner) end
    wrote = true
  end
  -- 0.20.1: after the scroll child grows or shrinks (Track mats overlay),
  -- refresh the scroll range so the thumb covers the last overlay line.
  -- Clamp so turning Track mats Off cannot leave a blank void below.
  if wrote or overlayH ~= (S.lastOverlayH or 0) then
    S.lastOverlayH = overlayH
    if scroll.UpdateScrollChildRect then
      pcall(scroll.UpdateScrollChildRect, scroll)
    end
    if scroll.GetVerticalScroll and scroll.SetVerticalScroll then
      local cur = tonumber(safe(scroll:GetVerticalScroll())) or 0
      local range
      if scroll.GetVerticalScrollRange then
        range = tonumber(safe(scroll:GetVerticalScrollRange())) or 0
      else
        local view = tonumber(safe(scroll:GetHeight())) or 0
        local child = scrollChild or edit
        local childH = tonumber(safe(child:GetHeight())) or 0
        range = childH - view
        if range < 0 then range = 0 end
      end
      if cur > range then
        scroll:SetVerticalScroll(range)
        local slider = S.scrollSlider
        if slider and slider.SetValue then slider:SetValue(range) end
      end
    end
  end
  if ns.ApplyNotesScrollBar then ns.ApplyNotesScrollBar() end
  if wrote and S.keylog then S.keylog("resize", "h=" .. tostring(h) .. " w=" .. tostring(S.editSetW)) end
end


-- 0.3.16: last known caret in each note, so Insert into note can land
-- where the user left the cursor after the box loses focus.
S.noteCursor = S.noteCursor or {}

local function rememberNoteCursor(_reason)
  if not S.edit or not S.edit.GetCursorPosition then return end
  local tab = currentTab()
  if not tab or not tab.id then return end
  local ok, v = pcall(S.edit.GetCursorPosition, S.edit)
  v = safe(v)
  v = tonumber(v)
  if ok and v then
    if v < 0 then v = 0 end
    S.noteCursor[tab.id] = v
  end
end
S.rememberNoteCursor = rememberNoteCursor

ns.NOTE_MAX_LETTERS = 20000

function ns.Note_InsertAtCursor(piece)
  if type(piece) ~= "string" or piece == "" then return false, 0 end
  local edit = S.edit
  if not edit then return false end
  if edit.HasFocus and edit:HasFocus() then
    rememberNoteCursor("insert-focused")
  end
  local tab = currentTab()
  local text = ""
  if edit.GetText then
    text = safe(edit:GetText()) or ""
  end
  local pos
  if tab and tab.id and S.noteCursor[tab.id] ~= nil then
    pos = S.noteCursor[tab.id]
  else
    pos = #text
  end
  if not ns.noteInsertAt or not ns.noteInsertPadding then
    return false
  end
  local padded, at = ns.noteInsertPadding(text, pos, piece)
  local limit = ns.NOTE_MAX_LETTERS or 20000
  local room = math.max(0, limit - #text)
  if #text + #padded > limit then
    return false, room
  end
  if padded:find("\n", 1, true) and tab then
    tab.matTrackSelection = nil
  end
  local usedInsert = false
  if edit.SetCursorPosition and edit.Insert then
    local okc = pcall(edit.SetCursorPosition, edit, at)
    if okc then
      local oki = pcall(edit.Insert, edit, padded)
      usedInsert = oki and true or false
    end
  end
  if not usedInsert and edit.SetText then
    local newText, newPos = ns.noteInsertAt(text, pos, piece)
    if newText ~= text then
      edit:SetText(newText)
    end
    at = newPos
  else
    at = at + #padded
  end
  if edit.SetCursorPosition then
    pcall(edit.SetCursorPosition, edit, at)
  end
  if tab and tab.id then
    S.noteCursor[tab.id] = at
  end
  -- SetFocus is returned from the Insert button's OnMouseUp in Calc.lua
  -- (lesson 19 / no_autofocus: only from a mouse-up/down handler).
  return true, math.max(0, limit - (#text + #padded))
end

-- 0.17.0: the note box holds the note it was loaded from (lesson 9), and the
-- notes view is showing, so Copy chat may insert into it.
function ns.Note_ReadyForInsert()
  if not S.edit or not db then return false end
  if S.win and S.win.IsShown and not S.win:IsShown() then return false end
  if ns.Views_NotesCovered and ns.Views_NotesCovered() then return false end
  local tab = currentTab()
  if not tab or S.loadedTabId == nil or tab.id ~= S.loadedTabId then return false end
  local text = S.edit.GetText and safe(S.edit:GetText())
  return type(text) == "string"
end

-- 0.3.35 (GB-41): open the Share to chat dialog on the current note.
function S.openShare(opts)
  if not ns.Share_Open then return end
  if ns.Share_Build then
    ns.Share_Build({
      safe = safe,
      getDB = function() return db end,
      getText = function()
        local t = S.edit and S.edit.GetText and safe(S.edit:GetText())
        return type(t) == "string" and t or ""
      end,
      getCursor = function()
        local c = S.edit and S.edit.GetCursorPosition and safe(S.edit:GetCursorPosition())
        return tonumber(c) or 0
      end,
    })
  end
  ns.Share_Open(opts or {})
end

-- Share shows on the notes view only (Quests and Gold sessions hide it).
function S.paintShareBtn()
  if not S.shareBtn then return end
  local other = ns.Views_NotesCovered()
  S.shareBtn:SetShown(not other)
end

-- 0.17.0: Chat shows where Share shows; leaving the notes view closes its popup.
function S.paintChatBtn()
  if not S.chatBtn then return end
  local other = ns.Views_NotesCovered()
  S.chatBtn:SetShown(not other)
  if other and ns.ChatCopy_Close then ns.ChatCopy_Close() end
end

-- 0.7.0: the fixed tabs right to left (the order layoutTabs chains them), each with the view it opens.
function S.fixedTabList()
  local out = {}
  local function add(btn, def, view)
    if btn then out[#out + 1] = { btn = btn, w = btn.fpnWidth or def, view = view } end
  end
  add(S.goldTab, 92, "Sessions"); add(S.questTab, 60, "Quests"); add(S.miningTab, 56, "Mining")
  add(S.ahTab, 34, "AH"); add(S.profTab, 44, "Prof"); add(S.settingsTab, 60, "Settings")
  add(S.gearTab, 64, "GearPlan"); add(S.tierTab, 40, "Tier")
  if S.pvpTab and ns.PvP and ns.PvP.TabVisible and ns.PvP.TabVisible(db) then
    add(S.pvpTab, 36, "PvP")
  end
  add(S.errorsTab, 52, "Errors") -- Errors tab, left of PvP
  return out
end
function S.activeFixedView()
  if not ns.Views_NotesCovered then return nil end
  local _, name = ns.Views_NotesCovered()
  return name
end

local function layoutTabs()
  if not S.win or not S.tabButtons then return end
  -- 0.14.0 (bug found while testing tab reordering, present in 0.13.1 and older): after a tab is deleted the extra
  -- button stays in S.tabButtons (hidden by refreshTabButtons). Counting #S.tabButtons here showed that stale button
  -- again as a second copy of the old last tab, and offered it in More. Only the buttons for real tabs take part.
  local nTabs = math.min(#S.tabButtons, #((db and db.tabs) or {}))
  if S.paintShareBtn then S.paintShareBtn() end
  if S.paintChatBtn then S.paintChatBtn() end
  local winW = safe(S.win:GetWidth()) or 520
  winW = tonumber(winW) or 520
  local plusW = 24
  local moreW = 50
  -- 0.3.6/0.3.9: fixed Gold sessions and Quests tabs sit left of +.
  local goldW = S.goldTab and ((S.goldTab.fpnWidth or 92) + 4) or 0
  local questW = S.questTab and ((S.questTab.fpnWidth or 60) + 4) or 0
  -- 0.3.35: fixed Mining tab sits left of Quests.
  local miningW = S.miningTab and ((S.miningTab.fpnWidth or 56) + 4) or 0
  -- 0.3.37: fixed AH tab sits left of Mining.
  local ahW = S.ahTab and ((S.ahTab.fpnWidth or 34) + 4) or 0
  -- 0.3.39: fixed Profs tab sits left of AH.
  local profW = S.profTab and ((S.profTab.fpnWidth or 44) + 4) or 0
  -- 0.3.44: fixed Settings tab sits left of Profs.
  local settingsW = S.settingsTab and ((S.settingsTab.fpnWidth or 60) + 4) or 0
  -- 0.6.0: fixed Gear Plan tab sits left of Settings.
  local gearW = S.gearTab and ((S.gearTab.fpnWidth or 64) + 4) or 0
  -- 0.7.0: fixed Tier tab sits left of Gear Plan.
  local tierW = S.tierTab and ((S.tierTab.fpnWidth or 40) + 4) or 0
  -- 0.15.0: PvP sits left of Tier. Hidden when the tab toggle or every sub-view is off.
  local pvpOn = S.pvpTab and ns.PvP and ns.PvP.TabVisible and ns.PvP.TabVisible(db)
  local pvpW = pvpOn and ((S.pvpTab.fpnWidth or 36) + 4) or 0
  if S.pvpTab and not pvpOn then S.pvpTab:Hide() end
  -- Errors tab sits left of PvP.
  local errorsW = S.errorsTab and ((S.errorsTab.fpnWidth or 52) + 4) or 0
  local maxW = winW - 20 - plusW - 8 - goldW - questW - miningW - ahW - profW - settingsW - gearW - tierW - pvpW - errorsW
  -- 0.6.0: when the fixed tabs leave less than 60 px, the note tabs start on the second row (full width)
  -- instead of running under the fixed tabs (ns.Layout_TabRowBase, LayoutPlan.lua).
  local rowBase = ns.Layout_TabRowBase and ns.Layout_TabRowBase(maxW) or 0
  if rowBase > 0 then maxW = winW - 20 - 8 end
  -- 0.3.44: 60 (was 80) so the note tabs stay clear of the fixed tabs at the 480 px minimum width.
  if maxW < 60 then maxW = 60 end

  local widths = {}
  for i = 1, nTabs do
    widths[i] = S.tabButtons[i].fpnWidth or 60
  end

  -- Try packing into at most MAX_TAB_ROWS rows, leaving room for More if needed.
  local function pack(startIndex, leaveMore)
    local rows, row, cx = 1, 1, 0
    local visible = {}
    local limit = maxW
    if leaveMore then limit = maxW - moreW - 4 end
    for i = startIndex, nTabs do
      local w = widths[i]
      if cx > 0 and cx + w > limit then
        row = row + 1
        cx = 0
        if row > MAX_TAB_ROWS - rowBase then
          return visible, rows, false
        end
        rows = row
      end
      visible[#visible + 1] = i
      cx = cx + w + 4
    end
    return visible, rows, true
  end

  local visible, _, allFit = pack(1, false)
  local showMore = false
  if not allFit then
    showMore = true
    -- Keep the current tab visible: start packing from 1 but stop when full,
    -- then ensure the current tab is in the list.
    visible = pack(1, true)
    local currentId = db and db.lastTab
    local currentIdx
    for i = 1, nTabs do
      if S.tabButtons[i].fpnId == currentId then
        currentIdx = i
        break
      end
    end
    local inView = false
    if currentIdx then
      for i = 1, #visible do
        if visible[i] == currentIdx then inView = true break end
      end
      if not inView then
        -- Pin the current tab as the first button and pack the rest after it.
        visible = { currentIdx }
        local cx = widths[currentIdx] + 4
        local row = 1
        local limit = maxW - moreW - 4
        for i = 1, nTabs do
          if i ~= currentIdx then
            local w = widths[i]
            if cx > 0 and cx + w > limit then
              row = row + 1
              cx = 0
              if row > MAX_TAB_ROWS - rowBase then break end
            end
            visible[#visible + 1] = i
            cx = cx + w + 4
          end
        end
      end
    end
  end

  local shown = {}
  for i = 1, #visible do shown[visible[i]] = true end

  local row, cx = rowBase, 10
  local limit = maxW
  if showMore then limit = maxW - moreW - 4 end
  for i = 1, #S.tabButtons do
    local btn = S.tabButtons[i]
    if shown[i] then
      local w = widths[i]
      if cx > 10 and cx + w > (limit + 10) then
        row = row + 1
        cx = 10
      end
      btn:Show()
      if btn.ClearAllPoints then btn:ClearAllPoints() end
      btn:SetPoint("TOPLEFT", S.win, "TOPLEFT", cx, -28 - row * TAB_ROW_H)
      btn:SetWidth(w)
      cx = cx + w + 4
    else
      btn:Hide()
    end
  end
  S.tabRows = row + 1
  ns._fpnTabRows = S.tabRows
  if S.moreBtn then
    if showMore then
      if cx > 10 and cx + moreW > maxW + 10 then
        row = row + 1
        cx = 10
        S.tabRows = row + 1
      end
      if S.moreBtn.ClearAllPoints then S.moreBtn:ClearAllPoints() end
      S.moreBtn:SetPoint("TOPLEFT", S.win, "TOPLEFT", cx, -28 - row * TAB_ROW_H)
      S.moreBtn:Show()
      -- Store hidden tabs for the More menu.
      S.hiddenTabs = {}
      for i = 1, nTabs do
        if not shown[i] then
          S.hiddenTabs[#S.hiddenTabs + 1] = S.tabButtons[i]
        end
      end
    else
      S.moreBtn:Hide()
      S.hiddenTabs = {}
    end
  end
  if S.plusBtn then
    if S.plusBtn.ClearAllPoints then S.plusBtn:ClearAllPoints() end
    S.plusBtn:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8, -28)
    S.plusBtn:Show()
  end
  if S.goldTab then
    S.goldTab:ClearAllPoints()
    S.goldTab:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8 - 22 - 4, -28)
    S.goldTab:Show()
  end
  if S.questTab then
    local goldShift = (S.goldTab and ((S.goldTab.fpnWidth or 92) + 4) or 0)
    S.questTab:ClearAllPoints()
    S.questTab:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8 - 22 - 4 - goldShift, -28)
    S.questTab:Show()
  end
  if S.miningTab then
    local shift = (S.goldTab and ((S.goldTab.fpnWidth or 92) + 4) or 0)
      + (S.questTab and ((S.questTab.fpnWidth or 60) + 4) or 0)
    S.miningTab:ClearAllPoints()
    S.miningTab:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8 - 22 - 4 - shift, -28)
    S.miningTab:Show()
  end
  if S.ahTab then
    local shift = (S.goldTab and ((S.goldTab.fpnWidth or 92) + 4) or 0)
      + (S.questTab and ((S.questTab.fpnWidth or 60) + 4) or 0)
      + (S.miningTab and ((S.miningTab.fpnWidth or 56) + 4) or 0)
    S.ahTab:ClearAllPoints()
    S.ahTab:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8 - 22 - 4 - shift, -28)
    S.ahTab:Show()
  end
  if S.profTab then
    local shift = (S.goldTab and ((S.goldTab.fpnWidth or 92) + 4) or 0)
      + (S.questTab and ((S.questTab.fpnWidth or 60) + 4) or 0)
      + (S.miningTab and ((S.miningTab.fpnWidth or 56) + 4) or 0)
      + (S.ahTab and ((S.ahTab.fpnWidth or 34) + 4) or 0)
    S.profTab:ClearAllPoints()
    S.profTab:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8 - 22 - 4 - shift, -28)
    S.profTab:Show()
  end
  if S.settingsTab then
    local shift = (S.goldTab and ((S.goldTab.fpnWidth or 92) + 4) or 0)
      + (S.questTab and ((S.questTab.fpnWidth or 60) + 4) or 0)
      + (S.miningTab and ((S.miningTab.fpnWidth or 56) + 4) or 0)
      + (S.ahTab and ((S.ahTab.fpnWidth or 34) + 4) or 0)
      + (S.profTab and ((S.profTab.fpnWidth or 44) + 4) or 0)
    S.settingsTab:ClearAllPoints()
    S.settingsTab:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8 - 22 - 4 - shift, -28)
    S.settingsTab:Show()
  end
  if S.gearTab then
    local shift = (S.goldTab and ((S.goldTab.fpnWidth or 92) + 4) or 0)
      + (S.questTab and ((S.questTab.fpnWidth or 60) + 4) or 0)
      + (S.miningTab and ((S.miningTab.fpnWidth or 56) + 4) or 0)
      + (S.ahTab and ((S.ahTab.fpnWidth or 34) + 4) or 0)
      + (S.profTab and ((S.profTab.fpnWidth or 44) + 4) or 0)
      + (S.settingsTab and ((S.settingsTab.fpnWidth or 60) + 4) or 0)
    S.gearTab:ClearAllPoints()
    S.gearTab:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8 - 22 - 4 - shift, -28)
    S.gearTab:Show()
  end
  if S.tierTab then
    local shift = (S.goldTab and ((S.goldTab.fpnWidth or 92) + 4) or 0)
      + (S.questTab and ((S.questTab.fpnWidth or 60) + 4) or 0)
      + (S.miningTab and ((S.miningTab.fpnWidth or 56) + 4) or 0)
      + (S.ahTab and ((S.ahTab.fpnWidth or 34) + 4) or 0)
      + (S.profTab and ((S.profTab.fpnWidth or 44) + 4) or 0)
      + (S.settingsTab and ((S.settingsTab.fpnWidth or 60) + 4) or 0)
      + (S.gearTab and ((S.gearTab.fpnWidth or 64) + 4) or 0)
    S.tierTab:ClearAllPoints()
    S.tierTab:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8 - 22 - 4 - shift, -28)
    S.tierTab:Show()
  end
  if pvpOn and S.pvpTab then
    local shift = (S.goldTab and ((S.goldTab.fpnWidth or 92) + 4) or 0)
      + (S.questTab and ((S.questTab.fpnWidth or 60) + 4) or 0)
      + (S.miningTab and ((S.miningTab.fpnWidth or 56) + 4) or 0)
      + (S.ahTab and ((S.ahTab.fpnWidth or 34) + 4) or 0)
      + (S.profTab and ((S.profTab.fpnWidth or 44) + 4) or 0)
      + (S.settingsTab and ((S.settingsTab.fpnWidth or 60) + 4) or 0)
      + (S.gearTab and ((S.gearTab.fpnWidth or 64) + 4) or 0)
      + (S.tierTab and ((S.tierTab.fpnWidth or 40) + 4) or 0)
    S.pvpTab:ClearAllPoints()
    S.pvpTab:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8 - 22 - 4 - shift, -28)
    S.pvpTab:Show()
  end
  if S.errorsTab then
    local shift = (S.goldTab and ((S.goldTab.fpnWidth or 92) + 4) or 0)
      + (S.questTab and ((S.questTab.fpnWidth or 60) + 4) or 0)
      + (S.miningTab and ((S.miningTab.fpnWidth or 56) + 4) or 0)
      + (S.ahTab and ((S.ahTab.fpnWidth or 34) + 4) or 0)
      + (S.profTab and ((S.profTab.fpnWidth or 44) + 4) or 0)
      + (S.settingsTab and ((S.settingsTab.fpnWidth or 60) + 4) or 0)
      + (S.gearTab and ((S.gearTab.fpnWidth or 64) + 4) or 0)
      + (S.tierTab and ((S.tierTab.fpnWidth or 40) + 4) or 0)
      + (pvpW or 0)
    S.errorsTab:ClearAllPoints()
    S.errorsTab:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -8 - 22 - 4 - shift, -28)
    S.errorsTab:Show()
  end
  -- 0.7.0 (mockup 070_5): when the fixed tabs do not fit the window, the ones that do not fit
  -- go into a "More..." menu next to +. The tab of the view showing, then PvP, Tier, and Gear Plan stay.
  -- One planner (ns.Layout_FixedTabs, LayoutPlan.lua) the kit checks too.
  S.hiddenFixed = {}
  local fixedPlan = ns.Layout_FixedTabs and ns.Layout_FixedTabs(winW, S.fixedTabList(), S.activeFixedView(), S.FIXED_MORE_W)
  if fixedPlan and fixedPlan.overflow then
    for i, e in ipairs(fixedPlan.tabs) do
      local off = fixedPlan.offsets[i]
      if off then
        e.btn:ClearAllPoints()
        e.btn:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -off, -28)
        e.btn:Show()
      else
        e.btn:Hide()
        S.hiddenFixed[#S.hiddenFixed + 1] = e.btn
      end
    end
    if S.fixedMoreBtn then
      S.fixedMoreBtn:ClearAllPoints()
      S.fixedMoreBtn:SetPoint("TOPRIGHT", S.win, "TOPRIGHT", -fixedPlan.moreOffset, -28)
      S.fixedMoreBtn:Show()
    end
  elseif S.fixedMoreBtn then
    S.fixedMoreBtn:Hide()
  end
  local tabH = (S.tabRows or 1) * TAB_ROW_H
  local top = 28 + tabH + 4
  -- 0.3.1: kill tracker bar docked under the tabs (KillTracker.lua).
  local killH = 0
  if ns.Kill_Layout then
    if ns.Kill_SetTop then ns.Kill_SetTop(top) end
    killH = tonumber(ns.Kill_Layout(top)) or 0
  end
  S.killBarH = killH
  top = top + killH
  -- 0.3.20: reserved mat-track row sits in the notes column at `top`;
  -- the notes scroll starts below it. Map / gold stay at `top`.
  local notesTop = top
  local pricesOn = ns.Prices_On() -- 0.8.0: this tab's price list switch
  local costW = pricesOn and COST_W or 0
  S.pricesApplied = pricesOn
  local notesView = not ns.Views_NotesCovered()
  if notesView then
    notesTop = top + (ns.MatTrack_RowH and ns.MatTrack_RowH() or 22)
  end
  S.notesTop = notesTop
  S.contentTop = top -- 0.8.0: where the toolbar strip must start (kit check)
  if S.scroll then
    S.scroll:ClearAllPoints()
    S.scroll:SetPoint("TOPLEFT", S.win, "TOPLEFT", 10, -notesTop)
    S.scroll:SetPoint("BOTTOMRIGHT", S.win, "BOTTOMRIGHT", -(costW + 16), 42)
  end
  if S.costScroll then
    S.costScroll:ClearAllPoints()
    S.costScroll:SetPoint("TOPLEFT", S.scroll, "TOPRIGHT", 8, 0)
    S.costScroll:SetPoint("BOTTOMRIGHT", S.win, "BOTTOMRIGHT", -10, 42)
    if S.costScroll.SetShown and not pricesOn then S.costScroll:SetShown(false) end -- 0.8.0: Prices: Off
  end
  if S.footer then
    S.footer:ClearAllPoints()
    S.footer:SetPoint("BOTTOMLEFT", S.win, "BOTTOMLEFT", 12, 8)
    S.footer:SetPoint("BOTTOMRIGHT", S.win, "BOTTOMRIGHT", -12, 8)
    -- 0.3.41 (Tim t6672u video): the note's price total ("Total: 0g 0s 0c
    -- (0 items, 0 without price)") belongs to the notes view only; it was
    -- left showing under the Quests, Gold, Mining, AH and Profs views.
    if S.footer.SetShown then S.footer:SetShown(notesView and pricesOn) end
  end
  updateEditHeight()
  if ns.Map_Layout then ns.Map_Layout() end
  if ns.Sessions_Layout then ns.Sessions_Layout(top, S.win) end
  if ns.Quests_Layout then ns.Quests_Layout(top) end
  if ns.Mining_Layout then ns.Mining_Layout(top) end
  if ns.AH_Layout then ns.AH_Layout(top) end
  if ns.Prof_Layout then ns.Prof_Layout(top) end
  if ns.Settings_Layout then ns.Settings_Layout(top) end
  if ns.GearPlan_Layout then ns.GearPlan_Layout(top) end
  if ns.Tier_Layout then ns.Tier_Layout(top) end
  if ns.PvP_Layout then ns.PvP_Layout(top) end
  if ns.Errors_Layout then ns.Errors_Layout(top) end
  -- Linked quests sit under the note (not under Quests or Gold sessions).
  S.linkedH = 0
  if ns.Linked_Refresh and not ns.Views_NotesCovered() then
    local right = costW + 16
    if ns.Map_IsVisible and ns.Map_IsVisible() and ns.Map_ReservedWidth then
      right = (ns.Map_ReservedWidth() or 0) + 16
    end
    -- When the calculator is docked, linked quests stay under the note only.
    if ns.Calc_IsOpen and ns.Calc_IsOpen() then
      local calcW = ns.LAYOUT_CALC_W or 360
      local calcWinW = tonumber(safe(S.win:GetWidth())) or 0
      if ns.Map_IsVisible and ns.Map_IsVisible() then
        local notesW = calcWinW - 10 - right
        if notesW - 8 - calcW >= 200 then
          right = right + calcW + 8
        end
      elseif calcWinW >= (ns.WINDOW_DEFAULT_W or 720) then
        right = calcW + 16
      end
    end
    local lh = ns.Linked_Layout(10, right, 42, notesTop) or 0
    S.linkedH = lh or 0
    if lh > 0 and S.scroll then
      S.scroll:ClearAllPoints()
      S.scroll:SetPoint("TOPLEFT", S.win, "TOPLEFT", 10, -notesTop)
      S.scroll:SetPoint("BOTTOMRIGHT", S.win, "BOTTOMRIGHT", -right, 42 + lh)
    end
    if ns.ApplyNotesScrollBar then ns.ApplyNotesScrollBar() end
  elseif ns.Linked_Layout then
    -- 0.3.47 (Tim t6841u): a view covers the notes column: hide the tracked-quest block too (it stayed on
    -- screen under Profs, Settings, Gold, AH and Mining because only the Quests view hid it).
    ns.Linked_Layout(10, COST_W + 16, 42, notesTop)
  end
  if ns.Calc_Layout then ns.Calc_Layout() end
  if ns.MatTrack_Layout then ns.MatTrack_Layout() end
end

-- 0.8.0: a tab switch can change the price list switch; re-lay the window only when it differs from what is laid out.
S.relayoutPrices = function()
  if S.win and S.pricesApplied ~= nil and S.pricesApplied ~= ns.Prices_On() then layoutTabs() end
end

local function highlightLocationInEdit(mapID, x, y)
  if not S.edit or not S.edit.GetText then return end
  local text = safe(S.edit:GetText()) or ""
  local startAt, finish = ns.findLocationLinkSpan(text, mapID, x, y)
  if not startAt then return end
  S.topWant = nil -- 0.3.5: a pin highlight is a deliberate spot; keep it
  if S.edit.HighlightText then
    -- EditBox offsets are 0-based on many clients; pcall either convention.
    if not pcall(S.edit.HighlightText, S.edit, startAt - 1, finish) then
      pcall(S.edit.HighlightText, S.edit, startAt, finish)
    end
  end
  if S.edit.SetCursorPosition then
    pcall(S.edit.SetCursorPosition, S.edit, finish)
  end
end

local function selectTab(id)
  hideTabMenu()
  ns.Views_ShowOnly(nil) -- 0.3.48: one place (Logic.lua)
  saveCurrentText()
  local tab, err = ns.setCurrentTab(db, id)
  if not tab then
    if err then say(err) end
    return
  end
  loadTabIntoEdit()
  if S.refreshTabButtons then S.refreshTabButtons() end
end

local function showTabMenu(tabBtn)
  if not tabBtn or not tabBtn.fpnId then return end
  hideTabMenu()
  local menu = S.tabMenu
  if not menu then return end
  menu.fpnId = tabBtn.fpnId
  menu.fpnName = tabBtn.fpnName
  if menu.ClearAllPoints then menu:ClearAllPoints() end
  menu:SetPoint("TOPLEFT", tabBtn, "BOTTOMLEFT", 0, -2)
  local canDelete = ns.tabCount(db) > 1
  -- 0.14.0: Move left / Move right say so when the tab is already at that end.
  local _, at = ns.getTab(db, tabBtn.fpnId)
  if menu.fpnMoveLeftLabel then menu.fpnMoveLeftLabel:SetText((at and at > 1) and "Move left" or "Move left (first)") end
  if menu.fpnMoveRightLabel then menu.fpnMoveRightLabel:SetText((at and at < ns.tabCount(db)) and "Move right" or "Move right (last)") end
  if menu.fpnDeleteLabel then
    if canDelete then
      menu.fpnDeleteLabel:SetText("Delete")
    else
      menu.fpnDeleteLabel:SetText("Delete (last tab)")
    end
  end
  menu:Show()
  if ns.RaiseMenu then ns.RaiseMenu(menu) end
end

-- 0.7.0: the same menu lists the note tabs that did not fit (More) or the fixed tabs that did not fit
-- (More... next to +, see layoutTabs). fixed = true for the second.
local function showMoreMenu(fixed)
  hideTabMenu()
  local list = fixed and S.hiddenFixed or S.hiddenTabs
  local anchor = fixed and S.fixedMoreBtn or S.moreBtn
  if not S.moreMenu or not list or not anchor then return end
  local menu = S.moreMenu
  -- Rebuild simple rows.
  if menu.fpnRows then
    for i = 1, #menu.fpnRows do
      menu.fpnRows[i]:Hide()
    end
  else
    menu.fpnRows = {}
  end
  local n = #list
  if n < 1 then return end
  local rowH = 18
  local contentH = n * rowH
  local h = 8 + contentH
  if h > 220 then h = 220 end
  menu:SetHeight(h)
  menu:SetWidth(160)
  if menu.SetClipsChildren then menu:SetClipsChildren(true) end
  if not menu.fpnScroll then
    local scroll = CreateFrame("ScrollFrame", nil, menu)
    scroll:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4)
    scroll:SetPoint("BOTTOMRIGHT", menu, "BOTTOMRIGHT", -4, 4)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetWidth(152)
    scroll:SetScrollChild(child)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
      local cur = tonumber(safe(self:GetVerticalScroll())) or 0
      local maxV = tonumber(safe(self:GetVerticalScrollRange())) or 0
      cur = cur - (tonumber(safe(delta)) or 0) * rowH
      if cur < 0 then cur = 0 end
      if cur > maxV then cur = maxV end
      self:SetVerticalScroll(cur)
    end)
    menu.fpnScroll = scroll
    menu.fpnChild = child
  end
  menu.fpnChild:SetWidth(152)
  menu.fpnChild:SetHeight(math.max(rowH, contentH))
  if menu.fpnScroll.SetVerticalScroll then menu.fpnScroll:SetVerticalScroll(0) end
  for i = 1, n do
    local src = list[i]
    local row = menu.fpnRows[i]
    if not row then
      row = CreateFrame("Button", nil, menu.fpnChild)
      row:SetHeight(rowH)
      row:SetPoint("TOPLEFT", menu.fpnChild, "TOPLEFT", 0, -((i - 1) * rowH))
      row:SetPoint("TOPRIGHT", menu.fpnChild, "TOPRIGHT", 0, -((i - 1) * rowH))
      local fs = row:CreateFontString(nil, "OVERLAY")
      fontObject(fs, "GameFontHighlightSmall")
      fs:SetPoint("LEFT", row, "LEFT", 4, 0)
      fs:SetPoint("RIGHT", row, "RIGHT", -4, 0)
      fs:SetJustifyH("LEFT")
      row.fpnLabel = fs
      local hl = row:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(row)
      fillColor(hl, 1, 1, 1, 0.12)
      menu.fpnRows[i] = row
    end
    row.fpnId = src.fpnId
    if fixed then
      row.fpnLabel:SetText((src.fpnLabel and src.fpnLabel.GetText and src.fpnLabel:GetText()) or "Tab")
      row:SetScript("OnClick", function()
        S.moreMenu:Hide()
        local fn = src.GetScript and src:GetScript("OnClick")
        if fn then fn(src, "LeftButton") end
      end)
    else
      row.fpnLabel:SetText(src.fpnName or "Tab")
      row:SetScript("OnClick", function(self)
        S.moreMenu:Hide()
        selectTab(self.fpnId)
      end)
    end
    row:Show()
  end
  if menu.ClearAllPoints then menu:ClearAllPoints() end
  local bottom = nil
  if anchor.GetBottom then
    local okB, b = pcall(anchor.GetBottom, anchor)
    b = okB and safe(b) or nil
    if type(b) == "number" then bottom = b end
  end
  local openAbove = bottom ~= nil and bottom < (h + 8)
  if fixed then
    if openAbove then
      menu:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, 2)
    else
      menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2)
    end
  else
    if openAbove then
      menu:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 2)
    else
      menu:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
    end
  end
  menu:Show()
  if ns.RaiseMenu then ns.RaiseMenu(menu) end
end

function S.refreshTabButtons()
  if not S.win or not db then return end
  S.tabButtons = S.tabButtons or {}
  local tabs = db.tabs or {}
  -- Hide leftover buttons when the count shrinks.
  for i = #tabs + 1, #S.tabButtons do
    S.tabButtons[i]:Hide()
  end
  for i = 1, #tabs do
    local tab = tabs[i]
    local btn = S.tabButtons[i]
    if not btn then
      btn = CreateFrame("Button", nil, S.win)
      btn:SetHeight(20)
      btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      local bg = btn:CreateTexture(nil, "BACKGROUND")
      bg:SetAllPoints(btn)
      btn.fpnBg = bg
      local fs = btn:CreateFontString(nil, "OVERLAY")
      fontObject(fs, "GameFontNormalSmall")
      fs:SetPoint("LEFT", btn, "LEFT", 8, 0)
      fs:SetPoint("RIGHT", btn, "RIGHT", -8, 0)
      btn.fpnLabel = fs
      local hl = btn:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(btn)
      fillColor(hl, 1, 1, 1, 0.12)
      btn:SetScript("OnClick", function(self, button)
        -- 0.14.0: the click that ends a drag (TabOrder.lua) only moved the tab; it must not also select it.
        if self.fpnDragSuppress then self.fpnDragSuppress = nil return end
        button = safe(button)
        if button == "RightButton" then
          showTabMenu(self)
          return
        end
        selectTab(self.fpnId)
      end)
      -- 0.14.0: drag a tab to a new place (TabOrder.lua; the order is the order of db.tabs).
      if ns.TabOrder_Attach then ns.TabOrder_Attach(btn) end
      S.tabButtons[i] = btn
    end
    btn.fpnId = tab.id
    btn.fpnName = tab.name
    btn.fpnLabel:SetText(tab.name or "Tab")
    local w = 60
    if btn.fpnLabel.GetStringWidth then
      local ok, sw = pcall(btn.fpnLabel.GetStringWidth, btn.fpnLabel)
      sw = safe(sw)
      if ok and type(sw) == "number" then w = sw + 16 end
    else
      w = #(tab.name or "Tab") * 7 + 16
    end
    if w < 44 then w = 44 end
    if w > 140 then w = 140 end
    btn.fpnWidth = w
    if tab.id == db.lastTab and not ns.Views_NotesCovered() then
      fillColor(btn.fpnBg, 0.25, 0.3, 0.4, 1)
    else
      fillColor(btn.fpnBg, 0.12, 0.12, 0.16, 1)
    end
    btn:Show()
  end
  layoutTabs()
end

local function onCreateTab(name)
  -- 0.3.48: one place (Logic.lua). 0.3.47 left Quests out of this copy, so a new tab made from the
  -- Quests view loaded under the Quests panel; now the new note is shown, like selectTab.
  ns.Views_ShowOnly(nil)
  -- Save the open tab before the new tab becomes current.
  saveCurrentText()
  local tab, err = ns.addTab(db, name)
  if not tab then
    say(err or "Could not create that tab.")
    return
  end
  loadTabIntoEdit()
  S.refreshTabButtons()
  -- 0.3.4: do not SetFocus on the new tab. Typing starts after a click in the box
  -- so movement keys keep working if the window was already open.
end

-- 0.20.12: create a note tab from the Quests Track dropdown without leaving Quests.
-- Same ns.addTab path as the Notes "+" button; does not call Views_ShowOnly(nil).
local function createTabKeepView(name)
  saveCurrentText()
  local tab, err = ns.addTab(db, name)
  if not tab then
    say(err or "Could not create that tab.")
    return nil, err
  end
  if S.refreshTabButtons then S.refreshTabButtons() end
  layoutTabs()
  return tab
end

local function onRenameTab(id, name)
  local tab, err = ns.renameTab(db, id, name)
  if not tab then
    say(err or "Could not rename that tab.")
    return
  end
  S.refreshTabButtons()
end

local function onDeleteTab(id)
  saveCurrentText()
  local ok, err = ns.deleteTab(db, id)
  if not ok then
    say(err or "Could not delete that tab.")
    return
  end
  loadTabIntoEdit()
  S.refreshTabButtons()
end

-- ---------------------------------------------------------------- main window

-- ---------------------------------------------------------------- cursor tracking and click-to-place
-- (0.2.4 drew its own caret texture here; removed in 0.3.0, see below.)
-- Nothing here touches a Blizzard frame.

-- 0.3.0: no caret texture of our own any more. With 0.2.9 the client's own
-- cursor draws in this box: native up/down move it (Tim's 0.2.9 key log,
-- Nov 18 2026 10:19 EST: CursorChanged ctx=1 on every arrow press) and Tim
-- saw two cursors side by side (10:19 EST, "now there's a double cursor").
-- Our 0.2.4 texture was drawn at the OnCursorChanged x/y from the box's
-- top-left, while the client draws its own inside the text insets, so the
-- two never lined up. The ticker stays for the kept blank line and drag
-- selection; the cursor position is still recorded for click placement.
buildCaret = function(edit, win)
  if S.caretTicker or not edit then return end
  local ticker = CreateFrame("Frame", nil, win)
  ticker:Hide()
  ticker.fpnElapsed = 0
  ticker:SetScript("OnUpdate", function(self, elapsed)
    -- 0.2.8: count ticks for the key log (proves whether this driver runs).
    S.tickCount = (S.tickCount or 0) + 1
    if not S.tickLogged then
      S.tickLogged = true
      if S.keylog then S.keylog("tick1") end
    end
    -- 0.2.8: our own drag selection while the left button is held.
    if S.dragTick then S.dragTick() end
    -- 0.3.31: Cmd/Ctrl+Z undo (and Shift+Z redo) while the box has focus.
    -- Detected here, not from OnKeyDown (lesson 12).
    if S.edit and ns.NotesEdit_Poll then ns.NotesEdit_Poll(S.edit) end
    -- 0.2.9: keep a blank line below the last line, one frame after the
    -- event that asked for it (cursor or text change, focus, mouse-up), the
    -- way Blizzard's scrolling edit boxes note a cursor change in
    -- OnCursorChanged and act on it in OnUpdate
    -- (Blizzard_SharedXML/Shared/InputBox/InputBoxTemplates.lua:36-39, 45).
    -- Nothing is written unless the cursor is on the last line.
    -- 0.3.34: restore links a paste lost, one frame after the paste.
    if S.linkWant and S.relinkPaste then S.relinkPaste() end
    if S.lineBelowWant then
      local why = S.lineBelowWant
      S.lineBelowWant = nil
      if ensureLineBelow then ensureLineBelow(why) end
    end
    self.fpnElapsed = (self.fpnElapsed or 0) + (tonumber(elapsed) or 0)
  end)
  S.caretTicker = ticker
  local measure = win:CreateFontString(nil, "BACKGROUND")
  fontObject(measure, "ChatFontNormal")
  if measure.SetJustifyH then measure:SetJustifyH("LEFT") end
  if measure.SetWordWrap then pcall(measure.SetWordWrap, measure, true) end
  if measure.SetNonSpaceWrap then pcall(measure.SetNonSpaceWrap, measure, true) end
  measure:Hide()
  S.measure = measure
  -- 0.2.5: unwrapped width of a piece of one line, to find the clicked spot.
  local measureLine = win:CreateFontString(nil, "BACKGROUND")
  fontObject(measureLine, "ChatFontNormal")
  if measureLine.SetWordWrap then pcall(measureLine.SetWordWrap, measureLine, false) end
  measureLine:Hide()
  S.measureLine = measureLine
end

caretFocus = function(on)
  S.caretOn = on and true or false
  S.framePos, S.pendingDown = nil, nil
  S.tickLogged = nil
  if not S.caretTicker then return end
  if on then
    S.caretTicker.fpnElapsed = 0
    S.caretTicker:Show()
  else
    S.caretTicker:Hide()
  end
end

caretMove = function(x, y, h)
  if not S.edit then return end
  x, y, h = tonumber(safe(x)), tonumber(safe(y)), tonumber(safe(h))
  if not x or not y then return end
  if not h or h <= 0 then h = CARET_DEFAULT_H end
  S.caretX, S.caretY, S.caretH = x, y, h
  S.cursorChangedAt = GetTime and tonumber(safe(GetTime())) or nil
end

local function measureText(text)
  local m = S.measure
  if not m or not m.GetStringHeight then return nil, nil end
  local w = tonumber(safe(S.edit and S.edit:GetWidth())) or 0
  if w > EDIT_INSET * 2 + 10 then m:SetWidth(w - EDIT_INSET * 2) end
  m:SetText("X")
  local lineH = tonumber(safe(m:GetStringHeight()))
  local textH
  if text ~= "" then
    m:SetText(text)
    textH = tonumber(safe(m:GetStringHeight()))
  else
    textH = 0
  end
  m:SetText("")
  return textH, lineH
end

-- Unwrapped pixel width of s in the notes font, or nil when the client
-- cannot tell us (then clicks land at the end of the clicked line).
local function lineWidthOf(s)
  local m = S.measureLine
  if not m or not m.SetText or not m.GetStringWidth then return nil end
  m:SetText(s)
  local w = tonumber(safe(m:GetStringWidth()))
  m:SetText("")
  return w
end

-- 0.2.5: remember where a left click started, so a drag (text selection)
-- is left alone and we can tell whether the client moved the cursor itself.
-- 0.3.3: a drag selects between the client's own cursor positions. Tim's
-- 0.3.2 key log (Nov 19 2026) measured that the Forever client itself moves
-- this box's cursor to the character under the mouse: once after the press
-- (CursorChanged one frame after MouseDown: press anchor=485 -> cur=564) and
-- on every frame the mouse crosses a character while the button is held
-- (dragSel ours 470 vs client 551, 451 vs 531, 375 vs 449). Our own 0.2.8
-- mouse-to-character estimate (posUnderMouse) was about one wrapped line
-- (~78 characters) off, and its SetCursorPosition/HighlightText fought the
-- client every frame. Now: anchor = the client's cursor right after the
-- press, end = the latest client cursor while the button is held; we only
-- call HighlightText, never SetCursorPosition, during a drag. Events our own
-- HighlightText may cause are ignored (S.dragWriting).
local function nativeCursor()
  local edit = S.edit
  if not edit or not edit.GetCursorPosition then return nil end
  return tonumber(safe(edit:GetCursorPosition()))
end

-- Never select the kept blank line itself.
local function clampKept(pos)
  local edit = S.edit
  if not pos or not edit or not edit.GetText then return pos end
  local text = safe(edit:GetText())
  if type(text) ~= "string" then return pos end
  if pos > #text then pos = #text end
  if S.autoPad and pos == #text and text:sub(-1) == "\n" then pos = #text - 1 end
  if pos < 0 then pos = 0 end
  return pos
end

local function noteMouseDown(button)
  button = safe(button)
  if button ~= nil and button ~= "LeftButton" then return end
  local cx, cy
  if GetCursorPosition then cx, cy = GetCursorPosition() end
  S.downX, S.downY = tonumber(safe(cx)), tonumber(safe(cy))
  S.downAt = GetTime and tonumber(safe(GetTime())) or nil
  local edit = S.edit
  if edit and edit.SetFocus and not (edit.HasFocus and edit:HasFocus()) then edit:SetFocus() end
  S.dragSel = nil
  S.dragging, S.dragMoved, S.dragLast = true, false, nil
  -- Provisional anchor: where the client's cursor is now. If the client
  -- moved it here before this script ran, or the press landed on the spot
  -- it already had (no CursorChanged), this is already right; otherwise the
  -- client's first CursorChanged after the press replaces it (noteNativeCursor).
  S.dragAnchor = nativeCursor()
  S.dragAnchorPending = true
  S.dragNat = S.dragAnchor
  if S.keylog then
    S.keylog("press", string.format("mx=%s my=%s nat=%s anchor=%s", fmtv(S.downX), fmtv(S.downY),
      fmtv(S.dragNat), fmtv(S.dragAnchor)))
  end
end

-- 0.3.3: the client's own cursor moved (OnCursorChanged). Returns true when
-- it was taken for the drag.
local function noteNativeCursor(cur)
  if S.dragWriting or not S.dragging then return false end
  cur = tonumber(cur)
  if not cur then return false end
  if S.dragAnchorPending and not S.dragMoved then
    -- The press landed: the first client move before the mouse has really
    -- moved (> 4 px) is the anchor.
    local still = true
    if GetCursorPosition and S.downX and S.downY then
      local cx, cy = GetCursorPosition()
      cx, cy = tonumber(safe(cx)), tonumber(safe(cy))
      local scale = tonumber(safe(S.edit and S.edit.GetEffectiveScale and S.edit:GetEffectiveScale())) or 1
      if scale <= 0 then scale = 1 end
      if cx and cy and math.max(math.abs(cx - S.downX), math.abs(cy - S.downY)) / scale > 4 then still = false end
    end
    if still then
      S.dragAnchor, S.dragAnchorPending = cur, false
      if S.keylog then S.keylog("anchor", "nat=" .. fmtv(cur) .. " via=cursor") end
    end
  end
  S.dragNat = cur
  return true
end
S.noteNativeCursor = noteNativeCursor

-- Select from the anchor to the client's latest cursor position.
local function applyDragSelection(final)
  local edit = S.edit
  if not edit or not S.dragAnchor then return end
  local nat = S.dragNat or nativeCursor()
  if not nat then return end
  local a, b = clampKept(S.dragAnchor), clampKept(nat)
  if b < a then a, b = b, a end
  local key = a .. ":" .. b
  if key == S.dragLast and not final then return end
  S.dragLast = key
  S.dragAnchorPending = false
  -- 0.20.1: keep the last non-empty highlight so Track mats can still read
  -- it after the toolbar click clears EditBox focus.
  if a ~= b then
    S.selA, S.selB = a, b
    S.noteSelCaret = nat
  end
  if final and ns.Share_NoteSelection then
    local t = edit.GetText and safe(edit:GetText())
    ns.Share_NoteSelection(type(t) == "string" and t or nil, a, b)
  end
  local ok, err = true, nil
  if edit.HighlightText then
    S.dragWriting = true
    ok, err = pcall(edit.HighlightText, edit, a, b)
    S.dragWriting = false
  end
  if S.keylog then
    S.keylog(final and "dragEnd" or "dragSel", string.format("nat=%s anchor=%s a=%s b=%s ok=%s%s",
      fmtv(nat), fmtv(S.dragAnchor), a, b, fmtv(ok), ok and "" or (" err=" .. tostring(err):sub(1, 80))))
  end
end

local function dragTick()
  if not S.dragging then return end
  local isDown = _G and rawget(_G, "IsMouseButtonDown")
  if type(isDown) == "function" and not isDown("LeftButton") then
    -- Released outside our box: keep the selection as it is.
    S.dragging = false
    if S.dragMoved then S.dragSel = GetTime and tonumber(safe(GetTime())) or 0 end
    S.downX, S.downY, S.downAt = nil, nil, nil
    return
  end
  if not GetCursorPosition or not S.downX or not S.downY then return end
  local cx, cy = GetCursorPosition()
  cx, cy = tonumber(safe(cx)), tonumber(safe(cy))
  if not cx or not cy then return end
  local scale = tonumber(safe(S.edit and S.edit.GetEffectiveScale and S.edit:GetEffectiveScale())) or 1
  if scale <= 0 then scale = 1 end
  if math.max(math.abs(cx - S.downX), math.abs(cy - S.downY)) / scale > 4 then
    S.dragMoved = true
    applyDragSelection(false)
  end
end
S.dragTick = dragTick

-- Clicks on or above the last line: put the cursor on the clicked line
-- (0.2.4 left this to the client, and in game the cursor never moved back
-- up). Text is never changed here.
local function placeOnClickedLine(edit, text, offset, cx, cy, scale, lineH)
  if S.downX and S.downY and cx and cy then
    local moved = math.max(math.abs(cx - S.downX), math.abs(cy - S.downY)) / scale
    if moved > 4 then return end -- a drag to select text: keep the selection
  end
  local width = tonumber(safe(edit:GetWidth())) or 0
  width = width - EDIT_INSET * 2
  local widthOf = nil
  if width > 10 and lineWidthOf("X") then widthOf = lineWidthOf end
  local xOff
  local left = edit.GetLeft and tonumber(safe(edit:GetLeft()))
  if left and cx then xOff = cx / scale - left - EDIT_INSET end
  local spot = ns.cursorForClick(text, offset, xOff, lineH, width, widthOf)
  if not spot or not edit.SetCursorPosition then return end
  local cur = edit.GetCursorPosition and tonumber(safe(edit:GetCursorPosition()))
  -- The client placed the cursor during this click on the clicked line:
  -- keep its exact spot.
  local clientMoved = S.cursorChangedAt and S.downAt and S.cursorChangedAt >= S.downAt
  local kept = cur and clientMoved and cur >= spot.lineStart and cur <= spot.lineEnd
  -- 0.3.3: diagnostic only. This click path still uses our estimate
  -- (ns.cursorForClick), which the 0.3.2 drag log showed can be about one
  -- wrapped line off; it keeps the client's spot when that is on the
  -- estimated line. Log both so the next key log shows whether it moves the
  -- cursor away from the client's spot.
  if S.keylog then
    S.keylog("clickPlace", string.format("nat=%s est=%s line=%s-%s kept=%s", fmtv(cur), fmtv(spot.pos),
      fmtv(spot.lineStart), fmtv(spot.lineEnd), fmtv(kept and true or false)))
  end
  if kept then return end
  edit:SetCursorPosition(spot.pos)
end

placeCursorAtClick = function(button)
  button = safe(button)
  if button ~= nil and button ~= "LeftButton" then return end
  local edit = S.edit
  if not edit or not edit.GetText or not edit.Insert then return end
  if edit.SetFocus and not (edit.HasFocus and edit:HasFocus()) then edit:SetFocus() end
  if not GetCursorPosition or not edit.GetTop then return end
  local top = tonumber(safe(edit:GetTop()))
  local scale = tonumber(safe(edit.GetEffectiveScale and edit:GetEffectiveScale())) or 1
  local cx, cy = GetCursorPosition()
  cx, cy = tonumber(safe(cx)), tonumber(safe(cy))
  if not top or not cy or scale <= 0 then return end
  -- 0.2.8: a drag selects text; never pad or move the cursor after it.
  local wasDrag = S.dragging and (S.dragMoved or (S.downX and S.downY and
    math.max(math.abs(cx - S.downX), math.abs(cy - S.downY)) / scale > 4))
  S.dragging = false
  if wasDrag then
    S.dragMoved = true
    S.dragSel = GetTime and tonumber(safe(GetTime())) or 0
    applyDragSelection(true)
    S.downX, S.downY, S.downAt = nil, nil, nil
    return
  end
  local offset = top - cy / scale - EDIT_INSET
  local text = safe(edit:GetText())
  if type(text) ~= "string" then return end
  local textH, lineH = measureText(text)
  if not lineH or lineH <= 0 then lineH = CARET_DEFAULT_H end
  local add = ns.clickPadding(text, offset, textH, lineH)
  if add <= 0 then
    placeOnClickedLine(edit, text, offset, cx, cy, scale, lineH)
    clearNoteSelection()
    S.downX, S.downY, S.downAt = nil, nil, nil
    return
  end
  clearNoteSelection()
  S.downX, S.downY, S.downAt = nil, nil, nil
  -- Remember the text before the padding: blank lines alone are not saved
  -- (0.2.9: without the kept blank line below, which is never saved).
  local base = text
  if S.autoPad and base:sub(-1) == "\n" then base = base:sub(1, -2) end
  base = ns.savedTextFor(base, S.padBase)
  S.padBase = base
  if edit.SetCursorPosition then edit:SetCursorPosition(#text) end
  edit:Insert(string.rep("\n", add))
end

-- 0.2.6-0.2.8 marked a down-arrow press from OnArrowPressed (and 0.2.7
-- from OnKeyDown) and added a line one frame later. 0.2.9 has no arrow or key
-- script by default (like Blizzard's macro box, Blizzard_MacroUI.xml:123-143,
-- and AceGUI's MultiLineEditBox): the kept blank line below does that job.

-- 0.2.8: keep one blank line below the last line while the box has focus,
-- so the client's own arrow keys always have a line to move down to. In
-- game (Tim, Nov 18 2026 09:40 EST) the client's arrows did move between
-- existing lines, while neither 0.2.6 nor 0.2.7 ever added a line from the
-- key events. Asked for by OnCursorChanged, OnTextChanged, focus and mouse-up, done on our next frame;
-- no key event is needed. The kept line is never saved (saveCurrentText),
-- and blank lines the cursor passed are only saved once text is typed below.
-- 0.3.34 (Tim, Nov 28 2026, t6481u: "if i copy paste a quest, it removes
-- the linkage"). The client clipboard keeps only the text the player sees,
-- so Cmd+V brings back a plain "[The Mithril Kid]" with no |Hquest: link
-- (or, on a client that keeps codes, an escaped "||Hquest:" shown as code
-- text). OnTextChanged only notes the paste; this runs one frame later from
-- our ticker (never from the box's own event, lesson 13), restores the link
-- from links already in notes, links cut this session, or the quest log,
-- folds that write into the paste's own undo step (lesson 47), and tracks a
-- pasted quest here when another note already tracks it. Nothing here ever
-- untracks a quest, and the Tracked quests block still never writes text.
S.linkMemory = S.linkMemory or {}
local function questLogTitles()
  local out = {}
  if not ns.QuestTrack_ReadLog or not ns.buildQuestLink then return out end
  local ok, list = pcall(ns.QuestTrack_ReadLog)
  if not ok or type(list) ~= "table" then return out end
  local seen = {}
  for i = 1, #list do
    local e = list[i]
    if type(e) == "table" and type(e.title) == "string" and e.id and not seen[e.id] then
      seen[e.id] = true
      local link = ns.buildQuestLink(e.id, e.level or 0, e.title)
      if link then
        out[e.title] = out[e.title] or {}
        table.insert(out[e.title], link)
      end
    end
  end
  return out
end

local function relinkPaste()
  local want = S.linkWant
  S.linkWant = nil
  if type(want) ~= "table" or not S.edit or not ns.NoteLinks_OnPaste then return end
  if S.suppressSave or S.padBusy then return end
  local text = safe(S.edit:GetText())
  -- The text moved on since the paste (more typing in the same frame): skip.
  if type(text) ~= "string" or text ~= want.new then return end
  local tab = currentTab()
  if not tab or S.loadedTabId == nil or tab.id ~= S.loadedTabId then return end
  local memory = {}
  for title, set in pairs(S.linkMemory) do
    memory[title] = {}
    for k, v in pairs(set) do memory[title][k] = v end
  end
  if db and type(db.tabs) == "table" then
    for i = 1, #db.tabs do ns.NoteLinks_Remember(memory, db.tabs[i].text) end
  end
  ns.NoteLinks_Remember(memory, want.old)
  local cursor = tonumber(safe(S.edit:GetCursorPosition())) or #text
  local newText, newCursor, quests = ns.NoteLinks_OnPaste(want.old, text, cursor, memory, questLogTitles())
  if type(newText) == "string" and newText ~= text then
    if ns.NotesEdit_ApplyAmend then
      ns.NotesEdit_ApplyAmend(S.edit, newText, newCursor)
    else
      S.edit:SetText(newText)
      if S.edit.SetCursorPosition then S.edit:SetCursorPosition(newCursor) end
    end
    S.lastSeenText = newText
    if S.keylog then S.keylog("relink", "n=" .. tostring(#newText - #text)) end
    saveCurrentText()
    updateEditHeight()
    refreshPrices()
    if ns.MatTrack_OnNoteText then ns.MatTrack_OnNoteText() end
  end
  -- Keep tracking with the quest: pasted into this note while another note
  -- tracks it, it is tracked here too (once; Quest_LinkToNote never adds a
  -- second copy).
  if ns.NoteLinks_TrackPlan and ns.QuestTrack_Track and type(quests) == "table" and #quests > 0 then
    local add = ns.NoteLinks_TrackPlan(db, tab.id, quests)
    for i = 1, #add do
      if ns.QuestTrack_Track(add[i]) then
        local title
        local found = ns.NoteLinks_Find(S.edit:GetText() or "")
        for j = 1, #found do if found[j].id == add[i] then title = found[j].title break end end
        say("Also tracking " .. (title and ("[" .. title .. "]") or "the pasted quest") .. " in this note.")
      end
    end
  end
end
S.relinkPaste = relinkPaste

ensureLineBelow = function(why)
  local edit = S.edit
  if S.padBusy or S.suppressSave or not edit or not edit.GetText then return end
  if not (edit.HasFocus and edit:HasFocus()) then return end
  if S.dragging or S.dragSel then return end -- never break a drag selection
  -- The left button is physically down: the client may be placing the
  -- cursor for a click; decide after the click (IsMouseButtonDown is used
  -- the same way in Blizzard_SharedXML/HybridScrollFrame.lua:76).
  local isDown = _G and rawget(_G, "IsMouseButtonDown")
  if type(isDown) == "function" then
    local okD, down = pcall(isDown, "LeftButton")
    if okD and safe(down) then return end
  end
  -- A mouse button is down (click or drag): leave the click/selection alone.
  if S.downAt then
    local now = GetTime and tonumber(safe(GetTime()))
    if not now or now - S.downAt < 2 then return end
    S.downX, S.downY, S.downAt = nil, nil, nil
  end
  if not edit.GetCursorPosition or not edit.SetCursorPosition or not edit.Insert then return end
  local text = safe(edit:GetText())
  local cur = tonumber(safe(edit:GetCursorPosition()))
  if type(text) ~= "string" or not cur then return end
  if not ns.onLastLine(text, cur) then return end
  S.padBusy = true
  local ok, err = pcall(function()
    local base = text
    if S.autoPad and base:sub(-1) == "\n" then base = base:sub(1, -2) end
    S.padBase = ns.savedTextFor(base, S.padBase)
    S.autoPad = true
    edit:SetCursorPosition(#text)
    edit:Insert("\n")
    edit:SetCursorPosition(cur)
  end)
  S.padBusy = false
  if S.keylog then
    S.keylog(ok and "lineBelow" or "lineBelowErr", ok and ("via=" .. tostring(why)) or tostring(err):sub(1, 120))
  end
end

-- 0.2.9: ask for the kept line; done on the next frame by our own ticker.
local function wantLineBelow(why)
  S.lineBelowWant = why or "?"
end

local function buildWindow()
  local win = CreateFrame("Frame", "ForeverPriceNotesFrame", UIParent)
  win:SetWidth(DEFAULT_W)
  win:SetHeight(DEFAULT_H)
  win:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  win:SetFrameStrata("DIALOG")
  if win.SetToplevel then win:SetToplevel(true) end
  if win.SetClampedToScreen then win:SetClampedToScreen(true) end
  win:SetMovable(true)
  if win.SetResizable then win:SetResizable(true) end
  setResizeBounds(win)
  win:EnableMouse(true)
  -- 0.3.9: move only from the title bar. The whole window used to be
  -- RegisterForDrag, so a drag on the resize grip started a move instead
  -- of a width+height resize (Tim, Nov 24 2026 20:27 EST: "I can only
  -- move it up and down").
  local titleBar = CreateFrame("Frame", "ForeverPriceNotesTitleBar", win)
  titleBar:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
  titleBar:SetPoint("TOPRIGHT", win, "TOPRIGHT", -24, 0)
  titleBar:SetHeight(24)
  titleBar:EnableMouse(true)
  titleBar:RegisterForDrag("LeftButton")
  titleBar:SetScript("OnDragStart", function()
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    win:StartMoving()
  end)
  titleBar:SetScript("OnDragStop", function()
    win:StopMovingOrSizing()
    saveLayout()
  end)
  S.titleBar = titleBar
  win:SetScript("OnHide", function()
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    if ns.Map_HideMenus then ns.Map_HideMenus() end
    if ns.NotesEdit_CloseMenu then ns.NotesEdit_CloseMenu("owner") end
    -- X, Escape, hideWindow, and any parent hide all land here. Clear focus so
    -- movement keys work after the window closes (lesson 19).
    clearNoteSelection()
    local noteBox = S.edit
    if noteBox and noteBox.HasFocus and noteBox:HasFocus() then noteBox:ClearFocus() end
    local calcBox = S.calcEdit
    if calcBox and calcBox.HasFocus and calcBox:HasFocus() then calcBox:ClearFocus() end
    saveCurrentText()
    if ns.ChatCopy_Close then ns.ChatCopy_Close() end -- 0.17.0
    if ns.Quests_CloseTrackDrop then ns.Quests_CloseTrackDrop() end -- 0.20.12
    if ns.Quests_CloseRepDrop then ns.Quests_CloseRepDrop() end
    saveLayout()
    if ns.KeepPlace_Save then ns.KeepPlace_Save() end -- 0.20.14
  end)
  win:SetScript("OnSizeChanged", function()
    layoutTabs()
    updateEditHeight()
  end)

  local bg = win:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(win)
  fillColor(bg, 0.04, 0.04, 0.06, 0.96)
  local bar = win:CreateTexture(nil, "BORDER")
  bar:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
  bar:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
  bar:SetHeight(24)
  fillColor(bar, 0.15, 0.15, 0.2, 1)

  local title = win:CreateFontString(nil, "OVERLAY")
  fontObject(title, "GameFontNormal")
  title:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -6)
  title:SetWidth(230) -- 0.3.48: a width and one line, so a long title never runs under the chrome buttons
  title:SetJustifyH("LEFT")
  if title.SetWordWrap then title:SetWordWrap(false) end
  title:SetText("Notes")
  S.title = title

  local okClose, close = pcall(CreateFrame, "Button", nil, win, "UIPanelCloseButton")
  if not okClose or not close then
    close = CreateFrame("Button", nil, win)
    close:SetWidth(24)
    close:SetHeight(24)
    local cfs = close:CreateFontString(nil, "OVERLAY")
    fontObject(cfs, "GameFontNormal")
    cfs:SetPoint("CENTER")
    cfs:SetText("X")
  end
  close:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
  close:SetScript("OnClick", function() win:Hide() end)

  local function chromeButton(name, width, text, onClick, tooltip)
    local b = CreateFrame("Button", name, win)
    b:SetWidth(width)
    b:SetHeight(18)
    local bbg = b:CreateTexture(nil, "BACKGROUND")
    bbg:SetAllPoints(b)
    fillColor(bbg, 0.18, 0.22, 0.3, 1)
    b.fpnBg = bbg
    local fs = b:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontNormalSmall")
    fs:SetPoint("CENTER")
    fs:SetText(text)
    b.fpnLabel = fs
    b:SetScript("OnClick", onClick)
    -- 0.3.13: the title bar is a full-width mouse-enabled sibling that
    -- overlaps these buttons. Without a higher frame level, a click on
    -- Calc (or Map / Add my location) hits the title bar and does nothing.
    if titleBar and titleBar.GetFrameLevel and b.SetFrameLevel then
      local lvl = (titleBar:GetFrameLevel() or 1) + 5
      pcall(b.SetFrameLevel, b, lvl)
    end
    b:SetScript("OnEnter", function(self)
      if not GameTooltip or not tooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      if GameTooltip.SetText then GameTooltip:SetText(tooltip) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
    return b
  end

  local locBtn = chromeButton("ForeverPriceNotesAddLoc", 110, "Add my location", function()
    if ns.Map_AddMyLocation then ns.Map_AddMyLocation() end
  end, "Insert a link to your current map position")
  locBtn:SetPoint("TOPRIGHT", win, "TOPRIGHT", -28, -3)

  local mapBtn = chromeButton("ForeverPriceNotesMapToggle", ns.LAYOUT_MAP_BTN_W or 76, "Map: Off", function()
    if ns.Map_Toggle then ns.Map_Toggle() end
  end, "Map On: the zone map is shown on the right. Click to hide or show it. Also /pnotes map.")
  mapBtn:SetPoint("TOPRIGHT", locBtn, "TOPLEFT", -4, 0)
  if ns.Map_SetToggleLabel then ns.Map_SetToggleLabel(mapBtn.fpnLabel, mapBtn) end
  S.mapToggle = mapBtn
  S.addLocBtn = locBtn

  local calcBtn = chromeButton("ForeverPriceNotesCalcToggle", ns.LAYOUT_CALC_BTN_W or 52, "Calc", function()
    if ns.Calc_Toggle then ns.Calc_Toggle() end
  end, "Show or hide the notes calculator")
  calcBtn:SetPoint("TOPRIGHT", mapBtn, "TOPLEFT", -4, 0)
  S.calcToggle = calcBtn

  -- 0.3.32b: Best in Slot window (own frame, built and loaded on first click).
  local bisBtn = chromeButton("ForeverPriceNotesBISToggle", ns.LAYOUT_BIS_BTN_W or 40, "BIS", function()
    if ns.BIS_Toggle then ns.BIS_Toggle() end
  end, "Best in Slot gear by class, spec and level (Forever sources)")
  bisBtn:SetPoint("TOPRIGHT", calcBtn, "TOPLEFT", -4, 0)
  S.bisToggle = bisBtn

  -- 0.3.35 (GB-41): Share to chat, notes view only (left of BIS).
  local shareBtn = chromeButton("ForeverPriceNotesShareBtn", ns.LAYOUT_SHARE_BTN_W or 50, "Share", function()
    S.openShare({})
  end, "Share this note, a section, your selection or a quest chain to chat (preview first)")
  shareBtn:SetPoint("TOPRIGHT", bisBtn, "TOPLEFT", -4, 0)
  S.shareBtn = shareBtn

  -- 0.17.0: Copy chat popup (notes view only, left of Share).
  local chatBtn = chromeButton("ForeverPriceNotesChatBtn", ns.LAYOUT_CHAT_BTN_W or 44, "Chat", function()
    if ns.ChatCopy_Toggle then ns.ChatCopy_Toggle() end
  end, "Copy chat: show recent chat lines so you can select and copy them, or insert them into this note")
  chatBtn:SetPoint("TOPRIGHT", shareBtn, "TOPLEFT", -4, 0)
  S.chatBtn = chatBtn

  -- + button (new tab)
  local plus = CreateFrame("Button", "ForeverPriceNotesNewTab", win)
  plus:SetWidth(22)
  plus:SetHeight(20)
  local pbg = plus:CreateTexture(nil, "BACKGROUND")
  pbg:SetAllPoints(plus)
  fillColor(pbg, 0.2, 0.35, 0.2, 1)
  local pfs = plus:CreateFontString(nil, "OVERLAY")
  fontObject(pfs, "GameFontNormal")
  pfs:SetPoint("CENTER")
  pfs:SetText("+")
  plus:SetScript("OnClick", function()
    hideTabMenu()
    promptForName("Enter a name for the new tab:", "", onCreateTab)
  end)
  plus:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then GameTooltip:SetText("Create a new tab") end
    GameTooltip:Show()
  end)
  plus:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  S.plusBtn = plus

  -- 0.3.6: fixed "Gold sessions" tab (not a note tab; never in db.tabs).
  local gtab = CreateFrame("Button", "ForeverPriceNotesGoldTab", win)
  gtab:SetHeight(20)
  local gbg = gtab:CreateTexture(nil, "BACKGROUND")
  gbg:SetAllPoints(gtab)
  gtab.fpnBg = gbg
  local ghl = gtab:CreateTexture(nil, "HIGHLIGHT")
  ghl:SetAllPoints(gtab)
  fillColor(ghl, 1, 1, 1, 0.12)
  local gfs = gtab:CreateFontString(nil, "OVERLAY")
  fontObject(gfs, "GameFontNormalSmall")
  gfs:SetPoint("CENTER")
  gfs:SetText("Gold sessions")
  gtab.fpnLabel = gfs
  local gw = 92
  if gfs.GetStringWidth then
    local okW, sw = pcall(gfs.GetStringWidth, gfs)
    sw = tonumber(safe(sw))
    if okW and sw and sw > 20 then gw = math.floor(sw + 16) end
  end
  gtab:SetWidth(gw)
  gtab.fpnWidth = gw
  gtab:SetScript("OnClick", function()
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    ns.Views_ShowOnly("Sessions") -- 0.3.48: one place (Logic.lua)
  end)
  gtab:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then GameTooltip:SetText("Saved gold sessions") end
    GameTooltip:Show()
  end)
  gtab:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  S.goldTab = gtab
  S.paintGoldTab = function(shown)
    if shown then
      fillColor(gbg, 0.52, 0.42, 0.1, 1)
      if gfs.SetTextColor then gfs:SetTextColor(1, 1, 1) end
    else
      fillColor(gbg, 0.36, 0.29, 0.08, 1)
      if gfs.SetTextColor then gfs:SetTextColor(1, 0.82, 0) end
    end
  end
  S.paintGoldTab(false)

  -- 0.3.9: fixed "Quests" tab (not a note tab; never in db.tabs).
  local qtab = CreateFrame("Button", "ForeverPriceNotesQuestTab", win)
  qtab:SetHeight(20)
  local qbg = qtab:CreateTexture(nil, "BACKGROUND")
  qbg:SetAllPoints(qtab)
  qtab.fpnBg = qbg
  local qhl = qtab:CreateTexture(nil, "HIGHLIGHT")
  qhl:SetAllPoints(qtab)
  fillColor(qhl, 1, 1, 1, 0.12)
  local qfs = qtab:CreateFontString(nil, "OVERLAY")
  fontObject(qfs, "GameFontNormalSmall")
  qfs:SetPoint("CENTER")
  qfs:SetText("Quests")
  qtab.fpnLabel = qfs
  local qw = 60
  if qfs.GetStringWidth then
    local okW, sw = pcall(qfs.GetStringWidth, qfs)
    sw = tonumber(safe(sw))
    if okW and sw and sw > 20 then qw = math.floor(sw + 16) end
  end
  qtab:SetWidth(qw)
  qtab.fpnWidth = qw
  qtab:SetScript("OnClick", function()
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    ns.Views_ShowOnly("Quests") -- 0.3.48: one place (Logic.lua)
  end)
  qtab:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then GameTooltip:SetText("Forever quests") end
    GameTooltip:Show()
  end)
  qtab:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  S.questTab = qtab
  S.paintQuestTab = function(qshown)
    if qshown then
      fillColor(qbg, 0.42, 0.36, 0.12, 1)
      if qfs.SetTextColor then qfs:SetTextColor(1, 1, 1) end
    else
      fillColor(qbg, 0.28, 0.24, 0.10, 1)
      if qfs.SetTextColor then qfs:SetTextColor(1, 0.82, 0) end
    end
  end
  S.paintQuestTab(false)

  -- 0.3.35: fixed "Mining" tab (merged ForeverMining 0.1.9; not a note tab,
  -- never in db.tabs). Sits left of Quests.
  local mtab = CreateFrame("Button", "ForeverPriceNotesMiningTab", win)
  mtab:SetHeight(20)
  local mbg0 = mtab:CreateTexture(nil, "BACKGROUND")
  mbg0:SetAllPoints(mtab)
  mtab.fpnBg = mbg0
  local mhl = mtab:CreateTexture(nil, "HIGHLIGHT")
  mhl:SetAllPoints(mtab)
  fillColor(mhl, 1, 1, 1, 0.12)
  local mfs0 = mtab:CreateFontString(nil, "OVERLAY")
  fontObject(mfs0, "GameFontNormalSmall")
  mfs0:SetPoint("CENTER")
  mfs0:SetText("Mining")
  mtab.fpnLabel = mfs0
  local mw = 56
  if mfs0.GetStringWidth then
    local okW, sw = pcall(mfs0.GetStringWidth, mfs0)
    sw = tonumber(safe(sw))
    if okW and sw and sw > 20 then mw = math.floor(sw + 16) end
  end
  mtab:SetWidth(mw)
  mtab.fpnWidth = mw
  mtab:SetScript("OnClick", function()
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    if ns.Mining_SetShown then ns.Mining_SetShown(true) end
  end)
  mtab:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then GameTooltip:SetText("Mining routes (was ForeverMining)") end
    GameTooltip:Show()
  end)
  mtab:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  S.miningTab = mtab
  S.paintMiningTab = function(on)
    if on then
      fillColor(mbg0, 0.40, 0.30, 0.12, 1)
      if mfs0.SetTextColor then mfs0:SetTextColor(1, 1, 1) end
    else
      fillColor(mbg0, 0.26, 0.20, 0.09, 1)
      if mfs0.SetTextColor then mfs0:SetTextColor(1, 0.82, 0) end
    end
  end
  S.paintMiningTab(false)

  -- 0.3.37: fixed "AH" tab (merged ForeverAHPrices 0.1.19; not a note tab,
  -- never in db.tabs). Sits left of Mining.
  local atab = CreateFrame("Button", "ForeverPriceNotesAHTab", win)
  atab:SetHeight(20)
  local abg0 = atab:CreateTexture(nil, "BACKGROUND")
  abg0:SetAllPoints(atab)
  atab.fpnBg = abg0
  local ahl = atab:CreateTexture(nil, "HIGHLIGHT")
  ahl:SetAllPoints(atab)
  fillColor(ahl, 1, 1, 1, 0.12)
  local afs0 = atab:CreateFontString(nil, "OVERLAY")
  fontObject(afs0, "GameFontNormalSmall")
  afs0:SetPoint("CENTER")
  afs0:SetText("AH")
  atab.fpnLabel = afs0
  local aw = 34
  if afs0.GetStringWidth then
    local okW, sw = pcall(afs0.GetStringWidth, afs0)
    sw = tonumber(safe(sw))
    if okW and sw and sw > 10 and math.floor(sw + 16) > aw then aw = math.floor(sw + 16) end
  end
  atab:SetWidth(aw)
  atab.fpnWidth = aw
  atab:SetScript("OnClick", function()
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    if ns.AH_SetShown then ns.AH_SetShown(true) end
  end)
  atab:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then GameTooltip:SetText("Auction house prices (was Forever AH Prices)") end
    GameTooltip:Show()
  end)
  atab:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  S.ahTab = atab
  S.paintAHTab = function(on)
    if on then
      fillColor(abg0, 0.12, 0.30, 0.40, 1)
      if afs0.SetTextColor then afs0:SetTextColor(1, 1, 1) end
    else
      fillColor(abg0, 0.08, 0.18, 0.26, 1)
      if afs0.SetTextColor then afs0:SetTextColor(0.4, 0.8, 1) end
    end
  end
  S.paintAHTab(false)

  -- 0.3.39: fixed "Profs" tab (trainers, tiers, patterns). Sits left of AH.
  local ptab = CreateFrame("Button", "ForeverPriceNotesProfTab", win)
  ptab:SetHeight(20)
  local pbg0 = ptab:CreateTexture(nil, "BACKGROUND")
  pbg0:SetAllPoints(ptab)
  ptab.fpnBg = pbg0
  local phl = ptab:CreateTexture(nil, "HIGHLIGHT")
  phl:SetAllPoints(ptab)
  fillColor(phl, 1, 1, 1, 0.12)
  local pfs0 = ptab:CreateFontString(nil, "OVERLAY")
  fontObject(pfs0, "GameFontNormalSmall")
  pfs0:SetPoint("CENTER")
  pfs0:SetText("Profs")
  ptab.fpnLabel = pfs0
  local pw = 44
  if pfs0.GetStringWidth then
    local okW, sw = pcall(pfs0.GetStringWidth, pfs0)
    sw = tonumber(safe(sw))
    if okW and sw and sw > 10 and math.floor(sw + 16) > pw then pw = math.floor(sw + 16) end
  end
  ptab:SetWidth(pw)
  ptab.fpnWidth = pw
  ptab:SetScript("OnClick", function()
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    if ns.Prof_SetShown then ns.Prof_SetShown(true) end
  end)
  ptab:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then GameTooltip:SetText("Professions — trainers, tiers, and patterns") end
    GameTooltip:Show()
  end)
  ptab:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  S.profTab = ptab
  S.paintProfTab = function(on)
    if on then
      fillColor(pbg0, 0.20, 0.28, 0.14, 1)
      if pfs0.SetTextColor then pfs0:SetTextColor(1, 1, 1) end
    else
      fillColor(pbg0, 0.12, 0.18, 0.09, 1)
      if pfs0.SetTextColor then pfs0:SetTextColor(0.6, 0.9, 0.4) end
    end
  end
  S.paintProfTab(false)

  -- 0.3.44 (Tim, 1 Dec 2026): fixed "Settings" tab: every slash-command switch with an explanation.
  -- Sits left of Profs.
  local stab = CreateFrame("Button", "ForeverPriceNotesSettingsTab", win)
  stab:SetHeight(20)
  local sbg0 = stab:CreateTexture(nil, "BACKGROUND")
  sbg0:SetAllPoints(stab)
  stab.fpnBg = sbg0
  local shl = stab:CreateTexture(nil, "HIGHLIGHT")
  shl:SetAllPoints(stab)
  fillColor(shl, 1, 1, 1, 0.12)
  local sfs0 = stab:CreateFontString(nil, "OVERLAY")
  fontObject(sfs0, "GameFontNormalSmall")
  sfs0:SetPoint("CENTER")
  sfs0:SetText("Settings")
  stab.fpnLabel = sfs0
  local sw0 = 60
  if sfs0.GetStringWidth then
    local okW, sw = pcall(sfs0.GetStringWidth, sfs0)
    sw = tonumber(safe(sw))
    if okW and sw and sw > 10 and math.floor(sw + 16) > sw0 then sw0 = math.floor(sw + 16) end
  end
  stab:SetWidth(sw0)
  stab.fpnWidth = sw0
  stab:SetScript("OnClick", function()
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    if ns.Settings_SetShown then ns.Settings_SetShown(true) end
  end)
  stab:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then
      GameTooltip:SetText((ns.SettingsUI and ns.SettingsUI.TAB_TIP) or "Settings")
    end
    GameTooltip:Show()
  end)
  stab:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  S.settingsTab = stab
  S.paintSettingsTab = function(on)
    if on then
      fillColor(sbg0, 0.30, 0.26, 0.12, 1)
      if sfs0.SetTextColor then sfs0:SetTextColor(1, 1, 1) end
    else
      fillColor(sbg0, 0.18, 0.15, 0.07, 1)
      if sfs0.SetTextColor then sfs0:SetTextColor(1, 0.85, 0.4) end
    end
  end

  -- 0.6.0 (Tim, 4 Dec 2026 18:46 EST): fixed "Gear Plan" tab (GearPlan.lua). Sits left of Settings.
  local gptab = CreateFrame("Button", "ForeverPriceNotesGearTab", win)
  gptab:SetHeight(20)
  local gearbg0 = gptab:CreateTexture(nil, "BACKGROUND")
  gearbg0:SetAllPoints(gptab)
  gptab.fpnBg = gearbg0
  local gphl = gptab:CreateTexture(nil, "HIGHLIGHT")
  gphl:SetAllPoints(gptab)
  fillColor(gphl, 1, 1, 1, 0.12)
  local gearfs0 = gptab:CreateFontString(nil, "OVERLAY")
  fontObject(gearfs0, "GameFontNormalSmall")
  gearfs0:SetPoint("CENTER")
  gearfs0:SetText("Gear Plan")
  gptab.fpnLabel = gearfs0
  local gearw0 = 64
  if gearfs0.GetStringWidth then
    local okW, sw = pcall(gearfs0.GetStringWidth, gearfs0)
    sw = tonumber(safe(sw))
    if okW and sw and sw > 10 and math.floor(sw + 16) > gearw0 then gearw0 = math.floor(sw + 16) end
  end
  gptab:SetWidth(gearw0)
  gptab.fpnWidth = gearw0
  gptab:SetScript("OnClick", function()
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    if ns.GearPlan_SetShown then ns.GearPlan_SetShown(true) end
  end)
  gptab:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then GameTooltip:SetText("Gear Plan - your BiS gear and your own plans, slot by slot") end
    GameTooltip:Show()
  end)
  gptab:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  S.gearTab = gptab
  S.paintGearTab = function(on)
    if on then
      fillColor(gearbg0, 0.14, 0.24, 0.30, 1)
      if gearfs0.SetTextColor then gearfs0:SetTextColor(1, 1, 1) end
    else
      fillColor(gearbg0, 0.08, 0.14, 0.18, 1)
      if gearfs0.SetTextColor then gearfs0:SetTextColor(0.55, 0.85, 1) end
    end
  end
  S.paintGearTab(false)
  S.paintSettingsTab(false)

  -- 0.7.0 (Tim, 5 Dec 2026 01:07 EST): fixed "Tier" tab (Tier.lua). Sits left of Gear Plan.
  local trtab = CreateFrame("Button", "ForeverPriceNotesTierTab", win)
  trtab:SetHeight(20)
  local tierbg0 = trtab:CreateTexture(nil, "BACKGROUND")
  tierbg0:SetAllPoints(trtab)
  trtab.fpnBg = tierbg0
  local trhl = trtab:CreateTexture(nil, "HIGHLIGHT")
  trhl:SetAllPoints(trtab)
  fillColor(trhl, 1, 1, 1, 0.12)
  local tierfs0 = trtab:CreateFontString(nil, "OVERLAY")
  fontObject(tierfs0, "GameFontNormalSmall")
  tierfs0:SetPoint("CENTER")
  tierfs0:SetText("Tier")
  trtab.fpnLabel = tierfs0
  local tierw0 = 40
  if tierfs0.GetStringWidth then
    local okW, sw = pcall(tierfs0.GetStringWidth, tierfs0)
    sw = tonumber(safe(sw))
    if okW and sw and sw > 10 and math.floor(sw + 16) > tierw0 then tierw0 = math.floor(sw + 16) end
  end
  trtab:SetWidth(tierw0)
  trtab.fpnWidth = tierw0
  trtab:SetScript("OnClick", function()
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    if ns.Tier_SetShown then ns.Tier_SetShown(true) end
  end)
  trtab:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then GameTooltip:SetText("Tier - tier sets for every class: pieces, where they drop, drop chances, set bonuses") end
    GameTooltip:Show()
  end)
  trtab:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  S.tierTab = trtab
  S.paintTierTab = function(on)
    if on then
      fillColor(tierbg0, 0.30, 0.24, 0.08, 1)
      if tierfs0.SetTextColor then tierfs0:SetTextColor(1, 1, 1) end
    else
      fillColor(tierbg0, 0.16, 0.13, 0.06, 1)
      if tierfs0.SetTextColor then tierfs0:SetTextColor(1, 0.82, 0.3) end
    end
  end
  S.paintTierTab(false)

  -- 0.15.0: fixed "PvP" tab, left of Tier. The button hides when the tab or every sub-view is off.
  if ns.PvP_CreateTab then
    ns.PvP_CreateTab(win, {
      fillColor = fillColor,
      fontObject = fontObject,
      hideTabMenu = hideTabMenu,
      getMore = function() return S.moreMenu end,
      state = S,
    })
  end

  -- Errors tab, left of PvP (ErrorLog.lua).
  if ns.Errors_CreateTab then
    ns.Errors_CreateTab(win, {
      hideTabMenu = hideTabMenu,
      getMore = function() return S.moreMenu end,
      state = S,
    })
  end

  -- 0.7.0: More... for the fixed tabs that do not fit (layoutTabs, ns.Layout_FixedTabs).
  S.FIXED_MORE_W = 56
  local fmore = CreateFrame("Button", "ForeverPriceNotesMoreFixed", win)
  fmore:SetSize(S.FIXED_MORE_W, 20)
  local fmbg = fmore:CreateTexture(nil, "BACKGROUND")
  fmbg:SetAllPoints(fmore)
  fillColor(fmbg, 0.12, 0.12, 0.16, 1)
  local fmhl = fmore:CreateTexture(nil, "HIGHLIGHT")
  fmhl:SetAllPoints(fmore)
  fillColor(fmhl, 1, 1, 1, 0.12)
  local fmfs = fmore:CreateFontString(nil, "OVERLAY")
  fontObject(fmfs, "GameFontNormalSmall")
  fmfs:SetPoint("CENTER")
  fmfs:SetText("More...")
  fmore.fpnLabel = fmfs
  fmore:SetScript("OnClick", function()
    hideTabMenu()
    if S.moreMenu and S.moreMenu:IsShown() then
      S.moreMenu:Hide()
    else
      showMoreMenu(true)
    end
  end)
  fmore:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then GameTooltip:SetText("More tabs (the window is too narrow to show them all)") end
    GameTooltip:Show()
  end)
  fmore:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  fmore:Hide()
  S.fixedMoreBtn = fmore

  -- More... overflow button
  local more = CreateFrame("Button", "ForeverPriceNotesMoreTabs", win)
  more:SetWidth(48)
  more:SetHeight(20)
  local mbg = more:CreateTexture(nil, "BACKGROUND")
  mbg:SetAllPoints(more)
  fillColor(mbg, 0.12, 0.12, 0.16, 1)
  local mfs = more:CreateFontString(nil, "OVERLAY")
  fontObject(mfs, "GameFontNormalSmall")
  mfs:SetPoint("CENTER")
  mfs:SetText("More")
  more:SetScript("OnClick", function()
    hideTabMenu()
    if S.moreMenu and S.moreMenu:IsShown() then
      S.moreMenu:Hide()
    else
      showMoreMenu()
    end
  end)
  more:Hide()
  S.moreBtn = more

  -- Scrollable multi-line edit box. 0.20.4: a plain Frame is the scroll
  -- child so the EditBox and the Track mats overlay can scroll as siblings.
  local scroll
  local okScroll, sc = pcall(CreateFrame, "ScrollFrame", "ForeverPriceNotesScroll", win, "UIPanelScrollFrameTemplate")
  if okScroll and sc then
    scroll = sc
  else
    scroll = CreateFrame("ScrollFrame", "ForeverPriceNotesScroll", win)
    local slider = CreateFrame("Slider", "ForeverPriceNotesScrollBar", scroll)
    slider:SetOrientation("VERTICAL")
    slider:SetWidth(16)
    slider:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, 0)
    slider:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 0, 0)
    if slider.SetThumbTexture then
      pcall(slider.SetThumbTexture, slider, "Interface\\Buttons\\UI-ScrollBar-Knob")
    end
    slider:SetMinMaxValues(0, 0)
    slider:SetValue(0)
    slider:SetValueStep(1)
    -- 0.3.5: our own slider (no template OnVerticalScroll to sync it).
    S.scrollSlider = slider
    slider:SetScript("OnValueChanged", function(_, value)
      scroll:SetVerticalScroll(value or 0)
    end)
    scroll:SetScript("OnScrollRangeChanged", function(self, _, yrange)
      yrange = tonumber(safe(yrange)) or 0
      slider:SetMinMaxValues(0, yrange)
      if yrange <= 0 then slider:Hide() else slider:Show() end
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
      local cur = self:GetVerticalScroll() or 0
      local _, maxV = slider:GetMinMaxValues()
      cur = cur - (delta or 0) * 28
      if cur < 0 then cur = 0 end
      if maxV and cur > maxV then cur = maxV end
      self:SetVerticalScroll(cur)
      slider:SetValue(cur)
    end)
  end
  S.scroll = scroll

  -- Plain Frame, no SetClipsChildren: the ScrollFrame clips the viewport.
  -- An EditBox as the scroll child clips child frames to one viewport
  -- measured from the top of the box (WoW Forever 1.60.1), which left the
  -- Track mats overlay blank partway down a scrolled note.
  local scrollChild = CreateFrame("Frame", "ForeverPriceNotesScrollChild", scroll)
  scrollChild:SetWidth(380)
  scrollChild:SetHeight(200)
  if scrollChild.EnableMouse then scrollChild:EnableMouse(false) end
  S.scrollChild = scrollChild

  local edit = CreateFrame("EditBox", "ForeverPriceNotesEdit", scrollChild)
  edit:SetMultiLine(true)
  edit:SetAutoFocus(false)
  fontObject(edit, "ChatFontNormal")
  if not edit.GetFontObject then
    fontObject(edit, "GameFontHighlight")
  end
  if edit.SetMaxLetters then edit:SetMaxLetters(20000) end
  if edit.SetTextInsets then edit:SetTextInsets(EDIT_INSET, EDIT_INSET, EDIT_INSET, EDIT_INSET) end
  -- 0.2.4: make the text cursor easy to see (white text, steady blink).
  if edit.SetTextColor then pcall(edit.SetTextColor, edit, 1, 1, 1) end
  if edit.SetBlinkSpeed then pcall(edit.SetBlinkSpeed, edit, 0.5) end
  if edit.SetAltArrowKeyMode then pcall(edit.SetAltArrowKeyMode, edit, false) end
  edit:SetWidth(380)
  edit:SetHeight(200)
  if edit.ClearAllPoints then edit:ClearAllPoints() end
  edit:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, 0)
  edit:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, 0)
  if edit.EnableMouse then edit:EnableMouse(true) end
  if edit.SetHyperlinksEnabled then
    pcall(edit.SetHyperlinksEnabled, edit, true)
  end
  -- 0.2.9: every script of our box is set once, with SetScript only (no
  -- HookScript). In 0.2.8 an OnCursorChanged hook was added before
  -- SetScript("OnCursorChanged") and never ran in game (9 typed characters,
  -- cursor 0 -> 9, no hook entry in Tim's key log, Nov 18 2026 09:58 EST).
  edit:SetScript("OnTextChanged", function(self, userInput)
    local user = safe(userInput) == true
    if user then S.topWant = nil end -- 0.3.5: typing keeps the user's spot
    local text = safe(self:GetText())
    -- 0.2.9: a client OnTextChanged with the same text (for example after a
    -- size change) does nothing at all: no save, no resize, no log entry
    -- repeat (keylog collapses it), no kept line.
    local prevText = S.lastSeenText
    local same = type(text) == "string" and text == S.lastSeenText
    S.lastSeenText = type(text) == "string" and text or nil
    keylog("TextChanged", "user=" .. fmtv(userInput) .. " busy=" .. fmtv(S.padBusy) .. " same=" .. fmtv(same))
    if same and not user then return end
    if user then
      S.dragSel = nil
      clearNoteSelection()
      -- 0.20.1: editing the note drops a selected-line Track mats filter.
      local tabNow = currentTab()
      if tabNow then tabNow.matTrackSelection = nil end
    end
    if S.suppressSave then return end
    -- 0.3.34: a user change (typing, Cmd+V, Cmd+X) only notes old/new here;
    -- relinkPaste acts on the next frame. Links in removed text (Cmd+X) are
    -- remembered for this session so the paste can find them again.
    if user and not S.padBusy and type(text) == "string" and type(prevText) == "string" then
      if ns.NoteLinks_Diff then
        local ds, dne, doe = ns.NoteLinks_Diff(prevText, text)
        if doe >= ds and prevText:sub(ds, doe):find("|", 1, true) and ns.NoteLinks_Remember then
          ns.NoteLinks_Remember(S.linkMemory, prevText)
        end
        if dne - ds + 1 >= (ns.NOTE_LINK_PASTE_MIN or 3) then
          S.linkWant = { old = prevText, new = text }
        else
          S.linkWant = nil
        end
      end
    end
    if not S.padBusy and ns.NotesEdit_OnTextChanged then
      ns.NotesEdit_OnTextChanged(self, user)
    end
    saveCurrentText()
    updateEditHeight()
    refreshPrices()
    if ns.MatTrack_OnNoteText then ns.MatTrack_OnNoteText() end
    wantLineBelow("text")
  end)
  edit:SetScript("OnChar", function(_, ch)
    ch = safe(ch)
    keylog("Char", "n=" .. (type(ch) == "string" and #ch or 0))
  end)
  edit:SetScript("OnSizeChanged", function(_, w, h)
    keylog("EditSize", "w=" .. fmtv(w) .. " h=" .. fmtv(h))
    -- If the client grows the EditBox past the height we set, grow the
    -- scroll child and overlay to match. Never SetHeight the EditBox here:
    -- that would bring back the 0.2.9 resize loop.
    h = tonumber(safe(h))
    if S.scrollChild and h and h > (S.editSetH or 0) + 1 and S.scrollChildGrowH ~= h then
      S.scrollChildGrowH = h
      S.scrollChild:SetHeight(h)
      local ov = overlayFrame()
      if ov and ov.SetHeight then ov:SetHeight(h) end
      if S.scroll and S.scroll.UpdateScrollChildRect then
        pcall(S.scroll.UpdateScrollChildRect, S.scroll)
      end
    elseif S.scrollChild and h and S.scrollChildGrowH and S.editSetH and h <= S.editSetH + 1 then
      -- The client shrank the box back: drop the extra height we added.
      S.scrollChildGrowH = nil
      S.scrollChild:SetHeight(S.editSetH)
      local ov = overlayFrame()
      if ov and ov.SetHeight then ov:SetHeight(S.editSetH) end
      if S.scroll and S.scroll.UpdateScrollChildRect then
        pcall(S.scroll.UpdateScrollChildRect, S.scroll)
      end
      -- Shrinking while scrolled into the extra height must not leave the
      -- viewport past the end of the shorter scroll child.
      if S.scroll and S.scroll.GetVerticalScroll and S.scroll.SetVerticalScroll then
        local cur = tonumber(safe(S.scroll:GetVerticalScroll())) or 0
        local range
        if S.scroll.GetVerticalScrollRange then
          range = tonumber(safe(S.scroll:GetVerticalScrollRange())) or 0
        else
          local view = tonumber(safe(S.scroll:GetHeight())) or 0
          local childH = tonumber(safe(S.scrollChild:GetHeight())) or 0
          range = childH - view
          if range < 0 then range = 0 end
        end
        if cur > range then
          S.scroll:SetVerticalScroll(range)
          local slider = S.scrollSlider
          if slider and slider.SetValue then slider:SetValue(range) end
        end
      end
    end
  end)
  edit:SetScript("OnEscapePressed", function(self)
    -- Close the zone list first; do not close the notes window on this press.
    if ns.Map_HandleEscape and ns.Map_HandleEscape() then
      return
    end
    -- 0.13.1 (Claude review 0.13.0, A): a focused note box handles Escape itself, so close the enchant spec/slot
    -- menu or the enchant panel first; the next Escape clears focus as before.
    if ns.Enchant_HandleEscape and ns.Enchant_HandleEscape() then
      return
    end
    -- 0.3.4: Escape only clears focus so movement keys work again; the
    -- window stays open. UISpecialFrames still closes it once unfocused.
    clearNoteSelection()
    S.rightClicking = false
    if self.ClearFocus then self:ClearFocus() end
  end)
  edit:SetScript("OnEditFocusLost", function(self)
    -- Keep S.selA / S.selB: clicking Track mats or the right-click menu
    -- clears focus, and those actions still need the last highlight.
    S.rightClicking = false
    S.dragSel, S.dragging = nil, false
    S.lineBelowWant = nil
    keylog("FocusLost", "ticks=" .. tostring(S.tickCount or 0))
    rememberNoteCursor("focus-lost")
    saveCurrentText()
    caretFocus(false)
    if ns.MatTrack_OnFocus then ns.MatTrack_OnFocus(false) end
    -- Key scripts exist only while the box has focus (movement keys are
    -- never touched while it does not), and only with /pnotes keylog keys on.
    self:SetScript("OnKeyDown", nil)
    self:SetScript("OnKeyUp", nil)
    self:SetScript("OnArrowPressed", nil)
  end)
  edit:SetScript("OnEditFocusGained", function(self)
    keylog("FocusGained")
    S.topWant = nil -- 0.3.5: the user is placing the cursor; stop the top reset
    if ns.MatTrack_OnFocus then ns.MatTrack_OnFocus(true) end
    caretFocus(true)
    -- 0.2.9: no OnKeyDown, OnKeyUp or OnArrowPressed script by default, the
    -- same as Blizzard's macro box (Blizzard_MacroUI.xml:123-143), the
    -- InputScrollFrameTemplate box (InputBoxTemplates.xml:150-175) and
    -- AceGUI's MultiLineEditBox. /pnotes keylog keys on sets logging-only
    -- ones (they never move the cursor) to see what the client sends.
    local kl = keylogDB()
    if kl and kl.keys then
      if S.onEditKeyDown then self:SetScript("OnKeyDown", S.onEditKeyDown) end
      if S.onEditKeyUp then self:SetScript("OnKeyUp", S.onEditKeyUp) end
      if S.onEditArrow then self:SetScript("OnArrowPressed", S.onEditArrow) end
    end
    wantLineBelow("focus")
  end)
  -- Click below the last line: add blank lines down to the clicked line.
  -- Click on any other line (0.2.5): the cursor goes to that line.
  edit:SetScript("OnMouseDown", function(_, button)
    keylog("MouseDown", "b=" .. keyName(button))
    S.topWant = nil -- 0.3.5: a click places the cursor; stop the top reset
    -- A leftover item-share flag must not eat this click's Notes menu.
    S.itemShareAteRight = nil
    if button == "RightButton" then
      S.rightClicking = true
    else
      S.rightClicking = false
    end
    noteMouseDown(button)
  end)
  edit:SetScript("OnMouseUp", function(self, button)
    placeCursorAtClick(button)
    local mx, my
    if GetCursorPosition then mx, my = GetCursorPosition() end
    keylog("MouseUp", "b=" .. keyName(button) .. " mx=" .. fmtv(mx) .. " my=" .. fmtv(my)
      .. " drag=" .. fmtv(S.dragMoved) .. " sel=" .. fmtv(S.dragSel and true or false))
    if button == "RightButton" then
      noteRightUp(self, button)
    else
      wantLineBelow("mouseup")
    end
  end)
  -- Logging only (keys on): never moves the cursor, never changes the text.
  -- No SetPropagateKeyboardInput, no global key handler.
  S.onEditKeyDown = function(_, key)
    keylog("KeyDown", "key=" .. keyName(key))
  end
  S.onEditKeyUp = function(_, key)
    keylog("KeyUp", "key=" .. keyName(key))
  end
  S.onEditArrow = function(_, key)
    keylog("ArrowPressed", "key=" .. keyName(key))
  end
  edit:SetScript("OnCursorChanged", function(self, x, y, w, h, context)
    keylog("CursorChanged", string.format("x=%s y=%s w=%s h=%s ctx=%s busy=%s own=%s",
      fmtv(x), fmtv(y), fmtv(w), fmtv(h), fmtv(context), fmtv(S.padBusy), fmtv(S.dragWriting)))
    caretMove(x, y, h)
    rememberNoteCursor("cursor")
    -- 0.3.3: while the left button is held, the client's own cursor is the
    -- drag position (record only; the selection is applied on our next frame).
    if S.dragging and S.noteNativeCursor and self.GetCursorPosition then
      S.noteNativeCursor(tonumber(safe(self:GetCursorPosition())))
    end
    -- A cursor move well after a drag ended (arrow key, typing) ends the
    -- selection; the drag's own moves happen before or at mouse-up.
    if S.dragSel and not S.dragging then
      local now = GetTime and tonumber(safe(GetTime()))
      if now and now - S.dragSel > 0.3 then S.dragSel = nil end
    end
    -- 0.20.2: arrow keys / Home / End move the caret and must drop the
    -- remembered drag range. Skip while RightButton is down so a right-click
    -- can still restore the highlight on mouse-up.
    maybeClearSelectionOnCaretMove(self)
    -- Never write to the box from here (Blizzard only records the cursor in
    -- OnCursorChanged, InputBoxTemplates.lua:36-39): the kept line is added
    -- on our next frame, and only if the cursor is on the last line.
    if not S.padBusy then wantLineBelow("cursor") end
    -- Keep the cursor line visible in the ScrollFrame.
    if not scroll or not scroll.SetVerticalScroll then return end
    y, h = safe(y), safe(h)
    y, h = tonumber(y), tonumber(h)
    if not y or not h then return end
    local view = tonumber(safe(scroll:GetHeight())) or 0
    local cur = tonumber(safe(scroll:GetVerticalScroll())) or 0
    -- y is typically negative as the cursor moves down.
    local top = -y
    local bottom = top + h
    if top < cur then
      scroll:SetVerticalScroll(top)
    elseif bottom > cur + view then
      local dest = bottom - view
      if dest < 0 then dest = 0 end
      scroll:SetVerticalScroll(dest)
    end
  end)
  edit:SetScript("OnHyperlinkEnter", function(self, link)
    link = safe(link)
    if type(link) ~= "string" or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    -- 0.20.1: location links keep their own hover text. Never SetHyperlink.
    if ns.isLocationLink and ns.isLocationLink(link) then
      local parsed = ns.parseLocationLink(link)
      if parsed then
        if GameTooltip.SetText then
          GameTooltip:SetText(parsed.label or "Map location")
        end
        GameTooltip:Show()
        return
      end
    end
    -- 0.20.1: hovering a shifted profession link must not call SetHyperlink
    -- (that opens the TradeSkill window). Click still opens it.
    if ns.hyperlinkIsTrade and ns.hyperlinkIsTrade(link) then
      if GameTooltip.SetText then
        GameTooltip:SetText("Profession link")
      end
      if GameTooltip.AddLine then
        GameTooltip:AddLine("Click to open", 0.9, 0.9, 0.9, true)
      end
      GameTooltip:Show()
      return
    end
    -- Only tooltip-safe types: item, spell, enchant, quest, achievement,
    -- talent, glyph. Raw "item:..." and "|Hitem:..." both count.
    if ns.hyperlinkTooltipSafe and ns.hyperlinkTooltipSafe(link) and GameTooltip.SetHyperlink then
      if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then
        GameTooltip:Show()
        return
      end
    end
    GameTooltip:Hide()
  end)
  edit:SetScript("OnHyperlinkLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  edit:SetScript("OnHyperlinkClick", function(self, link, text, button)
    link, text = safe(link), safe(text)
    if type(link) ~= "string" then return end
    -- 0.3.49: right-click an item link opens Whisper / Party / Guild; do not
    -- also open the notes edit menu (S.itemShareAteRight is read on mouse-up).
    if button == "RightButton" and ns.ItemShare_OnRowClick and (link:find("item:", 1, true) or (type(text) == "string" and text:find("|Hitem:", 1, true))) then
      local payload = (type(text) == "string" and text:find("|Hitem:", 1, true)) and text or link
      if ns.ItemShare_OnRowClick(self, button, payload) then
        S.itemShareAteRight = true
      end
      return
    end
    if ns.isLocationLink and ns.isLocationLink(link) then
      local shift = false
      if IsShiftKeyDown then
        local ok, v = pcall(IsShiftKeyDown)
        shift = ok and v
      end
      if shift then
        -- Never send |Hfpnmap: into chat; only the plain label.
        if ChatEdit_InsertLink then
          pcall(ChatEdit_InsertLink, ns.plainTextFromLocationLink(link))
        end
        return
      end
      local parsed = ns.parseLocationLink(link)
      if parsed and ns.Map_ShowAt then
        ns.Map_ShowAt(parsed.mapID, parsed.x, parsed.y, true)
      end
      return
    end
    -- Do not call SetItemRef (protected actions live behind it). Show the
    -- item/quest in ItemRefTooltip, or hand a shift-click to chat.
    local itemShift = false
    if IsShiftKeyDown then
      local ok, v = pcall(IsShiftKeyDown)
      itemShift = ok and v
    end
    if itemShift then
      local insert = link
      if type(text) == "string" and text:find("|H", 1, true) then
        insert = text
      end
      -- 0.3.35: ChatFrameUtil.InsertLink first (ChatEdit_InsertLink only
      -- exists with loadDeprecationFallbacks on, Forever UI source).
      local ins = (ChatFrameUtil and ChatFrameUtil.InsertLink) or ChatEdit_InsertLink
      local inserted = false
      if ins then
        -- Our own link post-hooks must not paste this link back into the
        -- note it was clicked in (S.ownLinkClick gates tryInsert).
        S.ownLinkClick = true
        local ok, r = pcall(ins, insert)
        S.ownLinkClick = false
        inserted = ok and r == true
      end
      -- No chat box open: a shift-clicked quest shares its chain (GB-41).
      if not inserted then
        local qid = tonumber(link:match("^quest:(%d+)"))
        if qid and S.openShare then S.openShare({ source = "chain", questId = qid }) end
      end
      return
    end
    if ItemRefTooltip and ItemRefTooltip.SetHyperlink then
      if ItemRefTooltip.SetOwner then
        pcall(ItemRefTooltip.SetOwner, ItemRefTooltip, self, "ANCHOR_PRESERVE")
      end
      if pcall(ItemRefTooltip.SetHyperlink, ItemRefTooltip, link) then
        if ItemRefTooltip.Show then ItemRefTooltip:Show() end
      end
    end
  end)
  scroll:SetScrollChild(scrollChild)
  -- Clicking anywhere in the notes area focuses the box and puts the cursor on
  -- the clicked line (0.2.4). The box is also kept at least as tall as the
  -- visible area, so the whole area is the box itself.
  scroll:EnableMouse(true)
  scroll:SetScript("OnMouseDown", function(_, button)
    S.itemShareAteRight = nil
    if button == "RightButton" then
      S.rightClicking = true
    else
      S.rightClicking = false
    end
    noteMouseDown(button)
    if edit.SetFocus then edit:SetFocus() end
  end)
  scroll:SetScript("OnMouseUp", function(_, button)
    placeCursorAtClick(button)
    if button == "RightButton" then
      noteRightUp(edit, button)
    end
  end)
  scroll:SetScript("OnSizeChanged", function()
    updateEditHeight()
  end)
  S.edit = edit
  buildCaret(edit, win)

  -- Cost column
  local costScroll = CreateFrame("ScrollFrame", "ForeverPriceNotesCostScroll", win)
  local costChild = CreateFrame("Frame", "ForeverPriceNotesCostChild", costScroll)
  costChild:SetWidth(COST_W - 8)
  costChild:SetHeight(200)
  local costText = costChild:CreateFontString(nil, "OVERLAY")
  fontObject(costText, "GameFontHighlightSmall")
  costText:SetPoint("TOPLEFT", costChild, "TOPLEFT", 0, 0)
  costText:SetPoint("TOPRIGHT", costChild, "TOPRIGHT", 0, 0)
  costText:SetJustifyH("LEFT")
  costText:SetJustifyV("TOP")
  if costText.SetNonSpaceWrap then pcall(costText.SetNonSpaceWrap, costText, true) end
  S.costText = costText
  costScroll:SetScrollChild(costChild)
  costScroll:EnableMouseWheel(true)
  costScroll:SetScript("OnMouseWheel", function(self, delta)
    local cur = self.GetVerticalScroll and (self:GetVerticalScroll() or 0) or 0
    cur = cur - (delta or 0) * 20
    if cur < 0 then cur = 0 end
    local maxV = 0
    if self.GetVerticalScrollRange then
      maxV = tonumber(safe(self:GetVerticalScrollRange())) or 0
    end
    if cur > maxV then cur = maxV end
    if self.SetVerticalScroll then self:SetVerticalScroll(cur) end
  end)
  S.costScroll = costScroll
  S.costChild = costChild

  local footer = win:CreateFontString(nil, "OVERLAY")
  fontObject(footer, "GameFontNormalSmall")
  footer:SetJustifyH("LEFT")
  footer:SetJustifyV("BOTTOM")
  if footer.SetWordWrap then footer:SetWordWrap(true) end -- 0.3.48: two lines fit (height 32)
  if footer.SetHeight then footer:SetHeight(32) end
  S.footer = footer

  -- 0.3.9: resize in width and height. A larger corner grip plus thin
  -- right and bottom edges; all call StartSizing with an edge.
  local function beginResize(edge)
    hideTabMenu()
    if S.moreMenu then S.moreMenu:Hide() end
    if win.StartSizing then win:StartSizing(edge) end
  end
  local function endResize()
    if win.StopMovingOrSizing then win:StopMovingOrSizing() end
    saveLayout()
    layoutTabs()
  end
  local grip = CreateFrame("Button", "ForeverPriceNotesGrip", win)
  grip:SetWidth(18)
  grip:SetHeight(18)
  grip:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -2, 2)
  grip:SetFrameLevel((win:GetFrameLevel() or 1) + 10)
  grip:EnableMouse(true)
  local gtex = grip:CreateTexture(nil, "BACKGROUND")
  gtex:SetAllPoints(grip)
  if not pcall(gtex.SetTexture, gtex, "Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up") then
    fillColor(gtex, 0.55, 0.55, 0.6, 0.95)
  end
  grip:SetScript("OnMouseDown", function() beginResize("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", endResize)
  grip:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if GameTooltip.SetText then GameTooltip:SetText("Drag to resize the window (width and height)") end
    GameTooltip:Show()
  end)
  grip:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  S.grip = grip
  local rightE = CreateFrame("Button", "ForeverPriceNotesResizeRight", win)
  rightE:SetWidth(6)
  rightE:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, -24)
  rightE:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", 0, 20)
  rightE:SetFrameLevel((win:GetFrameLevel() or 1) + 8)
  rightE:EnableMouse(true)
  rightE:SetScript("OnMouseDown", function() beginResize("RIGHT") end)
  rightE:SetScript("OnMouseUp", endResize)
  S.resizeRight = rightE
  local botE = CreateFrame("Button", "ForeverPriceNotesResizeBottom", win)
  botE:SetHeight(6)
  botE:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", 0, 0)
  botE:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -20, 0)
  botE:SetFrameLevel((win:GetFrameLevel() or 1) + 8)
  botE:EnableMouse(true)
  botE:SetScript("OnMouseDown", function() beginResize("BOTTOM") end)
  botE:SetScript("OnMouseUp", endResize)
  S.resizeBottom = botE

  -- Right-click tab menu
  local menu = CreateFrame("Frame", "ForeverPriceNotesTabMenu", win)
  menu:SetWidth(130)
  menu:SetHeight(80) -- 0.14.0: four rows (Rename, Delete, Move left, Move right)
  menu:SetFrameStrata("TOOLTIP")
  menu:EnableMouse(true)
  menu:Hide()
  local menubg = menu:CreateTexture(nil, "BACKGROUND")
  menubg:SetAllPoints(menu)
  fillColor(menubg, 0.08, 0.08, 0.1, 0.98)
  local function menuRow(label, y, onClick)
    local b = CreateFrame("Button", nil, menu)
    b:SetHeight(18)
    b:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, y)
    b:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, y)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", b, "LEFT", 4, 0)
    fs:SetText(label)
    b.fpnLabel = fs
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    fillColor(hl, 1, 1, 1, 0.12)
    b:SetScript("OnClick", onClick)
    return b, fs
  end
  menu.fpnRename = menuRow("Rename", -4, function()
    local id, name = menu.fpnId, menu.fpnName
    hideTabMenu()
    promptForName("Enter a new name for this tab:", name or "", function(text)
      onRenameTab(id, text)
    end)
  end)
  menu.fpnDelete, menu.fpnDeleteLabel = menuRow("Delete", -22, function()
    local id, name = menu.fpnId, menu.fpnName
    hideTabMenu()
    if ns.tabCount(db) <= 1 then
      say("You can't delete the last tab.")
      return
    end
    confirmDelete(name, function()
      onDeleteTab(id)
    end)
  end)
  -- 0.14.0: the fallback for dragging a tab (TabOrder.lua).
  -- 0.14.2 (Tim, Dec 9 2026 19:38 EST: "it moves, but after it moves, the drop down stays open"): Move left / Move
  -- right close the menu like Rename and Delete. 0.14.0-0.14.1 reopened it on the moved tab.
  local function moveFromMenu(delta)
    local id = menu.fpnId
    hideTabMenu()
    if not id then return end
    local ok, err = ns.TabOrder_Move(id, delta)
    if not ok and err then say(err) end
  end
  menu.fpnMoveLeft, menu.fpnMoveLeftLabel = menuRow("Move left", -40, function() moveFromMenu(-1) end)
  menu.fpnMoveRight, menu.fpnMoveRightLabel = menuRow("Move right", -58, function() moveFromMenu(1) end)
  S.tabMenu = menu
  if ns.TabOrder_Init then ns.TabOrder_Init(S, function() return db end, function() S.refreshTabButtons() end) end

  local moreMenu = CreateFrame("Frame", "ForeverPriceNotesMoreMenu", win)
  moreMenu:SetWidth(160)
  moreMenu:SetHeight(40)
  moreMenu:SetFrameStrata("TOOLTIP")
  moreMenu:EnableMouse(true)
  moreMenu:Hide()
  local mmbg = moreMenu:CreateTexture(nil, "BACKGROUND")
  mmbg:SetAllPoints(moreMenu)
  fillColor(mmbg, 0.08, 0.08, 0.1, 0.98)
  S.moreMenu = moreMenu

  if type(UISpecialFrames) == "table" then
    UISpecialFrames[#UISpecialFrames + 1] = "ForeverPriceNotesFrame"
  end

  if ns.Map_Build then
    ns.Map_Build(win, S, {
      getDB = function() return db end,
      layout = function() layoutTabs() end, -- 0.5.0: the map / notes divider re-lays the window
      say = say,
      safe = safe,
      fillColor = fillColor,
      fontObject = fontObject,
      promptForName = promptForName,
      confirmDelete = confirmDelete,
      insertLink = function(link)
        if not S.edit then return false end
        if S.edit.Insert then
          S.edit:Insert(link)
          return true
        end
        return false
      end,
      onPinClick = function(pin)
        if not pin then return end
        if S.win then S.win:Show() end
        if pin.tabId then selectTab(pin.tabId) end
        highlightLocationInEdit(pin.mapID, pin.x, pin.y)
      end,
    })
  end

  if ns.Calc_Build then
    ns.Calc_Build(win, S, {
      getDB = function() return db end,
      say = say,
      safe = safe,
      fillColor = fillColor,
      fontObject = fontObject,
      layout = function() layoutTabs() end,
      rememberNoteCursor = rememberNoteCursor,
      insertNote = function(text)
        -- 0.17.0: pass back false, room when the note would go over 20000 letters.
        return ns.Note_InsertAtCursor(text)
      end,
    })
  end

  if ns.Kill_BuildBar then ns.Kill_BuildBar(win) end

  -- 0.3.6: Gold sessions panel (GoldSessions.lua), drawn over the note area.
  if ns.Quests_Build then
    ns.Quests_Build(win, {
      say = say,
      safe = safe,
      getDB = function() return db end,
      getCurrentTab = function() return ns.getTab(db, db and db.lastTab) end,
      promptForName = promptForName,
      createTabKeepView = createTabKeepView,
      -- 0.3.48: from a closed window this is a plain open (Quests is reset, then reopened clean by
      -- Quests_Open); with the window already shown, Quests is kept.
      showWindow = function()
        if S.win and S.win.IsShown and S.win:IsShown() then showWindow("quests") else showWindow() end
      end,
      layout = function() layoutTabs() end,
      onShownChanged = function(qshown)
        if qshown then ns.Views_HideOthers("Quests") end -- 0.3.48: one place (Logic.lua)
        if qshown then
          if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
          if S.edit and S.edit.HasFocus and S.edit:HasFocus() and S.edit.ClearFocus then S.edit:ClearFocus() end
        end
        if S.paintQuestTab then S.paintQuestTab(qshown) end
        if S.paintShareBtn then S.paintShareBtn() end
        if S.paintChatBtn then S.paintChatBtn() end
        if S.title and S.title.SetText then
          if qshown then
            S.title:SetText("Notes - Quests")
          elseif not ns.Views_NotesCovered() then
            S.title:SetText("Notes")
          end
        end
        if S.refreshTabButtons then S.refreshTabButtons() end
      end,
    })
    win.fpnTitle = S.title or win.fpnTitle
  end

  if ns.Sessions_Build then
    ns.Sessions_Build(win, {
      say = say,
      safe = safe,
      onShownChanged = function(shown)
        -- The note box keeps its text; only its keyboard focus is let go.
        if shown then
          if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
          if S.edit and S.edit.HasFocus and S.edit:HasFocus() and S.edit.ClearFocus then S.edit:ClearFocus() end
        end
        if shown then ns.Views_HideOthers("Sessions") end -- 0.3.48: one place (Logic.lua)
        if S.paintGoldTab then S.paintGoldTab(shown) end
        if S.paintShareBtn then S.paintShareBtn() end
        if S.paintChatBtn then S.paintChatBtn() end
        if S.title and S.title.SetText then
          if shown then
            S.title:SetText("Notes - Gold sessions")
          elseif not ns.Views_NotesCovered() then -- 0.3.48 (Claude finding 4): was Quests only
            S.title:SetText("Notes")
          end
        end
        if S.refreshTabButtons then S.refreshTabButtons() end
      end,
    })
  end

  -- 0.3.35: Mining tab panel (MiningUI.lua), drawn over the note area.
  if ns.Mining_Build then
    ns.Mining_Build(win, {
      getMiningDB = function() return ns.Mining_DB and ns.Mining_DB() or nil end,
      layout = function() layoutTabs() end,
      open = function() ns.Mining_Open() end,
      close = function()
        if ns.Mining_SetShown then ns.Mining_SetShown(false) end
        hideWindow()
      end,
      isOpen = function()
        return S.win and S.win.IsShown and S.win:IsShown() and ns.Mining_IsShown and ns.Mining_IsShown() or false
      end,
      onShownChanged = function(on)
        if on then
          if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
          if S.edit and S.edit.HasFocus and S.edit:HasFocus() and S.edit.ClearFocus then S.edit:ClearFocus() end
        end
        if on then ns.Views_HideOthers("Mining") end -- 0.3.48: one place (Logic.lua)
        if S.paintMiningTab then S.paintMiningTab(on) end
        if S.paintShareBtn then S.paintShareBtn() end
        if S.paintChatBtn then S.paintChatBtn() end
        if S.title and S.title.SetText then
          if on then
            S.title:SetText("Notes - Mining")
          elseif not ns.Views_NotesCovered() then
            S.title:SetText("Notes")
          end
        end
        if on and ns.Map_ShowMiningZone and ns.Map_IsVisible and ns.Map_IsVisible() then
          ns.Map_ShowMiningZone()
        end
        if S.refreshTabButtons then S.refreshTabButtons() end
      end,
    })
  end

  -- 0.3.37: AH tab panel (AHUI.lua), drawn over the note area like Mining.
  if ns.AH_Build then
    ns.AH_Build(win, {
      layout = function() layoutTabs() end,
      onShownChanged = function(on)
        if on then
          if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
          if S.edit and S.edit.HasFocus and S.edit:HasFocus() and S.edit.ClearFocus then S.edit:ClearFocus() end
          ns.Views_HideOthers("AH") -- 0.3.48: one place (Logic.lua)
        end
        if S.paintAHTab then S.paintAHTab(on) end
        if S.paintShareBtn then S.paintShareBtn() end
        if S.paintChatBtn then S.paintChatBtn() end
        if S.title and S.title.SetText then
          if on then
            S.title:SetText("Notes - AH")
          elseif not ns.Views_NotesCovered() then
            S.title:SetText("Notes")
          end
        end
        if S.refreshTabButtons then S.refreshTabButtons() end
      end,
    })
  end

  -- 0.3.39: Professions tab panel (ProfUI.lua), drawn over the note area.
  if ns.Prof_Build then
    ns.Prof_Build(win, {
      getDB = function() return db end,
      layout = function() layoutTabs() end,
      say = say,
      onShownChanged = function(on)
        if on then
          if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
          if S.edit and S.edit.HasFocus and S.edit:HasFocus() and S.edit.ClearFocus then S.edit:ClearFocus() end
        end
        if on then ns.Views_HideOthers("Prof") end -- 0.3.48: one place (Logic.lua)
        if S.paintProfTab then S.paintProfTab(on) end
        if S.paintShareBtn then S.paintShareBtn() end
        if S.paintChatBtn then S.paintChatBtn() end
        if S.title and S.title.SetText then
          if on then
            S.title:SetText("Notes - Professions")
          elseif not ns.Views_NotesCovered() then
            S.title:SetText("Notes")
          end
        end
        if S.refreshTabButtons then S.refreshTabButtons() end
      end,
    })
  end

  -- Errors tab panel (ErrorLog.lua).
  if ns.Errors_Build then
    ns.Errors_Build(win, {
      getDB = function() return db end,
      layout = function() layoutTabs() end,
      say = say,
      showWindow = function() showWindow() end,
      onShownChanged = function(on)
        if on then
          if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
          if S.edit and S.edit.HasFocus and S.edit:HasFocus() and S.edit.ClearFocus then S.edit:ClearFocus() end
        end
        if S.paintShareBtn then S.paintShareBtn() end
        if S.paintChatBtn then S.paintChatBtn() end
        if S.title and S.title.SetText then
          if on then
            S.title:SetText("Notes - Errors")
          elseif not ns.Views_NotesCovered() then
            S.title:SetText("Notes")
          end
        end
        if S.refreshTabButtons then S.refreshTabButtons() end
      end,
    })
  end

  -- 0.3.44: Settings tab panel (SettingsUI.lua). A switch runs the same slash command.
  if ns.Settings_Build then
    ns.Settings_Build(win, {
      getRoot = function() return db end,
      layout = function() layoutTabs() end,
      run = function(via, msg)
        if via == "ah" then
          if ns.AH_SlashFn then return ns.AH_SlashFn(msg) end
        elseif via == "fmine" then
          if ns.Mining_Slash then return ns.Mining_Slash(msg) end
        elseif ns.PN_SlashFn then
          return ns.PN_SlashFn(msg)
        end
      end,
      onShownChanged = function(on)
        if on then
          if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
          if S.edit and S.edit.HasFocus and S.edit:HasFocus() and S.edit.ClearFocus then S.edit:ClearFocus() end
        end
        if S.paintSettingsTab then S.paintSettingsTab(on) end
        if S.paintShareBtn then S.paintShareBtn() end
        if S.paintChatBtn then S.paintChatBtn() end
        if S.title and S.title.SetText then
          if on then
            S.title:SetText("Notes - Settings")
          elseif not ns.Views_NotesCovered() then
            S.title:SetText("Notes")
          end
        end
        if S.refreshTabButtons then S.refreshTabButtons() end
      end,
    })
  end

  -- 0.6.0: Gear Plan tab panel (GearPlan.lua), built on first show.
  if ns.GearPlan_Build then
    ns.GearPlan_Build(win, {
      getDB = function() return db end,
      layout = function() layoutTabs() end,
      say = say,
      open = function()
        if not (S.win and S.win.IsShown and S.win:IsShown()) then showWindow("gear") end
      end,
      onShownChanged = function(on)
        if on then
          if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
          if S.edit and S.edit.HasFocus and S.edit:HasFocus() and S.edit.ClearFocus then S.edit:ClearFocus() end
        end
        if S.paintGearTab then S.paintGearTab(on) end
        if S.paintShareBtn then S.paintShareBtn() end
        if S.paintChatBtn then S.paintChatBtn() end
        if S.title and S.title.SetText then
          if on then
            S.title:SetText("Notes - Gear Plan")
          elseif not ns.Views_NotesCovered() then
            S.title:SetText("Notes")
          end
        end
        if S.refreshTabButtons then S.refreshTabButtons() end
      end,
    })
  end

  -- 0.7.0: Tier tab panel (Tier.lua), built on first show.
  if ns.Tier_Build then
    ns.Tier_Build(win, {
      getDB = function() return db end,
      layout = function() layoutTabs() end,
      say = say,
      open = function()
        if not (S.win and S.win.IsShown and S.win:IsShown()) then showWindow("tier") end
      end,
      onShownChanged = function(on)
        if on then
          if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
          if S.edit and S.edit.HasFocus and S.edit:HasFocus() and S.edit.ClearFocus then S.edit:ClearFocus() end
        end
        if S.paintTierTab then S.paintTierTab(on) end
        if S.paintShareBtn then S.paintShareBtn() end
        if S.paintChatBtn then S.paintChatBtn() end
        if S.title and S.title.SetText then
          if on then
            S.title:SetText("Notes - Tier")
          elseif not ns.Views_NotesCovered() then
            S.title:SetText("Notes")
          end
        end
        if S.refreshTabButtons then S.refreshTabButtons() end
      end,
    })
  end

  -- 0.15.0: PvP tab panel (PvP.lua), built on first show.
  if ns.PvP_Build then
    ns.PvP_Build(win, {
      getDB = function() return db end,
      layout = function() layoutTabs() end,
      say = say,
      open = function()
        if not (S.win and S.win.IsShown and S.win:IsShown()) then showWindow("pvp") end
      end,
      onShownChanged = function(on)
        if on then
          if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
          if S.edit and S.edit.HasFocus and S.edit:HasFocus() and S.edit.ClearFocus then S.edit:ClearFocus() end
        end
        if S.paintPvpTab then S.paintPvpTab(on) end
        if S.paintShareBtn then S.paintShareBtn() end
        if S.paintChatBtn then S.paintChatBtn() end
        if S.title and S.title.SetText then
          if on then
            S.title:SetText("Notes - PvP")
          elseif not ns.Views_NotesCovered() then
            S.title:SetText("Notes")
          end
        end
        if S.refreshTabButtons then S.refreshTabButtons() end
      end,
    })
  end

  win:Hide()
  S.win = win
  S.tabButtons = {}
  if ns.MatTrack_Build then
    ns.MatTrack_Build({
      relayout = function() layoutTabs() end, -- 0.8.0: toolbar row count changed
      getEdit = function() return S.edit end,
      getScroll = function() return S.scroll end,
      getScrollChild = function() return S.scrollChild end,
      getWin = function() return S.win end,
      getDB = function() return db end,
      getTab = function() return currentTab() end,
      -- 0.8.0: the Prices button changed this tab: repaint the list / footer and re-lay the window.
      pricesChanged = function()
        refreshPrices()
        layoutTabs()
        updateEditHeight()
      end,
      safe = safe,
      fontObject = fontObject,
      fillColor = fillColor,
      questsShown = function()
        return ns.Quests_IsShown and ns.Quests_IsShown()
      end,
      sessionsShown = function()
        -- 0.3.35: the Mining tab hides the note like Gold sessions does.
        return ns.Views_NotesCovered()
      end,
      updateEditHeight = function() updateEditHeight() end,
      getNoteCursor = function()
        local tab = currentTab()
        if tab and tab.id and S.noteCursor then
          return S.noteCursor[tab.id]
        end
        return nil
      end,
      -- Apply Calc mats (or any other note rewrite) through the normal
      -- SetText / OnTextChanged / saveCurrentText path. Never SetFocus.
      applyNoteText = function(text, cursor)
        if type(text) ~= "string" then return end
        if issecretvalue and issecretvalue(text) then return end
        local edit = S.edit
        if not edit or not edit.SetText then
          local tab = currentTab()
          if tab and S.loadedTabId ~= nil and tab.id == S.loadedTabId then
            if tab.text ~= text then tab.matTrackSelection = nil end
            tab.text = text
          end
          return
        end
        local cur = safe(edit:GetText())
        if cur ~= text then
          local tabNow = currentTab()
          if tabNow then tabNow.matTrackSelection = nil end
          edit:SetText(text)
          S.lastSeenText = text
        end
        if type(cursor) == "number" and edit.SetCursorPosition then
          if cursor < 0 then cursor = 0 end
          if cursor > #text then cursor = #text end
          pcall(edit.SetCursorPosition, edit, cursor)
        end
        if S.rememberNoteCursor then S.rememberNoteCursor("calc-mats") end
        saveCurrentText()
        updateEditHeight()
        refreshPrices()
        if ns.MatTrack_OnNoteText then ns.MatTrack_OnNoteText() end
      end,
    })
  end
  -- 0.3.33: Track quest inside the note (QuestTrack.lua). Same saved list
  -- as the Quests tab's track button (tab.linkedQuests); never the text.
  if ns.QuestTrack_Build then
    ns.QuestTrack_Build({
      getWin = function() return S.win end,
      getDB = function() return db end,
      getTab = function() return currentTab() end,
      getNotesTop = function() return tonumber(S.notesTop) or 0 end,
      fillColor = fillColor,
      say = say,
      layout = function() layoutTabs() end,
      questsShown = function()
        return ns.Quests_IsShown and ns.Quests_IsShown()
      end,
      sessionsShown = function()
        -- 0.3.35: the Mining tab hides the note like Gold sessions does.
        return ns.Views_NotesCovered()
      end,
    })
  end

  return win
end

-- showWindow(arg) -> the view kept: true = Gold sessions (shown here); the others are shown by their _Open.
local SHOW_WINDOW_VIEW = { [true] = "Sessions", quests = "Quests", mining = "Mining", ah = "AH", profs = "Prof", settings = "Settings", gear = "GearPlan", tier = "Tier", pvp = "PvP", errors = "Errors" }

showWindow = function(sessionsView)
  if not S.win then buildWindow() end
  -- 0.3.6: a plain open shows the notes; /pnotes sessions and Shift+click on
  -- the minimap button open the Gold sessions tab.
  -- 0.3.48 (Claude review 0.3.47 finding 2): every view except the one asked for is turned off, Quests
  -- too. 0.3.47 left Quests out here, so a plain reopen came back on Quests with the old search, filters
  -- and open groups (resetState runs only on a Quests off-to-on change). Quests_Open opens the window
  -- with "quests" only when it is already shown; from closed it is a plain open, so Quests starts clean.
  -- 0.20.14: Keep my place (default on) restores the last view on a plain open. Off keeps 0.3.48.
  local keep = SHOW_WINDOW_VIEW[sessionsView]
  if sessionsView == nil and ns.KeepPlace_On and ns.KeepPlace_On() and ns.KeepPlace_RestoreView then
    local restored = ns.KeepPlace_RestoreView()
    if restored == "notes" then
      keep = nil
    elseif restored then
      keep = restored
    end
  end
  ns.Views_HideOthers(keep)
  if keep == "Sessions" and ns.Sessions_SetShown then ns.Sessions_SetShown(true) end
  if sessionsView == nil and keep and keep ~= "Sessions" then
    local set = ns[keep .. "_SetShown"]
    if type(set) == "function" then set(true) end
  end
  restoreLayout()
  S.refreshTabButtons()
  loadTabIntoEdit()
  S.win:Show()
  if db and db.showMap and ns.Map_SetVisible then
    ns.Map_SetVisible(true)
  elseif ns.Map_Layout then
    ns.Map_Layout()
  end
  -- 0.3.4: do not SetFocus on open. 0.3.3 called SetFocus here, so opening
  -- the notes window took the keyboard immediately (Tim, Nov 20 2026 07:20 EST)
  -- and movement or fight keys went into the note until the box was clicked
  -- out of. Focus only from a click in the box (OnMouseDown / OnMouseUp).
  ns.KeepPlace_Ready = true -- 0.20.14: do not save over a loaded place while the window is first built
end

ns.Notes_ShowWindow = function(which)
  showWindow(which)
end

hideWindow = function()
  if ns.Calc_ClearFocus then ns.Calc_ClearFocus() end
  if S.win then S.win:Hide() end
end

function ns.Sessions_Open()
  if S.win and S.win.IsShown and S.win:IsShown() then
    if ns.Sessions_SetShown then ns.Sessions_SetShown(true) end
    return
  end
  showWindow(true)
end

-- 0.3.35: open the window on the Mining tab (/fmine, /pnotes mining; 0.3.44: no pickaxe button).
function ns.Mining_Open()
  if not (S.win and S.win.IsShown and S.win:IsShown()) then
    showWindow("mining")
  end
  if ns.Mining_SetShown then ns.Mining_SetShown(true) end
end

-- 0.3.37: open the window on the AH tab with a search (/ahp search, /pnotes ah).
function ns.AH_Open(query)
  if not (S.win and S.win.IsShown and S.win:IsShown()) then
    showWindow("ah")
  end
  if ns.AH_SetShown then ns.AH_SetShown(true) end
  if ns.AH_SetQuery and type(query) == "string" and (query ~= "" or not (ns.AH_UI and ns.AH_UI.query ~= "")) then
    ns.AH_SetQuery(query)
  end
end

-- 0.3.44: open the window on the Settings tab (/pnotes settings).
function ns.Settings_Open()
  if not (S.win and S.win.IsShown and S.win:IsShown()) then
    showWindow("settings")
  end
  if ns.Settings_SetShown then ns.Settings_SetShown(true) end
end

-- 0.3.39: open the window on the Professions tab (/pnotes profs).
function ns.Prof_Open()
  if not (S.win and S.win.IsShown and S.win:IsShown()) then
    showWindow("profs")
  end
  if ns.Prof_SetShown then ns.Prof_SetShown(true) end
end

toggleWindow = function()
  if S.win and S.win.IsShown and S.win:IsShown() then
    hideWindow()
    return
  end
  showWindow()
end

-- ---------------------------------------------------------------- shift-click link hooks

-- Shared across every link post-hook so one shift-click cannot insert twice.
local linkInsertState = nil

local function tryInsert(link)
  link = safe(link)
  -- 0.3.35: a shift-click on a link inside the note goes to chat (or
  -- Share), never back into the note itself.
  if S.ownLinkClick then return false end
  -- 0.3.36: with the BiS window open, nothing focused and no chat box open, a
  -- shift-clicked item goes to its item check (post-hook only: the default
  -- shift-click already ran and is untouched). Same once-per-click gate.
  -- 0.6.0: an editable Gear Plan showing (nothing focused, no chat box) takes the item into a slot.
  if type(link) == "string" and ns.GearPlan_WantsLink and ns.GearPlan_WantsLink(link) then
    local now
    if GetTime then
      local ok, v = pcall(GetTime)
      if ok then now = tonumber(safe(v)) end
    end
    local allow, newState = ns.linkInsertAllowed(linkInsertState, link, now)
    if not allow then return false end
    linkInsertState = newState
    return ns.GearPlan_TakeLink(link) and true or false
  end
  if type(link) == "string" and ns.BIS_WantsLink and ns.BIS_WantsLink(link) then
    local now
    if GetTime then
      local ok, v = pcall(GetTime)
      if ok then now = tonumber(safe(v)) end
    end
    local allow, newState = ns.linkInsertAllowed(linkInsertState, link, now)
    if not allow then return false end
    linkInsertState = newState
    return ns.BIS_TakeLink(link) and true or false
  end
  if not ns.shouldInsertLink(editHasFocus(), link) then
    return false
  end
  local now
  if GetTime then
    local ok, v = pcall(GetTime)
    if ok then now = tonumber(safe(v)) end
  end
  local allow, newState = ns.linkInsertAllowed(linkInsertState, link, now)
  if not allow then
    return false
  end
  local target = "note"
  if ns.calcInsertTarget then
    target = ns.calcInsertTarget(noteHasFocus(), calcHasFocus())
  elseif calcHasFocus() then
    target = "calc"
  end
  if target == "calc" and ns.Calc_InsertLink then
    -- A shift-clicked profession recipe becomes its output item link.
    if ns.calcItemLinkForClick then
      local itemLink = ns.calcItemLinkForClick(link)
      if type(itemLink) == "string" and itemLink ~= "" then
        link = itemLink
      end
    end
    if ns.Calc_InsertLink(link) then
      linkInsertState = newState
      return true
    end
    return false
  end
  if S.edit and S.edit.Insert then
    S.edit:Insert(link)
    linkInsertState = newState
    return true
  end
  return false
end

local function isShiftClick()
  if IsShiftKeyDown then
    local ok, v = pcall(IsShiftKeyDown)
    if ok and v then return true end
  end
  if IsModifiedClick then
    local ok, v = pcall(IsModifiedClick, "CHATLINK")
    if ok and v then return true end
    ok, v = pcall(IsModifiedClick, "QUESTWATCH")
    if ok and v then return true end
  end
  return false
end

-- Build a quest hyperlink from a quest log index. GetQuestLink first; fall back
-- to |cffffff00|Hquest:id:level|h[Title]|h|r from GetQuestLogTitle / C_QuestLog.GetInfo.
local function questLinkFromLogIndex(index)
  index = tonumber(index)
  if not index or index < 1 then return nil end
  local title, level, isHeader, questID
  if C_QuestLog and C_QuestLog.GetInfo then
    local ok, info = pcall(C_QuestLog.GetInfo, index)
    if ok and type(info) == "table" then
      title = safe(info.title)
      level = safe(info.level)
      isHeader = info.isHeader
      questID = tonumber(safe(info.questID))
    end
  end
  if title == nil and GetQuestLogTitle then
    local rec = { pcall(GetQuestLogTitle, index) }
    if rec[1] then
      -- GetQuestLogTitle: title, level, tag, isHeader, isCollapsed, isComplete, frequency, questID
      title, level, isHeader = safe(rec[2]), safe(rec[3]), rec[5]
      if rec[9] then questID = tonumber(safe(rec[9])) end
    end
  end
  if isHeader then return nil end
  local function native(arg)
    if not arg then return nil end
    if GetQuestLink then
      local ok, link = pcall(GetQuestLink, arg)
      link = safe(link)
      if ok and type(link) == "string" and link ~= "" then return link end
    end
    if C_QuestLog and C_QuestLog.GetQuestLink then
      local ok, link = pcall(C_QuestLog.GetQuestLink, arg)
      link = safe(link)
      if ok and type(link) == "string" and link ~= "" then return link end
    end
    return nil
  end
  local link = native(questID) or native(index)
  if link then return link end
  if questID then
    return ns.buildQuestLink(questID, level, title)
  end
  return nil
end

local function questLinkFromClick(self)
  if type(self) == "table" then
    local qid = self.questID or self.questId
    if not qid and self.GetParent then
      local ok, parent = pcall(self.GetParent, self)
      if ok and type(parent) == "table" then
        qid = parent.questID or parent.questId
      end
    end
    qid = tonumber(safe(qid))
    if qid and qid > 0 then
      local link
      if GetQuestLink then
        local ok, v = pcall(GetQuestLink, qid)
        v = safe(v)
        if ok and type(v) == "string" and v ~= "" then link = v end
      end
      if not link and C_QuestLog and C_QuestLog.GetQuestLink then
        local ok, v = pcall(C_QuestLog.GetQuestLink, qid)
        v = safe(v)
        if ok and type(v) == "string" and v ~= "" then link = v end
      end
      if not link then
        local title = self.questName or self.Name
        if type(title) ~= "string" and self.GetText then
          local ok, tx = pcall(self.GetText, self)
          tx = safe(tx)
          if ok and type(tx) == "string" then
            title = tx:match("^%s*(.-)%s*$") or tx
          end
        end
        link = ns.buildQuestLink(qid, self.level or 0, title)
      end
      if link then return link end
    end
  end

  local index
  if type(self) == "number" then
    index = self
  elseif type(self) == "table" then
    index = tonumber(self.questLogIndex or self.questIndex)
    if not index and self.GetID then
      local ok, id = pcall(self.GetID, self)
      id = tonumber(safe(id))
      if ok and id then index = id end
    end
  end
  local link = questLinkFromLogIndex(index)
  if link then return link end
  -- Classic (pre-Wotlk) title buttons: GetID is the visible row, plus the scroll offset.
  if type(self) == "table" and self.GetID and FauxScrollFrame_GetOffset and QuestLogListScrollFrame then
    local ok, id = pcall(self.GetID, self)
    local ok2, off = pcall(FauxScrollFrame_GetOffset, QuestLogListScrollFrame)
    id, off = tonumber(safe(id)), tonumber(safe(off))
    if ok and ok2 and id and off then
      link = questLinkFromLogIndex(id + off)
      if link then return link end
    end
  end
  -- Questgiver / quest detail frame (GetQuestID, GetTitleText).
  if GetQuestID then
    local ok, qid = pcall(GetQuestID)
    qid = tonumber(safe(qid))
    if ok and qid and qid > 0 then
      local onFrame = true
      if QuestFrame and QuestFrame.IsShown then
        onFrame = QuestFrame:IsShown() and true or false
      end
      if onFrame then
        if GetQuestLink then
          local ok2, v = pcall(GetQuestLink, qid)
          v = safe(v)
          if ok2 and type(v) == "string" and v ~= "" then return v end
        end
        local title
        if GetTitleText then
          local got, tx = pcall(GetTitleText)
          if got then title = safe(tx) end
        end
        return ns.buildQuestLink(qid, 0, title)
      end
    end
  end
  return nil
end

local hookInstalled = false
local setItemRefHooked = false
local questPostHooks = {}

local function installLinkHooks()
  -- Post-hooks only. Replacing ChatEdit_InsertLink / HandleModifiedItemClick /
  -- SetItemRef taints those Blizzard functions and can pop the same
  -- "blocked from an action only available to the Blizzard UI" dialog later.
  -- Forever's quest log and HandleModifiedItemClick call ChatFrameUtil.InsertLink
  -- directly (ChatEdit_InsertLink is only an alias). Hook the table method so
  -- those calls reach tryInsert, and keep the global alias hook for callers
  -- that still use the deprecated name. tryInsert is gated once-per-click.
  if hooksecurefunc and ChatFrameUtil and type(ChatFrameUtil) == "table"
      and type(ChatFrameUtil.InsertLink) == "function" and not S.cfuInsertHooked then
    hooksecurefunc(ChatFrameUtil, "InsertLink", function(link)
      link = safe(link)
      if type(link) == "string" then tryInsert(link) end
    end)
    S.cfuInsertHooked = true
  end
  if not hookInstalled and hooksecurefunc and ChatEdit_InsertLink then
    hooksecurefunc("ChatEdit_InsertLink", function(link)
      link = safe(link)
      if type(link) ~= "string" then return end
      tryInsert(link)
    end)
    hookInstalled = true
  end
  if hooksecurefunc and HandleModifiedItemClick and not S.hmicHooked then
    hooksecurefunc("HandleModifiedItemClick", function(link)
      tryInsert(link)
    end)
    S.hmicHooked = true
  end
  if hooksecurefunc and SetItemRef and not setItemRefHooked then
    hooksecurefunc("SetItemRef", function(link, text, button, frame)
      local l, tx = safe(link), safe(text)
      if type(l) == "string" and ns.isLocationLink and ns.isLocationLink(l) then
        if isShiftClick() and not editHasFocus() then
          if ChatEdit_InsertLink then
            pcall(ChatEdit_InsertLink, ns.plainTextFromLocationLink(l))
          end
          return
        end
        local parsed = ns.parseLocationLink(l)
        if parsed and ns.Map_ShowAt then
          if S.win then S.win:Show() end
          ns.Map_ShowAt(parsed.mapID, parsed.x, parsed.y, true)
        end
        return
      end
      if editHasFocus() and isShiftClick() and type(l) == "string" then
        local insert = l
        if type(tx) == "string" and tx:find("|H", 1, true) then
          insert = tx
        elseif not l:find("|H", 1, true) and type(tx) == "string" and tx:find("|H", 1, true) then
          insert = tx
        end
        tryInsert(insert)
      end
    end)
    setItemRefHooked = true
  end
end

-- Post-hooks: when our notes box has focus, also insert the quest link.
-- We do not replace the Blizzard handler (that taints quest tracking).
local QUEST_CLICK_HOOKS = {
  "QuestLogTitleButton_OnClick",
  "QuestMapLogTitleButton_OnClick",
  "QuestTitleButton_OnClick",
  "WatchFrameLinkButtonTemplate_OnClick",
  "QuestWatchButton_OnClick",
}

local function installQuestHooks()
  if not hooksecurefunc then return end
  for i = 1, #QUEST_CLICK_HOOKS do
    local name = QUEST_CLICK_HOOKS[i]
    local current = _G[name]
    -- Hook each name at most once. Do not compare _G[name] to a stored
    -- function: hooksecurefunc itself replaces the global with a wrapper, so
    -- "current ~= last" is true on the next retryHooks (PLAYER_LOGIN and
    -- every PLAYER_ENTERING_WORLD) and one shift-click inserts the link
    -- twice or more (0.3.10, Tim, Nov 25 2026 08:09 EST).
    if type(current) == "function" and not questPostHooks[name] then
      hooksecurefunc(name, function(...)
        if editHasFocus() and isShiftClick() then
          local link = questLinkFromClick(...)
          if link then tryInsert(link) end
        end
      end)
      questPostHooks[name] = true
    end
  end
end

-- If ChatEdit_InsertLink did not exist at ADDON_LOADED, try again later.
-- Quest hooks may also be installed later (PLAYER_LOGIN / PLAYER_ENTERING_WORLD) if the Blizzard function was not in _G yet. Each name is hooked only once.
local function retryHooks()
  installLinkHooks()
  installQuestHooks()
end

-- ---------------------------------------------------------------- minimap button (Forever outside-ring radius: width/2 + 10)
-- 0.3.17: ships Textures/Note.tga and DrawNoteGlyph; placement, clicks, and tooltip are unchanged.

local function installMinimap()
  local function radius()
    local w = 140
    if Minimap and Minimap.GetWidth then
      local ok, v = pcall(Minimap.GetWidth, Minimap)
      v = safe(v)
      if ok and tonumber(v) and v > 0 then w = v end
    end
    return w / 2 + 10
  end

  local function angle()
    local a = db and tonumber(db.minimapAngle)
    if not a then return DEFAULT_ANGLE end
    return a
  end

  local function place(btn)
    if not btn or not Minimap then return end
    local a = math.rad(angle())
    if btn.ClearAllPoints then btn:ClearAllPoints() end
    btn:SetPoint("CENTER", Minimap, "CENTER", math.cos(a) * radius(), math.sin(a) * radius())
  end

  local function applyShown(btn)
    if not btn then return end
    if db and db.minimapHide then btn:Hide() else btn:Show() end
  end

  function S.minimapPlace()
    place(S.minimap)
  end

  function S.minimapSlash()
    if not db then return end
    db.minimapHide = not db.minimapHide
    if not S.minimap then S.minimapCreate() end
    applyShown(S.minimap)
    if db.minimapHide then
      say("minimap button hidden; /pnotes minimap to show")
    else
      say("minimap button shown")
    end
  end

  function S.minimapCreate()
    if S.minimap or not Minimap then return end
    local ok, btn = pcall(CreateFrame, "Button", "ForeverPriceNotesMinimapButton", Minimap)
    if not ok or not btn then return end
    btn:SetWidth(31)
    btn:SetHeight(31)
    if btn.SetFrameStrata then pcall(btn.SetFrameStrata, btn, "MEDIUM") end
    if btn.SetFrameLevel then
      local lvl = 8
      if Minimap.GetFrameLevel then
        local okL, ml = pcall(Minimap.GetFrameLevel, Minimap)
        if okL and type(ml) == "number" then lvl = ml + 8 end
      end
      pcall(btn.SetFrameLevel, btn, lvl)
    end
    if btn.SetClampedToScreen then btn:SetClampedToScreen(true) end
    pcall(btn.RegisterForClicks, btn, "LeftButtonUp", "RightButtonUp")
    pcall(btn.RegisterForDrag, btn, "LeftButton")

    -- 0.3.17: bundled 32-bit TGA plus a drawn fallback. Circle-mask only
    -- the background disc (lesson 30 / 40). The glyph stays on ARTWORK,
    -- unmasked. SetTexture is checked for a true return (lesson 4).
    local CIRCLE_MASK_FILE = [[Interface\CharacterFrame\TempPortraitAlphaMask]]
    local ICON_PATH = [[Interface\AddOns\ForeverPriceNotes\Textures\Note]]

    local function ApplyCircleMask(owner, tex)
      if not owner or not tex or not owner.CreateMaskTexture then
        return
      end
      local okM, mask = pcall(owner.CreateMaskTexture, owner)
      if not okM or not mask then
        return
      end
      if mask.SetAllPoints then
        pcall(mask.SetAllPoints, mask, tex)
      end
      if mask.SetTexture then
        pcall(mask.SetTexture, mask, CIRCLE_MASK_FILE)
      end
      if tex.AddMaskTexture then
        pcall(tex.AddMaskTexture, tex, mask)
      end
    end

    local function DrawNoteGlyph(parent)
      -- Unmasked color textures: a parchment page with writing lines.
      -- Used when the bundled TGA is missing (SetTexture reported failure).
      local page = parent:CreateTexture(nil, "ARTWORK")
      page:SetWidth(12)
      page:SetHeight(14)
      page:SetPoint("CENTER", 1, -1)
      page:SetColorTexture(0.93, 0.86, 0.69, 1)
      local edge = parent:CreateTexture(nil, "ARTWORK")
      edge:SetWidth(14)
      edge:SetHeight(16)
      edge:SetPoint("CENTER", 1, -1)
      edge:SetColorTexture(0.84, 0.69, 0.28, 1)
      -- draw the page on top of the gold edge by raising it after
      if page.SetDrawLayer then pcall(page.SetDrawLayer, page, "ARTWORK", 1) end
      local function rule(oy, w)
        local ln = parent:CreateTexture(nil, "ARTWORK")
        ln:SetWidth(w)
        ln:SetHeight(1)
        ln:SetPoint("CENTER", 1, oy)
        ln:SetColorTexture(0.28, 0.20, 0.11, 1)
        if ln.SetDrawLayer then pcall(ln.SetDrawLayer, ln, "ARTWORK", 2) end
      end
      rule(3, 8)
      rule(0, 7)
      rule(-3, 8)
    end

    local function TrySetIcon(tex)
      if not tex or type(tex.SetTexture) ~= "function" then
        return false
      end
      local ok, applied = pcall(tex.SetTexture, tex, ICON_PATH)
      if ok and applied then
        return true
      end
      ok, applied = pcall(tex.SetTexture, tex, ICON_PATH .. ".tga")
      return (ok and applied) and true or false
    end

    local disc = btn:CreateTexture(nil, "BACKGROUND")
    disc:SetWidth(20)
    disc:SetHeight(20)
    disc:SetPoint("TOPLEFT", 7, -5)
    disc:SetColorTexture(0.12, 0.09, 0.05, 1)
    ApplyCircleMask(btn, disc)

    local icon = btn:CreateTexture(nil, "ARTWORK")
    icon:SetWidth(20)
    icon:SetHeight(20)
    icon:SetPoint("TOPLEFT", 7, -5)
    if not TrySetIcon(icon) then
      if icon.Hide then icon:Hide() end
      DrawNoteGlyph(btn)
    end

    local ring = btn:CreateTexture(nil, "OVERLAY")
    ring:SetWidth(53)
    ring:SetHeight(53)
    ring:SetPoint("TOPLEFT")
    pcall(ring.SetTexture, ring, "Interface\\Minimap\\MiniMap-TrackingBorder")
    pcall(btn.SetHighlightTexture, btn, "Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")

    btn:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      if GameTooltip.SetText then GameTooltip:SetText("Notes") end
      if GameTooltip.AddLine then
        GameTooltip:AddLine("Left-click: open notes", 1, 1, 1)
        GameTooltip:AddLine("Shift+click: gold sessions", 1, 1, 1)
        GameTooltip:AddLine("Drag: move", 1, 1, 1)
        -- 0.18.0: right-click opens the minimap menu (BG Tracker on/off, hide button).
        -- 0.20.0: the same menu also jumps to Quests, BIS, Mining route, Errors, and Settings.
        GameTooltip:AddLine("Right-click: menu (BG Tracker on/off)", 1, 1, 1)
        GameTooltip:AddLine("Or type /pnotes", 1, 1, 1)
      end
      GameTooltip:Show()
    end)
    btn:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)

    btn:SetScript("OnClick", function(self, button)
      if self.fpnDragged == true then
        self.fpnDragged = nil
        return
      end
      button = safe(button)
      if button == "RightButton" then
        -- 0.18.0: right-click opens the minimap menu (BGTracker.lua). "Hide minimap button"
        -- in that menu does what right-click did before. If the menu is unavailable,
        -- right-click still hides the button.
        if not (ns.MinimapMenu_Toggle and ns.MinimapMenu_Toggle(self)) then self.fpnHideSelf() end
        return
      end
      if ns.MinimapMenu_Close then ns.MinimapMenu_Close() end
      if isShiftClick() then
        ns.Sessions_Open()
        return
      end
      toggleWindow()
    end)
    btn.fpnHideSelf = function()
      if db then db.minimapHide = true end
      btn:Hide()
      say("minimap button hidden; /pnotes minimap to show")
    end

    btn:SetScript("OnMouseDown", function(_, button)
      -- 0.18.0: a right press while the minimap menu is open closes it (no reopen on mouse up).
      if ns.MinimapMenu_OwnerMouseDown then ns.MinimapMenu_OwnerMouseDown(safe(button)) end
    end)

    btn:SetScript("OnDragStart", function(self)
      self.fpnDragging = true
      self:SetScript("OnUpdate", function(me)
        if not Minimap or not GetCursorPosition then return end
        local mx, my = Minimap:GetCenter()
        mx, my = safe(mx), safe(my)
        if type(mx) ~= "number" or type(my) ~= "number" then return end
        local px, py = GetCursorPosition()
        px, py = safe(px), safe(py)
        if type(px) ~= "number" or type(py) ~= "number" then return end
        local scale = 1
        if Minimap.GetEffectiveScale then
          local okS, sc = pcall(Minimap.GetEffectiveScale, Minimap)
          sc = safe(sc)
          if okS and type(sc) == "number" and sc > 0 then scale = sc end
        end
        px, py = px / scale, py / scale
        if db then db.minimapAngle = math.deg(math.atan2(py - my, px - mx)) end
        place(me)
      end)
    end)
    btn:SetScript("OnDragStop", function(self)
      self:SetScript("OnUpdate", nil)
      self.fpnDragging = nil
      self.fpnDragged = true
      place(self)
    end)

    S.minimap = btn
    if Minimap.HookScript then
      pcall(Minimap.HookScript, Minimap, "OnSizeChanged", function()
        place(btn)
      end)
    end
    place(btn)
    applyShown(btn)
    -- Errors tab alerts: show the red dot if an error was caught before the button existed.
    if ns.ErrorLog_MinimapReady then pcall(ns.ErrorLog_MinimapReady) end
  end

  S.minimapCreate()
end

-- ---------------------------------------------------------------- slash commands

local function help()
  say("Notes " .. ADDON_VERSION) -- shown as "Notes 0.13.0" (no build number)
  say("/pnotes  or  /pricenotes  - open or close notes")
  say("/pnotes minimap - show or hide the minimap button")
  say("/pnotes map - show or hide the zone map")
  say("/pnotes explore - guide remaining unexplored subzones with the Travel Arrow")
  say("/pnotes explore stop - stop the Explorer guide")
  say("/wayp - open or close the waypoint arrow (the waypoint is kept); right-click the arrow to type a new one")
  say("/wayp 45.2 60.1 [zone] - point the waypoint arrow there (yards shown; clears within 10 yards)")
  say("/wayp clear | lock | unlock | reset - remove, lock, or move back the arrow")
  say("/wayp size 50-200 | opacity 10-100 - arrow size and transparency (also in the right-click box)")
  say("/pnotes way 45.2 60.1 [zone] - drop a pin, open that spot, and point the arrow there")
  say("/pnotes way on|off - open or close the waypoint arrow (same as /wayp)")
  say("/pnotes way lock|unlock - lock the waypoint arrow in place, or let it be dragged")
  say("/pnotes way clear, reset, size 50-200, opacity 10-100 - same as /wayp")
  say("/pnotes pin ... is the same as way")
  say("/pnotes keylog on|off|clear - arrow-key diagnostic log (no note text)")
  say("/pnotes chatcopylog on|off|clear - Copy chat diagnostic log (no chat text; off by default)")
  say("/pnotes itemlog [on|off|clear] - items asked with !item that had no source (on/off: keep who asked)")
  say("/pnotes kills [list] | on | off | mini [on|off] | add [name] [goal] | resetpos - kill tracker")
  say("/pnotes killlog on|off|clear - kill-detection diagnostic log (no note text)")
  say("/pnotes errors [clear|on|off] - Errors tab: Lua errors, blocked actions and warnings caught by Notes")
  say("/pnotes bgtracker [on|off|lock|unlock|reset|resetpos|cap [<n>|reset]] - daily BG Tracker (wins and Rank Points per BG; reset clears today's counts; resetpos moves it back; cap shows or sets the Rank Points jump cap)")
  say("/pnotes bgtracker set <wsg|ab|ds> <wins> <losses> - edit today's BG record (saved only when wins and losses match the recorded Rank Points; or right-click the minimap button: Edit BG Tracker...)")
  say("/pnotes bgtracker set - different records with the same Rank Points (for example 1-0 and 0-4 for 100 RP) are both valid")
  say("/pnotes bglog on|off|clear - BG and Rank Points diagnostic log")
  say("/pnotes gold [on|off|reset] - gold tracker (session coin, vendor and AH value, gold per hour)")
  say("/pnotes sessions - saved gold sessions (also Shift+click the minimap button)")
  say("/pnotes goldlog on|off|clear - gold-tracker diagnostic log (loot and money lines only)")
  say("/pnotes quests [search or ID] - open the Quests tab")
  say("/pnotes quests account - test the account-wide quest completion API (one line; Notes does not use it)")
  say("/pnotes questgap - list completed or log quest IDs missing from the database (IDs only)")
  say("/pnotes find <text> - find a quest, NPC, object, or quest item")
  say("/pnotes questopts - quest map, minimap, tracker, tooltip, and calculator gold options")
  say("/pnotes tracker [reset] - show or hide the quest tracker; reset tracks every quest again")
  say("/pnotes qw [option on|off] - quest world status, or switch one option")
  say("/pnotes keep [red|orange|green|blue|purple|clear] [item link] - mark the hovered item KEEP (outline + tooltip line)")
  say("/pnotes keeps - list keep marks (also: Alt+right-click a bag item for a menu)")
  say("/pnotes itemnote <text> - short note on the hovered item (also marks it KEEP)")
  say("/pnotes bis - Best in Slot gear by class, spec, level, raid or non-raid (Forever sources)")
  say("/pnotes bistip on|off - BiS line in item tooltips for your class, spec and level")
  say("/pnotes gear - Gear Plan tab: your BiS gear slot by slot (Non-Raid / Raid), stats vs equipped, your own plans")
  say("/pnotes tier - Tier tab: tier sets for every class (Dungeon Set, Dungeon Set 2, Raid Tier 1), drop chances, set bonuses")
  say("/pnotes pvp - PvP tab: gear, best in slot, talent grids, and ranks. /pnotes pvp on|off, or gear|bis|talents|ranks on|off")
  say("/pnotes split reset|keep - map and notes divider: back to the default split, or keep the split shown now")
  say("/pnotes ilvl on|off - your average item level on the character sheet, under your level line")
  say("/pnotes ilvl lock|unlock - lock the item level line, or unlock it to drag it somewhere else")
  say("/pnotes ilvl reset - put the item level line back under your level line")
  say("/pnotes ilvl rule classic|tacotip - a two-hand weapon counts twice (classic) or once (tacotip, the default)")
  say("/pnotes ilvl inspect on|off - item level on the Inspect window (on while item level is on)")
  say("/pnotes ilvl tooltip on|off - item level on player hover tooltips (on while item level is on)")
  say("/pnotes ilvl itemtooltip on|off - each gear item's item level on item tooltips (on while item level is on)")
  say("/pnotes ilvl slots on|off - item level on character sheet and Inspect slot icons (on while item level is on)")
  say("/pnotes ilvl bags on|off - item level on bag slot icons (on while item level is on)")
  say("/pnotes share - share this note, a section, your selection or a quest chain to chat (shift-click a quest link with no chat box open shares its chain)")
  say("/pnotes mapprobe - dungeon floor maps in Forever and whether their tile textures load (Map: Zones/Dungeons list)")
  say("/pnotes mining [fmine options] - Mining tab: ore routes, minimap lines, arrow (same as /fmine)")
  say("/pnotes profs - Professions tab: trainers, tiers, patterns, and crafting materials")
  say("/pnotes profs mats on|off - show crafting mats on the Professions tab")
  say("/pnotes profs matstip on|off - show mats in the pattern tooltip")
  say("/pnotes ah [words] - AH tab: search auction prices by name (same as /ahp search; /ahp help for the rest)")
  say("/pnotes settings - Settings tab: every on/off switch below, with what it does")
  say("/pnotes keepplace on|off - keep the tab and Quests place when Notes closes (default on)")
  say("/pnotes help - this list")
  local notice = ns.Mining_StandaloneNotice and ns.Mining_StandaloneNotice()
  if notice then say(notice) end
  if S.notesSlash then
    say("/notes is also registered on this character")
  end
end

local function slash(msg)
  msg = safe(msg)
  if type(msg) ~= "string" then msg = "" end
  local cmd = msg:match("^(%S*)") or ""
  cmd = cmd:lower()
  if cmd == "" then
    toggleWindow()
  elseif cmd == "minimap" then
    if S.minimapSlash then S.minimapSlash() end
  elseif cmd == "map" then
    if not S.win then showWindow() end
    if ns.Map_Toggle then ns.Map_Toggle() end
  elseif cmd == "explore" then
    local rest = msg:match("^%S+%s*(.-)%s*$") or ""
    if ns.Explorer_Command then
      ns.Explorer_Command(rest)
    else
      say("Explorer is not available.")
    end
  elseif cmd == "way" or cmd == "pin" then
    local rest = msg:match("^%S+%s+(.-)%s*$") or ""
    -- 0.12.0: control words (clear, on, off, lock, ...) go to the waypoint
    -- arrow; coordinates still drop a pin and open that spot, and the pin
    -- path also points the arrow there.
    local TL = ns.TravelArrowLogic
    local isSet = not TL or TL.ParseCommand(rest).action == "set"
    if isSet then
      if not S.win then showWindow() end
      if not ns.Map_AddWaypoint then
        say("The map is not available.")
        return
      end
    end
    if ns.TravelArrow_Command then
      ns.TravelArrow_Command(rest, ns.Map_AddWaypoint, false)
    else
      local pin, err = ns.Map_AddWaypoint(rest)
      if err then
        say(err)
      elseif pin then
        say("Pinned " .. (ns.formatCoords(pin.x, pin.y) or "") .. ".")
      end
    end
  elseif cmd == "chatcopylog" then
    if ns.ChatCopy_LogSlash then
      ns.ChatCopy_LogSlash(msg:match("^%S+%s*(.-)%s*$") or "")
    else
      say("Copy chat is not available.")
    end
  elseif cmd == "keylog" then
    local arg = (msg:match("^%S+%s+(%S+)") or ""):lower()
    local k = keylogDB()
    if not k then say("Key log is not ready yet.") return end
    if arg == "on" then
      k.on = true
      keylog("logOn", "v=" .. ADDON_VERSION)
      say("Key log on (" .. (tonumber(k.max) or KEYLOG_MAX) .. " entries kept; written on /reload).")
    elseif arg == "off" then
      keylog("logOff")
      k.on = false
      say("Key log off.")
    elseif arg == "keys" then
      local v = (msg:match("^%S+%s+%S+%s+(%S+)") or ""):lower()
      k.keys = (v == "on")
      keylog("logKeys", "keys=" .. fmtv(k.keys))
      say("Key scripts (OnKeyDown/OnKeyUp/OnArrowPressed, logging only) " .. (k.keys and "on" or "off") .. "; click the notes box again to apply.")
    elseif arg == "clear" then
      k.log, k.seq = {}, 0
      keylog("logClear", "v=" .. ADDON_VERSION)
      say("Key log cleared.")
    else
      say("Key log is " .. (k.on and "on" or "off") .. ", key scripts " .. (k.keys and "on" or "off") .. ", "
        .. tostring(k.seq) .. (k.seq == 1 and " entry so far." or " entries so far.") .. " /pnotes keylog on|off|clear|keys on|keys off")
    end
  elseif cmd == "kills" or cmd == "kill" then
    if ns.Kill_Slash then ns.Kill_Slash(msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "bgtracker" or cmd == "bg" then
    -- 0.18.0: daily BG Tracker (BGTracker.lua).
    if ns.BGTracker_Slash then ns.BGTracker_Slash(msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "bglog" then
    if ns.BGLog_Slash then ns.BGLog_Slash(msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "errors" or cmd == "error" then
    if ns.Errors_Slash then ns.Errors_Slash(msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "killlog" then
    if ns.KillLog_Slash then ns.KillLog_Slash(msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "gold" then
    if ns.Gold_Slash then ns.Gold_Slash(msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "sessions" then
    ns.Sessions_Open()
  elseif cmd == "quests" or cmd == "quest" then
    if ns.Quests_Slash then ns.Quests_Slash(msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "questgap" then
    if ns.Quests_Slash then ns.Quests_Slash("gap") end
  elseif cmd == "find" or cmd == "questopts" or cmd == "qopts" or cmd == "tracker"
      or cmd == "questworld" or cmd == "qw" then
    if ns.QWUI_Slash then ns.QWUI_Slash(cmd, msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "goldlog" then
    if ns.GoldLog_Slash then ns.GoldLog_Slash(msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "ah" or cmd == "ahp" then
    if ns.AH_Open then ns.AH_Open(msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "keepplace" then
    local arg = (msg:match("^%S+%s+(%S+)") or ""):lower()
    if ns.KeepPlace_Set then
      if arg == "on" then ns.KeepPlace_Set(true)
      elseif arg == "off" then ns.KeepPlace_Set(false) end
    end
    say("Keep my place when I close Notes " .. ((ns.KeepPlace_On and ns.KeepPlace_On()) and "on" or "off"))
  elseif cmd == "settings" or cmd == "options" or cmd == "config" then
    ns.Settings_Open()
  elseif cmd == "profs" or cmd == "professions" or cmd == "profession" then
    -- 0.16.0: mats toggles save in ForeverPriceNotesDB. Turning one off does not open a closed window.
    local rest = msg:match("^%S+%s*(.-)%s*$") or ""
    local a1 = (rest:match("^(%S+)") or ""):lower()
    if a1 == "mats" or a1 == "matstip" then
      local db = ns.Prof_EnsureDB and ns.Prof_EnsureDB()
      local which, on
      if db and ns.ProfMats and ns.ProfMats.ApplySlash then
        which, on = ns.ProfMats.ApplySlash(db, rest)
      end
      if which == "mats" then
        say("Crafting mats on the Professions tab " .. (on and "on" or "off"))
      elseif which == "matstip" then
        say("Mats in pattern tooltips " .. (on and "on" or "off"))
      else
        say("Use /pnotes profs mats on|off or /pnotes profs matstip on|off")
      end
      if which and ns.ProfMats and ns.ProfMats.RefreshIfShown then
        local mode = ns.ProfMats.RefreshIfShown(ns.Prof_IsShown and ns.Prof_IsShown() or false, db)
        if mode == "combat" and ns.ProfUI and ns.ProfUI.ArmMatsRetry then
          ns.ProfUI.ArmMatsRetry()
        end
      end
      if ns.Prof_IsShown and ns.Prof_IsShown() and ns.ProfUI and ns.ProfUI.Paint then
        ns.ProfUI.Paint()
      end
    elseif ns.Prof_Open then
      ns.Prof_Open()
    end
  elseif cmd == "mining" or cmd == "mine" then
    local rest = msg:match("^%S+%s*(.-)%s*$") or ""
    if rest == "" then
      if ns.Mining_Open then ns.Mining_Open() end
      local notice = ns.Mining_StandaloneNotice and ns.Mining_StandaloneNotice()
      if notice then say(notice) end
    elseif ns.Mining_Slash then
      ns.Mining_Slash(rest)
    end
  elseif cmd == "bis" then
    if ns.BIS_Toggle then ns.BIS_Toggle() end
  elseif cmd == "itemlog" then
    -- 0.3.43: items asked about with "[item] !item" that had no source while
    -- the data was loaded. Logging is automatic; on|off = also keep who asked.
    local arg = (msg:match("^%S+%s+(%S+)") or ""):lower()
    local root = _G.ForeverPriceNotesDB
    if type(root) ~= "table" or not ns.ISRC then say("Item log is not ready yet.") return end
    if arg == "on" then
      root.itemMissAsker = true
      say("Item log keeps who asked (only for new entries).")
    elseif arg == "off" then
      root.itemMissAsker = false
      for _, e in pairs(type(root.itemMiss) == "table" and root.itemMiss or {}) do
        if type(e) == "table" then e.asker = nil end
      end
      say("Item log no longer keeps who asked (names removed).")
    elseif arg == "clear" then
      root.itemMiss = {}
      say("Item log cleared.")
    else
      local rows = ns.ISRC.MissRows(root)
      say("!item asks with no source in the data: " .. #rows .. (#rows == 1 and " item" or " items")
        .. " (asker " .. (root.itemMissAsker == true and "on" or "off") .. "). /pnotes itemlog on|off|clear")
      for i = 1, math.min(20, #rows) do
        local e = rows[i]
        local when = (type(date) == "function" and tonumber(e.last)) and date("%b %d %H:%M", e.last) or "?"
        say(string.format("  %s: %d %s, last %s%s", tostring(e.name or "?"), e.count or 0,
          (e.count == 1) and "ask" or "asks", when, e.asker and (", " .. e.asker) or ""))
      end
      if #rows > 20 then say("  +" .. (#rows - 20) .. " more") end
    end
  elseif cmd == "bistip" then
    local arg = (msg:match("^%S+%s+(%S+)") or ""):lower()
    if ns.BISTip_Set then
      if arg == "on" then ns.BISTip_Set(true)
      elseif arg == "off" then ns.BISTip_Set(false)
      else ns.BISTip_Set(not ns.BISTip_On()) end
      say("BiS item tooltip line " .. (ns.BISTip_On() and "on" or "off"))
    end
  elseif cmd == "ilvl" or cmd == "itemlevel" then
    -- 0.5.0: average item level line on the character sheet (ItemLevel.lua)
    local a1, a2 = msg:match("^%S+%s*(%S*)%s*(%S*)")
    a1, a2 = (a1 or ""):lower(), (a2 or ""):lower()
    if ns.ItemLevel_Set then
      if a1 == "on" then ns.ItemLevel_Set("show", true)
      elseif a1 == "off" then ns.ItemLevel_Set("show", false)
      elseif a1 == "lock" then ns.ItemLevel_Set("locked", true)
      elseif a1 == "unlock" then ns.ItemLevel_Set("locked", false)
      elseif a1 == "reset" then ns.ItemLevel_Set("reset")
      elseif a1 == "rule" and (a2 == "classic" or a2 == "tacotip") then ns.ItemLevel_Set("rule", a2)
      elseif a1 == "inspect" then
        if a2 == "on" then ns.ItemLevel_Set("inspect", true)
        elseif a2 == "off" then ns.ItemLevel_Set("inspect", false)
        elseif a2 == "" then ns.ItemLevel_Set("inspect", not ns.ItemLevel_InspectWanted())
        end
      elseif a1 == "tooltip" then
        if a2 == "on" then ns.ItemLevel_Set("tooltip", true)
        elseif a2 == "off" then ns.ItemLevel_Set("tooltip", false)
        elseif a2 == "" then ns.ItemLevel_Set("tooltip", not ns.ItemLevel_TooltipWanted())
        end
      elseif a1 == "itemtooltip" then
        if a2 == "on" then ns.ItemLevel_Set("itemtooltip", true)
        elseif a2 == "off" then ns.ItemLevel_Set("itemtooltip", false)
        elseif a2 == "" then ns.ItemLevel_Set("itemtooltip", not ns.ItemLevel_ItemTooltipWanted())
        end
      elseif a1 == "slots" then
        if a2 == "on" then ns.ItemLevel_Set("slots", true)
        elseif a2 == "off" then ns.ItemLevel_Set("slots", false)
        elseif a2 == "" then ns.ItemLevel_Set("slots", not ns.ItemLevel_SlotsWanted())
        end
      elseif a1 == "bags" then
        if a2 == "on" then ns.ItemLevel_Set("bags", true)
        elseif a2 == "off" then ns.ItemLevel_Set("bags", false)
        elseif a2 == "" then ns.ItemLevel_Set("bags", not ns.ItemLevel_BagsWanted())
        end
      elseif a1 == "" then ns.ItemLevel_Set("show", not ns.ItemLevel_On())
      end
      if ns.ItemLevel_Refresh then ns.ItemLevel_Refresh() end
      local rule = ns.ItemLevel_Rule() == "classic" and "two-hand counts twice" or "two-hand counts once (TacoTip)"
      say("Item level line " .. (ns.ItemLevel_On() and "on" or "off") .. ", "
        .. (ns.ItemLevel_Locked() and "locked" or "unlocked (drag it)") .. ", " .. rule
        .. (a1 == "reset" and ", back under your level line" or ""))
      if ns.ItemLevel_InspectOn then
        say("Inspect item level " .. (ns.ItemLevel_InspectOn() and "on" or "off")
          .. ", hover tooltip item level " .. (ns.ItemLevel_TooltipOn() and "on" or "off"))
      end
      if ns.ItemLevel_ItemTooltipOn then
        say("Item tooltip item level " .. (ns.ItemLevel_ItemTooltipOn() and "on" or "off")
          .. ", slot icon item level " .. (ns.ItemLevel_SlotsOn() and "on" or "off")
          .. ", bag icon item level " .. (ns.ItemLevel_BagsOn() and "on" or "off"))
      end
      if a1 == "rule" and a2 ~= "classic" and a2 ~= "tacotip" then say("Use /pnotes ilvl rule classic or /pnotes ilvl rule tacotip") end
      if a1 == "inspect" and a2 ~= "" and a2 ~= "on" and a2 ~= "off" then say("Use /pnotes ilvl inspect on or /pnotes ilvl inspect off") end
      if a1 == "tooltip" and a2 ~= "" and a2 ~= "on" and a2 ~= "off" then say("Use /pnotes ilvl tooltip on or /pnotes ilvl tooltip off") end
      if a1 == "itemtooltip" and a2 ~= "" and a2 ~= "on" and a2 ~= "off" then
        say("Use /pnotes ilvl itemtooltip on or /pnotes ilvl itemtooltip off")
      end
      if a1 == "slots" and a2 ~= "" and a2 ~= "on" and a2 ~= "off" then
        say("Use /pnotes ilvl slots on or /pnotes ilvl slots off")
      end
      if a1 == "bags" and a2 ~= "" and a2 ~= "on" and a2 ~= "off" then
        say("Use /pnotes ilvl bags on or /pnotes ilvl bags off")
      end
    end
  elseif cmd == "gear" or cmd == "gearplan" or cmd == "plan" then
    -- 0.6.0: Gear Plan tab (GearPlan.lua)
    if ns.GearPlan_Open then ns.GearPlan_Open() end
  elseif cmd == "tier" or cmd == "tiers" then
    -- 0.7.0: Tier tab (Tier.lua)
    if ns.Tier_Open then ns.Tier_Open() end
  elseif cmd == "pvp" then
    -- 0.15.0: PvP tab. Build the Notes window first so the tab has a panel.
    -- A hidden tab prints where to turn it on and does not open.
    -- Turning a view off does not open a closed window.
    local rest = msg:match("^%S+%s*(.-)%s*$") or ""
    local a1, a2 = rest:lower():match("^(%S*)%s*(%S*)")
    a1, a2 = a1 or "", a2 or ""
    local turningOff = (a1 == "off") or (a2 == "off")
    if not S.win and not turningOff then showWindow("pvp") end
    if ns.PvP_Slash then ns.PvP_Slash(rest) end
  elseif cmd == "split" then
    -- 0.5.0: map / notes divider (MapSplit.lua). reset = default split; keep = save the split shown now.
    local a1 = (msg:match("^%S+%s*(%S*)") or ""):lower()
    if a1 == "reset" and ns.MapSplit_Reset then ns.MapSplit_Reset(true)
    elseif a1 == "keep" and ns.MapSplit_Keep then ns.MapSplit_Keep() end
    local share = ns.MapSplit_Share and ns.MapSplit_Share()
    if share then
      say(string.format("Map and notes split: your own (map %d%% of the window). Drag the divider to change it; double-click it or /pnotes split reset for the default.", math.floor(share * 100 + 0.5)))
    else
      say("Map and notes split: default. Drag the divider between the map and the notes to change it.")
    end
    if a1 ~= "" and a1 ~= "reset" and a1 ~= "keep" then say("Use /pnotes split reset or /pnotes split keep") end
  elseif cmd == "mapprobe" then
    if ns.Map_DungeonProbe then ns.Map_DungeonProbe(say) end
  elseif cmd == "share" then
    if not S.win then showWindow() end
    if S.openShare then S.openShare({}) end
  elseif cmd == "keep" or cmd == "keeps" or cmd == "itemnote" then
    if ns.Keep_Slash then ns.Keep_Slash(cmd, msg:match("^%S+%s*(.-)%s*$") or "") end
  elseif cmd == "help" then
    help()
  else
    help()
  end
end

-- 0.3.44: the Settings tab runs the same command (one fact, one place).
ns.PN_SlashFn = slash

local function slashTaken(cmd)
  cmd = (cmd or ""):lower()
  if cmd:sub(1, 1) ~= "/" then cmd = "/" .. cmd end
  local upper = string.upper(cmd)
  if hash_SlashCmdList then
    if hash_SlashCmdList[cmd] or hash_SlashCmdList[upper] then
      return true
    end
  end
  -- Scan SLASH_* globals already claimed by other addons.
  if type(_G) == "table" then
    for k, v in pairs(_G) do
      if type(k) == "string" and k:match("^SLASH_") and type(v) == "string" then
        local ev = v:lower()
        if ev == cmd or string.upper(v) == upper then
          -- Ignore our own /pnotes and /pricenotes bindings.
          if not k:find("^SLASH_FOREVERPRICENOTES") then
            return true
          end
        end
      end
    end
  end
  return false
end

local function registerMainSlash()
  SLASH_FOREVERPRICENOTES1 = "/pnotes"
  SLASH_FOREVERPRICENOTES2 = "/pricenotes"
  SlashCmdList["FOREVERPRICENOTES"] = slash
end

-- 0.12.0: /wayp opens or closes the waypoint arrow, or points it at typed
-- coordinates. Claimed only when no other addon has it (same rule as /notes).
local function waypSlash(msg)
  msg = safe(msg)
  if type(msg) ~= "string" then msg = "" end
  if ns.TravelArrow_Command then
    ns.TravelArrow_Command(msg, nil, true)
  else
    say("The waypoint arrow is not available.")
  end
end

local function registerWaypSlashIfFree()
  if S.waypSlash then return end
  if slashTaken("/wayp") then
    if not S.waypTakenSaid then
      S.waypTakenSaid = true
      say("/wayp is used by another addon; use /pnotes way for the waypoint arrow.")
    end
    return
  end
  SLASH_FOREVERPRICENOTESWAYP1 = "/wayp"
  SlashCmdList["FOREVERPRICENOTESWAYP"] = waypSlash
  S.waypSlash = true
end

local function registerNotesSlashIfFree()
  if S.notesSlash then return end
  if slashTaken("/notes") then return end
  -- Bind /notes to the same handler only when nothing else has claimed it.
  SLASH_FOREVERPRICENOTES3 = "/notes"
  S.notesSlash = true
end

-- ---------------------------------------------------------------- events

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, ...)
  if event == "PLAYER_LOGIN" then
    registerNotesSlashIfFree()
    registerWaypSlashIfFree()
    retryHooks()
    if S.minimapCreate then S.minimapCreate() end
    if S.minimapPlace then S.minimapPlace() end
    self:UnregisterEvent("PLAYER_LOGIN")
    return
  end
  if event == "PLAYER_LOGOUT" then
    -- /reload, logout, and quit: keep the last edit (never an unloaded box).
    saveCurrentText()
    if ns.KeepPlace_Save then ns.KeepPlace_Save() end -- 0.20.14
    return
  end
  if event == "PLAYER_ENTERING_WORLD" then
    retryHooks()
    if S.minimapCreate then S.minimapCreate() end
    if S.minimapPlace then S.minimapPlace() end
    if ns.Quest_RefreshCompletion then pcall(ns.Quest_RefreshCompletion) end
    if ns.Quests_OnEnterWorld then pcall(ns.Quests_OnEnterWorld) end
    if ns.TravelArrow_Restore then pcall(ns.TravelArrow_Restore) end
    return
  end
  if event == "QUEST_TURNED_IN" or event == "QUEST_ACCEPTED"
      or event == "QUEST_REMOVED" or event == "QUEST_LOG_UPDATE" then
    if ns.Quests_OnEvent then ns.Quests_OnEvent(event, ...) end
    return
  end
  local name = ...
  if event ~= "ADDON_LOADED" or name ~= addonName then return end
  ForeverPriceNotesDB = ns.normalizeDB(ForeverPriceNotesDB)
  db = ForeverPriceNotesDB
  if ns.CalcCache_Init then
    ns.CalcCache_Init({
      getDB = function() return db end,
      safe = safe,
    })
  end
  do
    local gbi = _G and rawget(_G, "GetBuildInfo")
    local build, iface
    if type(gbi) == "function" then
      local r = { pcall(gbi) }
      if r[1] then build, iface = r[2], r[5] end
    end
    keylog("session", "v=" .. ADDON_VERSION .. " build=" .. tostring(safe(build)) .. " iface=" .. tostring(safe(iface)))
  end
  registerMainSlash()
  if ns.Kill_Init then
    local okK, errK = pcall(ns.Kill_Init, {
      getDB = function() return db end,
      getWin = function() return S.win end,
      say = say,
      safe = safe,
      fillColor = fillColor,
      fontObject = fontObject,
      layout = function() layoutTabs() end,
    })
    if not okK then say("Kill tracker failed to start: " .. tostring(errK)) end
  end
  if ns.QWUI_Init then
    local okQ, errQ = pcall(ns.QWUI_Init, {
      getDB = function() return db end,
      say = say,
      showWindow = function() if not (S.win and S.win:IsShown()) then showWindow() end end,
    })
    if not okQ then say("Quest map layers failed to start: " .. tostring(errQ)) end
  end
  if ns.Keep_Init then
    local okKeep, errKeep = pcall(ns.Keep_Init, {
      getDB = function() return db end,
      say = say,
    })
    if not okKeep then say("Keep marks failed to start: " .. tostring(errKeep)) end
  end
  if ns.TravelArrow_Init then
    local okT, errT = pcall(ns.TravelArrow_Init, {
      getDB = function() return db end,
      say = say,
    })
    if not okT then say("Waypoint arrow failed to start: " .. tostring(errT)) end
  end
  if ns.Explorer_Init then
    local okE, errE = pcall(ns.Explorer_Init, {
      getDB = function() return db end,
      say = function(msg) print(msg) end,
    })
    if not okE then say("Explorer failed to start: " .. tostring(errE)) end
  end
  if ns.ErrorLog_Init then
    pcall(ns.ErrorLog_Init, { getDB = function() return db end, say = say })
  end
  if ns.BGTracker_Init then
    local okB, errB = pcall(ns.BGTracker_Init, {
      getDB = function() return db end,
      say = say,
    })
    if not okB then say("BG Tracker failed to start: " .. tostring(errB)) end
  end
  if ns.ChatCopy_Init then
    ns.ChatCopy_Init({
      say = say,
      noteReady = function() return ns.Note_ReadyForInsert() end,
      insertNote = function(text)
        if not ns.Note_ReadyForInsert() then return false end
        return ns.Note_InsertAtCursor(text)
      end,
    })
  end
  installLinkHooks()
  installMinimap()
  -- PLAYER_LOGIN: claim /notes if still free, and create the minimap button
  -- if Minimap was not ready at ADDON_LOADED.
  self:RegisterEvent("PLAYER_LOGIN")
  self:RegisterEvent("PLAYER_ENTERING_WORLD")
  self:RegisterEvent("PLAYER_LOGOUT")
  -- 0.3.9: quest completion / log status. QUEST_LOG_UPDATE is throttled in Quests.lua.
  self:RegisterEvent("QUEST_TURNED_IN")
  self:RegisterEvent("QUEST_ACCEPTED")
  self:RegisterEvent("QUEST_REMOVED")
  self:RegisterEvent("QUEST_LOG_UPDATE")
  self:UnregisterEvent("ADDON_LOADED")
end)
