-- Notes 0.17.0: copy chat into Notes. Pure logic (no frames), shared by
-- ChatCopy.lua and the kit check, so the tests run the same code the UI runs.
--
-- Every chat string goes through ns.ChatCopy_Plain first: a secret value
-- (SecretInChatMessagingLockdown on most CHAT_MSG_* events, Forever 1.60.1
-- ChatInfoDocumentation) is never compared, concatenated, indexed or saved.
local _, ns = ...

ns.CHAT_COPY_CAP = 200 -- most recent lines kept / shown
ns.CHAT_COPY_SECRET_LINE = "[hidden chat line]"
-- Forever 1.60.1: some Battle.net presence lines are C++ KStrings.
-- issecretvalue is false and Lua sees a plain string, but EditBox:SetText
-- silently rejects any combined text that contains even one of them.
ns.CHAT_COPY_PROTECTED_LINE = "[protected Battle.net line]"

local function isSecret(v)
  local f = _G.issecretvalue
  if type(f) ~= "function" then return false end
  local ok, r = pcall(f, v)
  if not ok then return true end
  return r == true
end
ns.ChatCopy_IsSecret = isSecret

-- v if it is a plain string, else nil.
function ns.ChatCopy_Plain(v)
  if isSecret(v) then return nil end
  if type(v) ~= "string" then return nil end
  return v
end

-- Events captured into the ring buffer (fallback source). Player and NPC
-- chat, channels, system, loot and money. Never addon messages.
ns.CHAT_COPY_EVENTS = {
  "CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE", "CHAT_MSG_TEXT_EMOTE",
  "CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM", "CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
  "CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER", "CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
  "CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
  "CHAT_MSG_GUILD", "CHAT_MSG_OFFICER", "CHAT_MSG_CHANNEL",
  "CHAT_MSG_MONSTER_SAY", "CHAT_MSG_MONSTER_YELL", "CHAT_MSG_MONSTER_EMOTE", "CHAT_MSG_MONSTER_WHISPER",
  "CHAT_MSG_MONSTER_PARTY", "CHAT_MSG_RAID_BOSS_EMOTE", "CHAT_MSG_RAID_BOSS_WHISPER",
  "CHAT_MSG_SYSTEM", "CHAT_MSG_LOOT", "CHAT_MSG_MONEY", "CHAT_MSG_SKILL",
  "CHAT_MSG_COMBAT_XP_GAIN", "CHAT_MSG_COMBAT_HONOR_GAIN", "CHAT_MSG_COMBAT_FACTION_CHANGE",
}

local TAG = {
  CHAT_MSG_SAY = "Say", CHAT_MSG_YELL = "Yell", CHAT_MSG_EMOTE = "", CHAT_MSG_TEXT_EMOTE = "",
  CHAT_MSG_WHISPER = "Whisper", CHAT_MSG_WHISPER_INFORM = "To", CHAT_MSG_BN_WHISPER = "Whisper",
  CHAT_MSG_BN_WHISPER_INFORM = "To", CHAT_MSG_PARTY = "Party", CHAT_MSG_PARTY_LEADER = "Party",
  CHAT_MSG_RAID = "Raid", CHAT_MSG_RAID_LEADER = "Raid", CHAT_MSG_RAID_WARNING = "Raid Warning",
  CHAT_MSG_INSTANCE_CHAT = "Instance", CHAT_MSG_INSTANCE_CHAT_LEADER = "Instance",
  CHAT_MSG_GUILD = "Guild", CHAT_MSG_OFFICER = "Officer",
  CHAT_MSG_MONSTER_SAY = "", CHAT_MSG_MONSTER_YELL = "", CHAT_MSG_MONSTER_EMOTE = "",
  CHAT_MSG_MONSTER_WHISPER = "Whisper", CHAT_MSG_MONSTER_PARTY = "Party",
  CHAT_MSG_RAID_BOSS_EMOTE = "", CHAT_MSG_RAID_BOSS_WHISPER = "",
}
local NO_SENDER = {
  CHAT_MSG_SYSTEM = true, CHAT_MSG_LOOT = true, CHAT_MSG_MONEY = true, CHAT_MSG_SKILL = true,
  CHAT_MSG_COMBAT_XP_GAIN = true, CHAT_MSG_COMBAT_HONOR_GAIN = true, CHAT_MSG_COMBAT_FACTION_CHANGE = true,
}

