-- ForeverPriceNotes 0.3.42 (Tim, Nov 30 2026 16:24 / 16:25 EST): rare (blue)
-- and epic (purple) drops of every Forever dungeon and raid, grouped by the
-- boss that drops them, with instance trash listed apart (0.3.44: world drops are in no list here). Opened from
-- the Loot button on the Notes map (on the dungeon shown, else the last one
-- viewed) and from a "Boss drops" hit in the Quests search.
-- Data: ForeverPriceNotes_RewardDB (load on demand, never in combat, lesson 7),
-- drops[instanceMapID], generated from Wowhead Forever zone and boss pages and
-- cross-checked with ForeverDB ("seen in WoW Forever" only). Never Classic data.
-- Item rows: hover = the game's item tooltip (lesson 2: refreshed when the item
-- arrives), Shift-click = link in chat. No focus is taken (lesson 19), no
-- protected calls. Closes on its X, Escape, the Loot button again, and when
-- the map hides (it is a child of the map canvas).
local _, ns = ...

local L = {}
ns.LootUI = L
local FRAME_NAME = "ForeverPriceNotesLoot"
ns.LOOT_ROW_H = 16
ns.LOOT_HEAD_H = 20
ns.LOOT_INFO_H = 14
ns.LOOT_FOOT_H = 14

-- Pure plan for a w x h loot panel (kit sim checks it for overlaps).
function ns.Loot_Plan(w, h)
  w, h = tonumber(w) or 0, tonumber(h) or 0
  local arrow, close = 20, 20
  local r = {}
  r.prev = { x = 4, y = 4, w = arrow, h = ns.LOOT_HEAD_H }
  r.close = { x = w - 4 - close, y = 4, w = close, h = ns.LOOT_HEAD_H }
  r.next = { x = r.close.x - 4 - arrow, y = 4, w = arrow, h = ns.LOOT_HEAD_H }
  r.title = { x = r.prev.x + arrow + 4, y = 4, w = math.max(0, r.next.x - 4 - (r.prev.x + arrow + 4)), h = ns.LOOT_HEAD_H }
  r.info = { x = 8, y = 4 + ns.LOOT_HEAD_H + 2, w = math.max(0, w - 16), h = ns.LOOT_INFO_H }
  local top = r.info.y + ns.LOOT_INFO_H + 2
  local bottom = h - 2 - ns.LOOT_FOOT_H
  r.foot = { x = 8, y = bottom, w = math.max(0, w - 16), h = ns.LOOT_FOOT_H }
  local rows = math.max(0, math.floor((bottom - 2 - top) / ns.LOOT_ROW_H))
  r.list = { x = 6, y = top, w = math.max(0, w - 12), h = rows * ns.LOOT_ROW_H }
  r.rows = rows
  return r
end

local function RW() return ns.RW end

local function ready()
  local rw = RW()
  if not rw then return false, "Drop lists are not available." end
  if rw.IsLoaded() then return true end
  if InCombatLockdown and InCombatLockdown() then return false, "Drop lists load out of combat." end
  if rw.Load() then return true end
  return false, rw.LoadError() or "Drop lists could not be loaded."
end

local function savedInst()
  local db = _G.ForeverPriceNotesDB
  if type(db) ~= "table" then return nil end
  -- 0.3.43: string keys for raids with no Forever map ID yet (The Barrow Deeps, Hyjal Summit)
  return tonumber(db.lootInst) or (type(db.lootInst) == "string" and db.lootInst ~= "" and db.lootInst) or nil
end
local function saveInst(id)
  local db = _G.ForeverPriceNotesDB
  if type(db) == "table" then db.lootInst = id end
end

local function fill(t, r, g, b, a)
  if t.SetColorTexture then t:SetColorTexture(r, g, b, a) else t:SetTexture(r, g, b, a) end
