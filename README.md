# Notes 0.20.14 (ForeverPriceNotes)

Notes addon for **World of Warcraft Forever** (interface 16001). Account-wide notes with item and quest links, rearrangeable note tabs, AH prices, maps with pins, kill and gold trackers, a Quests tab, calculator, Best in Slot / Gear Plan / Tier / PvP tabs, Mining and Professions tabs (trainers, patterns, and crafting materials), a waypoint arrow, and an Explorer guide for remaining unexplored subzones. See `ForeverPriceNotes/README.md` for the full feature notes per version, `CHANGELOG.md` for 0.16.0, and `HANDOFF.md` for the handoff notes.

## 0.20.14

- Settings option **Keep my place when I close Notes** (default on). Reopening Notes goes back to the tab you were on, including the Quests search, filters, selected quest and scroll. Turn it off to open on your note with a clean Quests tab. `/pnotes keepplace on|off`.

## 0.20.13

- Quests tab: pickup and turn-in pins, and the map that opens for a quest, now use the correct zone map (for example Wetlands quests no longer open Blasted Lands).

## 0.20.12

- The Quests **Track in note ▾** button opens a dropdown of note tabs. Pick a tab to track or untrack the selected quest there, or choose **New…** to name a new tab and track the quest in it without leaving Quests. Escape closes the dropdown first.

## 0.20.11

- Copy chat click-and-drag selection works again on Forever 1.60.1. The box no longer resizes every frame, a fast drag keeps the press anchor, the last line stays reachable when the client lays the text out taller, and `/pnotes chatcopylog` is an opt-in diagnostic that never stores chat text.

## 0.20.10

- Explorer arrow now points at the real Forever location of each unexplored area (Eastern Plaguelands was up to ~1,200 yards off); explored detection fallback now matches Forever's redrawn map art.

## 0.20.9

- Travel Arrow button tooltips (`<`, `>`, Stop, and close) sit outside the arrow so the direction and yards stay visible. Placement tries below, then above, then a side, and uses the first fit that stays on screen without covering the arrow.
- The `<` and `>` tips say `Previous unexplored area` and `Next unexplored area`.

## 0.20.8

- Quest search matches a group title (zone, dungeon, raid, wing) and lists every quest in that group that still passes the other filters. Searching `deadmines` lists all 6 Deadmines quests plus 92819 under Westfall.
- While a search is active, each group header shows the matching quest count, including a closed wing, for example `The Deadmines (6)`. `Quests (N)` stays the unique match count. The search footer says `N rows`.
- Group titles sort without a leading `The `, so The Deadmines sorts under D. The displayed title is unchanged.
- While the Dungeon chip is on, dungeon-typed quests list only under their dungeon group.
- Two area ids that resolve to the same displayed name no longer share a header, and titles never show a raw area id. Unnamed areas merge into one `Unknown zone` group. Area 133 shows `Gnomeregan (New Tinkertown Old)`.
- Search trims spaces and ignores apostrophes and punctuation. A leading `The ` is stripped from the query only. A query that is only spaces or punctuation is no search. Data-addon load errors distinguish turned off, missing, corrupt, wrong version, and combat. The Missing rewards row uses that real error.
- The Explorer waypoint arrow's `<` and `>` buttons stay clickable in combat. The arrow body, close, and Stop stay click-through in combat.
- Search matches `ahn qiraj` and `van cleef`. A missing data folder is reported as missing even when the enable state is 0.
- Quest World folds spawn names on first use, and prefix hits such as `The Black Anvil` rank before the result cap. Auction House exact search keeps spaces. `!item` shows the real Reward DB load error.

## 0.20.7

- Mining minimap route nodes are hollow gold outlines so WoW's gold ore-tracking dots stay visible. Minimap route opacity is adjustable (default 0.6).
- Mining routes can run Clockwise or Counterclockwise. The arrow has **< Prev** and **Next >** on a row below the chevron.
- Mount Hyjal roads keep the same node numbers. Count up or down with the Options control or `/fmine count up|down|toggle`.

## 0.20.6

- The World Map Explorer button draws above the map canvas, stays on `UIParent`, and sits at `(12, 32)` so the `Player:` coordinates stay visible.
- Toggling the World Map between windowed and maximized re-places the button while the map is open, then once more on the next drawn frame.

## 0.20.5