-- One ring line from a chat event. Returns text, hidden.
-- hidden = true when the text (or a name the line needs) is secret: the
-- caller stores the placeholder, never the secret.
function ns.ChatCopy_FormatEvent(event, text, sender, channel)
  if isSecret(text) then return ns.CHAT_COPY_SECRET_LINE, true end
  local plainText = ns.ChatCopy_Plain(text)
  if plainText == nil then return ns.CHAT_COPY_SECRET_LINE, true end
  if NO_SENDER[event] then return plainText, false end
  if event == "CHAT_MSG_TEXT_EMOTE" then return plainText, false end
  if isSecret(sender) then return ns.CHAT_COPY_SECRET_LINE, true end
  local name = ns.ChatCopy_Plain(sender)
  if name == nil and sender ~= nil then return ns.CHAT_COPY_SECRET_LINE, true end
  if name and name ~= "" then
    -- "Name-Realm" -> "Name"
    name = name:match("^([^%-]+)") or name
  end
  local tag = TAG[event]
  if event == "CHAT_MSG_CHANNEL" then
    local ch = ns.ChatCopy_Plain(channel)
    tag = (ch and ch ~= "") and ch or "Channel"
  end
  local head = ""
  if tag and tag ~= "" then head = "[" .. tag .. "] " end
  if name and name ~= "" then
    if event == "CHAT_MSG_WHISPER_INFORM" or event == "CHAT_MSG_BN_WHISPER_INFORM" then
      return head .. "To " .. name .. ": " .. plainText, false
    end
    if event == "CHAT_MSG_MONSTER_EMOTE" or event == "CHAT_MSG_RAID_BOSS_EMOTE" then
      if plainText:find("%s", 1, true) then
        local safeName = name:gsub("%%", "%%%%")
        return (plainText:gsub("%%s", safeName)), false
      end
      return name .. " " .. plainText, false
    end
    if event == "CHAT_MSG_EMOTE" then
      return name .. " " .. plainText, false
    end
    return head .. name .. ": " .. plainText, false
  end
  return head .. plainText, false
end

-- Ring buffer: { lines = {}, hidden = n, cap = n }. Oldest first.
function ns.ChatCopy_RingNew(cap)
  return { lines = {}, hidden = 0, cap = tonumber(cap) or ns.CHAT_COPY_CAP }
end

