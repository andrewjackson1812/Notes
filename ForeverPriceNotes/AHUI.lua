-- 0.3.37: the Notes "AH" tab, laid out and searched like WoW Forever's
-- Auction House Browse page (Blizzard_AuctionHouseUI): category tree on the
-- left (AHBrowse.lua, from Camelot/Blizzard_AuctionData.lua), name search box,
-- Filter dropdown (level range, Usable items, rarity), sortable columns
-- (Name with icon and quality color, Level or Skill, Qty, Unit Price, House),
-- result count. Prices are the helper's snapshot (Data.lua), not live listings.
-- Item class/subclass/slot/icon: C_Item.GetItemInfoInstant (client data, no
-- server query). Required level, quality and "usable": the item cache, asked
-- a few items at a time only while the tab is shown and never in combat.
-- 0.19.3: Recipes show required profession skill (C_TooltipInfo.GetItemByID
-- during that same hydration pass). Never query tooltips on frame render and
-- never touch Blizzard's AuctionHouseFrame.
-- Search and browse only: no buying and no Auction House frame contact of
-- any kind (the real Auction House stays untouched; lesson 62).
-- Never SetFocus (lesson 19). Layout: AH_B.Plan (the kit checks the same plan).
local _, ns = ...
local B = ns.AH_B

local A = { shown = false, rows = {}, houseBtns = {}, treeBtns = {}, bar = {}, heads = {}, offset = 0,
  query = "", results = {}, counts = {}, treeOffset = 0, treeOpen = false, filterOpen = false,
  optionsOpen = false, sort = "price", desc = false, cat = nil, loadQ = {}, loadQueued = {},
  skillQ = {}, skillQueued = {}, skillHot = {}, skillHotAt = 1, skillAt = 1 }
ns.AH_UI = A
local api = {}
local noticeShown = false
local INFO = {}
A.INFO = INFO
local LOAD_PER_TICK, TICK = 15, 0.25

local function E() return ns.AH_E end
local function db() local e = E(); return e and e.db() or nil end
local function plain(v)
  if type(issecretvalue) == "function" and issecretvalue(v) then return nil end
  return v
end
local function inCombat() return type(InCombatLockdown) == "function" and InCombatLockdown() and true or false end

local function fill(tex, r, g, b, a)
  if tex and tex.SetColorTexture then tex:SetColorTexture(r, g, b, a or 1) end
end
local function font(fs, name)
  local obj = _G[name]
  if obj and fs.SetFontObject then fs:SetFontObject(obj) end
end
local function measure(text)
  if not A.measureFs then return ns.AH_EstimateWidth(text) end
  A.measureFs:SetText(text or "")
  local ok, w = pcall(A.measureFs.GetStringWidth, A.measureFs)
  w = tonumber(ok and w or nil)
  if not w or w <= 0 then return ns.AH_EstimateWidth(text) end
  return w + 1
end
A.measure = measure
local function tip(owner, title, body)
  if not GameTooltip then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  GameTooltip:SetText(title)
  if body and GameTooltip.AddLine then GameTooltip:AddLine(body, 1, 1, 1, true) end
  GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end

local function makeButton(parent, label)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(B.BTN_H)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  fill(bg, 0.16, 0.16, 0.22, 1)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  fill(hl, 1, 1, 1, 0.12)
  local fs = b:CreateFontString(nil, "OVERLAY")
  font(fs, "GameFontNormalSmall")
  fs:SetPoint("CENTER", b, "CENTER", 0, 0)
  fs:SetText(label)
  b.fpnBg, b.fpnLabel = bg, fs
  return b
end
local function place(f, r, parent)
  if not f then return end
  if not r then f:Hide(); return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", parent or A.panel, "TOPLEFT", r.x, -r.y)
  f:SetWidth(math.max(1, r.w))
  f:SetHeight(math.max(1, r.h))
  f:Show()
end
local function gold(fs, on)
  if on then fs:SetTextColor(1, 0.82, 0) else fs:SetTextColor(0.7, 0.7, 0.7) end
end

-- ------------------------------------------------------------- item info
-- Class, subclass, slot and icon from the client's own item data (instant).
local function instant(id)
  local i = INFO[id]
  if i then return i end
  i = {}
  INFO[id] = i
  if C_Item and C_Item.GetItemInfoInstant then
    local ok, _, _, subType, equipLoc, icon, c, s = pcall(C_Item.GetItemInfoInstant, id)
    if ok then
      c, s, subType, equipLoc, icon = plain(c), plain(s), plain(subType), plain(equipLoc), plain(icon)
      if type(c) == "number" then i.c = c end
      if type(s) == "number" then i.s = s end
      if type(subType) == "string" then i.subType = subType end
      if type(equipLoc) == "string" then i.inv = B.EQUIP_LOC[equipLoc] or 0 end
      if icon ~= nil then i.icon = icon end
    end
  end
  return i
end
A.instant = instant

-- Required level, quality and "usable" need the item cache. Only read it;
-- loads are queued (see tick) and never requested from here.
local queueSkill
local function full(id)
  local i = instant(id)
  if i.full then return i end
  local cached = true
  if C_Item and C_Item.IsItemDataCachedByID then
    local ok, v = pcall(C_Item.IsItemDataCachedByID, id)
    cached = ok and plain(v) == true
  end
  if not cached or not (C_Item and C_Item.GetItemInfo) then return i end
  local ok, name, _, q, _, minLevel = pcall(C_Item.GetItemInfo, id)
  name, q, minLevel = plain(name), plain(q), plain(minLevel)
  if not ok or type(name) ~= "string" then return i end
  if type(q) == "number" then i.q = q end
  i.lvl = type(minLevel) == "number" and minLevel or 0
  if C_PlayerInfo and C_PlayerInfo.CanUseItem then
    local okU, u = pcall(C_PlayerInfo.CanUseItem, id)
    u = plain(u)
    if okU and type(u) == "boolean" then i.usable = u end
  end
  if i.usable == nil and type(UnitLevel) == "function" then
    local okL, pl = pcall(UnitLevel, "player")
    pl = plain(pl)
    if okL and type(pl) == "number" then i.usable = i.lvl <= pl end
  end
  i.full = true
  if i.c == B.CLASS.Recipe and not i.skillReady then queueSkill(id) end
  return i
end
A.full = full

