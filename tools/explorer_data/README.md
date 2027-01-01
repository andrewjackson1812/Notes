# Notes Explorer coordinate fix data (GB-270)

Built on the box on Dec 31, 2026, against Notes `main` `c74626c11981fc94e1c2352a5397df9d3b7cc151` (ForeverPriceNotes 0.20.9).
Nothing was pushed, and Tim's Mac was not touched.

## Files
- `ExplorerData.lua`: the new data file. SHA-256 `d1f2d2c5e991d7472faf38424a2004612b392578e36d79f33b69c2f409626b15`. The previous output, with fields 1-8 only, had SHA-256 `89266ddd6231ed7a971024b80ef46271cf6296278faf565221b73820d66a4410`. The original file's SHA-256 is `0920d62eb607840e132ffdabcb0f610241944b618e59ca196808971bd5d7a301`.
- `gen_explorer_data.py`: the generator. Running it twice gives byte-identical output.
- `explorer_centers.csv`: the computed center of each of the 549 areas, in pixels and normalized, with the source overlay and flags, plus the legacy and current rectangles (fields 5-8 and 9-12).
- `explorer_errors_before_after.csv`: the error in yards for the old and new coordinates, against an independent recomputation, plus the legacy and current rectangles.
- No BLP or texture files are saved here.

## Root cause
`ExplorerData.lua` field 1 holds the WorldMapOverlay.ID that the Explore achievement criteria use (assetID).
In Forever 1.60.1.71619 those IDs point to the legacy Classic overlay rows. For 35 of the 43 zones, those rows belong to the old Classic map art, not the `_c60` art that Forever draws (UiMapXMapArt).
The old x,y was the center of the legacy overlay's texture rectangle, divided by 1002x668. That rectangle center is often not the center of the visible shape.

## Method
1. Read the legacy overlay row for field 1 and take its AreaIDs.
2. Find the zone's current art: UiMapXMapArt.UiMapArtID for the zone uiMapID. Pick the WorldMapOverlay row on that art that shares an AreaID.
3. Build the overlay image from WorldMapOverlayTile (256 px tiles), crop it to TextureWidth x TextureHeight, and place it at (OffsetX, OffsetY).
4. The center is the alpha-weighted centroid of pixels with alpha > 16.
5. If the pixel under that centroid has alpha <= 16 (the centroid falls outside the visible shape), use the visible pixel nearest the centroid instead.
6. x = px / 1002, y = py / 668, rounded to 4 decimals with trailing zeros stripped, the same format as the original.
7. If no current-art overlay shares an AreaID, or the matching one has no texture tiles, use the legacy overlay's own texture with the same method.

Fields 1 (legacy overlay ID), 2 (name), 5, 6, 7, 8 (ox, oy, tw, th) and every non-area line except the header comments are unchanged.
Fields 5-8 are the legacy overlay rectangle. They are only used by the texture fallback in ExplorerLogic.lua (`Explorer_RectKey(area[5..8])`), which compares them with `C_MapExplorationInfo.GetExploredMapTextures`. They were left as they were so the diff only touches coordinates.

## Areas that used the legacy overlay (no usable current-art match by AreaID)
| Zone | Area | Legacy overlay | Reason | Legacy pixel center | Current-art overlay at the same offset |
|---|---|---|---|---|---|
| Tirisfal Glades | Undercity | 228 | no current-art overlay shares AreaID 1497 | 0.6219, 0.7272 | 5007 (Ruins of Lordaeron, tirisfal_c60), center 623.201, 485.774 px vs legacy 623.178, 485.759 px |
| Azshara | Timbermaw Hold | 850 | no current-art overlay shares AreaID 1216 | 0.3773, 0.3635 | 5354 (Timbermaw Hold, azshara_c60), center 378.059, 242.798 px vs legacy 378.028, 242.812 px |
| Stranglethorn Vale | Zul'Gurub | 527 | current-art overlay 5252 has no texture tiles | 0.6081, 0.1706 | 5252 has the same offset and hit rect, but no texture |

For Undercity and Timbermaw Hold, the current-art overlay sits at the same offset, and its visible-pixel center is within 0.04 px of the legacy one. So the legacy pixel center is the Forever position.

## Nearest-visible-pixel fallback
| Zone | Area | Current overlay | Centroid px | Used px | Shape |
|---|---|---|---|---|---|
| Western Plaguelands | Darrowmere Lake | 5282 | 703.792, 482.231 | 726, 470 | ring (lake with an island hole); the centroid is in the hole |
| Swamp of Sorrows | Misty Reed Strand | 5256 | 886.657, 310.969 | 894, 311 | concave strip; the centroid is just outside the left edge |

