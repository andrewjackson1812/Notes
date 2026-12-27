-- ForeverPriceNotes Map.lua: in-window zone map, pins, a typed-coords pin box,
-- and a guarded overlay on the game's WorldMapFrame (same ScrollContainer.Child
-- canvas ForeverRoute uses). Every map API is existence-checked and pcall'd
-- for Forever 1.60.1. The zone dropdown closes on toggle, Escape, outside
-- clicks, Current zone, and map/window hide.
-- 0.3.15: the notes canvas paints shipped exploration overlays from
-- MapOverlays.lua over the base art tiles so an unexplored zone still
-- shows the full picture. There is no exploration filter. Failed
-- SetTexture tiles are hidden, same as the base layer.
local _, ns = ...

local MAP_TYPE_ZONE = 3
-- Classic / Forever continent roots used by ForeverRoute, plus a few common ids.
local ROOT_CANDIDATES = { 947, 946, 1415, 1414, 1945, 13, 14 }

-- 0.3.55: mouse-wheel zoom (centered on the cursor), drag-to-pan, and a
-- Reset button on this in-addon canvas. Right-click still drops a pin.
-- Zoom is remembered per zone or dungeon floor for the session only.
-- The Blizzard world map and minimap keep the client's zoom; our
-- overlays already follow ScrollContainer:GetCanvasScale (see world ticker).
local M = {
  built = false,
  visible = false,
  mapID = nil,
  tiles = {},
  overlayTiles = {},
  overlayShown = 0,
  pins = {},
  worldPins = {},
  flashT = 0,
  flashX = nil,
  flashY = nil,
  lastWorldKey = nil,
  zoomSession = {},
  zoom = { scale = 1, panX = 0, panY = 0 },
  zoomKey = nil,
}

-- Forward-declared: pin painters above the helper still attach the wheel.
local attachZoomWheel

local function cb()
  return M.cb or {}
end

local function safe(v)
  local s = cb().safe
  if s then return s(v) end
  return v
end

local function say(msg)
  if cb().say then cb().say(msg) else print("|cff66ccffNotes|r: " .. msg) end
end

local function fillColor(tex, r, g, b, a)
  if cb().fillColor then
    cb().fillColor(tex, r, g, b, a)
    return
  end
  if tex and tex.SetColorTexture then pcall(tex.SetColorTexture, tex, r, g, b, a) end
end

local function fontObject(fs, name)
  if cb().fontObject then
    cb().fontObject(fs, name)
    return
  end
  if fs and fs.SetFontObject and name and _G[name] then
    pcall(fs.SetFontObject, fs, _G[name])
  end
end

local function getDB()
  if cb().getDB then return cb().getDB() end
  return ForeverPriceNotesDB
end

local function pcallret(fn, ...)
  if not fn then return nil end
  local ok, a, b, c, d = pcall(fn, ...)
  if not ok then return nil end
  return a, b, c, d
end

local function mapInfo(mapID)
  if not (C_Map and C_Map.GetMapInfo) then return nil end
  local info = pcallret(C_Map.GetMapInfo, mapID)
  if type(info) ~= "table" then return nil end
  return info
end

local function mapName(mapID)
  local info = mapInfo(mapID)
  local name = info and safe(info.name)
  if type(name) == "string" and name ~= "" and not name:match("^Map %d+$") and not name:match("^Zone %d+$") then
    return name
  end
  if ns.Quest_ZoneName then
    local zn = ns.Quest_ZoneName(mapID, "map")
    if type(zn) == "string" and zn ~= "" and zn ~= "Unknown zone" then return zn end
  end
  return "Unknown zone"
end

local function playerMapID()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local id = pcallret(C_Map.GetBestMapForUnit, "player")
  id = tonumber(safe(id))
  if id and id > 0 then return id end
  return nil
end

-- Returns x, y in 0-1, or nil.
function ns.Map_GetPlayerXY(mapID)
  mapID = tonumber(mapID)
  if not mapID or not (C_Map and C_Map.GetPlayerMapPosition) then return nil end
  local pos = pcallret(C_Map.GetPlayerMapPosition, mapID, "player")
  if not pos then return nil end
  local x, y
  if pos.GetXY then
    x, y = pcallret(pos.GetXY, pos)
  end
  if x == nil then
    x, y = safe(pos.x), safe(pos.y)
  end
  x, y = safe(x), safe(y)
  x, y = tonumber(x), tonumber(y)
  if not x or not y then return nil end
  if x == 0 and y == 0 then return nil end
  return ns.normalizeXY(x, y)
end

local function continentRoot(start)
  if not (C_Map and C_Map.GetMapInfo) then return start end
  local top, guard = start, 0
  while top and guard < 10 do
    local info = mapInfo(top)
    if not info or not info.parentMapID or info.parentMapID == 0 then break end
    top = info.parentMapID
    guard = guard + 1
  end
  return top
end

