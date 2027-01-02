# Notes (ForeverPriceNotes) 0.20.14: handoff notes

Key-free.

## Current state

- Version **0.20.14** (Interface 16001). This branch is 0.20.14 (Keep my place when I close Notes), stacked on 0.20.13 (`cursor/fpn-0213-quest-map-pins-1e25`, `b36dc48`).
- In game: 0.19.1 WAS installed on Tim's Mac on Dec 19, 2026 (`23:34 EST`) and confirmed working in game by Tim on Dec 20, 2026 (`11:09 EST`). 0.20.5 was installed on Tim's Mac on Dec 27, 2026 (18:43 EST) and Explorer was checked in game. 0.20.12 is installed on Tim's Mac as of Jan 2, 2027 08:45 EST. 0.20.6, 0.20.7, 0.20.8, 0.20.9, 0.20.10, 0.20.11, 0.20.13, and 0.20.14 are not installed or checked in game yet.
- Pull requests #5 (0.17.0), #6 (0.18.0), #7 (0.19.0), #8 (0.19.1), #9 (0.19.2), #10 (0.19.3), #11 (BG Tracker record editor), #12 (0.19.4 Errors tab), #13 (Quest tab QuestieDB 1.1.16 rebuild), #14 (0.19.4 checksums/docs), #15 (0.19.5), #16 (0.19.6), #17 (0.19.7), #18 (0.19.8), #19 (0.20.0 PR A), #20 (0.20.0 PR B), #21 (0.20.1), #22 (0.20.2), #23 (0.20.3), #24 (0.20.4), #25 (0.20.5), #26 (0.20.6), #27 (0.20.7), #28 (0.20.8), #29 (0.20.9), #30 (0.20.10), #31 (0.20.11), and #32 (0.20.12) are merged into `main`.

## What the addon does

Account-wide notes window for WoW Forever 1.60.1 (Interface 16001) with item and quest links, rearrangeable note tabs, AH prices, a zone map and dungeon maps, kill tracker, gold tracker with named sessions, a Quests tab, a calculator, Track mats, keep marks, Best in Slot, Gear Plan, Tier, PvP (gear, best in slot, talent grids, and ranks), Mining, Professions, item level on the character sheet, Inspect window, player hover tooltips, gear item tooltips, slot icons, and bags, share to chat, and a waypoint arrow. Saved account-wide in `ForeverPriceNotesDB`.

## File layout

| Folder | Contents |
|---|---|
| ForeverPriceNotes/ | Main addon |
| ForeverPriceNotes_BISDB/ | Best in Slot data |
| ForeverPriceNotes_EnchantDB/ | Enchant data |
| ForeverPriceNotes_ProfDB/ | Profession data |
| ForeverPriceNotes_ProfDBReagents/ | Crafting materials for verified recipes (load on demand) |
| ForeverPriceNotes_QuestDB/ | Quest data |
| ForeverPriceNotes_RewardDB/ | Quest reward data |
| ForeverPriceNotes_SpawnDB/ | Spawn data |
| ForeverPriceNotes_TierDB/ | Tier set data |
| ForeverPriceNotes_PvPDB/ | PvP gear, best in slot, talent grids, and ranks |
| ForeverAHPrices/ | `ForeverAHPrices.toc`, `PriceAPI.lua`, `README.md`, `Data.lua.example`. **No Data.lua in git.** |

## Data.lua

`ForeverAHPrices.toc` lists `Data.lua`. That file is not in this repository. On a machine that uses the AH helper it is a symlink to the helper's live price file. Do not delete it, do not replace it with a regular file, and do not commit it. A zip of this addon must not contain `ForeverAHPrices/Data.lua`.

If there is no helper and no symlink, copy `ForeverAHPrices/Data.lua.example` to `ForeverAHPrices/Data.lua` so the addon can load with empty prices. Notes then shows no auction prices until real data is present.

## Install rules

- WoW must be closed before copying files.
- The installer makes no backup. Make a manual backup of the installed Notes folders first.
- Copy files one by one. Do not delete addon folders. Do not write through a symlink.
- Never replace the `ForeverAHPrices` folder. Keep the `ForeverAHPrices/Data.lua` symlink intact, and after install check that the link is still there and that it resolves.
- Never overwrite SavedVariables.

## In-game checks still owed from 0.14.2

- Right-click a note tab, then Move left or Move right: the tab moves and the menu closes.
- Narrow enchant panel: turn Map on, widen the map, shrink the Notes window, reopen the enchant panel. The "AH prices as of" line is at the top of the info box.

## Where the Drive copies live

- WoW › Source
- WoW › versions
- WoW › Claude

## 0.20.14

Keep my place when I close Notes. Branch `cursor/fpn-0214-keep-place-b22e`, stacked on 0.20.13. `db.version` is unchanged. Not installed or checked in game yet.

- **Option.** Settings checkbox **Keep my place when I close Notes**, after **Zone map beside the notes**. Slash `/pnotes keepplace on|off`. Default on (Tim, Jan 2, 2027).
- **On.** A plain reopen restores the last view. Quests restores search, filters, open groups, selection, scroll, and the alt-character view. The map keeps `db.showMap` / `db.lastMap`; restoring a selection sets `Q.mapShownFor` so the map does not jump. Notes still open at the top. Gold sessions restore list or detail on the first show after login or `/reload`; a later tab switch keeps the live list or detail. Tier restores class, tier, options, and scroll on that first show; a later tab switch keeps the live Tier state. The place is saved on window hide, leaving Quests, leaving Tier, leaving Gold sessions, a tab switch, Clear, and `PLAYER_LOGOUT`. Quests -> Settings saves view `Settings`.
- **Validation.** Unknown alt-character keys, profession steps, reward categories, and Tier option keys or values fall back. The Quests search box stays at 80 letters.
- **Save scope.** `KeepPlace_Save` rewrites a view's saved section only after that view's live state has been loaded this session. A reload that opens Sessions or Tier first keeps the saved Quests search, Sessions detail, Tier class, and alt `viewChar`. `/pnotes quest close` saves view notes.
- **Off.** Same as 0.3.48: a plain reopen lands on Notes, and Quests starts clean. Saves and validation do not write or clear `db.place`, so turning the option back on restores the last place saved while it was on. Tier and Sessions mark their live state on every show, including while off, so a tab used while off keeps that live place when the option turns on. A view not shown this session still restores its saved place.
- **Explicit opens.** `/pnotes quest <text>`, `Quests_OpenTo`, `/pnotes ah`, and the other named opens still open what they name. Typed quest search and OpenTo still start clean, then apply. Clear still empties Quests, and that clean state is saved.
- Targeted tests: `tests/keep_place_0214.lua`. Checksums: `ForeverPriceNotes_v0.20.14.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/KeepPlace.lua`, `Core.lua`, `Quests.lua`, `Tier.lua`, `GoldSessions.lua`, `Logic.lua`, `SettingsLogic.lua`, TOC, docs, `tests/keep_place_0214.lua`, version pins in existing tests.

## 0.20.13

Quests tab pickup and turn-in maps. Branch `cursor/fpn-0213-quest-map-pins-1e25`, based on `main` at 0.20.12. `db.version` is unchanged. Not installed or checked in game yet.

- **Cause.** `QS.PlanQuest` `place()` passed pickup/turn-in `p[4]` through `Quest_UiMap`. Slot 4 is already a uiMapID. `Quest_UiMap` looks up areaIDs first, and 65 `data.ui` keys are also uiMap values (1 of those maps to itself). Wetlands uiMap 1437 is such a key (`ui[1437] = 1419`), so quests 303 and 378 opened Blasted Lands.
- **Fix.** Use `p[4]` directly when it is a positive number, else `Quest_UiMap(area)`. `Quest_UiMap` itself is unchanged, so area callers such as `QS.MapFor` stay correct.
- Targeted tests: `tests/quest_map_all.lua`. Checksums: `ForeverPriceNotes_v0.20.13.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/QuestSearchLogic.lua`, `Logic.lua`, TOC, docs, `tests/quest_map_all.lua`, version pins in existing tests.

## 0.20.12

Quests Track in note dropdown. Branch `cursor/fpn-0212-quest-track-dropdown-7aa0`, stacked on 0.20.11. `db.version` is unchanged. Not installed or checked in game yet.

- **Dropdown.** The Quests detail Track button no longer tracks into whatever note tab was open last. Clicking it opens `ForeverPriceNotesQuestTrackDrop` with every note tab in `db.tabs` order, then **New…**. Checked tabs already track the selected quest. A checked click calls `ns.Quest_UnlinkFromNote`; an unchecked click calls `ns.Quest_LinkToNote`. Chat lines, `Linked_Refresh`, and `api.layout` are unchanged.
- **New…** Reuses Core.lua `promptForName` ("Enter a name for the new tab:"). The quest id is captured when **New…** is clicked. OK with a non-empty trimmed name calls `createTabKeepView`, which uses `ns.addTab` like the Notes **+** button and does not call `Views_ShowOnly(nil)`. The captured quest is then tracked in the new tab. If that quest no longer exists, the tab is created, nothing is tracked, and chat says so once. Cancel, Escape, and an empty name do nothing. Quests stays shown.
- **Label.** `Track in note ▾` / `Tracked in <name> ▾` / `Tracked in N notes ▾`. The zone headers already draw `▾` in this font path. Long names end in `...`; the tooltip has the full label plus "Pick a note to track this quest in. Checked notes already track it."
- **Close.** Own frames only. Closes on button re-click, pick, Escape (`UISpecialFrames` append), outside click (`GLOBAL_MOUSE_DOWN` only while shown, ignoring the dropdown and its button), quest selection change, leaving Quests, window resize, and window hide. While the Track dropdown or the Rep dropdown is shown, `ns.SpecialFrames_HoldNotes` swaps the Notes `UISpecialFrames` slot to a placeholder so one Escape closes only the popup. OnHide restores the slot, deferred one frame if the popup sits before Notes. Does not reopen on the same click. Scrolls when needed and stays inside the window.
- **Focus.** The fallback name prompt still uses `SetAutoFocus(false)` and does not `SetFocus` on show. If the client uses Blizzard `StaticPopup`, that dialog may focus its edit box on show, matching the Notes **+** button.
- Targeted tests: `tests/quest_track_dropdown_0212.lua`. Checksums: `ForeverPriceNotes_v0.20.12.FILES.SHA256SUMS`. Mockups: `docs/mockups/0.20.12/closed.png`, `dropdown.png`, `new-prompt.png`, and the same three at 480x380 (`closed-480.png`, `dropdown-480.png`, `new-prompt-480.png`).

