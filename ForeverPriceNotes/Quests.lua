-- ForeverPriceNotes 0.3.8: fixed Quests tab, grouped browse, detail pane,
-- chain, Track/Untrack in a note, and Notes map pins (the note block is
-- QuestTrack.lua). 0.20.12: Track in note is a dropdown of note tabs.
-- Never calls C_Map.SetUserWaypoint or C_SuperTrack. SetAutoFocus(false)
-- on search. Recycled row pool (ns.QUEST_ROW_CAP), no one-frame-per-quest.
local addonName, ns = ...

local Q = {}
local api = {}
local shown = false
local selectedId
local listRows = {}
local listOffset = 0
local openZones = {}
local searchClosed = {} -- 0.3.41: search groups the player collapsed
local searchZones = {} -- 0.3.44: quest groups the player opened/closed during the current search
local searchText = ""
local statusFilter = "All"
local typeChip = "All"
local showOtherFaction = false
-- 0.8.0 (Tim 11:33 brief): Faction and Professions pickers, defaulting to the character, with an override.
-- Session only, reset with everything else when the tab opens or Clear is pressed (0.3.47 rule).
local factionStep = "auto" -- "auto" | "Alliance" | "Horde" | "both" (both = showOtherFaction)
local profStep = "auto" -- "auto" | "any" | "none" | skill line id (only that profession)
-- 0.9.0 (Tim pt7301u): Rep filter. nil = Off (default); a faction id = list that faction's quests in every zone.
-- Session only, reset with everything else when the tab opens or Clear is pressed (0.3.47 rule).
local repFid = nil
-- 0.3.41 (Tim t6674u): no Horde default. Unknown until UnitFactionGroup
-- answers; it is asked again before every list and chain build and on
-- PLAYER_ENTERING_WORLD. showOtherFaction is per session (never saved).
local myFaction = nil
local myRace, myClass = nil, nil
-- 0.3.41 (Tim t6675u, t6677u): the list shows chain starters only (every
-- group and search); the whole chain is in the chain pane.
ns.QUEST_LIST_STARTERS_ONLY = true

-- 0.3.42 (Tim t6688u-t6692u): reward item search and AH-style filters.
-- Session only (never saved). Class and spec start on the character and
-- can be switched to help guildies; Shift-click either one to go back.
local rwFilter = { cat = "any", sub = nil, slot = nil, bis = false }
local rwCls, rwSpec, rwSpecWhy = nil, nil, nil
local rwWarned = false
ns.QUEST_CLASS_IDS = { WARRIOR = 1, PALADIN = 2, HUNTER = 3, ROGUE = 4, PRIEST = 5, SHAMAN = 7, MAGE = 8, WARLOCK = 9, DRUID = 11 }

local CHIP_ORDER = { "Normal", "Dungeon", "Raid", "Class", "Attune", "Profession", "Elite" }
local STATUS_ORDER = { "All", "Remaining", "In log", "Completed" }


local function say(msg)
  if api.say then api.say(msg) else print("|cff66ccffNotes|r: " .. msg) end
end

local function safe(v)
  if api.safe then return api.safe(v) end
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local function fill(tex, r, g, b, a)
  if not tex then return end
  if tex.SetColorTexture then
    tex:SetColorTexture(r, g, b, a or 1)
  else
    tex:SetTexture(r, g, b, a or 1)
  end
end

local function fontObject(fs, name)
  if not fs then return end
  if fs.SetFontObject and _G[name] then
    pcall(fs.SetFontObject, fs, _G[name])
  end
end

local function getDB()
  if api.getDB then return api.getDB() end
  return ForeverPriceNotesDB
end

local function detectFaction()
  local g
  if UnitFactionGroup then
    local ok, v = pcall(UnitFactionGroup, "player")
    if ok then g = safe(v) end
  end
  if g == "Alliance" or g == "Horde" then
    myFaction = g
  end
  -- Race and class (UnitRace / UnitClass third return = id) for race- and
  -- class-only quests.
  if UnitRace then
    local ok, _, _, rid = pcall(UnitRace, "player")
    rid = ok and tonumber(safe(rid)) or nil
    if rid and rid > 0 then myRace = rid end
  end
  if UnitClass then
    local ok, _, _, cid = pcall(UnitClass, "player")
    cid = ok and tonumber(safe(cid)) or nil
    if cid and cid > 0 then myClass = cid end
  end
  return myFaction
end

-- 0.8.0: the character's profession ranks from C_SkillInfo.GetSkillLineInfoByID (read only; nil = not learned).
local function mySkills()
  local out = {}
  local CS = C_SkillInfo
  if not (CS and CS.GetSkillLineInfoByID and ns.QG) then return out end
  for _, s in ipairs(ns.QG.SKILLS) do
    local ok, info = pcall(CS.GetSkillLineInfoByID, s.id)
    local r = ok and type(info) == "table" and tonumber(safe(info.rank)) or nil
    if r and r > 0 then out[s.id] = r end
  end
  return out
end
ns.Quests_MySkills = mySkills

-- The Professions setting for Quest_Browse ({ mode, skills, only }). skills = the shown character's ranks.
local function profOpts(skills)
  if profStep == "any" then return { mode = "any" } end
  if profStep == "none" then return { mode = "none" } end
  if type(profStep) == "number" then return { mode = "only", only = profStep } end
  -- skills == nil: not known (an alt saved by 0.7 or older, before ranks were saved), so nothing is hidden for a
  -- profession until that character logs in once with 0.8.0.
  if skills == nil then return { mode = "any" } end
  return { mode = "auto", skills = skills }
end

local function playerOpts()
  detectFaction()
  local fac = myFaction
  if factionStep == "Alliance" or factionStep == "Horde" then fac = factionStep end
  return { faction = fac, race = myRace, classId = myClass, showOther = showOtherFaction }
end

-- ---- 0.4.1 saved characters (Tim pt7089u: quest tracking for alts) ----
local function plainStr(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return type(v) == "string" and v or nil
end
local function myCharKey()
  if not (ns.QP and UnitName) then return nil end
  local okN, name = pcall(UnitName, "player")
  local realm = GetRealmName and select(2, pcall(GetRealmName)) or nil
  return ns.QP.CharKey(okN and plainStr(name) or nil, plainStr(realm))
end
ns.Quests_MyCharKey = myCharKey
local function charLabel(key)
  if type(key) ~= "string" then return "this character" end
  local me = myCharKey()
  local myRealm = me and me:match("%-(.+)$")
  local n, r = key:match("^(.-)%-(.+)$")
  if n and r == myRealm then return n end
  return key
end
-- Saves this character's completed list (account-wide SavedVariables). Only a real list is saved (lesson 9).
local function saveMyDone()
  local QP = ns.QP
  local set = ns.Quest_CompletedSet and ns.Quest_CompletedSet()
  local key, db = myCharKey(), getDB()
  if not (QP and set and key and db) then return false end
  detectFaction()
  local cls
  if UnitClass then
    local ok, c = pcall(UnitClass, "player")
    cls = ok and plainStr(c) or nil
  end
  local ok = QP.SaveChar(db, key, { faction = myFaction, race = myRace, classId = myClass, class = cls, skills = mySkills() }, set,
    time and time() or 0)
  if ok then Q.doneSaved = true end
  return ok
end
ns.Quests_SaveMyDone = saveMyDone
-- Saved characters with this one first; this one is listed even before its list is saved.
local function charList()
  local QP = ns.QP
  if not QP then return {} end
  local me = myCharKey()
  local list = QP.Chars(getDB(), me)
  if me and (not list[1] or list[1].key ~= me) then table.insert(list, 1, { key = me, rec = nil }) end
  return list
end
-- Points the quest list at the picked character (nil = this one). Returns the alt's saved record.
local function applyView()
  local me = myCharKey()
  if Q.viewChar and Q.viewChar ~= me and ns.QP then
    local set, rec = ns.QP.DoneSet(getDB(), Q.viewChar)
    if set then
      ns.Quest_SetView(set, Q.viewChar .. "@" .. tostring(rec.t) .. "#" .. tostring(#rec.ids))
      return rec
    end
  end
  Q.viewChar = nil
  if ns.Quest_SetView then ns.Quest_SetView(nil) end
  return nil
end

-- For the kit (quest_clean_open): every piece of list state, and the rows the list holds.
function ns.Quests_StateForTest()
  local n = 0
  for _, v in pairs(openZones) do if v then n = n + 1 end end
  local nc = 0
  for _, v in pairs(searchClosed) do if v then nc = nc + 1 end end
  return { search = searchText, status = statusFilter, chip = typeChip, other = showOtherFaction, selected = selectedId,
    offset = listOffset, openGroups = n, searchClosed = nc, rwCat = rwFilter.cat, rwSub = rwFilter.sub, rwSlot = rwFilter.slot,
    rwBis = rwFilter.bis, boxText = Q.search and Q.search.GetText and Q.search:GetText() or "", hintShown = Q.searchHint and Q.searchHint:IsShown() or false,
    chainAnchor = Q.chainAnchor, visibleRows = Q.visibleRows, rowsBuilt = Q.rows and #Q.rows or 0,
    factionStep = factionStep, profStep = profStep, repFid = repFid, viewChar = Q.viewChar,
    mapShownFor = Q.mapShownFor, refreshCount = Q.refreshCount or 0, rwCls = rwCls, rwSpec = rwSpec }
end
function ns.Quests_SetSearchForTest(text)
  searchText = type(text) == "string" and text or ""
  if Q.search and Q.search.SetText then Q.search:SetText(searchText) end
  if Q.searchHint then
    if searchText == "" then Q.searchHint:Show() else Q.searchHint:Hide() end
  end
  listOffset = 0
  if Q.refreshList then Q.refreshList() end
end
function ns.Quests_RowsForTest() return listRows end
-- 0.9.0 kit hooks: the Rep filter (faction, view, progress, band lines, picker frame and buttons).
function ns.Quests_RepForTest()
  return { plan = Q.lastPlan, fid = repFid, view = Q.repView, progress = Q.repProgress, lines = Q.repLines, shownLines = Q.repShown,
    bandFs = Q.repBandFs, band = Q.repBand, drop = Q.repDrop, pick = Q.repPick, prev = Q.repPrev, nxt = Q.repNext,
    off = Q.repOff, pickText = Q.repPick and Q.repPick.GetText and Q.repPick:GetText() or nil }
end
function ns.Quests_SetRepForTest(fid)
  if ns.Quests_SetRep then ns.Quests_SetRep(fid) end
end
-- 0.8.0 kit hooks: the list row buttons and the Faction / Professions pickers.
function ns.Quests_ListButtonsForTest() return Q.rows end
function ns.Quests_PickersForTest()
  return { faction = factionStep, prof = profStep, other = showOtherFaction,
    facText = Q.factionBtn and Q.factionBtn.GetText and Q.factionBtn:GetText() or nil,
    profText = Q.profBtn and Q.profBtn.GetText and Q.profBtn:GetText() or nil, facBtn = Q.factionBtn, profBtn = Q.profBtn }
end
-- 0.4.1 kit hooks: the Missing rewards view, the detail quest rows, the shown character.
function ns.Quests_MissingForTest()
  local out = {}
  for _, b in ipairs(Q.dQuestRows or {}) do if b:IsShown() and b.fpnQid then out[#out + 1] = b end end
  return Q.missingView, Q.dSegments, out, Q.dTitle and Q.dTitle:GetText(), Q.dMeta and Q.dMeta:GetText()
end
function ns.Quests_ViewCharForTest() return Q.viewChar end
function ns.Quests_SelectedForTest() return selectedId end
function ns.Quests_ListColForTest() return Q.listCol end
function ns.Quests_DetailHeadForTest() return Q.dTitle, Q.dMeta end
function ns.Quests_ScrollForTest(off) listOffset = off or 0; ns.Quests_PaintList() end
function ns.Quests_RewardPickForTest() return rwFilter, rwCls, rwSpec end
function ns.Quests_SetChipForTest(chip)
  typeChip = chip or "All"
  listOffset = 0
  Q.refreshList()
end
-- Opens one group and scrolls its header to the top of the list.
function ns.Quests_OpenGroupForTest(key)
  openZones[key] = true
  listOffset = 0
  Q.refreshList()
  local rows = ns.Quests_RowsForTest()
  for i = 1, #rows do
    if rows[i].kind == "zone" and rows[i].key == key then listOffset = i - 1 break end
  end
  ns.Quests_PaintList()
end

-- For the kit: what the list filters by right now.
function ns.Quests_PlayerForTest()
  return { faction = myFaction, race = myRace, classId = myClass, showOther = showOtherFaction }
end

-- ---- Build chrome ----

-- Rows the list pane shows right now (1..QUEST_ROW_CAP).
local function visibleCap()
  local cap = Q.visibleRows or ns.QUEST_ROW_CAP
  if cap < 1 then cap = ns.QUEST_ROW_CAP end
  if cap > ns.QUEST_ROW_CAP then cap = ns.QUEST_ROW_CAP end
  return cap
end

local function mkBtn(parent, w, h, label, hook)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(w, h)
  b:SetText(label or "")
  if hook then b:SetScript("OnClick", hook) end
  return b
end

local function mkFs(parent, obj, r, g, b)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  fontObject(fs, obj or "GameFontHighlightSmall")
  if r then fs:SetTextColor(r, g, b) end
  fs:SetJustifyH("LEFT")
  return fs
end

-- ------------------------------------------------------------------
-- 0.4.0 (Tim t7076u, "yes proceed" t7079u): quest items are real item
-- links. The detail body is a stack of text blocks (FontStrings) and
-- item rows (Buttons). Each item row:
--   hover        the game's item tooltip (SetItemByID); not cached yet:
--                the stored name + type at once, the client is asked for
--                the item, and the tooltip refreshes when it arrives
--   click        the pinned item window (ItemRefTooltip), like note links
--   Shift-click  one item link into the open chat box (ns.BIS_InsertLink)
--   Ctrl-click   the dressing room (IsModifiedClick("DRESSUP"))
--   right-click  the Share menu (ItemShare)
-- Only item numbers straight from QuestDB / RewardDB are used; anything
-- else stays plain text.
ns.QUEST_ITEM_ROW_H = 14

local function clientItem(id)
  if ns.BIS_ClientItem then return ns.BIS_ClientItem(id) end
  return nil
end
local function requestItem(id)
  if ns.BIS_RequestItem then ns.BIS_RequestItem(id); return end
  local ci = C_Item
  if type(ci) == "table" and type(ci.RequestLoadItemDataByID) == "function" then
    pcall(ci.RequestLoadItemDataByID, id)
  end
end
local function insertItemLink(link)
  if ns.BIS_InsertLink then return ns.BIS_InsertLink(link) end
  if ChatFrameUtil and ChatFrameUtil.InsertLink then return pcall(ChatFrameUtil.InsertLink, link) end
  return false
end
local function modified(what)
  if type(IsModifiedClick) ~= "function" then return false end
  local ok, v = pcall(IsModifiedClick, what)
  return ok and v == true
end
local function shiftDown()
  return (IsShiftKeyDown and IsShiftKeyDown()) and true or false
end

-- What a click does, read at click time (lesson 45). Blizzard's order
-- (HandleModifiedItemClick): chat link first, then the dressing room.
local function itemClickAction(button)
  if button == "RightButton" then return "share" end
  if shiftDown() or modified("CHATLINK") then return "chat" end
  if modified("DRESSUP") then return "dress" end
  return "ref"
end
ns.Quests_ItemClickAction = itemClickAction

local function doItemAction(act, id, link)
  if act == "chat" then
    insertItemLink(link)
  elseif act == "dress" then
    if type(DressUpItemLink) == "function" then
      pcall(DressUpItemLink, link)
    else
      say("The dressing room is not available here.")
    end
  elseif act == "ref" then
    local tip = ItemRefTooltip
    if tip and tip.SetHyperlink then
      if tip.SetOwner then pcall(tip.SetOwner, tip, UIParent, "ANCHOR_PRESERVE") end
      pcall(tip.SetHyperlink, tip, link)
      if tip.Show then tip:Show() end
    end
  end
end

-- Is the row inside the visible part of the scrolling body? (Hover or a
-- click on a row scrolled out of view is ignored.)
local function rowInView(b)
  local sc = Q.dScroll
  if not (sc and sc.GetTop and sc.GetBottom and b.GetTop and b.GetBottom) then return true end
  local st, sb, bt, bb = sc:GetTop(), sc:GetBottom(), b:GetTop(), b:GetBottom()
  if not (tonumber(st) and tonumber(sb) and tonumber(bt) and tonumber(bb)) then return true end
  local mid = (bt + bb) / 2
  return mid <= st + 0.5 and mid >= sb - 0.5
end

local function itemRowEnter(self)
  local id = self.fpnItem
  if not id or not GameTooltip then return end
  if not rowInView(self) then return end
  Q.hoverItemRow = self
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  if clientItem(id) then
    local ok = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, id)
    if not ok and GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id) end
    self.fpnLoading = nil
  else
    -- Not cached yet: the stored name (never a bare number), then ask the
    -- client; GET_ITEM_INFO_RECEIVED repaints this tooltip (lesson 51).
    requestItem(id)
    self.fpnLoading = true
    GameTooltip:SetText(self.fpnName or "Item", 1, 1, 1)
    if self.fpnType and self.fpnType ~= "" then GameTooltip:AddLine(self.fpnType, 1, 1, 1) end
    GameTooltip:AddLine("Loading the item from the game...", 0.6, 0.6, 0.6)
  end
  local cut = false
  if self.txt and self.txt.IsTruncated then
    local ok, v = pcall(self.txt.IsTruncated, self.txt)
    cut = ok and v == true
  end
  if cut and self.fpnLine then GameTooltip:AddLine(self.fpnLine, 0.8, 0.8, 0.8, true) end
  GameTooltip:AddLine("Click: pin it  ·  Shift-click: link in chat  ·  Ctrl-click: try it on  ·  Right-click: share", 0.7, 0.7, 0.7, true)
  GameTooltip:Show()
end
local function itemRowLeave(self)
  if Q.hoverItemRow == self then Q.hoverItemRow = nil end
  if GameTooltip then GameTooltip:Hide() end
end
local function itemRowClick(self, button)
  local id = self.fpnItem
  if not id then return end
  if not rowInView(self) then return end
  local act = itemClickAction(button)
  if act == "share" then
    if ns.ItemShare_OnRowClick then ns.ItemShare_OnRowClick(self, button, id) end
    return
  end
  local _, link = clientItem(id)
  if link then
    Q.pendingItem = nil
    doItemAction(act, id, link)
  else
    -- Once, when the client has the item (GET_ITEM_INFO_RECEIVED).
    Q.pendingItem = { id = id, act = act }
    requestItem(id)
  end
end

-- GET_ITEM_INFO_RECEIVED, registered only while the Quests tab is shown.
function ns.Quests_OnItemInfo(id)
  id = tonumber(id)
  if not id then return end
  local p = Q.pendingItem
  if p and p.id == id then
    local _, link = clientItem(id)
    if link then
      Q.pendingItem = nil
      doItemAction(p.act, id, link)
    end
  end
  local h = Q.hoverItemRow
  if h and h.fpnItem == id and h.fpnLoading and h:IsVisible() and (not h.IsMouseOver or h:IsMouseOver())
     and GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(h)) then
    itemRowEnter(h)
  end
  local hr = Q.hoverHitRow
  if hr and hr.fpnHitItem == id and hr:IsVisible() and (not hr.IsMouseOver or hr:IsMouseOver())
     and GameTooltip and (not GameTooltip.IsOwned or GameTooltip:IsOwned(hr)) then
    local f = hr:GetScript("OnEnter")
    if f then f(hr) end
  end
end

local function setItemEvents(on)
  local f = Q.itemEv
  if not f then return end
  if on then
    f:RegisterEvent("GET_ITEM_INFO_RECEIVED")
  else
    f:UnregisterEvent("GET_ITEM_INFO_RECEIVED")
    Q.pendingItem, Q.hoverItemRow, Q.hoverHitRow = nil, nil, nil
  end
end

-- 0.4.0: search-hit hovers (reward, boss drop, quest item) show the game's
-- item tooltip. Returns true when the real tooltip was set; otherwise the
-- caller keeps its own name line and the client is asked for the item.
local function hitItemTooltip(row, id)
  id = tonumber(id)
  if not id or id <= 0 then return false end
  row.fpnHitItem = id
  Q.hoverHitRow = row
  if clientItem(id) then
    local ok = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, id)
    if not ok and GameTooltip.SetHyperlink then ok = pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id) end
    return ok and true or false
  end
  requestItem(id)
  return false
end

local function detailChunk(i)
  Q.dChunks = Q.dChunks or { Q.dText }
  local fs = Q.dChunks[i]
  if not fs then
    fs = Q.dChild:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontHighlightSmall")
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, true) end
    if fs.SetNonSpaceWrap then pcall(fs.SetNonSpaceWrap, fs, true) end
    Q.dChunks[i] = fs
  end
  return fs
end

local function detailItemRow(i)
  Q.dItemRows = Q.dItemRows or {}
  local b = Q.dItemRows[i]
  if not b then
    b = CreateFrame("Button", nil, Q.dChild)
    b:SetHeight(ns.QUEST_ITEM_ROW_H)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    hl:SetColorTexture(1, 1, 1, 0.10)
    b.txt = b:CreateFontString(nil, "OVERLAY")
    fontObject(b.txt, "GameFontHighlightSmall")
    b.txt:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.txt:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.txt:SetJustifyH("LEFT")
    if b.txt.SetWordWrap then pcall(b.txt.SetWordWrap, b.txt, false) end
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnEnter", itemRowEnter)
    b:SetScript("OnLeave", itemRowLeave)
    b:SetScript("OnClick", itemRowClick)
    Q.dItemRows[i] = b
  end
  return b
end

-- 0.4.1: a quest line in the Missing rewards view; click opens the quest.
local function detailQuestRow(i)
  Q.dQuestRows = Q.dQuestRows or {}
  local b = Q.dQuestRows[i]
  if not b then
    b = CreateFrame("Button", nil, Q.dChild)
    b:SetHeight(ns.QUEST_ITEM_ROW_H)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    hl:SetColorTexture(1, 1, 1, 0.10)
    b.txt = b:CreateFontString(nil, "OVERLAY")
    fontObject(b.txt, "GameFontNormalSmall")
    b.txt:SetPoint("LEFT", b, "LEFT", 0, 0)
    b.txt:SetPoint("RIGHT", b, "RIGHT", 0, 0)
    b.txt:SetJustifyH("LEFT")
    if b.txt.SetWordWrap then pcall(b.txt.SetWordWrap, b.txt, false) end
    b:SetScript("OnClick", function(self)
      if self.fpnQid and Q.selectQuest then Q.selectQuest(self.fpnQid) end
    end)
    b:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if GameTooltip.SetText then GameTooltip:SetText(self.fpnFull or "") end
      if GameTooltip.AddLine then GameTooltip:AddLine("Click to open this quest and its chain.", 0.7, 0.7, 0.7, true) end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    Q.dQuestRows[i] = b
  end
  return b
end

local function fsHeight(fs, fallback)
  if fs and fs.GetStringHeight then
    local ok, h = pcall(fs.GetStringHeight, fs)
    if ok and tonumber(h) and tonumber(h) > 0 then return tonumber(h) end
  end
  return fallback
end

local function lineHeight()
  local fs = Q.dText
  if fs and fs.GetLineHeight then
    local ok, h = pcall(fs.GetLineHeight, fs)
    if ok and tonumber(h) and tonumber(h) > 0 then return tonumber(h) end
  end
  return 12
end