-- Cached list of { id, name } for the zone dropdown.
function ns.Map_ZoneList()
  if M.zoneList then return M.zoneList end
  local list, seen = {}, {}
  local function add(id, typ)
    id = tonumber(id)
    if not id or seen[id] then return end
    local info = mapInfo(id)
    local name = info and safe(info.name)
    if type(name) ~= "string" or name == "" then return end
    typ = typ or (info and info.mapType)
    -- Keep zones, dungeons, micro dungeons, and continents; skip cosmic/world/orphan.
    if typ and typ ~= MAP_TYPE_ZONE and typ ~= 2 and typ ~= 4 and typ ~= 5 then
      return
    end
    seen[id] = true
    list[#list + 1] = { id = id, name = name, typ = typ or 3 }
  end
  local roots = {}
  local current = playerMapID()
  if current then
    add(current, mapInfo(current) and mapInfo(current).mapType)
    roots[#roots + 1] = continentRoot(current)
  end
  for i = 1, #ROOT_CANDIDATES do
    roots[#roots + 1] = ROOT_CANDIDATES[i]
  end
  if C_Map and C_Map.GetMapChildrenInfo then
    for i = 1, #roots do
      local kids = pcallret(C_Map.GetMapChildrenInfo, roots[i], nil, true)
      if type(kids) == "table" then
        for j = 1, #kids do
          local m = kids[j]
          if type(m) == "table" then
            add(m.mapID, m.mapType)
          end
        end
      end
    end
  end
  table.sort(list, function(a, b)
    if a.typ ~= b.typ then
      -- zones first, then dungeons, then continents
      return a.typ > b.typ
    end
    return a.name < b.name
  end)
  M.zoneList = list
  return list
end

local function classicTextureBase(name)
  if type(name) ~= "string" then return nil, nil end
  local compact = name:gsub("[^%w]", "")
  local first = name:match("^(%S+)") or compact
  first = first:gsub("[^%w]", "")
  return compact, first
end

-- Returns textures (array of path or fileID), cols, rows, or nil.
local function artTextures(mapID)
  mapID = tonumber(mapID)
  if not mapID then return nil end
  if C_Map and C_Map.GetMapArtLayerTextures then
    local layerIndex = 1
    local textures = pcallret(C_Map.GetMapArtLayerTextures, mapID, layerIndex)
    if type(textures) == "table" and #textures > 0 then
      local cols, rows = 4, 3
      if C_Map.GetMapArtLayers then
        local layers = pcallret(C_Map.GetMapArtLayers, mapID)
        local layer = type(layers) == "table" and layers[1]
        if type(layer) == "table" then
          local lw = tonumber(layer.layerWidth) or 0
          local lh = tonumber(layer.layerHeight) or 0
          local tw = tonumber(layer.tileWidth) or 0
          local th = tonumber(layer.tileHeight) or 0
          if lw > 0 and tw > 0 then cols = math.ceil(lw / tw) end
          if lh > 0 and th > 0 then rows = math.ceil(lh / th) end
          if lw > 0 and lh > 0 then
            return textures, cols, rows, nil, lw, lh
          end
          if tw > 0 and th > 0 then
            return textures, cols, rows, nil, cols * tw, rows * th
          end
        end
      elseif #textures == 12 then
        cols, rows = 4, 3
      elseif #textures == 16 then
        cols, rows = 4, 4
      elseif #textures == 6 then
        cols, rows = 3, 2
      end
      return textures, cols, rows, nil, cols * 256, rows * 256
    end
  end
  -- Classic 12-tile fallback: Interface\WorldMap\<Name>\<Name>1 .. 12
  local compact = classicTextureBase(mapName(mapID))
  if not compact or compact == "" then return nil end
  -- Prefer the compact form (ElwynnForest). layoutTiles hides tiles that fail SetTexture.
  local base = compact
  local path = "Interface\\WorldMap\\" .. base .. "\\" .. base
  local texs = {}
  for n = 1, 12 do
    texs[n] = path .. n
  end
  -- We cannot confirm the files exist until SetTexture is tried on a real tile.
  return texs, 4, 3, true, 1024, 768
end

local function setTileTexture(tex, asset)
  if not tex or asset == nil then return false end
  if tex.SetTexture then
    local ok, ret = pcall(tex.SetTexture, tex, asset)
    if ok then
      if ret == false then return false end
      return true
    end
  end
  return false
end

local function hideTiles()
  for i = 1, #M.tiles do
    M.tiles[i]:Hide()
  end
end

local function hideOverlays()
  local pool = M.overlayTiles
  if not pool then
    return
  end
  for i = 1, #pool do
    pool[i]:Hide()
  end
  M.overlayShown = 0
end

-- Tile size and last-tile tex coords match MapExplorationPinMixin:RefreshOverlays
-- in the Forever UI, then the result is scaled through Layout_MapFit the same
-- way layoutTiles scales the base art. Always uses the shipped ns.MapOverlays
-- table for this mapID; never an exploration-info API and never a discovered-only filter.
local function overlayTileSize(mapID)
  local tileW, tileH = 256, 256
  if mapID and C_Map and C_Map.GetMapArtLayers then
    local layers = pcallret(C_Map.GetMapArtLayers, mapID)
    local layer = type(layers) == "table" and layers[1]
    if type(layer) == "table" then
      tileW = tonumber(layer.tileWidth) or tileW
      tileH = tonumber(layer.tileHeight) or tileH
    end
  end
  if tileW < 1 then tileW = 256 end
  if tileH < 1 then tileH = 256 end
  return tileW, tileH
end

local function lastTilePixels(size, tile)
  local pix = size % tile
  if pix == 0 then
    pix = tile
  end
  local file = 16
  while file < pix do
    file = file * 2
  end
  return pix, file
end

local function layoutOverlays()
  if not M.overlayTiles then
    M.overlayTiles = {}
  end
  if not M.canvas or not M.mapID then
    hideOverlays()
    return
  end
  -- layoutTiles calls currentFit() first and stores the result in M.fit.
  -- Do not call currentFit here: it is a later local and would be a global lookup.
  local fit = M.fit
  if not fit or (fit.w or 0) < 8 or (fit.h or 0) < 8 then
    hideOverlays()
    return
  end
  local artW = fit.artW or M.artW or ns.LAYOUT_MAP_ART_W or 1024
  local artH = fit.artH or M.artH or ns.LAYOUT_MAP_ART_H or 768
  if artW < 1 then artW = 1024 end
  if artH < 1 then artH = 768 end
  local sx = fit.w / artW
  local sy = fit.h / artH
  local tileW, tileH = overlayTileSize(M.mapID)
  -- Full shipped table, no exploration filter.
  local list = ns.MapOverlays and ns.MapOverlays[M.mapID]
  local used = 0
  if type(list) == "table" then
    for i = 1, #list do
      local ov = list[i]
      if type(ov) == "table" and type(ov.fileDataIDs) == "table" then
        local ow = tonumber(ov.w) or 0
        local oh = tonumber(ov.h) or 0
        local offsetX = tonumber(ov.offsetX) or 0
        local offsetY = tonumber(ov.offsetY) or 0
        local fids = ov.fileDataIDs
        if ow > 0 and oh > 0 and #fids > 0 then
          local numWide = math.ceil(ow / tileW)
          local numTall = math.ceil(oh / tileH)
          for j = 1, numTall do
            local pixH, fileH
            if j < numTall then
              pixH, fileH = tileH, tileH
            else
              pixH, fileH = lastTilePixels(oh, tileH)
            end
            for k = 1, numWide do
              local pixW, fileW
              if k < numWide then
                pixW, fileW = tileW, tileW
              else
                pixW, fileW = lastTilePixels(ow, tileW)
              end
              used = used + 1
              local tex = M.overlayTiles[used]
              if not tex then
                tex = M.canvas:CreateTexture(nil, "ARTWORK")
                M.overlayTiles[used] = tex
              end
              local artX = offsetX + (tileW * (k - 1))
              local artY = offsetY + (tileH * (j - 1))
              tex:ClearAllPoints()
              tex:SetPoint("TOPLEFT", M.canvas, "TOPLEFT", fit.x + artX * sx, -(fit.y + artY * sy))
              local fid = fids[((j - 1) * numWide) + k]
              if setTileTexture(tex, fid) then
                if tex.SetTexCoord and fileW > 0 and fileH > 0 then
                  pcall(tex.SetTexCoord, tex, 0, pixW / fileW, 0, pixH / fileH)
                end
                tex:SetWidth(pixW * sx + 0.5)
                tex:SetHeight(pixH * sy + 0.5)
                tex:Show()
              else
                tex:Hide()
              end
            end
          end
        end
      end
    end
  end
  for i = used + 1, #M.overlayTiles do
    M.overlayTiles[i]:Hide()
  end
  M.overlayShown = used
end

-- Fitted art rect inside the canvas (offsets are in canvas space).
-- 0.3.9 stretched tiles to the canvas or left them at native 256 px
-- (SetTexture after SetWidth can reset size), which cropped the zone and
-- ran off the window edge. Always size tiles after SetTexture, and keep
-- the art aspect via Layout_MapFit.
local function currentFit()
  if not M.canvas then
    return { x = 0, y = 0, w = 0, h = 0, scale = 0 }
  end
  local w = tonumber(safe(M.canvas:GetWidth())) or 0
  local h = tonumber(safe(M.canvas:GetHeight())) or 0
  local artW = M.artW or ns.LAYOUT_MAP_ART_W or 1024
  local artH = M.artH or ns.LAYOUT_MAP_ART_H or 768
  local base
  if ns.Layout_MapFit then
    base = ns.Layout_MapFit(w, h, artW, artH)
  else
    base = { x = 0, y = 0, w = w, h = h, scale = 1, artW = artW, artH = artH }
  end
  M.baseFit = base
  if ns.MapZoom_Key and ns.MapZoom_ClampPan then
    local key = ns.MapZoom_Key(M.mapID, M.artEntry)
    -- 0.5.0: a canvas size change (map / notes divider, window resize) keeps the zoom and
    -- the view center (MapZoom_Rebase); pins are placed from this fit, so they follow.
    local rebase = ns.MapZoom_Rebase or function(st) return st end
    if key ~= M.zoomKey then
      M.zoomKey = key
      local saved = ns.MapZoom_Get and ns.MapZoom_Get(M.zoomSession, key)
      if saved then
        M.zoom = ns.MapZoom_ClampPan(rebase(saved, saved.base, base, w, h), w, h, base)
      else
        M.zoom = (ns.MapZoom_Default and ns.MapZoom_Default(base)) or { scale = 1, panX = base.x, panY = base.y }
      end
    else
      M.zoom = ns.MapZoom_ClampPan(rebase(M.zoom or { scale = 1, panX = base.x, panY = base.y }, M.zoomBase, base, w, h), w, h, base)
    end
    M.zoomBase = { x = base.x, y = base.y, w = base.w, h = base.h }
    if ns.MapZoom_Set then ns.MapZoom_Set(M.zoomSession, key, M.zoom, base) end
    local fit = ns.MapZoom_Fit and ns.MapZoom_Fit(base, M.zoom) or base
    M.fit = fit
    return fit, w, h
  end
  M.fit = base
  return base, w, h
end

local function percentToCanvas(x, y)
  local fit = currentFit()
  local px, py = ns.mapPercentToPixel(x, y, fit.w, fit.h)
  return (fit.x or 0) + (px or 0), (fit.y or 0) + (py or 0)
end

local function layoutTiles()
  if not M.canvas then return end
  local fit, w, h = currentFit()
  w, h = w or 0, h or 0
  if w < 8 or h < 8 or not fit or (fit.w or 0) < 8 then
    hideTiles()
    hideOverlays()
    return
  end
  local textures, cols, rows, unverified = M.art, M.cols, M.rows, M.artUnverified
  if type(textures) ~= "table" or #textures == 0 or not cols then
    hideTiles()
    layoutOverlays()
    if (M.overlayShown or 0) == 0 and M.unavailable then
      M.unavailable:SetText("Map not available")
      M.unavailable:Show()
    elseif M.unavailable then
      M.unavailable:Hide()
    end
    return
  end
  if M.unavailable then M.unavailable:Hide() end
  local tw, th = fit.w / cols, fit.h / rows
  local shown, failed = 0, 0
  -- 0.3.35: dungeon floors are 1002 x 668 art in 256 px tiles. Each tile is
  -- placed at its art-pixel spot and the last column / row is cropped
  -- (234 / 156 px), like the Blizzard map, so nothing is squashed.
  local crop = M.artCrop and ns.MapDungeon_TileRects
    and ns.MapDungeon_TileRects(M.artW, M.artH, M.artCrop.tile, cols, rows) or nil
  local sx = crop and (fit.w / (M.artW or 1002)) or 1
  local sy = crop and (fit.h / (M.artH or 668)) or 1
  for i = 1, #textures do
    local tile = M.tiles[i]
    if not tile then
      tile = M.canvas:CreateTexture(nil, "BACKGROUND")
      M.tiles[i] = tile
    end
    local idx = i - 1
    local col, row = idx % cols, math.floor(idx / cols)
    local cr = crop and crop[i]
    tile:ClearAllPoints()
    if cr then
      tile:SetPoint("TOPLEFT", M.canvas, "TOPLEFT", fit.x + cr.x * sx, -(fit.y + cr.y * sy))
    else
      tile:SetPoint("TOPLEFT", M.canvas, "TOPLEFT", fit.x + col * tw, -(fit.y + row * th))
    end
    -- SetTexture can reset a texture to its native size, so size it after.
    if (not cr or (cr.w > 0 and cr.h > 0)) and setTileTexture(tile, textures[i]) then
      if cr then
        if tile.SetTexCoord then pcall(tile.SetTexCoord, tile, 0, cr.u1, 0, cr.v1) end
        tile:SetWidth(cr.w * sx + 0.5)
        tile:SetHeight(cr.h * sy + 0.5)
      else
        if tile.SetTexCoord then pcall(tile.SetTexCoord, tile, 0, 1, 0, 1) end
        tile:SetWidth(tw + 0.5)
        tile:SetHeight(th + 0.5)
      end
      tile:Show()
      shown = shown + 1
    else
      tile:Hide()
      failed = failed + 1
    end
  end
  for i = #textures + 1, #M.tiles do
    M.tiles[i]:Hide()
  end
  layoutOverlays()
  local ovShown = M.overlayShown or 0
  if shown == 0 and ovShown == 0 then
    if M.unavailable then
      M.unavailable:SetText("Map not available")
      M.unavailable:Show()
    end
  elseif unverified and failed > 0 and shown < 4 and ovShown == 0 then
    if M.unavailable then
      M.unavailable:SetText("Map not available")
      M.unavailable:Show()
    end
    hideTiles()
    hideOverlays()
  end
end

local updateFloorBar -- 0.3.35 floor picker (defined with the dungeon list)

-- 0.3.47 (Tim t6848u, 1 Dec 2026): the Loot panel follows the map. 0.3.42 kept it in step only when a dungeon picture was
-- picked (setCanvasFloor); a zone map (zone list, "Current zone", Back) went through setCanvasMap, which never told the panel,
-- so it kept the old dungeon's list over Ironforge. Every navigation now ends here: map on a dungeon or raid -> the panel
-- shows that instance; map on any other place -> the panel closes (clearer than a list for a place that has no dungeon).
-- 0.3.48 (Tim via Claude): inside a dungeon or raid, the player's own map ("Current zone", first show) counts as that
-- instance (Map_CurrentInstance -> Map_PlayerInstance), so the open panel shows its drops. A closed panel stays closed.
local function syncLoot()
  local L = ns.LootUI
  if not (L and L.IsShown()) then return end
  local inst = ns.Map_CurrentInstance and ns.Map_CurrentInstance()
  if inst then
    if L.State().inst ~= inst then L.Show(M.canvas, inst) end
  else
    L.Hide()
  end
end
M.syncLoot = syncLoot

local function setCanvasMap(mapID, skipSave)
  mapID = tonumber(mapID)
  M.mapID = mapID
  M.artEntry = nil
  M.artCrop = nil
  if not skipSave then
    local db = getDB()
    if db and mapID then db.lastMap = mapID end
  end
  if M.zoneLabel then
    if mapID then
      M.zoneLabel:SetText(mapName(mapID))
    else
      M.zoneLabel:SetText("No zone")
    end
  end
  if mapID and C_Map and C_Map.RequestPreloadMap then
    pcall(C_Map.RequestPreloadMap, mapID)
  end
  if mapID then
    local artW, artH
    M.art, M.cols, M.rows, M.artUnverified, artW, artH = artTextures(mapID)
    M.artW = artW or ((M.cols or 4) * 256)
    M.artH = artH or ((M.rows or 3) * 256)
  else
    M.art, M.cols, M.rows, M.artW, M.artH = nil, nil, nil, nil, nil
  end
  if updateFloorBar then updateFloorBar() end
  layoutTiles()
  ns.Map_RefreshPins()
  syncLoot()
end

local buildZoneMenu

local function mouseOver(frame)
  if not frame then return false end
  if frame.IsMouseOver then
    local ok, v = pcall(frame.IsMouseOver, frame)
    if ok and v then return true end
  end
  if MouseIsOver then
    local ok, v = pcall(MouseIsOver, frame)
    if ok and v then return true end
  end
  return false
end

local function zoneMenuIsShown()
  return M.zoneMenu and M.zoneMenu.IsShown and M.zoneMenu:IsShown() and true or false
end

local function hideZoneMenu()
  if M.zoneMenu then M.zoneMenu:Hide() end
  if M.zoneCatcher then M.zoneCatcher:Hide() end
end

local function hideFloorMenu()
  if M.floorMenu then M.floorMenu:Hide() end
end

local function hidePinMenu()
  if M.pinMenu then M.pinMenu:Hide() end
  if M.veinMenu then M.veinMenu:Hide() end
  if M.stopMenu then M.stopMenu:Hide() end
  hideZoneMenu()
  hideFloorMenu()
end

local function showZoneMenu()
  if not M.zoneMenu then return end
  hideFloorMenu()
  M.zoneList = nil -- refresh once in a while
  M.dungeonRows = nil
  buildZoneMenu()
  if M.zoneMenu.ClearAllPoints then M.zoneMenu:ClearAllPoints() end
  if M.zoneBtn then
    M.zoneMenu:SetPoint("TOPLEFT", M.zoneBtn, "BOTTOMLEFT", 0, -2)
  end
  M.zoneMenu:Show()
  if ns.RaiseMenu then ns.RaiseMenu(M.zoneMenu) end
  -- Catcher is only used when GLOBAL_MOUSE_DOWN is not available.
  if M.zoneCatcher and not M.zoneDismissHasGlobal then
    M.zoneCatcher:Show()
  end
end

function ns.Map_HideMenus()
  hidePinMenu()
end

-- Returns true if Escape was used to close the zone list (do not close the window).
function ns.Map_HandleEscape()
  if M.veinMenu and M.veinMenu:IsShown() then
    M.veinMenu:Hide()
    return true
  end
  if M.stopMenu and M.stopMenu:IsShown() then
    M.stopMenu:Hide()
    return true
  end
  if M.floorMenu and M.floorMenu:IsShown() then
    hideFloorMenu()
    return true
  end
  local shown = zoneMenuIsShown()
  local newShown, consume = ns.zoneMenuHandle(shown, "escape")
  if shown and not newShown then
    hideZoneMenu()
  end
  return consume
end

local function hideCoordError()
  if M.coordError then M.coordError:Hide() end
  if M.coordErrorFrame then M.coordErrorFrame:Hide() end
end

local function showCoordError(msg)
  if M.coordError then
    M.coordError:SetText(msg or "")
    M.coordError:Show()
  end
  if M.coordErrorFrame then M.coordErrorFrame:Show() end
end

local function coordBoxText()
  if not M.coordBox or not M.coordBox.GetText then return "" end
  local t = safe(M.coordBox:GetText())
  if type(t) ~= "string" then return "" end
  return t
end

local function updateCoordHint()
  if not M.coordHint then return end
  local t = ns.trim(coordBoxText())
  if t ~= "" then
    M.coordHint:Hide()
  else
    M.coordHint:Show()
  end
end

local function tabName(tabId)
  local db = getDB()
  local tab = db and ns.getTab(db, tabId)
  return (tab and tab.name) or "Unknown tab"
end

function ns.Map_RefreshPins()
  if not M.canvas then return end
  local db = getDB()
  local pins = (db and M.mapID) and ns.pinsForMap(db, M.mapID) or {}
  local fit = currentFit()
  local w, h = fit.w, fit.h
  for i = 1, math.max(#pins, #M.pins) do
    local btn = M.pins[i]
    if not btn then
      btn = CreateFrame("Button", nil, M.canvas)
      btn:SetWidth(14)
      btn:SetHeight(14)
      btn:SetFrameLevel((M.canvas.GetFrameLevel and M.canvas:GetFrameLevel() or 1) + 5)
      btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
      local tex = btn:CreateTexture(nil, "OVERLAY")
      tex:SetAllPoints(btn)
      fillColor(tex, 0.1, 0.8, 1, 0.95)
      btn.fpnTex = tex
      local hl = btn:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(btn)
      fillColor(hl, 1, 1, 1, 0.35)
      btn:SetScript("OnEnter", function(self)
        if not self.fpnPin or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetText then GameTooltip:SetText(self.fpnPin.label or "Pin") end
        if GameTooltip.AddLine then
          GameTooltip:AddLine(tabName(self.fpnPin.tabId), 1, 1, 1)
          GameTooltip:AddLine(ns.formatCoords(self.fpnPin.x, self.fpnPin.y) or "", 0.7, 0.7, 0.7)
          GameTooltip:AddLine("Left-click: open tab", 0.8, 0.8, 0.8)
          GameTooltip:AddLine("Right-click: rename or delete", 0.8, 0.8, 0.8)
        end
        GameTooltip:Show()
      end)
      btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
      end)
      btn:SetScript("OnClick", function(self, button)
        button = safe(button)
        if button == "RightButton" then
          ns.Map_ShowPinMenu(self)
          return
        end
        hidePinMenu()
        if cb().onPinClick then cb().onPinClick(self.fpnPin) end
      end)
      attachZoomWheel(btn)
      M.pins[i] = btn
    end
    local pin = pins[i]
    if pin and w > 0 and h > 0 then
      local px, py = percentToCanvas(pin.x, pin.y)
      btn.fpnPin = pin
      btn:ClearAllPoints()
      btn:SetPoint("CENTER", M.canvas, "TOPLEFT", px, -py)
      -- Current tab's pins are brighter.
      local db2 = getDB()
      if db2 and pin.tabId == db2.lastTab then
        fillColor(btn.fpnTex, 0.1, 0.85, 1, 1)
      else
        fillColor(btn.fpnTex, 0.2, 0.5, 0.7, 0.85)
      end
      btn:Show()
    else
      btn.fpnPin = nil
      btn:Hide()
    end
  end
  if ns.Map_PaintQuestPins then ns.Map_PaintQuestPins() end
  if ns.Map_PaintMining then ns.Map_PaintMining() end
  if ns.Map_PaintBossPins then ns.Map_PaintBossPins() end
  if ns.Map_PaintProfPins then ns.Map_PaintProfPins() end
end

function ns.Map_ShowPinMenu(pinBtn)
  if not pinBtn or not pinBtn.fpnPin or not M.pinMenu then return end
  hidePinMenu()
  M.pinMenu.fpnPin = pinBtn.fpnPin
  if M.pinMenu.ClearAllPoints then M.pinMenu:ClearAllPoints() end
  M.pinMenu:SetPoint("TOPLEFT", pinBtn, "BOTTOMLEFT", 0, -2)
  M.pinMenu:Show()
  if ns.RaiseMenu then ns.RaiseMenu(M.pinMenu) end
end

local function cursorToXY()
  if not M.canvas or not GetCursorPosition then return nil end
  local x, y = GetCursorPosition()
  x, y = safe(x), safe(y)
  x, y = tonumber(x), tonumber(y)
  if not x then return nil end
  local scale = 1
  if M.canvas.GetEffectiveScale then
    local sc = safe(M.canvas:GetEffectiveScale())
    if type(sc) == "number" and sc > 0 then scale = sc end
  end
  x, y = x / scale, y / scale
  local left = safe(M.canvas:GetLeft())
  local top = safe(M.canvas:GetTop())
  left, top = tonumber(left), tonumber(top)
  if not left or not top then return nil end
  local fit = currentFit()
  if not fit or (fit.w or 0) <= 0 then return nil end
  local cx, cy = (x - left) - (fit.x or 0), (top - y) - (fit.y or 0)
  if cx < 0 or cy < 0 or cx > fit.w or cy > fit.h then
    return nil
  end
  return ns.pixelToMapPercent(cx, cy, fit.w, fit.h)
end

local function addPinAtCursor()
  hidePinMenu()
  if M.artEntry then
    say("This dungeon picture has no map coordinates, so pins cannot go on it.")
    return
  end
  if not M.mapID then
    say("Pick a zone first.")
    return
  end
  local x, y = cursorToXY()
  if not x then
    say("Could not read that map position.")
    return
  end
  local db = getDB()
  if not db or not db.lastTab then return end
  local default = "Pin"
  if cb().promptForName then
    cb().promptForName("Enter a short label for this pin:", default, function(text)
      local pin, err = ns.addPin(db, db.lastTab, M.mapID, x, y, text)
      if not pin then
        say(err or "Could not add that pin.")
        return
      end
      ns.Map_RefreshPins()
      ns.Map_RefreshWorldPins()
    end)
  end
end

local function placePlayerDot()
  if not M.playerDot or not M.canvas then return end
  if not M.mapID then
    M.playerDot:Hide()
    M.dotState = nil
    return
  end
  local x, y = ns.Map_GetPlayerXY(M.mapID)
  if not x then
    M.playerDot:Hide()
    M.dotState = nil
    return
  end
  local px, py = percentToCanvas(x, y)
  if not px then
    M.playerDot:Hide()
    M.dotState = nil
    return
  end
  local facing
  if M.playerDot.fpnArrow and GetPlayerFacing then
    facing = tonumber(safe(GetPlayerFacing()))
  end
  local move, state = true, { x = px, y = py, facing = facing }
  if ns.MapDot_Move then
    move, state = ns.MapDot_Move(M.dotState, px, py, facing)
  end
  if not move then return end
  M.dotState = state
  M.playerDot:ClearAllPoints()
  M.playerDot:SetPoint("CENTER", M.canvas, "TOPLEFT", px, -py)
  M.playerDot:Show()
  if facing and M.playerDot.fpnArrow and M.playerDot.fpnArrow.SetRotation then
    pcall(M.playerDot.fpnArrow.SetRotation, M.playerDot.fpnArrow, facing)
  end
end

local function updateFlash(elapsed)
  if not M.flash or not M.canvas then return end
  if not M.flashX or not M.mapID then
    M.flash:Hide()
    return
  end
  M.flashT = (M.flashT or 0) + (elapsed or 0)
  if M.flashT > 3 then
    M.flashX, M.flashY, M.flashT = nil, nil, 0
    M.flash:Hide()
    return
  end
  local px, py = percentToCanvas(M.flashX, M.flashY)
  if not px then
    M.flash:Hide()
    return
  end
  local pulse = 16 + math.floor(6 * math.abs(math.sin(M.flashT * 8)))
  M.flash:SetWidth(pulse)
  M.flash:SetHeight(pulse)
  M.flash:ClearAllPoints()
  M.flash:SetPoint("CENTER", M.canvas, "TOPLEFT", px, -py)
  M.flash:Show()
end

local function secretVal(v)
  if issecretvalue then
    local ok, s = pcall(issecretvalue, v)
    if ok and s then return true end
  end
  return false
end

-- Cursor in canvas space, origin at the top-left (same as tiles / pins).
local function canvasCursor()
  if not M.canvas or not GetCursorPosition then return nil end
  local x, y = GetCursorPosition()
  if secretVal(x) or secretVal(y) then return nil end
  x, y = tonumber(safe(x)), tonumber(safe(y))
  if not x or not y then return nil end
  local scale = 1
  if M.canvas.GetEffectiveScale then
    local sc = safe(M.canvas:GetEffectiveScale())
    if secretVal(sc) then return nil end
    if type(sc) == "number" and sc > 0 then scale = sc end
  end
  x, y = x / scale, y / scale
  local left, top = safe(M.canvas:GetLeft()), safe(M.canvas:GetTop())
  if secretVal(left) or secretVal(top) then return nil end
  left, top = tonumber(left), tonumber(top)
  if not left or not top then return nil end
  return (x - left), (top - y)
end

local function paintReset()
  if not M.resetBtn or not M.resetBtn.fpnLabel then return end
  if M.resetBtn.fpnBg then
    if ns.MapZoom_IsZoomed and ns.MapZoom_IsZoomed(M.zoom) then
      fillColor(M.resetBtn.fpnBg, 0.28, 0.22, 0.12, 1)
    else
      fillColor(M.resetBtn.fpnBg, 0.18, 0.22, 0.3, 1)
    end
  end
end

local function applyZoomView()
  layoutTiles()
  ns.Map_RefreshPins()
  placePlayerDot()
  updateFlash(0)
  paintReset()
end

local function onMapWheel(_, delta)
  if not M.canvas or not ns.MapZoom_Wheel then return end
  local w = tonumber(safe(M.canvas:GetWidth())) or 0
  local h = tonumber(safe(M.canvas:GetHeight())) or 0
  if not M.baseFit then currentFit() end
  local base = M.baseFit
  if not base or (base.w or 0) < 8 then return end
  local cx, cy = canvasCursor()
  if not cx then
    cx = (base.x or 0) + (base.w or 0) / 2
    cy = (base.y or 0) + (base.h or 0) / 2
  end
  M.zoom = ns.MapZoom_Wheel(M.zoom, delta, cx, cy, w, h, base)
  if ns.MapZoom_Set and M.zoomKey then ns.MapZoom_Set(M.zoomSession, M.zoomKey, M.zoom, M.baseFit) end
  applyZoomView()
end

local function onMapReset()
  if not ns.MapZoom_Reset then return end
  if not M.baseFit then currentFit() end
  M.zoom = ns.MapZoom_Reset(M.baseFit)
  if ns.MapZoom_Set and M.zoomKey then ns.MapZoom_Set(M.zoomSession, M.zoomKey, M.zoom, M.baseFit) end
  applyZoomView()
end

attachZoomWheel = function(frame)
  if not frame or not frame.EnableMouseWheel then return end
  frame:EnableMouseWheel(true)
  frame:SetScript("OnMouseWheel", onMapWheel)
end

-- 0.3.56: end the drag when the left button is up (covers a release
-- outside the canvas, where OnMouseUp never fires). Do not end it on
-- the canvas OnLeave: moving onto a mouse-enabled child pin fires that.
local function leftButtonHeld()
  if not IsMouseButtonDown then return true end
  local ok, down = pcall(IsMouseButtonDown, "LeftButton")
  if not ok or secretVal(down) then return true end
  return down == true
end

local function panTick()
  if not M.panning then return end
  if not leftButtonHeld() then
    M.panning = nil
    return
  end
  if not M.canvas or not ns.MapZoom_PanBy then return end
  local cx, cy = canvasCursor()
  if not cx or not M.panLastX then return end
  local dx, dy = cx - M.panLastX, cy - M.panLastY
  if dx == 0 and dy == 0 then return end
  M.panLastX, M.panLastY = cx, cy
  local w = tonumber(safe(M.canvas:GetWidth())) or 0
  local h = tonumber(safe(M.canvas:GetHeight())) or 0
  local base = M.baseFit
  if not base then return end
  M.zoom = ns.MapZoom_PanBy(M.zoom, dx, dy, w, h, base)
  if ns.MapZoom_Set and M.zoomKey then ns.MapZoom_Set(M.zoomSession, M.zoomKey, M.zoom, M.baseFit) end
  applyZoomView()
end

-- 0.3.35: the Quests and Mining tabs both keep the map on the right and
-- hide the note column.
local function sideView()
  -- 0.3.47: the single list lives in Logic.lua (ns.Views_NotesCovered); the Profs, Settings and Gold
  -- views were missing here and left the note on screen under them (Tim t6841u).
  return ns.Views_NotesCovered() and true or false
end

function ns.Map_IsVisible()
  return M.visible == true and M.panel and M.panel:IsShown()
end

function ns.Map_DisplayedMapID()
  return M.mapID
end

local function paintExplorerButton()
  local btn = M.explorerBtn
  if not btn then return end
  local on = ns.Explorer_Active and ns.Explorer_Active()
  local mapW = 0
  if M.panel and M.panel.GetWidth then
    mapW = tonumber(M.panel:GetWidth()) or 0
  end
  local bar = ns.Layout_MapBarPlan and ns.Layout_MapBarPlan(mapW, on) or nil
  if btn.fpnLabel and btn.fpnLabel.SetText then
    btn.fpnLabel:SetText((bar and bar.explorerLabel) or (on and "Explorer: On" or "Explorer"))
  end
  local bg = btn.fpnBg
  if bg then
    if on then
      if bg.SetColorTexture then bg:SetColorTexture(0.12, 0.42, 0.2, 1)
      elseif bg.SetTexture then bg:SetTexture(0.12, 0.42, 0.2, 1) end
    else
      if bg.SetColorTexture then bg:SetColorTexture(0.18, 0.22, 0.3, 1)
      elseif bg.SetTexture then bg:SetTexture(0.18, 0.22, 0.3, 1) end
    end
  end
end

function ns.Map_PaintExplorer()
  -- Toggle changes the label length, so re-run the coord-bar layout
  -- immediately (72/88 wide, 64/44 medium, 38/30 narrow).
  if ns.Map_LayoutCoordBar then
    ns.Map_LayoutCoordBar()
    return
  end
  paintExplorerButton()
end

function ns.Map_LayoutCoordBar()
  if not M.coordBar or not M.panel then return end
  local mapW = 0
  if M.panel.GetWidth then
    mapW = tonumber(M.panel:GetWidth()) or 0
  end
  local on = ns.Explorer_Active and ns.Explorer_Active()
  local bar = ns.Layout_MapBarPlan and ns.Layout_MapBarPlan(mapW, on)
  if not bar then return end
  if M.addPinBtn then
    M.addPinBtn:SetWidth(bar.addPinW)
    if M.addPinBtn.fpnLabel then M.addPinBtn.fpnLabel:SetText(bar.pinLabel) end
  end
  if M.resetBtn then
    M.resetBtn:SetWidth(bar.resetW)
    if M.resetBtn.fpnLabel then M.resetBtn.fpnLabel:SetText(bar.resetLabel) end
  end
  if M.explorerBtn then
    M.explorerBtn:SetWidth(bar.explorerW)
  end
  paintExplorerButton()
end

function ns.Map_ReservedWidth()
  if not M.visible then
    if sideView() then
      return 0
    end
    return (M.S and M.S.COST_W) or 150
  end
  local win = M.S and M.S.win
  local winW = 560
  if win and win.GetWidth then
    local v = tonumber(win:GetWidth())
    if v then winW = v end
  end
  local quests = sideView()
  if ns.Layout_MapWidth then
    return ns.Layout_MapWidth(winW, true, quests)
  end
  local mapW = math.floor(winW * (quests and 0.40 or 0.48))
  if mapW < (quests and 180 or 220) then mapW = quests and 180 or 220 end
  if mapW > (quests and 380 or 420) then mapW = quests and 380 or 420 end
  return mapW
end

function ns.Map_Layout()
  if not M.panel or not M.S or not M.S.win then return end
  local S, win = M.S, M.S.win
  local tabH = (S.tabRows or 1) * 22
  local top = 28 + tabH + 4 + (tonumber(S.killBarH) or 0)
  local notesTop = top
  if not sideView() then
    notesTop = top + (ns.MatTrack_RowH and ns.MatTrack_RowH() or 22)
  end
  if not M.visible then
    M.panel:Hide()
    if ns.MapSplit_Place then ns.MapSplit_Place(nil) end
    if sideView() then
      if S.costScroll then S.costScroll:Hide() end
      if S.scroll then S.scroll:Hide() end
      return
    end
    -- 0.8.0: Prices: Off (per tab) hides the cost column and the note takes its width.
    local pricesOn = not ns.Prices_On or ns.Prices_On()
    if S.costScroll then if pricesOn then S.costScroll:Show() else S.costScroll:Hide() end end
    if S.scroll then
      S.scroll:Show()
      S.scroll:ClearAllPoints()
      S.scroll:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -notesTop)
      S.scroll:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -((pricesOn and (S.COST_W or 150) or 0) + 16), 42)
    end
    if S.costScroll and S.scroll then
      S.costScroll:ClearAllPoints()
      S.costScroll:SetPoint("TOPLEFT", S.scroll, "TOPRIGHT", 8, 0)
      S.costScroll:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -10, 42)
    end
    if ns.ApplyNotesScrollBar then ns.ApplyNotesScrollBar() end
    return
  end
  local mapW = ns.Map_ReservedWidth() or 0
  if mapW < 140 then mapW = 140 end
  if S.costScroll then S.costScroll:Hide() end
  if sideView() then
    if S.scroll then S.scroll:Hide() end
    M.panel:ClearAllPoints()
    M.panel:SetPoint("TOPLEFT", win, "TOPRIGHT", -(mapW + 10), -top)
    M.panel:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -10, 42)
  else
    -- 0.3.13: never anchor the map to the notes scroll's TOPRIGHT. When
    -- the calculator docks, Calc_Layout shrinks the note; a scroll-relative
    -- map would stretch left and cover the calc panel completely.
    local calcReserve = 0
    if ns.Calc_IsOpen and ns.Calc_IsOpen() and ns.Layout_CalcDockReserve then
      local winW = 0
      if win.GetWidth then winW = tonumber(win:GetWidth()) or 0 end
      local notesW = winW - 10 - mapW - 16 - 10
      calcReserve = ns.Layout_CalcDockReserve(winW, true, notesW) or 0
    end
    if S.scroll then
      S.scroll:Show()
      S.scroll:ClearAllPoints()
      S.scroll:SetPoint("TOPLEFT", win, "TOPLEFT", 10, -notesTop)
      S.scroll:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -(mapW + 16 + calcReserve), 42)
    end
    M.panel:ClearAllPoints()
    M.panel:SetPoint("TOPLEFT", win, "TOPRIGHT", -(mapW + 10), -top)
    M.panel:SetPoint("BOTTOMRIGHT", win, "BOTTOMRIGHT", -10, 42)
  end
  M.panel:Show()
  -- 0.5.0: the map / notes divider in the gap left of the map (MapSplit.lua).
  if ns.MapSplit_Place then ns.MapSplit_Place(win, mapW, top) end
  if ns.ApplyNotesScrollBar then ns.ApplyNotesScrollBar() end
  layoutTiles()
  ns.Map_RefreshPins()
  placePlayerDot()
  updateFlash(0)
  if ns.Map_LayoutCoordBar then ns.Map_LayoutCoordBar() end