Files: `ForeverPriceNotes/Quests.lua`, `Core.lua`, `Logic.lua`, TOC, docs, `tests/quest_track_dropdown_0212.lua`, version pins in existing tests.

## 0.20.11

Copy chat drag-select on Forever 1.60.1. Branch `cursor/fpn-0211-chat-copy-drag-af22`, based on `main` at 0.20.10. `db.version` is unchanged. Not installed or checked in game yet.

- **Resize loop.** `OnTextChanged(self, userInput)` returns early when `C.probing` is set, and when the text equals `C.lastSeenText` and the change is not user input. `fitEditHeight` compares `C.editSetH` (and `C.editSetW` when the width changes), never `edit:GetHeight()`. `SetHeight` and `UpdateScrollChildRect` run only when the size changes.
- **Fast drag.** `applyDragSelection` does not clear `d.pending` before the press `OnCursorChanged`. The first non-echo `OnCursorChanged` after `OnMouseDown` sets `d.anchor`.
- **Probe.** `clearEditForProbe` sets `C.probing` around `SetText("")`.
- **Editor match.** The edit box calls `EnableMouse(true)`. The scroll child is a plain Frame; the edit is anchored TOPLEFT/TOPRIGHT to it and both grow together. Window dragging uses a title-bar drag region.
- **Laid-out height.** If the client lays the EditBox out more than 1 px taller than `C.editSetH`, the scroll child grows to that height and the scroll rect updates. The EditBox is never resized from `OnSizeChanged`. If the view was at the bottom, it stays there.
- **Diagnostic.** `/pnotes chatcopylog on|off|clear` is off by default, capped at 200 entries, and never stores chat text. The log records the press position, the first `OnCursorChanged`, and `HighlightText` ranges. `/pnotes chatcopylog` prints the kept entries even when logging is off.
- Targeted tests: `tests/chat_copy/notes_chat_copy_sim.lua` and `tests/chat_copy/chat_copy_check.py`. Checksums: `ForeverPriceNotes_v0.20.11.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/ChatCopy.lua`, `Core.lua`, `Logic.lua`, TOC, docs, `tests/chat_copy/`, version pins in existing tests.

## 0.20.10

Explorer Forever coordinates and texture fallback. Branch `cursor/fpn-0210-explorer-coords-ea92`, based on `main` at 0.20.9. `db.version` is unchanged. Not installed or checked in game yet.

- **Data.** `ExplorerData.lua` now uses Forever 1.60.1 `_c60` map art centers: 43 zones, 549 areas, SHA-256 `d7ce16b1eaf863a854ef3f799f5f63e08044587eccfa4a3c498164fb4a12e600`. Each area is `{ overlayID, name, x, y, ox, oy, tw, th, cox, coy, ctw, cth }` on 1002x668 map art. Fields 5-8 stay the legacy overlay rectangle. Fields 9-12 are the current-art rectangle. Undercity and Timbermaw Hold use current-art overlays 5007 and 5354 at the same offsets.
- **Fallback.** `rectExplored` still matches exactly. If fields 9-12 are numbers, it checks the current-art key first, then the legacy key. The same order is used in the table scan. `Explorer_FilterRemaining` is unchanged, so achievement criteria stay primary. An 8-field area still matches the legacy rectangle.
- Targeted tests: `tests/explorer_coords_02010.lua`. Checksums: `ForeverPriceNotes_v0.20.10.FILES.SHA256SUMS`. Rebuild notes: `tools/explorer_data/`.

Files: `ForeverPriceNotes/ExplorerData.lua`, `ExplorerLogic.lua`, `Logic.lua`, TOC, docs, `tools/explorer_data/`, `tests/explorer_coords_02010.lua`.

## 0.20.9

Travel Arrow button tooltips stay off the arrow. Branch `cursor/fpn-0209-arrow-tooltip-a3bd`, based on `main` at 0.20.8. `db.version` is unchanged. Not installed or checked in game yet.

- **Tooltips.** Hovering `<`, `>`, Stop, or close no longer draws `GameTooltip` over the arrow. `SetOwner(button, "ANCHOR_NONE")` and `ClearAllPoints`, then try below, above, left, and right, in that order. Use the first placement that fits fully on screen without overlapping the arrow. If none fits, use the on-screen clamped placement that overlaps the arrow the least, and clamp the offsets so the tip stays on screen. `/wayp size` changes the effective scale, so the room check uses screen pixels. GameTooltip clamp state is left unchanged.
- **Tip text.** `<` is `Previous unexplored area`. `>` is `Next unexplored area`. Stop stays `Stop Explorer`. Close stays `Clear the waypoint arrow`. The in-combat note stays in the README.
- **Unchanged.** Click behavior, combat click-through, and drag. The tooltip is the non-secure `GameTooltip`, so `SetOwner` and `SetPoint` on it are safe in combat.
- **Review.** Placement order is below, then above only if there is room, then a side with room, then the least-overlap fallback. Offsets keep the tip on screen. GameTooltip clamp state is not changed. `C_Timer.After(0)` rechecks placement once on the next frame. The pass does nothing if the tip was hidden or re-owned. No GameTooltip `HookScript` and no lingering `OnUpdate`.
- Targeted tests: `tests/arrow_tooltip_0209.lua`. Checksums: `ForeverPriceNotes_v0.20.9.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/TravelArrow.lua`, `Logic.lua`, TOC, docs, `tests/arrow_tooltip_0209.lua`.

## 0.20.8

Quest search, group titles, Dungeon chip, and data-addon load messages. Branch `cursor/fpn-0208-quest-search-load-d235`, based on `main` at 0.20.7. `db.version` is unchanged. Not installed or checked in game yet.

- **Search.** A folded query that matches a group's displayed title lists every quest in that group that still passes status and the other filters, including Repeatable / Daily / Event / Can't do. Title and id matches still work. Searching `deadmines` lists all 6 Deadmines quests plus 92819 under Westfall.
- **Search counts.** While searching, each group header shows the matching quest count (`The Deadmines (6)`), including a closed wing. With no search, headers keep done/total. `Quests (N)` is the unique match count, including short searches whose groups stay closed. The search footer says `N rows` for the quest rows listed.
- **Title match.** A group title matches only at the start of a word, and only from 3 letters. Quest names still use substring matching.
- **Sort.** Group titles sort ignoring a leading `The `. Display is unchanged.
- **Dungeon chip.** While Dungeon is on, dungeon-typed quests list only under their dungeon group, not again under the giver's open-world zone. Chip All still lists a dungeon quest under its giver zone.
- **Duplicate titles.** Same baked place merges. Different baked names get a readable distinguisher, never a raw id. Area 133 shows `Gnomeregan (New Tinkertown Old)`. Unnamed areas merge into one `Unknown zone` group.
- **Search folding.** `ns.SearchNorm` normalizes searched text and keeps a leading `The `. It drops apostrophes and folds common accents. `ns.SearchQuery` strips that leading `The ` from the query only. `ns.SearchFindNorm` also tries the match with spaces removed, so `ahn qiraj` and `van cleef` match, but only when that spaceless hit starts at the start of a word. The returned position is that word's place in the spaced name, so a hit after `The ` still counts as a prefix. `ns.SearchIsEmpty` treats a query that is only spaces or punctuation as no search. Quest, reward, spawn, gear, profession, PvP, mining, AH, kill, and gold search use these helpers with plain find. Quest World folds names into parallel arrays per group on the first search. The spaceless form is stored only when it differs from the folded name. The spaceless retry runs only when the query or the name has a space. Quest World keeps a bounded top-N per group by rank, and the same rank keeps the lower id. The first search after spawn load takes about 46-64 ms. Later searches at limit 6 take about 3-5 ms. Best of 3: `shield` 4.6 ms, `deadmines` 4.3 ms, `wolf` 4.5 ms, `ore` 5.3 ms, `sword` 4.7 ms. Memory after the first search is +3,535 KB above `main`, and was +9,776 KB. Quest World, Reward search, and Gear Plan rank prefix hits with `ns.SearchPrefixRank` before the cap, including a leading `The `. The Quest World search index is declared before `adopt()`, so a spawn reload clears that local index. `tests/quests_0208.lua` measured Quests tab `deadmines` browse under 15 ms.
- **Load messages.** Reward, Spawn, Quest, BIS, Enchant, PvP, Prof, ProfMats, and Tier capture `LoadAddOn`'s reason and the guarded enable-state APIs. The LoadAddOn reason wins, so MISSING is not reported as turned off when the enable state is 0. Enable state is asked for this character first. DISABLED asks you to enable the addon, then log out and back in. Only MISSING says the folder is missing. CORRUPT, INTERFACE_VERSION, and dependency reasons have their own messages, with plural agreement for Crafting mats. A disabled dependency that cannot be named says another addon that is turned off. Missing rewards uses the real Reward DB error and keeps a failed load until the row is clicked or the tab reopens. Quests tab lines use that real error out of combat. DEP_MISSING names the dependency that is actually missing. `!item` passes through the real Reward DB load error for a missing folder, corrupt data, and a wrong version. In combat it still says item data loads only out of combat. A whisper never loads Reward data.
- **AH exact search.** Exact match compares folded names with spaces kept, so `LinenCloth` does not match `Linen Cloth`. A quoted name that starts with `The` still matches.
- **Explorer arrow.** In combat the arrow body, close, and Stop stay click-through. The `<` and `>` buttons stay mouse-enabled in and out of combat. Their clicks cycle the Explorer stop and do not drag or call a protected API.
- **Check kit.** The outside kit updated its Dungeon chip and search-count expectations for 0.20.8. The kit files are not in this repository.
- Targeted tests: `tests/quests_0208.lua`. Checksums: `ForeverPriceNotes_v0.20.8.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/QuestLogic.lua`, `Quests.lua`, `Logic.lua`, `RewardLogic.lua`, `QuestWorldLogic.lua`, `QuestSearchLogic.lua`, `BISLogic.lua`, `EnchantLogic.lua`, `PvPLogic.lua`, `ProfLogic.lua`, `ProfMatsLogic.lua`, `TierLogic.lua`, `GearPlanLogic.lua`, `MiningLogic.lua`, `AHBrowse.lua`, `AHCore.lua`, `KillLogic.lua`, `GoldLogic.lua`, `TravelArrow.lua`, TOC, docs, `tests/quests_0208.lua`.

## 0.20.7

Mining minimap hollow nodes, opacity, route direction, and a visible Prev button. Branch `cursor/fpn-0207-minimap-route-66a9`, based on `main` at 0.20.6. `db.version` is unchanged. Not installed or checked in game yet.

