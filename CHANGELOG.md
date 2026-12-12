# Changelog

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
