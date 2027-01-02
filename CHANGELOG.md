# Changelog

## 0.20.14 (2 Jan 2027): Keep my place when I close Notes

- New Settings option **Keep my place when I close Notes** (`/pnotes keepplace on|off`). Default: on. On: a plain reopen (minimap button or bare `/pnotes`) goes back to the tab you were on, with the Quests search, filters, selected quest and scroll where you left them, even after `/reload` or logging out. Off: Notes opens on your note, and the Quests tab starts clean, the same as 0.3.48.
- The note still opens at the top. Slash commands and buttons that name a tab or quest still open what they name. `/pnotes quest <text>` and opening a quest by id still start clean, then apply. Clear still empties the Quests tab, and that clean state is what a later reopen shows.
- Review fixes: an in-window tab switch keeps the live Tier class and Gold sessions list or detail. Leaving Quests for Settings saves the Settings view. Saved character, profession, reward category, and Tier option values that are not real choices fall back cleanly. The Quests search box stays at 80 letters.
- After login or `/reload`, saving one view no longer replaces the saved place of views that have not been opened yet. `/pnotes quest close` saves view notes.
- With the option off, Notes does not write or clear the saved place. Turning the option back on restores the last place saved while it was on.
- A Tier or Sessions tab used while the option was off keeps that live place when the option is turned back on. A view not opened yet still restores its saved place. While the option is off, validation does not rewrite `db.place`.
- Version 0.20.14 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/keep_place_0214.lua`. Checksums: `ForeverPriceNotes_v0.20.14.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.13 (2 Jan 2027): Quests tab pickup and turn-in maps

- Quests tab: pickup and turn-in pins, and the map that opens for a quest, now use the correct zone map (for example Wetlands quests no longer open Blasted Lands).
- Pickup and turn-in rows already store a uiMapID in slot 4. The pin planner now uses that map id directly. `Quest_UiMap` still treats its argument as an areaID, which is what objective pins and `QS.MapFor` need. 65 `data.ui` keys are also uiMap values (1 of those maps to itself), so treating a uiMapID as an area sent Wetlands map 1437 to Blasted Lands 1419.
- Version 0.20.13 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/quest_map_all.lua`. Checksums: `ForeverPriceNotes_v0.20.13.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.12 (2 Jan 2027): Quests Track in note dropdown