- **Minimap nodes.** Route nodes on the minimap are hollow gold outlines (12 px, 2 px stroke) with a transparent center. Lines shorten by the marker radius so they do not cover the center. World map and Notes map drawing is unchanged.
- **Opacity.** `ForeverPriceNotesDB.mining.minimapAlpha` defaults to 0.6 (range 0.1-1.0, step 0.05). Mining Options slider under Minimap lines, Settings slider, `/fmine minialpha`, `/pnotes mining minialpha`. Status line includes `minialpha=%s`.
- **Direction.** `ForeverPriceNotesDB.mining.direction` stays nil until the player picks `cw` or `ccw`. Unset routes keep their built order. Routes with fewer than 3 stops are never reoriented. Toggle next to Route on, Settings, `/fmine dir cw|ccw|toggle`. Status line includes `direction=%s`.
- **Prev.** The arrow shows **< Prev** and **Next >** on a row below the chevron. Right-click on Next still goes back. `/fmine arrow prev`. Combat keeps both buttons click-through.
- **Polish.** Node outlines hide unless all four corners fit in the minimap circle. A line to a hidden outline runs to the node point. Slider drags end on hide or mouse-up. Settings direction is silent. No route and no saved direction shows Direction: Not set. Saved arrow y migrates down by `42 * arrowScale/100` once (`arrow0207Height`). The Options opacity slider skips an unchanged value. Arrow restore converts UIParent units into the arrow's scaled units. A settings change during a drag does not re-anchor the arrow. Hide or combat during a drag saves the spot where the drag stopped. If that spot cannot be read, the old saved place is kept and the arrow is placed there again.
- **Road count.** Hyjal presets and open roads never reverse `route.order`. `ForeverPriceNotesDB.mining.roadCount` is `up` or `down`, default `up`, separate from `mining.direction`. The arrow counts with that setting and wraps at the ends. Changing it keeps the current node, including a node held after Prev. On a road the Options and Settings control shows Count: Up or Count: Down. The Settings row label, command, and tooltip then say Road count and `/fmine count up|down|toggle`. `/fmine dir` on a road says to use count. Zone loops are unchanged.
- Targeted tests: `tests/mining_0207.lua`. Checksums: `ForeverPriceNotes_v0.20.7.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/MiningLogic.lua`, `MiningMap.lua`, `MiningCore.lua`, `MiningUI.lua`, `MiningArrow.lua`, `SettingsLogic.lua`, `SettingsUI.lua`, `Logic.lua`, TOC, docs, `tests/mining_0207.lua`.

## 0.20.6

World Map Explorer button visibility. Branch `cursor/fpn-0206-world-map-button-f30e`, based on `main` at 0.20.5. `db.version` is unchanged. Not installed or checked in game yet.

- **Layer.** `PlaceWorldButton()` no longer copies `WorldMapFrame` strata `MEDIUM` and `level + 20`. `ns.Explorer_WorldButtonLayer` picks `DIALOG` / at least 500 for windowed maps, `FULLSCREEN_DIALOG` / at least 5000 for fullscreen maps, and `TOOLTIP` / at least 5000 when the map is `TOOLTIP`. The button stays parented to `UIParent`.
- **Resize.** `HookWorldMap()` hooks `OnSizeChanged` with `HookScript`. If the button is shown, a windowed/maximized toggle re-runs `PlaceWorldButton()` immediately and once more on the next drawn frame, in case strata updates after the size change. `HideWorldButton()` clears that one-shot `OnUpdate`. A hidden button stays hidden.
- **Anchor.** The button sits at `(12, 32)` from the World Map bottom-left so it clears the `Player:` coordinates line.
- Targeted tests: `tests/notes_0206.lua`. Checksums: `ForeverPriceNotes_v0.20.6.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/Explorer.lua`, `ExplorerLogic.lua`, `Logic.lua`, TOC, docs, `tests/notes_0206.lua`.

## 0.20.5

Explorer Legacy Point way-arrow guide. Branch `cursor/fpn-0205-explorer-ef12`, based on `main` at 0.20.4. `db.version` is unchanged. Not installed or checked in game yet.

- **Data.** `ExplorerData.lua` is the Forever 1.60.1.71619 extraction rebuilt in 0.20.10 against the `_c60` map art Forever draws: 43 zones, 549 areas, SHA-256 `d7ce16b1eaf863a854ef3f799f5f63e08044587eccfa4a3c498164fb4a12e600`. Each area is `{ overlayID, name, x, y, ox, oy, tw, th, cox, coy, ctw, cth }` on 1002x668 map art. The 0.20.5 file SHA-256 was `0920d62eb607840e132ffdabcb0f610241944b618e59ca196808971bd5d7a301` and used legacy Classic overlay centers.
- **Guide.** Explorer reads completion from `GetAchievementCriteriaInfo` (`assetID` = overlay ID), with `GetExploredMapTextures` as fallback. Remaining stops are ordered nearest-first from the player. Discovery auto-advances; a finished zone prints `Notes Explorer: <Zone> fully explored (<total>/<total>)!` and stops.
- **Arrow.** `TravelArrow_SetExplorer` points the existing Travel Arrow, shows Prev / Next / Stop, and skips the 10-yard auto-clear. Manual `TravelArrow_Set` leaves Explorer mode.
- **UI.** Map tab coord bar Explorer button (layout planner), taint-safe World Map overlay button on `UIParent`, `/pnotes explore` and `/pnotes explore stop`.
- **Copy chat blank box.** Some Battle.net presence lines are C++ KStrings: `issecretvalue` is false and Lua sees a plain string, but `EditBox:SetText` rejects the whole Copy chat string and leaves the box empty. `showLines()` detects that reject, probes each formatted line with `C.probing` so `OnTextChanged` is a no-op, replaces only the rejected lines with `[protected Battle.net line]`, reports them as `N protected`, and writes the sanitized text once. `fitEditHeight()` also calls `UpdateScrollChildRect`.
- Targeted tests: `tests/notes_0205.lua`. Checksums: `ForeverPriceNotes_v0.20.5.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/ExplorerData.lua`, `ExplorerLogic.lua`, `Explorer.lua`, `TravelArrow.lua`, `Map.lua`, `LayoutPlan.lua`, `Core.lua`, `Logic.lua`, `ChatCopy.lua`, `ChatCopyLogic.lua`, TOC, docs, `tests/notes_0205.lua`.

## 0.20.4

Track mats overlay scroll, EditBox hide, and scroll restore. Branch `cursor/fpn-0204-track-mats-scroll-da60`, based on `main` at 0.20.3. `db.version` is unchanged. Not installed or checked in game yet.

- **Plain scroll child.** The notes ScrollFrame uses `ForeverPriceNotesScrollChild`, a plain Frame. The EditBox and Track mats overlay are siblings on that Frame. Neither the scroll child nor the overlay calls `SetClipsChildren(true)`; the ScrollFrame clips the viewport. Parenting the overlay to the EditBox clipped overlay children to one viewport from the top of the box on Forever 1.60.1 and blanked the lower pane when scrolled.
- **EditBox hide.** Showing the overlay sets `edit:SetAlpha(0)` as well as transparent text color. The EditBox stays mouse-enabled and the overlay stays click-through, so a click focuses the box, hides the overlay, and restores alpha 1. Toggle and open never `SetFocus`.
- **Scroll restore.** `MatTrack_Toggle` saves `scroll:GetVerticalScroll()` and restores it after refresh and `updateEditHeight`, including the next-frame remeasure, clamped to `[0, GetVerticalScrollRange()]`.
- **Top inset.** `overlayText` uses the EditBox `GetTextInsets` / `SetTextInsets` values so line 1 matches the EditBox and stays below the Track mats button row.
- Targeted tests: `tests/notes_0204.lua`. Checksums: `ForeverPriceNotes_v0.20.4.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/Core.lua`, `MatTrack.lua`, `Logic.lua`, TOC, docs, `tests/notes_0204.lua`.

## 0.20.3

Mining minimap crash, rotating-minimap route drift, arrow Next >, and Mount Hyjal road presets. Branch `cursor/fpn-0203-mining-hyjal-922a`, based on `main` at 0.20.2. `db.version` is unchanged. Not installed or checked in game yet.

- **HideMiniKids crash.** Minimap dots and lines used the sparse stop number as the pool index, so a stop outside the radius left a `nil` hole. `HideMiniKids()` then indexed that hole. Acquisition now uses dense `usedDots` / `usedLines` counters, and `HideMiniKids()` skips a nil kid.
- **ZoneSize axes.** `C_Map.GetWorldPosFromMapPos` world `x` is North-South and world `y` is East-West. `Map.ZoneSize` now returns `(EW, NS)`, matching `toOffset`, `ArrowOffsetYards`, and route yards. Rotating the minimap no longer slides the overlay off the terrain.
- **Arrow Next >.** `FPNMiningArrow` has a 68 x 26 gold/dark **Next >** button in the top-right inside the gold border. Left-click calls `UI.SkipArrowStep()`. Right-click steps back one stop. Lock still blocks drag only. In combat the button dims and `EnableMouse(false)` so clicks pass through, then restores on regen. Tooltip: "Left-click: Next stop | Right-click: Previous stop". The button never takes keyboard focus. After Previous, the stepped-back stop is held until the player leaves the 10-yard arrival radius, so a refresh does not auto-advance right back.
- **Mount Hyjal roads.** When zone `2482` is active and every linked ore is Heavy Thorium or Rich Thorium, the route uses a real-road preset instead of the 2D TSP solver. **Full Zone** is 116 stops, `open = true`, from Tainted Foothills to Summit of Eternity, with no closing segment. **South & West** is 63 stops, `open = false`: stops 1..55 plus return hops 51, 49, 47, 43, 41, 35, 29, 1. The Mining tab shows the toggle only when that preset applies. The choice is saved in `ForeverPriceNotesDB.mining.hyjalPreset` and defaults to Full Zone. Other zones keep the existing loop. Duplicate road coordinates share one overlay label such as `57/60`. Preset road stops hide **Block leg**. Right-clicking a preset road stop with no saved blocked legs does not open an empty menu. The preset stop tooltip omits the right-click hint when no blocked legs are saved, and reads `Right-click: clear blocked legs` when some are saved.
- Targeted tests: `tests/mining_0203.lua`. Checksums: `ForeverPriceNotes_v0.20.3.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/MiningMap.lua`, `MiningArrow.lua`, `MiningUI.lua`, `MiningCore.lua`, `MiningLogic.lua`, `Map.lua`, `Logic.lua`, TOC, docs, `tests/mining_0203.lua`.

## 0.20.2

Track mats Off label, selection while Track mats is already on, and right-click highlight. Branch `cursor/fpn-0202-track-mats-743e`, based on `main` at 0.20.1. `db.version` is unchanged. Not installed or checked in game yet.

