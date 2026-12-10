-- ForeverPriceNotes 0.3.12: calculator evaluator (pure Lua 5.1, no WoW APIs).
-- Item expressions return combined quantities only (no gold, no AH prices).
-- Typed g/s/c math returns a gold total. Bare numbers are unitless.

local _, ns = ...

ns.CALC_UNKNOWN_FLAG = "No recipe seen yet — open your profession window once"
ns.CALC_UNKNOWN_FLAG_N = "No recipe seen yet — open your profession window once (%d finished items)."

local function trim(s)
  if type(s) ~= "string" then return "" end
  return (s:gsub("^%s+", ""):gsub("%s+$", ""))
end

function ns.formatCalcMoney(copper)
  copper = math.floor(tonumber(copper) or 0)
  local neg = copper < 0
  if neg then copper = -copper end
  local g = math.floor(copper / 10000)
  local s = math.floor((copper % 10000) / 100)
  local c = copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "g" end
  if s > 0 or (g > 0 and c > 0) then parts[#parts + 1] = s .. "s" end
  if c > 0 or #parts == 0 then parts[#parts + 1] = c .. "c" end
  local text = table.concat(parts, " ")
  if neg then text = "-" .. text end
  return text
end

local function genericLink(itemId, name)
  name = name or ns.calcItemName(itemId)
  return string.format("|cffffffff|Hitem:%d::::::::::::::::|h[%s]|h|r", tonumber(itemId) or 0, name)
end

local function addBag(bag, itemId, qty, name, link, unknown)
  itemId = tonumber(itemId)
  qty = tonumber(qty) or 0
  if not itemId or qty == 0 then return end
  local row = bag[itemId]
  if not row then
    row = { id = itemId, qty = 0, name = name or ns.calcItemName(itemId), link = link, unknown = false }
    bag[itemId] = row
    bag[#bag + 1] = itemId
  end
  row.qty = row.qty + qty
  local resolved = ns.calcItemName(itemId, name or row.name)
  if resolved and (not row.name or row.name == "" or (ns.calcIsPlaceholderName and ns.calcIsPlaceholderName(row.name))) then
    row.name = resolved
  end
  if link and not row.link then row.link = link end
  if unknown then row.unknown = true end
end

local noRecipes = false

local function bagFromItem(itemId, qty, name, link)
  local bag = {}
  itemId = tonumber(itemId)
  qty = tonumber(qty) or 1
  if not itemId then return bag end
  if qty > (ns.MAX_QTY or 999999) then qty = ns.MAX_QTY end
  -- Negative qty is kept so subtraction can flip a bag later.
  local recipe = (not noRecipes) and ns.calcRecipeFor and select(1, ns.calcRecipeFor(itemId))
  if type(recipe) == "table" and #recipe > 0 then
    for i = 1, #recipe do
      local r = recipe[i]
      local rq = (tonumber(r.qty) or 0) * qty
      addBag(bag, r.id, rq, ns.calcItemName(r.id, r.name), nil, false)
    end
    return bag
  end
  local known = ns.CALC_KNOWN_MATS and ns.CALC_KNOWN_MATS[itemId]
  local unknown = not known
  addBag(bag, itemId, qty, name or ns.calcItemName(itemId, name), link, unknown)
  return bag
end


local function scaleBag(bag, factor)
  factor = tonumber(factor) or 1
  local out = {}
  for i = 1, #bag do
    local id = bag[i]
    local r = bag[id]
    addBag(out, id, r.qty * factor, r.name, r.link, r.unknown)
  end
  return out
end

local function mergeBags(a, b, sign)
  sign = sign or 1
  local out = {}
  local function eat(src, s)
    for i = 1, #src do
      local id = src[i]
      local r = src[id]
      addBag(out, id, r.qty * s, r.name, r.link, r.unknown)
    end
  end
  eat(a, 1)
  eat(b, sign)
  return out
end

function ns.calcBreakBars(bag)
  if type(bag) ~= "table" then return bag end
  local cur = bag
  for _ = 1, 8 do
    local changed = false
    local nxt = {}
    for i = 1, #cur do
      local id = cur[i]
      local r = cur[id]
      local smelt = ns.calcSmeltFor and select(1, ns.calcSmeltFor(id))
      if type(smelt) ~= "table" then smelt = ns.CALC_SMELT and ns.CALC_SMELT[id] end
      if type(smelt) == "table" and #smelt > 0 and r.qty ~= 0 then
        changed = true
        for j = 1, #smelt do
          local s = smelt[j]
          addBag(nxt, s.id, (tonumber(s.qty) or 0) * r.qty, ns.calcItemName(s.id, s.name), nil, false)
        end
      else
        addBag(nxt, id, r.qty, r.name, r.link, r.unknown)
      end
    end
    cur = nxt
    if not changed then break end
  end
  return cur
end

local function bagLines(bag)
  local rows = {}
  for i = 1, #bag do
    local id = bag[i]
    local r = bag[id]
    if r.qty ~= 0 then
      rows[#rows + 1] = r
    end
  end
  table.sort(rows, function(a, b)
    if a.unknown ~= b.unknown then return not a.unknown end
    local na, nb = a.name or "", b.name or ""
    if na ~= nb then return na < nb end
    return (a.id or 0) < (b.id or 0)
  end)
  return rows
end

-- One-level reagent expansion for a known crafted output. Same quantity
-- math as evaluateCalc (no Break bars, no gold-list CALC_SUBCRAFT).
-- Returns a sorted list of {id, qty, name} or nil if the item is not a craft.
function ns.calcExpandCraft(itemId, qty)
  itemId = tonumber(itemId)
  qty = tonumber(qty) or 1
  if not itemId or qty == 0 then return nil end
  if qty > (ns.MAX_QTY or 999999) then qty = ns.MAX_QTY end
  local recipe = ns.calcRecipeFor and select(1, ns.calcRecipeFor(itemId))
  if type(recipe) ~= "table" or #recipe == 0 then return nil end
  local bag = {}
  for i = 1, #recipe do
    local r = recipe[i]
    addBag(bag, r.id, (tonumber(r.qty) or 0) * qty, ns.calcItemName(r.id, r.name), nil, false)
  end
  return bagLines(bag)
end

local function formatLines(rows)
  local parts, insertParts = {}, {}
  local unknown = {}
  for i = 1, #rows do
    local r = rows[i]
    local name = ns.calcItemName(r.id, r.name)
    local qty = r.qty
    -- Drop leftover fractional display; quantities should be whole.
    if qty == math.floor(qty) then
      qty = math.floor(qty)
    end
    parts[#parts + 1] = string.format("%s [%s]", tostring(qty), name)
    local link = r.link
    if type(link) ~= "string" or link == "" then
      link = genericLink(r.id, name)
    end
    insertParts[#insertParts + 1] = string.format("%s %s", tostring(qty), link)
    if r.unknown then
      local flag = ns.CALC_UNKNOWN_FLAG
      if qty ~= 1 then
        flag = string.format(ns.CALC_UNKNOWN_FLAG_N, qty)
        if qty == 1 then flag = (flag:gsub("finished items", "finished item")) end
      end
      unknown[#unknown + 1] = { id = r.id, name = name, qty = qty, flag = flag }
    end
  end
  return {
    kind = "items",
    lines = rows,
    display = table.concat(parts, ", "),
    insertText = table.concat(insertParts, ", "),
    unknown = unknown,
  }
end

-- ---- money / unitless math ----

local function moneyCopper(num, unit)
  num = tonumber(num) or 0
  if unit == "g" then return num * 10000 end
  if unit == "s" then return num * 100 end
  if unit == "c" then return num end
  return num
end

local function tokenizeMath(s, asMoney)
  local tokens, i, n = {}, 1, #s
  local function peek()
    return s:sub(i, i)
  end
  local function skipSpace()
    while i <= n and s:sub(i, i):find("%s") do i = i + 1 end
  end
  while i <= n do
    skipSpace()
    if i > n then break end
    local ch = peek()
    if ch:find("%d") or (ch == "." and s:sub(i + 1, i + 1):find("%d")) then
      local js, je = s:find("^%d*%.?%d+", i)
      if not js then
        return nil, "I could not read that number."
      end
      local num = tonumber(s:sub(js, je))
      i = je + 1
      skipSpace()
      local unit
      local u = s:sub(i, i):lower()
      if u == "g" or u == "s" or u == "c" then
        unit = u
        i = i + 1
      end
      -- In a gold expression a bare number is a multiplier (20.2g*3), not copper.
      local value, money
      if asMoney and unit then
        value, money = moneyCopper(num, unit), true
      else
        value, money = num, false
      end
      tokens[#tokens + 1] = { kind = "num", value = value, unit = unit, money = money }
    elseif ch == "+" or ch == "-" or ch == "*" or ch == "/" or ch == "(" or ch == ")" then
      tokens[#tokens + 1] = { kind = "op", value = ch }
      i = i + 1
    else
      return nil, "I could not read that expression."
    end
  end
  -- Implicit + between adjacent unit amounts: 58s 11c
  if asMoney then
    local out = {}
    for j = 1, #tokens do
      local t = tokens[j]
      local prev = out[#out]
      if prev and prev.kind == "num" and t.kind == "num" then
        out[#out + 1] = { kind = "op", value = "+" }
      end
      out[#out + 1] = t
    end
    tokens = out
  end
  return tokens
end

-- Values are { m = copper } for money or { s = n } for a unitless factor.
local function evalTokens(tokens, asMoney)
  local pos = 1
  local function peek()
    return tokens[pos]
  end
  local function consume()
    local t = tokens[pos]
    pos = pos + 1
    return t
  end
  local function packNum(tok)
    if asMoney and tok.money then
      return { m = tok.value }
    end
    return { s = tok.value }
  end
  local function neg(v)
    if v.m then return { m = -v.m } end
    return { s = -v.s }
  end
  local function mul(a, b)
    if a.m and b.m then
      return nil, "I cannot multiply two gold amounts. Use g/s/c on the price and a plain number for the quantity."
    end
    if a.m then return { m = a.m * b.s } end
    if b.m then return { m = b.m * a.s } end
    return { s = a.s * b.s }
  end
  local function div(a, b)
    local den = b.m or b.s
    if den == 0 then return nil, "Cannot divide by zero." end
    if a.m and b.s then return { m = a.m / b.s } end
    if a.s and b.s then return { s = a.s / b.s } end
    if a.m and b.m then return { s = a.m / b.m } end
    return nil, "I cannot divide a number by a gold amount."
  end
  local function add(a, b, sign)
    sign = sign or 1
    if a.m and b.m then return { m = a.m + sign * b.m } end
    if a.s and b.s then return { s = a.s + sign * b.s } end
    return nil, "I cannot add a plain number to a gold amount. Give the number a g, s, or c, or use * ."
  end
  local parseExpr, parseTerm, parseFactor
  function parseFactor()
    local t = peek()
    if not t then return nil, "That expression is incomplete." end
    if t.kind == "op" and t.value == "-" then
      consume()
      local v, err = parseFactor()
      if err then return nil, err end
      return neg(v)
    end
    if t.kind == "op" and t.value == "+" then
      consume()
      return parseFactor()
    end
    if t.kind == "op" and t.value == "(" then
      consume()
      local v, err = parseExpr()
      if err then return nil, err end
      local cl = peek()
      if not cl or cl.kind ~= "op" or cl.value ~= ")" then
        return nil, "A closing parenthesis is missing."
      end
      consume()
      return v
    end
    if t.kind == "num" then
      consume()
      return packNum(t)
    end
    return nil, "I could not read that expression."
  end
  function parseTerm()
    local v, err = parseFactor()
    if err then return nil, err end
    while true do
      local t = peek()
      if not t or t.kind ~= "op" or (t.value ~= "*" and t.value ~= "/") then break end
      local op = consume().value
      local r, e2 = parseFactor()
      if e2 then return nil, e2 end
      if op == "*" then
        v, err = mul(v, r)
      else
        v, err = div(v, r)
      end
      if err then return nil, err end
    end
    return v
  end
  function parseExpr()
    local v, err = parseTerm()
    if err then return nil, err end
    while true do
      local t = peek()
      if not t or t.kind ~= "op" or (t.value ~= "+" and t.value ~= "-") then break end
      local op = consume().value
      local r, e2 = parseTerm()
      if e2 then return nil, e2 end
      v, err = add(v, r, op == "-" and -1 or 1)
      if err then return nil, err end
    end
    return v
  end
  local v, err = parseExpr()
  if err then return nil, err end
  if peek() then return nil, "I could not read that expression." end
  return v
end

local function hasMoneySuffix(s)
  -- A unit letter after a number, not inside a link (links are stripped first).
  return s:find("%d%s*[gGsScC]") or s:find("%d%s*%.%d+%s*[gGsScC]")
end

-- ---- item expressions ----

-- 0.3.18: a quest (link or exact title) becomes its item objectives with counts.
-- Count source, best first: the live quest log (numRequired), the quest's own
-- objective text ("4 Ornate Mithril Helms, ..."), a stored count, else 1 (flagged).
local questSeen = nil

local function escapePattern(s)
  return (s:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0"))
end

-- "Bring 3 Warsong Gulch Marks of Honor", "12 of Zanzil's Mixture",
-- "10 packs of Stolen Supplies": case-insensitive, each word may be plural.
local function countInText(ot, name)
  local low = ot:lower()
  local words = {}
  for w in name:lower():gmatch("%S+") do words[#words + 1] = escapePattern(w) .. "e?s?" end
  if #words == 0 then return nil end
  local body = table.concat(words, "%s+")
  local pats = { "(%d+)%s+" .. body, "(%d+)%s+of%s+" .. body, "(%d+)%s+%a+%s+of%s+" .. body }
  for i = 1, #pats do
    local n = tonumber(low:match(pats[i]))
    if n then return n end
  end
  return nil
end

local function questLoaded()
  if ns.Quest_IsLoaded and ns.Quest_IsLoaded() then return true end
  if not ns.Quest_EnsureLoaded then return false end
  if InCombatLockdown and InCombatLockdown() then return false end
  local ok, v = pcall(ns.Quest_EnsureLoaded)
  return ok and v == true
end

function ns.calcQuestItems(questID)
  questID = tonumber(questID)
  if not questID then return nil, nil, "That quest link has no quest id." end
  if not questLoaded() then
    return nil, nil, "Quest data is not loaded yet (it loads out of combat)."
  end
  local q = ns.Quest_Get and ns.Quest_Get(questID)
  if type(q) ~= "table" then return nil, nil, "That quest is not in the quest data." end
  local ot = q.ot
  if type(ot) == "table" then
    local parts = {}
    for i = 1, #ot do if type(ot[i]) == "string" then parts[#parts + 1] = ot[i] end end
    ot = table.concat(parts, " ")
  end
  if type(ot) ~= "string" then ot = "" end
  local live = ns.Quest_LiveObjectives and ns.Quest_LiveObjectives(questID)
  local items = {}
  if type(q.o) == "table" then
    for i = 1, #q.o do
      local row = q.o[i]
      if type(row) == "table" and row[1] == "i" and tonumber(row[2]) then
        local id, name = tonumber(row[2]), type(row[3]) == "string" and row[3] or nil
        local qty, src
        if name and type(live) == "table" then
          for j = 1, #live do
            local lo = live[j]
            if type(lo.text) == "string" and lo.required and lo.text:find(name, 1, true) then
              qty, src = lo.required, "quest log"
              break
            end
          end
        end
        if not qty and name and ot ~= "" then
          local n = countInText(ot, name)
          if n then qty, src = n, "quest text" end
        end
        if not qty and tonumber(row[4]) then qty, src = tonumber(row[4]), "quest data" end
        if not qty and not ot:find("%d") then qty, src = 1, "quest text" end
        if not qty then qty, src = 1, "count unknown" end
        items[#items + 1] = { id = id, name = ns.calcItemName(id, name), qty = qty, src = src }
      end
    end
  end
  if #items == 0 then return nil, q.n, "That quest has no items to collect or make." end
  return items, q.n
end

-- Exact quest title (case-insensitive). Prefers a quest on your log, then your faction.
local titleIndex = nil
function ns.calcQuestByTitle(title)
  if type(title) ~= "string" or title == "" then return nil end
  if not questLoaded() then return nil end
  local data = ns.Quest_Data and ns.Quest_Data()
  if type(data) ~= "table" or type(data.q) ~= "table" then return nil end
  if not titleIndex or titleIndex.data ~= data then
    titleIndex = { data = data, by = {} }
    for id, q in pairs(data.q) do
      if type(q) == "table" and type(q.n) == "string" and type(q.o) == "table" then
        local hasItem = false
        for i = 1, #q.o do if type(q.o[i]) == "table" and q.o[i][1] == "i" then hasItem = true; break end end
        if hasItem then
          local k = q.n:lower()
          local list = titleIndex.by[k]
          if not list then list = {}; titleIndex.by[k] = list end
          list[#list + 1] = id
        end
      end
    end
  end
  local list = titleIndex.by[title:lower()]
  if not list then return nil end
  table.sort(list)
  local faction
  if UnitFactionGroup then
    local ok, f = pcall(UnitFactionGroup, "player")
    if ok and type(f) == "string" then faction = f end
  end
  local best, bestScore = nil, -1
  for i = 1, #list do
    local id = list[i]
    local q = data.q[id]
    local score = 0
    if ns.Quest_IsOnLog and ns.Quest_IsOnLog(id) then score = score + 2 end
    if faction and ns.Quest_MatchesFaction and ns.Quest_MatchesFaction(q.ra, faction, false) then score = score + 1 end
    if score > bestScore then best, bestScore = id, score end
  end
  return best
end

local function noteQuest(questID, title, items)
  if not questSeen then return end
  for i = 1, #questSeen do if questSeen[i].id == questID then return end end
  questSeen[#questSeen + 1] = { id = questID, title = title, items = items }
end

local function bagFromQuest(t)
  local items, title, err = ns.calcQuestItems(t.questID)
  if not items then return nil, err end
  noteQuest(t.questID, title or t.name, items)
  local bag = {}
  for i = 1, #items do
    local it = items[i]
    bag = mergeBags(bag, bagFromItem(it.id, it.qty, it.name, nil), 1)
  end
  return bag
end

-- Implicit operators between values typed or inserted side by side:
--   "4 [Helm]" and "4x [Helm]" multiply; "[Helm] [Boots]" and the calculator's
--   own result text "16 [Mithril Bar], 2 [Truesilver Bar]" add.
local function isValueEnd(t)
  return t.kind == "num" or t.kind == "item" or t.kind == "quest" or (t.kind == "op" and t.value == ")")
end
local function isValueStart(t)
  return t.kind == "num" or t.kind == "item" or t.kind == "quest" or (t.kind == "op" and t.value == "(")
end
local function joinTokens(raw)
  local out = {}
  for i = 1, #raw do
    local t = raw[i]
    if t.soft then
      -- A separator: drop at the start, after an operator, or when repeated.
      local prev = out[#out]
      if prev and isValueEnd(prev) then out[#out + 1] = { kind = "op", value = "+" } end
    else
      local prev = out[#out]
      if prev and isValueEnd(prev) and isValueStart(t) and not (prev.kind == "num" and t.kind == "num") then
        if prev.kind == "num" then
          out[#out + 1] = { kind = "op", value = "*" }
        else
          out[#out + 1] = { kind = "op", value = "+" }
        end
      end
      out[#out + 1] = t
    end
  end
  -- A trailing separator ("..., ") is dropped.
  local last = out[#out]
  if last and last.kind == "op" and last.value == "+" and raw[#raw] and raw[#raw].soft then
    out[#out] = nil
  end
  return out
end


local function tokenizeItems(s, links)
  -- Replace each found link with a placeholder, then tokenise numbers and ops.
  local pieces = {}
  local last = 1
  for i = 1, #links do
    local info = links[i]
    if info.start > last then
      pieces[#pieces + 1] = { kind = "text", value = s:sub(last, info.start - 1) }
    end
    if info.kind == "quest" then
      pieces[#pieces + 1] = { kind = "quest", link = info.link, questID = info.questID, name = info.name }
      last = info.stop + 1
    else
    local id = info.id or ns.itemIdFromLink(info.link)
    local name = info.name or (ns.itemNameFromLink and ns.itemNameFromLink(info.link))
    if not id and ns.calcItemIdForRecipeLink then
      id = ns.calcItemIdForRecipeLink(info.link)
    end
    if not id and info.recipeID and ns.calcOutputForRecipe then
      local row = ns.calcOutputForRecipe(info.recipeID)
      if row then id = row.itemID; name = name or row.name; if row.link then info.link = row.link end end
    end
    pieces[#pieces + 1] = { kind = "item", link = info.link, id = id, name = name }
    last = info.stop + 1
    end
  end
  if last <= #s then
    pieces[#pieces + 1] = { kind = "text", value = s:sub(last) }
  end
  local tokens = {}
  for p = 1, #pieces do
    local piece = pieces[p]
    if piece.kind == "quest" then
      if not piece.questID then
        return nil, "That quest link has no quest id."
      end
      tokens[#tokens + 1] = piece
    elseif piece.kind == "item" then
      if not piece.id then
        return nil, "That item link has no item id."
      end
      tokens[#tokens + 1] = piece
    else
      local text = piece.value or ""
      local i, n = 1, #text
      while i <= n do
        local ch = text:sub(i, i)
        if ch == "\n" then
          tokens[#tokens + 1] = { kind = "op", value = "+", soft = true }
          i = i + 1
        elseif ch:find("%s") then
          i = i + 1
        elseif ch:find("%d") or (ch == "." and text:sub(i + 1, i + 1):find("%d")) then
          local js, je = text:find("^%d*%.?%d+", i)
          local num = tonumber(text:sub(js, je))
          tokens[#tokens + 1] = { kind = "num", value = num }
          i = je + 1
        elseif ch == "+" or ch == "-" or ch == "*" or ch == "/" or ch == "(" or ch == ")" then
          tokens[#tokens + 1] = { kind = "op", value = ch }
          i = i + 1
        elseif ch == "[" then
          -- A plain "[Item Name]" (copied result text) when the name is known.
          local close = text:find("]", i + 1, true)
          local nm = close and text:sub(i + 1, close - 1)
          local id = nm and ns.calcItemIdByName and ns.calcItemIdByName(nm)
          if not id then
            return nil, nm and ("I do not know the item [" .. nm .. "]. Shift-click it instead.") or "A closing ] is missing."
          end
          tokens[#tokens + 1] = { kind = "item", id = id, name = nm }
          i = close + 1
        elseif ch == "," or ch == ";" then
          tokens[#tokens + 1] = { kind = "op", value = "+", soft = true }
          i = i + 1
        elseif ch == "=" then
          i = i + 1
        elseif (ch == "x" or ch == "X") and not text:sub(i - 1, i - 1):find("%a")
            and not text:sub(i + 1, i + 1):find("%a") then
          -- "4x [Helm]", "4 x [Helm]", "[Helm] x4"
          tokens[#tokens + 1] = { kind = "op", value = "*" }
          i = i + 1
        elseif text:sub(i, i + 1) == "\195\151" then
          -- the multiplication sign
          tokens[#tokens + 1] = { kind = "op", value = "*" }
          i = i + 2
        else
          return nil, "I could not read that expression."
        end
      end
    end
  end
  return joinTokens(tokens)
end

local function evalItemTokens(tokens)
  local pos = 1
  local function peek() return tokens[pos] end
  local function consume()
    local t = tokens[pos]
    pos = pos + 1
    return t
  end
  local parseExpr, parseTerm, parseFactor
  function parseFactor()
    local t = peek()
    if not t then return nil, "That expression is incomplete." end
    if t.kind == "op" and t.value == "-" then
      consume()
      local v, err = parseFactor()
      if err then return nil, err end
      if type(v) == "number" then return -v end
      return scaleBag(v, -1)
    end
    if t.kind == "op" and t.value == "+" then
      consume()
      return parseFactor()
    end
    if t.kind == "op" and t.value == "(" then
      consume()
      local v, err = parseExpr()
      if err then return nil, err end
      local cl = peek()
      if not cl or cl.kind ~= "op" or cl.value ~= ")" then
        return nil, "A closing parenthesis is missing."
      end
      consume()
      return v
    end
    if t.kind == "num" then
      consume()
      return t.value
    end
    if t.kind == "item" then
      consume()
      return bagFromItem(t.id, 1, t.name, t.link)
    end
    if t.kind == "quest" then
      consume()
      return bagFromQuest(t)
    end
    return nil, "I could not read that expression."
  end
  local function mul(a, b)
    if type(a) == "number" and type(b) == "number" then return a * b end
    if type(a) == "number" and type(b) == "table" then return scaleBag(b, a) end
    if type(b) == "number" and type(a) == "table" then return scaleBag(a, b) end
    return nil, "I can only multiply an item by a number."
  end
  function parseTerm()
    local v, err = parseFactor()
    if err then return nil, err end
    while true do
      local t = peek()
      if not t or t.kind ~= "op" or (t.value ~= "*" and t.value ~= "/") then break end
      local op = consume().value
      local r, e2 = parseFactor()
      if e2 then return nil, e2 end
      if op == "/" then
        if type(r) ~= "number" then return nil, "I can only divide by a number." end
        if r == 0 then return nil, "Cannot divide by zero." end
        if type(v) == "number" then v = v / r else v = scaleBag(v, 1 / r) end
      else
        local p, e3 = mul(v, r)
        if e3 then return nil, e3 end
        v = p
      end
    end
    return v
  end
  function parseExpr()
    local v, err = parseTerm()
    if err then return nil, err end
    while true do
      local t = peek()
      if not t or t.kind ~= "op" or (t.value ~= "+" and t.value ~= "-") then break end
      local op = consume().value
      local r, e2 = parseTerm()
      if e2 then return nil, e2 end
      if type(v) == "number" or type(r) == "number" then
        if type(v) == "number" and type(r) == "number" then
          if op == "+" then v = v + r else v = v - r end
        else
          return nil, "I cannot add a number to an item. Use * for a quantity."
        end
      else
        v = mergeBags(v, r, op == "-" and -1 or 1)
      end
    end
    return v
  end
  local v, err = parseExpr()
  if err then return nil, err end
  if peek() then return nil, "I could not read that expression." end
  return v
end

function ns.evaluateCalc(text, opts)
  opts = opts or {}
  text = trim(text)
  if text == "" then
    return { kind = "empty", display = "", insertText = "" }
  end
  local links = (ns.findCalcLinks and ns.findCalcLinks(text)) or (ns.findItemLinks and ns.findItemLinks(text)) or {}
  local tokens, err
  if #links == 0 and text:find("%a%a") and not text:find("[%[%]]") then
    -- A typed quest title, optionally with a count: "The Art of the Armorsmith", "2 x Title".
    local n, title = text:match("^(%d*)%s*[xX%*]?%s+(.-)%s*=?$")
    if not title or title == "" then n, title = "", text:match("^(.-)%s*=?$") end
    local qid = ns.calcQuestByTitle and ns.calcQuestByTitle(title)
    if qid then
      tokens = {}
      if tonumber(n) then
        tokens[1] = { kind = "num", value = tonumber(n) }
        tokens[2] = { kind = "op", value = "*" }
      end
      tokens[#tokens + 1] = { kind = "quest", questID = qid, name = title }
    end
  end
  if #links > 0 or tokens or text:find("%[.-%]") then
    if not tokens then
      tokens, err = tokenizeItems(text, links)
    end
    if err then return { kind = "error", message = err, display = err } end
    noRecipes = opts.noRecipes == true
    questSeen = {}
    local okEval, bag, e2 = pcall(evalItemTokens, tokens)
    noRecipes = false
    local quests = questSeen
    questSeen = nil
    if not okEval then return { kind = "error", message = "I could not read that expression.", display = "I could not read that expression." } end
    if e2 then return { kind = "error", message = e2, display = e2 } end
    if type(bag) == "number" then
      -- Item expression that reduced to a bare number (unusual). Treat as unitless.
      local n = bag
      if n == math.floor(n) then n = math.floor(n) end
      return { kind = "number", value = n, display = tostring(n), insertText = tostring(n) }
    end
    if opts.breakBars then
      bag = ns.calcBreakBars(bag)
    end
    local result = formatLines(bagLines(bag))
    if #quests > 0 then result.quests = quests end
    return result
  end
  local asMoney = hasMoneySuffix(text) and true or false
  tokens, err = tokenizeMath(text, asMoney)
  if err then return { kind = "error", message = err, display = err } end
  local value, e2 = evalTokens(tokens, asMoney)
  if e2 then return { kind = "error", message = e2, display = e2 } end
  if asMoney then
    if not value.m then
      -- A gold-looking string reduced to a bare number (e.g. 10g / 10g).
      local n = value.s
      if type(n) == "number" and n == math.floor(n) then n = math.floor(n) end
      return { kind = "number", value = n, display = tostring(n), insertText = tostring(n) }
    end
    local copper = value.m
    if copper >= 0 then copper = math.floor(copper + 0.5) else copper = -math.floor(-copper + 0.5) end
    return {
      kind = "money",
      copper = copper,
      display = ns.formatCalcMoney(copper),
      insertText = ns.formatCalcMoney(copper),
      plain = tostring(copper),
    }
  end
  local n = value.s or value.m
  if type(n) == "number" and n == math.floor(n) then n = math.floor(n) end
  local display = tostring(n)
  return { kind = "number", value = n, display = display, insertText = display }
end
