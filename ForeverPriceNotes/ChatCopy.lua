-- Notes 0.17.0: "Chat" button on the Notes title bar opens the Copy chat
-- popup: recent chat lines in our own selectable multi-line EditBox, so the
-- player can Select All and use the game's own Cmd/Ctrl+C, or insert the
-- text (or one line) into the current note.
-- 0.20.11: stop the Forever 1.60.1 resize loop that wiped drag selection,
-- keep a fast-drag anchor at the press, and add /pnotes chatcopylog.
--
-- Taint rules (lessons 1, 10, 47): the chat frame is only READ
-- (GetNumMessages / GetMessageInfo, plain Lua readers in the Forever 1.60.1
-- source); no field is written and no setter is called on it. Every chat
-- string is checked with issecretvalue before use. CopyToClipboard is never
-- called (HasRestrictions). The ring buffer of captured CHAT_MSG_* lines is
-- the fallback when the chat history cannot be read.
local _, ns = ...

local C = { keepCodes = false, lines = {}, hidden = 0, protected = 0, source = nil }
ns._ChatCopy = C

-- 0.20.11: opt-in Copy chat diagnostic. Off by default. Never stores chat text.
local COPYLOG_MAX = 200
C.copyLogOn = false
C.copyLog = { seq = 0, max = COPYLOG_MAX, log = {} }

local ring = ns.ChatCopy_RingNew(ns.CHAT_COPY_CAP)
C.ring = ring

local function plain(v) return ns.ChatCopy_Plain(v) end

-- A cursor position is a number: guard secrets, then convert.
local function plainNumber(v)
  if ns.ChatCopy_IsSecret(v) then return nil end
  return tonumber(v)
end

local function say(msg)
  if C.api and C.api.say then C.api.say(msg) else print("|cff66ccffNotes|r: " .. msg) end
end

local function copyLog(ev, detail)
  if not C.copyLogOn then return end
  local k = C.copyLog
  if type(k) ~= "table" then
    k = { seq = 0, max = COPYLOG_MAX, log = {} }
    C.copyLog = k
  end
  if type(k.log) ~= "table" then k.log = {} end
  local max = tonumber(k.max) or COPYLOG_MAX
  k.seq = (tonumber(k.seq) or 0) + 1
  local idx = ((k.seq - 1) % max) + 1
  local t = 0
  if GetTime then t = tonumber(GetTime()) or 0 end
  k.log[idx] = string.format("%06d %s %.3f %s", k.seq, ev, t, detail or "")
end

local function copyLogCount()
  local k = C.copyLog
  if type(k) ~= "table" then return 0 end
  local seq = tonumber(k.seq) or 0
  local max = tonumber(k.max) or COPYLOG_MAX
  if seq < max then return seq end
  return max
end

-- ------------------------------------------------------------ capture
local listener = CreateFrame("Frame")
for i = 1, #ns.CHAT_COPY_EVENTS do
  pcall(listener.RegisterEvent, listener, ns.CHAT_COPY_EVENTS[i])
end
listener:SetScript("OnEvent", function(_, event, text, sender, _, channel)
  local ok, line, hidden = pcall(ns.ChatCopy_FormatEvent, event, text, sender, channel)
  if ok and type(line) == "string" then
    ns.ChatCopy_RingPush(ring, line, hidden)
  end
end)

-- ------------------------------------------------------------ widgets
local function button(parent, name, label, tip)
  local b = CreateFrame("Button", name, parent, "UIPanelButtonTemplate")
  if b.SetText then b:SetText(label) end
  b:RegisterForClicks("LeftButtonUp")
  if tip then
    b:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      if GameTooltip.SetText then GameTooltip:SetText(tip) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  end
  return b
end

local function label(parent, font)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  if fs.SetFontObject and _G[font] then fs:SetFontObject(_G[font]) end
  return fs
end

local function rectOf(plan, name)
  for i = 1, #plan.rects do if plan.rects[i].name == name then return plan.rects[i] end end
end

local function place(widget, r)
  if not widget or not r then return end
  widget:ClearAllPoints()
  widget:SetPoint("TOPLEFT", C.frame, "TOPLEFT", r.x, -r.y)
  widget:SetSize(r.w, r.h)
end

local function linksLabel()
  return C.keepCodes and "Links: Keep" or "Links: Plain"
end

