-- ForeverPriceNotes 0.3.32b/c: Best in Slot window. 0.3.36: raid-row notes.
-- Built on the first open only (lazy); the data addon ForeverPriceNotes_BISDB
-- is loaded on demand at that moment, never at login. No EditBox here, so
-- nothing can take keyboard focus (lesson 19). Only our own frames are
-- touched; item tooltips use GameTooltip:SetItemByID like Blizzard's own
-- UIPanelTemplates.lua:179 (lesson 1).
local _, ns = ...

local FRAME_NAME = "ForeverPriceNotesBISFrame"
local B = {}            -- UI state (frames)
local rowsData = {}     -- current rows from ns.BIS_Rows
local offset = 0
local addRaidNoteLines
local checkOffset = 0   -- 0.3.36 item check: first panel line shown (mouse wheel)

local function isSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function fill(tex, r, g, b, a)
  if not tex then return end
  if tex.SetColorTexture and pcall(tex.SetColorTexture, tex, r, g, b, a) then return end
  if tex.SetTexture then pcall(tex.SetTexture, tex, r, g, b, a) end
end

local function font(fs, name)
  local obj = name and _G[name]
  if obj and fs and fs.SetFontObject then pcall(fs.SetFontObject, fs, obj) end
end

local function getDB()
  local db = ForeverPriceNotesDB
  if type(db) ~= "table" then return nil end
  if type(db.bis) ~= "table" then db.bis = {} end
  local s = db.bis
  if type(s.spec) ~= "table" then s.spec = {} end
  return s
end

-- ---------------------------------------------------------------- player defaults
local function playerClass()
  if not UnitClass then return nil end
  local ok, _, cls = pcall(UnitClass, "player")
  if not ok or isSecret(cls) or type(cls) ~= "string" then return nil end
  if ns.BIS_ClassIndex(cls) then return cls end
  return nil
end

local function playerLevel()
  if not UnitLevel then return nil end
  local ok, lv = pcall(UnitLevel, "player")
  if not ok or isSecret(lv) then return nil end
  return tonumber(lv)
end

local function playerFaction()
  if not UnitFactionGroup then return nil end
  local ok, f = pcall(UnitFactionGroup, "player")
  if not ok or isSecret(f) then return nil end
  if f == "Alliance" or f == "Horde" then return f end
  return nil
end

-- Current selection (session copy of the saved picks).
local sel = { cls = nil, spec = nil, level = nil, split = "nonraid", faction = nil }

-- What is on screen right now. bis.spec[cls] is only the last spec VIEWED per
-- class (browsing memory, account-wide); it is never "my spec". The
-- character's own choice is bis.my["Name-Realm"], written only by
-- "Save as my spec" (ns.BIS_SaveMySpec), 0.3.42 Tim 16:20.
local function saveSel()
  local s = getDB()
  if not s then return end
  s.cls, s.level, s.split, s.faction = sel.cls, sel.level, sel.split, sel.faction or "Both"
  if sel.cls and sel.spec then s.spec[sel.cls] = sel.spec end
end

-- Spec to show for a class: your own class -> your spec (saved, else talents,
-- else the first one marked as a guess); another class -> the spec last
-- viewed for it, else its first.
local function specForClass(cls)
  local mcls, mkey = ns.BIS_MySpec()
  if cls == mcls and mkey then return mkey end
  local s = getDB()
  return ns.BIS_DefaultSpec(cls, s and s.spec[cls])
end

local function resetToPlayer()
  sel.cls = playerClass() or sel.cls or "WARRIOR"
  sel.spec = specForClass(sel.cls)
  sel.level = ns.BIS_BracketForLevel(playerLevel() or 60)
  sel.faction = playerFaction()
  sel.split = "nonraid"
end

-- First open in a session: always your own class and spec (Tim 16:20), the
-- saved Raid/Non-Raid tab kept.
local function loadSel()
  local s = getDB()
  resetToPlayer()
  if s and s.split == "raid" then sel.split = "raid" end
end

-- ---------------------------------------------------------------- widgets
local function chip(parent, label, onClick, tip)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(20)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  fill(bg, 0.18, 0.22, 0.3, 1)
  b.fpnBg = bg
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  fill(hl, 1, 1, 1, 0.12)
  local fs = b:CreateFontString(nil, "OVERLAY")
  font(fs, "GameFontNormalSmall")
  fs:SetPoint("LEFT", b, "LEFT", 4, 0)
  fs:SetPoint("RIGHT", b, "RIGHT", -4, 0)
  fs:SetText(label)
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  b.fpnLabel = fs
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(self.fpnLabel:GetText() or "")
    local t = type(tip) == "function" and tip() or tip
    if t then GameTooltip:AddLine(t, 0.8, 0.8, 0.8, true) end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return b
end

local function paintChip(b, on)
  if b and b.fpnBg then
    if on then fill(b.fpnBg, 0.25, 0.45, 0.25, 1) else fill(b.fpnBg, 0.18, 0.22, 0.3, 1) end
  end
end

local function cycle(list, cur, dir)
  local idx = 1
  for i = 1, #list do if list[i] == cur then idx = i end end
  idx = idx + dir
  if idx < 1 then idx = #list end
  if idx > #list then idx = 1 end
  return list[idx]
end

local refresh -- forward

local function pickClass(dir)
  local list = {}
  for i = 1, #ns.BIS_CLASSES do list[i] = ns.BIS_CLASSES[i].cls end
  sel.cls = cycle(list, sel.cls, dir)
  sel.spec = specForClass(sel.cls)
  offset = 0
  refresh()
end

local function pickSpec(dir)
  local specs = ns.BIS_Specs(sel.cls)
  local list = {}
  for i = 1, #specs do list[i] = specs[i].key end
  if #list == 0 then return end
  sel.spec = cycle(list, sel.spec, dir)
  offset = 0
  refresh()
end

local function pickLevel(dir)
  sel.level = cycle(ns.BIS_Levels(), sel.level, dir)
  offset = 0
  refresh()
end

local function dirOf(button)
  return button == "RightButton" and -1 or 1
end

-- ---------------------------------------------------------------- dropdowns (0.3.42, z-order 0.3.50)
-- Tim 16:20: class and spec are dropdowns. Left-click opens the list under the
-- button, right-click still steps back one (lesson 49). The list closes on a
-- pick, on its button again, on an outside click (GLOBAL_MOUSE_DOWN only while
-- it is shown), on Escape (UISpecialFrames), on resize and when the window
-- hides (lesson 5). Picking never saves "my spec"; only Save as my spec does.
-- 0.3.50 (Tim t6902u, dropdown.mov): the Spec list in 0.3.49 opened at DIALOG
-- with frame level owner+20 and still drew behind the gear list. RaiseMenu
-- puts every open drop at FULLSCREEN_DIALOG, above the window and the list.
local DROP_NAME = "ForeverPriceNotesBISDrop"
local DROP_ROW_H = 18

local function closeDrop()
  local d = B.drop
  if d and d:IsShown() then d:Hide() end
  if d then d.owner = nil end
