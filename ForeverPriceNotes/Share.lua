-- ForeverPriceNotes 0.3.35 (GB-41): Share to chat dialog.
-- Shows exactly what will be sent (preview), sends only from the Send
-- button (one click = confirmation), throttles parts with a timer, and
-- Cancel stops a send in progress. Say and numbered channels need a click
-- per part (hardware event); everything else sends the rest on a timer.
-- Battle.net friends are listed by name, never by ID.
local _, ns = ...

local D = {}            -- dialog widgets
local api = {}
local st = {            -- dialog state
  source = "note", parts = {}, dests = {}, destKey = nil, listOff = 0,
  sending = false, idx = 0, token = 0, chainId = nil, sel = nil,
}
local W, H = 600, 420
local LIST_W = 200
local ROW_H = 18

local function safe(v)
  if api.safe then return api.safe(v) end
  return v
end

local function getDB() return api.getDB and api.getDB() or nil end

local function call(fn, ...)
  if type(fn) ~= "function" then return false end
  return pcall(fn, ...)
end

-- ---- game state snapshot ----

local function chatLocked()
  if C_ChatInfo and C_ChatInfo.InChatMessagingLockdown then
    local ok, v = pcall(C_ChatInfo.InChatMessagingLockdown)
    if ok and safe(v) == true then return true end
  end
  return false
end

