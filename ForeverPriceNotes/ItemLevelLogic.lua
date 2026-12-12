-- ForeverPriceNotes ItemLevelLogic.lua (0.5.0, Tim, Dec 4 2026 17:49 / 17:53 EST): "show my average
-- equipped item level on the character sheet ... Item Level 62.4 centered just under the Level 60
-- Human Paladin line", "match TacoTip's math unless it's wrong for Forever".
-- Pure logic (no frames, no client calls): the counting rule, the shown text, the drag clamp.
--
-- THE RULE (written down, also in README.md and docs/TACOTIP_COMPARISON_0.5.0.md):
--   * Counted slots: Head, Neck, Shoulder, Back, Chest, Wrist, Hands, Waist, Legs, Feet, both
--     Rings, both Trinkets, Main Hand, Off Hand, Ranged/Relic (inventory slots 1-3 and 5-18).
--     Shirt (4) and Tabard (19) never count. Ammo (0) never counts.
--   * An empty slot is skipped (it does not count as 0), like TacoTip.
--   * Two-hand weapon with an empty off-hand: counted ONCE by default, like TacoTip
--     ("tacotip" rule). "/pnotes ilvl rule classic" counts it twice (Tim's "usual Classic way");
--     the hover always shows both numbers.
--   * Each item's level is GetItemInfo's 4th return (the item's level), the same value TacoTip reads.
--     Poor and common items count at their real level.
--   * Average = sum / count, shown with one decimal (rounded half up), e.g. "Item Level 62.4".
--     TacoTip shows floor(sum / count) as a whole number; floor of our unrounded average is
--     always TacoTip's number (the kit proves it on sample gear with TacoTip's own code).
--   * While any equipped item's data is not loaded yet, the line says "Item Level ..." (TacoTip
--     shows 0 until then) and fills in when the client sends the item.
--   * Deviations from TacoTip, because they are wrong for Forever: TacoTip returns 0 when the total
--     GearScore is 0 (all gray/white gear at low level: its 0.005 quality scale floors every item to
--     0), and it counts heirloom (7) and artifact (6) items as level 0. We always show the real
--     average. (No heirlooms or artifacts are known on Forever: unconfirmed.)
local _, ns = ...
ns = ns or {}
local IL = {}
ns.ILVL = IL

IL.SLOTS = { 1, 2, 3, 5, 6, 7, 8, 9, 10, 11, 12, 13, 14, 15, 16, 17, 18 }
IL.SLOT_NAMES = {
  [1] = "Head", [2] = "Neck", [3] = "Shoulder", [4] = "Shirt", [5] = "Chest", [6] = "Waist", [7] = "Legs",
  [8] = "Feet", [9] = "Wrist", [10] = "Hands", [11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1",
  [14] = "Trinket 2", [15] = "Back", [16] = "Main Hand", [17] = "Off Hand", [18] = "Ranged", [19] = "Tabard",
}
IL.EXCLUDED = { [4] = true, [19] = true }
IL.DEFAULT_RULE = "tacotip"
IL.RULE_TEXT = {
  tacotip = "two-hand weapon counted once (as TacoTip does)",
  classic = "two-hand weapon counted twice when the off-hand is empty (Classic way)",
}
IL.LABEL = "Item Level"
IL.PENDING = "..."

-- items[slot] = nil (empty) or { level = number|nil, loc = "INVTYPE_...", cached = bool }
function IL.Compute(items, rule)
  items = items or {}
  local total, count, pending = 0, 0, 0
  for _, s in ipairs(IL.SLOTS) do
    local it = items[s]
    if it ~= nil then
      if not it.cached or type(it.level) ~= "number" then
        pending = pending + 1
      else
        total = total + it.level
        count = count + 1
      end
    end
  end
  local mh, oh = items[16], items[17]
  local twoHandAlone = mh ~= nil and mh.cached and mh.loc == "INVTYPE_2HWEAPON" and oh == nil
    and type(mh.level) == "number"
  local doubled = false
  if rule == "classic" and twoHandAlone then
    total = total + mh.level
    count = count + 1
    doubled = true
  end
  return {
    total = total, count = count, pending = pending, ready = pending == 0,
    avg = count > 0 and (total / count) or 0, twoHandAlone = twoHandAlone, doubled = doubled,
    rule = rule == "classic" and "classic" or "tacotip",
  }
end

function IL.Round1(x)
  return math.floor((tonumber(x) or 0) * 10 + 0.5) / 10
end

function IL.Format(x)
  return string.format("%.1f", IL.Round1(x))
end

-- TacoTip's whole number for the same items (floor of sum / count, 2H once); nil when nothing counts.
function IL.TacoTipNumber(items)
  local r = IL.Compute(items, "tacotip")
  if not r.ready or r.count == 0 then return nil end
  return math.floor(r.total / r.count)
end

-- The line's text: label gold (font color), value white.
function IL.Text(res, plain)
  local v = (res and res.ready) and IL.Format(res.avg) or IL.PENDING
  if plain then return IL.LABEL .. " " .. v end
  return IL.LABEL .. " |cffffffff" .. v .. "|r"
end

-- Keep a dragged line inside the character sheet's left pane. dx/dy are the offset from the
-- default spot (centered, top edge `top` px below the pane's top); w/h the line's size.
function IL.Clamp(dx, dy, w, h, paneW, paneH, top)
  dx, dy = tonumber(dx) or 0, tonumber(dy) or 0
  local maxX = math.max(0, (paneW - w) / 2)
  if dx > maxX then dx = maxX elseif dx < -maxX then dx = -maxX end
  local up = top                   -- moving up by `top` reaches the pane's top edge
  local down = paneH - top - h     -- moving down by this reaches the pane's bottom edge
  if dy > up then dy = up elseif dy < -down then dy = -down end
  return math.floor(dx + 0.5), math.floor(dy + 0.5)
end

-- Cursor in UIParent units, or nil when the read fails or any value is secret.
-- getCursor() -> x, y (screen pixels). getScale() -> effective scale.
-- isSecret(v) is optional; a throw from it counts as secret.
function IL.CursorUI(getCursor, getScale, isSecret)
  if type(getCursor) ~= "function" then return nil end
  local ok, x, y = pcall(getCursor)
  if not ok then return nil end
  local function hidden(v)
    if type(isSecret) ~= "function" then return false end
    local oks, s = pcall(isSecret, v)
    return (not oks) or s == true
  end
  if hidden(x) or hidden(y) then return nil end
  x, y = tonumber(x), tonumber(y)
  if not x or not y then return nil end
  local scale = 1
  if type(getScale) == "function" then
    local oks, sc = pcall(getScale)
    if not oks or hidden(sc) then return nil end
    sc = tonumber(sc)
    if not sc or sc <= 0 then return nil end
    scale = sc
  end
  return x / scale, y / scale
end

return IL