end
ns.BIS_CloseDrop = closeDrop

local function dropOptions(kind)
  local out = {}
  local mcls, mkey = ns.BIS_MySpec()
  local s = getDB()
  local mine = nil
  local ck = ns.BIS_PlayerCharKey()
  if s and type(s.my) == "table" and ck then mine = s.my[ck] end
  if kind == "class" then
    for i = 1, #ns.BIS_CLASSES do
      local c = ns.BIS_CLASSES[i].cls
      out[#out + 1] = { value = c, text = ns.BIS_ClassLabel(c) .. (c == mcls and " (you)" or ""), on = (c == sel.cls) }
    end
  else
    local specs = ns.BIS_Specs(sel.cls)
    for i = 1, #specs do
      local k = specs[i].key
      local tag = ""
      if sel.cls == mcls and k == mkey then
        tag = (type(mine) == "table" and mine.cls == sel.cls and mine.spec == k) and " (my spec)" or " (talents)"
      end
      out[#out + 1] = { value = k, text = specs[i].label .. tag, on = (k == sel.spec) }
    end
  end
  return out
end

local function pickFromDrop(kind, value)
  closeDrop()
  B.check = B.check -- item check keeps its item; it re-checks for the new pick
  if kind == "class" then
    if not ns.BIS_ClassIndex(value) then return end
    sel.cls = value
    sel.spec = specForClass(value)
  else
    sel.spec = value
  end
  offset = 0
  refresh()
end

local function openDrop(kind, owner)
  local win = B.win
  if not win then return end
  local d = B.drop
  if d and d:IsShown() and d.owner == owner then closeDrop() return end
  if not d then
    d = CreateFrame("Frame", DROP_NAME, win)
    d:SetFrameStrata("FULLSCREEN_DIALOG")
    d:EnableMouse(true)
    local bg = d:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(d)
    fill(bg, 0.08, 0.09, 0.13, 0.98)
    d.items = {}
    d:SetScript("OnShow", function(self)
      if self.RegisterEvent then pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end
    end)
    d:SetScript("OnHide", function(self)
      if self.UnregisterEvent then pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end
    end)
    d:SetScript("OnEvent", function(self, event)
      if event ~= "GLOBAL_MOUSE_DOWN" then return end
      if self:IsMouseOver() then return end
      if self.owner and self.owner:IsMouseOver() then return end -- the owner's OnClick toggles
      closeDrop()
    end)
    d:Hide()
    B.drop = d
    -- Escape closes the BIS dropdown (UISpecialFrames). Append once; never insert at the front.
    if type(UISpecialFrames) == "table" then
      local present = false
      for i = 1, #UISpecialFrames do if UISpecialFrames[i] == DROP_NAME then present = true end end
      if not present then UISpecialFrames[#UISpecialFrames + 1] = DROP_NAME end
    end
  end
  local opts = dropOptions(kind)
  if #opts == 0 then return end
  local ow = tonumber((owner:GetWidth())) or 140
  local w = math.max(ow, 150)
  for i = 1, #opts do
    local b = d.items[i]
    if not b then
      b = CreateFrame("Button", nil, d)
      b:SetHeight(DROP_ROW_H)
      local hl = b:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(b)
      fill(hl, 1, 1, 1, 0.15)
      local on = b:CreateTexture(nil, "BORDER")
      on:SetAllPoints(b)
      fill(on, 0.25, 0.45, 0.25, 1)
      b.fpnOn = on
      local fs = b:CreateFontString(nil, "OVERLAY")
      font(fs, "GameFontHighlightSmall")
      fs:SetPoint("LEFT", b, "LEFT", 6, 0)
      fs:SetPoint("RIGHT", b, "RIGHT", -6, 0)
      fs:SetJustifyH("LEFT")
      if fs.SetWordWrap then fs:SetWordWrap(false) end
      b.fpnOptText = fs
      b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      d.items[i] = b
    end
    local o = opts[i]
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", d, "TOPLEFT", 2, -2 - (i - 1) * DROP_ROW_H)
    b:SetWidth(w - 4)
    b.fpnOptText:SetText(o.text)
    if o.on then b.fpnOn:Show() else b.fpnOn:Hide() end
    b.fpnValue = o.value
    b:SetScript("OnClick", function(self) pickFromDrop(kind, self.fpnValue) end)
    b:Show()
  end
  for i = #opts + 1, #d.items do d.items[i]:Hide() end
  local h = #opts * DROP_ROW_H + 4
  d:SetWidth(w)
  d:SetHeight(h)
  d:ClearAllPoints()
  -- Under the button; above it when the window is too short (stays inside).
  local r = B.lastPlan and B.lastPlan.by and B.lastPlan.by[kind == "class" and "pickClass" or "pickSpec"]
  local wh = tonumber((win:GetHeight())) or 0
  local ww = tonumber((win:GetWidth())) or 0
  local x = r and r.x or 10
  if x + w > ww - 4 then x = math.max(4, ww - 4 - w) end
  local y = r and (r.y + r.h + 2) or 52
  if y + h > wh - 4 and r then y = math.max(26, r.y - 2 - h) end
  d:SetPoint("TOPLEFT", win, "TOPLEFT", x, -y)
  d.kind, d.owner = kind, owner
  d.rect = { x = x, y = y, w = w, h = h }
  d:Show()
  if ns.RaiseMenu then ns.RaiseMenu(d) end
end
ns.BIS_OpenDrop = function(kind) openDrop(kind, kind == "class" and B.pickClass or B.pickSpec) end
ns.BIS_DropState = function()
  local d = B.drop
  if not (d and d:IsShown()) then return nil end
  local out = { kind = d.kind, rect = d.rect, items = {} }
  for i = 1, #d.items do
    local b = d.items[i]
    if b:IsShown() then out.items[#out.items + 1] = { value = b.fpnValue, text = b.fpnOptText:GetText(), button = b } end
  end
  return out
end

-- Save as my spec: only for your own class (Tim 16:20).
local function saveMine()
  closeDrop()
  local mcls = ns.BIS_MySpec()
  if sel.cls ~= mcls then
    if DEFAULT_CHAT_FRAME then
      DEFAULT_CHAT_FRAME:AddMessage("Notes: Save as my spec is for your own class (" .. ns.BIS_ClassLabel(mcls) .. "); other classes are only viewed.")
    end
    return
  end
  if ns.BIS_SaveMySpec(sel.cls, sel.spec) and DEFAULT_CHAT_FRAME then
    DEFAULT_CHAT_FRAME:AddMessage("Notes: saved " .. (ns.BIS_SpecLabelForKey(sel.cls .. ":" .. sel.spec)) .. " as this character's BiS spec.")
  end
  refresh()
end

-- ---------------------------------------------------------------- rows
local function qualityHex(q)
  return ns.BIS_QUALITY_HEX[q or 1] or "ffffff"
end

-- Client item cache: name, link, quality when the item is cached; nil otherwise.
local function clientItem(id)
  local ci = C_Item
  local fn = (type(ci) == "table" and ci.GetItemInfo) or GetItemInfo
  if type(fn) ~= "function" then return nil end
  local ok, name, link, quality = pcall(fn, id)
  if not ok or isSecret(name) or isSecret(link) or isSecret(quality) then return nil end
  if type(name) ~= "string" or name == "" then return nil end
  if type(link) ~= "string" or not link:find("|Hitem:", 1, true) then link = nil end
  return name, link, tonumber(quality)
end

local function itemLink(id)
  local _, link = clientItem(id)
  return link
end

-- Ask the client to load an item (Forever has C_Item.RequestLoadItemDataByID;
-- Item:ContinueOnItemLoad needs ItemEventListener, which Forever's
-- Blizzard_ObjectAPI only loads for mainline, so we use the event instead).
local function requestItem(id)
  local ci = C_Item
  if type(ci) == "table" and type(ci.RequestLoadItemDataByID) == "function" then
    pcall(ci.RequestLoadItemDataByID, id)
  end
end

local function insertLink(link)
  -- Our own Shift-click-to-chat must not come back as an item check.
  B.ownInsert = true
  local ok, res
  if ChatFrameUtil and ChatFrameUtil.InsertLink then
    ok, res = pcall(ChatFrameUtil.InsertLink, link)
  elseif ChatEdit_InsertLink then
    ok, res = pcall(ChatEdit_InsertLink, link)
  end
  B.ownInsert = false
  return ok, res
end
ns.BIS_InsertLink = insertLink -- 0.3.42: the dungeon loot list shares it (no item check for our own links)
ns.BIS_ClientItem = clientItem
ns.BIS_RequestItem = requestItem

-- 0.3.36: the raid note (not top pick / better non-raid stats) in every tooltip of a raid row.
addRaidNoteLines = function(r)
  if not (r and r.raidNote and GameTooltip) then return end
  local lines = ns.BIS_RaidNoteTooltip(r.raidNote)
  for i = 1, #lines do
    local l = lines[i]
    GameTooltip:AddLine(l[1], l[2], l[3], l[4], true)
  end
end

-- 0.3.36: the full color key (raid notes + row tags) in a tooltip.
local function addKeyLines()
  if not GameTooltip then return end
  GameTooltip:AddLine("Color key for raid notes:", 1, 0.82, 0)
  for i = 1, #ns.BIS_KEY do
    local k = ns.BIS_KEY[i]
    local c = ns.BIS_NOTE_COLORS[k.kind]
    GameTooltip:AddLine(k.long, c[1], c[2], c[3], true)
  end
  GameTooltip:AddLine("Row tags (right side):", 1, 0.82, 0)
  for i = 1, #ns.BIS_KEY_TAGS do
    local t = ns.BIS_KEY_TAGS[i]
    GameTooltip:AddLine(t.long, t.color[1], t.color[2], t.color[3], true)
  end
end

local function rowTagTooltip(self)
  local r = self.fpnRow
  if not r or not GameTooltip then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(r.name)
  GameTooltip:AddLine("Slot: " .. r.slot, 1, 1, 1)
  local note = ns.BIS_SlotNote(r.slot)
  if note then GameTooltip:AddLine(note, 0.8, 0.8, 0.8, true) end
  GameTooltip:AddLine("Source: " .. ns.BIS_SourceLine(r), 0.8, 0.8, 0.8, true)
  if r.evidence and r.evidence > 0 then
    GameTooltip:AddLine("Source evidence (ForeverDB): " .. (ns.BIS_EVIDENCE[r.evidence] or "not given"), 0.8, 0.8, 0.8, true)
  end
  GameTooltip:AddLine("Listed by: " .. table.concat(r.sources, ", "), 0.6, 0.9, 0.6, true)
  if r.faction == "a" then GameTooltip:AddLine("Alliance only", 0.4, 0.6, 1) end
  if r.hordeAlt then GameTooltip:AddLine("Horde get " .. r.hordeAlt .. " instead (ForeverDB).", 1, 0.4, 0.4, true) end
  if r.faction == "h" then GameTooltip:AddLine("Horde only", 1, 0.4, 0.4) end
  if r.unconfirmed then
    GameTooltip:AddLine("Unconfirmed for Forever: " .. table.concat(r.why, "; "), 1, 0.6, 0.2, true)
  end
  addRaidNoteLines(r)
  GameTooltip:Show()
end

local function makeRow(parent)
  local b = CreateFrame("Button", nil, parent)
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  b:SetHeight(ns.BIS_ROW_H)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  fill(hl, 1, 1, 1, 0.08)
  b.slotFs = b:CreateFontString(nil, "OVERLAY")
  font(b.slotFs, "GameFontNormalSmall")
  b.slotFs:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -3)
  b.slotFs:SetWidth(ns.BIS_SLOT_COL_W - 4)
  b.slotFs:SetJustifyH("LEFT")
  b.tag = CreateFrame("Button", nil, b)
  b.tag:SetHeight(14)
  b.tag:SetWidth(82)
  b.tag:SetPoint("TOPRIGHT", b, "TOPRIGHT", -2, -2)
  b.tagFs = b.tag:CreateFontString(nil, "OVERLAY")
  font(b.tagFs, "GameFontHighlightSmall")
  b.tagFs:SetAllPoints(b.tag)
  b.tagFs:SetJustifyH("RIGHT")
  b.tag:SetScript("OnEnter", function(self) rowTagTooltip(self) end)
  b.tag:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b.nameFs = b:CreateFontString(nil, "OVERLAY")
  font(b.nameFs, "GameFontHighlight")
  b.nameFs:SetPoint("TOPLEFT", b, "TOPLEFT", ns.BIS_SLOT_COL_W, -2)
  b.nameFs:SetPoint("RIGHT", b.tag, "LEFT", -4, 0)
  b.nameFs:SetJustifyH("LEFT")
  if b.nameFs.SetWordWrap then b.nameFs:SetWordWrap(false) end
  b.srcFs = b:CreateFontString(nil, "OVERLAY")
  font(b.srcFs, "GameFontDisableSmall")
  b.srcFs:SetPoint("TOPLEFT", b, "TOPLEFT", ns.BIS_SLOT_COL_W, -16)
  b.srcFs:SetPoint("RIGHT", b, "RIGHT", -2, 0)
  b.srcFs:SetJustifyH("LEFT")
  if b.srcFs.SetWordWrap then b.srcFs:SetWordWrap(false) end
  -- 0.3.36: third line on raid rows (the raid note); empty and hidden on Non-Raid.
  b.noteFs = b:CreateFontString(nil, "OVERLAY")
  font(b.noteFs, "GameFontHighlightSmall")
  b.noteFs:SetPoint("TOPLEFT", b, "TOPLEFT", ns.BIS_SLOT_COL_W, -30)
  b.noteFs:SetPoint("RIGHT", b, "RIGHT", -2, 0)
  b.noteFs:SetJustifyH("LEFT")
  if b.noteFs.SetWordWrap then b.noteFs:SetWordWrap(false) end
  b.noteFs:Hide()
  b:SetScript("OnEnter", function(self)
    local r = self.fpnRow
    if not r or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local cached = clientItem(r.id) ~= nil
    if cached then
      local ok = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, r.id)
      if not ok and GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. r.id) end
    else
      -- Not cached yet: show the name from the lists (never a bare number) and
      -- ask the client for the item; the row repaints when it arrives.
      requestItem(r.id)
      GameTooltip:SetText(r.name, 1, 1, 1)
      GameTooltip:AddLine(r.slot, 1, 1, 1)
    end
    GameTooltip:AddLine(ns.BIS_SourceLine(r), 0.8, 0.8, 0.8, true)
    addRaidNoteLines(r)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:SetScript("OnClick", function(self, button)
    local r = self.fpnRow
    if button == "RightButton" then
      if r and r.id and ns.ItemShare_OnRowClick then
        ns.ItemShare_OnRowClick(self, button, r.id)
      end
      return
    end
    if not r or not (IsShiftKeyDown and IsShiftKeyDown()) then return end
    local link = itemLink(r.id)
    if link then
      insertLink(link)
    else
      -- Insert it as soon as the client has the item (GET_ITEM_INFO_RECEIVED).
      B.pendingLink = r.id
      requestItem(r.id)
    end
  end)
  return b
end

local paintCheck -- forward (0.3.36 item check)

local function paintRows()
  if not B.win then return end
  if B.check then
    for i = 1, #B.rows do B.rows[i]:Hide() end
    if B.slider then B.slider:Hide() end
    if B.empty then B.empty:Hide() end
    paintCheck()
    return
  end
  if B.checkBox then B.checkBox:Hide() end
  local n = B.visibleRows or 0
  local maxOff = math.max(0, #rowsData - n)
  if offset > maxOff then offset = maxOff end
  if B.slider then
    B.slider:SetMinMaxValues(0, maxOff)
    -- Nothing to scroll: hide the bar (the gutter stays reserved, lesson 32).
    if maxOff == 0 then B.slider:Hide() else B.slider:Show() end
    if math.floor((B.slider:GetValue() or 0) + 0.5) ~= offset then B.slider:SetValue(offset) end
  end
  local prevSlot
  if offset > 0 and rowsData[offset] then prevSlot = rowsData[offset].slot end
  for i = 1, #B.rows do
    local b = B.rows[i]
    local r = (i <= n) and rowsData[offset + i] or nil
    b.fpnRow = r
    b.tag.fpnRow = r
    if r then
      b.slotFs:SetText(r.slot ~= prevSlot and r.slot or "")
      prevSlot = r.slot
      local cname, _, cq = clientItem(r.id)
      local shownName = cname or r.name
      b.nameFs:SetText("|cff" .. qualityHex(cq or r.quality) .. shownName .. "|r")
      b.fpnName = shownName
      if r.unconfirmed then
        b.tagFs:SetText("|cffff9933unconfirmed|r")
      else
        b.tagFs:SetText("|cff66dd66" .. r.nsrc .. (tonumber(r.nsrc) == 1 and " source|r" or " sources|r"))
      end
      b.srcFs:SetText(ns.BIS_SourceLine(r))
      if r.raidNote then
        local text, parts = ns.BIS_RaidNoteColored(r.raidNote)
        local c = parts[1] and parts[1].color or { 0.8, 0.8, 0.8 }
        b.noteFs:SetText(text)
        b.noteFs:SetTextColor(c[1], c[2], c[3])
        b.noteFs:Show()
      else
        b.noteFs:SetText("")
        b.noteFs:Hide()
      end
      b:Show()
    else
      b:Hide()
    end
  end
  if B.empty then
    if #rowsData == 0 then B.empty:Show() else B.empty:Hide() end
  end
end

-- GET_ITEM_INFO_RECEIVED: repaint names/colors and finish a pending Shift-click.
local function onItemInfo(itemID, success)
  if not B.win or not B.win:IsShown() then return end
  itemID = tonumber(itemID)
  if not itemID then return end
  if B.pendingLink == itemID then
    B.pendingLink = nil
    if success ~= false then
      local link = itemLink(itemID)
      if link then insertLink(link) end
    end
  end
  if B.check and B.check.id == itemID then paintRows(); return end
  for i = 1, #B.rows do
    local r = B.rows[i].fpnRow
    if r and r.id == itemID then paintRows(); return end
  end
end
ns.BIS_OnItemInfo = onItemInfo

-- ---------------------------------------------------------------- item check (0.3.36)
ns.BIS_CHECK_LINE_H = 14
ns.BIS_CHECK_TOP = 28

local function lineMarkup(l)
  local t = {}
  for i = 1, #l.parts do
    local p = l.parts[i]
    local hx
    if p.kind == "item" then hx = qualityHex(p.quality) else hx = ns.BIS_ColorHex(p.color or ns.BIS_CHECK_NEUTRAL) end
    t[#t + 1] = "|cff" .. hx .. p.text .. "|r"
  end
  return table.concat(t, "|cff999999 · |r")
end
ns.BIS_CheckLineMarkup = lineMarkup

local function checkName()
  local c = B.check
  local cname, _, cq = clientItem(c.id)
  local name = cname or c.name
  local q = cq or c.quality
  if not name then
    local DBt = ns.BIS_DB()
    local it = DBt and DBt.items and DBt.items[c.id]
    name = it and ns.BIS_CleanName(it[1]) or "This item"
    q = q or (it and tonumber(it[2]))
  end
  return name, q
end

paintCheck = function()
  local cb = B.checkBox
  local c = B.check
  if not cb or not c then return end
  local name, q = checkName()
  local slotTxt
  local res = c.res
  if res and res.state == "ok" then
    local t = {}
    for i = 1, #res.slots do t[#t + 1] = res.slots[i].slot end
    slotTxt = table.concat(t, " or ")
  elseif res and res.state == "noslot" then
    slotTxt = res.unlisted
  else
    slotTxt = "no slot"
  end
  B.checkHead = name .. " · " .. slotTxt
  cb.head:SetText("|cff" .. qualityHex((q and q >= 0) and q or 1) .. name .. "|r|cff999999 · " .. slotTxt .. "|r")
  local lines = c.lines or {}
  local h = tonumber((cb:GetHeight())) or 0
  local fit = math.max(1, math.floor((h - ns.BIS_CHECK_TOP - 4) / ns.BIS_CHECK_LINE_H))
  B.checkFit = fit
  local maxOff = math.max(0, #lines - fit)
  if checkOffset > maxOff then checkOffset = maxOff end
  local more = #lines - checkOffset - fit
  local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
  for i = 1, math.max(fit, #cb.lines) do
    local fs = cb.lines[i]
    if i <= fit and not fs then
      fs = cb:CreateFontString(nil, "OVERLAY")
      font(fs, "GameFontHighlightSmall")
      fs:SetJustifyH("LEFT")
      if fs.SetWordWrap then fs:SetWordWrap(false) end
      cb.lines[i] = fs
    end
    if fs then
      local l = (i <= fit) and lines[checkOffset + i] or nil
      if i == fit and more > 0 then
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", cb, "TOPLEFT", 6, -(ns.BIS_CHECK_TOP + (i - 1) * ns.BIS_CHECK_LINE_H))
        fs:SetPoint("RIGHT", cb, "RIGHT", -(gutter + 2), 0)
        fs:SetHeight(ns.BIS_CHECK_LINE_H)
        fs:SetText("|cff999999" .. (more + 1) .. " more lines: scroll or hover to read all|r")
        fs:Show()
      elseif l then
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", cb, "TOPLEFT", l.indent and 18 or 6, -(ns.BIS_CHECK_TOP + (i - 1) * ns.BIS_CHECK_LINE_H))
        fs:SetPoint("RIGHT", cb, "RIGHT", -(gutter + 2), 0)
        fs:SetHeight(ns.BIS_CHECK_LINE_H)
        fs:SetText(lineMarkup(l))
        fs:Show()
      else
        fs:SetText("")
        fs:Hide()
      end
    end
  end
  cb:Show()
end

local function itemInstant(id)
  local ci = C_Item
  local fn = (type(ci) == "table" and ci.GetItemInfoInstant) or GetItemInfoInstant
  if type(fn) ~= "function" then return nil end
  local ok, _, _, _, loc = pcall(fn, id)
  if not ok or isSecret(loc) or type(loc) ~= "string" then return nil end
  return loc
end

local function keyboardBusy()
  if GetCurrentKeyBoardFocus then
    local ok, f = pcall(GetCurrentKeyBoardFocus)
    if ok and f ~= nil then return true end
  end
  return false
end

local function chatOpen()
  local fn = (ChatFrameUtil and ChatFrameUtil.GetActiveWindow) or ChatEdit_GetActiveWindow
  if type(fn) == "function" then
    local ok, w = pcall(fn)
    if ok and w ~= nil then return true end
  end
  return false
end

-- Called from Core's shift-click post-hooks (ChatFrameUtil.InsertLink,
-- HandleModifiedItemClick): does the BiS window want this link?
function ns.BIS_WantsLink(link)
  if isSecret(link) then return false end
  return ns.BIS_ShouldTakeLink(ns.BIS_IsShown(), keyboardBusy(), chatOpen(), B.ownInsert, link)
end

-- Take an item into the item check panel (window must be open).
function ns.BIS_TakeLink(link)
  if not ns.BIS_IsShown() then return false end
  local id = ns.BIS_ItemIdFromLink(link)
  if not id then return false end
  local name = type(link) == "string" and link:match("|h%[(.-)%]|h") or nil
  local q
  local col = type(link) == "string" and link:match("^|c%x%x(%x%x%x%x%x%x)") or nil
  if col then
    for k, hx in pairs(ns.BIS_QUALITY_HEX) do if hx == col:lower() then q = k end end
  end
  B.check = { id = id, link = link, name = (name and name ~= "") and name or nil, quality = q, equipLoc = itemInstant(id) }
  checkOffset = 0
  if not clientItem(id) then requestItem(id) end
  refresh()
  return true
end

function ns.BIS_CheckedItem()
  return B.check and B.check.id or nil
end

refresh = function()
  if not B.win then return end
  local specs = ns.BIS_Specs(sel.cls)
  local specLabel = "No spec list"
  for i = 1, #specs do if specs[i].key == sel.spec then specLabel = specs[i].label end end
  B.pickClass.fpnLabel:SetText("Class: " .. ns.BIS_ClassLabel(sel.cls))
  B.pickSpec.fpnLabel:SetText("Spec: " .. specLabel)
  local mcls, mkey, how = ns.BIS_MySpec()
  local own = (sel.cls == mcls)
  local isMine = own and how == "saved" and sel.spec == mkey
  B.chipSave.fpnLabel:SetText(isMine and "My spec (saved)" or "Save as my spec")
  paintChip(B.chipSave, isMine)
  if B.chipSave.SetAlpha then B.chipSave:SetAlpha(own and 1 or 0.5) end
  B.pickLevel.fpnLabel:SetText("< " .. ns.BIS_BracketLabel(sel.level) .. " >")
  B.chipFaction.fpnLabel:SetText("Faction: " .. (sel.faction or "Both"))
  paintChip(B.chipNonRaid, sel.split == "nonraid")
  paintChip(B.chipRaid, sel.split == "raid")
  local key = tostring(sel.cls) .. ":" .. tostring(sel.spec)
  rowsData = ns.BIS_Rows(key, sel.level, sel.split, sel.faction)
  local unc = 0
  for i = 1, #rowsData do if rowsData[i].unconfirmed then unc = unc + 1 end end
  local mineNote = ""
  if own and sel.spec == mkey and how == "talents" then
    mineNote = "Spec from your talents; click Save as my spec to keep it. "
  elseif own and how == "guess" then
    mineNote = "No spec saved for this character: pick yours and click Save as my spec. "
  elseif not own and mcls then
    mineNote = "Viewing another class; your saved spec is unchanged. "
  end
  B.mineNote = mineNote
  B.infoText = mineNote .. ns.BIS_CoverageText(key, sel.level, sel.split)
    .. " " .. #rowsData .. (#rowsData == 1 and " item, " or " items, ") .. unc .. " unconfirmed."
  if B.check then
    B.check.res = ns.BIS_ItemCheck(key, sel.level, sel.faction, B.check.id, B.check.equipLoc)
    B.check.lines = ns.BIS_ItemCheckLines(B.check.res)
    B.infoText = "Item check for " .. specLabel .. " " .. ns.BIS_ClassLabel(sel.cls) .. ", "
      .. ns.BIS_BracketLabel(sel.level) .. ", " .. (sel.faction or "both factions")
      .. ". Change class, spec, level or faction above; Clear goes back to the list."
  end
  B.info:SetText(B.infoText)
  if B.empty then B.empty:SetText(ns.BIS_EmptyText(key, sel.level, sel.split)) end
  if B.win and B.win:IsShown() and B.applyLayout then B.applyLayout() end
  saveSel()
  paintRows()
end

-- ---------------------------------------------------------------- layout
local function at(frame, r)
  frame:ClearAllPoints()
  frame:SetPoint("TOPLEFT", B.win, "TOPLEFT", r.x, -r.y)
  frame:SetWidth(r.w)
  frame:SetHeight(r.h)
end

local inLayout = false
local function applyLayout()
  local win = B.win
  if not win or inLayout then return end
  -- Keep the size inside min..screen max even when something sets it directly
  -- (a saved size from a bigger screen, another addon, a UI scale change).
  local maxW, maxH = ns.BIS_ScreenMax()
  local cw, ch = tonumber(win:GetWidth()) or ns.BIS_WIN_DEFAULT_W, tonumber(win:GetHeight()) or ns.BIS_WIN_DEFAULT_H
  local fw = math.max(ns.BIS_WIN_MIN_W, math.min(maxW, cw))
  local fh = math.max(ns.BIS_WIN_MIN_H, math.min(maxH, ch))
  if fw ~= cw or fh ~= ch then
    inLayout = true
    win:SetWidth(fw)
    win:SetHeight(fh)
    inLayout = false
  end
  -- Measure the info text at the real width so it never clips (lesson 49).
  local lines = 2
  if B.info and B.info.GetStringHeight then
    B.info:SetWidth(math.max(1, (win:GetWidth() or ns.BIS_WIN_DEFAULT_W) - 20))
    local sh = tonumber((B.info:GetStringHeight())) or 0
    lines = math.max(1, math.ceil((sh - 1) / ns.BIS_INFO_LINE_H))
  end
  -- Flow the color key at the real width (Raid tab only); it wraps, never clips.
  local keyLines, flow = 0, nil
  local kb = B.keyBox
  if kb and (sel.split == "raid" or B.check) then
    local widths = {}
    for i = 1, #kb.items do widths[i] = tonumber((kb.items[i].text:GetStringWidth())) or 0 end
    flow, keyLines = ns.BIS_KeyFlow(tonumber((kb.prefix:GetStringWidth())) or 0, widths,
      math.max(1, (win:GetWidth() or ns.BIS_WIN_DEFAULT_W) - 20))
  end
  local plan = ns.Layout_BISPlan(win:GetWidth(), win:GetHeight(), lines, sel.split, keyLines, B.check ~= nil)
  local by = plan.by
  B.infoClipped = lines > ns.BIS_INFO_MAX_LINES
  at(B.pickClass, by.pickClass)
  at(B.pickSpec, by.pickSpec)
  at(B.pickLevel, by.pickLevel)
  at(B.chipNonRaid, by.chipNonRaid)
  at(B.chipRaid, by.chipRaid)
  at(B.chipFaction, by.chipFaction)
  at(B.chipMe, by.chipMe)
  at(B.chipSave, by.chipSave)
  B.lastPlan = plan
  at(B.infoBox, by.info)
  B.info:SetHeight(by.info.h)
  at(B.list, by.list)
  at(B.footer, by.footer)
  if kb then
    if by.key and flow then
      at(kb, by.key)
      local lh = ns.BIS_KEY_LINE_H
      local f0 = flow[0]
      kb.prefix:ClearAllPoints()
      kb.prefix:SetPoint("TOPLEFT", kb, "TOPLEFT", f0.x, -((f0.line - 1) * lh + 1))
      kb.prefix:SetWidth(f0.w + 2)
      kb.prefix:SetHeight(lh - 2)
      for i = 1, #kb.items do
        local it, f = kb.items[i], flow[i]
        local top = -((f.line - 1) * lh)
        it.swatch:ClearAllPoints()
        it.swatch:SetPoint("TOPLEFT", kb, "TOPLEFT", f.x, top - 2)
        it.text:ClearAllPoints()
        it.text:SetPoint("TOPLEFT", kb, "TOPLEFT", f.x + ns.BIS_KEY_SWATCH + 4, top - 1)
        it.text:SetWidth(f.w - ns.BIS_KEY_SWATCH - 4 + 2)
        it.text:SetHeight(lh - 2)
      end
      kb:Show()
    else
      kb:Hide()
    end
  end
  B.visibleRows = plan.rows
  B.checkPlan = by.list
  if B.checkBox then at(B.checkBox, by.list) end
  local contentW = by["scroll:list:content"].w
  for i = 1, plan.rows do
    if not B.rows[i] then B.rows[i] = makeRow(B.list) end
    local b = B.rows[i]
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", B.list, "TOPLEFT", 0, -((i - 1) * plan.rowH))
    b:SetWidth(contentW)
    b:SetHeight(plan.rowH)
  end
  for i = plan.rows + 1, #B.rows do B.rows[i]:Hide() end
  paintRows()
end
B.applyLayout = applyLayout

local function build()
  if B.win then return B.win end
  local win = CreateFrame("Frame", FRAME_NAME, UIParent)
  local s = getDB()
  local maxW, maxH = ns.BIS_ScreenMax()
  local w = tonumber(s and s.w) or ns.BIS_WIN_DEFAULT_W
  local h = tonumber(s and s.h) or ns.BIS_WIN_DEFAULT_H
  w = math.max(ns.BIS_WIN_MIN_W, math.min(maxW, w))
  h = math.max(ns.BIS_WIN_MIN_H, math.min(maxH, h))
  win:SetWidth(w)
  win:SetHeight(h)
  -- Slightly right of center, but never past a screen edge (lesson 49).
  local sw = UIParent and tonumber((UIParent:GetWidth())) or 0
  local sh = UIParent and tonumber((UIParent:GetHeight())) or 0
  local ox = (sw > 0) and math.max(0, math.min(60, math.floor((sw - w) / 2))) or 60
  local oy = (sh > 0) and math.max(0, math.min(20, math.floor((sh - h) / 2))) or 20
  win:SetPoint("CENTER", UIParent, "CENTER", ox, oy)
  win:SetFrameStrata("DIALOG")
  if win.SetToplevel then win:SetToplevel(true) end
  if win.SetClampedToScreen then win:SetClampedToScreen(true) end
  win:SetMovable(true)
  if win.SetResizable then win:SetResizable(true) end
  if win.SetMinResize then pcall(win.SetMinResize, win, ns.BIS_WIN_MIN_W, ns.BIS_WIN_MIN_H) end
  if win.SetMaxResize then pcall(win.SetMaxResize, win, maxW, maxH) end
  if win.SetResizeBounds then
    pcall(win.SetResizeBounds, win, ns.BIS_WIN_MIN_W, ns.BIS_WIN_MIN_H, maxW, maxH)
  end
  win:EnableMouse(true)
  win:Hide()
  B.win = win
  B.rows = {}

  local bg = win:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(win)
  fill(bg, 0.04, 0.04, 0.06, 0.96)
  local bar = win:CreateTexture(nil, "BORDER")
  bar:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
  bar:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
  bar:SetHeight(24)
  fill(bar, 0.15, 0.15, 0.2, 1)

  -- Move from the title bar only (lesson 31).
  local titleBar = CreateFrame("Frame", nil, win)
  titleBar:SetPoint("TOPLEFT", win, "TOPLEFT", 0, 0)
  titleBar:SetPoint("TOPRIGHT", win, "TOPRIGHT", -24, 0)
  titleBar:SetHeight(24)
  titleBar:EnableMouse(true)
  titleBar:RegisterForDrag("LeftButton")
  titleBar:SetScript("OnDragStart", function() win:StartMoving() end)
  titleBar:SetScript("OnDragStop", function() win:StopMovingOrSizing() end)
  local title = win:CreateFontString(nil, "OVERLAY")
  font(title, "GameFontNormal")
  title:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -6)
  title:SetText("Notes - Best in Slot")

  local okClose, close = pcall(CreateFrame, "Button", nil, win, "UIPanelCloseButton")
  if not okClose or not close then
    close = CreateFrame("Button", nil, win)
    close:SetWidth(24)
    close:SetHeight(24)
    local cfs = close:CreateFontString(nil, "OVERLAY")
    font(cfs, "GameFontNormal")
    cfs:SetPoint("CENTER")
    cfs:SetText("X")
  end
  close:SetPoint("TOPRIGHT", win, "TOPRIGHT", 0, 0)
  close:SetScript("OnClick", function() win:Hide() end)
  if close.SetFrameLevel and titleBar.GetFrameLevel then
    pcall(close.SetFrameLevel, close, (titleBar:GetFrameLevel() or 1) + 5)
  end

  B.pickClass = chip(win, "Class", function(self, btn)
    if btn == "RightButton" then closeDrop(); pickClass(-1) else openDrop("class", self) end
  end, "Click to choose a class from the list, right-click for the previous one. Looking at another class never changes your saved spec.")
  B.pickSpec = chip(win, "Spec", function(self, btn)
    if btn == "RightButton" then closeDrop(); pickSpec(-1) else openDrop("spec", self) end
  end, "Click to choose a spec from the list, right-click for the previous one. Only Save as my spec changes the spec saved for this character.")
  B.pickLevel = chip(win, "<  >", function(_, btn) pickLevel(dirOf(btn)) end,
    "Click for the next level range, right-click for the previous one. Each range shows the best gear you can get at its first level.")
  B.chipNonRaid = chip(win, "Non-Raid", function() B.check = nil; sel.split = "nonraid"; offset = 0; refresh() end,
    "Dungeons, quests, crafting, reputation, vendors and world drops.")
  B.chipRaid = chip(win, "Raid", function() B.check = nil; sel.split = "raid"; offset = 0; refresh() end,
    "Raid drops and quests that need a raid drop.")
  B.chipFaction = chip(win, "Faction", function(_, btn)
    sel.faction = cycle({ "Alliance", "Horde", "Both" }, sel.faction or "Both", dirOf(btn))
    if sel.faction == "Both" then sel.faction = nil end
    offset = 0
    refresh()
  end, "Hide items the other faction can't get.")
  B.chipSave = chip(win, "Save as my spec", function() saveMine() end, function()
    local mcls, mkey, how, detail = ns.BIS_MySpec()
    local lab = mkey and ns.BIS_SpecLabelForKey(tostring(mcls) .. ":" .. mkey) or "none"
    local t = "Saves the spec shown as this character's own (per character). The BiS window, item tooltips and the Quests reward filter open on it. "
      .. "Now: " .. lab .. " (" .. ns.BIS_MySpecHowText(how) .. (detail and how == "talents" and ", " .. detail or "") .. ")."
    if sel.cls ~= mcls then t = t .. " Only works on your own class." end
    return t
  end)
  B.chipMe = chip(win, "My char", function()
    closeDrop()
    resetToPlayer()
    offset = 0
    refresh()
  end, "Back to your class, your saved spec, level and faction.")

  -- Info line sits in a frame so its full text can be read in a tooltip.
  local infoBox = CreateFrame("Frame", nil, win)
  infoBox:EnableMouse(true)
  infoBox:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("About this list")
    GameTooltip:AddLine(B.infoText or "", 0.9, 0.9, 0.9, true)
    if sel.split == "raid" or B.check then addKeyLines() end
    GameTooltip:Show()
  end)
  infoBox:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  B.infoBox = infoBox
  local info = infoBox:CreateFontString(nil, "OVERLAY")
  font(info, "GameFontHighlightSmall")
  info:SetPoint("TOPLEFT", infoBox, "TOPLEFT", 0, 0)
  info:SetJustifyH("LEFT")
  info:SetJustifyV("TOP")
  if info.SetWordWrap then info:SetWordWrap(true) end
  B.info = info

  -- 0.3.36: color key for the raid notes (Raid tab only), always on screen.
  local keyBox = CreateFrame("Frame", nil, win)
  keyBox:EnableMouse(true)
  keyBox:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Color key")
    addKeyLines()
    GameTooltip:Show()
  end)
  keyBox:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  local kp = keyBox:CreateFontString(nil, "OVERLAY")
  font(kp, "GameFontHighlightSmall")
  kp:SetJustifyH("LEFT")
  if kp.SetWordWrap then kp:SetWordWrap(false) end
  kp:SetText("Key:")
  keyBox.prefix = kp
  keyBox.items = {}
  for i = 1, #ns.BIS_KEY do
    local k = ns.BIS_KEY[i]
    local c = ns.BIS_NOTE_COLORS[k.kind]
    local swatch = keyBox:CreateTexture(nil, "ARTWORK")
    swatch:SetWidth(ns.BIS_KEY_SWATCH)
    swatch:SetHeight(ns.BIS_KEY_SWATCH)
    fill(swatch, c[1], c[2], c[3], 1)
    local fs = keyBox:CreateFontString(nil, "OVERLAY")
    font(fs, "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    fs:SetText(k.label)
    fs:SetTextColor(c[1], c[2], c[3])
    keyBox.items[i] = { kind = k.kind, color = c, swatch = swatch, text = fs }
  end
  keyBox:Hide()
  B.keyBox = keyBox

  local list = CreateFrame("Frame", nil, win)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    local maxOff = math.max(0, #rowsData - (B.visibleRows or 0))
    offset = math.max(0, math.min(maxOff, offset - delta * 3))
    paintRows()
  end)
  B.list = list
  local lbg = list:CreateTexture(nil, "BACKGROUND")
  lbg:SetAllPoints(list)
  fill(lbg, 0.07, 0.07, 0.09, 0.8)

  local slider = CreateFrame("Slider", "ForeverPriceNotesBISSlider", list, "UIPanelScrollBarTemplate")
  slider:SetWidth(ns.LAYOUT_SCROLL_TRACK_W or 16)
  local g = ns.LAYOUT_SCROLL_GUTTER or 22
  local tw = ns.LAYOUT_SCROLL_TRACK_W or 16
  local bh = ns.LAYOUT_SCROLL_BTN_H or 16
  local inset = -math.floor(((g - tw) / 2) + 0.5)
  slider:SetPoint("TOPRIGHT", list, "TOPRIGHT", inset, -bh)
  slider:SetPoint("BOTTOMRIGHT", list, "BOTTOMRIGHT", inset, bh)
  -- 0.19.8: replace UIPanelScrollBarTemplate OnValueChanged before SetMinMaxValues.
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
  B.slider = slider

  local empty = list:CreateFontString(nil, "OVERLAY")
  font(empty, "GameFontDisable")
  empty:SetPoint("TOPLEFT", list, "TOPLEFT", 8, -8)
  empty:SetPoint("RIGHT", list, "RIGHT", -(g + 4), 0)
  empty:SetJustifyH("LEFT")
  empty:SetText("No items from these sources for this pick.")
  empty:Hide()
  B.empty = empty

  -- 0.3.36: item check panel (Tim Nov 29: shift-click an item to check it for
  -- any class, spec, level and faction). It takes the list's place; every
  -- line is one line with "..." when cut, and hovering shows all of it.
  local cb = CreateFrame("Frame", nil, win)
  cb:EnableMouse(true)
  cb:EnableMouseWheel(true)
  local cbg = cb:CreateTexture(nil, "BACKGROUND")
  cbg:SetAllPoints(cb)
  fill(cbg, 0.07, 0.07, 0.09, 0.8)
  cb:SetScript("OnMouseWheel", function(_, delta)
    local n = B.check and B.check.lines and #B.check.lines or 0
    local maxOff = math.max(0, n - (B.checkFit or 0))
    checkOffset = math.max(0, math.min(maxOff, checkOffset - delta * 2))
    paintCheck()
  end)
  cb:SetScript("OnEnter", function(self)
    if not GameTooltip or not B.check then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(B.checkHead or "Item check")
    for i = 1, #(B.check.lines or {}) do
      local l = B.check.lines[i]
      local c = (l.parts[1] and l.parts[1].color) or { 0.9, 0.9, 0.9 }
      GameTooltip:AddLine((l.indent and "  " or "") .. l.text, c[1], c[2], c[3], true)
    end
    addKeyLines()
    GameTooltip:Show()
  end)
  cb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  local head = cb:CreateFontString(nil, "OVERLAY")
  font(head, "GameFontHighlight")
  head:SetJustifyH("LEFT")
  if head.SetWordWrap then head:SetWordWrap(false) end
  cb.head = head
  local clear = chip(cb, "Clear", function()
    B.check = nil
    checkOffset = 0
    refresh()
  end, "Drop this item and go back to the list.")
  clear:SetWidth(56)
  clear:SetPoint("TOPRIGHT", cb, "TOPRIGHT", -(ns.LAYOUT_SCROLL_GUTTER or 22) - 2, -3)
  cb.clear = clear
  head:SetPoint("TOPLEFT", cb, "TOPLEFT", 6, -6)
  head:SetPoint("RIGHT", clear, "LEFT", -6, 0)
  cb.lines = {}
  cb:Hide()
  B.checkBox = cb

  local footer = CreateFrame("Button", nil, win)
  local ffs = footer:CreateFontString(nil, "OVERLAY")
  font(ffs, "GameFontDisableSmall")
  ffs:SetAllPoints(footer)
  ffs:SetJustifyH("LEFT")
  if ffs.SetWordWrap then ffs:SetWordWrap(false) end
  local db = ns.BIS_DB()
  ffs:SetText("Sources: Wowhead, Zockify, Timesaver, ForeverDB (" .. ns.BIS_DateLabel(db and db.generated)
    .. "). Hover for details.")
  footer:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText("Where these lists come from")
    GameTooltip:AddLine("Read " .. ns.BIS_DateLabel(db and db.generated) .. " from public WoW Forever pages.", 0.8, 0.8, 0.8, true)
    for i = 1, #ns.BIS_SOURCES do
      GameTooltip:AddLine(ns.BIS_SOURCES[i].long, 0.8, 0.8, 0.8, true)
    end
    GameTooltip:AddLine("All lists are from before launch or the first raids; Wowhead calls its own lists speculative.", 1, 0.6, 0.2, true)
    GameTooltip:AddLine("Unconfirmed = only one source lists it, or its source is Classic data or not known yet.", 1, 0.6, 0.2, true)
    GameTooltip:AddLine("Raid rows say when a piece ranks higher in these lists, or a non-raid piece has better stats (MythicSim weights and Wowhead's stat order; item stats from Wowhead Forever and ForeverDB).", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine("Hover a row for the item, hover its tag for sources. Shift-click a row to link it in chat.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine("Item check: while this window is open, Shift-click an item (bags, character page, or a link in chat, with no chat box open) to check it for the class, spec, level and faction picked here. Clear goes back to the list.", 0.8, 0.8, 0.8, true)
    GameTooltip:AddLine("Item tooltips show a short BiS line for your own class, spec and level (/pnotes bistip off hides it).", 0.8, 0.8, 0.8, true)
    GameTooltip:Show()
  end)
  footer:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  B.footer = footer

  local grip = CreateFrame("Button", nil, win)
  grip:SetWidth(18)
  grip:SetHeight(18)
  grip:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -4, 4)
  local gt = grip:CreateTexture(nil, "OVERLAY")
  gt:SetAllPoints(grip)
  fill(gt, 0.5, 0.5, 0.6, 0.6)
  grip:SetScript("OnMouseDown", function() win:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function()
    win:StopMovingOrSizing()
    local st = getDB()
    if st then st.w, st.h = win:GetWidth(), win:GetHeight() end
  end)

  win:SetScript("OnSizeChanged", function() closeDrop(); applyLayout() end)
  win:SetScript("OnShow", function()
    if win.RegisterEvent then pcall(win.RegisterEvent, win, "GET_ITEM_INFO_RECEIVED") end
  end)
  win:SetScript("OnHide", function()
    closeDrop()
    if win.UnregisterEvent then pcall(win.UnregisterEvent, win, "GET_ITEM_INFO_RECEIVED") end
    B.pendingLink = nil
    if GameTooltip and GameTooltip:IsOwned(win) then GameTooltip:Hide() end
  end)
  win:SetScript("OnEvent", function(_, event, itemID, success)
    if event == "GET_ITEM_INFO_RECEIVED" then onItemInfo(itemID, success) end
  end)
  if type(UISpecialFrames) == "table" then
    local present = false
    for i = 1, #UISpecialFrames do if UISpecialFrames[i] == FRAME_NAME then present = true end end
    if not present then UISpecialFrames[#UISpecialFrames + 1] = FRAME_NAME end
  end
  return win
end

local function bisInCombat()
  return ns.IsInCombat and ns.IsInCombat() or false
end

function ns.BIS_Show()
  -- 0.3.43 (Claude review 2.2): never LoadAddOn in combat (lesson 7).
  if not ns.BIS_IsLoaded() and bisInCombat() then
    if DEFAULT_CHAT_FRAME then
      DEFAULT_CHAT_FRAME:AddMessage("Notes: the BiS window opens after combat (its data cannot load in combat).")
    end
    return false
  end
  -- 0.3.43: source lines come from the one data store (drops with rates,
  -- quests, crafts, vendors); load it here, on the click, out of combat.
  if not bisInCombat() then
    if ns.RW and ns.RW.Load then pcall(ns.RW.Load) end
    if ns.Prof_Load then pcall(ns.Prof_Load) end
    if ns.Quest_EnsureLoaded then pcall(ns.Quest_EnsureLoaded) end
    -- 0.3.43 fold-in: mob names and NPC locations live only in SpawnDB
    if ns.QW and ns.QW.EnsureSpawns then pcall(ns.QW.EnsureSpawns) end
  end
  if not ns.BIS_Load() then
    if DEFAULT_CHAT_FRAME then
      DEFAULT_CHAT_FRAME:AddMessage("Notes: " .. tostring(ns.BIS_LoadError() or "BIS data is not available."))
    end
    return false
  end
  local win = build()
  if not sel.cls then loadSel() end
  win:Show()
  applyLayout()
  refresh()
  return true
end

function ns.BIS_Toggle()
  if B.win and B.win:IsShown() then
    B.win:Hide()
    return
  end
  ns.BIS_Show()
end

function ns.BIS_IsShown()
  return B.win ~= nil and B.win:IsShown() and true or false
end
