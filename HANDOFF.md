# Notes (ForeverPriceNotes) 0.14.2: handoff notes

Written Dec 10, 2026 (EST, 24-hour) by Grok Bey. Key-free. Times are 24-hour EST. This replaces the older `HANDOFF_NOTES.md` (0.3.13, Nov 25, 2026) in Drive Apps › WoW Addons › ForeverPriceNotes.

## Current state
- **Installed on Tim's Mac:** Notes 0.14.2, installed Dec 10, 2026 11:53:09–11:53:10 EST with `install_notes_0142.sh` (exit 0). Previous installed version: 0.14.1 (installed Dec 9, 19:06 EST).
- **Where:** `/Volumes/WoW/World of Warcraft/_forever_/Interface/AddOns/` folders `ForeverPriceNotes`, `ForeverPriceNotes_BISDB`, `ForeverPriceNotes_EnchantDB`, `ForeverPriceNotes_ProfDB`, `ForeverPriceNotes_QuestDB`, `ForeverPriceNotes_RewardDB`, `ForeverPriceNotes_SpawnDB`, `ForeverPriceNotes_TierDB`, and `ForeverAHPrices` (without Data.lua).
- **Package:** `ForeverPriceNotes_v0.14.2.zip`, 2,802,460 bytes, sha256 `8e2e09da24cd404a3b1b5e75222916cecb5c95d95645ab90ab8346521b91f3f7`. `ForeverPriceNotes_v0.14.2.FILES.SHA256SUMS` lists 116 files, sha256 `67548c5824651c1b9f55f991500247876e3e3cb16014bb0ff594376165bcf8d7`.
- **Verified after install:** all 116 FILES.SHA256SUMS OK; the only file in those folders not in the sums is the ForeverAHPrices/Data.lua symlink, which was kept. TOC versions: ForeverPriceNotes 0.14.2, EnchantDB 0.14.2, TierDB 0.14.2; BISDB 0.3.36, ProfDB 0.3.43, QuestDB 0.4.1, RewardDB 0.4.1, SpawnDB 0.1.0, ForeverAHPrices 0.2.0 (each data addon keeps its own version). Data.lua link `-> /Users/tim/ForeverAHPrices/live/AddOns/ForeverAHPrices/Data.lua`, resolves. Notes SavedVariables unchanged (ForeverPriceNotes.lua 612,814 bytes, sha256 `1b0be44507ed0afb68d9d9f6b8bca51f41c6beddd1b6522c711caeb8ae8d6ce5`; .bak 608,834 bytes). Other addons unchanged; Raid Frames still 0.4.2.
- **Backup on the Mac:** `/Users/tim/WoWAddonBackups/ForeverPriceNotes_backup_0.14.1_2026-12-10_1153` (all 9 folders, 116 files plus the Data.lua symlink kept as a link; identical to the installed 0.14.1 before the install).
- **In game:** not yet checked for 0.14.2.

## What the addon does
Account-wide notes window for WoW Forever 1.60.1 (Interface 16001) with item and quest links, tabs (drag or right-click to rearrange your own note tabs since 0.14.0), AH prices from Forever AH Prices, a zone map and dungeon maps with pins, kill tracker, gold tracker with named sessions, a built-in Quests tab with search, chains, rewards and a Rep filter, a calculator with gold prices and shopping lists, Track mats / Calc mats, keep marks on bag items, Best in Slot and Gear Plan (with an enchant panel) and Tier tabs, Mining tab with ore routes, Professions tab, item level on the character sheet, share to chat, and a waypoint arrow. Saved account-wide in `ForeverPriceNotesDB`.

## File layout (116 files in the zip)
| Folder | Files | Contents |
|---|---|---|
| ForeverPriceNotes/ | 91 | Main addon: `ForeverPriceNotes.toc`, `Core.lua`, `Logic.lua`, tabs (Quests, BIS, GearPlan, Enchant, Tier, Mining, Prof, AH, Settings), map files (`Map*.lua`), trackers, `TabOrder*.lua`, `README.md`, `Textures/` (8 .tga) |
| ForeverPriceNotes_BISDB/ | 3 | Best in Slot data |
| ForeverPriceNotes_EnchantDB/ | 2 | Enchant data |
| ForeverPriceNotes_ProfDB/ | 3 | Profession data |
| ForeverPriceNotes_QuestDB/ | 4 | Quest data |
| ForeverPriceNotes_RewardDB/ | 3 | Quest reward data |
| ForeverPriceNotes_SpawnDB/ | 4 | Spawn data |
| ForeverPriceNotes_TierDB/ | 3 | Tier set data |
| ForeverAHPrices/ | 3 | `ForeverAHPrices.toc`, `PriceAPI.lua`, `README.md`. **No Data.lua**: the live Data.lua is a symlink written by the AH helper. |