## Validation
- 549 areas before and after. Same uiMapIDs, overlay IDs, names, order, and fields 5-8. All 549 x,y pairs changed. The header comment was rewritten.
- `luac5.1 -p ExplorerData.lua`: OK.
- `tests/notes_0205.lua` with the new file: 213 passed, 0 failed. The coordinate range check [0.02, 0.98] passes; new x runs from 0.0905 to 0.9394 and new y from 0.0492 to 0.9515.
- Keyscan (`key_scan.sh --quick`): KEYSCAN: PASS.
- Errors in yards use the Forever UiMapAssignment bounds: x yards = |Region_4 - Region_1|, y yards = |Region_3 - Region_0|. UiMapAssignment is only for that yards check. The generator does not read it.

| | Areas | > 50 yd | > 200 yd | Max |
|---|---|---|---|---|
| Old file | 549 | 148 | 23 | 1178.8 (EPL Pestilent Scar) |
| New file | 549 | 0 | 0 | 0.6 (rounding) |

Correction to the earlier investigation: that report gave 173 areas over 50 yards and 24 over 200, with Pestilent Scar at 800 yards. It had the two map axes swapped when turning pixels into yards. With the axes the right way round, the old file has 148 over 50 and 23 over 200. The cause and the fix are unchanged.

## Reproduce
`--data` must be one of these two ExplorerData.lua files:
- the 8-field file from Notes `main` `c74626c11981fc94e1c2352a5397df9d3b7cc151` (ForeverPriceNotes 0.20.9), SHA-256 `0920d62eb607840e132ffdabcb0f610241944b618e59ca196808971bd5d7a301`
- the shipped 12-field `ForeverPriceNotes/ExplorerData.lua` from 0.20.10, SHA-256 `d7ce16b1eaf863a854ef3f799f5f63e08044587eccfa4a3c498164fb4a12e600`

The generator accepts both forms. It rewrites x,y and writes or replaces fields 9-12. If zero area lines match, it exits before writing `--out` or `--centers`.

```text
python3 tools/explorer_data/gen_explorer_data.py --data ForeverPriceNotes/ExplorerData.lua --src <csv dir> --cache <tmp blp dir> --out ExplorerData.lua --centers explorer_centers.csv
python3 tools/explorer_data/gen_explorer_data.py --self-check
```
The CSV dir needs these wago.tools files for build 1.60.1.71619: WorldMapOverlay, WorldMapOverlayTile, UiMapXMapArt, named `<Table>_1.60.1.71619.csv`.
The textures are downloaded from `https://wago.tools/api/casc/<fileDataID>?version=1.60.1.71619` into the cache.
`--self-check` parses every area line in the shipped 12-field file (549) and confirms the two rectangle overrides equal the shipped fields 9-12.

## Texture fallback and fields 9-12 (added Dec 31, 2026)

### When the fallback runs (Notes main c74626c)
- Explorer.lua 249-251, ReadExplored, always reads both sources: CriteriaMap(z.achID) and TextureMap(mapID). It is called from RefreshProgress (356-357) and Explorer_Start (458-459).
- CriteriaMap (Explorer.lua 172-214) returns nil when GetAchievementNumCriteria/GetAchievementCriteriaInfo are missing, when the achievement has 0 criteria, or when no criteria row has an assetID. Otherwise it returns assetID -> completed.
- TextureMap (Explorer.lua 216-247) calls C_MapExplorationInfo.GetExploredMapTextures(mapID) and stores each returned rect as the key Explorer_RectKey(offsetX, offsetY, textureWidth, textureHeight) = "%d,%d,%d,%d" (ExplorerLogic.lua 23-28).
- Explorer_FilterRemaining (ExplorerLogic.lua 80-108) decides per area:
  - Line 93: if the criteria map is a non-empty table AND it has an entry for this area's field 1, the criteria result is used (line 94).
  - Lines 95-97: otherwise, if the texture map is a table, the area is explored only if rectExplored finds its rect (line 97).
  - Lines 98-99: otherwise, if the criteria map is non-empty, the criteria lookup is used, which gives false for a missing ID.
  - If neither source is usable, the area counts as unexplored.
