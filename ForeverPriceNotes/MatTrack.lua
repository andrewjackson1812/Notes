-- ForeverPriceNotes 0.20.4: bag-count overlay for shopping-list mat lines.
-- Display-only. Never writes color codes or rewritten text into the EditBox
-- or SavedVariables. Lesson 9: tab.text is only what the player typed.

local _, ns = ...

local EDIT_INSET = 4
local THROTTLE = 0.25

local api
local overlayFrame, overlayText, controlFrame
local evFrame
local pending, accum = false, 0
local bagsCache = { byId = {}, byName = {} }
local overlayOn = false
local restoreGen = 0
local editHiddenNow = nil

local function db()
  return api and api.getDB and api.getDB() or nil
end

local function tab()
  return api and api.getTab and api.getTab() or nil
end

local function notesVisible()
  if not api then return false end
  local win = api.getWin and api.getWin()
  if not win or not win.IsShown or not win:IsShown() then return false end
  if api.questsShown and api.questsShown() then return false end
  if api.sessionsShown and api.sessionsShown() then return false end
  return true
end

local function editBox()
  return api and api.getEdit and api.getEdit() or nil
end

local function includeBank()
  local d = db()
  return d and d.matTrackIncludeBank == true
end

local function trackingOn()
  local t = tab()
  return t and t.trackMats == true
end

local function selectionRange()
  local t = tab()
  if not t or t.trackMats ~= true then return nil end
  local r = t.matTrackSelection
  if type(r) ~= "table" then return nil end
  local sl, el = tonumber(r.startLine), tonumber(r.endLine)
  if not sl or not el or sl < 1 or el < sl then return nil end
  return { startLine = sl, endLine = el }
end

function ns.MatTrack_Mode()
  if not trackingOn() then return "off" end
  if selectionRange() then return "sel" end
  return "on"
end

-- 0.8.0: per tab. On unless this tab turned the right-hand price list off.
local function pricesOn()
  return ns.tabPricesOn(tab())
end

-- Account-wide. Missing key (older save) is on, same as normalizeDB.
local function ahPricesOn()
  local d = db()
  if not d then return true end
  return d.matTrackAhPrices ~= false
end

-- Same options the Calc mats button passes to the writer, so an open
-- refresh and a button press produce the same block.
function ns.matTrackCalcMatsWriteOpts()
  local opts = { includePrices = ahPricesOn() }
  -- Snapshot bag counts (Include bank on/off) so the writer and the
  -- open-refresh path both write have/need into the marked block.
  if type(ns.matTrackBagCounts) == "function" then
    local ok, bags = pcall(ns.matTrackBagCounts)
    if ok and type(bags) == "table" then
      opts.bags = bags
    end
  end
  if opts.includePrices then
    opts.getPrice = ns.calcAhPrice
    if ns.calcAhPriceAgeText then
      local ok, age = pcall(ns.calcAhPriceAgeText)
      if ok and type(age) == "string" and age ~= "" then
        opts.priceAgeText = age
      end
    end
    local hasApi = type(ForeverAHPrices_GetCheapest) == "function"
      or (type(ForeverAHPrices) == "table" and type(ForeverAHPrices.GetCheapest) == "function")
    if not hasApi then
      opts.priceSourceMissing = true
    end
  end
  return opts
end

-- Refresh existing Calc mats blocks in a note that is being opened or
-- shown. Never SetFocus. No-op (changed=false) when the text is already
-- current or the note has no marked block.
function ns.MatTrack_RefreshTextOnOpen(text)
  if type(text) ~= "string" then return text, 0, false end
  if issecretvalue and issecretvalue(text) then return text, 0, false end
  if not ns.matTrackRefreshExistingCraftMats then return text, 0, false end
  local opts = ns.matTrackCalcMatsWriteOpts and ns.matTrackCalcMatsWriteOpts() or {}
  return ns.matTrackRefreshExistingCraftMats(text, 0, opts)
end

-- C_Item.GetItemCount first (pcall). Fall back to a C_Container slot walk.
-- includeUses / reagent / account bank stay off (unconfirmed on Forever).
local function apiCount(item, withBank)
  if not (C_Item and C_Item.GetItemCount) then return nil end
  local ok, n = pcall(C_Item.GetItemCount, item, withBank == true, false, false, false)
  if not ok or type(n) ~= "number" then return nil end
  if issecretvalue and issecretvalue(n) then return nil end
  if n < 0 then n = 0 end
  return n
end

local function addCount(counts, id, name, n)
  n = tonumber(n) or 0
  if n == 0 then return end
  if type(id) == "number" and id > 0 then
    counts.byId[id] = (counts.byId[id] or 0) + n
  end
  if type(name) == "string" and name ~= "" then
    local k = string.lower(name)
    counts.byName[k] = (counts.byName[k] or 0) + n
  end
end

