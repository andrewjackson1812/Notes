-- ForeverPriceNotes 0.3.36: a short BiS line in item tooltips (Tim, Nov 29 2026:
-- "when I hover an item in my bags or on my character page, tell me what's
-- better for my level and spec"). At most 4 lines, only for gear your class
-- can use (or that is on your list), for YOUR class, your own spec (0.3.42:
-- saved with Save as my spec, else talents; never the spec last browsed in the
-- BiS window), your level range and faction.
-- Post-call only (TooltipDataProcessor.AddTooltipPostCall, like QuestWorld.lua),
-- on GameTooltip and ItemRefTooltip, never the compare tooltips. Nothing is
-- replaced, so no taint. The BIS data addon loads on the first gear hover,
-- one frame later and never in combat; bag and character-page tooltips
-- rebuild themselves, so the line shows on the next refresh.
-- /pnotes bistip on|off (saved in ForeverPriceNotesDB.bis.tooltip).
local _, ns = ...

local T = { installed = false, loadQueued = false, loadFailed = false, done = setmetatable({}, { __mode = "k" }) }
ns.BISTip_State = T

local function isSecret(v)
  return issecretvalue and issecretvalue(v) or false
end

local function bisSettings()
  local db = ForeverPriceNotesDB
  if type(db) ~= "table" then return nil end
  if type(db.bis) ~= "table" then db.bis = {} end
  if type(db.bis.spec) ~= "table" then db.bis.spec = {} end
  return db.bis
end

function ns.BISTip_On()
  local s = bisSettings()
  return not (s and s.tooltip == false)
end

function ns.BISTip_Set(on)
  local s = bisSettings()
  if s then s.tooltip = on and true or false end
end

local function pass(ok, ...)
  if not ok then return nil end
  for i = 1, select("#", ...) do
    if isSecret((select(i, ...))) then return nil end
  end
  return ...
end

local function call(fn, ...)
  if type(fn) ~= "function" then return nil end
  return pass(pcall(fn, ...))
end

-- 0.3.43 (Claude review 2.1): a tooltip never loads data, not even deferred
-- (lesson 60). The BiS data loads from a click (BiS window / button, out of
-- combat); until then gear tooltips simply have no BiS line.

-- Who the line is for: the player's class, own spec (ns.BIS_MySpec), level range, faction.
function ns.BISTip_Context()
  bisSettings()
  -- 0.3.42: this character's own spec (saved, else talents), never the spec
  -- last viewed in the BiS window for a guildie.
  local cls, spec = ns.BIS_MySpec()
  if not (cls and spec) then return nil end
  local L = ns.BIS_BracketForLevel(tonumber((call(UnitLevel, "player"))) or 60)
  local f = call(UnitFactionGroup, "player")
  if f ~= "Alliance" and f ~= "Horde" then f = nil end
  return { cls = cls, key = cls .. ":" .. spec, L = L, faction = f }
end

-- Lines for one item id (also used by the kit).
function ns.BISTip_Lines(id)
  local ctx = ns.BISTip_Context()
  if not ctx then return {} end
  local ci = C_Item
  local fn = (type(ci) == "table" and ci.GetItemInfoInstant) or GetItemInfoInstant
  local _, _, _, loc, _, classID, subID = call(fn, id)
  local listed = ns.BIS_ItemListed(ctx.key, ctx.L, id)
  if not ns.BIS_TipRelevant(ctx.cls, loc, classID, subID, listed) then return {} end
  local res = ns.BIS_ItemCheck(ctx.key, ctx.L, ctx.faction, id, loc)
  return ns.BIS_ItemTipLines(res, ctx.L)
end

function ns.BISTip_OnItem(tip, data)
  if tip ~= rawget(_G, "GameTooltip") and tip ~= rawget(_G, "ItemRefTooltip") then return end
  if not ns.BISTip_On() then return end
  if type(data) ~= "table" or isSecret(data) then return end
  local id = rawget(data, "id")
  if isSecret(id) then return end
  id = tonumber(id)
  if not id then return end
  if not ns.BIS_IsLoaded() then return end
  local lines = ns.BISTip_Lines(id)
  if #lines == 0 then return end
  -- One block per tooltip build (lesson 2). Kept in our own weak table, never
  -- as fields on Blizzard's tooltip (lesson 1).
  local n = tonumber((call(tip.NumLines, tip))) or 0
  local last = T.done[tip]
  if last and last.data == data and last.n == n then return end
  for i = 1, #lines do
    local l = lines[i]
    tip:AddLine(l[1], l[2], l[3], l[4], true)
  end
  T.done[tip] = { data = data, n = tonumber((call(tip.NumLines, tip))) or 0 }
  -- No tip:Show() here: TooltipDataHandler.lua:298-300 calls self:Show() right
  -- after the post-calls; showing it from addon code would run the tooltip's
  -- OnShow (padding, narration fields) tainted (lesson 62).
end

local function install()
  if T.installed then return end
  local tdp = rawget(_G, "TooltipDataProcessor")
  local e = rawget(_G, "Enum")
  local tt = e and rawget(e, "TooltipDataType")
  local kind = type(tt) == "table" and rawget(tt, "Item") or nil
  if type(tdp) ~= "table" or type(tdp.AddTooltipPostCall) ~= "function" or kind == nil then return end
  T.installed = true
  pcall(tdp.AddTooltipPostCall, kind, function(tip, data) pcall(ns.BISTip_OnItem, tip, data) end)
end
ns.BISTip_Install = install

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self)
  install()
  self:UnregisterEvent("PLAYER_LOGIN")
end)
