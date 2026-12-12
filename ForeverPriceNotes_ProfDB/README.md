# Forever Price Notes - Professions DB (0.3.43)

Load-on-demand data for the Price Notes Professions tab: professions, tiers,
trainers, specializations and recipes (name, skill, the item a recipe makes
`it=`, item effect text). Crafting materials for verified recipes live in
ForeverPriceNotes_ProfDBReagents (Notes 0.16.0). Loaded when you open the
Professions tab or the calculator needs a recipe, never in combat.

0.3.43 fold-in (01 Dec 2026, "everything pulls from one location"): recipe rows
no longer carry their own "how to get" text (`how=` / `d=`). How a recipe is
learned lives in ForeverPriceNotes_RewardDB (`learn`, one row per recipe here,
with vendors, quests, NPCs and notes from that one store); the tab builds the
line from it. Specialization rows keep `d=` (a description, not an item source).
