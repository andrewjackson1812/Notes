-- QuestTrackLogic.lua (0.3.33): pure logic for "Track quest" inside a note.
-- Tim (28 Nov 2026, t6477u/t6478u): "an option in Notes, similar to
-- calc/track where i click track quest and it keeps track of all the kills
-- i need / items for the quests ... inside the Note itself".
--
-- Design: the tracked quests are a separate rendered block docked inside
-- the notes column under the typed text. It is never written into the note
-- text, so typing, undo/redo, Calc mats and SavedVariables never see it
-- (lessons 9, 13, 47). The tracked list is tab.linkedQuests (quest IDs kept
-- in SavedVariables); every row the player sees is a NAME, never an ID.
--
-- No WoW API calls in this file: the UI passes a `src` table so the kit can
-- run every branch offline.
local _, ns = ...

ns.QT_HEAD_H = 22      -- block title row ("Tracked quests (3)")
ns.QT_ROW_H = 16       -- one quest or objective row
ns.QT_PAD = 4          -- bottom padding
ns.QT_MIN_NOTE_H = 72  -- the typed note keeps at least this much height
ns.QT_SHARE_MAX = 0.5  -- the block never takes more than half the column
ns.QT_UNTRACK_W = 58   -- "Untrack" button on each quest row
ns.QT_ICON_W = 12      -- tick column on objective rows
ns.QT_INDENT = 14      -- objective rows sit under their quest
ns.QT_PICKER_ROWS = 14 -- picker rows visible before it scrolls
ns.QT_NAME_MIN_W = 110 -- below this a quest row uses the short status

local function str(s)
  if type(s) ~= "string" then return nil end
  s = s:gsub("^%s+", ""):gsub("%s+$", "")
  if s == "" then return nil end
  return s
end

-- Never show a raw ID: true when a label is only digits, "ID 123",
-- "[123]", "Quest 123", "item:123" or similar.
function ns.QT_LooksLikeId(s)
  if type(s) ~= "string" then return true end
  local t = s:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
  t = t:gsub("^%s+", ""):gsub("%s+$", "")
  if t == "" then return true end
  if t:match("^%[?%d+%]?$") then return true end
  local low = t:lower()
  if low:match("^id%s*:?%s*%d+$") or low:match("^quest%s*#?%s*%d+$")
      or low:match("^item%s*[:#]?%s*%d+$") or low:match("^npc%s*[:#]?%s*%d+$")
      or low:match("^creature%s*[:#]?%s*%d+$") or low:match("^object%s*[:#]?%s*%d+$") then
    return true
  end
  return false
end

-- Parse one quest-log objective line. Forever's own Vanilla quest log and
-- quest watch read GetQuestLogLeaderBoard(j, questIndex) -> text, type,
-- finished; text reads "Defias Thug slain: 4/15" or "Linen Cloth: 6/10".
-- Mainline-style "4/15 Defias Thug slain" is accepted too.
function ns.QT_ParseLeader(text, typ, finished)
  local o = { kind = "text" }
  if typ == "monster" then o.kind = "kill"
  elseif typ == "item" then o.kind = "item"
  elseif typ == "object" then o.kind = "object"
  elseif typ == "event" then o.kind = "event"
  elseif typ == "reputation" then o.kind = "rep"
  elseif typ == "player" then o.kind = "player" end
  local t = str(text)
  if not t then
    o.name = nil
  else
    local name, have, need = t:match("^(.-)%s*:%s*(%d+)%s*/%s*(%d+)%s*$")
    if not name then
      have, need, name = t:match("^(%d+)%s*/%s*(%d+)%s+(.+)$")
    end
    if name then
      o.name = str(name)
      o.have = tonumber(have)
      o.need = tonumber(need)
    else
      o.name = t
    end
  end
  if o.have and o.need then
    o.done = o.have >= o.need
  else
    o.done = finished == true or finished == 1
  end
  return o
