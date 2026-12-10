-- ForeverPriceNotes GoldTracker.lua (0.3.2): gold tracker (session totals).
-- Toggle: the Gold button in the kill tracker bar, or /pnotes gold on|off.
-- While on: coin looted, vendor value of looted items, AH value of looted
-- items (Forever AH Prices, house 111; unpriced items are counted, never
-- guessed), time, and gold per hour; money sold to vendors is shown apart.
-- Turning it off keeps the last session's summary.
--
-- From the Forever 1.60.1 UI source (Blizzard_APIDocumentationGenerated):
--   * C_Item.GetItemInfo returns sellPrice as its 11th value
--     (ItemDocumentation.lua: itemName, itemLink, itemQuality, itemLevel,
--     itemMinLevel, itemType, itemSubType, itemStackCount, itemEquipLoc,
--     itemTexture, sellPrice, ...). GET_ITEM_INFO_RECEIVED (itemID, success).
--   * CHAT_MSG_LOOT and CHAT_MSG_MONEY: SynchronousEvent; the text argument
--     is NOT marked NeverSecret, so it goes through issecretvalue first and a
--     secret line is skipped (and logged).
--   * PLAYER_MONEY, MERCHANT_SHOW, MERCHANT_CLOSED, GetMoney (number).
-- NOT in the UI source (client GlobalStrings): LOOT_ITEM_SELF,
-- LOOT_ITEM_SELF_MULTIPLE, YOU_LOOT_MONEY, LOOT_MONEY_SPLIT, GOLD_AMOUNT,
-- SILVER_AMOUNT, COPPER_AMOUNT. They are read from the client at runtime;
-- the Classic English text is only a fallback, and the session line of the
-- gold log records which was used (lesson 0): /pnotes goldlog on|off|clear
-- No protected or restricted API, no Blizzard frame touched, no combat log.
--
-- 0.3.6 (Tim, Nov 23 2026 10:39 EST): Reset (asks first and can save the
-- session before it is cleared), End & save, and saved named sessions in
-- ForeverPriceNotesDB.goldSessions (GoldLogic.lua). Turning Gold off stops the
-- count at once and opens the Save prompt (skipped for a session under a
-- minute that earned nothing); "Keep tracking" resumes the same session.
-- The dialogs and the Gold sessions tab are in GoldSessions.lua.
local _, ns = ...

local GOLDLOG_MAX = 200
local GOLDLOG_VERSION = "0.3.2"
local FALLBACK = {
  LOOT_ITEM_SELF = "You receive loot: %s.",
  LOOT_ITEM_SELF_MULTIPLE = "You receive loot: %sx%d.",
  YOU_LOOT_MONEY = "You loot %s",
  LOOT_MONEY_SPLIT = "Your share of the loot is %s.",
  GOLD_AMOUNT = "%d Gold",
  SILVER_AMOUNT = "%d Silver",
  COPPER_AMOUNT = "%d Copper",
}

local G = { ctx = {} }
local cb = {}
local eventFrame

local function isSecret(v)
  local f = _G.issecretvalue
  if type(f) ~= "function" then return false end
  local ok, r = pcall(f, v)
  if not ok then return true end
  return r == true
end

local function nowSecs()
  local f = _G.time
  if type(f) ~= "function" then return 0 end
  local ok, v = pcall(f)
  if not ok or isSecret(v) then return 0 end
  return tonumber(v) or 0
end

local function getDB() return cb.getDB and cb.getDB() or nil end
local function say(msg) if cb.say then cb.say(msg) else print("Notes: " .. msg) end end

local function gold()
  local db = getDB()
  if type(db) ~= "table" then return nil end
  if type(db.gold) ~= "table" or db.gold.ver ~= 1 then ns.normalizeGold(db) end
  return db.gold
end

-- 0.3.6: saved sessions (account-wide, like the notes).
local function sessions()
  local db = getDB()
  if type(db) ~= "table" then return nil end
  if type(db.goldSessions) ~= "table" or db.goldSessions.ver ~= 1 then ns.normalizeGoldSessions(db) end
  return db.goldSessions