function ns.ChatCopy_RingPush(ring, line, hidden)
  if type(ring) ~= "table" or type(line) ~= "string" then return end
  local lines = ring.lines
  lines[#lines + 1] = line
  if hidden then ring.hidden = (ring.hidden or 0) + 1 end
  local cap = ring.cap or ns.CHAT_COPY_CAP
  while #lines > cap do
    if lines[1] == ns.CHAT_COPY_SECRET_LINE and (ring.hidden or 0) > 0 then ring.hidden = ring.hidden - 1 end
    table.remove(lines, 1)
  end
end

-- Visible text: drop color codes, links keep their bracket text, textures /
-- atlases go, "||" stays one "|". Only call on a plain string.
function ns.ChatCopy_Strip(s)
  if type(s) ~= "string" then return "" end
  local out, i, n = {}, 1, #s
  while i <= n do
    local c = s:sub(i, i)
    if c ~= "|" then
      local j = s:find("|", i, true) or (n + 1)
      out[#out + 1] = s:sub(i, j - 1)
      i = j
    else
      local k = s:sub(i + 1, i + 1)
      if k == "|" then
        out[#out + 1] = "|"
        i = i + 2
      elseif k == "c" then
        if s:sub(i + 2, i + 2) == "n" then
          local e = s:find(":", i + 2, true)
          i = e and (e + 1) or (i + 2)
        elseif s:sub(i + 2, i + 9):match("^%x%x%x%x%x%x%x%x$") then
          i = i + 10
        else
          out[#out + 1] = "|"
          i = i + 1
        end
      elseif k == "r" then
        i = i + 2
      elseif k == "H" then
        local h1 = s:find("|h", i + 2, true)
        if h1 then
          local h2 = s:find("|h", h1 + 2, true)
          if h2 then
            out[#out + 1] = s:sub(h1 + 2, h2 - 1)
            i = h2 + 2
          else
            i = h1 + 2
          end
        else
          i = i + 2
        end
      elseif k == "h" then
        i = i + 2
      elseif k == "T" then
        local e = s:find("|t", i + 2, true)
        i = e and (e + 2) or (n + 1)
      elseif k == "A" then
        local e = s:find("|a", i + 2, true)
        i = e and (e + 2) or (n + 1)
      elseif k == "K" then
        -- secret-string wrapper |K...|k: never show its contents
        local e = s:find("|k", i + 2, true)
        out[#out + 1] = "?"
        i = e and (e + 2) or (n + 1)
      elseif k == "n" then
        out[#out + 1] = "\n"
        i = i + 2
      else
        out[#out + 1] = "|"
        i = i + 1
      end
    end
  end
  return table.concat(out)
end

-- lines (oldest first) -> the box text. keepCodes keeps |c / |H codes.
function ns.ChatCopy_Join(lines, keepCodes)
  local out = {}
  for i = 1, #(lines or {}) do
    local l = lines[i]
    if type(l) == "string" then
      out[#out + 1] = keepCodes and l or ns.ChatCopy_Strip(l)
    end
  end
  return table.concat(out, "\n")
end

-- Read the General chat history through the plain ScrollingMessageFrame
-- methods (read only: GetNumMessages / GetMessageInfo write nothing in the
-- Forever 1.60.1 source). Returns lines, hidden, ok.
-- ok = false when the frame or methods are missing or error.
function ns.ChatCopy_ReadFrame(frame, cap)
  cap = tonumber(cap) or ns.CHAT_COPY_CAP
  if type(frame) ~= "table" and type(frame) ~= "userdata" then return nil, 0, false end
  if type(frame.GetNumMessages) ~= "function" or type(frame.GetMessageInfo) ~= "function" then
    return nil, 0, false
  end
  local okN, n = pcall(frame.GetNumMessages, frame)
  if not okN or isSecret(n) then return nil, 0, false end
  n = tonumber(n)
  if not n then return nil, 0, false end
  n = math.floor(n)
  -- GetMessageInfo(1) is the oldest line, GetMessageInfo(n) the newest
  -- (ScrollingMessageFrame.lua: index n - i + 1 of a buffer whose index 1 is newest).
  local first = math.max(1, n - cap + 1)
  local lines, hidden = {}, 0
  for i = first, n do
    local okM, text = pcall(frame.GetMessageInfo, frame, i)
    if not okM then return nil, 0, false end
    if isSecret(text) then
      lines[#lines + 1] = ns.CHAT_COPY_SECRET_LINE
      hidden = hidden + 1
    else
      local plain = ns.ChatCopy_Plain(text)
      if plain ~= nil then
        lines[#lines + 1] = plain
      elseif text ~= nil then
        lines[#lines + 1] = ns.CHAT_COPY_SECRET_LINE
        hidden = hidden + 1
      end
    end
  end
  return lines, hidden, true
end

-- Pick the active chat tab when readable, else fall back to ChatFrame1 (General).
-- Read-only: checks only GetNumMessages / GetMessageInfo and plain frame.name.
function ns.ChatCopy_PickFrame(selected, fallback)
  local function readable(f)
    return (type(f) == "table" or type(f) == "userdata")
      and type(f.GetNumMessages) == "function"
      and type(f.GetMessageInfo) == "function"
  end
  local chosen = readable(selected) and selected or (readable(fallback) and fallback or nil)
  if not chosen then return nil, nil end
  local tabName = ns.ChatCopy_Plain(chosen.name)
  if tabName and tabName == "" then tabName = nil end
  return chosen, tabName
end

-- Pick the source: chat frame history first, ring buffer when the frame
-- cannot be read or holds nothing. Returns lines, hidden, source.
function ns.ChatCopy_Collect(frame, ring, cap)
  local lines, hidden, ok = ns.ChatCopy_ReadFrame(frame, cap)
  if ok and lines and #lines > 0 then return lines, hidden, "chat" end
  local out = {}
  if type(ring) == "table" and type(ring.lines) == "table" then
    for i = 1, #ring.lines do out[i] = ring.lines[i] end
  end
  return out, (type(ring) == "table" and ring.hidden) or 0, "captured"
end

-- The line that holds byte position pos (0-based cursor) of text.
function ns.ChatCopy_LineAt(text, pos)
  if type(text) ~= "string" then return "" end
  pos = tonumber(pos) or #text
  if pos < 0 then pos = 0 end
  if pos > #text then pos = #text end
  local s = 1
  while true do
    local nl = text:find("\n", s, true)
    local e = nl and (nl - 1) or #text
    if pos <= e or not nl then return text:sub(s, e) end
    s = nl + 1
  end
end

-- Selection [a, b) recorded by a drag / Select All, only if it belongs to
-- the text now in the box. Returns the selected text or nil.
function ns.ChatCopy_Selection(text, sel)
  if type(text) ~= "string" or type(sel) ~= "table" or sel.text ~= text then return nil end
  local a, b = tonumber(sel.a), tonumber(sel.b)
  if not a or not b then return nil end
  if b < a then a, b = b, a end
  if a < 0 then a = 0 end
  if b > #text then b = #text end
  if b <= a then return nil end
  local piece = text:sub(a + 1, b)
  if piece:match("^%s*$") then return nil end
  return piece
end

-- Popup layout (pure). Coordinates from the popup's TOPLEFT, y down.
-- Returns { w, h, rects = { {name, x, y, w, h, label} } }.
ns.CHAT_COPY_MIN_W, ns.CHAT_COPY_MIN_H = 360, 240
ns.CHAT_COPY_DEF_W, ns.CHAT_COPY_DEF_H = 480, 340
function ns.ChatCopy_Plan(w, h)
  w = math.max(ns.CHAT_COPY_MIN_W, math.floor(tonumber(w) or ns.CHAT_COPY_DEF_W))
  h = math.max(ns.CHAT_COPY_MIN_H, math.floor(tonumber(h) or ns.CHAT_COPY_DEF_H))
  local rects = {}
  local function add(name, x, y, rw, rh, label)
    rects[#rects + 1] = { name = name, x = x, y = y, w = rw, h = rh, label = label }
  end
  add("popup", 0, 0, w, h)
  add("title", 12, 8, 120, 16, "Copy chat")
  add("closeX", w - 26, 4, 22, 20, "X")
  -- top row: Refresh, Select All, Links toggle
  add("refresh", 12, 30, 70, 20, "Refresh")
  add("selectAll", 86, 30, 76, 20, "Select All")
  add("links", 166, 30, 110, 20, "Links: Keep")
  -- text area with a reserved 22 px scroll gutter on the right
  local top, bottom = 56, h - 60
  add("scroll", 12, top, w - 24, bottom - top)
  add("gutter", w - 12 - 22, top, 22, bottom - top)
  add("text", 14, top + 2, w - 24 - 22 - 6, bottom - top - 4)
  -- bottom rows: status, then buttons
  add("status", 12, h - 56, w - 24, 16)
  local by = h - 34
  add("insert", 12, by, 110, 22, "Insert into note")
  add("insertLine", 126, by, 84, 22, "Insert line")
  add("close", w - 22 - 64, by, 64, 22, "Close") -- left of the resize grip
  add("grip", w - 18, h - 18, 16, 16)
  return { w = w, h = h, rects = rects }
end

local function overlap(a, b)
  return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h
end

-- Issues of one popup plan: overlaps, outside, gutter over text.
function ns.ChatCopy_PlanIssues(p)
  local issues = {}
  local byName = {}
  for i = 1, #p.rects do byName[p.rects[i].name] = p.rects[i] end
  for i = 1, #p.rects do
    local r = p.rects[i]
    if r.name ~= "popup" then
      if r.x < 0 or r.y < 0 or r.x + r.w > p.w or r.y + r.h > p.h then
        issues[#issues + 1] = r.name .. " outside the popup"
      end
      for j = i + 1, #p.rects do
        local o = p.rects[j]
        if o.name ~= "popup" and overlap(r, o) then
          -- the text sits inside the scroll; the gutter is inside the scroll too
          local inside = (r.name == "scroll" and (o.name == "text" or o.name == "gutter"))
            or (o.name == "scroll" and (r.name == "text" or r.name == "gutter"))
          if not inside then issues[#issues + 1] = r.name .. " overlaps " .. o.name end
        end
      end
    end
  end
  local t, g = byName.text, byName.gutter
  if t and g and t.x + t.w > g.x then issues[#issues + 1] = "text runs into the scroll gutter" end
  if byName.insertLine and byName.close and byName.insertLine.x + byName.insertLine.w > byName.close.x then
    issues[#issues + 1] = "bottom buttons overlap"
  end
  return issues
end
