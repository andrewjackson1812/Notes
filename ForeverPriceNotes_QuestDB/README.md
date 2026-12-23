# Forever Price Notes - Quest DB 0.4.1

0.4.1: version only (data unchanged). Host change in this build: done / total counts on every quest group, Missing rewards, raid groups and saved characters in the Quests tab.

0.4.0: version only (data unchanged). Host change in this build: quest items in the Quests tab are real item links.

0.3.56: version only (data unchanged). Host change in this build: drag-to-pan no longer stops when the cursor passes over a pin.

0.3.55: version only (data unchanged). Host change in this build: mouse-wheel zoom, drag-to-pan, and a Reset button on every in-addon Notes map.

0.3.54: version only (data unchanged). Host changes in this build: Quest_InstanceRange only ranges dungeon/raid zones, and zone display shows Un'Goro Crater.

0.3.53: version only (data unchanged). Host changes in this build: !item names gathered world-object sources and adds the dungeon to a quest-reward reply.

0.3.52: version only (data unchanged). Host fixes in this build: KEEP / Professions share buttons send the painted item (no leftover link), and an uncached item shows no share buttons.

0.3.48: version only (data unchanged).

0.3.47: version only (data unchanged). The quest-to-wing map lives in the main addon (QuestWings.lua), not here.

0.3.46: version only (data unchanged from 0.3.45). RewardDB q[].t / q[].l are declared build-time copies of this addon's n / lv (RewardDB `derived`).

0.3.45 (1 Dec 2026): chain and reputation fields for every quest, added by
`tools045/qdb/add_chain_rep.py` from the same QuestieDB Forever 1.1.6 data:
`nx` (next quest, only where the next quest does not already list this one;
239 quests), `ex` (quests you can't do together with this one; 579), `mr` /
`xr` (minimum / maximum reputation; 308 / 41). Blackmaw Hold and the Azshara
Timbermaw quests get their chain links, the Neutral Timbermaw Hold
requirement, the repeatable flag (Legashi Horns, Blackmaw Pouches), Feeding
Time! (92067) and A Lost Memento's item start (Feathered Charm Necklace)
from Wowhead Forever quest pages and guides. Zone 16554 Blackmaw Hold added.
Two quests (208, 8283) had their tag inside the pickup table; fixed.

Older notes (0.3.13):

Load-on-demand compact Forever quest database for Forever Price Notes.
The data is unchanged from 0.3.12; 0.3.13 adds this credit file and the
license text.

## Source and credit

Generated at build time from **QuestieDB Forever 1.1.16** (baked
`QuestieDB_Forever.toc`, sha256
`3375ebe872bb7a58a3ae2b825214bad268f2e6177b44479a71dae1aea4fc5678`,
Questie release v12.22.0+v1.1.16), the
Forever area-to-map tables, and Questie Era tag corrections.

Thanks to the Questie and QuestieDB authors and contributors — code:
Logonz; data: Aero, Muehe, TheCrux (BreakBB), Drejjmit, Dyaxler, Cheeq,
TechnoHunter, Yttrium, and everyone else who contributed
(https://github.com/Questie/Questie).

Questie's database is licensed under the GNU General Public License v3, so
this data folder is GPLv3 too; the full license text is in `LICENSE.txt`.
No Questie code, art, name, or logo is used.
