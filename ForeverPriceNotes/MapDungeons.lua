-- ForeverPriceNotes 0.3.35 (GB-40): dungeons in the Notes Map picker.
--
-- What the Forever client has (1.60.1.71139):
--   * UiMap has no dungeon maps (type 4) and no floors (lesson 55), so
--     C_Map cannot place pins inside an instance.
--   * The interior map art is in the installed CASC: 828 tiles for 69
--     floors of 26 classic dungeons and raids, each verified present and
--     valid on Tim's Mac (research 2026-11-28, MapDungeonFloors.lua).
--     They are drawn by FileDataID: 4 x 3 tiles of 256 px for 1002 x 668
--     art, right column cropped to 234 px and bottom row to 156 px.
--   * No quest or note pins and no player arrow inside a dungeon yet: the
--     art has no coordinates the client will give us (no spawn data).
--   * Blackrock Mountain and the Gnomeregan and Uldaman entrance areas
--     are extra pictures outside the portals (kept from 0.3.35 GB-40).
--   * At runtime the picker still asks C_Map for each dungeon's map IDs;
--     if a later Forever patch adds real dungeon maps they show with pins.
-- Every name here is shown to the player; IDs are never shown.
local _, ns = ...

-- Art-only floors: 4 x 3 tiles of 256 px (UiMapArtStyle 1), row-major.
local BRM = {
  { label = "Level 1", fids = { 604079, 604083, 604084, 604085, 604086, 604087, 604088, 604089, 604090, 604080, 604081, 604082 } },
  { label = "Level 2", fids = { 604091, 604095, 604096, 604097, 604098, 604099, 604100, 604101, 604102, 604092, 604093, 604094 } },
  { label = "Level 3", fids = { 604103, 604107, 604108, 604109, 604110, 604111, 604112, 604113, 604114, 604104, 604105, 604106 } },
}
ns.MAP_DUNGEON_ART = {
  brm = { name = "Blackrock Mountain", note = "Outside the portals of Blackrock Depths, Blackrock Spire, Molten Core and Blackwing Lair",
    floors = BRM },
  gnomeregan = { name = "Gnomeregan", note = "Entrance area outside the portal",
    floors = { { label = "Entrance", fids = { 592029, 592033, 592034, 592035, 592036, 592037, 592038, 592039, 592040, 592030, 592031, 592032 } } } },
  uldaman = { name = "Uldaman", note = "Entrance cave outside the portal",
    floors = { { label = "Entrance cave", fids = { 648889, 648893, 648894, 648895, 648896, 648897, 648898, 648899, 648900, 648890, 648891, 648892 } } } },
}
ns.MAP_DUNGEON_ART_COLS, ns.MAP_DUNGEON_ART_ROWS = 4, 3
ns.MAP_DUNGEON_ART_W, ns.MAP_DUNGEON_ART_H = 1024, 768

-- Classic dungeons and raids. probe = uiMapIDs to ask C_Map for at
-- runtime (classic numbering, Questie Forever areaIdToUiMapId plus the
-- usual extra floors); art = key in MAP_DUNGEON_ART; inst = the Forever
-- client instance map ID (0.3.42: key of the drop lists in RewardDB).
ns.MAP_DUNGEONS = {
  { name = "Ragefire Chasm", inst = 389, probe = { 213 } },
  { name = "Wailing Caverns", inst = 43, probe = { 279 } },
  { name = "The Deadmines", inst = 36, probe = { 291, 292 } },
  { name = "Shadowfang Keep", inst = 33, probe = { 310, 311, 312, 313, 314, 315, 316 } },
  { name = "Blackfathom Deeps", inst = 48, probe = { 221, 222, 223 } },
  { name = "The Stockade", inst = 34, probe = { 225 } },
  { name = "Gnomeregan", inst = 90, probe = { 226, 227, 228, 229 }, art = "gnomeregan" },
  { name = "Razorfen Kraul", inst = 47, probe = { 301 } },
  { name = "Scarlet Monastery", inst = 189, probe = { 302, 303, 304, 305 } },
  { name = "Razorfen Downs", inst = 129, probe = { 300 } },
  { name = "Uldaman", inst = 70, probe = { 230, 231 }, art = "uldaman" },
  { name = "Zul'Farrak", inst = 209, probe = { 219 } },
  { name = "Maraudon", inst = 349, probe = { 280, 281 } },
  { name = "The Temple of Atal'Hakkar", inst = 109, probe = { 220 } },
  { name = "Blackrock Mountain", art = "brm" },
  { name = "Blackrock Depths", inst = 230, probe = { 242, 243 } },
  { name = "Blackrock Spire", inst = 229, probe = { 250, 251, 252, 253, 254, 255, 256 } },
  { name = "Dire Maul", inst = 429, probe = { 234, 235, 236, 237, 238, 239, 240 } },
  { name = "Scholomance", inst = 289, probe = { 306, 307, 308, 309 } },
  { name = "Stratholme", inst = 329, probe = { 317, 318 } },
  { name = "Molten Core", inst = 409, probe = { 232 }, raid = true },
  { name = "Onyxia's Lair", inst = 249, probe = { 248 }, raid = true },
  -- 0.3.43 (Claude review 2.4): the first Forever raids with Onyxia (Blizzard overview 20 Oct 2026).
  -- No map ID, map art or drop data in the Forever client yet (build 1.60.1.71139): a "none" row.
  { name = "The Barrow Deeps", inst = "barrow_deeps", probe = {}, raid = true },
  { name = "Hyjal Summit", inst = "hyjal_summit", probe = {}, raid = true },
  { name = "Blackwing Lair", inst = 469, probe = { 287, 288, 289, 290 }, raid = true },
  { name = "Zul'Gurub", inst = 309, probe = { 233 }, raid = true },
  { name = "Ruins of Ahn'Qiraj", inst = 509, probe = { 247 }, raid = true },
  { name = "Temple of Ahn'Qiraj", inst = 531, probe = { 319, 320, 321 }, raid = true },
  { name = "Naxxramas", inst = 533, probe = { 162, 163, 164, 165, 166, 167 }, raid = true },
}