end

-- 0.3.49 (Tim t6899u): a clear On/Off label, never "Notes" / "Map".
function ns.Map_ToggleText(vis)
  return vis and "Map: On" or "Map: Off"
end

local function paintMapToggle()
  if M.toggleLabel and M.toggleLabel.SetText then
    M.toggleLabel:SetText(ns.Map_ToggleText(M.visible))
  end
  local bg = M.toggleBtn and M.toggleBtn.fpnBg
  if bg then
    -- Same green as "AH prices: On" / Track mats On (MatTrack.lua).
    if M.visible then
      if bg.SetColorTexture then bg:SetColorTexture(0.12, 0.42, 0.2, 1)
      elseif bg.SetTexture then bg:SetTexture(0.12, 0.42, 0.2, 1) end
    else
      if bg.SetColorTexture then bg:SetColorTexture(0.18, 0.22, 0.3, 1)
      elseif bg.SetTexture then bg:SetTexture(0.18, 0.22, 0.3, 1) end
    end
  end
end

function ns.Map_SetVisible(vis)
  M.visible = vis and true or false
  local db = getDB()
  if db then db.showMap = M.visible end
  if not M.visible then
    hidePinMenu()
  end
  paintMapToggle()
  if M.visible and not M.mapID and not M.artEntry then
    setCanvasMap(db and db.lastMap or playerMapID())
  end
  -- 0.8.0: the side views (Tier, Gear Plan, Profs, Quests, Mining, AH, Settings)
  -- and the notes column must re-layout when the map is toggled, so a hidden map
  -- gives them the full window and showing it again restores the saved divider.
  -- Map_Layout alone left those views at the map-on width (empty gray). The
  -- divider already calls M.cb.layout (layoutTabs in Core.lua).
  if M.cb and M.cb.layout then
    M.cb.layout()
  else
    ns.Map_Layout()
  end
end

function ns.Map_Toggle()
  ns.Map_SetVisible(not M.visible)
end

function ns.Map_ShowAt(mapID, x, y, flash)
  -- Only the in-window map is updated here. Do not call C_Map.SetUserWaypoint
  -- or C_SuperTrack.SetSuperTrackedUserWaypoint: those are Blizzard-only
  -- actions and a button click from this addon is a tainted path (pcall does
  -- not stop the "blocked from an action only available to the Blizzard UI" popup).
  ns.Map_SetVisible(true)
  setCanvasMap(mapID)
  x, y = ns.normalizeXY(x, y)
  if flash and x then
    M.flashX, M.flashY, M.flashT = x, y, 0
    updateFlash(0)
  end
end

function ns.Map_AddMyLocation()
  local mapID = playerMapID()
  if not mapID then
    say("Could not read your current zone.")
    return nil
  end
  local x, y = ns.Map_GetPlayerXY(mapID)
  if not x then
    say("Could not read your position on this map.")
    return nil
  end
  local link = ns.formatLocationLink(mapID, x, y, mapName(mapID))
  if not link then return nil end
  if cb().insertLink then
    if not cb().insertLink(link) then
      say("Click in the notes box first, then add your location.")
      return nil
    end
  end
  ns.Map_ShowAt(mapID, x, y, true)
  return link
end

function ns.Map_GoCurrentZone()
  local id = playerMapID()
  if not id then
    say("Could not read your current zone.")
    return
  end
  setCanvasMap(id)
end

-- Drop a pin from typed coordinates and open that zone. Same pin type as
-- Ctrl/right-click pins (current tab, clickable, world-map overlay too).
-- Does not insert a location link; Add my location still does that.
-- 0.12.0: also points the waypoint arrow at the spot.
function ns.Map_AddWaypoint(text)
  local db = getDB()
  if not db or not db.lastTab then
    local err = "That pin needs a tab, a zone, and a location."
    showCoordError(err)
    return nil, err
  end
  M.zoneList = nil
  local maps = ns.Map_ZoneList() or {}
  local current = M.mapID or db.lastMap
  local pin, err = ns.placeWaypointPin(db, db.lastTab, text, current, maps)
  if not pin then
    showCoordError(err or ns.WAYPOINT_COORDS_ERROR)
    return nil, err
  end
  hideCoordError()
  if M.coordBox and M.coordBox.SetText then
    pcall(M.coordBox.SetText, M.coordBox, "")
  end
  if M.coordBox and M.coordBox.ClearFocus then
    pcall(M.coordBox.ClearFocus, M.coordBox)
  end
  updateCoordHint()
  ns.Map_ShowAt(pin.mapID, pin.x, pin.y, true)
  ns.Map_RefreshPins()
  ns.Map_RefreshWorldPins()
  -- 0.12.0: also point the on-screen waypoint arrow there (TravelArrow.lua).
  if ns.TravelArrow_Set then
    pcall(ns.TravelArrow_Set, pin.mapID, pin.x, pin.y)
  end
  return pin
end

-- ---- world map overlay (guarded; same canvas ForeverRoute uses) ----

local function worldCanvas()
  if not WorldMapFrame or not WorldMapFrame.ScrollContainer then return nil end
  return WorldMapFrame.ScrollContainer.Child
end

function ns.Map_RefreshWorldPins()
  local db = getDB()
  local canvas = worldCanvas()
  if not db or db.worldMapPins == false or not canvas
      or not WorldMapFrame or not WorldMapFrame.IsShown or not WorldMapFrame:IsShown() then
    for i = 1, #M.worldPins do
      M.worldPins[i]:Hide()
    end
    return
  end
  local mapID = WorldMapFrame.GetMapID and WorldMapFrame:GetMapID()
  mapID = tonumber(safe(mapID))
  local pins = mapID and ns.pinsForMap(db, mapID) or {}
  local w = tonumber(safe(canvas:GetWidth())) or 0
  local h = tonumber(safe(canvas:GetHeight())) or 0
  local cs = 1
  if WorldMapFrame.ScrollContainer.GetCanvasScale then
    local ok, scale = pcall(WorldMapFrame.ScrollContainer.GetCanvasScale, WorldMapFrame.ScrollContainer)
    scale = safe(scale)
    if ok and type(scale) == "number" and scale > 0 then cs = scale end
  end
  local inv = 1 / cs
  for i = 1, math.max(#pins, #M.worldPins) do
    local btn = M.worldPins[i]
    if not btn then
      btn = CreateFrame("Button", nil, canvas)
      btn:SetWidth(12)
      btn:SetHeight(12)
      local tex = btn:CreateTexture(nil, "OVERLAY")
      tex:SetAllPoints(btn)
      fillColor(tex, 0.1, 0.8, 1, 0.95)
      btn.fpnTex = tex
      btn:EnableMouse(true)
      btn:SetScript("OnEnter", function(self)
        if not self.fpnPin or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetText then GameTooltip:SetText(self.fpnPin.label or "Pin") end
        if GameTooltip.AddLine then
          GameTooltip:AddLine(tabName(self.fpnPin.tabId), 1, 1, 1)
          GameTooltip:AddLine("Notes", 0.4, 0.8, 1)
        end
        GameTooltip:Show()
      end)
      btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
      end)
      btn:SetScript("OnClick", function(self)
        if cb().onPinClick then cb().onPinClick(self.fpnPin) end
      end)
      M.worldPins[i] = btn
    end
    local pin = pins[i]
    if pin and w > 0 and h > 0 then
      btn:SetParent(canvas)
      if btn.SetFrameStrata then pcall(btn.SetFrameStrata, btn, "HIGH") end
      if btn.SetScale then pcall(btn.SetScale, btn, inv) end
      btn:SetWidth(12)
      btn:SetHeight(12)
      local px, py = ns.mapPercentToPixel(pin.x, pin.y, w, h)
      btn:ClearAllPoints()
      -- Match ForeverRoute: divide by scale so the CENTER stays correct when zoomed.
      btn:SetPoint("CENTER", canvas, "TOPLEFT", px / inv, -py / inv)
      btn.fpnPin = pin
      btn:Show()
    else
      btn.fpnPin = nil
      btn:Hide()
    end
  end
end

