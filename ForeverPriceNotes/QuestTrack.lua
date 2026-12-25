-- QuestTrack.lua (0.3.33): "Track quest" inside a note (Tim, t6477u/t6478u).
--
-- A separate rendered block docked in the notes column under the typed text
-- (it replaces the old "Linked quests" cards and keeps the same saved list,
-- tab.linkedQuests). It lists every tracked quest with live objectives:
--   [12] The Defias Brotherhood                 Ready to turn in [Untrack]
--      v  Defias Thug slain                                      15/15
--         Linen Cloth                                              6/10
-- Why a separate block and not text in the note: the block never calls
-- SetText on the note box and never touches tab.text, so typing, the
-- addon's undo/redo history, Calc mats and the saved note can't be broken
-- by a live update, and there is no marked region the player could
-- half-delete (lessons 9, 13, 47). Live updates only repaint FontStrings.
--
-- Objectives come from the quest log the same way Forever's own Vanilla
-- quest log and quest watch read them (GetQuestLogTitle +
-- GetNumQuestLeaderBoards + GetQuestLogLeaderBoard), with
-- C_QuestLog.GetQuestObjectives as a fallback, and from QuestDB (names
-- only; item counts from your bags) when the quest is not in the log.
-- Updates: QUEST_LOG_UPDATE, UNIT_QUEST_LOG_CHANGED, BAG_UPDATE(_DELAYED),
-- QUEST_ACCEPTED / QUEST_REMOVED / QUEST_TURNED_IN, throttled to 0.3 s.
local _, ns = ...

local THROTTLE = 0.3
local CHECK_TEX = "Interface\\Buttons\\UI-CheckBox-Check"
local BOX_TEX = "Interface\\Buttons\\UI-CheckBox-Up"

local api
local T = {}            -- frames
local model, rows = {}, {}
local plan = { h = 0, visible = 0 }
local offset = 0
local lastH = 0
local pending, accum = false, 0
local pickerRows, pickerOffset = {}, 0

-- ---------------------------------------------------------------- helpers
local function isSecret(v)
  return issecretvalue ~= nil and issecretvalue(v) == true
end

local function plain(v)
  if isSecret(v) then return nil end
  return v
end

local function pcm(f, ...)
  if type(f) ~= "function" then return nil end
  local r = { pcall(f, ...) }
  if not r[1] then return nil end
  for i = 2, #r do r[i] = plain(r[i]) end
  return unpack(r, 2)
end

local function fill(tex, r, g, b, a)
  if not tex then return end
  if api and api.fillColor then
    api.fillColor(tex, r, g, b, a)
  elseif tex.SetColorTexture then
    tex:SetColorTexture(r, g, b, a or 1)
  end
end

local function db() return api and api.getDB and api.getDB() or nil end
local function curTab() return api and api.getTab and api.getTab() or nil end
local function say(msg) if api and api.say then api.say(msg) end end

local function otherViewShown()
  if api and api.questsShown and api.questsShown() then return true end
  if api and api.sessionsShown and api.sessionsShown() then return true end
  return false
end

local function trackedIds()
  local tab = curTab()
  if not tab or not ns.Quest_LinkedIds then return {}, nil end
  return ns.Quest_LinkedIds(db(), tab.id), tab
end