- So the fallback runs per area, only when the criteria path has no row for that area's legacy overlay ID, or when the criteria path returned nothing at all.
- rectExplored (ExplorerLogic.lua 54-75) compares exactly, with no tolerance. Lines 58-60 check the key built from fields 5-8. Lines 63-72 also scan table values for ox/offsetX/[1], oy/offsetY/[2], tw/textureWidth/[3], th/textureHeight/[4] equal to fields 5-8. TextureMap stores only key -> true, so at runtime only the key check can match.

### What GetExploredMapTextures returns
- Forever UI source Blizzard_SharedMapDataProviders/MapExplorationDataProvider.lua 109-121 calls C_MapExplorationInfo.GetExploredMapTextures(mapID) for the displayed map. It splits each returned rect into tiles of layerInfo.tileWidth/tileHeight from C_Map.GetMapArtLayers(mapID), and places them at SetPoint("TOPLEFT", offsetX + ..., -(offsetY + ...)) on that map's canvas. The textures come from fileDataIDs.
- The overlays drawn on a map are the WorldMapOverlay rows whose UiMapArtID is the art that UiMapXMapArt assigns to that uiMapID. In Forever 1.60.1.71619 that is the _c60 art for the Classic zones.
- So the returned offsetX, offsetY, textureWidth, textureHeight are the current-art rects, not the legacy ones. This comes from the DB2 art assignment plus the provider code. No in-game log of the returned values was available.
- Fields 5-8 are the legacy rect for all 549 areas. So when the fallback runs, it fails for every area whose current rect differs: 482 of 549.
  - 444 of those have the same offset but a different texture size, usually padded to 128/256/512.
  - 38 have a different offset.
  - 65 areas have the same rect and would still match.
  - 2 areas have no current-art overlay matched by AreaID.
- Within each zone, no two current rects are equal, and no legacy rect equals a different area's current rect. So an exact match cannot pick the wrong area.

### Fields 9-12
Each area is now { overlayID, name, x, y, ox, oy, tw, th, cox, coy, ctw, cth }.
- cox, coy, ctw, cth = offsetX, offsetY, textureWidth, textureHeight of the overlay on the zone's current art, matched by AreaID.
- 547 areas use a current-art overlay, including Zul'Gurub. Its current overlay 5252 has no texture tiles, but it does have a rect: 483, 8, 256, 256.
- 2 areas have no current-art overlay that shares an AreaID. The generator override table writes the current-art overlay at the same offset: Undercity uses overlay 5007, fields 9-12 = 463, 361, 320, 256; Timbermaw Hold uses overlay 5354, fields 9-12 = 250, 106, 256, 288.
- Fields 1-8 are byte-identical to the previous output (SHA-256 89266ddd6231ed7a971024b80ef46271cf6296278faf565221b73820d66a4410).

### Spec for ExplorerLogic.lua
In rectExplored(exploredByRect, area), keep the exact comparison and check two keys:
1. If area[9], area[10], area[11] and area[12] are all numbers, build ns.Explorer_RectKey(area[9], area[10], area[11], area[12]). If that key is true in exploredByRect, return true.
2. Otherwise check ns.Explorer_RectKey(area[5], area[6], area[7], area[8]) as today.
3. Apply the same order in the list scan at lines 63-72: compare the record against fields 9-12 first, then against fields 5-8.
4. Do not change Explorer_FilterRemaining. The criteria path stays primary, and the fallback still runs only per area when criteria has no row.
5. If fields 9-12 are missing (old data), behave exactly as today.

### Validation of this update
- luac5.1 -p ExplorerData.lua: OK.
- tests/notes_0205.lua with the new file: 213 passed, 0 failed.
- 549 areas. Fields 1-8 are byte-identical to the previous output, and the non-area, non-comment lines are identical.

## 0.20.10 rectangle overrides

The first generator output SHA-256 was `d1f2d2c5e991d7472faf38424a2004612b392578e36d79f33b69c2f409626b15`. That output left the legacy rectangles in fields 9-12 for Undercity and Timbermaw Hold. The generator now applies those two current-art rectangles from `RECT_OVERRIDES`:

- Undercity (area 228): overlay 5007, `463, 361, 320, 256`
- Timbermaw Hold (area 850): overlay 5354, `250, 106, 256, 288`

A rebuild writes those shipped rows. The shipped `ForeverPriceNotes/ExplorerData.lua` SHA-256 is `d7ce16b1eaf863a854ef3f799f5f63e08044587eccfa4a3c498164fb4a12e600`.
