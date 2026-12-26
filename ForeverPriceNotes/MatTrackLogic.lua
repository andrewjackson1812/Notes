-- ForeverPriceNotes 0.3.27: parse shopping-list mat lines and color them
-- from bag totals. Pure Lua 5.1; no WoW APIs.
--
-- Counting is bag total vs. each line's need, not a reserved share.
-- Overlay helpers only build display strings; they never rewrite note text.
-- Calc mats (matTrackWriteCraftMats) is the one path that writes recipe
-- mats into the note, under a marked block the user can see while typing.

local _, ns = ...

ns.MAT_TRACK_GOLD = "ffffd100"
ns.MAT_TRACK_GRAY = "ff9a9a9a"
ns.MAT_TRACK_CHECK = "\226\156\147" -- UTF-8 CHECK MARK (U+2713)

local function trim(s)
  if type(s) ~= "string" then return "" end
  return (s:match("^%s*(.-)%s*$")) or ""
end

local function lower(s)
  if type(s) ~= "string" then return "" end
  return string.lower(s)
end

function ns.matTrackSplitLines(text)
  local lines = {}
  if type(text) ~= "string" then return lines end
  text = text:gsub("\r\n", "\n"):gsub("\r", "\n")
  local offset, len = 1, #text
  if len == 0 then
    lines[1] = ""
    return lines
  end
  while offset <= len + 1 do
    local nl = text:find("\n", offset, true)
    local lineEnd = nl and (nl - 1) or len
    lines[#lines + 1] = text:sub(offset, lineEnd)
    if not nl then break end
    offset = nl + 1
  end
  return lines
end

function ns.matTrackIsBlank(line)
  return trim(line or "") == ""
end

-- One qty + item token starting at pos. Returns token, nextPos, or nil.
function ns.matTrackNextToken(line, pos)
  if type(line) ~= "string" then return nil end
  pos = tonumber(pos) or 1
  if pos < 1 then pos = 1 end
  -- Lua 5.1: ^ anchors the start of the whole string, not `pos`. Work on a slice.
  local slice = line:sub(pos)
  local s, e, qty = slice:find("^[%s,]*(%d+)%s*[xX]?%s*")
  if not s then
    -- No typed quantity: a leading item or recipe link counts as 1
    -- (shift-click without typing a number). Bare [Name] still needs a
    -- qty so a quest title is not treated as a mat line.
    local _, le = slice:find("^[%s,]*")
    local rest0 = slice:sub((le or 0) + 1)
    if rest0:sub(1, 1) == "|" then
      qty = 1
      s, e = 1, le or 0
    else
      return nil
    end
  else
    qty = tonumber(qty)
    if not qty or qty < 1 then return nil end
  end
  qty = tonumber(qty)
  if not qty or qty < 1 then return nil end
  if ns.MAX_QTY and qty > ns.MAX_QTY then qty = ns.MAX_QTY end
  local i = pos + e -- first character after the quantity prefix
  local raw, name, id, stop
  local rest = line:sub(i)
  if rest:sub(1, 1) == "|" then
    -- Prefer findCalcLinks so |Henchant: recipe links (Forever
    -- C_TradeSkillUI.GetRecipeLink, colored |cffffd000) are found.
    -- findItemLinks only matches |Hitem: and misses those (0.3.22).
    local links = (ns.findCalcLinks and ns.findCalcLinks(rest)) or (ns.findItemLinks and ns.findItemLinks(rest)) or {}
    local info = links[1]
    if not info or info.start ~= 1 then
      return nil
    end
    if info.kind == "quest" then
      return nil
    end
    raw = info.link
    name = info.name or (ns.itemNameFromLink and ns.itemNameFromLink(raw)) or nil
    id = info.id or (ns.itemIdFromLink and ns.itemIdFromLink(raw)) or nil
    -- Recipe/enchant link: map to the crafted output item, not a missing item id.
    if (not id or (ns.calcRecipeFor and not select(1, ns.calcRecipeFor(id)))) then
      if ns.calcItemIdForRecipeLink then
        local outId = ns.calcItemIdForRecipeLink(raw)
        if outId then id = outId end
      end
      if (not id or (ns.calcRecipeFor and not select(1, ns.calcRecipeFor(id)))) and info.recipeID and ns.calcOutputForRecipe then
        local row = ns.calcOutputForRecipe(info.recipeID)
        if row and row.itemID then
          id = row.itemID
          name = name or row.name
        end
      end
    end
    stop = i + info.stop - 1
  elseif rest:sub(1, 1) == "[" then
    local ls, le, n = rest:find("^%[([^%]]+)%]")
    if not ls then return nil end
    name = n
    stop = i + le - 1
  else
    return nil
  end
  -- Saved notes may still say [item 3864] (0.3.20 insert). Resolve by id
  -- for the overlay only; never rewrite the saved text.
  if not id and type(name) == "string" then
    id = tonumber(name:match("^[Ii]tem%s+(%d+)$"))
  end
  -- Profession labels ("Blacksmithing: X") and plan/pattern items
  -- ("Plans: X") resolve to the crafted output when it is known.
  if (not id or (ns.calcRecipeFor and not select(1, ns.calcRecipeFor(id)))) and type(name) == "string" and ns.calcCraftIdByName then
    local craftId = ns.calcCraftIdByName(name)
    if craftId then id = craftId end
  end
  if id and ns.calcItemName then
    -- Keep the visible link/typed label as the heading; do not replace
    -- "Blacksmithing: X" with only X. calcItemName is used for mat rows.
    if not name or name == "" or (ns.calcIsPlaceholderName and ns.calcIsPlaceholderName(name)) then
      name = ns.calcItemName(id, name)
    end
  end
  if type(name) ~= "string" or name == "" then return nil end
  return {
    qty = qty,
    name = name,
    id = id,
    raw = line:sub(s, stop),
    start = s,
    stop = stop,
  }, stop + 1
end

function ns.matTrackParseLine(line)
  if type(line) ~= "string" then return nil end
  local tokens = {}
  local pos = 1
  local len = #line
  while pos <= len do
    local rest = line:sub(pos)
    if rest:match("^[%s,]*$") then
      break
    end
    local tok, nxt = ns.matTrackNextToken(line, pos)
    if not tok then return nil end
    tokens[#tokens + 1] = tok
    pos = nxt
    -- A written have/need snapshot (" 0/3") and/or a Calc mats price
    -- suffix is not another mat token. Accept both the 0.3.27 form
    -- `N [Item] 0/3 — prices` and the older `N [Item] — prices`.
    rest = line:sub(pos)
    local _, hnEnd = rest:find("^%s*%d+/%d+")
    if hnEnd then
      pos = pos + hnEnd
      rest = line:sub(pos)
    end
    if type(rest) == "string" and rest:find("^%s*—") then
      break
    end
  end
  if #tokens == 0 then return nil end
  return tokens
end

function ns.matTrackIsMatLine(line)
  return ns.matTrackParseLine(line) ~= nil
end

function ns.matTrackIsQuestLine(line)
  if type(line) ~= "string" then return false end
  if ns.matTrackIsMatLine(line) then return false end
  if ns.isQuestLink and ns.isQuestLink(line) then return true end
  if ns.parseQuestLink and ns.parseQuestLink(line) then return true end
  local visible = line
  visible = visible:gsub("|c[nN][%w:]+", ""):gsub("|c[Cc]%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  visible = visible:gsub("|Hquest:[^|]+|h", ""):gsub("|h", "")
  visible = trim(visible)
  if visible:match("^%[[^%]]+%]$") then
    return true
  end
  return false
end

function ns.matTrackQuestTitle(line)
  if type(line) ~= "string" then return nil end
  if ns.parseQuestLink then
    local p = ns.parseQuestLink(line)
    if p and type(p.title) == "string" and p.title ~= "" then
      return p.title
    end
  end
  local title = line:match("|h%[(.-)%]|h")
  if type(title) == "string" and title ~= "" then return title end
  local visible = line
  visible = visible:gsub("|c[nN][%w:]+", ""):gsub("|c[Cc]%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  visible = visible:gsub("|Hquest:[^|]+|h", ""):gsub("|h", "")
  title = trim(visible):match("^%[(.-)%]$")
  if type(title) == "string" and title ~= "" then return title end
  return nil
end

function ns.matTrackFindBlocks(text)
  local lines = ns.matTrackSplitLines(text)
  local blocks, current = {}, nil
  for i = 1, #lines do
    local line = lines[i]
    if ns.matTrackIsQuestLine(line) then
      current = {
        questLine = i,
        questRaw = line,
        title = ns.matTrackQuestTitle(line),
        allMats = nil,
        parts = {},
      }
      blocks[#blocks + 1] = current
    elseif not ns.matTrackIsBlank(line) then
      local tokens = ns.matTrackParseLine(line)
      if tokens then
        if not current then
          current = { questLine = nil, questRaw = nil, title = nil, allMats = nil, parts = {} }
          blocks[#blocks + 1] = current
        end
        if not current.allMats then
          current.allMats = { line = i, raw = line, tokens = tokens }
        else
          local idx = #current.parts + 1
          current.parts[idx] = { line = i, raw = line, tokens = tokens, index = idx }
        end
      else
        current = nil
      end
    end
  end
  return blocks, lines
end

function ns.matTrackCountFor(token, bags)
  if type(token) ~= "table" or type(bags) ~= "table" then return 0 end
  local byId, byName = bags.byId, bags.byName
  local n = 0
  if token.id and type(byId) == "table" and type(byId[token.id]) == "number" then
    n = byId[token.id]
  end
  local key = lower(token.name)
  if key ~= "" and type(byName) == "table" and type(byName[key]) == "number" then
    if byName[key] > n then n = byName[key] end
  end
  if n < 0 then n = 0 end
  return n
end

function ns.matTrackTokenMet(token, bags)
  return ns.matTrackCountFor(token, bags) >= (token and token.qty or 0)
end

function ns.matTrackLineReady(tokens, bags)
  if type(tokens) ~= "table" or #tokens == 0 then return false end
  for i = 1, #tokens do
    if not ns.matTrackTokenMet(tokens[i], bags) then return false end
  end
  return true
end

local function wrapGold(s)
  return "|c" .. ns.MAT_TRACK_GOLD .. s .. "|r"
end

local function wrapGray(s)
  return "|c" .. ns.MAT_TRACK_GRAY .. s .. "|r"
end

-- Resolve a token to a known craft's reagents (qty already scaled).
-- Nil if the item is not a known crafted output. Display only.
function ns.matTrackTokenId(token)
  if type(token) ~= "table" then return nil end
  local id = tonumber(token.id)
  -- A plan/pattern item id is not the crafted output. Prefer a known craft
  -- resolved from the visible name ("Plans: X" / "Blacksmithing: X").
  if type(token.name) == "string" and token.name ~= "" and ns.calcCraftIdByName then
    local craftId = ns.calcCraftIdByName(token.name)
    if craftId then return craftId end
  end
  if id then
    if ns.calcRecipeFor and select(1, ns.calcRecipeFor(id)) then
      return id
    end
    return id
  end
  if type(token.name) == "string" and token.name ~= "" then
    if ns.calcItemIdByName then
      id = ns.calcItemIdByName(token.name)
      if id then return id end
    end
  end
  return nil
end

function ns.matTrackExpandToken(token)
  local id = ns.matTrackTokenId(token)
  if not id or not ns.calcExpandCraft then return nil end
  local rows = ns.calcExpandCraft(id, token.qty or 1)
  if type(rows) ~= "table" or #rows == 0 then return nil end
  return rows
end

function ns.matTrackIsKnownMatToken(token)
  local id = ns.matTrackTokenId(token)
  if id and ns.CALC_KNOWN_MATS and ns.CALC_KNOWN_MATS[id] then return true end
  return false
end

local function mergeNeed(dst, id, qty, name)
  id = tonumber(id)
  qty = tonumber(qty) or 0
  if qty == 0 then return end
  local key = id or ("n:" .. (name or ""):lower())
  local row = dst[key]
  if not row then
    row = { id = id, qty = 0, name = name }
    dst[key] = row
    dst[#dst + 1] = key
  end
  row.qty = row.qty + qty
  if (not row.name or row.name == "") and name then row.name = name end
  if id and not row.id then row.id = id end
end

local function rowsToTokens(rows)
  local tokens = {}
  for i = 1, #rows do
    local r = rows[i]
    local qty = r.qty
    if type(qty) == "number" and qty == math.floor(qty) then qty = math.floor(qty) end
    tokens[i] = { id = r.id, qty = qty, name = r.name }
  end
  return tokens
end

-- Overlay text for one mat line: recipe lines keep the original heading
-- and list expanded mats underneath. Never used as a save payload.
function ns.matTrackFormatLine(tokens, bags)
  if type(tokens) ~= "table" or #tokens == 0 then return "" end
  local needs = {}
  local anyCraft = false
  for i = 1, #tokens do
    local tok = tokens[i]
    local rows = ns.matTrackExpandToken(tok)
    if rows then
      anyCraft = true
      for j = 1, #rows do
        local r = rows[j]
        mergeNeed(needs, r.id, r.qty, r.name)
      end
    else
      mergeNeed(needs, tok.id, tok.qty, tok.name)
    end
  end
  if not anyCraft then
    local line = ns.matTrackFormatMatLine(tokens, bags)
    -- A single token that is not a known craft and not a known mat: do
    -- not guess reagents; show the calculator's short hint once.
    if #tokens == 1 and not ns.matTrackIsKnownMatToken(tokens[1]) then
      local hint = ns.CALC_UNKNOWN_FLAG or "No recipe seen yet — open your profession window once"
      line = line .. "\n" .. wrapGray(hint)
    end
    return line
  end
  local bits = {}
  for i = 1, #tokens do
    bits[i] = ns.matTrackVisibleQtyName(tokens[i])
  end
  local header = table.concat(bits, ", ")
  local list = {}
  for i = 1, #needs do
    list[i] = needs[needs[i]]
  end
  table.sort(list, function(a, b)
    local na, nb = a.name or "", b.name or ""
    if na ~= nb then return na < nb end
    return (a.id or 0) < (b.id or 0)
  end)
  local matTokens = rowsToTokens(list)
  if ns.matTrackLineReady(matTokens, bags) then
    header = wrapGold(header .. " " .. ns.MAT_TRACK_CHECK)
  end
  local body = ns.matTrackFormatMatLine(matTokens, bags, "\n  ")
  if body == "" then return header end
  return header .. "\n  " .. body
end

function ns.matTrackFormatToken(token, bags)
  local have = ns.matTrackCountFor(token, bags)
  local need = token.qty
  local name = token.name or "Item"
  if have >= need then
    return wrapGold(string.format("%s %d/%d %s", name, have, need, ns.MAT_TRACK_CHECK))
  end
  return wrapGray(string.format("%s %d/%d", name, have, need))
end

function ns.matTrackFormatMatLine(tokens, bags, joiner)
  joiner = joiner or ", "
  local parts = {}
  for i = 1, #tokens do
    parts[i] = ns.matTrackFormatToken(tokens[i], bags)
  end
  return table.concat(parts, joiner)
end

function ns.matTrackVisibleQtyName(token)
  return string.format("%d [%s]", token.qty, token.name or "Item")
end

function ns.matTrackFormatReadyPart(tokens, index)
  local bits = {}
  for i = 1, #tokens do
    bits[i] = ns.matTrackVisibleQtyName(tokens[i])
  end
  local body = table.concat(bits, ", ")
  local tag = string.format("PART %d READY", tonumber(index) or 1)
  return wrapGold(body) .. " " .. wrapGold(tag)
end

function ns.matTrackFormatPartLine(part, bags)
  if not part or type(part.tokens) ~= "table" then return part and part.raw or "" end
  if ns.matTrackLineReady(part.tokens, bags) then
    return ns.matTrackFormatReadyPart(part.tokens, part.index)
  end
  return ns.matTrackFormatMatLine(part.tokens, bags)
end


-- Readable start/end markers for a Calc mats block written into the note.
-- Re-pressing the button replaces the block between these two lines.
ns.MAT_TRACK_CALC_MARK = "-- Calc mats"
ns.MAT_TRACK_CALC_END = "-- end Calc mats"

function ns.matTrackIsCalcMatsStart(line)
  return type(line) == "string" and trim(line) == ns.MAT_TRACK_CALC_MARK
end

function ns.matTrackIsCalcMatsEnd(line)
  return type(line) == "string" and trim(line) == ns.MAT_TRACK_CALC_END
end

-- If lines[from] is a Calc mats start marker, return the last line index
-- of that block (the end marker when present).
function ns.matTrackCalcMatsBlockEnd(lines, from)
  if type(lines) ~= "table" or type(from) ~= "number" then return nil end
  if not ns.matTrackIsCalcMatsStart(lines[from]) then return nil end
  local last = from
  local i = from + 1
  while i <= #lines do
    local line = lines[i]
    if ns.matTrackIsCalcMatsEnd(line) then
      return i
    end
    if ns.matTrackIsCalcMatsStart(line) then
      return last
    end
    if ns.matTrackIsBlank(line) or not tostring(line):find("^  ") then
      return last
    end
    last = i
    i = i + 1
  end
  return last
end

-- Parse a recipe or item line, including a leading link with no typed
-- quantity (counts as 1) and a bare [Known Craft] name with no quantity.
function ns.matTrackParseCraftLine(line)
  local tokens = ns.matTrackParseLine(line)
  if tokens then return tokens end
  if type(line) ~= "string" then return nil end
  local trimmed = trim(line)
  if trimmed:sub(1, 1) ~= "[" then return nil end
  local name = trimmed:match("^%[([^%]]+)%]$")
  if type(name) ~= "string" or name == "" then return nil end
  if not (ns.calcCraftIdByName and ns.calcCraftIdByName(name)) then
    return nil
  end
  return ns.matTrackParseLine("1 " .. trimmed)
end

-- "craft" writes expanded mats; "hint" writes the profession-window line;
-- nil leaves the line alone (plain mats, headings, guide text).
function ns.matTrackCraftWriteKind(tokens)
  if type(tokens) ~= "table" or #tokens == 0 then return nil end
  local anyCraft, anyUnknown = false, false
  for i = 1, #tokens do
    if ns.matTrackExpandToken(tokens[i]) then
      anyCraft = true
    elseif not ns.matTrackIsKnownMatToken(tokens[i]) then
      anyUnknown = true
    end
  end
  if anyCraft then return "craft" end
  if #tokens == 1 and anyUnknown then return "hint" end
  return nil
end

local function writtenItemLink(id, name)
  name = name or (ns.calcItemName and ns.calcItemName(id)) or "Item"
  if id then
    return string.format("|cffffffff|Hitem:%d::::::::::::::::|h[%s]|h|r", tonumber(id) or 0, name)
  end
  return string.format("[%s]", name)
end

local function writtenPriceSuffix(qty, unit)
  if type(unit) ~= "number" or unit < 0 then
    return " — no price"
  end
  local lineTotal = qty * unit
  local fmt = ns.formatMoney or function(c) return tostring(c) .. "c" end
  return string.format(" — %dx %s = %s", qty, fmt(unit), fmt(lineTotal))
end

local function lookupPrice(getPrice, itemId)
  if type(getPrice) ~= "function" or not itemId then return nil end
  local ok, value = pcall(getPrice, itemId)
  if ok and type(value) == "number" and value >= 0 then
    return value
  end
  return nil
end

-- opts.includePrices (default false when omitted, so existing callers
-- stay compact), opts.getPrice(itemId) -> copper or nil, opts.priceAgeText,
-- opts.priceSourceMissing.
function ns.matTrackFormatWrittenMats(tokens, opts)
  local kind = ns.matTrackCraftWriteKind(tokens)
  if not kind then return nil end
  opts = opts or {}
  local withPrices = opts.includePrices == true
  local out = { "  " .. ns.MAT_TRACK_CALC_MARK }
  if kind == "hint" then
    local hint = ns.CALC_UNKNOWN_FLAG or "No recipe seen yet — open your profession window once"
    out[#out + 1] = "  " .. hint
  else
    local needs = {}
    for i = 1, #tokens do
      local tok = tokens[i]
      local rows = ns.matTrackExpandToken(tok)
      if rows then
        for j = 1, #rows do
          local r = rows[j]
          mergeNeed(needs, r.id, r.qty, r.name)
        end
      else
        mergeNeed(needs, tok.id, tok.qty, tok.name)
      end
    end
    local list = {}
    for i = 1, #needs do
      list[i] = needs[needs[i]]
    end
    table.sort(list, function(a, b)
      local na, nb = a.name or "", b.name or ""
      if na ~= nb then return na < nb end
      return (a.id or 0) < (b.id or 0)
    end)
    local total, priced, missing = 0, 0, 0
    for i = 1, #list do
      local r = list[i]
      local qty = r.qty
      if type(qty) == "number" and qty == math.floor(qty) then qty = math.floor(qty) end
      local name = r.name or (ns.calcItemName and ns.calcItemName(r.id)) or "Item"
      local have = 0
      if type(opts.getCount) == "function" then
        local ok, n = pcall(opts.getCount, r.id, name)
        if ok and type(n) == "number" and n >= 0 then
          have = math.floor(n)
        end
      elseif type(opts.bags) == "table" then
        have = ns.matTrackCountFor({ id = r.id, name = name, qty = qty }, opts.bags) or 0
      end
      local line = string.format("  %s %s %d/%d", tostring(qty), writtenItemLink(r.id, name), have, qty)
      if withPrices then
        local unit = lookupPrice(opts.getPrice, r.id)
        line = line .. writtenPriceSuffix(qty, unit)
        if unit then
          total = total + qty * unit
          priced = priced + 1
        else
          missing = missing + 1
        end
      end
      out[#out + 1] = line
    end
    if withPrices then
      if opts.priceSourceMissing == true then
        out[#out + 1] = "  Forever AH Prices is not loaded; items show no price."
      end
      local fmt = ns.formatMoney or function(c) return tostring(c) .. "c" end
      out[#out + 1] = string.format("  Total: %s (%d %s, %d without price)",
        fmt(total), priced, priced == 1 and "item" or "items", missing)
      if type(opts.priceAgeText) == "string" and opts.priceAgeText ~= "" then
        out[#out + 1] = "  " .. opts.priceAgeText
      end
    end
  end
  out[#out + 1] = "  " .. ns.MAT_TRACK_CALC_END
  return out
end


-- True when the note already has a marked Calc mats block.
function ns.matTrackNoteHasCalcMatsBlock(text)
  if type(text) ~= "string" or text == "" then return false end
  local lines = ns.matTrackSplitLines(text)
  for i = 1, #lines do
    if ns.matTrackIsCalcMatsStart(lines[i]) then return true end
  end
  return false
end

-- Rewrite every existing marked Calc mats block from the current opts
-- (same writer as the button). Headings with no block, and notes with
-- no block at all, are left untouched. Returns text, cursor, changed.
function ns.matTrackRefreshExistingCraftMats(text, cursor, opts)
  if type(text) ~= "string" then
    return "", 0, false
  end
  if not ns.matTrackNoteHasCalcMatsBlock(text) then
    cursor = tonumber(cursor) or 0
    if cursor < 0 then cursor = 0 end
    if cursor > #text then cursor = #text end
    return text, cursor, false
  end
  local o = {}
  if type(opts) == "table" then
    for k, v in pairs(opts) do o[k] = v end
  end
  o.existingOnly = true
  return ns.matTrackWriteCraftMats(text, cursor, o)
end

function ns.matTrackWriteCraftMats(text, cursor, opts)
  if type(text) ~= "string" then
    return "", 0, false
  end
  cursor = tonumber(cursor)
  if not cursor or cursor < 0 then cursor = 0 end
  if cursor > #text then cursor = #text end
  local lines = ns.matTrackSplitLines(text)
  if #lines == 0 then
    return text, cursor, false
  end
  -- Byte offset of the start of each source line (0-based).
  local starts = {}
  local acc = 0
  for i = 1, #lines do
    starts[i] = acc
    acc = acc + #lines[i]
    if i < #lines or (text:sub(-1) == "\n") then
      acc = acc + 1
    end
  end
  local out = {}
  local changed = false
  local newCursor = cursor
  local i = 1
  local outLen = 0 -- 0-based length of out so far
  local function emit(line, addNl)
    out[#out + 1] = line
    outLen = outLen + #line
    if addNl then
      outLen = outLen + 1
    end
  end
  while i <= #lines do
    local line = lines[i]
    local tokens = ns.matTrackParseCraftLine(line)
    local kind = tokens and ns.matTrackCraftWriteKind(tokens) or nil
    local blockEnd = ns.matTrackCalcMatsBlockEnd(lines, i + 1)
    local srcStart = starts[i]
    local srcEnd
    if blockEnd then
      srcEnd = starts[blockEnd] + #lines[blockEnd]
    else
      srcEnd = srcStart + #line
    end
    if kind and not (opts and opts.existingOnly and not blockEnd) then
      local body = ns.matTrackFormatWrittenMats(tokens, opts)
      local oldBlock = {}
      if blockEnd then
        for k = i + 1, blockEnd do
          oldBlock[#oldBlock + 1] = lines[k]
        end
      end
      local same = true
      if not body or #oldBlock ~= #body then
        same = false
      else
        for k = 1, #body do
          if oldBlock[k] ~= body[k] then same = false break end
        end
      end
      if not same then changed = true end
      emit(line, true)
      for k = 1, #body do
        emit(body[k], true)
      end
      -- Cursor was on this heading or in its old block: land after the new block.
      if cursor >= srcStart and cursor <= srcEnd then
        newCursor = outLen
      end
      i = (blockEnd or i) + 1
    else
      -- Leave orphaned markers and ordinary lines untouched.
      emit(line, i < #lines or text:sub(-1) == "\n")
      i = i + 1
    end
  end
  -- Preserve a trailing newline if the original had one; avoid adding one
  -- when the last emit already did, and don't drop one when the last line
  -- was a block end.
  local newText = table.concat(out, "\n")
  if text:sub(-1) == "\n" and newText:sub(-1) ~= "\n" then
    newText = newText .. "\n"
  elseif text:sub(-1) ~= "\n" and newText:sub(-1) == "\n" then
    newText = newText:sub(1, -2)
  end
  if not changed then
    return text, cursor, false
  end
  -- If the cursor was after the last rewritten block, map by walking again
  -- is hard; compute from the difference in prefix length at the original
  -- cursor line. Recompute: find the first source line whose start > cursor
  -- and place at the corresponding remaining suffix... Simpler: if newCursor
  -- was not set to a block end (still equals cursor) and text grew before
  -- the cursor, shift it. Re-walk to build a map of source line starts to
  -- output starts for lines that were copied through.
  -- Rebuild output line starts for copied headings and user lines only.
  -- We already set newCursor when the cursor was inside a rewritten span.
  -- For a cursor after a rewritten span, add the net inserted bytes before it.
  -- Cursor already remapped when it sat in a rewritten span. If it sat after
  -- one, add the net inserted bytes of every rewrite that started before it.
  if newCursor == cursor then
    local shift = 0
    local j = 1
    while j <= #lines do
      local srcStart = starts[j]
      if srcStart >= cursor then break end
      local tokens = ns.matTrackParseCraftLine(lines[j])
      local kind = tokens and ns.matTrackCraftWriteKind(tokens) or nil
      local blockEnd = ns.matTrackCalcMatsBlockEnd(lines, j + 1)
      if kind and not (opts and opts.existingOnly and not blockEnd) then
        local body = ns.matTrackFormatWrittenMats(tokens, opts)
        local newLen = #lines[j]
        if body then
          for k = 1, #body do
            newLen = newLen + 1 + #body[k]
          end
        end
        local srcSpanEnd = srcStart + #lines[j]
        if blockEnd then
          srcSpanEnd = starts[blockEnd] + #lines[blockEnd]
        end
        shift = shift + (newLen - (srcSpanEnd - srcStart))
        j = (blockEnd or j) + 1
      else
        j = j + 1
      end
    end
    newCursor = cursor + shift
  end
  if newCursor < 0 then newCursor = 0 end
  if newCursor > #newText then newCursor = #newText end
  return newText, newCursor, true
end


-- Rebuild the note for display only. The returned string is never saved.
-- Line indices (inclusive) of every marked Calc mats block, including
-- the start and end markers. The overlay must leave these lines alone.
function ns.matTrackCalcMatsFrozenLines(lines)
  local frozen = {}
  if type(lines) ~= "table" then return frozen end
  local i = 1
  while i <= #lines do
    if ns.matTrackIsCalcMatsStart(lines[i]) then
      local last = ns.matTrackCalcMatsBlockEnd(lines, i) or i
      for j = i, last do
        frozen[j] = true
      end
      i = last + 1
    else
      i = i + 1
    end
  end
  return frozen
end

-- 0.20.1: 0-based EditBox byte range [a, b] -> inclusive 1-based line range.
-- Any line touched by the selection is included.
function ns.matTrackByteRangeToLines(text, a, b)
  if type(text) ~= "string" then return 1, 1 end
  a = tonumber(a) or 0
  b = tonumber(b) or 0
  if b < a then a, b = b, a end
  if a < 0 then a = 0 end
  if b < 0 then b = 0 end
  if a > #text then a = #text end
  if b > #text then b = #text end
  local function lineAt(pos0)
    local line = 1
    local n = pos0
    if n > #text then n = #text end
    for i = 1, n do
      if text:sub(i, i) == "\n" then line = line + 1 end
    end
    return line
  end
  local startLine = lineAt(a)
  local endPos = a
  if b > a then endPos = b - 1 end
  local endLine = lineAt(endPos)
  if endLine < startLine then endLine = startLine end
  return startLine, endLine
end

-- Line-count floor when GetStringHeight is 0 or stale (hidden overlay, or
-- the same frame before layout). Counts newline lines and estimated wraps.
function ns.matTrackEstimateOverlayHeight(colored, wrap, fontH)
  fontH = tonumber(fontH) or 14
  wrap = tonumber(wrap) or 80
  if wrap < 8 then wrap = 8 end
  local charW = 7
  local per = math.max(1, math.floor(wrap / charW))
  if type(colored) ~= "string" or colored == "" then
    return fontH
  end
  local total = 0
  local src = colored
  if src:sub(-1) ~= "\n" then src = src .. "\n" end
  for line in src:gmatch("(.-)\n") do
    local plain = line
    plain = plain:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
    plain = plain:gsub("|H.-|h", ""):gsub("|h", "")
    local n = math.ceil(#plain / per)
    if n < 1 then n = 1 end
    total = total + n
  end
  if total < 1 then total = 1 end
  return total * fontH
end

local function lineInRange(i, opts)
  if type(opts) ~= "table" or type(opts.lineRange) ~= "table" then return true end
  local sl = tonumber(opts.lineRange.startLine)
  local el = tonumber(opts.lineRange.endLine)
  if not sl or not el then return true end
  return i >= sl and i <= el
end

function ns.matTrackColorNote(text, bags, opts)
  local blocks, lines = ns.matTrackFindBlocks(text)
  if #blocks == 0 then
    return text, blocks, lines
  end
  local frozen = ns.matTrackCalcMatsFrozenLines(lines)
  local paint = {}
  for i = 1, #blocks do
    local b = blocks[i]
    local function skipExpand(lineIndex)
      if frozen[lineIndex] then return true end
      if not lineInRange(lineIndex, opts) then return true end
      return ns.matTrackCalcMatsBlockEnd and ns.matTrackCalcMatsBlockEnd(lines, lineIndex + 1) ~= nil
    end
    -- A heading that already has a written Calc mats block keeps its saved
    -- text. Every line inside the marked block is frozen (passed through
    -- unchanged), so focused and unfocused text stay identical.
    if b.allMats then
      if not skipExpand(b.allMats.line) then
        paint[b.allMats.line] = ns.matTrackFormatLine(b.allMats.tokens, bags)
      end
    end
    for p = 1, #b.parts do
      local part = b.parts[p]
      if not skipExpand(part.line) then
        local anyCraft = false
        if part.tokens then
          for ti = 1, #part.tokens do
            if ns.matTrackExpandToken(part.tokens[ti]) then
              anyCraft = true
              break
            end
          end
        end
        if anyCraft then
          paint[part.line] = ns.matTrackFormatLine(part.tokens, bags)
        else
          paint[part.line] = ns.matTrackFormatPartLine(part, bags)
        end
      end
    end
  end
  local out = {}
  for i = 1, #lines do
    -- Lines inside a marked Calc mats block are already the written
    -- snapshot (have/need, prices, total, age). Do not reformat or
    -- expand them, so focused and unfocused text stay identical.
    -- 0.20.1: a line-range filter leaves every line outside the selection
    -- as the original note text (no color, no expand).
    if frozen[i] or not lineInRange(i, opts) then
      out[i] = lines[i]
    else
      local painted = paint[i] or lines[i]
      if type(lines[i]) == "string" and lines[i]:find("^  ")
          and type(painted) == "string" and not painted:find("^  ") then
        painted = "  " .. painted
      end
      if type(lines[i]) == "string" and type(painted) == "string" then
        local tail = lines[i]:match(" — .*$")
        if tail and not painted:find(tail, 1, true) then
          painted = painted .. tail
        end
      end
      out[i] = painted
    end
  end
  -- Preserve a trailing newline if the original had one.
  local colored = table.concat(out, "\n")
  if type(text) == "string" and text:sub(-1) == "\n" and colored:sub(-1) ~= "\n" then
    colored = colored .. "\n"
  end
  return colored, blocks, lines
end

function ns.matTrackHasTrackable(text)
  local blocks = ns.matTrackFindBlocks(text)
  for i = 1, #blocks do
    if blocks[i].allMats or (blocks[i].parts and #blocks[i].parts > 0) then
      return true
    end
  end
  return false
end

