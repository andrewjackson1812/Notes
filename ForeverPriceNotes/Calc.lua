-- ForeverPriceNotes 0.3.14: notes calculator UI.
-- Quantity-only results for item expressions; typed g/s/c math still returns gold.
-- The input box never auto-focuses. SetFocus only from its OnMouseDown / OnMouseUp.
-- Keypad clicks insert into the expression without taking focus (lesson 19).
-- CopyToClipboard is called only from a hardware click, through pcall (restricted).

local _, ns = ...

local C = {
  open = false,
  history = {},
}

local PAD = ns.LAYOUT_CALC_PAD or 12
local HEADER_H = 16
local INPUT_H = 26
local BTN_H = 16
local MAX_HISTORY = 8

local function hooks()
  return C.hooks or {}
end

local function safe(v)
  local s = hooks().safe
  if s then return s(v) end
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local function fillColor(tex, r, g, b, a)
  local f = hooks().fillColor
  if f then
    f(tex, r, g, b, a)
    return
  end
  if not tex then return end
  if tex.SetColorTexture then pcall(tex.SetColorTexture, tex, r, g, b, a) end
end

local function fontObject(fs, name)
  local f = hooks().fontObject
  if f then
    f(fs, name)
    return
  end
  if fs and fs.SetFontObject then
    local obj = name and _G[name]
    if obj then pcall(fs.SetFontObject, fs, obj) end
  end
end

local function getDB()
  local g = hooks().getDB
  if g then return g() end
  return nil
end

local function say(msg)
  local s = hooks().say
  if s then s(msg) else print("|cff66ccffNotes|r: " .. tostring(msg)) end
end

local function breakBarsOn()
  local db = getDB()
  return db and db.calcBreakBars == true
end

-- 0.3.18: gold prices mode (CalcPrice.lua). Off by default; evaluateCalc is unchanged.
local function goldOn()
  local db = getDB()
  local g = db and ns.calcGoldSettings and ns.calcGoldSettings(db)
  return g and g.on == true or false
end

local function setGold(on)
  local db = getDB()
  local g = db and ns.calcGoldSettings and ns.calcGoldSettings(db)
  if g then g.on = on and true or false end
end

local function goldText()
  local db = getDB()
  local g = db and ns.calcGoldSettings and ns.calcGoldSettings(db)
  if not g or not ns.calcPriceText then return "" end
  local ok, res = pcall(ns.calcPriceText, C.inputText and C.inputText() or "", { ore = g.ore, cutPct = g.cutPct, hours = g.hours })
  if not ok or type(res) ~= "table" or res.kind ~= "price" then return "" end
  if type(ForeverAHPrices_GetCheapest) ~= "function" then
    return "Gold prices need Forever AH Prices (house 111)."
  end
  return table.concat(ns.calcPriceLines(res, { cutPct = g.cutPct, hours = g.hours }), "\n")
end

local function setBreakBars(on)
  local db = getDB()
  if db then db.calcBreakBars = on and true or false end
end

local function keySizeName()
  local db = getDB()
  if db and db.calcKeySize == "Normal" then
    return "Normal"
  end
  return "Small"
end

local function paintKeysSize()
  local size = keySizeName()
  local function paint(btn, on)
    if not btn or not btn.fpnBg then return end
    if on then
      fillColor(btn.fpnBg, 0.32, 0.26, 0.08, 1)
    else
      fillColor(btn.fpnBg, 0.14, 0.14, 0.18, 1)
    end
  end
  paint(C.keysSmall, size == "Small")
  paint(C.keysNormal, size == "Normal")
end

local function setKeySize(name)
  local db = getDB()
  if db then
    if name == "Normal" then
      db.calcKeySize = "Normal"
    else
      db.calcKeySize = "Small"
    end
  end
  paintKeysSize()
  if C.pack then C.pack() end
end

local function inputText()
  if C.input and C.input.GetText then
    return safe(C.input:GetText()) or ""
  end
  return C.text or ""
end
C.inputText = inputText

local function setInputText(text, cursor)
  C.text = text or ""
  if C.input and C.input.SetText then
    C.input:SetText(C.text)
  end
  if cursor and C.input and C.input.SetCursorPosition then
    pcall(C.input.SetCursorPosition, C.input, cursor)
  end
end

local function paintToggle()
  local btn = C.S and C.S.calcToggle
  if not btn then return end
  if btn.fpnBg then
    if C.open then
      fillColor(btn.fpnBg, 0.28, 0.32, 0.16, 1)
    else
      fillColor(btn.fpnBg, 0.18, 0.22, 0.3, 1)
    end
  end
end

local function lastResult()
  if not ns.evaluateCalc then
    return { kind = "empty", display = "", insertText = "" }
  end
  return ns.evaluateCalc(inputText(), { breakBars = breakBarsOn() })
end