end
ns.Gold_Sessions = sessions

-- ---------------------------------------------------------------- gold log (diagnostic)
-- Capped ring buffer in ForeverPriceNotesDB.goldlog; game chat lines about
-- loot and money only, never note text or anything typed.
local function logDB()
  local db = getDB()
  if type(db) ~= "table" then return nil end
  local l = db.goldlog
  if type(l) ~= "table" or l.ver ~= GOLDLOG_VERSION then
    l = { ver = GOLDLOG_VERSION, on = true, seq = 0, max = GOLDLOG_MAX, log = {} }
    db.goldlog = l
  end
  if type(l.log) ~= "table" then l.log = {} end
  l.seq = tonumber(l.seq) or 0
  return l
end

local function clean(s)
  if isSecret(s) then return "SECRET" end
  if type(s) ~= "string" then return tostring(s) end
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|H[^|]*|h", ""):gsub("|h", ""):gsub("[%c|]", "?")
  if #s > 90 then s = s:sub(1, 90) .. "~" end
  return s
end

local function glog(ev, detail)
  local l = logDB()
  if not l or not l.on then return end
  l.seq = l.seq + 1
  local t = 0
  if type(_G.GetTime) == "function" then
    local ok, v = pcall(_G.GetTime)
    if ok and not isSecret(v) then t = tonumber(v) or 0 end
  end
  l.log[((l.seq - 1) % GOLDLOG_MAX) + 1] = string.format("%d %.1f %s %s", l.seq, t, ev, detail or "")
end

-- ---------------------------------------------------------------- client strings
local function clientString(name)
  local v = _G[name]
  if type(v) == "string" and not isSecret(v) and v ~= "" then return v, "client" end
  return FALLBACK[name], "fallback"
end