- **Off label.** `MatTrack.lua` paint passes a real boolean or `"sel"`. `Layout_MatTrackLabel` treats `"off"` as Off, so the gray button reads **Track mats: Off**.
- **Selection while tracking.** `MatTrack_Toggle` while already On or Sel with a current highlight stores that line range and stays in Sel mode. Toggle with no selection still turns tracking Off. The remembered highlight is consumed after the click.
- **Right-click.** A right-click with a real selection re-applies `HighlightText` now and on the next frame. The note EditBox and scroll backdrop open the Notes menu unless an item-share menu actually opened. `GLOBAL_MOUSE_DOWN` from the opening click does not dismiss the menu. A leftover `itemShareAteRight` flag is cleared on mouse-down. A plain left-click still clears `S.selA` / `S.selB`. Clearing a selection also clears `S.dragAnchor`, `S.dragNat`, and `S.dragLast`, so a later right-click cannot resurrect the old drag range.
- **Keyboard caret.** `OnCursorChanged` calls `clearNoteSelection()` when the caret byte moves and RightButton is not down, and not during drag, `HighlightText` restore, or pad. Right-click while a drag selection is active still keeps the highlight. `S.rightClicking` stays set from RightButton mouse-down through `noteRightUp`, and `IsMouseButtonDown("RightButton")` accepts `1` as well as `true`.
- Targeted tests: `tests/notes_0202.lua`. Checksums: `ForeverPriceNotes_v0.20.2.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/Core.lua`, `MatTrack.lua`, `LayoutPlan.lua`, `NotesEdit.lua`, `Logic.lua`, TOC, docs, `tests/notes_0202.lua`.

## 0.20.1

Profession-link hover, Track mats overlay scroll, and selective Track mats. Branch `cursor/fpn-0201-track-mats-0a42`, based on `main` at 0.20.0. `db.version` is unchanged. Not installed or checked in game yet.

- **Profession links.** `OnHyperlinkEnter` no longer calls `GameTooltip:SetHyperlink` for `trade:` links (raw or `|Htrade:`). Hover shows "Profession link" / "Click to open". Click still uses the existing `OnHyperlinkClick` path. Tooltip-safe types remain `item`, `spell`, `enchant`, `quest`, `achievement`, `talent`, and `glyph`. `fpnmap:` hover is unchanged.
- **Track mats scroll.** `showOverlay` shows the overlay before measuring. `overlayText` is TOPLEFT only with wrap width. Height uses `GetStringHeight` or a line-count floor, then one next-frame remeasure guarded by a generation counter. `updateEditHeight` calls `UpdateScrollChildRect` and clamps scroll when the child shrinks.
- **Selective Track mats.** `ns.Notes_GetSelection()` keeps the last non-empty highlight across toolbar clicks. Track mats with a selection stores `tab.matTrackSelection = { startLine, endLine }` and `matTrackColorNote` colors only those lines. Button labels: Off / On / Sel. Right-click adds Track mats (selection) and Track all mats. `tab.text` is never rewritten. Toolbar clicks never `SetFocus`.
- Audit follow-up: Calc hover uses the same trade-link filter. Price list, Calc breakdown, Quest detail, Share preview, and Gear Plan notes size the scroll child from the text and call `UpdateScrollChildRect`.
- Targeted tests: `tests/notes_0201.lua`. Checksums: `ForeverPriceNotes_v0.20.1.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/Core.lua`, `MatTrack.lua`, `MatTrackLogic.lua`, `Logic.lua`, `LayoutPlan.lua`, `NotesEdit.lua`, `NotesEditLogic.lua`, TOC, docs, `tests/notes_0201.lua`.

## 0.20.0 PR B

Runtime efficiency for Notes 0.20.0. Branch `cursor/fpn-0200-pr-b-runtime-984e`, based on `main` at `5dad3f5` (merged PR A). C3 (chat ring) and C10–C20 are not included. `db.version` is unchanged. Version stays 0.20.0. Not installed or checked in game yet.

- **C1.** QuestDB and SpawnDB load once, 3 seconds after `PLAYER_ENTERING_WORLD`, out of combat, outside instances, only if a map, minimap, or tracker layer is on. In combat, retry once on `PLAYER_REGEN_ENABLED`. Minimap (0.1 s), tracker (0.5 s), and tooltip post-calls are read-only and never call `LoadAddOn`. Opening the Quests tab still loads at once. Opening the world map loads at once when the world map quest layer is on. Turning worldMap, minimap, or tracker on mid-session uses the same safe load (S1). A missing or failed child addon is latched until `/reload` or the Quests tab retries once and shows the error. AHCore comment and Settings `ah_item` help text now describe this load.
- **C2b.** `UNIT_QUEST_LOG_CHANGED` ignores units other than `"player"`. Quest events mark dirty and bump `gen` on the next tick that needs it, so a burst of `QUEST_LOG_UPDATE` re-plans once.
- **C2.** `RefreshMinimap` compares map, gen, objectives, lowLevel, x, y, facing, radius, half-size, and edgeArrows before allocating a plan or a string key. `RefreshWorld` is unchanged.
- **C6.** Once `doneAll` is true, `QUEST_LOG_UPDATE` rebuilds only `onLog` and does not call `GetAllCompletedQuestIDs`. `doneStamp` still bumps on a real log change. The gap list builds when `Quest_GapIds` is asked.
- **C4.** Kill tracker `syncEvents()` registers hot events only while the tracker is on and at least one row exists. Regen and restriction events stay registered. Activating seeds `K.plates` from `C_NamePlate.GetNamePlates()`. Turning hot events off clears `K.watches` and `K.lastNoGuidDeath` (N1). A failed `RegisterEvent` still logs `registerFailed` (N5).
- **C5.** Mining minimap overlay stays shown at alpha 0. Idle ticks call `HideMiniKids()` once, then skip until the route, setting, minimap visibility, or zone state changes. Other-zone, missing geometry, and missing view-radius returns use the same idle latch (S2).
- Targeted tests: `tests/speed_0200.lua`. Checksums: `ForeverPriceNotes_v0.20.0.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/QuestWorld.lua`, `QuestLogic.lua`, `Quests.lua`, `KillTracker.lua`, `MiningMap.lua`, `AHCore.lua`, `SettingsLogic.lua`, docs, `tests/speed_0200.lua`.

## 0.20.0 PR A

UI and safety for Notes 0.20.0. Branch `cursor/fpn-0200-pr-a-ui-safety-0605`, based on 0.19.8 (`50f083b`). PR B (C1, C2, C2b, C4, C5, C6) is not included. B7 (narrow-window tab keep order) is skipped. `db.version` is unchanged. Not installed or checked in game yet.

- **Settings regroup (B2).** Display only. All 60 entries and slash commands stay. Nine groups, most-used first: Notes window and map, Price replies and tooltips, Quest map/minimap/tracker, Trackers, Item level, PvP, Professions, Mining, Diagnostic logs. Intro text notes that calculator gold options are in `/pnotes questopts` or the Calc panel's Gold options button. No calculator gold rows were added to Settings.
- **Calc Gold options.** A Gold options button on the Calc panel opens the existing Quest options window (`ns.QWUI_ToggleOptions`, same path as `/pnotes questopts`). It does not take keyboard focus.
- **Focus clears (B5/C7).** The main Notes window `OnHide` clears the note EditBox and calc EditBox when they have focus, so X, Escape, `hideWindow`, and any parent hide all release the keyboard. PvP, Professions, and Mining clear their search boxes in each panel's own `OnHide`. Quest options `OnHide` clears the AH cut % EditBox. Every `SetAutoFocus(false)` stays.
- **UISpecialFrames (C8).** The Loot window and BIS dropdown append once, matching the Quests faction list. They are no longer inserted at index 1.
- **Screen fit (B6/C9).** On restore, width and height clamp to `UIParent` minus 40 (same rule as `ns.BIS_ScreenMax`). Resize bounds use the same cap. If the saved anchor would push the title bar off screen, the window re-anchors to CENTER. `saveLayout` saves the clamped size.
- **Minimap menu (B4).** The existing three rows stay (BG Tracker, Edit BG Tracker..., Hide minimap button). Added Quests, BIS, Mining route On/Off, Errors, and Settings. Hide minimap button is last, after Settings. Each row calls the existing open or toggle path and closes the menu. Mining route shows On/Off like BG Tracker.
- **Comment.** `Layout_FixedTabs` keep-order comment now includes PvP. The AHCore / `ah_item` QuestDB load text is updated in PR B.
- Version 0.20.0 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/ui_safety_0200.lua`, `tests/minimap_menu_0200.lua`. Checksums: `ForeverPriceNotes_v0.20.0.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/SettingsLogic.lua`, `Calc.lua`, `Core.lua`, `PvP.lua`, `ProfUI.lua`, `MiningUI.lua`, `LootUI.lua`, `BIS.lua`, `BGTracker.lua`, `QuestWorld.lua`, `LayoutPlan.lua`, TOC, `Logic.lua`, docs, `tests/ui_safety_0200.lua`, `tests/minimap_menu_0200.lua`, `tests/bg_tracker/minimap_menu_sim.lua`, `tests/bg_tracker/bg_editor_sim.lua`, `tests/pvp_scroll_0198.lua`, `tests/test_0150.lua`.

## 0.19.8

PvP tab scroll bars no longer call `SetVerticalScroll` on the panel. Branch `cursor/pvp-scrollbar-0198-8d7a`, based on 0.19.7 (`765b438`). Not installed or checked in game yet.

- **Cause.** `ForeverPriceNotes/PvP.lua` created `listBar` and `gridBar` with `UIPanelScrollBarTemplate` parented to `panel`, a plain Frame. `SetValue(0)` ran before `SetScript("OnValueChanged", ...)`. Forever 1.60.1 `SecureScrollTemplates.lua` default `OnValueChanged` calls `self:GetParent():SetVerticalScroll(value)`, which errors because `panel` has no `SetVerticalScroll`. Stack: `PvP.lua` `SetValue` during `PvP_SetShown`.
- **Fix.** `setupTemplateBar` attaches the custom `OnValueChanged` first, saves `S.barLock`, holds it during `SetMinMaxValues` / `SetValue`, then restores the previous lock. The same setup order is applied to the other `UIPanelScrollBarTemplate` sliders whose parent is a Frame (`QuestTrack.lua`, `AHUI.lua`, `BIS.lua`, `Tier.lua`, `Quests.lua`) and to `ProfUI.lua` `makeScrollBar`.
- Forever 1.60.1 `ScrollUpButton` / `ScrollDownButton` keep Blizzard's `OnClick`. Those handlers call the slider's `SetValue` (and play the click sound). They do not call `GetParent():GetParent()`. After the custom handler is attached, that `SetValue` hits our `OnValueChanged` cleanly, so button `OnClick` is left intact.
- Version 0.19.8 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/pvp_scroll_0198.lua`. Checksums: `ForeverPriceNotes_v0.19.8.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/PvP.lua`, `QuestTrack.lua`, `AHUI.lua`, `BIS.lua`, `Tier.lua`, `Quests.lua`, `ProfUI.lua`, TOC, `Logic.lua`, docs, `tests/pvp_scroll_0198.lua`.