- The Quests detail **Track in note** button opens a dropdown of every note tab, in the same order as the Notes tab bar. Tabs that already track the selected quest show a check mark. Clicking a checked tab untracks the quest there; clicking an unchecked tab tracks it there. Chat lines, `Linked_Refresh`, and layout stay the same as the old button.
- The last item is **New…**. It opens the same name prompt as the Notes **+** tab button. The quest selected when **New…** is clicked is the one tracked on OK. If that quest is gone, the tab is still created and chat says it was not tracked. Cancel, Escape, and an empty name do nothing. The Notes view stays on Quests.
- The button reads **Track in note ▾** when the quest is tracked nowhere, **Tracked in \<name\> ▾** when it is tracked in one tab, and **Tracked in N notes ▾** when it is tracked in several. Long names end in **...** and the tooltip shows the full text. The tooltip also says to pick a note to track this quest in, and that checked notes already track it.
- The dropdown is the addon's own frame. It closes on a second click of the button, picking an item, Escape, an outside click, a quest selection change, leaving the Quests tab, a window resize, and hiding the window. Escape closes only the dropdown; a second Escape closes Notes. The same Escape hold is used for the Quests Rep dropdown. It does not reopen on the same click. It scrolls when there are more tabs than fit, and it stays inside the window.
- The existing new-tab prompt is reused. The fallback prompt still calls `SetAutoFocus(false)` and does not focus on show. In game, Blizzard's `StaticPopup` name dialog may still focus its edit box on show, matching the Notes **+** button.
- Version 0.20.12 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/quest_track_dropdown_0212.lua`. Checksums: `ForeverPriceNotes_v0.20.12.FILES.SHA256SUMS`. Mockups: `docs/mockups/0.20.12/`. Not installed or checked in game yet.

## 0.20.11 (1 Jan 2027): Copy chat drag-select on Forever 1.60.1

- Click-dragging across a line in the Copy chat box highlights the text again. On Forever 1.60.1, a multi-line EditBox `SetHeight` fired `OnTextChanged(self, false)` on the next frame, and the laid-out height differed from the measure height plus 12, so the box resized every frame and wiped `HighlightText`.
- `OnTextChanged` now ignores an unchanged non-user text change. `fitEditHeight` compares the cached `C.editSetH` / `C.editSetW` and calls `SetHeight` and `UpdateScrollChildRect` only when the size changes.
- A fast drag keeps the press anchor. The first non-echo `OnCursorChanged` after `OnMouseDown` sets the anchor, even if the mouse has already moved more than 4 px.
- Probe clears set `C.probing` so they do not fire a needless `OnTextChanged`. The scroll child is a plain Frame, the edit box calls `EnableMouse(true)`, and the popup moves from a title-bar drag region.
- If the client lays the EditBox out taller than the height we set, the plain scroll child grows to that laid-out height so the last line can still be scrolled into view. If the view was already at the bottom, it stays there. The EditBox itself is never resized from that path.
- Opt-in `/pnotes chatcopylog on|off|clear` records OnTextChanged, SetHeight, OnMouseDown, OnCursorChanged, HighlightText, and OnMouseUp, including the press position, the first OnCursorChanged, and the highlight range. Off by default, capped, and never stores chat text. `/pnotes chatcopylog` prints the kept entries even when logging is off.
- Version 0.20.11 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/chat_copy/`. Checksums: `ForeverPriceNotes_v0.20.11.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.10 (31 Dec 2026): Explorer Forever coordinates and texture fallback

- Explorer arrow now points at the real Forever location of each unexplored area (Eastern Plaguelands was up to ~1,200 yards off); explored detection fallback now matches Forever's redrawn map art.
- Version 0.20.10 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/explorer_coords_02010.lua`. Checksums: `ForeverPriceNotes_v0.20.10.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.9 (31 Dec 2026): Travel Arrow button tooltips stay off the arrow

- Hovering the Travel Arrow `<`, `>`, Stop, or close button no longer covers the arrow, its label, or the yards line. Each of those tooltips uses `ANCHOR_NONE` and sits outside the arrow frame: below, then above, then left, then right. The room checks use all four frame edges times the effective scale, so `/wayp size` is included.
- The `<` and `>` tips are `Previous unexplored area` and `Next unexplored area`. The in-combat note stays in the README.
- Click behavior, combat click-through, and drag are unchanged. The tooltip is the non-secure `GameTooltip`.
- Review fixes: the tooltip stays on screen sideways, flips above only when there is room above, and sits beside the arrow when neither vertical side fits. Placement is checked again on the next frame after `Show`, and that pass does nothing if the tooltip was hidden or taken by another owner.
- Re-review: GameTooltip clamp state is left unchanged. Placement tries below, above, left, then right, and uses the first fit that stays fully on screen without overlapping the arrow. If none fits, it uses the clamped placement that overlaps the arrow the least.
- Version 0.20.9 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/arrow_tooltip_0209.lua`. Checksums: `ForeverPriceNotes_v0.20.9.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.8 (30 Dec 2026): Quest search, group titles, Dungeon chip, data-addon load messages

- Quest search matches a group title and lists every quest in that group that still passes the other filters. Searching `deadmines` lists all 6 Deadmines quests plus 92819 under Westfall.
- Search headers show the matching quest count, including a closed wing. `Quests (N)` stays the unique match count, including short searches whose groups stay closed. While searching, the footer says `N rows` for the quest rows listed. With no search, headers keep done/total and the footer says `N shown`.
- Group titles match only at the start of a word, and only once the query is at least 3 letters. Quest names still use substring matching, so `ore` does not list every quest in Elwynn Forest.
- Group titles sort ignoring a leading `The `. Display is unchanged.
- The Dungeon chip lists dungeon-typed quests only under their dungeon group.
- Duplicate displayed group titles never show a raw area id. Unnamed areas merge into one `Unknown zone` group. Area 133 shows `Gnomeregan (New Tinkertown Old)`.
- Search ignores case, apostrophes, and punctuation, and trims spaces. A leading `The ` is stripped from the query only, so `the` and `th` still match titles that contain them, and `the deadmines` matches Deadmines. A query that is only spaces or punctuation is no search. `ahnqiraj`, `ahn qiraj`, `van cleef`, `vancleef`, `dire maul north`, and `deadmines ` match. A spaceless match counts only when it starts at the start of a word, so `heart` does not match `The Art of the Armorsmith`. Common accents fold to plain letters. A chain starter that does not match is not listed.
- Quests tab browse for `deadmines` stayed under 15 ms in `tests/quests_0208.lua`. Quest World folds names into parallel arrays per group on the first search, and stores the spaceless form only when it differs. Spawn adopt no longer folds every name up front. The first search after spawn load takes about 46-64 ms. Later searches at limit 6 take about 3-5 ms. Best of 3: `shield` 4.6 ms, `deadmines` 4.3 ms, `wolf` 4.5 ms, `ore` 5.3 ms, `sword` 4.7 ms. Memory after the first search is +3,535 KB above `main`, and was +9,776 KB. A later Quest World search keeps only the best rows for the cap. The spaceless retry runs only when the query or the name has a space.
- Quest World, Reward search, and Gear Plan rank prefix hits with `ns.SearchPrefixRank` before the result cap, including names that start with `The `. `the black` shows `The Black Anvil` first in Quest World objects at limits 6 and 8.
- `!item` passes through the real Reward DB load error after the login preload, including a missing folder, corrupt data, and a wrong version. With item replies or auto replies off, nothing was tried, and the line still says the item data is not loaded yet. In combat it still says item data loads only out of combat. A whisper never loads Reward data.
- Auction House exact search keeps spaces, so `LinenCloth` does not match `Linen Cloth`. A quoted name that starts with `The` still matches.
- A missing dependency names the addon that is actually missing, or says a required addon is missing when that name is unknown.
- Data-addon loads report turned off, missing folder, corrupt, wrong version, and combat as separate messages. LoadAddOn's reason wins over the enable state, so a missing folder is not reported as turned off. A turned-off addon asks you to enable it, then log out and back in. Crafting mats messages use plural agreement. Missing rewards uses that real Reward DB error, including a required addon that is turned off, and keeps a failed load until the row is clicked or the tab reopens. Quests tab lines say the real load error out of combat.
- Auction House exact search matches a quoted name that starts with `The`.
- The Explorer waypoint arrow's `<` and `>` buttons stay clickable in combat. The arrow body, close, and Stop stay click-through in combat.
- Quest World clears its search index when spawn data loads again.
- The outside check kit updated its Dungeon chip and search-count expectations for 0.20.8. That kit is not in this repository.
- Version 0.20.8 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/quests_0208.lua`. Checksums: `ForeverPriceNotes_v0.20.8.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.7 (28 Dec 2026): Mining minimap hollow nodes, opacity, route direction, Prev

- Mining minimap route nodes are hollow gold outlines (12 px, 2 px stroke) with a transparent center, so WoW's gold Find Minerals blip stays visible. Route lines stop at the outline edge. World map and Notes map markers are unchanged.
- Minimap route opacity is saved as `ForeverPriceNotesDB.mining.minimapAlpha` (default 0.6, range 0.1-1.0, step 0.05). It applies live to minimap lines and node outlines. Set it with the Mining Options slider under Minimap lines, the Settings tab slider, `/fmine minialpha <0.1-1>`, or `/pnotes mining minialpha <0.1-1>`.
- Route direction is saved as `ForeverPriceNotesDB.mining.direction` (`cw` or `ccw`) only after the player picks. Until then each route keeps its own north-up order. The Options toggle sits next to Route on, and Settings shows a labeled Clockwise / Counterclockwise control. Slash: `/fmine dir cw|ccw|toggle` and `/pnotes mining dir cw|ccw|toggle`.
- The mining arrow has a visible **< Prev** button on a row below the chevron, with **Next >** on the same row. Right-click on Next still steps back. `/fmine arrow prev` and `/pnotes mining arrow prev` do the same. Prev and Next follow the chosen direction. Both stay click-through in combat.
- Review fixes: square-edge line trim, non-overlapping outline corners, quiet opacity sliders, and Options layout that still fits at 262x258.
- Follow-up: `InitDB` is declared before the quiet setters, minimap lines meet the outline edge, and the narrow Options direction label drops the `Direction:` prefix so it fits.
- Minimap node outlines hide when any corner of the 12 px square would stick out past the round minimap edge. A line to a hidden outline runs to the node point instead of stopping at the undrawn square. Slider drags stop if the panel hides or the left mouse button is released. Settings direction changes are silent. With no route and no saved direction, the label says Direction: Not set. An existing saved arrow position moves down by 42 times the arrow scale once so the taller frame keeps the same top edge. The Mining Options opacity slider skips an unchanged value.
- Mount Hyjal presets and open roads keep one fixed node order and numbering. `ForeverPriceNotesDB.mining.roadCount` is `up` or `down` (default `up`) and is separate from `mining.direction`. Counting up, Next and arrival go 1, 2, 3. Counting down, they go 3, 2, 1. While a road is the current route, the Options and Settings control shows Count: Up or Count: Down. Slash: `/fmine count up|down|toggle` and `/pnotes mining count up|down|toggle`. `/fmine dir` on a road says to use `/fmine count`. Zone loops still use Clockwise and Counterclockwise. On a road, the Settings direction row label, command, and tooltip say Road count and the count slash. Mining arrow restore converts saved UIParent units into the arrow's scaled units. South & West skips the duplicate Tainted Foothills stop so Prev from 1 reaches 62 in one press. A scale or settings change during an arrow drag does not snap the arrow back. Hide or combat during a drag saves the spot where the drag stopped.
- Version 0.20.7 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/mining_0207.lua`. Checksums: `ForeverPriceNotes_v0.20.7.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.6 (27 Dec 2026): World Map Explorer button visibility

- The World Map **Explorer** button (`FPNExplorerWorldBtn`) now uses a strata and frame level above `WorldMapFrame` and its `MapCanvas` layers. On WoW Forever 1.60.1 the windowed map is `MEDIUM` level 1, and matching that strata buried the button behind the canvas. Windowed, `HIGH`, and `DIALOG` maps place the button on `DIALOG` at `math.max(level + 20, 500)`. `FULLSCREEN` and `FULLSCREEN_DIALOG` maps use `FULLSCREEN_DIALOG` at `math.max(level + 20, 5000)`. A `TOOLTIP` map uses `TOOLTIP` at the same 5000 floor.
- The button stays parented to `UIParent`. `HookWorldMap()` also hooks `WorldMapFrame` `OnSizeChanged` so a windowed/maximized toggle while the map is open re-applies strata, level, and anchor, then re-places the button once more on the next drawn frame. A hidden button stays hidden.
- `PlaceWorldButton()` anchors at `("BOTTOMLEFT", WorldMapFrame, "BOTTOMLEFT", 12, 32)` so the button clears the `Player:` coordinates text.
- Version 0.20.6 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/notes_0206.lua`. Checksums: `ForeverPriceNotes_v0.20.6.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.5 (27 Dec 2026): Explorer Legacy Point way-arrow guide

- **Explorer** walks remaining unexplored subzones in any of the 43 Explore Azeroth zones (549 areas, including Mount Hyjal and Shen'dralas). The Travel Arrow points nearest-first and auto-advances when a subzone is discovered.
- Live completion uses `GetAchievementNumCriteria` / `GetAchievementCriteriaInfo` (`assetID` equals `WorldMapOverlay.ID`). If that API is missing or returns 0 criteria, Notes falls back to `C_MapExplorationInfo.GetExploredMapTextures`.
- Toggle Explorer from the Map tab coord bar, the World Map overlay button, or `/pnotes explore` (`/notes explore`). `/pnotes explore stop` stops it. Events and the 1.0s refresh run only while Explorer is active.
- Explorer mode shows the subzone label plus Prev, Next, and Stop on the Travel Arrow, and does not auto-clear at 10 yards. A manual `TravelArrow_Set` leaves Explorer mode.
- Copy chat stays filled when chat history includes Battle.net presence lines that Forever's `EditBox:SetText` silently rejects. Notes probes each line, replaces only the protected ones with `[protected Battle.net line]`, and counts them as `N protected`.
- Version 0.20.5 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/notes_0205.lua`. Checksums: `ForeverPriceNotes_v0.20.5.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.4 (27 Dec 2026): Track mats overlay scroll, EditBox hide, scroll restore

- Track mats no longer blanks the lower pane when the note is scrolled. The notes ScrollFrame uses a plain Frame scroll child, with the EditBox and overlay as siblings so the ScrollFrame clips the viewport.
- Turning Track mats On hides the EditBox with alpha 0 so its text cannot bleed through at a different scroll offset. Clicking the note focuses the EditBox, hides the overlay, and restores alpha 1. Opening or toggling Track mats never auto-focuses the box.
- Toggling Track mats keeps the current vertical scroll offset, including after the next-frame overlay remeasure, clamped to the valid scroll range.
- Overlay line 1 uses the same text insets as the EditBox and stays below the Track mats button row.
- Version 0.20.4 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/notes_0204.lua`. Checksums: `ForeverPriceNotes_v0.20.4.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.3 (27 Dec 2026): mining minimap crash, rotating minimap, arrow Next >, Mount Hyjal roads

- The mining minimap overlay no longer crashes when some route stops are outside the minimap radius. Dots and lines use a dense pool, and hide skips a missing kid.
- Zone size is East-West then North-South, matching the arrow and route math. A rotating minimap keeps the route on the terrain.
- The mining arrow has a **Next >** button. Left-click advances one stop. Right-click steps back. Lock still allows the click. Combat dims the button and lets the click pass through.
- Mount Hyjal Heavy Thorium and/or Rich Thorium uses a real-road preset: **Full Zone** (116 stops, open, no closing line) or **South & West** (63-stop loop). The Mining tab shows the toggle only for Mount Hyjal. Other zones keep the existing loop.
- Version 0.20.3 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/mining_0203.lua`. Checksums: `ForeverPriceNotes_v0.20.3.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.2 (26 Dec 2026): Track mats Off label, selection while tracking, right-click highlight

- Track mats Off now labels the button **Track mats: Off**. The Off path no longer treats the Lua string `"off"` as On.
- Highlighting lines while Track mats is already On or Sel switches tracking to that selection. Track mats turns Off only when it is already on and there is no current selection.
- Right-clicking highlighted note text keeps the selection highlighted and opens the Notes menu with **Track mats (selection)** enabled. The scroll backdrop also opens that menu. The opening right-click does not dismiss the menu. A leftover item-share flag no longer swallows the Notes menu when no item-share menu opened. A plain left-click still clears the selection.
- After Track mats, Escape, typing, a tab load, or hiding the window clears a selection, a later right-click no longer restores the old highlight from the last drag.
- Moving the caret with the keyboard after a drag clears the remembered selection, so Track mats turns Off instead of tracking the old lines. Right-click still keeps the highlight while the button is down, including when `IsMouseButtonDown` returns `1` or `OnCursorChanged` fires as the button is released.
- Version 0.20.2 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/notes_0202.lua`. Checksums: `ForeverPriceNotes_v0.20.2.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.1 (26 Dec 2026): profession-link hover, Track mats scroll, selective Track mats

- Hovering `[Enchanting]` or another `trade:` link no longer opens the profession window. The hover tooltip says "Profession link" and "Click to open". Item, spell, enchant, quest, achievement, talent, and glyph links still show their usual tooltips. Map location links keep their own hover text.
- Track mats no longer clips the bottom of a long note. The overlay is shown before its height is measured, overlay text is anchored at the top left only, and the scroll range is refreshed after the note grows. Turning Track mats Off shrinks the note and clamps the scroll so no blank space remains.
- Select lines in a note and click **Track mats**, or right-click and choose **Track mats (selection)**, to track only those lines. The button reads **Track mats: Sel**. **Track all mats** tracks the whole note again. Editing the note or turning Track mats Off clears the selection filter. Saved note text is not rewritten.
- Audit follow-up: the Calc input uses the same safe hover filter. The price list, Calc breakdown, Quest detail, Share preview, and Gear Plan notes now size their scroll child from the text and refresh the scroll range.
- Version 0.20.1 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/notes_0201.lua`. Checksums: `ForeverPriceNotes_v0.20.1.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.20.0 (25 Dec 2026): PR A UI and safety, PR B runtime efficiency

- Settings tab groups are reordered most-used first. All 60 switches and slash commands stay. Calculator gold options stay on Quest options; Settings intro names `/pnotes questopts` and the Calc Gold options button.
- Calc panel has a Gold options button that opens Quest options without taking keyboard focus.
- Closing the Notes window (X, Escape, or hide) clears note and calculator EditBox focus. PvP, Professions, and Mining search boxes clear in each panel's OnHide. Hiding Quest options clears the AH cut % EditBox.
- Loot window and BIS dropdown append to UISpecialFrames instead of inserting at the front.
- Restoring a saved window size clamps to the screen minus 40, caps resize bounds, and keeps the title bar on screen.
- Minimap right-click menu keeps BG Tracker, Edit BG Tracker..., and Hide minimap button, and adds Quests, BIS, Mining route On/Off, Errors, and Settings. Hide minimap button is last.
- QuestDB and SpawnDB load once, a few seconds after entering the world, out of combat and outside instances, when a quest map, minimap, or tracker layer is on. Turning one of those layers on mid-session uses the same safe load. Minimap, tracker, and tooltip ticks stay read-only. A missing child addon is latched until `/reload` or the Quests tab retries once.
- Quest minimap pins compare scalar inputs before rebuilding. `UNIT_QUEST_LOG_CHANGED` ignores other units. Rapid `QUEST_LOG_UPDATE` bursts coalesce to one re-plan.
- Once the completed quest list is in, `QUEST_LOG_UPDATE` rebuilds only the in-log set. The gap list builds when the Quests tab or `/pnotes` diagnostics asks.
- Kill tracker hot events register only while the tracker is on and at least one row exists. Existing nameplates are seeded on activate.
- Mining minimap overlay stays shown. Idle ticks hide route kids once, then skip until the route, setting, minimap visibility, or zone changes.
- Version 0.20.0 in the TOC and `Logic.lua` (`ns.VERSION`). `db.version` is unchanged. Targeted tests: `tests/ui_safety_0200.lua`, `tests/minimap_menu_0200.lua`, `tests/speed_0200.lua`. Checksums: `ForeverPriceNotes_v0.20.0.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.19.8 (25 Dec 2026): PvP tab scroll bars no longer call SetVerticalScroll on the panel

