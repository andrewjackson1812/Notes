-- ForeverPriceNotes 0.3.29: keep marks on bag items (UI and hooks).
-- Logic and saved data: KeepLogic.lua. Purpose: mark items in the bags so the
-- player knows not to sell them.
--
-- What it does
--   * Alt+right-click a default bag slot opens a small menu (color outline,
--     short note, clear). /pnotes keep, keep clear, keeps, itemnote.
--   * A colored outline on the marked bag slot, plus one tooltip line in
--     the mark color: the typed note, or "Keep" if there is no note.
--   * Visual only. Nothing here hooks, wraps, or calls UseContainerItem, and
--     nothing blocks a sale.
--
-- Alt+right-click and the item (measured in the Forever UI source, not guessed)
--   ContainerFrameItemButtonMixin:OnClick (Blizzard_UIPanels_Game/Mainline/
--   ContainerFrame.lua:1683) runs the use/sell/equip path only when
--   IsModifiedClick() is false; otherwise it runs OnModifiedClick, which does
--   nothing for a plain Alt click. Alt is the default SELFCAST modified-click
--   key (Bindings_Camelot.xml:1533), so Alt+right-click does not use the item.
--   This file never tries to stop a click (a post-hook cannot). At click time
--   it asks the same question Blizzard asked (IsModifiedClick()) and opens the
--   menu only when the item was NOT used; otherwise it does nothing and tells
--   the player once.
--
-- wow-addon-lessons kept: hooksecurefunc / HookScript post-hooks on bag frame
-- INSTANCES and slot buttons only; per-slot state in weak-keyed local tables
-- (nothing written onto Blizzard frames, slots, or tooltips); overlays are our
-- own frames, painted from our own OnUpdate (never inside a bag hook); the bag
-- Items table is read with rawget, never EnumerateValidItems / GetBagSize /
-- ContainerFrameUtil_EnumerateContainerFrames; tooltip lines are added at once
-- (no flicker) except while a bag-slot click is in progress, when they are
-- deferred one frame (ForeverAHPrices 0.1.16); SetAutoFocus(false) on the note
-- box; every value from the client goes through issecretvalue.

local _, ns = ...

local api
local K = { frames = 0, slots = 0 }

local overlays = setmetatable({}, { __mode = "k" })
local hookedFrames = setmetatable({}, { __mode = "k" })
local hookedSlots = setmetatable({}, { __mode = "k" })
local dirtyFrames = setmetatable({}, { __mode = "k" })
local tipSeen = setmetatable({}, { __mode = "k" })

local deferFrame
local dirtyAll = false
local pendingTip, pendingTipId, pendingTipData
local pendingOpenSlot
local bagClickActive = false
local lastTipId
local unsafeWarned = false
local menu

local OUTLINE = 2
local MENU_W, MENU_H = 236, 150
local MENU_NAME = "ForeverPriceNotesKeepMenu"

local function plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local function db()
  return api and api.getDB and api.getDB() or nil
end

local function say(msg)
  if api and api.say then api.say(msg) end
end

local function fill(tex, r, g, b, a)
  if tex and tex.SetColorTexture then tex:SetColorTexture(r, g, b, a or 1) end
end

local function fontObject(fs, name)
  if not fs or not fs.SetFontObject then return end
  local obj = name and _G[name]
  if obj then pcall(fs.SetFontObject, fs, obj) end
end

local function itemLabel(id)
  local name = ns.calcItemName and ns.calcItemName(id) or nil
  if type(name) == "string" and name ~= "" then return name end
  return "item " .. tostring(id)
end

-- ---------------------------------------------------------------- bag reads

local function itemIdAt(bag, index)
  if type(bag) ~= "number" or type(index) ~= "number" then return nil end
  if C_Container and C_Container.GetContainerItemInfo then
    local ok, info = pcall(C_Container.GetContainerItemInfo, bag, index)
    if ok and plain(info) == nil then info = nil end
    if ok and type(info) == "table" then
      local id = plain(info.itemID) or plain(info.itemId)
      id = tonumber(id)
      if id then return id end
      local link = plain(info.hyperlink)
      if type(link) == "string" and ns.itemIdFromLink then
        local fromLink = ns.itemIdFromLink(link)
        if fromLink then return fromLink end
      end
    end
  end
  if C_Container and C_Container.GetContainerItemLink and ns.itemIdFromLink then
    local ok, link = pcall(C_Container.GetContainerItemLink, bag, index)
    link = ok and plain(link) or nil
    if type(link) == "string" then return ns.itemIdFromLink(link) end
  end
  return nil
end