## 0.19.7

Combat hover inspect no longer calls restricted APIs. Branch `cursor/ilvl-combat-inspect-2890`, based on 0.19.6 (`056b887`). Not installed or checked in game yet.

- **Cause.** `queueInspect` built the `IL.InspectGate` options table inline, so Lua evaluated `CanInspect` and `CheckInteractDistance(unit, 1)` before the gate checked `opts.inCombat`. On Forever 1.60.1, `CheckInteractDistance` on a friendly unit is `#nocombat` and fires `ADDON_ACTION_BLOCKED (UNKNOWN())` even inside `pcall`. The inspect was then rejected, teammates were never cached, and every friendly hover in combat called `CheckInteractDistance` again (Warsong Gulch: 179 blocked actions in 6.5 minutes).
- **Fix.** Local `inCombat()` is fail-closed: `ns.IsInCombat()` (`InCombatLockdown`) or `UnitAffectingCombat("player") == true`; an error or secret return counts as combat. `inInspectRange` returns `nil` immediately in combat so `CheckInteractDistance` cannot run. `queueInspect` returns before `CanInspect` or `CheckInteractDistance` when in combat, Inspect is shown, an inspect is pending (`IL.InspectPendingLive`), or the 1.5s throttle (`IL.INSPECT_THROTTLE`) has not elapsed. `ns.ItemLevel_OnUnitTooltip` still shows a cached `Item Level` line in combat and queues an inspect only when `plan == "request"` and not in combat.
- Version 0.19.7 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/ilvl_inspect_0195.lua`. Checksums: `ForeverPriceNotes_v0.19.7.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/ItemLevel.lua`, TOC, `Logic.lua`, docs, `tests/ilvl_inspect_0195.lua`.

## 0.19.6

Each gear item's own item level on item tooltips, character / Inspect slot icons, and bag buttons. Branch `cursor/ilvl-item-slots-bags-d493`, based on 0.19.5 (`0c7d133`). Not installed or checked in game yet.

- **Item tooltips.** `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item)` on `GameTooltip` and `ItemRefTooltip`. Adds `Item Level XX` for equippable gear (armor, weapons, trinkets, rings, neck, cloak, shield, off-hand, relic, ranged) when item level is above 0. Skips shirts, tabards, bags, ammo, quivers, and other non-gear. Item level comes from `C_Item.GetDetailedItemLevelInfo`, then `C_Item.GetItemInfo` 4th return. Duplicate guard: `IL.HasItemLevelLine` is case-insensitive for `Item Level` / `ITEM_LEVEL`, so a Blizzard or TacoTip line is not repeated. Lines are added on every tooltip rebuild. A bag-slot click in progress defers the add one frame. Never writes fields onto `GameTooltip`.
- **Character sheet and Inspect slots.** Own click-through overlay frames (`EnableMouse(false)`) with an `OUTLINE` FontString, colored by item quality. Covers the 17 counted slots (`HeadSlot` through `RangedSlot`); shirt and tabard stay blank. Inspect badges show only while `InspectFrame` is open and `INSPECT_READY` matches the current inspect unit GUID; otherwise they hide. Uncached items request a load and repaint on `GET_ITEM_INFO_RECEIVED`. Never writes keys or setters onto `CharacterHeadSlot` / `InspectHeadSlot`. Per-slot overlays live in a weak-keyed table.
- **Bag buttons.** Same overlay pattern as `KeepMarks.lua`: parented to the bag frame, frame level below the AH Prices dot, bottom-right corner (Keep uses bottom-left, AH Prices top-right, RestedXP top-left). Bag frames are read only from `ContainerFrameContainer.ContainerFrames`, `ContainerFrameN`, `ContainerFrameCombinedBags`, and `rawget(frame, "Items")`. Never `ContainerFrameUtil_EnumerateContainerFrames`, `EnumerateValidItems`, `GetBagSize`, or `GetBagsShown`. Painting is deferred one frame, and skipped synchronously while a bag click is in progress. Refresh on bag open, `BAG_UPDATE_DELAYED`, `GET_ITEM_INFO_RECEIVED`, and toggle changes.
- `/pnotes ilvl itemtooltip on|off`, `/pnotes ilvl slots on|off`, `/pnotes ilvl bags on|off` (each on while item level is on). Settings tab has matching switches.
- Version 0.19.6 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/ilvl_items_0196.lua`. Checksums: `ForeverPriceNotes_v0.19.6.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/ItemLevelLogic.lua` (gear / slot filters, duplicate-line check, quality color, formatting), `ForeverPriceNotes/ItemLevelItems.lua` (tooltips, slot overlays, bag overlays), `ItemLevel.lua` (settings), `Core.lua` (slash), `SettingsLogic.lua`, TOC, docs.

## 0.19.5

Other-player item level on the Inspect window and player hover tooltips. Branch `cursor/ilvl-inspect-tooltip-aea6`, based on 0.19.4 (`93a4e6c`). Not installed or checked in game yet.

- Same math as the character sheet: `ns.ItemLevel_ReadGear(unit)` (defaults to `"player"`) reads inventory slots 1–19, `C_Item.GetItemInfo` / `C_Item.RequestLoadItemDataByID` load uncached items, and `ns.ILVL.Compute` / `ComputeGear` count slots 1–3 and 5–18 with the `tacotip` / `classic` two-hand rule. Shirt and tabard stay excluded. Shown as `Item Level XX.X`.
- **Inspect window.** Lazily hooks `InspectPaperDollFrame` / `InspectFrame` when `Blizzard_InspectUI` loads (or immediately if already loaded). Own child frame `ForeverPriceNotesInspectItemLevel`, post-hooks `OnShow` / `OnHide` only. Anchors under `InspectLevelText` when that frame exists, otherwise on the inspect parent. Reads only a verified `InspectFrame.unit` (nil/secret shows `Item Level ...`). `X.readyGuid` is the GUID whose inspect data the client currently holds: set on `INSPECT_READY`, cleared when inspect is cleared or a new inspect starts. The line stays `Item Level ...` until `X.readyGuid` matches and at least one slot is counted. Never writes keys onto Blizzard frames, never `SetPoint`s a Blizzard frame, no edit box.
- **Hover tooltips.** `TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit)` only. Never `OnTooltipSetUnit`. Never writes custom keys onto `GameTooltip`. Duplicate lines are blocked by scanning existing tooltip fontstrings. Your own tooltip is counted from your gear. Other players use a session cache keyed by a non-secret `UnitGUID` (TTL 180s, max 200, oldest eviction). A miss queues a background `NotifyInspect` only out of combat, with Inspect closed, `CanInspect`, inspect range when `CheckInteractDistance` exists, 1.5s throttle, and a 5s pending timeout so a dropped `INSPECT_READY` cannot wedge the queue. `X.loadOurs` is true only when Notes started that background inspect. Cache writes for another player require `X.readyGuid == guid`, `res.ready`, `count >= 1`, and a settle check: two consecutive ready reads with the same count, or a `0.3s` confirm re-read. `GET_ITEM_INFO_RECEIVED` ignores item IDs we did not request and coalesces re-reads for 0.1s. If the same player's unit tooltip is still open, the line is added and `GameTooltip:Show()` resizes it. In combat, `refreshOpenTooltip` returns before adding a line. The delayed refresh uses only the tooltip's own unit GUID. `ClearInspectPlayer` runs only when `X.loadOurs` is true and `InspectFrame` is not shown.
- Every unit / inspect / tooltip / item read goes through `pcall` and `issecretvalue`. Secret GUIDs, units, links, and tooltip fields are skipped instead of throwing.
- `/pnotes ilvl inspect on|off` and `/pnotes ilvl tooltip on|off` (both on while item level is on). Existing `/pnotes ilvl` commands stay. Settings tab has matching switches.
- Review fixes: `GET_ITEM_INFO_RECEIVED` re-resolves the unit by GUID before caching; pending `INSPECT_READY` falls back when the saved unit GUID is nil or mismatched; changing the two-hand rule clears the session cache; `ADDON_LOADED` unregisters once Inspect and tooltips are installed; `X.shown` follows `InspectPaperDollFrame` visibility when Inspect has multiple tabs.
- Claude review fixes: never cache or show `0.0` before `INSPECT_READY`; `X.readyGuid` / `X.loadOurs`; combat skip before adding a delayed tooltip line; no mouseover fallback on delayed tooltip refresh; release our inspect on failure/timeout; wanted-item filter and 0.1s debounce; 0.3s settle check.
- Claude R2: `InspectFrame` show/hide resets inspect ownership; PaperDoll tab switches keep `X.readyGuid`. Completed background inspects clear `X.loadOurs` / `X.ourGuid`. `INSPECT_READY` is ours only for the pending or `X.ourGuid` match. Settle checks require the same GUID.
- Version 0.19.5 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/ilvl_inspect_0195.lua`. Checksums: `ForeverPriceNotes_v0.19.5.FILES.SHA256SUMS`.

Files: `ForeverPriceNotes/ItemLevelLogic.lua` (cache, TTL/eviction, inspect gate/queue, duplicate-line and secret helpers), `ForeverPriceNotes/ItemLevel.lua` (shared gear read, Inspect UI, hover tooltips), `Core.lua` (slash), `SettingsLogic.lua`, TOC, docs.

## 0.19.4

Errors tab with a built-in error catcher, a red minimap dot, and one chat alert; BG Tracker validated record editor; Quest tab QuestieDB 1.1.16 DB rebuild. Pull requests #12, #11, and #13 merged into `main` (`3071ac8`). Not installed or checked in game yet.

- **Errors tab.** A new fixed **Errors** tab, left of PvP, lists Lua errors, blocked actions (ADDON_ACTION_BLOCKED / ADDON_ACTION_FORBIDDEN), and Lua warnings caught by Notes. Each row shows the addon that caused it, how many times it happened (x42), and the time. Clicking a row shows the full message and stack trace in a read-only box that can be selected and copied with Cmd+C (**Copy** selects all).
- Header: **Session** / **All**, an **Addon** filter (click for the next addon, right-click for the previous), **Capture: On/Off**, **Clear**, and **Copy**.
- The tab reads **Errors (N)** in red when N errors were caught this session.
- Capture chains seterrorhandler and steps aside when !BugGrabber is loaded. Every value from the game is checked with issecretvalue and read inside pcall. Repeats are merged, capture pauses for 3 seconds after more than 20 errors in one second (one notice), and up to 100 errors are kept in ForeverPriceNotesDB.errorLog after /reload (saved on PLAYER_LOGOUT, Clear, and Init).
- /pnotes errors opens the tab; /pnotes errors clear, /pnotes errors on|off. The Settings tab has an **Error catcher (Errors tab)** switch under Diagnostic logs.
- **Alerts.** When a new error is caught while the Errors tab is closed, a red dot shows on the Notes minimap button and one chat line "Notes: <<check error log>>" is printed. Both reset when the Errors tab opens or the log is cleared. An error caught before the minimap button exists shows the dot once the button is built.
- Settings tab: added a **BG log** switch (/pnotes bglog on|off), and the **PvP tab** switch now also matches /pnotes pvp on|off. Cleared 6 luacheck warnings that were already in 0.19.3 (no behavior change).
- Version 0.19.4 in the TOC and Logic.lua (ns.VERSION). Checksums: ForeverPriceNotes_v0.19.4.FILES.SHA256SUMS. Not installed or checked in game yet.

Files: new `ForeverPriceNotes/ErrorLogLogic.lua` (pure Lua logic, dedupe, throttle, caps, saved copy, layout planner `ErrorLog_Plan`) and `ForeverPriceNotes/ErrorLog.lua` (capture, alerts, Errors tab UI). Changed: `Core.lua` (tab, panel, /pnotes errors, init, minimap dot hook), `Logic.lua` (NOTES_COVERING_VIEWS adds "Errors", version), `SettingsLogic.lua`, `ForeverPriceNotes.toc` (ErrorLogLogic.lua and ErrorLog.lua load right after Logic.lua). Review-fix tests: `tests/error_log/error_catcher_sim.lua`.

- **BG Tracker validated record editor.** Per-BG edit popup from the minimap right-click menu (**Edit BG Tracker...**), live W/L/RP validation including the Tuesday Call to Arms changeover split, and `/pnotes bgtracker set <wsg|ab|ds> <wins> <losses>` (`/pnotes bg set`). Saves only when wins and losses match today's recorded Rank Points (100/25 normally, 150/35 for the active Call to Arms BG). Tests: `tests/bg_tracker/bg_editor_sim.lua`.
- **Quest tab QuestieDB 1.1.16 DB rebuild.** QuestDB 0.4.2 with 6,150 quests (+66 new) and 59 factions including The Watchers; SpawnDB 0.1.1; RewardDB 0.4.3; MobNames; RepLogic. 137 dropped start/end locations and 12 NPCs were preserved, 12 spawnless Outland chests are hidden from `!item`, and Davil's Libram was restored.

## 0.19.3

AH tab Level column mirrors WoW Forever 1.60.1 Auction House detail column behavior. Branch `cursor/ah-recipe-skill-level-da42`, based on 0.19.2 (`4abcf62`). Not installed or checked in game yet.

- Forever Camelot `Blizzard_AuctionData.lua` sets Weapons, Armor, and Consumables to `AUCTION_HOUSE_BROWSE_HEADER_REQUIRED_LEVEL` ("Level") and Recipes to `AUCTION_HOUSE_BROWSE_HEADER_RECIPE_SKILL` ("Skill"). Recipe subcategories inherit Skill. Default / All uses Level. `AuctionHouseTableCellLevelMixin` shows `GetExtraBrowseInfo` (recipe skill for recipes) and, when `AuctionHouse_ShouldUseRequiredLevel()` is true, required level for equipment.
- Notes AH tab: `AHBrowse.lua` `B.DetailHeader`, `B.DetailHeaderTip`, `B.DisplayLevel`, `B.ExtractRecipeSkill`, and `B.ReadRecipeSkill`. Weapons, Armor, Consumables, and All keep header Level and show `minLevel` (`C_Item.GetItemInfo` 5th return). Recipes and every Recipe subcategory (Alchemy, Blacksmithing, Cooking, Enchanting, Engineering, First Aid, Leatherworking, Tailoring, Book) switch the header to Skill. In All, a recipe with a profession skill still shows that skill. Class books and other recipes with only a character level fall back to `minLevel`.
- Skill extraction: `C_TooltipInfo.GetItemByID(itemID)` during the existing chunked hydration pass in `AHUI.lua` `tick`, and only after `C_Item.GetItemInfo` has loaded the item. Uncached items retry once loaded; loaded items are cached and not queried again. Never called from paint or from a tight loop in `run`. Never touches Blizzard's AuctionHouseFrame. Every tooltip field goes through `issecretvalue`. Structured lines (`type` 43 / `UsageRequirement` and `usageRequirementType` 2 / `Skill`) and text `Requires%s+.-%((%d+)%)` are both supported. `Requires Level 40` is never parsed as a skill.
- Sort (ascending and descending) and Min/Max filter use the displayed Level or Skill value. Min and Max inputs use `SetMaxLetters(3)` and clamp to 0..300 (`B.ClampFilterLevel`).
- Version 0.19.3 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/ah_level_0193.lua`. Checksums: `ForeverPriceNotes_v0.19.3.FILES.SHA256SUMS`.