-- The floors of one dungeon, in order: real interior maps first (cropped
-- 1002 x 668), then any entrance picture (uncropped 1024 x 768).
-- Each floor: { label, fids, crop, art (entrance only) }.
function ns.MapDungeon_Floors(d)
  local out = {}
  if type(d) ~= "table" then return out end
  local real = ns.MAP_DUNGEON_FLOORS and ns.MAP_DUNGEON_FLOORS[d.name]
  if type(real) == "table" then
    for k = 1, #real do
      local f = real[k]
      out[#out + 1] = { label = f.name or d.name, fids = f.fids, crop = true, ui = f.ui }
    end
  end
  local art = d.art and ns.MAP_DUNGEON_ART and ns.MAP_DUNGEON_ART[d.art]
  if art then
    for k = 1, #art.floors do
      out[#out + 1] = { label = art.floors[k].label, fids = art.floors[k].fids, crop = false, art = art }
    end
  end
  return out
end

-- Picker rows. mapInfo(id) -> { name, mapType } or nil; hasArt(id) ->
-- true when C_Map has art for it. Returns rows:
--   { kind = "head", label, dungeon, note }           dungeon name (live maps)
--   { kind = "map", label, mapID, dungeon }            real C_Map map, pins work
--   { kind = "dungeon", label, dungeon, floors, note } interior art by FileDataID,
--                                                      floor picker on the map
--   { kind = "none", label, dungeon }                  no map in Forever
function ns.MapDungeon_Rows(mapInfo, hasArt)
  local rows = {}
  for i = 1, #ns.MAP_DUNGEONS do
    local d = ns.MAP_DUNGEONS[i]
    local found = {}
    for k = 1, #(d.probe or {}) do
      local id = d.probe[k]
      local info = mapInfo and mapInfo(id)
      if type(info) == "table" and type(info.name) == "string" and info.name ~= ""
          and (not hasArt or hasArt(id)) then
        found[#found + 1] = { id = id, name = info.name }
      end
    end
    local floors = ns.MapDungeon_Floors(d)
    if #found > 0 then
      local art = d.art and ns.MAP_DUNGEON_ART[d.art]
      rows[#rows + 1] = { kind = "head", label = d.name, dungeon = d, raid = d.raid, note = art and art.note }
      for k = 1, #found do
        local label = found[k].name
        if label == d.name then label = (#found > 1) and ("Floor " .. k) or "Map" end
        rows[#rows + 1] = { kind = "map", label = label, mapID = found[k].id, dungeon = d }
      end
    elseif #floors > 0 then
      local art = d.art and ns.MAP_DUNGEON_ART[d.art]
      rows[#rows + 1] = { kind = "dungeon", label = d.name, dungeon = d, raid = d.raid, floors = floors,
        note = art and art.note }
    else
      rows[#rows + 1] = { kind = "none", label = d.name, dungeon = d, raid = d.raid }
    end
  end
  return rows
end

-- Names of dungeons with no map at all (for the report and /pnotes mapprobe).
function ns.MapDungeon_Missing(rows)
  local out = {}
  for i = 1, #rows do if rows[i].kind == "none" then out[#out + 1] = rows[i].label end end
  return out
end

-- Crop math (pure). Tile i (row-major) of a cols x rows grid of tile-px
-- tiles covering artW x artH art: where it sits in art pixels, its size,
-- and the texture coords that crop the last column / row. For 1002 x 668:
-- right column 234 of 256 px (234/256), bottom row 156 of 256 px.
function ns.MapDungeon_TileRects(artW, artH, tile, cols, rows)
  artW, artH = tonumber(artW) or 1002, tonumber(artH) or 668
  tile = tonumber(tile) or 256
  cols, rows = tonumber(cols) or 4, tonumber(rows) or 3
  local out = {}
  for r = 0, rows - 1 do
    for c = 0, cols - 1 do
      local x, y = c * tile, r * tile
      local w = math.max(0, math.min(tile, artW - x))
      local h = math.max(0, math.min(tile, artH - y))
      out[#out + 1] = { col = c, row = r, x = x, y = y, w = w, h = h, u1 = w / tile, v1 = h / tile }
    end
  end
  return out
end
