-- Notes 0.3.44: the Settings tab's list (Tim, 1 Dec 2026: "for any on offs with just /abc, can
-- there also be a button within the notes addon? I don't want to memorize all the /codes").
-- One entry per slash-command switch. Each switch reads the SAME saved key the slash command writes
-- (path under ForeverPriceNotesDB) and changes it by running that slash command, so the slash
-- command and the switch always agree (one fact, one place). Pure Lua: no frames here.
local _, ns = ...
ns = ns or {}
local L = {}
ns.SettingsLogic = L

-- kind: "onoff"  -> "<cmd> on" / "<cmd> off"
--       "toggle" -> "<cmd>" flips it (run only when the wanted state differs)
--       "pair"   -> "<cmd> <onWord>" / "<cmd> <offWord>"
--       "slider" -> numeric "<cmd> <value>" (min/max/step); UI sliders use a quiet setter
--       "choice" -> two-state labeled toggle; click runs "<cmd> toggle"
-- via: "pn" (/pnotes), "ah" (/ahp), "fmine" (/fmine)
-- key: path under ForeverPriceNotesDB; def: value used when the key is not saved yet;
-- invert: the saved key means "hidden" (switch on = key false); onValue: a non-boolean saved value.
-- 0.20.0: nine groups, most-used first. Display only: saved keys and slash commands stay the same.
L.GROUPS = {
  { id = "notes", title = "Notes window and map (/pnotes)" },
  { id = "ah", title = "Price replies and tooltips (/ahp)" },
  { id = "qw", title = "Quest map, minimap and tracker (/pnotes)" },
  { id = "trackers", title = "Trackers (/pnotes)" },
  { id = "ilvl", title = "Item level (/pnotes)" },
  { id = "pvp", title = "PvP (/pnotes)" },
  { id = "profs", title = "Professions (/pnotes)" },
  { id = "mining", title = "Mining (/fmine)" },
  { id = "diag", title = "Diagnostic logs (/pnotes)" },
}

