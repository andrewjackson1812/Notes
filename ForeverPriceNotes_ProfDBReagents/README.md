# Forever Price Notes - Profession Reagents (0.16.0)

Load-on-demand crafting materials for the Professions tab. `ProfDB_reagents.lua`
holds 2,058 verified recipes as `prof[index] = "itemID:count,itemID:count"`,
the same index as `ForeverPriceNotes_ProfDB.recipes`. `ProfDB_reagent_names.lua`
is the item-name fallback when `GetItemInfo` has not cached the item.

Of 2,296 recipes, 2,058 are verified here. The other 238 are listed by index
in `ForeverPriceNotes_ProfDBReagentHeld`: 207 conflicts, 3 client-only, 27
with no reagent row, and 1 non-craft (Comprehension "Study"). When you open
that profession window in game, the live recipe data replaces the static list
for the recipes it knows. Counts are per craft.

Loads out of combat only, with the Professions tab.