local function formatBreakdown(result)
  if not result or result.kind ~= "items" or type(result.lines) ~= "table" then
    return ""
  end
  local parts = {}
  for i = 1, #result.lines do
    local r = result.lines[i]
    local name = (ns.calcItemName and ns.calcItemName(r.id, r.name)) or r.name or ("item " .. tostring(r.id))
    local qty = r.qty
    if type(qty) == "number" and qty == math.floor(qty) then qty = math.floor(qty) end
    parts[#parts + 1] = tostring(qty) .. " x [" .. name .. "]"
  end
  return table.concat(parts, "\n")
end

local function questText(result)
  if not result or type(result.quests) ~= "table" then return nil end
  local lines = {}
  for i = 1, #result.quests do
    local q = result.quests[i]
    local parts, unsure = {}, false
    for j = 1, #(q.items or {}) do
      local it = q.items[j]
      parts[#parts + 1] = tostring(it.qty) .. " " .. tostring(it.name or "?")
      if it.src == "count unknown" then unsure = true end
    end
    lines[#lines + 1] = "Quest " .. tostring(q.title or "?") .. ": " .. table.concat(parts, ", ")
      .. (unsure and " (a count is assumed 1; open the quest in your log)" or "")
  end
  return table.concat(lines, "\n")
end

local function flagText(result)
  local qt = questText(result)
  if not result or type(result.unknown) ~= "table" or #result.unknown == 0 then
    return qt or ""
  end
  local parts = {}
  if qt then parts[1] = qt end
  local seen = {}
  for i = 1, #result.unknown do
    local u = result.unknown[i]
    local flag = u.flag or ns.CALC_UNKNOWN_FLAG
    if not seen[flag] then
      seen[flag] = true
      parts[#parts + 1] = flag
    end
  end
  return table.concat(parts, "\n")
end

local function historyText()
  if #C.history == 0 then return "" end
  local parts = { "History" }
  for i = 1, #C.history do
    local h = C.history[i]
    parts[#parts + 1] = (h.expr or "") .. "  =  " .. (h.display or "")
  end
  return table.concat(parts, "\n")
end

local function setFS(fs, text)
  if fs and fs.SetText then fs:SetText(text or "") end
end

local function refreshResult()
  local result = lastResult()
  C.result = result
  local display, plain
  if result.kind == "empty" then
    display, plain = "", ""
  elseif result.kind == "error" then
    display, plain = result.display or result.message or "I could not read that expression.", ""
  elseif result.kind == "money" then
    display = result.display or ""
    if result.plain then
      plain = result.plain .. " copper"
    else
      plain = ""
    end
  else
    display, plain = result.display or "", ""
  end
  setFS(C.resultFS, display)
  setFS(C.plainFS, plain)
  -- Gold mode prints the quest and recipe flags inside its own lines.
  setFS(C.flagFS, (goldOn() and result.kind == "items") and "" or flagText(result))
  if goldOn() and result.kind == "items" then
    setFS(C.breakFS, goldText())
  else
    setFS(C.breakFS, formatBreakdown(result))
  end
  setFS(C.histFS, historyText())
  if C.toggleBox then
    if C.toggleBox.SetChecked then
      pcall(C.toggleBox.SetChecked, C.toggleBox, breakBarsOn())
    end
    if C.toggleMark and C.toggleMark.SetText then
      C.toggleMark:SetText(breakBarsOn() and "X" or "")
    end
  end
  if C.goldMark and C.goldMark.SetText then
    C.goldMark:SetText(goldOn() and "X" or "")
  end
  paintKeysSize()
  if C.pack then C.pack() end
end

function ns.Calc_OnItemNames()
  -- Re-evaluate so shopping-list display and Insert text pick up names.
  if C.panel and refreshResult then refreshResult() end
end

local function pushHistory(expr, display)
  expr = tostring(expr or "")
  display = tostring(display or "")
  if expr == "" or display == "" then return end
  if C.history[1] and C.history[1].expr == expr and C.history[1].display == display then
    return
  end
  table.insert(C.history, 1, { expr = expr, display = display })
  while #C.history > MAX_HISTORY do
    C.history[#C.history] = nil
  end
end

local function evaluateAndRemember()
  refreshResult()
  local r = C.result
  if r and (r.kind == "items" or r.kind == "money" or r.kind == "number") then
    pushHistory(inputText(), r.display or "")
    setFS(C.histFS, historyText())
    if C.pack then C.pack() end
  end
end

local function appendAtCursor(chunk)
  if type(chunk) ~= "string" or chunk == "" then return end
  local text = inputText()
  local cursor = #text
  if C.input and C.input.GetCursorPosition then
    local ok, v = pcall(C.input.GetCursorPosition, C.input)
    if ok and tonumber(v) then cursor = tonumber(v) end
  end
  local newText, newCursor
  if ns.insertAtCursor then
    newText, newCursor = ns.insertAtCursor(text, cursor, chunk)
  else
    newText = text:sub(1, cursor) .. chunk .. text:sub(cursor + 1)
    newCursor = cursor + #chunk
  end
  setInputText(newText, newCursor)
  refreshResult()
end

function ns.Calc_Refresh()
  if C.panel then refreshResult() end
end

function ns.Calc_EditHasFocus()
  local e = C.input
  if not e then return false end
  if e.IsShown and not e:IsShown() then return false end
  if C.panel and C.panel.IsShown and not C.panel:IsShown() then return false end
  if C.S and C.S.win and C.S.win.IsShown and not C.S.win:IsShown() then return false end
  if e.HasFocus and e:HasFocus() then return true end
  return false
end

function ns.Calc_ClearFocus()
  if C.input and C.input.ClearFocus then C.input:ClearFocus() end
end

function ns.Calc_IsOpen()
  return C.open == true
end

function ns.Calc_InsertLink(link)
  if type(link) ~= "string" or link == "" then return false end
  if not C.input then return false end
  appendAtCursor(link)
  return true
end

local function insertIntoNote()
  refreshResult()
  local r = C.result
  local text = r and r.insertText
  if type(text) ~= "string" or text == "" then return end
  local ins = hooks().insertNote
  local okIns
  if ins then
    okIns = ins(text)
  elseif ns.Note_InsertAtCursor then
    okIns = ns.Note_InsertAtCursor(text)
  end
  -- 0.17.0: Note_InsertAtCursor refuses (returns false) instead of cutting text
  -- when the note would go over 20000 letters.
  if okIns == false then
    say("Note is full")
  end
end

local function copyResult()
  refreshResult()
  local r = C.result
  local text = r and r.insertText
  if type(text) ~= "string" or text == "" then return end
  local copyFn = _G.CopyToClipboard
  if type(copyFn) ~= "function" then
    say("Copy is not available on this client.")
    return
  end
  -- Restricted: only from this button's OnClick, and only through pcall.
  local ok = pcall(copyFn, text)
  if not ok then
    say("Could not copy the result.")
  end
end

local function makeButton(parent, name, label, width, onClick)
  local b = CreateFrame("Button", name, parent)
  b:SetWidth(width or 52)
  b:SetHeight(BTN_H)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  fillColor(bg, 0.22, 0.2, 0.12, 1)
  b.fpnBg = bg
  local fs = b:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontNormalSmall")
  fs:SetPoint("CENTER")
  fs:SetText(label)
  b.fpnLabel = fs
  b:SetScript("OnClick", onClick)
  return b
end

local function applyRect(frame, r, shrinkBottom)
  if not frame or not r or not C.S or not C.S.win then return end
  shrinkBottom = tonumber(shrinkBottom) or 0
  local y2 = r.y + r.h - shrinkBottom
  if y2 < r.y + 20 then y2 = r.y + 20 end
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", C.S.win, "TOPLEFT", r.x, -r.y)
  frame:SetPoint("BOTTOMRIGHT", C.S.win, "TOPLEFT", r.x + r.w, -y2)
end

local function notesTabVisible()
  return not ns.Views_NotesCovered() -- 0.3.47: one list (Logic.lua); Profs and Settings were missing
end

function ns.Calc_Layout()
  if not C.panel or not C.S or not C.S.win then return end
  paintToggle()
  if not C.open or not notesTabVisible() then
    C.panel:Hide()
    return
  end
  local win = C.S.win
  local winW = tonumber(safe(win:GetWidth())) or (ns.WINDOW_DEFAULT_W or 720)
  local winH = tonumber(safe(win:GetHeight())) or (ns.WINDOW_DEFAULT_H or 440)
  local goldRow = (ns.Gold_RowShown and ns.Gold_RowShown()) or false
  local st = {
    tabRows = C.S.tabRows or 1,
    killOn = true,
    miniOn = true,
    goldOn = (ns.Gold_IsOn and ns.Gold_IsOn()) or false,
    goldHasLast = (ns.Gold_HasLast and ns.Gold_HasLast()) or false,
    goldRow = goldRow,
    calcOpen = true,
    mapVisible = (ns.Map_IsVisible and ns.Map_IsVisible()) or false,
    pricesOff = (ns.Prices_On and not ns.Prices_On()) or false, -- 0.8.0
    matRows = ns.MatTrack_Rows and ns.MatTrack_Rows() or 1,
    mapName = "Zone",
    mapArtW = ns.LAYOUT_MAP_ART_W or 1024,
    mapArtH = ns.LAYOUT_MAP_ART_H or 768,
  }
  if not ns.Layout_NotesPlan then
    C.panel:Hide()
    return
  end
  local plan = ns.Layout_NotesPlan(winW, winH, st)
  local calc = plan.calc
  if not calc then
    C.panel:Hide()
    return
  end
  local linkedH = tonumber(C.S.linkedH) or 0
  local dockShrink = (plan.calcMode == "dock") and linkedH or 0
  -- Docked: shrink the note (and hide the cost column when the map is off).
  if plan.calcMode == "dock" then
    local notes, cost
    for i = 1, #(plan.rects or {}) do
      local r = plan.rects[i]
      if r.name == "notesScroll" then notes = r end
      if r.name == "costScroll" then cost = r end
    end
    if notes and C.S.scroll then
      -- Keep the live Kill_Layout top: 0.3.15 applied the plan's notes.y
      -- and sliced the first line of the note under the gold session row.
      local liveTop = 28 + ((C.S.tabRows or 1) * (ns.LAYOUT_TAB_ROW_H or 22)) + 4 + (tonumber(C.S.killBarH) or 0)
      if not ns.Views_NotesCovered() then
        liveTop = liveTop + (ns.MatTrack_RowH and ns.MatTrack_RowH() or 22)
      end
      if liveTop > (notes.y or 0) then
        local extra = liveTop - notes.y
        notes = { x = notes.x, y = liveTop, w = notes.w, h = (notes.h or 0) - extra, role = notes.role, name = notes.name }
        if notes.h < 40 then notes.h = 40 end
      end
      applyRect(C.S.scroll, notes, dockShrink)
    end
    if C.S.costScroll then
      if cost then
        applyRect(C.S.costScroll, cost, 0)
        C.S.costScroll:Show()
      else
        C.S.costScroll:Hide()
      end
    end
    if ns.ApplyNotesScrollBar then ns.ApplyNotesScrollBar() end
  end
  applyRect(C.panel, calc, dockShrink)
  local base = 1
  if C.S.scroll and C.S.scroll.GetFrameLevel then
    base = C.S.scroll:GetFrameLevel() or 1
  end
  -- Stay above the zone map as well: a docked calc sits beside it, and an
  -- overlay must paint over the note.
  if C.S.mapPanel and C.S.mapPanel.GetFrameLevel then
    local ml = C.S.mapPanel:GetFrameLevel() or 1
    if ml > base then base = ml end
  end
  if plan.calcMode == "overlay" then
    C.panel:SetFrameLevel(base + 6)
  else
    C.panel:SetFrameLevel(base + 6)
  end
  C.panel:Show()
  if C.pack then C.pack() end
  refreshResult()
end

function ns.Calc_SetOpen(open)
  C.open = open and true or false
  if not C.open then
    ns.Calc_ClearFocus()
  end
  -- Opening must not steal keyboard focus (lesson 19).
  paintToggle()
  if hooks().layout then
    hooks().layout()
  elseif ns.Calc_Layout then
    ns.Calc_Layout()
  end
end

function ns.Calc_Toggle()
  ns.Calc_SetOpen(not C.open)
end

function ns.Calc_Build(win, S, hookTable)
  C.S = S
  C.hooks = hookTable or {}
  if not win then return end

  local panel = CreateFrame("Frame", "ForeverPriceNotesCalc", win)
  panel:SetWidth(ns.LAYOUT_CALC_W or 360)
  panel:SetHeight(200)
  panel:Hide()
  panel:EnableMouse(true)
  local pbg = panel:CreateTexture(nil, "BACKGROUND")
  pbg:SetAllPoints(panel)
  fillColor(pbg, 0.07, 0.07, 0.05, 0.98)
  local pbd = panel:CreateTexture(nil, "BORDER")
  pbd:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
  pbd:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
  pbd:SetHeight(1)
  fillColor(pbd, 0.75, 0.65, 0.2, 1)
  C.panel = panel
  if S then S.calcPanel = panel end

  local hdr = panel:CreateTexture(nil, "ARTWORK")
  hdr:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
  hdr:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
  hdr:SetHeight(HEADER_H)
  fillColor(hdr, 0.12, 0.11, 0.06, 1)
  local title = panel:CreateFontString(nil, "OVERLAY")
  fontObject(title, "GameFontNormalSmall")
  title:SetPoint("LEFT", panel, "TOPLEFT", 6, -HEADER_H / 2)
  title:SetText("Calculator")

  local close = makeButton(panel, "ForeverPriceNotesCalcClose", "X", 16, function()
    ns.Calc_SetOpen(false)
  end)
  close:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -2, -1)
  close:SetHeight(14)

  local input = CreateFrame("EditBox", "ForeverPriceNotesCalcEdit", panel)
  input:SetAutoFocus(false)
  input:SetHeight(INPUT_H)
  input:SetWidth(200)
  fontObject(input, "ChatFontNormal")
  if not input.GetFontObject then
    fontObject(input, "GameFontHighlight")
  end
  if input.SetMaxLetters then input:SetMaxLetters(2000) end
  if input.SetTextInsets then input:SetTextInsets(4, 4, 2, 2) end
  if input.SetTextColor then pcall(input.SetTextColor, input, 1, 1, 1) end
  if input.SetAltArrowKeyMode then pcall(input.SetAltArrowKeyMode, input, false) end
  if input.SetMultiLine then input:SetMultiLine(false) end
  if input.SetHyperlinksEnabled then pcall(input.SetHyperlinksEnabled, input, true) end
  -- 0.20.1 audit: same hover filter as the note box. A trade: link must not
  -- open the profession window on hover.
  input:SetScript("OnHyperlinkEnter", function(self, link)
    link = safe(link)
    if type(link) ~= "string" or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_CURSOR")
    if ns.hyperlinkIsTrade and ns.hyperlinkIsTrade(link) then
      if GameTooltip.SetText then GameTooltip:SetText("Profession link") end
      if GameTooltip.AddLine then GameTooltip:AddLine("Click to open", 0.9, 0.9, 0.9, true) end
      GameTooltip:Show()
      return
    end
    if ns.hyperlinkTooltipSafe and ns.hyperlinkTooltipSafe(link) and GameTooltip.SetHyperlink then
      if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then
        GameTooltip:Show()
        return
      end
    end
    GameTooltip:Hide()
  end)
  input:SetScript("OnHyperlinkLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  local ibg = input:CreateTexture(nil, "BACKGROUND")
  ibg:SetAllPoints(input)
  fillColor(ibg, 0.05, 0.05, 0.06, 1)
  input:SetScript("OnTextChanged", function(self)
    C.text = safe(self:GetText()) or ""
    refreshResult()
  end)
  input:SetScript("OnEscapePressed", function(self)
    -- Escape only clears focus; the calculator and the notes window stay open.
    if self.ClearFocus then self:ClearFocus() end
  end)
  input:SetScript("OnEnterPressed", function()
    evaluateAndRemember()
  end)
  input:SetScript("OnMouseDown", function(self)
    -- Remember the note cursor before this box takes focus (0.3.16).
    if hooks().rememberNoteCursor then hooks().rememberNoteCursor("calc-focus") end
    -- Lesson 19: focus only from a click in this box.
    if self.SetFocus and not (self.HasFocus and self:HasFocus()) then
      self:SetFocus()
    end
  end)
  input:SetScript("OnMouseUp", function(self)
    if self.SetFocus and not (self.HasFocus and self:HasFocus()) then
      self:SetFocus()
    end
  end)
  C.input = input
  if S then S.calcEdit = input end

  local hint = panel:CreateFontString(nil, "OVERLAY")
  fontObject(hint, "GameFontDisableSmall")
  hint:SetJustifyH("LEFT")
  if hint.SetWordWrap then hint:SetWordWrap(true) end -- 0.3.48: wraps inside the calculator
  hint:SetText("Shift-click an item while this box is focused to insert its link (not into the note).")
  C.hintFS = hint

  local resultFS = panel:CreateFontString(nil, "OVERLAY")
  fontObject(resultFS, "GameFontNormal")
  resultFS:SetJustifyH("LEFT")
  resultFS:SetJustifyV("TOP")
  if resultFS.SetWordWrap then resultFS:SetWordWrap(true) end
  if resultFS.SetNonSpaceWrap then pcall(resultFS.SetNonSpaceWrap, resultFS, true) end
  C.resultFS = resultFS

  local plainFS = panel:CreateFontString(nil, "OVERLAY")
  fontObject(plainFS, "GameFontDisableSmall")
  plainFS:SetJustifyH("LEFT")
  C.plainFS = plainFS

  local flagFS = panel:CreateFontString(nil, "OVERLAY")
  fontObject(flagFS, "GameFontDisableSmall")
  flagFS:SetJustifyH("LEFT")
  flagFS:SetJustifyV("TOP")
  if flagFS.SetWordWrap then flagFS:SetWordWrap(true) end
  C.flagFS = flagFS

  local insertBtn = makeButton(panel, "ForeverPriceNotesCalcInsert", "Insert into note", 110, function()
    -- Insert runs from OnMouseUp so returning focus is a click-handler SetFocus (lesson 19).
  end)
  insertBtn:SetScript("OnMouseUp", function()
    insertIntoNote()
    local edit = C.S and C.S.edit
    if edit and edit.SetFocus then
      edit:SetFocus()
    end
  end)
  if insertBtn.fpnBg then fillColor(insertBtn.fpnBg, 0.16, 0.42, 0.2, 1) end
  C.insertBtn = insertBtn

  local copyBtn = makeButton(panel, "ForeverPriceNotesCalcCopy", "Copy", 52, function()
    copyResult()
  end)
  C.copyBtn = copyBtn

  -- Break-bars control: a button acting as a checkbox so we do not depend on CheckButton templates.
  local toggle = makeButton(panel, "ForeverPriceNotesCalcBreak", "", 14, function()
    setBreakBars(not breakBarsOn())
    refreshResult()
  end)
  toggle:SetHeight(14)
  local mark = toggle:CreateFontString(nil, "OVERLAY")
  fontObject(mark, "GameFontNormalSmall")
  mark:SetPoint("CENTER")
  mark:SetText("")
  C.toggleBox = toggle
  C.toggleMark = mark
  local toggleLab = panel:CreateFontString(nil, "OVERLAY")
  fontObject(toggleLab, "GameFontNormalSmall")
  toggleLab:SetText("Break bars into ore")
  C.toggleLab = toggleLab

  local goldBox = makeButton(panel, "ForeverPriceNotesCalcGold", "", 14, function()
    setGold(not goldOn())
    refreshResult()
  end)
  goldBox:SetHeight(14)
  local goldMark = goldBox:CreateFontString(nil, "OVERLAY")
  fontObject(goldMark, "GameFontNormalSmall")
  goldMark:SetPoint("CENTER")
  goldMark:SetText("")
  C.goldBox = goldBox
  C.goldMark = goldMark
  local goldLab = panel:CreateFontString(nil, "OVERLAY")
  fontObject(goldLab, "GameFontNormalSmall")
  goldLab:SetText("Gold prices (AH 111)")
  C.goldLab = goldLab

  -- 0.20.0: opens the existing Quest options window (same path as /pnotes questopts).
  -- Never takes keyboard focus (lesson 19).
  local goldOpts = makeButton(panel, "ForeverPriceNotesCalcGoldOpts", "Gold options", 84, function()
    if ns.QWUI_ToggleOptions then
      ns.QWUI_ToggleOptions()
    elseif ns.QWUI_Slash then
      ns.QWUI_Slash("questopts", "")
    end
  end)
  goldOpts:SetHeight(14)
  C.goldOptsBtn = goldOpts

  local keysLab = panel:CreateFontString(nil, "OVERLAY")
  fontObject(keysLab, "GameFontDisableSmall")
  keysLab:SetText("Keys:")
  C.keysLab = keysLab
  local keysSmall = makeButton(panel, "ForeverPriceNotesCalcKeysSmall", "Small", 44, function()
    setKeySize("Small")
  end)
  keysSmall:SetHeight(14)
  C.keysSmall = keysSmall
  local keysNormal = makeButton(panel, "ForeverPriceNotesCalcKeysNormal", "Normal", 44, function()
    setKeySize("Normal")
  end)
  keysNormal:SetHeight(14)
  C.keysNormal = keysNormal

  local breakScroll = CreateFrame("ScrollFrame", "ForeverPriceNotesCalcBreakScroll", panel)
  local breakChild = CreateFrame("Frame", nil, breakScroll)
  breakScroll:SetScrollChild(breakChild)
  breakScroll:EnableMouseWheel(true)
  breakScroll:SetScript("OnMouseWheel", function(self, delta)
    local cur = self.GetVerticalScroll and (tonumber(safe(self:GetVerticalScroll())) or 0) or 0
    cur = cur - (tonumber(safe(delta)) or 0) * 20
    if cur < 0 then cur = 0 end
    local maxV = 0
    if self.GetVerticalScrollRange then
      maxV = tonumber(safe(self:GetVerticalScrollRange())) or 0
    end
    if cur > maxV then cur = maxV end
    if self.SetVerticalScroll then self:SetVerticalScroll(cur) end
  end)
  local breakFS = breakChild:CreateFontString(nil, "OVERLAY")
  fontObject(breakFS, "GameFontHighlightSmall")
  breakFS:SetJustifyH("LEFT")
  breakFS:SetJustifyV("TOP")
  if breakFS.SetWordWrap then breakFS:SetWordWrap(true) end
  breakFS:SetPoint("TOPLEFT", breakChild, "TOPLEFT", 0, 0)
  C.breakScroll = breakScroll
  C.breakChild = breakChild
  C.breakFS = breakFS

  local histFS = panel:CreateFontString(nil, "OVERLAY")
  fontObject(histFS, "GameFontDisableSmall")
  histFS:SetJustifyH("LEFT")
  histFS:SetJustifyV("TOP")
  if histFS.SetWordWrap then histFS:SetWordWrap(true) end
  C.histFS = histFS

  local keysFrame = CreateFrame("Frame", "ForeverPriceNotesCalcKeys", panel)
  C.keysFrame = keysFrame
  local keyRows = {
    { "7", "8", "9", "g", "(" },
    { "4", "5", "6", "s", ")" },
    { "1", "2", "3", "c", "+" },
    { "0", ".", "<", "*", "-" },
    { "C", "=", "", "/", "" },
  }
  local keyBtns = {}
  local function onKey(lab)
    -- Keypad clicks must not call SetFocus (lesson 19).
    if lab == "C" then
      setInputText("", 0)
      refreshResult()
      return
    end
    if lab == "=" then
      evaluateAndRemember()
      return
    end
    if lab == "<" then
      local text = inputText()
      local cursor = #text
      if C.input and C.input.GetCursorPosition then
        local ok, v = pcall(C.input.GetCursorPosition, C.input)
        if ok and tonumber(v) then cursor = tonumber(v) end
      end
      if cursor > 0 then
        local newText = text:sub(1, cursor - 1) .. text:sub(cursor + 1)
        setInputText(newText, cursor - 1)
        refreshResult()
      end
      return
    end
    appendAtCursor(lab)
  end
  for r = 1, #keyRows do
    keyBtns[r] = {}
    for c = 1, #keyRows[r] do
      local lab = keyRows[r][c]
      if lab ~= "" then
        local b = makeButton(keysFrame, nil, lab, 24, function() onKey(lab) end)
        if lab == "=" or lab == "C" then
          if b.fpnBg then fillColor(b.fpnBg, 0.28, 0.24, 0.10, 1) end
        elseif lab == "g" or lab == "s" or lab == "c" then
          if b.fpnBg then fillColor(b.fpnBg, 0.22, 0.18, 0.08, 1) end
        end
        if lab == "=" then b:SetWidth(52) end
        keyBtns[r][c] = b
      end
    end
  end
  C.keyBtns = keyBtns

  local function pack()
    if not C.panel or not C.panel.GetWidth then return end
    local w = tonumber(safe(C.panel:GetWidth())) or 360
    local h = tonumber(safe(C.panel:GetHeight())) or 200
    if w < 80 then w = 80 end
    local pad = ns.LAYOUT_CALC_PAD or PAD or 12
    local innerX = pad
    local innerW = w - pad * 2
    if innerW < 40 then innerW = 40 end
    local yy = HEADER_H + 2

    input:ClearAllPoints()
    input:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX, -yy)
    input:SetWidth(innerW)
    input:SetHeight(INPUT_H)
    yy = yy + INPUT_H + 2

    hint:ClearAllPoints()
    hint:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX, -yy)
    hint:SetWidth(innerW)
    local hintH = 22
    if hint.GetStringHeight then
      local sh = tonumber(safe(hint:GetStringHeight()))
      if sh and sh > 8 then hintH = sh + 2 end
    end
    hint:SetHeight(hintH)
    yy = yy + hintH + 2

    resultFS:ClearAllPoints()
    resultFS:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX, -yy)
    resultFS:SetWidth(innerW)
    local resH = 16
    if resultFS.GetStringHeight then
      local sh = tonumber(safe(resultFS:GetStringHeight()))
      if sh and sh > 10 then resH = sh + 2 end
    end
    resultFS:SetHeight(resH)
    yy = yy + resH
    plainFS:ClearAllPoints()
    plainFS:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX, -yy)
    plainFS:SetWidth(innerW)
    local plainH = 0
    local ptxt = C.plainFS and C.plainFS.GetText and C.plainFS:GetText()
    if type(ptxt) == "string" and ptxt ~= "" then
      plainH = 12
    end
    plainFS:SetHeight(plainH > 0 and plainH or 1)
    yy = yy + (plainH > 0 and (plainH + 1) or 0)

    flagFS:ClearAllPoints()
    flagFS:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX, -yy)
    flagFS:SetWidth(innerW)
    local flagH = 0
    local ftxt = flagFS.GetText and flagFS:GetText()
    if type(ftxt) == "string" and ftxt ~= "" then
      flagH = 14
      if flagFS.GetStringHeight then
        local sh = tonumber(safe(flagFS:GetStringHeight()))
        if sh and sh > 8 then flagH = sh + 2 end
      end
    end
    flagFS:SetHeight(flagH > 0 and flagH or 1)
    yy = yy + (flagH > 0 and (flagH + 2) or 0)

    insertBtn:ClearAllPoints()
    insertBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX, -yy)
    local btnW = (innerW < 200) and 88 or 110
    insertBtn:SetWidth(btnW)
    copyBtn:ClearAllPoints()
    copyBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX + btnW + 4, -yy)
    local sameRow = innerW >= 300
    if sameRow then
      toggle:ClearAllPoints()
      toggle:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX + btnW + 4 + 52 + 8, -yy)
      toggleLab:ClearAllPoints()
      toggleLab:SetPoint("LEFT", toggle, "RIGHT", 4, 0)
      yy = yy + BTN_H + 4
    else
      yy = yy + BTN_H + 4
      toggle:ClearAllPoints()
      toggle:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX, -yy)
      toggleLab:ClearAllPoints()
      toggleLab:SetPoint("LEFT", toggle, "RIGHT", 4, 0)
      yy = yy + 14 + 4
    end
    goldBox:ClearAllPoints()
    goldBox:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX, -yy)
    goldLab:ClearAllPoints()
    goldLab:SetPoint("LEFT", goldBox, "RIGHT", 4, 0)
    local goldOpts = C.goldOptsBtn
    local optsW, optsH = 84, 14
    if goldOpts then
      goldOpts:SetWidth(optsW)
      goldOpts:SetHeight(optsH)
      goldOpts:ClearAllPoints()
      -- Keep the button on the gold row when it fits; otherwise the next row.
      -- Either way it stays inside the panel padding and off the other controls.
      local goldUsed = 14 + 4 + 118
      if innerW >= goldUsed + 8 + optsW then
        goldOpts:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -pad, -yy)
        yy = yy + 14 + 4
      else
        yy = yy + 14 + 4
        goldOpts:SetPoint("TOPLEFT", panel, "TOPLEFT", innerX, -yy)
        yy = yy + optsH + 4
      end
    else
      yy = yy + 14 + 4
    end

    local histH = 0
    if #C.history > 0 then
      histH = 36
    end
    if not ns.Layout_CalcKeypad then return end
    local k = ns.Layout_CalcKeypad(w, h, keySizeName(), { yy = yy, histH = histH })
    if #C.history > 0 then
      histH = k.twoCol and math.min(48, 12 + 10 * #C.history) or 36
      k = ns.Layout_CalcKeypad(w, h, keySizeName(), { yy = yy, histH = histH })
    end
    local leftW, keyW, keysH, brH = k.leftW, k.keyW, k.keysH, k.brH
    local twoCol = k.twoCol
    local kw, kh, gap = k.kw, k.kh, k.gap
    local cols, rows = k.cols, k.rows

    breakScroll:ClearAllPoints()
    breakScroll:SetPoint("TOPLEFT", panel, "TOPLEFT", k.leftX, -k.brY)
    breakScroll:SetWidth(leftW)
    breakScroll:SetHeight(brH)
    breakChild:SetWidth(leftW)
    if breakFS.SetWidth then breakFS:SetWidth(leftW) end
    -- 0.20.1 audit: child height used to stay at the view height, so a long
    -- breakdown was clipped. Measure after the wrap width is set.
    local textH = 20
    if breakFS.GetStringHeight then
      textH = tonumber(safe(breakFS:GetStringHeight())) or 0
    end
    local body = breakFS.GetText and safe(breakFS:GetText()) or ""
    local lines = 1
    if type(body) == "string" and body ~= "" then
      for _ in body:gmatch("\n") do lines = lines + 1 end
    end
    local floorH = lines * 12
    if floorH > textH then textH = floorH end
    local childH = math.max(brH, math.ceil(textH) + 4)
    breakChild:SetHeight(childH)
    if breakScroll.UpdateScrollChildRect then
      pcall(breakScroll.UpdateScrollChildRect, breakScroll)
    end
    if breakScroll.GetVerticalScroll and breakScroll.SetVerticalScroll then
      local cur = tonumber(safe(breakScroll:GetVerticalScroll())) or 0
      local range = childH - brH
      if range < 0 then range = 0 end
      if cur > range then breakScroll:SetVerticalScroll(range) end
    end

    histFS:ClearAllPoints()
    histFS:SetPoint("TOPLEFT", panel, "TOPLEFT", k.leftX, -(k.brY + brH + 2))
    histFS:SetWidth(twoCol and leftW or k.innerW)
    histFS:SetHeight(histH > 0 and histH or 1)

    keysFrame:ClearAllPoints()
    keysFrame:SetPoint("TOPLEFT", panel, "TOPLEFT", k.keysX, -k.keysY)
    keysFrame:SetWidth(keyW)
    keysFrame:SetHeight(keysH)

    if C.keysLab then
      C.keysLab:ClearAllPoints()
      C.keysLab:SetPoint("LEFT", panel, "TOPLEFT", k.settingX, -(k.settingY + 7))
    end
    local chipX = k.settingX + 28 + 6
    if C.keysSmall then
      C.keysSmall:ClearAllPoints()
      C.keysSmall:SetPoint("TOPLEFT", panel, "TOPLEFT", chipX, -k.settingY)
    end
    if C.keysNormal then
      C.keysNormal:ClearAllPoints()
      C.keysNormal:SetPoint("TOPLEFT", panel, "TOPLEFT", chipX + 44 + 4, -k.settingY)
    end
    paintKeysSize()

    for r = 1, rows do
      for c = 1, cols do
        local b = keyBtns[r] and keyBtns[r][c]
        if b then
          local ww = kw
          if keyRows[r][c] == "=" then ww = k.eqW end
          b:ClearAllPoints()
          b:SetPoint("TOPLEFT", keysFrame, "TOPLEFT", (c - 1) * (kw + gap), -((r - 1) * (kh + gap)))
          b:SetWidth(ww)
          b:SetHeight(kh)
        end
      end
    end
  end
  C.pack = pack
  panel:SetScript("OnSizeChanged", function()
    pack()
  end)
  pack()
  paintToggle()
end