local function installWorldMapTicker()
  if M.worldTicker then return end
  -- Skip the overlay entirely if the modern canvas is not there.
  if not worldCanvas() and not (WorldMapFrame and WorldMapFrame.ScrollContainer) then
    return
  end
  local f = CreateFrame("Frame")
  f:Hide()
  local acc = 0
  local function mapIsShown()
    return WorldMapFrame and WorldMapFrame.IsShown and WorldMapFrame:IsShown()
  end
  f:SetScript("OnUpdate", function(_, elapsed)
    if not mapIsShown() then
      f:Hide()
      M.lastWorldKey = nil
      return
    end
    acc = acc + (tonumber(elapsed) or 0)
    if acc < 0.15 then return end
    acc = 0
    local mapID = WorldMapFrame.GetMapID and safe(WorldMapFrame:GetMapID())
    local cs = 1
    if WorldMapFrame.ScrollContainer and WorldMapFrame.ScrollContainer.GetCanvasScale then
      cs = safe(WorldMapFrame.ScrollContainer:GetCanvasScale())
    end
    if secretVal(mapID) or secretVal(cs) then return end
    local db = getDB()
    local key = ns.MapWorld_Key and ns.MapWorld_Key(mapID, cs, db and #db.pins or 0, secretVal)
    if not key or key == M.lastWorldKey then return end
    M.lastWorldKey = key
    pcall(ns.Map_RefreshWorldPins)
  end)
  local function arm()
    if not WorldMapFrame or not WorldMapFrame.HookScript or M.worldHooked then
      return M.worldHooked and true or false
    end
    M.worldHooked = true
    WorldMapFrame:HookScript("OnShow", function() f:Show() end)
    WorldMapFrame:HookScript("OnHide", function()
      f:Hide()
      M.lastWorldKey = nil
    end)
    if mapIsShown() then f:Show() end
    return true
  end
  if not arm() then
    local waiter = CreateFrame("Frame")
    waiter:RegisterEvent("ADDON_LOADED")
    waiter:SetScript("OnEvent", function(self)
      if arm() then
        self:UnregisterEvent("ADDON_LOADED")
        self:SetScript("OnEvent", nil)
      end
    end)
  end
  M.worldTicker = f
end

-- Dungeon rows (GB-40). C_Map is asked for each dungeon's map IDs; a map
-- only counts when it has a name and art. Names only, never IDs.
local function dungeonHasArt(id)
  if not (C_Map and C_Map.GetMapArtLayerTextures) then return false end
  local t = pcallret(C_Map.GetMapArtLayerTextures, id, 1)
  return type(t) == "table" and #t > 0
end

local function dungeonMapInfo(id)
  local info = mapInfo(id)
  if type(info) ~= "table" then return nil end
  return { name = safe(info.name), mapType = info.mapType }
end

function ns.Map_DungeonRows()
  if M.dungeonRows then return M.dungeonRows end
  if not ns.MapDungeon_Rows then return {} end
  M.dungeonRows = ns.MapDungeon_Rows(dungeonMapInfo, dungeonHasArt)
  return M.dungeonRows
end

-- Dungeon floor art by FileDataID (no UiMap in Forever, so no player arrow and
-- no note pins; boss and quest pins come with their own 0-1 positions in
-- Map_PaintBossPins). row = a "dungeon" row from MapDungeon_Rows.
local function setCanvasFloor(row, index)
  local floors = row and row.floors
  if type(floors) ~= "table" or #floors == 0 then return false end
  index = tonumber(index) or 1
  if index < 1 then index = 1 end
  if index > #floors then index = #floors end
  local floor = floors[index]
  if type(floor) ~= "table" or type(floor.fids) ~= "table" then return false end
  hideFloorMenu()
  M.mapID = nil
  M.artEntry = { name = row.label, label = floor.label, row = row, index = index }
  if M.zoneLabel then
    if #floors > 1 or floor.label == row.label then
      M.zoneLabel:SetText(row.label)
    else
      M.zoneLabel:SetText(row.label .. " - " .. floor.label)
    end
  end
  M.art = floor.fids
  M.cols = ns.MAP_DUNGEON_FLOOR_COLS or 4
  M.rows = ns.MAP_DUNGEON_FLOOR_ROWS or 3
  -- If a file does not load, layoutTiles says "Map not available"
  -- instead of drawing a broken picture.
  M.artUnverified = true
  if floor.crop then
    M.artCrop = { tile = ns.MAP_DUNGEON_FLOOR_TILE or 256 }
    M.artW = ns.MAP_DUNGEON_FLOOR_ART_W or 1002
    M.artH = ns.MAP_DUNGEON_FLOOR_ART_H or 668
  else
    M.artCrop = nil
    M.artW = ns.MAP_DUNGEON_ART_W or 1024
    M.artH = ns.MAP_DUNGEON_ART_H or 768
  end
  if updateFloorBar then updateFloorBar() end
  layoutTiles()
  ns.Map_RefreshPins()
  if ns.Map_PaintQuestPins then ns.Map_PaintQuestPins() end
  -- 0.3.42: an open drop list follows the dungeon picked on the map (0.3.47: and every other navigation, syncLoot).
  syncLoot()
  return true
end
M.setCanvasFloor = setCanvasFloor

-- Kept for callers of the 0.3.35 GB-40 entrance pictures (key, floor).
function ns.Map_ShowDungeonArt(key, floorIndex)
  local rows = ns.Map_DungeonRows()
  for i = 1, #rows do
    local r = rows[i]
    if r.kind == "dungeon" and r.dungeon and r.dungeon.art == key then
      for k = 1, #r.floors do
        if r.floors[k].art then
          return setCanvasFloor(r, k + (floorIndex or 1) - 1)
        end
      end
    end
  end
  return false
end

function ns.Map_ShowDungeon(name, floorIndex)
  local rows = ns.Map_DungeonRows()
  for i = 1, #rows do
    if rows[i].kind == "dungeon" and rows[i].label == name then
      if not M.visible then ns.Map_SetVisible(true) end
      return setCanvasFloor(rows[i], floorIndex)
    end
  end
  return false
end

function ns.Map_CurrentFloor()
  local e = M.artEntry
  if not e or not e.row then return nil end
  return e.row.label, e.label, e.index, #e.row.floors
end

-- 0.3.42: Forever instance map ID of the dungeon on the map (nil = none).
-- 0.3.48 (Tim via Claude, 2 Dec 2026: "Yes should be for dungeon I'm in"): the dungeon or raid the player is inside, as the
-- drop-list key (MapDungeons.lua inst = the Forever client instance map ID, the key of RewardDB drops; no new table).
-- First the game's own answer (GetInstanceInfo instance ID), else the player's map ID in a MapDungeons probe list.
-- Multi-wing instances (Blackrock Spire, Dire Maul, Scarlet Monastery, Stratholme, Maraudon): the parent instance. The
-- instance ID the game gives is the same for every wing, and the Forever drop lists are keyed by instance, not by wing.
-- Returns inst, the MapDungeons row, and how it was found ("instance" or "map"); nil outside a dungeon or raid.
function ns.Map_PlayerInstance()
  if IsInInstance then
    local ok, inInst, itype = pcall(IsInInstance)
    if not ok then return nil end
    inInst, itype = safe(inInst), safe(itype)
    if not inInst or (itype ~= "party" and itype ~= "raid") then return nil end
  end
  local list = ns.MAP_DUNGEONS or {}
  if GetInstanceInfo then
    local ok, _, _, _, _, _, _, _, iid = pcall(GetInstanceInfo)
    local id = ok and tonumber(safe(iid)) or nil
    if id then
      for i = 1, #list do
        if list[i].inst == id then return list[i].inst, list[i], "instance" end
      end
    end
  end
  local pm = playerMapID()
  if pm then
    for i = 1, #list do
      local probe = list[i].probe or {}
      for k = 1, #probe do
        if probe[k] == pm and list[i].inst then return list[i].inst, list[i], "map" end
      end
    end
  end
  return nil
end

function ns.Map_CurrentInstance()
  local e = M.artEntry
  if e then
    local d = e.row and e.row.dungeon
    return d and d.inst or nil
  end
  -- 0.3.48: the map shows the player's own map ("Current zone", first show) while inside a dungeon or raid
  if M.mapID == playerMapID() then
    return (ns.Map_PlayerInstance())
  end
  return nil
end

-- 0.3.42: open the drop list (from a Quests search hit), map shown first.
function ns.Map_ShowLoot(inst, item)
  if not M.canvas or not ns.LootUI then return false end
  if not M.visible and ns.Map_SetVisible then ns.Map_SetVisible(true) end
  return ns.LootUI.Show(M.canvas, inst, item)
end

function ns.Map_IsArtOnly()
  return M.artEntry ~= nil
end

-- 0.3.35 floor picker for multi-floor dungeons: [<] [floor name v] [>]
-- under the zone bar. The list closes on pick, on a second click, on a
-- click outside, on Escape, and whenever the map or zone list changes.
local FLOOR_BAR_H = 18
local FLOOR_ROW_H = 16
ns.LAYOUT_FLOOR_BAR_H = FLOOR_BAR_H
ns.LAYOUT_FLOOR_ROW_H = FLOOR_ROW_H

-- Pure plan for the floor bar (kit sweep): w = map panel width.
function ns.Layout_FloorBar(w)
  w = tonumber(w) or 0
  local arrow = 18
  return {
    prev = { x = 0, y = 0, w = arrow, h = FLOOR_BAR_H },
    name = { x = arrow + 2, y = 0, w = math.max(0, w - 2 * arrow - 4), h = FLOOR_BAR_H },
    next = { x = w - arrow, y = 0, w = arrow, h = FLOOR_BAR_H },
    menuW = w,
  }
end

local function floorStep(delta)
  local e = M.artEntry
  if not e or not e.row then return end
  local n = #e.row.floors
  local i = (e.index or 1) + delta
  if i < 1 then i = n elseif i > n then i = 1 end
  M.setCanvasFloor(e.row, i)
end

local function paintFloorMenu()
  local menu, e = M.floorMenu, M.artEntry
  if not menu or not e or not e.row then return end
  local floors = e.row.floors
  menu.fpnRows = menu.fpnRows or {}
  local w = 0
  if M.floorBar and M.floorBar.GetWidth then w = tonumber(safe(M.floorBar:GetWidth())) or 0 end
  if w < 60 then w = 60 end
  menu:SetWidth(w)
  menu:SetHeight(4 + #floors * FLOOR_ROW_H + 4)
  for i = 1, math.max(#floors, #menu.fpnRows) do
    local r = menu.fpnRows[i]
    if not r and floors[i] then
      r = CreateFrame("Button", nil, menu)
      r:SetHeight(FLOOR_ROW_H)
      r:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4 - (i - 1) * FLOOR_ROW_H)
      r:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, -4 - (i - 1) * FLOOR_ROW_H)
      local fs = r:CreateFontString(nil, "OVERLAY")
      fontObject(fs, "GameFontHighlightSmall")
      fs:SetPoint("LEFT", r, "LEFT", 4, 0)
      fs:SetPoint("RIGHT", r, "RIGHT", -4, 0)
      fs:SetJustifyH("LEFT")
      if fs.SetWordWrap then fs:SetWordWrap(false) end
      r.fpnLabel = fs
      local hl = r:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(r)
      fillColor(hl, 1, 1, 1, 0.12)
      r:SetScript("OnClick", function(self)
        local cur = M.artEntry
        hideFloorMenu()
        if cur and cur.row and self.fpnIndex then M.setCanvasFloor(cur.row, self.fpnIndex) end
      end)
      menu.fpnRows[i] = r
    end
    if r then
      if floors[i] then
        r.fpnIndex = i
        r.fpnLabel:SetText(floors[i].label)
        if r.fpnLabel.SetTextColor then
          if i == e.index then r.fpnLabel:SetTextColor(1, 0.82, 0) else r.fpnLabel:SetTextColor(1, 1, 1) end
        end
        r:Show()
      else
        r.fpnIndex = nil
        r:Hide()
      end
    end
  end
end

updateFloorBar = function()
  local bar = M.floorBar
  if not bar or not M.canvas then return end
  local e = M.artEntry
  local multi = e and e.row and e.row.floors and #e.row.floors > 1
  hideFloorMenu()
  local panel = M.panel or (M.canvas.GetParent and M.canvas:GetParent())
  M.canvas:ClearAllPoints()
  M.canvas:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 24)
  if multi then
    M.canvas:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -(22 + FLOOR_BAR_H + 4))
    M.floorName:SetText(e.label or "")
    bar:Show()
  else
    M.canvas:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -22)
    bar:Hide()
  end
end

local ZONE_MENU_W = 220
local ZONE_MENU_ROW_H = 16
local ZONE_MENU_VISIBLE = 11
local ZONE_MENU_TAB_H = 18
ns.LAYOUT_ZONE_MENU_W = ZONE_MENU_W

local function zoneMenuRowTooltip(self)
  local tip = self.fpnTip
  if not tip or not GameTooltip then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(self.fpnTipTitle or "", 1, 0.82, 0)
  GameTooltip:AddLine(tip, 1, 1, 1, true)
  GameTooltip:Show()
end

local function zoneMenuRowLeave()
  if GameTooltip then GameTooltip:Hide() end
end

local TIP_NONE = "Forever has no map for this dungeon, so there is nothing to show."
local TIP_FLOORS = "Interior map from the game files. Gold boss pins from Blizzard's Dungeon Journal; purple boss and quest pins from private server data. No note pins."

function buildZoneMenu()
  local menu = M.zoneMenu
  if not menu then return end
  local mode = (menu.fpnMode == "dungeons") and "dungeons" or "zones"
  menu.fpnMode = mode
  local list
  if mode == "dungeons" then
    list = ns.Map_DungeonRows()
  else
    list = ns.Map_ZoneList()
  end
  if not menu.fpnRows then menu.fpnRows = {} end
  local n = #list
  local rowH, visible = ZONE_MENU_ROW_H, ZONE_MENU_VISIBLE
  menu:SetWidth(ZONE_MENU_W)
  menu:SetHeight(8 + ZONE_MENU_TAB_H + 2 + visible * rowH)
  -- Zones | Dungeons tabs.
  if not menu.fpnTabs then
    menu.fpnTabs = {}
    local names = { "Zones", "Dungeons" }
    local modes = { "zones", "dungeons" }
    for t = 1, 2 do
      local b = CreateFrame("Button", "ForeverPriceNotesZoneMenuTab" .. t, menu)
      b:SetHeight(ZONE_MENU_TAB_H)
      b:SetWidth((ZONE_MENU_W - 8 - 4) / 2)
      if t == 1 then
        b:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -4)
      else
        b:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, -4)
      end
      local bg = b:CreateTexture(nil, "BACKGROUND")
      bg:SetAllPoints(b)
      b.fpnBg = bg
      local fs = b:CreateFontString(nil, "OVERLAY")
      fontObject(fs, "GameFontNormalSmall")
      fs:SetPoint("CENTER", b, "CENTER", 0, 0)
      fs:SetText(names[t])
      b.fpnLabel = fs
      b.fpnModeKey = modes[t]
      b:SetScript("OnClick", function(self)
        menu.fpnMode = self.fpnModeKey
        menu.fpnOffset = 0
        buildZoneMenu()
        menu:Show()
        if ns.RaiseMenu then ns.RaiseMenu(menu) end
      end)
      menu.fpnTabs[t] = b
    end
  end
  for t = 1, 2 do
    local b = menu.fpnTabs[t]
    local on = b.fpnModeKey == mode
    fillColor(b.fpnBg, on and 0.22 or 0.12, on and 0.28 or 0.12, on and 0.4 or 0.16, 1)
  end
  local top = 4 + ZONE_MENU_TAB_H + 2
  if not menu.fpnOffset then menu.fpnOffset = 0 end
  if menu.fpnOffset > n - visible then menu.fpnOffset = math.max(0, n - visible) end
  if menu.fpnOffset < 0 then menu.fpnOffset = 0 end
  for i = 1, visible do
    local row = menu.fpnRows[i]
    if not row then
      row = CreateFrame("Button", nil, menu)
      row:SetHeight(rowH)
      row:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, -top - (i - 1) * rowH)
      row:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, -top - (i - 1) * rowH)
      local note = row:CreateFontString(nil, "OVERLAY")
      fontObject(note, "GameFontDisableSmall")
      note:SetPoint("RIGHT", row, "RIGHT", -4, 0)
      note:SetJustifyH("RIGHT")
      row.fpnNote = note
      local fs = row:CreateFontString(nil, "OVERLAY")
      fontObject(fs, "GameFontHighlightSmall")
      fs:SetPoint("LEFT", row, "LEFT", 4, 0)
      fs:SetPoint("RIGHT", row, "RIGHT", -4, 0)
      fs:SetJustifyH("LEFT")
      if fs.SetWordWrap then fs:SetWordWrap(false) end
      row.fpnLabel = fs
      local hl = row:CreateTexture(nil, "HIGHLIGHT")
      hl:SetAllPoints(row)
      fillColor(hl, 1, 1, 1, 0.12)
      row:SetScript("OnEnter", zoneMenuRowTooltip)
      row:SetScript("OnLeave", zoneMenuRowLeave)
      row:SetScript("OnClick", function(self)
        local r = self.fpnRow
        if r then
          if r.kind == "none" then return end -- nothing to open; keep the list
          if r.kind == "head" then
            -- Open the first floor under this name.
            local rows = ns.Map_DungeonRows()
            for k = 1, #rows do
              if rows[k] == r then r = rows[k + 1]; break end
            end
          end
          if r and r.kind == "map" then
            M.artEntry = nil
            setCanvasMap(r.mapID)
          elseif r and r.kind == "dungeon" then
            setCanvasFloor(r, 1)
          end
        elseif self.fpnId then
          M.artEntry = nil
          setCanvasMap(self.fpnId)
        end
        hideZoneMenu()
      end)
      menu.fpnRows[i] = row
    end
    local src = list[i + menu.fpnOffset]
    local fs, note = row.fpnLabel, row.fpnNote
    row.fpnRow, row.fpnId, row.fpnTip, row.fpnTipTitle = nil, nil, nil, nil
    note:SetText("")
    note:Hide()
    fs:ClearAllPoints()
    fs:SetPoint("LEFT", row, "LEFT", 4, 0)
    fs:SetPoint("RIGHT", row, "RIGHT", -4, 0)
    if src and mode == "dungeons" then
      row.fpnRow = src
      local kind = src.kind
      if kind == "map" then
        fs:ClearAllPoints()
        fs:SetPoint("LEFT", row, "LEFT", 18, 0)
        fs:SetPoint("RIGHT", row, "RIGHT", -4, 0)
        fs:SetText(src.label)
        if fs.SetTextColor then fs:SetTextColor(1, 1, 1) end
      elseif kind == "dungeon" then
        local suffix = src.raid and " (raid)" or ""
        fs:SetText(src.label .. suffix)
        if fs.SetTextColor then fs:SetTextColor(1, 0.82, 0) end
        local nf = #src.floors
        if nf > 1 then
          note:SetText(nf .. " floors")
          note:Show()
          fs:ClearAllPoints()
          fs:SetPoint("LEFT", row, "LEFT", 4, 0)
          fs:SetPoint("RIGHT", note, "LEFT", -4, 0)
        end
        row.fpnTipTitle = src.label
        local names = {}
        for k = 1, nf do names[k] = src.floors[k].label end
        row.fpnTip = (src.note and (src.note .. ". ") or "") .. TIP_FLOORS
          .. (nf > 1 and ("\nFloors: " .. table.concat(names, ", ")) or "")
        -- 0.3.42: a raid not out yet in WoW Forever says so (the floor count moves to the tooltip)
        local nr = src.raid and ns.RaidNotReleased and ns.RaidNotReleased(src.dungeon and src.dungeon.inst)
        if nr then
          note:SetText(nr.short or ns.RAID_NOT_RELEASED_SHORT)
          note:Show()
          fs:ClearAllPoints()
          fs:SetPoint("LEFT", row, "LEFT", 4, 0)
          fs:SetPoint("RIGHT", note, "LEFT", -4, 0)
          row.fpnTip = nr.long .. (nf > 1 and (" " .. nf .. " floors.") or "") .. "\n" .. row.fpnTip
        end
      else
        local suffix = src.raid and " (raid)" or ""
        fs:SetText(src.label .. suffix)
        if kind == "none" then
          if fs.SetTextColor then fs:SetTextColor(0.55, 0.55, 0.55) end
          note:SetText("no map")
          note:Show()
          fs:ClearAllPoints()
          fs:SetPoint("LEFT", row, "LEFT", 4, 0)
          fs:SetPoint("RIGHT", note, "LEFT", -4, 0)
          row.fpnTipTitle = src.label
          row.fpnTip = TIP_NONE
          -- 0.3.43 (Claude review 2.4): a raid with no map yet still says when it opens.
          local nrNone = src.raid and ns.RaidNotReleased and ns.RaidNotReleased(src.dungeon and src.dungeon.inst)
          if nrNone then
            note:SetText(nrNone.short)
            row.fpnTip = nrNone.long .. "\n" .. TIP_NONE
          end
        else
          if fs.SetTextColor then fs:SetTextColor(1, 0.82, 0) end
          if src.note then
            row.fpnTipTitle = src.label
            row.fpnTip = src.note
          end
        end
      end
      row:Show()
    elseif src then
      row.fpnId = src.id
      fs:SetText(src.name)
      if fs.SetTextColor then fs:SetTextColor(1, 1, 1) end
      row:Show()
    else
      row:Hide()
    end
  end
  menu:EnableMouseWheel(true)
  menu:SetScript("OnMouseWheel", function(self, delta)
    self.fpnOffset = (self.fpnOffset or 0) - (delta or 0) * 3
    buildZoneMenu()
    self:Show()
  end)