## 0.19.2

All-zone ore linking and terrain routes. Branch `cursor/mining-ore-link-terrain-a1bf`, based on 0.19.1 (`d586d5d`). Not installed or checked in game yet.

- Linked ores: `ForeverPriceNotesDB.mining.oreIds` is a set `{ [oreId] = true }`. `db.oreId` stays the primary ore. Load migrates a lone `oreId` into `oreIds` when the set is missing or empty. Works in all 43 zones that ship coordinates in `MiningOreData.lua`.
- `Logic.CollectNodesMulti` keeps `Logic.CollectNodes` for single-ore callers and tags each node with `oreId` / `oreName`. `Logic.StopOreBreakdown`, `Logic.OreSelectionLabel`, and `Logic.OreSelectionKey` format the linked set and per-stop counts.
- Mining UI: `[x]` / `[ ]` on the left of each ore row in the Ore list and the Zone page ore list. The link box links or unlinks; the last ore cannot be unlinked. Clicking the name selects only that ore. No `SetFocus`.
- `MiningCore.lua`, `MiningArrow.lua`, and `Map.lua` use the linked set for `Build()`, status text, `Mining_ActionMessage`, and the arrow token `route.oreKey`. Numbered-stop tooltips show the ore breakdown.
- Terrain layer 1: `Logic.TERRAIN[mapId]` barrier segments, `Logic.SegmentsCross`, `Logic.LegCost` with `Logic.TERRAIN_PENALTY` 100000, used by `TourLength`, `NearestNeighbor`, `TwoOpt`, and `BuildLoop`. Mount Hyjal (`2482`) has 3 segments from `(0.330, 0.520)` to `(0.680, 0.500)`.
- Terrain layer 2: `ForeverPriceNotesDB.mining.blockedLegs[mapId]` stores `{ ax, ay, bx, by }`. Matching is symmetric within 0.04 map units per endpoint. `Mining_BlockLegToNext`, `Mining_ClearBlockedLegs`, and `Mining_BlockedLegCount` live in `MiningCore.lua`. The Notes map numbered-stop right-click menu adds **Block leg to next stop** and, when N > 0, **Clear blocked legs in this zone (N)**, with height sized to the visible rows.
- Review fixes (not checked in game): link-box callback is a local upvalue; shown length uses `PlainTourLength` and there is no module-wide leg context; shared spots within 0.002 collapse and a mine marks every linked ore there; blocked-leg matching uses the smaller of 0.04 and 45% of the closest stops; chat reports block, clear, a leg that cannot be avoided, and refusing to unlink the last ore; a stale `oreIds` set that does not contain `oreId` resets to that ore; the status line shows the blocked-leg count; zone ranking follows the primary ore.
- Version 0.19.2 in the TOC and `Logic.lua` (`ns.VERSION`). Targeted tests: `tests/mining_0192.lua`. Checksums: `ForeverPriceNotes_v0.19.2.FILES.SHA256SUMS`.

## 0.19.1

Minimap right-click menu click fix. Branch `cursor/minimap-menu-click-fix-2e8e`, based on 0.19.0 (`6ffee89`). Tim confirmed in game that clicking "BG Tracker: On" closed the menu immediately without toggling BG Tracker or printing in chat. `mmDismiss` listens to `GLOBAL_MOUSE_DOWN` and called `mmClose()` when `mmOver(f)` was false. `mmOver` only used `_G.MouseIsOver(f)`, so a miss hid the menu before the row's `LeftButtonUp` `OnClick`.

- `mmOver(f)` now checks `f:IsMouseOver()` first (`pcall` + `mmPlain`), then `_G.MouseIsOver(f)`.
- New `mmOverMenu(f)` is true when the menu, any `mmRows` row, or the cursor inside `f:GetRect()` (after `GetCursorPosition()` / `f:GetEffectiveScale()`) is under the mouse. All reads use `pcall` and `mmPlain` / `IsSecret`.
- `GLOBAL_MOUSE_DOWN` uses `mmOverMenu(f)`, so a press on the menu or a row does not dismiss it before `OnClick`. Rows still `RegisterForClicks("LeftButtonUp", "RightButtonUp")`. The right-click reopen guard is unchanged. `GLOBAL_MOUSE_DOWN` is still unregistered on hide.
- Version 0.19.1 in the TOC and `Logic.lua` (`ns.VERSION`). Tests: `tests/bg_tracker/minimap_menu_sim.lua`.

## 0.19.0

BG Tracker daily W-L record and Call to Arms highlight. Branch `cursor/notes-0190-bg-cta-wl-957e`, based on 0.18.0 (`6cda1f2`). Tim, 19 Dec 2026: "would it be possible for the bg tracker to know which holiday bg it is each weekend and highlight that like a bold Green?" and "also cna it count total record for the day WSG: 7-0, 7-2 etc"; he approved the mockup with "perfect". Option A (clean bold green row, no `(CtA)` tag). Not installed anywhere.

### Changes since 0.18.0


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


### Files changed

