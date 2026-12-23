# Forever Price Notes - Reward DB 0.4.3

This is a load-on-demand data addon for Forever Price Notes. It loads the first
time the Quests reward search, the reward filters, a quest's reward list or the
Loot list needs it, or (0.3.44) from the "!item" preload after login, out of
combat and outside instances, never from a whisper. It never loads in combat or from a tooltip. 0.3.43: it is the one
data store for "where does this item come from": the BiS window and the
"[item] !item" whisper reply read it too (0.3.44: the reply never loads it; the preload does).

0.4.2 (Notes 0.16.0) replaces recipe learn rows and appends 144 vendors and 114 notes from `RewardDB_learn.lua`. A `+N` token in a vendor list means N more vendors that are not named. The row format is unchanged.

0.4.1 is a version bump only for this data addon (no data change; data as 0.3.56). Host change: the Quests tab reads its boss lists to tie quests to raids (QuestProgressLogic.lua).

0.4.0 is a version bump only for this data addon (no data change; data as 0.3.56).

0.3.55 is a version bump only for this data addon (no data change).

0.3.54 is a version bump only for this data addon (gather still stores QuestDB's "Un Goro Crater"; the apostrophe is a display override in Quest_ZoneName).

0.3.53 adds two build-time display copies (declared in `derived`) so `!item` can name a gathered source and a quest's dungeon without loading SpawnDB or QuestDB:

- `gather[itemID]`: unique `{ object name, zone }` pairs from SpawnDB object lists (QuestieDB Forever 1.1.16) and QuestDB zone names.
- `qdungeon[questID]`: GoldInstances name when it uniquely matches the quest's QuestDB dungeon or raid zone, otherwise that QuestDB zone name.

- `q`: item rewards for each quest, split into always given and choice.
  `u = N` counts reward items on Wowhead's list for that quest that are not in
  the WoW Forever item data, so they are left out.
- `items`: name and quality for each item (from Wowhead Forever), plus class,
  subclass, equip slot and required level (from the WoW Forever client item
  data, build 1.60.1.71139).
- `drops`: the rare and epic drops of each dungeon and raid, by boss, with the
  drop chance in tenths of a percent, plus a separate instance trash list
  (0.3.44: world drops are in neither; see `world`).
  0.3.43: drop rates merged from the Wowhead Forever NPC pages (638 empty
  rates filled, 146 different rates replaced by Wowhead Forever, 1111 new rare
  or epic boss drops; 1000 trash items Wowhead also shows on a boss keep their
  trash entry and get that boss too). The Barrow Deeps and Hyjal Summit are
  listed with no drops yet (no Forever drop data; they open 9 Dec 2026).
- `vendors`: `{ name, npcID or false, zone, x, y }`. The vendor list is the only
  vendor data in Price Notes (0.3.43 fold-in). Zone and spot are kept here only
  when the spawn data has no spot for that NPC (15 of 113); otherwise the spot is
  read from the spawn data, the one home for NPC and mob locations.
- `notes`: source text with no structured home (for example "Reputation: ...");
  rates removed, nothing that repeats a drop, quest or vendor.
- `few` (0.3.45, Claude review of 0.3.44): an item seen on mobs in only one or
  two instances and on no open-world NPC is NOT a world drop. `[itemID] = {
  chance in thousandths of a percent or false, instance, [instance] }`, stored
  once; the !item reply, tooltip, recipe text and loot list say "drops in A
  and B, X%" and mark unreleased raids. 29 items (the 7 AQ20/AQ40 enchanting
  formulas, Magister's Belt, Shadowcraft Bracers, Dreadmist Belt, the
  Blackfathom Deeps + Scarlet Monastery four, Ace of Elementals, ...).
- `derived = { "q.t", "q.l", "gather", "qdungeon" }` (0.3.46, Tim + Claude review of 0.3.45, finding
  1, option a): the header list of the ONLY fields in this store that copy
  another data addon. `q[id].t` and `q[id].l` are build-time copies of QuestDB
  `q[id].n` (title) and `.lv` (level), written by the generator, never edited
  by hand. They exist so a quest-reward !item reply names the quest while the
  1.9 MB QuestDB is not loaded; QuestDB wins whenever it is loaded. The kit
  check one_fact_one_place allows exactly this list and fails any other copied
  QuestDB fact (a quest zone, a second title table, a copy in another data
  addon); instance_drops proves every copy equals QuestDB.
- `q[id].t` / `.l` (0.3.45): see `derived` above.
- 0.3.45 world rule: a world drop is seen in 3+ instances or marked "World
  drop" by a Forever source: 212 world drops (178 + 33 BiS + 1 moved from
  `few` by its BiS "World Drop" line). The 0.3.44 text below said 2+.
- `world` (0.3.44): every world drop once, `[itemID] = chance in thousandths of
  a percent` (550 = 0.55%) or `false` when there is too little data. The chance
  is the MEDIAN of count/outof over every Wowhead Forever NPC page that lists
  the item (one value per page; pages with fewer than 500 kills skipped). A
  world drop is in no boss list, no trash list, and has no mob ref. Rule: no
  boss chance of 5% or more, and on pages of 2+ instances or on 3+ bosses of
  one instance all under 2% (one-instance items over 0.2% median stay that
  instance's trash). 241 world drops (208 from the boss pages, 33 marked
  "World drop" in the BiS lists). Recipes learned from a world-drop recipe
  item use the learn ref `w<itemID>`.
- `src`: only the facts that have no other home: `v<k>[:cost]` vendor, `N<npcID>` drops from that NPC (spot in the spawn data), `D` drop from a
  creature not named yet, `x<k>` a note. Drops, quest rewards, crafts and
  open-world mobs are NOT stored here; Price Notes builds that index at run time
  from `drops`, `q`, the Professions data `it=` and the spawn data.
- `learn[profession][i]`: how recipe i of that profession is learned
  (`how|refs|flags`), one row per Professions-data recipe; the Professions tab
  builds its "how to get" line from it. The Professions data keeps no copy.

0.3.43 fold-in (01 Dec 2026, "everything pulls from one location"): the BiS
source text, the Professions recipe how-to-get text and the BiS "Sold by" text
were folded in here (7 BiS drop rates moved into `drops`; the rest became
vendor, quest `o`, N, w or note entries) and removed from the BiS and
Professions data. Item names in `items` and in the BiS data are labels, not
source facts.

Sources: Wowhead Forever only (dataEnv 16, read Nov 30 2026), cross-checked
against ForeverDB's WoW Forever kills. No Classic data is used, and Wowhead
wins when the two disagree. See research/COVERAGE.md and
research/DUNGEON_COVERAGE.md in the build workspace for coverage and gaps.