local function bagIndexes(withBank)
  local list = { 0, 1, 2, 3, 4 }
  if withBank then
    list[#list + 1] = -1
    for i = 5, 11 do
      list[#list + 1] = i
    end
  end
  return list
end

local function walkBags(counts, withBank)
  if not (C_Container and C_Container.GetContainerNumSlots and C_Container.GetContainerItemInfo) then
    return
  end
  local bags = bagIndexes(withBank)
  for i = 1, #bags do
    local bag = bags[i]
    local ok, slots = pcall(C_Container.GetContainerNumSlots, bag)
    if ok and type(slots) == "number" and slots > 0 then
      for slot = 1, slots do
        local ok2, info = pcall(C_Container.GetContainerItemInfo, bag, slot)
        local id, name, count
        if ok2 and type(info) == "table" then
          id = info.itemID
          count = info.stackCount
          name = info.itemName
        end
        if C_Container.GetContainerItemLink then
          local ok3, link = pcall(C_Container.GetContainerItemLink, bag, slot)
          if ok3 and type(link) == "string" then
            if not id and ns.itemIdFromLink then id = ns.itemIdFromLink(link) end
            if (not name or name == "") and ns.itemNameFromLink then
              name = ns.itemNameFromLink(link)
            end
          end
        end
        addCount(counts, id, name, count)
      end
    end
  end
end

local function collectTokens(text)
  local seen, list = {}, {}
  local blocks = ns.matTrackFindBlocks(text)
  local range = selectionRange()
  local function inRange(line)
    if not range then return true end
    line = tonumber(line)
    if not line then return true end
    return line >= range.startLine and line <= range.endLine
  end
  local function take(tokens)
    if type(tokens) ~= "table" then return end
    for i = 1, #tokens do
      local t = tokens[i]
      local key = (t.id and ("id:" .. tostring(t.id))) or ("name:" .. string.lower(t.name or ""))
      if not seen[key] then
        seen[key] = true
        list[#list + 1] = t
      end
    end
  end
  for i = 1, #blocks do
    if blocks[i].allMats and inRange(blocks[i].allMats.line) then take(blocks[i].allMats.tokens) end
    for p = 1, #blocks[i].parts do
      if inRange(blocks[i].parts[p].line) then
        take(blocks[i].parts[p].tokens)
      end
    end
  end
  return list
end

local function recount()
  local counts = { byId = {}, byName = {} }
  local edit = editBox()
  local text = ""
  if edit and edit.GetText then text = edit:GetText() or "" end
  local tokens = collectTokens(text)
  local withBank = includeBank()
  local gotApi = {}
  for i = 1, #tokens do
    local t = tokens[i]
    local n
    if t.id then
      n = apiCount(t.id, withBank)
      if n == nil then n = apiCount("item:" .. tostring(t.id), withBank) end
    end
    if n == nil and t.name then
      n = apiCount(t.name, withBank)
    end
    if n ~= nil then
      gotApi[i] = true
      addCount(counts, t.id, t.name, n)
    end
  end
  -- Walk bags only for tokens GetItemCount did not answer. Never add a
  -- walk result on top of an API count (that would double-count).
  local needWalk = false
  for i = 1, #tokens do
    if not gotApi[i] then needWalk = true break end
  end
  if needWalk and #tokens > 0 then
    local walked = { byId = {}, byName = {} }
    walkBags(walked, withBank)
    for i = 1, #tokens do
      if not gotApi[i] then
        local t = tokens[i]
        local n = ns.matTrackCountFor(t, walked)
        addCount(counts, t.id, t.name, n)
      end
    end
  end
  bagsCache = counts
  return counts
end

-- Fresh bag counts for the Calc mats writer (respects Include bank).
function ns.matTrackBagCounts()
  return recount()
end

local function setEditHidden(hidden)
  if editHiddenNow == hidden then return end
  editHiddenNow = hidden
  local edit = editBox()
  if not edit then return end
  if hidden then
    -- Keep the stored text plain. Alpha 0 hides the EditBox glyphs at the
    -- box's own scroll, which SetTextColor alone still let bleed through.
    if edit.SetTextColor then pcall(edit.SetTextColor, edit, 1, 1, 1, 0) end
    if edit.SetAlpha then pcall(edit.SetAlpha, edit, 0) end
  else
    if edit.SetTextColor then pcall(edit.SetTextColor, edit, 1, 1, 1, 1) end
    if edit.SetAlpha then pcall(edit.SetAlpha, edit, 1) end
  end
  -- Clicks still land on the EditBox so the overlay can hide and editing starts.
  if edit.EnableMouse then pcall(edit.EnableMouse, edit, true) end
end

local function editInsets()
  local left, right, top, bottom = EDIT_INSET, EDIT_INSET, EDIT_INSET, EDIT_INSET
  local edit = editBox()
  if edit and edit.GetTextInsets then
    local ok, l, r, t, b = pcall(edit.GetTextInsets, edit)
    if ok then
      left = tonumber(l) or left
      right = tonumber(r) or right
      top = tonumber(t) or top
      bottom = tonumber(b) or bottom
    end
  end
  return left, right, top, bottom
end

local function scrollChildFrame()
  if api and api.getScrollChild then
    local child = api.getScrollChild()
    if child then return child end
  end
  local scroll = api and api.getScroll and api.getScroll()
  if scroll and scroll.GetScrollChild then
    local ok, child = pcall(scroll.GetScrollChild, scroll)
    if ok and child then return child end
  end
  local edit = editBox()
  if edit and edit.GetParent then return edit:GetParent() end
  return nil
end

local function captureVerticalScroll()
  local scroll = api and api.getScroll and api.getScroll()
  if not scroll or not scroll.GetVerticalScroll then return nil end
  return tonumber(scroll:GetVerticalScroll()) or 0
end

local function restoreVerticalScroll(saved)
  if saved == nil then return end
  local scroll = api and api.getScroll and api.getScroll()
  if not scroll or not scroll.SetVerticalScroll then return end
  local function apply()
    local range
    if scroll.GetVerticalScrollRange then
      range = tonumber(scroll:GetVerticalScrollRange()) or 0
    else
      local child = scrollChildFrame()
      local view = tonumber(scroll.GetHeight and scroll:GetHeight()) or 0
      local childH = child and child.GetHeight and tonumber(child:GetHeight()) or 0
      range = childH - view
      if range < 0 then range = 0 end
    end
    local v = saved
    if v < 0 then v = 0 end
    if v > range then v = range end
    scroll:SetVerticalScroll(v)
    local bar = scroll.ScrollBar
    if type(bar) ~= "table" then bar = rawget(_G, "ForeverPriceNotesScrollBar") end
    if type(bar) == "table" and bar.SetValue then pcall(bar.SetValue, bar, v) end
  end
  apply()
  -- Next-frame remeasure can change the range after Track mats toggles.
  -- A newer restore must win if two refreshes land on the same frame.
  restoreGen = restoreGen + 1
  local gen = restoreGen
  local timer = rawget(_G, "C_Timer")
  if type(timer) == "table" and type(timer.After) == "function" then
    pcall(timer.After, 0, function()
      if gen ~= restoreGen then return end
      local e = editBox()
      if e and e.HasFocus and e:HasFocus() then return end
      apply()
    end)
  end
end

local function syncOverlayWrap()
  local edit = editBox()
  if not edit or not overlayFrame or not overlayText then return end
  -- Same font, same wrap width as the edit box text area (width minus insets).
  local left, right = editInsets()
  local ew = 0
  if edit.GetWidth then ew = tonumber(edit:GetWidth()) or 0 end
  local wrap = ew - left - right
  if wrap < 8 then wrap = 8 end
  if overlayText.SetWidth then overlayText:SetWidth(wrap) end
end

local measureGen = 0
local lastColored = ""

local function overlayWrapWidth()
  local edit = editBox()
  local left, right = editInsets()
  local ew = 0
  if edit and edit.GetWidth then ew = tonumber(edit:GetWidth()) or 0 end
  local wrap = ew - left - right
  if wrap < 8 then wrap = 8 end
  return wrap
end

local function paintOverlay(fromTimer)
  if not overlayText or not overlayText.SetText then return end
  local edit = editBox()
  local text = ""
  if edit and edit.GetText then text = edit:GetText() or "" end
  local opts = nil
  local range = selectionRange()
  if range then opts = { lineRange = range } end
  local colored = ns.matTrackColorNote(text, bagsCache, opts)
  lastColored = colored or ""
  syncOverlayWrap()
  if overlayText.SetText then overlayText:SetText(lastColored) end
  if api and api.updateEditHeight then api.updateEditHeight() end
  -- 0.20.1: one next-frame remeasure. Generation + editSetH guard (lesson 13)
  -- so a stale GetStringHeight cannot loop.
  if not fromTimer then
    ns.MatTrack_ScheduleRemeasure()
  end
end

-- Visible height of the colored overlay, including the same insets as the
-- edit box. Used so the scroll child is tall enough to scroll the full note.
function ns.MatTrack_ContentHeight()
  if not overlayOn or not overlayText then return 0 end
  syncOverlayWrap()
  local measured = 0
  if overlayText.GetStringHeight then
    measured = tonumber(overlayText:GetStringHeight()) or 0
  end
  local floorH = 0
  if ns.matTrackEstimateOverlayHeight then
    floorH = tonumber(ns.matTrackEstimateOverlayHeight(lastColored, overlayWrapWidth(), 14)) or 0
  end
  local h = measured
  if floorH > h then h = floorH end
  if h <= 0 then return 0 end
  local _, _, top, bottom = editInsets()
  return h + top + bottom + 4
end

function ns.MatTrack_ScheduleRemeasure()
  measureGen = measureGen + 1
  local gen = measureGen
  local function again()
    if gen ~= measureGen then return end
    if not overlayOn then return end
    paintOverlay(true)
  end
  local timer = rawget(_G, "C_Timer")
  if type(timer) == "table" and type(timer.After) == "function" then
    pcall(timer.After, 0, again)
  end
end

-- 0.8.0: how many 22 px rows the toolbar uses now (more than one only when the buttons cannot fit one row).
local matRows = 1
local relayoutBusy = false
function ns.MatTrack_RowH() return (ns.LAYOUT_MAT_TRACK_ROW_H or 22) * matRows end
function ns.MatTrack_Rows() return matRows end

function ns.MatTrack_NotesOffset()
  if api and api.questsShown and api.questsShown() then return 0 end
  if api and api.sessionsShown and api.sessionsShown() then return 0 end
  return ns.MatTrack_RowH()
end

local function refreshControls()
  if not controlFrame then return end
  if not notesVisible() then
    controlFrame:Hide()
    return
  end
  controlFrame:Show()
  if controlFrame.paint then controlFrame.paint() end
end

local function hideOverlay()
  overlayOn = false
  measureGen = measureGen + 1
  lastColored = ""
  if overlayFrame then overlayFrame:Hide() end
  setEditHidden(false)
  if api and api.updateEditHeight then api.updateEditHeight() end
end

local function showOverlay()
  if not overlayFrame then return end
  overlayOn = true
  -- Show first so GetStringHeight is not 0 / stale while hidden.
  if overlayFrame.SetAlpha then pcall(overlayFrame.SetAlpha, overlayFrame, 1) end
  overlayFrame:Show()
  paintOverlay()
  setEditHidden(true)
end

local function refresh()
  pending = false
  refreshControls()
  local edit = editBox()
  if not notesVisible() or not trackingOn() then
    hideOverlay()
    return
  end
  local focused = edit and edit.HasFocus and edit:HasFocus()
  if focused then
    hideOverlay()
    return
  end
  recount()
  showOverlay()
end

local function refreshKeepScroll()
  -- While the box has focus the overlay stays hidden and the caret-follow
  -- in Core owns the scroll; a deferred restore could undo it.
  local edit = editBox()
  if edit and edit.HasFocus and edit:HasFocus() then
    -- Cancel any next-frame restore queued by an earlier unfocused refresh.
    restoreGen = restoreGen + 1
    refresh()
    return
  end
  local saved = captureVerticalScroll()
  refresh()
  restoreVerticalScroll(saved)
end

local function queueRefresh()
  pending = true
  accum = 0
  if evFrame then evFrame:Show() end
end

function ns.MatTrack_OnNoteText()
  -- The EditBox still holds plaintext. Refresh the overlay if it is up.
  if overlayOn then
    recount()
    paintOverlay()
  else
    queueRefresh()
  end
end

function ns.MatTrack_OnFocus(hasFocus)
  if hasFocus then
    hideOverlay()
  else
    queueRefresh()
  end
end

function ns.MatTrack_OnTabLoaded()
  queueRefresh()
end

-- 0.3.33: labels give way to shorter ones on narrow buttons (measured with
-- the live font); every button has a tooltip with the full meaning.
local function fitLabel(btn, kind, on)
  if not btn or not btn.label then return end
  local w = tonumber(btn.GetWidth and btn:GetWidth()) or 0
  local fs = btn.label
  local function measure(t)
    fs:SetText(t)
    local sw = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
    return tonumber(sw) or 0
  end
  local label = ns.Layout_MatTrackLabel and ns.Layout_MatTrackLabel(kind, on, w, measure) or nil
  if label then fs:SetText(label) end
end

local function measureLabel(t)
  local fs = controlFrame and controlFrame.measureFS
  if not fs then return ns.Layout_TextWidth and ns.Layout_TextWidth(t, 6) or 0 end
  fs:SetText(t)
  local sw = fs.GetUnboundedStringWidth and fs:GetUnboundedStringWidth() or fs:GetStringWidth()
  return tonumber(sw) or 0
end

local function applyControlSizes()
  if not controlFrame or not controlFrame.bankBtn then return end
  local w = 0
  if controlFrame.GetWidth then w = tonumber(controlFrame:GetWidth()) or 0 end
  if w < 80 and api and api.getScroll then
    local scroll = api.getScroll()
    if scroll and scroll.GetWidth then w = tonumber(scroll:GetWidth()) or w end
  end
  if not ns.Layout_MatTrackGeometry then return end
  local geo = ns.Layout_MatTrackGeometry(w, measureLabel)
  local btns = { controlFrame.bankBtn, controlFrame.trackBtn, controlFrame.calcBtn, controlFrame.ahBtn,
    controlFrame.questBtn, controlFrame.pricesBtn }
  local rowH = ns.LAYOUT_MAT_TRACK_ROW_H or 22
  for k = 1, #btns do
    local b, it = btns[k], geo.items[k]
    if b and it then
      if b.SetWidth then b:SetWidth(it.w) end
      if b.ClearAllPoints then
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", controlFrame, "TOPLEFT", it.x, -(2 + (it.row - 1) * rowH))
      end
    end
  end
  -- More rows needed (or no longer needed): the notes below must move, so the window lays out again once.
  -- Only when the strip has a real width (before the first layout it is 0 and says nothing).
  local real = (tonumber(controlFrame.GetWidth and controlFrame:GetWidth()) or 0) >= 80
  if real and geo.rows ~= matRows and not relayoutBusy then
    matRows = geo.rows
    controlFrame:SetHeight(rowH * matRows)
    if api and api.relayout then
      relayoutBusy = true
      api.relayout()
      relayoutBusy = false
      return
    end
  end
  if controlFrame.paint then controlFrame.paint() end
end

-- 0.8.0: kit hook (price_toggle check): the toolbar frame with its six buttons.
function ns.MatTrack_ForTest() return controlFrame end

function ns.MatTrack_OverlayFrame()
  return overlayFrame
end

function ns.MatTrack_OverlayForTest()
  return overlayFrame, overlayText, overlayOn
end

local function noteText()
  local edit = editBox()
  local text = ""
  if edit and edit.GetText then
    text = edit:GetText() or ""
    if api and api.safe then text = api.safe(text) or "" end
  else
    local d = db()
    local cur = d and ns.getTab and ns.getTab(d, d.lastTab)
    if cur and type(cur.text) == "string" then text = cur.text end
  end
  if type(text) ~= "string" then return "" end
  return text
end

-- Turn tracking on for the current selection, or for the whole note.
-- If tracking is already on and a new selection exists, switch to that
-- selection. If tracking is already on and there is no selection, turn it
-- off. Never SetFocus.
function ns.MatTrack_Toggle()
  -- currentTab() rebuilds tab records, so read state first and fetch last.
  local savedScroll = captureVerticalScroll()
  local wasOn = trackingOn()
  local a, b
  if ns.Notes_GetSelection then a, b = ns.Notes_GetSelection() end
  -- S1: consume the remembered highlight so a later Track mats click
  -- cannot reuse an old selection.
  if ns.Notes_SetSelection then ns.Notes_SetSelection(nil) end
  local text = noteText()
  local t = tab()
  if not t then return end
  local hasSel = a and b and a ~= b and ns.matTrackByteRangeToLines
  if wasOn then
    -- 0.20.2: a highlight while Track mats is already On/Sel tracks that
    -- range instead of turning tracking off.
    if hasSel then
      local sl, el = ns.matTrackByteRangeToLines(text, a, b)
      t.trackMats = true
      t.matTrackSelection = { startLine = sl, endLine = el }
      refresh()
      restoreVerticalScroll(savedScroll)
      return
    end
    t.trackMats = false
    t.matTrackSelection = nil
    refresh()
    restoreVerticalScroll(savedScroll)
    return
  end
  t.trackMats = true
  t.matTrackSelection = nil
  if hasSel then
    local sl, el = ns.matTrackByteRangeToLines(text, a, b)
    t.matTrackSelection = { startLine = sl, endLine = el }
  end
  refresh()
  restoreVerticalScroll(savedScroll)
end

function ns.MatTrack_TrackSelection()
  local a, b
  if ns.Notes_GetSelection then a, b = ns.Notes_GetSelection() end
  if ns.Notes_SetSelection then ns.Notes_SetSelection(nil) end
  if not a or not b or a == b then return end
  local text = noteText()
  local t = tab()
  if not t then return end
  t.trackMats = true
  local sl, el = ns.matTrackByteRangeToLines(text, a, b)
  t.matTrackSelection = { startLine = sl, endLine = el }
  refreshKeepScroll()
end

function ns.MatTrack_TrackAll()
  local t = tab()
  if not t then return end
  t.trackMats = true
  t.matTrackSelection = nil
  refreshKeepScroll()
end

function ns.MatTrack_MenuItems()
  local items = {}
  local a, b
  if ns.Notes_GetSelection then a, b = ns.Notes_GetSelection() end
  if a and b and a ~= b then
    items[#items + 1] = { id = "trackmats_sel", label = "Track mats (selection)", kind = "action", enabled = true }
  end
  if selectionRange() then
    items[#items + 1] = { id = "trackmats_all", label = "Track all mats", kind = "action", enabled = true }
  end
  return items
end

function ns.MatTrack_MenuAction(id)
  if id == "trackmats_sel" then
    ns.MatTrack_TrackSelection()
  elseif id == "trackmats_all" then
    ns.MatTrack_TrackAll()
  end
end

function ns.MatTrack_Layout()
  local win = api and api.getWin and api.getWin()
  local scroll = api and api.getScroll and api.getScroll()
  if controlFrame and win and scroll then
    controlFrame:SetParent(win)
    controlFrame:ClearAllPoints()
    -- Reserved strip immediately above the notes scroll, same width as the
    -- scroll; buttons are left-aligned so they never sit on the gutter.
    controlFrame:SetPoint("BOTTOMLEFT", scroll, "TOPLEFT", 0, 0)
    controlFrame:SetPoint("BOTTOMRIGHT", scroll, "TOPRIGHT", 0, 0)
    controlFrame:SetHeight(ns.MatTrack_RowH())
    if controlFrame.SetFrameLevel and win.GetFrameLevel then
      controlFrame:SetFrameLevel((win:GetFrameLevel() or 1) + 8)
    end
  end
  applyControlSizes()
  refreshControls()
  if overlayOn then paintOverlay() end
end

local function makeBtn(parent, w, h, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, h)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  b.bg = bg
  local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("CENTER")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  b.label = fs
  b.tip = tip
  -- 0.3.33: every control-row button explains itself (labels may be short).
  b:SetScript("OnEnter", function(self)
    if not GameTooltip or not self.tip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    local t = type(self.tip) == "function" and self.tip() or self.tip
    GameTooltip:SetText(t[1], 1, 0.82, 0)
    for i = 2, #t do GameTooltip:AddLine(t[i], 0.9, 0.9, 0.9, true) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return b
end

local function colorTex(tex, r, g, b, a)
  if not tex then return end
  if api and api.fillColor then
    api.fillColor(tex, r, g, b, a)
  elseif tex.SetColorTexture then
    tex:SetColorTexture(r, g, b, a or 1)
  elseif tex.SetTexture then
    tex:SetTexture("Interface\\Buttons\\WHITE8X8")
    if tex.SetVertexColor then tex:SetVertexColor(r, g, b, a or 1) end
  end
end

function ns.MatTrack_Build(handle)
  api = handle
  editHiddenNow = nil
  if not api then return end
  local scroll = api.getScroll and api.getScroll()
  local win = api.getWin and api.getWin()
  local edit = editBox()
  if not scroll or not edit or not CreateFrame then return end

  -- Overlay is a sibling of the EditBox on the plain scroll child, so both
  -- scroll together and the ScrollFrame clips the viewport. Never parent it
  -- to the ScrollFrame itself: a FontString there is not clipped and can
  -- paint past the Notes window (Tim, 27 Nov 2026 12:25 EST). Never parent
  -- it to the EditBox: Forever clips EditBox children to one viewport from
  -- the top of the box, which blanked the lower pane when scrolled.
  local host = scrollChildFrame()
  if host == scroll or host == edit then host = nil end
  if not host and edit.GetParent then
    local parent = edit:GetParent()
    if parent and parent ~= scroll and parent ~= edit then host = parent end
  end
  if host then
    overlayFrame = CreateFrame("Frame", nil, host)
    overlayFrame:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
    overlayFrame:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
    overlayFrame:EnableMouse(false)
    -- ScrollFrame does all viewport clipping. Do not clip the overlay Frame.
    if overlayFrame.SetClipsChildren then pcall(overlayFrame.SetClipsChildren, overlayFrame, false) end
    overlayFrame:Hide()
    if overlayFrame.SetFrameLevel and edit.GetFrameLevel then
      overlayFrame:SetFrameLevel((edit:GetFrameLevel() or 0) + 2)
    end
    if host.GetHeight and overlayFrame.SetHeight then
      overlayFrame:SetHeight(tonumber(host:GetHeight()) or 200)
    end
    -- TOPLEFT+TOPRIGHT already match host width in the client. Keep SetWidth
    -- because the Lua test stubs read GetWidth from the last explicit size.
    if host.GetWidth and overlayFrame.SetWidth then
      overlayFrame:SetWidth(tonumber(host:GetWidth()) or 380)
    end

    overlayText = overlayFrame:CreateFontString(nil, "ARTWORK")
    if ChatFontNormal then
      overlayText:SetFontObject(ChatFontNormal)
    elseif api.fontObject then
      overlayText:SetFontObject(api.fontObject())
    elseif edit.GetFontObject then
      overlayText:SetFontObject(edit:GetFontObject())
    end
    overlayText:SetJustifyH("LEFT")
    overlayText:SetJustifyV("TOP")
    if overlayText.SetWordWrap then overlayText:SetWordWrap(true) end
    if overlayText.SetNonSpaceWrap then overlayText:SetNonSpaceWrap(true) end
    if overlayText.SetTextColor then overlayText:SetTextColor(1, 1, 1, 1) end
    -- TOPLEFT only: a BOTTOM or TOPRIGHT+BOTTOM pair would clamp GetStringHeight
    -- to the old edit height instead of the full wrapped overlay.
    -- Match the EditBox text insets so line 1 sits on the same pixels and
    -- never shifts up under the Track mats button row.
    local insetL, _, insetT = editInsets()
    overlayText:SetPoint("TOPLEFT", overlayFrame, "TOPLEFT", insetL, -insetT)
    syncOverlayWrap()
  end

  -- Controls live on the window, in the reserved row above the notes scroll
  -- (never parented to the ScrollFrame, never on the scroll bar).
  controlFrame = CreateFrame("Frame", nil, win or scroll)
  controlFrame:SetHeight(ns.MatTrack_RowH())
  if win then
    controlFrame:SetParent(win)
    controlFrame:ClearAllPoints()
    controlFrame:SetPoint("BOTTOMLEFT", scroll, "TOPLEFT", 0, 0)
    controlFrame:SetPoint("BOTTOMRIGHT", scroll, "TOPRIGHT", 0, 0)
  end
  if controlFrame.SetFrameLevel and win and win.GetFrameLevel then
    controlFrame:SetFrameLevel((win:GetFrameLevel() or 1) + 8)
  end

  local bankBtn = makeBtn(controlFrame, ns.LAYOUT_MAT_TRACK_BANK_W or 118, 18, function()
    return { includeBank() and "Include bank: On" or "Include bank: Off",
      "Count items in your bank too (open the bank once to read it)." }
  end)
  bankBtn:SetPoint("TOPLEFT", controlFrame, "TOPLEFT", 0, -2)
  -- 0.8.0: an invisible string used only to measure label widths with the live font.
  controlFrame.measureFS = controlFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  controlFrame.measureFS:Hide()
  local trackBtn = makeBtn(controlFrame, ns.LAYOUT_MAT_TRACK_TOGGLE_W or 114, 18, function()
    local mode = ns.MatTrack_Mode()
    if mode == "sel" then
      local r = selectionRange() or { startLine = 1, endLine = 1 }
      return { "Track mats: Sel",
        string.format(
          "Tracking selected lines (lines %d to %d). "
            .. "Click to turn off, or highlight other lines and click to track those.",
          r.startLine, r.endLine) }
    end
    if mode == "on" then
      return { "Track mats: On",
        "Color the item lines in this note by how many you have. "
          .. "Highlight lines and click to track those." }
    end
    return { "Track mats: Off",
      "Color the item lines in this note by how many you have. Drag to highlight lines first to track only that selection." }
  end)
  trackBtn:SetPoint("LEFT", bankBtn, "RIGHT", 8, 0)
  local calcBtn = makeBtn(controlFrame, ns.LAYOUT_MAT_TRACK_CALC_W or 84, 18,
    { "Calc mats", "Write the materials for each craft line into the note." })
  calcBtn:SetPoint("LEFT", trackBtn, "RIGHT", 8, 0)
  colorTex(calcBtn.bg, 0.16, 0.28, 0.42, 1)
  local ahBtn = makeBtn(controlFrame, ns.LAYOUT_MAT_TRACK_AH_W or 96, 18, function()
    return { ahPricesOn() and "AH prices: On" or "AH prices: Off",
      "Show auction prices next to items in this note." }
  end)
  ahBtn:SetPoint("LEFT", calcBtn, "RIGHT", 8, 0)
  local questBtn = makeBtn(controlFrame, ns.LAYOUT_MAT_TRACK_QUEST_W or 84, 18,
    { "Track quest", "Pick quests from your quest log. Their kills and items show live under this note." })
  questBtn:SetPoint("LEFT", ahBtn, "RIGHT", 8, 0)
  colorTex(questBtn.bg, 0.16, 0.28, 0.42, 1)
  -- 0.8.0 (Tim 14:39): per-tab price list switch, same look as Include bank / Track mats.
  local pricesBtn = makeBtn(controlFrame, ns.LAYOUT_MAT_TRACK_PRICES_W or 84, 18, function()
    return { pricesOn() and "Prices: On" or "Prices: Off",
      "Show the price list on the right of this note (each item's price and the Total). Off hides it and gives the note the space. Saved for this tab only." }
  end)
  pricesBtn:SetPoint("LEFT", questBtn, "RIGHT", 8, 0)

  local function paint()
    if trackingOn() then
      colorTex(trackBtn.bg, 0.12, 0.42, 0.2, 1)
    else
      colorTex(trackBtn.bg, 0.18, 0.22, 0.3, 1)
    end
    local mode = ns.MatTrack_Mode()
    fitLabel(trackBtn, "track", mode == "sel" and "sel" or mode == "on")
    if includeBank() then
      colorTex(bankBtn.bg, 0.12, 0.42, 0.2, 1)
    else
      colorTex(bankBtn.bg, 0.18, 0.22, 0.3, 1)
    end
    fitLabel(bankBtn, "bank", includeBank())
    if ahPricesOn() then
      colorTex(ahBtn.bg, 0.12, 0.42, 0.2, 1)
    else
      colorTex(ahBtn.bg, 0.18, 0.22, 0.3, 1)
    end
    fitLabel(ahBtn, "ah", ahPricesOn())
    if pricesOn() then
      colorTex(pricesBtn.bg, 0.12, 0.42, 0.2, 1)
    else
      colorTex(pricesBtn.bg, 0.18, 0.22, 0.3, 1)
    end
    fitLabel(pricesBtn, "prices", pricesOn())
    fitLabel(calcBtn, "calc", true)
    fitLabel(questBtn, "quest", true)
  end
  controlFrame.paint = paint
  controlFrame.bankBtn = bankBtn
  controlFrame.trackBtn = trackBtn
  controlFrame.calcBtn = calcBtn
  controlFrame.ahBtn = ahBtn
  controlFrame.questBtn = questBtn
  controlFrame.pricesBtn = pricesBtn
  paint()
  applyControlSizes()

  trackBtn:SetScript("OnClick", function()
    -- Never SetFocus from this toolbar click (lesson 19).
    ns.MatTrack_Toggle()
  end)
  bankBtn:SetScript("OnClick", function()
    local d = db()
    if not d then return end
    d.matTrackIncludeBank = d.matTrackIncludeBank ~= true
    refreshKeepScroll()
  end)
  calcBtn:SetScript("OnClick", function()
    ns.MatTrack_CalcMats()
  end)
  questBtn:SetScript("OnClick", function(self)
    if ns.QuestTrack_TogglePicker then ns.QuestTrack_TogglePicker(self) end
  end)
  pricesBtn:SetScript("OnClick", function()
    -- tab() re-normalizes the saved data and hands out a fresh record each call, so read the state FIRST and take
    -- the record last; a record fetched before pricesOn() would be a stale copy and the flag would be lost.
    local nowOn = pricesOn()
    local t = tab()
    if not t then return end
    ns.tabSetPrices(t, not nowOn)
    if api and api.pricesChanged then api.pricesChanged() end
    refreshControls()
  end)
  ahBtn:SetScript("OnClick", function()
    local d = db()
    if not d then return end
    d.matTrackAhPrices = not ahPricesOn()
    refreshKeepScroll()
  end)

  if not evFrame then
    evFrame = CreateFrame("Frame")
    evFrame:Hide()
    evFrame:SetScript("OnUpdate", function(self, elapsed)
      accum = accum + (elapsed or 0)
      if accum < THROTTLE then return end
      accum = 0
      if pending then
        refreshKeepScroll()
      else
        self:Hide()
      end
    end)
    evFrame:RegisterEvent("BAG_UPDATE_DELAYED")
    evFrame:RegisterEvent("BAG_UPDATE")
    evFrame:RegisterEvent("BANKFRAME_OPENED")
    evFrame:RegisterEvent("BANKFRAME_CLOSED")
    evFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    evFrame:SetScript("OnEvent", function()
      -- Bank open/close may change whether includeBank counts are accurate.
      queueRefresh()
    end)
  end

  refresh()
end

-- Write recipe mats into the note under each craft line. Works whether or
-- not the edit box has focus. Never SetFocus (lesson 19).
function ns.MatTrack_CalcMats()
  if not ns.matTrackWriteCraftMats then return end
  local edit = editBox()
  local text = ""
  local cursor = 0
  if edit and edit.GetText then
    text = edit:GetText() or ""
    if api and api.safe then text = api.safe(text) or "" end
    if issecretvalue and issecretvalue(text) then return end
  else
    local t = tab()
    if t and type(t.text) == "string" then text = t.text end
  end
  if type(text) ~= "string" then return end
  if edit and edit.GetCursorPosition then
    local ok, v = pcall(edit.GetCursorPosition, edit)
    if ok and type(v) == "number" and not (issecretvalue and issecretvalue(v)) then
      cursor = v
    end
  elseif api and api.getNoteCursor then
    cursor = tonumber(api.getNoteCursor()) or 0
  end
  local opts = ns.matTrackCalcMatsWriteOpts and ns.matTrackCalcMatsWriteOpts() or { includePrices = ahPricesOn() }
  local newText, newCursor, changed = ns.matTrackWriteCraftMats(text, cursor, opts)
  if type(newText) ~= "string" then return end
  if api and api.applyNoteText then
    api.applyNoteText(newText, newCursor)
  elseif edit and edit.SetText then
    -- Fallback if the handle has no apply helper: write only when changed.
    if changed or newText ~= text then
      edit:SetText(newText)
    end
    if type(newCursor) == "number" and edit.SetCursorPosition then
      pcall(edit.SetCursorPosition, edit, newCursor)
    end
  else
    local t = tab()
    if t and (changed or t.text ~= newText) then
      t.text = newText
    end
  end
  queueRefresh()
end

function ns.MatTrack_Init()
  queueRefresh()
end


-- 0.13.1 (Tim, Dec 9 2026 14:28 EST): the current note's text, for the enchant Calc mats block. Reads the edit box
-- when there is one, else the current tab; writes through the same applyNoteText path as the Calc mats button
-- (normal SetText / OnTextChanged / save), never SetFocus.
ns.MatTrack_NoteAPI = {
  getText = function()
    local edit = editBox()
    local text
    if edit and edit.GetText then
      text = edit:GetText() or ""
      if api and api.safe then text = api.safe(text) or "" end
      if issecretvalue and issecretvalue(text) then return nil end
    else
      local t = tab()
      if t and type(t.text) == "string" then text = t.text end
    end
    return text
  end,
  setText = function(text)
    if type(text) ~= "string" then return end
    if issecretvalue and issecretvalue(text) then return end
    if api and api.applyNoteText then
      api.applyNoteText(text, nil)
    else
      local edit = editBox()
      if edit and edit.SetText then
        edit:SetText(text)
      else
        local t = tab()
        if t then t.text = text end
      end
    end
  end,
}