-- Plain reads only. GetBagID is `self.bagID or self:GetParent():GetID()` in
-- the Forever UI source and writes nothing.
local function bagAndSlotOf(slot)
  if type(slot) ~= "table" then return nil, nil end
  local index
  if slot.GetID then
    local ok, v = pcall(slot.GetID, slot)
    index = ok and tonumber(plain(v)) or nil
  end
  local bag
  if slot.GetBagID then
    local ok, v = pcall(slot.GetBagID, slot)
    bag = ok and tonumber(plain(v)) or nil
  end
  if bag == nil then
    local parent = slot.GetParent and slot:GetParent()
    if parent and parent.GetID then
      local ok, v = pcall(parent.GetID, parent)
      bag = ok and tonumber(plain(v)) or nil
    end
  end
  return bag, index
end

-- The bag frame's slot buttons from the plain Items table.
local function slotsOf(frame)
  local out = {}
  if type(frame) ~= "table" then return out end
  local items = rawget(frame, "Items")
  if type(items) == "table" then
    for i = 1, #items do
      if items[i] then out[#out + 1] = items[i] end
    end
    if #out > 0 then return out end
  end
  local name = frame.GetName and frame:GetName()
  if name and _G then
    for i = 1, 36 do
      local s = _G[name .. "Item" .. i]
      if s then out[#out + 1] = s else break end
    end
  end
  return out
end

local function collectFrames()
  local seen, list = {}, {}
  local function add(frame)
    if type(frame) ~= "table" or seen[frame] then return end
    seen[frame] = true
    list[#list + 1] = frame
  end
  -- Never ContainerFrameUtil_EnumerateContainerFrames: it builds a cached
  -- list on first use, and a first use from addon code taints it (lesson 7).
  local container = rawget(_G, "ContainerFrameContainer")
  local blizzList = container and rawget(container, "ContainerFrames")
  if type(blizzList) == "table" then
    for _, frame in pairs(blizzList) do add(frame) end
  end
  local maxFrames = tonumber(rawget(_G, "NUM_CONTAINER_FRAMES")) or 13
  if maxFrames < 13 then maxFrames = 13 end
  for i = 1, maxFrames do add(rawget(_G, "ContainerFrame" .. i)) end
  add(rawget(_G, "ContainerFrameCombinedBags"))
  return list
end

local function mouseOver(frame)
  if not frame or not frame.IsMouseOver then return false end
  local ok, v = pcall(frame.IsMouseOver, frame)
  return ok and v == true
end

-- ---------------------------------------------------------------- outline overlay

local function ensureHolder(slot)
  local ov = overlays[slot]
  if ov and ov.holder then return ov end
  if not CreateFrame then return nil end
  local parent = slot.GetParent and slot:GetParent() or nil
  if type(parent) ~= "table" then parent = UIParent end
  local ok, holder = pcall(CreateFrame, "Frame", nil, parent)
  if not ok or not holder then return nil end
  ov = { holder = holder, edges = {} }
  overlays[slot] = ov
  return ov
end

-- Our own frame, anchored to the slot like the AH Prices vendor dot. Never a
-- setter or field write on the slot itself.
local function layoutHolder(slot, ov)
  local holder = ov.holder
  local level = 0
  if slot.GetFrameLevel then
    local ok, v = pcall(slot.GetFrameLevel, slot)
    if ok then level = tonumber(plain(v)) or 0 end
  end
  local parent = slot.GetParent and slot:GetParent() or nil
  if type(parent) == "table" and holder.SetParent and holder:GetParent() ~= parent then
    pcall(holder.SetParent, holder, parent)
  end
  -- Under the AH Prices dot (level + 10) and the RestedXP corner dot.
  if holder.SetFrameLevel then pcall(holder.SetFrameLevel, holder, level + 4) end
  holder:ClearAllPoints()
  holder:SetPoint("TOPLEFT", slot, "TOPLEFT", 0, 0)
  holder:SetPoint("BOTTOMRIGHT", slot, "BOTTOMRIGHT", 0, 0)
end

local function ensureDot(slot)
  local ov = ensureHolder(slot)
  if not ov then return nil end
  if not ov.built then
    local holder = ov.holder
    if holder.EnableMouse then holder:EnableMouse(false) end
    local function edge(point1, point2, w, h, x1, y1, x2, y2)
      local t = holder:CreateTexture(nil, "OVERLAY")
      if t.SetDrawLayer then t:SetDrawLayer("OVERLAY", 5) end
      t:SetPoint(point1, holder, point1, x1, y1)
      t:SetPoint(point2, holder, point2, x2, y2)
      if w then t:SetWidth(w) end
      if h then t:SetHeight(h) end
      return t
    end
    local T = OUTLINE
    ov.edges[1] = edge("TOPLEFT", "TOPRIGHT", nil, T, 0, 0, 0, 0)
    ov.edges[2] = edge("BOTTOMLEFT", "BOTTOMRIGHT", nil, T, 0, 0, 0, 0)
    ov.edges[3] = edge("TOPLEFT", "BOTTOMLEFT", T, nil, 0, -T, 0, T)
    ov.edges[4] = edge("TOPRIGHT", "BOTTOMRIGHT", T, nil, 0, -T, 0, T)
    -- Small white square, bottom-left: this item also has a note.
    local mark = holder:CreateTexture(nil, "OVERLAY")
    if mark.SetDrawLayer then mark:SetDrawLayer("OVERLAY", 6) end
    mark:SetSize(6, 6)
    mark:SetPoint("BOTTOMLEFT", holder, "BOTTOMLEFT", T + 1, T + 1)
    fill(mark, 1, 1, 1, 1)
    ov.noteMark = mark
    ov.built = true
  end
  layoutHolder(slot, ov)
  return ov
end

local function hideDot(slot)
  local ov = overlays[slot]
  if ov and ov.holder and ov.holder.Hide then ov.holder:Hide() end
end

local function updateFromButton(slot)
  local d = db()
  local bag, index = bagAndSlotOf(slot)
  local id = d and bag and index and itemIdAt(bag, index) or nil
  local rec = id and ns.keepGet(d, id) or nil
  if not rec then
    hideDot(slot)
    return
  end
  local c = ns.keepColor(rec.color) or ns.keepColor(ns.KEEP_DEFAULT_COLOR)
  local ov = ensureDot(slot)
  if not ov then return end
  for i = 1, #ov.edges do fill(ov.edges[i], c.r, c.g, c.b, 1) end
  if ov.noteMark then
    if type(rec.note) == "string" and rec.note ~= "" then ov.noteMark:Show() else ov.noteMark:Hide() end
  end
  ov.holder:Show()
end

-- ---------------------------------------------------------------- click and tooltip timing

local function inUseClick()
  return bagClickActive
end

local function warnUnsafeOnce()
  if unsafeWarned then return end
  unsafeWarned = true
  say("Alt+right-click used that item, because no click action in your Key Bindings uses Alt "
    .. "(Self Cast key). Notes did not open its menu. Use /pnotes keep with the item hovered, "
    .. "or set the Self Cast key back to Alt.")
end

local function onSlotMouseDown()
  bagClickActive = true
end

local function onSlotDone()
  bagClickActive = false
end

local function boolCall(fn, ...)
  if type(fn) ~= "function" then return false end
  local ok, v = pcall(fn, ...)
  if not ok then return false end
  return plain(v) == true
end

local function scheduleDefer()
  if deferFrame and deferFrame.Show then deferFrame:Show() end
end

-- Post-hook of the slot's own OnClick: it runs AFTER Blizzard's handler, so it
-- can neither cancel nor cause a use. It only decides whether to open the menu.
local function onSlotClick(slot, button)
  bagClickActive = false
  local c = {
    button = plain(button),
    alt = boolCall(IsAltKeyDown),
    shift = boolCall(IsShiftKeyDown),
    ctrl = boolCall(IsControlKeyDown),
    anyModified = boolCall(IsModifiedClick),
    autoLoot = boolCall(IsModifiedClick, "AUTOLOOTTOGGLE"),
  }
  local decision = ns.keepAltDecision(c)
  if decision ~= "ignore" then
    K.lastAlt = { decision = decision, anyModified = c.anyModified, autoLoot = c.autoLoot }
  end
  if decision == "open" then
    -- Work happens in our own OnUpdate, never inside the click hook.
    pendingOpenSlot = slot
    scheduleDefer()
  elseif decision == "unsafe" then
    warnUnsafeOnce()
  end
end

local function hookSlot(slot)
  if type(slot) ~= "table" or hookedSlots[slot] or not slot.HookScript then return end
  hookedSlots[slot] = true
  K.slots = K.slots + 1
  -- OnMouseDown sets the flag so it is already true when OnClick runs the use
  -- path; OnClick / OnDragStart / OnLeave clear it (OnMouseUp runs first).
  pcall(slot.HookScript, slot, "OnMouseDown", onSlotMouseDown)
  pcall(slot.HookScript, slot, "OnClick", onSlotClick)
  pcall(slot.HookScript, slot, "OnDragStart", onSlotDone)
  pcall(slot.HookScript, slot, "OnLeave", onSlotDone)
end

local function updateContainerFrame(frame)
  local list = slotsOf(frame)
  for i = 1, #list do
    hookSlot(list[i])
    updateFromButton(list[i])
  end
end

local function closeMenuForFrame(frame)
  if menu and menu.owner == frame and menu.frame and menu.frame:IsShown() then
    menu.close("owner")
  end
end

local scheduleDots

local function hookInstance(frame)
  if type(frame) ~= "table" or hookedFrames[frame] then return end
  hookedFrames[frame] = true
  K.frames = K.frames + 1
  if hooksecurefunc and type(frame.UpdateItems) == "function" then
    pcall(hooksecurefunc, frame, "UpdateItems", function(self) scheduleDots(self) end)
  end
  if frame.HookScript then
    pcall(frame.HookScript, frame, "OnShow", function(self) scheduleDots(self) end)
    pcall(frame.HookScript, frame, "OnHide", function(self) closeMenuForFrame(self) end)
  end
  local list = slotsOf(frame)
  for i = 1, #list do hookSlot(list[i]) end
end

local function hookAllFrames()
  local frames = collectFrames()
  for i = 1, #frames do hookInstance(frames[i]) end
  return frames
end

function scheduleDots(frame)
  if frame then dirtyFrames[frame] = true else dirtyAll = true end
  scheduleDefer()
end

-- ---------------------------------------------------------------- tooltip

local function noteTipSeen(tip, data)
  local n = 0
  if tip.NumLines then
    local ok, v = pcall(tip.NumLines, tip)
    n = ok and tonumber(plain(v)) or 0
  end
  tipSeen[tip] = { data = data, n = n }
end

local function appendKeepLines(tip, itemId, data, allowHidden)
  local d = db()
  if not d or not tip or not itemId then return end
  local rec = ns.keepGet(d, itemId)
  if not rec then return end
  if tip.IsForbidden and tip:IsForbidden() then return end
  if not allowHidden and tip.IsShown and not tip:IsShown() then return end
  local lines = ns.keepTooltipLines(rec)
  for i = 1, #lines do
    local l = lines[i]
    tip:AddLine(l[1], l[2], l[3], l[4], l[5])
  end
  noteTipSeen(tip, data)
  -- Resize only a tooltip that is already shown (the one-frame-later path).
  -- In the post-call, TooltipDataHandler.lua:298-300 shows it right after;
  -- a first Show from addon code would run its OnShow tainted (lesson 62).
  if not allowHidden and tip.Show and tip.IsShown and tip:IsShown() then tip:Show() end
end

local function scheduleTooltip(tip, itemId, data)
  pendingTip, pendingTipId, pendingTipData = tip, itemId, data
  scheduleDefer()
end

local function onItemTooltip(tip, data)
  if type(data) ~= "table" or plain(data) == nil then return end
  if tip ~= rawget(_G, "GameTooltip") and tip ~= rawget(_G, "ItemRefTooltip") then return end
  local id = plain(rawget(data, "id"))
  id = tonumber(id)
  if not id then return end
  if tip == rawget(_G, "GameTooltip") then
    lastTipId = id
  end
  local d = db()
  if not d or not ns.keepGet(d, id) then return end
  -- One block per tooltip build: a repeat call on the same data and line count
  -- is a duplicate (lesson 2).
  local seen = tipSeen[tip]
  if seen and seen.data == data then
    local n = 0
    if tip.NumLines then
      local ok, v = pcall(tip.NumLines, tip)
      n = ok and tonumber(plain(v)) or 0
    end
    if seen.n == n then return end
  end
  -- During a bag-slot click Blizzard may rebuild this tooltip in the same
  -- execution as the use path; add our lines one frame later then.
  if inUseClick() then
    scheduleTooltip(tip, id, data)
    return
  end
  appendKeepLines(tip, id, data, true)
end

local function installTooltip()
  if K.tipInstalled then return end
  local tdp = rawget(_G, "TooltipDataProcessor")
  local e = rawget(_G, "Enum")
  local tt = e and rawget(e, "TooltipDataType")
  if type(tdp) ~= "table" or type(tdp.AddTooltipPostCall) ~= "function" or type(tt) ~= "table" then return end
  local kind = rawget(tt, "Item")
  if kind == nil then return end
  K.tipInstalled = true
  pcall(tdp.AddTooltipPostCall, kind, function(tip, data) pcall(onItemTooltip, tip, data) end)
end

-- ---------------------------------------------------------------- menu

local function menuRefreshSwatches()
  if not menu then return end
  local d = db()
  local rec = d and menu.itemId and ns.keepGet(d, menu.itemId) or nil
  for i = 1, #menu.swatches do
    local sw = menu.swatches[i]
    local on = rec and rec.color == sw.key
    if sw.ring then if on then sw.ring:Show() else sw.ring:Hide() end end
  end
  if menu.clearBtn then
    if menu.clearBtn.SetAlpha then menu.clearBtn:SetAlpha(rec and 1 or 0.5) end
  end
end

local function repaintAll()
  scheduleDots()
end

-- Saves the note box into the record it was loaded from. Never writes while
-- the box is not loaded, and never when the text did not change (lesson 9).
local function menuSaveNote()
  if not menu or not menu.loadedId or menu.loadedId ~= menu.itemId then return end
  local d = db()
  if not d then return end
  local text = plain(menu.box:GetText())
  if type(text) ~= "string" then return end
  local clean = ns.keepCleanNote(text)
  local rec = ns.keepGet(d, menu.itemId)
  local current = (rec and rec.note) or ""
  if clean == current then return end
  if clean == "" and not rec then return end
  local saved, why = ns.keepSet(d, menu.itemId, { note = clean })
  if not saved then
    if why == "full" then say("Keep marks are full (" .. ns.KEEP_MAX_MARKS .. "). Clear one first.") end
    return
  end
  menuRefreshSwatches()
  repaintAll()
end

local function menuClose(reason)
  if not menu or not menu.frame then return end
  if menu.box and menu.box.HasFocus and menu.box:HasFocus() then menu.box:ClearFocus() end
  if menu.frame:IsShown() then menu.frame:Hide() end
  menu.reason = reason
end

local function menuPick(colorKey)
  local d = db()
  if not d or not menu or not menu.itemId then return end
  menuSaveNote()
  local rec, why = ns.keepSet(d, menu.itemId, { color = colorKey })
  if not rec and why == "full" then
    say("Keep marks are full (" .. ns.KEEP_MAX_MARKS .. "). Clear one first.")
  end
  menuRefreshSwatches()
  repaintAll()
end

local function menuClear()
  local d = db()
  if not d or not menu or not menu.itemId then return end
  local id = menu.itemId
  menu.loadedId = nil
  ns.keepClear(d, id)
  say("Cleared the KEEP mark on " .. itemLabel(id) .. ".")
  repaintAll()
  menuClose("clear")
end

local function makeButton(parent, width, text, onClick)
  local b = CreateFrame("Button", nil, parent)
  b:SetWidth(width)
  b:SetHeight(18)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  fill(bg, 0.18, 0.22, 0.3, 1)
  local fs = b:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontNormalSmall")
  fs:SetPoint("CENTER")
  fs:SetText(text)
  b.fpnLabel = fs
  b:SetScript("OnClick", onClick)
  return b
end

local function ensureMenu()
  if menu then return menu end
  local f = CreateFrame("Frame", MENU_NAME, UIParent)
  f:SetWidth(MENU_W)
  f:SetHeight(MENU_H)
  if f.SetFrameStrata then f:SetFrameStrata("DIALOG") end
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:EnableMouse(true)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fill(bg, 0.04, 0.04, 0.06, 0.96)
  local edgeTop = f:CreateTexture(nil, "BORDER")
  edgeTop:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
  edgeTop:SetPoint("TOPRIGHT", f, "TOPRIGHT", 0, 0)
  edgeTop:SetHeight(2)
  fill(edgeTop, 0.4, 0.8, 1, 1)

  local title = f:CreateFontString(nil, "OVERLAY")
  fontObject(title, "GameFontNormal")
  title:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -9)
  title:SetPoint("TOPRIGHT", f, "TOPRIGHT", -10, -9)
  if title.SetJustifyH then title:SetJustifyH("LEFT") end
  if title.SetWordWrap then title:SetWordWrap(false) end

  local sub = f:CreateFontString(nil, "OVERLAY")
  fontObject(sub, "GameFontHighlightSmall")
  sub:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -26)
  sub:SetText("Keep mark: pick an outline color")

  local M = { frame = f, title = title, swatches = {} }
  menu = M
  M.close = menuClose

  for i = 1, #ns.KEEP_COLORS do
    local c = ns.KEEP_COLORS[i]
    local sw = CreateFrame("Button", nil, f)
    sw:SetWidth(22)
    sw:SetHeight(22)
    sw:SetPoint("TOPLEFT", f, "TOPLEFT", 10 + (i - 1) * 30, -44)
    local ring = sw:CreateTexture(nil, "BORDER")
    ring:SetPoint("TOPLEFT", sw, "TOPLEFT", -2, 2)
    ring:SetPoint("BOTTOMRIGHT", sw, "BOTTOMRIGHT", 2, -2)
    fill(ring, 1, 1, 1, 1)
    ring:Hide()
    local face = sw:CreateTexture(nil, "ARTWORK")
    face:SetAllPoints(sw)
    fill(face, c.r, c.g, c.b, 1)
    sw:SetScript("OnClick", function() menuPick(c.key) end)
    sw:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      if GameTooltip.SetText then GameTooltip:SetText(c.label .. " outline") end
      GameTooltip:Show()
    end)
    sw:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    M.swatches[i] = { key = c.key, ring = ring, button = sw }
  end

  local noteLabel = f:CreateFontString(nil, "OVERLAY")
  fontObject(noteLabel, "GameFontHighlightSmall")
  noteLabel:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -76)
  noteLabel:SetText("Add/Edit note (" .. ns.KEEP_NOTE_MAX .. " characters max)")

  local box = CreateFrame("EditBox", nil, f)
  box:SetWidth(MENU_W - 20)
  box:SetHeight(20)
  box:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -92)
  box:SetAutoFocus(false)
  if box.SetMultiLine then box:SetMultiLine(false) end
  if box.SetMaxLetters then box:SetMaxLetters(ns.KEEP_NOTE_MAX) end
  if box.SetFontObject and _G.ChatFontNormal then pcall(box.SetFontObject, box, _G.ChatFontNormal) end
  if box.SetTextInsets then box:SetTextInsets(4, 4, 0, 0) end
  local boxBg = box:CreateTexture(nil, "BACKGROUND")
  boxBg:SetAllPoints(box)
  fill(boxBg, 0.02, 0.02, 0.03, 1)
  -- Focus only from a click in the box (lesson 19); opening the menu never
  -- takes the keyboard.
  box:SetScript("OnMouseDown", function(self)
    if self.HasFocus and not self:HasFocus() then self:SetFocus() end
  end)
  box:SetScript("OnMouseUp", function(self, button)
    if button == "RightButton" and ns.NotesEdit_OnRightUp then
      ns.NotesEdit_OnRightUp(self, button)
    end
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnEnterPressed", function(self)
    menuSaveNote()
    self:ClearFocus()
  end)
  box:SetScript("OnTextChanged", function(self, userInput)
    if ns.NotesEdit_OnTextChanged then
      ns.NotesEdit_OnTextChanged(self, userInput == true)
    end
  end)
  box:SetScript("OnEditFocusGained", function(self)
    if ns.NotesEdit_ResetBox and (not self.fpnHistReady) then
      ns.NotesEdit_ResetBox(self)
      self.fpnHistReady = true
    end
    -- Poll Cmd/Ctrl+Z only while this box has focus (no idle OnUpdate).
    self:SetScript("OnUpdate", function(me)
      if ns.NotesEdit_Poll then ns.NotesEdit_Poll(me) end
    end)
  end)
  box:SetScript("OnEditFocusLost", function(self)
    self:SetScript("OnUpdate", nil)
    menuSaveNote()
  end)
  M.box = box

  local save = makeButton(f, 60, "Save note", function() menuSaveNote() end)
  save:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -122)
  local clear = makeButton(f, 80, "Clear mark", function() menuClear() end)
  clear:SetPoint("LEFT", save, "RIGHT", 6, 0)
  M.clearBtn = clear
  local close = makeButton(f, 50, "Close", function() menuClose("button") end)
  close:SetPoint("LEFT", clear, "RIGHT", 6, 0)

  -- 0.3.49: Whisper / Party / Guild on this same KEEP menu (the bag slot
  -- already uses right-click to open it).
  local shareLab = f:CreateFontString(nil, "OVERLAY")
  fontObject(shareLab, "GameFontHighlightSmall")
  shareLab:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -148)
  shareLab:SetText("Share price line")
  M.shareLabel = shareLab
  M.shareBtns = {}
  for i = 1, 3 do
    local b = makeButton(f, MENU_W - 20, "Whisper", function() end)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 10, -166 - (i - 1) * 22)
    M.shareBtns[i] = b
  end

  -- Outside click closes the menu. GLOBAL_MOUSE_DOWN is registered only while
  -- the menu is shown (no idle work).
  local dismiss = CreateFrame("Frame")
  dismiss:SetScript("OnEvent", function(_, event)
    if event ~= "GLOBAL_MOUSE_DOWN" or not f:IsShown() then return end
    if ns.NotesEdit_MouseOverMenu and ns.NotesEdit_MouseOverMenu() then return end
    if not mouseOver(f) then menuClose("outside") end
  end)
  M.dismiss = dismiss
  f:SetScript("OnShow", function()
    if not M.dismissOn then
      local ok = pcall(dismiss.RegisterEvent, dismiss, "GLOBAL_MOUSE_DOWN")
      M.dismissOn = ok and true or false
    end
  end)
  f:SetScript("OnHide", function()
    if ns.NotesEdit_CloseMenu then ns.NotesEdit_CloseMenu("owner") end
    -- Save into the record the box was loaded from, then forget it.
    menuSaveNote()
    M.loadedId = nil
    if M.dismissOn then
      pcall(dismiss.UnregisterEvent, dismiss, "GLOBAL_MOUSE_DOWN")
      M.dismissOn = false
    end
  end)
  if type(UISpecialFrames) == "table" then
    local present = false
    for i = 1, #UISpecialFrames do if UISpecialFrames[i] == MENU_NAME then present = true end end
    if not present then UISpecialFrames[#UISpecialFrames + 1] = MENU_NAME end
  end
  f:Hide()
  return M
end

function ns.Keep_OpenMenu(itemId, ownerFrame)
  local d = db()
  itemId = ns.keepValidId and ns.keepValidId(itemId)
  if not d or not itemId then return false end
  local M = ensureMenu()
  -- A menu already open for another item: keep what was typed there first.
  menuSaveNote()
  M.itemId = itemId
  M.loadedId = nil
  M.owner = ownerFrame
  local rec = ns.keepGet(d, itemId)
  M.title:SetText(itemLabel(itemId))
  M.box:SetText((rec and rec.note) or "")
  if ns.NotesEdit_ResetBox then ns.NotesEdit_ResetBox(M.box, (rec and rec.note) or "") end
  M.box.fpnHistReady = true
  if M.box.ClearFocus then M.box:ClearFocus() end
  M.loadedId = itemId
  menuRefreshSwatches()
  local shareN = 0
  if ns.ItemShare_PaintButtons then
    shareN = ns.ItemShare_PaintButtons(M.shareBtns, itemId) or 0
  end
  if M.shareLabel then
    if shareN > 0 then M.shareLabel:Show() else M.shareLabel:Hide() end
  end
  M.frame:SetHeight(150 + (shareN > 0 and (18 + shareN * 22) or 0))
  -- At the cursor, kept on screen.
  local x, y = 0, 0
  if GetCursorPosition then
    local ok, cx, cy = pcall(GetCursorPosition)
    if ok then x, y = tonumber(plain(cx)) or 0, tonumber(plain(cy)) or 0 end
  end
  local scale = 1
  if UIParent and UIParent.GetEffectiveScale then
    local ok, s = pcall(UIParent.GetEffectiveScale, UIParent)
    if ok then scale = tonumber(plain(s)) or 1 end
  end
  if scale <= 0 then scale = 1 end
  M.frame:ClearAllPoints()
  M.frame:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x / scale + 8, y / scale - 8)
  M.frame:Show()
  if ns.RaiseMenu then ns.RaiseMenu(M.frame) end
  return true