- Opening the PvP tab no longer errors with `attempt to call a nil value` from `UIPanelScrollBarTemplate`. `listBar` and `gridBar` are parented to the PvP panel, a plain Frame, and previously called `SetValue` before replacing the template's default `OnValueChanged`, which calls `GetParent():SetVerticalScroll`.
- The custom handler is now attached first, with `barLock` held during initial setup. The template's own scroll buttons call `SetValue`, which now hits our custom `OnValueChanged` handler cleanly, so button `OnClick` and click sounds stay intact.
- Other `UIPanelScrollBarTemplate` sliders parented to a Frame now attach their custom `OnValueChanged` before `SetMinMaxValues`.
- Version 0.19.8 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/pvp_scroll_0198.lua`. Checksums: `ForeverPriceNotes_v0.19.8.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.19.7 (24 Dec 2026): combat hover inspect no longer calls restricted APIs

- Hovering a friendly player in combat no longer calls `CheckInteractDistance`, `CanInspect`, or `NotifyInspect`. Those calls were evaluated before the inspect gate's combat check, so `CheckInteractDistance` on a teammate fired `ADDON_ACTION_BLOCKED` (Warsong Gulch: 179 blocked actions in 6.5 minutes).
- Combat is fail-closed: `InCombatLockdown()` or `UnitAffectingCombat("player")`, including an error or a secret return, skips the inspect. Cached item levels still show on hover in combat.
- Out of combat, a live inspect, the 1.5s throttle, or an open Inspect window still skip `CheckInteractDistance`.
- Version 0.19.7 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/ilvl_inspect_0195.lua`. Checksums: `ForeverPriceNotes_v0.19.7.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.19.6 (24 Dec 2026): item level on gear tooltips, slot icons, and bags

