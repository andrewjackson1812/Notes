-- ForeverPriceNotes 0.3.56 (0.5.0: MapZoom_Rebase): pure map zoom / pan math (no WoW APIs).
-- Shared by the Notes Map (zones, dungeon and raid floors, quest pins,
-- profession pins, mining routes) and the kit. Session memory is the
-- caller's table; this file does not write SavedVariables.

local _, ns = ...

ns.MAP_ZOOM_MIN = 1
ns.MAP_ZOOM_MAX = 8
ns.MAP_ZOOM_STEP = 1.25

local function num(v, d)
  v = tonumber(v)
  if not v then return d end
  return v
end

function ns.MapZoom_ClampScale(s)
  s = num(s, 1)
  if s < ns.MAP_ZOOM_MIN then s = ns.MAP_ZOOM_MIN end
  if s > ns.MAP_ZOOM_MAX then s = ns.MAP_ZOOM_MAX end
  return s
end

function ns.MapZoom_Default(base)
  base = base or { x = 0, y = 0, w = 0, h = 0 }
  return { scale = 1, panX = num(base.x, 0), panY = num(base.y, 0) }
end

-- Clamp so the zoomed art always covers the unzoomed letterboxed fit
-- (the map cannot be panned off its edges). At scale 1 the pan is fixed
-- at the letterbox origin, so there is no free pan.
function ns.MapZoom_ClampPan(state, canvasW, canvasH, base)
  base = base or { x = 0, y = 0, w = 0, h = 0 }
  state = state or ns.MapZoom_Default(base)
  local s = ns.MapZoom_ClampScale(state.scale)
  local bx, by = num(base.x, 0), num(base.y, 0)
  local bw, bh = num(base.w, 0), num(base.h, 0)
  local sw, sh = bw * s, bh * s
  local panX, panY = num(state.panX, bx), num(state.panY, by)
  local minX, maxX = bx + bw - sw, bx
  if minX > maxX then minX = maxX end
  if panX < minX then panX = minX end
  if panX > maxX then panX = maxX end
  local minY, maxY = by + bh - sh, by
  if minY > maxY then minY = maxY end
  if panY < minY then panY = minY end
  if panY > maxY then panY = maxY end
  return { scale = s, panX = panX, panY = panY }
end

-- Cursor (cx, cy) is in canvas space with origin at the top-left, the
-- same system Map.lua uses for tiles and pins. The art point under the
-- cursor stays under the cursor.
function ns.MapZoom_ZoomAt(state, newScale, cx, cy, canvasW, canvasH, base)
  base = base or { x = 0, y = 0, w = 0, h = 0 }
  state = state or ns.MapZoom_Default(base)
  local old = ns.MapZoom_ClampScale(state.scale)
  if old < 1e-6 then old = 1 end
  newScale = ns.MapZoom_ClampScale(newScale)
  cx, cy = num(cx, num(base.x, 0) + num(base.w, 0) / 2), num(cy, num(base.y, 0) + num(base.h, 0) / 2)
  local artX = (cx - num(state.panX, base.x)) / old
  local artY = (cy - num(state.panY, base.y)) / old
  return ns.MapZoom_ClampPan({
    scale = newScale,
    panX = cx - artX * newScale,
    panY = cy - artY * newScale,
  }, canvasW, canvasH, base)
end

function ns.MapZoom_Wheel(state, delta, cx, cy, canvasW, canvasH, base)
  local s = ns.MapZoom_ClampScale(state and state.scale or 1)
  if num(delta, 0) > 0 then
    s = s * ns.MAP_ZOOM_STEP
  else
    s = s / ns.MAP_ZOOM_STEP
  end
  return ns.MapZoom_ZoomAt(state, s, cx, cy, canvasW, canvasH, base)
end

function ns.MapZoom_PanBy(state, dx, dy, canvasW, canvasH, base)
  base = base or { x = 0, y = 0, w = 0, h = 0 }
  state = state or ns.MapZoom_Default(base)
  return ns.MapZoom_ClampPan({
    scale = state.scale,
    panX = num(state.panX, base.x) + num(dx, 0),
    panY = num(state.panY, base.y) + num(dy, 0),
  }, canvasW, canvasH, base)
end

function ns.MapZoom_Reset(base)
  return ns.MapZoom_Default(base)
end

function ns.MapZoom_IsZoomed(state)
  return ns.MapZoom_ClampScale(state and state.scale or 1) > 1 + 1e-6
end

