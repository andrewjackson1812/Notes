-- Notes 0.14.0 TabOrderLogic.lua: the order of the note tabs Tim makes (Tim, Dec 9 2026 17:25 EST:
-- "can you also make it so the tabs i make in notes are rearrangeable").
-- Pure Lua, no frames (the kit's tab_reorder check loads this file and the real window).
--
-- How the order is stored: the order of the note tabs IS the order of ForeverPriceNotesDB.tabs (an array of
-- { id, name, text, ... } records; the tab buttons are drawn left to right in that order). Reordering moves a record
-- inside that array and touches nothing else: not the record, not its id, not db.lastTab (the open tab stays
-- open), not db.nextId, not the map pins (they refer to a tab id). SavedVariables already write the array in its
-- order, so the new order survives /reload and a restart, and a save from 0.13.x and older (tabs in creation order)
-- needs no migration: its order simply is the starting order. normalizeDB rebuilds db.tabs in array order, so it keeps
-- the new order too.
--
-- The fixed tabs (Sessions, Quests, Mining, AH, Prof, Settings, Gear Plan, Tier) are not note tabs, are never in
-- db.tabs, and stay where they are: they sit right of the note tabs in a fixed order, and the ones that do not fit
-- go into More... (ns.Layout_FixedTabs). A note tab in the "More" list (too many note tabs for the width) is not a
-- button in the row, so it cannot be dragged; opening it from the list puts it in the row.
local _, ns = ...

-- Where tab `id` would end up (1-based) if it were dropped before (after == false) or after (after == true) the tab
-- `anchorId`. Pure: moves nothing. Returns index, currentIndex, or nil, message.
function ns.TabOrder_Index(db, id, anchorId, after)
  local tab, cur = ns.getTab(db, id)
  if not tab then return nil, "That tab was not found." end
  local anchor, a = ns.getTab(db, anchorId)
  if not anchor then return nil, "That tab was not found." end
  if tab == anchor then return cur, cur end
  -- the anchor's index once the moved tab has been taken out of the list
  if cur < a then a = a - 1 end
  return after and (a + 1) or a, cur
end

-- Move tab `id` before / after tab `anchorId`. Returns ok, newIndex, changed. Never touches a record's contents.
function ns.moveTabTo(db, id, anchorId, after)
  if type(db) ~= "table" or type(db.tabs) ~= "table" then return nil, "No tabs." end
  local idx, cur = ns.TabOrder_Index(db, id, anchorId, after)
  if not idx then return nil, cur end
  if idx == cur then return true, cur, false end
  local tab = table.remove(db.tabs, cur)
  table.insert(db.tabs, idx, tab)
  return true, idx, true
end

-- Move tab `id` one place: delta -1 = left, +1 = right. Returns ok, newIndex or nil, message.
function ns.moveTab(db, id, delta)
  if type(db) ~= "table" or type(db.tabs) ~= "table" then return nil, "No tabs." end
  if delta ~= -1 and delta ~= 1 then return nil, "Move a tab one place left or right." end
  local tab, cur = ns.getTab(db, id)
  if not tab then return nil, "That tab was not found." end
  if #db.tabs < 2 then return nil, "There is only one tab." end
  local to = cur + delta
  if to < 1 then return nil, "That tab is already the first one." end
  if to > #db.tabs then return nil, "That tab is already the last one." end
  db.tabs[cur], db.tabs[to] = db.tabs[to], db.tabs[cur]
  return true, to
end

-- Where a dragged tab would be dropped. slots = the tab buttons that are drawn right now, each
-- { id, l, r, t, b } in the frame's own units with y growing UP (GetLeft / GetRight / GetTop / GetBottom), and
-- (x, y) the cursor in the same units. Returns anchorId, after (drop before the anchor, or after it when `after`),
-- or nil when the cursor is not over the tab rows (a drop there cancels). Tabs wrap onto several rows: the row is
-- chosen by y (within HALF_TAB of a row), the place in the row by x against the tab centers.
local ROW_SLACK = 12
function ns.TabOrder_Target(slots, x, y)
  if type(slots) ~= "table" or #slots == 0 or type(x) ~= "number" or type(y) ~= "number" then return nil end
  -- group the slots into rows by their top edge
  local rows = {}
  for _, s in ipairs(slots) do
    local row
    for _, r in ipairs(rows) do
      if math.abs(r.t - s.t) < 2 then row = r; break end
    end
    if not row then row = { t = s.t, b = s.b, items = {} }; rows[#rows + 1] = row end
    if s.b < row.b then row.b = s.b end
    row.items[#row.items + 1] = s
  end
  -- the row the cursor is in, or the nearest one within ROW_SLACK
  local best, bestD
  for _, r in ipairs(rows) do
    local d = 0
    if y > r.t then d = y - r.t elseif y < r.b then d = r.b - y end
    if not bestD or d < bestD then best, bestD = r, d end
  end
  if not best or bestD > ROW_SLACK then return nil end
  table.sort(best.items, function(p, q) return p.l < q.l end)
  for _, s in ipairs(best.items) do
    if x < (s.l + s.r) / 2 then return s.id, false end
  end
  return best.items[#best.items].id, true
end
