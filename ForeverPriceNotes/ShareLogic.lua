-- ForeverPriceNotes 0.3.35 (GB-41): share a note, a section, a selection or
-- a quest chain to chat. Pure logic, no frames and no sends:
--   * Share_Clean   one line of note text -> chat-safe text: item, quest,
--                   spell, enchant, achievement and talent links stay whole
--                   (with their colour); our own |Hfpnmap: links and any
--                   other link become the plain "[Label]"; colours outside
--                   links, |T textures, |A atlases, |K strings and stray
--                   pipes are removed ("||" typed by the player -> "/").
--   * Share_Split   lines -> numbered parts "(1/3) ..." that each fit the
--                   chat limit (255 bytes per message, link codes counted:
--                   lesson 54), split on line, then word boundaries, never
--                   inside a link or a UTF-8 character.
--   * Share_Destinations  what the player can send to right now, from a
--                   snapshot of game state (names, never Battle.net IDs).
--   * Share_Gap     seconds between parts (throttle).
local _, ns = ...

ns.SHARE_MAX_BYTES = 255        -- one chat message, codes included
ns.SHARE_MAX_PARTS = 20         -- more than this asks the player to trim
ns.SHARE_PREFIX_RESERVE = 8     -- "(20/20) "
ns.SHARE_JOIN = "  ·  "         -- between note lines packed into one part
ns.SHARE_RECENT_MAX = 8
ns.SHARE_LINK_KINDS = { item = true, quest = true, spell = true, enchant = true,
  achievement = true, talent = true }

local function utf8Cut(s, maxBytes)
  -- Longest prefix of s within maxBytes that ends on a character boundary.
  if #s <= maxBytes then return s, "" end
  local cut = maxBytes
  while cut > 0 do
    local c = s:byte(cut + 1)
    if not c or c < 0x80 or c >= 0xC0 then break end
    cut = cut - 1
  end
  return s:sub(1, cut), s:sub(cut + 1)
end
ns.Share_Utf8Cut = utf8Cut