- Item tooltips show `Item Level XX` for equippable gear. Duplicate lines from Blizzard or other addons are skipped.
- Character sheet and Inspect slot icons show each equipped item's item level. Inspect waits for `INSPECT_READY`.
- Bag buttons show gear item level in the bottom-right corner, using the same taint-safe bag reads as keep marks.
- `/pnotes ilvl itemtooltip on|off`, `/pnotes ilvl slots on|off`, `/pnotes ilvl bags on|off`. Settings tab has matching switches.
- Version 0.19.6 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/ilvl_items_0196.lua`. Checksums: `ForeverPriceNotes_v0.19.6.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.19.5 (23 Dec 2026): item level on Inspect and player hover tooltips

- Inspect window and player hover tooltips show the same `Item Level XX.X` average as the character sheet, using `ItemLevelLogic.lua` (slots 1–3 and 5–18, TacoTip / Classic two-hand rule).
- Other players are cached by GUID for 180 seconds. A hover miss inspects in the background only out of combat, with Inspect closed, in range, and throttled. Secret unit values never throw.
- `/pnotes ilvl inspect on|off` and `/pnotes ilvl tooltip on|off`. Existing `/pnotes ilvl` commands stay.
- Version 0.19.5 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/ilvl_inspect_0195.lua`. Checksums: `ForeverPriceNotes_v0.19.5.FILES.SHA256SUMS`. Not installed or checked in game yet.

## 0.19.4 (23 Dec 2026): Errors tab, BG Tracker record editor, and Quest tab QuestieDB 1.1.16 rebuild

- **Errors tab.** A new fixed **Errors** tab, left of PvP, lists Lua errors, blocked actions (ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN), and Lua warnings caught by Notes. Each row shows the addon that caused it, how many times it happened (x42), and the time. Clicking a row shows the full message and stack trace in a read-only box that can be selected and copied with Cmd+C (**Copy** selects all).
- Header: **Session** / **All**, an **Addon** filter (click for the next addon, right-click for the previous), **Capture: On/Off**, **Clear**, and **Copy**.
- The tab reads **Errors (N)** in red when N errors were caught this session.
- Capture chains seterrorhandler and steps aside when !BugGrabber is loaded. Every value from the game is checked with issecretvalue and read inside pcall. Repeats are merged, capture pauses for 3 seconds after more than 20 errors in one second (one notice), and up to 100 errors are kept in ForeverPriceNotesDB.errorLog after /reload (saved on PLAYER_LOGOUT, Clear, and Init).
- /pnotes errors opens the tab; /pnotes errors clear, /pnotes errors on|off. The Settings tab has an **Error catcher (Errors tab)** switch under Diagnostic logs.
- **Alerts.** When a new error is caught while the Errors tab is closed, a red dot shows on the Notes minimap button and one chat line "Notes: <<check error log>>" is printed. Both reset when the Errors tab opens or the log is cleared. An error caught before the minimap button exists shows the dot once the button is built.
- Settings tab: added a **BG log** switch (/pnotes bglog on|off), and the **PvP tab** switch now also matches /pnotes pvp on|off. Cleared 6 luacheck warnings that were already in 0.19.3 (no behavior change).
- Version 0.19.4 in the TOC and Logic.lua (ns.VERSION). Checksums: ForeverPriceNotes_v0.19.4.FILES.SHA256SUMS. Not installed or checked in game yet.
- Review fixes: alerts still fire when Notes is closed on the Errors tab; the detail box keeps the selected text and sizes itself to long stacks; the Addon filter uses the layout-plan label; !BugGrabber keeps its own error handler; SavedVariables are written on logout, Clear, and Init; Capture: Off drops early errors; ErrorLog loads at the top of the TOC.
- **BG Tracker validated record editor.** Right-click the Notes minimap button and choose **Edit BG Tracker...** to open a per-BG edit popup, or use `/pnotes bgtracker set <wsg|ab|ds> <wins> <losses>` (`/pnotes bg set` works too). Wins and losses save only when they match today's recorded Rank Points: 100/25 normally, 150/35 for the active Call to Arms BG. On a Tuesday Call to Arms changeover day, the BG that joined or left Call to Arms accepts any 150/35 and 100/25 split that matches. Live W/L/RP validation runs in the popup. The editor refuses mismatches, negatives, non-whole numbers, empty values, and Alterac Valley.
- **Quest tab QuestieDB 1.1.16 DB rebuild.** QuestDB 0.4.2 now has 6,150 quests (+66 new) and 59 factions, including The Watchers. SpawnDB 0.1.1, RewardDB 0.4.3, MobNames, and RepLogic were rebuilt with it. 137 dropped start/end locations and 12 NPCs were preserved, 12 spawnless Outland chests are hidden from `!item`, and Davil's Libram was restored.

## 0.19.3 (21 Dec 2026): AH Level column matches Forever skill and required level

- The AH tab Level column now follows WoW Forever 1.60.1's Auction House (`Blizzard_AuctionHouseUI/Camelot/Blizzard_AuctionData.lua`). Weapons, Armor, Consumables, and All keep the header **Level** and show required character level (`minLevel` from `C_Item.GetItemInfo`). Recipes, including every Recipe subcategory (Alchemy, Blacksmithing, Cooking, Enchanting, Engineering, First Aid, Leatherworking, Tailoring, Book), switch the header to **Skill** and show required profession skill.
- In All, a recipe with a profession skill still shows that skill. A class book or other recipe that only has a character level falls back to `minLevel`. The column header hover text matches Skill or Level.
- Recipe skill is read with `C_TooltipInfo.GetItemByID` during the existing chunked item-load pass, after `GetItemInfo` has loaded the item. Tooltips are not queried on frame render, and Blizzard's Auction House frame is not touched. Tooltip fields go through `issecretvalue`. Structured `UsageRequirement` / `Skill` lines and the text `Requires Blacksmithing (35)` are both read; `Requires Level 40` is never treated as a skill.
- Sort and Min/Max filter use the displayed Level or Skill value. Min and Max accept 3 digits (0 to 300).
- Version 0.19.3 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/ah_level_0193.lua`. Checksums: `ForeverPriceNotes_v0.19.3.FILES.SHA256SUMS`. 0.19.3 is not installed or checked in game yet.

