-- ForeverPriceNotes Logic.lua: pure Lua 5.1 helpers (no WoW APIs).
-- Tab storage, quantity/link parsing, and auction-price totals.

local _, ns = ...

ns.VERSION = "0.20.14"

-- True when a protected LoadAddOn must not run.
-- A missing InCombatLockdown (unit tests, or a client without that API) is
-- not combat. An error or a secret return is combat: fail closed.
function ns.IsInCombat()
  local fn = _G.InCombatLockdown
  if type(fn) ~= "function" then return false end
  local ok, v = pcall(fn)
  if not ok then return true end
  local sec = _G.issecretvalue
  if type(sec) == "function" then
    local oks, s = pcall(sec, v)
    if not oks or s == true then return true end
  end
  return v == true
end

-- 0.20.8: LoadOnDemand child addons. Capture LoadAddOn's loaded flag and
-- reason, and the enable state, so a turned-off folder is not reported as
-- missing. Guarded: a client without these APIs is treated as unknown.
ns.DATA_ADDON_TITLE = {
  ForeverPriceNotes_RewardDB = "Notes - Reward DB",
  ForeverPriceNotes_SpawnDB = "Notes - Spawn DB",
  ForeverPriceNotes_QuestDB = "Notes - Quest DB",
  ForeverPriceNotes_BISDB = "Notes - BIS DB",
  ForeverPriceNotes_EnchantDB = "Notes - Enchant DB",
  ForeverPriceNotes_PvPDB = "Notes - PvP DB",
  ForeverPriceNotes_ProfDB = "Notes - Professions DB",
  ForeverPriceNotes_ProfDBReagents = "Notes - Profession Reagents",
  ForeverPriceNotes_TierDB = "Notes - Tier DB",
}

function ns.AddOnDisabledMessage(addonName)
  local title = (ns.DATA_ADDON_TITLE and ns.DATA_ADDON_TITLE[addonName]) or tostring(addonName or "Notes")
  return title .. " is turned off for this character. Enable it in the AddOns list"
    .. " at character select, then log out and back in."
end