local function snapshot()
  local s = { channels = {}, bn = {} }
  local function flag(fn) local ok, v = call(fn) return ok and safe(v) == true end
  s.inGroup = flag(IsInGroup)
  s.inRaid = flag(IsInRaid)
  s.inGuild = flag(IsInGuild)
  if GetChannelName then
    local max = (Constants and Constants.ChatFrameConstants and Constants.ChatFrameConstants.MaxChatChannels) or 20
    for i = 1, max do
      local ok, num, name = pcall(GetChannelName, i)
      num, name = safe(num), safe(name)
      if ok and tonumber(num) and tonumber(num) > 0 and type(name) == "string" and name ~= "" then
        s.channels[#s.channels + 1] = { num = tonumber(num), name = name }
      end
    end
  end
  if BNGetNumFriends and C_BattleNet and C_BattleNet.GetFriendAccountInfo then
    local ok, total = pcall(BNGetNumFriends)
    total = ok and tonumber(safe(total)) or 0
    for i = 1, math.min(total, 200) do
      local ok2, info = pcall(C_BattleNet.GetFriendAccountInfo, i)
      if ok2 and type(info) == "table" then
        local name = ns.Share_BNName({ accountName = safe(info.accountName), battleTag = safe(info.battleTag) })
        local g = type(info.gameAccountInfo) == "table" and info.gameAccountInfo or {}
        local online = safe(g.isOnline) == true or safe(info.isAFK) == true or safe(info.isDND) == true
        local char = safe(g.characterName)
        if type(char) ~= "string" then char = nil end
        if name then
          s.bn[#s.bn + 1] = { id = safe(info.bnetAccountID), name = name, char = char, online = online }
        end
      end
    end
  end
  s.lockdown = chatLocked()
  return s
end

-- ---- sources ----

local function sourceLines(kind)
  if kind == "chain" then
    return st.chainId and ns.Share_ChainLines(st.chainId) or {}
  end
  local text = api.getText and api.getText() or ""
  if kind == "section" then
    return ns.Share_Section(text, api.getCursor and api.getCursor() or 0)
  elseif kind == "selection" then
    if st.sel and st.sel.text == text then
      local s = ns.Share_SelectionText(text, st.sel.a, st.sel.b)
      if s then return ns.Share_SplitLines(s) end
    end
    return {}
  end
  return ns.Share_SplitLines(text)
end

local function currentDest()
  for i = 1, #st.dests do if st.dests[i].key == st.destKey then return st.dests[i] end end
  return nil
end

local SOURCES = {
  { key = "note", label = "Whole note" },
  { key = "section", label = "This section" },
  { key = "selection", label = "Selection" },
  { key = "chain", label = "Quest chain" },
}

local paint

local function rebuildParts()
  local d = currentDest()
  local keep = not (d and d.plainOnly)
  st.parts, st.info = ns.Share_Split(sourceLines(st.source), { keepLinks = keep })
end

-- ---- sending ----

local function sendOne(d, msg)
  if d.chatType == "BN" then
    if C_BattleNet and C_BattleNet.SendWhisper then
      return pcall(C_BattleNet.SendWhisper, d.bnID, msg)
    elseif BNSendWhisper then
      return pcall(BNSendWhisper, d.bnID, msg)
    end
    return false, "Battle.net whispers are not available."
  end
  local fn = (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage
  if not fn then return false, "Chat sending is not available." end
  local target = d.target
  if d.chatType == "WHISPER" then target = st.whisperName end
  return pcall(fn, msg, d.chatType, nil, target)
end

local function setStatus(t)
  if D.status then D.status:SetText(t or "") end
end

local function stopSending(msg)
  st.sending = false
  st.token = st.token + 1
  if msg then setStatus(msg) end
  if paint then paint() end
end

local sendNext

local function scheduleNext(gap)
  local token = st.token
  if C_Timer and C_Timer.After then
    C_Timer.After(gap, function()
      if st.token ~= token or not st.sending then return end
      sendNext(false)
    end)
  else
    stopSending("Stopped: no timer available; press Send for the next part.")
  end
end

-- fromClick: this call runs inside the Send button's click.
sendNext = function(fromClick)
  local d = currentDest()
  if not d then return stopSending("Pick where to send it.") end
  local i = st.idx + 1
  local msg = st.parts[i]
  if not msg then return stopSending(string.format("Sent %d of %d.", st.idx, #st.parts)) end
  if chatLocked() then
    return stopSending(string.format("Chat is locked right now. Sent %d of %d; press Send to go on.", st.idx, #st.parts))
  end
  if d.needsClick and not fromClick then
    st.sending = false
    setStatus(string.format("Sent %d of %d. %s needs a click per part: press Send.", st.idx, #st.parts, d.label))
    if paint then paint() end
    return
  end
  local ok, err = sendOne(d, msg)
  if not ok then
    local why = tostring(err or "send failed"):gsub("|", "/")
    if #why > 80 then why = why:sub(1, 77) .. "..." end
    return stopSending(string.format("Stopped after %d of %d: %s", st.idx, #st.parts, why))
  end
  st.idx = i
  if d.chatType == "WHISPER" and st.whisperName then
    local db = getDB()
    if db then db.shareRecent = ns.Share_RememberName(db.shareRecent, st.whisperName) end
  end
  if st.idx >= #st.parts then
    st.sending = false
    st.token = st.token + 1
    setStatus(string.format("Sent all %d to %s.", #st.parts, d.chatType == "WHISPER" and st.whisperName or d.label))
    if paint then paint() end
    return
  end
  if d.needsClick then
    st.sending = false
    setStatus(string.format("Sent %d of %d. Press Send for the next part.", st.idx, #st.parts))
  else
    st.sending = true
    setStatus(string.format("Sending %d of %d...", st.idx, #st.parts))
    scheduleNext(ns.Share_Gap(msg))
  end
  if paint then paint() end
end

local function onSend()
  if st.sending then return end
  local d = currentDest()
  if not d then setStatus("Pick where to send it.") return end
  st.dests = ns.Share_Destinations(snapshot())
  d = currentDest()
  if not d or not d.enabled then
    setStatus((d and d.why) or "That chat is not available now.")
    if paint then paint() end
    return
  end
  if d.needsName then
    local name = ns.Share_ValidName(D.name and D.name:GetText() or "")
    if not name then setStatus("Type the player name to whisper (Name or Name-Realm).") return end
    st.whisperName = name
  end
  if #st.parts == 0 then setStatus("Nothing to send.") return end
  if st.info and st.info.tooMany then
    setStatus(string.format("That is %d messages; share a section or a selection (max %d).", #st.parts, ns.SHARE_MAX_PARTS))
    return
  end
  if st.idx >= #st.parts then st.idx = 0 end
  sendNext(true)
end

local function onCancel()
  if st.sending then
    stopSending(string.format("Canceled. Sent %d of %d.", st.idx, #st.parts))
    return
  end
  if D.frame then D.frame:Hide() end
end

-- ---- painting ----

local function btnLabel()
  local n = #st.parts
  if st.sending then return "Sending..." end
  if n <= 1 then return "Send" end
  if st.idx > 0 and st.idx < n then return string.format("Send part %d of %d", st.idx + 1, n) end
  local d = currentDest()
  if d and d.needsClick then return string.format("Send part 1 of %d", n) end
  return string.format("Send all %d", n)
end

paint = function()
  if not D.frame then return end
  -- sources
  for i = 1, #SOURCES do
    local b = D.src[i]
    local key = SOURCES[i].key
    local avail = true
    if key == "chain" then avail = st.chainId ~= nil end
    if key == "selection" then avail = st.sel ~= nil and st.sel.text == (api.getText and api.getText() or "") end
    b:SetShown(key ~= "chain" or avail)
    if b.SetEnabled then b:SetEnabled(avail) end
    if b.fpnSel then b.fpnSel:SetShown(st.source == key) end
  end
  -- destinations list
  local rows = D.rows
  local n = #st.dests
  local maxOff = math.max(0, n - #rows)
  if st.listOff > maxOff then st.listOff = maxOff end
  for i = 1, #rows do
    local r = rows[i]
    local d = st.dests[st.listOff + i]
    r.dest = d
    if d then
      r:Show()
      r.txt:SetText(d.label)
      if d.key == st.destKey then
        r.txt:SetTextColor(1, 0.86, 0.36)
        if r.bg.SetColorTexture then r.bg:SetColorTexture(0.22, 0.18, 0.08, 0.95) end
      elseif d.enabled then
        r.txt:SetTextColor(0.9, 0.9, 0.9)
        if r.bg.SetColorTexture then r.bg:SetColorTexture(0.07, 0.07, 0.08, 0.5) end
      else
        r.txt:SetTextColor(0.5, 0.5, 0.5)
        if r.bg.SetColorTexture then r.bg:SetColorTexture(0.05, 0.05, 0.05, 0.4) end
      end
    else
      r:Hide()
    end
  end
  if D.up then D.up:SetShown(st.listOff > 0) end
  if D.down then D.down:SetShown(st.listOff < maxOff) end
  -- whisper row / destination note
  local d = currentDest()
  local whisper = d and d.needsName
  D.nameLabel:SetShown(whisper)
  D.name:SetShown(whisper)
  local db = getDB()
  local recent = db and db.shareRecent or {}
  local x = 0
  local room = D.recentRoom or 120
  for i = 1, #D.recent do
    local rb = D.recent[i]
    local nm = recent[i]
    if whisper and nm then
      rb:SetText(nm)
      local tw = tonumber(safe(rb.GetTextWidth and rb:GetTextWidth())) or (#nm * 7)
      local w = math.ceil(tw) + 16
      if w < 40 then w = 40 end
      if x + w <= room then
        rb:SetWidth(w)
        rb:ClearAllPoints()
        rb:SetPoint("LEFT", D.name, "RIGHT", 6 + x, 0)
        rb.fpnName = nm
        rb:Show()
        x = x + w + 4
      else
        rb:Hide()
      end
    else
      rb:Hide()
    end
  end
  local note = ""
  if d and not whisper then
    if not d.enabled then note = d.why or ""
    elseif d.needsClick then note = d.label .. ": one click per part (the game asks for a click)."
    elseif d.plainOnly then note = "Battle.net: links go as plain names."
    elseif d.note then note = d.note end
  elseif not d then
    note = "Pick where to send it."
  end
  D.destNote:SetShown(not whisper)
  D.destNote:SetText(note)
  -- preview
  local n2 = #st.parts
  if n2 == 0 then
    D.previewTitle:SetText("Preview: nothing to send")
    D.preview:SetText(st.source == "selection" and "Drag over text in the note (or Select All) first." or "")
  else
    D.previewTitle:SetText(string.format("Preview: %d %s", n2, n2 == 1 and "message" or "messages"))
    D.preview:SetText(table.concat(st.parts, "\n\n"))
  end
  if D.previewChild and D.preview.GetStringHeight then
    local measured = tonumber(D.preview:GetStringHeight()) or 0
    local body = D.preview.GetText and D.preview:GetText() or ""
    local lines = 1
    if type(body) == "string" and body ~= "" then
      for _ in body:gmatch("\n") do lines = lines + 1 end
    end
    local floorH = lines * 12
    if floorH > measured then measured = floorH end
    D.previewChild:SetHeight(math.max(20, measured + 8))
    -- 0.20.1 audit: refresh the preview scroll range after the child grows.
    if D.pv and D.pv.UpdateScrollChildRect then
      pcall(D.pv.UpdateScrollChildRect, D.pv)
    end
  end
  D.send:SetText(btnLabel())
  if D.send.SetEnabled then D.send:SetEnabled(not st.sending and n2 > 0 and d ~= nil and d.enabled == true) end
  D.cancel:SetText(st.sending and "Stop" or "Close")
end

local function refresh()
  st.dests = ns.Share_Destinations(snapshot())
  if not currentDest() then
    local db = getDB()
    local want = db and db.shareLast
    for i = 1, #st.dests do
      if st.dests[i].key == want and st.dests[i].enabled then st.destKey = want end
    end
    if not currentDest() then
      for i = 1, #st.dests do
        if st.dests[i].enabled and not st.dests[i].needsClick and not st.dests[i].needsName then
          st.destKey = st.dests[i].key
          break
        end
      end
      if not currentDest() then st.destKey = "WHISPER" end
    end
  end
  rebuildParts()
  if not st.sending then
    st.idx = 0
    local d = currentDest()
    local n = #st.parts
    if n == 0 then setStatus("")
    else
      setStatus(string.format("To %s: %d %s.", d and d.label or "?", n, n == 1 and "message" or "messages"))
    end
  end
  paint()
end

-- ---- build ----

local function mkFs(parent, font, r, g, b)
  local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontHighlightSmall")
  if fs.SetFontObject and _G[font or "GameFontHighlightSmall"] then fs:SetFontObject(_G[font or "GameFontHighlightSmall"]) end
  if r then fs:SetTextColor(r, g, b) end
  fs:SetJustifyH("LEFT")
  return fs
end

local function mkBtn(parent, w, h, label, onClick)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, h)
  b:SetText(label)
  b:SetScript("OnClick", onClick)
  return b
end

function ns.Share_Build(hooks)
  if hooks then api = hooks end
  if D.frame then return D.frame end
  local f = CreateFrame("Frame", "ForeverPriceNotesShare", UIParent, BackdropTemplateMixin and "BackdropTemplate" or nil)
  D.frame = f
  f:SetSize(W, H)
  f:SetPoint("CENTER", UIParent, "CENTER", 0, 40)
  f:SetFrameStrata("DIALOG")
  f:EnableMouse(true)
  f:SetMovable(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", function(self) self:StartMoving() end)
  f:SetScript("OnDragStop", function(self) self:StopMovingOrSizing() end)
  f:SetClampedToScreen(true)
  f:Hide()
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  if bg.SetColorTexture then bg:SetColorTexture(0.05, 0.05, 0.06, 0.97) end
  if UISpecialFrames then table.insert(UISpecialFrames, "ForeverPriceNotesShare") end
  f:SetScript("OnHide", function()
    if st.sending then stopSending(string.format("Canceled. Sent %d of %d.", st.idx, #st.parts)) end
  end)

  local title = mkFs(f, "GameFontNormal")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -10)
  title:SetText("Share to chat")
  D.title = title
  local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
  close:SetScript("OnClick", function() f:Hide() end)

  local srcLabel = mkFs(f, "GameFontNormalSmall")
  srcLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -40)
  srcLabel:SetText("Share:")
  D.src = {}
  for i = 1, #SOURCES do
    local key = SOURCES[i].key
    local b = mkBtn(f, 100, 20, SOURCES[i].label, function()
      st.source = key
      refresh()
    end)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 64 + (i - 1) * 104, -36)
    local mark = b:CreateTexture(nil, "OVERLAY")
    mark:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 4, 1)
    mark:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT", -4, 1)
    mark:SetHeight(2)
    if mark.SetColorTexture then mark:SetColorTexture(1, 0.82, 0.2, 1) end
    b.fpnSel = mark
    D.src[i] = b
  end

  local toLabel = mkFs(f, "GameFontNormalSmall")
  toLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -68)
  toLabel:SetText("Send to:")
  local list = CreateFrame("Frame", nil, f)
  list:SetPoint("TOPLEFT", f, "TOPLEFT", 12, -84)
  list:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 48)
  list:SetWidth(LIST_W)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    st.listOff = math.max(0, st.listOff - delta * 3)
    paint()
  end)
  D.list = list
  D.rows = {}
  local nRows = math.floor((H - 84 - 48) / ROW_H)
  for i = 1, nRows do
    local r = CreateFrame("Button", nil, list)
    r:SetHeight(ROW_H - 1)
    r:SetPoint("TOPLEFT", list, "TOPLEFT", 0, -((i - 1) * ROW_H))
    r:SetPoint("TOPRIGHT", list, "TOPRIGHT", -20, -((i - 1) * ROW_H))
    r.bg = r:CreateTexture(nil, "BACKGROUND")
    r.bg:SetAllPoints()
    r.txt = mkFs(r, "GameFontHighlightSmall")
    r.txt:SetPoint("LEFT", r, "LEFT", 4, 0)
    r.txt:SetPoint("RIGHT", r, "RIGHT", -4, 0)
    r.txt:SetWordWrap(false)
    r:SetScript("OnClick", function(self)
      if st.sending or not self.dest then return end
      st.destKey = self.dest.key
      local db = getDB()
      if db and not self.dest.key:find("^BN:") then db.shareLast = self.dest.key end
      refresh()
    end)
    r:SetScript("OnEnter", function(self)
      local d = self.dest
      if not d or not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(d.label)
      if not d.enabled and d.why then GameTooltip:AddLine(d.why, 1, 0.5, 0.5, true) end
      if d.note then GameTooltip:AddLine(d.note, 0.8, 0.8, 0.8, true) end
      GameTooltip:Show()
    end)
    r:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    D.rows[i] = r
  end
  local up = mkBtn(list, 18, 18, "^", function() st.listOff = math.max(0, st.listOff - 3); paint() end)
  up:SetPoint("TOPRIGHT", list, "TOPRIGHT", 0, 0)
  D.up = up
  local down = mkBtn(list, 18, 18, "v", function() st.listOff = st.listOff + 3; paint() end)
  down:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", 0, 0)
  D.down = down

  -- right column
  local rx = 12 + LIST_W + 14
  local rw = W - rx - 12
  D.nameLabel = mkFs(f, "GameFontNormalSmall")
  D.nameLabel:SetPoint("TOPLEFT", f, "TOPLEFT", rx, -68)
  D.nameLabel:SetText("Name:")
  local name = CreateFrame("EditBox", "ForeverPriceNotesShareName", f, "InputBoxTemplate")
  name:SetSize(130, 20)
  name:SetPoint("TOPLEFT", f, "TOPLEFT", rx + 44, -64)
  name:SetAutoFocus(false)
  name:SetMaxLetters(60)
  name:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  name:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  D.name = name
  D.recent = {}
  D.recentRoom = rw - 44 - 130 - 6
  for i = 1, 4 do
    local rb = mkBtn(f, 60, 20, "", function(self)
      if self.fpnName then name:SetText(self.fpnName) end
    end)
    rb:Hide()
    D.recent[i] = rb
  end
  D.destNote = mkFs(f, "GameFontDisableSmall", 0.75, 0.75, 0.75)
  D.destNote:SetPoint("TOPLEFT", f, "TOPLEFT", rx, -70)
  D.destNote:SetPoint("TOPRIGHT", f, "TOPRIGHT", -12, -70)
  D.destNote:SetWordWrap(false)

  D.previewTitle = mkFs(f, "GameFontNormalSmall")
  D.previewTitle:SetPoint("TOPLEFT", f, "TOPLEFT", rx, -96)
  local pv = CreateFrame("ScrollFrame", "ForeverPriceNotesSharePreview", f, "UIPanelScrollFrameTemplate")
  pv:SetPoint("TOPLEFT", f, "TOPLEFT", rx, -112)
  pv:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12 - 22, 48)
  local pbg = f:CreateTexture(nil, "BACKGROUND", nil, 1)
  pbg:SetPoint("TOPLEFT", pv, "TOPLEFT", -2, 2)
  pbg:SetPoint("BOTTOMRIGHT", pv, "BOTTOMRIGHT", 22, -2)
  if pbg.SetColorTexture then pbg:SetColorTexture(0.1, 0.1, 0.12, 0.9) end
  local child = CreateFrame("Frame", nil, pv)
  child:SetSize(rw - 22, 20)
  if pv.SetScrollChild then pv:SetScrollChild(child) end
  D.previewChild = child
  local pt = mkFs(child, "GameFontHighlightSmall")
  pt:SetPoint("TOPLEFT", child, "TOPLEFT", 4, -4)
  pt:SetWidth(rw - 22 - 8)
  pt:SetJustifyV("TOP")
  pt:SetWordWrap(true)
  D.preview = pt
  D.pv = pv

  D.cancel = mkBtn(f, 80, 22, "Close", onCancel)
  D.cancel:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -12, 14)
  D.send = mkBtn(f, 150, 22, "Send", onSend)
  D.send:SetPoint("RIGHT", D.cancel, "LEFT", -8, 0)
  D.status = mkFs(f, "GameFontHighlightSmall", 0.9, 0.85, 0.6)
  D.status:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 12, 10)
  D.status:SetPoint("RIGHT", D.send, "LEFT", -8, 0)
  D.status:SetHeight(30)
  D.status:SetJustifyV("MIDDLE")
  D.status:SetWordWrap(true)
  return f
end

-- Remember the player's own selection in the note (drag or Select All).
function ns.Share_NoteSelection(text, a, b)
  if type(text) ~= "string" then st.sel = nil return end
  a, b = tonumber(a), tonumber(b)
  if not a or not b or a == b then st.sel = nil return end
  if b < a then a, b = b, a end
  if b < 0 then b = #text end
  st.sel = { text = text, a = a, b = b }
end

-- opts: { source = "note"|"section"|"selection"|"chain", questId = n }
function ns.Share_Open(opts)
  opts = opts or {}
  if not D.frame then ns.Share_Build() end
  if st.sending then D.frame:Show(); if ns.RaiseMenu then ns.RaiseMenu(D.frame) end; return end
  st.chainId = tonumber(opts.questId)
  local text = api.getText and api.getText() or ""
  if opts.source then
    st.source = opts.source
  elseif st.sel and st.sel.text == text then
    st.source = "selection"
  else
    st.source = "note"
  end
  if st.source == "chain" and not st.chainId then st.source = "note" end
  st.listOff = 0
  D.frame:Show()
  if ns.RaiseMenu then ns.RaiseMenu(D.frame) end
  refresh()
end

function ns.Share_IsShown() return D.frame ~= nil and D.frame:IsShown() end
function ns.Share_IsSending() return st.sending == true end

-- Test hooks (kit sims only read these).
ns._Share = { st = st, D = D, refresh = refresh, send = onSend, cancel = onCancel }