## 0.19.2 (21 Dec 2026): all-zone ore linking and terrain routes

- **Linked ores.** The Mining tab can route more than one ore at once in every zone. A `[ ]` / `[x]` box on the left of each ore row (Ore list and Zone page ore list) links or unlinks that ore. The last remaining ore stays linked. Clicking the ore name picks only that ore. Linked ores are saved in `ForeverPriceNotesDB.mining.oreIds` as `{ [oreId] = true }`. `db.oreId` stays the primary ore. An older save that only has `oreId` is copied into `oreIds` on load.
- Routes, status text, the arrow label, and the arrow route identity use the linked set. Numbered-stop tooltips on the Notes map show the ore breakdown for that stop, for example `Rich Thorium Vein (3), Heavy Thorium Vein (2)`. Two linked ores show as `A + B`; three or more show as `N ores`.
- **Terrain routes.** Built-in barriers penalize a straight-line leg that crosses a ridge. Mount Hyjal has a ridge from `(0.330, 0.520)` to `(0.680, 0.500)` so Heavy Thorium, Rich Thorium, and Heavy+Rich loops walk around the southern Foothill basin and the upper central basin, with the west and east connections left open.
- **Block a leg.** Right-click a numbered stop on the Notes map and choose **Block leg to next stop**. The hop is saved per zone in `ForeverPriceNotesDB.mining.blockedLegs` and the route rebuilds around it. Matching is symmetric and allows 0.04 map units at each end. When the zone has blocked legs, the same menu also offers **Clear blocked legs in this zone (N)**. The menu height follows the visible rows.
- Review fixes on the same version: the ore link box calls a local callback, shown loop length stays a plain distance, shared rocks count once, a blocked leg uses a tighter match, and chat says when a block or a clear happens.
- Version 0.19.2 in the TOC and `Logic.lua` (`ns.VERSION`). 0.19.2 is not installed or checked in game yet.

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
- **Right-click the Notes minimap button** opens a small menu of Notes' own frames with **BG Tracker: On** / **BG Tracker: Off** (shows the current state; click to switch, same toggle as `/pnotes bgtracker` and the Settings row) and **Hide minimap button** (the old right-click action, kept as a menu option). Before, right-click hid the button. Tim, 19 Dec 2026: "I want to right click the Notes mini map icon, and see the option to turn on/off bg tracker". The menu closes after a choice, on a second right-click on the button, on a click outside, or with Escape; it stays on screen and never takes keyboard focus. Left-click and Shift+click are unchanged. The tooltip line now reads "Right-click: menu (BG Tracker on/off)". Tests: `tests/bg_tracker/minimap_menu_sim.lua`, run by `tests/bg_tracker/bg_tracker_check.py`.
- Fixes after Claude's review of PR #6: counts and the Rank Points baseline are kept per character; Rank Points that arrive while loading into the next battleground go to the battleground they came from; turning the tracker off, or a login more than 15 minutes after the last Rank Points read, never credits a stale baseline; one Rank Points jump over 1,500 is ignored and logged.
- Fixes after Claude's round 2 review of PR #6: turning the tracker off inside a battleground no longer leaves that battleground open for later Rank Points; each character keeps one record even if its GUID is not readable at login; inside Alterac Valley or another battleground, delayed Rank Points go to the previous WSG, AB or DS only in its first 2 minutes and before its own match ends; one brief low Rank Points read is held instead of lowering the baseline.
- Fixes after Claude's round 3 review of PR #6 (Tim: "i want it all fixed"): leaving Alterac Valley or another untracked battleground now forgets the previous WSG, AB or DS, so a reward paid on leaving it or just after is no longer credited to that WSG, AB or DS; after a low Rank Points read that stays low past the 1-second recheck, the total from before the drop is remembered and only Rank Points above it are credited, so a low read lasting more than a second no longer overcounts when the true total returns (entering a new WSG, AB or DS starts fresh); new `/pnotes bgtracker cap` shows the Rank Points jump cap, `/pnotes bgtracker cap <n>` sets it, and `/pnotes bgtracker cap reset` (or `default`) restores the 1,500 default.
- Limits: Rank Points from a WSG, AB or DS match that arrive within 15 minutes of leaving it are credited to that battleground, including while you are inside Alterac Valley or another battleground during its first 2 minutes and before its match ends (not after you leave that other battleground); Rank Points from any other source in that 15-minute window are also credited to it. A disconnect that lasts past the end of a match and puts you outside cannot count that win. If the server daily reset time cannot be read, the day changes at local midnight instead.
- `/pnotes bglog on|off|clear`: read-only diagnostic log of battleground and Rank Point events, for checking exact timing in game.
- New files: `ForeverPriceNotes/BGTrackerLogic.lua`, `ForeverPriceNotes/BGTracker.lua`. Tests: `python3 tests/bg_tracker/bg_tracker_check.py ForeverPriceNotes`.
- The version shows as "Notes 0.18.0".

