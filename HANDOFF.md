# Notes (ForeverPriceNotes) 0.18.0: handoff notes

Key-free.

## Current state

- Version **0.18.0** (Interface 16001). Previous version: 0.17.0 (PR #5, not merged).
- In game: 0.18.0 is not installed or checked in game yet. Leave pull requests #5 and #6 unmerged until the in-game screenshot checks pass.

## What the addon does

Account-wide notes window for WoW Forever 1.60.1 (Interface 16001) with item and quest links, rearrangeable note tabs, AH prices, a zone map and dungeon maps, kill tracker, gold tracker with named sessions, a Quests tab, a calculator, Track mats, keep marks, Best in Slot, Gear Plan, Tier, PvP (gear, best in slot, talent grids, and ranks), Mining, Professions, item level on the character sheet, share to chat, and a waypoint arrow. Saved account-wide in `ForeverPriceNotesDB`.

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

Daily BG Tracker. Pull request #6, branch `cursor/notes-0180-bg-tracker-d24b` (reviewed head `84d954e`), based on 0.17.0 (`d962f91`, pull request #5, branch `cursor/notes-0170-chat-copy-80f6`). The local working branch is `cursor/notes-0180-bg-tracker`. Not installed anywhere yet: Claude reviewed `84d954e`, the fixes below follow that review, then Tim's OK is needed before any Mac install.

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
- If Rank Points from a finished WSG, AB or DS match arrive after zoning into Alterac Valley, another battleground, or outside, they still go to that WSG, AB or DS within 15 minutes of leaving it.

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

- `/pnotes bgtracker` toggles on/off. `/pnotes bgtracker on|off|lock|unlock|reset|resetpos` (`reset` clears today's counts for this character; `resetpos` moves it back).
- `/pnotes bglog on|off|clear`: diagnostic log, off by default.
- Settings tab: "BG Tracker" and "BG Tracker locked in place" run the same commands.

### SavedVariables (`ForeverPriceNotesDB`)

- `bgTracker.shown` (bool, default true), `bgTracker.locked` (bool, default false), `bgTracker.pos` ({point, relPoint, x, y}): account-wide.
- `bgTracker.chars[charKey]`, one table per character:
  - `day`: day key, `r<server time of next daily reset>` from `C_DateAndTime.GetSecondsUntilDailyReset()` + `GetServerTime()` (within 5 minutes counts as the same day), or `d<YYYY-MM-DD>` local date if that API is missing.
  - `rows[key] = { wins, rp }`, key `wsg`, `ab` or `ds` only.
  - `baseline`, `baselineAt`: last read Rank Points season total and when it was read.
  - `lastBG`, `lastBGLabel`, `leftAt`: last WSG, AB or DS and when it was left (Rank Points credited up to 15 minutes after leaving).
  - `counted`: this match's result was already handled (reload dedupe). `inBG`, `visitKey`: current visit, so a reload inside the same battleground is the same visit.
- `bglog = { ver = 1, on, seq, max = 300, log = { lines } }`: capped diagnostic log.

### Counting rules

- Wins: on `PVP_MATCH_COMPLETE`, a win when the winner equals `GetBattlefieldArenaFaction()` (Forever `PVPMatchResults.lua` logic). Counted once per match; `counted` is saved. A new visit clears `counted` only when the match is not complete. An unreadable (secret) result is not final. Only WSG, AB and DS wins count.
- Rank Points: the positive change of the season total is credited to the WSG, AB or DS the player is in, or to the last one if left within 15 minutes, including while in Alterac Valley, another battleground, or outside. On a new visit, earlier changes are credited to the previous place before the new battleground and baseline are set.
- Every event payload and API result goes through `issecretvalue`.

### Not yet confirmed in game (lesson 0)

- Whether `UPDATE_FACTION` fires when Rank Points change, and whether Rank Points arrive before or after leaving the battleground.
- Whether `GetInstanceInfo()` `instanceID` equals the Map.csv ids, and the `instanceType` string in a battleground.
- Whether `PVP_MATCH_COMPLETE` fires again after a reload, and whether `PLAYER_JOINED_PVP_MATCH` fires on a reload.
- Whether `GetBattlefieldArenaFaction()` is readable by addons in Forever.
- Whether a rank-up read can briefly show the new rank with the old points inside it (the 1,500 jump guard covers it).
- Use `/pnotes bglog on`, play one battleground to the end, `/reload`, then read `ForeverPriceNotesDB.bglog`.

### How to test

- `python3 tests/bg_tracker/bg_tracker_check.py ForeverPriceNotes` (sim plus red mutants).
- `python3 tests/chat_copy/chat_copy_check.py ForeverPriceNotes`.
- `/workspace/wow_addon_checks/run_all.sh ForeverPriceNotes`.
- In game: `/pnotes bgtracker` shows WSG, AB, DS and Total; play WSG, AB or DS and check the row after the match; `/reload` in the finished battleground and check no double count; play AV and check nothing changes; drag, lock, unlock, resetpos; Settings switches.