end

local KIND_FALLBACK = {
  kill = "Unnamed creature", item = "Unnamed item", object = "Unnamed object",
  event = "Objective", rep = "Reputation", player = "Players", text = "Objective",
}

-- Build the display model for the tracked quest IDs.
--   src.logInfo(id)   -> nil, or { title, level, complete, failed,
--                        objectives = { {text, type, finished} or
--                        {text, finished, have, need} } }
--   src.questDB(id)   -> QuestDB row (q.n, q.lv, q.o, q.ot) or nil
--   src.isCompleted(id) -> true when already turned in
--   src.itemCount(itemId) -> bag count or nil
--   src.itemName(itemId)  -> client item name or nil
--   src.levelLabel(id, level) -> "[12]" style label (optional)
function ns.QT_BuildModel(ids, src)
  src = src or {}
  local model = {}
  for i = 1, #(ids or {}) do
    local id = tonumber(ids[i])
    if id then
      local live = src.logInfo and src.logInfo(id) or nil
      local q = src.questDB and src.questDB(id) or nil
      local m = { id = id, objs = {} }
      m.title = (live and str(live.title)) or (type(q) == "table" and str(q.n)) or nil
      if not m.title or ns.QT_LooksLikeId(m.title) then m.title = "Unnamed quest" end
      m.level = (live and tonumber(live.level)) or (type(q) == "table" and tonumber(q.lv)) or nil
      if live then
        m.inLog = true
        if live.failed then
          m.status = "failed"
        elseif live.complete then
          m.status = "ready"
        else
          m.status = "inlog"
        end
        local objs = live.objectives or {}
        for j = 1, #objs do
          local lo = objs[j]
          local o
          if lo.have ~= nil or lo.need ~= nil then
            o = ns.QT_ParseLeader(lo.text, lo.type, lo.finished)
            o.have = tonumber(lo.have) or o.have
            o.need = tonumber(lo.need) or o.need
            if o.have and o.need then o.done = o.have >= o.need or lo.finished == true end
          else
            o = ns.QT_ParseLeader(lo.text, lo.type, lo.finished)
          end
          if not o.name or ns.QT_LooksLikeId(o.name) then
            o.name = KIND_FALLBACK[o.kind] or "Objective"
          end
          m.objs[#m.objs + 1] = o
        end
        if m.status == "ready" then
          for j = 1, #m.objs do m.objs[j].done = true end
        end
      else
        m.inLog = false
        if src.isCompleted and src.isCompleted(id) then
          m.status = "done"
        else
          m.status = "notinlog"
        end
        if type(q) == "table" and type(q.o) == "table" then
          for j = 1, #q.o do
            local row = q.o[j]
            if type(row) == "table" then
              local typ, oid, name, cnt = row[1], tonumber(row[2]), str(row[3]), tonumber(row[4])
              local o = { need = cnt }
              if typ == "i" then
                o.kind = "item"
                if (not name or ns.QT_LooksLikeId(name)) and oid and src.itemName then
                  name = str(src.itemName(oid))
                end
                o.itemId = oid
                if oid and src.itemCount then o.have = tonumber(src.itemCount(oid)) end
              elseif typ == "c" then
                o.kind = "kill"
              elseif typ == "o" then
                o.kind = "object"
              else
                o.kind = "text"
              end
              if not name or ns.QT_LooksLikeId(name) then
                name = KIND_FALLBACK[o.kind] or "Objective"
              end
              if o.kind == "kill" then name = name .. " slain" end
              o.name = name
              if m.status == "done" then
                o.done = true
              elseif o.have and o.need then
                o.done = o.have >= o.need
              else
                o.done = false
              end
              m.objs[#m.objs + 1] = o
            end
          end
        end
        if #m.objs == 0 and type(q) == "table" then
          local ot = q.ot
          if type(ot) == "string" then ot = { ot } end
          if type(ot) == "table" then
            for j = 1, #ot do
              local t = str(ot[j])
              if t and not ns.QT_LooksLikeId(t) then
                m.objs[#m.objs + 1] = { kind = "text", name = t, done = m.status == "done" }
              end
            end
          end
        end
      end
      m.levelLabel = src.levelLabel and src.levelLabel(id, m.level) or (m.level and ("[" .. m.level .. "]")) or nil
      model[#model + 1] = m
    end
  end
  return model
end

local STATUS = {
  ready = "Ready to turn in", inlog = "", notinlog = "Not in quest log",
  done = "Turned in", failed = "Failed",
}

local STATUS_SHORT = {
  ready = "Ready", inlog = "", notinlog = "Not in log", done = "Done", failed = "Failed",
}

function ns.QT_StatusText(status, short)
  if short then return STATUS_SHORT[status] or "" end
  return STATUS[status] or ""
end

-- Right-hand count for an objective row: "4/15", "6/10", "6 in bags", "Done".
function ns.QT_CountText(o)
  if type(o) ~= "table" then return "" end
  if o.have and o.need then
    local have = o.have
    if have > o.need and o.kind ~= "item" then have = o.need end
    return string.format("%d/%d", have, o.need)
  end
  if o.kind == "item" and o.have then
    return string.format("%d in bags", o.have)
  end
  if o.need and not o.have then
    return string.format("need %d", o.need)
  end
  if o.done then return "Done" end
  return ""
end

-- Flatten the model into display rows (virtual list).
function ns.QT_Rows(model, collapsed)
  local rows = {}
  for i = 1, #(model or {}) do
    local m = model[i]
    rows[#rows + 1] = {
      kind = "quest", qid = m.id, text = (m.levelLabel and (m.levelLabel .. " ") or "") .. m.title,
      title = m.title, status = m.status, statusText = ns.QT_StatusText(m.status), inLog = m.inLog,
    }
    if not collapsed then
      if #m.objs == 0 then
        rows[#rows + 1] = {
          kind = "hint", qid = m.id,
          text = m.inLog and "No objectives: talk to the quest giver." or "No objectives listed for this quest.",
        }
      end
      for j = 1, #m.objs do
        local o = m.objs[j]
        rows[#rows + 1] = {
          kind = "obj", qid = m.id, text = o.name, count = ns.QT_CountText(o),
          done = o.done == true, okind = o.kind,
        }
      end
    end
  end
  return rows
end

-- Height plan for the block inside a notes column `availH` px tall (the
-- area between the Track row and the footer). Returns the block height
-- (0 = hidden), the visible row count, and whether a scroll bar shows.
function ns.QT_Plan(nRows, availH, collapsed)
  nRows = tonumber(nRows) or 0
  availH = tonumber(availH) or 0
  if nRows <= 0 then return { h = 0, visible = 0, slider = false } end
  local head, rowH, pad = ns.QT_HEAD_H, ns.QT_ROW_H, ns.QT_PAD
  if collapsed then
    return { h = head, visible = 0, slider = false, collapsed = true }
  end
  local want = head + nRows * rowH + pad
  local cap = math.floor(availH * ns.QT_SHARE_MAX)
  local keep = availH - ns.QT_MIN_NOTE_H
  if keep < cap then cap = keep end
  -- At least 3 rows (or all of them): a scroll bar with its two arrow
  -- buttons needs 48 px, and fewer rows would be a peephole.
  local minRows = math.min(nRows, 3)
  local minH = head + minRows * rowH + pad
  if cap < minH then cap = minH end
  local h = want
  if h > cap then h = cap end
  local visible = math.floor((h - head - pad) / rowH)
  if visible > nRows then visible = nRows end
  if visible < minRows then visible = minRows end
  h = head + visible * rowH + pad
  return { h = h, visible = visible, slider = visible < nRows }
end

-- Column plan for one row of width `w`. `countW` / `statusW` are measured
-- text widths (the UI measures with the live font; the kit with metrics).
-- Returns x/w for the name, the count/status text and the Untrack button.
function ns.QT_RowColumns(w, kind, countW, statusW, gutter)
  gutter = gutter or 0
  local left = 6
  local right = w - 6 - gutter
  local c = {}
  if kind == "quest" then
    c.btnX = right - ns.QT_UNTRACK_W
    c.btnW = ns.QT_UNTRACK_W
    local sw = math.ceil(tonumber(statusW) or 0)
    local stRight = c.btnX - 6
    if sw > 0 then
      c.rightW = sw
      c.rightX = stRight - sw
      c.nameX = left
      c.nameW = c.rightX - 6 - left
    else
      c.rightW = 0
      c.rightX = stRight
      c.nameX = left
      c.nameW = stRight - left
    end
  else
    local indent = (kind == "obj") and ns.QT_INDENT or ns.QT_INDENT
    c.iconX = left + indent
    c.iconW = ns.QT_ICON_W
    local cw = math.ceil(tonumber(countW) or 0)
    c.rightW = cw
    c.rightX = right - cw
    c.nameX = c.iconX + ns.QT_ICON_W + 4
    c.nameW = (cw > 0 and (c.rightX - 6) or right) - c.nameX
  end
  -- A narrow column still keeps the name at least 24 px; the status text
  -- is the part that gives way (it is repeated in the row tooltip).
  if c.nameW < 24 and kind == "quest" and (c.rightW or 0) > 0 then
    c.rightW = 0
    c.rightX = c.btnX - 6
    c.nameW = c.rightX - c.nameX
    c.statusDropped = true
  end
  return c
end

-- Picker rows from the quest log (header rows skipped). `entries` is a list
-- of { id, title, level, complete }; `tracked` is a set of quest IDs.
function ns.QT_PickerRows(entries, tracked)
  local rows = {}
  for i = 1, #(entries or {}) do
    local e = entries[i]
    local id = tonumber(e.id)
    local title = str(e.title)
    if id and title and not ns.QT_LooksLikeId(title) then
      rows[#rows + 1] = {
        id = id,
        text = (tonumber(e.level) and ("[" .. tonumber(e.level) .. "] ") or "") .. title,
        title = title,
        tracked = tracked and tracked[id] == true or false,
        complete = e.complete == true,
      }
    end
  end
  return rows
end

-- Block title: "Tracked quests (3)", or "Quests (3)" / "(3)" when the
-- header is narrow (measure(text) -> px).
function ns.QT_HeaderTitle(n, w, measure)
  n = tonumber(n) or 0
  local list = { "Tracked quests (" .. n .. ")", "Quests (" .. n .. ")", "(" .. n .. ")" }
  for i = 1, #list do
    if not measure or measure(list[i]) <= (tonumber(w) or 0) then return list[i] end
  end
  return list[#list]
end

-- Tooltip lines for a quest row (full names, never IDs).
function ns.QT_QuestTooltip(m)
  local lines = {}
  if type(m) ~= "table" then return lines end
  lines[1] = (m.levelLabel and (m.levelLabel .. " ") or "") .. (m.title or "Unnamed quest")
  local st = ns.QT_StatusText(m.status)
  if m.status == "inlog" then st = "In your quest log" end
  if st ~= "" then lines[#lines + 1] = st end
  for j = 1, #(m.objs or {}) do
    local o = m.objs[j]
    local cnt = ns.QT_CountText(o)
    lines[#lines + 1] = "- " .. o.name .. (cnt ~= "" and ("  " .. cnt) or "")
  end
  if m.status == "notinlog" then
    lines[#lines + 1] = "Kill counts show once the quest is in your log; item counts are your bags."
  end
  lines[#lines + 1] = "Click: open in the Quests tab. Untrack: remove from this note."
  return lines
end