- `ForeverPriceNotes/BGTrackerLogic.lua`: `losses` in rows (nil = 0), `B.AddLoss`, `B.Outcome`, `B.Comma`, new `B.RowText(label, wins, losses, rp)`, `B.DisplayRows` sums losses; Call to Arms helpers `B.DaysFromCivil`, `B.RealmMinutes`, `B.FallbackCtA`, `B.MinutesToCtAChange`, `B.CtAKeyFromTitle`, `B.CtAEntryActive`, `B.CtAFromEntries`.
- `ForeverPriceNotes/BGTracker.lua`: counts a loss in `matchComplete`; reads the calendar (`realmNow`, `readCalendarCtA`, `updateCtA`), the changeover timer `scheduleCtA`, `styleRow` for bold green / white rows; `CALENDAR_UPDATE_EVENT_LIST` registered only while the tracker is on; log snapshot adds the Call to Arms state.
- `ForeverPriceNotes/ForeverPriceNotes.toc`, `ForeverPriceNotes/Logic.lua`: 0.19.0.
- `tests/bg_tracker/bg_tracker_sim.lua`, `tests/bg_tracker/bg_tracker_check.py`: new checks and red mutants.
- `CHANGELOG.md`, `README.md`, `ForeverPriceNotes/README.md`, `ForeverPriceNotes_v0.19.0.FILES.SHA256SUMS`.

### How to test

- `lua5.1 tests/bg_tracker/bg_tracker_sim.lua --addon ForeverPriceNotes`
- `python3 tests/bg_tracker/bg_tracker_check.py ForeverPriceNotes` (also runs the minimap menu sim)
- `python3 tests/chat_copy/chat_copy_check.py ForeverPriceNotes`
- `/workspace/wow_addon_checks/run_all.sh ForeverPriceNotes` and each data folder
- `/workspace/relay_deploy/keyscan --quick .`

### In-game checks owed for 0.19.0

- Rows read `WSG: <wins>-<losses>, <Rank> Rank`; a lost WSG, AB or DS adds one loss; a draw adds neither.
- The Call to Arms battleground of the week is bold green and the others white; `/pnotes bglog on`, play, `/reload`, and check `cta=` lines to see whether the calendar or the schedule decided.

## 0.17.0

Copy chat. New files ForeverPriceNotes/ChatCopyLogic.lua (pure logic: secret guard, link/color stripping, ring buffer, source choice, popup layout plan) and ForeverPriceNotes/ChatCopy.lua (Chat button popup, chat event capture). Core.lua adds the Chat button, hides it off the notes view, closes the popup when the window hides or another view shows, and adds ns.Note_ReadyForInsert() so insert never writes an unloaded note. LayoutPlan.lua adds chatBtn left of Share in Layout_NotesPlan. The chat frame is only read (GetNumMessages, GetMessageInfo); CopyToClipboard is never called. Tests: tests/chat_copy/.

In-game testing of 0.17.0 (d943b48) found two bugs, fixed here: the popup opened under the Notes window (now FULLSCREEN_DIALOG + SetToplevel(true), Raise() on open, like the other Notes popups), and click-and-drag did not select text in the popup (now the 0.3.3 note-box drag selection: client cursor anchor, HighlightText while held, final highlight on release; the popup OnUpdate runs only while the button is held). Both still need an in-game check.

In-game checks still owed: the General chat history can be read by an addon on Forever 1.60.1 and returns the lines as shown; Cmd+C copies from the popup text box; Insert into note lands at the last cursor spot; no taint popup.

## 0.16.0

Crafting mats on the Professions tab, and more named recipe sources. `ForeverPriceNotes_ProfDBReagents` loads out of combat only, and only when a mats toggle is on. Opening Professions during combat loads the mats when combat ends, and only if that tab and the window are still open. Settings: "Show crafting mats on Professions tab" and "Show mats in tooltip" (`profShowMats`, `profMatsTip`). A `+N` vendor token means N more vendors and is attached to the vendor line. 2,296 recipes = 2,058 verified + 238 held (207 conflicts, 3 client-only, 27 with no data, 1 non-craft). The held indexes are in `ForeverPriceNotes_ProfDBReagentHeld`. The open profession window fills them. Counts are per craft. See `CHANGELOG.md`.

## 0.15.0

The PvP tab is new. `ForeverPriceNotes_PvPDB` loads out of combat only. Opening PvP during combat loads the data when combat ends. Toggles live in `ForeverPriceNotesDB.pvpToggles`. If the tab is hidden, `/pnotes pvp` says to turn it on in Settings. Talent ranks are decoded calculator strings, not guessed points. Item ids without a single verified match are left blank. See `CHANGELOG.md`.

## 0.14.3

Combat loads fail closed. Map, More menu, item level drag, tier date text, and the gold raid date follow the 0.14.2 audit. Chat reply buttons (Whisper, Party, Guild) are not shown while in combat. Opening the Quests tab in combat loads quest data when combat ends. See `CHANGELOG.md`.

## Version standard

- Last number: fixes, wording, and polish only.
- Middle number: anything new (feature, tab, setting), once per release; the last number then resets to 0.
- First number: stays 0 until the addon is finished.

- `tests/chat_copy/notes_chat_copy_sim.lua` loads `ui_frame_harness.lua` from `WOW_ADDON_CHECKS_ROOT` (default `/workspace/wow_addon_checks/lua/ui_frame_harness.lua`).

## 0.18.0

Daily BG Tracker. Pull request #6, branch `cursor/notes-0180-bg-tracker-d24b` (first reviewed at head `84d954e`, round 2 reviewed at head `c5cf51b`), based on 0.17.0 (`d962f91`, pull request #5, branch `cursor/notes-0170-chat-copy-80f6`). The local working branch is `cursor/notes-0180-bg-tracker`. Not installed anywhere yet: the fixes below follow Claude's round 1 review of `84d954e` and round 2 review of `c5cf51b`; round 2 fixes are commit `824b063`; Claude's round 3 review approved `824b063` for Mac testing with two minor items and one note left, and Tim asked for all of them to be fixed. The head to install is the commit with the round 3 fixes (on top of `824b063`), after Claude re-checks it and Tim OKs the Mac install.

### Changes since 0.17.0

- New `ForeverPriceNotes/BGTrackerLogic.lua` (pure logic) and `ForeverPriceNotes/BGTracker.lua` (frame, events, slash commands). Both are listed in the TOC after `TravelArrow.lua`.
- `Core.lua`: `/pnotes bgtracker` (alias `/pnotes bg`) and `/pnotes bglog` dispatch, two help lines, and `ns.BGTracker_Init`, called inside pcall in the `ADDON_LOADED` handler of Core.lua (the block that starts with `if event ~= "ADDON_LOADED" or name ~= addonName then return end`).
- `SettingsLogic.lua`: Settings entries `pn_bgtracker` (on/off) and `pn_bgtracker_lock` (lock/unlock).
- Version 0.18.0 in the TOC and `Logic.lua` (`ns.VERSION`).
- `tests/chat_copy/notes_chat_copy_sim.lua`: the version check now compares `Logic.lua` with the TOC version instead of the fixed text 0.17.0.
- New tests: `tests/bg_tracker/bg_tracker_sim.lua` and `tests/bg_tracker/bg_tracker_check.py`.

### Only WSG, AB and DS (Tim, 19 Dec 2026: "AV is not to be counted", "WSG AB DS")

- Counted and shown: WSG = Warsong Gulch (Forever `Map.csv` ID 489, UiMap 1460), AB = Arathi Basin (529, 1461), DS = Darkspear Islands (2997, 2524). The Darkspear Islands row is labeled `DS`.
- Never counted and never given a row: Alterac Valley (map 30, UiMap 1459) and every other battleground (`instanceType` "pvp" or `C_PvP.IsBattleground()`), for example Battle for Gilneas (map 3005). Saved rows with any other key are dropped on load; an old `di` key is renamed `ds`.
- If Rank Points from a finished WSG, AB or DS match arrive outside within 15 minutes of leaving it, they still go to that WSG, AB or DS. Inside Alterac Valley or another battleground they go to it only during the first 2 minutes after entering that battleground and only before that battleground's own `PVP_MATCH_COMPLETE` (round 2 minor 1).

### Fixes after Claude's review of PR #6

- Per character: counts, day, baseline and visit state are kept in `bgTracker.chars[<player GUID>]` (name-realm if the GUID cannot be read). Another character's Rank Points are never credited. `shown`, `locked` and `pos` stay account-wide.
- Credit order: on a new visit, Rank Points earned since the last read are credited while the previous place is still current; only then is the new battleground set and the new baseline taken.
- Stale baseline: turning the tracker off clears `inBG`, `visitKey`, `baseline` and `baselineAt`. On login or turning on, a change is credited only if the baseline was read within 15 minutes (`PENDING_SECONDS`); otherwise the baseline is reset without crediting.
- One Rank Points jump over 1,500 (`RP_JUMP_CAP`) is held and logged; if the next read is still that high it is rebased without crediting. Reads after `UPDATE_FACTION` / `MAJOR_FACTION_RENOWN_LEVEL_CHANGED` are coalesced for 1 second.
- A repeated `PLAYER_JOINED_PVP_MATCH` on the same saved visit is not a new visit, so a reload cannot count a win twice even if `IsMatchComplete()` reads nil.
- Relog onto the scoreboard of a finished match: if the match is complete and the winner is readable, the win is counted once.
- `/pnotes bgtracker resetpos` moves the frame back to its starting spot; `reset` says it clears today's counts.
- The diagnostic log writes `UPDATE_BATTLEFIELD_SCORE` only when winner or complete changes, and `UPDATE_FACTION` outside battlegrounds only when the Rank Points total changes.
- Removed unused `B.ENTRY_GRACE`, `S.enteredAt` and the wrong comment about the entry baseline.
- Normalize runs at Init and on slash commands, not on every event; `UPDATE_FACTION` redraws only when a row or the day changed; a timer refreshes the list shortly after the daily reset while idle; dragging no longer marks the frame user-placed (`SetUserPlaced(false)`, `SetDontSavePosition(true)`).

### Fixes after Claude's round 2 review of PR #6 (head `c5cf51b`)