L.ENTRIES = {
  -- ------------------------------------------------------------------ /ahp
  { id = "ah_auto", group = "ah", label = "Auto-reply to !price whispers", via = "ah", kind = "onoff",
    cmd = "auto", slash = "/ahp auto on|off", key = "ah.auto", def = true,
    help = "When someone whispers you the trigger word (!price by default) with an item link, Notes "
      .. "whispers back that item's auction price. Turn it off when you don't want to answer price questions, "
      .. "for example while raiding. The cooldown and rate limits below still apply when it is on. Default: on." },
  { id = "ah_item", group = "ah", label = "Answer !item whispers (and preload item data)", via = "ah", kind = "onoff",
    cmd = "item", slash = "/ahp item on|off", key = "ah.itemAuto", def = true,
    help = "When someone whispers an item link with !item, Notes whispers back where it comes from "
      .. "(boss, quest, vendor, instance or world drop with its rate). While on, only the drop and crafting data "
      .. "(about 0.9 MB) loads after login, a little at a time, only out of combat and outside instances, so a "
      .. "whisper never makes your game stutter. The quest data (1.9 MB) and the mob and NPC spawn data (3.3 MB, "
      .. "the biggest) load once, a few seconds after you enter the world, out of combat and outside instances, "
      .. "when a quest map, minimap, or tracker layer is on. Opening the Quests tab still loads them at once. "
      .. "Opening the world map loads them at once when the world map quest layer is on. "
      .. "They never load from a whisper or a tooltip; "
      .. "until then a reply still names the quest but not where a mob stands. "
      .. "Turn it off to skip that loading and the replies. Needs Auto-reply on too. Default: on." },
  { id = "ah_bnauto", group = "ah", label = "Also answer Battle.net whispers", via = "ah", kind = "onoff",
    cmd = "bnauto", slash = "/ahp bnauto on|off", key = "ah.bnAuto", def = true,
    help = "Lets the same !price and !item replies answer Battle.net (Real ID / BattleTag) whispers, not only "
      .. "in-game whispers. Turn it off if you only want to answer people on your realm. Needs Auto-reply on. "
      .. "Default: on." },
  { id = "ah_cooldown", group = "ah", label = "Per-person cooldown on replies", via = "ah", kind = "onoff",
    cmd = "cooldown", slash = "/ahp cooldown on|off", key = "ah.autoCooldown", def = true,
    help = "Answers the same person at most once per cooldown (10 seconds unless you set another number with "
      .. "/ahp cooldown <seconds> or in the AH tab's Options). Keeps one person from making you spam whispers. "
      .. "Only turn it off if you are testing. Default: on." },
  { id = "ah_rate", group = "ah", label = "Overall reply rate limit", via = "ah", kind = "onoff",
    cmd = "rate", slash = "/ahp rate on|off", key = "ah.autoRate", def = true,
    help = "Caps how many automatic replies go out in total (5 per 60 seconds unless you change it with "
      .. "/ahp rate <count> <seconds>). This protects you from the game's chat throttle and from looking like "
      .. "a spam bot when many people ask at once. Leave it on unless you are testing. Default: on." },
  { id = "ah_vendordot", group = "ah", label = "Blue vendor dot on bag items", via = "ah", kind = "onoff",
    cmd = "vendordot", slash = "/ahp vendordot on|off", key = "ah.vendorDot", def = true,
    help = "Puts a small blue dot in the upper right of a bag item when its cheapest auction price is at most "
      .. "the vendor price plus your margin (10% unless set with /ahp vendordot <percent>), so you know to sell "
      .. "it to a vendor instead of posting it. Turn it off for clean bag icons. Default: on." },
  { id = "ah_mode", group = "ah", label = "Tooltip prices from all houses", via = "ah", kind = "pair",
    cmd = "mode", onWord = "all", offWord = "one",
    slash = "/ahp mode all|one", key = "ah.mode", def = "all", onValue = "all",
    help = "On: item tooltips list the price at every auction house in your data. Off: only the house you picked "
      .. "(/ahp house <id>). Turn it off if the extra lines make tooltips too long. Default: on (all houses)." },
  { id = "ah_min", group = "ah", label = "Tooltip: cheapest price", via = "ah", kind = "toggle",
    cmd = "toggle min", slash = "/ahp toggle min", key = "ah.showMin", def = true,
    help = "Shows the lowest listed price in item tooltips. This is the number most people "
      .. "want; turn it off only if you read the market price instead. Default: on." },
  { id = "ah_market", group = "ah", label = "Tooltip: market price", via = "ah", kind = "toggle",
    cmd = "toggle market", slash = "/ahp toggle market", key = "ah.showMarket", def = true,
    help = "Shows the market price (the middle price, weighted by how many are listed) next to the cheapest. "
      .. "Useful to spot a single underpriced listing. Turn it off for shorter tooltips. Default: on." },
  { id = "ah_qty", group = "ah", label = "Tooltip: number listed", via = "ah", kind = "toggle",
    cmd = "toggle qty", slash = "/ahp toggle qty", key = "ah.showQuantity", def = true,
    help = "Shows how many of the item were listed when the prices were taken (\"N listed\"). Helps you judge "
      .. "whether a price will hold. Turn it off for shorter tooltips. Default: on." },
  { id = "ah_age", group = "ah", label = "Tooltip: price time", via = "ah", kind = "toggle",
    cmd = "toggle age", slash = "/ahp toggle age", key = "ah.showAge", def = true,
    help = "Shows when the prices were last refreshed, in 24-hour time, so you can tell old prices from fresh "
      .. "ones. Turn it off for shorter tooltips. Default: on." },
  -- ------------------------------------------------------------------ /pnotes
  { id = "pn_minimap", group = "notes", label = "Notes minimap button", via = "pn", kind = "toggle",
    cmd = "minimap", slash = "/pnotes minimap", key = "minimapHide", def = false, invert = true,
    help = "The round Notes button on the minimap ring. Click it to open or close the window; Shift+click "
      .. "opens Gold sessions. Turn it off if your minimap is crowded; /pnotes still opens the window. "
      .. "Default: on (shown)." },
  { id = "pn_map", group = "notes", label = "Zone map beside the notes", via = "pn", kind = "toggle",
    cmd = "map", slash = "/pnotes map", key = "showMap", def = false,
    help = "Shows the zone map on the right side of the Notes window, with your pins, quest pins and "
      .. "mining routes. Turn it on when you want to see where things are; off gives the notes more room. "
      .. "Default: off." },
  { id = "pn_keepplace", group = "notes", label = "Keep my place when I close Notes", via = "pn", kind = "onoff",
    cmd = "keepplace", slash = "/pnotes keepplace on|off", key = "keepPlace", def = true,
    help = "On: reopening Notes goes back to the tab you were on, with the Quests search, filters, "
      .. "selected quest and scroll where you left them, even after /reload or logging out. Off: Notes "
      .. "opens on your note, and the Quests tab starts clean. Default: on." },
  { id = "pn_split", group = "notes", label = "Keep my map and notes split", via = "pn", kind = "pair",
    cmd = "split", onWord = "keep", offWord = "reset", slash = "/pnotes split keep|reset", key = "mapSplit", def = nil,
    help = "Drag the divider between the map and the notes to give either side more room; the split is saved and "
      .. "stays in proportion when you resize the window. Uncheck this (or double-click the divider) to go back to "
      .. "the default split. Default: off (default split)." },
  -- 0.12.0: waypoint arrow (/wayp is the same command; Tim, 7 Dec 2026 10:48 EST "toggled on off").
  { id = "pn_wayp", group = "notes", label = "Waypoint arrow open", via = "pn", kind = "onoff",
    cmd = "way", slash = "/pnotes way on|off", key = "travelArrow.hidden", def = false, invert = true,
    help = "The on-screen arrow that points at coordinates you typed (/wayp 45.2 60.1, or right-click the arrow "
      .. "to type). Off closes it and keeps the waypoint; nothing runs while it is closed. With no waypoint yet, "
      .. "on opens an empty arrow with a box to type one. Same as /wayp. Default: on (open)." },
  { id = "pn_wayp_lock", group = "notes", label = "Waypoint arrow locked in place", via = "pn", kind = "pair",
    cmd = "way", onWord = "lock", offWord = "unlock", slash = "/pnotes way lock|unlock", key = "travelArrow.locked", def = false,
    help = "Stops the waypoint arrow from being dragged by accident. Unlock it to drag it somewhere else (not in "
      .. "combat), then lock it again. /wayp reset puts it back at the top middle. Default: off (unlocked)." },
  { id = "pn_bistip", group = "notes", label = "Best in Slot line in item tooltips", via = "pn", kind = "onoff",
    cmd = "bistip", slash = "/pnotes bistip on|off", key = "bis.tooltip", def = true,
    help = "Adds a line to item tooltips when the item is in the Best in Slot list for your class, spec and "
      .. "level (Forever sources). Turn it off if you don't follow BiS lists. Default: on." },
  { id = "pn_ilvl", group = "ilvl", label = "Item level on the character sheet", via = "pn", kind = "onoff",
    cmd = "ilvl", slash = "/pnotes ilvl on|off", key = "ilvl.show", def = true,
    help = "Shows your average equipped item level as a small line (\"Item Level 62.4\") on the character sheet, "
      .. "just under your level, race and class line. It updates when you change gear. Shirt and tabard do not "
      .. "count; hover it to see how it was counted and what TacoTip would show. Default: on." },
  { id = "pn_ilvl_lock", group = "ilvl", label = "Item level line locked in place", via = "pn", kind = "pair",
    cmd = "ilvl", onWord = "lock", offWord = "unlock", slash = "/pnotes ilvl lock|unlock", key = "ilvl.locked", def = true,
    help = "Off (unlocked): drag the item level line anywhere on the left side of the character sheet; it keeps "
      .. "that spot. On (locked): it can't be dragged by accident. /pnotes ilvl reset puts it back under your "
      .. "level line. Default: on (locked)." },
  { id = "pn_ilvl_rule", group = "ilvl", label = "Item level: two-hand weapon counts twice", via = "pn", kind = "pair",
    cmd = "ilvl rule", onWord = "classic", offWord = "tacotip", slash = "/pnotes ilvl rule classic|tacotip",
    key = "ilvl.rule", def = "tacotip", onValue = "classic",
    help = "On: a two-hand weapon with an empty off-hand counts twice in the average (the usual Classic way). "
      .. "Off: it counts once, the same math as the TacoTip addon. Only matters while you wield a two-hand "
      .. "weapon. Default: off (counts once, like TacoTip)." },
  { id = "pn_ilvl_inspect", group = "ilvl", label = "Item level on the Inspect window", via = "pn", kind = "onoff",
    cmd = "ilvl inspect", slash = "/pnotes ilvl inspect on|off", key = "ilvl.inspect", def = true,
    help = "Shows the other player's average item level on the Inspect window, under their level line. "
      .. "Uses the same counting as your character sheet. Needs item level on. Default: on." },
  { id = "pn_ilvl_tooltip", group = "ilvl", label = "Item level on player hover tooltips", via = "pn", kind = "onoff",
    cmd = "ilvl tooltip", slash = "/pnotes ilvl tooltip on|off", key = "ilvl.tooltip", def = true,
    help = "Adds Item Level to a player tooltip when you hover them. Your own tooltip is counted from your gear. "
      .. "Other players are inspected in the background when it is safe (out of combat, Inspect window closed, "
      .. "in range) and the number is remembered for a few minutes. Needs item level on. Default: on." },
  { id = "pn_ilvl_itemtooltip", group = "ilvl", label = "Item level on gear item tooltips", via = "pn", kind = "onoff",
    cmd = "ilvl itemtooltip", slash = "/pnotes ilvl itemtooltip on|off", key = "ilvl.itemtooltip", def = true,
    help = "Adds Item Level to the tooltip of each armor or weapon you hover (bags, bank, character sheet, "
      .. "Inspect, auction house, loot, chat links). Skips shirts, tabards, bags, ammo, and quivers. "
      .. "Does not add a second line when the tooltip already shows Item Level. Needs item level on. Default: on." },
  { id = "pn_ilvl_slots", group = "ilvl",
    label = "Item level on character and Inspect slot icons", via = "pn", kind = "onoff",
    cmd = "ilvl slots", slash = "/pnotes ilvl slots on|off", key = "ilvl.slots", def = true,
    help = "Shows each equipped item's item level on its slot icon on your character sheet and on the Inspect "
      .. "window. Shirt and tabard stay blank. Inspect numbers wait until that player's gear has loaded. "
      .. "Needs item level on. Default: on." },
  { id = "pn_ilvl_bags", group = "ilvl", label = "Item level on bag slot icons", via = "pn", kind = "onoff",
    cmd = "ilvl bags", slash = "/pnotes ilvl bags on|off", key = "ilvl.bags", def = true,
    help = "Shows each armor or weapon's item level on its bag button. Skips shirts, tabards, bags, ammo, "
      .. "and other items that are not gear. Needs item level on. Default: on." },
  { id = "pn_kills", group = "trackers", label = "Kill tracker", via = "pn", kind = "onoff",
    cmd = "kills", slash = "/pnotes kills on|off", key = "kills.on", def = true,
    help = "Counts kills of the mobs you add (+ Add mob in the window, or /pnotes kills add) toward a goal. "
      .. "Turn it off to stop counting without losing your list. Default: on." },
  { id = "pn_killmini", group = "trackers", label = "Floating kill counter", via = "pn", kind = "onoff",
    cmd = "kills mini", slash = "/pnotes kills mini on|off", key = "kills.mini.shown", def = true,
    help = "A small movable counter on your screen that shows your tracked kills (and gold per hour while the "
      .. "gold tracker runs) without opening the window. Turn it off if it gets in the way. Default: on." },
  -- 0.18.0: daily BG Tracker (BGTracker.lua).
  { id = "pn_bgtracker", group = "trackers", label = "BG Tracker", via = "pn", kind = "onoff",
    cmd = "bgtracker", slash = "/pnotes bgtracker on|off", key = "bgTracker.shown", def = true,
    help = "A small Questie-style list on your screen with today's wins and Rank Points for each ranked battleground "
      .. "(WSG, AB, DS) and a total. Drag it anywhere. Alterac Valley and any other battleground are not counted. Default: on." },
  { id = "pn_bgtracker_lock", group = "trackers", label = "BG Tracker locked in place", via = "pn", kind = "pair",
    cmd = "bgtracker", onWord = "lock", offWord = "unlock", slash = "/pnotes bgtracker lock|unlock", key = "bgTracker.locked", def = false,
    help = "Stops the BG Tracker from being dragged by accident. While locked it lets clicks pass through. "
      .. "While unlocked (the default) it takes mouse clicks over its area outside combat, so lock it once it is placed "
      .. "if clicks under it should reach the world. Default: off (unlocked)." },
  { id = "pn_gold", group = "trackers", label = "Gold tracker (session running)", via = "pn", kind = "onoff",
    cmd = "gold", slash = "/pnotes gold on|off", key = "gold.on", def = false,
    help = "On starts a gold session: coin looted, vendor and auction value of loot, and gold per hour. Off "
      .. "ends the session and asks whether to save it in Gold sessions (same as /pnotes gold off). Turn it on "
      .. "when you start farming. Default: off." },
  { id = "pn_itemlog", group = "diag", label = "!item log keeps who asked", via = "pn", kind = "onoff",
    cmd = "itemlog", slash = "/pnotes itemlog on|off", key = "itemMissAsker", def = false,
    help = "Notes always notes items someone asked about with !item that had no source in the data, so "
      .. "they can be added later. On also keeps the name of who asked; off removes the names already kept. "
      .. "Leave it off unless you want to follow up with people. Default: off." },
  -- ------------------------------------------------------------------ /pnotes qw
  { id = "qw_tracker", group = "qw", label = "Notes quest tracker", via = "pn", kind = "toggle",
    cmd = "tracker", slash = "/pnotes tracker", key = "questWorld.tracker", def = true,
    also = { "/pnotes qw tracker" },
    help = "The movable list of your quests with live kill and item counts. Turn it off if you use another "
      .. "tracker. /pnotes qw tracker on|off is the same switch; /pnotes tracker reset tracks every quest "
      .. "again. Default: on." },
  { id = "qw_worldMap", group = "qw", label = "Quest givers on the world map", via = "pn", kind = "onoff",
    cmd = "qw worldMap", slash = "/pnotes qw worldMap on|off", key = "questWorld.worldMap", def = true,
    help = "Shows ! (quest to pick up) and ? (quest to turn in) on the world map. Turn it off if another quest "
      .. "addon already draws them. Default: on." },
  { id = "qw_minimap", group = "qw", label = "Quest pins on the minimap", via = "pn", kind = "onoff",
    cmd = "qw minimap", slash = "/pnotes qw minimap on|off", key = "questWorld.minimap", def = true,
    help = "The same quest giver, turn-in and objective pins on the minimap. Turn it off for a clean minimap. "
      .. "Default: on." },
  { id = "qw_objectives", group = "qw", label = "Objective spots (mobs, objects, drops)", via = "pn", kind = "onoff",
    cmd = "qw objectives", slash = "/pnotes qw objectives on|off", key = "questWorld.objectives", def = true,
    help = "Dots where the mobs, objects and item drops for your active quests are. The most useful layer while "
      .. "questing; turn it off if the map gets too busy. Default: on." },
  { id = "qw_edgeArrows", group = "qw", label = "Minimap edge arrows", via = "pn", kind = "onoff",
    cmd = "qw edgeArrows", slash = "/pnotes qw edgeArrows on|off", key = "questWorld.edgeArrows", def = true,
    help = "Up to 6 small arrows on the edge of the minimap pointing at objectives and turn-ins that are out of "
      .. "minimap range. Turn them off if they distract you. Default: on." },
  { id = "qw_lowLevel", group = "qw", label = "Show gray (low-level) quests", via = "pn", kind = "onoff",
    cmd = "qw lowLevel", slash = "/pnotes qw lowLevel on|off", key = "questWorld.lowLevel", def = false,
    help = "Also shows quests far below your level (gray in the quest log). Turn it on when you want to finish "
      .. "old zones or help a friend; off keeps the map to quests worth doing. Default: off." },
  { id = "qw_tooltips", group = "qw", label = "Quest lines in tooltips", via = "pn", kind = "onoff",
    cmd = "qw tooltips", slash = "/pnotes qw tooltips on|off", key = "questWorld.tooltips", def = true,
    help = "Adds the quest a mob, item or object is for to its tooltip, with your progress. Turn it off if "
      .. "another addon already does this. Default: on." },
  { id = "qw_hideBlizzTracker", group = "qw", label = "Hide Blizzard's quest tracker", via = "pn", kind = "onoff",
    cmd = "qw hideBlizzTracker",
    slash = "/pnotes qw hideBlizzTracker on|off", key = "questWorld.hideBlizzTracker", def = false,
    help = "Removes the game's own quest tracker so only the Notes tracker shows. Turning it off puts "
      .. "your quest watches back. In combat the change waits until combat ends. Default: off." },
  { id = "qw_preview", group = "qw", label = "Run quest layers even with Questie loaded", via = "pn", kind = "onoff",
    cmd = "qw preview", slash = "/pnotes qw preview on|off", key = "questWorld.preview", def = false,
    help = "Notes pauses its quest map, minimap and tracker when Questie is loaded so the two don't draw "
      .. "twice. Turn this on only to compare them side by side. Default: off." },
  -- ------------------------------------------------------------------ /fmine
  { id = "mine_route", group = "mining", label = "Mining route on", via = "fmine", kind = "onoff",
    cmd = "", slash = "/fmine on|off", key = "mining.enabled", def = true,
    help = "Master switch for the mining route: when off, no route lines or arrow are drawn, but your ore and "
      .. "zone choices are kept. Turn it off when you are not mining. Default: on." },
  { id = "mine_minimap", group = "mining", label = "Route lines on the minimap", via = "fmine", kind = "onoff",
    cmd = "minimap", slash = "/fmine minimap on|off", key = "mining.showMinimap", def = true,
    help = "Draws the mining loop on the minimap (click-through, so it never blocks clicks). Turn it off if you "
      .. "only want the arrow. Default: on." },
  { id = "mine_minialpha", group = "mining", label = "Minimap route opacity", via = "fmine", kind = "slider",
    cmd = "minialpha", slash = "/fmine minialpha 0.1-1", key = "mining.minimapAlpha", def = 0.6,
    min = 0.1, max = 1.0, step = 0.05,
    help = "Opacity of the minimap route lines and hollow node outlines. Lower values keep WoW's gold ore "
      .. "tracking dots easier to see. Default: 0.6." },
  { id = "mine_dir", group = "mining", label = "Route direction", via = "fmine", kind = "choice",
    cmd = "dir", onWord = "cw", offWord = "ccw",
    slash = "/fmine dir cw|ccw|toggle", key = "mining.direction", def = nil,
    help = "Clockwise or Counterclockwise travel around a zone loop. On a Mount Hyjal or open road this "
      .. "row counts nodes up or down instead. Node numbers stay the same. Default: the way the current "
      .. "route already runs with north up, or Count: Up on a road." },
  { id = "mine_map", group = "mining", label = "Route lines on the world map", via = "fmine", kind = "onoff",
    cmd = "map", slash = "/fmine map on|off", key = "mining.showWorldMap", def = true,
    help = "Draws the mining loop on Blizzard's world map. The Notes map always shows the route. Turn it "
      .. "off if the world map gets busy. Default: on." },
  { id = "mine_arrow", group = "mining", label = "Arrow to the next stop", via = "fmine", kind = "onoff",
    cmd = "arrow", slash = "/fmine arrow on|off", key = "mining.showArrow", def = true,
    help = "An on-screen arrow that points at the next ore stop on the loop. Turn it off if you follow the "
      .. "lines instead. Default: on." },
  { id = "mine_arrowText", group = "mining", label = "Arrow text (ore, yards, step)", via = "fmine", kind = "onoff",
    cmd = "arrow text", slash = "/fmine arrow text on|off", key = "mining.arrowShowText", def = true,
    help = "Shows the ore name, the distance in yards and the stop number under the arrow. Turn it off for a "
      .. "smaller arrow. Default: on." },
  { id = "mine_arrowLock", group = "mining", label = "Lock the arrow in place", via = "fmine", kind = "pair",
    cmd = "arrow", onWord = "lock", offWord = "unlock",
    slash = "/fmine arrow lock|unlock", key = "mining.arrowLocked", def = false,
    help = "Stops the arrow from being dragged by accident. Unlock it to move it, then lock it again. "
      .. "Default: off (unlocked)." },
  -- ------------------------------------------------------------------ logs
  { id = "diag_keylog", group = "diag", label = "Key log (typing in notes)", via = "pn", kind = "onoff",
    cmd = "keylog", slash = "/pnotes keylog on|off", key = "keylog.on", def = true,
    help = "Keeps a short record of key presses in the note box (never the note text) so typing bugs can be "
      .. "traced. Uses very little memory; turn it off if you never send bug reports. Default: on." },
  { id = "diag_keylogKeys", group = "diag", label = "Key log: key scripts", via = "pn", kind = "onoff",
    cmd = "keylog keys", slash = "/pnotes keylog keys on|off", key = "keylog.keys", def = false,
    help = "Adds the low-level key events to the key log. Only turn it on when asked while chasing a typing "
      .. "bug, then click the note box again. Default: off." },
  { id = "diag_killlog", group = "diag", label = "Kill log", via = "pn", kind = "onoff",
    cmd = "killlog", slash = "/pnotes killlog on|off", key = "killlog.on", def = true,
    help = "Records how each kill was detected (no note text) so a missed kill can be explained. Turn it off "
      .. "if you never send bug reports. Default: on." },
  { id = "diag_goldlog", group = "diag", label = "Gold log", via = "pn", kind = "onoff",
    cmd = "goldlog", slash = "/pnotes goldlog on|off", key = "goldlog.on", def = true,
    help = "Records the loot and money lines the gold tracker read, so a wrong total can be explained. Turn it "
      .. "off if you never send bug reports. Default: on." },
  { id = "pvp_tab", group = "pvp", label = "PvP tab", via = "pn", kind = "onoff",
    cmd = "pvp tab", slash = "/pnotes pvp tab on|off", key = "pvpToggles.tab", def = true,
    also = { "/pnotes pvp" }, -- "/pnotes pvp on|off" is the same switch as "/pnotes pvp tab on|off"
    help = "Shows the PvP tab (gear, best in slot, talent grids, and ranks). Turn it off to hide the tab. "
      .. "If you also turn off Gear, BiS, Talents, and Ranks, the tab hides until you turn one back on here. Default: on." },
  { id = "pvp_gear", group = "pvp", label = "PvP: Gear view", via = "pn", kind = "onoff",
    cmd = "pvp gear", slash = "/pnotes pvp gear on|off", key = "pvpToggles.viewGear", def = true,
    help = "The Gear view on the PvP tab: blue Premier pieces, Emboldened Seals, rank rewards, and battleground gear. Default: on." },
  { id = "pvp_bis", group = "pvp", label = "PvP: BiS view", via = "pn", kind = "onoff",
    cmd = "pvp bis", slash = "/pnotes pvp bis on|off", key = "pvpToggles.viewBis", def = true,
    help = "The BiS view on the PvP tab: end-game and just-dinged lists by class and spec. Default: on." },
  { id = "pvp_talents", group = "pvp", label = "PvP: Talents view", via = "pn", kind = "onoff",
    cmd = "pvp talents", slash = "/pnotes pvp talents on|off", key = "pvpToggles.viewTalents", def = true,
    help = "The Talents view on the PvP tab: the three in-game talent trees with picked/max ranks. Default: on." },
  { id = "pvp_ranks", group = "pvp", label = "PvP: Ranks view", via = "pn", kind = "onoff",
    cmd = "pvp ranks", slash = "/pnotes pvp ranks on|off", key = "pvpToggles.viewRanks", def = true,
    help = "The Ranks view on the PvP tab: the 14 ranks, titles, Rank Points, and rewards. Default: on." },
  { id = "pn_prof_mats", group = "profs", label = "Show crafting mats on Professions tab", via = "pn", kind = "onoff",
    cmd = "profs mats", slash = "/pnotes profs mats on|off", key = "profShowMats", def = true,
    help = "Lists the materials for each pattern on the Professions tab. Click the arrow on a pattern to open the list, with how many you have in your bags (green when you have enough, red when you do not). Bag counts hide in combat. Turn it off to show only the pattern name. Default: on." },
  { id = "pn_prof_matstip", group = "profs", label = "Show mats in tooltip", via = "pn", kind = "onoff",
    cmd = "profs matstip", slash = "/pnotes profs matstip on|off", key = "profMatsTip", def = true,
    help = "Adds a Mats line to the tooltip when you hover a pattern on the Professions tab. Patterns with no reagent data say Mats: not known yet. Turn it off for a shorter tooltip. Default: on." },
  { id = "diag_errors", group = "diag", label = "Error catcher (Errors tab)", via = "pn", kind = "onoff",
    cmd = "errors", slash = "/pnotes errors on|off", key = "errorLog.on", def = true,
    help = "Catches Lua errors, blocked actions, and Lua warnings from every addon and lists them on the Errors tab "
      .. "with the addon that caused them and how many times. While on, Blizzard's error popup stays hidden, "
      .. "and silent mode does not chain to earlier error handlers. "
      .. "Steps aside if !BugGrabber is loaded. Default: on." },
  { id = "diag_bglog", group = "diag", label = "BG log", via = "pn", kind = "onoff",
    cmd = "bglog", slash = "/pnotes bglog on|off", key = "bglog.on", def = false,
    help = "Records what the client returns for battleground Rank Points, so a wrong Rank Points total can be "
      .. "explained. Turn it on only when asked while chasing a BG Tracker bug, then /reload after a BG. Default: off." },
  { id = "diag_mininglog", group = "diag", label = "Mining log", via = "fmine", kind = "onoff",
    cmd = "log", slash = "/fmine log on|off", key = "mining.logEnabled", def = false,
    help = "Records each mining route build (ore, zone, number of stops) for bug reports. Default: off." },
}