## 0.17.0

Copy chat: a **Chat** button on the Notes title bar (left of Share, notes view only).

- Click **Chat** to open the Copy chat popup. It lists the most recent chat lines (up to 200) in a text box you can select in. Use **Select All**, then Cmd+C (Mac) or Ctrl+C to copy. There is no Copy button, because addons cannot use the clipboard (CopyToClipboard is restricted).
- **Insert into note** puts the selected text, or all the text if nothing is selected, at the cursor in the current note. **Insert line** puts in the line the cursor is on. Nothing is inserted unless the note box holds the note it was loaded from and the notes view is showing.
- **Links: Plain** (default) removes color and link codes so the text pastes cleanly outside WoW. **Links: Keep** keeps links and colors so they stay clickable in the note.
- Lines come from the currently selected chat tab (General by default) (read only). If that cannot be read, Notes uses chat lines it captured itself since login. A line the game hides (secret chat values) shows as "[hidden chat line]" and is counted in the status line.
- The popup can be moved and resized, and closes with Close, X, Escape, the Chat button again, closing the Notes window, or switching to another view.
- In-game fixes after testing 0.17.0: the Copy chat popup now opens on top of the Notes window, and click-and-drag selects text in the popup the same way as in the main note box.
- Tests: python3 tests/chat_copy/chat_copy_check.py ForeverPriceNotes

