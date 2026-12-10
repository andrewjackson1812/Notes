# ForeverPriceNotes_BISDB

Load-on-demand data for the Price Notes Best in Slot window (0.3.32c, data version 2; raid notes added in 0.3.36).
Price Notes loads it only when you open the BIS window (/pnotes bis or the BIS button).

Generated on 2026-11-28 (EST) by reading these public WoW: Forever pages. No item was invented:

| Source | What it covers | URL |
| --- | --- | --- |
| Wowhead Forever class guides | Level 60 pre-raid BIS, ranked (BiS/Great/Good/Option) with sources, 27 BIS pages (Assassination Rogue tables still empty) | https://www.wowhead.com/forever/guides/classes (…/bis-gear) |
| Zockify | Level 60 pre-raid BiS per spec and faction (no Frost Mage or Subtlety Rogue list; Guardian used for Feral tank) | https://www.zockify.com/forever/bis/ |
| Timesaver.gg | Best gear at levels 5, 10, ... 60 per spec and faction (excludes raid, PvP, reputation turn-ins) | https://timesaver.gg/tools/wow-forever/leveling-gear |
| ForeverDB | Best item per slot at levels 5, 10, ... 60, with an evidence label (Seen in Forever / Forever client / Classic data / not known) | https://foreverdb.net/bis |