end
local function mkFs(parent, fontObj)
  local fs = parent:CreateFontString(nil, "OVERLAY")
  if fs.SetFontObject and _G[fontObj] then fs:SetFontObject(_G[fontObj]) end
  fs:SetJustifyH("LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  return fs
end
local function mkBtn(parent, name, label, tip, onClick)
  local b = CreateFrame("Button", name, parent)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  fill(bg, 0.14, 0.14, 0.2, 1)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  fill(hl, 1, 1, 1, 0.12)
  local fs = mkFs(b, "GameFontNormalSmall")
  fs:SetJustifyH("CENTER")
  fs:SetPoint("CENTER", b, "CENTER", 0, 0)
  fs:SetText(label)
  b.fpnText = fs
  b:SetScript("OnClick", onClick)
  b:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(tip)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  return b
end

local function place(f, r)
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", L.frame, "TOPLEFT", r.x, -r.y)
  f:SetSize(math.max(1, r.w), math.max(1, r.h))
end

local function itemText(id)
  local rw = RW()
  return rw and rw.ColoredName(id) or ("Item " .. tostring(id))
end

local paint -- forward

local function rowEnter(self)
  local rec = self.fpnRec
  if not rec or not GameTooltip then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  local rw = RW()
  if rec.kind == "item" then
    L.tipItem = rec.item
    local cached = ns.BIS_ClientItem and ns.BIS_ClientItem(rec.item) ~= nil
    if cached then
      local ok = GameTooltip.SetItemByID and pcall(GameTooltip.SetItemByID, GameTooltip, rec.item)
      if not ok and GameTooltip.SetHyperlink then pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. rec.item) end
    else
      if ns.BIS_RequestItem then ns.BIS_RequestItem(rec.item) end
      GameTooltip:SetText(itemText(rec.item))
      local it = rw.Item(rec.item)
      local tt = it and rw.TypeText(it) or ""
      if tt ~= "" then GameTooltip:AddLine(tt, 1, 1, 1) end
    end
    GameTooltip:AddLine(rw.DropFromText({ inst = L.inst, boss = rec.boss, few = rec.few, item = rec.item }), 0.55, 0.85, 1, true)
    local ch = (rec.few and ns.ISRC and ns.ISRC.WorldChance) and ns.ISRC.WorldChance(rec.pct) or rw.ChanceText(rec.pct)
    if ch then GameTooltip:AddLine("Drop chance " .. ch .. " (Wowhead Forever / ForeverDB kills)", 0.8, 0.8, 0.8) end
    GameTooltip:AddLine("Drops: " .. (rw.SOURCE or "Wowhead Forever"), 0.6, 0.6, 0.6)
    GameTooltip:AddLine("Shift-click to link it in chat.", 0.7, 0.7, 0.7)
  else
    GameTooltip:SetText(rec.label or "", 1, 0.82, 0)
    if rec.kind == "boss" then
      GameTooltip:AddLine((rec.n or 0) .. " rare or epic item" .. ((rec.n == 1) and "" or "s"), 1, 1, 1)
    end
  end
  GameTooltip:Show()
end

local function rowClick(self, button)
  local rec = self.fpnRec
  if not rec or rec.kind ~= "item" then return end
  if button == "RightButton" then
    if rec.item and ns.ItemShare_OnRowClick then
      ns.ItemShare_OnRowClick(self, button, rec.item)
    end
    return
  end
  if not (IsShiftKeyDown and IsShiftKeyDown()) then return end
  local _, link = nil, nil
  if ns.BIS_ClientItem then _, link = ns.BIS_ClientItem(rec.item) end
  if link and ns.BIS_InsertLink then
    ns.BIS_InsertLink(link)
  else
    L.pendingLink = rec.item
    if ns.BIS_RequestItem then ns.BIS_RequestItem(rec.item) end
  end
end

-- GET_ITEM_INFO_RECEIVED: refresh an open tooltip and finish a waiting link.
function ns.Loot_OnItemInfo(id)
  id = tonumber(id)
  if not id or not L.frame or not L.frame:IsShown() then return end
  if L.pendingLink == id and ns.BIS_ClientItem then
    local _, link = ns.BIS_ClientItem(id)
    if link and ns.BIS_InsertLink then ns.BIS_InsertLink(link) end
    L.pendingLink = nil
  end
  if L.tipItem == id and GameTooltip and GameTooltip.IsShown and GameTooltip:IsShown() then
    for _, b in ipairs(L.rows or {}) do
      if b:IsShown() and b.fpnRec and b.fpnRec.item == id and b.IsMouseOver and b:IsMouseOver() then rowEnter(b) end
    end
  end
end