## Build, test and install
- **Checks:** shared kit `/workspace/wow_addon_checks` plus the 0.14.2 side kit (`side_kit_notes_0.14.2.zip`). Per Tim's rule, test only the change plus the install-safety checks: `package_safety` (KEYSCAN), `toc_load_lines` and TOC interface, `luacheck`, `american_spelling`, Data.lua link.
- **0.14.2 change checks (review brief):** `tab_reorder` PASS, 224 passed, 0 failed; the 0.14.1 tree FAILS 3 `[menuclose]` findings; 40 red mutants all FAIL.
- **Install-safety results (box, Dec 10, 2026 11:48 EST):** ForeverPriceNotes: package_safety PASS (91 files), toc_load_lines PASS (79), luacheck PASS (0/0, 79 files), american_spelling PASS. All 7 data addons and ForeverAHPrices: package_safety, toc_load_lines, luacheck, american_spelling PASS.
- **Installer:** `install_notes_0142.sh <ForeverPriceNotes_v0.14.2.zip> <.../Interface/AddOns>`; `ForeverPriceNotes_v0.14.2.SHA256SUMS` (one line, the zip hash) sits next to the zip. It checks the zip sha, refuses a zip carrying ForeverAHPrices/Data.lua, copies files one by one, never deletes folders, never writes through a symlink, and checks the Data.lua link afterward. **It makes no backup**, so make a hand backup of the installed Notes folders first.
- **Install rules:** WoW must be closed. A WoW addon install needs only Tim's plain OK (no code).
- **Data.lua symlink rule:** `AddOns/ForeverAHPrices/Data.lua -> /Users/tim/ForeverAHPrices/live/AddOns/ForeverAHPrices/Data.lua`. Never delete or replace it (the 0.7.1 install did and blanked the AH tab). After every install check it is still that link and resolves.
- **SavedVariables:** never overwrite WTF files.

## Version history (recent)
| Version | What changed | Install on Tim's Mac |
|---|---|---|
| 0.12.0 | Claude's Notes build | installed |
| 0.14.0 | Rearrangeable note tabs (drag, Move left / Move right); Claude's 0.13.1 fixes (enchant panel info lines, Calc mats label, Escape closes panel first) | not installed on its own |
| 0.14.1 | "AH prices as of" line moved to the top of the enchant panel info box | installed Dec 9, 2026 19:06 EST (from 0.12.0) |
| 0.14.2 | Tab right-click menu closes after Move left / Move right (Tim, Dec 9, 19:38 EST) | installed Dec 10, 2026 11:53:09 EST |

## Open items
- In-game checks owed by Tim: right-click a tab, Move left / Move right: the tab moves and the menu closes; Rename and Delete still close it. Narrow enchant panel: Map: On, widen the map, smallest Notes window, reopen the enchant panel, screenshot with the "AH prices as of" line at the top of the info box.
- Enchant panel size: Tim said it stays the same size and no resize is needed ("nah enchant is good no need to make it resize"). Side note only: an open enchant panel is not clipped and can stick out if the Gear Plan area is narrowed afterward; close and reopen it.
- Rule-25 cleanup and historian App Notes are held until Tim's in-game check.

## Version standard (Tim, Oct 29, 2026)
- Last number: fixes, wording and polish only.
- Middle number: anything new (feature, tab, setting), once per release; the last number then resets to 0.
- First number: stays 0 until Tim says the addon is finished.

## Where the copies live
- **Drive WoW › Claude** (folder id `1wNj41pLYZ1NYNvdF13YMTtiEjEEa412K`): `ForeverPriceNotes_v0.14.2.zip` id `1KSCsx_GRRmmaEDZcullo3hn9QRrqH-8R` (2,802,460 bytes); `CHANGELOG_NOTES_0.14.2.md` id `1dEqhUNveODdKbnzVO2qxlFXWytM0Z592`; `REVIEW_BRIEF_NOTES_0.14.2.md` id `1VO_kXVDJ3tJkFPb5OUu2K6_ajLwErAqD`.
- **Drive Apps › WoW Addons › ForeverPriceNotes** (folder id `1muRu4rvK8og1ADPgZmeX4KdYLi5UDyOi`): Source `1dJ3rDIMMvmfLmpIiJWvQOs4nd1mh2WOX`, versions `1VscNURH69KJD9lmiGod6r-9Ae_bnDExZ`, older `HANDOFF_NOTES.md` `18coHtvxKoqpsYaQSLbUpEp6PCn2mZBjs`.
- **GitHub:** https://github.com/andrewjackson1812/Notes (public, empty before this release).
- **Box:** `/workspace/fpn_0142` (handoff_0142/, drive_back/, sidekit/).