-- Tokens of one line: { t = "text"|"link", s = chat text, label = visible }.
-- keepLinks = false turns every link into its label (Battle.net whispers).
function ns.Share_Tokens(line, keepLinks)
  local out = {}
  local buf = {}
  local function flush()
    if #buf > 0 then
      out[#out + 1] = { t = "text", s = table.concat(buf), label = table.concat(buf) }
      buf = {}
    end
  end
  line = tostring(line or "")
  local i, n = 1, #line
  local pendingColor = nil
  while i <= n do
    local c = line:sub(i, i)
    if c ~= "|" then
      local b = line:byte(i)
      if b and (b < 32 or b == 127) then
        if b == 9 then buf[#buf + 1] = " " end
      else
        buf[#buf + 1] = c
      end
      i = i + 1
    else
      local d = line:sub(i + 1, i + 1)
      if d == "|" then
        buf[#buf + 1] = "/"
        i = i + 2
      elseif d == "c" or d == "C" then
        local hex = line:match("^|[cC](%x%x%x%x%x%x%x%x)", i)
        local named = (not hex) and line:match("^|[cC](n[^:|]*:)", i)
        if hex then
          pendingColor = "|c" .. hex
          i = i + 10
        elseif named then
          pendingColor = "|c" .. named
          i = i + 2 + #named
        else
          i = i + 2
        end
        -- A colour only survives as part of a link; keep it pending.
        if line:sub(i, i + 1) ~= "|H" then pendingColor = nil end
      elseif d == "H" then
        local ls, le, payload, label = line:find("^|H([^|]*)|h(.-)|h", i)
        if not ls then
          i = i + 2
        else
          local kind = payload:match("^(%a+):")
          local tail = le
          local closed = line:sub(le + 1, le + 2) == "|r"
          if closed then tail = le + 2 end
          flush()
          local plain = label
          if plain == "" then plain = "[link]" end
          if keepLinks ~= false and kind and ns.SHARE_LINK_KINDS[kind] and pendingColor and closed
              and label:match("^%[.+%]$") then
            out[#out + 1] = { t = "link", s = pendingColor .. line:sub(ls, tail), label = label, kind = kind }
          else
            out[#out + 1] = { t = "text", s = plain, label = plain }
          end
          pendingColor = nil
          i = tail + 1
        end
      elseif d == "r" or d == "R" then
        i = i + 2
      elseif d == "T" then
        local e = line:find("|t", i + 2, true)
        i = e and (e + 2) or (i + 2)
      elseif d == "A" then
        local e = line:find("|a", i + 2, true)
        i = e and (e + 2) or (i + 2)
      elseif d == "K" then
        local e = line:find("|k", i + 2, true)
        i = e and (e + 2) or (i + 2)
      elseif d == "n" then
        buf[#buf + 1] = " "
        i = i + 2
      else
        -- "|h", "|t" without a start, or anything else: drop the pipe.
        i = i + 2
      end
    end
  end
  flush()
  -- Merge neighbouring text tokens.
  local merged = {}
  for k = 1, #out do
    local tk = out[k]
    local last = merged[#merged]
    if tk.t == "text" and last and last.t == "text" then
      last.s = last.s .. tk.s
      last.label = last.label .. tk.label
    else
      merged[#merged + 1] = tk
    end
  end
  return merged
end

function ns.Share_Clean(line, keepLinks)
  local toks = ns.Share_Tokens(line, keepLinks)
  local s = {}
  for i = 1, #toks do s[#s + 1] = toks[i].s end
  local text = table.concat(s)
  text = text:gsub("%s+$", ""):gsub("^%s+", "")
  text = text:gsub("  +", " ")
  return text
end

-- Visible text of chat-safe text (what the reader sees).
function ns.Share_Visible(s)
  s = tostring(s or "")
  s = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:|]*:", ""):gsub("|r", "")
  s = s:gsub("|H[^|]*|h(.-)|h", "%1")
  return s
end

-- Is every link in s whole: |c..|H..|h[..]|h|r, nothing cut?
function ns.Share_LinksWhole(s)
  s = tostring(s or "")
  local opens = select(2, s:gsub("|H", ""))
  local whole = 0
  for _ in s:gmatch("|c[^|]*|H[^|]*|h%[[^%]]*%]|h|r") do whole = whole + 1 end
  if opens ~= whole then return false end
  -- No stray single pipes outside those links.
  local rest = s:gsub("|c[^|]*|H[^|]*|h%[[^%]]*%]|h|r", "")
  return not rest:find("|", 1, true)
end

-- Units for packing one line: words and whole links; sp = a space came
-- before it in the line.
local LINK_AT = "^|c[^|]*|H[^|]*|h%[[^%]]*%]|h|r"
local function units(text)
  local u, pos, sp = {}, 1, false
  while pos <= #text do
    local c = text:sub(pos, pos)
    if c:match("%s") then
      sp = true
      pos = pos + 1
    else
      local ls, le = text:find(LINK_AT, pos)
      if ls then
        u[#u + 1] = { s = text:sub(ls, le), sp = sp, link = true }
        pos = le + 1
      else
        local e = pos
        while e <= #text do
          if text:sub(e, e):match("%s") then break end
          if e > pos and text:find(LINK_AT, e) then break end
          e = e + 1
        end
        u[#u + 1] = { s = text:sub(pos, e - 1), sp = sp }
        pos = e
      end
      sp = false
    end
  end
  return u
end

-- Split one cleaned line into pieces of at most budget bytes.
local function splitLine(text, budget)
  if #text <= budget then return { text } end
  local pieces, cur = {}, ""
  local us = units(text)
  for i = 1, #us do
    local w = us[i]
    local sep = (cur ~= "" and w.sp) and " " or ""
    if #cur + #sep + #w.s <= budget then
      cur = cur .. sep .. w.s
    else
      if cur ~= "" then pieces[#pieces + 1] = cur end
      cur = w.s
      if #cur > budget then
        if w.link then
          -- A link longer than a whole message: send its label instead.
          cur = ns.Share_Visible(w.s)
        end
        while #cur > budget do
          local a, b = utf8Cut(cur, budget)
          pieces[#pieces + 1] = a
          cur = b
        end
      end
    end
  end
  if cur ~= "" then pieces[#pieces + 1] = cur end
  return pieces
end

-- lines: raw note lines. Returns parts (final strings, numbered when more
-- than one) and info { count, tooMany, empty }.
function ns.Share_Split(lines, opts)
  opts = opts or {}
  local maxB = opts.maxBytes or ns.SHARE_MAX_BYTES
  local keepLinks = opts.keepLinks ~= false
  local cleaned = {}
  for i = 1, #(lines or {}) do
    local c = ns.Share_Clean(lines[i], keepLinks)
    if c ~= "" then cleaned[#cleaned + 1] = c end
  end
  if #cleaned == 0 then return {}, { count = 0, empty = true } end
  local function pack(budget)
    local bodies, cur = {}, ""
    for i = 1, #cleaned do
      local pieces = splitLine(cleaned[i], budget)
      for k = 1, #pieces do
        local p = pieces[k]
        local sep = (cur ~= "") and ns.SHARE_JOIN or ""
        if k > 1 and cur ~= "" then
          -- continuation of a long line starts its own part
          bodies[#bodies + 1] = cur
          cur, sep = "", ""
        end
        if cur ~= "" and #cur + #sep + #p > budget then
          bodies[#bodies + 1] = cur
          cur, sep = "", ""
        end
        cur = cur .. sep .. p
      end
    end
    if cur ~= "" then bodies[#bodies + 1] = cur end
    return bodies
  end
  local bodies = pack(maxB)
  if #bodies > 1 then bodies = pack(maxB - ns.SHARE_PREFIX_RESERVE) end
  local parts = {}
  for i = 1, #bodies do
    if #bodies > 1 then
      parts[i] = string.format("(%d/%d) %s", i, #bodies, bodies[i])
    else
      parts[i] = bodies[i]
    end
  end
  return parts, { count = #parts, tooMany = #parts > ns.SHARE_MAX_PARTS }
end

-- Seconds to wait after sending msg before the next part.
function ns.Share_Gap(msg)
  local b = #(tostring(msg or ""))
  local g = b / 400
  if g < 1.0 then g = 1.0 end
  return g
end

-- Chat types the client only sends from a click or key press (hardware
-- event): one part per click (lesson 54).
ns.SHARE_NEEDS_CLICK = { SAY = true, YELL = true, CHANNEL = true }

-- A whisper target typed by the player: "Name" or "Name-Realm".
function ns.Share_ValidName(s)
  s = tostring(s or ""):gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" or #s > 60 then return nil end
  local name, realm = s:match("^([^%-]+)%-(.+)$")
  if not name then name = s end
  if name:find("[%s%c|%d%p]") then return nil end
  if realm and realm:find("[%c|]") then return nil end
  return s
end

-- Battle.net name to show: account name when it is plain text, else the
-- BattleTag without its "#1234"; never an ID.
function ns.Share_BNName(info)
  if type(info) ~= "table" then return nil end
  local n = info.accountName
  if type(n) == "string" and n ~= "" and not n:find("|", 1, true) then return n end
  local tag = info.battleTag
  if type(tag) == "string" and tag ~= "" then return (tag:gsub("#%d+$", "")) end
  return nil
end

-- st: { inGroup, inRaid, inGuild, channels = { {num, name} }, bn = { {id,
-- name, char, online} }, lockdown }. Returns rows { key, label, chatType,
-- target, needsClick, enabled, why, bnID }.
function ns.Share_Destinations(st)
  st = st or {}
  local rows = {}
  local function add(r) rows[#rows + 1] = r end
  add({ key = "WHISPER", label = "Whisper", chatType = "WHISPER", enabled = true, needsName = true })
  add({ key = "PARTY", label = "Party", chatType = "PARTY", enabled = st.inGroup == true,
    why = "You are not in a group." })
  add({ key = "RAID", label = "Raid", chatType = "RAID", enabled = st.inRaid == true, why = "You are not in a raid." })
  add({ key = "GUILD", label = "Guild", chatType = "GUILD", enabled = st.inGuild == true,
    why = "You are not in a guild." })
  add({ key = "OFFICER", label = "Officer", chatType = "OFFICER", enabled = st.inGuild == true,
    why = "You are not in a guild.", note = "Your rank must allow officer chat." })
  add({ key = "SAY", label = "Say", chatType = "SAY", enabled = true, needsClick = true })
  for i = 1, #(st.channels or {}) do
    local ch = st.channels[i]
    local num, name = tonumber(ch.num), tostring(ch.name or "")
    if num and name ~= "" and not name:find("^Community:") then
      local short = name:gsub(" %- .*$", "")
      add({ key = "CHANNEL" .. num, label = num .. ". " .. short, chatType = "CHANNEL", target = num,
        enabled = true, needsClick = true })
    end
  end
  for i = 1, #(st.bn or {}) do
    local f = st.bn[i]
    if f.name and f.name ~= "" then
      local label = "BN: " .. f.name .. ((f.char and f.char ~= "") and (" (" .. f.char .. ")") or "")
      add({ key = "BN:" .. f.name .. ":" .. i, label = label, chatType = "BN", bnID = f.id,
        enabled = f.online == true, why = "Offline on Battle.net.", plainOnly = true })
    end
  end
  if st.lockdown then
    for i = 1, #rows do rows[i].enabled = false; rows[i].why = "Chat is locked right now (encounter)." end
  end
  return rows
end

-- Remember a whisper name (most recent first, no duplicates, capped).
function ns.Share_RememberName(list, name)
  local out = { name }
  for i = 1, #(list or {}) do
    if type(list[i]) == "string" and list[i]:lower() ~= name:lower() and #out < ns.SHARE_RECENT_MAX then
      out[#out + 1] = list[i]
    end
  end
  return out
end

-- Lines of a quest chain, in order, by name.
function ns.Share_ChainLines(id)
  id = tonumber(id)
  if not id or not ns.Quest_Get then return {} end
  local q = ns.Quest_Get(id)
  local lines = {}
  local g = ns.Quest_AttuneGroupOf and ns.Quest_AttuneGroupOf(id)
  if g then
    lines[1] = string.format("%s attunement (%d %s):", g.raid, g.total, g.total == 1 and "quest" or "quests")
    for i = 1, #g.ids do
      local qq = ns.Quest_Get(g.ids[i])
      lines[#lines + 1] = string.format("%s. %s", ns.Quest_AttuneStepText(g, g.ids[i]),
        qq and qq.n or "Unnamed quest")
    end
    return lines
  end
  local chain = ns.Quest_Chain and ns.Quest_Chain(id) or {}
  if #chain <= 1 then
    lines[1] = string.format("Quest: %s (no chain in the quest data)", q and q.n or "Unnamed quest")
    return lines
  end
  lines[1] = string.format("%s chain (%d %s):", q and q.n or "Quest", #chain, #chain == 1 and "step" or "steps")
  for i = 1, #chain do
    local qq = ns.Quest_Get(chain[i].id)
    lines[#lines + 1] = string.format("%d. %s", i, qq and qq.n or "Unnamed quest")
  end
  return lines
end

-- Section of text around a byte position: the lines between blank lines.
function ns.Share_Section(text, pos)
  text = tostring(text or "")
  pos = tonumber(pos) or 0
  local lines, starts = {}, {}
  local at = 1
  for line in (text .. "\n"):gmatch("(.-)\n") do
    lines[#lines + 1] = line
    starts[#starts + 1] = at
    at = at + #line + 1
  end
  local cur = #lines
  for i = 1, #lines do
    if pos < starts[i] + #lines[i] + 1 then cur = i break end
  end
  local function blank(i) return not lines[i] or lines[i]:match("^%s*$") ~= nil end
  if blank(cur) then
    -- On a blank line: the section below, else above.
    local j = cur
    while j <= #lines and blank(j) do j = j + 1 end
    if j > #lines then
      j = cur
      while j >= 1 and blank(j) do j = j - 1 end
    end
    cur = j
  end
  if cur < 1 or cur > #lines then return {} end
  local a, b = cur, cur
  while a > 1 and not blank(a - 1) do a = a - 1 end
  while b < #lines and not blank(b + 1) do b = b + 1 end
  local out = {}
  for i = a, b do out[#out + 1] = lines[i] end
  return out
end

-- Selected text, widened so no link is cut (a, b: 0-based highlight ends).
function ns.Share_SelectionText(text, a, b)
  text = tostring(text or "")
  a, b = tonumber(a), tonumber(b)
  if not a or not b then return nil end
  if b < a then a, b = b, a end
  if a < 0 then a = 0 end
  if b > #text then b = #text end
  if b <= a then return nil end
  local s, e = a + 1, b
  local pos = 1
  while true do
    local ls, le = text:find("|H[^|]*|h.-|h", pos)
    if not ls then break end
    local cs = ls
    local before = text:sub(1, ls - 1)
    local cpos = before:find("|[cC][n%x][^|]*$")
    if cpos then cs = cpos end
    local ce = le
    if text:sub(le + 1, le + 2) == "|r" then ce = le + 2 end
    if cs <= e and ce >= s then
      if cs < s then s = cs end
      if ce > e then e = ce end
    end
    pos = le + 1
  end
  return text:sub(s, e)
end

function ns.Share_SplitLines(text)
  local out = {}
  for line in (tostring(text or "") .. "\n"):gmatch("(.-)\n") do out[#out + 1] = line end
  return out
end
