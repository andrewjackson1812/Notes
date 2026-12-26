-- ForeverPriceNotes 0.3.31: right-click menu (Select All, Undo, Redo, and a
-- shortcut hint) and addon-side undo, attached to notes EditBoxes.
-- Never calls CopyToClipboard (HasRestrictions) or a clipboard-read API
-- (none exists). Never sets OnKeyDown/OnKeyUp/OnArrowPressed or
-- SetPropagateKeyboardInput (lessons 1 and 12). Cmd/Ctrl+Z is detected
-- from OnUpdate while the box has focus.
local _, ns = ...

local MENU_NAME = "ForeverPriceNotesEditMenu"
local histories = setmetatable({}, { __mode = "k" })
local applying = setmetatable({}, { __mode = "k" })
local zHeld = setmetatable({}, { __mode = "k" })
local menu
local menuOwner

local function secret(v)
  return issecretvalue and issecretvalue(v) and true or false
end

local function plain(v)
  if v == nil or secret(v) then return nil end
  return v
end

local function hist(box)
  if type(box) ~= "table" then return nil end
  local h = histories[box]
  if not h then
    h = ns.NotesEdit_NewHistory()
    histories[box] = h
  end
  return h
end

local function boxText(box)
  if not box or not box.GetText then return nil end
  local ok, t = pcall(box.GetText, box)
  if not ok then return nil end
  t = plain(t)
  if type(t) ~= "string" then return nil end
  return t
end

local function boxCursor(box)
  if not box or not box.GetCursorPosition then return 0 end
  local ok, c = pcall(box.GetCursorPosition, box)
  if not ok then return 0 end
  c = plain(c)
  return tonumber(c) or 0
end

local function nowSec()
  if not GetTime then return nil end
  local ok, t = pcall(GetTime)
  if not ok then return nil end
  t = plain(t)
  return tonumber(t)
end

local function modifierDown(fn)
  if type(fn) ~= "function" then return false end
  local ok, v = pcall(fn)
  if not ok or secret(v) then return false end
  return v == true
end

local function keyDown(name)
  if type(IsKeyDown) ~= "function" then return false end
  local ok, v = pcall(IsKeyDown, name)
  if not ok or secret(v) then return false end
  return v == true
end

function ns.NotesEdit_ResetBox(box, text, cursor)
  if not box then return end
  ns.NotesEdit_Reset(hist(box), text or boxText(box) or "", cursor or boxCursor(box))
  zHeld[box] = false
end

function ns.NotesEdit_OnTextChanged(box, isUser)
  if not box or applying[box] then return end
  local text = boxText(box)
  if type(text) ~= "string" then return end
  -- Discrete non-user writes that actually change the text (Calc mats)
  -- still get a history step; the caller should skip pad/keep-line writes.
  ns.NotesEdit_Record(hist(box), text, boxCursor(box), nowSec(), { coalesce = isUser == true })
end

local function applyState(box, text, cursor)
  if not box or type(text) ~= "string" then return end
  applying[box] = true
  if box.SetText then pcall(box.SetText, box, text) end
  if box.SetCursorPosition then pcall(box.SetCursorPosition, box, tonumber(cursor) or 0) end
  applying[box] = false
end

-- 0.3.34: an addon write that belongs to the user's last step (restoring a
-- pasted link). Not recorded as a new step; the current step is amended.
function ns.NotesEdit_ApplyAmend(box, text, cursor)
  if not box or type(text) ~= "string" then return false end
  applyState(box, text, cursor)
  ns.NotesEdit_Amend(hist(box), text, cursor)
  return true
end

function ns.NotesEdit_DoUndo(box)
  local text, cursor = ns.NotesEdit_Undo(hist(box))
  if text == nil then return false end
  applyState(box, text, cursor)
  return true
end

function ns.NotesEdit_DoRedo(box)
  local text, cursor = ns.NotesEdit_Redo(hist(box))
  if text == nil then return false end
  applyState(box, text, cursor)
  return true
end