-- Zoomed letterbox: same fields as Layout_MapFit, plus zoom / pan.
function ns.MapZoom_Fit(base, state)
  base = base or { x = 0, y = 0, w = 0, h = 0, scale = 0 }
  state = state or ns.MapZoom_Default(base)
  local s = ns.MapZoom_ClampScale(state.scale)
  return {
    x = num(state.panX, base.x),
    y = num(state.panY, base.y),
    w = num(base.w, 0) * s,
    h = num(base.h, 0) * s,
    scale = num(base.scale, 0) * s,
    artW = base.artW,
    artH = base.artH,
    zoom = s,
    panX = num(state.panX, base.x),
    panY = num(state.panY, base.y),
  }
end

-- 0.5.0: a remembered zoom also keeps the letterbox it was made on (base), so it can be
-- moved onto a new canvas size (map / notes divider, window resize) by MapZoom_Rebase.
function ns.MapZoom_Get(session, key)
  if type(session) ~= "table" or key == nil then return nil end
  local st = session[key]
  if type(st) ~= "table" then return nil end
  local out = { scale = st.scale, panX = st.panX, panY = st.panY }
  if st.bw then out.base = { x = st.bx, y = st.by, w = st.bw, h = st.bh } end
  return out
end

function ns.MapZoom_Set(session, key, state, base)
  if type(session) ~= "table" or key == nil or type(state) ~= "table" then return end
  local rec = { scale = state.scale, panX = state.panX, panY = state.panY }
  if type(base) == "table" and tonumber(base.w) then
    rec.bx, rec.by, rec.bw, rec.bh = num(base.x, 0), num(base.y, 0), num(base.w, 0), num(base.h, 0)
  end
  session[key] = rec
end

-- 0.5.0 (Tim, Dec 4 2026 18:42 EST: "the map must keep its zoom and pan, and the pins must
-- stay correctly placed after a resize"). The pan is in canvas pixels, so after the canvas
-- changes size the same numbers would show another part of the map. Keep the zoom, and keep
-- the art point that was in the middle of the view in the middle: art fraction at the old
-- letterbox center -> same fraction at the new center, then clamp.
function ns.MapZoom_Rebase(state, oldBase, newBase, canvasW, canvasH)
  if type(state) ~= "table" then return state end
  if type(oldBase) ~= "table" or type(newBase) ~= "table" then return state end
  local ow, oh = num(oldBase.w, 0), num(oldBase.h, 0)
  local nw, nh = num(newBase.w, 0), num(newBase.h, 0)
  if ow < 1 or oh < 1 or nw < 1 or nh < 1 then return state end
  local ox, oy, nx, ny = num(oldBase.x, 0), num(oldBase.y, 0), num(newBase.x, 0), num(newBase.y, 0)
  if ow == nw and oh == nh and ox == nx and oy == ny then return state end
  local s = ns.MapZoom_ClampScale(state.scale)
  local fx = (ox + ow / 2 - num(state.panX, ox)) / (ow * s)
  local fy = (oy + oh / 2 - num(state.panY, oy)) / (oh * s)
  return ns.MapZoom_ClampPan({
    scale = s,
    panX = nx + nw / 2 - fx * nw * s,
    panY = ny + nh / 2 - fy * nh * s,
  }, canvasW, canvasH, newBase)
end

-- Identity for session memory: one zoom per zone or dungeon floor.
function ns.MapZoom_Key(mapID, artEntry)
  if type(artEntry) == "table" then
    local name = artEntry.name
    if type(artEntry.row) == "table" and artEntry.row.label then
      name = artEntry.row.label
    end
    return "dungeon:" .. tostring(name or "floor") .. ":" .. tostring(artEntry.index or 1)
  end
  if mapID then
    return "zone:" .. tostring(mapID)
  end
  return "none"
end

-- True when the player dot should be moved. prev is the last placed
-- { x, y, facing } or nil. facing may be nil. A new position returns
-- true and the state to store; an unchanged one returns false.
function ns.MapDot_Move(prev, x, y, facing)
  if type(x) ~= "number" or type(y) ~= "number" then
    return true, nil
  end
  if type(prev) == "table" and prev.x == x and prev.y == y and prev.facing == facing then
    return false, prev
  end
  return true, { x = x, y = y, facing = facing }
end

-- World-map pin refresh key. secret(v) true (or a throw) means skip the
-- refresh. Nil when the map id is missing or secret.
function ns.MapWorld_Key(mapID, scale, pinCount, secret)
  if type(secret) == "function" then
    local okId, sid = pcall(secret, mapID)
    if not okId or sid == true then return nil end
    local okSc, ssc = pcall(secret, scale)
    if not okSc or ssc == true then return nil end
  end
  local id = tonumber(mapID)
  if not id then return nil end
  local sc = tonumber(scale)
  if scale ~= nil and not sc then return nil end
  return tostring(id) .. ":" .. tostring(sc or 1) .. ":" .. tostring(tonumber(pinCount) or 0)
end
