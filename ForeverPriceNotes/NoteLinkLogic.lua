-- NoteLinkLogic.lua (0.3.34): keep quest (and item) links alive across
-- Cmd/Ctrl+C, X and V in the notes box. Pure logic, no WoW API calls.
--
-- Tim (28 Nov 2026, t6481u): "if i copy paste a quest, it removes the
-- linkage". Measured: nothing in our OnTextChanged, undo or save path
-- strips |H codes (Core.lua edit OnTextChanged, NotesEdit_OnTextChanged,
-- savedTextFor). The link is lost by the client clipboard: the EditBox
-- copies the text the player sees, "[The Mithril Kid]", without the
-- |cffffff00|Hquest:2773:40|h...|h|r codes, and addons cannot read or
-- write the clipboard (lesson 47). A client that does keep the codes
-- would paste them escaped ("||Hquest:..."), shown as raw code text.
--
-- So after a paste (one user text change that inserts several characters)
-- we look only at the pasted range and:
--   * turn an escaped link "||cff..||Hquest:..||h[T]||h||r" back into a link;
--   * turn a plain "[T]" back into the link it came from, when exactly one
--     known link has that title (links in any note, links cut this
--     session, then quests in the log). Ambiguous or unknown: left as typed.
-- The repair is one write on the next frame (never from OnTextChanged,
-- lesson 13) and it is folded into the paste's own undo step (lesson 47),
-- so one Cmd+Z removes the whole paste.
local _, ns = ...

ns.NOTE_LINK_PASTE_MIN = 3 -- "[x]" is the shortest pasted link title
ns.NOTE_LINK_TYPES = { quest = true, item = true }

-- Common prefix/suffix diff. Returns the first changed index s (1-based)
-- and the inserted range in `new` (s..ne) and removed range in `old` (s..oe).
function ns.NoteLinks_Diff(old, new)
  if type(old) ~= "string" then old = "" end
  if type(new) ~= "string" then new = "" end
  local lo, ln = #old, #new
  local m = math.min(lo, ln)
  local p = 0
  while p < m and old:byte(p + 1) == new:byte(p + 1) do p = p + 1 end
  local s = 0
  while s < m - p and old:byte(lo - s) == new:byte(ln - s) do s = s + 1 end
  return p + 1, ln - s, lo - s
end

-- Every |H link of a kept type in text. Each entry: a, b (byte range incl.
-- an optional leading |c colour and trailing |r), link, kind, payload,
-- title, id (number for quests).
function ns.NoteLinks_Find(text)
  local out = {}
  if type(text) ~= "string" then return out end
  local pos = 1
  while true do
    local ha, hb, kind, payload, title = text:find("|H(%a+):([^|]*)|h%[([^%]]*)%]|h", pos)
    if not ha then break end
    local a, b = ha, hb
    -- A real link is not escaped: "||H" is literal text.
    local escaped = ha > 1 and text:sub(ha - 1, ha - 1) == "|"
    if not escaped and ns.NOTE_LINK_TYPES[kind] then
      if a > 10 and text:sub(a - 10, a - 9) == "|c" and text:sub(a - 8, a - 1):match("^%x%x%x%x%x%x%x%x$")
          and text:sub(a - 11, a - 11) ~= "|" then
        a = a - 10
      end
      if text:sub(b + 1, b + 2) == "|r" then b = b + 2 end
      out[#out + 1] = {
        a = a, b = b, link = text:sub(a, b), kind = kind, payload = payload,
        title = title, id = kind == "quest" and tonumber(payload:match("^(%d+)")) or nil,
      }
    end
    pos = hb + 1
  end
  return out
end

-- Add the links in text to a memory table: memory[title][key] = link.
function ns.NoteLinks_Remember(memory, text)
  if type(memory) ~= "table" then return memory end
  local found = ns.NoteLinks_Find(text)
  for i = 1, #found do
    local f = found[i]
    if f.title ~= "" then
      local key = f.kind .. ":" .. (f.id and tostring(f.id) or f.payload)
      memory[f.title] = memory[f.title] or {}
      memory[f.title][key] = f.link
    end
  end
  return memory
end

-- The one link a title maps to, or nil when unknown or ambiguous.
function ns.NoteLinks_Lookup(memory, title)
  local set = type(memory) == "table" and memory[title] or nil
  if type(set) ~= "table" then return nil end
  local only, n = nil, 0
  for _, link in pairs(set) do
    n = n + 1
    only = link
  end
  if n == 1 then return only end
  return nil
end

local function overlaps(a, b, s, e)
  return a <= e and b >= s
end