## 0.16.0

Crafting materials on the Professions tab, and named sources for more recipes. The last number resets because this is a new feature.

- The Professions tab can list the materials for each pattern. Click the arrow on a row to open them. Each line shows the icon, how many the pattern needs, and how many you have in your bags (green when you have enough, red when you do not). Bag counts hide while you are in combat.
- Hover a pattern and the tooltip adds a Mats line. A pattern with no reagent data says "Mats: not known yet".
- Settings, and `/pnotes profs mats on|off` and `/pnotes profs matstip on|off`, turn the list and the tooltip line off. Both are on by default and are saved in `ForeverPriceNotesDB`. Turning one off does not open a closed window.
- `ForeverPriceNotes_ProfDBReagents` loads on demand, out of combat. Opening the tab during combat retries when combat ends, and only if the Professions tab is still showing and the Notes window is still open.
- 2,058 verified recipes ship with reagent counts. Of 2,296 recipes, the other 238 stay out of the static list: 207 conflicts, 3 client-only, 27 with no reagent row, and 1 non-craft (Comprehension "Study"). Their indexes are in `ForeverPriceNotes_ProfDBReagentHeld`. Opening that profession window in game fills those rows from the live recipe data, and that live list wins over the static one. Counts are per craft, not per item.
- Recipe sources: 144 more named vendors and 114 notes. A vendor list that ends with `+N` means N more vendors, shown as " (+N more)".
- `ForeverAHPrices/Data.lua` is still not in this repository.