local function queueLoad(id)
  if A.loadQueued[id] then return end
  A.loadQueued[id] = true
  A.loadQ[#A.loadQ + 1] = id
end

-- Recipe skill: queued here, read in tick after GetItemInfo has loaded.
-- hot = true puts a visible row ahead of the snapshot queue.
queueSkill = function(id, hot)
  B.QueueSkill(A, id, hot)
end
A.queueSkill = queueSkill

local function shownLevel(i)
  return B.DisplayLevel(i)
end
A.shownLevel = shownLevel

local function hydrateSkill(id)
  local i = instant(id)
  if i.skillReady then return true end
  if i.c ~= B.CLASS.Recipe then
    i.skillReady = true
    return true
  end
  -- Only cache after GetItemInfo has loaded, so uncached items retry cleanly.
  if not i.full then
    full(id)
    if not i.full then return false end
  end
  i.skill = B.ReadRecipeSkill(id)
  i.skillReady = true
  return true
end
A.hydrateSkill = hydrateSkill

-- A loaded recipe only needs its skill. queueLoad re-requests the item and
-- clears full, skill, and skillReady.
local function queuePending(id, i, hot)
  if i and i.c == B.CLASS.Recipe and i.full and not i.skillReady then
    queueSkill(id, hot)
    return
  end
  queueLoad(id)
  if i and i.c == B.CLASS.Recipe then queueSkill(id, hot) end
end

-- ------------------------------------------------------------- categories
local function treeEnv()
  local seen = {}
  local e = E()
  for _, id in ipairs(e and e.hasData() and e.allIds() or {}) do
    local i = instant(id)
    if i.c then
      seen[i.c] = seen[i.c] or {}
      if i.s and seen[i.c][i.s] == nil then seen[i.c][i.s] = i.subType or false end
    end
  end
  local env = { seen = seen }
  function env.cat(g) local v = plain(_G[g]); return type(v) == "string" and v ~= "" and v or nil end
  function env.sub(c, s)
    if not (C_Item and C_Item.GetItemSubClassInfo) then return nil end
    local ok, n = pcall(C_Item.GetItemSubClassInfo, c, s)
    n = plain(n)
    return ok and type(n) == "string" and n ~= "" and n or nil
  end
  function env.slot(inv)
    if not (C_Item and C_Item.GetItemInventorySlotInfo) then return nil end
    local ok, n = pcall(C_Item.GetItemInventorySlotInfo, inv)
    n = plain(n)
    return ok and type(n) == "string" and n ~= "" and n or nil
  end
  function env.className(c)
    if not (C_Item and C_Item.GetItemClassInfo) then return nil end
    local ok, n = pcall(C_Item.GetItemClassInfo, c)
    n = plain(n)
    return ok and type(n) == "string" and n ~= "" and n or nil
  end
  function env.subclasses(c)
    if not (C_AuctionHouse and C_AuctionHouse.GetAuctionItemSubClasses) then return nil end
    local ok, list = pcall(C_AuctionHouse.GetAuctionItemSubClasses, c)
    list = plain(list)
    return ok and type(list) == "table" and list or nil
  end
  return env
end

local function ensureTree()
  local e = E()
  local gen = e and e.hasData() and (e.data().meta.generated or 0) or -1
  if A.tree and A.treeGen == gen then return A.tree end
  A.tree, A.treeGen = B.BuildTree(treeEnv()), gen
  if A.cat and not A.tree.index[A.cat] then A.cat = nil end
  return A.tree
end

-- ------------------------------------------------------------- search
local function houseList()
  local e = E()
  local out, seen = {}, false
  for _, hid in ipairs(e and e.houses() or {}) do
    out[#out + 1] = hid
    if hid == 111 then seen = true end
  end
  if not seen then table.insert(out, 1, 111) end
  out[#out + 1] = "all"
  return out
end

local function filters()
  local d = db()
  local f = d and d.browseFilters
  if type(f) ~= "table" then
    f = B.DefaultFilters()
    if d then d.browseFilters = f end
  end
  f.q = type(f.q) == "table" and f.q or B.DefaultFilters().q
  return f
end
A.filters = filters

local function run()
  local e = E()
  local out = {}
  local counts = { noName = 0, loading = 0, uncategorized = 0 }
  A.counts = counts
  if not e or e.isPassive() or not e.hasData() then return out end
  local tree = ensureTree()
  local pq = B.ParseQuery(A.query, e.words(A.query))
  local hasText = pq.exact ~= nil or #pq.words > 0
  local n = A.cat and tree.index[A.cat] or nil
  A.idle = not hasText and not n
  if A.idle then return out end
  local f = filters()
  local plainF = B.FiltersAreDefault(f)
  local hids = (A.house == "all") and e.houses() or { tonumber(A.house) or 111 }
  for _, id in ipairs(e.allIds()) do
    local ok = true
    local i = instant(id)
    if n and not B.NodeMatches(n, i.c, i.s, i.inv) then
      ok = false
      if i.c == nil then counts.uncategorized = counts.uncategorized + 1 end
    end
    local name, q
    if ok then
      name, q = e.itemName(id)
      if not name then
        ok = false
        counts.noName = counts.noName + 1
        e.queueName(id)
      end
    end
    local low
    if ok then
      low = name:lower()
      if hasText and not B.NameMatches(pq, low) then ok = false end
    end
    if ok then
      full(id)
      if i.c == B.CLASS.Recipe and not i.skillReady then queueSkill(id) end
    end
    local shown = ok and shownLevel(i) or nil
    if ok and not plainF then
      local pass, unknown = B.FilterPasses(f, { lvl = shown, q = q or i.q, usable = i.usable })
      if unknown then
        counts.loading = counts.loading + 1
        queuePending(id, i)
      end
      ok = pass
    end
    if ok then
      for _, hid in ipairs(hids) do
        local row = e.rowFor(hid, id)
        if row then
          out[#out + 1] = { id = id, name = name, low = low, q = q or i.q, lvl = shown, icon = i.icon,
            house = hid, min = row[1] or 0, qty = row[3] or 0 }
        end
      end
    end
  end
  return B.Sort(out, A.sort, A.desc)
end
A.run = run

-- ------------------------------------------------------------- text
local function statusText()
  local e = E()
  if not e or e.isPassive() then return ns.AH_LEGACY_NOTICE end
  if not e.hasData() then return ns.AH_NODATA_NOTICE end
  if A.idle then return "Pick a category or type a name, like the Auction House Browse page." end
  local n = #A.results
  local text = string.format("%d result%s", n, n == 1 and "" or "s")
  if A.house == "all" then text = text .. " in all houses" else text = text .. " in house " .. tostring(A.house) end
  local c = A.counts or {}
  local extra = {}
  if (c.loading or 0) > 0 then extra[#extra + 1] = string.format("%d still loading for the filters", c.loading) end
  if (c.noName or 0) > 0 then extra[#extra + 1] = string.format("%d with no name yet", c.noName) end
  if (c.uncategorized or 0) > 0 then extra[#extra + 1] = string.format("%d the game cannot sort into a category", c.uncategorized) end
  if #extra > 0 then text = text .. " (" .. table.concat(extra, "; ") .. ")" end
  return text
end

local function asofText()
  local e = E()
  if not e or e.isPassive() or not e.hasData() then return "", false end
  local hid = (A.house == "all") and 111 or (tonumber(A.house) or 111)
  local line, stale = ns.AH_AsOfLine(hid, e.houseTime(hid), e.now(), e.refreshedAt)
  return line .. ". Snapshot prices from the helper; new prices load after it rewrites Data.lua and you /reload.", stale
end

A.HINT = "Click a row: link it in an open chat box. Ctrl-click: dressing room. Hover: item tooltip."
A.HINT_SHORT = "Click: link in chat. Ctrl-click: try on."
local function hintText(short)
  local e = E()
  if not e or e.isPassive() or not e.hasData() then return "" end
  return short and A.HINT_SHORT or A.HINT
end

-- ------------------------------------------------------------- options
local OPTS = {
  { id = "auto", cmd = "auto", key = "auto", on = "Auto-reply: On", off = "Auto-reply: Off",
    tip = "Whisper back the price when someone whispers an item link with the trigger word (/ahp auto, /ahp trigger)." },
  { id = "bnauto", cmd = "bnauto", key = "bnAuto", on = "Battle.net: On", off = "Battle.net: Off",
    tip = "Also answer Battle.net whispers (needs Auto-reply on; /ahp bnauto)." },
  { id = "vendordot", cmd = "vendordot", key = "vendorDot", on = "Vendor dots: On", off = "Vendor dots: Off",
    tip = "Blue bag dot when house 111 is at most vendor plus the margin, or unlisted (vendor-sellable items only; /ahp vendordot)." },
  { id = "mode", key = "mode", on = "Tooltip: All houses", off = "Tooltip: One house",
    tip = "Item tooltips list every house, or only the house picked with /ahp house <id> (/ahp mode)." },
}
A.OPTS = OPTS
local function optOn(o)
  local d = db()
  if not d then return false end
  if o.id == "mode" then return d.mode ~= "one" end
  if o.id == "bnauto" then return d.bnAuto ~= false end
  if o.id == "vendordot" then return d.vendorDot ~= false end
  return d[o.key] == true
end
local function optToggle(o)
  local slash = ns.AH_SlashFn
  if type(slash) ~= "function" then return end
  if o.id == "mode" then
    slash("mode " .. (optOn(o) and "one" or "all"))
  else
    slash(o.cmd .. " " .. (optOn(o) and "off" or "on"))
  end
end

-- Filter dropdown rows, top to bottom (same set as the Forever AH Filter button).
A.FILTER_ROWS = { "Level range", "levels", "Usable items", "Rarity", "q0", "q1", "q2", "q3", "q4", "q5", "Reset filters" }
local function filterLabels()
  local out = {}
  for i, k in ipairs(A.FILTER_ROWS) do
    local qi = k:match("^q(%d)$")
    if qi then out[i] = B.QUALITY_NAMES[tonumber(qi)] .. "      "
    elseif k == "levels" then out[i] = "Min 000  to  Max 000"
    elseif k == "Usable items" then out[i] = "Usable items      "
    else out[i] = k end
  end
  return out
end
local function optionLabels()
  local out = {}
  for i, o in ipairs(OPTS) do out[i] = optOn(o) and o.on or o.off end
  return out
end
local function filterButtonLabel()
  local f = filters()
  local n = 0
  if (tonumber(f.minLevel) or 0) > 0 or (tonumber(f.maxLevel) or 0) > 0 then n = n + 1 end
  if f.usable then n = n + 1 end
  for qi = 0, 5 do if f.q[qi] == false then n = n + 1; break end end
  return n > 0 and string.format("Filter (%d)", n) or "Filter"
end

-- ------------------------------------------------------------- plan + paint
local function treeRows()
  local out = {}
  local tree = ensureTree()
  A.treeList = B.VisibleTree(tree, A.cat)
  for i, n in ipairs(A.treeList) do out[i] = { label = n.label, depth = n.depth, key = n.key } end
  return out
end

function A.plan(w, h)
  local d = db() or {}
  return B.Plan(w, h, { measure = measure, houses = houseList(), treeRows = treeRows(), treeOffset = A.treeOffset,
    treeOpen = A.treeOpen, status = statusText(), asof = (asofText()), hint = hintText(), hintShort = hintText(true), all = A.house == "all",
    filterOpen = A.filterOpen, optionsOpen = A.optionsOpen, filterRows = filterLabels(), optionRows = optionLabels(),
    filterLabel = filterButtonLabel(), levelHeader = B.DetailHeader(A.cat),
    autoCooldown = d.autoCooldown, autoRate = d.autoRate,
    autoCooldownSec = d.autoCooldownSec, autoRateCount = d.autoRateCount,
    autoRateWindow = d.autoRateWindow, autoBlockLimit = d.autoBlockLimit })
end

local QUALITY = { [0] = { 0.62, 0.62, 0.62 }, [1] = { 1, 1, 1 }, [2] = { 0.12, 1, 0 }, [3] = { 0, 0.44, 0.87 },
  [4] = { 0.64, 0.21, 0.93 }, [5] = { 1, 0.5, 0 }, [6] = { 0.9, 0.8, 0.5 }, [7] = { 0, 0.8, 1 } }
A.QUALITY = QUALITY

local function ensureRow(i)
  local row = A.rows[i]
  if row then return row end
  row = CreateFrame("Button", nil, A.list)
  row:SetHeight(B.ROW_H)
  local hl = row:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(row)
  fill(hl, 1, 1, 1, 0.12)
  local icon = row:CreateTexture(nil, "ARTWORK")
  icon:SetSize(B.ICON, B.ICON)
  row.ahpIcon = icon
  local function col(justify)
    local fs = row:CreateFontString(nil, "OVERLAY")
    font(fs, "GameFontHighlightSmall")
    fs:SetJustifyH(justify)
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    fs:SetHeight(B.ROW_H)
    return fs
  end
  row.ahpName, row.ahpLevel, row.ahpQty, row.ahpPrice, row.ahpHouse =
    col("LEFT"), col("RIGHT"), col("RIGHT"), col("RIGHT"), col("RIGHT")
  row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  row:SetScript("OnClick", function(self, button) A.rowClick(self, button) end)
  row:SetScript("OnEnter", function(self) local e = E(); if e then e.rowEnter(self) end end)
  row:SetScript("OnLeave", function(self) local e = E(); if e then e.rowLeave(self) end end)
  A.rows[i] = row
  return row
end

local function setCol(row, fs, c, text)
  if not c then fs:Hide(); return end
  fs:ClearAllPoints()
  fs:SetPoint("LEFT", row, "LEFT", c.x - A.P.list.x, 0)
  fs:SetWidth(c.w)
  fs:SetText(text)
  fs:Show()
end

local function paint()
  if not A.panel or not A.P then return end
  local e = E()
  local P = A.P
  local n = P.list and P.visibleRows or 0
  local res = A.results
  local maxOff = math.max(0, #res - n)
  if A.offset > maxOff then A.offset = maxOff end
  if A.offset < 0 then A.offset = 0 end
  for i = 1, math.max(n, #A.rows) do
    local row = (i <= n) and ensureRow(i) or A.rows[i]
    local r = (i <= n) and res[A.offset + i] or nil
    if row and r and e then
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", A.list, "TOPLEFT", 0, -(i - 1) * B.ROW_H)
      row:SetWidth(P.rowsW)
      row.ahpId, row.ahpName_ = r.id, r.name
      row.ahpIcon:ClearAllPoints()
      row.ahpIcon:SetPoint("LEFT", row, "LEFT", P.cols.icon.x - P.list.x, 0)
      if r.icon and row.ahpIcon.SetTexture then row.ahpIcon:SetTexture(r.icon) end
      row.ahpIcon:Show()
      setCol(row, row.ahpName, P.cols.name, (r.name:gsub("|", "||")))
      local c = QUALITY[r.q or 1] or QUALITY[1]
      row.ahpName:SetTextColor(c[1], c[2], c[3])
      if r.lvl == nil then
        local inf = full(r.id)
        r.lvl = shownLevel(inf)
        if r.lvl == nil then queuePending(r.id, inf, true) end
      end
      setCol(row, row.ahpLevel, P.cols.level, r.lvl == nil and "..." or (r.lvl > 0 and tostring(r.lvl) or ""))
      setCol(row, row.ahpQty, P.cols.qty, tostring(r.qty))
      setCol(row, row.ahpPrice, P.cols.price, e.money(r.min))
      setCol(row, row.ahpHouse, P.cols.house, tostring(r.house))
      row:Show()
    elseif row then
      row.ahpId = nil
      row:Hide()
    end
  end
  A.settingSlider = true
  A.slider:SetMinMaxValues(0, maxOff)
  A.slider:SetValue(A.offset)
  A.settingSlider = false
  if maxOff > 0 and P.list then A.slider:Show() else A.slider:Hide() end
end

local function update(keepOffset)
  A.results = run()
  if not keepOffset then A.offset = 0 end
  ns.AH_LayoutPanel()
end
A.update = update

local function selectHouse(hid)
  A.house = hid
  local d = db()
  if d then d.searchHouse = hid end
  update()
end

local function syncHouseButtons(list)
  for i, hid in ipairs(list) do
    local b = A.houseBtns[i]
    if not b then
      b = makeButton(A.panel, "")
      b:SetScript("OnClick", function(self) selectHouse(self.ahpHouse) end)
      b:SetScript("OnEnter", function(self)
        tip(self, self.ahpHouse == "all" and "All houses" or ("Auction house " .. tostring(self.ahpHouse)),
          "Show prices from this house (remembered).")
      end)
      b:SetScript("OnLeave", hideTip)
      A.houseBtns[i] = b
    end
    b.ahpHouse = hid
    b.fpnLabel:SetText(hid == "all" and "All" or tostring(hid))
  end
  for i = #list + 1, #A.houseBtns do A.houseBtns[i]:Hide() end
end

function A.resetAll()
  A.query = ""
  if A.box and A.box.SetText then A.box:SetText("") end
  A.cat = nil
  A.filterOpen, A.optionsOpen = false, false
  A.offset, A.treeOffset = 0, 0
  local d = db()
  if d then
    d.browseCategory = false
    d.browseFilters = B.DefaultFilters()
  end
  if A.minBox and A.minBox.SetText then A.minBox:SetText("") end
  if A.maxBox and A.maxBox.SetText then A.maxBox:SetText("") end
  update()
end

local function treeClick(key)
  local tree = ensureTree()
  A.cat = B.TreeClick(tree, A.cat, key)
  local n = A.cat and tree.index[A.cat]
  local d = db()
  if d then d.browseCategory = A.cat or false end
  if A.P and A.P.narrow and n and #n.children == 0 then A.treeOpen = false end
  update()
end
A.treeClick = treeClick

local function ensureTreeBtn(i)
  local b = A.treeBtns[i]
  if b then return b end
  b = CreateFrame("Button", nil, A.panel)
  local sel = b:CreateTexture(nil, "BACKGROUND")
  sel:SetAllPoints(b)
  fill(sel, 0.25, 0.35, 0.6, 0.55)
  b.ahpSel = sel
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  fill(hl, 1, 1, 1, 0.10)
  local fs = b:CreateFontString(nil, "OVERLAY")
  font(fs, "GameFontNormalSmall")
  fs:SetJustifyH("LEFT")
  fs:SetJustifyV("TOP")
  if fs.SetWordWrap then fs:SetWordWrap(true) end
  b.fpnLabel = fs
  b:SetScript("OnClick", function(self) if self.ahpKey then treeClick(self.ahpKey) end end)
  b:SetScript("OnMouseWheel", function(_, delta) A.scrollTree(delta) end)
  if b.EnableMouseWheel then b:EnableMouseWheel(true) end
  A.treeBtns[i] = b
  return b
end

function A.scrollTree(delta)
  local maxOff = A.P and A.P.treeMaxOffset or 0
  local v = A.treeOffset - (delta or 0)
  if v > maxOff then v = maxOff end
  if v < 0 then v = 0 end
  if v ~= A.treeOffset then
    A.treeOffset = v
    ns.AH_LayoutPanel()
  end
end

local function paintPopup(pop, P_, rows, painter)
  if not pop then return end
  if not P_ then pop:Hide(); return end
  place(pop, P_)
  if ns.RaiseMenu then ns.RaiseMenu(pop) end
  for i, r in ipairs(P_.rows) do
    local rel = { x = r.x - P_.x, y = r.y - P_.y, w = r.w, h = r.h }
    painter(i, rows[i], rel)
  end
end

-- 0.3.40: cooldown / rate-limit widgets in the Options popup (not in OPTS / optBtns).
local function relTo(pp, r)
  if not pp or not r then return nil end
  return { x = r.x - pp.x, y = r.y - pp.y, w = r.w, h = r.h }
end

local function paintLimitControls(pp)
  local function hideAll()
    if A.cdBtn then A.cdBtn:Hide() end
    if A.rateBtn then A.rateBtn:Hide() end
    if A.cdSecLabel then A.cdSecLabel:Hide() end
    if A.cdSecBox then A.cdSecBox:Hide() end
    if A.rateCountBox then A.rateCountBox:Hide() end
    if A.ratePerLabel then A.ratePerLabel:Hide() end
    if A.rateWindowBox then A.rateWindowBox:Hide() end
    if A.rateSecLabel then A.rateSecLabel:Hide() end
    if A.blockLabel then A.blockLabel:Hide() end
    if A.blockBox then A.blockBox:Hide() end
    if A.rateWarn then A.rateWarn:Hide() end
  end
  if not pp or not A.optPop or not A.optPop:IsShown() then
    hideAll()
    return
  end
  local seen = {}
  for _, r in ipairs(pp.rows or {}) do
    if r.kind == "limitToggle" and r.id == "cooldown" then
      place(A.cdBtn, relTo(pp, r), A.optPop)
      if A.cdBtn then
        A.cdBtn.fpnLabel:SetText(r.label)
        A.cdBtn.ahpCheck:SetShown(r.label:find("On", 1, true) ~= nil)
        seen.cdBtn = true
      end
    elseif r.kind == "limitToggle" and r.id == "rate" then
      place(A.rateBtn, relTo(pp, r), A.optPop)
      if A.rateBtn then
        A.rateBtn.fpnLabel:SetText(r.label)
        A.rateBtn.ahpCheck:SetShown(r.label:find("On", 1, true) ~= nil)
        seen.rateBtn = true
      end
    elseif r.kind == "limitField" and r.id == "cooldownSec" then
      if A.cdSecLabel then
        A.cdSecLabel:SetText(r.label)
        place(A.cdSecLabel, { x = r.x - pp.x, y = r.y - pp.y, w = r.labelW or r.w, h = r.h }, A.optPop)
        seen.cdSecLabel = true
      end
      if A.cdSecBox then
        place(A.cdSecBox, relTo(pp, r.box), A.optPop)
        if not (A.cdSecBox.HasFocus and A.cdSecBox:HasFocus()) then
          A.cdSecBox:SetText(r.value or "")
        end
        seen.cdSecBox = true
      end
    elseif r.kind == "limitFields" and r.id == "rateVals" then
      if A.rateCountBox then
        place(A.rateCountBox, relTo(pp, r.box1), A.optPop)
        if not (A.rateCountBox.HasFocus and A.rateCountBox:HasFocus()) then
          A.rateCountBox:SetText((r.values and r.values[1]) or "")
        end
        seen.rateCountBox = true
      end
      if A.ratePerLabel then
        A.ratePerLabel:SetText((r.mid and r.mid.label) or "sends per")
        place(A.ratePerLabel, relTo(pp, r.mid), A.optPop)
        seen.ratePerLabel = true
      end
      if A.rateWindowBox then
        place(A.rateWindowBox, relTo(pp, r.box2), A.optPop)
        if not (A.rateWindowBox.HasFocus and A.rateWindowBox:HasFocus()) then
          A.rateWindowBox:SetText((r.values and r.values[2]) or "")
        end
        seen.rateWindowBox = true
      end
      if A.rateSecLabel then
        A.rateSecLabel:SetText((r.tail and r.tail.label) or "sec")
        place(A.rateSecLabel, relTo(pp, r.tail), A.optPop)
        seen.rateSecLabel = true
      end
    elseif r.kind == "limitField" and r.id == "blockLimit" then
      if A.blockLabel then
        A.blockLabel:SetText(r.label)
        place(A.blockLabel, { x = r.x - pp.x, y = r.y - pp.y, w = r.labelW or r.w, h = r.h }, A.optPop)
        seen.blockLabel = true
      end
      if A.blockBox then
        place(A.blockBox, relTo(pp, r.box), A.optPop)
        if not (A.blockBox.HasFocus and A.blockBox:HasFocus()) then
          A.blockBox:SetText(r.value or "")
        end
        seen.blockBox = true
      end
    elseif r.kind == "limitWarn" then
      if A.rateWarn then
        A.rateWarn:SetText(r.label or "")
        place(A.rateWarn, relTo(pp, r), A.optPop)
        A.rateWarn:SetTextColor(1, 0.82, 0.4)
        seen.rateWarn = true
      end
    end
  end
  if not seen.cdBtn and A.cdBtn then A.cdBtn:Hide() end
  if not seen.rateBtn and A.rateBtn then A.rateBtn:Hide() end
  if not seen.cdSecLabel and A.cdSecLabel then A.cdSecLabel:Hide() end
  if not seen.cdSecBox and A.cdSecBox then A.cdSecBox:Hide() end
  if not seen.rateCountBox and A.rateCountBox then A.rateCountBox:Hide() end
  if not seen.ratePerLabel and A.ratePerLabel then A.ratePerLabel:Hide() end
  if not seen.rateWindowBox and A.rateWindowBox then A.rateWindowBox:Hide() end
  if not seen.rateSecLabel and A.rateSecLabel then A.rateSecLabel:Hide() end
  if not seen.blockLabel and A.blockLabel then A.blockLabel:Hide() end
  if not seen.blockBox and A.blockBox then A.blockBox:Hide() end
  if not seen.rateWarn and A.rateWarn then A.rateWarn:Hide() end
end

-- Lay out every child from AH_B.Plan.
function ns.AH_LayoutPanel()
  if not A.panel or not A.shown then return end
  local w = tonumber(A.panel:GetWidth()) or 0
  local h = tonumber(A.panel:GetHeight()) or 0
  if w <= 0 or h <= 0 then return end
  local hl = houseList()
  syncHouseButtons(hl)
  local P = A.plan(w, h)
  A.P = P
  local e = E()
  local live = e and not e.isPassive() and e.hasData()
  place(A.box, P.box)
  for _, b in pairs(A.bar) do b:Hide() end
  for _, r in ipairs(P.bar) do
    local b = A.bar[r.id]
    b.fpnLabel:SetText(r.label)
    place(b, r)
    gold(b.fpnLabel, (r.id == "filter" and A.filterOpen) or (r.id == "options" and A.optionsOpen)
      or (r.id == "cats" and A.treeOpen))
    if not live and r.id ~= "options" then b:Hide() end
    if e and e.isPassive() then b:Hide() end
  end
  place(A.houseLabel, P.houseLabel)
  A.houseLabel:SetText("House:")
  for i, r in ipairs(P.houses) do
    local b = A.houseBtns[i]
    place(b, r)
    gold(b.fpnLabel, b.ahpHouse == A.house)
    if not live then b:Hide() end
  end
  if not live then A.houseLabel:Hide() end
  -- tree
  for _, b in ipairs(A.treeBtns) do b:Hide() end
  place(A.treeFrame, P.tree)
  if P.tree then
    for k, r in ipairs(P.treeRows) do
      local b = ensureTreeBtn(k)
      local node = A.treeList[r.index]
      b.ahpKey = node.key
      place(b, r)
      b.fpnLabel:ClearAllPoints()
      b.fpnLabel:SetPoint("TOPLEFT", b, "TOPLEFT", 4, -2)
      b.fpnLabel:SetWidth(r.textW)
      b.fpnLabel:SetText(node.label)
      if node.key == A.cat then
        b.ahpSel:Show(); b.fpnLabel:SetTextColor(1, 1, 1)
      else
        b.ahpSel:Hide()
        if node.depth == 0 then b.fpnLabel:SetTextColor(1, 0.82, 0) else b.fpnLabel:SetTextColor(0.85, 0.85, 0.85) end
      end
      if not live then b:Hide() end
    end
    local maxT = P.treeMaxOffset or 0
    A.settingTree = true
    A.treeSlider:SetMinMaxValues(0, maxT)
    A.treeSlider:SetValue(A.treeOffset)
    A.settingTree = false
    if maxT > 0 and live then A.treeSlider:Show() else A.treeSlider:Hide() end
    if not live then A.treeFrame:Hide() end
  else
    A.treeSlider:Hide()
  end
  -- results
  for _, hb in pairs(A.heads) do hb:Hide() end
  if P.list then
    for _, r in ipairs(P.heads) do
      local hb = A.heads[r.id]
      local arrow = ""
      if A.sort == r.id then arrow = A.desc and " v" or " ^" end
      hb.fpnLabel:SetText(r.label .. arrow)
      place(hb, r)
      gold(hb.fpnLabel, A.sort == r.id)
      if not live then hb:Hide() end
    end
  end
  place(A.list, P.list)
  if P.list then
    local g = ns.LAYOUT_SCROLL_GUTTER or 22
    local tw = ns.LAYOUT_SCROLL_TRACK_W or 16
    local bh = ns.LAYOUT_SCROLL_BTN_H or 16
    local inset = -math.floor(((g - tw) / 2) + 0.5)
    A.slider:ClearAllPoints()
    A.slider:SetPoint("TOPRIGHT", A.list, "TOPRIGHT", inset, -bh)
    A.slider:SetPoint("BOTTOMRIGHT", A.list, "BOTTOMRIGHT", inset, bh)
  end
  if P.tree then
    local g = ns.LAYOUT_SCROLL_GUTTER or 22
    local tw = ns.LAYOUT_SCROLL_TRACK_W or 16
    local bh = ns.LAYOUT_SCROLL_BTN_H or 16
    local inset = -math.floor(((g - tw) / 2) + 0.5)
    A.treeSlider:ClearAllPoints()
    A.treeSlider:SetPoint("TOPRIGHT", A.treeFrame, "TOPRIGHT", inset, -bh)
    A.treeSlider:SetPoint("BOTTOMRIGHT", A.treeFrame, "BOTTOMRIGHT", inset, bh)
  end
  place(A.statusFs, P.status)
  A.statusFs:SetText(statusText())
  local at, stale = asofText()
  place(A.asofFs, P.asof)
  A.asofFs:SetText(at)
  if stale then A.asofFs:SetTextColor(1, 0.5, 0.25) else A.asofFs:SetTextColor(0.6, 0.6, 0.6) end
  place(A.hintFs, P.hint)
  A.hintFs:SetText(P.hintText or "")
  A.hintFs:SetTextColor(0.6, 0.6, 0.6)
  if not live then
    A.box:Hide()
    A.results = {}
  end
  paint()
  -- popups last (drawn over the list)
  local f = filters()
  paintPopup(A.filterPop, live and P.filter or nil, A.FILTER_ROWS, function(_, key, rel)
    local c = A.filterCtl[key]
    if not c then return end
    if key == "levels" then
      local half = math.floor((rel.w - 20) / 2)
      place(A.minBox, { x = rel.x + 30, y = rel.y, w = math.max(20, half - 30), h = rel.h }, A.filterPop)
      place(A.minLabel, { x = rel.x, y = rel.y, w = 28, h = rel.h }, A.filterPop)
      place(A.maxLabel, { x = rel.x + half + 2, y = rel.y, w = 26, h = rel.h }, A.filterPop)
      place(A.maxBox, { x = rel.x + half + 30, y = rel.y, w = math.max(20, rel.w - half - 30), h = rel.h }, A.filterPop)
      return
    end
    place(c, rel, A.filterPop)
    local qi = key:match("^q(%d)$")
    if qi then
      qi = tonumber(qi)
      local on = f.q[qi] ~= false
      c.fpnLabel:SetText(B.QUALITY_NAMES[qi])
      local col = QUALITY[qi]
      c.fpnLabel:SetTextColor(col[1], col[2], col[3])
      c.ahpCheck:SetShown(on)
    elseif key == "Usable items" then
      c.ahpCheck:SetShown(f.usable == true)
    end
  end)
  if A.filterPop and A.filterPop:IsShown() then
    A.minBox:SetText((tonumber(f.minLevel) or 0) > 0 and tostring(f.minLevel) or "")
    A.maxBox:SetText((tonumber(f.maxLevel) or 0) > 0 and tostring(f.maxLevel) or "")
  end
  paintPopup(A.optPop, P.options, OPTS, function(k, o, rel)
    if not o then return end
    local b = A.optBtns[k]
    place(b, rel, A.optPop)
    b.fpnLabel:SetText(optOn(o) and o.on or o.off)
    gold(b.fpnLabel, optOn(o))
  end)
  paintLimitControls(P.options)
end

-- Row click: the 0.1.19 click (link into an open chat box, else printed;
-- Ctrl-click: dressing room). Nothing here touches the Auction House.
function A.rowClick(row, button)
  if button == "RightButton" then
    if row.ahpId and ns.ItemShare_OnRowClick then
      ns.ItemShare_OnRowClick(row, button, row.ahpId)
    end
    return
  end
  local e = E()
  if not e or not row.ahpId then return end
  e.rowClick(row)
end

local function check(parent, label)
  local b = CreateFrame("Button", nil, parent)
  local box = b:CreateTexture(nil, "ARTWORK")
  box:SetSize(12, 12)
  box:SetPoint("LEFT", b, "LEFT", 0, 0)
  fill(box, 0.2, 0.2, 0.25, 1)
  local mark = b:CreateTexture(nil, "OVERLAY")
  mark:SetSize(8, 8)
  mark:SetPoint("CENTER", box, "CENTER", 0, 0)
  fill(mark, 1, 0.82, 0, 1)
  local fs = b:CreateFontString(nil, "OVERLAY")
  font(fs, "GameFontHighlightSmall")
  fs:SetPoint("LEFT", b, "LEFT", 18, 0)
  fs:SetText(label)
  b.fpnLabel, b.ahpCheck = fs, mark
  return b
end

local function build()
  if A.panel or not api.win then return end
  local panel = CreateFrame("Frame", "ForeverPriceNotesAH", api.win)
  panel:EnableMouse(true)
  A.panel = panel
  local bg = panel:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(panel)
  fill(bg, 0.05, 0.05, 0.07, 0.6)
  local m = panel:CreateFontString(nil, "OVERLAY")
  font(m, "GameFontNormalSmall")
  m:Hide()
  A.measureFs = m

  local okBox, box = pcall(CreateFrame, "EditBox", "ForeverPriceNotesAHSearchBox", panel, "InputBoxTemplate")
  if not okBox or not box then
    box = CreateFrame("EditBox", "ForeverPriceNotesAHSearchBox", panel)
    font(box, "GameFontHighlight")
    local bbg = box:CreateTexture(nil, "BACKGROUND")
    bbg:SetAllPoints(box)
    fill(bbg, 0.2, 0.2, 0.2, 1)
  end
  box:SetAutoFocus(false)
  box:SetMaxLetters(60)
  box:SetScript("OnEnterPressed", function(self)
    A.query = self:GetText() or ""
    update()
    self:ClearFocus()
  end)
  box:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
  box:SetScript("OnTextChanged", function(self, userInput)
    if userInput then
      A.query = self:GetText() or ""
      update()
    end
  end)
  A.box = box

  local function barButton(id, label, help, onClick)
    local b = makeButton(panel, label)
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self) tip(self, label, help) end)
    b:SetScript("OnLeave", hideTip)
    A.bar[id] = b
  end
  barButton("cats", "Categories", "Show the category list (or the results again).", function()
    A.treeOpen = not A.treeOpen
    ns.AH_LayoutPanel()
  end)
  barButton("filter", "Filter", "Level range, Usable items and rarity, like the Auction House Filter button.", function()
    A.filterOpen = not A.filterOpen
    A.optionsOpen = false
    ns.AH_LayoutPanel()
  end)
  barButton("options", "Options", "Auto-reply, Battle.net replies, vendor dots, tooltip houses, and !price cooldown and rate limits (same as /ahp).", function()
    A.optionsOpen = not A.optionsOpen
    A.filterOpen = false
    ns.AH_LayoutPanel()
  end)
  -- 0.3.44 (Tim 1 Dec 2026: a recipes filter stayed applied after closing the window): Reset clears the
  -- search text, the category and every Filter setting (level range, Usable items, rarity) in one click.
  -- House, sort and the Options settings are not filters and stay. Nothing is cleared on close.
  barButton("reset", "Reset",
    "Clear the search box, the category and the Filter settings (level range, Usable items, rarity). "
      .. "House, sort and Options stay.", function()
    A.resetAll()
  end)

  local hlab = panel:CreateFontString(nil, "OVERLAY")
  font(hlab, "GameFontNormalSmall")
  hlab:SetJustifyH("LEFT")
  A.houseLabel = hlab

  -- category tree with its own scroll gutter
  local tf = CreateFrame("Frame", nil, panel)
  local tbg = tf:CreateTexture(nil, "BACKGROUND")
  tbg:SetAllPoints(tf)
  fill(tbg, 0.08, 0.08, 0.11, 1)
  tf:EnableMouseWheel(true)
  tf:SetScript("OnMouseWheel", function(_, delta) A.scrollTree(delta) end)
  A.treeFrame = tf
  local ts = CreateFrame("Slider", "ForeverPriceNotesAHTreeSlider", tf, "UIPanelScrollBarTemplate")
  ts:SetWidth(ns.LAYOUT_SCROLL_TRACK_W or 16)
  -- 0.19.8: replace UIPanelScrollBarTemplate OnValueChanged before SetMinMaxValues.
  ts:SetScript("OnValueChanged", function(_, value)
    if A.settingTree then return end
    local v = math.floor((tonumber(value) or 0) + 0.5)
    if v ~= A.treeOffset then A.treeOffset = v; ns.AH_LayoutPanel() end
  end)
  ts:SetMinMaxValues(0, 0)
  ts:SetValueStep(1)
  if ts.SetObeyStepOnDrag then ts:SetObeyStepOnDrag(true) end
  ts:Hide()
  A.treeSlider = ts

  local HELP = { name = "Sort by name.",
    qty = "Sort by how many are listed.", price = "Sort by the cheapest price per item.", house = "Sort by auction house." }
  for _, id in ipairs({ "name", "level", "qty", "price", "house" }) do
    local hb = makeButton(panel, id)
    fill(hb.fpnBg, 0.10, 0.10, 0.14, 1)
    hb:SetScript("OnClick", function()
      if A.sort == id then A.desc = not A.desc else A.sort, A.desc = id, false end
      local d = db()
      if d then d.searchSort, d.searchSortDesc = A.sort, A.desc end
      update()
    end)
    hb:SetScript("OnEnter", function(self)
      local help = (id == "level") and B.DetailHeaderTip(A.cat) or HELP[id]
      tip(self, self.fpnLabel:GetText(), help .. " Click again to reverse.")
    end)
    hb:SetScript("OnLeave", hideTip)
    A.heads[id] = hb
  end

  local list = CreateFrame("Frame", nil, panel)
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    A.offset = A.offset - (delta or 0) * 3
    paint()
  end)
  A.list = list
  local slider = CreateFrame("Slider", "ForeverPriceNotesAHSlider", list, "UIPanelScrollBarTemplate")
  slider:SetWidth(ns.LAYOUT_SCROLL_TRACK_W or 16)
  -- 0.19.8: replace UIPanelScrollBarTemplate OnValueChanged before SetMinMaxValues.
  slider:SetScript("OnValueChanged", function(_, value)
    if A.settingSlider then return end
    local v = math.floor((tonumber(value) or 0) + 0.5)
    if v ~= A.offset then
      A.offset = v
      paint()
    end
  end)
  slider:SetMinMaxValues(0, 0)
  slider:SetValueStep(1)
  if slider.SetObeyStepOnDrag then slider:SetObeyStepOnDrag(true) end
  slider:Hide()
  A.slider = slider

  local function text(fontName)
    local fs = panel:CreateFontString(nil, "OVERLAY")
    font(fs, fontName)
    fs:SetJustifyH("LEFT")
    fs:SetJustifyV("TOP")
    return fs
  end
  A.statusFs = text("GameFontNormalSmall")
  A.asofFs = text("GameFontHighlightSmall")
  A.hintFs = text("GameFontHighlightSmall")

  -- Filter dropdown
  local fp = CreateFrame("Frame", "ForeverPriceNotesAHFilter", panel)
  if fp.SetFrameLevel and panel.GetFrameLevel then fp:SetFrameLevel((panel:GetFrameLevel() or 1) + 20) end
  local fbg = fp:CreateTexture(nil, "BACKGROUND")
  fbg:SetAllPoints(fp)
  fill(fbg, 0.04, 0.04, 0.06, 0.97)
  fp:EnableMouse(true)
  fp:Hide()
  A.filterPop = fp
  A.filterCtl = {}
  local function label(t)
    local fs = fp:CreateFontString(nil, "OVERLAY")
    font(fs, "GameFontNormalSmall")
    fs:SetJustifyH("LEFT")
    fs:SetText(t)
    return fs
  end
  A.filterCtl["Level range"] = label("Level range")
  A.filterCtl["Rarity"] = label("Rarity")
  A.filterCtl.levels = true
  A.minLabel, A.maxLabel = label("Min"), label("Max")
  local function levelBox(name, key)
    local ok, eb = pcall(CreateFrame, "EditBox", name, fp, "InputBoxTemplate")
    if not ok or not eb then eb = CreateFrame("EditBox", name, fp) end
    eb:SetAutoFocus(false)
    if eb.SetNumeric then eb:SetNumeric(true) end
    eb:SetMaxLetters(3)
    eb:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
    eb:SetScript("OnTextChanged", function(self, userInput)
      if not userInput then return end
      local v = tonumber(self:GetText() or "") or 0
      filters()[key] = B.ClampFilterLevel(v)
      update()
    end)
    return eb
  end
  A.minBox = levelBox("ForeverPriceNotesAHMinLevel", "minLevel")
  A.maxBox = levelBox("ForeverPriceNotesAHMaxLevel", "maxLevel")
  local usable = check(fp, "Usable items")
  usable:SetScript("OnClick", function() local f = filters(); f.usable = not f.usable; update() end)
  usable:SetScript("OnEnter", function(self) tip(self, "Usable items", "Only items your character can use (the game decides; class, level and skills).") end)
  usable:SetScript("OnLeave", hideTip)
  A.filterCtl["Usable items"] = usable
  for qi = 0, 5 do
    local c = check(fp, B.QUALITY_NAMES[qi])
    c:SetScript("OnClick", function() local f = filters(); f.q[qi] = (f.q[qi] == false); update() end)
    A.filterCtl["q" .. qi] = c
  end
  local reset = makeButton(fp, "Reset filters")
  reset:SetScript("OnClick", function()
    local d = db()
    if d then d.browseFilters = B.DefaultFilters() end
    update()
  end)
  A.filterCtl["Reset filters"] = reset

  -- Options dropdown (the /ahp toggles)
  local op = CreateFrame("Frame", "ForeverPriceNotesAHOptions", panel)
  if op.SetFrameLevel and panel.GetFrameLevel then op:SetFrameLevel((panel:GetFrameLevel() or 1) + 20) end
  local obg = op:CreateTexture(nil, "BACKGROUND")
  obg:SetAllPoints(op)
  fill(obg, 0.04, 0.04, 0.06, 0.97)
  op:EnableMouse(true)
  op:Hide()
  A.optPop = op
  A.optBtns = {}
  for i, o in ipairs(OPTS) do
    local b = makeButton(op, o.on)
    b:SetScript("OnClick", function() optToggle(o); ns.AH_LayoutPanel() end)
    b:SetScript("OnEnter", function(self) tip(self, optOn(o) and o.on or o.off, o.tip) end)
    b:SetScript("OnLeave", hideTip)
    A.optBtns[i] = b
  end

  -- 0.3.40: !price cooldown / rate-limit controls (checkboxes + number boxes)
  local function optLabel(text)
    local fs = op:CreateFontString(nil, "OVERLAY")
    font(fs, "GameFontNormalSmall")
    fs:SetJustifyH("LEFT")
    fs:SetText(text or "")
    return fs
  end
  local function slashNow(msg)
    local slash = ns.AH_SlashFn
    if type(slash) == "function" then slash(msg) end
    ns.AH_LayoutPanel()
  end
  local function dbVal(key, fallback)
    local d = db()
    local v = d and d[key]
    if v == nil then return fallback end
    return v
  end
  A.cdBtn = check(op, "Per-sender cooldown")
  A.cdBtn:SetScript("OnClick", function()
    slashNow("cooldown " .. ((dbVal("autoCooldown", true) ~= false) and "off" or "on"))
  end)
  A.cdBtn:SetScript("OnEnter", function(self)
    tip(self, "Per-sender cooldown", "When on, the same person can only get a !price reply once per the cooldown seconds. Off: they can get replies back-to-back. /ahp cooldown")
  end)
  A.cdBtn:SetScript("OnLeave", hideTip)
  A.rateBtn = check(op, "Overall rate limit")
  A.rateBtn:SetScript("OnClick", function()
    slashNow("rate " .. ((dbVal("autoRate", true) ~= false) and "off" or "on"))
  end)
  A.rateBtn:SetScript("OnEnter", function(self)
    tip(self, "Overall rate limit", "When on, auto-replies are capped at the sends-per-window you set, across everyone. /ahp rate")
  end)
  A.rateBtn:SetScript("OnLeave", hideTip)
  local function limitBox(name, key, lo, hi)
    local ok, eb = pcall(CreateFrame, "EditBox", name, op, "InputBoxTemplate")
    if not ok or not eb then eb = CreateFrame("EditBox", name, op) end
    eb:SetAutoFocus(false)
    if eb.SetNumeric then eb:SetNumeric(true) end
    eb:SetMaxLetters(4)
    local function shown()
      local d = db()
      if not d then return "" end
      local n = tonumber(d[key])
      if not n then
        local b = ns.AH_LIMIT_BOUNDS and ns.AH_LIMIT_BOUNDS[key]
        n = b and b[3] or 0
      end
      return tostring(math.floor(n))
    end
    local function apply(self)
      local raw = plain(self:GetText())
      if type(raw) ~= "string" then self:SetText(shown()); return end
      local n = tonumber(raw)
      if not n or n < lo or n > hi then
        self:SetText(shown())
        return
      end
      n = math.floor(n)
      if key == "autoCooldownSec" then
        slashNow("cooldown " .. n)
      elseif key == "autoRateCount" or key == "autoRateWindow" then
        local d = db() or {}
        local count = (key == "autoRateCount") and n or (tonumber(d.autoRateCount) or 5)
        local window = (key == "autoRateWindow") and n or (tonumber(d.autoRateWindow) or 60)
        slashNow("rate " .. count .. " " .. window)
      elseif key == "autoBlockLimit" then
        slashNow("block " .. n)
      end
    end
    eb:SetScript("OnEscapePressed", function(self) self:SetText(shown()); self:ClearFocus() end)
    eb:SetScript("OnEnterPressed", function(self) apply(self); self:ClearFocus() end)
    eb:SetScript("OnEditFocusLost", function(self) apply(self) end)
    return eb
  end
  A.cdSecLabel = optLabel("Cooldown seconds")
  A.cdSecBox = limitBox("ForeverPriceNotesAHCooldownSec", "autoCooldownSec", 0, 3600)
  A.rateCountBox = limitBox("ForeverPriceNotesAHRateCount", "autoRateCount", 1, 100)
  A.ratePerLabel = optLabel("sends per")
  A.rateWindowBox = limitBox("ForeverPriceNotesAHRateWindow", "autoRateWindow", 1, 3600)
  A.rateSecLabel = optLabel("sec")
  A.blockLabel = optLabel("Block after failed sends")
  A.blockBox = limitBox("ForeverPriceNotesAHBlockLimit", "autoBlockLimit", 1, 20)
  A.rateWarn = optLabel("")
  if A.rateWarn.SetWordWrap then A.rateWarn:SetWordWrap(true) end
  if A.rateWarn.SetJustifyV then A.rateWarn:SetJustifyV("TOP") end

  -- Item loads (level, quality, usable) and names: only while shown, never in combat.
  panel:SetScript("OnUpdate", function(_, elapsed) A.tick(elapsed) end)
  panel:RegisterEvent("PLAYER_LEVEL_UP")
  panel:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LEVEL_UP" then
      for _, i in pairs(INFO) do i.full = nil end
    end
    if A.shown then ns.AH_LayoutPanel() end
  end)
  panel:Hide()
end

function A.tick(elapsed)
  if not A.shown or inCombat() then return end
  local e = E()
  local rebuild = e and e.tick(elapsed) or false
  A.elapsed = (A.elapsed or 0) + (elapsed or 0)
  if A.elapsed >= TICK then
    A.elapsed = 0
    local n = 0
    while n < LOAD_PER_TICK and #A.loadQ > 0 do
      local id = table.remove(A.loadQ, 1)
      A.loadQueued[id] = nil
      if e then e.requestItem(id) end
      if INFO[id] then
        INFO[id].full = nil
        INFO[id].skillReady = nil
        INFO[id].skill = nil
      end
      n = n + 1
    end
    -- Recipe skill: same chunked pass, after the item cache load. Never query
    -- tooltips from paint. Visible rows are taken before the snapshot queue.
    local batch = B.TakeSkills(A, LOAD_PER_TICK, 64)
    local sn = #batch
    for si = 1, sn do
      local id = batch[si]
      if not hydrateSkill(id) then
        -- Item cache not ready: request the load; full() queues skill after it lands.
        queueLoad(id)
      end
    end
    if n > 0 or sn > 0 then
      A.settle = 8
      -- Rebuild now only when the displayed level is the sort or the filter.
      -- Otherwise paint the rows already on screen so "..." clears as skills land.
      if sn > 0 then
        local f = filters()
        local levelFilter = (tonumber(f.minLevel) or 0) > 0 or (tonumber(f.maxLevel) or 0) > 0
        if A.sort == "level" or levelFilter then rebuild = true else paint() end
      end
    elseif (A.settle or 0) > 0 then
      A.settle = A.settle - 1
      if A.settle % 4 == 0 then rebuild = true end
    end
  end
  if rebuild then update(true) end
end

function ns.AH_Build(win, pnApi)
  api = pnApi or {}
  api.win = win
  build()
  return A.panel
end

function ns.AH_IsShown()
  return A.shown == true
end

local function loadSaved()
  local d = db()
  if not d then return end
  A.house = d.searchHouse or A.house or 111
  A.sort = B.SORT_KEYS[d.searchSort] and d.searchSort or "price"
  A.desc = d.searchSortDesc == true
  if type(d.browseCategory) == "string" then A.cat = d.browseCategory end
end

function ns.AH_SetShown(want)
  want = want == true
  if want == A.shown then
    if want and api.layout then api.layout() end
    return
  end
  A.shown = want
  if want then
    if ns.Views_HideOthers then ns.Views_HideOthers("AH") end -- 0.3.48: one place (Logic.lua)
    build()
    loadSaved()
    A.house = A.house or 111
    if A.panel then A.panel:Show() end
  else
    A.filterOpen, A.optionsOpen = false, false
    if A.panel then A.panel:Hide() end
    if A.box and A.box.HasFocus and A.box:HasFocus() then A.box:ClearFocus() end
    hideTip()
  end
  if api.onShownChanged then api.onShownChanged(A.shown) end
  if api.layout then api.layout() end
  if want then update(true) end
end

-- Core.lua layoutTabs calls this with the content top (below the tabs and
-- the kill bar). The panel fills the notes column; the map keeps its side.
function ns.AH_Layout(top)
  if not A.panel or not api.win then return end
  if not A.shown then
    A.panel:Hide()
    return
  end
  if type(top) == "number" then A.lastTop = top end
  top = A.lastTop or top or 78
  local right = 10
  if ns.Map_IsVisible and ns.Map_IsVisible() and ns.Map_ReservedWidth then
    right = (ns.Map_ReservedWidth() or 0) + 16
  end
  A.panel:ClearAllPoints()
  A.panel:SetPoint("TOPLEFT", api.win, "TOPLEFT", 10, -(top + 4))
  A.panel:SetPoint("BOTTOMRIGHT", api.win, "BOTTOMRIGHT", -right, 42)
  A.panel:Show()
  ns.AH_LayoutPanel()
end

-- /ahp search <words>, /pnotes ah <words>: the box shows the query (no focus).
-- A typed search looks in every category (like the AH search box).
function ns.AH_SetQuery(query)
  if type(query) ~= "string" then query = "" end
  A.query = query
  if query ~= "" then A.cat = nil end
  if A.box and A.box.SetText then A.box:SetText(query) end
  if A.shown then update() end
end

-- AHCore calls this once when the old standalone keeps its own features.
function ns.AH_OnPassive()
  if not noticeShown then
    noticeShown = true
    print("|cff66ccffNotes|r: " .. ns.AH_LEGACY_NOTICE)
  end
  if A.shown then ns.AH_LayoutPanel() end
end