-- 0.4.1 (Tim's layout rule, Dec 4 2026: no cut-off text in a new view): rows of the Missing rewards view
-- wrap to as many lines as they need; rows of the quest text stay one line (0.4.0, full line on hover).
local function rowWrap(b, on)
  if b.txt.SetWordWrap then pcall(b.txt.SetWordWrap, b.txt, on and true or false) end
  b.fpnWrap = on and true or nil
  if not on then b:SetHeight(ns.QUEST_ITEM_ROW_H) end
  -- Give the text its width directly, so the wrapped height does not depend on the
  -- scroll child having been laid out yet (0.4.1 layout sweep).
  local bw = on and b.GetWidth and b:GetWidth()
  if bw and bw > 0 and b.txt.SetWidth then b.txt:SetWidth(bw) end
end
local function wrapHeight(b)
  local h = ns.QUEST_ITEM_ROW_H
  if b.fpnWrap then
    h = math.max(h, math.ceil(fsHeight(b.txt, h)) + 2)
    b:SetHeight(h)
  end
  return h
end

-- Lay out Q.dSegments (or one text block) in the scroll child.
local function renderDetail(s)
  local segs = Q.dSegments
  if not segs then segs = { { kind = "text", lines = { s } } } end
  local w = Q.dTextW
  local lh = lineHeight()
  local y, ci, ii, qi = 0, 0, 0, 0
  for _, seg in ipairs(segs) do
    if seg.kind == "quest" then
      qi = qi + 1
      local b = detailQuestRow(qi)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", Q.dChild, "TOPLEFT", 0, -y)
      if w then b:SetWidth(w) end -- 0.4.1 quest row
      b.fpnQid, b.fpnFull = seg.qid, seg.full
      rowWrap(b, true)
      b.txt:SetText(seg.text)
      b:Show()
      y = y + wrapHeight(b)
    elseif seg.kind == "item" then
      ii = ii + 1
      local b = detailItemRow(ii)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", Q.dChild, "TOPLEFT", 0, -y)
      if w then b:SetWidth(w) end
      b:SetHeight(ns.QUEST_ITEM_ROW_H)
      b.fpnItem, b.fpnName, b.fpnType, b.fpnLine = seg.id, seg.name, seg.typeText, seg.text
      b.fpnLoading = nil
      rowWrap(b, seg.wrap)
      b.txt:SetText(seg.text)
      b:Show()
      y = y + ns.QUEST_ITEM_ROW_H
      if seg.wrap then y = y + wrapHeight(b) - ns.QUEST_ITEM_ROW_H end
    else
      -- Blank lines at a block edge become spacing (a font string may
      -- drop a trailing newline).
      local ls = seg.lines
      local a, z = 1, #ls
      while a <= z and ls[a] == "" do a = a + 1 end
      while z >= a and ls[z] == "" do z = z - 1 end
      y = y + (a - 1) * lh
      if a <= z then
        ci = ci + 1
        local fs = detailChunk(ci)
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", Q.dChild, "TOPLEFT", 0, -y)
        if w and fs.SetWidth then fs:SetWidth(w) end
        fs:SetText(table.concat(ls, "\n", a, z))
        fs:Show()
        y = y + fsHeight(fs, (z - a + 1) * lh)
      end
      y = y + (#ls - z) * lh
    end
  end
  if ci == 0 then
    -- Keep the first block (Q.dText) placed even when empty.
    ci = 1
    local fs = detailChunk(1)
    fs:ClearAllPoints()
    fs:SetPoint("TOPLEFT", Q.dChild, "TOPLEFT", 0, 0)
    if w and fs.SetWidth then fs:SetWidth(w) end
    fs:SetText("")
    fs:Show()
  end
  for i = ci + 1, #(Q.dChunks or {}) do Q.dChunks[i]:SetText(""); Q.dChunks[i]:Hide() end
  for i = ii + 1, #(Q.dItemRows or {}) do
    local b = Q.dItemRows[i]
    b.fpnItem = nil
    b:Hide()
  end
  for i = qi + 1, #(Q.dQuestRows or {}) do
    local b = Q.dQuestRows[i]
    b.fpnQid = nil
    b:Hide()
  end
  return y
end

local function setScrollText(box, text)
  local s = text or ""
  if Q.dText and Q.dText.SetText and Q.dChild then
    local h = renderDetail(s)
    local th = math.max(40, h + 8)
    if Q.dChild.SetHeight then Q.dChild:SetHeight(th) end
    -- 0.20.1 audit: refresh the scroll range after the detail child grows.
    if Q.dScroll and Q.dScroll.UpdateScrollChildRect then
      pcall(Q.dScroll.UpdateScrollChildRect, Q.dScroll)
    end
    local view = 0
    if Q.dScroll and Q.dScroll.GetHeight then view = tonumber(Q.dScroll:GetHeight()) or 0 end
    local range = th - view
    if range < 0 then range = 0 end
    if Q.dSlider and Q.dSlider.SetMinMaxValues then
      Q.dSlider:SetMinMaxValues(0, range)
      if range <= 0 then Q.dSlider:Hide() else Q.dSlider:Show() end
    end
    if Q.dScroll and Q.dScroll.SetVerticalScroll then
      pcall(Q.dScroll.SetVerticalScroll, Q.dScroll, 0)
    end
    if Q.dSlider and Q.dSlider.SetValue then Q.dSlider:SetValue(0) end
    return
  end
  if not box then return end
  if box.SetText then
    box:SetText(s)
  end
  if box.SetCursorPosition then pcall(box.SetCursorPosition, box, 0) end
end

-- Test hook (kit quest_item_links): the item rows now shown.
function ns.Quests_ItemRowsForTest()
  local out = {}
  for _, b in ipairs(Q.dItemRows or {}) do if b:IsShown() and b.fpnItem then out[#out + 1] = b end end
  return out, Q.dChunks, Q.dScroll, Q.dChild, Q.itemEv
end

function ns.Quests_IsShown()
  return shown == true
end

function ns.Quests_ClearBtnForTest()
  return Q.clearBtn
end

local function applyTitle()
  if not Q.win then return end
  local title = Q.win.fpnTitle
  if title and title.SetText then
    if shown then
      title:SetText("Notes - Quests")
    end
  end
end

-- 0.3.41: spawn data (SpawnDB, LoadOnDemand) for objective pins and the
-- NPC/object/item search. Loaded only out of combat, same rule as the
-- world-map layer (lesson 7: LoadAddOn never from a combat path).
local spawnWarned = false
local function spawnsReady()
  local W = ns.QW
  if not W then return false end
  if W.SpawnData() then return true end
  if ns.IsInCombat and ns.IsInCombat() then return false end
  if W.EnsureSpawns() then
    if ns.QS and ns.QS.ResetIndex then ns.QS.ResetIndex() end
    return true
  end
  if not spawnWarned then
    spawnWarned = true
    say(W.SpawnError() or "Spawn data did not load.")
  end
  return false
end
Q.spawnsReady = spawnsReady

-- 0.3.42: reward data (RewardDB) and the BiS lists (BISDB), both
-- LoadOnDemand, loaded only out of combat like the spawn data (lesson 7).
local function inCombat()
  return ns.IsInCombat and ns.IsInCombat() or false
end

-- 0.20.8 review: say "loads out of combat" only in combat; otherwise the real load error.
local function notReadyText(combatText, errFn, fallback)
  if inCombat() then return combatText end
  local err = type(errFn) == "function" and errFn() or nil
  return (type(err) == "string" and err ~= "") and err or fallback
end
local function bisErr() return ns.BIS_LoadError and ns.BIS_LoadError() end
local function rwErr() return ns.RW and ns.RW.LoadError and ns.RW.LoadError() end
local function spawnErr() return ns.QW and ns.QW.SpawnError and ns.QW.SpawnError() end

local function rewardsReady()
  local RW = ns.RW
  if not RW then return false end
  if RW.IsLoaded() then return true end
  if inCombat() then return false end
  if RW.Load() then return true end
  if not rwWarned then
    rwWarned = true
    say(RW.LoadError() or "Reward data did not load.")
  end
  return false
end
Q.rewardsReady = rewardsReady

local function bisReady()
  if not ns.BIS_IsLoaded then return false end
  if ns.BIS_IsLoaded() then return true end
  if inCombat() then return false end
  return ns.BIS_Load and ns.BIS_Load() or false
end

-- Class label without assuming BISLogic.lua is loaded (harnesses and a broken install load less).
local function clsLabel(c)
  if ns.BIS_ClassLabel then return ns.BIS_ClassLabel(c) end
  return c and (c:sub(1, 1) .. c:sub(2):lower()) or "Class"
end

-- The character's class token (BISDB classes only).
local function playerClassToken()
  if not UnitClass then return nil end
  local ok, _, cls = pcall(UnitClass, "player")
  cls = ok and safe(cls) or nil
  if type(cls) == "string" and ns.BIS_ClassIndex and ns.BIS_ClassIndex(cls) then return cls end
  return nil
end

-- Class + spec pickers back on the character: its own saved BiS spec, else
-- talents, else the first spec marked as a guess (ns.BIS_MySpec, 0.3.42 Tim
-- 16:20). Read only when the pickers are reset, never while typing.
-- allowLoad: only from a click (BiS On, the Class / Spec pickers). Opening the
-- tab never loads the BiS lists (bis_view [lazy], quest_rewards [lazy]); the
-- spec list lives in BISDB, so until a click the Spec picker reads "Spec".
local function rwResetToPlayer(allowLoad)
  rwCls = playerClassToken() or rwCls or "WARRIOR"
  rwSpec, rwSpecWhy = nil, nil
  local loaded = ns.BIS_IsLoaded and ns.BIS_IsLoaded()
  if not loaded and not allowLoad then
    rwSpecWhy = "your spec is filled in when you click Spec or turn BiS on"
    return
  end
  if not loaded and not bisReady() then
    rwSpecWhy = notReadyText("BiS lists load out of combat", bisErr, "BiS lists did not load")
    return
  end
  local mcls, key, how, detail = ns.BIS_MySpec()
  if mcls == rwCls and key then
    rwSpec = key
    rwSpecWhy = ns.BIS_MySpecHowText(how) .. (how == "talents" and detail and (", " .. detail) or "")
    return
  end
  rwSpec = ns.BIS_DefaultSpec(rwCls, nil)
  rwSpecWhy = "the first spec on the list"
end
Q.rwResetToPlayer = rwResetToPlayer

-- 0.3.47 (Tim t6840u, 1 Dec 2026: "the quest tracker starts in AQ randomly, can it start with nothing filtered,
-- and also have a button to clear"). ONE place resets every piece of list state: the search text and box, status,
-- type chip, other faction, the reward filters and pickers, the open groups (all closed), the selection and its
-- chain, the scroll spot. Run every time the Quests tab opens (from closed) and by the Clear button.
-- Real cause of "starts in AQ": QuestLogic.Quest_Browse opened the first group alphabetically (Ahn'Qiraj, key
-- 3428) when no group was open; 0.3.47 opens none. Nothing is saved between sessions.
local function resetState()
  searchText = ""
  statusFilter, typeChip, showOtherFaction = "All", "All", false
  factionStep, profStep = "auto", "auto" -- 0.8.0
  repFid = nil -- 0.9.0
  Q.repView, Q.repProgress = nil, nil
  if Q.repDrop and Q.repDrop:IsShown() then Q.repDrop:Hide() end
  if Q.closeTrackDrop then Q.closeTrackDrop() end
  rwFilter.cat, rwFilter.sub, rwFilter.slot, rwFilter.bis = "any", nil, nil, false
  openZones, searchClosed, searchZones = {}, {}, {}
  selectedId = nil
  listOffset = 0
  Q.chainAnchor, Q.mapShownFor, Q.chainData, Q.chainScrolledFor = nil, nil, nil, nil
  Q.lastQuestFold, Q.searchPinned = nil, nil
  Q.viewChar, Q.missingView = nil, nil -- 0.4.1
  if ns.Quest_SetView then ns.Quest_SetView(nil) end
  if Q.search then
    if Q.search.SetText then Q.search:SetText("") end
    if Q.search.ClearFocus then Q.search:ClearFocus() end
  end
  if Q.searchHint then Q.searchHint:Show() end
  rwCls, rwSpec, rwSpecWhy = nil, nil, nil
  rwResetToPlayer()
end
ns.Quests_ResetState = resetState

-- 0.20.14: copy the live Quests place for SavedVariables. Small table, no search.
function ns.Quests_SavePlace()
  local open, closed, zones = {}, {}, {}
  for k, v in pairs(openZones) do if type(k) == "string" and v == true then open[k] = true end end
  for k, v in pairs(searchClosed) do if type(k) == "string" and v == true then closed[k] = true end end
  for k, v in pairs(searchZones) do if type(k) == "string" and v == true then zones[k] = true end end
  return {
    search = searchText,
    status = statusFilter,
    chip = typeChip,
    other = showOtherFaction == true,
    factionStep = factionStep,
    profStep = profStep,
    repFid = repFid,
    rw = {
      cat = rwFilter.cat, sub = rwFilter.sub, slot = rwFilter.slot, bis = rwFilter.bis == true,
      cls = rwCls, spec = rwSpec,
    },
    open = open,
    searchClosed = closed,
    searchZones = zones,
    selected = selectedId,
    chainAnchor = Q.chainAnchor,
    offset = listOffset,
    viewChar = Q.viewChar,
  }
end

function ns.Quests_MapShownFor()
  return Q.mapShownFor
end

function ns.Quests_PlaceLive()
  return Q.placeLive == true
end

local function copyPlaceKeys(src)
  local out = {}
  if type(src) ~= "table" then return out end
  for k, v in pairs(src) do
    if type(k) == "string" and v == true then out[k] = true end
  end
  return out
end

-- Restore the saved Quests place. Never SetFocus (lesson 19).
local function restoreState()
  local q = ns.KeepPlace_Quests and ns.KeepPlace_Quests() or nil
  if type(q) ~= "table" then
    resetState()
    return
  end
  searchText = type(q.search) == "string" and q.search or ""
  statusFilter = q.status or "All"
  typeChip = q.chip or "All"
  showOtherFaction = q.other == true
  factionStep = q.factionStep or "auto"
  profStep = q.profStep or "auto"
  repFid = q.repFid
  Q.repView, Q.repProgress = nil, nil
  if Q.repDrop and Q.repDrop:IsShown() then Q.repDrop:Hide() end
  if Q.closeTrackDrop then Q.closeTrackDrop() end
  local rw = type(q.rw) == "table" and q.rw or {}
  rwFilter.cat = rw.cat or "any"
  rwFilter.sub, rwFilter.slot, rwFilter.bis = rw.sub, rw.slot, rw.bis == true
  openZones = copyPlaceKeys(q.open)
  searchClosed = copyPlaceKeys(q.searchClosed)
  searchZones = copyPlaceKeys(q.searchZones)
  Q.lastQuestFold = ns.SearchQuery and ns.SearchQuery(searchText) or (ns.QS and ns.QS.Fold(searchText) or searchText)
  selectedId = tonumber(q.selected)
  Q.pendingSelected = nil
  if selectedId and ns.Quest_IsLoaded and ns.Quest_IsLoaded() and ns.Quest_Get and not ns.Quest_Get(selectedId) then
    selectedId = nil
  elseif selectedId and not (ns.Quest_IsLoaded and ns.Quest_IsLoaded()) then
    Q.pendingSelected = selectedId
  end
  listOffset = tonumber(q.offset) or 0
  if listOffset < 0 then listOffset = 0 end
  Q.chainAnchor = tonumber(q.chainAnchor)
  Q.chainData, Q.chainScrolledFor = nil, nil
  Q.searchPinned = nil
  Q.viewChar = q.viewChar
  Q.missingView = nil
  if Q.viewChar then applyView() elseif ns.Quest_SetView then ns.Quest_SetView(nil) end
  if Q.search then
    if Q.search.SetText then Q.search:SetText(searchText) end
    if Q.search.ClearFocus then Q.search:ClearFocus() end
  end
  if Q.searchHint then
    if searchText == "" then Q.searchHint:Show() else Q.searchHint:Hide() end
  end
  if rw.cls then
    rwCls, rwSpec = rw.cls, rw.spec
  else
    rwCls, rwSpec, rwSpecWhy = nil, nil, nil
    rwResetToPlayer()
  end
  -- Keep the map on the zone Tim was looking at; pins are drawn again by refreshMapPins.
  if selectedId then Q.mapShownFor = selectedId else Q.mapShownFor = nil end
end
ns.Quests_RestoreState = restoreState

local function rwSpecLabel()
  if not rwSpec then return "Spec" end
  local l = ns.BIS_SpecLabelForKey and ns.BIS_SpecLabelForKey(tostring(rwCls) .. ":" .. rwSpec) or nil
  if type(l) ~= "string" or l == "" then
    for _, sp in ipairs(ns.BIS_Specs and ns.BIS_Specs(rwCls) or {}) do if sp.key == rwSpec then l = sp.label end end
  end
  return l or rwSpec
end

-- The filter table RW.Search reads (with the BiS item set when BiS is on).
local function rwFilters()
  local f = { cat = rwFilter.cat, sub = rwFilter.sub, slot = rwFilter.slot, bis = rwFilter.bis }
  if f.bis then
    f.bisSet = (rwCls and rwSpec and ns.BIS_SpecItemLevels and bisReady())
      and ns.BIS_SpecItemLevels(rwCls .. ":" .. rwSpec) or {}
  end
  return f
end
Q.rwFilters = rwFilters

-- Player match for reward quests: faction from the character; class-only
-- quests follow the picked class; race only while the picked class is the
-- character's own.
local function rwPlayerOpts()
  local po = playerOpts()
  local own = playerClassToken()
  local cls = rwCls or own
  return { faction = po.faction, race = (cls == own) and po.race or nil,
    classId = cls and ns.QUEST_CLASS_IDS[cls] or po.classId, showOther = po.showOther }
end

-- Where a reward quest's chain starts (first prerequisite walked up for
-- this player), for the "from" line of a reward hit. Cached per quest.
local starterMemo, starterSig = {}, nil
local function chainStarter(qid)
  local sig = tostring(rwCls) .. "|" .. tostring(myFaction) .. "|" .. tostring(showOtherFaction)
  if sig ~= starterSig then starterMemo, starterSig = {}, sig end
  local hit = starterMemo[qid]
  if hit ~= nil then return hit or nil end
  local cur, guard, seen = qid, 0, { [qid] = true }
  local opts = rwPlayerOpts()
  while guard < 60 do
    guard = guard + 1
    local q = ns.Quest_Get(cur)
    if not q then break end
    local nextId
    for _, f in ipairs({ "ps", "pg" }) do
      local l = q[f]
      if type(l) == "number" then l = { l } end
      if type(l) == "table" then
        for i = 1, #l do
          local p = tonumber(l[i])
          local pq = p and ns.Quest_Get(p)
          if pq and not seen[p] and ns.Quest_MatchesPlayer(pq, opts) then nextId = p break end
        end
      end
      if nextId then break end
    end
    if not nextId then break end
    seen[nextId] = true
    cur = nextId
  end
  starterMemo[qid] = (cur ~= qid) and cur or false
  return (cur ~= qid) and cur or nil
end
Q.chainStarter = chainStarter

-- Areas of the player's current map, so a search hit or an objective that
-- spawns where you stand is shown there first.
local function preferAreas()
  if not (C_Map and C_Map.GetBestMapForUnit) or not ns.QW then return nil end
  local ok, m = pcall(C_Map.GetBestMapForUnit, "player")
  m = ok and safe(m) or nil
  if type(m) ~= "number" then return nil end
  return ns.QW.ZonesForMap(m)
end
Q.preferAreas = preferAreas

local function refreshMapPins()
  if not ns.Map_SetQuestPins then return end
  if not shown or not selectedId then
    if not Q.searchPinned then ns.Map_SetQuestPins(nil) end
    return
  end
  local q = ns.Quest_Get(selectedId)
  if not q then
    ns.Map_SetQuestPins(nil)
    return
  end
  Q.searchPinned = nil
  -- 0.3.41 (Tim t6661u): pickup, turn-in AND objectives (NPC spawns,
  -- objects, item droppers) with shaded spawn areas, on every zone the quest
  -- uses; the Notes map shows the zone you need next.
  spawnsReady()
  local plan = Q.questPlan
  if not plan or plan.qid ~= selectedId then
    local live = ns.Quest_IsOnLog(selectedId) and ns.Quest_LiveObjectives(selectedId) or nil
    plan = ns.QS.PlanQuest(q, selectedId, live, preferAreas())
    plan.qid = selectedId
    Q.questPlan = plan
  end
  local pins = plan.pins
  if #pins == 0 then
    ns.Map_SetQuestPins(nil)
    return
  end
  local st = ns.Quest_Status(selectedId)
  local first
  for i = 1, #pins do if pins[i].kind == "pickup" then first = pins[i] break end end
  if st == "inlog" then
    local done = false
    if C_QuestLog and C_QuestLog.IsComplete then
      local ok, v = pcall(C_QuestLog.IsComplete, selectedId)
      done = ok and v == true
    end
    if done then
      for i = 1, #pins do if pins[i].kind == "turnin" then first = pins[i] break end end
    elseif plan.objMap then
      for i = 1, #pins do
        if pins[i].kind == "obj" and pins[i].mapID == plan.objMap then first = pins[i] break end
      end
    end
  elseif st == "completed" then
    for i = 1, #pins do if pins[i].kind == "turnin" then first = pins[i] break end end
  end
  first = first or pins[1]
  -- Move the map only when the selection changes, so a quest-log update
  -- never pulls the map away from the zone you are looking at.
  if Q.mapShownFor ~= selectedId and ns.Map_ShowAt and first.mapID and first.x then
    Q.mapShownFor = selectedId
    -- Open Notes' own map at that pin. Never a Blizzard waypoint.
    pcall(ns.Map_ShowAt, first.mapID, first.x, first.y)
  end
  ns.Map_SetQuestPins(pins, plan.shades)
end

-- 0.3.42: rows for the Rewards group: header, then two rows per hit (the
-- item, then "from" the chain starter / the rewarding step). sq is the
-- folded search text. Cached until the text, a filter, the class / spec,
-- the faction or the status filter changes.
function ns.Quests_RewardRows(sq)
  local RW = ns.RW
  if not RW then return {} end
  local f = rwFilters()
  local hasText = #sq >= RW.MIN_LETTERS and not tonumber(sq)
  local active = RW.FilterActive(f)
  if not hasText and not active then return {} end
  if not rewardsReady() then
    local band = notReadyText("Reward search loads out of combat.", rwErr, "Reward data did not load.")
    return { { kind = "band", title = band } }
  end
  if f.bis and not (rwCls and rwSpec) then
    if not bisReady() then
      local why = notReadyText("BiS lists load out of combat", bisErr, "BiS lists did not load")
      return { { kind = "band", title = "BiS filter: pick a class and spec (" .. why .. ")." } }
    end
    return { { kind = "band", title = "BiS filter: pick a class and spec." } }
  end
  local key = table.concat({ sq, tostring(f.cat), tostring(f.sub), tostring(f.slot), tostring(f.bis),
    tostring(rwCls), tostring(rwSpec), tostring(myFaction), tostring(showOtherFaction), tostring(statusFilter), tostring(ns.Quest_ViewKey and ns.Quest_ViewKey()) }, "|")
  local hits, total
  if Q.lastRewardKey == key and Q.lastRewardHits then
    hits, total = Q.lastRewardHits, Q.lastRewardTotal
  else
    local opts = rwPlayerOpts()
    local function keep(qid)
      local q = ns.Quest_Get(qid)
      if not q or not ns.Quest_MatchesPlayer(q, opts) then return false end
      if statusFilter == "Completed" then return ns.Quest_ViewStatus(qid) == "completed" end
      if statusFilter == "In log" then return ns.Quest_ViewStatus(qid) == "inlog" end
      if statusFilter == "Remaining" then return ns.Quest_ViewStatus(qid) ~= "completed" end
      return true
    end
    hits, total = RW.Search(sq, f, keep)
    for _, h in ipairs(hits) do
      h.kind = "r"
      h.ids = { h.item }
      h.name = RW.ItemName(h.item)
      h.bisLevels = f.bis and f.bisSet and f.bisSet[h.item] or nil
    end
    -- 0.3.42 (16:24 EST): rare / epic dungeon and raid drops, same text and filters.
    local dh, dt = {}, 0
    if RW.DropSearch then dh, dt = RW.DropSearch(sq, f) end
    for _, h in ipairs(dh) do
      h.kind = "d"
      h.name = RW.ItemName(h.item)
      h.bisLevels = f.bis and f.bisSet and f.bisSet[h.item] or nil
    end
    Q.lastRewardKey, Q.lastRewardHits, Q.lastRewardTotal = key, hits, total
    Q.lastDropHits, Q.lastDropTotal = dh, dt
  end
  local dhits, dtotal = Q.lastDropHits or {}, Q.lastDropTotal or 0
  local out = {}
  if #hits == 0 and #dhits == 0 then
    if active then out[1] = { kind = "band", title = "No quest rewards or boss drops match these filters." } end
    return out
  end
  local function group(gkey, title, list, tot)
    if #list == 0 then return end
    local isOpen = not searchClosed[gkey]
    local more = tot > #list and (tostring(#list) .. " of " .. tostring(tot)) or nil
    out[#out + 1] = { kind = "zone", key = gkey, title = title, open = isOpen, count = tot, right = more, search = true }
    if isOpen then
      for i = 1, #list do
        out[#out + 1] = { kind = "hit", hit = list[i] }
        out[#out + 1] = { kind = "hitloc", hit = list[i] }
      end
    end
  end
  group("__s:r", "Rewards", hits, total)
  group("__s:d", "Boss drops", dhits, dtotal)
  return out
end

-- "from Study of the Elements: Rock > This Is Going to Be Hard [45] · Trinket · reward"
function ns.Quests_RewardFromText(h)
  local RW = ns.RW
  local q = ns.Quest_Get(h.qid)
  local qn = q and q.n or "Unnamed quest"
  local lv = q and q.lv and ("[" .. tostring(q.lv) .. "] ") or ""
  local st = chainStarter(h.qid)
  local sq = st and ns.Quest_Get(st)
  local from = sq and ((sq.n or "Unnamed quest") .. " > " .. lv .. qn) or (lv .. qn)
  local it = RW and RW.Item(h.item)
  local parts = { "from " .. from }
  local tt = it and RW.TypeText(it) or ""
  if tt ~= "" then parts[#parts + 1] = tt end
  parts[#parts + 1] = h.choice and "choice" or "always given"
  if h.bisLevels then parts[#parts + 1] = RW.BisLevelsText(h.bisLevels) end
  return table.concat(parts, "  ·  ")
end

-- 0.9.0 Rep view: built by RepLogic (cached per faction and filter), done / left recomputed on every refresh,
-- so the QUEST_TURNED_IN / ACCEPTED / REMOVED refresh below updates the summary live.
function Q.repRefresh(po, skills)
  local RL, data = ns.RL, ns.Quest_Data and ns.Quest_Data()
  local prof = profOpts(skills)
  local made = ns.QG and ns.QG.MadeIndex(ForeverPriceNotes_ProfDB) or nil
  local popts = { faction = po.faction, race = po.race, classId = po.classId, showOther = po.showOther }
  local pk = "any"
  if prof and prof.mode ~= "any" then
    local sk = {}
    for k, v in pairs(prof.skills or {}) do sk[#sk + 1] = tostring(k) .. "=" .. tostring(v) end
    table.sort(sk)
    pk = tostring(prof.mode) .. ":" .. tostring(prof.only) .. ":" .. table.concat(sk, ",")
  end
  local key = table.concat({ tostring(po.faction), tostring(po.showOther), tostring(po.race), tostring(po.classId), pk,
    tostring(made ~= nil) }, "|")
  local V = RL.Build(data, repFid, { popts = popts, prof = prof, made = made,
    zoneName = function(z) return ns.Quest_ZoneName(z, "area") end,
    level = function(q) return ns.Quest_ShownLevel(q) end }, key)
  if not V then
    repFid = nil
    Q.repView, Q.repProgress = nil, nil
    if Q.paintRepBand then Q.paintRepBand() end
    Q.refreshList()
    return
  end
  V.data = data
  local doneFn = ns.Quest_ViewDone
  local p = RL.Progress(V, doneFn)
  Q.repView, Q.repProgress = V, p
  local fold = ns.SearchQuery and ns.SearchQuery(searchText) or (ns.QS and ns.QS.Fold(searchText) or (searchText or ""):lower())
  local qnum = tonumber(fold)
  local function match(id, q)
    if fold ~= "" then
      if qnum then
        if tostring(id):sub(1, #fold) ~= fold then return false end
      else
        local n = ns.SearchNorm and ns.SearchNorm(q.n or "") or (ns.QS and ns.QS.Fold(q.n or "") or tostring(q.n or ""):lower())
        if not n:find(fold, 1, true) then return false end
      end
    end
    if statusFilter ~= "All" then
      local st = ns.Quest_ViewStatus(id)
      if statusFilter == "Completed" and st ~= "completed" then return false end
      if statusFilter == "In log" and st ~= "inlog" then return false end
      if statusFilter == "Remaining" and st == "completed" then return false end
    end
    if typeChip ~= "All" and not ns.Quest_HasType(id, q, ns.Quest_GetTag(id, true), typeChip) then return false end
    return true
  end
  listRows = RL.Rows(V, { open = openZones, match = match, status = ns.Quest_ViewStatus, done = doneFn,
    label = function(e) return ns.Quest_LevelLabel(e.lv, ns.Quest_GetTag(e.id), e.lvText) end })
  local chars = charList()
  if #chars >= 2 then table.insert(listRows, 1, { kind = "alt", chars = chars }) end
  Q.repLines = RL.Band(V, p)
  local maxOff = math.max(0, #listRows - visibleCap())
  if listOffset > maxOff then listOffset = maxOff end
  if listOffset < 0 then listOffset = 0 end
  -- The band's height follows its line count: lay the tab out again when that changed.
  if #Q.repLines ~= (Q.repLinesLaid or -1) and ns.Quests_Layout and shown then
    Q.repLinesLaid = #Q.repLines
    ns.Quests_Layout()
  else
    ns.Quests_PaintList()
  end
  if Q.paintRepBand then Q.paintRepBand() end
end

-- 0.10.0: the Tier 0.5 chain rows for a search text, or nil when it is not a Tier 0.5 search (TierChainLogic.lua).
-- The done / on log state is the same ns.Quest_ViewStatus the quest rows use (it honors the 0.9.1 turned-in
-- session set and a viewed alt's saved list), so a step turned in this session shows done at once.
function ns.Quests_TierRows(text, po)
  if not (ns.TC and ns.Quest_IsLoaded and ns.Quest_IsLoaded()) then return nil end
  local parsed = ns.TC.Parse(text)
  if not parsed then return nil end
  return ns.TC.Rows(parsed, {
    faction = po and po.faction,
    open = not searchClosed[ns.TC.GROUP_KEY],
    getQ = ns.Quest_Get,
    statusOf = ns.Quest_ViewStatus,
    levelLabel = function(lv, id, q) return ns.Quest_LevelLabel(lv, ns.Quest_GetTag(id), q and q.lvText) end,
  })
end

local function refreshList()
  Q.refreshCount = (Q.refreshCount or 0) + 1
  if not Q.panel then return end
  if not ns.Quest_IsLoaded() then
    listRows = {}
    if Q.empty then
      Q.empty:SetText(ns.Quest_LoadError() or "Loading quest data…")
      Q.empty:Show()
    end
    ns.Quests_PaintList()
    return
  end
  if Q.empty then Q.empty:Hide() end
  local po = playerOpts()
  local skills = mySkills()
  -- 0.4.1: another saved character: its faction, race and class, and its done list.
  local vrec = applyView()
  if vrec then
    local fac = vrec.faction or po.faction
    if factionStep == "Alliance" or factionStep == "Horde" then fac = factionStep end
    po = { faction = fac, race = vrec.race, classId = vrec.classId, showOther = po.showOther }
    skills = type(vrec.skills) == "table" and vrec.skills or nil -- 0.8.0: nil = not saved yet (see profOpts)
  end
  -- 0.8.0: crafted quest items need the Professions catalog (load on demand; Prof_Load never loads in combat).
  if profStep ~= "any" and type(ForeverPriceNotes_ProfDB) ~= "table" and ns.Prof_Load then pcall(ns.Prof_Load) end
  -- 0.9.0: a faction picked in Rep lists that faction's quests (every zone) instead of the zone browse.
  if repFid and ns.RL then
    Q.repRefresh(po, skills)
    return
  end
  Q.repView, Q.repProgress = nil, nil
  if Q.paintRepBand then Q.paintRepBand() end
  if Q.repLinesLaid then
    -- the band is gone: give its room back to the list
    Q.repLinesLaid = nil
    if shown and ns.Quests_Layout then ns.Quests_Layout() end
  end
  -- 0.3.44: groups closed during a search are forgotten when the search text changes.
  local qf = ns.SearchQuery and ns.SearchQuery(searchText) or (ns.QS and ns.QS.Fold(searchText) or searchText)
  if qf ~= Q.lastQuestFold then searchZones = {}; Q.lastQuestFold = qf end
  listRows = ns.Quest_Browse({
    query = searchText,
    faction = po.faction,
    race = po.race,
    classId = po.classId,
    showOther = po.showOther,
    prof = profOpts(skills),
    starters = ns.QUEST_LIST_STARTERS_ONLY ~= false,
    status = statusFilter,
    chip = typeChip,
    openZones = openZones,
    searchZones = searchZones,
  })
  -- 0.3.41 (Tim t6658u/t6660u): the same box also finds NPCs, objects,
  -- quest items and places. Their groups lead the list; quests follow in
  -- their zones. Each hit is two rows: the name with a Pin button, then
  -- where it is (zone + coordinates).
  local sq = ns.SearchQuery and ns.SearchQuery(searchText) or (ns.QS and ns.QS.Fold(searchText) or "")
  -- 0.4.1: the Missing rewards view follows the list (same group, the shown character's quests).
  if Q.missingView then
    for i = 1, #listRows do
      local r = listRows[i]
      if r.kind == "zone" and r.key == Q.missingView.key and r.gids then Q.missingView.gids = r.gids break end
    end
  end
  -- 0.4.1: with two or more saved characters, a row at the top picks whose quests the list counts.
  if sq == "" then
    local chars = charList()
    if #chars >= 2 then table.insert(listRows, 1, { kind = "alt", chars = chars }) end
  end
  -- 0.3.44 (Tim, "doctor theolen" showed only "NPCs (1)"): while searching, the matching quests are one
  -- "Quests" group (every match listed, zone sub-groups open), placed after Rewards / Boss drops and
  -- the NPC, object, quest item and place groups.
  if sq ~= "" then
    local qOpen = not searchClosed["__s:q"]
    local nq = listRows.matchCount or 0
    local block = { { kind = "zone", key = "__s:q", title = "Quests", open = qOpen, count = nq, search = true } }
    if qOpen then
      if nq == 0 then
        block[2] = { kind = "band", title = "No quest name or ID matches (with these filters)." }
      else
        for i = 1, #listRows do block[#block + 1] = listRows[i] end
      end
    end
    listRows = block
  end
  -- 0.3.42 (Tim t6688u-t6692u): the Rewards group (reward item names and
  -- the AH-style / BiS filters) leads the search groups.
  local rwRows = ns.Quests_RewardRows and ns.Quests_RewardRows(sq) or {}
  if #rwRows > 0 and not (#sq >= ((ns.QS and ns.QS.MIN_LETTERS) or 2) and not tonumber(sq)) then
    for i = 1, #listRows do rwRows[#rwRows + 1] = listRows[i] end
    listRows = rwRows
    rwRows = {}
  end
  if #sq >= ((ns.QS and ns.QS.MIN_LETTERS) or 2) and not tonumber(sq) then
    local groups
    if spawnsReady() then
      if Q.lastSearchFold == sq and Q.lastSearchGroups then
        groups = Q.lastSearchGroups
      else
        groups = ns.QS.Search(searchText, { prefer = preferAreas() })
        Q.lastSearchFold, Q.lastSearchGroups = sq, groups
      end
    end
    local pre = rwRows
    if not groups then
      local band = notReadyText(
        "NPC, object and item search loads out of combat.", spawnErr, "Spawn data did not load.")
      pre[#pre + 1] = { kind = "band", title = band }
    else
      for gi = 1, #groups do
        local g = groups[gi]
        local isOpen = not searchClosed[g.key]
        local more = g.total > #g.hits and (tostring(#g.hits) .. " of " .. tostring(g.total)) or nil
        pre[#pre + 1] = { kind = "zone", key = g.key, title = g.title, open = isOpen, count = g.total,
          right = more, search = true }
        if isOpen then
          for hi = 1, #g.hits do
            local h = g.hits[hi]
            pre[#pre + 1] = { kind = "hit", hit = h }
            pre[#pre + 1] = { kind = "hitloc", hit = h }
          end
        end
      end
    end
    -- 0.3.44: the Quests group follows the compact NPC / object / item / place groups.
    for i = 1, #listRows do pre[#pre + 1] = listRows[i] end
    listRows = pre
  end
  -- 0.10.0 (Tim 09:52 EST Dec 6 2026): "Tier 0.5" (also "Tier .5", "T0.5", "T.5") lists the whole Tier 0.5
  -- (Dungeon Set 2) chain first. Every other search is untouched.
  local tierRows = ns.Quests_TierRows and ns.Quests_TierRows(searchText, po)
  if tierRows then
    for i = 1, #listRows do tierRows[#tierRows + 1] = listRows[i] end
    listRows = tierRows
  end
  local maxOff = math.max(0, #listRows - visibleCap())
  if listOffset > maxOff then listOffset = maxOff end
  if listOffset < 0 then listOffset = 0 end
  ns.Quests_PaintList()
end

Q.refreshList = refreshList

-- Test hook (kit all-quest search check): run the real tab search for a text and return the rows it built.
function ns.Quests_SearchForTest(text)
  searchText = text or ""
  listOffset = 0
  refreshList()
  return listRows
end

-- Test hook (kit quest_chain_rep): the quest text as painted, and the font string that shows it.
function ns.Quests_DetailForTest()
  return Q.dBodyText or "", Q.dText
end

-- ---- 0.4.1 Missing rewards (Tim pt7080u: "click on ones i didnt complete to show gear/rewards im missing out on") ----
local function missingFor(key, gids)
  local RW = ns.RW
  if not (ns.QP and RW and RW.IsLoaded() and type(gids) == "table") then return nil end
  local f = rwFilters()
  local sig = table.concat({ tostring(key), tostring(#gids), tostring(f.cat), tostring(f.sub), tostring(f.slot), tostring(f.bis),
    tostring(f.bis and rwCls), tostring(f.bis and rwSpec), tostring(ns.Quest_ViewKey()), tostring(ns.Quest_CompletionStamp()) }, "|")
  Q.missCache = Q.missCache or {}
  local c = Q.missCache[key]
  if c and c.sig == sig and c.gids == gids then return c.res end
  local res = ns.QP.MissingRewards(gids, ns.Quest_ViewDone, RW, f, ns.Quest_Get)
  Q.missCache[key] = { sig = sig, gids = gids, res = res }
  return res
end
Q.missingFor = missingFor

local function filterWords()
  local RW = ns.RW
  local parts = {}
  if rwFilter.cat and rwFilter.cat ~= "any" then parts[#parts + 1] = RW.CatLabel(rwFilter.cat) end
  if rwFilter.sub then parts[#parts + 1] = rwFilter.sub end
  if rwFilter.slot then parts[#parts + 1] = rwFilter.slot end
  if rwFilter.bis then parts[#parts + 1] = "BiS for " .. clsLabel(rwCls) .. " " .. rwSpecLabel() end
  return table.concat(parts, ", ")
end

local function paintMissing()
  local mv = Q.missingView
  local RW = ns.RW
  local segs, lines = {}, {}
  local function add(t)
    lines[#lines + 1] = t
    local last = segs[#segs]
    if last and last.kind == "text" then last.lines[#last.lines + 1] = t
    else segs[#segs + 1] = { kind = "text", lines = { t } } end
  end
  local who = Q.viewChar and charLabel(Q.viewChar) or "You"
  local res = rewardsReady() and missingFor(mv.key, mv.gids) or nil
  local done, total = ns.QP.Progress(mv.gids or {}, ns.Quest_ViewDone)
  -- 0.4.1 layout rule: the title and the counts line are never cut; narrower panes get shorter wording.
  local function fit(fs, vs)
    local w = tonumber(fs.GetWidth and fs:GetWidth()) or 0
    for _, v in ipairs(vs) do
      fs:SetText(v)
      if w <= 0 or (tonumber(fs:GetStringWidth()) or 0) <= w then return end
    end
  end
  local g = mv.title or "group"
  fit(Q.dTitle, { "Missing rewards: " .. g, "Missing: " .. g, g })
  local short = ns.QP.ProgressText(done, total, true)
  fit(Q.dMeta, { string.format("%s: %s  ·  %d unfinished", who, ns.QP.ProgressText(done, total), total - done),
    string.format("%s: %s done  ·  %d left", who, short, total - done), string.format("%s done  ·  %d left", short, total - done),
    short .. " done" })
  if not res then
    local detail
    if ns.RW and ns.RW.MissingRewardsCopy then
      detail = select(2, ns.RW.MissingRewardsCopy())
    end
    add(detail or "The reward data loads out of combat. Click the Missing rewards row again after the fight.")
  else
    add("Reward items from the quests in this group that " .. (Q.viewChar and (who .. " has") or "you have") .. " not done yet.")
    local fw = filterWords()
    if fw ~= "" then add("Reward filters on: " .. fw .. ".") end
    if rwFilter.bis and not (rwCls and rwSpec) then add("BiS filter: pick a class and spec.") end
    add(string.format("%d item%s from %d quest%s.", res.items, res.items == 1 and "" or "s", res.questCount, res.questCount == 1 and "" or "s"))
    add("")
    if res.questCount == 0 then
      add(fw ~= "" and "  No reward item from an unfinished quest here matches these filters."
        or "  No reward items left in this group (unfinished quests here give no items in the Forever reward data).")
    end
    local bisSet = (rwCls and rwSpec and ns.BIS_IsLoaded and ns.BIS_IsLoaded() and ns.BIS_SpecItemLevels)
      and ns.BIS_SpecItemLevels(rwCls .. ":" .. rwSpec) or nil
    local function itemSeg(r)
      local it = RW.Item(r.item)
      local t = "    " .. RW.ColoredName(r.item) .. ((r.n or 1) > 1 and (" x" .. r.n) or "")
      local tt = it and RW.TypeText(it) or ""
      if tt ~= "" then t = t .. "  ·  " .. tt end
      if r.choice then t = t .. "  ·  choose one" end
      local lv = bisSet and bisSet[r.item]
      if lv then t = t .. "  ·  |cff66e066" .. RW.BisLevelsText(lv) .. "|r" end
      lines[#lines + 1] = t
      segs[#segs + 1] = { kind = "item", text = t, id = r.item, name = RW.ItemName(r.item), typeText = tt ~= "" and tt or nil, wrap = true }
    end
    for _, e in ipairs(res.quests) do
      local q = ns.Quest_Get(e.qid)
      local label = ns.Quest_LevelLabel(q and q.lv, ns.Quest_GetTag(e.qid))
      local full = label .. "  " .. ((q and q.n) or "Unnamed quest")
      lines[#lines + 1] = full
      segs[#segs + 1] = { kind = "quest", qid = e.qid, text = "|cffffd100" .. full .. "|r", full = full }
      for i = 1, #e.always do itemSeg(e.always[i]) end
      for i = 1, #e.choice do itemSeg(e.choice[i]) end
    end
    add("")
    add("(item rewards from " .. RW.SOURCE .. ")")
    add("Click a quest to open it. Items: hover for the tooltip, click to pin it, Shift-click to link it in chat, Ctrl-click to try it on, right-click to share.")
  end
  Q.dBodyText = table.concat(lines, "\n")
  Q.dSegments = segs
  setScrollText(Q.dBody, Q.dBodyText)
  if Q.paintLinkBtn then Q.paintLinkBtn() end
end

local function paintDetail()
  if not Q.dTitle then return end
  if Q.missingView and ns.QP then paintMissing(); return end
  -- Fresh objective plan each paint (live progress may have changed).
  Q.questPlan = nil
  if selectedId then spawnsReady() end
  local q = selectedId and ns.Quest_Get(selectedId)
  if not q then
    Q.dTitle:SetText("Select a quest")
    Q.dMeta:SetText("")
    Q.dSegments = nil
    Q.dBodyText = ""
    setScrollText(Q.dBody, "")
    if Q.paintLinkBtn then Q.paintLinkBtn() end
    return
  end
  local tagId = ns.Quest_GetTag(selectedId, true)
  local label = ns.Quest_LevelLabel(q.lv, tagId)
  Q.dTitle:SetText(label .. "  " .. (q.n or "Unnamed quest"))
  local st = ns.Quest_ViewStatus(selectedId)
  local stLabel = (st == "completed" and "Completed")
    or (st == "inlog" and "In the quest log")
    or "Remaining"
  local req = q.rl and ("  requires " .. tostring(q.rl)) or ""
  Q.dMeta:SetText("ID " .. selectedId .. "   " .. stLabel .. req)

  local lines = {}
  local segs = {}
  local nItems = 0
  local function add(s)
    lines[#lines + 1] = s
    local last = segs[#segs]
    if last and last.kind == "text" then last.lines[#last.lines + 1] = s
    else segs[#segs + 1] = { kind = "text", lines = { s } } end
  end
  -- 0.4.0: a line for an item with a known item number is an item row.
  local function addItem(s, id, name, typeText)
    id = tonumber(id)
    if not id or id <= 0 or id ~= math.floor(id) then add(s) return end
    lines[#lines + 1] = s
    segs[#segs + 1] = { kind = "item", text = s, id = id, name = name, typeText = typeText }
    nItems = nItems + 1
  end

  -- Pickup / turn-in
  -- 0.3.41: when the window has no room for the chain pane (stacked map
  -- layout, or a pane shorter than 3 step rows), the whole chain is listed
  -- first in the quest text instead, in the same colors, so it is never hidden.
  Q.chainInDetail = (Q.chainVisible or 0) < 3
  if Q.chainInDetail and ns.Quests_ChainTextLines then
    local cl = ns.Quests_ChainTextLines()
    for i = 1, #cl do add(cl[i]) end
    if #cl > 0 then add("") end
  end
  -- 0.3.45 (Tim pt6811u): where this quest sits in its chain (step N of X, previous / next) and what
  -- reputation it needs, read from QuestDB (q.ps / q.pg / q.nx / q.ch, q.mr / q.xr, q.sf, q.ex).
  for _, l in ipairs(ns.Quests_ChainRepLines and ns.Quests_ChainRepLines(selectedId, q) or {}) do add(l) end
  do -- 0.3.47: which wing of a multi-wing instance (QuestWings.lua)
    local wl = ns.Quest_WingLine and ns.Quest_WingLine(selectedId)
    if wl then add(wl); add("") end
  end
  add("Pickup / turn-in")
  local function place(p, kind)
    if ns.Quest_PlaceLine then
      add("  " .. ns.Quest_PlaceLine(kind, p, q))
      return
    end
    if type(p) ~= "table" then
      add("  " .. kind .. ": unknown")
      return
    end
    local who = p[3] or "unknown"
    local zone = ns.Quest_ZoneName(p[7] or p[4] or q.z, p[7] and "area" or "map")
    local xy = (p[5] and p[6]) and string.format(" (%.1f, %.1f)", p[5], p[6]) or ""
    add("  " .. kind .. ": " .. who .. "  ·  " .. zone .. xy)
  end
  place(q.s, "Pickup")
  place(q.e, "Turn-in")
  add("")


  -- Objectives
  add("Objectives")
  local live = ns.Quest_LiveObjectives(selectedId)
  local static = ns.Quest_StaticObjectives(q)
  if live then
    if ns.Quest_MatchLiveItems then ns.Quest_MatchLiveItems(live, static) end
    for i = 1, #live do
      local o = live[i]
      local t = o.text or "Objective"
      if o.fulfilled and o.required then
        t = t .. string.format("  %d/%d", o.fulfilled, o.required)
      end
      if o.itemId then
        local nm
        for j = 1, #static do if static[j].itemId == o.itemId then nm = static[j].itemName end end
        addItem("  " .. t, o.itemId, nm or o.text, "Quest objective")
      else
        add("  " .. t)
      end
    end
  elseif #static > 0 then
    for i = 1, #static do
      local o = static[i]
      local t = o.text or "Objective"
      if o.required then t = t .. "  x" .. tostring(o.required) end
      if o.itemId then
        addItem("  " .. t, o.itemId, o.itemName or o.text, "Quest objective")
      else
        add("  " .. t)
      end
    end
  else
    add("  No objectives listed.")
  end
  if live then
    add("  (live progress from the quest log)")
  end
  add("")

  -- 0.3.41: where each objective is (zone + coordinates), from the same plan
  -- that puts the objective pins and shaded areas on the Notes map.
  add("Where to go")
  if not (ns.QW and ns.QW.SpawnData()) then
    local where = notReadyText(
      "Objective locations load out of combat; select the quest again after the fight.",
      spawnErr, "Spawn data did not load.")
    add("  " .. where)
  else
    local plan = Q.questPlan
    if not plan or plan.qid ~= selectedId then
      local liveObj = ns.Quest_IsOnLog(selectedId) and ns.Quest_LiveObjectives(selectedId) or nil
      plan = ns.QS.PlanQuest(q, selectedId, liveObj, preferAreas())
      plan.qid = selectedId
      Q.questPlan = plan
    end
    if #plan.where == 0 then
      add("  No objective locations in the quest database (" .. ns.QS.SOURCE .. ").")
    else
      for i = 1, #plan.where do
        local wl = plan.where[i]
        add("  " .. (wl.label or "Objective") .. ":  " .. ns.QS.FormatLoc(wl.loc))
      end
      add("  Red dots and shaded areas on the Notes map mark these spawns.")
    end
  end
  add("")

  -- Rewards (0.4.1: an unfinished quest says so, its reward items follow as item rows)
  add(st ~= "completed" and ("Rewards  (not done yet" .. (Q.viewChar and (" by " .. charLabel(Q.viewChar)) or "") .. ")") or "Rewards")
  if q.xp then
    add("  " .. tostring(q.xp) .. " XP  (from the quest database)")
  else
    add("  XP is not in the quest database.")
  end
  if type(q.rp) == "table" then
    for i = 1, #q.rp do
      local row = q.rp[i]
      if type(row) == "table" then
        -- 0.9.0: rg = the game's own numbers (Tim's client cache, build 71309); a loss reads "lowers ... by -500".
        local amt = tonumber(row[2])
        local src = q.rg and "  (the game's own number)" or "  (from the quest database)"
        -- 0.9.1 (Claude's 0.9.0 review, quest 97169): a reward the quest's side cannot earn keeps its number and says so.
        local unearn = ns.RL and ns.RL.UnearnNote and ns.RL.UnearnNote(q, row[1])
        if unearn then src = src .. "  (" .. unearn .. ")" end
        if amt and amt < 0 then
          add("  Lowers " .. ns.Quest_FactionName(row[1]) .. " by " .. tostring(amt) .. src)
        else
          add("  " .. ((amt and amt > 0) and ("+" .. tostring(amt)) or tostring(row[2] or "?")) .. " " .. ns.Quest_FactionName(row[1]) .. src)
        end
      end
    end
  end
  -- Money / items: only via game API, marked otherwise.
  local moneyLine, itemLines, moneyKnown = nil, {}, false
  if GetQuestLogRewardMoney and ns.Quest_IsOnLog(selectedId) then
    local ok, copper = pcall(GetQuestLogRewardMoney)
    if ok and type(copper) == "number" and copper > 0 then
      moneyLine = "  " .. tostring(copper) .. " copper  (from the game API, this character's log)"
      moneyKnown = true
    end
  end
  if not moneyKnown then
    add("  Money: not in the quest database; shown only when the game API returns it (unconfirmed off the log).")
  else
    add(moneyLine)
  end
  if GetNumQuestLogRewards and ns.Quest_IsOnLog(selectedId) then
    local ok, n = pcall(GetNumQuestLogRewards)
    n = ok and tonumber(n) or 0
    for i = 1, n do
      if GetQuestLogRewardInfo then
        local ok2, name, _, num = pcall(GetQuestLogRewardInfo, i)
        if ok2 and type(name) == "string" then
          itemLines[#itemLines + 1] = "  " .. name .. (num and num > 1 and (" x" .. num) or "") .. "  (from the game API)"
        end
      end
    end
  end
  -- 0.3.42 (Tim t6688u): reward items from the Forever reward data for
  -- every quest, not only while it is in the log.
  local RW = ns.RW
  local rr = (RW and rewardsReady()) and RW.QuestRewards(selectedId) or nil
  local unknownLine = rr and (rr.unknown or 0) > 0 and ("  " .. rr.unknown .. " more item" .. (rr.unknown == 1 and "" or "s")
    .. " on Wowhead's list for this quest " .. (rr.unknown == 1 and "is" or "are") .. " not in the Forever item data, so not shown.") or nil
  if rr and rr.covered then
    if #rr.always == 0 and #rr.choice == 0 then
      add(unknownLine or ("  No item rewards  (" .. RW.SOURCE .. ")"))
    else
      local bisSet = (rwCls and rwSpec and ns.BIS_IsLoaded and ns.BIS_IsLoaded() and ns.BIS_SpecItemLevels)
        and ns.BIS_SpecItemLevels(rwCls .. ":" .. rwSpec) or nil
      local function itemLine(e)
        local it = RW.Item(e.id)
        local t = "    " .. RW.ColoredName(e.id) .. ((e.n or 1) > 1 and (" x" .. e.n) or "")
        local tt = it and RW.TypeText(it) or ""
        if tt ~= "" then t = t .. "  ·  " .. tt end
        local lv = bisSet and bisSet[e.id]
        if lv then t = t .. "  ·  |cff66e066" .. RW.BisLevelsText(lv) .. " (" .. clsLabel(rwCls) .. " " .. rwSpecLabel() .. ")|r" end
        return t
      end
      local function addRewardItem(e)
        local it = RW.Item(e.id)
        addItem(itemLine(e), e.id, RW.ItemName and RW.ItemName(e.id) or RW.ColoredName(e.id), it and RW.TypeText(it) or nil)
      end
      if #rr.always > 0 then
        add("  You receive:")
        for i = 1, #rr.always do addRewardItem(rr.always[i]) end
      end
      if #rr.choice > 0 then
        add("  Choose one of:")
        for i = 1, #rr.choice do addRewardItem(rr.choice[i]) end
      end
      if unknownLine then add(unknownLine) end
      add("  (item rewards from " .. RW.SOURCE .. ")")
    end
  elseif #itemLines > 0 then
    for i = 1, #itemLines do add(itemLines[i]) end
  elseif RW and not RW.IsLoaded() then
    local rewardWhy = notReadyText(
      "the reward data loads out of combat; select the quest again after the fight.",
      rwErr, "reward data did not load.")
    add("  Item rewards: " .. rewardWhy)
  else
    add("  Item rewards: this quest is not in the Forever reward data (" .. ((RW and RW.SOURCE) or "Wowhead Forever") .. ").")
  end
  add("")
  if nItems > 0 then
    add("Items: hover for the tooltip, click to pin it, Shift-click to link it in chat, Ctrl-click to try it on, right-click to share.")
  end

  -- Chain is drawn as clickable buttons, not in this body.
  Q.dBodyText = table.concat(lines, "\n")
  Q.dSegments = segs
  setScrollText(Q.dBody, Q.dBodyText)

  if Q.paintLinkBtn then Q.paintLinkBtn() end

  refreshMapPins()
  ns.Quests_PaintChain()
end

-- 0.3.41 (Tim t6665u): the whole chain, every time. Colors: completed =
-- green, currently on (in the log, or the next step you can take) =
-- yellow, upcoming = gray. The selected step gets a marker and a lit
-- background; its text keeps its status color. Clicking a step inside the
-- chain keeps the chain (Q.chainAnchor); long chains scroll.
ns.QUEST_CHAIN_COLORS = {
  done = { 0.40, 0.90, 0.40 },
  current = { 1.00, 0.86, 0.20 },
  upcoming = { 0.62, 0.62, 0.62 },
}
ns.QUEST_CHAIN_WORDS = { done = "Completed", current = "Currently on", upcoming = "Upcoming" }
ns.QUEST_CHAIN_ROW_H = 18

local function chainKeyText()
  local function c(state, word)
    local col = ns.QUEST_CHAIN_COLORS[state]
    return string.format("|cff%02x%02x%02x%s|r", math.floor(col[1] * 255 + 0.5), math.floor(col[2] * 255 + 0.5), math.floor(col[3] * 255 + 0.5), word)
  end
  return c("done", "Done") .. "  " .. c("current", "Current") .. "  " .. c("upcoming", "Upcoming")
end
ns.Quests_ChainKeyText = chainKeyText

function ns.Quests_ChainData()
  return Q.chainData, Q.chainOffset or 0, Q.chainVisible or 0
end

local function chainCompute()
  if not selectedId then return { list = {}, total = 0 } end
  local anchor = Q.chainAnchor
  if anchor and Q.chainData and Q.chainData.anchor == anchor then
    -- Keep the chain shown when the selected quest is one of its steps.
    for i = 1, #Q.chainData.list do
      if Q.chainData.list[i].id == selectedId then return Q.chainData end
    end
  end
  local r = ns.Quest_FullChain(selectedId, playerOpts())
  r.anchor = selectedId
  Q.chainAnchor = selectedId
  Q.chainOffset = nil
  return r
end

function ns.Quests_PaintChain()
  if not Q.chainRows then return end
  local chain = chainCompute()
  Q.chainData = chain
  local list = chain.list or {}
  local total = #list
  local vis = Q.chainVisible or #Q.chainRows
  if vis > #Q.chainRows then vis = #Q.chainRows end
  local maxOff = math.max(0, total - vis)
  -- Scroll the selected step into view (once per selection).
  if Q.chainScrolledFor ~= selectedId then
    Q.chainScrolledFor = selectedId
    for i = 1, total do
      if list[i].id == selectedId then
        local off = Q.chainOffset or 0
        if i <= off then off = i - 1 elseif i > off + vis then off = i - vis end
        Q.chainOffset = off
        break
      end
    end
  end
  local off = Q.chainOffset or 0
  if off > maxOff then off = maxOff end
  if off < 0 then off = 0 end
  Q.chainOffset = off
  if Q.chainTitle then
    Q.chainTitle:SetText(total > 0 and ("Quest chain (" .. total .. ")") or "Quest chain")
  end
  if Q.chainHint then
    Q.chainHint:SetText(vis > 0 and chainKeyText() or "Whole chain is in the quest text")
  end
  for i = 1, #Q.chainRows do
    local b = Q.chainRows[i]
    local idx = off + i
    local rec = (i <= vis) and list[idx] or nil
    if rec then
      local q = ns.Quest_Get(rec.id)
      local name = q and q.n or "Unnamed quest"
      local tagId = ns.Quest_GetTag(rec.id)
      local label = ns.Quest_LevelLabel(q and q.lv or 0, tagId)
      local state = ns.Quest_ChainState(rec.id, chain.deps and chain.deps[rec.id])
      rec.state = state
      local col = ns.QUEST_CHAIN_COLORS[state]
      local sel = rec.id == selectedId
      local unc = ns.Quest_IsAttuneUnconfirmed(rec.id) and "  UNCONFIRMED" or ""
      b.txt:SetText((sel and "> " or "") .. idx .. " of " .. total .. "  " .. label .. "  " .. name .. unc)
      b.txt:SetTextColor(col[1], col[2], col[3])
      if sel then
        fill(b.bg, 0.30, 0.30, 0.38, 0.95)
        if b.mark then b.mark:Show() end
      else
        fill(b.bg, 0.06, 0.06, 0.08, 0.35)
        if b.mark then b.mark:Hide() end
      end
      b.qid = rec.id
      b.fpnRec = rec
      b.fpnFull = idx .. " of " .. total .. "  " .. label .. "  " .. name
      b:Show()
    else
      b.qid = nil
      b.fpnRec = nil
      b:Hide()
    end
  end
  if Q.chainSlider then
    if maxOff > 0 and vis > 0 then
      Q.chainSlider:SetMinMaxValues(0, maxOff)
      Q.chainSlider:SetValue(off)
      Q.chainSlider:Show()
    else
      Q.chainSlider:Hide()
    end
  end
  if Q.chainMore then
    local extra = {}
    if chain.hubSkipped and chain.hubSkipped > 0 then extra[#extra + 1] = "+" .. chain.hubSkipped .. (chain.hubSkipped == 1 and " side quest not listed" or " side quests not listed") end
    if chain.capped then extra[#extra + 1] = "first " .. total .. " shown" end
    Q.chainMore:SetText(table.concat(extra, "; "))
  end
end

-- 0.3.45: chain position and reputation lines for the quest text (pure on QuestLogic; the kit reads them).
local function qname(id)
  local q = ns.Quest_Get(id)
  return (q and q.n) or ("quest " .. tostring(id))
end
local function nameList(ids, joiner, cap)
  local t = {}
  cap = cap or 6
  for i = 1, math.min(#ids, cap) do t[#t + 1] = qname(ids[i]) end
  local s = table.concat(t, joiner or ", ")
  if #ids > cap then s = s .. " +" .. (#ids - cap) .. " more" end
  return s
end
function ns.Quests_ChainRepLines(id, q)
  local out = {}
  q = q or ns.Quest_Get(id)
  if not q then return out end
  local chain = chainCompute and selectedId == id and chainCompute() or ns.Quest_FullChain(id, playerOpts())
  local cs = ns.Quest_ChainStep and ns.Quest_ChainStep(id, playerOpts(), chain)
  if cs then
    out[#out + 1] = string.format("Chain: step %d of %d", cs.step, cs.total)
    if #cs.prev > 0 then
      out[#out + 1] = "  Previous: " .. nameList(cs.prev, cs.prevAll and " and " or " or ")
    else
      out[#out + 1] = "  Previous: none (this quest starts the chain)"
    end
    if #cs.next > 0 then
      out[#out + 1] = "  Next: " .. nameList(cs.next, ", ")
    else
      out[#out + 1] = "  Next: none (last step)"
    end
  end
  for _, l in ipairs(ns.Quest_RepLines and ns.Quest_RepLines(q) or {}) do out[#out + 1] = l end
  if type(q.sf) == "number" and q.sf % 2 == 1 then out[#out + 1] = "Repeatable" end
  if type(q.ex) == "table" and #q.ex > 0 then
    out[#out + 1] = "Can't be done with: " .. nameList(q.ex, ", ")
  end
  if #out > 0 then out[#out + 1] = "" end
  return out
end

-- The whole chain as text lines for the quest text (small windows).
function ns.Quests_ChainTextLines()
  if not selectedId then return {} end
  local chain = chainCompute()
  Q.chainData = chain
  local list = chain.list or {}
  local total = #list
  if total <= 1 then return {} end
  local out = { "Quest chain (" .. total .. ")   " .. chainKeyText() }
  for i = 1, total do
    local rec = list[i]
    local q = ns.Quest_Get(rec.id)
    local name = q and q.n or "Unnamed quest"
    local label = ns.Quest_LevelLabel(q and q.lv or 0, ns.Quest_GetTag(rec.id))
    local state = ns.Quest_ChainState(rec.id, chain.deps and chain.deps[rec.id])
    local col = ns.QUEST_CHAIN_COLORS[state]
    local sel = rec.id == selectedId
    out[#out + 1] = string.format("|cff%02x%02x%02x%s%d of %d  %s  %s%s|r",
      math.floor(col[1] * 255 + 0.5), math.floor(col[2] * 255 + 0.5), math.floor(col[3] * 255 + 0.5),
      sel and "  > " or "    ", i, total, label, name, sel and "  (selected)" or "")
  end
  local extra = {}
  if chain.hubSkipped and chain.hubSkipped > 0 then extra[#extra + 1] = "+" .. chain.hubSkipped .. (chain.hubSkipped == 1 and " side quest not listed" or " side quests not listed") end
  if chain.capped then extra[#extra + 1] = "first " .. total .. " shown" end
  if #extra > 0 then out[#out + 1] = "    " .. table.concat(extra, "; ") end
  return out
end

-- Width a font string needs for a text (sets the text; the caller sets the final one).
local function fitWidth(fs, t)
  fs:SetText(t or "")
  if t == nil or t == "" then return 0 end
  return tonumber(fs.GetStringWidth and fs:GetStringWidth()) or 0
end

-- 0.4.1: header, Missing rewards and Character rows reserve only their tag's width (quest rows keep 52 px).
-- 0.9.0: the longest start of a text that fits w px, ending in "…" (never cut mid-letter). Used only when even the
-- shortest wording does not fit (hover has the full text).
local function trimFit(fs, t, w)
  t = tostring(t or "")
  if fitWidth(fs, t) <= w then return t end
  local cut = t
  while #cut > 1 do
    cut = cut:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
    cut = cut:gsub("%s+$", "")
    if fitWidth(fs, cut .. "…") <= w then return cut .. "…" end
  end
  return "…"
end
Q.trimFit = trimFit

-- 0.20.12: Track in note dropdown. Own frames only (no UIDropDownMenu).
-- The zone headers already draw ▾ in this font path. Check marks use the
-- built-in checkbox texture.
Q.TRACK_ARROW = " ▾"
Q.TRACK_DROP_NAME = "ForeverPriceNotesQuestTrackDrop"
Q.TRACK_DROP_ROW_H = 18
Q.TRACK_DROP_ROWS = 12
Q.TRACK_TIP = "Pick a note to track this quest in. Checked notes already track it."

local function trimDots(fs, t, w)
  t = tostring(t or "")
  if not fs or w <= 0 then return t end
  if fitWidth(fs, t) <= w then return t end
  local cut = t
  while #cut > 1 do
    cut = cut:gsub("[%z\1-\127\194-\244][\128-\191]*$", "")
    cut = cut:gsub("%s+$", "")
    if fitWidth(fs, cut .. "...") <= w then return cut .. "..." end
  end
  return "..."
end

function Q.linkedTabsForQuest(questId)
  local db = getDB()
  local out = {}
  if not db or type(db.tabs) ~= "table" or not questId then return out end
  for i = 1, #db.tabs do
    local tab = db.tabs[i]
    local ids = ns.Quest_LinkedIds(db, tab.id)
    for j = 1, #ids do
      if ids[j] == questId then
        out[#out + 1] = tab
        break
      end
    end
  end
  return out
end

function Q.linkLabelFull()
  local arrow = Q.TRACK_ARROW or " ▾"
  if not selectedId then return "Track in note" .. arrow end
  local linked = Q.linkedTabsForQuest(selectedId)
  if #linked == 0 then return "Track in note" .. arrow end
  if #linked == 1 then return "Tracked in " .. (linked[1].name or "note") .. arrow end
  return "Tracked in " .. tostring(#linked) .. " notes" .. arrow
end

function Q.paintLinkBtn()
  if not Q.linkBtn then return end
  local full = Q.linkLabelFull()
  Q.linkBtnFull = full
  local labelShown = full
  local w = tonumber(Q.linkBtn.GetWidth and Q.linkBtn:GetWidth()) or 0
  if Q.linkMeasure and w > 20 then
    local avail = w - 16
    if fitWidth(Q.linkMeasure, full) > avail then
      local arrow = Q.TRACK_ARROW or " ▾"
      local arrowW = fitWidth(Q.linkMeasure, arrow)
      local body = full
      if arrow ~= "" and full:sub(-#arrow) == arrow then
        body = full:sub(1, #full - #arrow)
      end
      local bodyW = avail - arrowW
      if bodyW < 1 then bodyW = 1 end
      labelShown = trimDots(Q.linkMeasure, body, bodyW) .. arrow
    end
  end
  Q.linkBtn:SetText(labelShown)
  Q.linkBtnShown = labelShown
end

function Q.closeTrackDrop()
  local d = Q.trackDrop
  if d and d.IsShown and d:IsShown() then d:Hide() end
  if d then d.owner = nil end
end
ns.Quests_CloseTrackDrop = Q.closeTrackDrop

local function afterTrackChange()
  paintDetail()
  if ns.Linked_Refresh then ns.Linked_Refresh() end
  if api.layout then api.layout() end
end

function Q.trackQuestInTab(tab, questId)
  local db = getDB()
  questId = tonumber(questId) or selectedId
  if not tab or not questId then return end
  local ok, err = ns.Quest_LinkToNote(db, tab.id, questId)
  if not ok then
    say(err or "Could not track that quest.")
    return
  end
  say("Tracking in " .. (tab.name or "the note") .. ": kills and items show under the note.")
  afterTrackChange()
end

function Q.untrackQuestFromTab(tab)
  local db = getDB()
  if not tab or not selectedId then return end
  local linked = false
  local ids = ns.Quest_LinkedIds(db, tab.id)
  for i = 1, #ids do if ids[i] == selectedId then linked = true break end end
  local result = ns.Quest_UnlinkFromNote(db, tab.id, selectedId)
  if not result or not linked then
    say("Nothing changed.")
    return
  end
  say("Stopped tracking in " .. (tab.name or "the note") .. ".")
  afterTrackChange()
end

function Q.promptNewTrackTab()
  local captured = selectedId
  Q.closeTrackDrop()
  if not captured then return end
  local prompt = api.promptForName
  if type(prompt) ~= "function" then return end
  prompt("Enter a name for the new tab:", "", function(text)
    local clean = ns.trim and ns.trim(text or "") or tostring(text or ""):match("^%s*(.-)%s*$") or ""
    if clean == "" then return end
    local create = api.createTabKeepView
    if type(create) ~= "function" then return end
    local tab = create(text)
    if not tab then return end
    if not (ns.Quest_Get and ns.Quest_Get(captured)) then
      say("That quest is no longer available, so it was not tracked.")
      return
    end
    Q.trackQuestInTab(tab, captured)
  end)
end

function Q.paintTrackDrop()
  local d = Q.trackDrop
  if not d then return end
  local list = d.list or {}
  local vis = d.visible or Q.TRACK_DROP_ROWS
  local maxOff = math.max(0, #list - vis)
  if d.offset > maxOff then d.offset = maxOff end
  if d.offset < 0 then d.offset = 0 end
  for i = 1, Q.TRACK_DROP_ROWS do
    local b = d.items[i]
    local e = (i <= vis) and list[d.offset + i] or nil
    if not e then
      b:Hide()
    else
      b:Show()
      b.fpnEntry = e
      b.fpnTabId = e.tabId
      b.fpnChecked = e.checked and true or false
      b.fpnNew = e.kind == "new"
      local name = e.kind == "new" and "New…" or (e.name or "note")
      local w = (tonumber(b:GetWidth()) or 0) - 28
      if w > 0 then name = trimDots(b.txt, name, w) end
      b.txt:SetText(name)
      b.fpnFullName = e.kind == "new" and "New…" or (e.name or "note")
      if e.checked then
        if b.check then b.check:Show() end
        b.txt:SetTextColor(1, 0.86, 0.36)
      else
        if b.check then b.check:Hide() end
        b.txt:SetTextColor(0.92, 0.92, 0.92)
      end
    end
  end
  if d.slider then
    d.slider:SetMinMaxValues(0, maxOff)
    d.slider:SetValue(d.offset)
    if maxOff > 0 then d.slider:Show() else d.slider:Hide() end
  end
end

function Q.trackDropList()
  local db = getDB()
  local list = {}
  if db and type(db.tabs) == "table" then
    for i = 1, #db.tabs do
      local tab = db.tabs[i]
      local checked = false
      if selectedId then
        local ids = ns.Quest_LinkedIds(db, tab.id)
        for j = 1, #ids do if ids[j] == selectedId then checked = true break end end
      end
      list[#list + 1] = { kind = "tab", tabId = tab.id, name = tab.name or "note", checked = checked }
    end
  end
  list[#list + 1] = { kind = "new", name = "New…" }
  return list
end

function Q.openTrackDrop(owner)
  local win = Q.win
  if not win then return end
  local d = Q.trackDrop
  if d and d:IsShown() then Q.closeTrackDrop() return end
  if not selectedId then
    say("Select a quest first, then pick a note to track it in.")
    return
  end
  if not d then
    d = CreateFrame("Frame", Q.TRACK_DROP_NAME, win)
    d:SetFrameStrata("FULLSCREEN_DIALOG")
    d:EnableMouse(true)
    local bg = d:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(d)
    fill(bg, 0.06, 0.07, 0.10, 0.98)
    d.items = {}
    d.offset = 0
    for i = 1, Q.TRACK_DROP_ROWS do
      local b = CreateFrame("Button", nil, d)
      b:SetHeight(Q.TRACK_DROP_ROW_H)
      local t = b:CreateTexture(nil, "BACKGROUND")
      t:SetAllPoints(b)
      b.bgTex = t
      fill(t, 0.08, 0.09, 0.13, 1)
      local hl = b:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(b)
      fill(hl, 1, 1, 1, 0.12)
      local ck = b:CreateTexture(nil, "OVERLAY")
      -- Row height is 18, so a 14 px check fits without covering the name.
      ck:SetSize(14, 14)
      ck:SetPoint("LEFT", b, "LEFT", 3, 0)
      if ck.SetTexture then pcall(ck.SetTexture, ck, "Interface\\Buttons\\UI-CheckBox-Check") end
      ck:Hide()
      b.check = ck
      local fs = mkFs(b, "GameFontHighlightSmall")
      fs:SetPoint("LEFT", b, "LEFT", 20, 0)
      fs:SetPoint("RIGHT", b, "RIGHT", -6, 0)
      if fs.SetWordWrap then fs:SetWordWrap(false) end
      b.txt = fs
      b:SetScript("OnClick", function(self)
        local e = self.fpnEntry
        if not e then return end
        Q.closeTrackDrop()
        if e.kind == "new" then
          Q.promptNewTrackTab()
          return
        end
        local db = getDB()
        local tab = db and ns.getTab(db, e.tabId)
        if not tab then return end
        if e.checked then Q.untrackQuestFromTab(tab) else Q.trackQuestInTab(tab) end
      end)
      b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetText then GameTooltip:SetText(self.fpnFullName or "") end
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
      d.items[i] = b
    end
    d:EnableMouseWheel(true)
    d:SetScript("OnMouseWheel", function(self, delta)
      self.offset = self.offset - (delta or 0) * 3
      Q.paintTrackDrop()
    end)
    local sl = CreateFrame("Slider", nil, d)
    sl:SetOrientation("VERTICAL")
    sl:SetWidth(8)
    sl:SetPoint("TOPRIGHT", d, "TOPRIGHT", -2, -2)
    sl:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -2, 2)
    local th = sl:CreateTexture(nil, "OVERLAY")
    fill(th, 0.6, 0.6, 0.6, 0.8)
    th:SetSize(6, 24)
    sl:SetThumbTexture(th)
    sl:SetValueStep(1)
    sl:SetScript("OnValueChanged", function(_, v)
      v = math.floor((tonumber(v) or 0) + 0.5)
      if v ~= d.offset then d.offset = v; Q.paintTrackDrop() end
    end)
    d.slider = sl
    d:SetScript("OnShow", function(self)
      if self.RegisterEvent then pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end
      if ns.SpecialFrames_HoldNotes then ns.SpecialFrames_HoldNotes(Q.TRACK_DROP_NAME) end
    end)
    d:SetScript("OnHide", function(self)
      if self.UnregisterEvent then pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end
      if ns.SpecialFrames_ReleaseNotes then ns.SpecialFrames_ReleaseNotes(Q.TRACK_DROP_NAME) end
    end)
    d:SetScript("OnEvent", function(self, event)
      if event ~= "GLOBAL_MOUSE_DOWN" then return end
      if self.IsMouseOver and self:IsMouseOver() then return end
      if self.owner and self.owner.IsMouseOver and self.owner:IsMouseOver() then return end
      Q.closeTrackDrop()
    end)
    d:Hide()
    Q.trackDrop = d
    if ns.SpecialFrames_Append then ns.SpecialFrames_Append(Q.TRACK_DROP_NAME) end
  end
  local list = Q.trackDropList()
  d.list = list
  local ww = tonumber(win.GetWidth and win:GetWidth()) or 720
  local wh = tonumber(win.GetHeight and win:GetHeight()) or 440
  local r = Q.lastPlanBy and Q.lastPlanBy.linkBtn
  local w = math.min(math.max(160, r and r.w or 160), ww - 16)
  local x = r and r.x or 12
  if x + w > ww - 4 then x = math.max(4, ww - 4 - w) end
  local y = r and (r.y + r.h + 2) or 120
  local rowH = Q.TRACK_DROP_ROW_H
  local rows = math.min(Q.TRACK_DROP_ROWS, #list, math.max(2, math.floor((wh - y - 8) / rowH)))
  if y + rows * rowH + 4 > wh - 4 then
    rows = math.min(Q.TRACK_DROP_ROWS, #list, math.max(2, math.floor(((r and r.y or y) - 8) / rowH)))
    y = math.max(4, (r and r.y or y) - 2 - rows * rowH - 4)
  end
  if y < 4 then y = 4 end
  if y + rows * rowH + 4 > wh - 4 then
    rows = math.max(1, math.floor((wh - 8 - y) / rowH))
  end
  for i = 1, Q.TRACK_DROP_ROWS do
    local b = d.items[i]
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", d, "TOPLEFT", 2, -2 - (i - 1) * rowH)
    b:SetWidth(w - 14)
  end
  d.visible = rows
  d:SetWidth(w)
  d:SetHeight(rows * rowH + 4)
  d:ClearAllPoints()
  d:SetPoint("TOPLEFT", win, "TOPLEFT", x, -y)
  d.rect = { x = x, y = y, w = w, h = rows * rowH + 4 }
  d.owner = owner
  d.offset = 0
  d:Show()
  if ns.RaiseMenu then ns.RaiseMenu(d) end
  Q.paintTrackDrop()
end

function ns.Quests_TrackDropForTest()
  local d = Q.trackDrop
  if not (d and d.IsShown and d:IsShown()) then return nil end
  local items = {}
  local vis = d.visible or 0
  for i = 1, vis do
    local e = d.list and d.list[(d.offset or 0) + i]
    if e then
      items[#items + 1] = {
        kind = e.kind, tabId = e.tabId, name = e.name, checked = e.checked and true or false,
        shown = d.items[i] and d.items[i].txt and d.items[i].txt:GetText() or e.name,
      }
    end
  end
  return {
    rect = d.rect, items = items, list = d.list, offset = d.offset or 0,
    visible = vis, slider = d.slider and d.slider:IsShown() or false,
    frame = d, button = Q.linkBtn,
  }
end

function ns.Quests_LinkBtnForTest()
  return {
    button = Q.linkBtn,
    text = Q.linkBtn and Q.linkBtn.GetText and Q.linkBtn:GetText() or "",
    full = Q.linkBtnFull,
    shown = Q.linkBtnShown,
  }
end

function ns.Quests_SelectForTest(id)
  if Q.selectQuest then Q.selectQuest(id) end
end

function ns.Quests_TrackDropClickForTest(i)
  local d = Q.trackDrop
  if not (d and d.items and d.items[i]) then return false end
  d.items[i]:Click()
  return true
end

local function headInset(subW)
  if (subW or 0) <= 0 then return 6 end
  return math.ceil(subW) + 10
end
local function isHeadRow(rec) return rec.kind == "zone" or rec.kind == "missing" or rec.kind == "alt" end

local function RWFilterOn()
  return ns.RW and ns.RW.FilterActive(rwFilters()) or false
end

-- 0.4.1: next / previous saved character for the quest list.
local function stepChar(dir)
  local chars = charList()
  if #chars < 2 then return end
  local cur = Q.viewChar or myCharKey()
  local idx = 1
  for i = 1, #chars do if chars[i].key == cur then idx = i end end
  idx = ((idx - 1 + dir) % #chars) + 1
  local k = chars[idx].key
  Q.viewChar = (k ~= myCharKey()) and k or nil
  listOffset = 0
  refreshList()
  paintDetail()
end
Q.stepChar = stepChar

local function openMissing(rec)
  if ns.RW and ns.RW.RetryMissingLoad then ns.RW.RetryMissingLoad() end
  rewardsReady()
  Q.missingView = { key = rec.key, title = rec.title, gids = rec.gids }
  paintDetail()
  ns.Quests_PaintList()
end

function ns.Quests_PaintList()
  if not Q.rows then return end
  local cap = visibleCap()
  local n = #listRows
  local maxOff = math.max(0, n - cap)
  if Q.slider then
    Q.slider:SetMinMaxValues(0, maxOff)
    Q.slider:SetValue(listOffset)
  end
  if Q.countFs then
    local shownN, seen = 0, {}
    local searching = not (ns.SearchIsEmpty and ns.SearchIsEmpty(searchText)) and searchText ~= ""
    for i = 1, n do
      if listRows[i].kind == "quest" and listRows[i].id then -- 0.10.0: a Tier 0.5 step with no quest data has no id
        if searching then
          -- 0.20.8: while searching, "N shown" equals the quest rows listed.
          shownN = shownN + 1
        elseif not seen[listRows[i].id] then
          seen[listRows[i].id] = true
          shownN = shownN + 1
        end
      end
    end
    local total = ns.Quest_Count()
    local txt = string.format("%d %s  ·  %d in the database", shownN, searching and "rows" or "shown", total)
    if shownN == 0 then
      -- 0.3.48 (Tim): a fresh open has every group closed; "0 shown" read like an empty database.
      local groups = 0
      for i = 1, n do if listRows[i].kind == "zone" then groups = groups + 1 end end
      if groups > 0 then
        txt = string.format("%d %s  ·  %d quests in the database", groups, groups == 1 and "group" or "groups", total)
      end
    end
    if repFid and Q.lastPlan and (Q.lastPlan.repBandLines or 0) == 0 and Q.repLines then
      txt = txt .. "  ·  taller window shows the Rep summary (or hover Rep)"
    elseif repFid then
      txt = txt -- 0.9.0: the reward row is left out while Rep is on (reward filters do not change this list)
    elseif Q.lastPlan and Q.lastPlan.rewardHidden then
      local on = rwFilter.cat ~= "any" or rwFilter.slot or rwFilter.bis
      txt = txt .. (on and "  ·  reward filters on (make the window taller to change them)"
        or "  ·  taller window shows reward filters")
    end
    Q.countFs:SetText(txt)
  end
  for i = 1, cap do
    local b = Q.rows[i]
    local rec = listRows[listOffset + i]
    b.rec = rec
    if not rec then
      b:Hide()
      if b.pin then b.pin:Hide() end
    else
      b:Show()
      b.fpnCountHidden, b.fpnSubFull = nil, nil -- 0.8.0: a reused row never keeps a header's flags
      if rec.kind == "zone" then
        local arrow = rec.open and "▾" or "▸"
        -- 0.3.47: a wing (Lower / Upper Blackrock Spire ...) is indented under its instance.
        local pre = (rec.sub and (rec.rep and "   " or "      ") or "") .. arrow .. "  " -- 0.9.0: Rep zones indent less
        local head = pre .. rec.title .. "  (" .. tostring(rec.count or 0) .. ")"
        if rec.sub then b.txt:SetTextColor(0.88, 0.78, 0.46) else b.txt:SetTextColor(0.95, 0.82, 0.40) end
        -- 0.4.1 (Tim pt7080u): "done / total" on every zone, dungeon and raid header. Layout rule (Dec 4 2026):
        -- the count and the title are never cut or overlapped. Narrower rows first shorten the count ("23/41"),
        -- then drop the old right tag, then the "(n)" after the title. Hover always has the full counts.
        local variants = { { head, rec.right or "" } }
        if rec.total and not rec.cant then
          -- 0.8.0 (Tim 11:50 EST): the header reads "Mount Hyjal (50 / 55)" = done / doable quests in the group
          -- (Can't do is never in it). Narrow rows drop the right tag first, then the counts (hover has them).
          local titles = { rec.title }
          if rec.titles then titles = rec.titles -- 0.9.0: Rep section headers
          elseif rec.group and ns.QG and ns.QG.TITLE_SHORT and ns.QG.TITLE_SHORT[rec.group] then
            titles = ns.QG.TITLE_SHORT[rec.group]
          end
          local cnt = rec.emptyRaid and "(no quest data yet)" or string.format("(%d / %d)", rec.done or 0, rec.total)
          variants = {}
          for _, title in ipairs(titles) do
            local bare = pre .. title
            local headC = bare .. "  " .. cnt
            variants[#variants + 1] = { headC, rec.right or "" }
            variants[#variants + 1] = { headC, "" }
          end
          variants[#variants + 1] = { pre .. titles[#titles], "" }
        elseif rec.cant then
          -- 0.8.0 (Tim 11:50 EST): "Can't do (5)", only its count, no done / total.
          variants = { { head, "" } }
        end
        if rec.titles and not rec.total then
          -- 0.9.0: Rep section headers with no done / total (Repeatable, Event, Can't do) shorten their title
          variants = {}
          for _, title in ipairs(rec.titles) do variants[#variants + 1] = { pre .. title .. "  (" .. tostring(rec.count or 0) .. ")", "" } end
          variants[#variants + 1] = { pre .. rec.titles[#rec.titles], "" }
        end
        local rowW = tonumber(b:GetWidth()) or 0
        local pick = variants[#variants]
        for _, v in ipairs(variants) do
          local sw = fitWidth(b.sub, v[2])
          local hw = fitWidth(b.txt, v[1])
          if rowW <= 0 or hw <= rowW - 4 - headInset(sw) then pick = v break end
        end
        if rec.rep and rowW > 0 and fitWidth(b.txt, pick[1]) > rowW - 4 - headInset(fitWidth(b.sub, pick[2])) then
          -- 0.9.0: a long zone name in a narrow Rep list ends in "…" (hover has it); never drawn past the row
          pick = { trimFit(b.txt, pick[1], rowW - 4 - headInset(fitWidth(b.sub, pick[2]))), pick[2] }
        end
        b.txt:SetText(pick[1])
        b.sub:SetText(pick[2])
        b.fpnSubFull = variants[1][2]
        b.fpnCountHidden = (rec.total and pick[1] == variants[#variants][1] and #variants > 1) and true or nil
        if rec.total and rec.total > 0 and rec.done == rec.total then b.sub:SetTextColor(0.45, 0.85, 0.45)
        else b.sub:SetTextColor(0.65, 0.65, 0.65) end
        fill(b.bg, 0.12, 0.11, 0.08, 0.9)
      elseif rec.kind == "missing" then
        local res = missingFor(rec.key, rec.gids)
        local on = RWFilterOn()
        local vs
        if not res then
          local lab = ns.RW and ns.RW.MissingRewardsCopy and select(1, ns.RW.MissingRewardsCopy())
          vs = { lab or "Missing rewards", "Missing rewards" }
        elseif res.items == 0 then
          vs = { "Missing rewards: none" .. (on and " with these filters" or ""), "Missing rewards: none", "Missing: none" }
        else
          local items = string.format("%d item%s", res.items, res.items == 1 and "" or "s")
          vs = { "Missing rewards: " .. items, "Missing: " .. items, "Missing (" .. res.items .. ")" }
        end
        local rowW = tonumber(b:GetWidth()) or 0
        local pick = { "   " .. vs[#vs], "" }
        for _, tag in ipairs(on and { "filters on", "" } or { "" }) do
          local done = false
          for _, v in ipairs(vs) do
            local sw = fitWidth(b.sub, tag)
            if rowW <= 0 or fitWidth(b.txt, "   " .. v) <= rowW - 4 - headInset(sw) then
              pick = { "   " .. v, tag }; done = true; break
            end
          end
          if done then break end
        end
        b.txt:SetText(pick[1])
        b.txt:SetTextColor(0.55, 0.85, 1)
        b.sub:SetText(pick[2])
        b.sub:SetTextColor(0.65, 0.65, 0.65)
        if Q.missingView and Q.missingView.key == rec.key then fill(b.bg, 0.22, 0.18, 0.08, 0.95)
        else fill(b.bg, 0.06, 0.09, 0.12, 0.6) end
      elseif rec.kind == "alt" then
        local idx, nChars = 1, #rec.chars
        for ci = 1, nChars do if rec.chars[ci].key == (Q.viewChar or myCharKey()) then idx = ci end end
        local c = rec.chars[idx]
        local me = c.key == myCharKey()
        local name = charLabel(c.key)
        local who = me and (name .. " (you)") or name
        local ageT = (not me and c.rec) and ns.QP.AgeText((time and time() or 0) - (c.rec.t or 0)) or nil
        local vs = { "Character: " .. who .. (ageT and ("  ·  " .. ageT) or ""), who .. (ageT and ("  ·  " .. ageT) or ""),
          who .. (ageT and ("  ·  " .. ageT:gsub("^saved ", "")) or ""), who, name, (name:gsub("%-.*$", "")) }
        local rowW = tonumber(b:GetWidth()) or 0
        local pick = { vs[#vs], "" }
        for _, tag in ipairs({ string.format("%d of %d", idx, nChars), "" }) do
          local done = false
          for _, v in ipairs(vs) do
            local sw = fitWidth(b.sub, tag)
            if rowW <= 0 or fitWidth(b.txt, v) <= rowW - 4 - headInset(sw) then pick = { v, tag }; done = true; break end
          end
          if done then break end
        end
        b.txt:SetText(pick[1])
        b.txt:SetTextColor(0.85, 0.75, 1)
        b.sub:SetText(pick[2])
        b.sub:SetTextColor(0.65, 0.65, 0.65)
        fill(b.bg, 0.10, 0.07, 0.14, 0.9)
      elseif rec.kind == "gsum" then
        -- 0.8.0 (mockup 084): "Repeatable 4  ·  Can't do 2" under a closed zone; shortened when narrow.
        local full = "      " .. rec.title
        local rowW = tonumber(b:GetWidth()) or 0
        local pick = full
        if rowW > 0 and fitWidth(b.txt, full) > rowW - 6 then
          local parts = {}
          for _, k in ipairs(ns.QG.ORDER) do
            if rec.groups and rec.groups[k] then
              local ab = ({ needs = "Crafted", repeatable = "Rep", daily = "Daily", event = "Event", cant = "Can't" })[k] or k
              parts[#parts + 1] = ab .. " " .. tostring(rec.groups[k])
            end
          end
          -- 0.8.0 (Tim, formatting rule): never cut off. Try the abbreviated line, then drop the last parts one by one
          -- and mark it with "…" (hover has the full line). The first group alone is tried before the bare mark.
          pick = nil
          for keep = #parts, 1, -1 do
            local line = "      " .. table.concat(parts, " · ", 1, keep) .. (keep < #parts and " …" or "")
            if fitWidth(b.txt, line) <= rowW - 6 then pick = line; break end
          end
          if not pick then pick = "      …" end
        end
        b.txt:SetText(pick)
        b.txt:SetTextColor(0.60, 0.60, 0.60)
        b.sub:SetText("")
        b.fpnSubFull = rec.title
        fill(b.bg, 0.07, 0.07, 0.08, 0.35)
      elseif rec.kind == "tierreward" then
        -- 0.10.0: a Tier 0.5 reward piece under its class step: the item name in its quality color, then the slot
        -- and which spec this variant is for. Narrow rows drop the spec, then the slot (hover has all three variants).
        local nm = "|cff" .. (rec.hex or "ffffff") .. (rec.name or "Item") .. "|r"
        local vs = { "      " .. nm .. "  ·  " .. (rec.slot or "") .. "  ·  " .. (rec.specLabel or ""),
          "      " .. nm .. "  ·  " .. (rec.slot or ""), "      " .. nm }
        local rowW = tonumber(b:GetWidth()) or 0
        local pickT = vs[#vs]
        for _, v in ipairs(vs) do
          if rowW <= 0 or fitWidth(b.txt, v) <= rowW - 10 then pickT = v break end
        end
        b.txt:SetText(pickT)
        b.txt:SetTextColor(0.85, 0.85, 0.85)
        b.sub:SetText("")
        fill(b.bg, 0.07, 0.06, 0.10, 0.35)
      elseif rec.kind == "band" then
        b.txt:SetText(rec.title)
        b.txt:SetTextColor(0.70, 0.70, 0.70)
        b.sub:SetText("")
        fill(b.bg, 0.08, 0.08, 0.09, 0.6)
      elseif rec.kind == "quest" then
        local extra = (rec.note and ("  " .. rec.note) or "") .. (rec.attuneUnc and "  UNCONFIRMED" or "")
        b.txt:SetText((rec.label or "") .. "  " .. (rec.q and rec.q.n or "Unnamed quest"))
        if rec.id and rec.id == selectedId then
          b.txt:SetTextColor(1, 0.86, 0.36)
          fill(b.bg, 0.22, 0.18, 0.08, 0.95)
        elseif rec.status == "completed" then
          b.txt:SetTextColor(0.45, 0.85, 0.45)
          fill(b.bg, 0.06, 0.08, 0.06, 0.4)
        elseif rec.status == "inlog" then
          b.txt:SetTextColor(0.70, 0.82, 1)
          fill(b.bg, 0.07, 0.08, 0.12, 0.5)
        elseif rec.cant then
          -- 0.8.0: Can't do quests are dimmed; the reason is the right-hand tag (and on hover).
          b.txt:SetTextColor(0.50, 0.50, 0.50)
          fill(b.bg, 0.06, 0.06, 0.06, 0.30)
        else
          b.txt:SetTextColor(0.88, 0.88, 0.88)
          fill(b.bg, 0.07, 0.07, 0.08, 0.35)
        end
        -- 0.3.35: the "k of X  [lv]" prefix always stays readable; when the
        -- row is narrow the right tag drops the note first, then shortens
        -- UNCONFIRMED to "UNCONF." (the tooltip spells out both).
        local rowW = tonumber(b:GetWidth()) or 0
        local preW = 0
        if b.txt.GetStringWidth then
          b.txt:SetText(rec.label or "")
          preW = tonumber(b.txt:GetStringWidth()) or 0
          b.txt:SetText((rec.label or "") .. "  " .. (rec.q and rec.q.n or "Unnamed quest"))
        end
        local tags = { extra }
        if rec.repTags then
          tags = rec.repTags -- 0.9.0: Rep rows, longest first; the last is the amount alone (never dropped)
        elseif rec.attuneUnc then
          tags[#tags + 1] = "UNCONFIRMED"
          tags[#tags + 1] = "UNCONF."
        else
          tags[#tags + 1] = ""
        end
        local chosen = tags[#tags]
        for _, t in ipairs(tags) do
          b.sub:SetText(t)
          local w = tonumber(b.sub.GetStringWidth and b.sub:GetStringWidth()) or 0
          if rowW <= 0 or rowW - 4 - preW - 20 >= math.max(52, math.ceil(w) + 10) then chosen = t break end
        end
        b.sub:SetText(chosen)
        b.fpnTagFull = (chosen ~= extra) and extra or nil
        b.sub:SetTextColor(0.95, 0.70, 0.25)
        if rec.repTags then
          b.fpnTagFull = (chosen ~= rec.repTags[1]) and rec.repTags[1] or nil
          if (rec.repAmt or 0) < 0 then b.sub:SetTextColor(1, 0.45, 0.40) else b.sub:SetTextColor(0.45, 0.85, 0.50) end
        end
      elseif rec.kind == "hit" and rec.hit.kind == "d" then
        b.txt:SetText(ns.RW.ColoredName(rec.hit.item))
        b.txt:SetTextColor(1, 1, 1)
        b.sub:SetText("")
        fill(b.bg, 0.12, 0.08, 0.05, 0.6)
      elseif rec.kind == "hitloc" and rec.hit.kind == "d" then
        b.txt:SetText("   " .. ns.RW.DropFromText(rec.hit) .. (rec.hit.bisLevels and ("  ·  " .. ns.RW.BisLevelsText(rec.hit.bisLevels)) or ""))
        b.txt:SetTextColor(0.72, 0.72, 0.72)
        b.sub:SetText("")
        fill(b.bg, 0.12, 0.08, 0.05, 0.35)
      elseif rec.kind == "hit" and rec.hit.kind == "r" then
        -- 0.3.42: a reward item, in its quality color; the selected
        -- reward quest is lit like a selected quest row.
        local h = rec.hit
        b.txt:SetText(ns.RW.ColoredName(h.item) .. ((h.n or 1) > 1 and (" x" .. h.n) or ""))
        b.txt:SetTextColor(1, 1, 1)
        b.sub:SetText("")
        if h.qid == selectedId then fill(b.bg, 0.22, 0.18, 0.08, 0.95) else fill(b.bg, 0.10, 0.08, 0.12, 0.6) end
      elseif rec.kind == "hitloc" and rec.hit.kind == "r" then
        b.txt:SetText("   " .. ns.Quests_RewardFromText(rec.hit))
        b.txt:SetTextColor(0.72, 0.72, 0.72)
        b.sub:SetText("")
        if rec.hit.qid == selectedId then fill(b.bg, 0.22, 0.18, 0.08, 0.7) else fill(b.bg, 0.10, 0.08, 0.12, 0.35) end
      elseif rec.kind == "hit" then
        local h = rec.hit
        b.txt:SetText(h.name or "")
        b.txt:SetTextColor(0.55, 0.85, 1)
        b.sub:SetText("")
        fill(b.bg, 0.06, 0.09, 0.12, 0.6)
      elseif rec.kind == "hitloc" then
        b.txt:SetText("   " .. ns.QS.FormatLoc(rec.hit.loc))
        b.txt:SetTextColor(0.65, 0.65, 0.65)
        b.sub:SetText("")
        fill(b.bg, 0.06, 0.09, 0.12, 0.35)
      else
        b.txt:SetText(rec.title or "")
        b.sub:SetText("")
        b.txt:SetTextColor(0.8, 0.8, 0.8)
        fill(b.bg, 0.08, 0.08, 0.08, 0.4)
      end
      if b.pin then
        if rec.kind == "hit" and rec.hit.kind ~= "r" and rec.hit.kind ~= "d" then b.pin:Show() else b.pin:Hide() end
      end
      -- 0.3.35: the name ends left of the right-hand tag ("UNCONFIRMED",
      -- "any order", "pick one"), measured, never a fixed 52 px.
      local subW = 0
      if b.sub.GetStringWidth then subW = tonumber(b.sub:GetStringWidth()) or 0 end
      local inset = math.max(52, math.ceil(subW) + 10)
      if isHeadRow(rec) and not rec.search then inset = headInset(subW) end
      if rec.kind == "zone" and rec.tier then inset = headInset(subW) end -- 0.10.0: the Tier 0.5 header measures like the zone headers
      if rec.kind == "hit" and (rec.hit.kind == "r" or rec.hit.kind == "d") then inset = 6
      elseif rec.kind == "hit" then inset = (ns.QUEST_PIN_BTN_W or 34) + 8
      elseif rec.kind == "hitloc" or rec.kind == "tierreward" then inset = 6 end
      if b.fpnInset ~= inset then
        b.fpnInset = inset
        b.txt:ClearAllPoints()
        b.txt:SetPoint("LEFT", b, "LEFT", 4, 0)
        b.txt:SetPoint("RIGHT", b, "RIGHT", -inset, 0)
      end
    end
  end
end

local function selectQuest(id, fromChain)
  if Q.closeTrackDrop then Q.closeTrackDrop() end
  Q.missingView = nil -- 0.4.1
  selectedId = tonumber(id)
  Q.mapShownFor = nil
  -- 0.3.41 (Tim t6665u): a click on a step inside the shown chain keeps the
  -- whole chain; a quest picked anywhere else starts a new chain.
  if not fromChain then Q.chainAnchor = nil end
  paintDetail()
  ns.Quests_PaintList()
end
Q.selectQuest = selectQuest

-- 0.3.41: Pin a search hit on the Notes map (and the world map layer).
local function pinHit(h)
  if type(h) ~= "table" then return end
  local QS = ns.QS
  local plan = QS.PlanHit(h.kind, h.ids, h.name, preferAreas())
  local word = QS.KIND_WORD[h.kind] or "Result"
  if h.kind == "z" then
    if plan.map and ns.Map_ShowAt then
      pcall(ns.Map_ShowAt, plan.map)
      if ns.Map_SetQuestPins then ns.Map_SetQuestPins(nil) end
      Q.searchPinned = true
      say(h.name .. ": zone map shown on the Notes map.")
    else
      say(h.name .. ": this place has no map in the Forever client.")
    end
    return
  end
  if not plan.area or #plan.pins == 0 then
    -- 0.3.44: no spawn spot, but a dungeon/raid quest objective: say which instance.
    local iz, iword
    for i = 1, #(h.ids or {}) do iz, iword = QS.InstanceOf(h.kind, h.ids[i]); if iz then break end end
    if iz then
      local m = QS.MapFor(iz)
      if m and ns.Map_ShowAt then pcall(ns.Map_ShowAt, m) end
      say(h.name .. " (" .. word .. "): inside " .. QS.ZoneName(iz) .. " (" .. iword .. "); no spawn spot in the quest database."
        .. (m and " Its map is shown on the Notes map." or ""))
      return
    end
    say(h.name .. " (" .. word .. "): no known location in the quest database.")
    return
  end
  local zone = QS.ZoneName(plan.area)
  if not plan.map then
    say(string.format("%s (%s): %s %.1f, %.1f. That zone has no map in the Forever client, so nothing can be pinned.", h.name, word, zone, plan.x or 0, plan.y or 0))
    return
  end
  if ns.Map_ShowAt then pcall(ns.Map_ShowAt, plan.map, plan.x, plan.y, true) end
  if ns.Map_SetQuestPins then ns.Map_SetQuestPins(plan.pins, plan.shades) end
  Q.searchPinned = true
  if ns.QWUI_Highlight and (h.kind == "n" or h.kind == "o") then pcall(ns.QWUI_Highlight, h.kind, h.ids[1]) end
  local shades = #plan.shades
  say(string.format("%s (%s): %s %.1f, %.1f. %d pin%s%s on the Notes map.", h.name, word, zone, plan.x or 0, plan.y or 0,
    #plan.pins, #plan.pins == 1 and "" or "s", shades > 0 and string.format(" and %d shaded area%s", shades, shades == 1 and "" or "s") or ""))
end
Q.pinHit = pinHit

-- 0.3.42: a reward hit opens the rewarding quest with its whole chain
-- (starters-only list: the chain starts at its starter, the rewarding step
-- is the one selected and marked in the chain pane).
function Q.openReward(h)
  if type(h) ~= "table" or not h.qid then return end
  if Q.closeTrackDrop then Q.closeTrackDrop() end
  selectedId = h.qid
  Q.chainAnchor, Q.mapShownFor = nil, nil
  paintDetail()
  ns.Quests_PaintList()
  if ns.Quests_PaintChain then ns.Quests_PaintChain() end
end

function ns.Quests_OpenTo(id)
  id = tonumber(id)
  if not id then return end
  ns.Quests_SetShown(true)
  resetState() -- 0.20.14: OpenTo still starts clean, then selects the named quest
  if not ns.Quest_EnsureLoaded() then
    say(ns.Quest_LoadError() or "Quest data is not available.")
    return
  end
  if Q.closeTrackDrop then Q.closeTrackDrop() end
  selectedId = id
  Q.chainAnchor, Q.mapShownFor = nil, nil
  -- Open the zone that contains this quest (and attune group if needed).
  local q = ns.Quest_Get(id)
  if q then
    openZones[tostring(q.z or "none")] = true
    do -- 0.3.47: also open its wing
      local wz, wk = ns.Quest_WingOf(id)
      if wz and wk then openZones[ns.Quest_WingKey(wz, wk)] = true end
    end
    if ns.Quest_IsAttune(id) then
      openZones["__attune"] = true
      local g = ns.Quest_AttuneGroupOf and ns.Quest_AttuneGroupOf(id)
      if g then openZones["__attune:" .. g.key] = true end
    end
  end
  refreshList()
  paintDetail()
  -- Scroll the selected row into view.
  for i = 1, #listRows do
    if listRows[i].kind == "quest" and listRows[i].id == id then
      listOffset = math.max(0, i - 4)
      ns.Quests_PaintList()
      break
    end
  end
end

local function onLinkClick()
  if not selectedId then
    say("Select a quest first, then pick a note to track it in.")
    return
  end
  if Q.openTrackDrop then Q.openTrackDrop(Q.linkBtn) end
end

-- 0.3.42: reward filter labels (also fed to the layout plan).
local function rwLabels()
  local RW = ns.RW
  return {
    cat = (rwFilter.cat == "any" or not RW) and "Any reward" or RW.CatLabel(rwFilter.cat),
    sub = rwFilter.sub or "Any type",
    slot = rwFilter.slot or "Any slot",
    bis = rwFilter.bis and "BiS: On" or "BiS: Off",
    cls = rwCls and clsLabel(rwCls) or "Class",
    spec = rwSpecLabel(),
  }
end
Q.rwLabels = rwLabels

function ns.Quests_RewardState()
  return { cat = rwFilter.cat, sub = rwFilter.sub, slot = rwFilter.slot, bis = rwFilter.bis, cls = rwCls,
    spec = rwSpec, specWhy = rwSpecWhy, labels = rwLabels(),
    rowHidden = (Q.lastPlan and Q.lastPlan.rewardHidden) and true or false,
    countText = Q.countFs and Q.countFs:GetText() or nil,
    buttonsShown = (function()
      local n = 0
      for _, b in pairs(Q.rwBtns or {}) do if b:IsShown() then n = n + 1 end end
      return n
    end)() }
end

local function paintRewardButtons()
  if not Q.rwBtns then return end
  local L = rwLabels()
  for id, b in pairs(Q.rwBtns) do
    if b.fpnLabel ~= L[id] then b.fpnLabel = L[id]; b:SetText(L[id]) end
  end
  local sub = Q.rwBtns.sub
  if sub then
    if rwFilter.cat == "any" then sub:Disable() else sub:Enable() end
  end
end
Q.paintRewardButtons = paintRewardButtons

-- Next / previous value in a list (nil = "Any" sits first when anyFirst).
local function stepIn(list, cur, dir, anyFirst)
  local opts = {}
  if anyFirst then opts[1] = false end
  for i = 1, #list do opts[#opts + 1] = list[i] end
  if #opts == 0 then return cur end
  local at = 1
  for i = 1, #opts do
    if opts[i] == (cur == nil and false or cur) then at = i break end
  end
  at = ((at - 1 + dir) % #opts) + 1
  local v = opts[at]
  if v == false then return nil end
  return v
end

-- One click on a reward filter button. dir = 1 (left) or -1 (right);
-- shift = Shift held (class / spec: back to the character).
function ns.Quests_RewardStep(id, dir, shift)
  local RW = ns.RW
  dir = dir or 1
  if not rewardsReady() then
    say(notReadyText("Reward filters load out of combat.", rwErr, "Reward data did not load."))
    return
  end
  if id == "cat" then
    local keys = {}
    for i = 1, #RW.CATS do keys[i] = RW.CATS[i].key end
    rwFilter.cat = stepIn(keys, rwFilter.cat, dir, false) or "any"
    rwFilter.sub, rwFilter.slot = nil, nil
  elseif id == "sub" then
    if rwFilter.cat == "any" then return end
    local labels = {}
    for _, e in ipairs(RW.SubsFor(rwFilter.cat)) do labels[#labels + 1] = e.label end
    rwFilter.sub = stepIn(labels, rwFilter.sub, dir, true)
    if rwFilter.slot then
      local okSlot = false
      for _, sl in ipairs(RW.SlotsFor(rwFilter.cat, rwFilter.sub)) do if sl == rwFilter.slot then okSlot = true end end
      if not okSlot then rwFilter.slot = nil end
    end
  elseif id == "slot" then
    rwFilter.slot = stepIn(RW.SlotsFor(rwFilter.cat, rwFilter.sub), rwFilter.slot, dir, true)
  elseif id == "bis" then
    rwFilter.bis = not rwFilter.bis
    if rwFilter.bis and (not rwCls or not rwSpec) then rwResetToPlayer(true) end
    if rwFilter.bis then bisReady() end -- the click loads the BiS lists (out of combat only)
    if rwFilter.bis and not (ns.BIS_IsLoaded and ns.BIS_IsLoaded()) then
      say(ns.BIS_LoadError and ns.BIS_LoadError() or "BiS lists load out of combat.")
    end
  elseif id == "cls" or id == "spec" then
    if shift or not rwSpec then
      -- Shift-click, or the first click after the tab opened: your own class + spec
      rwResetToPlayer(true)
      if not rwSpec then
        say(notReadyText("BiS lists load out of combat.", bisErr, "BiS lists did not load."))
        return
      end
    elseif not bisReady() then
      say(notReadyText("BiS lists load out of combat.", bisErr, "BiS lists did not load."))
      return
    elseif id == "cls" then
      local list = {}
      for i = 1, #ns.BIS_CLASSES do list[i] = ns.BIS_CLASSES[i].cls end
      rwCls = stepIn(list, rwCls, dir, false)
      local mcls, mkey, how = ns.BIS_MySpec()
      if rwCls == mcls and mkey then
        rwSpec, rwSpecWhy = mkey, ns.BIS_MySpecHowText(how)
      else
        rwSpec, rwSpecWhy = ns.BIS_DefaultSpec(rwCls, nil), "picked by you"
      end
    else
      local list = {}
      for _, sp in ipairs(ns.BIS_Specs(rwCls)) do list[#list + 1] = sp.key end
      rwSpec = stepIn(list, rwSpec, dir, false)
      rwSpecWhy = "picked by you"
    end
  end
  paintRewardButtons()
  listOffset = 0
  refreshList()
  paintDetail()
end

local function paintChipState()
  detectFaction() -- 0.8.0: the Faction picker label follows the character as soon as the game knows it
  if Q.chips then
    for name, b in pairs(Q.chips) do
      if name == typeChip then
        b:SetText("* " .. name)
      else
        b:SetText(name)
      end
    end
  end
  if Q.statuses then
    for name, b in pairs(Q.statuses) do
      if name == statusFilter then
        b:SetText("* " .. name)
      else
        b:SetText(name)
      end
    end
  end
  paintRewardButtons()
  -- 0.8.0: a short, narrow window gives the pickers short labels (the tooltip shows the full choice)
  if Q.factionBtn and ns.QG then Q.factionBtn:SetText(Q.pickShort and "Faction" or (ns.QG.FactionLabel(factionStep, myFaction))) end
  if Q.profBtn and ns.QG then Q.profBtn:SetText(Q.pickShort and "Profs" or (ns.QG.ProfLabel(profStep))) end
  if Q.paintRepLabel then Q.paintRepLabel() end -- 0.9.0
end

-- ---------------------------------------------------------------- 0.9.0 Rep filter UI
-- Row: [<] [Rep: Argent Dawn] [>] [Off]. Click the name: the faction list (grouped, scrolls). < and > step
-- through the factions (past either end = Off); Shift-click the name or Off = back to Off. The list closes on
-- a pick, on the name button again, on an outside click, on Escape, on Clear and when the tab or window hides
-- (lesson 5). Under the row, while a faction is picked, the summary band (RepLogic.Band).
local REP_DROP_NAME = "ForeverPriceNotesRepDrop"
local REP_DROP_ROW_H = 16
local REP_DROP_ROWS = 18

local function repData() return ns.Quest_Data and ns.Quest_Data() or nil end

function ns.Quests_SetRep(fid)
  if fid ~= nil and not (ns.RL and repData() and ns.RL.Index(repData()) and ns.RL.Index(repData()).by[fid]) then fid = nil end
  repFid = fid
  if Q.repDrop and Q.repDrop:IsShown() then Q.repDrop:Hide() end
  Q.chainAnchor = nil
  listOffset = 0
  if Q.paintRepLabel then Q.paintRepLabel() end
  if not repFid then Q.repView, Q.repProgress, Q.repLines = nil, nil, nil end
  if ns.Quests_Layout and shown then ns.Quests_Layout() end
  refreshList()
end

local function repLabelVariants()
  if not repFid then return { "Rep: Off", "Rep" } end
  local name = ns.RL.Name(repData(), repFid)
  local short = ns.RL.Short(name)
  return { "Rep: " .. name, name, "Rep: " .. short, short }
end

function Q.buildRep(top)
  local function tip(self, lines)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    if GameTooltip.SetText then GameTooltip:SetText(lines[1]) end
    for i = 2, #lines do if GameTooltip.AddLine then GameTooltip:AddLine(lines[i], 0.8, 0.8, 0.8, true) end end
    GameTooltip:Show()
  end
  local function untip() if GameTooltip then GameTooltip:Hide() end end
  local prev = mkBtn(top, 20, 18, "<", function()
    ns.Quests_SetRep(ns.RL and ns.RL.Step(repData(), repFid, -1) or nil)
  end)
  local pick = mkBtn(top, 200, 18, "Rep: Off", function(self)
    if IsShiftKeyDown and IsShiftKeyDown() then ns.Quests_SetRep(nil) return end
    Q.openRepDrop(self)
  end)
  local nxt = mkBtn(top, 20, 18, ">", function()
    ns.Quests_SetRep(ns.RL and ns.RL.Step(repData(), repFid, 1) or nil)
  end)
  local off = mkBtn(top, 36, 18, "Off", function() ns.Quests_SetRep(nil) end)
  off:Hide()
  prev:SetScript("OnEnter", function(self) tip(self, { "Previous faction", "Rep filter: lists every quest, in every zone, that gives rep for one faction." }) end)
  nxt:SetScript("OnEnter", function(self) tip(self, { "Next faction", "Rep filter: lists every quest, in every zone, that gives rep for one faction." }) end)
  off:SetScript("OnEnter", function(self) tip(self, { "Rep filter off", "Back to the zone list." }) end)
  pick:SetScript("OnEnter", function(self)
    local full = repFid and ("Rep: " .. ns.RL.Name(repData(), repFid)) or "Rep: Off"
    local lines = { full }
    if repFid and Q.repLines then
      for _, l in ipairs(Q.repLines) do lines[#lines + 1] = l.variants[1] end
    end
    lines[#lines + 1] = "Click: pick a faction (every faction with quest rep). Shift-click: Off."
    lines[#lines + 1] = "Lists every quest in every zone that gives rep for it. Totals count one-time quests this character can do; repeatable, event and Can't do quests are listed apart."
    tip(self, lines)
  end)
  for _, b in ipairs({ prev, pick, nxt, off }) do
    if b ~= pick then b:SetScript("OnLeave", untip) end
  end
  pick:SetScript("OnLeave", untip)
  Q.repPrev, Q.repPick, Q.repNext, Q.repOff = prev, pick, nxt, off
  -- a hidden FontString in the button font measures the label variants
  local meas = mkFs(top, "GameFontNormal")
  meas:Hide()
  Q.repMeasure = meas

  -- Summary band
  local band = CreateFrame("Frame", nil, top)
  band:EnableMouse(true)
  local bg = band:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(band)
  fill(bg, 0.07, 0.11, 0.18, 0.92)
  band.fpnBg = bg
  band.lines = {}
  band:SetScript("OnEnter", function(self)
    if not (GameTooltip and Q.repLines) then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    for i, l in ipairs(Q.repLines) do
      if i == 1 and GameTooltip.SetText then GameTooltip:SetText(l.variants[1])
      elseif GameTooltip.AddLine then GameTooltip:AddLine(l.variants[1], 1, 1, 1, true) end
    end
    GameTooltip:Show()
  end)
  band:SetScript("OnLeave", untip)
  band:Hide()
  Q.repBand = band
  Q.repBandFs = band.lines
end

function Q.paintRepLabel()
  local b = Q.repPick
  if not b then return end
  local vs = repLabelVariants()
  local w = tonumber(b:GetWidth()) or 0
  local chosen
  for _, v in ipairs(vs) do
    if w <= 0 or fitWidth(Q.repMeasure, v) <= w - 12 then chosen = v break end
  end
  if not chosen then chosen = trimFit(Q.repMeasure, vs[#vs], w - 12) end
  b:SetText(chosen)
  Q.repPickChosen = chosen
  if Q.repOff then if repFid then Q.repOff:Show() else Q.repOff:Hide() end end
end

-- Paints the band lines into the band rect from the last layout (Q.repBandRect, lines that fit).
function Q.paintRepBand()
  local band = Q.repBand
  if not band then return end
  local r = Q.repBandRect
  if not (repFid and Q.repLines and r and r.lines and r.lines > 0) then
    band:Hide()
    Q.repShown = nil
    return
  end
  local pickL, cut = ns.RL.BandPick(Q.repLines, r.lines)
  local lh = ns.LAYOUT_REP_LINE_H or 13
  local innerW = r.w - 12
  Q.repShown = {}
  for i = 1, math.max(#pickL, #band.lines) do
    local fs = band.lines[i]
    local l = pickL[i]
    if l and not fs then
      fs = mkFs(band, "GameFontHighlightSmall")
      if fs.SetWordWrap then fs:SetWordWrap(false) end
      band.lines[i] = fs
    end
    if fs then
      if l then
        fs:ClearAllPoints()
        fs:SetPoint("TOPLEFT", band, "TOPLEFT", 6, -(3 + (i - 1) * lh))
        fs:SetWidth(innerW)
        local mark = (cut and i == #pickL) and "  …" or ""
        local chosen
        for _, v in ipairs(l.variants) do
          if fitWidth(fs, v .. mark) <= innerW then chosen = v .. mark break end
        end
        if not chosen then
          -- never cut off: the shortest wording, ended with "…" where even that is too long (hover has all)
          chosen = trimFit(fs, l.variants[#l.variants], innerW)
        end
        fs:SetText(chosen)
        if i == 1 then fs:SetTextColor(0.55, 0.80, 1) elseif l.pri == 4 then fs:SetTextColor(1, 0.55, 0.45)
        elseif l.pri >= 5 then fs:SetTextColor(0.70, 0.70, 0.72) else fs:SetTextColor(0.92, 0.92, 0.92) end
        fs:Show()
        Q.repShown[#Q.repShown + 1] = chosen
      else
        fs:Hide()
      end
    end
  end
  band:Show()
end

local function closeRepDrop()
  local d = Q.repDrop
  if d and d:IsShown() then d:Hide() end
end
ns.Quests_CloseRepDrop = closeRepDrop

function Q.paintRepDrop()
  local d = Q.repDrop
  if not d then return end
  local list = d.list or {}
  local vis = d.visible or REP_DROP_ROWS
  local maxOff = math.max(0, #list - vis)
  if d.offset > maxOff then d.offset = maxOff end
  if d.offset < 0 then d.offset = 0 end
  for i = 1, REP_DROP_ROWS do
    local b = d.items[i]
    local e = (i <= vis) and list[d.offset + i] or nil
    if not e then b:Hide() else
      b:Show()
      b.fpnEntry = e
      local w = (tonumber(b:GetWidth()) or 0) - 12
      if e.kind == "head" then
        b.txt:SetText(e.title)
        b.txt:SetTextColor(0.55, 0.80, 1)
        b.right:SetText("")
        fill(b.bgTex, 0.07, 0.15, 0.26, 1)
      else
        local name = e.kind == "off" and "Off (zone list)" or e.name
        local right = e.kind == "off" and "" or (e.rpt > 0 and string.format("%d + %d rpt", e.one, e.rpt) or tostring(e.one))
        local rw = fitWidth(b.right, right)
        if w > 0 and fitWidth(b.txt, "   " .. name) + rw + 8 > w then
          right = e.kind == "off" and "" or tostring(e.one + e.rpt)
          rw = fitWidth(b.right, right)
          if fitWidth(b.txt, "   " .. name) + rw + 8 > w then right = ""; rw = 0 end
        end
        b.right:SetText(right)
        b.txt:ClearAllPoints()
        b.txt:SetPoint("LEFT", b, "LEFT", 4, 0)
        b.txt:SetPoint("RIGHT", b, "RIGHT", -(rw + 10), 0)
        local nm = "   " .. name
        if w > 0 and fitWidth(b.txt, nm) > w - rw - 8 then nm = "   " .. ns.RL.Short(name) end
        if w > 0 then nm = trimFit(b.txt, nm, w - rw - 8) end
        b.txt:SetText(nm)
        local on = (e.kind == "off" and repFid == nil) or (e.fid ~= nil and e.fid == repFid)
        b.txt:SetTextColor(on and 1 or 0.9, on and 0.86 or 0.9, on and 0.36 or 0.9)
        fill(b.bgTex, on and 0.22 or 0.08, on and 0.18 or 0.09, on and 0.08 or 0.13, 1)
      end
    end
  end
  if d.slider then
    d.slider:SetMinMaxValues(0, maxOff)
    d.slider:SetValue(d.offset)
    if maxOff > 0 then d.slider:Show() else d.slider:Hide() end
  end
end

function Q.openRepDrop(owner)
  local win = Q.win
  if not (win and ns.RL and repData()) then return end
  local d = Q.repDrop
  if d and d:IsShown() then closeRepDrop() return end
  if not d then
    d = CreateFrame("Frame", REP_DROP_NAME, win)
    d:SetFrameStrata("FULLSCREEN_DIALOG")
    d:EnableMouse(true)
    local bg = d:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(d)
    fill(bg, 0.06, 0.07, 0.10, 0.98)
    d.items = {}
    d.offset = 0
    for i = 1, REP_DROP_ROWS do
      local b = CreateFrame("Button", nil, d)
      b:SetHeight(REP_DROP_ROW_H)
      local t = b:CreateTexture(nil, "BACKGROUND")
      t:SetAllPoints(b)
      b.bgTex = t
      local hl = b:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(b)
      fill(hl, 1, 1, 1, 0.12)
      local fs = mkFs(b, "GameFontHighlightSmall")
      fs:SetPoint("LEFT", b, "LEFT", 4, 0)
      if fs.SetWordWrap then fs:SetWordWrap(false) end
      b.txt = fs
      local r = mkFs(b, "GameFontDisableSmall", 0.65, 0.65, 0.65)
      r:SetPoint("RIGHT", b, "RIGHT", -4, 0)
      r:SetJustifyH("RIGHT")
      b.right = r
      b:SetScript("OnClick", function(self)
        local e = self.fpnEntry
        if not e or e.kind == "head" then return end
        ns.Quests_SetRep(e.kind == "off" and nil or e.fid)
      end)
      d.items[i] = b
    end
    d:EnableMouseWheel(true)
    d:SetScript("OnMouseWheel", function(self, delta)
      self.offset = self.offset - (delta or 0) * 3
      Q.paintRepDrop()
    end)
    local sl = CreateFrame("Slider", nil, d)
    sl:SetOrientation("VERTICAL")
    sl:SetWidth(8)
    sl:SetPoint("TOPRIGHT", d, "TOPRIGHT", -2, -2)
    sl:SetPoint("BOTTOMRIGHT", d, "BOTTOMRIGHT", -2, 2)
    local th = sl:CreateTexture(nil, "OVERLAY")
    fill(th, 0.6, 0.6, 0.6, 0.8)
    th:SetSize(6, 24)
    sl:SetThumbTexture(th)
    sl:SetValueStep(1)
    sl:SetScript("OnValueChanged", function(_, v)
      v = math.floor((tonumber(v) or 0) + 0.5)
      if v ~= d.offset then d.offset = v; Q.paintRepDrop() end
    end)
    d.slider = sl
    d:SetScript("OnShow", function(self)
      if self.RegisterEvent then pcall(self.RegisterEvent, self, "GLOBAL_MOUSE_DOWN") end
      if ns.SpecialFrames_HoldNotes then ns.SpecialFrames_HoldNotes(REP_DROP_NAME) end
    end)
    d:SetScript("OnHide", function(self)
      if self.UnregisterEvent then pcall(self.UnregisterEvent, self, "GLOBAL_MOUSE_DOWN") end
      if ns.SpecialFrames_ReleaseNotes then ns.SpecialFrames_ReleaseNotes(REP_DROP_NAME) end
    end)
    d:SetScript("OnEvent", function(self, event)
      if event ~= "GLOBAL_MOUSE_DOWN" then return end
      if self:IsMouseOver() then return end
      if self.owner and self.owner:IsMouseOver() then return end -- the owner's OnClick toggles
      closeRepDrop()
    end)
    d:Hide()
    Q.repDrop = d
    -- Escape closes the faction list (UISpecialFrames). Append once; never insert at the front (0.9.1, Claude's 0.9.0
    -- review 3): same code as the Gear Plan pin. While shown, Notes is held out of CloseSpecialWindows.
    if ns.SpecialFrames_Append then ns.SpecialFrames_Append(REP_DROP_NAME) end
  end
  local list = { { kind = "off" } }
  for _, e in ipairs(ns.RL.PickerList(repData())) do list[#list + 1] = e end
  d.list = list
  local ww = tonumber((win:GetWidth())) or 720
  local wh = tonumber((win:GetHeight())) or 440
  local r = Q.lastPlan and Q.lastPlanBy and Q.lastPlanBy.repPick
  local w = math.min(math.max(240, r and r.w or 240), ww - 24)
  local x = r and r.x or 12
  if x + w > ww - 4 then x = math.max(4, ww - 4 - w) end
  local y = r and (r.y + r.h + 2) or 120
  local rows = math.min(REP_DROP_ROWS, #list, math.max(4, math.floor((wh - y - 24) / REP_DROP_ROW_H)))
  if y + rows * REP_DROP_ROW_H + 4 > wh - 4 then
    -- not enough room under the button: open above it
    rows = math.min(REP_DROP_ROWS, #list, math.max(4, math.floor(((r and r.y or y) - 28) / REP_DROP_ROW_H)))
    y = math.max(24, (r and r.y or y) - 2 - rows * REP_DROP_ROW_H - 4)
  end
  for i = 1, REP_DROP_ROWS do
    local b = d.items[i]
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", d, "TOPLEFT", 2, -2 - (i - 1) * REP_DROP_ROW_H)
    b:SetWidth(w - 14)
  end
  d.visible = rows
  d:SetWidth(w)
  d:SetHeight(rows * REP_DROP_ROW_H + 4)
  d:ClearAllPoints()
  d:SetPoint("TOPLEFT", win, "TOPLEFT", x, -y)
  d.rect = { x = x, y = y, w = w, h = rows * REP_DROP_ROW_H + 4 }
  d.owner = owner
  -- start with the picked faction in view
  d.offset = 0
  for i, e in ipairs(list) do if e.fid and e.fid == repFid then d.offset = math.max(0, i - 3) end end
  d:Show()
  if ns.RaiseMenu then ns.RaiseMenu(d) end
  Q.paintRepDrop()
end


local QDeps = {
  Q = Q, ns = ns,
  setItemEvents = setItemEvents, refreshList = refreshList, mkFs = mkFs,
  paintChipState = paintChipState, mkBtn = mkBtn, resetState = resetState,
  paintDetail = paintDetail, STATUS_ORDER = STATUS_ORDER, CHIP_ORDER = CHIP_ORDER,
  rwLabels = rwLabels,
  rwSpecLabel = rwSpecLabel, fill = fill, getDB = getDB,
  visibleCap = visibleCap, stepChar = stepChar,
  selectQuest = selectQuest, itemClickAction = itemClickAction,
  clientItem = clientItem, doItemAction = doItemAction, requestItem = requestItem,
  openMissing = openMissing, pinHit = pinHit, hitItemTooltip = hitItemTooltip,
  charLabel = charLabel, myCharKey = myCharKey, missingFor = missingFor,
  clsLabel = clsLabel, onLinkClick = onLinkClick,
  fontObject = fontObject, chainKeyText = chainKeyText,
}
function QDeps.getMyFaction() return myFaction end
function QDeps.getOpenZones() return openZones end
function QDeps.getRwSpecWhy() return rwSpecWhy end
function QDeps.getListRows() return listRows end
function QDeps.getSearchClosed() return searchClosed end
function QDeps.getSearchZones() return searchZones end
function QDeps.getRwCls() return rwCls end
function QDeps.getApi() return api end
function QDeps.setApi(v) api = v or {} end
function QDeps.getSearchText() return searchText end
function QDeps.setSearchText(v) searchText = v end
function QDeps.getListOffset() return listOffset end
function QDeps.setListOffset(v) listOffset = v end
function QDeps.getFactionStep() return factionStep end
function QDeps.setFactionStep(v) factionStep = v end
function QDeps.getShowOtherFaction() return showOtherFaction end
function QDeps.setShowOtherFaction(v) showOtherFaction = v end
function QDeps.getProfStep() return profStep end
function QDeps.setProfStep(v) profStep = v end
function QDeps.getStatusFilter() return statusFilter end
function QDeps.setStatusFilter(v) statusFilter = v end
function QDeps.getTypeChip() return typeChip end
function QDeps.setTypeChip(v) typeChip = v end

local function questsBuildBody(D, win, hooks)
  D.setApi( hooks or {})
  D.Q.win = win
  if D.Q.panel then return D.Q.panel end

  local panel = CreateFrame("Frame", "ForeverPriceNotesQuests", win)
  panel:Hide()
  panel:SetFrameLevel((win:GetFrameLevel() or 1) + 3)
  D.Q.panel = panel
  -- 0.4.0: item data arrives on GET_ITEM_INFO_RECEIVED; listened to only
  -- while the Quests tab is on screen (lesson 51).
  D.Q.itemEv = CreateFrame("Frame")
  D.Q.itemEv:SetScript("OnEvent", function(_, ev, id)
    if ev == "GET_ITEM_INFO_RECEIVED" then D.ns.Quests_OnItemInfo(id) end
  end)
  panel:HookScript("OnShow", function() D.setItemEvents(true) end)
  panel:HookScript("OnHide", function()
    D.setItemEvents(false)
    if D.ns.Quests_CloseRepDrop then D.ns.Quests_CloseRepDrop() end -- 0.9.0: the faction list closes with the tab / window
  end)

  -- Top bar: search, faction, status, chips.
  local top = CreateFrame("Frame", nil, panel)
  top:SetHeight(72)
  top:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
  top:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
  D.Q.top = top

  local search = CreateFrame("EditBox", "ForeverPriceNotesQuestSearch", top, "InputBoxTemplate")
  search:SetAutoFocus(false)
  search:SetHeight(20)
  search:SetPoint("TOPLEFT", top, "TOPLEFT", 8, -8)
  search:SetPoint("TOPRIGHT", top, "TOPRIGHT", -130, -8)
  search:SetMaxLetters(80)
  if search.SetTextInsets then pcall(search.SetTextInsets, search, 6, 6, 0, 0) end
  search:SetScript("OnEnterPressed", function(self)
    D.setSearchText( self:GetText() or "")
    D.setListOffset( 0)
    D.refreshList()
    self:ClearFocus()
  end)
  search:SetScript("OnEscapePressed", function(self)
    self:SetText("")
    D.setSearchText( "")
    D.setListOffset( 0)
    D.refreshList()
    self:ClearFocus()
  end)
  search:SetScript("OnTextChanged", function(self, user)
    if not user then return end
    local t = self:GetText() or ""
    -- 0.3.41: search again only when the folded text really changed (lesson 16).
    if D.ns.QS and D.ns.QS.Fold(t) == D.ns.QS.Fold(D.getSearchText()) then D.setSearchText( t); return end
    D.setSearchText( t)
    D.setListOffset( 0)
    D.refreshList()
  end)
  search:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    if GameTooltip.SetText then GameTooltip:SetText(D.ns.QUEST_SEARCH_HINTS[1]) end
    if GameTooltip.AddLine then
      GameTooltip:AddLine("Quest names or IDs, NPCs, objects, quest items and zone names. 2 or more letters. Results show the zone and coordinates; Pin puts them on the Notes map.", 1, 1, 1, true)
    end
    GameTooltip:Show()
  end)
  search:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  D.Q.search = search

  local searchHint = D.mkFs(top, "GameFontDisableSmall", 0.6, 0.6, 0.6)
  searchHint:SetPoint("TOPLEFT", search, "TOPLEFT", 8, -3)
  searchHint:SetPoint("TOPRIGHT", search, "TOPRIGHT", -8, -3) -- 0.3.48: a width, one line
  if searchHint.SetWordWrap then searchHint:SetWordWrap(false) end
  searchHint:SetText(D.ns.QUEST_SEARCH_HINTS[1])
  D.Q.searchHint = searchHint
  search:SetScript("OnEditFocusGained", function() searchHint:Hide() end)
  search:SetScript("OnEditFocusLost", function(self)
    if (self:GetText() or "") == "" then searchHint:Show() end
  end)

  -- 0.8.0: Faction picker (stepper like the reward filters: click = next, right-click = back, Shift = auto).
  -- Auto (the character's) > Alliance > Horde > Both. Quests the shown faction can't take go to Can't do.
  local function stepFaction(dir, shift)
    D.setFactionStep( shift and "auto" or D.ns.QG.FactionStep(D.getFactionStep(), dir))
    D.setShowOtherFaction( D.getFactionStep() == "both")
    D.Q.chainAnchor = nil
    D.paintChipState()
    D.setListOffset( 0)
    D.refreshList()
  end
  D.ns.Quests_StepFaction = stepFaction
  local fac = D.mkBtn(top, 118, 20, "Faction", function(_, button)
    stepFaction(button == "RightButton" and -1 or 1, IsShiftKeyDown and IsShiftKeyDown())
  end)
  if fac.RegisterForClicks then fac:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  fac:SetPoint("TOPRIGHT", top, "TOPRIGHT", -4, -7)
  D.Q.factionBtn = fac
  -- 0.8.0: Professions picker. Auto (the shown character's) > Any > None > one profession at a time.
  local function stepProf(dir, shift)
    D.setProfStep( shift and "auto" or D.ns.QG.ProfStep(D.getProfStep(), dir))
    D.Q.chainAnchor = nil
    D.paintChipState()
    D.setListOffset( 0)
    D.refreshList()
  end
  D.ns.Quests_StepProf = stepProf
  local pb = D.mkBtn(top, 100, 20, "Profs: auto", function(_, button)
    stepProf(button == "RightButton" and -1 or 1, IsShiftKeyDown and IsShiftKeyDown())
  end)
  if pb.RegisterForClicks then pb:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  pb:SetPoint("TOPRIGHT", fac, "TOPLEFT", -4, 0)
  D.Q.profBtn = pb
  local function stepTip(self, which)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    local _, full
    if which == "fac" then _, full = D.ns.QG.FactionLabel(D.getFactionStep(), D.getMyFaction()) else _, full = D.ns.QG.ProfLabel(D.getProfStep()) end
    if GameTooltip.SetText then GameTooltip:SetText(full) end
    if GameTooltip.AddLine then
      GameTooltip:AddLine("Click: next. Right-click: back. Shift-click: back to your character.", 0.7, 0.7, 0.7, true)
      GameTooltip:AddLine("Quests this hides are listed dimmed in each zone's Can't do group, with the reason.", 0.7, 0.7, 0.7, true)
    end
    GameTooltip:Show()
  end
  fac:SetScript("OnEnter", function(self) stepTip(self, "fac") end)
  fac:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  pb:SetScript("OnEnter", function(self) stepTip(self, "prof") end)
  pb:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  D.Q.buildRep(top)

  -- 0.3.47 (Tim t6840u): Clear = the same reset as opening the tab. Placed by the layout plan ("clear").
  local clr = D.mkBtn(top, D.ns.LAYOUT_CLEAR_W or 52, 20, "Clear", function()
    D.resetState()
    if D.ns.KeepPlace_Save then D.ns.KeepPlace_Save() end -- 0.20.14: cleared state becomes the saved place
    D.paintChipState()
    if D.ns.Map_SetQuestPins then D.ns.Map_SetQuestPins(nil) end
    D.refreshList()
    D.paintDetail()
    if D.Q.panel then D.ns.Quests_PaintList() end
  end)
  clr:SetPoint("TOPRIGHT", top, "TOPRIGHT", -126, -7)
  clr:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    if GameTooltip.SetText then GameTooltip:SetText("Clear") end
    if GameTooltip.AddLine then
      GameTooltip:AddLine("Empties the search box, resets every filter (status, type, faction, rewards), closes every open group and deselects the quest. Opening this tab always starts like this.", 1, 1, 1, true)
    end
    GameTooltip:Show()
  end)
  clr:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  D.Q.clearBtn = clr

  -- Status row
  D.Q.statuses = {}
  local prev
  for i = 1, #D.STATUS_ORDER do
    local name = D.STATUS_ORDER[i]
    local b = D.mkBtn(top, 78, 18, name, function()
      D.setStatusFilter( name)
      D.paintChipState()
      D.setListOffset( 0)
      D.refreshList()
    end)
    if prev then
      b:SetPoint("LEFT", prev, "RIGHT", 3, 0)
    else
      b:SetPoint("TOPLEFT", top, "TOPLEFT", 6, -32)
    end
    D.Q.statuses[name] = b
    prev = b
  end

  -- Type chips
  D.Q.chips = {}
  prev = nil
  for i = 1, #D.CHIP_ORDER do
    local name = D.CHIP_ORDER[i]
    local b = D.mkBtn(top, 72, 18, name, function()
      if D.getTypeChip() == name then D.setTypeChip( "All" )else D.setTypeChip( name )end
      -- Opening Attune opens the attune group.
      if D.getTypeChip() == "Attune" then D.getOpenZones()["__attune"] = true end
      D.paintChipState()
      D.setListOffset( 0)
      D.refreshList()
    end)
    if prev then
      b:SetPoint("LEFT", prev, "RIGHT", 3, 0)
    else
      b:SetPoint("TOPLEFT", top, "TOPLEFT", 6, -52)
    end
    D.Q.chips[name] = b
    prev = b
  end

  -- 0.3.42 (Tim t6689u-t6692u): reward filters, AH style, plus BiS by
  -- class and spec. Stepper buttons: left-click next, right-click
  -- previous (no dropdown close paths, lesson 49); Shift-click class or
  -- spec goes back to your character. Placed by the layout plan.
  D.Q.rwBtns = {}
  local rwTips = {
    cat = { "Reward category", "Only quest rewards of this kind (AH style): armor, weapons, recipes, bags, consumables, trade goods, ammo, quest items, other." },
    sub = { "Reward type", "Armor type (cloth, leather, mail, plate, shields), weapon type, or the profession of a recipe. Pick a category first." },
    slot = { "Equip slot", "Only rewards for this equip slot (head, chest, trinket, two-hand ...)." },
    bis = { "BiS filter", "On: only rewards that are on the Best in Slot lists (ForeverPriceNotes BiS data) for the class and spec on the next two buttons, at any level bracket." },
    cls = { "BiS class", "Starts on your character. Pick another class to help a guildie; class-only quests follow this class. Shift-click: back to your character." },
    spec = { "BiS spec", "Starts on your character's spec. Shift-click: back to your character." },
  }
  for i = 1, #D.ns.LAYOUT_REWARD_ITEMS do
    local it = D.ns.LAYOUT_REWARD_ITEMS[i]
    local id = it.id
    local b = D.mkBtn(top, it.w, 18, it.label, function(self, button)
      local shift = false
      if IsShiftKeyDown then
        local ok, v = pcall(IsShiftKeyDown)
        shift = ok and v == true
      end
      D.ns.Quests_RewardStep(id, button == "RightButton" and -1 or 1, shift)
    end)
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
      local t = rwTips[id]
      if GameTooltip.SetText then GameTooltip:SetText(t[1] .. ": " .. (D.rwLabels()[id] or "")) end
      if GameTooltip.AddLine then
        GameTooltip:AddLine(t[2], 1, 1, 1, true)
        if id == "spec" and D.getRwSpecWhy() then GameTooltip:AddLine("Now: " .. D.rwSpecLabel() .. ", from " .. D.getRwSpecWhy() .. ".", 0.6, 0.85, 1, true) end
        GameTooltip:AddLine("Left-click: next.  Right-click: previous.", 0.7, 0.7, 0.7)
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    D.Q.rwBtns[id] = b
  end

  -- Three columns
  local body = CreateFrame("Frame", nil, panel)
  body:SetPoint("TOPLEFT", top, "BOTTOMLEFT", 0, -2)
  body:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 18)
  D.Q.body = body

  local listCol = CreateFrame("Frame", nil, body)
  listCol:SetPoint("TOPLEFT", body, "TOPLEFT", 4, 0)
  listCol:SetPoint("BOTTOMLEFT", body, "BOTTOMLEFT", 4, 0)
  D.Q.listCol = listCol

  local splitter = CreateFrame("Button", "ForeverPriceNotesQuestSplitter", body)
  splitter:SetWidth(6)
  splitter:SetHeight(40)
  splitter:EnableMouse(true)
  splitter:SetFrameLevel((body:GetFrameLevel() or 1) + 6)
  splitter.bg = splitter:CreateTexture(nil, "BACKGROUND")
  splitter.bg:SetAllPoints()
  D.fill(splitter.bg, 0.55, 0.50, 0.28, 0.85)
  splitter:SetScript("OnEnter", function(self)
    if GameTooltip then
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if GameTooltip.SetText then GameTooltip:SetText("Drag to resize the list and the detail pane") end
      GameTooltip:Show()
    end
  end)
  splitter:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  splitter:SetScript("OnMouseDown", function(self)
    self.fpnDrag = true
    self:SetScript("OnUpdate", function(s)
      if not s.fpnDrag then return end
      local plan = D.Q.lastPlan
      if not plan then return end
      local body = nil
      for _, r in ipairs(plan.rects) do
        if r.name == "questsBody" then body = r break end
      end
      if not body then return end
      local cx, cy
      if GetCursorPosition then
        local ok, x, y = pcall(GetCursorPosition)
        if ok then cx, cy = x, y end
      end
      if not cx then return end
      local scale = D.Q.win and D.Q.win.GetEffectiveScale and D.Q.win:GetEffectiveScale() or 1
      if scale == 0 then scale = 1 end
      -- Convert screen coords to top-left window coords.
      local wx, wy
      if D.Q.win and D.Q.win.GetLeft then
        wx = D.Q.win:GetLeft()
        wy = D.Q.win:GetTop()
      end
      if not wx or not wy then return end
      local lx = cx / scale - wx
      local ly = wy - cy / scale
      local share
      if plan.mode == "side" then
        share = (lx - body.x) / math.max(1, body.w)
      else
        share = (ly - body.y) / math.max(1, body.h)
      end
      if share < 0.28 then share = 0.28 end
      if share > 0.62 then share = 0.62 end
      D.Q.listShare = share
      local db = D.getDB()
      if db then db.questListShare = share end
      D.ns.Quests_Layout()
    end)
  end)
  splitter:SetScript("OnMouseUp", function(self)
    self.fpnDrag = nil
    self:SetScript("OnUpdate", nil)
  end)
  splitter:SetScript("OnHide", function(self)
    self.fpnDrag = nil
    self:SetScript("OnUpdate", nil)
  end)
  D.Q.splitter = splitter

  local slider = CreateFrame("Slider", "ForeverPriceNotesQuestSlider", listCol, "UIPanelScrollBarTemplate")
  slider:SetWidth(D.ns.LAYOUT_SCROLL_TRACK_W or 16)
  local _g = D.ns.LAYOUT_SCROLL_GUTTER or 22
  local _tw = D.ns.LAYOUT_SCROLL_TRACK_W or 16
  local _bh = D.ns.LAYOUT_SCROLL_BTN_H or 16
  local _in = -math.floor(((_g - _tw) / 2) + 0.5)
  slider:SetPoint("TOPRIGHT", listCol, "TOPRIGHT", _in, -_bh)
  slider:SetPoint("BOTTOMRIGHT", listCol, "BOTTOMRIGHT", _in, _bh)
  -- 0.19.8: replace UIPanelScrollBarTemplate OnValueChanged before SetMinMaxValues.
  slider:SetScript("OnValueChanged", function(self, value)
    local v = math.floor((tonumber(value) or 0) + 0.5)
    if v ~= D.getListOffset() then
      D.setListOffset( v)
      D.ns.Quests_PaintList()
    end
  end)
  slider:SetMinMaxValues(0, 0)
  slider:SetValueStep(1)
  slider:SetObeyStepOnDrag(true)
  D.Q.slider = slider

  listCol:EnableMouseWheel(true)
  listCol:SetScript("OnMouseWheel", function(_, delta)
    -- 0.3.35: clamp by the rows actually shown (was the 18-row pool, so
    -- the wheel could not reach the last rows of a short list pane).
    local maxOff = math.max(0, #D.getListRows() - D.visibleCap())
    D.setListOffset( math.max(0, math.min(maxOff, D.getListOffset() - delta * 3)))
    if D.Q.slider then D.Q.slider:SetValue(D.getListOffset()) end
    D.ns.Quests_PaintList()
  end)

  D.Q.rows = {}
  for i = 1, D.ns.QUEST_ROW_CAP do
    local b = CreateFrame("Button", nil, listCol)
    b:SetHeight(18)
    b:SetPoint("TOPLEFT", listCol, "TOPLEFT", 0, -((i - 1) * 18))
    b:SetPoint("TOPRIGHT", listCol, "TOPRIGHT", -(D.ns.LAYOUT_SCROLL_GUTTER or 22), -((i - 1) * 18))
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    D.fill(b.bg, 0.08, 0.08, 0.08, 0.4)
    b.txt = D.mkFs(b, "GameFontHighlightSmall")
    b.txt:SetPoint("LEFT", b, "LEFT", 4, 0)
    b.txt:SetPoint("RIGHT", b, "RIGHT", -52, 0)
    b.txt:SetWordWrap(false)
    b.sub = D.mkFs(b, "GameFontDisableSmall", 0.7, 0.7, 0.7)
    b.sub:SetPoint("RIGHT", b, "RIGHT", -2, 0)
    b.sub:SetJustifyH("RIGHT")
    if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
    b:SetScript("OnClick", function(self, button)
      local rec = self.rec
      if not rec then return end
      if rec.kind == "alt" then D.stepChar(button == "RightButton" and -1 or 1) return end -- 0.4.1
      -- 0.3.49: right-click a reward or drop item to share its price line.
      -- Filter chips (class/spec/category) keep their own right-click step.
      if button == "RightButton" then
        local item
        if rec.hit and rec.hit.item then item = rec.hit.item end
        if rec.kind == "tierreward" then item = rec.item end -- 0.10.0
        if item and D.ns.ItemShare_OnRowClick then
          D.ns.ItemShare_OnRowClick(self, button, item)
        end
        return
      end
      if rec.kind == "zone" and rec.search then
        D.getSearchClosed()[rec.key] = rec.open and true or nil
        D.refreshList()
      elseif rec.kind == "gsum" then
        -- 0.8.0: the group summary line under a closed zone opens that zone.
        if D.getSearchText() ~= "" and (not D.ns.QS or D.ns.QS.Fold(D.getSearchText()) ~= "") then D.getSearchZones()[rec.key] = true
        else D.getOpenZones()[rec.key] = true end
        D.refreshList()
      elseif rec.kind == "zone" then
        -- 0.3.35: toggle from what is shown (attune headers start open).
        -- 0.3.44: while searching, the toggle is kept for this search only.
        -- 0.9.0: Rep sections and their zones keep their own open state (openZones "__rep:...").
        if rec.rep then D.getOpenZones()[rec.key] = (not rec.open) and true or false
        elseif D.getSearchText() ~= "" and (not D.ns.QS or D.ns.QS.Fold(D.getSearchText()) ~= "") then D.getSearchZones()[rec.key] = not rec.open
        else D.getOpenZones()[rec.key] = not rec.open end
        D.refreshList()
      elseif rec.kind == "quest" then
        if rec.noDetail then return end -- 0.10.0: a Tier 0.5 step the quest data has no entry for (it is only listed)
        D.selectQuest(rec.id)
      elseif rec.kind == "tierreward" then
        -- 0.10.0: a Tier 0.5 reward is a real item link: click = the pinned item window, Shift-click = chat link,
        -- Ctrl-click = dressing room. Not cached yet: asked for once, the action runs when the client has it.
        local act = D.itemClickAction(button)
        local _, link = D.clientItem(rec.item)
        if link then
          D.Q.pendingItem = nil
          D.doItemAction(act, rec.item, link)
        else
          D.Q.pendingItem = { id = rec.item, act = act }
          D.requestItem(rec.item)
        end
      elseif rec.kind == "missing" then
        D.openMissing(rec)
      elseif (rec.kind == "hit" or rec.kind == "hitloc") and rec.hit.kind == "r" then
        D.Q.openReward(rec.hit)
      elseif (rec.kind == "hit" or rec.kind == "hitloc") and rec.hit.kind == "d" then
        -- 0.3.42: a boss drop opens that dungeon's drop list on the Notes map.
        -- 0.3.44: a world drop has no instance list to open.
        if D.ns.Map_ShowLoot and not rec.hit.world and not rec.hit.few then D.ns.Map_ShowLoot(rec.hit.inst, rec.hit.item) end
      elseif rec.kind == "hit" or rec.kind == "hitloc" then
        D.pinHit(rec.hit)
      end
    end)
    -- 0.3.41: Pin button on search hits (inside the row, left of the gutter).
    local pin = D.mkBtn(b, D.ns.QUEST_PIN_BTN_W or 34, 16, "Pin", function(self)
      local row = self:GetParent()
      if row and row.rec and row.rec.hit then D.pinHit(row.rec.hit) end
    end)
    pin:SetPoint("RIGHT", b, "RIGHT", -2, 0)
    pin:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      if GameTooltip.SetText then GameTooltip:SetText("Pin on the Notes map") end
      if GameTooltip.AddLine then
        GameTooltip:AddLine("Shows every known spawn in that zone and shades where they cluster.", 1, 1, 1, true)
      end
      GameTooltip:Show()
    end)
    pin:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    pin:Hide()
    b.pin = pin
    b:SetScript("OnEnter", function(self)
      if not self.rec or not GameTooltip then return end
      local rec = self.rec
      self.fpnHitItem = nil
      local full
      if rec.kind == "quest" then
        full = (rec.label or "") .. "  " .. (rec.q and rec.q.n or "Unnamed quest")
      elseif rec.kind == "zone" then
        full = rec.title
      end
      local need, have
      if self.txt and self.txt.GetStringWidth then
        local ok, w = pcall(self.txt.GetStringWidth, self.txt)
        if ok then need = tonumber(w) end
      end
      if self.txt and self.txt.GetWidth then
        have = tonumber(self.txt:GetWidth())
      end
      -- 0.10.0: the Tier 0.5 header and reward rows explain themselves.
      if rec.kind == "zone" and rec.tier then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetText then GameTooltip:SetText(rec.title or "") end
        if GameTooltip.AddLine and rec.total then
          GameTooltip:AddLine(string.format("Steps done: %d of %d  (%d left)", rec.done or 0, rec.total, rec.total - (rec.done or 0)), 1, 1, 1, true)
          GameTooltip:AddLine("The whole Dungeon Set 2 chain in order. Only 4 steps differ per class (An Earnest Proposition, Just Compensation, Anthion's Parting Words, Saving the Best for Last); the rest is shared. A step counts done when any of its quest numbers is done.", 0.7, 0.7, 0.7, true)
          GameTooltip:AddLine("Paladin chain, Holy rewards shown (hover a reward for the other two).", 0.55, 0.85, 1, true)
        end
        GameTooltip:Show()
        return
      end
      if rec.kind == "tierreward" then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local real = D.hitItemTooltip(self, rec.item)
        if not real and GameTooltip.SetText then GameTooltip:SetText(rec.name or "Item", 1, 1, 1) end
        if GameTooltip.AddLine then
          GameTooltip:AddLine("Tier 0.5 reward: " .. (rec.slot or "") .. " (" .. (rec.specLabel or "") .. " variant)", 0.55, 0.85, 1, true)
          if rec.others and rec.others ~= "" then GameTooltip:AddLine("Other variants: " .. rec.others, 0.7, 0.7, 0.7, true) end
          GameTooltip:AddLine(rec.choiceSeen and "The quest lets you choose one of the three variants (seen in Forever, per ForeverDB)."
            or "Expected: choose one of the three variants, like the first step (this step's reward is not recorded in Forever yet).", 0.55, 0.85, 1, true)
          GameTooltip:AddLine("Click: item window  ·  Shift-click: link in chat  ·  Ctrl-click: try it on  ·  Right-click: share", 0.7, 0.7, 0.7, true)
        end
        GameTooltip:Show()
        return
      end
      -- 0.4.1: group headers always explain their counts; the Missing rewards and character rows explain themselves.
      if rec.kind == "zone" and rec.total and D.ns.QP then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetText then GameTooltip:SetText(rec.title or "") end
        if GameTooltip.AddLine then
          local who = D.Q.viewChar and D.charLabel(D.Q.viewChar) or (D.charLabel(D.myCharKey()) .. " (you)")
          if rec.emptyRaid then
            GameTooltip:AddLine("No quest in the quest data names this raid yet.", 1, 1, 1, true)
          else
            GameTooltip:AddLine(string.format("%d of %d %s done, %d left  (%s)", rec.done or 0, rec.total, rec.total == 1 and "quest" or "quests",
              rec.total - (rec.done or 0), who), 1, 1, 1, true)
            GameTooltip:AddLine("Counts every quest in this group this character can do, whatever the search or status filter. Can't do quests are not counted. Needs a crafted item quests are counted (those items can be bought).", 0.7, 0.7, 0.7, true)
            if rec.rep == "main" then -- 0.9.1: one quest of each pick-one set counts
              GameTooltip:AddLine("Pick-one quests: only one of each set can be done, so only one is counted (the one with the most rep, then the most xp). The others stay listed, tagged \"pick one, not counted\".", 0.7, 0.7, 0.7, true)
            end
            GameTooltip:AddLine(string.format("Rows listed now: %d (the first step of each chain, or the search and filter matches).", rec.count or 0), 0.7, 0.7, 0.7, true)
            if rec.groups then
              for _, k in ipairs(D.ns.QG and D.ns.QG.ORDER or {}) do
                if rec.groups[k] then
                  local tag = (D.ns.QG.Counts and D.ns.QG.Counts(k)) and "in the total" or "own group, not in the total"
                  GameTooltip:AddLine(string.format("%s: %d (%s)", D.ns.QG.TITLE[k], rec.groups[k], tag), 0.7, 0.7, 0.7, true)
                end
              end
            end
          end
          if rec.right then GameTooltip:AddLine(rec.right, 0.95, 0.70, 0.25, true) end
          local ri = rec.raid
          if ri and ri.unconfirmed then
            GameTooltip:AddLine("The quest data does not name one raid for these quests, so none is guessed.", 0.95, 0.70, 0.25, true)
          elseif ri then
            local A = D.ns.Quest_RaidAttribution and D.ns.Quest_RaidAttribution()
            local R = A and A.raids[ri.key]
            GameTooltip:AddLine("Raid: " .. ri.name .. "  ·  " .. D.ns.QP.RaidStatusText(R, D.ns.goldRaidsOpen and D.ns.goldRaidsOpen()), 0.55, 0.85, 1, true)
          end
          if not D.ns.Quest_HasCompletedList() and not D.Q.viewChar then
            GameTooltip:AddLine("The game has not sent the full completed list yet; counts may rise.", 0.95, 0.70, 0.25, true)
          end
        end
        GameTooltip:Show()
        return
      end
      if rec.kind == "missing" then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetText then GameTooltip:SetText("Missing rewards: " .. (rec.title or "")) end
        if GameTooltip.AddLine then
          GameTooltip:AddLine("Reward items from the quests here that are not done yet. The reward filters (category, type, slot, BiS) apply.", 1, 1, 1, true)
          local res = D.missingFor(rec.key, rec.gids)
          if res then
            GameTooltip:AddLine(string.format("%d item%s from %d quest%s", res.items, res.items == 1 and "" or "s",
              res.questCount, res.questCount == 1 and "" or "s"), 0.55, 0.85, 1)
          end
          GameTooltip:AddLine("Click to list them on the right; click a quest there to open it.", 0.7, 0.7, 0.7, true)
        end
        GameTooltip:Show()
        return
      end
      if rec.kind == "alt" then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetText then GameTooltip:SetText("Whose quests the list counts") end
        if GameTooltip.AddLine then
          local now = time and time() or 0
          for _, c in ipairs(rec.chars) do
            local me = c.key == D.myCharKey()
            local line = D.charLabel(c.key) .. (me and " (you, live)" or "")
            if c.rec then
              line = line .. (c.rec.class and ("  ·  " .. c.rec.class) or "") .. "  ·  " .. #c.rec.ids .. " done"
              if not me then line = line .. "  ·  " .. D.ns.QP.AgeText(now - (c.rec.t or 0)) end
            end
            GameTooltip:AddLine(line, 1, 1, 1)
          end
          GameTooltip:AddLine("Click: next character. Right-click: previous.", 0.7, 0.7, 0.7, true)
          GameTooltip:AddLine("Each character's completed list is saved when it logs in and when it turns in a quest.", 0.7, 0.7, 0.7, true)
        end
        GameTooltip:Show()
        return
      end
      if (rec.kind == "hit" or rec.kind == "hitloc") and rec.hit.kind == "d" then
        local h = rec.hit
        local RW = D.ns.RW
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local real = D.hitItemTooltip(self, h.item)
        if not real and GameTooltip.SetText then GameTooltip:SetText(RW.ColoredName(h.item)) end
        if GameTooltip.AddLine then
          local it = RW.Item(h.item)
          local tt = it and RW.TypeText(it) or ""
          if not real and tt ~= "" then GameTooltip:AddLine(tt, 1, 1, 1) end
          if not real and it and (tonumber(it[6]) or 0) > 1 then GameTooltip:AddLine("Requires level " .. it[6], 1, 1, 1) end
          GameTooltip:AddLine(RW.DropFromText(h), 0.55, 0.85, 1, true)
          if h.bisLevels then GameTooltip:AddLine(RW.BisLevelsText(h.bisLevels) .. " for " .. D.clsLabel(D.getRwCls()) .. " " .. D.rwSpecLabel(), 0.4, 0.9, 0.4) end
          GameTooltip:AddLine("Drops: " .. RW.SOURCE .. ", checked with ForeverDB", 0.6, 0.6, 0.6)
          if not h.world and not h.few then GameTooltip:AddLine("Click to open the drop list on the Notes map.", 0.7, 0.7, 0.7, true) end
        end
        GameTooltip:Show()
        return
      end
      if (rec.kind == "hit" or rec.kind == "hitloc") and rec.hit.kind == "r" then
        -- 0.3.42: a reward hit explains itself in full on hover.
        local h = rec.hit
        local RW = D.ns.RW
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local real = D.hitItemTooltip(self, h.item)
        if not real and GameTooltip.SetText then GameTooltip:SetText(RW.ColoredName(h.item)) end
        if GameTooltip.AddLine then
          local it = RW.Item(h.item)
          local tt = it and RW.TypeText(it) or ""
          if not real and tt ~= "" then GameTooltip:AddLine(tt, 1, 1, 1) end
          if not real and it and (tonumber(it[6]) or 0) > 1 then GameTooltip:AddLine("Requires level " .. it[6], 1, 1, 1) end
          GameTooltip:AddLine("Quest reward" .. (h.choice and " (choose one)" or " (always given)") .. ((h.n or 1) > 1 and (", x" .. h.n) or ""), 0.55, 0.85, 1)
          GameTooltip:AddLine(D.ns.Quests_RewardFromText(h), 1, 1, 1, true)
          if h.bisLevels then GameTooltip:AddLine(RW.BisLevelsText(h.bisLevels) .. " for " .. D.clsLabel(D.getRwCls()) .. " " .. D.rwSpecLabel(), 0.4, 0.9, 0.4) end
          GameTooltip:AddLine("Rewards: " .. RW.SOURCE, 0.6, 0.6, 0.6)
          GameTooltip:AddLine("Click to open the quest and its whole chain.", 0.7, 0.7, 0.7, true)
        end
        GameTooltip:Show()
        return
      end
      if rec.kind == "hit" or rec.kind == "hitloc" then
        -- 0.3.41: every search hit explains itself on hover (full name too).
        local h = rec.hit
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        -- 0.4.0: a quest item with one item number shows the game's item
        -- tooltip; a name shared by several items keeps the name only.
        local real = h.kind == "i" and type(h.ids) == "table" and #h.ids == 1 and D.hitItemTooltip(self, h.ids[1])
        if not real and GameTooltip.SetText then GameTooltip:SetText(h.name or "") end
        if GameTooltip.AddLine then
          GameTooltip:AddLine(D.ns.QS.KIND_WORD[h.kind] or "Result", 0.55, 0.85, 1)
          GameTooltip:AddLine(D.ns.QS.FormatLoc(h.loc), 1, 1, 1, true)
          if h.kind ~= "z" then GameTooltip:AddLine("Position: " .. D.ns.QS.SOURCE, 0.6, 0.6, 0.6) end
          GameTooltip:AddLine("Click Pin (or this row) to show it on the Notes map.", 0.7, 0.7, 0.7, true)
        end
        GameTooltip:Show()
        return
      end
      -- 0.3.41: a cut name ("...") always gets its full text on hover.
      local cut = false
      if self.txt and self.txt.IsTruncated then
        local ok, v = pcall(self.txt.IsTruncated, self.txt)
        cut = ok and v == true
      end
      local tagFull = rec.kind == "quest" and self.fpnTagFull or nil
      if full and (cut or (need and have and need > have + 1) or tagFull) then
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetText then GameTooltip:SetText(full) end
        if tagFull and GameTooltip.AddLine then
          GameTooltip:AddLine((tagFull:gsub("^%s+", "")), 0.95, 0.70, 0.25)
        end
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
    D.Q.rows[i] = b
  end

  D.Q.empty = D.mkFs(listCol, "GameFontDisable", 0.7, 0.7, 0.7)
  D.Q.empty:SetPoint("TOPLEFT", listCol, "TOPLEFT", 8, -8)
  D.Q.empty:SetPoint("TOPRIGHT", listCol, "TOPRIGHT", -20, -8)
  D.Q.empty:SetJustifyH("LEFT")
  D.Q.empty:Hide()

  -- Mid: detail
  local mid = CreateFrame("Frame", nil, body)
  D.Q.mid = mid
  mid.bg = mid:CreateTexture(nil, "BACKGROUND")
  mid.bg:SetAllPoints()
  D.fill(mid.bg, 0.06, 0.06, 0.07, 0.55)

  D.Q.dTitle = D.mkFs(mid, "GameFontNormal")
  D.Q.dTitle:SetPoint("TOPLEFT", mid, "TOPLEFT", 8, -6)
  D.Q.dTitle:SetPoint("TOPRIGHT", mid, "TOPRIGHT", -8, -6)
  D.Q.dTitle:SetText("Select a quest")
  D.Q.dTitle:SetWordWrap(true)
  if D.Q.dTitle.SetJustifyV then D.Q.dTitle:SetJustifyV("TOP") end

  D.Q.dMeta = D.mkFs(mid, "GameFontDisableSmall", 0.7, 0.7, 0.7)
  D.Q.dMeta:SetPoint("TOPLEFT", D.Q.dTitle, "BOTTOMLEFT", 0, -2)
  D.Q.dMeta:SetPoint("TOPRIGHT", D.Q.dTitle, "BOTTOMRIGHT", 0, -2)

  D.Q.linkBtn = D.mkBtn(mid, 150, 20, "Track in note ▾", D.onLinkClick)
  D.Q.linkBtn:SetPoint("TOPLEFT", D.Q.dMeta, "BOTTOMLEFT", 0, -4)
  D.Q.linkMeasure = D.mkFs(mid, "GameFontNormal")
  D.Q.linkMeasure:Hide()
  D.Q.linkBtn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    local full = D.Q.linkBtnFull or (self.GetText and self:GetText()) or "Track in note ▾"
    if GameTooltip.SetText then GameTooltip:SetText(full) end
    if GameTooltip.AddLine then
      GameTooltip:AddLine(D.Q.TRACK_TIP or "Pick a note to track this quest in. Checked notes already track it.", 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
  end)
  D.Q.linkBtn:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)

  -- Multi-line read-only body. Never auto-focused, never writes SavedVariables.
  local dBody = CreateFrame("EditBox", "ForeverPriceNotesQuestDetail", mid)
  dBody:SetMultiLine(true)
  dBody:SetAutoFocus(false)
  dBody:EnableMouse(true)
  dBody:SetFontObject(GameFontHighlightSmall or GameFontHighlight)
  dBody:SetTextInsets(4, 4, 4, 4)
  dBody:SetPoint("TOPLEFT", D.Q.linkBtn, "BOTTOMLEFT", 0, -4)
  dBody:SetPoint("BOTTOMRIGHT", mid, "BOTTOMRIGHT", -4, 4)
  dBody:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  dBody:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  -- Read-only: keep the displayed text if the user types (do not write to a note).
  dBody:SetScript("OnTextChanged", function(self, user)
    if user and D.Q.dBodyText and self:GetText() ~= D.Q.dBodyText then
      self:SetText(D.Q.dBodyText)
    end
  end)
  D.Q.dBody = dBody
  dBody:Hide()
  -- 0.3.9: wrapped, scrollable detail text so pickup/objectives/rewards stay readable.
  local dScroll = CreateFrame("ScrollFrame", "ForeverPriceNotesQuestDetailScroll", mid)
  dScroll:EnableMouseWheel(true)
  local dChild = CreateFrame("Frame", "ForeverPriceNotesQuestDetailChild", dScroll)
  dChild:SetWidth(200)
  dChild:SetHeight(80)
  local dText = dChild:CreateFontString(nil, "OVERLAY")
  D.fontObject(dText, "GameFontHighlightSmall")
  dText:SetPoint("TOPLEFT", dChild, "TOPLEFT", 0, 0)
  dText:SetJustifyH("LEFT")
  dText:SetJustifyV("TOP")
  if dText.SetWordWrap then pcall(dText.SetWordWrap, dText, true) end
  if dText.SetNonSpaceWrap then pcall(dText.SetNonSpaceWrap, dText, true) end
  dScroll:SetScrollChild(dChild)
  dScroll:SetScript("OnMouseWheel", function(self, delta)
    local cur = self.GetVerticalScroll and (self:GetVerticalScroll() or 0) or 0
    cur = cur - (delta or 0) * 28
    if cur < 0 then cur = 0 end
    local maxV = 0
    if self.GetVerticalScrollRange then
      maxV = tonumber(self:GetVerticalScrollRange()) or 0
    end
    if maxV <= 0 and Q.dChild and Q.dChild.GetHeight and self.GetHeight then
      maxV = (tonumber(Q.dChild:GetHeight()) or 0) - (tonumber(self:GetHeight()) or 0)
      if maxV < 0 then maxV = 0 end
    end
    if cur > maxV then cur = maxV end
    if self.SetVerticalScroll then self:SetVerticalScroll(cur) end
    if Q.dSlider and Q.dSlider.SetValue then Q.dSlider:SetValue(cur) end
  end)
  D.Q.dScroll, D.Q.dChild, D.Q.dText = dScroll, dChild, dText
  local dSlider = CreateFrame("Slider", "ForeverPriceNotesQuestDetailSlider", mid, "UIPanelScrollBarTemplate")
  dSlider:SetWidth(D.ns.LAYOUT_SCROLL_TRACK_W or 16)
  -- 0.19.8: replace UIPanelScrollBarTemplate OnValueChanged before SetMinMaxValues.
  -- mid is a Frame; the custom handler scrolls dScroll, not mid.
  dSlider:SetScript("OnValueChanged", function(self, value)
    if D.Q.dScroll and D.Q.dScroll.SetVerticalScroll then
      pcall(D.Q.dScroll.SetVerticalScroll, D.Q.dScroll, value or 0)
    end
  end)
  dSlider:SetMinMaxValues(0, 0)
  dSlider:SetValueStep(1)
  if dSlider.SetObeyStepOnDrag then dSlider:SetObeyStepOnDrag(true) end
  D.Q.dSlider = dSlider

  -- Right: chain
  local right = CreateFrame("Frame", nil, body)
  D.Q.right = right
  right.bg = right:CreateTexture(nil, "BACKGROUND")
  right.bg:SetAllPoints()
  D.fill(right.bg, 0.05, 0.06, 0.08, 0.55)

  D.Q.chainTitle = D.mkFs(right, "GameFontNormal", 0.95, 0.82, 0.40)
  D.Q.chainTitle:SetPoint("TOPLEFT", right, "TOPLEFT", 8, -6)
  D.Q.chainTitle:SetText("Quest chain")

  -- Color key (always visible; lesson 59: colors need a key).
  D.Q.chainHint = D.mkFs(right, "GameFontDisableSmall", 0.6, 0.6, 0.6)
  D.Q.chainHint:SetPoint("TOPLEFT", D.Q.chainTitle, "BOTTOMLEFT", 0, -1)
  D.Q.chainHint:SetText(D.chainKeyText())
  D.Q.chainHint:SetWordWrap(false)
  local keyHit = CreateFrame("Frame", nil, right)
  keyHit:SetAllPoints(D.Q.chainHint)
  keyHit:EnableMouse(true)
  keyHit:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetText then GameTooltip:SetText("Quest chain colors") end
    if GameTooltip.AddLine then
      local c = D.ns.QUEST_CHAIN_COLORS
      GameTooltip:AddLine("Green: completed", c.done[1], c.done[2], c.done[3])
      GameTooltip:AddLine("Yellow: currently on (in your quest log, or the next step you can take)", c.current[1], c.current[2], c.current[3], true)
      GameTooltip:AddLine("Gray: upcoming", c.upcoming[1], c.upcoming[2], c.upcoming[3])
      GameTooltip:AddLine("The selected step has a > marker and a lit background. Click any step: the whole chain stays.", 1, 1, 1, true)
    end
    GameTooltip:Show()
  end)
  keyHit:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  D.Q.chainKeyHit = keyHit

  D.Q.chainMore = D.mkFs(right, "GameFontDisableSmall", 0.6, 0.6, 0.6)
  D.Q.chainMore:SetText("")

  D.Q.chainRows = {}
  local rowH = D.ns.QUEST_CHAIN_ROW_H
  for i = 1, D.ns.QUEST_CHAIN_POOL or 30 do
    local b = CreateFrame("Button", nil, right)
    b:SetHeight(rowH)
    b:SetPoint("TOPLEFT", right, "TOPLEFT", 4, -34 - (i - 1) * rowH)
    b:SetPoint("TOPRIGHT", right, "TOPRIGHT", -(4 + (D.ns.LAYOUT_SCROLL_GUTTER or 22)), -34 - (i - 1) * rowH)
    b.bg = b:CreateTexture(nil, "BACKGROUND")
    b.bg:SetAllPoints()
    D.fill(b.bg, 0.06, 0.06, 0.08, 0.35)
    -- Selected-step marker: a bar on the left edge, separate from the text color.
    b.mark = b:CreateTexture(nil, "ARTWORK")
    b.mark:SetPoint("TOPLEFT", b, "TOPLEFT", 0, 0)
    b.mark:SetPoint("BOTTOMLEFT", b, "BOTTOMLEFT", 0, 0)
    b.mark:SetWidth(3)
    D.fill(b.mark, 1, 1, 1, 0.9)
    b.mark:Hide()
    b.txt = D.mkFs(b, "GameFontHighlightSmall")
    b.txt:SetPoint("LEFT", b, "LEFT", 6, 0)
    b.txt:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    b.txt:SetWordWrap(false)
    b:SetScript("OnClick", function(self)
      if self.qid then D.selectQuest(self.qid, true) end
    end)
    b:SetScript("OnEnter", function(self)
      if not self.fpnRec or not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_LEFT")
      if GameTooltip.SetText then GameTooltip:SetText(self.fpnFull or "") end
      if GameTooltip.AddLine then
        local st = self.fpnRec.state or "upcoming"
        local c = D.ns.QUEST_CHAIN_COLORS[st]
        GameTooltip:AddLine(D.ns.QUEST_CHAIN_WORDS[st] or "", c[1], c[2], c[3])
        local role = self.fpnRec.role == "pre" and "Before the selected quest"
          or (self.fpnRec.role == "this" and "Selected quest" or "After the selected quest")
        GameTooltip:AddLine(role, 0.8, 0.8, 0.8)
        if D.ns.Quest_IsAttuneUnconfirmed(self.fpnRec.id) then
          GameTooltip:AddLine("UNCONFIRMED for Forever", 0.95, 0.70, 0.25)
        end
      end
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    b:Hide()
    D.Q.chainRows[i] = b
  end
  right:EnableMouseWheel(true)
  right:SetScript("OnMouseWheel", function(_, delta)
    local data = D.Q.chainData
    local n = data and data.list and #data.list or 0
    local vis = D.Q.chainVisible or #D.Q.chainRows
    local maxOff = math.max(0, n - vis)
    D.Q.chainOffset = math.max(0, math.min(maxOff, (D.Q.chainOffset or 0) - (delta or 0) * 2))
    D.ns.Quests_PaintChain()
  end)
  local cSlider = CreateFrame("Slider", "ForeverPriceNotesQuestChainSlider", right, "UIPanelScrollBarTemplate")
  cSlider:SetWidth(D.ns.LAYOUT_SCROLL_TRACK_W or 16)
  -- 0.19.8: replace UIPanelScrollBarTemplate OnValueChanged before SetMinMaxValues.
  cSlider:SetScript("OnValueChanged", function(_, value)
    local v = math.floor((tonumber(value) or 0) + 0.5)
    if v ~= (D.Q.chainOffset or 0) then
      D.Q.chainOffset = v
      D.ns.Quests_PaintChain()
    end
  end)
  cSlider:SetMinMaxValues(0, 0)
  cSlider:SetValueStep(1)
  if cSlider.SetObeyStepOnDrag then cSlider:SetObeyStepOnDrag(true) end
  cSlider:Hide()
  D.Q.chainSlider = cSlider

  D.Q.countFs = D.mkFs(panel, "GameFontDisableSmall", 0.6, 0.6, 0.6)
  D.Q.countFs:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 8, 3)
  D.Q.countFs:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 3)
  if D.Q.countFs.SetWordWrap then D.Q.countFs:SetWordWrap(false) end -- 0.3.48: one line, cut at the box edge (fontstring_bounds)

  -- 0.3.33: the note's tracked-quests block lives in QuestTrack.lua.

  D.paintChipState()
  return panel
end


function ns.Quests_Build(win, hooks)
  -- 0.14.3: the panel builder takes its file locals through QDeps so this
  -- function stays far under Lua 5.1's 60-upvalue limit.
  return questsBuildBody(QDeps, win, hooks)
end

-- 0.3.33: ns.Linked_Refresh / ns.Linked_Layout are in QuestTrack.lua.
-- Repaint the open quest page after a track / untrack from the note.
function ns.Quests_OnTrackChanged()
  if shown then paintDetail() end
end

function ns.Quests_Layout(top)
  if not Q.panel or not Q.win then return end
  if not shown then
    Q.panel:Hide()
    if Q.splitter then Q.splitter:Hide() end
    return
  end
  if type(top) == "number" then Q.lastTop = top end
  top = Q.lastTop or top or 78

  local winW = tonumber(Q.win.GetWidth and Q.win:GetWidth()) or ns.WINDOW_DEFAULT_W or 720
  local winH = tonumber(Q.win.GetHeight and Q.win:GetHeight()) or ns.WINDOW_DEFAULT_H or 440
  local db = getDB()
  if not Q.listShare then
    Q.listShare = db and tonumber(db.questListShare) or 0.40
  end
  detectFaction()
  local killOn, miniOn, goldOn, goldHasLast = true, true, true, true
  if ns.Kill_IsOn then killOn = ns.Kill_IsOn() and true or false end
  local tabRows = tonumber(ns._fpnTabRows) or 1

  local plan = ns.Layout_Plan(winW, winH, {
    mapVisible = ns.Map_IsVisible and ns.Map_IsVisible() or false,
    questsShown = true,
    tabRows = tabRows,
    contentTop = top + 4,
    listShare = Q.listShare,
    factionLabel = ns.QG and (ns.QG.FactionLabel(factionStep, myFaction)) or "Faction",
    profLabel = ns.QG and (ns.QG.ProfLabel(profStep)) or "Profs: auto",
    killOn = killOn, miniOn = miniOn, goldOn = goldOn, goldHasLast = goldHasLast,
    detailTitle = selectedId and (function()
      local q = ns.Quest_Get(selectedId)
      if not q then return "Select a quest" end
      local lv = q.lv and ("[" .. tostring(q.lv) .. "]  ") or ""
      return lv .. (q.n or "Unnamed quest")
    end)() or "Select a quest",
    detailMeta = selectedId and ("ID " .. selectedId) or "ID",
    linkLabel = (Q.linkLabelFull and Q.linkLabelFull()) or "Track in note ▾",
    rewardLabels = rwLabels(),
    repOn = repFid ~= nil, -- 0.9.0
    repLines = Q.repLines and #Q.repLines or 1,
  })
  Q.lastPlan = plan

  local by = {}
  for i = 1, #plan.rects do
    by[plan.rects[i].name] = plan.rects[i]
  end
  Q.lastPlanBy = by
  local function apply(f, r, hideIfNil)
    if not f then return end
    if not r then
      if hideIfNil then f:Hide() end
      return
    end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", Q.win, "TOPLEFT", r.x, -r.y)
    if f.SetWidth then f:SetWidth(math.max(1, r.w)) end
    if f.SetHeight then f:SetHeight(math.max(1, r.h)) end
    f:Show()
  end

  local pan = by.questsPanel
  apply(Q.panel, pan)
  if Q.top then
    local h = (by.questsBody and by.questsBody.y or (pan.y + 80)) - pan.y
    Q.top:ClearAllPoints()
    Q.top:SetPoint("TOPLEFT", Q.win, "TOPLEFT", pan.x, -pan.y)
    Q.top:SetWidth(pan.w)
    Q.top:SetHeight(math.max(20, h))
    Q.top:Show()
  end
  apply(Q.search, by.search)
  apply(Q.searchHint, nil)
  if Q.searchHint and by.search and by.search.label then Q.searchHint:SetText(by.search.label) end
  if Q.searchHint and (searchText == "") then
    -- keep hint over the search box
    if by.search then
      Q.searchHint:ClearAllPoints()
      Q.searchHint:SetPoint("TOPLEFT", Q.search, "TOPLEFT", 8, -3)
      Q.searchHint:SetPoint("TOPRIGHT", Q.search, "TOPRIGHT", -8, -3) -- 0.3.48: a width
    end
  end
  apply(Q.factionBtn, by.faction)
  apply(Q.profBtn, by.profs)
  do
    local short = (by.profs and by.profs.short) and true or false
    if short ~= (Q.pickShort == true) then Q.pickShort = short; paintChipState() end
  end
  apply(Q.clearBtn, by.clear)
  -- 0.9.0 Rep row and summary band. A window resize closes the faction list (lesson 5).
  apply(Q.repPrev, by.repPrev, true)
  apply(Q.repPick, by.repPick, true)
  apply(Q.repNext, by.repNext, true)
  apply(Q.repOff, by.repOff, true)
  apply(Q.repBand, by.repBand, true)
  Q.repBandRect = by.repBand
  do
    local wh = tostring(winW) .. "x" .. tostring(winH)
    if Q.repDropWH and Q.repDropWH ~= wh then closeRepDrop() end
    Q.repDropWH = wh
    if Q.trackDropWH and Q.trackDropWH ~= wh then
      if Q.closeTrackDrop then Q.closeTrackDrop() end
    end
    Q.trackDropWH = wh
  end
  if Q.paintRepLabel then Q.paintRepLabel() end
  if Q.paintRepBand then Q.paintRepBand() end
  -- Status + chips from the plan.
  local stMap = { All = "status:All", Remaining = "status:Remaining", ["In log"] = "status:In log", Completed = "status:Completed" }
  if Q.statuses then
    for name, b in pairs(Q.statuses) do
      apply(b, by[stMap[name]], true)
    end
  end
  local chMap = { Normal = "chip:Normal", Dungeon = "chip:Dungeon", Raid = "chip:Raid", Class = "chip:Class", Attune = "chip:Attune", Profession = "chip:Profession", Elite = "chip:Elite" }
  if Q.chips then
    for name, b in pairs(Q.chips) do
      apply(b, by[chMap[name]], true)
    end
  end
  if Q.rwBtns then
    for id, b in pairs(Q.rwBtns) do apply(b, by["reward:" .. id], true) end
  end
  apply(Q.listCol, by.list)
  apply(Q.splitter, by.splitter, true)
  apply(Q.mid, by.detail)
  apply(Q.dTitle, by.detailTitle)
  if Q.dTitle and by.detailTitle then
    if Q.dTitle.SetWordWrap then pcall(Q.dTitle.SetWordWrap, Q.dTitle, true) end
    if Q.dTitle.SetJustifyV then pcall(Q.dTitle.SetJustifyV, Q.dTitle, "TOP") end
  end
  apply(Q.dMeta, by.detailMeta, true)
  apply(Q.linkBtn, by.linkBtn, true)
  if Q.paintLinkBtn then Q.paintLinkBtn() end
  apply(Q.dScroll, by.detailBody, true)
  if by.detailBody then
    local textW = by.detailBody.w - (ns.LAYOUT_SCROLL_GUTTER or 22)
    if textW < 20 then textW = 20 end
    Q.dTextW = textW
    if Q.dChild and Q.dChild.SetWidth then Q.dChild:SetWidth(textW) end
    if Q.dText and Q.dText.SetWidth then Q.dText:SetWidth(textW) end
    if Q.dBodyText then setScrollText(Q.dBody, Q.dBodyText) end
    if Q.dSlider and by.detailBody then
      local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
      local btnH = ns.LAYOUT_SCROLL_BTN_H or 16
      local trackW = ns.LAYOUT_SCROLL_TRACK_W or 16
      local inset = -math.floor(((gutter - trackW) / 2) + 0.5)
      Q.dSlider:ClearAllPoints()
      if Q.dSlider.SetWidth then Q.dSlider:SetWidth(trackW) end
      Q.dSlider:SetPoint("TOPRIGHT", Q.dScroll, "TOPRIGHT", inset, -btnH)
      Q.dSlider:SetPoint("BOTTOMRIGHT", Q.dScroll, "BOTTOMRIGHT", inset, btnH)
      -- setScrollText hides the slider when there is nothing to scroll.
      local view = Q.dScroll and Q.dScroll.GetHeight and (tonumber(Q.dScroll:GetHeight()) or 0) or 0
      local childH = Q.dChild and Q.dChild.GetHeight and (tonumber(Q.dChild:GetHeight()) or 0) or 0
      if childH > view + 1 then Q.dSlider:Show() else Q.dSlider:Hide() end
    end
  end
  if by.chain then
    apply(Q.right, by.chain)
    apply(Q.chainTitle, by.chainTitle)
    apply(Q.chainHint, by.chainKey, true)
    apply(Q.chainMore, by.chainMore, true)
    -- 0.3.41: step rows and the chain scroll bar come from the plan.
    local rr = by.chainRows
    local rowH = ns.QUEST_CHAIN_ROW_H or 18
    local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
    local vis = 0
    if rr then
      vis = math.max(1, math.floor(rr.h / rowH))
      -- Fewer than 3 step rows is no chain: list it in the quest text.
      if vis < 3 then vis = 0 end
      for i = 1, #Q.chainRows do
        local b = Q.chainRows[i]
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", Q.win, "TOPLEFT", rr.x, -(rr.y + (i - 1) * rowH))
        b:SetWidth(math.max(1, rr.w - gutter))
        b:SetHeight(rowH)
      end
      if Q.chainSlider and by["scroll:chain:track"] then
        local t = by["scroll:chain:track"]
        Q.chainSlider:ClearAllPoints()
        Q.chainSlider:SetPoint("TOPLEFT", Q.win, "TOPLEFT", t.x, -t.y)
        Q.chainSlider:SetWidth(t.w)
        Q.chainSlider:SetHeight(math.max(1, t.h))
      end
    end
    Q.chainVisible = vis
    ns.Quests_PaintChain()
  else
    if Q.right then Q.right:Hide() end
    Q.chainVisible = 0
    if Q.chainRows then for i = 1, #Q.chainRows do Q.chainRows[i]:Hide() end end
    if Q.chainSlider then Q.chainSlider:Hide() end
  end
  -- Chain moved between the pane and the quest text: repaint the text.
  if selectedId and Q.chainInDetail ~= ((Q.chainVisible or 0) < 3) then paintDetail() end
  apply(Q.countFs, by.count)
  -- Row buttons fill the list pane.
  if Q.rows and by.list then
    local cap = ns.QUEST_ROW_CAP or 18
    local rowH = 18
    local visible = math.max(1, math.floor((by.list.h - 2) / rowH))
    Q.visibleRows = visible
    local gutter = ns.LAYOUT_SCROLL_GUTTER or 22
    local btnH = ns.LAYOUT_SCROLL_BTN_H or 16
    local trackW = ns.LAYOUT_SCROLL_TRACK_W or 16
    local inset = -math.floor(((gutter - trackW) / 2) + 0.5)
    for i = 1, cap do
      local b = Q.rows[i]
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", Q.listCol, "TOPLEFT", 0, -((i - 1) * rowH))
      b:SetPoint("TOPRIGHT", Q.listCol, "TOPRIGHT", -gutter, -((i - 1) * rowH))
      if i <= visible then b:Show() else b:Hide() end
    end
    if Q.slider then
      Q.slider:ClearAllPoints()
      if Q.slider.SetWidth then Q.slider:SetWidth(trackW) end
      -- Inset the track by the 16 px arrow-button height so the template
      -- up/down buttons stay inside the list gutter (Forever UI source).
      Q.slider:SetPoint("TOPRIGHT", Q.listCol, "TOPRIGHT", inset, -btnH)
      Q.slider:SetPoint("BOTTOMRIGHT", Q.listCol, "BOTTOMRIGHT", inset, btnH)
      Q.slider:Show()
    end
  end
  if ns.Quests_PaintList then ns.Quests_PaintList() end
end

function ns.Quests_SetShown(want)
  want = want == true
  if want == shown and Q.panel then
    if want then
      applyTitle()
      if api.layout then api.layout() end
    end
    return
  end
  if not want and ns.KeepPlace_Save then ns.KeepPlace_Save() end -- 0.20.14: save while Quests is still the shown view
  shown = want
  if want then
    if ns.Views_HideOthers then ns.Views_HideOthers("Quests") end -- 0.3.48: one place (Logic.lua)
    -- 0.20.0 C1: opening the Quests tab retries a latched QuestDB/SpawnDB load once.
    if ns.QWUI_RetryLoad then pcall(ns.QWUI_RetryLoad) end
    if ns.RW and ns.RW.RetryMissingLoad then ns.RW.RetryMissingLoad() end
    if not ns.Quest_EnsureLoaded() then
      local qerr = ns.Quest_LoadError()
      if type(qerr) == "string" and qerr:find("out of combat", 1, true) and ns.Quest_ArmCombatRetry then
        if not Q.questRetry then
          Q.questRetry = CreateFrame and CreateFrame("Frame") or nil
        end
        ns.Quest_ArmCombatRetry(function(event, handler)
          local frame = Q.questRetry
          if not frame or not frame.RegisterEvent then return false end
          frame:SetScript("OnEvent", function(self)
            self:UnregisterEvent(event)
            handler()
          end)
          frame:RegisterEvent(event)
          return true
        end, function()
          if not ns.Quest_EnsureLoaded() then return end
          if not shown then return end
          detectFaction()
          if ns.Quest_RefreshCompletion then pcall(ns.Quest_RefreshCompletion) end
          if Q.pendingSelected then
            local pid = Q.pendingSelected
            Q.pendingSelected = nil
            if ns.Quest_Get and ns.Quest_Get(pid) then
              selectedId = pid
              Q.mapShownFor = pid
            else
              selectedId = nil
            end
          end
          refreshList()
          paintDetail()
        end)
      end
      say(qerr or "Quest data is not available.")
    else
      detectFaction()
      ns.Quest_RefreshCompletion()
    end
    -- 0.3.42: reward data + BiS lists (out of combat), pickers on the character.
    rewardsReady()
    -- The reward / drop search index is built one frame after the tab opens,
    -- so the first typed letters never pay for it (40 ms typing budget).
    if C_Timer and C_Timer.After and ns.RW and ns.RW.IsLoaded() then
      C_Timer.After(0, function()
        if ns.RW.IsLoaded() then ns.RW.BuildIndex(); ns.RW.BuildDropIndex() end
      end)
    end
    -- 0.3.47: every open starts clean unless Keep my place is on (0.20.14).
    if ns.KeepPlace_On and ns.KeepPlace_On() and ns.KeepPlace_Quests and ns.KeepPlace_Quests() then
      restoreState()
    else
      resetState()
    end
    Q.placeLive = true
    applyTitle()
    paintChipState()
    refreshList()
    paintDetail()
    if Q.search then Q.search:ClearFocus() end
  else
    if Q.panel then Q.panel:Hide() end
    -- After Quests is hidden, save again so a bare close records view "notes"
    -- when no other covering view is shown yet.
    if ns.KeepPlace_Save then ns.KeepPlace_Save() end
    if ns.Quests_CloseRepDrop then ns.Quests_CloseRepDrop() end -- 0.9.0
    if ns.Quests_CloseTrackDrop then ns.Quests_CloseTrackDrop() end -- 0.20.12
    setItemEvents(false)
    if Q.search then Q.search:ClearFocus() end
    if ns.Map_SetQuestPins then ns.Map_SetQuestPins(nil) end
    if Q.win and Q.win.fpnTitle and Q.win.fpnTitle.SetText then
      -- Restore default title if gold isn't taking it.
      if not ns.Views_NotesCovered() then
        Q.win.fpnTitle:SetText("Notes")
      end
    end
  end
  if api.onShownChanged then api.onShownChanged(shown) end
  if api.layout then api.layout() end
  if ns.Linked_Refresh then ns.Linked_Refresh() end
end

function ns.Quests_Open()
  if api.showWindow then api.showWindow() end
  ns.Quests_SetShown(true)
end

function ns.Quests_Toggle()
  if shown then
    ns.Quests_SetShown(false)
  else
    ns.Quests_Open()
  end
end

-- 0.3.41: called once per batch of tag retries (ids = every quest whose tag
-- came back), so the list is rebuilt once, not once per quest.
function ns.Quests_OnTagRetry(id, _, ids)
  if not shown then return end
  refreshList()
  local hit = selectedId ~= nil and selectedId == id
  if not hit and type(ids) == "table" and selectedId then
    for i = 1, #ids do if ids[i] == selectedId then hit = true break end end
  end
  if hit then paintDetail() end
end

-- Throttled QUEST_LOG_UPDATE + immediate on accept / turn-in / removed.
local logPending, lastRefresh = false, 0

function ns.Quests_OnEvent(event, ...)
  if event == "QUEST_TURNED_IN" or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
    ns.Quest_RefreshCompletion()
    if event == "QUEST_TURNED_IN" then
      -- 0.4.1: add the turned-in quest to this character's saved list (full save if none yet).
      local qid = ...
      if ns.Quest_MarkTurnedIn then ns.Quest_MarkTurnedIn(qid) end -- 0.9.0: done at once (Rep summary)
      if not (ns.QP and ns.QP.AddTurnIn(getDB(), myCharKey(), qid, time and time() or 0)) then saveMyDone() end
    end
    if shown then refreshList(); paintDetail() end
    return
  end
  if event == "QUEST_LOG_UPDATE" then
    if logPending then return end
    logPending = true
    local function go()
      logPending = false
      lastRefresh = GetTime and GetTime() or lastRefresh
      -- 0.20.0 C6: once the completed list is in, QUEST_LOG_UPDATE rebuilds only onLog.
      if ns.Quest_HasCompletedList and ns.Quest_HasCompletedList() and ns.Quest_RefreshLog then
        ns.Quest_RefreshLog()
      else
        ns.Quest_RefreshCompletion()
      end
      if not Q.doneSaved then saveMyDone() end -- 0.4.1: the completed list can arrive after login
      if shown then refreshList(); paintDetail() end
      end
    if C_Timer and C_Timer.After then
      C_Timer.After(0.25, go)
    else
      go()
    end
  end
end

function ns.Quests_Slash(arg)
  arg = (arg or ""):match("^%s*(.-)%s*$") or ""
  local cmd, rest = arg:match("^(%S+)%s*(.-)$")
  cmd = (cmd or ""):lower()
  if cmd == "" or cmd == "open" then
    ns.Quests_Open()
  elseif cmd == "close" then
    ns.Quests_SetShown(false)
    if ns.KeepPlace_Save then ns.KeepPlace_Save() end
  elseif cmd == "account" then
    -- 0.4.1: one-line probe of the account-wide completion API; nothing in Notes uses its answer.
    ns.Quest_RefreshCompletion()
    local set = ns.Quest_CompletedSet() or {}
    local doneId, openId
    for id in pairs(set) do
      if (not ns.Quest_IsLoaded() or ns.Quest_Get(id)) and (not doneId or id < doneId) then doneId = id end
    end
    if ns.Quest_IsLoaded() then
      for _, id in ipairs(ns.Quest_AllIdsSorted and ns.Quest_AllIdsSorted() or {}) do
        if not set[id] and not ns.Quest_IsCompleted(id) then openId = id break end
      end
    end
    say(ns.QP.AccountProbeLine(C_QuestLog, doneId, openId, function(id)
      local q = ns.Quest_Get(id)
      return q and q.n
    end))
  elseif cmd == "gap" or cmd == "questgap" then
    ns.Quest_EnsureLoaded()
    ns.Quest_RefreshCompletion()
    local ids = ns.Quest_GapIds() or {} -- builds the gap list on this diagnostic request
    if #ids == 0 then
      say("No completed or log quest IDs are missing from the database.")
    else
      local parts = {}
      for i = 1, #ids do parts[i] = tostring(ids[i]) end
      say(#ids .. " completed or log IDs are missing from the database: " .. table.concat(parts, ", "))
    end
  elseif tonumber(cmd) then
    ns.Quests_OpenTo(tonumber(cmd))
  elseif rest and rest ~= "" then
    ns.Quests_Open() -- 0.3.47: opens clean first, then the typed text is applied
    resetState()
    searchText = (cmd .. " " .. rest)
    if Q.search then Q.search:SetText(searchText); Q.searchHint:Hide() end
    refreshList()
  else
    -- treat as a search term
    ns.Quests_Open() -- 0.3.47: opens clean first, then the typed text is applied
    resetState()
    searchText = cmd
    if Q.search then Q.search:SetText(searchText); Q.searchHint:Hide() end
    refreshList()
  end
end

local _ = addonName

-- 0.3.41 (Tim t6674u): faction, race and class are asked again when the
-- world loads; an open Quests tab is rebuilt if they changed.
function ns.Quests_OnEnterWorld()
  -- 0.4.1: save this character's completed list (account-wide), retried while the game has not sent it.
  Q.doneSaved = false
  local function trySave(n)
    if Q.doneSaved or n > 4 then return end
    if not saveMyDone() and C_Timer and C_Timer.After then
      C_Timer.After(10, function()
        if Q.doneSaved then return end
        ns.Quest_RefreshCompletion()
        trySave(n + 1)
      end)
    end
  end
  trySave(1)
  local before = tostring(myFaction) .. "|" .. tostring(myRace) .. "|" .. tostring(myClass)
  detectFaction()
  local after = tostring(myFaction) .. "|" .. tostring(myRace) .. "|" .. tostring(myClass)
  if before ~= after and shown and Q.panel then
    Q.chainAnchor = nil
    paintChipState()
    refreshList()
    paintDetail()
  end
end