-- Shared search normalization for searched text: trim, lower case, drop
-- apostrophes, fold common accents, turn punctuation and dashes into spaces,
-- collapse spaces. A leading "The " stays in the text so "the" and "th"
-- still match it. Matching always uses plain find, so %, (, [, -, . never error.
local SEARCH_ACCENT = {
  ["\195\128"] = "a", ["\195\129"] = "a", ["\195\130"] = "a", ["\195\131"] = "a",
  ["\195\132"] = "a", ["\195\133"] = "a",
  ["\195\160"] = "a", ["\195\161"] = "a", ["\195\162"] = "a", ["\195\163"] = "a",
  ["\195\164"] = "a", ["\195\165"] = "a",
  ["\195\135"] = "c", ["\195\167"] = "c",
  ["\195\136"] = "e", ["\195\137"] = "e", ["\195\138"] = "e", ["\195\139"] = "e",
  ["\195\168"] = "e", ["\195\169"] = "e", ["\195\170"] = "e", ["\195\171"] = "e",
  ["\195\140"] = "i", ["\195\141"] = "i", ["\195\142"] = "i", ["\195\143"] = "i",
  ["\195\172"] = "i", ["\195\173"] = "i", ["\195\174"] = "i", ["\195\175"] = "i",
  ["\195\145"] = "n", ["\195\177"] = "n",
  ["\195\146"] = "o", ["\195\147"] = "o", ["\195\148"] = "o", ["\195\149"] = "o", ["\195\150"] = "o",
  ["\195\178"] = "o", ["\195\179"] = "o", ["\195\180"] = "o", ["\195\181"] = "o", ["\195\182"] = "o",
  ["\195\153"] = "u", ["\195\154"] = "u", ["\195\155"] = "u", ["\195\156"] = "u",
  ["\195\185"] = "u", ["\195\186"] = "u", ["\195\187"] = "u", ["\195\188"] = "u",
  ["\195\157"] = "y", ["\195\189"] = "y", ["\195\191"] = "y",
}
local function foldAccents(s)
  return (s:gsub("[\194-\244][\128-\191]+", function(ch)
    return SEARCH_ACCENT[ch] or ch
  end))
end

function ns.SearchNorm(s)
  if type(s) ~= "string" then return "" end
  s = string.lower(s)
  -- Most shipped names are plain letters and single spaces. Skip the
  -- slower folds unless this string can change.
  if not s:find("[^%w ]") and not s:find("  ", 1, true) and s:sub(1, 1) ~= " " and s:sub(-1) ~= " " then
    return s
  end
  if s:find("[\128-\255]") then s = foldAccents(s) end
  s = s:gsub("'", ""):gsub("\226\128\152", ""):gsub("\226\128\153", "")
  s = s:gsub("[%p]", " ")
  s = s:gsub("%s+", " "):gsub("^%s+", ""):gsub("%s+$", "")
  return s
end

-- Query normalization: same as SearchNorm, then drop a leading "The " so
-- "the deadmines" and "deadmines" both match. "the" itself stays "the".
function ns.SearchQuery(s)
  local q = ns.SearchNorm(s)
  if q:sub(1, 4) == "the " and #q > 4 then q = q:sub(5) end
  return q
end

-- True when the query is only spaces or punctuation and should not search.
function ns.SearchIsEmpty(s)
  return ns.SearchQuery(s) == ""
end

-- Plain find, then the same find with spaces removed so "ahn qiraj",
-- "ahn'qiraj" and "ahnqiraj" all match. The spaceless retry runs only when
-- the query or the target contains a space. A spaceless hit counts only when
-- it starts at the start of a word, and the return value is that word's
-- position in hay, so a hit after "the " still counts as a prefix.
-- hayBare and needleBare are optional cached forms.
function ns.SearchFindNorm(hay, needle, hayBare, needleBare, hayHasSpace)
  if type(hay) ~= "string" or type(needle) ~= "string" or needle == "" then return nil end
  local at = hay:find(needle, 1, true)
  if at then return at end
  local needleSpace
  if needleBare ~= nil then
    needleSpace = needleBare ~= needle
  else
    needleSpace = needle:find(" ", 1, true) ~= nil
  end
  if hayHasSpace == nil then hayHasSpace = hay:find(" ", 1, true) ~= nil end
  if not needleSpace and not hayHasSpace then return nil end
  local hs = hayBare or hay:gsub(" ", "")
  local ns_ = needleBare or needle:gsub(" ", "")
  if ns_ == "" then return nil end
  if not hs:find(ns_, 1, true) then return nil end
  local off = 1
  for pos, word in hay:gmatch("()(%S+)") do
    if hs:sub(off, off + #ns_ - 1) == ns_ then return pos end
    off = off + #word
  end
  return nil
end

function ns.SearchFind(hay, needle)
  local n = ns.SearchQuery(needle)
  if n == "" then return nil end
  local h = ns.SearchNorm(hay)
  return ns.SearchFindNorm(h, n)
end

-- True when a normalized hit is a prefix, including a name that starts with "The ".
function ns.SearchIsPrefix(hay, at)
  if at == 1 then return true end
  return at == 5 and type(hay) == "string" and hay:sub(1, 4) == "the "
end

-- Rank a normalized name for a capped list. rawQuery keeps a leading "the ".
-- Returns nil when the name does not match, otherwise prefix rank:
-- 2 when the name starts with the typed text, 1 for any other prefix hit, 0 otherwise.
function ns.SearchPrefixRank(hay, queryNorm, rawQuery, hayBare, needleBare, hayHasSpace)
  local at = ns.SearchFindNorm(hay, queryNorm, hayBare, needleBare, hayHasSpace)
  if not at then return nil end
  if type(rawQuery) == "string" and rawQuery ~= "" and hay:sub(1, #rawQuery) == rawQuery then
    return 2
  end
  if ns.SearchIsPrefix(hay, at) then return 1 end
  return 0
end

function ns.AddOnEnableState(name)
  if type(name) ~= "string" or name == "" then return nil end
  local C = rawget(_G, "C_AddOns")
  if type(C) == "table" and type(C.GetAddOnEnableState) == "function" then
    -- Ask for this character first. With no character the client can report
    -- the addon on when it is enabled for some other character.
    local un = rawget(_G, "UnitName")
    if type(un) == "function" then
      local okn, player = pcall(un, "player")
      if okn and player then
        local ok, st = pcall(C.GetAddOnEnableState, name, player)
        if ok and type(st) == "number" then return st end
      end
    end
    local ok, st = pcall(C.GetAddOnEnableState, name)
    if ok and type(st) == "number" then return st end
  end
  local fn = rawget(_G, "GetAddOnEnableState")
  if type(fn) == "function" then
    local un = rawget(_G, "UnitName")
    if type(un) == "function" then
      local okn, player = pcall(un, "player")
      if okn and player then
        local ok, st = pcall(fn, player, name)
        if ok and type(st) == "number" then return st end
      end
    end
    local ok, st = pcall(fn, name)
    if ok and type(st) == "number" then return st end
  end
  return nil
end

function ns.AddOnIsDisabled(name)
  return ns.AddOnEnableState(name) == 0
end

-- loaded, reason, pcallOk, pcallErr. reason is LoadAddOn's second return
-- ("DISABLED", "MISSING", ...). Never calls LoadAddOn; the caller already
-- refused combat.
function ns.CallLoadAddOn(name)
  local load
  local C = rawget(_G, "C_AddOns")
  if type(C) == "table" and type(C.LoadAddOn) == "function" then
    load = C.LoadAddOn
  else
    load = rawget(_G, "LoadAddOn")
  end
  if type(load) ~= "function" then
    return false, nil, false, "no LoadAddOn"
  end
  local pok, loaded, reason = pcall(load, name)
  if not pok then
    return false, nil, false, loaded
  end
  return loaded and true or false, reason, true, nil
end

function ns.DataAddonFailReason(addonName, loaded, reason)
  -- LoadAddOn's own reason wins. The enable state is only a fallback: WoW
  -- also returns 0 for an addon that is not installed.
  if reason == "DISABLED" then
    return "DISABLED"
  end
  if reason == "MISSING" then
    return "MISSING"
  end
  if (reason == nil or reason == "") and ns.AddOnIsDisabled(addonName) then
    return "DISABLED"
  end
  if type(reason) == "string" and reason ~= "" then
    return reason
  end
  if not loaded then
    return "FAILED"
  end
  return reason
end

-- Plain-English load failure. Only MISSING says the folder is missing.
local function nounIsPlural(noun)
  return noun == "Crafting mats"
end

local function addonDeps(addonName)
  local C = rawget(_G, "C_AddOns")
  if type(C) == "table" and type(C.GetAddOnDependencies) == "function" then
    local ok, a, b, c, d = pcall(C.GetAddOnDependencies, addonName)
    if ok then return { a, b, c, d } end
  end
  local fn = rawget(_G, "GetAddOnDependencies")
  if type(fn) == "function" then
    local ok, a, b, c, d = pcall(fn, addonName)
    if ok then return { a, b, c, d } end
  end
  return nil
end

local function addonLoadReason(dep)
  local function fromCall(fn)
    local ok, a, b, c, d, e, f, g = pcall(fn, dep)
    if not ok then return nil, nil end
    local reason
    for _, v in ipairs({ b, c, d, e, f, g }) do
      if v == "MISSING" or v == "DISABLED" or v == "INTERFACE_VERSION" or v == "CORRUPT" then
        reason = v
      end
    end
    return a, reason
  end
  local C = rawget(_G, "C_AddOns")
  if type(C) == "table" and type(C.GetAddOnInfo) == "function" then
    return fromCall(C.GetAddOnInfo)
  end
  local fn = rawget(_G, "GetAddOnInfo")
  if type(fn) == "function" then
    return fromCall(fn)
  end
  return nil, nil
end

function ns.AddOnMissingDependency(addonName)
  local deps = addonDeps(addonName)
  if not deps then return nil end
  for i = 1, #deps do
    local dep = deps[i]
    if type(dep) == "string" and dep ~= "" then
      local name, reason = addonLoadReason(dep)
      if reason == "MISSING" or name == nil then return dep end
    end
  end
  return nil
end

function ns.AddOnDisabledDependency(addonName)
  local deps
  local C = rawget(_G, "C_AddOns")
  if type(C) == "table" and type(C.GetAddOnDependencies) == "function" then
    local ok, a, b, c, d = pcall(C.GetAddOnDependencies, addonName)
    if ok then deps = { a, b, c, d } end
  end
  if not deps then
    local fn = rawget(_G, "GetAddOnDependencies")
    if type(fn) == "function" then
      local ok, a, b, c, d = pcall(fn, addonName)
      if ok then deps = { a, b, c, d } end
    end
  end
  if not deps then return nil end
  for i = 1, #deps do
    local dep = deps[i]
    if type(dep) == "string" and dep ~= "" and ns.AddOnIsDisabled(dep) then
      return dep
    end
  end
  return nil
end

function ns.DataAddonFailMessage(addonName, loaded, reason, missingMsg, noun)
  local why = ns.DataAddonFailReason(addonName, loaded, reason)
  noun = noun or "Data"
  local plural = nounIsPlural(noun)
  if why == "DISABLED" then
    return ns.AddOnDisabledMessage(addonName)
  end
  if why == "MISSING" then
    return missingMsg
  end
  if why == "CORRUPT" then
    return noun .. (plural and " are" or " is") .. " damaged. Reinstall the " .. tostring(addonName) .. " folder."
  end
  if why == "INTERFACE_VERSION" then
    return noun .. (plural and " are" or " is") .. " for a different game version."
  end
  if why == "DEP_DISABLED" then
    local dep = ns.AddOnDisabledDependency(addonName)
    local who = dep and (dep .. ", which is") or "another addon that is"
    return noun .. (plural and " need " or " needs ") .. who
      .. " turned off for this character. Enable it in the AddOns list"
      .. " at character select, then log out and back in."
  end
  if why == "DEP_MISSING" then
    local dep = ns.AddOnMissingDependency(addonName)
    if dep then
      return noun .. (plural and " need " or " needs ") .. dep .. ", which is missing."
    end
    return noun .. (plural and " need " or " needs ") .. "a required addon that is missing."
  end
  if why == "DEP_INTERFACE_VERSION" then
    return noun .. (plural and " need " or " needs ") .. "another addon that is for a different game version."
  end
  if why == "BANNED" then
    return noun .. (plural and " are" or " is") .. " banned on this client."
  end
  if why == "FAILED" or why == nil then
    return noun .. " could not be loaded."
  end
  return noun .. " could not be loaded (" .. tostring(why) .. ")."
end

-- ---------------------------------------------------------------- menus (0.3.50, Tim t6902u / dropdown.mov)
-- In 0.3.49 the Best in Slot Spec dropdown used SetFrameStrata("DIALOG") and
-- SetFrameLevel(owner + 20), the same strata as the window and the gear list.
-- In game the list (Head/Neck/Shoulder rows) still drew on top: the options
-- (Holy / Protection / Retribution) were barely visible, though clicks worked.
-- Same-strata + a raised level is not enough on Forever 1.60.1. Every dropdown
-- and popup menu must use FULLSCREEN_DIALOG or TOOLTIP (strictly above the
-- DIALOG window), a high frame level, and Raise() on open. Click-outside close
-- (GLOBAL_MOUSE_DOWN while shown) and Escape (UISpecialFrames) stay as they are
-- (lesson 5). ns.RaiseMenu is the one helper; call it after a menu is shown.
ns.MENU_STRATA = "FULLSCREEN_DIALOG"
ns.MENU_STRATA_RANK = {
  BACKGROUND = 1, LOW = 2, MEDIUM = 3, HIGH = 4, DIALOG = 5,
  FULLSCREEN = 6, FULLSCREEN_DIALOG = 7, TOOLTIP = 8,
}
function ns.MenuStrataRank(s)
  return ns.MENU_STRATA_RANK[s or ""] or 0
end
-- Escape (0.20.12): Forever CloseSpecialWindows walks UISpecialFrames with pairs()
-- and hides EVERY shown listed frame in one press. While Enchant or a Quests popup
-- is shown, swap the Notes window slot's VALUE to a placeholder name that is never
-- a frame, then restore it when the last holder releases. The swap never adds or
-- removes a key. If the popup's slot sits before the Notes slot, restore waits one
-- frame, and that deferred restore returns early if another popup still holds Notes.
ns.NOTES_FRAME_NAME = "ForeverPriceNotesFrame"
ns.NOTES_ESCAPE_HOLD = "ForeverPriceNotesFrame_EscapeHeldForQuestPopup"
ns.NOTES_ESCAPE_HOLD_ENCHANT = "ForeverPriceNotesFrame_EscapeHeldForEnchantPanel"
local notesEscapeHeldBy = {}
local NOTES_PLACEHOLDERS = {
  [ns.NOTES_ESCAPE_HOLD] = true,
  [ns.NOTES_ESCAPE_HOLD_ENCHANT] = true,
}

local function specialIndex(name)
  if type(UISpecialFrames) ~= "table" then return nil end
  for i = 1, #UISpecialFrames do
    if UISpecialFrames[i] == name then return i end
  end
  return nil
end

local function notesSlotIndex()
  if type(UISpecialFrames) ~= "table" then return nil end
  for i = 1, #UISpecialFrames do
    local v = UISpecialFrames[i]
    if v == ns.NOTES_FRAME_NAME or NOTES_PLACEHOLDERS[v] then return i end
  end
  return nil
end

function ns.SpecialFrames_Append(name)
  if type(UISpecialFrames) ~= "table" or type(name) ~= "string" then return end
  if specialIndex(name) then return end
  UISpecialFrames[#UISpecialFrames + 1] = name
end

function ns.SpecialFrames_HoldNotes(owner)
  owner = owner or ns.NOTES_ESCAPE_HOLD
  if notesEscapeHeldBy[owner] then return end
  notesEscapeHeldBy[owner] = true
  local i = specialIndex(ns.NOTES_FRAME_NAME)
  if not i then return end
  if owner == ns.NOTES_ESCAPE_HOLD_ENCHANT or owner == "ForeverPriceNotesEnchantPanel" then
    UISpecialFrames[i] = ns.NOTES_ESCAPE_HOLD_ENCHANT
  else
    UISpecialFrames[i] = ns.NOTES_ESCAPE_HOLD
  end
end

local function restoreNotesSlot()
  if next(notesEscapeHeldBy) ~= nil then return end
  local i = notesSlotIndex()
  if not i then return end
  if NOTES_PLACEHOLDERS[UISpecialFrames[i]] then
    UISpecialFrames[i] = ns.NOTES_FRAME_NAME
  end
end

function ns.SpecialFrames_ReleaseNotes(owner)
  owner = owner or ns.NOTES_ESCAPE_HOLD
  if not notesEscapeHeldBy[owner] then return end
  notesEscapeHeldBy[owner] = nil
  if next(notesEscapeHeldBy) ~= nil then return end
  local ih = notesSlotIndex()
  local ip = specialIndex(owner)
  if ih and ip and ip < ih and C_Timer and C_Timer.After then
    C_Timer.After(0, restoreNotesSlot)
  else
    restoreNotesSlot()
  end
end

function ns.RaiseMenu(frame)
  if not frame then return end
  local cur = nil
  if frame.GetFrameStrata then
    local ok, val = pcall(frame.GetFrameStrata, frame)
    if ok then cur = val end
  end
  if ns.MenuStrataRank(cur) < ns.MenuStrataRank("FULLSCREEN_DIALOG") then
    if frame.SetFrameStrata then pcall(frame.SetFrameStrata, frame, "FULLSCREEN_DIALOG") end
  end
  local lvl = 200
  if frame.GetParent then
    local okP, parent = pcall(frame.GetParent, frame)
    if okP and parent and parent.GetFrameLevel then
      local okL, pl = pcall(parent.GetFrameLevel, parent)
      if okL then
        pl = tonumber(pl) or 0
        if pl + 50 > lvl then lvl = pl + 50 end
      end
    end
  end
  if frame.SetFrameLevel then pcall(frame.SetFrameLevel, frame, lvl) end
  if frame.Raise then pcall(frame.Raise, frame) end
end

-- ---------------------------------------------------------------- views that cover the notes column (0.3.47)
-- One fact, one place (Tim t6841u, 1 Dec 2026: the Professions tab showed the Notes text). Every view that
-- takes over the window body is listed HERE and nowhere else. Each name N has ns.N_IsShown(). While any of
-- them is shown the whole notes column (note scroll + edit box, mat-track row and overlay, tracked-quest
-- block, cost column, calculator, footer, linked block, share button) is hidden, not just covered:
-- 0.3.39 (Profs) and 0.3.44 (Settings) added views but not to the copies of this list, so the note text
-- showed through the Profs panel (background alpha 0.4). The kit check view_exclusive fails on any
-- other copy of this list in the code.
ns.NOTES_COVERING_VIEWS = { "Quests", "Sessions", "Mining", "AH", "Prof", "Settings", "GearPlan", "Tier", "PvP", "Errors" }
function ns.Views_NotesCovered()
  local names = ns.NOTES_COVERING_VIEWS
  for i = 1, #names do
    local fn = ns[names[i] .. "_IsShown"]
    if type(fn) == "function" and fn() then return true, names[i] end
  end
  return false, nil
end

-- 0.3.48 (Claude review 0.3.47 finding 4): showing one view and hiding the others is done HERE and
-- nowhere else. 0.3.47 had the "hide the others" list copied in about 8 places, each with a different
-- subset, which is how Profs and Settings got missed. keep = a name in NOTES_COVERING_VIEWS, or nil for
-- the notes. Every other view's N_SetShown(false) is called (a no-op when it is already hidden).
-- The kit check view_exclusive fails on a list of X_SetShown(false) calls anywhere else.
function ns.Views_HideOthers(keep)
  local names = ns.NOTES_COVERING_VIEWS
  for i = 1, #names do
    if names[i] ~= keep then
      local set = ns[names[i] .. "_SetShown"]
      if type(set) == "function" then set(false) end
    end
  end
end

function ns.Views_ShowOnly(name)
  ns.Views_HideOthers(name)
  if name then
    local set = ns[name .. "_SetShown"]
    if type(set) == "function" then set(true) end
  end
  -- 0.20.14: record the destination view after the switch, so Quests -> Settings
  -- saves "Settings" rather than the notes fallback while Quests is already hidden.
  if ns.KeepPlace_Save then ns.KeepPlace_Save() end
end

-- ---------------------------------------------------------------- raid release (0.3.42)
-- Tim 30 Nov 2026 19:38 EST: label raids that are not out yet in WoW Forever ("not released"),
-- keeping their drop data. Key = Forever instance map id. Sources (Forever only):
--   Blizzard "World of Warcraft: Forever Raid Overview" (news.blizzard.com/en-us/article/24303009,
--   20 Oct 2026): the first raids, The Barrow Deeps, Hyjal Summit and Onyxia's Lair, unlock on
--   9 Dec 2026; no other raid has a date. Wowhead Forever news 383543 (22 Oct 2026): Molten Core
--   comes back later, revamped, with no date. So on 30 Nov 2026 no Forever raid is open.
-- opens = YYYYMMDD only where Blizzard gave a date (no start hour was published).
-- 0.3.43 (Claude review 2.3): the label follows US time, not the UTC date. Until 9 Dec 2026
-- 00:00 EST (05:00 UTC) it says "not released"; from then until 10 Dec 2026 00:00 PST
-- (08:00 UTC) it says "opens today"; after that the label goes away. Unreadable clock = labeled.
-- 0.3.43 (Claude review 2.4): The Barrow Deeps and Hyjal Summit (same 9 Dec 2026 unlock) have
-- no Forever client map ID yet (Map table, build 1.60.1.71139), so they use string keys.
ns.RAID_NOT_RELEASED = {
  [249] = { name = "Onyxia's Lair", opens = 20261209, when = "9 Dec 2026" },
  ["barrow_deeps"] = { name = "The Barrow Deeps", opens = 20261209, when = "9 Dec 2026" },
  ["hyjal_summit"] = { name = "Hyjal Summit", opens = 20261209, when = "9 Dec 2026" },
  [309] = { name = "Zul'Gurub" },
  [409] = { name = "Molten Core" },
  [469] = { name = "Blackwing Lair" },
  [509] = { name = "Ruins of Ahn'Qiraj" },
  [531] = { name = "Ahn'Qiraj Temple" },
  [533] = { name = "Naxxramas" },
  [2789] = { name = "The Tainted Scar" },
  [2791] = { name = "Storm Cliffs" },
  [2804] = { name = "The Crystal Vale" },
  [2832] = { name = "Nightmare Grove" },
  [2856] = { name = "Scarlet Enclave" },
}
ns.RAID_NOT_RELEASED_SHORT = "not released"
ns.RAID_OPENS_TODAY_SHORT = "opens today"
ns.RAID_US_DAY_START = 5 * 3600     -- 00:00 EST = 05:00 UTC on the opening day
ns.RAID_US_DAY_END = 32 * 3600      -- 00:00 PST the next day = 08:00 UTC

-- Epoch seconds (UTC) of YYYYMMDD at 00:00 UTC, pure arithmetic (no time zone involved).
function ns.RaidDayEpoch(ymd)
  ymd = tonumber(ymd)
  if not ymd then return nil end
  local y, m, d = math.floor(ymd / 10000), math.floor(ymd / 100) % 100, ymd % 100
  if m <= 2 then y = y - 1 end
  local era = math.floor(y / 400)
  local yoe = y - era * 400
  local mp = (m + 9) % 12
  local doy = math.floor((153 * mp + 2) / 5) + d - 1
  local doe = yoe * 365 + math.floor(yoe / 4) - math.floor(yoe / 100) + doy
  return (era * 146097 + doe - 719468) * 86400
end

-- UTC calendar date for a Unix epoch. Inverse of RaidDayEpoch's day count
-- (Howard Hinnant civil_from_days). Nil when the epoch is not a number.
function ns.EpochToUTCDate(epoch)
  epoch = tonumber(epoch)
  if not epoch or epoch < 0 then return nil end
  local z = math.floor(epoch / 86400) + 719468
  local era
  if z >= 0 then
    era = math.floor(z / 146097)
  else
    era = math.floor((z - 146096) / 146097)
  end
  local doe = z - era * 146097
  local yoe = math.floor((doe - math.floor(doe / 1460) + math.floor(doe / 36524) - math.floor(doe / 146096)) / 365)
  local y = yoe + era * 400
  local doy = doe - (365 * yoe + math.floor(yoe / 4) - math.floor(yoe / 100))
  local mp = math.floor((5 * doy + 2) / 153)
  local d = doy - math.floor((153 * mp + 2) / 5) + 1
  local m = mp + 3
  if mp >= 10 then m = mp - 9 end
  if m <= 2 then y = y + 1 end
  if m < 1 or m > 12 or d < 1 or d > 31 then return nil end
  return { year = y, month = m, monthDay = d }
end

-- now as epoch seconds; 0 when the clock is not readable (then dated raids stay labeled).
function ns.RaidNow()
  local t = _G.time
  local ok, v = false, nil
  if type(t) == "function" then ok, v = pcall(t) end
  v = ok and tonumber(v) or 0
  if v < 1000000000 then return 0 end
  return v
end

-- nil when the raid is out (or not a known raid); else the entry, with .long = tooltip text.
-- now = epoch seconds (default: the game clock).
function ns.RaidNotReleased(inst, now)
  if inst == nil then return nil end
  local e = ns.RAID_NOT_RELEASED[tonumber(inst) or inst]
  if not e then return nil end
  now = tonumber(now) or ns.RaidNow()
  if e.opens and now > 0 then
    local day = ns.RaidDayEpoch(e.opens)
    if now >= day + ns.RAID_US_DAY_END then return nil end
    if now >= day + ns.RAID_US_DAY_START then
      return { short = ns.RAID_OPENS_TODAY_SHORT, today = true, when = e.when,
        long = "Opens today in WoW Forever (" .. e.when .. ", Blizzard); no start time announced." }
    end
  end
  local long = e.when and ("Not released yet in WoW Forever: opens " .. e.when .. " (Blizzard).")
    or "Not released yet in WoW Forever: no date announced."
  return { short = ns.RAID_NOT_RELEASED_SHORT, long = long, when = e.when }
end
ns.DEFAULT_HOUSE = 111
ns.DEFAULT_TAB_NAME = "Notes"
ns.MAX_TAB_NAME = 32
ns.MAX_PIN_LABEL = 40
ns.MAX_QTY = 999999

local function trim(s)
  if type(s) ~= "string" then return "" end
  return (s:match("^%s*(.-)%s*$")) or ""
end

function ns.trim(s)
  return trim(s)
end

-- 0.8.0: the price list on the right of a note (item prices + the Total footer) is on unless this tab turned it off.
function ns.tabPricesOn(tab)
  return not (type(tab) == "table" and tab.pricesOff == true)
end
function ns.tabSetPrices(tab, on)
  if type(tab) ~= "table" then return false end
  if on then tab.pricesOff = nil else tab.pricesOff = true end
  return true
end

function ns.sanitizeTabName(name)
  name = trim(name)
  if name == "" then return nil, "Please enter a tab name." end
  -- Reject control characters and pipe escapes so names stay readable.
  if name:find("%c") or name:find("|", 1, true) then
    return nil, "That tab name is not allowed."
  end
  if #name > ns.MAX_TAB_NAME then
    name = trim(name:sub(1, ns.MAX_TAB_NAME))
    if name == "" then return nil, "Please enter a tab name." end
  end
  return name
end

function ns.formatMoney(copper)
  copper = math.floor(tonumber(copper) or 0)
  if copper < 0 then copper = 0 end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  return string.format("%dg %ds %dc", g, s, c)
end

function ns.itemIdFromLink(link)
  if type(link) ~= "string" then return nil end
  local n = link:match("item:(%d+)")
  if not n then return nil end
  return tonumber(n)
end

function ns.itemNameFromLink(link)
  if type(link) ~= "string" then return nil end
  local name = link:match("|h%[(.-)%]|h")
  if type(name) == "string" and name ~= "" then return name end
  return nil
end

-- Find every item link, including classic |cAARRGGBB and Forever |cnIQx: prefixes.
function ns.findItemLinks(s)
  local links = {}
  if type(s) ~= "string" then return links end
  local pos = 1
  local len = #s
  while pos <= len do
    local hs, he = s:find("|Hitem:[^|]+|h%[[^%]]+%]|h", pos)
    if not hs then break end
    local finish = he
    if s:sub(he + 1, he + 2) == "|r" then
      finish = he + 2
    end
    local before = s:sub(1, hs - 1)
    local cstart = before:find("|cn[%w]+:?$")
    if not cstart then
      cstart = before:find("|[cC]%x%x%x%x%x%x%x%x$")
    end
    local startAt = cstart or hs
    links[#links + 1] = {
      link = s:sub(startAt, finish),
      start = startAt,
      stop = finish,
    }
    pos = finish + 1
  end
  return links
end

local function qtyFromPrefix(prefix)
  if type(prefix) ~= "string" then return 1 end
  -- "20x", "20X", "20 x", "20 " immediately before the link (or its color code).
  local q = prefix:match("(%d+)%s*[xX]%s*$")
  if not q then
    q = prefix:match("(%d+)%s*$")
  end
  local n = tonumber(q)
  if not n or n < 1 then return 1 end
  if n > ns.MAX_QTY then n = ns.MAX_QTY end
  return n
end

function ns.parseNote(text)
  local entries = {}
  if type(text) ~= "string" or text == "" then return entries end
  text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  local lineNo = 1
  local offset = 1
  local len = #text
  while offset <= len + 1 do
    local nl = text:find("\n", offset, true)
    local lineEnd = nl and (nl - 1) or len
    local line = text:sub(offset, lineEnd)
    local links = ns.findItemLinks(line)
    for i = 1, #links do
      local info = links[i]
      local prefix
      if i > 1 then
        prefix = line:sub(links[i - 1].stop + 1, info.start - 1)
      else
        prefix = line:sub(1, info.start - 1)
      end
      local itemId = ns.itemIdFromLink(info.link)
      if itemId then
        entries[#entries + 1] = {
          qty = qtyFromPrefix(prefix),
          itemId = itemId,
          link = info.link,
          name = (ns.calcItemName and ns.calcItemName(itemId, ns.itemNameFromLink(info.link))) or ns.itemNameFromLink(info.link),
          line = lineNo,
        }
      end
    end
    if not nl then break end
    lineNo = lineNo + 1
    offset = nl + 1
  end
  return entries
end

-- getPrice(itemId) must return a copper number or nil. Never guess a price.
function ns.priceEntries(entries, getPrice)
  local lines = {}
  local total = 0
  local priced = 0
  local missing = 0
  entries = entries or {}
  for i = 1, #entries do
    local e = entries[i]
    local unit
    if type(getPrice) == "function" and e.itemId then
      local ok, value = pcall(getPrice, e.itemId)
      if ok and type(value) == "number" and value >= 0 then
        unit = value
      end
    end
    local row = {
      qty = e.qty,
      itemId = e.itemId,
      link = e.link,
      name = e.name,
      line = e.line,
      unit = nil,
      total = nil,
      hasPrice = false,
      label = "no price",
    }
    if unit then
      local lineTotal = e.qty * unit
      row.unit = unit
      row.total = lineTotal
      row.hasPrice = true
      row.label = string.format("%dx %s = %s", e.qty, ns.formatMoney(unit), ns.formatMoney(lineTotal))
      total = total + lineTotal
      priced = priced + 1
    else
      missing = missing + 1
    end
    lines[#lines + 1] = row
  end
  return {
    lines = lines,
    total = total,
    priced = priced,
    missing = missing,
    footer = string.format("Total: %s (%d %s, %d without price)",
      ns.formatMoney(total), priced, priced == 1 and "item" or "items", missing),
  }
end

function ns.summarizeNote(text, getPrice)
  return ns.priceEntries(ns.parseNote(text), getPrice)
end

-- ---- tabs / SavedVariables (account-wide) ----

local function nextTabId(db)
  local n = tonumber(db.nextId) or 1
  if n < 1 then n = 1 end
  db.nextId = n + 1
  return tostring(n)
end

function ns.defaultDB()
  return {
    version = 2,
    minimapAngle = 250,
    minimapHide = false,
    lastTab = "1",
    nextId = 2,
    window = nil,
    tabs = {
      { id = "1", name = ns.DEFAULT_TAB_NAME, text = "" },
    },
    pins = {},
    nextPinId = 1,
    showMap = false,
    lastMap = nil,
    worldMapPins = true,
    calcBreakBars = false,
    calcKeySize = "Small",
    matTrackIncludeBank = false,
    matTrackAhPrices = true,
    itemKeeps = {},
  }
end

function ns.normalizeDB(db)
  if type(db) ~= "table" then
    db = {}
  end
  local defaults = ns.defaultDB()
  if db.version == nil then db.version = 1 end
  local a = tonumber(db.minimapAngle)
  db.minimapAngle = a or defaults.minimapAngle
  if db.minimapHide ~= true then db.minimapHide = false end
  if type(db.window) ~= "table" then db.window = nil end

  local tabs = {}
  if type(db.tabs) == "table" then
    for i = 1, #db.tabs do
      local t = db.tabs[i]
      if type(t) == "table" then
        local id = t.id and tostring(t.id) or nil
        local name = ns.sanitizeTabName(t.name or "")
        if not name then name = ns.DEFAULT_TAB_NAME end
        local text = t.text
        if type(text) ~= "string" then text = "" end
        if id and id ~= "" then
          -- 0.3.10: keep linked quest IDs additively. Never rewrite tab.text here.
        local rec = { id = id, name = name, text = text }
        local linked = ns.normalizeLinkedQuests and ns.normalizeLinkedQuests(t.linkedQuests)
        if linked then rec.linkedQuests = linked end
        -- 0.3.19: per-tab mat tracking. Must be copied or normalizeDB drops it.
        if t.trackMats == true then rec.trackMats = true end
        -- 0.20.1: optional selected-line filter while Track mats is on.
        if t.trackMats == true and type(t.matTrackSelection) == "table" then
          local sl = tonumber(t.matTrackSelection.startLine)
          local el = tonumber(t.matTrackSelection.endLine)
          if sl and el and sl >= 1 and el >= sl then
            rec.matTrackSelection = { startLine = math.floor(sl), endLine = math.floor(el) }
          end
        end
        -- 0.8.0: per-tab price list switch. Only "off" is stored; a missing key is on, so older saves look the same.
        if t.pricesOff == true then rec.pricesOff = true end
        tabs[#tabs + 1] = rec
        end
      end
    end
  end
  if #tabs == 0 then
    tabs = { { id = "1", name = ns.DEFAULT_TAB_NAME, text = "" } }
  end
  db.tabs = tabs

  local maxId = 0
  for i = 1, #tabs do
    local n = tonumber(tabs[i].id)
    if n and n > maxId then maxId = n end
  end
  local nextId = tonumber(db.nextId)
  if not nextId or nextId <= maxId then
    nextId = maxId + 1
  end
  db.nextId = nextId

  local last = db.lastTab and tostring(db.lastTab) or nil
  local found = false
  if last then
    for i = 1, #tabs do
      if tabs[i].id == last then
        found = true
        break
      end
    end
  end
  if not found then
    db.lastTab = tabs[1].id
  else
    db.lastTab = last
  end

  -- 0.2.0: account-wide map pins and last map. 0.1.0 saves have no pins
  -- and version 1; keep every tab and its text.
  if db.showMap ~= true then db.showMap = false end
  if db.calcBreakBars ~= true then db.calcBreakBars = false end
  -- 0.3.19: account-wide; bags only unless the player turns this on.
  if db.matTrackIncludeBank ~= true then db.matTrackIncludeBank = false end
  -- 0.3.25: AH prices in Calc mats blocks. Default on; the player can
  -- turn them off if they clutter the note. A missing key (older save)
  -- becomes on.
  if db.matTrackAhPrices ~= true and db.matTrackAhPrices ~= false then
    db.matTrackAhPrices = true
  end
  -- 0.3.14: keypad size. Missing or unknown values default to Small.
  if db.calcKeySize ~= "Normal" then db.calcKeySize = "Small" end
  if ns.normalizeCalcRecipes then
    ns.normalizeCalcRecipes(db)
  elseif type(db.calcRecipes) ~= "table" then
    db.calcRecipes = {}
  end
  if db.worldMapPins ~= false then db.worldMapPins = true end
  local lastMap = tonumber(db.lastMap)
  db.lastMap = lastMap
  db.pins, db.nextPinId = ns.normalizePins(db)
  -- 0.3.10: list/detail splitter share. Additive; leave nil so the UI uses its default.
  local share = tonumber(db.questListShare)
  if share then
    local lo = ns.LIST_SHARE_MIN or 0.28
    local hi = ns.LIST_SHARE_MAX or 0.62
    if share < lo then share = lo end
    if share > hi then share = hi end
    db.questListShare = share
  else
    db.questListShare = nil
  end
  -- 0.6.0: Gear Plan saved plans per character (GearPlanLogic.lua GP.Normalize).
  if ns.GP and ns.GP.Normalize then ns.GP.Normalize(db) end
  -- 0.15.0: PvP tab toggles. Missing keys pick up defaults. A saved false stays false.
  if ns.PvP and ns.PvP.Normalize then ns.PvP.Normalize(db) end
  -- 0.5.0: map / notes divider share (map width / window width). nil = default split.
  local ms = tonumber(db.mapSplit)
  if ms and ms == ms and ms >= 0.05 and ms <= 0.95 then
    db.mapSplit = ms
  else
    db.mapSplit = nil
  end
  -- 0.20.14: keepPlace missing means the default (on). Invalid place data is cleaned here.
  if ns.KeepPlace_Normalize then ns.KeepPlace_Normalize(db) end

  -- 0.3.28: account-wide keep marks keyed by item ID. Additive; a save from
  -- 0.3.27 or older has none and gets an empty table.
  if ns.normalizeKeeps then
    ns.normalizeKeeps(db)
  elseif type(db.itemKeeps) ~= "table" then
    db.itemKeeps = {}
  end

  -- 0.3.39: account-wide profession confirm/hide marks. Additive.
  if ns.Prof_EnsureDB then
    ns.Prof_EnsureDB(db)
  elseif type(db.profMarks) ~= "table" then
    db.profMarks = {}
  end

  local ver = tonumber(db.version) or 1
  if ver < 2 then db.version = 2 else db.version = ver end
  return db
end

function ns.tabCount(db)
  if type(db) ~= "table" or type(db.tabs) ~= "table" then return 0 end
  return #db.tabs
end

-- 0.8.0: normalizeDB rebuilds db.tabs with fresh records, and currentTab (and any tab() helper that
-- calls it) runs normalizeDB on every call, so the table it returns is new each time. A write to a
-- record fetched earlier is lost. Read the state first, then fetch the record last, then write
-- (this is how the first Prices: On/Off click lost the flag).
function ns.getTab(db, id)
  if type(db) ~= "table" or type(db.tabs) ~= "table" then return nil end
  id = tostring(id or "")
  for i = 1, #db.tabs do
    if db.tabs[i].id == id then return db.tabs[i], i end
  end
  return nil
end

function ns.currentTab(db)
  db = ns.normalizeDB(db)
  return ns.getTab(db, db.lastTab)
end

function ns.setCurrentTab(db, id)
  local tab = ns.getTab(db, id)
  if not tab then return nil, "That tab was not found." end
  db.lastTab = tab.id
  return tab
end

function ns.addTab(db, name)
  db = ns.normalizeDB(db)
  local clean, err = ns.sanitizeTabName(name)
  if not clean then return nil, err end
  local tab = { id = nextTabId(db), name = clean, text = "" }
  db.tabs[#db.tabs + 1] = tab
  db.lastTab = tab.id
  return tab
end

function ns.renameTab(db, id, name)
  local tab = ns.getTab(db, id)
  if not tab then return nil, "That tab was not found." end
  local clean, err = ns.sanitizeTabName(name)
  if not clean then return nil, err end
  tab.name = clean
  return tab
end

function ns.deleteTab(db, id)
  local tab, index = ns.getTab(db, id)
  if not tab then return nil, "That tab was not found." end
  if ns.tabCount(db) <= 1 then
    return nil, "You can't delete the last tab."
  end
  table.remove(db.tabs, index)
  if type(db.pins) == "table" then
    local kept = {}
    for i = 1, #db.pins do
      if db.pins[i].tabId ~= tab.id then
        kept[#kept + 1] = db.pins[i]
      end
    end
    db.pins = kept
  end
  if db.lastTab == tab.id then
    local fallback = index
    if fallback > #db.tabs then fallback = #db.tabs end
    db.lastTab = db.tabs[fallback].id
  end
  return true
end

function ns.setTabText(db, id, text)
  local tab = ns.getTab(db, id)
  if not tab then return nil, "That tab was not found." end
  if type(text) ~= "string" then text = "" end
  tab.text = text
  return tab
end

-- Link-insert policy used by the ChatEdit_InsertLink / HandleModifiedItemClick wrappers.
-- Returns true only when our notes edit box has focus.
function ns.shouldInsertLink(hasFocus, link)
  if not hasFocus then return false end
  if type(link) ~= "string" or link == "" then return false end
  return true
end

-- Where a shift-clicked link should go: the focused calculator box wins
-- (lesson 34), otherwise the focused note. Neither focused: nowhere.
function ns.calcInsertTarget(noteFocus, calcFocus)
  if calcFocus then return "calc" end
  if noteFocus then return "note" end
  return nil
end

-- One user action (a shift-click in the quest log, a bag item, or a
-- hyperlink) can reach several post-hooks at once: ChatEdit_InsertLink,
-- ChatFrameUtil.InsertLink, HandleModifiedItemClick, SetItemRef, and
-- QuestMapLogTitleButton_OnClick. Forever's quest log calls
-- ChatFrameUtil.TryInsertQuestLinkForQuestID, which calls InsertLink, and
-- a post-hook on the title button also fires. Those hooks must share one
-- gate so the note receives the link once.
--
-- `now` is GetTime() when the client provides it. Two hook calls in the
-- same click share that value. A later click has a later time. When now
-- is missing, only a same-link burst in one untimed stack is rejected.
function ns.sameQuestLink(a, b)
  if type(a) ~= "string" or type(b) ~= "string" then return false end
  if a == b then return true end
  local pa, pb = ns.parseQuestLink(a), ns.parseQuestLink(b)
  return pa and pb and pa.questID and pa.questID == pb.questID
end

function ns.linkInsertAllowed(state, link, now)
  if type(link) ~= "string" or link == "" then
    return false, state
  end
  now = tonumber(now)
  if type(state) == "table" and type(state.link) == "string" then
    local same = (state.link == link) or ns.sameQuestLink(state.link, link)
    if same then
      if now ~= nil and state.t ~= nil and now == state.t then
        return false, state
      end
      if now == nil and state.t == nil then
        return false, state
      end
    end
  end
  return true, { link = link, t = now }
end

function ns.insertAtCursor(text, cursor, link)
  if type(text) ~= "string" then text = "" end
  if type(link) ~= "string" then return text, cursor or 0 end
  cursor = tonumber(cursor) or #text
  if cursor < 0 then cursor = 0 end
  if cursor > #text then cursor = #text end
  local newText = text:sub(1, cursor) .. link .. text:sub(cursor + 1)
  return newText, cursor + #link
end


-- ---- 0.2.0 coordinates, location links, pins, quest links ----

-- Store coordinates as 0-1. Values greater than 1 are treated as 0-100 percents
-- (so 45.2 means 45.2%). A lone "1" is 1.0 (the east/south edge), not 1%.
function ns.normalizeCoord(v)
  v = tonumber(v)
  if not v then return nil end
  if v > 1 then
    v = v / 100
  end
  if v < 0 then v = 0 end
  if v > 1 then v = 1 end
  return v
end

function ns.normalizeXY(x, y)
  x, y = tonumber(x), tonumber(y)
  if not x or not y then return nil, nil end
  if x > 1 or y > 1 then
    x, y = x / 100, y / 100
  end
  if x < 0 then x = 0 elseif x > 1 then x = 1 end
  if y < 0 then y = 0 elseif y > 1 then y = 1 end
  return x, y
end

function ns.formatCoords(x, y)
  x, y = ns.normalizeXY(x, y)
  if not x then return nil end
  return string.format("%.1f, %.1f", x * 100, y * 100)
end

-- Typed waypoints use a 0-100 percent range (TomTom-style). Values outside
-- that range are rejected rather than clamped.
ns.WAYPOINT_COORDS_ERROR = "Enter coordinates between 0 and 100, like 45.2 60.1."
ns.WAYPOINT_ZONE_BOTH_ERROR = "Put the zone name before or after the coordinates, not both."
ns.WAYPOINT_ZONE_MISSING_ERROR = "That zone was not found."
ns.WAYPOINT_ZONE_AMBIGUOUS_ERROR = "That zone name matches more than one map."
ns.WAYPOINT_NO_ZONE_ERROR = "No zone is shown. Type a zone name, like Elwynn Forest 45.2 60.1."

local function isCoordToken(tok)
  if type(tok) ~= "string" then return nil end
  if tok:match("^%-?%d+%.%d+$") or tok:match("^%-?%d+$") or tok:match("^%-?%.%d+$") then
    return tonumber(tok)
  end
  return nil
end

function ns.parseWaypointText(text)
  text = trim(text)
  if text == "" then
    return nil, ns.WAYPOINT_COORDS_ERROR
  end
  -- Commas are separators, same as spaces: "45.2, 60.1" and "45,60".
  text = text:gsub(",", " ")
  text = text:gsub("%s+", " ")
  text = trim(text)
  local tokens = {}
  for tok in text:gmatch("%S+") do
    tokens[#tokens + 1] = tok
  end
  local found = {}
  for i = 1, #tokens - 1 do
    local a, b = isCoordToken(tokens[i]), isCoordToken(tokens[i + 1])
    if a and b then
      found[#found + 1] = { i = i, x = a, y = b }
    end
  end
  if #found ~= 1 then
    return nil, ns.WAYPOINT_COORDS_ERROR
  end
  local pair = found[1]
  -- A third number (for example "45 60 12") is not a valid waypoint.
  for i = 1, #tokens do
    if i ~= pair.i and i ~= pair.i + 1 and isCoordToken(tokens[i]) then
      return nil, ns.WAYPOINT_COORDS_ERROR
    end
  end
  if pair.x < 0 or pair.x > 100 or pair.y < 0 or pair.y > 100 then
    return nil, ns.WAYPOINT_COORDS_ERROR
  end
  local prefix = ""
  if pair.i > 1 then
    prefix = table.concat(tokens, " ", 1, pair.i - 1)
  end
  local suffix = ""
  if pair.i + 1 < #tokens then
    suffix = table.concat(tokens, " ", pair.i + 2, #tokens)
  end
  if prefix ~= "" and suffix ~= "" then
    return nil, ns.WAYPOINT_ZONE_BOTH_ERROR
  end
  local zoneName = prefix
  if zoneName == "" then zoneName = suffix end
  if zoneName == "" then zoneName = nil end
  return { x = pair.x / 100, y = pair.y / 100, zoneName = zoneName }
end

local function pickUniqueMap(list)
  if type(list) ~= "table" or #list == 0 then
    return nil, false
  end
  if #list == 1 then
    return list[1], false
  end
  local zones = {}
  for i = 1, #list do
    if list[i].typ == 3 then
      zones[#zones + 1] = list[i]
    end
  end
  if #zones == 1 then
    return zones[1], false
  end
  return nil, true
end

function ns.resolveZoneName(name, maps)
  name = trim(name)
  if name == "" then
    return nil, ns.WAYPOINT_ZONE_MISSING_ERROR
  end
  if type(maps) ~= "table" then maps = {} end
  local needle = name:lower()
  local exact, prefix, contains = {}, {}, {}
  for i = 1, #maps do
    local m = maps[i]
    if type(m) == "table" then
      local mapName = m.name
      local id = tonumber(m.id or m.mapID)
      if type(mapName) == "string" and mapName ~= "" and id then
        local rec = { id = id, name = mapName, typ = tonumber(m.typ or m.mapType) }
        local lower = mapName:lower()
        if lower == needle then
          exact[#exact + 1] = rec
        elseif lower:sub(1, #needle) == needle then
          prefix[#prefix + 1] = rec
        elseif lower:find(needle, 1, true) then
          contains[#contains + 1] = rec
        end
      end
    end
  end
  local rec, amb = pickUniqueMap(exact)
  if amb then return nil, ns.WAYPOINT_ZONE_AMBIGUOUS_ERROR end
  if rec then return rec.id, rec end
  rec, amb = pickUniqueMap(prefix)
  if amb then return nil, ns.WAYPOINT_ZONE_AMBIGUOUS_ERROR end
  if rec then return rec.id, rec end
  rec, amb = pickUniqueMap(contains)
  if amb then return nil, ns.WAYPOINT_ZONE_AMBIGUOUS_ERROR end
  if rec then return rec.id, rec end
  return nil, ns.WAYPOINT_ZONE_MISSING_ERROR
end

-- Map percent (0-1, origin top-left) to pixels inside a width x height canvas.
function ns.mapPercentToPixel(x, y, width, height)
  x, y = ns.normalizeXY(x, y)
  width, height = tonumber(width) or 0, tonumber(height) or 0
  if not x or width <= 0 or height <= 0 then return nil, nil end
  return x * width, y * height
end

function ns.pixelToMapPercent(px, py, width, height)
  px, py = tonumber(px), tonumber(py)
  width, height = tonumber(width) or 0, tonumber(height) or 0
  if not px or not py or width <= 0 or height <= 0 then return nil, nil end
  local x, y = px / width, py / height
  if x < 0 then x = 0 elseif x > 1 then x = 1 end
  if y < 0 then y = 0 elseif y > 1 then y = 1 end
  return x, y
end

function ns.formatLocationLink(mapID, x, y, zoneName)
  mapID = tonumber(mapID)
  x, y = ns.normalizeXY(x, y)
  if not mapID or mapID < 1 or not x then return nil end
  zoneName = trim(zoneName or "")
  if zoneName == "" then zoneName = "Map" end
  zoneName = zoneName:gsub("|", "")
  local coords = string.format("%.1f, %.1f", x * 100, y * 100)
  local label = "Map: " .. zoneName .. " " .. coords
  return string.format("|cff00ccff|Hfpnmap:%d:%.1f:%.1f|h[%s]|h|r", mapID, x * 100, y * 100, label), label
end

function ns.parseLocationLink(s)
  if type(s) ~= "string" then return nil end
  local mapID, xs, ys, label = s:match("|Hfpnmap:(%d+):([%d%.]+):([%d%.]+)|h%[(.-)%]|h")
  if not mapID then
    mapID, xs, ys = s:match("fpnmap:(%d+):([%d%.]+):([%d%.]+)")
  end
  mapID = tonumber(mapID)
  local x, y = ns.normalizeXY(xs, ys)
  if not mapID or not x then return nil end
  return { mapID = mapID, x = x, y = y, label = label }
end

function ns.isLocationLink(s)
  return ns.parseLocationLink(s) ~= nil
end

-- 0.20.1: GameTooltip:SetHyperlink("trade:...") opens the profession window
-- on hover. Only these types are safe to pass through on hover.
ns.TOOLTIP_SAFE_LINK_TYPES = {
  item = true,
  spell = true,
  enchant = true,
  quest = true,
  achievement = true,
  talent = true,
  glyph = true,
}

-- Raw "item:123" and full "|c...|Hitem:123|h[Name]|h|r" both yield "item".
function ns.hyperlinkType(link)
  if type(link) ~= "string" or link == "" then return nil end
  local t = link:match("|H([%a][%w]*):") or link:match("^([%a][%w]*):")
  if type(t) ~= "string" or t == "" then return nil end
  return string.lower(t)
end

function ns.hyperlinkTooltipSafe(link)
  local t = ns.hyperlinkType(link)
  return t ~= nil and ns.TOOLTIP_SAFE_LINK_TYPES[t] == true
end

function ns.hyperlinkIsTrade(link)
  return ns.hyperlinkType(link) == "trade"
end

-- Plain text for chat. Custom |Hfpnmap: links must never be sent as hyperlinks.
function ns.plainTextFromLocationLink(link)
  local parsed = ns.parseLocationLink(link)
  if not parsed then
    if type(link) ~= "string" then return "" end
    return link
  end
  if type(parsed.label) == "string" and parsed.label ~= "" then
    return "[" .. parsed.label .. "]"
  end
  return string.format("[Map: %s]", ns.formatCoords(parsed.x, parsed.y))
end

function ns.findLocationLinkSpan(text, mapID, x, y)
  if type(text) ~= "string" then return nil end
  mapID = tonumber(mapID)
  x, y = ns.normalizeXY(x, y)
  if not mapID or not x then return nil end
  local pos = 1
  while true do
    local hs, he = text:find("|Hfpnmap:[^|]+|h%[[^%]]+%]|h", pos)
    if not hs then return nil end
    local finish = he
    if text:sub(he + 1, he + 2) == "|r" then
      finish = he + 2
    end
    local before = text:sub(1, hs - 1)
    local cstart = before:find("|[cC][n%x][%w:]*$")
    local startAt = cstart or hs
    local parsed = ns.parseLocationLink(text:sub(startAt, finish))
    if parsed and parsed.mapID == mapID
        and math.abs(parsed.x - x) < 0.002 and math.abs(parsed.y - y) < 0.002 then
      return startAt, finish, parsed
    end
    pos = finish + 1
  end
end

function ns.isQuestLink(s)
  if type(s) ~= "string" then return false end
  if s:find("|Hquest:", 1, true) then return true end
  if s:find("^quest:%d+") then return true end
  return false
end

function ns.parseQuestLink(s)
  if type(s) ~= "string" then return nil end
  local id, level, title = s:match("|Hquest:(%d+):(%-?%d+)|h%[(.-)%]|h")
  if not id then
    id, level = s:match("quest:(%d+):(%-?%d+)")
  end
  id = tonumber(id)
  if not id then return nil end
  return { questID = id, level = tonumber(level) or 0, title = title }
end

-- Fallback when GetQuestLink is missing or returns nil.
function ns.buildQuestLink(questID, level, title)
  questID = tonumber(questID)
  if not questID or questID < 1 then return nil end
  title = trim(title or "")
  if title == "" then title = "Quest" end
  title = title:gsub("|", "")
  level = tonumber(level) or 0
  return string.format("|cffffff00|Hquest:%d:%d|h[%s]|h|r", questID, level, title)
end

-- ---- pins ----

function ns.sanitizePinLabel(name)
  name = trim(name or "")
  if name:find("%c") or name:find("|", 1, true) then
    return nil, "That label is not allowed."
  end
  if #name > ns.MAX_PIN_LABEL then
    name = trim(name:sub(1, ns.MAX_PIN_LABEL))
  end
  if name == "" then name = "Pin" end
  return name
end

local function nextPinId(db)
  local n = tonumber(db.nextPinId) or 1
  if n < 1 then n = 1 end
  db.nextPinId = n + 1
  return tostring(n)
end

function ns.normalizePins(db)
  local pins = {}
  local maxId = 0
  if type(db) == "table" and type(db.pins) == "table" then
    for i = 1, #db.pins do
      local p = db.pins[i]
      if type(p) == "table" then
        local id = p.id and tostring(p.id) or nil
        local tabId = p.tabId and tostring(p.tabId) or nil
        local mapID = tonumber(p.mapID)
        local x, y = ns.normalizeXY(p.x, p.y)
        local label = ns.sanitizePinLabel(p.label or "Pin")
        if not label then label = "Pin" end
        if id and tabId and mapID and x then
          pins[#pins + 1] = { id = id, tabId = tabId, mapID = mapID, x = x, y = y, label = label }
          local n = tonumber(id)
          if n and n > maxId then maxId = n end
        end
      end
    end
  end
  local nextId = tonumber(db and db.nextPinId)
  if not nextId or nextId <= maxId then
    nextId = maxId + 1
  end
  return pins, nextId
end

function ns.getPin(db, id)
  if type(db) ~= "table" or type(db.pins) ~= "table" then return nil end
  id = tostring(id or "")
  for i = 1, #db.pins do
    if db.pins[i].id == id then return db.pins[i], i end
  end
  return nil
end

function ns.addPin(db, tabId, mapID, x, y, label)
  db = ns.normalizeDB(db)
  tabId = tostring(tabId or "")
  mapID = tonumber(mapID)
  x, y = ns.normalizeXY(x, y)
  if tabId == "" or not mapID or not x then
    return nil, "That pin needs a tab, a zone, and a location."
  end
  local clean, err = ns.sanitizePinLabel(label)
  if not clean then return nil, err end
  local pin = { id = nextPinId(db), tabId = tabId, mapID = mapID, x = x, y = y, label = clean }
  db.pins[#db.pins + 1] = pin
  return pin
end

function ns.renamePin(db, id, label)
  local pin = ns.getPin(db, id)
  if not pin then return nil, "That pin was not found." end
  local clean, err = ns.sanitizePinLabel(label)
  if not clean then return nil, err end
  pin.label = clean
  return pin
end

function ns.deletePin(db, id)
  local pin, index = ns.getPin(db, id)
  if not pin then return nil, "That pin was not found." end
  table.remove(db.pins, index)
  return true
end

function ns.pinsForMap(db, mapID)
  local out = {}
  mapID = tonumber(mapID)
  if not mapID or type(db) ~= "table" or type(db.pins) ~= "table" then return out end
  for i = 1, #db.pins do
    if db.pins[i].mapID == mapID then
      out[#out + 1] = db.pins[i]
    end
  end
  return out
end

function ns.pinsForTab(db, tabId)
  local out = {}
  tabId = tostring(tabId or "")
  if tabId == "" or type(db) ~= "table" or type(db.pins) ~= "table" then return out end
  for i = 1, #db.pins do
    if db.pins[i].tabId == tabId then
      out[#out + 1] = db.pins[i]
    end
  end
  return out
end

function ns.placeWaypointPin(db, tabId, text, currentMapID, maps)
  local parsed, err = ns.parseWaypointText(text)
  if not parsed then return nil, err end
  local mapID
  if parsed.zoneName then
    local id, zerr = ns.resolveZoneName(parsed.zoneName, maps)
    if not id then return nil, zerr end
    mapID = id
  else
    mapID = tonumber(currentMapID)
    if not mapID or mapID < 1 then
      return nil, ns.WAYPOINT_NO_ZONE_ERROR
    end
  end
  local label = ns.formatCoords(parsed.x, parsed.y)
  local pin, perr = ns.addPin(db, tabId, mapID, parsed.x, parsed.y, label)
  if not pin then return nil, perr or "Could not add that pin." end
  return pin
end

-- Zone dropdown close rules (pure). Map.lua applies the result to the real menu.
-- Actions: toggle, escape, outside, inside, current_zone, pick_zone, close_map, close_window
function ns.zoneMenuClickAction(overMenu, overToggle)
  if overMenu then return "inside" end
  if overToggle then return "toggle" end
  return "outside"
end

function ns.zoneMenuHandle(shown, action)
  shown = shown and true or false
  if action == "toggle" then
    return (not shown), false
  end
  if action == "escape" then
    -- Close the list; consume Escape so the notes window stays open.
    return false, shown
  end
  if action == "inside" then
    return shown, false
  end
  if action == "outside" or action == "current_zone" or action == "pick_zone"
      or action == "close_map" or action == "close_window" then
    return false, false
  end
  return shown, false
end

-- Static scan for protected calls and Blizzard-function replacements that
-- taint the UI and can show "blocked from an action only available to the
-- Blizzard UI". Comments are ignored so a fix can mention the old calls.
ns.TAINT_RULES = {
  { id = "set_user_waypoint", pat = "C_Map%.SetUserWaypoint",
    why = "C_Map.SetUserWaypoint is a Blizzard-only map action" },
  { id = "can_set_user_waypoint", pat = "C_Map%.CanSetUserWaypointOnMap",
    why = "only used to precede a protected SetUserWaypoint call" },
  { id = "supertrack_waypoint", pat = "C_SuperTrack%.SetSuperTrackedUserWaypoint",
    why = "C_SuperTrack.SetSuperTrackedUserWaypoint is a Blizzard-only tracking action" },
  { id = "toggle_world_map", pat = "ToggleWorldMap",
    why = "ToggleWorldMap is a protected panel action" },
  { id = "open_world_map", pat = "OpenWorldMap",
    why = "OpenWorldMap is a protected panel action" },
  { id = "show_ui_panel", pat = "ShowUIPanel",
    why = "ShowUIPanel is a protected panel action" },
  { id = "replace_chatedit", pat = "ChatEdit_InsertLink%s*=",
    why = "replacing ChatEdit_InsertLink taints later Blizzard UI" },
  { id = "replace_hmic", pat = "HandleModifiedItemClick%s*=",
    why = "replacing HandleModifiedItemClick taints item clicks" },
  { id = "replace_setitemref", pat = "SetItemRef%s*=",
    why = "replacing SetItemRef taints hyperlink clicks" },
  { id = "call_setitemref", pat = "pcall%s*%(%s*SetItemRef",
    why = "calling SetItemRef from addon code can trip a protected action" },
  { id = "replace_quest_click", pat = "_G%[name%]%s*=",
    why = "replacing Blizzard quest click handlers taints the quest log" },
  { id = "register_esc_handler", pat = "RegisterGameMenuEscHandler",
    why = "RegisterGameMenuEscHandler taints ToggleGameMenu and the game-menu Escape path" },
  { id = "propagate_keyboard", pat = "SetPropagateKeyboardInput",
    why = "SetPropagateKeyboardInput is a restricted (HasRestrictions) Blizzard API" },
  { id = "hook_close_special", pat = "CloseSpecialWindows",
    why = "hooking or replacing CloseSpecialWindows taints the Escape path" },
  { id = "hook_toggle_game_menu", pat = "ToggleGameMenu",
    why = "hooking or replacing ToggleGameMenu taints the game menu" },
}

function ns.stripLuaComments(text)
  if type(text) ~= "string" then return "" end
  text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  local out, pos, n = {}, 1, #text
  while pos <= n do
    local s, e = text:find("%-%-%[%[", pos)
    if not s then
      out[#out + 1] = text:sub(pos)
      break
    end
    out[#out + 1] = text:sub(pos, s - 1)
    local c = text:find("%]%]", e + 1)
    if not c then
      break
    end
    out[#out + 1] = " "
    pos = c + 2
  end
  return (table.concat(out)):gsub("%-%-[^\n]*", "")
end

function ns.taintScanSource(text)
  local hits = {}
  text = ns.stripLuaComments(text)
  if text == "" then return hits end
  for i = 1, #ns.TAINT_RULES do
    local rule = ns.TAINT_RULES[i]
    if text:find(rule.pat) then
      hits[#hits + 1] = { id = rule.id, why = rule.why }
    end
  end
  return hits
end

function ns.taintScanHas(hits, id)
  for i = 1, #hits do
    if hits[i].id == id then return true end
  end
  return false
end

-- ---------------------------------------------------------------- 0.2.4: saved text and click-to-place

-- Text to store for a tab. Blank lines at the very end (for example the ones a
-- click below the last line adds before anything is typed) are not kept; one
-- trailing line break is. Everything else, including |cnIQx: and |cff links,
-- is stored exactly as typed.
function ns.normalizeSavedText(text)
  if type(text) ~= "string" then return nil end
  local body = text:match("^(.-)%s*$") or text
  if body == text then return text end
  local tail = text:sub(#body + 1)
  if not tail:find("\n", 1, true) then return text end
  if body == "" then return "" end
  return body .. "\n"
end

-- What to store while click-added blank lines are still untouched: if the
-- box is exactly padBase plus blank space, store padBase unchanged.
function ns.savedTextFor(text, padBase)
  if type(text) ~= "string" then return nil end
  if type(padBase) == "string" and text:sub(1, #padBase) == padBase
      and text:sub(#padBase + 1):match("^%s*$") then
    return padBase, true
  end
  return ns.normalizeSavedText(text), false
end

-- Count logical lines: "" and "abc" are 1, "abc\n" is 2.
function ns.countLines(text)
  if type(text) ~= "string" then return 1 end
  local n = 1
  for _ in text:gmatch("\n") do n = n + 1 end
  return n
end

-- How many line breaks to add so the cursor lands on the clicked line.
-- clickOffset: pixels from the top of the text area to the click.
-- textHeight: measured height of the wrapped text (may be nil or 0).
-- lineHeight: font line height in pixels. Returns 0 when the click is on or
-- above the last line. Capped so a stray click never adds hundreds of lines.
ns.MAX_CLICK_PAD = 60
function ns.clickPadding(text, clickOffset, textHeight, lineHeight)
  clickOffset = tonumber(clickOffset)
  lineHeight = tonumber(lineHeight)
  if not clickOffset or not lineHeight or lineHeight <= 0 or clickOffset < 0 then return 0 end
  local lines = ns.countLines(text)
  local measured = tonumber(textHeight)
  if measured and measured > 0 then
    local visual = math.floor(measured / lineHeight + 0.5)
    if visual > lines then lines = visual end
  end
  local target = math.floor(clickOffset / lineHeight) + 1
  local add = target - lines
  if add < 0 then add = 0 end
  if add > ns.MAX_CLICK_PAD then add = ns.MAX_CLICK_PAD end
  return add
end

-- ---------------------------------------------------------------- 0.2.5: click on any line places the cursor there
-- 0.2.4 only handled clicks below the last line (padding + cursor at the end)
-- and left every other click to the client. In game the cursor then moved
-- down but never back up (Tim, Nov 18 2026 08:48 EST). These helpers find the
-- byte position for a click on any visual line so the addon can place the
-- cursor itself.

-- Cursor stops inside one logical line, as byte offsets 0..#line. A link
-- (|H...|h[...]|h), a colored run (|c...|r), a texture (|T...|t) and a
-- UTF-8 character are single units: the cursor never lands inside one.
function ns.cursorStops(line)
  local stops = { 0 }
  if type(line) ~= "string" then return stops end
  local i, n = 1, #line
  while i <= n do
    local c = line:byte(i)
    local nexti
    if c == 124 then -- "|"
      local d = line:sub(i + 1, i + 1)
      local close
      if d == "c" then close = "|r"
      elseif d == "H" then close = "|h"
      elseif d == "T" then close = "|t"
      elseif d == "A" then close = "|a"
      end
      if close then
        local e = line:find(close, i + 2, true)
        if d == "H" and e then e = line:find("|h", e + 2, true) end
        nexti = e and (e + 2) or (n + 1)
      elseif d == "" then
        nexti = i + 1
      else
        nexti = i + 2
      end
    elseif c >= 240 then nexti = i + 4
    elseif c >= 224 then nexti = i + 3
    elseif c >= 192 then nexti = i + 2
    else nexti = i + 1
    end
    if nexti > n + 1 then nexti = n + 1 end
    stops[#stops + 1] = nexti - 1
    i = nexti
  end
  return stops
end

-- Split one logical line into visual lines the way a word-wrapping font
-- string does (break after a space, else between units). widthOf(s) returns
-- the unwrapped pixel width of s, or nil when unknown (then no wrapping).
-- Returns stops and a list of { firstStop, lastStop } index pairs.
ns.MAX_WRAP_STOPS = 2000
function ns.wrapStops(line, width, widthOf)
  local stops = ns.cursorStops(line)
  width = tonumber(width)
  if type(widthOf) ~= "function" or not width or width <= 0 or #stops <= 2
      or #stops > ns.MAX_WRAP_STOPS then
    return stops, { { 1, #stops } }
  end
  local segs = {}
  local s = 1
  while true do
    local lastFit, lastSpace = s, nil
    local j = s + 1
    while j <= #stops do
      local w = tonumber(widthOf(line:sub(stops[s] + 1, stops[j])))
      if not w then return stops, { { 1, #stops } } end
      if w > width then break end
      lastFit = j
      if line:sub(stops[j], stops[j]) == " " and j < #stops then lastSpace = j end
      j = j + 1
    end
    if j > #stops then
      segs[#segs + 1] = { s, #stops }
      break
    end
    local brk = lastSpace or lastFit
    if brk <= s then brk = s + 1 end
    segs[#segs + 1] = { s, brk }
    s = brk
    if s >= #stops then break end
  end
  return stops, segs
end

-- Where a click lands. offsetY / offsetX: pixels from the top-left of the
-- text area. Returns { pos = byte offset for SetCursorPosition, lineStart,
-- lineEnd = byte range of the clicked logical line, line = its number,
-- visual = visual line number } or nil. A click below the last line lands at
-- the end of the text (padding is added separately by clickPadding).
function ns.cursorForClick(text, offsetY, offsetX, lineHeight, width, widthOf)
  lineHeight = tonumber(lineHeight)
  if type(text) ~= "string" or not lineHeight or lineHeight <= 0 then return nil end
  offsetY = tonumber(offsetY) or 0
  if offsetY < 0 then offsetY = 0 end
  offsetX = tonumber(offsetX)
  local target = math.floor(offsetY / lineHeight) + 1
  local visual, lineNo, lineStart = 0, 0, 0
  local last
  local from = 1
  while true do
    local nl = text:find("\n", from, true)
    local line = text:sub(from, (nl or (#text + 1)) - 1)
    lineNo = lineNo + 1
    local stops, segs = ns.wrapStops(line, width, widthOf)
    for k = 1, #segs do
      visual = visual + 1
      if visual == target then
        local a, b = segs[k][1], segs[k][2]
        local pick = b
        if offsetX and type(widthOf) == "function" then
          if offsetX <= 0 then
            pick = a
          else
            local prevW = 0
            pick = b
            for j = a + 1, b do
              local w = tonumber(widthOf(line:sub(stops[a] + 1, stops[j])))
              if not w then pick = b; break end
              if w >= offsetX then
                if (w - offsetX) < (offsetX - prevW) then pick = j else pick = j - 1 end
                break
              end
              prevW = w
            end
          end
        end
        return { pos = lineStart + stops[pick], lineStart = lineStart,
                 lineEnd = lineStart + #line, line = lineNo, visual = visual }
      end
    end
    last = { pos = lineStart + #line, lineStart = lineStart, lineEnd = lineStart + #line,
             line = lineNo, visual = visual }
    if not nl then break end
    lineStart = lineStart + #line + 1
    from = nl + 1
  end
  return last
end

-- 0.2.6: is the cursor on the last line of the text (no line break after it)?
-- The down arrow adds a line there so the cursor can keep moving down.
function ns.onLastLine(text, cursor)
  if type(text) ~= "string" then return false end
  cursor = tonumber(cursor) or #text
  return text:find("\n", cursor + 1, true) == nil
end

-- 0.3.16: insert a calculator result (or other snippet) at a saved cursor
-- position without splitting a WoW UI escape sequence and without
-- duplicating the existing note.

local function escapeEnd(text, i)
  -- i is 1-based index of a '|'. Return the 1-based index after this escape,
  -- or i+1 if it is just a '|' / '||'.
  if type(text) ~= "string" or i < 1 or i > #text then return i end
  local c = text:sub(i + 1, i + 1)
  if c == "|" then
    return i + 2
  end
  if c == "n" or c == "r" or c == "R" then
    return i + 2
  end
  if c == "c" or c == "C" then
    -- |cAARRGGBB is 10 characters (| + c + 8 hex).
    local afterColor = i + 10
    -- A colored hyperlink is one unit: |cAARRGGBB|H...|h...|h|r
    if text:sub(afterColor, afterColor + 1) == "|H" then
      return escapeEnd(text, afterColor)
    end
    return afterColor
  end
  if c == "H" then
    local h = text:find("|h", i + 1, true)
    if not h then return #text + 1 end
    local h2 = text:find("|h", h + 2, true)
    if not h2 then return #text + 1 end
    local after = h2 + 2
    local tail = text:sub(after, after + 1)
    if tail == "|r" or tail == "|R" then
      return after + 2
    end
    return after
  end
  if c == "T" or c == "A" then
    local close = text:find("|t", i + 1, true) or text:find("|T", i + 1, true)
    if c == "A" then
      close = text:find("|a", i + 1, true) or text:find("|A", i + 1, true)
    end
    if not close then return #text + 1 end
    return close + 2
  end
  return i + 1
end

-- 0-based cursor: bytes before the caret. Snap out of a |c / |H / |T sequence
-- so a splice never splits a color, link, or texture.
function ns.noteCursorSafePos(text, pos)
  if type(text) ~= "string" then return 0 end
  pos = tonumber(pos)
  if not pos then return #text end
  if pos < 0 then pos = 0 end
  if pos > #text then pos = #text end
  local i = 1
  while i <= #text do
    local ch = text:sub(i, i)
    if ch == "|" then
      local stop = escapeEnd(text, i)
      local start0, stop0 = i - 1, stop - 1
      if pos > start0 and pos < stop0 then
        -- Prefer the nearer edge; ties go to the start so we do not land mid-link.
        if (pos - start0) <= (stop0 - pos) then
          return start0
        end
        return stop0
      end
      i = stop
    else
      i = i + 1
    end
  end
  return pos
end

-- Build the text to Insert() at 0-based pos: a newline before or after only
-- when the cursor is not already on a line edge.
function ns.noteInsertPadding(text, pos, piece)
  if type(piece) ~= "string" then piece = tostring(piece or "") end
  if type(text) ~= "string" then text = "" end
  pos = ns.noteCursorSafePos(text, pos)
  local before = ""
  local after = ""
  if pos > 0 and text:sub(pos, pos) ~= "\n" and piece:sub(1, 1) ~= "\n" then
    before = "\n"
  end
  if pos < #text and text:sub(pos + 1, pos + 1) ~= "\n" and piece:sub(-1) ~= "\n" then
    after = "\n"
  end
  return before .. piece .. after, pos
end

-- Returns newText, newCursor (0-based, after the inserted piece).
function ns.noteInsertAt(text, pos, piece)
  if type(text) ~= "string" then text = "" end
  if type(piece) ~= "string" or piece == "" then
    return text, ns.noteCursorSafePos(text, pos or #text)
  end
  local padded, at = ns.noteInsertPadding(text, pos, piece)
  local newText = text:sub(1, at) .. padded .. text:sub(at + 1)
  return newText, at + #padded
end