function ns.NotesEdit_DoSelectAll(box)
  if not box or not box.HighlightText then return false end
  local ok = pcall(box.HighlightText, box, 0, -1)
  -- 0.3.35: Select All in the notes box is a selection Share can send.
  if ok and ns.Share_NoteSelection and box.GetName and box:GetName() == "ForeverPriceNotesEdit" then
    local t = box.GetText and box:GetText()
    if type(t) == "string" then ns.Share_NoteSelection(t, 0, #t) end
  end
  if ok and ns.Notes_SetSelection and box.GetName and box:GetName() == "ForeverPriceNotesEdit" then
    local t = box.GetText and box:GetText()
    if type(t) == "string" then ns.Notes_SetSelection(0, #t) end
  end
  return ok and true or false
end

-- Call from the notes ticker (or a keep-box OnUpdate) only while focused.
function ns.NotesEdit_Poll(box)
  if not box then return end
  if box.HasFocus and not box:HasFocus() then
    zHeld[box] = false
    return
  end
  local zDown = keyDown("Z") or keyDown("z")
  local action = ns.NotesEdit_Chord({
    zDown = zDown,
    zWasDown = zHeld[box] == true,
    ctrl = modifierDown(IsControlKeyDown),
    meta = modifierDown(IsMetaKeyDown),
    shift = modifierDown(IsShiftKeyDown),
  })
  zHeld[box] = zDown
  if action == "undo" then
    ns.NotesEdit_DoUndo(box)
  elseif action == "redo" then
    ns.NotesEdit_DoRedo(box)
  end
end

function ns.NotesEdit_MenuIsShown()
  return menu and menu:IsShown() and true or false
end

function ns.NotesEdit_MouseOverMenu()
  if not menu or not menu:IsShown() or type(MouseIsOver) ~= "function" then return false end
  local ok, over = pcall(MouseIsOver, menu)
  return ok and over == true
end

function ns.NotesEdit_CloseMenu(why)
  if menu and menu:IsShown() then menu:Hide() end
  menuOwner = nil
  return why
end

local function ensureMenu()
  if menu then return menu end
  local f = CreateFrame("Frame", MENU_NAME, UIParent)
  f:SetWidth(280)
  f:SetHeight(110)
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  f:SetToplevel(true)
  f:EnableMouse(true)
  f:Hide()
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  if bg.SetColorTexture then
    pcall(bg.SetColorTexture, bg, 0.08, 0.08, 0.10, 0.97)
  end
  local border = f:CreateTexture(nil, "BORDER")
  border:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  border:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", 0, 0)
  if border.SetColorTexture then
    pcall(border.SetColorTexture, border, 0.35, 0.35, 0.38, 1)
  end
  -- Inner fill so the border shows as a 1 px edge.
  local inner = f:CreateTexture(nil, "BACKGROUND")
  inner:SetPoint("TOPLEFT", f, "TOPLEFT", 1, -1)
  inner:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -1, 1)
  if inner.SetColorTexture then
    pcall(inner.SetColorTexture, inner, 0.08, 0.08, 0.10, 0.97)
  end
  f.rows = {}
  local function doAction(id)
    local box = menuOwner
    ns.NotesEdit_CloseMenu("action")
    if not box then return end
    -- Restore focus from this mouse-up so Cmd+C still works after Select All
    -- (lesson 19: SetFocus only from OnMouseDown / OnMouseUp).
    -- Track mats actions must not take focus: the overlay hides while focused.
    local trackAction = (id == "trackmats_sel" or id == "trackmats_all")
    if not trackAction and box.SetFocus then pcall(box.SetFocus, box) end
    if id == "selectall" then
      ns.NotesEdit_DoSelectAll(box)
    elseif id == "undo" then
      ns.NotesEdit_DoUndo(box)
    elseif id == "redo" then
      ns.NotesEdit_DoRedo(box)
    elseif trackAction and ns.MatTrack_MenuAction then
      ns.MatTrack_MenuAction(id)
    end
  end
  for i = 1, 6 do
    local row = CreateFrame("Button", nil, f)
    row:SetHeight(20)
    row:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -4 - (i - 1) * 22)
    row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -4 - (i - 1) * 22)
    local fs = row:CreateFontString(nil, "OVERLAY")
    if fs.SetFontObject and GameFontHighlightSmall then
      pcall(fs.SetFontObject, fs, GameFontHighlightSmall)
    elseif fs.SetFontObject and GameFontHighlight then
      pcall(fs.SetFontObject, fs, GameFontHighlight)
    end
    fs:SetPoint("TOPLEFT", row, "TOPLEFT", 4, 0)
    fs:SetPoint("BOTTOMRIGHT", row, "BOTTOMRIGHT", -4, 0)
    if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
    if fs.SetJustifyV then fs:SetJustifyV("TOP") end
    if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, true) end
    row.fs = fs
    -- OnMouseUp (not only OnClick) so SetFocus stays inside a mouse handler.
    row:SetScript("OnMouseUp", function(self, button)
      if button and button ~= "LeftButton" then return end
      if self.fpnId and self.fpnEnabled then
        doAction(self.fpnId)
      end
    end)
    f.rows[i] = row
  end
  local dismiss = CreateFrame("Frame")
  dismiss:SetScript("OnEvent", function(_, event)
    if event ~= "GLOBAL_MOUSE_DOWN" or not f:IsShown() then return end
    -- 0.20.2: the right-click that opened the menu can still deliver
    -- GLOBAL_MOUSE_DOWN after Show. Ignore that same click.
    if f.ignoreDismiss then return end
    local over = false
    if type(MouseIsOver) == "function" then
      local ok, v = pcall(MouseIsOver, f)
      over = ok and v == true
    end
    if not over then ns.NotesEdit_CloseMenu("outside") end
  end)
  f.dismiss = dismiss
  f:SetScript("OnShow", function()
    if not f.dismissOn then
      local ok = pcall(dismiss.RegisterEvent, dismiss, "GLOBAL_MOUSE_DOWN")
      f.dismissOn = ok and true or false
    end
  end)
  f:SetScript("OnHide", function()
    f.ignoreDismiss = false
    if f.dismissOn then
      pcall(dismiss.UnregisterEvent, dismiss, "GLOBAL_MOUSE_DOWN")
      f.dismissOn = false
    end
  end)
  if type(UISpecialFrames) == "table" then
    local present = false
    for i = 1, #UISpecialFrames do
      if UISpecialFrames[i] == MENU_NAME then present = true end
    end
    if not present then UISpecialFrames[#UISpecialFrames + 1] = MENU_NAME end
  end
  menu = f
  return f
end

local function paintMenu()
  local f = ensureMenu()
  local box = menuOwner
  local h = box and hist(box)
  local extra = nil
  if ns.MatTrack_MenuItems then
    local ok, got = pcall(ns.MatTrack_MenuItems)
    if ok then extra = got end
  end
  local items = ns.NotesEdit_MenuItems(ns.NotesEdit_CanUndo(h), ns.NotesEdit_CanRedo(h), extra)
  local y, height = 4, 8
  for i = 1, #f.rows do
    local row = f.rows[i]
    local it = items[i]
    if it then
      row.fpnId = it.id
      row.fpnEnabled = it.kind == "action" and it.enabled == true
      row.fs:SetText(it.label or "")
      if it.kind == "hint" then
        if row.fs.SetTextColor then pcall(row.fs.SetTextColor, row.fs, 0.75, 0.75, 0.75) end
        row:SetHeight(44)
        height = height + 44
      else
        if row.fs.SetTextColor then
          if row.fpnEnabled then
            pcall(row.fs.SetTextColor, row.fs, 1, 1, 1)
          else
            pcall(row.fs.SetTextColor, row.fs, 0.5, 0.5, 0.5)
          end
        end
        row:SetHeight(20)
        height = height + 22
      end
      row:SetPoint("TOPLEFT", f, "TOPLEFT", 6, -y)
      row:SetPoint("TOPRIGHT", f, "TOPRIGHT", -6, -y)
      y = y + (it.kind == "hint" and 44 or 22)
      row:Show()
    else
      row:Hide()
    end
  end
  f:SetHeight(math.max(80, height))
end

function ns.NotesEdit_OpenMenu(box, cursorX, cursorY)
  if not box then return end
  local f = ensureMenu()
  menuOwner = box
  paintMenu()
  f:ClearAllPoints()
  if type(cursorX) == "number" and type(cursorY) == "number" and f.SetPoint then
    local scale = 1
    if UIParent and UIParent.GetEffectiveScale then
      local ok, s = pcall(UIParent.GetEffectiveScale, UIParent)
      if ok and type(s) == "number" and s > 0 then scale = s end
    end
    f:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", cursorX / scale, cursorY / scale)
  elseif box.SetPoint then
    f:SetPoint("TOPLEFT", box, "TOPLEFT", 8, -8)
  end
  f:Show()
  if ns.RaiseMenu then ns.RaiseMenu(f) end
  -- Hold dismiss until the opening click has finished.
  f.ignoreDismiss = true
  local timer = rawget(_G, "C_Timer")
  if timer and timer.After then
    timer.After(0, function()
      if menu then menu.ignoreDismiss = false end
    end)
  else
    f.ignoreDismiss = false
  end
end

-- Right-button mouse-up on an attached box. Call after left-click placement
-- has already ignored RightButton.
function ns.NotesEdit_OnRightUp(box, button)
  if button ~= "RightButton" or not box then return end
  local cx, cy
  if GetCursorPosition then
    local ok, x, y = pcall(GetCursorPosition)
    if ok then cx, cy = plain(x), plain(y) end
  end
  ns.NotesEdit_OpenMenu(box, tonumber(cx), tonumber(cy))
end