- Explorer guides remaining unexplored subzones on the Travel Arrow in all 43 Explore Azeroth zones, nearest-first, and auto-advances on discovery.
- Toggle it from the Map tab, the World Map overlay button, or `/pnotes explore`. `/pnotes explore stop` stops it.
- Copy chat no longer goes blank when chat history includes protected Battle.net presence lines. Those lines show as `[protected Battle.net line]` and the status bar says `N protected`.

## 0.20.4

- Track mats overlay stays visible through the whole scrolled note. The EditBox is hidden with alpha while the overlay is showing, and toggling Track mats keeps the current scroll position.
- Overlay line 1 uses the same insets as the EditBox and stays below the Track mats button row.

## 0.20.3

- Mining minimap overlay no longer crashes when some route stops sit outside the minimap radius.
- Rotating minimap uses East-West / North-South zone size, so the route stays on the terrain.
- The mining arrow has a **Next >** button: left-click next stop, right-click previous stop. Lock still allows the click. Combat dims the button and lets clicks pass through.
- Mount Hyjal Heavy/Rich Thorium uses a real-road preset: **Full Zone** (116 stops, open) or **South & West** (63-stop loop). Other zones keep the existing loop.

## 0.20.2

- Track mats Off shows **Track mats: Off**. Highlighting lines while Track mats is already on tracks that selection. Right-clicking highlighted text keeps the highlight and opens the Notes menu.

## 0.20.1

- Hovering a profession link such as `[Enchanting]` no longer opens the TradeSkill window. Item, spell, enchant, and quest links still show their tooltips.
- Track mats overlay height is measured after the overlay is shown, so a long note can scroll to the last line. Turning Track mats Off shrinks the note and clamps the scroll.
- Select lines in a note, then click Track mats (or Track mats (selection) in the right-click menu) to track only those lines. Track all mats restores the full note.

## 0.20.0

- Settings groups are ordered most-used first. The Calc panel has a Gold options button. Closing Notes clears EditBox focus. The window clamps to the screen. The minimap right-click menu adds Quests, BIS, Mining route, Errors, and Settings.
- Quest data loads once after login when a map, minimap, or tracker layer is on. Minimap, tracker, tooltip, kill-tracker, and mining overlay ticks do less idle work.

## 0.19.8

- Opening the PvP tab no longer errors on the list or talent-grid scroll bar. The custom scroll handler is attached before the bar is given a value.

## 0.19.7

- Hovering a player in combat no longer calls `CheckInteractDistance`, `CanInspect`, or `NotifyInspect`. Cached item levels still show.

## 0.19.6

- Each gear item's item level on item tooltips, character sheet and Inspect slot icons, and bag buttons.
- `/pnotes ilvl itemtooltip on|off`, `/pnotes ilvl slots on|off`, and `/pnotes ilvl bags on|off`.

## 0.19.5

- Item level on the Inspect window and on player hover tooltips, using the same character-sheet math.
- `/pnotes ilvl inspect on|off` and `/pnotes ilvl tooltip on|off`.

## 0.19.4

- **Errors tab** with a built-in error catcher, a red minimap dot, and one chat alert.
- **BG Tracker validated record editor:** per-BG edit popup, live W/L/RP validation including the Tuesday Call to Arms changeover split, and `/pnotes bgtracker set` (`/pnotes bg set`).
- **Quest tab QuestieDB 1.1.16 DB rebuild:** QuestDB 0.4.2 with 6,150 quests (+66 new) and 59 factions including The Watchers; SpawnDB 0.1.1; RewardDB 0.4.3; MobNames; RepLogic. 137 dropped start/end locations and 12 NPCs were preserved, 12 spawnless Outland chests are hidden from `!item`, and Davil's Libram was restored.

## Install

1. Download this repository (Code > Download ZIP) and unzip it.
2. Copy the `ForeverPriceNotes*` folders into the `Interface/AddOns` folder of your WoW Forever installation. Copy `ForeverAHPrices` only if that folder is not already in AddOns. Never replace an existing `ForeverAHPrices` folder. That folder's `Data.lua` is a live symlink on a machine that uses the AH price helper, and replacing the folder would break it.
3. `ForeverAHPrices/Data.lua` is not in this repository. On a machine that uses the AH price helper it is a symlink to the helper's live price file. Do not delete that symlink and do not replace it with a normal file. This repo ships `ForeverAHPrices/Data.lua.example` only, and git ignores `Data.lua`.
4. If you have no helper and no symlink, copy `Data.lua.example` to `Data.lua` in that same folder. The addon can then load with empty prices. Notes shows no auction prices until real data is there.
5. Restart the game (or type `/reload`) and enable **Notes** in the AddOns list on the character screen.
