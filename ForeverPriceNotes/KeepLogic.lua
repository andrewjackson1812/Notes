-- ForeverPriceNotes 0.3.29: keep marks, pure Lua 5.1 (no WoW APIs).
-- A keep mark is a colored outline on a bag slot plus one tooltip line in
-- the mark color: the short note the player typed, or "Keep" if there is
-- no note. Marks are keyed by item ID and stored account-wide in
-- ForeverPriceNotesDB.itemKeeps.
-- Nothing here touches notes text, tabs, or any other SavedVariables key.

local _, ns = ...

ns.KEEP_NOTE_MAX = 60
ns.KEEP_MAX_MARKS = 500
ns.KEEP_DEFAULT_COLOR = "orange"
ns.KEEP_LIST_MAX = 30

-- Order is the order of the swatches in the menu.
ns.KEEP_COLORS = {
  { key = "red",    label = "Red",    r = 1.00, g = 0.15, b = 0.15 },
  { key = "orange", label = "Orange", r = 1.00, g = 0.55, b = 0.05 },
  { key = "green",  label = "Green",  r = 0.15, g = 0.90, b = 0.15 },
  { key = "blue",   label = "Blue",   r = 0.25, g = 0.55, b = 1.00 },
  { key = "purple", label = "Purple", r = 0.72, g = 0.35, b = 1.00 },
}

function ns.keepColor(key)
  if type(key) ~= "string" then return nil end
  key = key:lower()
  for i = 1, #ns.KEEP_COLORS do
    if ns.KEEP_COLORS[i].key == key then return ns.KEEP_COLORS[i] end
  end
  return nil
end

local function validId(v)
  local id = tonumber(v)
  if not id or id < 1 or id ~= math.floor(id) or id > 2147483647 then return nil end
  return id
end
ns.keepValidId = validId

-- UTF-8 safe cut to at most `max` characters.
local function cutChars(s, max)
  local count, pos, len = 0, 1, #s
  while pos <= len do
    local b = s:byte(pos)
    local step = 1
    if b >= 240 then step = 4 elseif b >= 224 then step = 3 elseif b >= 192 then step = 2 end
    if count >= max then return s:sub(1, pos - 1) end
    count = count + 1
    pos = pos + step
  end
  return s
end

-- Short plain text: no control characters or newlines (a space instead), no
-- "|" (it would start a color or link escape in the tooltip), trimmed, capped.
function ns.keepCleanNote(text)
  if type(text) ~= "string" then return "" end
  text = text:gsub("[%z\1-\31\127]", " ")
  text = text:gsub("|", "/")
  text = text:gsub("%s+", " ")
  text = text:match("^%s*(.-)%s*$") or ""
  return cutChars(text, ns.KEEP_NOTE_MAX)
end

