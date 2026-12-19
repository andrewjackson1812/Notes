# Notes (ForeverPriceNotes) 0.17.0: handoff notes

Key-free. This replaces the 0.15.0 handoff.

## Current state

- Version **0.17.0** (Interface 16001). Previous release: 0.16.0.
- In game: not yet checked for 0.16.0. Leave the pull request unmerged until that review.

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
