# Changelog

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
