# Forever Price Notes - Profession Reagents (0.16.0)

Load-on-demand crafting materials for the Professions tab. `ProfDB_reagents.lua`
holds 2,058 verified recipes as `prof[index] = "itemID:count,itemID:count"`,
the same index as `ForeverPriceNotes_ProfDB.recipes`. `ProfDB_reagent_names.lua`
is the item-name fallback when `GetItemInfo` has not cached the item.

The 207 recipes where the client and Wowhead Forever disagree, and the 27
recipes with no reagent row, are not in this file. When you open that
profession window in game, the live recipe data replaces the static list for
the recipes it knows.

Loads out of combat only, with the Professions tab.