-- Plan the repairs for the pasted range s..e of text. resolve(title) returns
-- a link string or nil. Returns a list of { a, b, link } (ascending, no
-- overlaps) and the quest IDs of every link inside the pasted range after
-- the repair (intact, unescaped or relinked).
function ns.NoteLinks_Plan(text, s, e, resolve)
  local reps, quests, seenQ = {}, {}, {}
  if type(text) ~= "string" or not s or not e or e < s then return reps, quests end
  local function addQuest(link)
    local p = ns.parseQuestLink and ns.parseQuestLink(link)
    local id = p and p.questID
    if id and not seenQ[id] then seenQ[id] = true; quests[#quests + 1] = id end
  end
  local taken = {}
  local function free(a, b)
    for i = 1, #taken do
      if overlaps(a, b, taken[i][1], taken[i][2]) then return false end
    end
    return true
  end
  -- 1) Links already intact in the pasted range (a client that keeps codes).
  local intact = ns.NoteLinks_Find(text)
  for i = 1, #intact do
    local f = intact[i]
    taken[#taken + 1] = { f.a, f.b }
    if overlaps(f.a, f.b, s, e) and f.kind == "quest" then addQuest(f.link) end
  end
  -- 2) Escaped links: ||cXXXXXXXX||Hkind:payload||h[T]||h||r
  local pos = 1
  while true do
    local ha, hb, kind, payload, title = text:find("||H(%a+):([^|]*)||h%[([^%]]*)%]||h", pos)
    if not ha then break end
    pos = hb + 1
    local a, b = ha, hb
    local color = (kind == "item") and "|cffffffff" or "|cffffff00"
    local pre = a > 11 and text:sub(a - 11, a - 1) or ""
    if pre:match("^||c%x%x%x%x%x%x%x%x$") then
      color = "|c" .. pre:sub(4)
      a = a - 11
    end
    if text:sub(b + 1, b + 3) == "||r" then b = b + 3 end
    if ns.NOTE_LINK_TYPES[kind] and overlaps(a, b, s, e) and free(a, b) and title ~= "" then
      local link = string.format("%s|H%s:%s|h[%s]|h|r", color, kind, payload, title)
      reps[#reps + 1] = { a = a, b = b, link = link }
      taken[#taken + 1] = { a, b }
      if kind == "quest" then addQuest(link) end
    end
  end
  -- 3) Plain "[Title]" the player sees after a clipboard copy.
  if type(resolve) == "function" then
    pos = 1
    while true do
      local a, b, title = text:find("%[([^%[%]|\n]+)%]", pos)
      if not a then break end
      pos = b + 1
      -- "[T]" right after "|h" is the visible part of a link (or of an
      -- escaped one, left alone when it could not be repaired).
      if overlaps(a, b, s, e) and free(a, b) and text:sub(a - 2, a - 1) ~= "|h" then
        local link = resolve(title)
        if type(link) == "string" and link:find("|H", 1, true) then
          reps[#reps + 1] = { a = a, b = b, link = link }
          taken[#taken + 1] = { a, b }
          if link:find("|Hquest:", 1, true) then addQuest(link) end
        end
      end
    end
  end
  table.sort(reps, function(x, y) return x.a < y.a end)
  return reps, quests
end

-- Apply repairs; map the cursor (a 0-based offset: bytes 1..cursor sit
-- before it) through them. A cursor inside a repaired range lands after it.
function ns.NoteLinks_Apply(text, reps, cursor)
  cursor = tonumber(cursor) or 0
  if type(text) ~= "string" or type(reps) ~= "table" or #reps == 0 then return text, cursor end
  local parts, last, shift, placed = {}, 1, 0, nil
  for i = 1, #reps do
    local r = reps[i]
    parts[#parts + 1] = text:sub(last, r.a - 1)
    parts[#parts + 1] = r.link
    last = r.b + 1
    if not placed then
      if cursor >= r.b then
        shift = shift + #r.link - (r.b - r.a + 1)
      elseif cursor >= r.a then
        placed = r.a - 1 + shift + #r.link
      end
    end
  end
  parts[#parts + 1] = text:sub(last)
  return table.concat(parts), placed or (cursor + shift)
end

-- One paste: old -> new text. memory is the session link memory (titles of
-- links seen in notes or cut). logTitles: { [title] = { link, ... } } for
-- quests in the log. Returns newText (or nil when nothing to repair),
-- newCursor, quest IDs pasted. Typing one character never relinks.
function ns.NoteLinks_OnPaste(old, new, cursor, memory, logTitles)
  local s, ne = ns.NoteLinks_Diff(old, new)
  if ne - s + 1 < ns.NOTE_LINK_PASTE_MIN then return nil, cursor, {} end
  local function resolve(title)
    local link = ns.NoteLinks_Lookup(memory, title)
    if link then return link end
    -- A title that some link in memory already claims ambiguously stays plain.
    if type(memory) == "table" and type(memory[title]) == "table" and next(memory[title]) then return nil end
    local q = type(logTitles) == "table" and logTitles[title] or nil
    if type(q) == "table" and #q == 1 then return q[1] end
    return nil
  end
  local reps, quests = ns.NoteLinks_Plan(new, s, ne, resolve)
  if #reps == 0 then return nil, cursor, quests end
  local text, cur = ns.NoteLinks_Apply(new, reps, cursor)
  return text, cur, quests
end

-- Quests pasted into tab `tabId` that should be tracked there: tracked in
-- another note already, not yet tracked here. Never untracks anything.
function ns.NoteLinks_TrackPlan(db, tabId, questIds)
  local want = {}
  if type(db) ~= "table" or type(db.tabs) ~= "table" or type(questIds) ~= "table" then return want end
  local here, elsewhere = {}, {}
  for i = 1, #db.tabs do
    local t = db.tabs[i]
    local ids = ns.normalizeLinkedQuests and ns.normalizeLinkedQuests(t.linkedQuests) or {}
    for j = 1, #ids do
      if tostring(t.id) == tostring(tabId) then here[ids[j]] = true else elsewhere[ids[j]] = true end
    end
  end
  local seen = {}
  for i = 1, #questIds do
    local id = tonumber(questIds[i])
    if id and not seen[id] and elsewhere[id] and not here[id] then
      seen[id] = true
      want[#want + 1] = id
    end
  end
  return want
end
