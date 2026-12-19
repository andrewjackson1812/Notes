# Notes 0.18.0 (ForeverPriceNotes)

Notes addon for **World of Warcraft Forever** (interface 16001). Account-wide notes with item and quest links, rearrangeable note tabs, AH prices, maps with pins, kill and gold trackers, a Quests tab, calculator, Best in Slot / Gear Plan / Tier / PvP tabs, Mining and Professions tabs (trainers, patterns, and crafting materials), and a waypoint arrow. See `ForeverPriceNotes/README.md` for the full feature notes per version, `CHANGELOG.md` for 0.16.0, and `HANDOFF.md` for the handoff notes.

## Install

1. Download this repository (Code > Download ZIP) and unzip it.
2. Copy the `ForeverPriceNotes*` folders into the `Interface/AddOns` folder of your WoW Forever installation. Copy `ForeverAHPrices` only if that folder is not already in AddOns. Never replace an existing `ForeverAHPrices` folder. That folder's `Data.lua` is a live symlink on a machine that uses the AH price helper, and replacing the folder would break it.
3. `ForeverAHPrices/Data.lua` is not in this repository. On a machine that uses the AH price helper it is a symlink to the helper's live price file. Do not delete that symlink and do not replace it with a normal file. This repo ships `ForeverAHPrices/Data.lua.example` only, and git ignores `Data.lua`.
4. If you have no helper and no symlink, copy `Data.lua.example` to `Data.lua` in that same folder. The addon can then load with empty prices. Notes shows no auction prices until real data is there.
5. Restart the game (or type `/reload`) and enable **Notes** in the AddOns list on the character screen.