end

-- /pnotes mapprobe: which dungeons have a game map, interior floor art, or
-- nothing, and whether each floor's tile textures load in this client.
-- SetTexture can report success for a missing file (lesson 4), so a
-- "loads" here is a strong hint, not proof; the picture on screen is.
function ns.Map_DungeonProbe(out)
  out = out or say
  M.dungeonRows = nil
  local rows = ns.Map_DungeonRows()
  local maps, none = {}, {}
  local floorsN, tilesOK, tilesAll = 0, 0, 0
  local bad, dungeonsN, entranceN = {}, 0, 0
  local probeTex
  if CreateFrame and UIParent then
    probeTex = M.probeTex
    if not probeTex then
      local f = CreateFrame("Frame", nil, UIParent)
      f:Hide()
      probeTex = f:CreateTexture(nil, "BACKGROUND")
      M.probeTex = probeTex
    end
  end
  local cur
  for i = 1, #rows do
    local r = rows[i]
    if r.kind == "head" then cur = r.label end
    if r.kind == "map" then
      maps[#maps + 1] = (cur or "?") .. ": " .. r.label
    elseif r.kind == "dungeon" then
      local hasReal = false
      for k = 1, #r.floors do
        local fl = r.floors[k]
        if fl.crop then
          floorsN = floorsN + 1
          hasReal = true
        else
          entranceN = entranceN + 1
        end
        local okN = 0
        for t = 1, #(fl.fids or {}) do
          tilesAll = tilesAll + 1
          if probeTex and setTileTexture(probeTex, fl.fids[t]) then
            okN = okN + 1
          end
        end
        tilesOK = tilesOK + okN
        if okN < #(fl.fids or {}) then
          local name = (fl.label == r.label) and r.label or (r.label .. " - " .. fl.label)
          bad[#bad + 1] = name .. " (" .. okN .. " of " .. #fl.fids .. (#fl.fids == 1 and " tile loads)" or " tiles load)")
        end
      end
      if hasReal then dungeonsN = dungeonsN + 1 end
    elseif r.kind == "none" then
      none[#none + 1] = r.label
    end
  end
  out("Dungeon maps from the game (with pins): " .. (#maps > 0 and table.concat(maps, ", ") or "none"))
  out("Dungeon floor maps (pictures; boss and quest pins, no note pins): " .. floorsN .. " floors in " .. dungeonsN
    .. " dungeons and raids, plus " .. entranceN .. " entrance pictures; tile textures that load: "
    .. tilesOK .. " of " .. tilesAll .. ".")
  out("Floors with tiles that do not load: " .. (#bad > 0 and table.concat(bad, ", ") or "none"))
  out("No map in Forever: " .. (#none > 0 and table.concat(none, ", ") or "none"))
  return { maps = maps, none = none, bad = bad, floors = floorsN, dungeons = dungeonsN, entrances = entranceN,
    tilesOK = tilesOK, tiles = tilesAll }
end

function ns.Map_Build(win, S, callbacks)
  if M.built then return M.panel end
  M.cb = callbacks or {}
  M.S = S
  S.COST_W = S.COST_W or 150

  local panel = CreateFrame("Frame", "ForeverPriceNotesMapPanel", win)
  panel:Hide()
  local pbg = panel:CreateTexture(nil, "BACKGROUND")
  pbg:SetAllPoints(panel)
  fillColor(pbg, 0.06, 0.06, 0.08, 0.6)

  -- Toolbar: zone name button (dropdown) + Current zone
  local zoneBtn = CreateFrame("Button", "ForeverPriceNotesZoneBtn", panel)
  zoneBtn:SetHeight(18)
  zoneBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, 0)
  zoneBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -152, 0) -- 0.3.42: room for the Loot button
  local zbg = zoneBtn:CreateTexture(nil, "BACKGROUND")
  zbg:SetAllPoints(zoneBtn)
  fillColor(zbg, 0.12, 0.12, 0.16, 1)
  local zfs = zoneBtn:CreateFontString(nil, "OVERLAY")
  fontObject(zfs, "GameFontNormalSmall")
  zfs:SetPoint("LEFT", zoneBtn, "LEFT", 6, 0)
  zfs:SetPoint("RIGHT", zoneBtn, "RIGHT", -6, 0)
  zfs:SetJustifyH("LEFT")
  zfs:SetText("Zone")
  M.zoneLabel = zfs
  M.zoneBtn = zoneBtn
  zoneBtn:SetScript("OnClick", function()
    if M.pinMenu then M.pinMenu:Hide() end
    local shown = zoneMenuIsShown()
    local newShown = ns.zoneMenuHandle(shown, "toggle")
    if newShown then
      showZoneMenu()
    else
      hideZoneMenu()
    end
  end)

  local curBtn = CreateFrame("Button", "ForeverPriceNotesCurrentZone", panel)
  curBtn:SetWidth(96)
  curBtn:SetHeight(18)
  curBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, 0)
  local cbg = curBtn:CreateTexture(nil, "BACKGROUND")
  cbg:SetAllPoints(curBtn)
  fillColor(cbg, 0.18, 0.22, 0.3, 1)
  local cfs = curBtn:CreateFontString(nil, "OVERLAY")
  fontObject(cfs, "GameFontNormalSmall")
  cfs:SetPoint("CENTER")
  cfs:SetText("Current zone")
  curBtn:SetScript("OnClick", function()
    hidePinMenu()
    ns.Map_GoCurrentZone()
  end)

  -- 0.3.42 (Tim 16:24 / 16:25 EST): rare and epic drops by boss for the
  -- dungeon or raid on the map (else the last one viewed), LootUI.lua.
  local lootBtn = CreateFrame("Button", "ForeverPriceNotesLootBtn", panel)
  lootBtn:SetWidth(48)
  lootBtn:SetHeight(18)
  lootBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -100, 0)
  local lbg = lootBtn:CreateTexture(nil, "BACKGROUND")
  lbg:SetAllPoints(lootBtn)
  fillColor(lbg, 0.3, 0.2, 0.08, 1)
  local lfs = lootBtn:CreateFontString(nil, "OVERLAY")
  fontObject(lfs, "GameFontNormalSmall")
  lfs:SetPoint("CENTER")
  lfs:SetText("Loot")
  lootBtn:SetScript("OnClick", function()
    hidePinMenu()
    hideZoneMenu()
    hideFloorMenu()
    if ns.LootUI and M.canvas then ns.LootUI.Toggle(M.canvas, ns.Map_CurrentInstance()) end
  end)
  lootBtn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:SetText("Dungeon and raid loot")
    GameTooltip:AddLine("Rare and epic drops by boss, instance trash apart (world drops: !item). Wowhead Forever, checked with ForeverDB.", 1, 1, 1, true)
    GameTooltip:Show()
  end)
  lootBtn:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  M.lootBtn = lootBtn

  -- 0.3.35 floor picker (shown only for a dungeon with more than one floor).
  local floorBar = CreateFrame("Frame", "ForeverPriceNotesFloorBar", panel)
  floorBar:SetHeight(FLOOR_BAR_H)
  floorBar:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -22)
  floorBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", 0, -22)
  floorBar:Hide()
  local function floorButton(name, label, onClick, tip)
    local b = CreateFrame("Button", name, floorBar)
    b:SetHeight(FLOOR_BAR_H)
    local bg = b:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints(b)
    fillColor(bg, 0.12, 0.12, 0.16, 1)
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    fillColor(hl, 1, 1, 1, 0.12)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontNormalSmall")
    fs:SetPoint("CENTER", b, "CENTER", 0, 0)
    fs:SetText(label)
    b.fpnLabel = fs
    b:SetScript("OnClick", onClick)
    b:SetScript("OnEnter", function(self)
      if not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(tip)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
    return b
  end
  local fPrev = floorButton("ForeverPriceNotesFloorPrev", "<", function() hidePinMenu(); floorStep(-1) end, "Previous floor")
  local fNext = floorButton("ForeverPriceNotesFloorNext", ">", function() hidePinMenu(); floorStep(1) end, "Next floor")
  local fName = floorButton("ForeverPriceNotesFloorName", "", function()
    hideZoneMenu()
    if M.pinMenu then M.pinMenu:Hide() end
    if M.floorMenu:IsShown() then
      hideFloorMenu()
    else
      paintFloorMenu()
      M.floorMenu:ClearAllPoints()
      M.floorMenu:SetPoint("TOPLEFT", floorBar, "BOTTOMLEFT", 0, -2)
      M.floorMenu:Show()
      if ns.RaiseMenu then ns.RaiseMenu(M.floorMenu) end
      if M.zoneCatcher and not M.zoneDismissHasGlobal then M.zoneCatcher:Show() end
    end
  end, "Pick a floor")
  local fp = ns.Layout_FloorBar(0)
  fPrev:SetWidth(fp.prev.w)
  fNext:SetWidth(fp.next.w)
  fPrev:SetPoint("TOPLEFT", floorBar, "TOPLEFT", 0, 0)
  fNext:SetPoint("TOPRIGHT", floorBar, "TOPRIGHT", 0, 0)
  fName:SetPoint("TOPLEFT", fPrev, "TOPRIGHT", 2, 0)
  fName:SetPoint("TOPRIGHT", fNext, "TOPLEFT", -2, 0)
  fName.fpnLabel:ClearAllPoints()
  fName.fpnLabel:SetPoint("LEFT", fName, "LEFT", 6, 0)
  fName.fpnLabel:SetPoint("RIGHT", fName, "RIGHT", -6, 0)
  if fName.fpnLabel.SetWordWrap then fName.fpnLabel:SetWordWrap(false) end
  M.floorBar, M.floorPrev, M.floorNext, M.floorNameBtn = floorBar, fPrev, fNext, fName
  M.floorName = fName.fpnLabel

  local floorMenu = CreateFrame("Frame", "ForeverPriceNotesFloorMenu", panel)
  floorMenu:SetFrameStrata("TOOLTIP")
  floorMenu:EnableMouse(true)
  floorMenu:Hide()
  local fmbg = floorMenu:CreateTexture(nil, "BACKGROUND")
  fmbg:SetAllPoints(floorMenu)
  fillColor(fmbg, 0.08, 0.08, 0.1, 0.98)
  M.floorMenu = floorMenu

  local canvas = CreateFrame("Button", "ForeverPriceNotesMapCanvas", panel)
  canvas:SetPoint("TOPLEFT", panel, "TOPLEFT", 0, -22)
  canvas:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 24)
  canvas:EnableMouse(true)
  canvas:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  if canvas.SetClipsChildren then pcall(canvas.SetClipsChildren, canvas, true) end
  attachZoomWheel(canvas)
  canvas:SetScript("OnClick", function(self, button)
    if zoneMenuIsShown() then
      hideZoneMenu()
    end
    if M.didPan then
      M.didPan = nil
      return
    end
    button = safe(button)
    local ctrl = false
    if IsControlKeyDown then
      local ok, v = pcall(IsControlKeyDown)
      ctrl = ok and v
    end
    if button == "RightButton" or ctrl then
      addPinAtCursor()
    end
  end)
  canvas:SetScript("OnMouseDown", function(_, button)
    button = safe(button)
    if button ~= "LeftButton" then return end
    if not (ns.MapZoom_IsZoomed and ns.MapZoom_IsZoomed(M.zoom)) then return end
    local cx, cy = canvasCursor()
    if not cx then return end
    M.panning = true
    M.didPan = nil
    M.panLastX, M.panLastY = cx, cy
    M.panStartX, M.panStartY = cx, cy
  end)
  canvas:SetScript("OnMouseUp", function(_, button)
    if safe(button) == "LeftButton" then
      M.panning = nil
    end
  end)
  if not M.panTicker then
    local tick = CreateFrame("Frame", nil, canvas)
    tick:SetScript("OnUpdate", function()
      if M.panning then
        local cx, cy = canvasCursor()
        if cx and M.panStartX and (math.abs(cx - M.panStartX) > 3 or math.abs(cy - M.panStartY) > 3) then
          M.didPan = true
        end
        panTick()
      end
    end)
    M.panTicker = tick
  end
  canvas:SetScript("OnSizeChanged", function()
    layoutTiles()
    ns.Map_RefreshPins()
    placePlayerDot()
    updateFlash(0)
    paintReset()
  end)
  canvas:SetScript("OnHide", function()
    hidePinMenu()
    M.panning = nil
  end)
  M.canvas = canvas

  -- Typed coordinates: "45.2 60.1" or "Elwynn Forest 45.2 60.1". Enter or Add pin.
  local coordBar = CreateFrame("Frame", "ForeverPriceNotesCoordBar", panel)
  coordBar:SetHeight(22)
  coordBar:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 0, 0)
  coordBar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", 0, 0)
  M.coordBar = coordBar

  local addBtn = CreateFrame("Button", "ForeverPriceNotesAddPinBtn", coordBar)
  addBtn:SetWidth(58)
  addBtn:SetHeight(18)
  addBtn:SetPoint("RIGHT", coordBar, "RIGHT", 0, 0)
  local abg = addBtn:CreateTexture(nil, "BACKGROUND")
  abg:SetAllPoints(addBtn)
  fillColor(abg, 0.18, 0.22, 0.3, 1)
  local afs = addBtn:CreateFontString(nil, "OVERLAY")
  fontObject(afs, "GameFontNormalSmall")
  afs:SetPoint("CENTER")
  afs:SetText("Add pin")
  addBtn.fpnLabel = afs
  addBtn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if GameTooltip.SetText then
      GameTooltip:SetText("Drop a pin at the coordinates in the box")
    end
    if GameTooltip.AddLine then
      GameTooltip:AddLine("The waypoint arrow points there too. /wayp opens or closes it.", 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
  end)
  addBtn:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  local resetBtn = CreateFrame("Button", "ForeverPriceNotesMapReset", coordBar)
  resetBtn:SetWidth(48)
  resetBtn:SetHeight(18)
  resetBtn:SetPoint("RIGHT", addBtn, "LEFT", -4, 0)
  local rbg = resetBtn:CreateTexture(nil, "BACKGROUND")
  rbg:SetAllPoints(resetBtn)
  fillColor(rbg, 0.18, 0.22, 0.3, 1)
  resetBtn.fpnBg = rbg
  local rfs = resetBtn:CreateFontString(nil, "OVERLAY")
  fontObject(rfs, "GameFontNormalSmall")
  rfs:SetPoint("CENTER")
  rfs:SetText("Reset")
  resetBtn.fpnLabel = rfs
  resetBtn:SetScript("OnClick", function()
    onMapReset()
  end)
  resetBtn:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    if GameTooltip.SetText then
      GameTooltip:SetText("Reset zoom and pan on this map")
    end
    if GameTooltip.AddLine then
      GameTooltip:AddLine("Mouse wheel zooms toward the cursor. Drag to pan when zoomed in.", 0.8, 0.8, 0.8, true)
    end
    GameTooltip:Show()
  end)
  resetBtn:SetScript("OnLeave", function()
    if GameTooltip then GameTooltip:Hide() end
  end)
  M.resetBtn = resetBtn
  M.addPinBtn = addBtn

  -- 0.20.5: Explorer guides remaining unexplored subzones on the Travel Arrow.
  local explorerBtn = _G.CreateFrame("Button", "ForeverPriceNotesExplorerBtn", coordBar)
  explorerBtn:SetWidth(72)
  explorerBtn:SetHeight(18)
  explorerBtn:SetPoint("RIGHT", resetBtn, "LEFT", -4, 0)
  local exbg = explorerBtn:CreateTexture(nil, "BACKGROUND")
  exbg:SetAllPoints(explorerBtn)
  fillColor(exbg, 0.18, 0.22, 0.3, 1)
  explorerBtn.fpnBg = exbg
  local efs = explorerBtn:CreateFontString(nil, "OVERLAY")
  fontObject(efs, "GameFontNormalSmall")
  efs:SetPoint("CENTER")
  efs:SetText("Explorer")
  explorerBtn.fpnLabel = efs
  explorerBtn:SetScript("OnClick", function()
    hidePinMenu()
    hideZoneMenu()
    local id = M.mapID
    if ns.Explorer_Toggle then
      ns.Explorer_Toggle(id)
    end
  end)
  explorerBtn:SetScript("OnEnter", function(self)
    local tip = _G.GameTooltip
    if not tip then return end
    tip:SetOwner(self, "ANCHOR_TOP")
    local st = ns.Explorer_GetStatus and ns.Explorer_GetStatus()
    if st and st.active and st.zone then
      tip:SetText(string.format("%s: %d left (%d/%d)", st.zone, st.left or 0, st.done or 0, st.total or 0))
    else
      tip:SetText("Explorer")
      if tip.AddLine then
        tip:AddLine("Guide remaining unexplored subzones with the Travel Arrow.", 0.8, 0.8, 0.8, true)
      end
    end
    tip:Show()
  end)
  explorerBtn:SetScript("OnLeave", function()
    if _G.GameTooltip then _G.GameTooltip:Hide() end
  end)
  M.explorerBtn = explorerBtn

  local box = CreateFrame("EditBox", "ForeverPriceNotesCoordBox", coordBar)
  fontObject(box, "GameFontHighlightSmall")
  box:SetHeight(18)
  box:SetPoint("LEFT", coordBar, "LEFT", 0, 0)
  box:SetPoint("RIGHT", explorerBtn, "LEFT", -4, 0)
  if box.SetAutoFocus then box:SetAutoFocus(false) end
  if box.SetMaxLetters then box:SetMaxLetters(80) end
  if box.SetTextInsets then pcall(box.SetTextInsets, box, 4, 4, 0, 0) end
  if box.SetAltArrowKeyMode then pcall(box.SetAltArrowKeyMode, box, false) end
  local boxbg = box:CreateTexture(nil, "BACKGROUND")
  boxbg:SetAllPoints(box)
  fillColor(boxbg, 0.12, 0.12, 0.16, 1)
  local hint = box:CreateFontString(nil, "OVERLAY")
  fontObject(hint, "GameFontHighlightSmall")
  hint:SetPoint("LEFT", box, "LEFT", 6, 0)
  hint:SetPoint("RIGHT", box, "RIGHT", -4, 0)
  if hint.SetJustifyH then hint:SetJustifyH("LEFT") end
  if hint.SetTextColor then hint:SetTextColor(0.5, 0.5, 0.55, 1) end
  hint:SetText("45.2 60.1 or Zone 45.2 60.1")
  M.coordHint = hint
  M.coordBox = box

  local errFrame = CreateFrame("Frame", nil, panel)
  errFrame:SetHeight(16)
  errFrame:SetPoint("BOTTOMLEFT", coordBar, "TOPLEFT", 0, 1)
  errFrame:SetPoint("BOTTOMRIGHT", coordBar, "TOPRIGHT", 0, 1)
  errFrame:SetFrameLevel((panel.GetFrameLevel and panel:GetFrameLevel() or 1) + 10)
  errFrame:EnableMouse(false)
  errFrame:Hide()
  local ebg = errFrame:CreateTexture(nil, "BACKGROUND")
  ebg:SetAllPoints(errFrame)
  fillColor(ebg, 0.08, 0.05, 0.05, 0.92)
  local errfs = errFrame:CreateFontString(nil, "OVERLAY")
  fontObject(errfs, "GameFontHighlightSmall")
  errfs:SetPoint("LEFT", errFrame, "LEFT", 4, 0)
  errfs:SetPoint("RIGHT", errFrame, "RIGHT", -4, 0)
  if errfs.SetJustifyH then errfs:SetJustifyH("LEFT") end
  if errfs.SetTextColor then errfs:SetTextColor(1, 0.25, 0.2, 1) end
  M.coordError = errfs
  M.coordErrorFrame = errFrame

  local function submitTypedWaypoint()
    hidePinMenu()
    ns.Map_AddWaypoint(coordBoxText())
  end
  addBtn:SetScript("OnClick", submitTypedWaypoint)
  box:SetScript("OnEnterPressed", submitTypedWaypoint)
  box:SetScript("OnEscapePressed", function(self)
    if ns.Map_HandleEscape and ns.Map_HandleEscape() then
      return
    end
    hideCoordError()
    if self.ClearFocus then self:ClearFocus() end
  end)
  box:SetScript("OnTextChanged", function()
    hideCoordError()
    updateCoordHint()
  end)
  box:SetScript("OnEditFocusGained", updateCoordHint)
  box:SetScript("OnEditFocusLost", updateCoordHint)

  local unavail = canvas:CreateFontString(nil, "OVERLAY")
  fontObject(unavail, "GameFontNormal")
  unavail:SetPoint("CENTER", canvas, "CENTER", 0, 0)
  unavail:SetWidth(200)
  unavail:SetText("Map not available")
  unavail:Hide()
  M.unavailable = unavail

  -- Player position dot
  local dot = CreateFrame("Frame", nil, canvas)
  dot:SetWidth(12)
  dot:SetHeight(12)
  dot:SetFrameLevel((canvas.GetFrameLevel and canvas:GetFrameLevel() or 1) + 8)
  local dtex = dot:CreateTexture(nil, "OVERLAY")
  dtex:SetAllPoints(dot)
  fillColor(dtex, 1, 0.85, 0.15, 1)
  if not pcall(dtex.SetTexture, dtex, "Interface\\Minimap\\MinimapArrow") then
    fillColor(dtex, 1, 0.85, 0.15, 1)
  else
    dot.fpnArrow = dtex
  end
  dot:Hide()
  attachZoomWheel(dot)
  M.playerDot = dot

  local flash = CreateFrame("Frame", nil, canvas)
  flash:SetWidth(18)
  flash:SetHeight(18)
  flash:SetFrameLevel((canvas.GetFrameLevel and canvas:GetFrameLevel() or 1) + 7)
  local ftex = flash:CreateTexture(nil, "OVERLAY")
  ftex:SetAllPoints(flash)
  fillColor(ftex, 1, 0.4, 0.1, 0.7)
  flash:Hide()
  attachZoomWheel(flash)
  M.flash = flash

  -- Pin context menu
  local pinMenu = CreateFrame("Frame", "ForeverPriceNotesPinMenu", panel)
  pinMenu:SetWidth(130)
  pinMenu:SetHeight(44)
  pinMenu:SetFrameStrata("TOOLTIP")
  pinMenu:EnableMouse(true)
  pinMenu:Hide()
  local menubg = pinMenu:CreateTexture(nil, "BACKGROUND")
  menubg:SetAllPoints(pinMenu)
  fillColor(menubg, 0.08, 0.08, 0.1, 0.98)
  local function menuRow(label, y, onClick)
    local b = CreateFrame("Button", nil, pinMenu)
    b:SetHeight(18)
    b:SetPoint("TOPLEFT", pinMenu, "TOPLEFT", 4, y)
    b:SetPoint("TOPRIGHT", pinMenu, "TOPRIGHT", -4, y)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", b, "LEFT", 4, 0)
    fs:SetText(label)
    if b.SetText then b:SetText(label) end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    fillColor(hl, 1, 1, 1, 0.12)
    b:SetScript("OnClick", onClick)
    return b
  end
  menuRow("Rename", -4, function()
    local pin = pinMenu.fpnPin
    pinMenu:Hide()
    if not pin or not cb().promptForName then return end
    cb().promptForName("Enter a new label for this pin:", pin.label or "Pin", function(text)
      local db = getDB()
      local _, err = ns.renamePin(db, pin.id, text)
      if err then say(err) end
      ns.Map_RefreshPins()
      ns.Map_RefreshWorldPins()
    end)
  end)
  menuRow("Delete", -22, function()
    local pin = pinMenu.fpnPin
    pinMenu:Hide()
    if not pin then return end
    local function doDelete()
      local db = getDB()
      ns.deletePin(db, pin.id)
      ns.Map_RefreshPins()
      ns.Map_RefreshWorldPins()
    end
    if cb().confirmDelete then
      cb().confirmDelete(pin.label or "Pin", doDelete)
    else
      doDelete()
    end
  end)
  M.pinMenu = pinMenu

  local zoneMenu = CreateFrame("Frame", "ForeverPriceNotesZoneMenu", panel)
  zoneMenu:SetWidth(ZONE_MENU_W)
  zoneMenu:SetHeight(8 + ZONE_MENU_TAB_H + 2 + ZONE_MENU_VISIBLE * ZONE_MENU_ROW_H)
  zoneMenu:SetFrameStrata("TOOLTIP")
  zoneMenu:EnableMouse(true)
  zoneMenu:Hide()
  local zmbg = zoneMenu:CreateTexture(nil, "BACKGROUND")
  zmbg:SetAllPoints(zoneMenu)
  fillColor(zmbg, 0.08, 0.08, 0.1, 0.98)
  M.zoneMenu = zoneMenu

  panel:SetScript("OnUpdate", function(_, elapsed)
    if not M.visible then return end
    placePlayerDot()
    updateFlash(elapsed)
  end)
  panel:SetScript("OnHide", hidePinMenu)

  -- Dismiss the zone list on a click anywhere outside it (and the zone box).
  -- Prefer GLOBAL_MOUSE_DOWN + MouseIsOver (Mainline / Forever). Fall back to a
  -- full-screen invisible catcher if that event is missing.
  local dismiss = CreateFrame("Frame", "ForeverPriceNotesZoneDismiss", UIParent)
  dismiss:Hide()
  local hasGlobal = false
  if dismiss.RegisterEvent then
    local ok = pcall(dismiss.RegisterEvent, dismiss, "GLOBAL_MOUSE_DOWN")
    hasGlobal = ok and true or false
  end
  M.zoneDismissHasGlobal = hasGlobal
  if hasGlobal then
    dismiss:SetScript("OnEvent", function(_, event, _button)
      if event ~= "GLOBAL_MOUSE_DOWN" then return end
      if M.floorMenu and M.floorMenu:IsShown()
          and not mouseOver(M.floorMenu) and not mouseOver(M.floorNameBtn) then
        hideFloorMenu()
      end
      if M.veinMenu and M.veinMenu:IsShown() and not mouseOver(M.veinMenu) then
        M.veinMenu:Hide()
      end
      if M.stopMenu and M.stopMenu:IsShown() and not mouseOver(M.stopMenu) then
        M.stopMenu:Hide()
      end
      if not zoneMenuIsShown() then return end
      local action = ns.zoneMenuClickAction(mouseOver(M.zoneMenu), mouseOver(M.zoneBtn))
      if action == "toggle" or action == "inside" then
        return
      end
      local newShown = ns.zoneMenuHandle(true, action)
      if not newShown then
        hideZoneMenu()
      end
    end)
  else
    local catcher = CreateFrame("Button", "ForeverPriceNotesZoneCatcher", UIParent)
    catcher:Hide()
    catcher:SetAllPoints(UIParent)
    catcher:EnableMouse(true)
    if catcher.SetFrameStrata then pcall(catcher.SetFrameStrata, catcher, "DIALOG") end
    if catcher.SetFrameLevel then pcall(catcher.SetFrameLevel, catcher, 1) end
    catcher:SetScript("OnMouseDown", function()
      if zoneMenuIsShown() then
        hideZoneMenu()
      end
      hideFloorMenu()
      catcher:Hide()
    end)
    M.zoneCatcher = catcher
  end
  M.zoneDismiss = dismiss

  -- Escape is handled only on our own edit boxes (notes and coords).
  -- Do not call RegisterGameMenuEscHandler: inserting into that Blizzard
  -- list taints ToggleGameMenu, which then pops "blocked from an action
  -- only available to the Blizzard UI" when Escape is pressed. Do not use
  -- SetPropagateKeyboardInput either (HasRestrictions in the Forever API).
  -- If neither of our boxes has focus, UISpecialFrames still closes the
  -- notes window and the list hides with it.

  M.panel = panel
  S.mapPanel = panel
  M.built = true
  -- 0.5.0: map / notes divider (MapSplit.lua); the layout callback re-lays the whole window.
  if ns.MapSplit_Build then
    ns.MapSplit_Build(win, function()
      local lay = cb().layout
      if lay then lay() else ns.Map_Layout() end
    end)
  end
  installWorldMapTicker()
  return panel
end

function ns.Map_SetToggleLabel(fs, btn)
  M.toggleLabel = fs
  if btn then M.toggleBtn = btn end
  paintMapToggle()
end


-- Session-only pickup / turn-in overlay for the Quests tab. Never written to
-- db.pins, and never a Blizzard waypoint or SuperTrack.
-- 0.3.41: optional shades = translucent areas around spawn clusters
-- ({x, y, rx, ry, mapID, label} in map percent), drawn under the pins.
function ns.Map_SetQuestPins(pins, shades)
  M.questPins = (type(pins) == "table" and #pins > 0) and pins or nil
  M.questShades = (type(shades) == "table" and #shades > 0) and shades or nil
  if ns.Map_PaintQuestPins then ns.Map_PaintQuestPins() end
end

function ns.Map_QuestPinsForTest() return M.questPins, M.questShades end

-- Pin look per kind (lesson 58: every pin says what it is and where its
-- position comes from). 0.3.40 labeled every non-turn-in pin "Pickup",
-- including Find-window spawns.
ns.MAP_QPIN_KINDS = {
  pickup = { title = "Pickup", size = 16, r = 0.25, g = 0.85, b = 0.35, text = true },
  turnin = { title = "Turn-in", size = 16, r = 0.95, g = 0.75, b = 0.15, text = true },
  obj = { title = "Objective", size = 9, r = 0.95, g = 0.35, b = 0.25, text = false },
  find = { title = "Search result", size = 10, r = 0.35, g = 0.70, b = 1.00, text = false },
}
ns.MAP_QSHADE_COLORS = {
  obj = { 0.95, 0.35, 0.25, 0.22 },
  find = { 0.35, 0.70, 1.00, 0.22 },
}
local SHADE_MASK = "Interface\\CharacterFrame\\TempPortraitAlphaMask"

function ns.Map_QuestPinLook(kind)
  return ns.MAP_QPIN_KINDS[kind] or ns.MAP_QPIN_KINDS.pickup
end

local function paintQuestShades(fit)
  if not M.canvas then return end
  if not M.qShades then M.qShades = {} end
  local list = {}
  if type(M.questShades) == "table" and not M.artEntry then
    if ns.QS and ns.QS.ShadesForMap then
      list = ns.QS.ShadesForMap(M.questShades, M.mapID)
    else
      for i = 1, #M.questShades do
        local sh = M.questShades[i]
        if not sh.mapID or not M.mapID or sh.mapID == M.mapID then list[#list + 1] = sh end
      end
    end
  end
  if #list > 0 and not M.qShadeLayer then
    local layer = CreateFrame("Frame", nil, M.canvas)
    layer:SetAllPoints(M.canvas)
    layer:SetFrameLevel((M.canvas.GetFrameLevel and M.canvas:GetFrameLevel() or 1) + 6)
    if layer.EnableMouse then layer:EnableMouse(false) end
    M.qShadeLayer = layer
  end
  local w, h = fit.w or 0, fit.h or 0
  for i = 1, math.max(#list, #M.qShades) do
    local tex = M.qShades[i]
    local sh = list[i]
    if not tex and sh then
      tex = M.qShadeLayer:CreateTexture(nil, "ARTWORK")
      if M.qShadeLayer.CreateMaskTexture and tex.AddMaskTexture then
        local ok, mask = pcall(M.qShadeLayer.CreateMaskTexture, M.qShadeLayer)
        if ok and mask then
          if mask.SetTexture then pcall(mask.SetTexture, mask, SHADE_MASK) end
          if mask.SetAllPoints then pcall(mask.SetAllPoints, mask, tex) end
          pcall(tex.AddMaskTexture, tex, mask)
        end
      end
      M.qShades[i] = tex
    end
    if tex then
      if sh and w > 0 and h > 0 then
        local px, py = percentToCanvas(sh.x, sh.y)
        local sw = math.max(6, (sh.rx or 2) * 2 / 100 * w)
        local shh = math.max(6, (sh.ry or 2) * 2 / 100 * h)
        local c = ns.MAP_QSHADE_COLORS[sh.kind or "obj"] or ns.MAP_QSHADE_COLORS.obj
        fillColor(tex, c[1], c[2], c[3], c[4])
        tex:ClearAllPoints()
        tex:SetPoint("CENTER", M.canvas, "TOPLEFT", px, -py)
        tex:SetWidth(sw)
        tex:SetHeight(shh)
        tex:Show()
      else
        tex:Hide()
      end
    end
  end
  M.qShadeShown = #list
end

function ns.Map_QuestShadesShown()
  local n = 0
  for _, t in ipairs(M.qShades or {}) do if t:IsShown() then n = n + 1 end end
  return n
end

-- 0.3.39: trainer pins for the Professions tab. Same style as quest pins
-- (addon canvas only; no C_Map.SetUserWaypoint / C_SuperTrack).
function ns.Map_SetProfPins(pins)
  M.profPins = (type(pins) == "table" and #pins > 0) and pins or nil
  if ns.Map_PaintProfPins then ns.Map_PaintProfPins() end
end

function ns.Map_PaintProfPins()
  if not M.canvas then return end
  if not M.pPins then M.pPins = {} end
  local pins = M.profPins
  local vis = {}
  if type(pins) == "table" then
    for i = 1, #pins do
      local p = pins[i]
      if type(p) == "table" and p.x and p.y then
        if (not M.artEntry) and (not p.mapID or not M.mapID or p.mapID == M.mapID) then
          vis[#vis + 1] = p
        end
      end
    end
  end
  local fit = currentFit()
  local w, h = fit.w, fit.h
  for i = 1, math.max(#vis, #M.pPins) do
    local btn = M.pPins[i]
    if not btn then
      btn = CreateFrame("Button", nil, M.canvas)
      btn:SetWidth(12)
      btn:SetHeight(12)
      btn:SetFrameLevel((M.canvas.GetFrameLevel and M.canvas:GetFrameLevel() or 1) + 8)
      btn:EnableMouse(true)
      local tex = btn:CreateTexture(nil, "OVERLAY")
      tex:SetAllPoints(btn)
      fillColor(tex, 0.45, 0.85, 0.35, 0.95)
      btn.fpnTex = tex
      local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("BOTTOM", btn, "TOP", 0, 1)
      btn.fpnLabel = fs
      btn:SetScript("OnEnter", function(self)
        if not self.fpnPin or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetText then GameTooltip:SetText(self.fpnPin.name or "Trainer") end
        GameTooltip:Show()
      end)
      btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
      end)
      attachZoomWheel(btn)
      M.pPins[i] = btn
    end
    local pin = vis[i]
    if pin and w > 0 and h > 0 then
      local px, py = percentToCanvas(pin.x, pin.y)
      btn.fpnPin = pin
      if btn.fpnLabel and btn.fpnLabel.SetText then
        btn.fpnLabel:SetText(pin.name or "Trainer")
      end
      btn:ClearAllPoints()
      btn:SetPoint("CENTER", M.canvas, "TOPLEFT", px, -py)
      btn:Show()
    else
      btn.fpnPin = nil
      btn:Hide()
    end
  end
end

function ns.Map_PaintQuestPins()
  if not M.canvas then return end
  if not M.qPins then M.qPins = {} end
  paintQuestShades(currentFit())
  local pins = M.questPins
  -- Only draw pins that belong on the map currently shown.
  local vis = {}
  if type(pins) == "table" then
    for i = 1, #pins do
      local p = pins[i]
      if type(p) == "table" and p.x and p.y then
        -- Art-only dungeon pictures have no coordinates: no quest pins.
        if not M.artEntry and (not p.mapID or not M.mapID or p.mapID == M.mapID) then
          vis[#vis + 1] = p
        end
      end
    end
  end
  local fit = currentFit()
  local w, h = fit.w, fit.h
  for i = 1, math.max(#vis, #M.qPins) do
    local btn = M.qPins[i]
    if not btn then
      btn = CreateFrame("Frame", nil, M.canvas)
      btn:SetWidth(16)
      btn:SetHeight(16)
      btn:SetFrameLevel((M.canvas.GetFrameLevel and M.canvas:GetFrameLevel() or 1) + 8)
      btn:EnableMouse(true)
      local tex = btn:CreateTexture(nil, "OVERLAY")
      tex:SetAllPoints(btn)
      btn.fpnTex = tex
      local fs = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("BOTTOM", btn, "TOP", 0, 1)
      btn.fpnLabel = fs
      btn:SetScript("OnEnter", function(self)
        if not self.fpnQPin or not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        local pin = self.fpnQPin
        local look = ns.Map_QuestPinLook(pin.kind)
        local title = look.title
        if pin.kind == "find" and pin.what then title = title .. " (" .. pin.what .. ")" end
        if GameTooltip.SetText then GameTooltip:SetText(title) end
        if GameTooltip.AddLine then
          GameTooltip:AddLine(pin.label or "", 1, 1, 1)
          GameTooltip:AddLine(ns.formatCoords(pin.x, pin.y) or "", 0.7, 0.7, 0.7)
          if pin.source then GameTooltip:AddLine("Position: " .. pin.source, 0.6, 0.6, 0.6) end
        end
        GameTooltip:Show()
      end)
      btn:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
      end)
      attachZoomWheel(btn)
      M.qPins[i] = btn
    end
    local pin = vis[i]
    if pin and w > 0 and h > 0 then
      local px, py = percentToCanvas(pin.x, pin.y)
      btn.fpnQPin = pin
      btn:ClearAllPoints()
      btn:SetPoint("CENTER", M.canvas, "TOPLEFT", px, -py)
      local look = ns.Map_QuestPinLook(pin.kind)
      fillColor(btn.fpnTex, look.r, look.g, look.b, 1)
      if btn.fpnSize ~= look.size then
        btn.fpnSize = look.size
        btn:SetWidth(look.size)
        btn:SetHeight(look.size)
      end
      if btn.fpnLabel then btn.fpnLabel:SetText(look.text and look.title or "") end
      btn:Show()
    else
      btn.fpnQPin = nil
      btn:Hide()
    end
  end
end

-- 0.3.35 Mining tab: the ore route on the Notes Map (one map, not a second
-- one). Session-only: never written to db.pins. Drawn only when the map
-- shows the route's zone (never on a dungeon picture).
local MINING_NODE_CAP = 400

local function veinFillColors(n)
  if type(n) == "table" and n.playerConfirmed then
    return 0.95, 0.70, 0.15, 1, 0.90, 0.45, 0.12, 1, 8
  end
  if type(n) == "table" and n.unconfirmed then
    -- Hollow gray ring: visually distinct from confirmed orange fills.
    return 0.62, 0.62, 0.68, 1, 0.10, 0.10, 0.12, 0.9, 9
  end
  return 0.90, 0.35, 0.12, 1, 0.90, 0.35, 0.12, 1, 7
end

-- A merged rock keeps each ore's own pin in node.parts. Marks must use
-- those names and coordinates; the combined display name is not a key.
local function markVeinFromMenu(n, zone, state)
  if type(n) ~= "table" or type(ns.Mining_SetVeinMark) ~= "function" then
    return
  end
  local mapID = n.mapID or zone
  if type(n.parts) == "table" and #n.parts > 0 then
    for i = 1, #n.parts do
      local part = n.parts[i]
      if type(part) == "table" then
        local silent = i < #n.parts
        ns.Mining_SetVeinMark(part.name, mapID, part.x, part.y, state, "menu", silent)
      end
    end
    return
  end
  ns.Mining_SetVeinMark(n.name, mapID, n.x, n.y, state, "menu")
end

local function ensureVeinMenu()
  if M.veinMenu then
    return M.veinMenu
  end
  local parent = M.panel or M.canvas or _G.UIParent
  local menu = CreateFrame("Frame", "ForeverPriceNotesVeinMenu", parent)
  menu:SetWidth(168)
  menu:SetHeight(62)
  menu:SetFrameStrata("TOOLTIP")
  menu:EnableMouse(true)
  if menu.SetClampedToScreen then
    menu:SetClampedToScreen(true)
  end
  menu:Hide()
  local bg = menu:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(menu)
  fillColor(bg, 0.08, 0.08, 0.1, 0.98)
  local function row(label, y, state)
    local b = CreateFrame("Button", nil, menu)
    b:SetHeight(18)
    b:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, y)
    b:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, y)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", b, "LEFT", 4, 0)
    fs:SetText(label)
    if b.SetText then b:SetText(label) end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    fillColor(hl, 1, 1, 1, 0.12)
    b:SetScript("OnClick", function()
      local n = menu.fpnNode
      local zone = menu.fpnZone
      menu:Hide()
      markVeinFromMenu(n, zone, state)
    end)
    return b
  end
  row("Mark confirmed", -4, "confirmed")
  row("Not here (hide)", -22, "hidden")
  row("Reset", -40, "reset")
  M.veinMenu = menu
  return menu
end

-- Numbered-stop right-click: keep the vein mark rows, plus 0.19.2
-- "Block leg to next stop" and (when N > 0) clear blocked legs.
-- Height grows with the visible rows so labels never overlap or clip.
local STOP_MENU_ROW_H = 18
local STOP_MENU_PAD = 4

local function stopMenuLabelClear(n)
  return "Clear blocked legs in this zone (" .. tostring(n) .. ")"
end

local function ensureStopMenu()
  if M.stopMenu then
    return M.stopMenu
  end
  local parent = M.panel or M.canvas or _G.UIParent
  local menu = CreateFrame("Frame", "ForeverPriceNotesStopMenu", parent)
  menu:SetWidth(260)
  menu:SetHeight(80)
  menu:SetFrameStrata("TOOLTIP")
  menu:EnableMouse(true)
  if menu.SetClampedToScreen then
    menu:SetClampedToScreen(true)
  end
  menu:Hide()
  local bg = menu:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(menu)
  fillColor(bg, 0.08, 0.08, 0.1, 0.98)
  local function makeRow()
    local b = CreateFrame("Button", nil, menu)
    b:SetHeight(STOP_MENU_ROW_H)
    local fs = b:CreateFontString(nil, "OVERLAY")
    fontObject(fs, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", b, "LEFT", 4, 0)
    fs:SetPoint("RIGHT", b, "RIGHT", -4, 0)
    if fs.SetWordWrap then fs:SetWordWrap(false) end
    b.fpnText = fs
    if b.SetText then
      function b:SetLabel(label)
        self.fpnText:SetText(label or "")
        self:SetText(label or "")
      end
    else
      function b:SetLabel(label)
        self.fpnText:SetText(label or "")
      end
    end
    local hl = b:CreateTexture(nil, "HIGHLIGHT")
    hl:SetAllPoints(b)
    fillColor(hl, 1, 1, 1, 0.12)
    return b
  end
  menu.fpnRows = {}
  for i = 1, 5 do
    menu.fpnRows[i] = makeRow()
  end
  M.stopMenu = menu
  return menu
end

local function layoutStopMenu(menu, labels)
  local n = #labels
  local h = STOP_MENU_PAD + n * STOP_MENU_ROW_H + STOP_MENU_PAD
  menu:SetHeight(h)
  for i = 1, #menu.fpnRows do
    local b = menu.fpnRows[i]
    if i <= n then
      local y = -(STOP_MENU_PAD + (i - 1) * STOP_MENU_ROW_H)
      if b.ClearAllPoints then b:ClearAllPoints() end
      b:SetPoint("TOPLEFT", menu, "TOPLEFT", 4, y)
      b:SetPoint("TOPRIGHT", menu, "TOPRIGHT", -4, y)
      b:SetLabel(labels[i])
      b:Show()
    else
      b:Hide()
    end
  end
end

function ns.Map_ShowStopMenu(btn)
  if not btn then return end
  hidePinMenu()
  local route = M.miningRoute
  local zone = (route and route.zone) or btn.fpnZone
  local nBlocked = 0
  if type(ns.Mining_BlockedLegCount) == "function" then
    nBlocked = ns.Mining_BlockedLegCount(zone) or 0
  end
  local labels = {}
  local actions = {}
  if btn.fpnNode then
    labels[#labels + 1] = "Mark confirmed"
    actions[#actions + 1] = "confirmed"
    labels[#labels + 1] = "Not here (hide)"
    actions[#actions + 1] = "hidden"
    labels[#labels + 1] = "Reset"
    actions[#actions + 1] = "reset"
  end
  local presetRoad = type(route) == "table" and type(route.hyjalPreset) == "string"
  if not presetRoad then
    labels[#labels + 1] = "Block leg to next stop"
    actions[#actions + 1] = "block"
  end
  if nBlocked > 0 then
    labels[#labels + 1] = stopMenuLabelClear(nBlocked)
    actions[#actions + 1] = "clear"
  end
  if #labels == 0 then
    return
  end
  local menu = ensureStopMenu()
  layoutStopMenu(menu, labels)
  menu.fpnNode = btn.fpnNode
  menu.fpnZone = zone
  menu.fpnStopIndex = btn.fpnStopIndex
  for i = 1, #menu.fpnRows do
    local b = menu.fpnRows[i]
    local action = actions[i]
    b:SetScript("OnClick", function()
      menu:Hide()
      if action == "block" then
        if type(ns.Mining_BlockLegToNext) == "function" then
          ns.Mining_BlockLegToNext(menu.fpnStopIndex, menu.fpnZone)
        end
        return
      end
      if action == "clear" then
        if type(ns.Mining_ClearBlockedLegs) == "function" then
          ns.Mining_ClearBlockedLegs(menu.fpnZone)
        end
        return
      end
      markVeinFromMenu(menu.fpnNode, menu.fpnZone, action)
    end)
  end
  if menu.ClearAllPoints then menu:ClearAllPoints() end
  menu:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2)
  menu:Show()
  if ns.RaiseMenu then ns.RaiseMenu(menu) end
end

function ns.Map_ShowVeinMenu(btn)
  if not btn or not btn.fpnNode then return end
  hidePinMenu()
  local menu = ensureVeinMenu()
  menu.fpnNode = btn.fpnNode
  menu.fpnZone = btn.fpnZone
  if menu.ClearAllPoints then menu:ClearAllPoints() end
  menu:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -2)
  menu:Show()
  if ns.RaiseMenu then ns.RaiseMenu(menu) end
end

function ns.Map_SetMiningRoute(route, on)
  if on == false or type(route) ~= "table" then
    M.miningRoute = nil
  else
    M.miningRoute = route
  end
  if ns.Map_PaintMining then ns.Map_PaintMining() end
end

function ns.Map_MiningShown()
  local out = { nodes = 0, stops = 0, lines = 0, unconfirmed = 0, confirmed = 0 }
  for _, t in ipairs(M.mNodes or {}) do
    if t:IsShown() then
      out.nodes = out.nodes + 1
      if t.fpnNode and t.fpnNode.unconfirmed then
        out.unconfirmed = out.unconfirmed + 1
      else
        out.confirmed = out.confirmed + 1
      end
    end
  end
  for _, b in ipairs(M.mStops or {}) do if b:IsShown() then out.stops = out.stops + 1 end end
  for _, l in ipairs(M.mLines or {}) do if l:IsShown() then out.lines = out.lines + 1 end end
  return out
end

local function acquireVeinPin(i)
  local t = M.mNodes[i]
  -- 0.3.38: pins are Buttons (tooltips + right-click). Replace a leftover texture.
  if t and not t.RegisterForClicks then
    t:Hide()
    t = nil
  end
  if not t then
    t = CreateFrame("Button", nil, M.canvas)
    t:SetWidth(9)
    t:SetHeight(9)
    t:SetFrameLevel((M.canvas.GetFrameLevel and M.canvas:GetFrameLevel() or 1) + 5)
    t:RegisterForClicks("RightButtonUp")
    t:EnableMouse(true)
    local border = t:CreateTexture(nil, "ARTWORK")
    border:SetAllPoints(t)
    t.fpnBorder = border
    local fill = t:CreateTexture(nil, "ARTWORK")
    fill:SetPoint("TOPLEFT", t, "TOPLEFT", 2, -2)
    fill:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -2, 2)
    t.fpnFill = fill
    t:SetScript("OnEnter", function(self)
      if not self.fpnNode or not GameTooltip then return end
      GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
      local L = ns.MiningLogic
      local tip = L and L.VeinTooltip and L.VeinTooltip(self.fpnNode)
      if type(tip) ~= "string" or tip == "" then
        if self.fpnNode.unconfirmed then
          tip = (self.fpnNode.name or "Vein") .. "\nUnconfirmed (1 source)"
        else
          tip = self.fpnNode.name or "Vein"
        end
      end
      if type(tip) == "string" then
        -- Multi-line: first line title, rest body
        local title, rest = tip:match("^(.-)\n(.*)$")
        if title then
          if GameTooltip.SetText then GameTooltip:SetText(title) end
          if GameTooltip.AddLine then
            for line in rest:gmatch("[^\n]+") do
              GameTooltip:AddLine(line, 0.85, 0.85, 0.85, true)
            end
          end
        else
          if GameTooltip.SetText then GameTooltip:SetText(tip) end
        end
        if GameTooltip.AddLine then
          GameTooltip:AddLine("Right-click: mark confirmed, hide, or reset", 0.8, 0.8, 0.8)
        end
      end
      GameTooltip:Show()
    end)
    t:SetScript("OnLeave", function()
      if GameTooltip then GameTooltip:Hide() end
    end)
    t:SetScript("OnClick", function(self, button)
      button = safe(button)
      if button == "RightButton" then
        ns.Map_ShowVeinMenu(self)
      end
    end)
    attachZoomWheel(t)
    M.mNodes[i] = t
  end
  return t
end

function ns.Map_PaintMining()
  if not M.canvas then return end
  M.mNodes = M.mNodes or {}
  M.mStops = M.mStops or {}
  M.mLines = M.mLines or {}
  local route = M.miningRoute
  local fit = currentFit()
  local ok = type(route) == "table" and not M.artEntry and M.mapID ~= nil and route.zone == M.mapID
    and (fit.w or 0) > 0 and (fit.h or 0) > 0
  local nodes = ok and route.nodes or {}
  local nShown = 0
  for i = 1, math.min(#nodes, MINING_NODE_CAP) do
    local n = nodes[i]
    if type(n) == "table" and type(n.x) == "number" and type(n.y) == "number" then
      nShown = nShown + 1
      local t = acquireVeinPin(nShown)
      local br, bg, bb, ba, fr, fg, fb, fa, size = veinFillColors(n)
      t:SetWidth(size)
      t:SetHeight(size)
      if n.unconfirmed and not n.playerConfirmed then
        t.fpnFill:ClearAllPoints()
        t.fpnFill:SetPoint("TOPLEFT", t, "TOPLEFT", 2, -2)
        t.fpnFill:SetPoint("BOTTOMRIGHT", t, "BOTTOMRIGHT", -2, 2)
      else
        t.fpnFill:ClearAllPoints()
        t.fpnFill:SetAllPoints(t)
      end
      fillColor(t.fpnBorder, br, bg, bb, ba)
      fillColor(t.fpnFill, fr, fg, fb, fa)
      local px, py = percentToCanvas(n.x, n.y)
      t:ClearAllPoints()
      t:SetPoint("CENTER", M.canvas, "TOPLEFT", px, -py)
      t.fpnNode = n
      t.fpnZone = route.zone
      t:Show()
    end
  end
  for i = nShown + 1, #M.mNodes do M.mNodes[i]:Hide() end
  local pts = {}
  if ok and type(route.order) == "table" and type(route.clusters) == "table" then
    for i = 1, #route.order do
      local c = route.clusters[route.order[i]]
      if type(c) == "table" and type(c.x) == "number" then
        local px, py = percentToCanvas(c.x, c.y)
        pts[#pts + 1] = { x = px, y = py, i = i, cluster = c }
      end
    end
  end
  local stopLabels = ns.MiningLogic and ns.MiningLogic.CombinedStopLabels and ns.MiningLogic.CombinedStopLabels(route)
  for i = 1, #pts do
    local b = M.mStops[i]
    if not b then
      b = CreateFrame("Button", nil, M.canvas)
      b:SetWidth(14)
      b:SetHeight(14)
      b:SetFrameLevel((M.canvas.GetFrameLevel and M.canvas:GetFrameLevel() or 1) + 6)
      b:RegisterForClicks("RightButtonUp")
      b:EnableMouse(true)
      local tex = b:CreateTexture(nil, "ARTWORK")
      tex:SetAllPoints(b)
      fillColor(tex, 0.16, 0.12, 0.05, 0.9)
      local fs = b:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
      fs:SetPoint("CENTER", b, "CENTER", 0, 0)
      if fs.SetTextColor then fs:SetTextColor(1, 0.77, 0.31) end
      b.fpnIndex = fs
      b:SetScript("OnEnter", function(self)
        if not GameTooltip then return end
        GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
        if GameTooltip.SetText then
          GameTooltip:SetText("Stop " .. tostring(self.fpnStopLabel or self.fpnStopIndex or ""))
        end
        if GameTooltip.AddLine then
          local route = M.miningRoute
          local L = ns.MiningLogic
          local breakdown = L and L.StopOreBreakdown and route and L.StopOreBreakdown(self.fpnCluster, route.nodes)
          if type(breakdown) == "string" and breakdown ~= "" then
            GameTooltip:AddLine(breakdown, 0.9, 0.89, 0.82, true)
          end
          local tip = "Right-click: mark a vein, block the leg to the next stop, or clear blocked legs"
          if type(route) == "table" and type(route.hyjalPreset) == "string" then
            local nBlocked = 0
            if type(ns.Mining_BlockedLegCount) == "function" then
              nBlocked = ns.Mining_BlockedLegCount(route.zone) or 0
            end
            if nBlocked > 0 then
              tip = "Right-click: clear blocked legs"
            else
              tip = nil
            end
          end
          if tip then
            GameTooltip:AddLine(tip, 0.8, 0.8, 0.8, true)
          end
        end
        GameTooltip:Show()
      end)
      b:SetScript("OnLeave", function()
        if GameTooltip then GameTooltip:Hide() end
      end)
      b:SetScript("OnClick", function(self, button)
        button = safe(button)
        if button ~= "RightButton" then return end
        local c = self.fpnCluster
        local route = M.miningRoute
        local nodes = route and route.nodes or {}
        local pick
        if type(c) == "table" and type(c.members) == "table" then
          for m = 1, #c.members do
            local nd = nodes[c.members[m]]
            if type(nd) == "table" and nd.unconfirmed and not nd.playerConfirmed then
              pick = nd
              break
            end
          end
          if not pick then
            local mid = c.members[1]
            pick = type(mid) == "number" and nodes[mid] or nil
          end
        end
        self.fpnNode = type(pick) == "table" and pick or nil
        self.fpnZone = route and route.zone
        ns.Map_ShowStopMenu(self)
      end)
      attachZoomWheel(b)
      M.mStops[i] = b
    end
    b:ClearAllPoints()
    b:SetPoint("CENTER", M.canvas, "TOPLEFT", pts[i].x, -pts[i].y)
    local label = stopLabels and stopLabels[pts[i].i] or (not stopLabels and tostring(pts[i].i) or nil)
    if not label then
      b:Hide()
    else
      b.fpnIndex:SetText(label)
      b.fpnStopIndex = pts[i].i
      b.fpnStopLabel = label
      b.fpnCluster = pts[i].cluster
      b:SetWidth(math.max(14, 6 * #label + 6))
      b:SetHeight(14)
      b:Show()
    end
  end
  for i = #pts + 1, #M.mStops do M.mStops[i]:Hide() end
  local nl = 0
  if #pts >= 2 and M.canvas.CreateLine then
    local lastSeg = route.open and (#pts - 1) or #pts
    for i = 1, lastSeg do
      local a, b = pts[i], pts[(i == #pts) and 1 or (i + 1)]
      nl = nl + 1
      local line = M.mLines[nl]
      if not line then
        line = M.canvas:CreateLine(nil, "OVERLAY")
        if line.SetColorTexture then
          line:SetColorTexture(1, 0.77, 0.31, 0.9)
        end
        if line.SetThickness then line:SetThickness(2) end
        M.mLines[nl] = line
      end
      if line.SetStartPoint then
        line:SetStartPoint("TOPLEFT", M.canvas, a.x, -a.y)
        line:SetEndPoint("TOPLEFT", M.canvas, b.x, -b.y)
      end
      line:Show()
    end
  end
  for i = nl + 1, #M.mLines do M.mLines[i]:Hide() end
end

-- "Show on map" on the Mining tab, and opening the tab with the map on:
-- show the route's zone without changing the saved last map.
function ns.Map_ShowMiningZone(zone)
  if not zone then
    local route = M.miningRoute
    zone = route and route.zone
  end
  if not zone then return false end
  if not M.visible then ns.Map_SetVisible(true) end
  if M.mapID ~= zone or M.artEntry then
    M.artEntry = nil
    setCanvasMap(zone, true)
  end
  ns.Map_PaintMining()
  return true
end

-- 0.3.35 pins on dungeon floor maps. Two sources, two looks:
--   journal: Blizzard's Dungeon Journal (MapDungeonBosses.lua), a gold
--            square with a dark center; a note under the map says so.
--   private: private-server spawn data (CMaNGOS classic-db 1.12,
--            MapDungeonPrivate.lua): bosses the Journal does not cover and
--            quest mob/object pins. A purple square with a white center;
--            every tooltip says "Private server data" and a small legend
--            shows whenever one is on screen.
-- Names only on hover; IDs are never shown. Read-only: no clicks.
ns.MAP_PIN_STYLE = {
  journal = { fill = { 1, 0.82, 0, 1 }, center = { 0.15, 0.1, 0, 1 }, size = 12 },
  private = { fill = { 0.72, 0.36, 1, 1 }, center = { 1, 1, 1, 1 }, size = 12, questSize = 9 },
}
ns.MAP_PRIVATE_PIN_TIP = "Private server data"
ns.MAP_PRIVATE_PIN_LEGEND = "Private server data"
ns.MAP_DUNGEON_PRIVATE_PINS = ns.MAP_DUNGEON_PRIVATE_PINS or {}
ns.MAP_DUNGEON_QUEST_PIN_CAP = 120

-- Boss pins for one floor ui: journal first, then private. Pure.
function ns.MapDungeon_PinsFor(ui)
  local out = {}
  local j = ui and ns.MAP_DUNGEON_BOSSES and ns.MAP_DUNGEON_BOSSES[ui]
  for i = 1, #(j or {}) do
    out[#out + 1] = { name = j[i].name, x = j[i].x, y = j[i].y, source = "journal", kind = "boss" }
  end
  local p = ui and ns.MAP_DUNGEON_PRIVATE_PINS and ns.MAP_DUNGEON_PRIVATE_PINS[ui]
  for i = 1, #(p or {}) do
    out[#out + 1] = { name = p[i].name, x = p[i].x, y = p[i].y, spawns = p[i].spawns, source = "private", kind = "boss" }
  end
  return out
end

-- Quest mob/object pins for one floor ui (private-server spawn data only).
-- QuestWorld.lua plans them from the quest log; none when its data is not
-- loaded or its map layers are off.
function ns.MapDungeon_QuestPinsFor(ui)
  local out = {}
  if not ui or not ns.QWUI_DungeonPins then return out end
  local ok, pins = pcall(ns.QWUI_DungeonPins, ui)
  if not ok or type(pins) ~= "table" then return out end
  for i = 1, math.min(#pins, ns.MAP_DUNGEON_QUEST_PIN_CAP) do
    local p = pins[i]
    if type(p) == "table" and type(p.x) == "number" and type(p.y) == "number" then
      out[#out + 1] = { name = p.name, x = p.x, y = p.y, source = "private", kind = "quest",
        questKind = p.kind, questTitle = p.questTitle, label = p.label }
    end
  end
  return out
end

local function bossNote()
  if M.bossNote or not M.canvas then return M.bossNote end
  local f = CreateFrame("Frame", "ForeverPriceNotesBossNote", M.canvas)
  f:SetFrameLevel((M.canvas.GetFrameLevel and M.canvas:GetFrameLevel() or 1) + 6)
  f:EnableMouse(false)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fillColor(bg, 0, 0, 0, 0.6)
  local fs = f:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontHighlightSmall")
  fs:SetPoint("TOPLEFT", f, "TOPLEFT", 4, -2)
  fs:SetPoint("TOPRIGHT", f, "TOPRIGHT", -4, -2)
  fs:SetJustifyH("LEFT")
  if fs.SetJustifyV then fs:SetJustifyV("TOP") end
  if fs.SetWordWrap then fs:SetWordWrap(true) end
  f.fpnText = fs
  f:Hide()
  M.bossNote = f
  return f
end

-- Small legend for private-server pins: a swatch in the private pin style
-- and the words "Private server data", in the bottom-right corner.
local LEGEND_H = 16
local function privateLegend()
  if M.privLegend or not M.canvas then return M.privLegend end
  local f = CreateFrame("Frame", "ForeverPriceNotesPrivateLegend", M.canvas)
  f:SetFrameLevel((M.canvas.GetFrameLevel and M.canvas:GetFrameLevel() or 1) + 7)
  f:EnableMouse(false)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fillColor(bg, 0, 0, 0, 0.6)
  local st = ns.MAP_PIN_STYLE.private
  local sw = f:CreateTexture(nil, "ARTWORK")
  sw:SetWidth(8)
  sw:SetHeight(8)
  sw:SetPoint("LEFT", f, "LEFT", 4, 0)
  fillColor(sw, st.fill[1], st.fill[2], st.fill[3], st.fill[4])
  local dot = f:CreateTexture(nil, "OVERLAY")
  dot:SetWidth(2)
  dot:SetHeight(2)
  dot:SetPoint("CENTER", sw, "CENTER", 0, 0)
  fillColor(dot, st.center[1], st.center[2], st.center[3], st.center[4])
  local fs = f:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontHighlightSmall")
  fs:SetPoint("LEFT", sw, "RIGHT", 4, 0)
  fs:SetJustifyH("LEFT")
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  fs:SetText(ns.MAP_PRIVATE_PIN_LEGEND)
  f.fpnText = fs
  f.fpnSwatch = sw
  f.fpnDot = dot
  f:Hide()
  M.privLegend = f
  return f
end

-- Greedy word wrap at a safe 6.2 px per character (small font), so the
-- note strip is tall enough before the client reports the real height.
function ns.Map_WrapLineCount(text, width)
  width = math.max(40, tonumber(width) or 0)
  local n, cur = 1, 0
  for word in tostring(text or ""):gmatch("%S+") do
    local ww = #word * 6.2
    if cur == 0 then
      cur = ww
    elseif cur + 6.2 + ww <= width then
      cur = cur + 6.2 + ww
    else
      n = n + 1
      cur = ww
    end
    while cur > width do n = n + 1; cur = cur - width end
  end
  return n
end

local QUEST_LINE = { obj = "Quest: ", turnin = "Turn in: ", avail = "Quest available: " }

local function pinEnter(self)
  local pin = self.fpnBoss
  if not pin or not GameTooltip then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  GameTooltip:SetText(pin.name or (pin.kind == "quest" and "Quest target" or "Boss"), 1, 0.82, 0)
  if pin.kind == "quest" then
    if pin.questTitle then
      GameTooltip:AddLine((QUEST_LINE[pin.questKind] or "Quest: ") .. pin.questTitle, 1, 1, 1, true)
    end
    if pin.label and pin.label ~= pin.name and pin.questKind == "obj" then
      GameTooltip:AddLine(pin.label, 0.8, 0.8, 0.8, true)
    end
  elseif pin.source == "private" and (pin.spawns or 1) > 1 then
    GameTooltip:AddLine("One of " .. pin.spawns .. " spawn points", 0.8, 0.8, 0.8, true)
  end
  -- 0.3.42: this boss's rare / epic drops (only when the drop lists are
  -- already loaded: a tooltip never loads data, lesson 7).
  if pin.kind == "boss" and ns.RW and ns.RW.IsLoaded() then
    local inst = ns.Map_CurrentInstance()
    local d = inst and ns.RW.Drops(inst)
    if d then
      for _, b in ipairs(d.bosses or {}) do
        if ns.RW.Fold(b[1]) == ns.RW.Fold(pin.name) then
          local ids = b[2] or {}
          local pc = b[3] or {}
          for i = 1, math.min(5, #ids) do
            -- 0.3.43: drop chance from the one data store (already loaded; never loads here)
            local ch = ns.RW.ChanceText((tonumber(pc[i]) or 0) / 10)
            GameTooltip:AddLine("  " .. ns.RW.ColoredName(ids[i]) .. (ch and ("  |cffaaaaaa" .. ch .. "|r") or ""))
          end
          if #ids > 5 then GameTooltip:AddLine("  +" .. (#ids - 5) .. " more: click Loot above the map", 0.7, 0.7, 0.7) end
          break
        end
      end
    end
  end
  if pin.kind == "boss" and ns.RaidNotReleased then
    local nr = ns.RaidNotReleased(ns.Map_CurrentInstance())
    if nr then GameTooltip:AddLine(nr.long, 1, 0.5, 0.25, true) end
  end
  if pin.source == "private" then
    GameTooltip:AddLine(ns.MAP_PRIVATE_PIN_TIP, 0.85, 0.6, 1, true)
  else
    GameTooltip:AddLine(ns.MAP_DUNGEON_BOSS_NOTE or "Boss position from Blizzard's Dungeon Journal; not checked in game.", 0.8, 0.8, 0.8, true)
  end
  GameTooltip:Show()
end

function ns.Map_PaintBossPins()
  if not M.canvas then return end
  M.bPins = M.bPins or {}
  local e = M.artEntry
  local floor = e and e.row and e.row.floors and e.row.floors[e.index or 1]
  local pins = (floor and floor.crop and floor.ui) and ns.MapDungeon_PinsFor(floor.ui) or {}
  if floor and floor.crop and floor.ui then
    local q = ns.MapDungeon_QuestPinsFor(floor.ui)
    for i = 1, #q do pins[#pins + 1] = q[i] end
  end
  local fit = currentFit()
  local ok = (fit.w or 0) > 0 and (fit.h or 0) > 0
  local shown, hasJournal, hasPrivate = 0, false, false
  for i = 1, #pins do
    local p = pins[i]
    if ok and type(p.x) == "number" and type(p.y) == "number" then
      shown = shown + 1
      local b = M.bPins[shown]
      if not b then
        b = CreateFrame("Frame", nil, M.canvas)
        b:SetFrameLevel((M.canvas.GetFrameLevel and M.canvas:GetFrameLevel() or 1) + 8)
        b:EnableMouse(true)
        local fill = b:CreateTexture(nil, "ARTWORK")
        fill:SetAllPoints(b)
        b.fpnFill = fill
        local center = b:CreateTexture(nil, "OVERLAY")
        center:SetPoint("CENTER", b, "CENTER", 0, 0)
        center:SetWidth(4)
        center:SetHeight(4)
        b.fpnCenter = center
        b:SetScript("OnEnter", pinEnter)
        b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
        attachZoomWheel(b)
        M.bPins[shown] = b
      end
      local src = (p.source == "private") and "private" or "journal"
      local st = ns.MAP_PIN_STYLE[src]
      local size = (p.kind == "quest" and st.questSize) or st.size
      b.fpnBoss = p
      b.fpnSource = src
      b:SetWidth(size)
      b:SetHeight(size)
      fillColor(b.fpnFill, st.fill[1], st.fill[2], st.fill[3], st.fill[4])
      fillColor(b.fpnCenter, st.center[1], st.center[2], st.center[3], st.center[4])
      local px, py = percentToCanvas(p.x, p.y)
      b:ClearAllPoints()
      b:SetPoint("CENTER", M.canvas, "TOPLEFT", px, -py)
      b:Show()
      if src == "private" then hasPrivate = true else hasJournal = true end
    end
  end
  for i = shown + 1, #M.bPins do
    M.bPins[i].fpnBoss = nil
    M.bPins[i]:Hide()
  end
  local note = bossNote()
  local noteH = 0
  if note then
    if hasJournal then
      local text = ns.MAP_DUNGEON_BOSS_NOTE
      note.fpnText:SetText(text)
      local cw = tonumber(safe(M.canvas:GetWidth())) or 0
      local nl = ns.Map_WrapLineCount(text, cw - 8)
      note:ClearAllPoints()
      note:SetPoint("BOTTOMLEFT", M.canvas, "BOTTOMLEFT", 0, 0)
      note:SetPoint("BOTTOMRIGHT", M.canvas, "BOTTOMRIGHT", 0, 0)
      local hgt = nl * 12 + 6
      local sh = note.fpnText.GetStringHeight and tonumber(safe(note.fpnText:GetStringHeight())) or nil
      if sh and sh + 6 > hgt then hgt = sh + 6 end
      note:SetHeight(hgt)
      note.fpnLines = nl
      note:Show()
      noteH = hgt
    else
      note:Hide()
    end
  end
  local leg = privateLegend()
  if leg then
    if hasPrivate then
      local tw = leg.fpnText.GetStringWidth and tonumber(safe(leg.fpnText:GetStringWidth())) or nil
      if not tw or tw <= 0 then tw = #ns.MAP_PRIVATE_PIN_LEGEND * 6.2 end
      leg:SetWidth(4 + 8 + 4 + tw + 6)
      leg:SetHeight(LEGEND_H)
      leg:ClearAllPoints()
      leg:SetPoint("BOTTOMRIGHT", M.canvas, "BOTTOMRIGHT", 0, noteH)
      leg:Show()
    else
      leg:Hide()
    end
  end
  M.bossShown = { journal = hasJournal, private = hasPrivate, count = shown }
end

function ns.Map_BossPinsShown()
  local out = {}
  for _, b in ipairs(M.bPins or {}) do
    if b:IsShown() and b.fpnBoss then out[#out + 1] = b end
  end
  return out
end
ns._MapState = M