-- Normalizes db.itemKeeps in place (normalizeDB runs often, so valid records
-- are only touched when they differ). Drops only unusable entries, never
-- touches any other key of db.
function ns.normalizeKeeps(db)
  if type(db) ~= "table" then return {} end
  if type(db.itemKeeps) ~= "table" then db.itemKeeps = {} end
  local src = db.itemKeeps
  local drop, add = {}, {}
  for k, v in pairs(src) do
    local id = validId(k)
    if not id or type(v) ~= "table" then
      drop[#drop + 1] = k
    else
      local c = ns.keepColor(v.color)
      local colorKey = c and c.key or ns.KEEP_DEFAULT_COLOR
      local note = ns.keepCleanNote(v.note)
      local canonical = tostring(id)
      if canonical ~= k then
        drop[#drop + 1] = k
        if src[canonical] == nil and add[canonical] == nil then
          add[canonical] = { color = colorKey, note = (note ~= "") and note or nil }
        end
      else
        if v.color ~= colorKey then v.color = colorKey end
        local want = (note ~= "") and note or nil
        if v.note ~= want then v.note = want end
      end
    end
  end
  for i = 1, #drop do src[drop[i]] = nil end
  for k, rec in pairs(add) do src[k] = rec end
  return src
end

function ns.keepGet(db, id)
  id = validId(id)
  if not id or type(db) ~= "table" or type(db.itemKeeps) ~= "table" then return nil end
  local rec = db.itemKeeps[tostring(id)]
  if type(rec) ~= "table" then return nil end
  return rec
end

function ns.keepCount(db)
  local n = 0
  if type(db) == "table" and type(db.itemKeeps) == "table" then
    for _ in pairs(db.itemKeeps) do n = n + 1 end
  end
  return n
end

-- fields: { color = key, note = text }. Returns record, or nil plus a reason.
-- Creating a mark needs room (KEEP_MAX_MARKS); editing one never fails.
function ns.keepSet(db, id, fields)
  id = validId(id)
  if not id then return nil, "bad id" end
  if type(db) ~= "table" then return nil, "no db" end
  if type(db.itemKeeps) ~= "table" then db.itemKeeps = {} end
  local key = tostring(id)
  local rec = db.itemKeeps[key]
  if type(rec) ~= "table" then
    if ns.keepCount(db) >= ns.KEEP_MAX_MARKS then return nil, "full" end
    rec = { color = ns.KEEP_DEFAULT_COLOR }
    db.itemKeeps[key] = rec
  end
  if type(fields) == "table" then
    if fields.color ~= nil then
      local c = ns.keepColor(fields.color)
      if c then rec.color = c.key end
    end
    if fields.note ~= nil then
      local note = ns.keepCleanNote(fields.note)
      if note == "" then rec.note = nil else rec.note = note end
    end
  end
  return rec
end

function ns.keepClear(db, id)
  id = validId(id)
  if not id or type(db) ~= "table" or type(db.itemKeeps) ~= "table" then return false end
  local key = tostring(id)
  if db.itemKeeps[key] == nil then return false end
  db.itemKeeps[key] = nil
  return true
end

-- Sorted ids of every mark.
function ns.keepIds(db)
  local ids = {}
  if type(db) == "table" and type(db.itemKeeps) == "table" then
    for k in pairs(db.itemKeeps) do
      local id = validId(k)
      if id then ids[#ids + 1] = id end
    end
  end
  table.sort(ids)
  return ids
end

-- Tooltip lines for a mark: { { text, r, g, b, wrap } ... }. Empty when the
-- item is not marked. One line only, in the mark color: the typed note, or
-- "Keep" if there is none. wrap is true so a note of up to KEEP_NOTE_MAX
-- characters wraps in the tooltip instead of running off the side.
function ns.keepTooltipLines(rec)
  local lines = {}
  if type(rec) ~= "table" then return lines end
  local c = ns.keepColor(rec.color) or ns.keepColor(ns.KEEP_DEFAULT_COLOR)
  local text = "Keep"
  if type(rec.note) == "string" and rec.note ~= "" then
    text = rec.note
  end
  lines[1] = { text, c.r, c.g, c.b, true }
  return lines
end

-- First item id found in a string: an item link or "item:1234", or (only
-- when allowBare) a bare number of two or more digits. Returns id, and the
-- string with that link or token removed. Note text never uses allowBare, so
-- a number inside a note is never taken for an item.
function ns.keepExtractItem(s, allowBare)
  if type(s) ~= "string" then return nil, "" end
  local a, b, id = s:find("|c%x+|Hitem:(%d+)[^|]*|h%[[^%]]*%]|h|r")
  if not a then a, b, id = s:find("|cn[%w_:]+|Hitem:(%d+)[^|]*|h%[[^%]]*%]|h|r") end
  if not a then a, b, id = s:find("|Hitem:(%d+)[^|]*|h%[[^%]]*%]|h") end
  if not a then a, b, id = s:find("item:(%d+)") end
  if not a and allowBare then a, b, id = s:find("%f[%w](%d%d+)%f[%W]") end
  if not a then return nil, s end
  local rest = (s:sub(1, a - 1) .. " " .. s:sub(b + 1)):gsub("%s+", " ")
  rest = rest:match("^%s*(.-)%s*$") or ""
  return validId(id), rest
end

-- /pnotes keep ... : returns { action = "set"|"clear", color = key|nil, id = n|nil }
-- or { action = "error", message = text }. Order of words does not matter.
--   keep                 mark the hovered item (default color)
--   keep red             mark with a color
--   keep clear           clear the hovered item
--   keep [Item Link]     the linked item instead of the hovered one
function ns.keepParseKeep(rest)
  rest = type(rest) == "string" and rest or ""
  local id, left = ns.keepExtractItem(rest, true)
  local out = { action = "set", id = id }
  for word in left:gmatch("%S+") do
    local w = word:lower()
    if w == "clear" or w == "remove" or w == "off" or w == "unmark" then
      out.action = "clear"
    elseif ns.keepColor(w) then
      out.color = w
    else
      return { action = "error", message = "Unknown word \"" .. word .. "\". Use a color (red, orange, green, blue, purple), clear, or an item link." }
    end
  end
  return out
end

-- /pnotes itemnote <text>: the text may carry an item link, which then picks
-- the item instead of the hovered one. "clear" removes the note.
function ns.keepParseNote(rest)
  rest = type(rest) == "string" and rest or ""
  local id, left = ns.keepExtractItem(rest)
  local text = left
  local clear = false
  if text:lower() == "clear" then clear = true; text = "" end
  return { id = id, text = ns.keepCleanNote(text), clear = clear, raw = (left ~= "") }
end

-- One line of /pnotes keeps for a mark.
function ns.keepListLine(id, rec, name)
  local c = ns.keepColor(rec and rec.color) or ns.keepColor(ns.KEEP_DEFAULT_COLOR)
  local label = (type(name) == "string" and name ~= "") and name or ("item " .. tostring(id))
  local line = label .. " (" .. tostring(id) .. ") \226\128\148 " .. c.label
  if rec and type(rec.note) == "string" and rec.note ~= "" then
    line = line .. " \226\128\148 " .. rec.note
  end
  return line
end

-- Alt+right-click decision. The addon never replaces the click (post-hook
-- only), so it only opens the menu when Blizzard's own handler did NOT use
-- the item. ContainerFrameItemButtonMixin:OnClick (Forever UI source,
-- Blizzard_UIPanels_Game/Mainline/ContainerFrame.lua:1683-1697) calls
-- ContainerFrameItemButton_OnClick (the use/sell/equip path) only when
-- IsModifiedClick() is false, or when the button is not the left button,
-- IsModifiedClick("AUTOLOOTTOGGLE") is true and the item is lootable.
-- in: { button, alt, shift, ctrl, anyModified, autoLoot }
-- out: "ignore" (not our click), "open", or "unsafe" (Blizzard's handler
-- would have used the item, so do nothing and tell the player once).
function ns.keepAltDecision(c)
  if type(c) ~= "table" then return "ignore" end
  if c.button ~= "RightButton" then return "ignore" end
  if c.alt ~= true or c.shift == true or c.ctrl == true then return "ignore" end
  if c.anyModified ~= true then return "unsafe" end
  if c.autoLoot == true then return "unsafe" end
  return "open"
end
