# Notes 0.20.14

## 0.20.14 (2 Jan 2027): Keep my place when I close Notes

- Settings tab, first group: **Keep my place when I close Notes** (`/pnotes keepplace on|off`). Default: on.
- On: reopening Notes goes back to the tab you were on, with the Quests search, filters, selected quest and scroll where you left them, even after `/reload` or logging out. The note still opens at the top. Off: Notes opens on your note, and the Quests tab starts clean.
- A slash command or button that names a tab or quest still opens what it names. `/pnotes quest <text>` and opening a quest by id still start clean, then apply. Clear still empties the Quests tab.
- Version 0.20.14 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/keep_place_0214.lua`. Checksums: `ForeverPriceNotes_v0.20.14.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.13 (2 Jan 2027): Quests tab pickup and turn-in maps

- Quests tab: pickup and turn-in pins, and the map that opens for a quest, now use the correct zone map (for example Wetlands quests no longer open Blasted Lands).
- Version 0.20.13 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/quest_map_all.lua`. Checksums: `ForeverPriceNotes_v0.20.13.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.12 (2 Jan 2027): Quests Track in note dropdown

- The Quests detail **Track in note ▾** button opens a list of note tabs in Notes tab-bar order. A check mark means that tab already tracks the selected quest. Click a checked tab to untrack it there, or an unchecked tab to track it there.
- **New…** asks for a tab name with the same prompt as the Notes **+** button. A non-empty name creates the tab and tracks the quest in it. Cancel, Escape, and an empty name do nothing. Quests stays open.
- The button label is **Track in note ▾**, **Tracked in \<name\> ▾**, or **Tracked in N notes ▾**. Long names end in **...**; hover for the full text. The tooltip says to pick a note, and that checked notes already track the quest. **New…** tracks the quest that was selected when **New…** was clicked. Escape closes the dropdown first, then Notes.
- Version 0.20.12 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/quest_track_dropdown_0212.lua`. Checksums: `ForeverPriceNotes_v0.20.12.FILES.SHA256SUMS`. Mockups: `docs/mockups/0.20.12/`. Not installed or checked in game yet.

## 0.20.11 (1 Jan 2027): Copy chat drag-select on Forever 1.60.1

- Click-dragging across a line in the Copy chat box highlights the text again. The box no longer resizes every frame on Forever 1.60.1, and a fast drag keeps the press anchor.
- If the client lays the text out taller than the measured height, the scroll child grows so the last line can still be scrolled into view.
- `/pnotes chatcopylog on|off|clear` is an opt-in diagnostic. It is off by default, caps the log, and never stores chat text. `/pnotes chatcopylog` prints the kept entries even when logging is off.
- Version 0.20.11 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/chat_copy/`. Checksums: `ForeverPriceNotes_v0.20.11.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.10 (31 Dec 2026): Explorer Forever coordinates and texture fallback

- Explorer arrow now points at the real Forever location of each unexplored area (Eastern Plaguelands was up to ~1,200 yards off); explored detection fallback now matches Forever's redrawn map art.
- Version 0.20.10 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/explorer_coords_02010.lua`. Checksums: `ForeverPriceNotes_v0.20.10.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.9 (31 Dec 2026): Travel Arrow button tooltips stay off the arrow

- Hovering `<`, `>`, Stop, or the close button on the Travel Arrow shows a tooltip below the arrow, so the chevron, the label, and the yards line stay visible. Placement tries below, then above, then left, then right, and uses the first fit that stays on screen without covering the arrow. If none fits, it uses the on-screen placement that overlaps the arrow the least. `/wayp size` is included in that check.
- The `<` tip is `Previous unexplored area`. The `>` tip is `Next unexplored area`. The `<` and `>` buttons still work in combat.
- Version 0.20.9 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/arrow_tooltip_0209.lua`. Checksums: `ForeverPriceNotes_v0.20.9.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.8 (30 Dec 2026): Quest search, group titles, Dungeon chip, data-addon load messages

- Search matches a group's displayed title (zone, dungeon, raid, wing) and lists every quest in that group that passes the other active filters, including Repeatable, Daily, Event, and Can't do. Title and id matches still work. Searching `deadmines` lists all 6 Deadmines quests (`z=1581`: 168, 92753, 214, 167, 2040, 166) plus 92819 under Westfall as a title match.
- While a search is active, each group header shows the matching quest count, including a closed wing, for example `The Deadmines (6)`. With no search the header keeps done/total. `Quests (N)` is the unique match count. The search footer says `N rows` for the quest rows listed.
- A group title matches only at the start of a word, and only once the query is at least 3 letters. Quest names still match inside a word.
- Group titles sort ignoring a leading `The `. The displayed title is unchanged, so The Deadmines sorts under D.
- While the Dungeon chip is on, dungeon-typed quests list only under their dungeon group, not again under the giver's open-world zone.
- No two groups share a displayed title, and titles never show a raw area id. Unnamed areas merge into one `Unknown zone` group. When the baked names differ, the header adds a readable distinguisher: area 133 shows `Gnomeregan (New Tinkertown Old)`.
- Search trims spaces and ignores case, apostrophes, and punctuation. A leading `The ` is stripped from the query only, so `the` still matches The Deadmines and `the deadmines` matches Deadmines. A query that is only spaces or punctuation is no search. `ahnqiraj`, `ahn'qiraj`, and `ahn qiraj` find Ahn'Qiraj. `vancleef`, `van cleef`, and `VanCleef` match. Common accents fold to plain letters. `dire maul north` finds Dire Maul: North. A chain starter that does not match the query is not listed.
- Every data-addon load (Reward, Spawn, Quest, BIS, Enchant, PvP, Prof, ProfMats, Tier) captures `LoadAddOn`'s reason and, when present, `C_AddOns.GetAddOnEnableState` / `GetAddOnEnableState`. A turned-off addon says to enable it in the AddOns list at character select, then log out and back in. Only a missing folder says the folder is missing. Corrupt, wrong interface version, and dependency failures have their own messages. Combat keeps the combat message. The Missing rewards row uses that real error: a turned-off Reward DB reads `Missing rewards (Reward DB turned off)`, and `load out of combat` appears only when `InCombatLockdown()` is true.
- The Explorer waypoint arrow's `<` and `>` buttons stay clickable in combat. The arrow body, the close button, and Stop stay click-through in combat. Those cycle clicks do not drag the arrow or call a protected API.
- Auction House exact search matches a quoted name that starts with `The` and keeps spaces, so `LinenCloth` does not match `Linen Cloth`. Out of combat, Quests tab load lines show the real data-addon error. `!item` uses that same Reward DB error, including a missing folder.
- Quest World folds each spawn name on first use. Prefix hits, including names that start with `The `, rank before the result cap. `the black` shows `The Black Anvil` first at limits 6 and 8.
- Version 0.20.8 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/quests_0208.lua`. Checksums: `ForeverPriceNotes_v0.20.8.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.7 (28 Dec 2026): Mining minimap hollow nodes, opacity, route direction, Prev

- Mining minimap route nodes are hollow gold outlines with a transparent center, so WoW's gold Find Minerals blip stays visible. Route lines stop at the outline. World map and Notes map visuals are unchanged.
- `ForeverPriceNotesDB.mining.minimapAlpha` (default 0.6) sets minimap line and outline opacity. Change it in Mining Options, Settings, `/fmine minialpha <0.1-1>`, or `/pnotes mining minialpha <0.1-1>`.
- `ForeverPriceNotesDB.mining.direction` is `cw` or `ccw` only after you pick. Until then each route keeps its own north-up order. Toggle it next to Route on, in Settings, or with `/fmine dir cw|ccw|toggle`.
- The mining arrow shows **< Prev** and **Next >** on a row below the chevron. `/fmine arrow prev` steps back. Prev and Next follow the chosen direction.
- Mount Hyjal presets and open roads keep one numbering, starting at Tainted Foothills. `ForeverPriceNotesDB.mining.roadCount` is `up` or `down` (default `up`). On a road the direction control shows Count: Up or Count: Down. `/fmine count up|down|toggle`. Zone loops still use Clockwise and Counterclockwise.
- Version 0.20.7 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/mining_0207.lua`. Checksums: `ForeverPriceNotes_v0.20.7.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.6 (27 Dec 2026): World Map Explorer button visibility

- The World Map **Explorer** button now draws above `WorldMapFrame` and its `MapCanvas` layers. Windowed and `DIALOG` maps use strata `DIALOG` and frame level at least 500. Fullscreen maps use `FULLSCREEN_DIALOG` and level at least 5000. A `TOOLTIP` map keeps the button on `TOOLTIP`.
- The button stays parented to `UIParent`. `WorldMapFrame` `OnSizeChanged` re-places it when the map toggles between windowed and maximized while already open, then once more on the next drawn frame.
- The button sits at `(12, 32)` from the World Map bottom-left so it clears the `Player:` coordinates line.
- Version 0.20.6 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/notes_0206.lua`. Checksums: `ForeverPriceNotes_v0.20.6.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.5 (27 Dec 2026): Explorer Legacy Point way-arrow guide