local function walk(root, path)
  local t = root
  local parts = {}
  for p in tostring(path):gmatch("[^%.]+") do parts[#parts + 1] = p end
  for i = 1, #parts - 1 do
    if type(t) ~= "table" then return nil end
    t = t[parts[i]]
  end
  if type(t) ~= "table" then return nil end
  return t[parts[#parts]]
end
L.Walk = walk

-- The switch state from the saved value (same reading as the slash command's own status line).
function L.Get(e, root)
  local v = walk(root, e.key)
  if v == nil then v = e.def end
  if e.kind == "slider" then
    v = tonumber(v)
    if type(v) ~= "number" then v = e.def end
    return v
  end
  if e.kind == "choice" then
    return v
  end
  if e.onValue ~= nil then return v == e.onValue end
  if e.invert then return not v end
  return v and true or false
end

function L.GetNumber(e, root)
  local v = L.Get(e, root)
  return tonumber(v) or e.def
end

-- The slash text that sets the switch to `on` (nil when nothing needs to run).
function L.Command(e, on, current)
  if e.kind == "slider" then
    return nil
  end
  if e.kind == "choice" then
    return (e.cmd or "") .. " toggle"
  end
  if e.kind == "toggle" then
    if current == on then return nil end
    return e.cmd
  end
  local word
  if e.kind == "pair" then word = on and e.onWord or e.offWord else word = on and "on" or "off" end
  if e.cmd == "" then return word end
  return e.cmd .. " " .. word
end

-- Explanation and label lines wrapped to a width (measure(text) -> pixels).
function L.Wrap(text, width, measure)
  local out, cur = {}, ""
  for word in tostring(text or ""):gmatch("%S+") do
    local try = (cur == "") and word or (cur .. " " .. word)
    if cur ~= "" and measure(try) > width then
      out[#out + 1] = cur
      cur = word
    else
      cur = try
    end
  end
  if cur ~= "" then out[#out + 1] = cur end
  return out
end

L.LINE_H = 13
L.LABEL_H = 16
L.HEAD_H = 22
L.GAP = 8
L.INDENT = 22
L.GUTTER = 14
L.CHECK = 13

-- Layout plan in content coordinates (y down from the list top). Returns rows and the total height.
-- rows: { kind = "head"|"entry", y, h, ... }; an entry has check, label, slash and help rects.
function L.Plan(w, entries, groups, measure)
  local rows, y = {}, 0
  local inner = math.max(60, w - L.GUTTER)
  for gi = 1, #groups do
    local g = groups[gi]
    local any = false
    for i = 1, #entries do if entries[i].group == g.id then any = true break end end
    if any then
      rows[#rows + 1] = { kind = "head", id = g.id, title = g.title, x = 0, y = y, w = inner, h = L.HEAD_H }
      y = y + L.HEAD_H
      for i = 1, #entries do
        local e = entries[i]
        if e.group == g.id then
          local r = { kind = "entry", id = e.id, y = y }
          r.check = { x = 2, y = y + 2, w = L.CHECK, h = L.CHECK }
          local textX = L.INDENT
          local textW = math.max(40, inner - textX)
          local slashW = measure(e.slash) + 6
          local labelW = measure(e.label) + 4
          local ly = y
          r.label = { x = textX, y = ly, w = math.min(labelW, textW), h = L.LABEL_H }
          if labelW + 12 + slashW <= textW then
            r.slash = { x = textX + textW - slashW, y = ly, w = slashW, h = L.LABEL_H }
            ly = ly + L.LABEL_H
          else
            ly = ly + L.LABEL_H
            r.slash = { x = textX, y = ly, w = math.min(slashW, textW), h = L.LINE_H }
            ly = ly + L.LINE_H
          end
          r.lines = L.Wrap(e.help, textW, measure)
          r.help = { x = textX, y = ly + 1, w = textW, h = #r.lines * L.LINE_H }
          ly = ly + 1 + #r.lines * L.LINE_H
          if e.kind == "slider" then
            r.slider = { x = textX, y = ly + 2, w = math.min(180, textW), h = 14 }
            ly = ly + 20
          elseif e.kind == "choice" then
            r.choice = { x = textX, y = ly + 2, w = math.min(240, textW), h = 18 }
            ly = ly + 22
          end
          r.h = ly - y + L.GAP
          -- the whole entry is clickable on its label row
          r.hit = { x = 0, y = y, w = inner, h = L.LABEL_H + 2 }
          rows[#rows + 1] = r
          y = y + r.h
        end
      end
    end
  end
  return rows, y
end

L.INTRO = "Every switch here is the same setting as the slash command shown next to it: click the switch or "
  .. "type the command, and both show the change. Settings are saved for your account. "
  .. "Calculator gold options are in /pnotes questopts (or via the Calc panel's Gold options button)."