local function setStatus(text)
  if C.status then C.status:SetText(text or "") end
end

local function describeSource()
  local n = #C.lines
  local src = C.source == "chat" and (C.tabName or "chat") or "captured"
  local s = n .. (n == 1 and " line (" or " lines (") .. src .. ")"
  if (C.hidden or 0) > 0 then
    s = s .. ", " .. C.hidden .. " hidden"
  end
  if (C.protected or 0) > 0 then
    s = s .. ", " .. C.protected .. " protected"
  end
  return s .. " - Cmd/Ctrl+C"
end

-- The scroll child must be at least as tall as its text, or lines below the
-- visible area cannot be scrolled to. Only resized when the height changes
-- (lesson 13).
local function scrollToBottom()
  if not C.scroll or not C.scroll.SetVerticalScroll then return end
  local range = C.scroll.GetVerticalScrollRange and plainNumber(C.scroll:GetVerticalScrollRange()) or 0
  C.scroll:SetVerticalScroll(range or 0)
end

local function measureTextHeight(edit, text)
  local h = plainNumber(edit.GetStringHeight and edit:GetStringHeight())
  if h and h > 0 then return h end
  local w = plainNumber(edit.GetWidth and edit:GetWidth()) or 300
  if C.frame and C.frame.CreateFontString then
    if not C.measure then
      local fs = C.frame:CreateFontString(nil, "OVERLAY")
      if fs.SetFontObject and (_G.ChatFontNormal or _G.GameFontHighlight) then
        fs:SetFontObject(_G.ChatFontNormal or _G.GameFontHighlight)
      end
      if fs.SetWordWrap then fs:SetWordWrap(true) end
      if fs.Hide then fs:Hide() end
      C.measure = fs
    end
    if C.measure and C.measure.SetWidth and C.measure.SetText and C.measure.GetStringHeight then
      C.measure:SetWidth(math.max(60, w - 8))
      C.measure:SetText(text)
      local mh = plainNumber(C.measure:GetStringHeight())
      if mh and mh > 0 then return mh end
    end
  end
  -- Wrapped-line fallback if neither GetStringHeight nor FontString measurement is available.
  local charsPerLine = math.max(20, math.floor(w / 7))
  local rows = 0
  for line in (text .. "\n"):gmatch("([^\n]*)\n") do
    rows = rows + math.max(1, math.ceil(#line / charsPerLine))
  end
  return math.max(1, rows) * 14
end

local function fitEditHeight()
  local edit, scroll = C.edit, C.scroll
  if not edit or not scroll or not edit.SetHeight then return end
  local view = plainNumber(scroll.GetHeight and scroll:GetHeight()) or 100
  local text = plain(edit.GetText and edit:GetText()) or ""
  local textH = measureTextHeight(edit, text)
  local want = math.max(view, math.ceil(textH) + 12)
  -- 0.20.11: compare with the height we set last, never GetHeight. On Forever
  -- 1.60.1 the client's laid-out height differs from the measure height plus
  -- 12, and SetHeight fires OnTextChanged(self, false) on the next frame.
  local wrote = false
  if C.editSetH ~= want then
    C.editSetH = want
    C.editGrowH = nil
    copyLog("SetHeight", "h=" .. tostring(want))
    -- Scroll child first: a client OnSizeChanged from edit:SetHeight may grow it.
    if C.scrollChild and C.scrollChild.SetHeight then C.scrollChild:SetHeight(want) end
    edit:SetHeight(want)
    wrote = true
  end
  -- Width comes from Layout. Do not read the edit width back onto the scroll
  -- child: the edit is anchored to that child, and a 0 from an unresolved
  -- rect would collapse it. Only sync when the edit width is a real size.
  local w = plainNumber(edit.GetWidth and edit:GetWidth())
  if w and w > 20 and C.editSetW ~= w then
    C.editSetW = w
    if C.scrollChild and C.scrollChild.SetWidth then C.scrollChild:SetWidth(w) end
    wrote = true
  end
  if wrote and C.scroll and C.scroll.UpdateScrollChildRect then
    pcall(C.scroll.UpdateScrollChildRect, C.scroll)
  end
end

local function editPlainText()
  if not C.edit then return "" end
  return plain(C.edit.GetText and C.edit:GetText()) or ""
end

local function formattedLine(line)
  if type(line) ~= "string" then return nil end
  if C.keepCodes then return line end
  return ns.ChatCopy_Strip(line)
end

local function copyLines(lines)
  local view = {}
  for i = 1, #(lines or {}) do
    view[i] = lines[i]
  end
  return view
end

local function clearEditForProbe()
  if not C.edit then return end
  local prev = C.probing
  C.probing = true
  pcall(C.edit.SetText, C.edit, "")
  C.probing = prev
end

local function probeSetText(text)
  if not C.edit then return false end
  clearEditForProbe()
  local okSet = pcall(C.edit.SetText, C.edit, text)
  if not okSet then return false end
  return #text == 0 or #editPlainText() > 0
end

-- Forever 1.60.1 EditBox:SetText can silently reject a combined string
-- that contains a Battle.net KString, leaving GetText() empty. Probe
-- each formatted line and replace only the ones the EditBox rejects.
local function sanitizeProtectedLines(view)
  if not C.edit or type(view) ~= "table" then return 0 end
  local replaced = 0
  local prevProbe = C.probing
  C.probing = true
  local ok = pcall(function()
    for i = 1, #view do
      local line = formattedLine(view[i])
      if type(line) == "string" and #line > 0 then
        if not probeSetText(line) then
          local softened = line
          if line:find("|K", 1, true) then
            softened = line:gsub("|K.-|k", "?")
          end
          if softened ~= line and probeSetText(softened) then
            view[i] = softened
          else
            view[i] = ns.CHAT_COPY_PROTECTED_LINE
          end
          replaced = replaced + 1
        end
      end
    end
  end)
  C.probing = prevProbe
  if not ok then
    return replaced
  end
  return replaced
end

-- Put the collected lines into the box. Clears first, then writes the
-- combined text so a silent EditBox reject cannot leave stale contents.
local function showLines()
  local view = copyLines(C.lines)
  local text = ns.ChatCopy_Join(view, C.keepCodes)
  C.sel = nil
  C.shown = text
  C.protected = 0
  if C.edit then
    clearEditForProbe()
    C.edit:SetText(text)
    if #text > 0 and #editPlainText() == 0 then
      local n = sanitizeProtectedLines(view)
      if n > 0 then
        C.protected = n
      end
      text = ns.ChatCopy_Join(view, C.keepCodes)
      C.shown = text
      clearEditForProbe()
      C.edit:SetText(text)
    end
    if C.edit.SetCursorPosition then pcall(C.edit.SetCursorPosition, C.edit, #text) end
    C.lastSeenText = editPlainText()
    fitEditHeight()
    scrollToBottom()
    if _G.C_Timer and type(_G.C_Timer.After) == "function" then
      _G.C_Timer.After(0, function()
        if C.frame and C.frame.IsShown and C.frame:IsShown() then
          fitEditHeight()
          scrollToBottom()
        end
      end)
    end
  end
  if C.links then C.links:SetText(linksLabel()) end
  setStatus(describeSource())
end

function ns.ChatCopy_Refresh()
  local frame, tabName = ns.ChatCopy_PickFrame(_G.SELECTED_CHAT_FRAME, _G.ChatFrame1)
  C.lines, C.hidden, C.source = ns.ChatCopy_Collect(frame, ring, ns.CHAT_COPY_CAP)
  -- 0.17.0 (Claude R2 nit 2): a readable but empty selected tab (e.g. Whispers
  -- with no whispers yet) falls back to General (ChatFrame1) before the
  -- captured ring buffer; the status line then names General.
  if C.source ~= "chat" and frame ~= _G.ChatFrame1 then
    local gFrame, gName = ns.ChatCopy_PickFrame(nil, _G.ChatFrame1)
    if gFrame and gFrame ~= frame then
      local gl, gh, gs = ns.ChatCopy_Collect(gFrame, ring, ns.CHAT_COPY_CAP)
      if gs == "chat" then
        C.lines, C.hidden, C.source = gl, gh, gs
        tabName = gName or "General"
      end
    end
  end
  C.tabName = tabName
  showLines()
end

local function boxText()
  if not C.edit then return "" end
  local t = plain(C.edit:GetText())
  return type(t) == "string" and t or ""
end

-- ------------------------------------------------ drag selection (0.17.0 fix)
-- How far (screen px, scaled) the mouse moved since the press.
local function mouseMovedPx(d)
  if not d or not GetCursorPosition or not d.downX or not d.downY then return 0 end
  local cx, cy = GetCursorPosition()
  cx, cy = plainNumber(cx), plainNumber(cy)
  if not cx or not cy then return 0 end
  local edit = C.edit
  local scale = plainNumber(edit and edit.GetEffectiveScale and edit:GetEffectiveScale()) or 1
  if scale <= 0 then scale = 1 end
  return math.max(math.abs(cx - d.downX), math.abs(cy - d.downY)) / scale
end

local function clampToText(pos)
  local n = #boxText()
  if pos > n then pos = n end
  if pos < 0 then pos = 0 end
  return pos
end

-- Select from the anchor to the client's latest cursor position.
local function applyDragSelection(final, d)
  d = d or C.drag
  local edit = C.edit
  if not d or not edit then return end
  local anchor = d.anchor
  if anchor == nil then return end
  local nat = d.nat
  if nat == nil then nat = plainNumber(edit.GetCursorPosition and edit:GetCursorPosition()) end
  if nat == nil then return end
  local a, b = clampToText(anchor), clampToText(nat)
  if b < a then a, b = b, a end
  local key = a .. ":" .. b
  if key == d.last and not final then return end
  d.last = key
  -- 0.20.11: keep d.pending until the press OnCursorChanged arrives. A fast
  -- drag can move more than 4 px before that event; clearing pending here
  -- left the anchor stuck at the pre-press cursor (#text).
  if edit.HighlightText then
    C.dragWriting = true
    copyLog("HighlightText", "a=" .. tostring(a) .. " b=" .. tostring(b) .. " final=" .. tostring(final and true or false))
    pcall(edit.HighlightText, edit, a, b)
    C.dragWriting = false
  end
  C.sel = (b > a) and { text = boxText(), a = a, b = b } or nil
end

-- Runs on the popup's OnUpdate only while the left button is held in the box.
local function dragTick()
  local d = C.drag
  local f = C.frame
  if not d then
    if f and f.SetScript then f:SetScript("OnUpdate", nil) end
    return
  end
  local isDown = _G and rawget(_G, "IsMouseButtonDown")
  if type(isDown) == "function" and not isDown("LeftButton") then
    -- Released outside the box: keep the selection as it is.
    if d.moved then applyDragSelection(true, d) end
    C.drag = nil
    if f and f.SetScript then f:SetScript("OnUpdate", nil) end
    return
  end
  if mouseMovedPx(d) > 4 then
    d.moved = true
    applyDragSelection(false, d)
  end
end

-- Insert piece into the current note, only when the note box holds the
-- note it was loaded from (lesson 9: never write an unloaded box).
local function insertIntoNote(piece, what)
  if type(piece) ~= "string" or piece:match("^%s*$") then
    setStatus("Nothing to insert.")
    return false
  end
  local api = C.api or {}
  if not (api.noteReady and api.noteReady()) then
    setStatus("Open a note first, then insert.")
    say("Open a note first, then use Insert into note.")
    return false
  end
  if not api.insertNote then return false end
  local okIns, room = api.insertNote(piece)
  if okIns == false then
    local msg = room and ("Too long for this note (" .. tostring(room) .. " chars left): select fewer lines.")
      or "Too long for this note: select fewer lines."
    setStatus(msg)
    say(msg)
    return false
  end
  setStatus(what .. " inserted into the note.")
  return true
end

local function build()
  if C.frame then return C.frame end
  local f = CreateFrame("Frame", "ForeverPriceNotesChatCopy", UIParent, "BackdropTemplate")
  C.frame = f
  f:SetSize(ns.CHAT_COPY_DEF_W, ns.CHAT_COPY_DEF_H)
  f:SetPoint("CENTER", UIParent, "CENTER", 40, 0)
  -- 0.17.0 in-game fix 1: the main Notes window is DIALOG + toplevel, so a
  -- DIALOG popup opened under it. Every other Notes popup uses
  -- FULLSCREEN_DIALOG + SetToplevel(true) + Raise() (Core.lua, NotesEdit.lua,
  -- GoldSessions.lua, ItemShare.lua).
  f:SetFrameStrata("FULLSCREEN_DIALOG")
  if f.SetToplevel then f:SetToplevel(true) end
  f:SetClampedToScreen(true)
  f:EnableMouse(true)
  f:SetMovable(true)
  -- 0.20.11: move only from the title bar, matching Core.lua. RegisterForDrag
  -- on the whole popup stole click-and-drag selection in the text box.
  if f.SetBackdrop then
    f:SetBackdrop({
      bgFile = "Interface\\Tooltips\\UI-Tooltip-Background",
      edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
      tile = true, tileSize = 16, edgeSize = 14,
      insets = { left = 4, right = 4, top = 4, bottom = 4 },
    })
    if f.SetBackdropColor then f:SetBackdropColor(0.05, 0.05, 0.07, 0.95) end
  end
  if f.SetResizable then f:SetResizable(true) end
  if f.SetResizeBounds then
    pcall(f.SetResizeBounds, f, ns.CHAT_COPY_MIN_W, ns.CHAT_COPY_MIN_H, 1000, 800)
  elseif f.SetMinResize then
    pcall(f.SetMinResize, f, ns.CHAT_COPY_MIN_W, ns.CHAT_COPY_MIN_H)
  end
  f:Hide()

  C.title = label(f, "GameFontNormal")
  C.title:SetText("Copy chat")
  C.closeX = button(f, "ForeverPriceNotesChatCopyCloseX", "X", "Close")
  C.closeX:SetScript("OnClick", function() f:Hide() end)

  local titleBar = CreateFrame("Frame", "ForeverPriceNotesChatCopyTitleBar", f)
  C.titleBar = titleBar
  titleBar:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  titleBar:SetPoint("TOPRIGHT", f, "TOPRIGHT", -26, 0)
  titleBar:SetHeight(24)
  titleBar:EnableMouse(true)
  titleBar:RegisterForDrag("LeftButton")
  titleBar:SetScript("OnDragStart", function() f:StartMoving() end)
  titleBar:SetScript("OnDragStop", function() f:StopMovingOrSizing() end)

  C.refresh = button(f, "ForeverPriceNotesChatCopyRefresh", "Refresh", "Read the latest chat lines again")
  C.refresh:SetScript("OnClick", function() ns.ChatCopy_Refresh() end)
  C.selectAll = button(f, "ForeverPriceNotesChatCopySelectAll", "Select All",
    "Select all the text, then press Cmd+C (Mac) or Ctrl+C to copy it")
  -- Lesson 19 / 47: focus only from a mouse-up on the control the player clicked.
  C.selectAll:SetScript("OnMouseUp", function(_, btn)
    if btn ~= "LeftButton" or not C.edit then return end
    C.edit:SetFocus()
    copyLog("HighlightText", "a=0 b=-1 selectAll=true")
    C.edit:HighlightText(0, -1)
    local t = boxText()
    C.sel = { text = t, a = 0, b = #t }
  end)
  C.links = button(f, "ForeverPriceNotesChatCopyLinks", linksLabel(),
    "Plain: color and link codes removed, best for pasting outside WoW. Keep: links and colors kept for the note.")
  C.links:SetScript("OnClick", function()
    C.keepCodes = not C.keepCodes
    showLines()
  end)

  local scroll
  local okS, sc = pcall(CreateFrame, "ScrollFrame", "ForeverPriceNotesChatCopyScroll", f, "UIPanelScrollFrameTemplate")
  scroll = (okS and sc) or CreateFrame("ScrollFrame", "ForeverPriceNotesChatCopyScroll", f)
  C.scroll = scroll
  -- 0.20.11: plain Frame scroll child, matching Core.lua. The edit is
  -- anchored TOPLEFT/TOPRIGHT to it and both grow together.
  local scrollChild = CreateFrame("Frame", "ForeverPriceNotesChatCopyScrollChild", scroll)
  C.scrollChild = scrollChild
  scrollChild:SetWidth(380)
  scrollChild:SetHeight(200)
  if scrollChild.EnableMouse then scrollChild:EnableMouse(false) end
  local edit = CreateFrame("EditBox", "ForeverPriceNotesChatCopyEdit", scrollChild)
  C.edit = edit
  edit:SetMultiLine(true)
  edit:SetAutoFocus(false)
  if edit.SetFontObject and (_G.ChatFontNormal or _G.GameFontHighlight) then
    edit:SetFontObject(_G.ChatFontNormal or _G.GameFontHighlight)
  end
  if edit.SetTextInsets then edit:SetTextInsets(4, 4, 4, 4) end
  if edit.SetMaxLetters then edit:SetMaxLetters(0) end
  if edit.SetHyperlinksEnabled then pcall(edit.SetHyperlinksEnabled, edit, false) end
  if edit.ClearAllPoints then edit:ClearAllPoints() end
  edit:SetPoint("TOPLEFT", scrollChild, "TOPLEFT", 0, 0)
  edit:SetPoint("TOPRIGHT", scrollChild, "TOPRIGHT", 0, 0)
  if edit.EnableMouse then edit:EnableMouse(true) end
  scroll:SetScrollChild(scrollChild)
  -- The scroll child is a plain Frame, so the scroll range no longer follows the
  -- EditBox. If the client lays the box out taller than the height we set, grow
  -- the scroll child to match (the same guard as Core.lua's edit OnSizeChanged).
  -- Never SetHeight the EditBox here: that would bring back the resize loop.
  edit:SetScript("OnSizeChanged", function(_, _, h)
    h = plainNumber(h)
    local sc, setH = C.scrollChild, C.editSetH
    if not h or not sc or not sc.SetHeight or not setH then return end
    local childH = (h > setH + 1) and h or setH
    if (C.editGrowH or setH) == childH then return end
    local atBottom = false
    if C.scroll and C.scroll.GetVerticalScroll and C.scroll.GetVerticalScrollRange then
      local cur = plainNumber(C.scroll:GetVerticalScroll()) or 0
      local range = plainNumber(C.scroll:GetVerticalScrollRange()) or 0
      atBottom = cur >= range - 1
    end
    C.editGrowH = (childH ~= setH) and childH or nil
    copyLog("ChildHeight", "h=" .. tostring(childH))
    sc:SetHeight(childH)
    if C.scroll and C.scroll.UpdateScrollChildRect then pcall(C.scroll.UpdateScrollChildRect, C.scroll) end
    if atBottom then scrollToBottom() end
  end)
  -- Lesson 19: focus only when the player clicks in the box.
  -- 0.17.0 in-game fix 2: click-and-drag selection, the same way as the main
  -- note box (0.3.3, lesson 18): the anchor is the client's own cursor right
  -- after the press, the end is the client's latest cursor while the button
  -- is held, and HighlightText(min, max) is applied only when the range
  -- changes. The popup's OnUpdate runs only while a press is held.
  edit:SetScript("OnMouseDown", function(self, btn)
    if btn ~= "LeftButton" then return end
    if self.SetFocus and not (self.HasFocus and self:HasFocus()) then self:SetFocus() end
    local cx, cy
    if GetCursorPosition then cx, cy = GetCursorPosition() end
    local anchor = plainNumber(self.GetCursorPosition and self:GetCursorPosition())
    copyLog("OnMouseDown", "press=" .. tostring(anchor) .. " nat=" .. tostring(anchor)
      .. " mx=" .. tostring(plainNumber(cx)) .. " my=" .. tostring(plainNumber(cy)))
    C.drag = { downX = plainNumber(cx), downY = plainNumber(cy), anchor = anchor,
      pending = true, nat = anchor, moved = false, last = nil }
    C.sel = nil
    if f.SetScript then f:SetScript("OnUpdate", dragTick) end
  end)
  edit:SetScript("OnMouseUp", function(self, btn)
    if btn ~= "LeftButton" then return end
    if f.SetScript then f:SetScript("OnUpdate", nil) end
    if self.SetFocus and not (self.HasFocus and self:HasFocus()) then self:SetFocus() end
    local d = C.drag
    local wasDrag = d ~= nil and (d.moved or mouseMovedPx(d) > 4) and true or false
    if wasDrag and not d.moved then d.nat = plainNumber(self:GetCursorPosition()) or d.nat end
    copyLog("OnMouseUp", "nat=" .. tostring(plainNumber(self.GetCursorPosition and self:GetCursorPosition()))
      .. " drag=" .. tostring(wasDrag) .. " anchor=" .. tostring(d and d.anchor))
    C.drag = nil
    -- Keep the highlight on release so Cmd/Ctrl+C and Insert into note can use it.
    if wasDrag then applyDragSelection(true, d) end
  end)
  edit:SetScript("OnCursorChanged", function(self, _, y, _, h)
    local d = C.drag
    -- Our own HighlightText can fire OnCursorChanged; never let it move the anchor.
    if d and not C.dragWriting then
      local now = plainNumber(self.GetCursorPosition and self:GetCursorPosition())
      local first = d.pending and true or false
      copyLog("OnCursorChanged", "nat=" .. tostring(now) .. " first=" .. tostring(first)
        .. " press=" .. tostring(d.anchor) .. " pending=" .. tostring(d.pending and true or false)
        .. " moved=" .. tostring(d.moved and true or false)
        .. " movedPx=" .. tostring(mouseMovedPx(d)))
      if now then
        -- 0.20.11: the first non-echo OnCursorChanged after OnMouseDown is the
        -- press anchor, even if the mouse has already moved more than 4 px.
        if d.pending then
          d.anchor = now
          d.pending = false
        end
        d.nat = now
      end
    elseif d and C.dragWriting then
      copyLog("OnCursorChanged", "echo=true")
    end
    -- Scroll-follow when moving the cursor with arrow keys.
    local cy, ch = plainNumber(y), plainNumber(h)
    if cy and ch and C.scroll and C.scroll.GetVerticalScroll and C.scroll.SetVerticalScroll then
      local cur = plainNumber(C.scroll:GetVerticalScroll()) or 0
      local view = plainNumber(C.scroll.GetHeight and C.scroll:GetHeight()) or 0
      local top = -cy
      local bot = top + ch
      if top < cur then
        C.scroll:SetVerticalScroll(math.max(0, top))
      elseif view > 0 and bot > cur + view then
        C.scroll:SetVerticalScroll(math.max(0, bot - view))
      end
    end
  end)
  edit:SetScript("OnEditFocusLost", function()
    C.drag = nil
    if f.SetScript then f:SetScript("OnUpdate", nil) end
  end)
  edit:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    f:Hide()
  end)
  edit:SetScript("OnTextChanged", function(self, userInput)
    copyLog("OnTextChanged", "user=" .. tostring(userInput == true) .. " probing=" .. tostring(C.probing == true)
      .. " n=" .. tostring(#boxText()))
    -- Probe SetText calls must not drop selection or remeasure the box.
    if C.probing then return end
    local text = boxText()
    -- 0.20.11: a client OnTextChanged with the same text (for example after
    -- SetHeight) does nothing: no resize, so drag HighlightText stays.
    if text == C.lastSeenText and userInput ~= true then
      return
    end
    C.lastSeenText = text
    -- The player may edit the text before copying; a changed text drops the old selection.
    if C.sel and C.sel.text ~= text then C.sel = nil end
    fitEditHeight()
  end)

  C.status = label(f, "GameFontHighlightSmall")
  C.status:SetJustifyH("LEFT")
  C.status:SetWordWrap(false)

  C.insert = button(f, "ForeverPriceNotesChatCopyInsert", "Insert into note",
    "Insert the selected text (or all the text) at the cursor in the current note")
  C.insert:SetScript("OnClick", function()
    local t = boxText()
    local sel = ns.ChatCopy_Selection(t, C.sel)
    insertIntoNote(sel or t, sel and "Selection" or "Chat text")
  end)
  C.insertLine = button(f, "ForeverPriceNotesChatCopyInsertLine", "Insert line",
    "Insert the line the cursor is on into the current note")
  C.insertLine:SetScript("OnClick", function()
    local t = boxText()
    local pos = C.edit and plainNumber(C.edit:GetCursorPosition()) or #t
    insertIntoNote(ns.ChatCopy_LineAt(t, pos), "Line")
  end)
  C.close = button(f, "ForeverPriceNotesChatCopyClose", "Close", "Close")
  C.close:SetScript("OnClick", function() f:Hide() end)

  local grip = CreateFrame("Button", "ForeverPriceNotesChatCopyGrip", f)
  C.grip = grip
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    ns.ChatCopy_Layout()
  end)

  f:SetScript("OnSizeChanged", function() ns.ChatCopy_Layout() end)
  f:SetScript("OnHide", function()
    C.drag = nil
    if f.SetScript then f:SetScript("OnUpdate", nil) end
    if C.edit and C.edit.ClearFocus then C.edit:ClearFocus() end
  end)
  if type(UISpecialFrames) == "table" then
    local present = false
    for i = 1, #UISpecialFrames do
      if UISpecialFrames[i] == "ForeverPriceNotesChatCopy" then present = true end
    end
    if not present then UISpecialFrames[#UISpecialFrames + 1] = "ForeverPriceNotesChatCopy" end
  end
  ns.ChatCopy_Layout()
  return f
end

function ns.ChatCopy_Layout()
  local f = C.frame
  if not f then return end
  local w = plainNumber(f:GetWidth()) or ns.CHAT_COPY_DEF_W
  local h = plainNumber(f:GetHeight()) or ns.CHAT_COPY_DEF_H
  local p = ns.ChatCopy_Plan(w, h)
  C.plan = p
  place(C.title, rectOf(p, "title"))
  place(C.closeX, rectOf(p, "closeX"))
  place(C.refresh, rectOf(p, "refresh"))
  place(C.selectAll, rectOf(p, "selectAll"))
  place(C.links, rectOf(p, "links"))
  -- Lesson 32: the scroll frame covers only the content; the template's bar
  -- (and its 16 px arrow buttons) sits in the reserved 22 px gutter to its right.
  do
    local sr, g = rectOf(p, "scroll"), rectOf(p, "gutter")
    if sr and g then
      place(C.scroll, { x = sr.x, y = sr.y, w = g.x - sr.x, h = sr.h })
      local sb = C.scroll.ScrollBar
      if type(sb) == "table" and sb.ClearAllPoints then
        local btnH = ns.LAYOUT_SCROLL_BTN_H or 16
        sb:ClearAllPoints()
        sb:SetPoint("TOPLEFT", C.scroll, "TOPRIGHT", 3, -btnH)
        sb:SetPoint("BOTTOMLEFT", C.scroll, "BOTTOMRIGHT", 3, btnH)
      end
    end
  end
  local t = rectOf(p, "text")
  if t then
    if C.scrollChild and C.scrollChild.SetWidth then C.scrollChild:SetWidth(t.w) end
    if C.edit then C.edit:SetWidth(t.w) end
  end
  fitEditHeight()
  place(C.status, rectOf(p, "status"))
  place(C.insert, rectOf(p, "insert"))
  place(C.insertLine, rectOf(p, "insertLine"))
  place(C.close, rectOf(p, "close"))
  place(C.grip, rectOf(p, "grip"))
end

-- api: { say, noteReady = function() -> bool, insertNote = function(text) }
function ns.ChatCopy_Init(api)
  C.api = api or C.api or {}
end

function ns.ChatCopy_Toggle()
  local f = build()
  if f:IsShown() then
    f:Hide()
    return
  end
  f:Show()
  if f.Raise then f:Raise() end
  ns.ChatCopy_Layout()
  ns.ChatCopy_Refresh()
end

function ns.ChatCopy_Close()
  if C.frame then C.frame:Hide() end
end

function ns.ChatCopy_IsShown()
  return C.frame ~= nil and C.frame:IsShown() and true or false
end

-- /pnotes chatcopylog on|off|clear. Off by default. Entries never include chat text.
function ns.ChatCopy_LogSlash(rest)
  rest = type(rest) == "string" and rest or ""
  local arg = (rest:match("^(%S+)") or ""):lower()
  if arg == "on" then
    C.copyLogOn = true
    copyLog("logOn", "max=" .. tostring(COPYLOG_MAX))
    say("Copy chat log on (" .. COPYLOG_MAX .. " entries kept; no chat text).")
  elseif arg == "off" then
    copyLog("logOff", "")
    C.copyLogOn = false
    say("Copy chat log off.")
  elseif arg == "clear" then
    C.copyLog = { seq = 0, max = COPYLOG_MAX, log = {} }
    say("Copy chat log cleared.")
  else
    say("Copy chat log is " .. (C.copyLogOn and "on" or "off") .. ", "
      .. tostring(copyLogCount()) .. (copyLogCount() == 1 and " entry so far." or " entries so far.")
      .. " /pnotes chatcopylog on|off|clear")
    if type(C.copyLog) == "table" and type(C.copyLog.log) == "table" then
      local k = C.copyLog
      local seq = tonumber(k.seq) or 0
      local max = tonumber(k.max) or COPYLOG_MAX
      local n = seq < max and seq or max
      local start = seq < max and 1 or ((seq % max) + 1)
      for i = 0, n - 1 do
        local idx = ((start + i - 1) % max) + 1
        local line = k.log[idx]
        if type(line) == "string" then say(line) end
      end
    end
  end
end