local function mkFs(parent, fontName, r, g, b)
  local fs = parent:CreateFontString(nil, "OVERLAY", fontName or "GameFontHighlightSmall")
  if r and fs.SetTextColor then fs:SetTextColor(r, g, b, 1) end
  fs:SetJustifyH("LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end

local function mkBtn(parent, w, h, label, onClick, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints(b)
  fill(b.bg, 0.18, 0.22, 0.3, 1)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  fill(hl, 1, 1, 1, 0.12)
  b.label = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  b.label:SetPoint("CENTER")
  b.label:SetText(label)
  b:SetScript("OnClick", onClick)
  if tip then
    b:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      GameTooltip:SetText(tip)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  end
  return b
end

local function textW(fs, s)
  if not fs then return 0 end
  fs:SetText(s or "")
  local w = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
  return tonumber(w) or 0
end

-- ---------------------------------------------------------------- live data
-- Quest log entries: Forever's Vanilla quest log path first (verified in the
-- Forever UI source), C_QuestLog second.
function ns.QuestTrack_ReadLog()
  local list, byId = {}, {}
  local n = pcm(GetNumQuestLogEntries)
  n = tonumber(n)
  if n and type(GetQuestLogTitle) == "function" then
    if n > 200 then n = 200 end
    for i = 1, n do
      local title, level, _, isHeader, isCollapsed, isComplete, _, qid = pcm(GetQuestLogTitle, i)
      qid = tonumber(qid)
      if isHeader and isCollapsed then list.collapsed = (list.collapsed or 0) + 1 end
      if not isHeader and qid and type(title) == "string" then
        local e = { id = qid, title = title, level = tonumber(level), logIndex = i,
          complete = isComplete == 1 or isComplete == true, failed = isComplete == -1 }
        list[#list + 1] = e
        byId[qid] = e
      end
    end
  elseif C_QuestLog and C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetInfo then
    n = tonumber((pcm(C_QuestLog.GetNumQuestLogEntries))) or 0
    if n > 200 then n = 200 end
    for i = 1, n do
      local info = pcm(C_QuestLog.GetInfo, i)
      if type(info) == "table" then
        local qid = tonumber(plain(info.questID))
        local title = plain(info.title)
        if not plain(info.isHeader) and qid and type(title) == "string" then
          local e = { id = qid, title = title, level = tonumber(plain(info.level)), logIndex = i }
          e.complete = (pcm(C_QuestLog.IsComplete, qid)) == true
          e.failed = plain(info.isFailed) == true
          list[#list + 1] = e
          byId[qid] = e
        end
      end
    end
  end
  return list, byId
end

local function readObjectives(e)
  local out = {}
  local nb = e.logIndex and tonumber((pcm(GetNumQuestLeaderBoards, e.logIndex))) or nil
  if nb and nb > 0 and type(GetQuestLogLeaderBoard) == "function" then
    for j = 1, math.min(nb, 20) do
      local text, typ, fin = pcm(GetQuestLogLeaderBoard, j, e.logIndex)
      out[#out + 1] = { text = text, type = typ, finished = fin }
    end
    return out
  end
  if C_QuestLog and C_QuestLog.GetQuestObjectives then
    local objs = pcm(C_QuestLog.GetQuestObjectives, e.id)
    if type(objs) == "table" then
      for j = 1, math.min(#objs, 20) do
        local o = objs[j]
        if type(o) == "table" then
          out[#out + 1] = {
            text = plain(o.text), type = plain(o.type), finished = plain(o.finished) == true,
            have = tonumber(plain(o.numFulfilled)), need = tonumber(plain(o.numRequired)),
          }
        end
      end
    end
  end
  return out
end

local function itemCount(id)
  local n
  if C_Item and C_Item.GetItemCount then n = pcm(C_Item.GetItemCount, id) end
  if n == nil and type(GetItemCount) == "function" then n = pcm(GetItemCount, id) end
  return tonumber(n)
end

local function itemName(id)
  local name = ns.lookupItemName and ns.lookupItemName(id) or nil
  if not name and ns.calcResolvedNames then name = ns.calcResolvedNames[id] end
  if not name and ns.requestItemName then ns.requestItemName(id) end
  return name
end

-- A quest under a collapsed zone header is not in the numbered log; ask by
-- quest ID instead (C_QuestLog.IsOnQuest + GetQuestObjectives).
local function byIdInfo(id)
  if not (C_QuestLog and C_QuestLog.IsOnQuest) then return nil end
  if pcm(C_QuestLog.IsOnQuest, id) ~= true then return nil end
  local objs = readObjectives({ id = id, logIndex = nil })
  local title
  if C_QuestLog.GetTitleForQuestID then title = pcm(C_QuestLog.GetTitleForQuestID, id) end
  local complete = C_QuestLog.IsComplete and pcm(C_QuestLog.IsComplete, id) == true or false
  return { title = type(title) == "string" and title or nil, complete = complete, objectives = objs }
end

local function liveSource()
  local _, byId = ns.QuestTrack_ReadLog()
  return {
    logInfo = function(id)
      local e = byId[id]
      if not e then return byIdInfo(id) end
      return { title = e.title, level = e.level, complete = e.complete, failed = e.failed,
        objectives = readObjectives(e) }
    end,
    questDB = function(id)
      if ns.Quest_IsLoaded and ns.Quest_IsLoaded() and ns.Quest_Get then return ns.Quest_Get(id) end
      return nil
    end,
    isCompleted = function(id) return ns.Quest_IsCompleted and ns.Quest_IsCompleted(id) or false end,
    itemCount = itemCount,
    itemName = itemName,
    levelLabel = function(id, level)
      if not level then return nil end
      local tagId = ns.Quest_GetTag and ns.Quest_GetTag(id, true) or nil
      if ns.Quest_LevelLabel then return ns.Quest_LevelLabel(level, tagId) end
      return "[" .. level .. "]"
    end,
  }
end

-- ---------------------------------------------------------------- block
local function collapsed()
  local d = db()
  return d and d.questTrackCollapsed == true or false
end

local function rowTooltip(self)
  if not GameTooltip or not self.data then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  local r = self.data
  if r.kind == "quest" then
    local m
    for i = 1, #model do if model[i].id == r.qid then m = model[i] break end end
    local lines = ns.QT_QuestTooltip(m)
    GameTooltip:SetText(lines[1] or r.text, 1, 0.82, 0)
    for i = 2, #lines do GameTooltip:AddLine(lines[i], 0.9, 0.9, 0.9, true) end
  else
    GameTooltip:SetText(r.text, 1, 1, 1, 1, true)
    if r.count and r.count ~= "" then GameTooltip:AddLine(r.count, 0.8, 0.8, 0.8) end
  end
  GameTooltip:Show()
end

local function makeRow(i)
  local b = CreateFrame("Button", nil, T.list)
  b:SetHeight(ns.QT_ROW_H)
  b.hl = b:CreateTexture(nil, "HIGHLIGHT")
  b.hl:SetAllPoints(b)
  fill(b.hl, 1, 1, 1, 0.06)
  b.icon = b:CreateTexture(nil, "ARTWORK")
  b.icon:SetSize(ns.QT_ICON_W, ns.QT_ICON_W)
  b.name = mkFs(b, "GameFontHighlightSmall")
  b.right = mkFs(b, "GameFontHighlightSmall")
  b.right:SetJustifyH("RIGHT")
  b.un = mkBtn(b, ns.QT_UNTRACK_W, 14, "Untrack", function(self)
    local r = self:GetParent().data
    if r and r.qid then ns.QuestTrack_Untrack(r.qid) end
  end, "Stop tracking this quest in this note")
  b:SetScript("OnEnter", rowTooltip)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:SetScript("OnClick", function(self)
    local r = self.data
    if r and r.qid and ns.Quests_OpenTo then ns.Quests_OpenTo(r.qid) end
  end)
  T.rows[i] = b
  return b
end

local function paintRows()
  if not T.panel then return end
  local n = plan.visible or 0
  local maxOff = math.max(0, #rows - n)
  if offset > maxOff then offset = maxOff end
  if offset < 0 then offset = 0 end
  local gutter = plan.slider and (ns.LAYOUT_SCROLL_GUTTER or 22) or 0
  if T.slider then
    T.slider:SetMinMaxValues(0, maxOff)
    if plan.slider and maxOff > 0 then T.slider:Show() else T.slider:Hide() end
    if math.floor((T.slider:GetValue() or 0) + 0.5) ~= offset then T.slider:SetValue(offset) end
  end
  local w = tonumber(T.list:GetWidth()) or 0
  for i = 1, math.max(#T.rows, n) do
    local b = T.rows[i] or (i <= n and makeRow(i)) or nil
    if b then
      local r = (i <= n) and rows[offset + i] or nil
      b.data = r
      if r then
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", T.list, "TOPLEFT", 0, -(i - 1) * ns.QT_ROW_H)
        b:SetPoint("TOPRIGHT", T.list, "TOPRIGHT", 0, -(i - 1) * ns.QT_ROW_H)
        local rightText = (r.kind == "quest") and (r.statusText or "") or (r.count or "")
        local rw = textW(b.right, rightText)
        local c = ns.QT_RowColumns(w, r.kind, rw, rw, gutter)
        -- Narrow block: the quest name keeps the room, the status gets short
        -- ("Ready", "Not in log"); the row tooltip has the full status.
        if r.kind == "quest" and rightText ~= "" and c.nameW < ns.QT_NAME_MIN_W then
          rightText = ns.QT_StatusText(r.status, true)
          rw = textW(b.right, rightText)
          c = ns.QT_RowColumns(w, r.kind, rw, rw, gutter)
        end
        b.name:ClearAllPoints()
        b.name:SetPoint("LEFT", b, "LEFT", c.nameX, 0)
        b.name:SetWidth(math.max(1, c.nameW))
        b.name:SetText(r.text or "")
        b.right:ClearAllPoints()
        if (c.rightW or 0) > 0 then
          b.right:SetPoint("LEFT", b, "LEFT", c.rightX, 0)
          b.right:SetWidth(c.rightW)
          b.right:SetText(rightText)
          b.right:Show()
        else
          b.right:SetText("")
          b.right:Hide()
        end
        if r.kind == "quest" then
          b.icon:Hide()
          b.un:ClearAllPoints()
          b.un:SetPoint("LEFT", b, "LEFT", c.btnX, 0)
          b.un:Show()
          if r.status == "ready" then
            b.name:SetTextColor(0.35, 1, 0.35, 1)
            b.right:SetTextColor(0.35, 1, 0.35, 1)
          elseif r.status == "done" or r.status == "failed" then
            b.name:SetTextColor(0.6, 0.6, 0.6, 1)
            b.right:SetTextColor(0.6, 0.6, 0.6, 1)
          else
            b.name:SetTextColor(1, 0.82, 0, 1)
            b.right:SetTextColor(0.7, 0.7, 0.7, 1)
          end
        else
          b.un:Hide()
          b.icon:ClearAllPoints()
          b.icon:SetPoint("LEFT", b, "LEFT", c.iconX or 6, 0)
          if r.kind == "obj" and r.done then
            b.icon:SetTexture(CHECK_TEX)
            b.icon:Show()
            b.name:SetTextColor(0.55, 0.55, 0.55, 1)
            b.right:SetTextColor(0.35, 1, 0.35, 1)
          elseif r.kind == "obj" then
            b.icon:Hide()
            b.name:SetTextColor(0.95, 0.95, 0.95, 1)
            b.right:SetTextColor(1, 1, 1, 1)
          else
            b.icon:Hide()
            b.name:SetTextColor(0.6, 0.6, 0.6, 1)
          end
        end
        b:Show()
      else
        b:Hide()
      end
    end
  end
end

local function rebuild()
  local ids = trackedIds()
  if #ids == 0 then
    model, rows = {}, {}
    return 0
  end
  if ns.Quest_IsLoaded and not ns.Quest_IsLoaded() and ns.Quest_EnsureLoaded then
    ns.Quest_EnsureLoaded()
  end
  model = ns.QT_BuildModel(ids, liveSource())
  rows = ns.QT_Rows(model, collapsed())
  return #ids
end

local function paintHeader()
  if not T.panel then return end
  local n = #model
  local w = tonumber(T.title:GetWidth()) or 0
  T.title:SetText(ns.QT_HeaderTitle(n, w, function(t) return textW(T.title, t) end))
  T.hideBtn.label:SetText(collapsed() and "Show" or "Hide")
end

-- Called by Core's layout with the notes column: left/right insets, the
-- footer height and the top of the notes area. Returns the block height.
function ns.Linked_Layout(left, right, bottom, notesTop)
  if not T.panel or not api then return 0 end
  local win = api.getWin and api.getWin()
  if otherViewShown() or not win then
    T.panel:Hide()
    if ns.QuestTrack_ClosePicker then ns.QuestTrack_ClosePicker("view") end
    lastH = 0
    return 0
  end
  local n = rebuild()
  if n == 0 then
    T.panel:Hide()
    lastH = 0
    return 0
  end
  local winH = tonumber(win:GetHeight()) or 0
  local availH = winH - (tonumber(notesTop) or 0) - (tonumber(bottom) or 42)
  plan = ns.QT_Plan(#rows, availH, collapsed())
  T.panel:ClearAllPoints()
  T.panel:SetPoint("BOTTOMLEFT", win, "BOTTOMLEFT", left, bottom)
  T.panel:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -right, bottom)
  T.panel:SetHeight(plan.h)
  T.panel:Show()
  if plan.collapsed then T.list:Hide() else T.list:Show() end
  paintHeader()
  paintRows()
  lastH = plan.h
  return plan.h
end

-- Repaint after a game event. Relayout (via Core) only when the height
-- changes; otherwise just repaint rows. Never touches the note text.
function ns.Linked_Refresh()
  if not T.panel or not api then return 0 end
  if otherViewShown() then
    T.panel:Hide()
    return 0
  end
  local n = rebuild()
  local wantH = 0
  if n > 0 then
    local win = api.getWin and api.getWin()
    local winH = win and tonumber(win:GetHeight()) or 0
    local notesTop = api.getNotesTop and api.getNotesTop() or 0
    wantH = ns.QT_Plan(#rows, winH - notesTop - 42, collapsed()).h
  end
  if wantH ~= lastH or (n > 0) ~= T.panel:IsShown() then
    if api.layout then api.layout() end
    return lastH
  end
  if n > 0 then
    paintHeader()
    paintRows()
  end
  if T.picker and T.picker:IsShown() and ns.QuestTrack_PaintPicker then ns.QuestTrack_PaintPicker() end
  return lastH
end

function ns.QuestTrack_Track(qid)
  local tab = curTab()
  if not tab or not ns.Quest_LinkToNote then return false end
  local ok, err = ns.Quest_LinkToNote(db(), tab.id, qid)
  if not ok then
    if err then say(err) end
    return false
  end
  ns.Linked_Refresh()
  if ns.Quests_OnTrackChanged then ns.Quests_OnTrackChanged() end
  return true
end

function ns.QuestTrack_Untrack(qid)
  local tab = curTab()
  if not tab or not ns.Quest_UnlinkFromNote then return false end
  ns.Quest_UnlinkFromNote(db(), tab.id, qid)
  if GameTooltip then GameTooltip:Hide() end
  ns.Linked_Refresh()
  if ns.Quests_OnTrackChanged then ns.Quests_OnTrackChanged() end
  return true
end

function ns.QuestTrack_IsTracked(qid)
  local ids = trackedIds()
  for i = 1, #ids do if ids[i] == qid then return true end end
  return false
end

-- ---------------------------------------------------------------- picker
local function pickerTracked()
  local set = {}
  local ids = trackedIds()
  for i = 1, #ids do set[ids[i]] = true end
  return set
end

function ns.QuestTrack_PaintPicker()
  local P = T.picker
  if not P then return end
  local list = ns.QuestTrack_ReadLog()
  pickerRows = ns.QT_PickerRows(list, pickerTracked())
  local n = #P.rows
  -- Height follows the log (3..14 rows) so a short log has no empty box.
  local shownN = math.max(3, math.min(n, #pickerRows))
  P:SetHeight(40 + shownN * ns.QT_ROW_H + 32)
  P.listFrame:SetHeight(shownN * ns.QT_ROW_H)
  local maxOff = math.max(0, #pickerRows - n)
  if pickerOffset > maxOff then pickerOffset = maxOff end
  P.slider:SetMinMaxValues(0, maxOff)
  if maxOff > 0 then P.slider:Show() else P.slider:Hide() end
  if math.floor((P.slider:GetValue() or 0) + 0.5) ~= pickerOffset then P.slider:SetValue(pickerOffset) end
  P.title:SetText("Track quests in this note")
  if (list.collapsed or 0) > 0 then
    P.hint:SetText("Collapsed log zones are not listed.")
  else
    P.hint:SetText("Click a quest to track or untrack it.")
  end
  if #pickerRows == 0 then
    P.empty:SetText("Your quest log is empty. Use the Quests tab to track any quest.")
    P.empty:Show()
  else
    P.empty:Hide()
  end
  local w = tonumber(P.listFrame:GetWidth()) or 0
  local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
  for i = 1, n do
    local b = P.rows[i]
    local r = pickerRows[pickerOffset + i]
    b.data = r
    if r then
      local rt = r.complete and "Ready" or ""
      local rw = textW(b.right, rt)
      b.right:ClearAllPoints()
      b.right:SetPoint("RIGHT", b, "RIGHT", -(gutter + 4), 0)
      b.right:SetWidth(math.max(1, math.ceil(rw)))
      b.right:SetText(rt)
      b.name:ClearAllPoints()
      b.name:SetPoint("LEFT", b, "LEFT", 6 + ns.QT_ICON_W + 6, 0)
      local nameW = w - (6 + ns.QT_ICON_W + 6) - (gutter + 4) - (rw > 0 and (math.ceil(rw) + 6) or 0)
      b.name:SetWidth(math.max(1, nameW))
      b.name:SetText(r.text)
      b.icon:SetTexture(r.tracked and CHECK_TEX or BOX_TEX)
      if r.tracked then b.name:SetTextColor(0.35, 1, 0.35, 1) else b.name:SetTextColor(1, 1, 1, 1) end
      b:Show()
    else
      b:Hide()
    end
  end
  P.count:SetText(#trackedIds() .. " tracked")
end

function ns.QuestTrack_ClosePicker(why)
  local P = T.picker
  if not P then return end
  if P:IsShown() then P:Hide() end
  if P.dismiss then pcall(P.dismiss.UnregisterEvent, P.dismiss, "GLOBAL_MOUSE_DOWN") end
  P.closedBy = why
end

function ns.QuestTrack_OpenPicker(anchor)
  local P = T.picker
  if not P or otherViewShown() then return end
  local win = api and api.getWin and api.getWin()
  local winW = win and tonumber(win:GetWidth()) or 400
  local w = math.max(220, math.min(340, winW - 20))
  P:SetWidth(w)
  P:ClearAllPoints()
  if anchor then
    -- Left-aligned under the button; shifted left so it stays inside the
    -- Notes window when the button sits near the right edge.
    local dx = 0
    local aL = anchor.GetLeft and tonumber(anchor:GetLeft())
    local wR = win and win.GetRight and tonumber(win:GetRight())
    if aL and wR and aL + w > wR - 6 then dx = (wR - 6) - (aL + w) end
    P:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", dx, -2)
  elseif win then
    P:SetPoint("CENTER", win, "CENTER", 0, 0)
  end
  P.anchor = anchor
  pickerOffset = 0
  P:Show()
  if ns.RaiseMenu then ns.RaiseMenu(P) end
  ns.QuestTrack_PaintPicker()
  if P.dismiss then pcall(P.dismiss.RegisterEvent, P.dismiss, "GLOBAL_MOUSE_DOWN") end
end

function ns.QuestTrack_TogglePicker(anchor)
  if T.picker and T.picker:IsShown() then
    ns.QuestTrack_ClosePicker("toggle")
  else
    ns.QuestTrack_OpenPicker(anchor)
  end
end

function ns.QuestTrack_PickerShown()
  return T.picker ~= nil and T.picker:IsShown() == true
end

local function buildPicker(win)
  local rowsN = ns.QT_PICKER_ROWS
  local P = CreateFrame("Frame", "ForeverPriceNotesQuestPicker", win)
  P:Hide()
  P:SetFrameStrata("DIALOG")
  if P.SetToplevel then P:SetToplevel(true) end
  if P.SetClampedToScreen then P:SetClampedToScreen(true) end
  P:EnableMouse(true)
  P:SetHeight(26 + 16 + rowsN * ns.QT_ROW_H + 30)
  P:SetWidth(320)
  P.bg = P:CreateTexture(nil, "BACKGROUND")
  P.bg:SetAllPoints(P)
  fill(P.bg, 0.05, 0.05, 0.07, 0.98)
  P.edge = P:CreateTexture(nil, "BORDER")
  P.edge:SetPoint("TOPLEFT", P, "TOPLEFT", 0, 0)
  P.edge:SetPoint("TOPRIGHT", P, "TOPRIGHT", 0, 0)
  P.edge:SetHeight(2)
  fill(P.edge, 0.95, 0.82, 0.4, 1)
  P.title = mkFs(P, "GameFontNormal", 0.95, 0.82, 0.40)
  P.title:SetPoint("TOPLEFT", P, "TOPLEFT", 8, -6)
  P.title:SetPoint("TOPRIGHT", P, "TOPRIGHT", -8, -6)
  P.hint = mkFs(P, "GameFontDisableSmall", 0.7, 0.7, 0.7)
  P.hint:SetPoint("TOPLEFT", P, "TOPLEFT", 8, -24)
  P.hint:SetPoint("TOPRIGHT", P, "TOPRIGHT", -8, -24)
  P.hint:SetText("Click a quest to track or untrack it.")
  local lf = CreateFrame("Frame", nil, P)
  lf:SetPoint("TOPLEFT", P, "TOPLEFT", 0, -40)
  lf:SetPoint("TOPRIGHT", P, "TOPRIGHT", 0, -40)
  lf:SetHeight(rowsN * ns.QT_ROW_H)
  lf:EnableMouseWheel(true)
  lf:SetScript("OnMouseWheel", function(_, delta)
    local maxOff = math.max(0, #pickerRows - rowsN)
    pickerOffset = math.max(0, math.min(maxOff, pickerOffset - delta * 3))
    ns.QuestTrack_PaintPicker()
  end)
  P.listFrame = lf
  P.rows = {}
  for i = 1, rowsN do
    local b = CreateFrame("Button", nil, lf)
    b:SetHeight(ns.QT_ROW_H)
    b:SetPoint("TOPLEFT", lf, "TOPLEFT", 0, -(i - 1) * ns.QT_ROW_H)
    b:SetPoint("TOPRIGHT", lf, "TOPRIGHT", 0, -(i - 1) * ns.QT_ROW_H)
    b.hl = b:CreateTexture(nil, "HIGHLIGHT")
    b.hl:SetAllPoints(b)
    fill(b.hl, 1, 1, 1, 0.08)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetSize(ns.QT_ICON_W, ns.QT_ICON_W)
    b.icon:SetPoint("LEFT", b, "LEFT", 6, 0)
    b.name = mkFs(b, "GameFontHighlightSmall")
    b.right = mkFs(b, "GameFontHighlightSmall", 0.35, 1, 0.35)
    b.right:SetJustifyH("RIGHT")
    b:SetScript("OnClick", function(self)
      local r = self.data
      if not r then return end
      if ns.QuestTrack_IsTracked(r.id) then
        ns.QuestTrack_Untrack(r.id)
      else
        ns.QuestTrack_Track(r.id)
      end
      ns.QuestTrack_PaintPicker()
    end)
    b:SetScript("OnEnter", function(self)
      if not GameTooltip or not self.data then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      GameTooltip:SetText(self.data.text, 1, 0.82, 0, 1, true)
      GameTooltip:AddLine(self.data.tracked and "Tracked in this note: click to untrack."
        or "Click to track in this note.", 0.9, 0.9, 0.9, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:Hide()
    P.rows[i] = b
  end
  local slider = CreateFrame("Slider", "ForeverPriceNotesQuestPickerSlider", lf, "UIPanelScrollBarTemplate")
  slider:SetWidth(ns.LAYOUT_SCROLL_TRACK_W or 16)
  local g = ns.LAYOUT_SCROLL_GUTTER or 22
  local tw = ns.LAYOUT_SCROLL_TRACK_W or 16
  local bh = ns.LAYOUT_SCROLL_BTN_H or 16
  local inset = -math.floor(((g - tw) / 2) + 0.5)
  slider:SetPoint("TOPRIGHT", lf, "TOPRIGHT", inset, -bh)
  slider:SetPoint("BOTTOMRIGHT", lf, "BOTTOMRIGHT", inset, bh)
  -- 0.19.8: replace UIPanelScrollBarTemplate OnValueChanged before SetMinMaxValues.
  -- lf is a Frame, so the template default would call lf:SetVerticalScroll.
  slider:SetScript("OnValueChanged", function(_, value)
    local v = math.floor((tonumber(value) or 0) + 0.5)
    if v ~= pickerOffset then
      pickerOffset = v
      ns.QuestTrack_PaintPicker()
    end
  end)
  slider:SetMinMaxValues(0, 0)
  slider:SetValueStep(1)
  if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
  slider:Hide()
  P.slider = slider
  P.empty = mkFs(lf, "GameFontDisableSmall", 0.7, 0.7, 0.7)
  P.empty:SetPoint("TOPLEFT", lf, "TOPLEFT", 8, -4)
  P.empty:SetPoint("TOPRIGHT", lf, "TOPRIGHT", -8, -4)
  if P.empty.SetWordWrap then P.empty:SetWordWrap(true) end
  P.empty:Hide()
  P.done = mkBtn(P, 60, 20, "Done", function() ns.QuestTrack_ClosePicker("done") end, "Close this list")
  P.done:SetPoint("BOTTOMRIGHT", P, "BOTTOMRIGHT", -6, 6)
  P.questsBtn = mkBtn(P, 84, 20, "Quests tab", function()
    ns.QuestTrack_ClosePicker("quests")
    if ns.Quests_Open then ns.Quests_Open() end
  end, "Find any quest (also ones not in your log) and track it from its page")
  P.questsBtn:SetPoint("BOTTOMLEFT", P, "BOTTOMLEFT", 6, 6)
  P.count = mkFs(P, "GameFontDisableSmall", 0.7, 0.7, 0.7)
  P.count:SetPoint("LEFT", P.questsBtn, "RIGHT", 8, 0)
  P.count:SetPoint("RIGHT", P.done, "LEFT", -8, 0)
  P.count:SetJustifyH("CENTER")
  P:SetScript("OnHide", function(self)
    if self.dismiss then pcall(self.dismiss.UnregisterEvent, self.dismiss, "GLOBAL_MOUSE_DOWN") end
    if GameTooltip then GameTooltip:Hide() end
  end)
  -- Click outside closes it (the Track quest button toggles it itself).
  P.dismiss = CreateFrame("Frame")
  P.dismiss:SetScript("OnEvent", function(_, event)
    if event ~= "GLOBAL_MOUSE_DOWN" or not P:IsShown() then return end
    local over = P.IsMouseOver and P:IsMouseOver()
    local onAnchor = P.anchor and P.anchor.IsMouseOver and P.anchor:IsMouseOver()
    if not over and not onAnchor then ns.QuestTrack_ClosePicker("outside") end
  end)
  if type(UISpecialFrames) == "table" then UISpecialFrames[#UISpecialFrames + 1] = "ForeverPriceNotesQuestPicker" end
  T.picker = P
end

-- ---------------------------------------------------------------- events
local function queue()
  if not T.panel then return end
  if not T.panel:IsShown() and not ns.QuestTrack_PickerShown() then return end
  pending = true
  if T.ev then T.ev:Show() end
end

function ns.QuestTrack_OnTabLoaded()
  ns.QuestTrack_ClosePicker("tab")
  offset = 0
  if T.panel then ns.Linked_Refresh() end
end

function ns.QuestTrack_OnItemName()
  queue()
end

function ns.QuestTrack_Build(handle)
  api = handle
  if not api or not CreateFrame then return end
  local win = api.getWin and api.getWin()
  if not win then return end
  local p = CreateFrame("Frame", "ForeverPriceNotesTrackedQuests", win)
  p:Hide()
  p:SetFrameLevel((win:GetFrameLevel() or 1) + 2)
  p.bg = p:CreateTexture(nil, "BACKGROUND")
  p.bg:SetAllPoints(p)
  fill(p.bg, 0.07, 0.07, 0.09, 0.95)
  p.edge = p:CreateTexture(nil, "BORDER")
  p.edge:SetPoint("TOPLEFT", p, "TOPLEFT", 0, 0)
  p.edge:SetPoint("TOPRIGHT", p, "TOPRIGHT", 0, 0)
  p.edge:SetHeight(1)
  fill(p.edge, 0.95, 0.82, 0.4, 0.6)
  p:EnableMouseWheel(true)
  p:SetScript("OnMouseWheel", function(_, delta)
    local maxOff = math.max(0, #rows - (plan.visible or 0))
    offset = math.max(0, math.min(maxOff, offset - delta * 2))
    paintRows()
  end)
  T.panel = p
  T.hideBtn = mkBtn(p, 44, 16, "Hide", function()
    local d = db()
    if d then d.questTrackCollapsed = d.questTrackCollapsed ~= true end
    if api.layout then api.layout() end
  end, "Hide or show the objectives (the quests stay tracked)")
  T.hideBtn:SetPoint("TOPRIGHT", p, "TOPRIGHT", -6, -3)
  T.addBtn = mkBtn(p, 64, 16, "Add quest", function(self)
    ns.QuestTrack_TogglePicker(self)
  end, "Pick quests from your quest log to track in this note")
  T.addBtn:SetPoint("RIGHT", T.hideBtn, "LEFT", -6, 0)
  T.title = mkFs(p, "GameFontNormal", 0.95, 0.82, 0.40)
  T.title:SetPoint("TOPLEFT", p, "TOPLEFT", 8, -4)
  T.title:SetPoint("RIGHT", T.addBtn, "LEFT", -6, 0)
  T.title:SetText("Tracked quests")
  local list = CreateFrame("Frame", nil, p)
  list:SetPoint("TOPLEFT", p, "TOPLEFT", 0, -ns.QT_HEAD_H)
  list:SetPoint("BOTTOMRIGHT", p, "BOTTOMRIGHT", 0, ns.QT_PAD)
  T.list = list
  T.rows = {}
  local slider = CreateFrame("Slider", "ForeverPriceNotesTrackedQuestsSlider", list, "UIPanelScrollBarTemplate")
  slider:SetWidth(ns.LAYOUT_SCROLL_TRACK_W or 16)
  local g = ns.LAYOUT_SCROLL_GUTTER or 22
  local tw = ns.LAYOUT_SCROLL_TRACK_W or 16
  local bh = ns.LAYOUT_SCROLL_BTN_H or 16
  local inset = -math.floor(((g - tw) / 2) + 0.5)
  slider:SetPoint("TOPRIGHT", list, "TOPRIGHT", inset, -bh)
  slider:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", inset, bh)
  -- 0.19.8: replace UIPanelScrollBarTemplate OnValueChanged before SetMinMaxValues.
  -- list is a Frame, so the template default would call list:SetVerticalScroll.
  slider:SetScript("OnValueChanged", function(_, value)
    local v = math.floor((tonumber(value) or 0) + 0.5)
    if v ~= offset then
      offset = v
      paintRows()
    end
  end)
  slider:SetMinMaxValues(0, 0)
  slider:SetValueStep(1)
  if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
  slider:Hide()
  T.slider = slider
  buildPicker(win)

  local ev = CreateFrame("Frame")
  ev:Hide()
  ev:SetScript("OnUpdate", function(self, elapsed)
    accum = accum + (elapsed or 0)
    if accum < THROTTLE then return end
    accum = 0
    if pending then
      pending = false
      ns.Linked_Refresh()
    else
      self:Hide()
    end
  end)
  for _, e in ipairs({ "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED", "BAG_UPDATE",
      "BAG_UPDATE_DELAYED", "QUEST_ACCEPTED", "QUEST_REMOVED", "QUEST_TURNED_IN" }) do
    pcall(ev.RegisterEvent, ev, e)
  end
  ev:SetScript("OnEvent", function(_, event, unit)
    if event == "UNIT_QUEST_LOG_CHANGED" and unit ~= "player" then return end
    queue()
  end)
  T.ev = ev
end

-- Kit hooks (read-only views of the module state).
function ns.QuestTrack_Debug()
  return { T = T, model = model, rows = rows, plan = plan, offset = offset,
    pending = pending, pickerRows = pickerRows }
end