- In any Explore Azeroth zone (43 zones, 549 subzones across Eastern Kingdoms and Kalimdor, including Mount Hyjal and Shen'dralas), **Explorer** guides the player to each remaining unexplored subzone on the Travel Arrow, nearest-first, and auto-advances as each subzone is discovered.
- Completion is read from `GetAchievementCriteriaInfo` (`assetID` = `WorldMapOverlay.ID`). If criteria are unavailable, `C_MapExplorationInfo.GetExploredMapTextures` is the fallback.
- The Map tab coord bar and a taint-safe World Map overlay button toggle Explorer. `/pnotes explore` and `/notes explore` toggle the current zone; `/pnotes explore stop` stops it.
- While Explorer is on, the Travel Arrow shows the subzone label, Prev / Next / Stop, and does not auto-clear at 10 yards. Typing a waypoint leaves Explorer mode. The `<` and `>` buttons still work in combat.
- Copy chat no longer goes blank when ChatFrame history contains Battle.net presence lines that `EditBox:SetText` silently rejects. Those lines become `[protected Battle.net line]`, and the status bar counts them as `N protected`.
- Version 0.20.5 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/notes_0205.lua`. Checksums: `ForeverPriceNotes_v0.20.5.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.4 (27 Dec 2026): Track mats overlay scroll, EditBox hide, scroll restore

- Track mats no longer blanks the lower pane when the note is scrolled. The notes ScrollFrame now uses a plain Frame as its scroll child, and the EditBox and overlay are siblings on that Frame so the ScrollFrame clips the viewport.
- Turning Track mats On hides the EditBox with alpha 0, so its text no longer bleeds through at a different scroll offset. Clicking the note still focuses the EditBox, hides the overlay, and restores alpha 1. Opening or toggling Track mats never auto-focuses the box.
- Toggling Track mats keeps the current vertical scroll offset, including after the next-frame overlay remeasure, clamped to the valid scroll range.
- Overlay line 1 uses the same text insets as the EditBox and stays below the Track mats button row.
- Version 0.20.4 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/notes_0204.lua`. Checksums: `ForeverPriceNotes_v0.20.4.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.3 (27 Dec 2026): mining minimap crash, rotating minimap, arrow Next >, Mount Hyjal roads

- Minimap route dots and lines use a dense pool, and `HideMiniKids()` skips a missing kid, so a partial visible route no longer errors with `attempt to index field '?' (a nil value)`.
- `Map.ZoneSize` returns East-West then North-South yards. Rotating the minimap keeps the route on the terrain.
- The mining arrow HUD has a **Next >** button (68 x 26). Left-click goes to the next stop. Right-click goes back one stop. The click works while the arrow is locked. In combat the button dims and ignores the mouse.
- Mount Hyjal with Heavy Thorium and/or Rich Thorium uses a real-road preset. **Full Zone** is 116 open stops from Tainted Foothills to Summit of Eternity, with no closing line across the mountain wall. **South & West** is a 63-stop closed loop. The toggle appears on the Mining tab only for Mount Hyjal and is saved. Other zones keep the existing loop.
- Version 0.20.3 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/mining_0203.lua`. Checksums: `ForeverPriceNotes_v0.20.3.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.2 (26 Dec 2026): Track mats Off label, selection while tracking, right-click highlight

- Track mats Off labels the button `Track mats: Off`. The layout helper treats `"off"` as Off.
- Highlighting lines while Track mats is already On or Sel tracks that selection. Track mats turns Off only when there is no current selection.
- Right-clicking highlighted note text keeps the highlight and opens the Notes menu with Track mats (selection) enabled. A plain left-click still clears the selection.
- Version 0.20.2 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/notes_0202.lua`. Checksums: `ForeverPriceNotes_v0.20.2.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.1 (26 Dec 2026): profession-link hover, Track mats scroll, selective Track mats

- Hovering a shifted profession link (`trade:` / `[Enchanting]`) shows "Profession link" / "Click to open" and does not call `GameTooltip:SetHyperlink`, so the TradeSkill window stays closed until the link is clicked. `item:`, `spell:`, `enchant:`, `quest:`, `achievement:`, `talent:`, and `glyph:` still use `SetHyperlink`. Location (`fpnmap:`) hover is unchanged.
- Track mats shows the overlay before measuring, anchors overlay text at TOPLEFT only, uses a line-count floor when `GetStringHeight` is 0, and remeasures once on the next frame. After the note EditBox resizes, the scroll child rect and scroll bar refresh so the last overlay line is reachable. Turning Track mats Off shrinks the note and clamps the scroll.
- Select lines in the note, then click **Track mats** or choose **Track mats (selection)** to color only those lines. The button reads `Track mats: Sel`. **Track all mats** tracks the whole note. Saved `tab.text` is never rewritten.
- Version 0.20.1 in the TOC and Logic.lua (`ns.VERSION`). Targeted tests: `tests/notes_0201.lua`. Checksums: `ForeverPriceNotes_v0.20.1.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.0 (25 Dec 2026): PR A UI and safety, PR B runtime efficiency

- Settings tab groups reordered most-used first; all 60 switches and slash commands stay.
- Calc Gold options button opens Quest options. Closing the Notes window clears note and calculator focus.
- Window restore clamps to the screen. Minimap menu adds Quests, BIS, Mining route, Errors, and Settings.
- QuestDB and SpawnDB load once a few seconds after entering the world, out of combat and outside instances, when a quest map, minimap, or tracker layer is on. Ticks and tooltips never call LoadAddOn.
- Quest minimap pins skip work when scalars are unchanged. Kill tracker hot events run only with rows. Mining minimap idle ticks hide kids once.
- Version 0.20.0 in the TOC and Logic.lua (ns.VERSION). Targeted tests: `tests/ui_safety_0200.lua`, `tests/minimap_menu_0200.lua`, `tests/speed_0200.lua`. Checksums: ForeverPriceNotes_v0.20.0.FILES.SHA256SUMS. Not installed or checked in game yet.

## 0.19.8 (25 Dec 2026): PvP tab scroll bars no longer call SetVerticalScroll on the panel

- Opening the PvP tab no longer errors with `attempt to call a nil value` in `SecureScrollTemplates.lua`. The list and talent-grid bars replace `UIPanelScrollBarTemplate`'s default `OnValueChanged` before `SetMinMaxValues` or `SetValue`.
- Other `UIPanelScrollBarTemplate` sliders whose parent is a plain Frame now attach their custom handler before `SetMinMaxValues` as well.
- Version 0.19.8 in the TOC and Logic.lua (ns.VERSION). Targeted tests: `tests/pvp_scroll_0198.lua`. Checksums: ForeverPriceNotes_v0.19.8.FILES.SHA256SUMS. Not installed or checked in game yet.

## 0.19.7 (24 Dec 2026): combat hover inspect no longer calls restricted APIs

- Hovering a friendly player in combat no longer calls `CheckInteractDistance`, `CanInspect`, or `NotifyInspect`. Cached item levels still show on the tooltip.
- Version 0.19.7 in the TOC and Logic.lua (ns.VERSION). Targeted tests: `tests/ilvl_inspect_0195.lua`. Checksums: ForeverPriceNotes_v0.19.7.FILES.SHA256SUMS. Not installed or checked in game yet.

## 0.19.6 (24 Dec 2026): item level on gear tooltips, slot icons, and bags

- Hovering a gear item adds `Item Level XX` unless the tooltip already has an Item Level line.
- Character sheet and Inspect slot icons, and bag buttons, show each equipped or bagged gear item's item level.
- `/pnotes ilvl itemtooltip on|off`, `/pnotes ilvl slots on|off`, `/pnotes ilvl bags on|off` (on while item level is on).
- Version 0.19.6 in the TOC and Logic.lua (ns.VERSION). Targeted tests: `tests/ilvl_items_0196.lua`. Checksums: ForeverPriceNotes_v0.19.6.FILES.SHA256SUMS. Not installed or checked in game yet.

## 0.19.5 (23 Dec 2026): item level on Inspect and player hover tooltips

- The Inspect window shows the other player's average item level under their level line, with the same counting as your character sheet.
- Hovering a player adds `Item Level XX.X` to the tooltip. Your own tooltip is counted from your gear. Other players are inspected in the background when it is safe, then remembered for a few minutes.
- `/pnotes ilvl inspect on|off` and `/pnotes ilvl tooltip on|off` (on while item level is on). Existing `/pnotes ilvl` commands stay.
- Version 0.19.5 in the TOC and Logic.lua (ns.VERSION). Targeted tests: `tests/ilvl_inspect_0195.lua`. Checksums: ForeverPriceNotes_v0.19.5.FILES.SHA256SUMS. Not installed or checked in game yet.

## 0.19.4 (23 Dec 2026): Errors tab, BG Tracker record editor, and Quest tab QuestieDB 1.1.16 rebuild

- **Errors tab.** A new fixed **Errors** tab, left of PvP, lists Lua errors, blocked actions (ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN), and Lua warnings caught by Notes. Each row shows the addon that caused it, how many times it happened (x42), and the time. Clicking a row shows the full message and stack trace in a read-only box that can be selected and copied with Cmd+C (**Copy** selects all).
- Header: **Session** / **All**, an **Addon** filter (click for the next addon, right-click for the previous), **Capture: On/Off**, **Clear**, and **Copy**.
- The tab reads **Errors (N)** in red when N errors were caught this session.
- Capture chains seterrorhandler and steps aside when !BugGrabber is loaded. Every value from the game is checked with issecretvalue and read inside pcall. Repeats are merged, capture pauses for 3 seconds after more than 20 errors in one second (one notice), and up to 100 errors are kept in ForeverPriceNotesDB.errorLog after /reload (saved on PLAYER_LOGOUT, Clear, and Init).
- /pnotes errors opens the tab; /pnotes errors clear, /pnotes errors on|off. The Settings tab has an **Error catcher (Errors tab)** switch under Diagnostic logs.
- **Alerts.** When a new error is caught while the Errors tab is closed, a red dot shows on the Notes minimap button and one chat line "Notes: <<check error log>>" is printed. Both reset when the Errors tab opens or the log is cleared. An error caught before the minimap button exists shows the dot once the button is built.
- Settings tab: added a **BG log** switch (/pnotes bglog on|off), and the **PvP tab** switch now also matches /pnotes pvp on|off. Cleared 6 luacheck warnings that were already in 0.19.3 (no behavior change).
- Version 0.19.4 in the TOC and Logic.lua (ns.VERSION). Checksums: ForeverPriceNotes_v0.19.4.FILES.SHA256SUMS. Not installed or checked in game yet.
- Review fixes: closed-window alerts, detail box text and stack height, Addon filter label at 480 px, !BugGrabber handler restore, logout save, Capture: Off early errors, and ErrorLog TOC load order.
- **BG Tracker validated record editor.** Right-click the Notes minimap button and choose **Edit BG Tracker...** to open a per-BG edit popup, or use `/pnotes bgtracker set <wsg|ab|ds> <wins> <losses>` (`/pnotes bg set` works too). Wins and losses save only when they match today's recorded Rank Points: 100/25 normally, 150/35 for the active Call to Arms BG. On a Tuesday Call to Arms changeover day, the BG that joined or left Call to Arms accepts any 150/35 and 100/25 split that matches. Live W/L/RP validation runs in the popup. The editor refuses mismatches, negatives, non-whole numbers, empty values, and Alterac Valley.
- **Quest tab QuestieDB 1.1.16 DB rebuild.** QuestDB 0.4.2 now has 6,150 quests (+66 new) and 59 factions, including The Watchers. SpawnDB 0.1.1, RewardDB 0.4.3, MobNames, and RepLogic were rebuilt with it. 137 dropped start/end locations and 12 NPCs were preserved, 12 spawnless Outland chests are hidden from `!item`, and Davil's Libram was restored.

## 0.19.3 (21 Dec 2026): AH Level column matches Forever skill and required level

- AH tab Level column follows Forever 1.60.1: **Level** (`minLevel`) for Weapons, Armor, Consumables, and All; **Skill** (profession skill, with `minLevel` fallback for class books) under Recipes and every Recipe subcategory.
- Recipe skill comes from `C_TooltipInfo.GetItemByID` in the chunked hydration pass. Min/Max filters accept 0 to 300.
- Version 0.19.3 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/ah_level_0193.lua`.

## 0.19.2 (21 Dec 2026): all-zone ore linking and terrain routes

- Linked ores on the Mining tab (`[ ]` / `[x]`), saved in `ForeverPriceNotesDB.mining.oreIds`, with `db.oreId` kept as the primary ore.
- Mount Hyjal ridge barriers and per-zone blocked legs from the numbered-stop right-click menu.
- Version 0.19.2 in the TOC and `Logic.lua` (`ns.VERSION`).

## 0.19.1 (19 Dec 2026): minimap menu click fix

- Clicking "BG Tracker: On" / "BG Tracker: Off" in the Notes minimap right-click menu now toggles BG Tracker. A mouse-down on the menu or a menu row no longer hides the menu before the row click. Outside clicks still close the menu.
- Version 0.19.1 in the TOC and `Logic.lua` (`ns.VERSION`).

## 0.19.0 (19 Dec 2026): BG Tracker daily W-L record and Call to Arms highlight

- **Daily W-L record.** Each BG Tracker row now shows today's wins and losses: `WSG: 7-0, 740 Rank`, `AB: 5-2, 640 Rank`, `DS: 1-1, 140 Rank`, and `Total: 13-3, 1,520 Rank` (Tim's approved mockup). Rank Points of 1,000 or more use a thousands comma, as in the mockup.
- A win is counted when the winner is your faction. A loss is counted when the winner is the other faction (0 or 1). A draw or no winner (255 or any other value) counts neither. Alterac Valley and other battlegrounds are still never counted. The same once-per-match guard as wins applies, so a reload does not count a loss twice.
- Saved rows from 0.18.0 have no `losses`; they load with 0 losses and keep their wins and Rank Points. The daily reset (server reset, 10:00 EST) and `/pnotes bgtracker reset` clear wins, losses and Rank Points. Counts stay per character.
- **Call to Arms highlight (Option A).** The row of the battleground whose Call to Arms week is running is drawn bold green (color 0.18, 1.0, 0.36, outlined, with the drop shadow). The other rows stay normal white, so when the week changes on Tuesday at 08:00 realm time the old row goes back to white and the new one turns bold green. No `(CtA)` tag.
- Source 1, the game calendar: `C_Calendar.OpenCalendar()` is asked once per session for calendar data (the same data request Blizzard's calendar and guild news frames make; it does not open the calendar window), again when the realm date changes (at most 8 times a session). Today's events are read with `C_Calendar.GetNumDayEvents` / `GetDayEvent`, using the month offset between the selected calendar month (`GetMonthInfo(0)`) and today's realm date (`C_DateAndTime.GetCurrentCalendarTime()`). Before the calendar window is opened, that selected month is November 2004, so the offset can be large; the addon never changes the viewed month. `OpenCalendar()` is asked again on the first `PLAYER_ENTERING_WORLD`, because a request during the loading screen may not return. Only events whose readable `calendarType` is `HOLIDAY` are used; player and guild events are skipped even if the title mentions Call to Arms. Titles containing "Call to Arms" and Warsong, Arathi or Darkspear name the battleground. On the Tuesday changeover day, an `END` entry counts until its end time and a `START` entry from its start time; `ONGOING` counts in between. The calendar is read again on `CALENDAR_UPDATE_EVENT_LIST`, on entering the world, and on each refresh. A timer refreshes the tracker about a minute after each Tuesday 08:00 realm-time changeover, or a minute after the active calendar entry's end time when that comes first.
- Source 2, fallback schedule, used whenever the calendar has no currently active Call to Arms entry for WSG, AB or DS (including when entries were returned but none is active now): the Forever client schedule (ForeverDB, client Holidays table, build 1.60.1.71542): Darkspear Islands from Tue 21 Apr 2026 08:00, Arathi Basin from Tue 28 Apr 2026 08:00, Warsong Gulch from Tue 5 May 2026 08:00 realm time, each 7 days, repeating every 21 days. This gives AB for Dec 15 08:00 to Dec 22 08:00, WSG for Dec 22 to Dec 29, and DS for Dec 29 to Jan 5. If realm time cannot be read, no row is highlighted.
- The `/pnotes bglog` snapshot lines now include `cta=<BG>/<calendar|schedule> (<why>)`, and match lines include `outcome=win|loss|draw`.
- Not yet confirmed in game: that `C_Calendar.OpenCalendar()` fills the day events without the calendar window ever being opened, the exact `sequenceType` values Forever sends for Call to Arms entries, and that `GetCurrentCalendarTime()` is realm time on Tim's realm.
- Version 0.19.0 in the TOC and `Logic.lua` (`ns.VERSION`). Tests: `tests/bg_tracker/bg_tracker_sim.lua` (0.18.0 row checks updated to the W-L format, plus W-L, draw, legacy, reset, comma, fallback schedule, calendar changeover, secret title, month offset, styling and off-registration checks) with new red mutants in `tests/bg_tracker/bg_tracker_check.py`.
- The version shows as "Notes 0.19.0".

## 0.18.0 (19 Dec 2026): daily BG Tracker

- New Questie-style floating **BG Tracker**: frameless text on the screen with a gold "BG Tracker" header and one line per ranked battleground, in the form `WSG: 1, 150 Rank`, plus `AB`, `DS` (Darkspear Islands), a thin divider and a gold `Total` line. Only WSG, AB and DS are counted or shown. Alterac Valley and any other battleground are never shown and never counted (Tim, 19 Dec 2026: "AV is not to be counted", "WSG AB DS").
- Counts today's wins (when the match ends and your side won) and today's Rank Points (the change in your Rank Points season total, major faction 2800) for each battleground. Losses add their Rank Points too.
- A reload inside a finished battleground does not count the win twice. Counts reset at the server daily reset and survive /reload and logout.
- Drag it anywhere with the left mouse button. It shows a faint dark tint and gold edge only while the mouse is over it. `/pnotes bgtracker lock` stops dragging and lets clicks pass through; it is also click-through in combat.
- On/off from the Settings tab ("BG Tracker", "BG Tracker locked in place") or `/pnotes bgtracker [on|off|lock|unlock|reset|resetpos|cap [<n>|reset]]`. `reset` clears today's counts; `resetpos` moves it back to its starting spot. Off hides it and unregisters its events.
- **Right-click the Notes minimap button** opens a small menu with **BG Tracker: On** or **BG Tracker: Off** (the current state; click it to switch) and **Hide minimap button** (what right-click did before). The BG Tracker choice uses the same toggle as `/pnotes bgtracker`. The menu closes after a choice, on a second right-click, on a click outside, or with Escape. Left-click still opens or closes notes; Shift+click still opens Gold sessions. The button tooltip says "Right-click: menu (BG Tracker on/off)".
- Fixes after Claude's review of PR #6: counts and the Rank Points baseline are kept per character; Rank Points that arrive while loading into the next battleground go to the battleground they came from; turning the tracker off, or a login more than 15 minutes after the last Rank Points read, never credits a stale baseline; one Rank Points jump over 1,500 is ignored and logged.
- Fixes after Claude's round 2 review of PR #6: turning the tracker off inside a battleground no longer leaves that battleground open for later Rank Points; each character keeps one record even if its GUID is not readable at login; inside Alterac Valley or another battleground, delayed Rank Points go to the previous WSG, AB or DS only in its first 2 minutes and before its own match ends; one brief low Rank Points read is held instead of lowering the baseline.
- Fixes after Claude's round 3 review of PR #6 (Tim: "i want it all fixed"): leaving Alterac Valley or another untracked battleground now forgets the previous WSG, AB or DS, so a reward paid on leaving it or just after is no longer credited to that WSG, AB or DS; after a low Rank Points read that stays low past the 1-second recheck, the total from before the drop is remembered and only Rank Points above it are credited, so a low read lasting more than a second no longer overcounts when the true total returns (entering a new WSG, AB or DS starts fresh); new `/pnotes bgtracker cap` shows the Rank Points jump cap, `/pnotes bgtracker cap <n>` sets it, and `/pnotes bgtracker cap reset` (or `default`) restores the 1,500 default.
- Limits: Rank Points from a WSG, AB or DS match that arrive within 15 minutes of leaving it are credited to that battleground, including while you are inside Alterac Valley or another battleground during its first 2 minutes and before its match ends (not after you leave that other battleground); Rank Points from any other source in that 15-minute window are also credited to it. A disconnect that lasts past the end of a match and puts you outside cannot count that win. If the server daily reset time cannot be read, the day changes at local midnight instead.
- `/pnotes bglog on|off|clear`: read-only diagnostic log of battleground and Rank Point events, for checking exact timing in game.
- New files: `ForeverPriceNotes/BGTrackerLogic.lua`, `ForeverPriceNotes/BGTracker.lua`. Tests: `python3 tests/bg_tracker/bg_tracker_check.py ForeverPriceNotes`.
- The version shows as "Notes 0.18.0".

## 0.17.0 (18 Dec 2026): copy chat

- **Chat** button on the Notes title bar, left of Share (notes view only). It opens the Copy chat popup with the most recent chat lines (up to 200) in a text box you can select in. **Select All**, then Cmd+C (Mac) or Ctrl+C, copies them. There is no Copy button because addons cannot use the clipboard.
- **Insert into note** inserts the selected text, or all of it, at the cursor in the current note. **Insert line** inserts the line the cursor is on. Nothing is inserted unless the note box holds the note it was loaded from.
- **Links: Plain** removes color and link codes for pasting outside WoW. **Links: Keep** keeps links and colors for the note. Battle.net names (`|K...|k`) show as `?` in Plain mode.
- Lines are read from the currently selected chat tab (General by default). If that cannot be read, Notes uses chat lines it captured since login. Hidden (secret) lines show as "[hidden chat line]".
- The version shows as "Notes 0.17.0".


## 0.16.0 (12 Dec 2026): crafting materials and recipe sources

**New on the Professions tab:**

- Each pattern can show its materials. Click the arrow on the row to open the list. A line has the icon, the count the pattern needs, and how many you have in your bags. Green means you have enough. Red means you do not. The bag count hides while you are in combat.
- The tooltip on a pattern adds a Mats line. If the reagents are not known yet, it says so.
- Settings has "Show crafting mats on Professions tab" and "Show mats in tooltip". Both are on until you turn them off. `/pnotes profs mats on|off` and `/pnotes profs matstip on|off` are the same switches. Turning one off does not open the window.
- The material list loads out of combat. If you open Professions during combat, it loads when combat ends, as long as that tab is still the one on screen.
- When you have that profession window open, its reagent list replaces the saved one for those patterns. Counts are for one craft. Of 2,296 recipes, 2,058 are saved; the other 238 (207 conflicts, 3 client-only, 27 with no data, and Comprehension "Study") fill in from that window.

The version shows as "Notes 0.16.0".

# Notes 0.15.0

## 0.15.0 (12 Dec 2026): PvP tab

**New: PvP tab** (gear for each faction, best in slot by class and spec, talent trees, and the 14 ranks).

- The tab sits to the left of Tier. `/pnotes pvp` opens it. Customize, or Settings, can turn the tab and each view off. If they are all off, the tab hides and `/pnotes pvp` tells you where to turn it back on.
- Talents uses the three in-game trees. Each talent shows its icon, its name, and a rank such as 5/5, 1/3, or 0/5.
- The PvP data addon does not load while you are in combat. If you open the tab in combat, it loads when combat ends.

The version shows as "Notes 0.15.0".

# Notes 0.14.3

## 0.14.3 (12 Dec 2026): audit fixes

**Fixed:**
- Quest, reward, spawn, and BiS data do not load while you are in combat. A failed or secret combat check counts as in combat.
- The player dot on the notes map is moved only when you move or turn.
- World-map pins update only while the world map is open.
- The More tab list scrolls inside its menu and opens upward when the button is near the bottom of the screen.
- Dragging the item level line ignores a secret cursor.
- Whisper, Party, and Guild under a chat item link show on the next frame, and not in combat.
- Tier lines say "The raids open Dec 9, 2026." only before that date.
- Share says "Canceled".

The version shows as "Notes 0.14.3".

# Notes 0.14.2

## 0.14.2 (9 Dec 2026): the tab menu closes after Move left / Move right

**Fixed (Tim, in game, 9 Dec 2026 19:38 EST):**
- **Right-click a tab, Move left / Move right:** the tab moves and the right-click menu now closes. In 0.14.0-0.14.1 the menu opened again on the moved tab. To move a tab several places, right-click it again, or drag it. Rename and Delete already closed the menu.
- **Enchant panel size:** no change. The enchant panel has no resize grip of its own. It takes its size from the Gear Plan area when it opens: as wide as that area (up to 360 px) and as tall as that area (up to 440 px). To see it narrow, turn **Map: On**, drag the divider so the map is as wide as it goes, shrink the Notes window to its smallest, and then open the enchant panel.

The version shows as "Notes 0.14.2".

# Notes 0.14.1

## 0.14.1 (9 Dec 2026): the "AH prices as of" line in the enchant panel

**Fixed (Claude's review of 0.14.0, should-fix):**
- Enchant panel: the "AH prices as of ... (Xh ago)" line is now the first line of the info box under the Spec / Calc mats row. In 0.14.0 it was the last line, and in a narrow panel the box's 64 px cap cut it off. When Forever AH Prices is not loaded, the "Forever AH Prices is not loaded" line takes that first place instead. The detail under the list still repeats the as-of line under Total, as before.

The version shows as "Notes 0.14.1".

# Notes 0.14.0

## 0.14.0 (9 Dec 2026): rearrange your note tabs, and the fixes from Claude's 0.13.1 review

**New: your note tabs can be rearranged** (Tim, 9 Dec 2026, 17:25 EST).
- **Drag a tab** to a new place. Press on the tab, move the mouse a few pixels, and a gold marker shows where it will land (between two tabs, on any tab row). Let go to drop it there. Let go away from the tab rows, or on the tab's own place, and nothing changes. A plain click still just opens the tab.
- **Right-click a tab, Move left / Move right** moves it one place. (0.14.0-0.14.1: the menu opened again on the moved tab. Since 0.14.2 the menu closes after the move.) The first tab says "Move left (first)" and the last says "Move right (last)".
- The order is saved with your tabs and survives /reload and a restart. Nothing is migrated: your tabs, their text, links, tracked quests and map pins are untouched, and a save from an older version starts in the order your tabs already had.
- The built-in tabs (Sessions, Quests, Mining, AH, Prof, Settings, Gear Plan, Tier) stay where they are: they are not tabs you made, they sit on the right of the window, and the ones that do not fit go into More... as before.
- Nothing here is protected by the game, so it works in and out of combat.
- A note tab that sits in the "More" list (when the window is too narrow for all your tabs) cannot be dragged. Open it from the list (it then shows in the tab row), and drag it or use Move left / Move right there.

**Fixed (Claude's review of 0.13.1):**
- Enchant panel: the info lines no longer run over the top of the list in a narrow panel. The box is as tall as its wrapped text (up to 64 px); anything longer is cut off there, and the Spec button's tooltip lists every note in full.
- Enchant panel: the Calc mats button label stays on one line, and the button is sized to it (about 70 px). In a very narrow panel it reads "Mats".
- Escape in the Gear Plan enchant panel: with no note box focused and the enchant panel open, the first Escape closes the panel and its menus, and the second Escape closes the Notes window. (0.13.1 said that, but the game's Escape handler closes every listed window in one press, so Notes closed with the panel.) While the panel is open the Notes window steps out of the Escape list, and it goes back whenever the panel closes (Escape, the x button, closing Notes, changing tab). With a note box focused, Escape works as before: menu, then panel, then it clears focus.
- The TierDB data file now carries the release number (it still said 0.13.0 in 0.13.1).
- Deleting a tab no longer leaves a stale second copy of the old last tab in the tab row (found while testing tab reordering; it was in 0.13.1 and older).

The version shows as "Notes 0.14.0".

# Notes 0.13.1

## 0.13.1 (9 Dec 2026): fixes and two additions after Claude's 0.13.0 review

- With a note box focused, Escape closes the enchant spec menu, then the enchant panel (one per press). (With no box focused 0.13.1 was meant to close the panel before Notes, but it did not; 0.14.0 does, see above.)
- The enchant spec menu closes on a click outside it (GLOBAL_MOUSE_DOWN only while shown).
- The enchant detail area scrolls, so a 9-10 line detail is reachable in the smallest (160 px) panel.
- New: an **Enchants** button on the Gear Plan toggle row opens the enchant panel with a slot list at the top. The E buttons on the slots stay a shortcut.
- New: **Calc mats** in the enchant panel writes a marked block into the current note, in the same format and with the same markers as the recipe Calc mats.
- Whisper replies that cannot answer (!price / !item) no longer start with "Notes:".

# Notes 0.13.0

## 0.13.0 (9 Dec 2026): enchant lists on the Gear Plan slots; the rest of the visible name is Notes

New: every Gear Plan slot that takes an enchant (Head, Neck, Shoulder, Back, Chest, Wrist, Hands, Legs, Feet, Main Hand, Off Hand, Ranged) has a small **E** button next to the x. It opens the enchant list for that slot:

- Every enchant for the slot, including quest rewards, Arcanums, Mantles of the Dawn, armor kits (they share the slot's enchant), scopes and weapon oils (Main Hand, casters and healers). Best first for the chosen spec, regardless of price. Procs (Crusader, Insight, ...) are listed in their own group, not ranked. Enchants with no stat the spec values come next, and enchants whose only source is a raid that is not out yet are shown in gray at the bottom.
- **Spec**: the button at the top picks the class and spec (for example Holy Paladin). It starts on this character's spec and is saved per character.
- Each line shows the enchant, its stats (for example "Intellect +10") and a rough gold price from the AH data: "(12g)", "(<1g)", "(12g + no price)" when a mat has no AH price, "(no price)", or "(quest)" for quest rewards.
- Click an enchant to see its stats, where it comes from, each mat with its quantity, the AH price per mat and the total. A mat with no AH price says "no price"; nothing is guessed. The choice is saved per character and spec.
- **Calc mats** shows the shopping list for this slot's chosen enchant (or the top-ranked one when none is chosen): each mat, quantity, price each, line total and the total.
- Prices are read from Forever AH Prices every time the list is drawn, so a /reload shows the newest prices the AH helper has written, with the "AH prices as of" time.
- The data (stats, mats and quantities from the Forever client tables; sources from the Professions and Reward data) is in the new load-on-demand folder ForeverPriceNotes_EnchantDB. It loads the first time an E button is clicked, never in combat.

The rest of the visible "Price Notes" text (chat messages, Settings labels such as "Notes minimap button" and "Notes quest tracker", and help text) now says "Notes". The folder, TOC file names, SavedVariables, slash commands and ForeverAHPrices are unchanged.

The version shows as "Notes 0.13.0".

# Notes 0.12.1

## 0.12.1 (9 Dec 2026): waypoint arrow stays where it is released at any size; visible name is Notes

Fix: after the waypoint arrow's size is changed, dragging it and releasing it left the arrow somewhere else, as if the size were still 100%. The released place was saved in UIParent units, but the restore wrote that number as a SetPoint offset in the arrow's own units. At 100% those units match, so it stayed. At any other size the arrow jumped. 0.12.1 converts the saved UIParent position back into the arrow's units when it places the arrow, and places it again after a size change, so the released spot stays put and survives /reload and a size change.

The name shown in the AddOns list and on the window and frame titles is now "Notes". The folder, the TOC file name, SavedVariables, and slash commands are unchanged.

# Forever Price Notes 0.12.0

## 0.12.0 (7 Dec 2026): waypoint arrow

0.12.0 adds one feature to 0.10.2: an on-screen waypoint arrow for typed coordinates (Tim, 7 Dec 2026, 10:23 and 10:48 EST). Everything else is unchanged. 0.11.0 is still kept for the enchant dropdown, which is not built yet.

- **/wayp 45.2 67.8** points the arrow at that spot in the zone you are in. Add a zone name before or after the numbers to point somewhere else: **/wayp Elwynn Forest 45.2 67.8** or **/wayp 45.2 67.8 Elwynn Forest**. Commas work too ("45.2, 67.8"). Numbers are map percent (0 to 100), the same as the world map.
- **/wayp** on its own opens or closes the arrow. Closing keeps the waypoint, and nothing runs while it is closed. **/wayp on** and **/wayp off** do the same thing one way only. With no waypoint yet, /wayp opens an empty arrow with the typing box ready.
- **Right-click the arrow** to type a new waypoint in a small box under it ("45.2 60.1" or "Zone 45.2 60.1"), then press Enter or click Set. The same box has **Size** and **Opacity** with - and + buttons (10 points a click). The box itself stays fully readable at any opacity. Escape, a second right-click, or clearing the arrow closes the box. A mistake shows in red under the box and keeps the old waypoint. Right-click works out of combat. In combat the arrow lets clicks pass through, and the Explorer `<` and `>` buttons still work.
- The arrow turns as you move and turn, and shows the zone, the coordinates and the distance in yards. It also works from a neighboring zone on the same continent. On another continent, or where the game gives no position (most dungeons and raids), the arrow is hidden and the box says why; it comes back by itself.
- It clears itself when you get within 10 yards, and says "Arrived at ..." in chat. **/wayp clear** or the small x on the arrow clears it by hand.
- Drag the arrow to move it (not in combat). **/wayp lock** stops dragging, **/wayp unlock** allows it again, **/wayp reset** puts it back at the top middle, **/wayp size 50-200** sizes it (scale works too), and **/wayp opacity 10-100** makes it see-through (alpha and transparency work too). In combat the arrow lets clicks pass through. The Explorer `<` and `>` buttons still work in combat.
- The Settings tab has two new switches under the Price Notes group: "Waypoint arrow open" and "Waypoint arrow locked in place". They run the same commands as /wayp.
- The arrow is burnt orange (#BF5700) on a dark box, with the zone name in white.
- The waypoint is saved per character, and the arrow's open or closed state, place, lock, size and opacity are saved for all characters. They all stay after /reload.
- The map's coordinate box and **/pnotes way 45.2 60.1 [zone]** work as before (they drop a pin and open that spot), and now point the arrow there too. **/pnotes way clear | on | off | lock | unlock | reset | size | opacity** are the same controls as /wayp.
- /wayp is only taken when no other addon already uses it. If one does, Notes says so once and /pnotes way still works.
- The arrow is the addon's own frame. It does not use the game's own map waypoint, which is blocked for addons. It is separate from the Mining route arrow (/fmine arrow) and does not change it. It does not touch Questie's arrow or pins.

The version shows as "Notes 0.12.0".

## 0.10.2 (6 Dec 2026): two Rep filter fixes from Claude's 0.10.1 review

0.10.2 is a fix-only update of 0.10.1. It keeps the Tier 0.5 search and every earlier fix, and changes only the Rep totals:

- One left-out list for every pick-one group: a follow-up whose any-of prerequisites were left out in two different groups is now left out too (before, each group only knew its own left-out quests). QuestDB has no such case today, so no real total changes from this fix; a synthetic test covers it.
- Breadcrumb links are no longer pick-one: QuestDB has 90 one-way "can't take it once the other is done" links, 34 with rep, and each is now classified as a real choice or a breadcrumb (a lead-in quest that closes when the target is done, but does not block the target). Four are breadcrumbs: 282 Senir's Observations to 287 Frostmane Hold, 841 Another Power Source? to 654 Tanaris Field Sampling, 861 The Hunter's Way to 844 Plainstrider Menace, and 98391 The Sisterhood of Elune to 2518 Tears of the Moon. Both quests of a breadcrumb count and neither is tagged "pick one". The other 30 stay real either-or choices (29 confirmed, 1 unconfirmed: 854 to 844, kept as a choice).
- Rep numbers that change (Alliance human paladin): Ironforge 301 to 303 quests (+1,010 xp, +125 rep), Gnomeregan Exiles 170 to 172 (+1,010 xp, +125 rep), Darnassus 296 to 297 (+85 xp, +10 rep). Every other faction is unchanged (checked on all 58 factions for an Alliance human paladin and a Horde orc paladin).

The version shows as "Notes 0.10.2".

## 0.10.1 (6 Dec 2026): two Rep filter fixes from Claude's 0.9.1 review

0.10.1 is a fix-only update of 0.10.0. It keeps the Tier 0.5 search and every 0.9.1 fix, and changes only the Rep totals:

- Pick-one sets are chain-aware: when a quest is left out as an alternative, the follow-ups that require it are left out too, and the path with the best chain total is the one that counts. Brood of Nozdormu (faction 910) now counts one Ahn'Qiraj path (5 quests, +500) instead of 12 path quests (+1,200). This is general, not a special case for that faction.
- A reward the shown side cannot earn moves to the Can't do list, with the reason "can't be earned by this side", so it is out of the counted totals. Same-side views are unchanged.

The version shows as "Notes 0.10.1".

# Forever Price Notes 0.10.0

## 0.10.0 (6 Dec 2026): Tier 0.5 search, plus all the 0.9.1 fixes

0.10.0 is one package: everything in 0.9.1 (below) and the new Tier 0.5 search.

- **Tier 0.5 search** (Tim, 6 Dec 2026, 09:52 EST). Type "Tier 0.5" in the Quests search (also "Tier .5", "T0.5" or "T.5", any capitals) and the whole Tier 0.5 (Dungeon Set 2) quest chain is listed first, in order, as "1 of 29" to "29 of 29". It starts with the paladin chain (Alliance, or Horde if that is your faction); add a class word ("tier 0.5 mage") and Notes says only the paladin chain is built so far.
  - Each step shows the same states as the other quest rows: done (green), on your quest log (blue), or not yet. A step counts done if any of its quest numbers is done, and a quest you turn in this session turns green at once (the 0.9.1 turn-in memory). The header shows "(done / 29)". Click the header to fold the chain.
  - Four steps are class steps (An Earnest Proposition, Just Compensation, Anthion's Parting Words, Saving the Best for Last) and are tagged "class step". The other 25 steps are the same for every class; only the NPC (Deliana or Mokvar) and a few quest numbers differ by faction.
  - Steps 20, 21, 23 and 24 are pick-one sets (Components of Importance, the Left Piece, More Components, the Right Piece): the step row says "pick one" and the four quests sit under it, each with what it asks for (for example "Druidical Remains" or "Mor Grayhoof"). Where the Wowhead Classic quest page limits an alternative to certain classes, the row says so ("Classic: Warrior, Mage only"); that comes from Classic, not Forever's own quest data, so it is not confirmed for Forever. Click any quest to read it and see its chain.
  - Under each class step are its Soulforge reward pieces as real item links in their quality color (Holy version shown; hover for the Retribution and Protection versions; ForeverDB shows the first step lets you choose one of the three, and the later steps are expected to work the same but are not recorded in Forever yet). Click opens the item window, Shift-click puts the link in chat, Ctrl-click tries it on, right-click shares it.
  - Every other search works exactly as before.
- Sources: step order from the QuestieDB Forever 1.1.6 prerequisites, checked against ForeverDB.net and the Wowhead Classic quest series; names, texts and reward items from Wowhead Forever tooltips.
- The version shows as "Notes 0.10.0".


## 0.9.1 (6 Dec 2026): Rep filter fixes

Claude's 0.9.0 review (install OK, no blockers) asked for these fixes, and Tim approved all of them (6 Dec 2026, 08:40 EST):

- **A turn-in stays done.** After you turn in a quest, the game sends QUEST_REMOVED and, 0.25 seconds later, QUEST_LOG_UPDATE. Each one rebuilt the completed list from the server, which can still be a moment behind, so the quest could flip back to "not done". Notes now remembers this session's turn-ins and keeps them done until the server's list has the quest.
- **Pick-one quests count once.** Where only one quest of a set can be done, the Rep totals (quests, xp and rep) now count one per set: the one with the most rep for the picked faction, then the most xp, then the lowest quest ID. The others stay in the list, tagged "pick one, not counted". The summary says how many pick-one groups there are. Rivals and raisers follow the counted quests, and a set counts as done when you did any quest of it.
- **Escape and the faction list.** The list is added to the end of the Escape-close list, like the Gear Plan pin, instead of the front.
- **Rewards a side cannot earn.** A rep reward for a faction the quest's side cannot earn keeps its number and now says so. "The Darkreaver Menace" shows "+200 Horde ... (game cache; can't be earned by this side)". The same note appears on the other 13 reward rows like it (a QuestDB number reads "can't be earned by this side"), and in the Rep list row tag.

The version shows as "Notes 0.9.1".



## 0.9.0 (6 Dec 2026): Rep filter on the Quests tab

- **Rep filter** (Tim, 6 Dec 2026). A Rep row on the Quests tab: "<" and ">" step through the factions, clicking Rep opens the list of all 58 factions that quests give reputation for (grouped: Alliance cities, Horde cities, Alliance and Horde, Other factions, Steamwheedle Cartel, Battlegrounds, New in Forever, Professions), and Off (or Shift-click Rep) turns it off. It starts Off, and like the other Quests filters it resets when the tab opens or you press Clear.
  - With a faction picked, the list shows every quest in every zone that gives (or takes) that faction's rep, in sections: One-time (open), then Repeatable and daily, Holiday / Event and Can't do (closed), each split by zone. Each quest row shows its rep amount ("+150", "+25 each" for repeatables, red for a loss, "pick one" where only one quest of a set can be done).
  - The summary above the list totals the one-time quests this character can do: quest count, xp and rep. Gains and losses are totaled apart (never netted), rival factions are named with what they lose, and repeatables and events are listed apart with their per-turn-in amounts. Hydraxian Waterlords says most of its rep comes from kills.
  - The "Done x of y, left: xp and rep" line updates as soon as you turn a quest in (no /reload).
  - Rep amounts are from QuestieDB Forever 1.1.6. For 8 quests where the game's own quest data differs, the game's numbers are used, and the source line says how many of the shown faction's quests use them.
  - Search, the status filter (Remaining / Completed / All) and the type chips still filter the Rep list. In a short window the Rep row sits at the end of the filter row, and when there is no room for the summary, hover Rep to read it.
- Faction names now match the game client (for example "Shen'dralar", "Brood of Nozdormu", "The League of Arathor"), and 8 factions that had no name are named.

The version shows as "Notes 0.9.0".


## 0.8.0 (5 Dec 2026): quest groups, Faction and Professions pickers, Gear Plan sources, Tier Binds

- **Map off fills the window.** Hiding the Notes map now re-lays out every view (Tier, Gear Plan, Professions, Quests, Mining, AH, Settings and the notes column), so the view uses the whole window. Showing the map again brings back your saved divider.
- **Quest groups in every zone** (Tim, 5 Dec 2026). Each zone lists its one-time quests first. Needs a crafted item, Repeatable, Daily, Holiday / Event (with the event's name) and Can't do quests each go in their own collapsible group with its own count. Every quest is in exactly one group. The first match wins, in this order: Can't do (faction, race, class, or a profession skill gate), Needs a crafted item, Holiday / Event, Daily, Repeatable, then one-time.
  - The zone header reads "Mount Hyjal (50 / 55)": done / quests this character can do (Main plus Needs a crafted item). Can't do, Repeatable, Daily and Holiday / Event quests are not in that total.
  - "Needs a crafted item (n / n)" is for quests whose only blocker is a profession-made item (those can be bought on the AH). It counts in the zone total like Main (Tim, 18:58 EST Dec 5 2026).
  - "Can't do (5)" shows only its count. Its quests are dimmed, with the reason: Horde only, Alliance only, other race, other class, or needs a profession (or a higher rank).
  - A closed zone with other groups shows one line under it, for example "Needs a crafted item 2 · Can't do 17".
  - Quests whose name says "<NYI>" (not in the game) are left out.
- **Faction and Professions pickers** next to Clear. Click for the next choice, right-click for the previous one, and Shift-click to go back to your character.
  - Faction: your character (auto), Alliance, Horde, or both sides.
  - Professions: your character's (auto, read from the game's skill lines), any, none, or one profession at a time.
  - Like the other Quests filters, they reset when the tab opens or you press Clear.
  - In a narrow Quests panel they stay on the search row with short labels ("Profs", "Faction"). Hover one to see its current choice.
- **Gear Plan sources.** Each slot shows where the item comes from. Wide panels show it on the slot's second line. Medium panels have a Stats / Sources switch, and narrow panels have a Sources button. In the narrowest panels, open Stats and use its Sources switch. The source data loads when the tab opens (never in combat). Until then a slot says "Source loading". Items with no source in the Notes data say "Source not known yet" in orange. A drop chance is shown only where the Notes data already has one.
- **Tier Binds column** after Drop %: BoE or BoP for every Tier row, from the Wowhead Forever item tooltips. Crafted rows now say "Crafted".

The version shows as "Notes 0.8.0".


## 0.7.1 (5 Dec 2026): Tier tab polish

Claude's 0.7.0 review (install OK, no blockers) asked for four small fixes:

- An open hover on a Tier row refreshes when the item data arrives (it no longer stays on "Loading..." until you move off and back).
- The tab only repaints when a pending Tier item arrives, and it batches those repaints to one per frame.
- The T0.5 data line now lists the Shaman 227xxx IDs as well as 226xxx.
- Clicking a pinned Tier item again closes it only when ItemRefTooltip is still showing that item. If a chat link has replaced it, the click pins this row's item again.

The version shows as "Notes 0.7.1".


## 0.7.0 (5 Dec 2026): Tier tab

The Tier tab (Tim, 5 Dec 2026 01:07 EST, mockups 070_1 to 070_5) sits left of Gear Plan. `/pnotes tier` opens it too.

- **Class** stepper: it opens on your class each time. Click for the next class, right-click for the previous one.
- **Tier** buttons: Dungeon Set (T0), Dungeon Set 2 (T0.5), and Raid Tier 1 (T1).
- **Spec** stepper:
  - Dungeon Set: one set for every spec.
  - Dungeon Set 2: "All variants", or the variants your spec's Notes BiS lists name. Slots the lists skip show every variant.
  - Raid Tier 1: one set per spec, named after the spec in Wowhead's set bonus spells.
- **Rows** show the slot, the item, where it comes from, and the drop chance. Every number shows where it comes from:
  - green: the Wowhead Forever tooltip Drop Chance.
  - blue: the Notes RewardDB rate.
  - When the two disagree, both are shown (Wowhead first) and never averaged.
  - "Quest reward" (gray), "Crafted" (purple), and "not known yet" (orange) replace the rate where there is none.
- **Raid Tier 1** lists the crafted Bind on Equip pieces with their real IDs. Each is Unique-Equipped: Artisan's Tier (1); a Rousing Seed Pod raises that to 2. It also lists the six raid pieces of each set, exactly as the crafted tooltips name them. Their names, bosses, and drop chances are not known yet. The raids (Barrow Deeps, Hyjal Summit) open Dec 9, 2026. Its set bonuses are tagged **placeholder**, because Wowhead says they are datamined and will likely change.
- **Set bonuses** under the list. When the window is short, they shrink to one line; hover it for all of them.
- **Rows act like item links:**
  - hover: the game's item tooltip by item ID (set name, pieces you have, set bonuses), plus where the item drops and its drop chances.
  - click: pin it in the item window (ItemRefTooltip). Click it again to close.
  - shift-click: one link into the open chat box (the same once-per-click path as the other item rows).
  - ctrl-click: the dressing room.
  - right-click: share.
- A narrow window (under about 525 px) puts the fixed tabs that do not fit into a **More...** menu next to +. The tab of the view showing, Tier, and Gear Plan stay.
- **Data:** the new load-on-demand ForeverPriceNotes_TierDB. It loads when the tab first opens, out of combat. It covers all nine classes, with real item IDs only:
  - T0: the dungeon IDs.
  - T0.5: the Forever 226xxx IDs and the Shaman 227xxx IDs.
  - T1: the crafted 273xxx IDs and the raid IDs the tooltips list.
  - Bosses, Notes rates, quest titles, and professions are read from RewardDB, ProfDB, and BISDB when the tab opens (one fact, one place).
- **Fix:** the Lightforge Armor (4) bonus now matches the Wowhead Forever tooltip word for word.
- The version shows as "Notes 0.7.0".


## 0.6.1 (5 Dec 2026): Escape closes the pinned Gear Plan window; quest counts have a fallback

- Escape closes the pinned stats window (shift-click a planned item).
- Shift-click still pins the item planned in that slot, compared with what is equipped there.
- Quest done/total counts use GetQuestsCompleted() if C_QuestLog.GetAllCompletedQuestIDs is missing or errors. If neither works, the completed list is still treated as not yet known (never a confirmed 0/N).
- The version shows as "Notes 0.6.1".


## 0.6.0 (4 Dec 2026): Gear Plan

Tim: "a Gear Plan tab ... the same slots as my character sheet", "for BiS i want it to put the gear there with its stats", a Non-Raid / Raid toggle, sim picks where they exist.

- A new "Gear Plan" tab (left of Settings, or /pnotes gear) shows your gear slots in the character sheet's order: head, neck, shoulders, back, chest, shirt, tabard and wrist on the left; hands, waist, legs, feet, both rings and both trinkets on the right; main hand, off hand and ranged / relic below.
- The first plan is the BiS plan for your class and spec (the spec the BiS window uses for this character). Every slot shows the item: its icon with a quality-colored border, its name and item level. The plan is read-only.
  - "Sim" under an item means the WoWSims run of 3 Dec picked it for your spec (it beat the guide item). "Guide" means it comes from the Notes BiS list. The sim ran for 12 damage specs (Balance and Feral Druid, all three Hunter specs, Retribution Paladin, Shadow Priest, Elemental and Enhancement Shaman, all three Warlock specs); every other spec, Holy Paladin included, uses the guide list.
  - Known sim mistakes are never used and are marked "! sim artifact" on the slot; hover the slot to see which item the sim wanted and why it was left out (Atiesh, Shard of the Defiler, Master Dragonslayer's Orb or Nightfall counted as pre-raid, a unique ring or trinket picked twice, a two-hand weapon with an off-hand).
  - A two-hand weapon leaves the off-hand slot empty.
- "Non-Raid BiS" and "Raid BiS" switch the BiS plan between the two lists. The green one is showing. Each character remembers its choice.
- Next to the slots: "Plan vs equipped", the totals of every stat the game lists for the plan's items and for what you wear, with the difference (green = the plan has more, red = less). Weapon damage, procs and set bonuses are not added. Above the slots: the plan's average item level next to your equipped one (the same counting as the character sheet line).
- Items the game has not loaded yet show their name at once ("loading" under it) and fill in by themselves a moment later.
- Copy plan makes your own copy (of the BiS side showing, or of another plan). Your plans can be renamed, deleted (it asks first) and switched with the plan list at the top left. Each has its own notes box for what to work on meanwhile. Plans are saved per character.
- In your own plans: click a slot to pick an item from that slot's BiS list or search by name; or shift-click an item link from your bags, the auction house or chat while the plan shows (it goes into the slot you picked, or the first slot it fits). The x clears a slot. A wrong item for a slot is refused, and a two-hand weapon clears the off hand.
- On any slot: hover = the item tooltip with its source. Shift-click = a pinned item window that stays until you close it, comparing the item with what you wear in that slot (green / red). With a chat box open, shift-click links the item in chat instead. Ctrl-click = try it on in the dressing room. Right-click = look up its source in the Quests tab.
- A slot with the item you wear shows "equipped" (a ring or trinket counts in either slot).
- Nothing in the tab takes your keyboard until you click into a box.
- Small windows: the Stats and Notes buttons open those over the slots, and the main hand and off hand share a row with ranged below. Cut names show in full on hover.
- The version shows as "Notes 0.6.0".

## 0.5.0 (4 Dec 2026): average item level on the character sheet

Tim: "show my average equipped item level on the character sheet ... a small line 'Item Level 62.4' centered just under the 'Level 60 Human Paladin' title line", "match TacoTip's math unless it's wrong for Forever", "movable/lockable like TacoTip's badge, with a reset".

- The character sheet shows "Item Level 62.4" in small text, centered just under your level, race and class line. It never covers the gear slots, your character or the stats. It updates when you equip, unequip or swap gear, and fills in when the game sends an item it had not loaded yet ("Item Level ..." until then).
- How it counts (the same math as TacoTip | GearScore & iLvL 1.1.2):
  - Counted: head, neck, shoulder, back, chest, wrist, hands, waist, legs, feet, both rings, both trinkets, main hand, off hand, and the ranged or relic slot.
  - Not counted: shirt, tabard, ammo. An empty slot is skipped (it does not count as 0).
  - A two-hand weapon with an empty off-hand counts once, like TacoTip. "/pnotes ilvl rule classic" counts it twice (the usual Classic way); "/pnotes ilvl rule tacotip" goes back.
  - Each item counts at its item level (gray and white items too). The average is shown with one decimal; TacoTip shows the same average rounded down to a whole number.
  - Two differences from TacoTip, because TacoTip is wrong there for Forever: TacoTip shows 0 while all your gear is gray or white (its GearScore is 0), and it counts heirloom and artifact items as level 0. Notes always shows the real average.
- Hover the line: how many items were counted, the other two-hand rule's number while you wield a two-hand weapon, what TacoTip would show, and the game's own average when the game answers.
- /pnotes ilvl unlock lets you drag the line anywhere on the left side of the character sheet (it keeps that spot); /pnotes ilvl lock stops dragging; /pnotes ilvl reset puts it back under your level line; /pnotes ilvl on|off shows or hides it. The same three switches are in the Settings tab.
- The version shows as "Notes 0.5.0".

### Map and notes divider (Tim, 4 Dec 2026 18:42)

- A thin divider with three grab dots sits between the notes and the map. Drag it left for a bigger map or right for bigger notes; the mouse shows a resize arrow over it. It stops before either side gets too small to use (the map keeps at least 220 px, the notes at least 250 px).
- The split is saved as a share of the window, so it stays the same when you resize the window, and after /reload. The map keeps its zoom and place, and pins stay on their map spot.
- Double-click the divider, or type /pnotes split reset, to go back to the default split. /pnotes split keep keeps the split shown now; the same is the Settings switch "Keep my map and notes split". Hover the divider for a reminder.

## 0.4.1 (4 Dec 2026): quest totals, missing rewards, raids and alts

Tim: "can the quest sextion also tell how many total quests there are in each zone/dungeon/raid, say how many i completed and click on ones i didnt complete to show gear/rewards im missing out on"

- Every zone, dungeon, raid and attunement header in the Quests tab shows "done / total" (for example "23 / 41 done"). The total is every quest in that group for your faction, race and class, whatever the search or status filter. A narrow window shortens it to "23/41"; hovering the header always shows the full counts. A finished group's count turns green.
- The Remaining filter lists only the quests you have not done; Completed lists the ones you have.
- Clicking a quest you have not done says "Rewards (not done yet)", and its reward items are item rows (hover, click to pin, Shift-click to link, Ctrl-click to try on, right-click to share), as in 0.4.0.
- An open group has a "Missing rewards" row. Click it to list, on the right, every reward item from that group's unfinished quests, under the quest that gives it ("choose one" marks a choice reward). The reward filters apply, including BiS for a class and spec. Click a quest there to open it.
- Raids: a quest the quest and reward data tie to exactly one raid (its zone, its giver, an objective item that a raid boss drops, or a raid boss kill) is also listed under that raid. Raid quests the data cannot tie to one raid are listed under "Raids not confirmed"; no raid is guessed. Hovering a raid header says whether it is on the WoW Forever raid list. Hyjal Summit and The Barrow Deeps have a header with "no quest data yet".
- Alts: each character's completed quest list is saved account-wide when it logs in and when it turns in a quest. With two or more saved characters, a "Character" row at the top of the list picks whose quests the counts, the done marks, the status filter and Missing rewards use (click: next, right-click: previous; the row shows how old that list is).
- /pnotes quests account prints one line testing the game's account-wide completion call. Nothing in Notes uses its answer.
- The version shows as "Notes 0.4.1".

## 0.4.0 (4 Dec 2026): linkable quest items

Tim: "in the quest section, is there a way to get the quest items linkable so I can view them?"

- In the Quests tab, every quest item in the quest text is now a real item: the objective items ("Painted Gnoll Armband (item)") and every reward under "You receive" and "Choose one of".
- Hover shows the game's item tooltip. If the game has not loaded that item yet, the name and type show at once and the full tooltip appears as soon as the item arrives.
- Click pins the item window, Shift-click links the item in the open chat box (once), Ctrl-click tries it on in the dressing room, and right-click opens the Share menu.
- While the quest is in your log, the live objective lines are linked too (matched to the quest data by item name).
- Reward, boss-drop and quest-item search results show the game's item tooltip on hover, with their extra lines kept.
- Items with no item number in the data stay plain text: Wowhead rewards that are not in the Forever item data, the game's own reward list for quests the reward data does not cover, and text-only objectives. No item numbers are ever shown.
- The version shows as "Notes 0.4.0".


## 0.3.56 (3 Dec 2026): drag-to-pan keeps moving over pins

Drag-to-pan no longer stops when the cursor passes over a pin. The canvas OnLeave used to clear the pan, and moving onto a mouse-enabled child pin fires OnLeave. The pan now ends when the left mouse button is no longer down (or the map is hidden). Window titles are still "Price Notes".

## 0.3.55 (3 Dec 2026): zoom on every Notes map

Tim: "can we make it so we can zoom in on the map in the addon ... and all maps." He now calls the addon Notes.

- Every in-addon map view shares one canvas zoom: the Notes Map (zones), dungeon and raid floors and guides, quest and route maps, profession pins, and mining maps. Mouse-wheel zooms toward the cursor (or the art center when the cursor position is secret in combat). Drag-to-pan when zoomed in. A Reset button in the coordinate bar (right-click still drops a pin). Edges are clamped so the map cannot be panned off the canvas. Pins, markers, and labels stay the same screen size and track their map point at every zoom; routes and area shades stay on their geographic points. Zoom is remembered per zone or dungeon floor for this session only (a reload starts at 1x). Works in combat with no taint: the zoom math is pure Lua, the canvas is unsandboxed, and the Blizzard world map and minimap keep the client's own zoom (Notes overlays already follow `ScrollContainer:GetCanvasScale`).
- The loot list on the map still scrolls with the mouse wheel; that wheel does not zoom the map.


## 0.3.54 (2 Dec 2026): instance ranges stay on instance zones; Un'Goro display name

Claude's read-only review of 0.3.53 found one bug: `Quest_InstanceRange` ran over every QuestDB zone, and the new 8+ letter "contains" match made open-world Wetlands pick up GoldInstances "Excavation Site: Wetlands" (24-29). 12 of 65 Wetlands quests (levels 21-23) showed and sorted as 24-29. "City Of Dalaran 16560" also matched City of Dalaran.

- `Quest_InstanceRange` now considers only zones in QuestDB `dungeons` / `raids`, the same set `Quest_InstanceName` already used. Sunken Temple, Blackrock Spire, The Hall Of Thanes, and The Shapers Terrace Forever still get their instance ranges. Wetlands quests show their own levels.
- Tim chose the in-game apostrophe: zone display shows "Un'Goro Crater". That is a one-line override in `usableZoneName` (the one place zone names are built). QuestDB and RewardDB.gather still store "Un Goro Crater". A `[Red Power Crystal]!item` reply is `gathered from Red Power Crystal in Un'Goro Crater`. Gathered and quest-dungeon `!item` replies are otherwise unchanged.

## 0.3.53 (2 Dec 2026): gathered sources and quest dungeons on !item

Tim, after testing 0.3.52: Red Power Crystal had no !item info (those crystals are gathered from nodes in Un'Goro), and quest-reward replies should name the dungeon they are associated with.

- `!item` now includes gathered / world-object sources from Forever data (SpawnDB object lists). The reply names the object and the zone, for example `gathered from Red Power Crystal in Un Goro Crater` (QuestDB spelling). SpawnDB is still not preloaded; the object name and zone are a build-time copy on RewardDB (`gather`), the same pattern as quest titles.
- A quest-reward reply uses the format Tim approved (18:38 EST): `quest Digestible Research (Shaper's Terrace)` when the quest is tied to a dungeon or raid in Forever data (QuestDB dungeons/raids + GoldInstances names). Quests not tied to a dungeon keep the current format (`quest Bounty on Garrick Padfoot`). Replies still fit in 255 bytes.

## 0.3.52 (2 Dec 2026): Claude's 0.3.51 review fixes

Claude's read-only review of 0.3.51 was "not yet." Two small share-path fixes:

- The KEEP and Professions share buttons send the item they were painted for. Whisper…, Party and Guild no longer fall back to a leftover link from a previous share-menu item. If the item is not cached, the buttons are hidden, Price Notes requests the load once, prints the loading line, and sends nothing.
- An item-data load is requested only once, and the loading line is printed only for a real positive item id.

0.3.52 is 0.3.51 plus these two fixes.

## 0.3.51 (2 Dec 2026): Claude's 0.3.49 / 0.3.50 review fixes

Claude's read-only review of 0.3.49 and 0.3.50 was "not yet." Three small addon fixes, plus kit proof:

- Best in Slot item rows no longer overwrite `RegisterForClicks("LeftButtonUp", "RightButtonUp")` with a later `RegisterForClicks("LeftButtonUp")`, so a right-click opens the Whisper / Party / Guild share menu.
- The share menu never sends a hand-built item link. If the client has not cached the item, Price Notes requests the load, prints one local line ("Price Notes: item data is loading, try again in a moment"), and sends nothing.
- The kill-tracker's mob suggestion list now goes through `ns.RaiseMenu`, so it draws above whatever is under it.

0.3.51 is 0.3.50 plus these three fixes.


## 0.3.50 (2 Dec 2026): dropdowns draw above the list

Tim's video (dropdown.mov) showed the Best in Slot "Spec: Retribution" menu (Holy / Protection / Retribution) opening behind the gear list. 0.3.49 already used DIALOG + frame level owner+20; that was not enough. Every dropdown and popup menu now goes through ns.RaiseMenu: FULLSCREEN_DIALOG (or it keeps TOOLTIP if it was already higher), a high frame level, and Raise() on open. Click-outside and Escape still close them. 0.3.50 is 0.3.49 plus this z-order fix.


## 0.3.49 (2 Dec 2026): named-source replies, a Professions scroll bar, a Map: On/Off toggle, and item share

- A whisper reply, tooltip or Notes source line never says a source's name is unknown when that same text already names a boss, trash, mob, vendor, quest or crafter. Tim's example: `[Defias Enforcer's Shoulderpads]` now replies "The Questioner (boss) in Alcaz Prison, 31%" and does not also say the name is not known yet. The kit walks every item in the data (8740; 40 had the contradiction in 0.3.48, 0 after).
- The Professions tab has a visible, draggable scroll bar on the recipe list (and on the profession rail when it overflows), in a reserved 22 px gutter like the other tabs. The mouse wheel still moves the list.
- The title-bar map control is a clear toggle labeled **Map: On** / **Map: Off** (green when on, like "AH prices: On"). `/pnotes map` still flips it, the choice is saved, and Show on map / quest pins still open the map automatically.
- Right-click an item in BIS, Professions, Notes, Loot, quest rewards, the AH tab, or another item row for **Whisper**, **Party** (only when you are in a party) and **Guild** (only when you are in a guild). Whisper uses your current target, or asks for a name. Each choice sends that item's usual price line, only when you click it.

## 0.3.48 (2 Dec 2026): Claude's 0.3.47 review fixes, Loot inside a dungeon

- Loot panel inside a dungeon or raid: "Current zone" (and the first map show) keeps an open Loot panel on the
  dungeon you are in. A panel you closed stays closed; outside instances it still closes. Multi-wing instances
  (Blackrock Spire, Dire Maul, Scarlet Monastery, Stratholme, Maraudon) show the whole instance: the game gives one
  instance ID for every wing and the drop lists are kept per instance.
- Quests list fills its box: 40 row buttons instead of 18 (at 1133x666 the list stopped 6 rows short).
- Quests caption on a clean open: "N groups  ·  6084 quests in the database" (real counts) instead of "0 shown".
- Reopening the window (minimap button, /pnotes) always comes back on the note, like every other tab; Quests
  opens clean again.
- One place hides the other views (ns.Views_ShowOnly / Views_HideOthers over NOTES_COVERING_VIEWS).
- Professions rows end in "..." before the Unconfirmed / Learned tag; the full line is in the tooltip.
  Long titles, hints and labels no longer run out of their box.
- !price: when a lookup fails or the reply is too long for one line, the asker now gets "could not look that
  item up, try again later" (before: no answer). In combat the asker gets "Price Notes: try again shortly"
  (no longer says you are in combat).

## 0.3.47 (1 Dec 2026): wings, clean Quests list, Professions overlap, Loot follows the map

- Professions / Settings / Gold sessions tabs no longer show the notes text, the cost column, the
  tracked-quest block or the calculator underneath them (one list: ns.NOTES_COVERING_VIEWS).
- Quests list opens with nothing filtered (no group opened for you, no search, no selection) and has a
  Clear button (search, filters, selection, open groups).
- Blackrock Spire shows Lower / Upper Blackrock Spire as indented sub-groups; the same for Dire Maul,
  Scarlet Monastery, Stratholme and Maraudon. The quest-to-wing map is QuestWings.lua (from the
  Wowhead Forever guides; quests the guides do not place stay under "Unknown wing" or "More than one wing").
  Search finds a wing by name or short name ("lbrs", "ubrs", "library").
- The Loot panel follows the map: it shows the dungeon the map shows and closes when the map is on a
  place that is not a dungeon (including the Current zone button).


## 0.3.46 (1 Dec 2026): declared quest-title copy

Tim and Claude chose option (a) for the quest titles in RewardDB: `q[id].t` / `.l`
stay as build-time copies of QuestDB `n` / `lv`, now declared in the RewardDB
header (`derived = { "q.t", "q.l" }`) and enforced by the kit check
`one_fact_one_place`, which allows exactly that list and fails any other copied
QuestDB fact. No addon logic changed; only the version, the RewardDB header and
the READMEs.

## Review fixes, quest chains and reputation (0.3.45)

- Instance drops: an item seen only in one or two instances now says where,
  with the rate ("drops in Scholomance and Stratholme, 4.6%"; AQ formulas
  "drops in Ruins of Ahn'Qiraj and Ahn'Qiraj Temple (raids, not released),
  1.3%"). "World drop" means 3+ instances or a Forever source that says so.
  The loot list shows them under "Any mob in this instance".
- !item preload after login is only the drop and crafting data (about 0.9 MB).
  The quest data (1.9 MB) and the spawn data (3.3 MB, the biggest) load when
  you open the Quests window or its map, never from a whisper or a tooltip.
  A quest-reward reply still names the quest.
- Quests search: groups open by themselves from 3 letters, or when fewer
  than 150 quests match; a 1-2 letter search shows the groups closed with
  their counts (faster).
- Quest text shows the chain ("Chain: step 5 of 9", Previous, Next), the
  reputation a quest needs ("Requires Neutral with Timbermaw Hold"),
  Repeatable, and quests you can't do together. Blackmaw Hold is filled in
  (chain, Neutral Timbermaw, Feeding Time!, A Lost Memento from the
  Feathered Charm Necklace).


Account-wide notes, prices, quests, maps and a Mining tab for World of
Warcraft Forever. Type /pnotes in game.


## World drops, !item preload, !item on/off (0.3.44)

- New Settings tab (left of Profs, or /pnotes settings): every on/off slash
  command (/ahp, /pnotes, /pnotes qw, /fmine and the bug-report logs) has a
  labeled switch with a plain explanation of what it does, when you'd turn
  it on or off, and its default. The switch and the typed command change the
  same saved setting, so each shows the other's change (a typed command shows
  on the open tab within a moment). Clicking a switch runs that slash
  command, so you also see its usual one-line confirmation in chat. The list
  scrolls with the mouse wheel or the bar on the right.
- AH tab: a new Reset button (right of Options) clears the search, the
  category and every filter in one click (see "Browsing" below).
- Mining: the Mining minimap (pickaxe) button is removed. Open Mining from
  the Price Notes minimap button, /pnotes mining or /fmine. Its saved place
  and on/off are cleared at login, and the "Minimap button" box is gone from
  the Mining Options. The Price Notes minimap button stays.

- World drops have their own place. A recipe or item that drops from any
  mob is no longer listed under every boss. Boss lists in the Loot list and
  the map's boss pins show only real boss loot (Edwin VanCleef: Cruel Barb,
  Blackened Defias Armor, Cape of the Brotherhood, Corsair's Overshirt).
  "[item] !item" answers a world drop with just "world drop, 0.5%"; the BiS
  window, the Quests search and recipe sources say "World drop, 0.5%".
- How an item counts as a world drop: it has no boss chance of 5% or more,
  and Wowhead Forever lists it in 2 or more dungeons/raids, or on 3 or more
  bosses of one dungeon all under 2%. (Dire Maul class books and the like,
  over 0.2% and only in one place, stay as that dungeon's trash.)
- The world-drop chance is the MEDIAN of count/outof over every Wowhead
  Forever NPC page that lists the item, one value per page, skipping pages
  with fewer than 500 kills. With no usable page it just says "world drop".
- "!item" data now loads ahead of time: about 8 seconds after login or a
  loading screen, one data file every 2 seconds, only out of combat and
  outside dungeons and raids (it waits and goes on after combat or when you
  leave). A whisper never loads anything. If someone asks before it is
  loaded, nothing is sent and you see one line in your own chat.
- /ahp item on|off turns "[item] !item" replies on or off (default on). Off
  also means nothing is preloaded.
- A whisper that starts with !price or !item but has no shift-clicked item
  gets one short reply: "shift-click the item after !price" (or !item). Same
  limits as every reply (once per person per 10 seconds, 5 a minute, never
  while chat is locked); two copies of the addon never answer each other.
- Opening the Professions tab for the first time in combat no longer loads
  its data in combat (open it again after combat).
- The "(last seen ...)" price memory keeps items that left the AH first
  when it is full.
- Quests search: matching quests are now listed under a "Quests" group
  (after the NPC, object, quest item and place groups), with every zone in
  it open, even if you opened or closed zones before. Before, "doctor
  theolen" showed only "NPCs (1)": the quest was in a closed "Scholomance"
  group further down. A group you close during a search stays closed until
  the search text changes. Every quest in the quest data was tested by full
  name, ID, its first two words and each word of 5+ letters, for an Alliance
  and a Horde character.
- An NPC or object with no known spawn spot that is the target of a dungeon
  or raid quest now says where it is, for example "Doctor Theolen
  Krastinov: Scholomance (dungeon)", instead of "No known location".
- Dungeon and raid quests whose quest giver stands outside the instance are
  also listed under the giver's zone, with the dungeon in brackets: "Doctor
  Theolen Krastinov, the Butcher" (Scholomance) shows under Western
  Plaguelands, where Eva Sarkhoff gives it. The quest is still stored once.

## "!item" replies, one data store, price reply notes (0.3.43)

- "[item] !item" in a whisper or Battle.net whisper answers where the item
  comes from, in one line: the boss and dungeon or raid with the drop
  chance, trash in a dungeon, the quest (as a clickable quest link), the
  profession and skill that make it, the vendor with zone and spot, or a
  mob in the open world. Same safety rules as !price: whispers only, one
  reply per sender per 10 seconds, at most 5 replies a minute, one line of
  at most 255 bytes, nothing while chat is locked, and the data never loads
  in combat (then you get a local note instead of a reply).
- /pnotes itemlog lists items people asked about that had no source in the
  data. It logs by itself (at most 200 items). /pnotes itemlog on also keeps
  who asked (off by default), off removes the names, clear empties it.
- !price: when a reply is skipped because the same person asked again
  within 10 seconds, or 5 replies a minute were already sent, you now see a
  line in your own chat saying so (nothing is sent to them).
- !price for an item that is not in the AH now also says what it cost when
  it was last in your price data, for example "(last seen 1g 20s, Nov 28)".
- One data store: drop chances from the Wowhead Forever NPC pages are now
  in the Reward data (empty chances filled, Wowhead Forever wins where the
  numbers differed, 1111 new rare and epic boss drops). The Loot list, the
  Quests search drop rows, the map's boss pins and the BiS window all read
  the same chances. Recipes in the Professions data now know the item they
  make, and the Ornate Mithril calculator reads the same recipe rows.
- Everything pulls from one place: every fact is kept once. Drop chances and
  boss drops live in the Reward data; quest rewards in its quest list; what a
  recipe makes in the Professions data; how a recipe is learned, and all
  vendors, in the Reward data; mob and NPC spots in the spawn data. The BiS
  data keeps only items and rankings, and its source lines are built from the
  store when you open the window (out of combat; "Source loading" until then,
  never an old copy). The Professions tab builds each recipe's "how to get"
  line the same way. Opening the BiS window or the Professions tab the first
  time loads the reward, quest and spawn data once (a short pause).
- BiS: when an item comes from a different quest per faction, the line names
  both ("Quest reward: A · Alliance / B · Horde") or the one for your
  faction. Quest rewards that need a raid drop say "(needs a raid drop)".
- Raids: Onyxia's Lair, The Barrow Deeps and Hyjal Summit say "opens today"
  on 9 Dec 2026 (US time; Blizzard gave no start hour) instead of dropping
  the label at 19:00 EST on 8 Dec. The Barrow Deeps and Hyjal Summit are in
  the map's dungeon list and the Loot list (no map or drops in Forever yet).
- BiS: a tooltip never loads the BiS data any more; open the BiS window
  once (out of combat) and gear tooltips show the BiS line. The BiS window
  does not open in combat the first time (it says so).

## Quest rewards, reward filters, BiS spec picker, dungeon and raid drops (0.3.42)

- Reward search: the Quests search now also finds quest reward items by
  name. Typing "nifty" shows a Rewards group with Nifty Stopwatch from
  This Is Going to Be Hard (quest 778). Clicking a hit opens that quest's
  chain from its starter with the rewarding step selected.
- Reward filters, auction-house style, from each item's real class,
  subclass and equip slot: Category (Armor, Weapons, Recipes, Bags,
  Consumables, Trade goods, Ammo, Quest items, Other), Type (for example
  Plate, One-Handed Swords, Tailoring) and Slot. Left-click steps forward,
  right-click steps back. A filter with no search text lists every
  matching reward.
- BiS filter: On keeps only rewards on the BiS list for the picked class
  and spec. Class and spec default to your character and can be switched
  to look things up for guildies.
- Quest details list the item rewards from the data, split into "You
  receive" (always given) and "Choose one of", with quality color, type,
  slot and a BiS tag. Quests with no item rewards say so.
- BiS window: Class and Spec dropdowns. "Save as my spec" saves your own
  spec for this character only. The window opens on the saved spec, or on
  the talent tree with the most points when nothing is saved. When neither
  is known, it tells you to pick and save one instead of quietly showing
  the first spec (that was why it showed Holy before). Browsing another
  class or spec for a guildie never changes your saved spec; "My char"
  goes back to it.
- Dungeon and raid drops: the Loot button above the Notes map lists the
  rare (blue) and epic (purple) drops of the dungeon or raid on the map,
  grouped by boss, with the drop chance where the sources give one. Trash
  is listed separately at the end (0.3.44: world drops are in no list here;
  ask "!item" or search Quests). Use < and > to step
  through the instances. Hover an item for its tooltip; Shift-click links
  it in chat. Boss pins list their top drops. The same items show in the
  Quests search as a "Boss drops" group, and the reward filters apply to
  them.
- Cooking roles: in the Professions tab, cooking patterns show role tags
  (Healer, Tank, Physical DPS, Spell DPS, General / leveling) taken from
  each food's buff text in the WoW Forever data. A buff that fits several
  roles gets all of them; for example, Strength counts for Physical DPS
  and Tank. The Role button next to the filters picks one role (left-click
  for the next role, right-click to go back) and is remembered. Hover a
  pattern to see its buff. Patterns whose text names no role stat, such
  as campfires or Thistle Tea, are listed under "Untagged".
- Counts use the singular for one: "1 boss", "1 boss item", "1 item", "1 step" and so on (the Loot list said "1 bosses").
- Raids that are not out yet in WoW Forever say "not released": in the Loot list title and its first line, in Quests search drop hits, in the map's dungeon list and on boss pins. Their drop lists stay. As of 30 Nov 2026 no Forever raid is open: Onyxia's Lair opens 9 Dec 2026 (Blizzard), and its label goes away that day. Molten Core and the other raids have no date.
- Data: Wowhead Forever (WoW Forever data only), cross-checked with
  ForeverDB's Forever-seen kills. Wowhead wins when they disagree. It is
  stored in the load-on-demand ForeverPriceNotes_RewardDB addon, which
  loads the first time it is needed, never at login or in combat.
  Instances that neither source covers yet say so in the list.

## Quests: search NPCs, objects, items and places; objective pins; full chain (0.3.41)

- The Quests search box now also finds NPCs, objects, quest items and zone
  names (2 or more letters; numbers still search quest IDs only). Results
  come in groups above the quests (NPCs, Objects, Quest items, Places), 8
  per group, names that start with the text first. Under every hit is
  where it is: zone and coordinates of its biggest spawn group, the number
  of spots, and "+k zones" when it spawns in more zones, or "No known
  location". Click the group header to fold it.
- Pin (or a click on the hit) opens the Notes map on that zone with a blue
  dot on each spawn and translucent shaded areas around spawn groups, and
  answers in chat. NPCs and objects are also highlighted on your world map
  and minimap when the quest layer there is on. Places open their zone map.
- A selected quest now pins its objectives too: red dots for kill targets,
  objects and the NPCs that drop quest items, with shaded areas around the
  groups, on every zone where they are (each map shows its own). Pickup
  and turn-in pins stay. The quest text has a "Where to go" section with
  the zone and coordinates of each objective. The map opens on the
  objective zone when the quest is in your log, on the turn-in when it is
  done or complete, and on the pickup otherwise.
- The quest chain is always shown whole: every step before and after the
  quest, including side steps a follow-up needs. Completed steps are
  green, steps you are on (in your log, or the next one you can take) are
  yellow, later steps are gray. The selected step has a ">" marker, a white
  bar and a lit row, and keeps its color. A key under the title shows the
  colors. Clicking a step keeps the chain; long chains scroll (mouse wheel
  or the bar). When the window has no room for the chain pane (map on at
  720x440, or 480x380), the whole chain is listed at the top of the quest
  text in the same colors. Hubs that open more than 8 quests are counted
  ("+N side quests not listed"), and chains stop at 60 steps.
- Fixes: Find-window pins said "Pickup"; they now say "Search result" and
  every pin tooltip names its data source. Object objectives in quest data
  are pinned instead of skipped. Long names in the search list have a
  hover with the full name, kind, location and source.
- Fix: unchecking a Quests filter (for example Dungeon) could freeze the
  game for seconds. Each quest whose type the game had not loaded yet
  started its own one-second timer, and every timer rebuilt the whole quest
  list, so one click could rebuild it thousands of times. Now all those
  lookups share one timer, run 400 per frame, and rebuild the list once.
  Completed and quest-log status, faction, type and search text are cached,
  so a filter click or a keystroke no longer asks the game about every
  quest.
- Fix: the note's price total ("Total: 0g 0s 0c (0 items, 0 without
  price)") showed at the bottom of the Quests, Gold, Mining, AH and Profs
  views. It now shows on the notes view only.
- The list shows chain starters only, in every zone, dungeon, raid and
  attunement group and in search results. Each group's count is the number
  of chains (a quest with no chain counts as one). Click a starter to see
  its whole chain on the right. While searching, a matching later step is
  listed under its chain's starter; clicking it opens the whole chain with
  that step selected. Blackrock Depths for a Human Paladin: 17 chains
  instead of 26 rows.
- Dungeon and raid quests with a level below the instance in the data (for
  example Rocknot's Ale, level 1 in Blackrock Depths) show and sort by the
  instance range instead ([52-60D]). The quest data is not changed.
- Faction, race and class: the list no longer assumes Horde when the game
  has not answered yet (the button reads "Both factions" until it does).
  It asks again before every list and chain build and when you enter the
  world. Race- and class-only quests (for example the Dwarf Paladin "The
  Tome of Divinity") are shown only to that race and class, unless "Show
  Horde" / "Show Alliance" is on. That button is per session and is off
  after a reload.
- Data: QuestieDB Forever 1.1.6 (QuestDB + SpawnDB). Spawn data loads out of
  combat only. 96.3% of quests have a pickup or turn-in spot; only 38.4%
  (2,336 of 6,084) have objective coordinates; 2,391 item objectives have no
  dropper or container spots. It is a plain text search, not a smart one.


## AH: !price auto-reply cooldown settings (0.3.40)

0.3.40 adds on/off switches and settable values for the !price whisper auto-reply
cooldown: a per-sender cooldown (default on, 10 seconds) and an overall rate
limit (default on, 5 sends per 60 seconds), plus the blocked-send auto-disable
count (default 2). Set them in the AH tab Options menu or with `/ahp cooldown`,
`/ahp rate`, and `/ahp block`. Old SavedVariables keep the previous defaults
until you change them. `/ahp` status and `/ahp help` list the current values.


## Mining: pick a zone first, and zones ranked by veins per hour (0.3.37)

- Zone tab: your zone is the top row, then every zone with ore data in name
  order. Type in the search box to find a zone (for example "fer" for
  Feralas) and click it to see the ores there, best estimate first. Search
  again (for example "mith"), click an ore, then Build route draws the loop
  in that zone. "All zones" goes back to the full list.
- Ore tab: click an ore to see every zone that has it. "All ores" goes back.
  Picking an ore and then a zone works as before. The order follows two
  Forever guides (the standard):
  1. Zones the Wowhead Forever Mining guide recommends for that ore
     (wowhead.com/forever/guide/professions/mining/overview-leveling, Nodge,
     updated Nov 21 2026), in Icy Veins' order where Icy Veins names them too.
  2. Zones only the Icy Veins Forever guide recommends
     (icy-veins.com/wow-forever/mining-leveling-guide, updated Nov 4 2026),
     in Icy Veins' order. The Ore tab has a Faction control (Auto, Alliance,
     Horde). Auto is the default and follows your character; Alliance and
     Horde pin that Icy Veins list. The choice is saved. It only changes
     Copper, Tin and Silver (the Icy Veins lists that differ by faction).
  3. Every other zone, best estimated veins per hour first (below).
  Guide rows say "Wowhead + Icy Veins", "Wowhead pick" or "Icy Veins pick"
  and the tooltip names the guide, the skill band and the link. If the two
  guides disagree, Wowhead Forever wins. A guide zone whose veins are only
  on one Forever source (for example Azshara for Mithril) shows
  "Wowhead pick, unconfirmed (1 source)"; clicking it builds a route of
  unconfirmed stops. Those stops do not count in the veins/hr estimate
  until you mark them confirmed. A guide zone with no shipped locations at
  all still shows "no route data"; clicking it only says so in chat, it
  never builds a route.
  Wowhead Forever's guide stops at skill 225, so for thorium only Icy Veins'
  picks are listed first (tagged Icy Veins only). For Dark Iron, the ooze
  ores and Greater Moonstone neither guide names zones; the tooltip says
  "Not confirmed by Wowhead Forever" and the order is the estimate only.
  The Zone tab is not changed: ores there are ranked by the estimate, with
  the guide line in the tooltip.
- Each ranked row shows "~N veins/hr est." (or "~N/hr est." when the row is
  narrow). This is an estimate, not a measurement:
  veins per hour = veins x 3600 / (travel yards / 14 + veins x 5), where the
  travel is the straight-line loop between stops plus the walk between the
  veins at each stop, at 100% mounted speed (14 yards a second), with 5
  seconds to mine each vein. It does not count respawn timers, other players,
  mobs, terrain or flying paths, so you will likely mine fewer. A zone with
  few veins close together can rank high even though you would wait for
  respawns there. Hover a row for the details.
- Only vein locations confirmed by two Forever sources (the Wowhead Forever
  map plus ForeverDB spots), plus veins you have marked confirmed in game,
  get an estimate, and only with 5 or more such veins. One-source Forever
  veins (unconfirmed) are drawn on the route as hollow gray pins, but they
  stay out of the estimate until you confirm them. Zones with only
  GatherMate2 nodes or unconfirmed veins come next (no estimate unless
  you have confirmed enough), and "zones only" (no locations yet) are last.
- Zone sizes come from the game client. If the client gives none, there is
  no estimate.

## Mining: Build route and Show on map always answer (0.3.37)

In 0.3.36 both buttons on the Mining tab looked dead when the picked ore had
no confirmed nodes in the zone (Feralas with Mithril): the route was rebuilt
silently, the status line stayed the same, and nothing was drawn. Now every
click prints one chat line and stamps the status line with the time:

- No nodes: "No confirmed Mithril Deposit nodes in Feralas, so there is no
  route to draw." plus up to four zones where a route can really be drawn
  (zones with GatherMate2 nodes you recorded or imported, or Wowhead Forever
  coordinates shipped with Price Notes), most nodes first. Zones are never
  guessed. If no zone has data, it says how to get some.
- Nodes found: "Route built: ..." with where it is drawn; the open Price Notes
  map shows it right away.
- Show on map opens the zone on the Price Notes map (rebuilding first if the
  last route was for another zone or ore) and says whether there is a route.
- No ore picked, or routes off under Options: the click says what to do.

## Mining: vein locations for the Classic-named ores (0.3.37)

Price Notes now ships vein locations for Mithril Deposit (Feralas included),
Copper, Tin, Silver, Iron, Gold, Truesilver, Small and Rich Thorium, Ooze
Covered Mithril and Ooze Covered Thorium, plus more zones for Poor Copper
Vein and Dark Iron Deposit (Searing Gorge). They are used when GatherMate2 has
no nodes for that ore in the zone.

Two-source zones (0.3.37) come from the Wowhead Forever map of that vein,
checked against spots ForeverDB players recorded in Forever (at least one
on a Wowhead pin). No Classic data is used. Mithril two-source zones: The
Hinterlands, Tanaris, Desolace, Badlands, Stranglethorn Vale, Feralas
(60 veins), Arathi Highlands, Felwood, Alterac Mountains, Riverglades,
Thousand Needles and Hillsbrad Foothills.

0.3.38 also ships veins only one Forever source shows (a Wowhead Forever
pin with no ForeverDB match, or a ForeverDB Forever spot with no Wowhead
pin) as unconfirmed stops. They draw as hollow gray pins with the tooltip
"Unconfirmed (1 source)". They are not written into the veins/hr estimate
or the two-source ranking until you confirm them. Shipped data files are
never edited in game. As you mine, a successful Mining cast near an
unconfirmed stop (within about 40 yards, or 3% of the zone map) marks
the nearest one confirmed. You can also right-click a stop on the Price
Notes map: "Mark confirmed", "Not here (hide)", or "Reset". Marks are
saved account-wide in SavedVariables. A confirmed unconfirmed-vein then
counts in the estimate and in routes like a two-source vein. Hidden
stops are not drawn.

## Best in Slot: raid-row notes (0.3.36)

Each raid item in the BIS window (Raid tab) has a note under it, also shown as
the first line of its tooltip:
- "Not top pick: <item> ranked higher (<sources>)": a raid or non-raid piece
  for the same slot ranks higher (more sources list it, then the best rank a
  source gives). For rings and trinkets it takes two pieces you can wear together.
- "Non-raid <item> has better stats for <spec>": the item's MythicSim score
  (simulated WoW Forever stat values) is more than 5% higher AND Wowhead
  Forever's stat priority favors it too; item stats must match on Wowhead
  Forever and ForeverDB. Damage stats only (Stamina and armor not counted).
- "stat comparison unconfirmed": the sources do not cover it (healers, tanks,
  weapons, procs and Use effects, or the sources disagree). Never shown as better.
- "Top pick in these lists": nothing ranks higher.
A color key sits under the info line on the Raid tab (green Top pick, orange
Not top pick, red Better non-raid stats, gray Stats unconfirmed); hover it, or
the info line, for the full meanings and the row tag colors. Each part of a
note is drawn in its own key color.
Details and sources: ForeverPriceNotes_BISDB/README.md.

## Best in Slot: item check and item tooltips (0.3.36)

Item check: with the BIS window open, Shift-click an item (in your bags, on
your character page, or a link someone sent you in chat) while no chat box is
open and no text box has focus. The window takes the item and shows an Item
check panel in place of the list: the item name and slot, whether it is on the
list for the class, spec, level range and faction picked above (rank in its
slot, number of sources, raid or non-raid, unconfirmed), the pieces ranked
higher (or the top picks) with their sources, and the same stat note as raid
rows (red: a non-raid piece has better stats; gray: stat comparison
unconfirmed). Stats are compared only for raid items; for any other item the
panel says the comparison is unconfirmed. Change class, spec, level or faction
to check it for someone else (race does not matter). Clear (or the Non-Raid /
Raid buttons) goes back to the list. With a chat box open, Shift-click links
the item in chat as before.

Item tooltips: hovering gear adds up to 4 short lines for your own class, the
spec you last picked in the BIS window, your level range and faction, for
example "BiS pick for Fury L60 (3 sources)" (green) or "BiS rank 3 for Fury
L60 Finger (2 sources)" (orange) followed by "Better: <item> (<sources>)".
Only gear your class can use (or that is on your list) gets a line. The BIS
data loads on the first gear hover (never at login or in combat).
/pnotes bistip off hides the lines; /pnotes bistip on shows them again.

## Data sources on the dungeon floor maps

- **Floor art** (69 floors in 26 dungeons and raids): Blizzard's own map
  tiles from the game files, referenced by file ID (no art ships here).
- **Gold boss pins** (107): Blizzard's Dungeon Journal map positions
  (MoP Classic 5.5.4.71089 data), only where the dungeon layout is the
  classic one. Not checked in game.
- **Purple boss and quest pins**: private-server data from **CMaNGOS
  classic-db** (World of Warcraft 1.12 emulator spawn tables,
  https://github.com/cmangos/classic-db). Every such pin is purple with a
  white center, its tooltip says "Private server data", and a small
  "Private server data" legend shows on the map while one is on screen.
  Positions are 1.12 private-server data, not Forever data, and are not
  checked in game. Where the Dungeon Journal has a boss, the Journal pin is
  used and no private duplicate is shown.
  - CMaNGOS classic-db is licensed under the GNU General Public License
    v3; the full text is in `LICENSE-CMaNGOS.txt`.
  - Its copyright notice is in `COPYRIGHT-CMaNGOS.md`: World of Warcraft
    content is copyright Blizzard Entertainment; CMaNGOS uses it as a
    non-commercial demo. Price Notes is free and non-commercial, ships only
    a small derived pin table (`MapDungeonPrivate.lua`), not the database.

## Other data

- Quest and spawn data: QuestieDB Forever 1.1.6 (GPLv3), in the
  ForeverPriceNotes_QuestDB and ForeverPriceNotes_SpawnDB folders; see
  their README.md and LICENSE.txt.

## AH tab (0.3.37): Forever AH Prices merged into Price Notes

Forever AH Prices 0.1.19 is now part of Price Notes as the fixed **AH** tab
(left of Mining). Everything it did still works:

- Item tooltips: the "Auction prices (per item)" lines for every house, or one
  house (`/ahp mode`, `/ahp house <id>`). Default house is 111.
- Click an item link in chat: Whisper / Party / Guild buttons send its prices
  (`/ahp tell`, `/ahp party`, `/ahp guild` too).
- Auto-reply: a whisper with an item link and the trigger word (`!price`,
  `/ahp trigger`) gets the prices back, Battle.net whispers too
  (`/ahp auto`, `/ahp bnauto`).
  0.3.42: if the reply house has no listing, the reply uses the other houses
  in Data.lua; if no house lists the item, the friend gets their own item
  link back followed by "is not currently in AH". With no price data loaded
  at all, it still stays quiet. Cooldown, rate limit and chat lockdown work
  as before.
- Blue bag dot when house 111 is at most vendor price plus the margin, or not
  listed (vendor-sellable items only; `/ahp vendordot`).
- Search and browse: the AH tab (was the search window), laid out like
  WoW Forever's own Auction House Browse page. See "Browsing" below.
  `/ahp search <words>` and `/pnotes ah <words>` open the tab with that search.
- "House 111 prices as of 14:20 (2h ago)" under the list; it turns orange
  and says "stale" after 6 hours. Calc mats keeps its own "as of" line.
- One minimap button (Price Notes); `/ahp minimap` explains this.

### Browsing (like the Forever Auction House)

- Categories on the left, the same ones and in the same order as Forever's
  Auction House: Weapons (One-Handed, Two-Handed, Ranged, Miscellaneous and
  their weapon types), Armor (Plate, Mail, Leather, Cloth with Head ...
  Relic slots, chest including robes; Relic; Miscellaneous: Neck, Cloak,
  Finger, Trinket, Held In Off-hand, Shields, Shirt), Containers (Bags,
  Ammo, Reagent bags), Consumables, Trade Goods, Projectile, Recipes (one
  per profession, Book last), Quest Items, Miscellaneous, WoW Token. Click
  a category to open it, click it again to close it.
- Search box: name words (all must match), or "quotes" for the exact name.
  With a category picked, the search stays inside it.
- Filter: level range (Min / Max required level), Usable items, rarity
  (Poor ... Legendary), Reset filters. The button shows how many are on.
- Columns: Name (icon, quality color), Level, Qty, Unit Price, House; click
  a header to sort, click again to reverse.
- Pick a house or All under the search box. Options holds Auto-reply,
  Battle.net, Vendor dots and Tooltip mode.
- Reset (0.3.44, right of Options): one click clears the search box, the
  category and every Filter setting (level range, Usable items, rarity) and
  refreshes the list. The house, the sort and the Options settings stay.
  Closing the window still keeps your search, category and filters until
  you press Reset.
- Click a row: link it in an open chat box (else it is printed in chat).
  Ctrl-click: dressing room. Hover: the item tooltip.
- Search and browse only: the tab never buys and never touches the real
  Auction House.
- What the game must tell us: the price file has prices, names and quality.
  Category, slot and icon come from the game's own item data; required level
  and "usable" need the item in the game's cache, so the tab asks for a few
  items at a time while it is open (never in combat). Until then the Level
  column shows "..." and the result count says how many are still loading.

### Where prices come from

The helper on the Mac is unchanged. It still writes
`ForeverAHPrices/Data.lua`, so the `ForeverAHPrices` folder stays, now as a
small data-only addon (0.2.0: Data.lua + PriceAPI.lua, no code of its own).
Keep it enabled. Keep its Data.lua exactly as it is (on Tim's Mac it is a
symlink to the helper's live copy).

### Settings

Your Forever AH Prices settings are copied once into Price Notes
(`ForeverPriceNotesDB.ah`) the first time Price Notes loads with the
data-only folder. The old `ForeverAHPricesDB` is left untouched.

### If the old addon is still installed

If the old 0.1.x ForeverAHPrices (with its own Core.lua) is still enabled,
it keeps the tooltips, dots, replies and /ahp, and Price Notes stays quiet
so nothing shows twice. The AH tab says so. Install the data-only folder
from this zip to finish the move.