local function build(parent)
  if L.frame then return L.frame end
  local f = CreateFrame("Frame", FRAME_NAME, parent)
  f:SetAllPoints(parent)
  f:SetFrameLevel((parent.GetFrameLevel and parent:GetFrameLevel() or 1) + 20)
  f:EnableMouse(true)
  if f.EnableMouseWheel then f:EnableMouseWheel(true) end
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fill(bg, 0.03, 0.03, 0.05, 0.94)
  L.frame = f
  L.prev = mkBtn(f, FRAME_NAME .. "Prev", "<", "Previous dungeon or raid", function() L.Step(-1) end)
  L.next = mkBtn(f, FRAME_NAME .. "Next", ">", "Next dungeon or raid", function() L.Step(1) end)
  L.close = mkBtn(f, FRAME_NAME .. "Close", "X", "Close the drop list", function() L.Hide() end)
  L.title = mkFs(f, "GameFontNormal")
  L.title:SetJustifyH("CENTER")
  L.info = mkFs(f, "GameFontDisableSmall")
  L.foot = mkFs(f, "GameFontDisableSmall")
  L.rows = {}
  L.offset = 0
  f:SetScript("OnMouseWheel", function(_, delta)
    L.offset = math.max(0, (L.offset or 0) - (delta > 0 and 3 or -3))
    paint()
  end)
  f:SetScript("OnSizeChanged", function() if f:IsShown() then paint() end end)
  f:SetScript("OnShow", function(self)
    if self.RegisterEvent then pcall(self.RegisterEvent, self, "GET_ITEM_INFO_RECEIVED") end
  end)
  f:SetScript("OnHide", function(self)
    L.pendingLink = nil
    if self.UnregisterEvent then pcall(self.UnregisterEvent, self, "GET_ITEM_INFO_RECEIVED") end
    if GameTooltip and GameTooltip.Hide then GameTooltip:Hide() end
  end)
  f:SetScript("OnEvent", function(_, event, itemID)
    if event == "GET_ITEM_INFO_RECEIVED" then
      ns.Loot_OnItemInfo(itemID)
      if L.frame:IsShown() then paint() end
    end
  end)
  -- Escape closes the loot window (UISpecialFrames). Append once; never insert at the front.
  if type(UISpecialFrames) == "table" then
    local present = false
    for i = 1, #UISpecialFrames do if UISpecialFrames[i] == FRAME_NAME then present = true end end
    if not present then UISpecialFrames[#UISpecialFrames + 1] = FRAME_NAME end
  end
  f:Hide()
  return f
end

local function rowButton(i)
  local b = L.rows[i]
  if b then return b end
  b = CreateFrame("Button", nil, L.frame)
  b.bg = b:CreateTexture(nil, "BACKGROUND")
  b.bg:SetAllPoints(b)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  fill(hl, 1, 1, 1, 0.08)
  b.txt = mkFs(b, "GameFontHighlightSmall")
  b.txt:SetPoint("LEFT", b, "LEFT", 4, 0)
  b.txt:SetPoint("RIGHT", b, "RIGHT", -4, 0)
  if b.RegisterForClicks then b:RegisterForClicks("LeftButtonUp", "RightButtonUp") end
  b:SetScript("OnEnter", rowEnter)
  b:SetScript("OnLeave", function() L.tipItem = nil; if GameTooltip then GameTooltip:Hide() end end)
  b:SetScript("OnClick", rowClick)
  L.rows[i] = b
  return b
end

paint = function()
  local f = L.frame
  if not f then return end
  local w, h = f:GetWidth() or 0, f:GetHeight() or 0
  local plan = ns.Loot_Plan(w, h)
  L.lastPlan = plan
  place(L.prev, plan.prev); place(L.next, plan.next); place(L.close, plan.close)
  place(L.title, plan.title); place(L.info, plan.info); place(L.foot, plan.foot)
  local rw = RW()
  local d = rw and rw.Drops(L.inst)
  local rows = (d and rw.DropRows(L.inst)) or {}
  L.rowsData = rows
  if d then
    local nr = ns.RaidNotReleased and ns.RaidNotReleased(L.inst)
    L.title:SetText((d[1] or "Unnamed instance") .. (d.raid and (nr and ("  (raid, " .. nr.short .. ")") or "  (raid)") or ""))
    local nb, ni = 0, 0
    for _, b in ipairs(d.bosses or {}) do nb = nb + 1; ni = ni + #(b[2] or {}) end
    if ni == 0 and #(d.trash or {}) == 0 then
      L.info:SetText(nb .. (nb == 1 and " boss" or " bosses") .. "  ·  no Forever drop data yet")
    else
      L.info:SetText(nb .. (nb == 1 and " boss" or " bosses") .. "  ·  " .. ni .. (ni == 1 and " boss item" or " boss items") .. "  ·  " .. #(d.trash or {}) .. " trash  ·  rare and epic only")
    end
  else
    L.title:SetText("Dungeon and raid drops")
    L.info:SetText(L.msg or "No drop list for this place.")
  end
  local cap = plan.rows
  local maxOff = math.max(0, #rows - cap)
  if (L.offset or 0) > maxOff then L.offset = maxOff end
  if L.focusItem then
    for i, r in ipairs(rows) do
      if r.kind == "item" and r.item == L.focusItem then
        if i <= L.offset or i > L.offset + cap then L.offset = math.max(0, math.min(maxOff, i - 2)) end
        break
      end
    end
  end
  for i = 1, math.max(cap, #L.rows) do
    local b = (i <= cap) and rowButton(i) or L.rows[i]
    local rec = (i <= cap) and rows[i + L.offset] or nil
    if b then
      if rec then
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", f, "TOPLEFT", plan.list.x, -(plan.list.y + (i - 1) * ns.LOOT_ROW_H))
        b:SetSize(math.max(1, plan.list.w), ns.LOOT_ROW_H)
        b.fpnRec = rec
        if rec.kind == "boss" then
          b.txt:SetText(rec.label .. ((rec.n or 0) > 0 and ("  (" .. rec.n .. ")") or ""))
          b.txt:SetTextColor(1, 0.82, 0)
          fill(b.bg, 0.16, 0.12, 0.04, 0.9)
        elseif rec.kind == "item" then
          local ch = (rec.few and ns.ISRC and ns.ISRC.WorldChance) and ns.ISRC.WorldChance(rec.pct) or RW().ChanceText(rec.pct)
          b.txt:SetText("   " .. itemText(rec.item) .. (ch and ("  |cff9d9d9d" .. ch .. "|r") or ""))
          b.txt:SetTextColor(1, 1, 1)
          if rec.item == L.focusItem then fill(b.bg, 0.25, 0.2, 0.06, 0.95) else fill(b.bg, 0.07, 0.07, 0.1, 0.6) end
        else
          b.txt:SetText("   " .. (rec.label or ""))
          b.txt:SetTextColor(0.6, 0.6, 0.6)
          fill(b.bg, 0.05, 0.05, 0.07, 0.4)
        end
        b:Show()
      else
        b.fpnRec = nil
        b:Hide()
      end
    end
  end
  if #rows > cap then
    L.foot:SetText(string.format("Rows %d-%d of %d  ·  mouse wheel scrolls", L.offset + 1, math.min(#rows, L.offset + cap), #rows))
  else
    L.foot:SetText("Hover an item for its tooltip; Shift-click links it.")
  end
end
L.Paint = paint

-- Open on an instance (map id) or the last viewed / first one. focusItem
-- (optional) is lit and scrolled into view.
function L.Show(parent, inst, focusItem)
  if not parent then return false end
  build(parent)
  local ok, why = ready()
  L.msg = ok and nil or why
  local rw = RW()
  if ok then
    local list = rw.DropInstances()
    local want = tonumber(inst) or (type(inst) == "string" and inst ~= "" and inst) or savedInst()
    local found
    for _, e in ipairs(list) do if e.id == want then found = e.id end end
    L.inst = found or (list[1] and list[1].id) or nil
    if L.inst then saveInst(L.inst) end
  else
    L.inst = nil
  end
  if L.inst ~= L.lastInst then L.offset = 0 end
  L.lastInst = L.inst
  L.focusItem = tonumber(focusItem)
  L.frame:Show()
  paint()
  return ok
end

function L.Hide()
  if L.frame then L.frame:Hide() end
end

function L.IsShown() return L.frame ~= nil and L.frame:IsShown() end

function L.Toggle(parent, inst)
  if L.IsShown() then L.Hide() return false end
  return L.Show(parent, inst)
end

function L.Step(dir)
  local rw = RW()
  if not rw or not rw.IsLoaded() then return end
  local list = rw.DropInstances()
  if #list == 0 then return end
  local at = 1
  for i, e in ipairs(list) do if e.id == L.inst then at = i end end
  at = ((at - 1 + dir) % #list) + 1
  L.inst = list[at].id
  L.lastInst, L.offset, L.focusItem = L.inst, 0, nil
  saveInst(L.inst)
  paint()
end

function L.State()
  local shown = {}
  for _, b in ipairs(L.rows or {}) do if b:IsShown() and b.fpnRec then shown[#shown + 1] = b.fpnRec end end
  return { shown = L.IsShown(), inst = L.inst, offset = L.offset, rows = shown, plan = L.lastPlan,
    title = L.title and L.title:GetText(), info = L.info and L.info:GetText(), foot = L.foot and L.foot:GetText(), msg = L.msg }
end
