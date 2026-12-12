# Notes (ForeverPriceNotes) 0.14.3: handoff notes

Key-free. Times are 24-hour Eastern. This is the handoff for [andrewjackson1812/Notes](https://github.com/andrewjackson1812/Notes) branch `main`. It replaces the 0.14.2 handoff. Take over from this file plus `README.md`, `CHANGELOG.md`, and `ForeverPriceNotes/README.md` (per-version feature notes).

WoW Forever 1.60.1, Interface 16001. The visible name is Notes. Saved account-wide in `ForeverPriceNotesDB`.

## Current state

- **GitHub `main`:** Notes **0.14.3**. PR #1 merged Dec 12, 2026 12:50 EST at `0f49ec4` from `f3abcad` on `cursor/notes-0143-audit-fixes-f87f`. The merge commit and `f3abcad` share one tree. Parent on `main` before that merge: `de93046` (Notes 0.14.2).
- **0.14.3 install:** Dec 12, 2026 12:48:58 EST, WoW closed. Previous installed version: 0.14.2 (Dec 10, 2026 11:53 EST). A manual backup of the 8 installed ForeverPriceNotes folders (113 files) was made in `<local backup dir>` right before the copy. After the copy, 113/113 files matched (OK 113, bad 0) and those folders had no extra files.
- **In flight:** 0.15.0 (PvP tab) is installed for in-game testing and is not on `main`. 0.16.0 is in progress off 0.15.0. See [In flight](#in-flight).
- **In game:** checks still owed are listed under [In-game checks still owed](#in-game-checks-still-owed).

## What the addon does

Account-wide notes window for WoW Forever 1.60.1 (Interface 16001) with item and quest links, rearrangeable note tabs (drag, or right-click Move left / Move right, since 0.14.0), AH prices from Forever AH Prices, a zone map and dungeon maps with pins, kill tracker, gold tracker with named sessions, a Quests tab (search, chains, rewards, and a Rep filter), a calculator with gold prices and shopping lists, Track mats / Calc mats, keep marks on bag items, Best in Slot, Gear Plan with an enchant panel, Tier, Mining with ore routes, Professions, item level on the character sheet, share to chat, and a waypoint arrow. Saved account-wide in `ForeverPriceNotesDB`.

Open or close the window with `/pnotes` or `/pricenotes`. The waypoint arrow is `/wayp`. Mining is also `/fmine`. Auction search is also `/ahp`. The full slash list is the help text in `ForeverPriceNotes/Core.lua`. Built-in tabs (Sessions, Quests, Mining, AH, Prof, Settings, Gear Plan, Tier) stay on the right. Tabs the player made can be reordered and that order is saved.

`ForeverPriceNotes.toc` optional deps: ForeverAHPrices, GatherMate2, ForeverMining. The seven `ForeverPriceNotes_*DB` addons are load-on-demand (`LoadOnDemand: 1`) and depend on ForeverPriceNotes. As of 0.14.3 they refuse to load while in combat.

## File layout

117 files in the nine addon folders on `main`. The 0.14.3 zip had 122 files: those nine folders, `CHANGELOG.md`, `README.md`, `HANDOFF.md`, `tests/test_0143.lua`, and `ForeverPriceNotes_v0.14.3.FILES.SHA256SUMS`.

| Folder | Files | Contents |
|---|---|---|
| ForeverPriceNotes/ | 91 | Main addon: `ForeverPriceNotes.toc`, `Core.lua`, `Logic.lua`, tabs (Quests, BIS, Gear Plan, Enchant, Tier, Mining, Prof, AH, Settings), map files (`Map*.lua`), trackers, `TabOrder*.lua`, `README.md`, `Textures/` (8 .tga) |
| ForeverPriceNotes_BISDB/ | 3 | Best in Slot data |
| ForeverPriceNotes_EnchantDB/ | 2 | Enchant data |
| ForeverPriceNotes_ProfDB/ | 3 | Profession data |
| ForeverPriceNotes_QuestDB/ | 4 | Quest data |
| ForeverPriceNotes_RewardDB/ | 3 | Quest reward data |
| ForeverPriceNotes_SpawnDB/ | 4 | Spawn data |
| ForeverPriceNotes_TierDB/ | 3 | Tier set data |
| ForeverAHPrices/ | 4 | `ForeverAHPrices.toc`, `PriceAPI.lua`, `README.md`, `Data.lua.example`. **No Data.lua in git.** |

`tests/test_0143.lua` covers the 0.14.3 audit. `.gitignore` ignores `ForeverAHPrices/Data.lua`, `SavedVariables/`, zip packages, and key files.

Each data addon keeps its own TOC version:

| Addon | Version |
|---|---|
| ForeverPriceNotes | 0.14.3 |
| ForeverPriceNotes_EnchantDB | 0.14.2 |
| ForeverPriceNotes_TierDB | 0.14.2 |
| ForeverPriceNotes_BISDB | 0.3.36 |
| ForeverPriceNotes_ProfDB | 0.3.43 |
| ForeverPriceNotes_QuestDB | 0.4.1 |
| ForeverPriceNotes_RewardDB | 0.4.1 |
| ForeverPriceNotes_SpawnDB | 0.1.0 |
| ForeverAHPrices | 0.2.0 |

ForeverAHPrices also declares `ForeverAHPricesDB` so older settings stay on disk. Notes copies them once and does not write that saved variable. `PriceAPI.lua` exposes `ForeverAHPrices_GetCheapest`, `ForeverAHPrices_GetScanTime`, and `ForeverAHPrices_GetData`.

## Data.lua

`ForeverAHPrices.toc` lists `Data.lua`. That file is not in this repository. On a machine that uses the AH helper it is a symlink to the helper's live price file. Do not delete it, do not replace it with a regular file, and do not commit it. A zip of this addon must not contain `ForeverAHPrices/Data.lua`.

If there is no helper and no symlink, copy `ForeverAHPrices/Data.lua.example` to `ForeverAHPrices/Data.lua` so the addon can load with empty prices. Notes then shows no auction prices until real data is present.

On a live install the link is `<WoW>/_forever_/Interface/AddOns/ForeverAHPrices/Data.lua`, and it points at the AH helper's live `Data.lua`. The 0.7.1 install replaced that link and blanked the AH tab. After every install, check the path is still a symlink and that it resolves. `Data.lua.example` is an empty stub (`ns.meta`, `ns.p`, `ns.n`, `ns.q`). Git ignores the name `ForeverAHPrices/Data.lua`. The 0.14.2 and 0.14.3 installs left the live link in place, and it resolved.

## What 0.14.3 changed

Audit fixes. No new tab. Detail is also in `CHANGELOG.md`.

1. Quest, reward, spawn, BiS, profession, enchant, and tier data refuse to load while in combat. A thrown or secret combat check counts as in combat.
2. The notes map moves the player dot only when position or facing changes. World-map pins update only while the world map is open, and skip a secret map id.
3. The More tab menu scrolls inside its box and opens above the button near the bottom of the screen.
4. The item level drag ignores a secret cursor and updates only while dragging.
5. Whisper, Party, and Guild buttons under a chat item link are parented to the UI parent, shown on the next frame, and not shown in combat (or if the tooltip closed first).
6. Opening the Quests tab in combat retries the quest-data load once when combat ends.
7. Tier lines say the raids open on 9 Dec 2026 only before that date. After it they say the drop is not in the data yet. Gold picker raid names use the game clock when the calendar date is missing or secret.
8. The Quests panel builder stays under Lua 5.1's upvalue limit (60 upvalues and 200 locals per function). On the merged tree, `ForeverPriceNotes/Quests.lua` max upvalues is 22. Share says "Canceled".
9. `ForeverAHPrices/Data.lua` stays out of the repository. `Data.lua.example` is an empty stub.
10. Claude's PR #1 review follow-ups are included: guards on `ItemRefTooltip:IsShown()` and `ns.normalizeLinkedQuests`, the `goldServerDate` comment, handoff notes restored without personal paths, the one-shot post-combat Quests retry, and the changelog note on combat-skipped reply buttons.

Recorded checks on that PR: `luac5.1 -p` clean on 88 `.lua` files (87 addon files plus `tests/test_0143.lua`), British-spelling scan 0 hits, `lua5.1 tests/test_0143.lua` 89 passed and 0 failed.

## Version history

0.14.1 was installed from 0.12.0 (Claude's Notes build, waypoint arrow, visible name Notes). 0.14.0 was not installed on its own.

| Version | What changed | Install |
|---|---|---|
| 0.14.0 | Rearrangeable note tabs (drag, Move left / Move right). Claude's 0.13.1 fixes: enchant panel info lines, Calc mats label, Escape closes the panel first. | not installed on its own |
| 0.14.1 | "AH prices as of" line moved to the top of the enchant panel info box. | Dec 9, 2026 19:06 EST |
| 0.14.2 | Tab right-click menu closes after Move left / Move right (Tim, Dec 9, 2026 19:38 EST). | Dec 10, 2026 11:53 EST |
| 0.14.3 | Audit fixes: combat-safe data loads, map and menu fixes, reply buttons, one-shot Quests combat retry. Ten bullets above. PR #1 merged Dec 12, 2026 12:50 EST at `0f49ec4` from `f3abcad`. 113/113 files matched. | Dec 12, 2026 12:48:58 EST |

## Install record

Live folders: `<WoW>/_forever_/Interface/AddOns/` with `ForeverPriceNotes`, `ForeverPriceNotes_BISDB`, `ForeverPriceNotes_EnchantDB`, `ForeverPriceNotes_ProfDB`, `ForeverPriceNotes_QuestDB`, `ForeverPriceNotes_RewardDB`, `ForeverPriceNotes_SpawnDB`, `ForeverPriceNotes_TierDB`, and `ForeverAHPrices`. Backups live in `<local backup dir>`. SavedVariables stay in the game's WTF folder.

### 0.14.3 (Dec 12, 2026 12:48:58 EST)

- WoW was closed. The eight ForeverPriceNotes folders were backed up (113 files), then copied file by file. `ForeverAHPrices` was not replaced. Its `Data.lua` symlink was still a symlink and it resolved.
- Package: `ForeverPriceNotes_v0.14.3.zip`, 2,818,826 bytes, sha256 `b30d8e5d9a9d18681a2ee9bdabfb5df09ecbb20e3dcf9d8996e4662a90775bc9`, 122 files. No `ForeverAHPrices/Data.lua`, no `.git`. Key scan PASS (0 hits).
- Verify result: OK 113, bad 0, no extra files in the eight folders.

### 0.14.2 (Dec 10, 2026 11:53 EST)

- Installed 11:53:09–11:53:10 EST with `install_notes_0142.sh` (exit 0), from 0.14.1. The script checks the zip sha256, refuses a zip that carries `ForeverAHPrices/Data.lua`, copies files one by one, never deletes addon folders, never writes through a symlink, and checks the `Data.lua` link afterward. It makes no backup. `ForeverPriceNotes_v0.14.2.SHA256SUMS` (one line, the zip hash) sits next to the zip.
- Package: `ForeverPriceNotes_v0.14.2.zip`, 2,802,460 bytes, sha256 `8e2e09da24cd404a3b1b5e75222916cecb5c95d95645ab90ab8346521b91f3f7`. `ForeverPriceNotes_v0.14.2.FILES.SHA256SUMS` lists 116 files, sha256 `67548c5824651c1b9f55f991500247876e3e3cb16014bb0ff594376165bcf8d7` (that sums file is in the repo root). All 116 sums OK. The only file in those folders outside the sums was the `ForeverAHPrices/Data.lua` symlink, which was kept, and it resolved.
- Backup: `<local backup dir>/ForeverPriceNotes_backup_0.14.1_2026-12-10_1153` (all 9 folders, 116 files plus the `Data.lua` symlink kept as a link). Identical to the installed 0.14.1 before that install.
- SavedVariables were unchanged: `ForeverPriceNotes.lua` 612,814 bytes, sha256 `1b0be44507ed0afb68d9d9f6b8bca51f41c6beddd1b6522c711caeb8ae8d6ce5`; the `.bak` file 608,834 bytes. Other addons were unchanged. Raid Frames stayed 0.4.2.
- Change checks: `tab_reorder` PASS, 224 passed, 0 failed. The 0.14.1 tree fails 3 `[menuclose]` findings. 40 red mutants all fail. Install-safety (Dec 10, 2026 11:48 EST): `package_safety`, `toc_load_lines`, `luacheck`, and `american_spelling` PASS on ForeverPriceNotes (91 files, 79 TOC load lines, luacheck 0/0) and on all 7 data addons and ForeverAHPrices.

## In flight

### 0.15.0 PvP tab

PR #2, https://github.com/andrewjackson1812/Notes/pull/2, branch `cursor/pvp-tab-0150-4860`, commit `4b93b53`. Built on 0.14.3 (`0f49ec4`). Cleared by Claude Round 3 and installed for in-game testing on Dec 12, 2026 at 17:41 EST. The pull request is still open. `main` does not contain 0.15.0.

The tab sits to the left of Tier. Views are Gear, BiS, Talents (an in-game 3-tree grid with picked/max counts), and Ranks. Every view and filter is toggleable. `/pnotes pvp` opens it on the character's faction and class. `ForeverPriceNotes_PvPDB` is load-on-demand and refuses to load in combat, including a thrown or secret combat check. Toggles are saved in `ForeverPriceNotesDB.pvpToggles`.

### 0.16.0 Professions

Professions crafting mats and full recipe sources. In progress, based on 0.15.0. Continue that work from the 0.15.0 line.

## In-game checks still owed

### From 0.14.2

- Right-click a note tab, then Move left or Move right: the tab moves and the menu closes. Rename and Delete still close the menu. To move a tab several places, right-click it again, or drag it.
- Narrow enchant panel: turn Map on, widen the map, shrink the Notes window to its smallest, reopen the enchant panel. The "AH prices as of" line is at the top of the info box. When Forever AH Prices is not loaded, the "Forever AH Prices is not loaded" line takes that first place instead.

### From 0.14.3

- Open the Quests tab in combat, then leave combat. Quest data loads on that one retry, with the tab left open.
- Whisper, Party, and Guild under a chat item link appear out of combat only. They show on the next frame. If the tooltip closes before that frame, they do not appear. They do not appear in combat.

Rule-25 cleanup and historian App Notes stay held until Tim's in-game check.

## Enchant panel size

Tim's decision: the Enchant panel keeps its existing size. It has no resize grip. It takes its size from the Gear Plan area when it opens: as wide as that area (up to 360 px) and as tall as that area (up to 440 px). An open enchant panel can stick out if the Gear Plan area is narrowed afterward. Close it and open it again.

## Storage and release

Tim's standing rule, Dec 12, 2026:

- WoW addon source lives on **GitHub only**: https://github.com/andrewjackson1812/Notes. `main` is the merged release. In-flight work stays on its pull-request branch until it is merged.
- Drive `WoW/Claude` is used for Claude review markdown files.
- Send the addon pull request to Claude for review before installing it.
- A WoW addon Mac install needs Tim's plain OK. The OK has no code in it. WoW must be closed.
- Test only the change, plus the install-safety checks: the `ForeverAHPrices/Data.lua` symlink is intact and resolves, `luac5.1` is clean, Lua 5.1 upvalue and local limits hold (60 upvalues, 200 locals), American spelling, and the tree is key-free.

## Install rules

- WoW must be closed before copying files.
- A WoW addon Mac install needs Tim's plain OK (no code).
- The installer makes no backup. Make a manual backup of the installed Notes folders first. Put it in `<local backup dir>`.
- Copy files one by one. Do not delete addon folders. Do not write through a symlink.
- Never replace the `ForeverAHPrices` folder. Keep the `ForeverAHPrices/Data.lua` symlink intact, and after install check that the link is still there and that it resolves.
- Never overwrite SavedVariables (the game's WTF files).
- A release zip must not contain `ForeverAHPrices/Data.lua`, `.git`, or a key.

## Version standard

Tim, Oct 29, 2026:

- Last number: fixes, wording, and polish only.
- Middle number: anything new (feature, tab, setting), once per release; the last number then resets to 0.
- First number: stays 0 until the addon is finished.

## Public repo safety

This repository is public. Keep personal machine paths out of it. Write the game install as `<WoW>/_forever_/Interface/AddOns/` and backups as `<local backup dir>`. Do not commit home-directory paths, volume paths, `ForeverAHPrices/Data.lua`, SavedVariables, API keys, tokens, or `.env` files. American spelling in player-facing text (Share says "Canceled").