- Must-fix 1: turning the tracker off (slash or Settings) now also clears `lastBG`, `lastBGLabel`, `leftAt`, `otherAt` and `otherDone`. Backstop: outside, or inside an untracked battleground, Rank Points go to `lastBG` only when `leftAt` is set and within 15 minutes; never when `leftAt` is nil.
- Must-fix 2: records stay keyed by the player GUID. Once a GUID is read it is remembered in `bgTracker.charIds[<name-realm>]`. If the GUID cannot be read at `ADDON_LOADED` (fresh login), Init does not touch character state; the day rollover and the login read (`enterWorld(c, "login")` with the 15-minute stale-baseline check) run on `PLAYER_LOGIN`, or on the first event where the GUID is readable, or on the first `PLAYER_ENTERING_WORLD`. `PLAYER_LOGIN` is registered for this. A record saved under the name-realm key is folded into the GUID record (`B.MergeNameRealm`). If the GUID is late again in a later session, the remembered GUID is used, so no second record appears.
- Minor 1: inside Alterac Valley or another untracked battleground, delayed Rank Points credit the previous WSG, AB or DS only within `OTHER_BG_GRACE` (2 minutes) after entering it, and never after that battleground fires `PVP_MATCH_COMPLETE` (or a reload there finds `IsMatchComplete()` true). After leaving it, the normal 15-minute window from `leftAt` applies again. (Changed by the round 3 fix below: leaving it now forgets the previous WSG, AB or DS.)
- Minor 2: the 1,500 jump cap (`B.RP_JUMP_CAP`) is a guess; no Forever maximum single-match Rank Points gain is documented. `bgTracker.rpJumpCap` (a positive number in `ForeverPriceNotesDB`) overrides it. In game, read the bglog `credit:` lines (`delta=`) to see real single gains, and raise the cap if a real WSG, AB or DS gain is above it.
- Minor 3: one read below the baseline is held (`drop:held`), like a large positive jump. If the next read is back at or above the baseline, nothing is lost; only if it is still lower is the baseline rebased (`drop:rebase`).
- Nit 1: the idle daily-reset timer is armed only while the tracker is on; turning it off cancels it, and it is not re-armed while off.
- Nit 2: removed the duplicate `S.cur*` assignments and the repeated `newVisit` line in `enterWorld`, the unused `B.LabelFor` (with its dead `bg:` branch) and the dead label code in `row()`.

### Fixes after Claude's round 3 review of PR #6 (head `824b063`)

Tim, 19 Dec 2026: "i want it all fixed".

- Minor 1: leaving Alterac Valley or another untracked battleground (to the outside, to a WSG, AB or DS, or to a different untracked battleground) now also clears `lastBG`, `lastBGLabel` and `leftAt`, before the Rank Points read on that zone change. A reward paid on leaving it, or by an `UPDATE_FACTION` just after, can no longer land on the previous WSG, AB or DS. Inside the untracked battleground the round 2 limits still apply (first 2 minutes, before its own match completes), so late WSG points while loading into AV still go to WSG. Late points after leaving WSG, AB or DS straight to the outside still credit it for 15 minutes.
- Minor 2: when a low read is still low on the 1-second recheck and the baseline is rebased down (`drop:rebase`), the total from before the drop is saved as `dropFrom` (per character, survives /reload). While the total is at or below `dropFrom`, a rise moves the baseline but credits nothing (`drop:return`). When the total goes above `dropFrom`, only the part above it is credited (`drop:above`), and `dropFrom` is cleared. `dropFrom` is also cleared when it is no longer below the baseline, when turning the tracker off, and when a new WSG, AB or DS visit starts (so a real drop, such as a season change, does not hold back the next match). The jump cap is measured from `dropFrom` while it is set.
- Note 3: `/pnotes bgtracker cap` prints the current Rank Points jump cap and whether it is the default or custom. `/pnotes bgtracker cap <n>` sets `bgTracker.rpJumpCap` to a whole number above 0. `/pnotes bgtracker cap reset` or `/pnotes bgtracker cap default` removes it and restores the 1,500 default. Anything else (text, 0, negative, fractions, infinity) is refused with a message and changes nothing. The `cap` command never toggles the tracker.
- Tests: `tests/bg_tracker` now has 128 sim checks and 41 red mutants, including Claude's round 3 scenarios (WSG win +150, Gilneas, leave Gilneas, +200 stays `WSG: 1, 150 Rank`; DS low read 500 below for 3 seconds, then the true +150 stays `DS: 0, 150 Rank`). Three older checks were changed to match the new rules: the delayed-points-in-AV check now reads inside that same AV visit before leaving it; "RP arriving after leaving AV" now expects no WSG credit; after a real drop, a gain that stays below the total from before the drop is no longer credited, and the part above it is.

### Rank Points formula (Forever `Interface/AddOns/Blizzard_UIPanels_Game/Camelot/PVPRankFrame.lua`, client 1.60.1.71346)

```lua
local PVP_RANK_POINTS_FACTION_ID = 2800;                                                    -- line 1
local totalRepForCurrentRank = C_MajorFactions.GetTotalReputationForRenownLevel(factionID, rankLevel);  -- line 146
local myTotalRep = totalRepForCurrentRank + rankPoints;                                     -- line 147
```

`rankPoints` is `progressionInfo.renownReputationEarned` (line 138). So `GetTotalReputationForRenownLevel(2800, level)` is the total needed to reach the current rank, and the season total is that plus the points inside the rank. This matches `B.SeasonTotal`. In game, compare the bglog `rpTotal=` with the season total on the Rank frame. If the Rank Points API is missing, the tracker prints one chat line while in WSG, AB or DS.

### Look and controls

- Frame `ForeverPriceNotesBGTracker` on UIParent. No background or border; on mouse hover only, a dark tint (black 0.35) and a faint gold edge (1 px). Hidden again on mouse leave.
- Gold `GameFontNormal` header `BG Tracker`. White `GameFontHighlight` rows with a black drop shadow (1, -1): `WSG: <wins>, <rank> Rank`, `AB: ...`, `DS: ...`, then a thin gold divider and a gold `Total: <wins>, <rank> Rank`.
- Left-drag anywhere, clamped to the screen. Position saved in `bgTracker.pos` as `{ point, relPoint, x, y }`.
- Locked, or in combat: the frame ignores the mouse (click-through). Unlocked (the default), it takes mouse clicks over its area outside combat.
- Default position: right side of the screen. Default: on, unlocked.

### Slash commands

- `/pnotes bgtracker` toggles on/off. `/pnotes bgtracker on|off|lock|unlock|reset|resetpos` (`reset` clears today's counts for this character; `resetpos` moves it back). `/pnotes bgtracker cap [<n>|reset|default]` shows, sets or resets the Rank Points jump cap.
- `/pnotes bglog on|off|clear`: diagnostic log, off by default.
- Settings tab: "BG Tracker" and "BG Tracker locked in place" run the same commands.
- Right-click the Notes minimap button: menu (own frames, `ForeverPriceNotesMinimapMenu` in BGTracker.lua, `ns.MinimapMenu_Toggle` called from the Core.lua minimap OnClick) with "BG Tracker: On" / "BG Tracker: Off" (calls `ns.BGTracker_Slash("")`, the same toggle as `/pnotes bgtracker`) and "Hide minimap button" (the old right-click action, `btn.fpnHideSelf`). Closes on a choice, a second right-click (button OnMouseDown -> `ns.MinimapMenu_OwnerMouseDown`), outside click (GLOBAL_MOUSE_DOWN while shown), Escape (UISpecialFrames), or when the button hides. If the menu fails, right-click falls back to hiding the button.

### SavedVariables (`ForeverPriceNotesDB`)

- `bgTracker.shown` (bool, default true), `bgTracker.locked` (bool, default false), `bgTracker.pos` ({point, relPoint, x, y}): account-wide.
- `bgTracker.chars[charKey]`, one table per character:
  - `day`: day key, `r<server time of next daily reset>` from `C_DateAndTime.GetSecondsUntilDailyReset()` + `GetServerTime()` (within 5 minutes counts as the same day), or `d<YYYY-MM-DD>` local date if that API is missing.
  - `rows[key] = { wins, rp }`, key `wsg`, `ab` or `ds` only.
  - `baseline`, `baselineAt`: last read Rank Points season total and when it was read.
  - `lastBG`, `lastBGLabel`, `leftAt`: last WSG, AB or DS and when it was left (Rank Points credited up to 15 minutes after leaving).
  - `counted`: this match's result was already handled (reload dedupe). `inBG`, `visitKey`: current visit, so a reload inside the same battleground is the same visit.
  - `otherAt`, `otherDone`: when the current Alterac Valley or other untracked battleground was entered, and whether its match completed.
  - `dropFrom`: after a drop rebase, the Rank Points total from before the drop; rises up to it are not credited.
- `bgTracker.charIds[<name-realm>] = <player GUID>`: remembers each character's GUID for sessions where it cannot be read at `ADDON_LOADED`.
- `bgTracker.rpJumpCap` (optional number): overrides the 1,500 Rank Points jump cap.
- `bglog = { ver = 1, on, seq, max = 300, log = { lines } }`: capped diagnostic log.

### Counting rules

- Wins: on `PVP_MATCH_COMPLETE`, a win when the winner equals `GetBattlefieldArenaFaction()` (Forever `PVPMatchResults.lua` logic). Counted once per match; `counted` is saved. A new visit clears `counted` only when the match is not complete. An unreadable (secret) result is not final. Only WSG, AB and DS wins count.
- Rank Points: the positive change of the season total is credited to the WSG, AB or DS the player is in, or to the last one if it was left (`leftAt` set) within 15 minutes, including while outside. Inside Alterac Valley or another battleground, only in its first 2 minutes and before its own match completes. On a new visit, earlier changes are credited to the previous place before the new battleground and baseline are set.
- Every event payload and API result goes through `issecretvalue`.

### Not yet confirmed in game (lesson 0)

- Whether `UPDATE_FACTION` fires when Rank Points change, and whether Rank Points arrive before or after leaving the battleground.
- Whether `GetInstanceInfo()` `instanceID` equals the Map.csv ids, and the `instanceType` string in a battleground.
- Whether `PVP_MATCH_COMPLETE` fires again after a reload, and whether `PLAYER_JOINED_PVP_MATCH` fires on a reload.
- Whether `GetBattlefieldArenaFaction()` is readable by addons in Forever.
- Whether a rank-up read can briefly show the new rank with the old points inside it (the 1,500 jump guard covers it), or the old rank with the new points (the held low read covers it).
- Whether `UnitGUID("player")` can be unreadable at `ADDON_LOADED` on a fresh login (handled either way).
- The largest Rank Points gain one WSG, AB or DS match gives (the 1,500 jump cap is a guess; check bglog `credit:` lines).
- Use `/pnotes bglog on`, play one battleground to the end, `/reload`, then read `ForeverPriceNotesDB.bglog`.

### How to test

- `python3 tests/bg_tracker/bg_tracker_check.py ForeverPriceNotes` (sim plus red mutants).
  - The same command also runs `tests/bg_tracker/minimap_menu_sim.lua` (minimap right-click menu) and its red mutants.
- `python3 tests/chat_copy/chat_copy_check.py ForeverPriceNotes`.
- `/workspace/wow_addon_checks/run_all.sh ForeverPriceNotes`.
- In game: `/pnotes bgtracker` shows WSG, AB, DS and Total; play WSG, AB or DS and check the row after the match; `/reload` in the finished battleground and check no double count; play AV and check nothing changes; drag, lock, unlock, resetpos; Settings switches.
  - Right-click the Notes minimap button: the menu opens with the BG Tracker state; click it to turn the tracker off and on; second right-click, outside click and Escape close it; "Hide minimap button" hides the button (`/pnotes minimap` shows it again); left-click and Shift+click still work.
