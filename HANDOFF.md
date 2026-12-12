# Notes (ForeverPriceNotes) 0.14.3: handoff notes

Key-free. This replaces the 0.14.2 handoff.

## Current state

- Version **0.14.3** (Interface 16001). Previous release: 0.14.2.
- In game: not yet checked for 0.14.3. Leave the pull request unmerged until that review.

## What the addon does

Account-wide notes window for WoW Forever 1.60.1 (Interface 16001) with item and quest links, rearrangeable note tabs, AH prices, a zone map and dungeon maps, kill tracker, gold tracker with named sessions, a Quests tab, a calculator, Track mats, keep marks, Best in Slot, Gear Plan, Tier, Mining, Professions, item level on the character sheet, share to chat, and a waypoint arrow. Saved account-wide in `ForeverPriceNotesDB`.

## File layout

| Folder | Contents |
|---|---|
| ForeverPriceNotes/ | Main addon |
| ForeverPriceNotes_BISDB/ | Best in Slot data |
| ForeverPriceNotes_EnchantDB/ | Enchant data |
| ForeverPriceNotes_ProfDB/ | Profession data |
| ForeverPriceNotes_QuestDB/ | Quest data |
| ForeverPriceNotes_RewardDB/ | Quest reward data |
| ForeverPriceNotes_SpawnDB/ | Spawn data |
| ForeverPriceNotes_TierDB/ | Tier set data |
| ForeverAHPrices/ | `ForeverAHPrices.toc`, `PriceAPI.lua`, `README.md`, `Data.lua.example`. **No Data.lua in git.** |

## Data.lua

`ForeverAHPrices.toc` lists `Data.lua`. That file is not in this repository. On a machine that uses the AH helper it is a symlink to the helper's live price file. Do not delete it, do not replace it with a regular file, and do not commit it. A zip of this addon must not contain `ForeverAHPrices/Data.lua`.

If there is no helper and no symlink, copy `ForeverAHPrices/Data.lua.example` to `ForeverAHPrices/Data.lua` so the addon can load with empty prices. Notes then shows no auction prices until real data is present.

## Install rules

- WoW must be closed before copying files.
- Copy files one by one. Do not delete addon folders. Do not write through a symlink.
- Never overwrite SavedVariables.

## 0.14.3

Combat loads fail closed. Map, More menu, item level drag, chat reply buttons, tier date text, and the gold raid date follow the 0.14.2 audit. See `CHANGELOG.md`.

## Version standard

- Last number: fixes, wording, and polish only.
- Middle number: anything new (feature, tab, setting), once per release; the last number then resets to 0.
- First number: stays 0 until the addon is finished.