local function buildPatterns()
  local src = {}
  local function c(name)
    local v, from = clientString(name)
    src[#src + 1] = name .. "=" .. from .. ":" .. clean(v)
    return ns.goldFmtToPattern(v)
  end
  G.lootPats = {}
  local m = c("LOOT_ITEM_SELF_MULTIPLE")
  if m then G.lootPats[#G.lootPats + 1] = { compiled = m, multiple = true } end
  local s = c("LOOT_ITEM_SELF")
  if s then G.lootPats[#G.lootPats + 1] = { compiled = s, multiple = false } end
  G.moneyPats = {}
  for _, n in ipairs({ "YOU_LOOT_MONEY", "LOOT_MONEY_SPLIT" }) do
    local p = c(n)
    if p then G.moneyPats[#G.moneyPats + 1] = p end
  end
  G.units = {
    gold = ns.goldUnitPattern((clientString("GOLD_AMOUNT"))),
    silver = ns.goldUnitPattern((clientString("SILVER_AMOUNT"))),
    copper = ns.goldUnitPattern((clientString("COPPER_AMOUNT"))),
  }
  for _, n in ipairs({ "GOLD_AMOUNT", "SILVER_AMOUNT", "COPPER_AMOUNT" }) do
    local v, from = clientString(n)
    src[#src + 1] = n .. "=" .. from .. ":" .. clean(v)
  end
  return table.concat(src, " ")
end

-- ---------------------------------------------------------------- prices
local function sellPrice(itemID)
  local ci = _G.C_Item
  local fn = type(ci) == "table" and ci.GetItemInfo or _G.GetItemInfo
  if type(fn) ~= "function" then return nil, "nofn" end
  local r = { pcall(fn, itemID) }
  if not r[1] then return nil, "err" end
  local name, price = r[2], r[12]
  if isSecret(name) or isSecret(price) then return nil, "secret" end
  if name == nil then return nil, "uncached" end
  if type(price) ~= "number" then return nil, "noprice" end
  return price, "ok"
end

local function ahPrice(itemID)
  local fn = _G.ForeverAHPrices_GetCheapest
  if type(fn) ~= "function" then return nil, "noAHP" end
  local ok, p = pcall(fn, itemID, ns.DEFAULT_HOUSE or 111)
  if not ok then return nil, "err" end
  if isSecret(p) or type(p) ~= "number" or p <= 0 then return nil, "unpriced" end
  return p, "ok"
end

local function money()
  local f = _G.GetMoney
  if type(f) ~= "function" then return nil end
  local ok, v = pcall(f)
  if not ok or isSecret(v) or type(v) ~= "number" then return nil end
  return v
end

-- ---------------------------------------------------------------- session
local function session()
  local g = gold()
  return g and g.on and g.cur or nil
end

local function elapsed()
  local s = session()
  if not s then return 0 end
  return ns.goldElapsed(s, nowSecs(), G.segStart)
end

local function flushSegment()
  local s = session()
  if s and G.segStart then
    s.secs = ns.goldElapsed(s, nowSecs(), G.segStart)
    G.segStart = nowSecs()
  end
end

local function refresh()
  if ns.Kill_Refresh then ns.Kill_Refresh() end
end

function ns.Gold_IsOn()
  local g = gold()
  return g and g.on and true or false
end

-- 0.3.6: the zone where a session starts (C_Map.GetBestMapForUnit and
-- C_Map.GetMapInfo, MapDocumentation in the Forever UI source; the same calls
-- Map.lua uses). Secret or missing values give no zone.
local function zoneNow()
  local cm = _G.C_Map
  if type(cm) ~= "table" or type(cm.GetBestMapForUnit) ~= "function" or type(cm.GetMapInfo) ~= "function" then return nil end
  local ok, id = pcall(cm.GetBestMapForUnit, "player")
  if not ok or isSecret(id) then return nil end
  id = tonumber(id)
  if not id or id <= 0 then return nil end
  local ok2, info = pcall(cm.GetMapInfo, id)
  if not ok2 or isSecret(info) or type(info) ~= "table" then return id, nil end
  local name = info.name
  if isSecret(name) or type(name) ~= "string" then return id, nil end
  return id, ns.goldCleanName(name, 64)
end

local function startSession(g)
  g.on = true
  g.cur = ns.goldNewSession()
  g.cur.started = nowSecs()
  g.cur.zoneID, g.cur.zone = zoneNow()
  G.segStart = nowSecs()
  G.lastMoney = money()
  glog("start", "money=" .. tostring(G.lastMoney) .. " ahp=" .. (type(_G.ForeverAHPrices_GetCheapest) == "function" and "fn" or "none"))
end

-- A pending Save prompt is settled as "Don't save" when the tracker is
-- started again or reset before Tim answers it.
local function dropPrompt()
  if ns.GoldUI_DropPending then ns.GoldUI_DropPending() end
end

function ns.Gold_SetOn(on)
  local g = gold()
  if not g then return end
  if on and not g.on then
    dropPrompt()
    startSession(g)
  elseif not on and g.on then
    flushSegment()
    local s = g.cur
    G.prevLast = g.last
    if s then
      s.ended = nowSecs()
      g.last = s
    end
    g.cur, g.on, G.segStart = nil, false, nil
    glog("stop", g.last and ("secs=" .. g.last.secs .. " coin=" .. g.last.coin .. " vend=" .. g.last.vend .. " ah=" .. g.last.ah .. " unpriced=" .. g.last.unpriced .. " sold=" .. g.last.sold) or "")
  end
  refresh()
end

-- ---------------------------------------------------------------- 0.3.6 end / save / reset
local function sessionsChanged()
  if ns.Sessions_Refresh then ns.Sessions_Refresh() end
end

local function saveSession(s, name, meta)
  local gs = sessions()
  if not gs or type(s) ~= "table" then return nil end
  local e, dropped = ns.goldSessionsAdd(gs, s, name, meta)
  if e then
    ns.goldRecentAdd(gs, e.name)
    glog("saved", "id=" .. e.id .. " n=" .. #gs.list)
    say("Saved gold session \"" .. e.name .. "\" (" .. ns.goldTime(e.secs) .. ", " .. ns.goldMoney(e.coin + e.vend) .. ").")
  end
  if dropped and #dropped > 0 then
    say(string.format("Gold sessions keep the newest %d; removed the oldest (%s).", ns.GOLD_SESSIONS_MAX,
      tostring(dropped[1].name)))
  end
  sessionsChanged()
  return e
end

-- Starts the count over (tracker on) or clears the last-session row (off).
local function doReset()
  local g = gold()
  if not g then return end
  dropPrompt()
  if g.on then
    g.last = nil
    startSession(g)
    glog("reset", "running")
    say("Gold tracker reset: counting again from zero.")
  else
    g.last = nil
    glog("reset", "last cleared")
    say("Gold tracker reset: last session cleared.")
  end
  refresh()
end
ns._GoldDoReset = doReset

local function infoFor(s, secs)
  return {
    secs = secs, started = s.started, ended = s.ended, zone = s.zone,
    gold = s.coin + s.vend, rate = ns.goldRate(s.coin + s.vend, secs), ah = s.ah,
  }
end

-- Gold off (button, /pnotes gold off, End & save): stop now, then ask for a name.
function ns.Gold_TurnOff(via)
  local g = gold()
  if not g or not g.on then return false end
  ns.Gold_SetOn(false)
  local s = g.last
  if not s or not ns.goldWantsPrompt(s, s.secs) then
    glog("endNoPrompt", "via=" .. tostring(via))
    return false
  end
  glog("endPrompt", "via=" .. tostring(via))
  if not ns.GoldUI_ShowSave then return false end
  ns.GoldUI_ShowSave("end", infoFor(s, s.secs), {
    save = function(name, meta)
      local gg = gold()
      if not gg or gg.last ~= s then return end
      saveSession(s, name, meta)
      gg.last = nil
      refresh()
    end,
    dontSave = function() glog("endDontSave", "") end,
    keep = function()
      local gg = gold()
      if not gg or gg.on or gg.last ~= s then return end
      s.ended = nil
      gg.cur, gg.on = s, true
      gg.last = G.prevLast
      G.segStart = nowSecs()
      G.lastMoney = money()
      glog("endKeep", "")
      refresh()
    end,
  })
  return true
end

-- Reset (button or /pnotes gold reset): always asks first.
function ns.Gold_RequestReset()
  local g = gold()
  if not g then return end
  local s, live
  if g.on and g.cur then
    flushSegment(); s, live = g.cur, true
  elseif g.last then
    s, live = g.last, false
  else
    say("Gold tracker: nothing to reset.")
    return
  end
  local secs = s.secs
  local summary = "This session: " .. ns.goldTime(secs) .. ", " .. ns.goldMoney(s.coin + s.vend) .. " (coin + vendor), AH " .. ns.goldMoney(s.ah) .. "."
  local saved = (not live) and ns.goldIsSaved(sessions(), s)
  if not ns.GoldUI_Confirm then return end
  if saved or not ns.goldEarned(s) then
    ns.GoldUI_Confirm({
      key = "FOREVERPRICENOTES_GOLD_RESET2",
      text = "Reset the gold tracker?\n" .. (saved and "This session is already saved in Gold sessions." or "Nothing was earned in this session."),
      buttons = { { "Reset", doReset }, { "Cancel", function() end } },
    })
    return
  end
  ns.GoldUI_Confirm({
    key = "FOREVERPRICENOTES_GOLD_RESET",
    text = "Reset the gold tracker?\n" .. summary .. "\nIt is not saved in Gold sessions yet.",
    buttons = {
      { "Save, then reset", function()
        if not ns.GoldUI_ShowSave then return end
        ns.GoldUI_ShowSave("reset", infoFor(s, secs), {
          save = function(name, meta)
            local gg = gold()
            if not gg then return end
            local snap
            if gg.on and gg.cur == s then
              flushSegment()
              snap = ns.goldNormSession(s)
              snap.ended = nowSecs()
            elseif gg.last == s then
              snap = s
            else
              return
            end
            saveSession(snap, name, meta)
            doReset()
          end,
          dontSave = doReset,
          keep = function() glog("resetCancel", "") end,
        })
      end },
      { "Reset, don't save", doReset },
      { "Cancel", function() glog("resetCancel", "") end },
    },
  })
end

-- ---------------------------------------------------------------- events
local function onLoot(text)
  if isSecret(text) then glog("loot", "SECRET text skipped"); return end
  if type(text) ~= "string" then return end
  local s = session()
  if not s then return end
  local id, count = ns.goldParseLoot(text, G.lootPats)
  if not id then glog("lootOther", clean(text)); return end
  local sp, sst = sellPrice(id)
  local ap, ast = ahPrice(id)
  ns.goldAddItem(s, id, count, sp, ap)
  glog("loot", string.format("id=%d n=%d sell=%s(%s) ah=%s(%s)", id, count, tostring(sp), sst, tostring(ap), ast))
  refresh()
end

local function onMoney(text)
  if isSecret(text) then glog("money", "SECRET text skipped"); return end
  if type(text) ~= "string" then return end
  local s = session()
  if not s then return end
  local c = ns.goldParseMoney(text, G.moneyPats, G.units)
  if not c then glog("moneyUnparsed", clean(text)); return end
  ns.goldAddCoin(s, c)
  glog("money", "copper=" .. c .. " text=" .. clean(text))
  refresh()
end

local function onPlayerMoney()
  local m = money()
  local prev = G.lastMoney
  G.lastMoney = m
  local s = session()
  if not s or not m or not prev then return end
  local d = m - prev
  local ctx = {}
  for k, v in pairs(G.ctx) do if v then ctx[#ctx + 1] = k end end
  table.sort(ctx)
  glog("playerMoney", "delta=" .. d .. " ctx=" .. (#ctx > 0 and table.concat(ctx, ",") or "-"))
  if d > 0 and G.ctx.merchant then
    ns.goldAddSold(s, d)
    refresh()
  end
end

local CTX = {
  MERCHANT_SHOW = { "merchant", true }, MERCHANT_CLOSED = { "merchant", false },
  MAIL_SHOW = { "mail", true }, MAIL_CLOSED = { "mail", false },
  AUCTION_HOUSE_SHOW = { "auction", true }, AUCTION_HOUSE_CLOSED = { "auction", false },
  TRADE_SHOW = { "trade", true }, TRADE_CLOSED = { "trade", false },
  LOOT_OPENED = { "loot", true }, LOOT_CLOSED = { "loot", false },
}

local function onEvent(_, event, a1, a2)
  if event == "CHAT_MSG_LOOT" then onLoot(a1)
  elseif event == "CHAT_MSG_MONEY" then onMoney(a1)
  elseif event == "PLAYER_MONEY" then onPlayerMoney()
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    if ns.Sessions_ItemInfo and not isSecret(a1) then ns.Sessions_ItemInfo(a1) end
    local s = session()
    if s and not isSecret(a1) and type(a1) == "number" and s.pending[a1] and a2 ~= false then
      local sp, st = sellPrice(a1)
      if ns.goldResolvePending(s, a1, sp) then
        glog("sellPrice", "id=" .. a1 .. " sell=" .. tostring(sp) .. "(" .. st .. ")")
        refresh()
      end
    end
  elseif event == "PLAYER_LOGOUT" then
    flushSegment()
    G.segStart = nil
  elseif CTX[event] then
    G.ctx[CTX[event][1]] = CTX[event][2]
    if session() then glog("ctx", event) end
  end
end

local EVENTS = { "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "PLAYER_MONEY", "GET_ITEM_INFO_RECEIVED", "PLAYER_LOGOUT",
  "MERCHANT_SHOW", "MERCHANT_CLOSED", "MAIL_SHOW", "MAIL_CLOSED", "AUCTION_HOUSE_SHOW", "AUCTION_HOUSE_CLOSED",
  "TRADE_SHOW", "TRADE_CLOSED", "LOOT_OPENED", "LOOT_CLOSED" }

-- ---------------------------------------------------------------- UI (kill tracker bar + floating counter)
local function shownSession()
  local g = gold()
  if not g then return nil end
  if g.on and g.cur then return g.cur, elapsed(), "Gold", true end
  if g.last then return g.last, g.last.secs, "Last gold session", false end
  return nil
end

-- True when the bar shows a gold row (running or last session).
function ns.Gold_RowShown()
  return shownSession() ~= nil
end

function ns.Gold_HeaderButtons()
  return { btn = G.btn, resetBtn = G.resetBtn, endBtn = G.endBtn }
end

function ns.Gold_HasLast()
  local g = gold and gold() or nil
  return g and g.last and true or false
end

function ns.Gold_BuildBar(bar, anchor)
  if G.btn then return end
  local b = cb.makeButton(bar, 64, "Gold: Off", function()
    if ns.Gold_IsOn() then ns.Gold_TurnOff("button") else ns.Gold_SetOn(true) end
  end, "Track gold: coin looted, vendor and AH value of looted items, gold per hour")
  b:SetPoint("LEFT", anchor, "RIGHT", 6, 0)
  G.btn = b
  -- 0.3.6: Reset (asks first) and End & save.
  local rb = cb.makeButton(bar, 44, "Reset", function() ns.Gold_RequestReset() end,
    "Reset gold tracker\nStarts the count over at zero.\nYou can save this session first.")
  rb:SetPoint("LEFT", b, "RIGHT", 6, 0)
  G.resetBtn = rb
  local eb = cb.makeButton(bar, 70, "End & save", function() ns.Gold_TurnOff("end") end,
    "Stop tracking and save this session under a name")
  eb:SetPoint("LEFT", rb, "RIGHT", 6, 0)
  G.endBtn = eb
  local row = CreateFrame("Frame", nil, bar)
  row:SetHeight(18)
  row:EnableMouse(true)
  local fs = row:CreateFontString(nil, "OVERLAY")
  if cb.fontObject then cb.fontObject(fs, "GameFontHighlightSmall") end
  fs:SetPoint("LEFT", row, "LEFT", 4, 0)
  fs:SetPoint("RIGHT", row, "RIGHT", -4, 0)
  fs:SetJustifyH("LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  row.fpnText = fs
  row:SetScript("OnEnter", function(self)
    local s, secs, label = shownSession()
    if not s or not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText(label)
    local lines = ns.goldDetail(s, secs)
    for i = 1, #lines do GameTooltip:AddLine(lines[i], 1, 1, 1) end
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  row:Hide()
  G.row = row
end

local function setText(fs, t)
  if fs and fs.fpnLast ~= t then fs.fpnLast = t; fs:SetText(t) end
end

-- Called from Kill_Layout: places the gold row at y and returns the next y.
function ns.Gold_BarRow(bar, y, rightInset)
  rightInset = tonumber(rightInset) or 4
  if rightInset < 4 then rightInset = 4 end
  if G.btn then cb.setSwitch(G.btn, ns.Gold_IsOn(), "Gold: On", "Gold: Off") end
  do
    local g = gold()
    local on = g and g.on and true or false
    if G.resetBtn then if on or (g and g.last) then G.resetBtn:Show() else G.resetBtn:Hide() end end
    if G.endBtn then if on then G.endBtn:Show() else G.endBtn:Hide() end end
  end
  local row = G.row
  if not row then return y end
  local s, secs, label, live = shownSession()
  if not s then row:Hide(); return y end
  row:ClearAllPoints()
  row:SetPoint("TOPLEFT", bar, "TOPLEFT", 4, y)
  row:SetPoint("TOPRIGHT", bar, "TOPRIGHT", -rightInset, y)
  setText(row.fpnText, ns.goldLine(s, secs, label))
  if live then row.fpnText:SetTextColor(1, 0.82, 0) else row.fpnText:SetTextColor(0.6, 0.6, 0.6) end
  row:Show()
  return y - 18
end

-- Floating counter line (only while on). Returns the height used.
function ns.Gold_MiniLine(m, y)
  if not G.mini then
    local fs = m:CreateFontString(nil, "OVERLAY")
    if cb.fontObject then cb.fontObject(fs, "GameFontNormalSmall") end
    fs:SetJustifyH("LEFT")
    fs:SetWidth(186)
    G.mini = fs
  end
  local s = session()
  if not s then G.mini:Hide(); return 0 end
  G.mini:ClearAllPoints()
  G.mini:SetPoint("TOPLEFT", m, "TOPLEFT", 7, y)
  setText(G.mini, ns.goldMiniLine(s, elapsed()))
  G.mini:Show()
  return 18
end

-- Text-only update once a second while on (no layout, no writes unless the
-- text changed).
local function tickTexts()
  local s, secs, label = shownSession()
  if not s then return end
  if G.row and G.row:IsShown() then setText(G.row.fpnText, ns.goldLine(s, secs, label)) end
  if G.mini and G.mini:IsShown() and session() then setText(G.mini, ns.goldMiniLine(s, secs)) end
end

-- ---------------------------------------------------------------- slash
function ns.Gold_Slash(rest)
  local g = gold()
  if not g then say("The gold tracker is not ready yet."); return end
  local arg = (type(rest) == "string" and rest:match("^(%S*)") or ""):lower()
  if arg == "on" then
    ns.Gold_SetOn(true); say("Gold tracker on (new session).")
  elseif arg == "off" then
    if not g.on then say("Gold tracker is already off."); return end
    if ns.Gold_TurnOff("slash") then
      say("Gold tracker off. Name the session to save it in Gold sessions, or choose Don't save.")
    else
      say("Gold tracker off. The last session's summary is kept.")
    end
  elseif arg == "reset" then
    ns.Gold_RequestReset()
  elseif arg == "sessions" then
    if ns.Sessions_Open then ns.Sessions_Open() end
  else
    local s, secs, label = shownSession()
    say("Gold tracker is " .. (g.on and "on" or "off") .. ". /pnotes gold on|off|reset|sessions")
    if s then
      say(label .. ":")
      local lines = ns.goldDetail(s, secs)
      for i = 1, #lines do say(lines[i]) end
    end
  end
end

function ns.GoldLog_Slash(rest)
  local l = logDB()
  if not l then say("The gold log is not ready yet."); return end
  local arg = (type(rest) == "string" and rest:match("^(%S*)") or ""):lower()
  if arg == "on" then
    l.on = true; glog("logOn", "v=" .. tostring(ns.VERSION)); say("Gold log on.")
  elseif arg == "off" then
    l.on = false; say("Gold log off.")
  elseif arg == "clear" then
    l.log, l.seq = {}, 0
    glog("session", buildPatterns())
    say("Gold log cleared.")
  else
    say("Gold log is " .. (l.on and "on" or "off") .. ", " .. tostring(l.seq) .. (l.seq == 1 and " entry so far." or " entries so far.") .. " /pnotes goldlog on|off|clear")
  end
end

-- ---------------------------------------------------------------- init
function ns.Gold_Init(callbacks)
  cb = callbacks or {}
  local db = getDB()
  if type(db) ~= "table" then return end
  ns.normalizeGold(db)
  -- 0.3.6: once, the 0.3.5 last session becomes the first saved session
  -- (db.gold itself is not changed).
  local migrated = ns.goldMigrateLast(db)
  logDB()
  glog("session", "v=" .. tostring(ns.VERSION) .. " " .. buildPatterns())
  if migrated then glog("migrated", "id=" .. migrated.id) end
  if ns.Gold_IsOn() then G.segStart = nowSecs() end
  G.lastMoney = money()
  eventFrame = CreateFrame("Frame")
  local failed = {}
  for i = 1, #EVENTS do
    local ok = pcall(eventFrame.RegisterEvent, eventFrame, EVENTS[i])
    if not ok then failed[#failed + 1] = EVENTS[i] end
  end
  if #failed > 0 then glog("registerFailed", table.concat(failed, ",")) end
  eventFrame:SetScript("OnEvent", onEvent)
  local acc = 0
  eventFrame:SetScript("OnUpdate", function(_, e)
    acc = acc + (tonumber(e) or 0)
    if acc < 1 then return end
    acc = 0
    if session() then tickTexts() end
  end)
end

-- test access
ns._Gold = G
ns._GoldEvent = function(event, ...) onEvent(eventFrame, event, ...) end
