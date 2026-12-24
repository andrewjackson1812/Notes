-- Lua 5.1 targeted tests for Notes 0.19.6: per-item item level filters,
-- tooltip duplicate-line check, quality colors, slot list, and inspect gate.
-- Not loaded by any TOC. Run: lua5.1 tests/ilvl_items_0196.lua

local root = arg and arg[0] and arg[0]:match("^(.*)/tests/") or "."
if root == "" then root = "." end

local function loadAddon(path, ns)
  local chunk, err = loadfile(root .. "/" .. path)
  if not chunk then error(err) end
  return chunk("ForeverPriceNotes", ns)
end

local ns = {}
loadAddon("ForeverPriceNotes/ItemLevelLogic.lua", ns)
local IL = ns.ILVL

local passed, failed = 0, 0
local function check(name, cond, detail)
  if cond then
    passed = passed + 1
    print("OK  " .. name)
  else
    failed = failed + 1
    io.stderr:write("FAIL " .. name .. (detail and (": " .. tostring(detail)) or "") .. "\n")
    print("FAIL " .. name .. (detail and (": " .. tostring(detail)) or ""))
  end
end

-- Paperdoll slots: 17 counted slots, shirt and tabard skipped.
check("paperdoll slot count", #IL.PAPERDOLL_SLOTS == 17)
local seen = {}
for i = 1, #IL.PAPERDOLL_SLOTS do
  seen[IL.PAPERDOLL_SLOTS[i].id] = IL.PAPERDOLL_SLOTS[i].suffix
end
check("head slot", seen[1] == "HeadSlot")
check("neck slot", seen[2] == "NeckSlot")
check("shoulder slot", seen[3] == "ShoulderSlot")
check("shirt skipped", seen[4] == nil and IL.IsPaperdollSlot(4) == false)
check("chest slot", seen[5] == "ChestSlot")
check("waist slot", seen[6] == "WaistSlot")
check("legs slot", seen[7] == "LegsSlot")
check("feet slot", seen[8] == "FeetSlot")
check("wrist slot", seen[9] == "WristSlot")
check("hands slot", seen[10] == "HandsSlot")
check("finger0 slot", seen[11] == "Finger0Slot")
check("finger1 slot", seen[12] == "Finger1Slot")
check("trinket0 slot", seen[13] == "Trinket0Slot")
check("trinket1 slot", seen[14] == "Trinket1Slot")
check("back slot", seen[15] == "BackSlot")
check("main hand slot", seen[16] == "MainHandSlot")
check("off hand slot", seen[17] == "SecondaryHandSlot")
check("ranged slot", seen[18] == "RangedSlot")
check("tabard skipped", seen[19] == nil and IL.IsPaperdollSlot(19) == false)
check("ammo skipped", IL.IsPaperdollSlot(0) == false)
check("paperdoll head counted", IL.IsPaperdollSlot(1) == true)
check("paperdoll bad slot", IL.IsPaperdollSlot("x") == false)

-- Gear equip loc filter
check("chest is gear", IL.IsGearEquipLoc("INVTYPE_CHEST") == true)
check("robe is gear", IL.IsGearEquipLoc("INVTYPE_ROBE") == true)
check("weapon is gear", IL.IsGearEquipLoc("INVTYPE_WEAPON") == true)
check("2h is gear", IL.IsGearEquipLoc("INVTYPE_2HWEAPON") == true)
check("shield is gear", IL.IsGearEquipLoc("INVTYPE_SHIELD") == true)
check("offhand is gear", IL.IsGearEquipLoc("INVTYPE_HOLDABLE") == true)
check("weapon offhand is gear", IL.IsGearEquipLoc("INVTYPE_WEAPONOFFHAND") == true)
check("ranged is gear", IL.IsGearEquipLoc("INVTYPE_RANGED") == true)
check("thrown is gear", IL.IsGearEquipLoc("INVTYPE_THROWN") == true)
check("relic is gear", IL.IsGearEquipLoc("INVTYPE_RELIC") == true)
check("trinket is gear", IL.IsGearEquipLoc("INVTYPE_TRINKET") == true)
check("finger is gear", IL.IsGearEquipLoc("INVTYPE_FINGER") == true)
check("neck is gear", IL.IsGearEquipLoc("INVTYPE_NECK") == true)
check("cloak is gear", IL.IsGearEquipLoc("INVTYPE_CLOAK") == true)
check("shirt loc skipped", IL.IsGearEquipLoc("INVTYPE_BODY") == false)
check("tabard loc skipped", IL.IsGearEquipLoc("INVTYPE_TABARD") == false)
check("bag loc skipped", IL.IsGearEquipLoc("INVTYPE_BAG") == false)
check("ammo loc skipped", IL.IsGearEquipLoc("INVTYPE_AMMO") == false)
check("quiver loc skipped", IL.IsGearEquipLoc("INVTYPE_QUIVER") == false)
check("empty loc skipped", IL.IsGearEquipLoc("") == false)
check("nil loc skipped", IL.IsGearEquipLoc(nil) == false)
check("non-equip loc skipped", IL.IsGearEquipLoc("INVTYPE_NON_EQUIP_IGNORE") == false)

-- ShowItemLevel: gear + ilvl > 0; skip bags / ammo / quiver class
check("show chest 62", IL.ShowItemLevel("INVTYPE_CHEST", 4, 62) == true)
check("show weapon 71", IL.ShowItemLevel("INVTYPE_WEAPON", 2, 71) == true)
check("hide shirt", IL.ShowItemLevel("INVTYPE_BODY", 4, 1) == false)
check("hide tabard", IL.ShowItemLevel("INVTYPE_TABARD", 4, 1) == false)
check("hide bag loc", IL.ShowItemLevel("INVTYPE_BAG", 1, 16) == false)
check("hide bag class", IL.ShowItemLevel("INVTYPE_CHEST", 1, 16) == false)
check("hide ammo class", IL.ShowItemLevel("INVTYPE_RANGEDRIGHT", 6, 40) == false)
check("hide quiver class", IL.ShowItemLevel("INVTYPE_BAG", 11, 16) == false)
check("hide ilvl 0", IL.ShowItemLevel("INVTYPE_CHEST", 4, 0) == false)
check("hide ilvl nil", IL.ShowItemLevel("INVTYPE_CHEST", 4, nil) == false)
check("hide recipe", IL.ShowItemLevel("", 9, 1) == false)
check("hide consumable", IL.ShowItemLevel(nil, 0, 1) == false)

-- Formatting
check("item level int", IL.ItemLevelInt(62.4) == 62 and IL.ItemLevelInt(62.5) == 63)
check("item level int reject 0", IL.ItemLevelInt(0) == nil)
check("tooltip line", IL.ItemLevelLine(62) == "Item Level 62")
check("tooltip line rounds", IL.ItemLevelLine(62.6) == "Item Level 63")
check("tooltip line skip 0", IL.ItemLevelLine(0) == nil)
check("badge text", IL.BadgeText(62) == "62")
check("badge skip nil", IL.BadgeText(nil) == nil)

-- Quality colors
local r, g, b = IL.QualityRGB(4)
check("epic purple", r > 0.6 and r < 0.7 and b > 0.9 and g < 0.3)
r, g, b = IL.QualityRGB(3)
check("rare blue", b > 0.8 and r == 0 and g > 0.4)
r, g, b = IL.QualityRGB(2)
check("uncommon green", g == 1 and r < 0.2 and b == 0)
r, g, b = IL.QualityRGB(nil)
check("unknown quality gold", r == 1 and g == 0.82 and b == 0)
r, g, b = IL.QualityRGB(1)
check("common white", r == 1 and g == 1 and b == 1)

-- Duplicate tooltip line: case-insensitive Item Level / ITEM_LEVEL
check("dup item level", IL.HasItemLevelLine({ "Item Level 62" }) == true)
check("dup lower", IL.HasItemLevelLine({ "item level 62" }) == true)
check("dup upper", IL.HasItemLevelLine({ "ITEM LEVEL 62" }) == true)
check("dup token", IL.HasItemLevelLine({ "ITEM_LEVEL 62" }) == true)
check("dup colored item", IL.HasItemLevelLine({ "|cff0070ddItem Level|r 62" }) == true)
check("dup average still matches", IL.HasItemLevelLine({ "Item Level 62.4" }) == true)
check("dup absent item tip", IL.HasItemLevelLine({ "Thunderfury", "Binds when picked up" }) == false)
check("dup custom label", IL.HasItemLevelLine({ "Gear Score 12" }, "Gear Score") == true)
check("dup ITEM_LEVEL format label", IL.HasItemLevelLine({ "Item Level 55" }, "Item Level %d") == true)

-- Inspect slot gate
check("inspect slots ready", IL.InspectSlotsOK(true, "Player-1", "Player-1") == true)
check("inspect slots hidden", IL.InspectSlotsOK(false, "Player-1", "Player-1") == false)
check("inspect slots waiting", IL.InspectSlotsOK(true, nil, "Player-1") == false)
check("inspect slots mismatch", IL.InspectSlotsOK(true, "Player-1", "Player-2") == false)
check("inspect slots empty guid", IL.InspectSlotsOK(true, "Player-1", "") == false)
check("inspect slots nil guid", IL.InspectSlotsOK(true, "Player-1", nil) == false)

-- Pick detailed vs GetItemInfo level
check("pick detailed", IL.PickItemLevel(63, 60) == 63)
check("pick fallback info", IL.PickItemLevel(nil, 60) == 60)
check("pick fallback zero detailed", IL.PickItemLevel(0, 60) == 60)
check("pick none", IL.PickItemLevel(nil, nil) == nil)
check("pick reject zero", IL.PickItemLevel(0, 0) == nil)

-- Overlay corners: bags avoid Keep / AH / RestedXP corners
check("bag corner bottom-right", IL.BAG_CORNER == "BOTTOMRIGHT")
check("slot corner bottom", IL.SLOT_CORNER == "BOTTOM")

-- Existing 0.19.5 helpers still work
check("average still 1 decimal", IL.Format(62.44) == "62.4")
check("has line still finds average", IL.HasItemLevelLine({ "Item Level 62.4" }) == true)

-- (a) same-item verification for deferred / async tooltip updates
check("same item by id", IL.SameTooltipItem(19019, nil, 19019, nil) == true)
check("same item by link", IL.SameTooltipItem(nil, "item:19019:0", nil, "item:19019:0") == true)
check("same item id from links",
  IL.SameTooltipItem(nil, "|Hitem:19019::::::::|h[x]|h", nil, "item:19019") == true)
check("same item queued id matches current link id",
  IL.SameTooltipItem(19019, nil, 19019, "item:19019") == true)
check("different item skipped", IL.SameTooltipItem(19019, "item:19019", 17182, "item:17182") == false)
check("missing current item skipped", IL.SameTooltipItem(19019, "item:19019", nil, nil) == false)
check("missing queued item skipped", IL.SameTooltipItem(nil, nil, 19019, "item:19019") == false)

-- (b) combat-lockdown guard for tip:Show()
check("resize tooltip out of combat", IL.CanResizeTooltip(false) == true)
check("resize tooltip combat blocked", IL.CanResizeTooltip(true) == false)
check("resize tooltip nil combat treated as safe", IL.CanResizeTooltip(nil) == true)

-- (c) uncached-item tooltip repaint on GET_ITEM_INFO_RECEIVED
check("uncached tip ready",
  IL.UncachedTipReady(19019, 19019, true, true, 19019) == true)
check("uncached tip success nil still paints",
  IL.UncachedTipReady(19019, 19019, nil, true, 19019) == true)
check("uncached tip load failed",
  IL.UncachedTipReady(19019, 19019, false, true, 19019) == false)
check("uncached tip other item loaded",
  IL.UncachedTipReady(19019, 17182, true, true, 19019) == false)
check("uncached tip hidden",
  IL.UncachedTipReady(19019, 19019, true, false, 19019) == false)
check("uncached tip moved to another item",
  IL.UncachedTipReady(19019, 19019, true, true, 17182) == false)
check("uncached tip no current item",
  IL.UncachedTipReady(19019, 19019, true, true, nil) == false)
check("uncached tip missing pending",
  IL.UncachedTipReady(nil, 19019, true, true, 19019) == false)

print(string.format("%d passed, %d failed", passed, failed))
if failed > 0 then os.exit(1) end