## 0.15.0

New PvP tab. The last number resets because this is a new tab.

- Fixed tab **PvP**, to the left of Tier. `/pnotes pvp` opens it on your faction and class. Gear, BiS, Talents, and Ranks are the four views.
- Gear lists the blue Premier set (Honor and Marks, boots use Darkspear Islands Marks), the eight Emboldened Seals with verified item ids, rank rewards, rank 14 costs, and Premier items whose ids were read from Wowhead Forever tooltips.
- BiS is the end-game list for all 28 specs (Alliance and Horde). Paladin and Shaman also have a just-dinged list. A row with no verified item id says so. A name that matches two ids does not pick one.
- Talents draws the three in-game trees. Each box shows the icon, the name, and the picked/max rank. Gold is maxed, green is partial, gray is 0. The points are decoded from the Wowhead Forever calculator strings (37 builds, each 51 points). Compare My Talents reads `GetTalentInfo` only for your own class, and a secret or failed read shows nothing.
- Ranks lists the 14 titles, Rank Points, and the running total (24,750).
- Every control in the toggle matrix is saved in `ForeverPriceNotesDB.pvpToggles`. Customize on the PvP tab, and Settings, can turn the tab and each view off. If every view is off, or the tab itself is off, the tab hides. `/pnotes pvp` then prints where to turn it on.
- `ForeverPriceNotes_PvPDB` loads on demand and refuses to load in combat. Opening the tab in combat retries once combat ends.
- `ForeverAHPrices/Data.lua` is still not in this repository.
- The gear, BiS, rank, and talent lists scroll inside the panel. Opening PvP in combat retries when combat ends, including the first open. `/pnotes pvp` opens the Notes window if it is not open yet.

## 0.14.3

Audit fixes. No new tab.

- Quest, reward, spawn, BiS, profession, enchant, and tier data refuse to load while in combat. A thrown or secret combat check counts as in combat.
- The notes map moves the player dot only when the position or facing changes.
- World-map pins update only while the world map is open, and skip a secret map id.
- The More tab menu scrolls inside its box and opens above the button when the button is near the bottom of the screen.
- The item level drag ignores a secret cursor and runs its update only while dragging.
- Whisper, Party, and Guild buttons under a chat item link are parented to the UI parent and shown on the next frame. They are not shown while you are in combat. If the item tooltip closes before that frame, the buttons are not shown either.
- Opening the Quests tab in combat retries the quest-data load once combat ends, so you do not have to close and reopen the tab.
- `ForeverAHPrices/Data.lua` stays out of this repository. `Data.lua.example` shows an empty stub. See the root README.
- The Quests panel builder stays under Lua 5.1's upvalue limit.
- Tier lines say the raids open on 9 Dec 2026 only before that date. On and after that date they say the drop is not in the data yet.
- When the calendar date is missing or secret, raid names in the gold picker use the game clock.
- Share says "Canceled".