end

-- ---------------------------------------------------------------- deferred work

local function openForSlot(slot)
  local bag, index = bagAndSlotOf(slot)
  local id = bag and index and itemIdAt(bag, index) or nil
  if not id then return end
  local parent = slot.GetParent and slot:GetParent() or nil
  ns.Keep_OpenMenu(id, parent)
end

local function flush()
  if deferFrame and deferFrame.Hide then deferFrame:Hide() end
  local tip, id, data = pendingTip, pendingTipId, pendingTipData
  pendingTip, pendingTipId, pendingTipData = nil, nil, nil
  if tip and id then
    -- Not after the tooltip was hidden, and not twice for one build.
    local seen = tipSeen[tip]
    local n = 0
    if tip.NumLines then
      local ok, v = pcall(tip.NumLines, tip)
      n = ok and tonumber(plain(v)) or 0
    end
    if not (seen and seen.data == data and seen.n == n) then
      appendKeepLines(tip, id, data, false)
    end
  end
  local slot = pendingOpenSlot
  pendingOpenSlot = nil
  if slot then openForSlot(slot) end
  local frames = hookAllFrames()
  if dirtyAll then
    dirtyAll = false
    for i = 1, #frames do
      local fr = frames[i]
      local shown = true
      if fr.IsShown then
        local ok, v = pcall(fr.IsShown, fr)
        shown = ok and v == true
      end
      if shown then updateContainerFrame(fr) end
    end
  end
  local pending = {}
  for fr in pairs(dirtyFrames) do
    pending[#pending + 1] = fr
    dirtyFrames[fr] = nil
  end
  for i = 1, #pending do updateContainerFrame(pending[i]) end
end

-- ---------------------------------------------------------------- hovered item and slash

local function hoveredItemId()
  -- 1. the bag slot under the mouse (typing in chat does not move the mouse)
  local focus
  if GetMouseFoci then
    local ok, foci = pcall(GetMouseFoci)
    if ok and type(foci) == "table" then focus = foci[1] end
  end
  if focus == nil and GetMouseFocus then
    local ok, f = pcall(GetMouseFocus)
    if ok then focus = f end
  end
  if type(focus) == "table" and hookedSlots[focus] then
    local bag, index = bagAndSlotOf(focus)
    local id = bag and index and itemIdAt(bag, index) or nil
    if id then return id end
  end
  -- 2. the item tooltip that is showing now
  local tip = rawget(_G, "GameTooltip")
  if tip and lastTipId and tip.IsShown then
    local ok, shown = pcall(tip.IsShown, tip)
    if ok and shown == true then return lastTipId end
  end
  return nil
end

local function noItemMessage()
  say("Hover an item (a bag slot or any item tooltip) first, or add an item link: /pnotes keep [Item Link]")
end

local function listKeeps()
  local d = db()
  local ids = ns.keepIds(d)
  if #ids == 0 then
    say("No keep marks yet. Alt+right-click a bag item, or hover it and type /pnotes keep.")
    return
  end
  say("Keep marks (" .. #ids .. "):")
  for i = 1, math.min(#ids, ns.KEEP_LIST_MAX) do
    local id = ids[i]
    say("  " .. ns.keepListLine(id, ns.keepGet(d, id), itemLabel(id)))
  end
  if #ids > ns.KEEP_LIST_MAX then
    say("  ... and " .. (#ids - ns.KEEP_LIST_MAX) .. " more")
  end
end

local function debugKeeps()
  local d = db()
  local shown = 0
  for _, ov in pairs(overlays) do
    if ov.holder and ov.holder.IsShown and ov.holder:IsShown() then shown = shown + 1 end
  end
  local selfCast, autoLoot = "?", "?"
  if GetModifiedClick then
    local ok1, v1 = pcall(GetModifiedClick, "SELFCAST")
    if ok1 and plain(v1) ~= nil then selfCast = tostring(v1) end
    local ok2, v2 = pcall(GetModifiedClick, "AUTOLOOTTOGGLE")
    if ok2 and plain(v2) ~= nil then autoLoot = tostring(v2) end
  end
  say("Keep marks: " .. ns.keepCount(d) .. " saved; " .. K.frames .. (K.frames == 1 and " bag frame hooked, " or " bag frames hooked, ")
    .. K.slots .. (K.slots == 1 and " slot hooked, " or " slots hooked, ") .. shown .. (shown == 1 and " outline shown; tooltip hook " or " outlines shown; tooltip hook ")
    .. (K.tipInstalled and "on" or "OFF") .. ".")
  say("Modified-click keys: SELFCAST=" .. selfCast .. ", AUTOLOOTTOGGLE=" .. autoLoot
    .. ". Alt+right-click is safe only when SELFCAST or another action is ALT.")
  local l = K.lastAlt
  if l then
    say("Last Alt+right-click: " .. l.decision .. " (IsModifiedClick()=" .. tostring(l.anyModified)
      .. ", AUTOLOOTTOGGLE=" .. tostring(l.autoLoot) .. ").")
  else
    say("No Alt+right-click on a bag slot yet this session.")
  end
end

function ns.Keep_Slash(cmd, rest)
  local d = db()
  if not d then say("Keep marks are not ready yet.") return end
  rest = type(rest) == "string" and rest or ""
  if cmd == "keeps" then
    if rest:lower() == "debug" then debugKeeps() else listKeeps() end
    return
  end
  if cmd == "keep" then
    local p = ns.keepParseKeep(rest)
    if p.action == "error" then say(p.message) return end
    local id = p.id or hoveredItemId()
    if not id then noItemMessage() return end
    if p.action == "clear" then
      if ns.keepClear(d, id) then
        say("Cleared the KEEP mark on " .. itemLabel(id) .. ".")
        repaintAll()
      else
        say(itemLabel(id) .. " has no KEEP mark.")
      end
      return
    end
    local existed = ns.keepGet(d, id) ~= nil
    local rec, why = ns.keepSet(d, id, { color = p.color })
    if not rec then
      if why == "full" then say("Keep marks are full (" .. ns.KEEP_MAX_MARKS .. "). Clear one first.") end
      return
    end
    local c = ns.keepColor(rec.color)
    say((existed and "Updated " or "Marked ") .. itemLabel(id) .. " as KEEP (" .. (c and c.label or rec.color) .. ").")
    repaintAll()
    return
  end
  if cmd == "itemnote" then
    local p = ns.keepParseNote(rest)
    local id = p.id or hoveredItemId()
    if not id then noItemMessage() return end
    if not p.clear and not p.raw then
      local rec = ns.keepGet(d, id)
      if rec and rec.note then
        say(itemLabel(id) .. ": " .. rec.note)
      else
        say(itemLabel(id) .. " has no note. /pnotes itemnote <text> sets one (" .. ns.KEEP_NOTE_MAX .. " characters max).")
      end
      return
    end
    local rec, why = ns.keepSet(d, id, { note = p.clear and "" or p.text })
    if not rec then
      if why == "full" then say("Keep marks are full (" .. ns.KEEP_MAX_MARKS .. "). Clear one first.") end
      return
    end
    if p.clear then
      say("Cleared the note on " .. itemLabel(id) .. ".")
    else
      say("Note saved on " .. itemLabel(id) .. " (it is also marked KEEP).")
    end
    repaintAll()
  end
end

-- Core calls this from ADDON_LOADED after ForeverPriceNotesDB is ready.
function ns.Keep_Init(a)
  api = a
  if not deferFrame then
    deferFrame = CreateFrame("Frame")
    deferFrame:SetScript("OnUpdate", function()
      if pendingTip or pendingOpenSlot or dirtyAll or next(dirtyFrames) then flush() elseif deferFrame.Hide then deferFrame:Hide() end
    end)
    deferFrame:SetScript("OnEvent", function() scheduleDots() end)
    deferFrame:RegisterEvent("BAG_UPDATE_DELAYED")
    deferFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
    deferFrame:Hide()
  end
  installTooltip()
  hookAllFrames()
  scheduleDots()
end
