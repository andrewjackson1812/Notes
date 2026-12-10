# Forever Price Notes - Spawn DB 0.1.0

Load-on-demand data for Forever Price Notes 0.3.18: NPC and object spawn
coordinates, quest givers and turn-ins, quest-item drop sources, object
objectives, and exclusive-quest groups. Price Notes loads it out of combat
the first time a quest map, minimap, tracker, or tooltip layer needs it.

## Source and credit

All data in `SpawnDB.lua` was generated at build time from **QuestieDB
Forever 1.1.6** (baked `QuestieDB_Forever.toc`, sha256
`6edc0a7c344f7c1b66c38e331b9dd61132b4992466b355e1d0163a67adb181f4`,
build commit `4377c981ac368d1593ec92788218e0a689a6a02b`), which ships with
Questie 12.14.0.

Thanks to the Questie and QuestieDB authors and contributors — code:
Logonz; data: Aero, Muehe, TheCrux (BreakBB), Drejjmit, Dyaxler, Cheeq,
TechnoHunter, Yttrium, and everyone else who contributed
(https://github.com/Questie/Questie).

Questie's database is licensed under the GNU General Public License v3, so
this data folder is GPLv3 too; the full license text is in `LICENSE.txt`.
No Questie code, art, name, or logo is used: the generator only reads the
data and writes it in a smaller format.

## What was changed

- Kept: every NPC (15,564) and object (7,480) record that decodes, with all
  map spawns (134,491 NPC and 62,641 object points). The 1,750 NPC and 749
  object points stored as `-1,-1` (instance-only, no map position) are left
  out; the kit check `spawn_db_parity` proves kept + left out = source.
  NPC 18232 is listed in the source ID list but has no record there.
- Left out: patrol waypoints, and items that no quest needs.
- Coordinates are rounded to 0.01 map percent.