0.3.43 fold-in (01 Dec 2026, "everything pulls from one location"): this data keeps
only item IDs, names, quality, evidence and the ranked lists. The source text (with its
drop rates and "Sold by" lines) was moved into ForeverPriceNotes_RewardDB and removed
here (`src` table gone, item field 3 is 0). The BiS window builds each source line from
that store; until it is loaded the line says "Source loading". Two items (19140 Cauterizing
Band, 21836 Ritssyn's Ring of Chaos) only drop in raids in the store, so their 9 entries
now carry the raid bit.

Entry mask bits: 1 Wowhead, 2 Zockify, 4 Timesaver, 8 ForeverDB, 16 raid source.
An entry is shown as "unconfirmed" when only one source lists it, or when ForeverDB says its
source is Classic data, not known yet, or an unconfirmed clue. PvP-rank rewards were left out.

## Checks done on this data (0.3.32c)

- Every one of the 2,091 items was checked against its WoW Forever item tooltip
  (Wowhead `dataEnv=16`): the stored name is the Forever name (so a row shows a
  real name even before the game has the item cached), plus quality, slot,
  armor/weapon type, "Requires Level" and class limits.
- Items in the wrong slot were moved (shields listed as Two-Hand, rings listed as
  Neck) or removed; a Two-Hand weapon is never listed as Main Hand or Off Hand.
- Removed: items a class cannot use at that level (armor type, class-limited
  items, shields, off-hand weapons for classes that cannot dual wield) and items
  whose required level is above the start of the level range.
- Weapon types Classic did not allow but Forever lists (for example Druid
  polearms) are kept with a visible note.
- Faction comes from the source (one-faction quests, reputations, capital
  vendors, faction tags), not from which list named the item.
- Source text uses names only (NPCs, zones, quests); no ids.
- 11,199 entries (11,041 Non-Raid, 158 Raid), up to 4 per slot (6 for rings and
  trinkets) per class, spec, level range, Raid/Non-Raid and faction.
- Prices are kept and read as prices ("Sold by Pix Xizzix for 75 Tarnished
  Undermine Real"); an NPC any source says sells an item is never shown as
  "Drops from"; item stats are never shown in place of a source.

## Raid-row notes (0.3.36, generated Nov 29, 2026 EST)

Each raid row in the BIS window gets a note saying whether it is the best pick.

The Raid tab shows a color key: green "Top pick in these lists", orange "Not top
pick", red "Non-raid ... has better stats", gray "stat comparison unconfirmed".
Row tags: green "N sources", orange "unconfirmed" (one source, or Classic / not
known source).

**(a) Source ranking.** All pieces for a slot (raid and non-raid) are in one ranking:
pieces more sources list come first, then the best rank any source gives. If a piece
ranks above the raid item, the row says "Not top pick: <item> ranked higher (<sources>)".
You wear two rings and two trinkets, so for those it takes two higher pieces one
character can wear together (an Alliance-only and a Horde-only piece never pair up).
The faction filter applies.

**(b) Stats** (`raidcmp` in BISDB.lua, from `gen_statcmp.py`). Only from WoW: Forever sources:

| What | Source | URL |
| --- | --- | --- |
| Item stats | Wowhead Forever tooltips (`dataEnv=16`) AND ForeverDB item pages (datamined from Forever client 1.60.1.71139); a stat counts only when both show the same value | https://www.wowhead.com/forever/item=ID , https://foreverdb.net/item/ID |
| Stat values per spec | MythicSim simulated stat weights (Forever client 1.60.1.70707, pinned Nov 29, 2026) | https://mythicsim.com/wow-forever/stat-priority |
| Stat order per spec | Wowhead Forever stat-priority guides | https://www.wowhead.com/forever/guide/classes/CLASS/SPEC/stat-priority-pve-dps |

A non-raid piece has "better stats for <spec>" only when BOTH hold:
1. its MythicSim score (sum of stat x simulated value over the whole item) is more than
   5% higher than the raid item's (MythicSim treats values within 5% as about equal), and
2. Wowhead's stat priority, read top-down, favors it too: the highest-priority stat
   where the two items differ is higher on the non-raid piece.

If the two sources disagree, the note says "stat comparison unconfirmed". Damage stats
only: Stamina, armor, resistances and other survival stats are not counted (MythicSim
leaves them out; the tooltip says when the raid item has more of them). "+N Spell
Power" raises damage and healing; for damage specs it counts once, as spell damage.

"Stat comparison unconfirmed" (never "better") when:
- the spec is a healer (Restoration Druid, Holy Paladin, Discipline and Holy Priest,
  Restoration Shaman) or a tank (Protection Paladin, Protection Warrior): MythicSim has
  no healing weights and its tank pages measure damage and threat only;
- either item's stats differ between Wowhead Forever and ForeverDB, or ForeverDB has none;
- either item has weapon damage (MythicSim does not state its unit), single-school spell
  damage (only one source weighs it), a Use / Chance on hit / Equip effect, a set bonus
  or a random enchantment;
- the raid item has more of a stat one of the sources does not weigh (for example Spirit
  on MythicSim's Warlock, Elemental and Retribution pages).
"stat comparison unconfirmed for X of Y pieces" means some pieces were compared and none
was better, but X could not be compared.

For rings and trinkets it takes two better pieces that can be worn together.
Not modeled: hit and expertise caps, set bonuses, procs, and which pieces you already wear.

## 0.13.0 BiS review (Dec 9, 2026 EST)

- Crafted items whose recipe needs a raid-only reagent (Malleable Essence of
  Nature, Fiery Core, Lava Core, Core Leather, Nexus Crystal, Frozen Rune) are
  on the Raid side at level 60 (Justice, Grovekeeper, Conviction, Grimstitch,
  Spiritcaller, Demonheart, Glory, the Molten Core crafts and others), each
  with a note naming the reagent. Quest rewards whose chain needs a raid drop
  (Head of Onyxia, Nexus Crystal) are on the Raid side too.
- Items behind a reputation nobody can earn yet (The Watchers, Zandalar Tribe,
  Barkskin Burrow Revered) are on the Raid side with a "not obtainable yet" note.
- Artisan's Tier crafted pieces carry a note: only one can be worn (two with the
  Rousing Seed Pod).
- Items that need a Horde-only reputation are flagged Horde, items that need an
  Alliance-only reputation are flagged Alliance (or list the Horde equivalent).
- The note column ("unconfirmed") also marks the items whose availability in
  WoW Forever could not be verified.
