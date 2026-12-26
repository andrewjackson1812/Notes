-- ForeverPriceNotes 0.3.31: notes edit menu and undo history, pure Lua 5.1
-- (no WoW APIs). Select All is a real EditBox call (HighlightText). Copy,
-- cut, and paste are not offered as menu actions: addons have no clipboard
-- read API, and CopyToClipboard is HasRestrictions.
local _, ns = ...

ns.NOTES_EDIT_HISTORY_CAP = 50
ns.NOTES_EDIT_COALESCE_SEC = 0.8

function ns.NotesEdit_NewHistory()
  return { stack = {}, index = 0, lastAt = nil }
end

local function snap(text, cursor)
  return {
    text = type(text) == "string" and text or "",
    cursor = tonumber(cursor) or 0,
  }
end

function ns.NotesEdit_Reset(h, text, cursor)
  if type(h) ~= "table" then return end
  h.stack = { snap(text, cursor) }
  h.index = 1
  h.lastAt = nil
end

function ns.NotesEdit_Current(h)
  if type(h) ~= "table" or type(h.stack) ~= "table" then return nil end
  return h.stack[h.index]
end

function ns.NotesEdit_CanUndo(h)
  return type(h) == "table" and type(h.index) == "number" and h.index > 1
end

function ns.NotesEdit_CanRedo(h)
  return type(h) == "table" and type(h.stack) == "table"
    and type(h.index) == "number" and h.index < #h.stack
end

-- Record a user (or discrete button) text change. Coalesces rapid typing
-- into one step when `now` is within NOTES_EDIT_COALESCE_SEC of the last
-- record and this was not right after undo/redo (lastAt is nil then).
function ns.NotesEdit_Record(h, text, cursor, now, opts)
  if type(h) ~= "table" then return false end
  opts = opts or {}
  text = type(text) == "string" and text or ""
  cursor = tonumber(cursor) or 0
  if type(h.stack) ~= "table" or h.index < 1 or not h.stack[1] then
    ns.NotesEdit_Reset(h, text, cursor)
    return true
  end
  local cur = h.stack[h.index]
  if cur and cur.text == text then
    cur.cursor = cursor
    return false
  end
  -- Drop the redo branch.
  if h.index < #h.stack then
    for i = #h.stack, h.index + 1, -1 do
      h.stack[i] = nil
    end
  end
  now = tonumber(now)
  local coalesce = opts.coalesce ~= false
  local window = tonumber(opts.window) or ns.NOTES_EDIT_COALESCE_SEC
  if coalesce and now and h.lastAt and (now - h.lastAt) <= window then
    cur.text = text
    cur.cursor = cursor
    h.lastAt = now
    return false
  end
  h.index = h.index + 1
  h.stack[h.index] = snap(text, cursor)
  h.lastAt = now
  local cap = tonumber(opts.cap) or ns.NOTES_EDIT_HISTORY_CAP
  if cap < 2 then cap = 2 end
  while #h.stack > cap do
    table.remove(h.stack, 1)
    h.index = h.index - 1
    if h.index < 1 then h.index = 1 end
  end
  return true
end

-- 0.3.34: replace the current step's text without adding a step. Used when
-- a paste's lost links are restored one frame later, so one undo removes the
-- whole paste (not first the links, then the text). Drops any redo branch.
function ns.NotesEdit_Amend(h, text, cursor)
  if type(h) ~= "table" or type(text) ~= "string" then return false end
  if type(h.stack) ~= "table" or not h.stack[h.index] then
    ns.NotesEdit_Reset(h, text, cursor)
    return true
  end
  for i = #h.stack, h.index + 1, -1 do h.stack[i] = nil end
  h.stack[h.index].text = text
  h.stack[h.index].cursor = tonumber(cursor) or 0
  return true
end

function ns.NotesEdit_Undo(h)
  if not ns.NotesEdit_CanUndo(h) then return nil end
  h.index = h.index - 1
  h.lastAt = nil
  local s = h.stack[h.index]
  return s and s.text, s and s.cursor
end

function ns.NotesEdit_Redo(h)
  if not ns.NotesEdit_CanRedo(h) then return nil end
  h.index = h.index + 1
  h.lastAt = nil
  local s = h.stack[h.index]
  return s and s.text, s and s.cursor
end

-- Rising edge of Z with Ctrl or Cmd (meta). Shift+Z is redo.
-- zWasDown true means this press was already handled (held).
function ns.NotesEdit_Chord(mods)
  mods = mods or {}
  if mods.zDown ~= true then return "idle" end
  if mods.zWasDown == true then return "held" end
  if mods.ctrl ~= true and mods.meta ~= true then return "idle" end
  if mods.shift == true then return "redo" end
  return "undo"
end

-- Menu entries that can really be done. No copy/cut/paste actions.
function ns.NotesEdit_MenuItems(canUndo, canRedo, extra)
  local items = {
    { id = "selectall", label = "Select All", kind = "action", enabled = true },
    { id = "undo", label = "Undo", kind = "action", enabled = canUndo and true or false },
    { id = "redo", label = "Redo", kind = "action", enabled = canRedo and true or false },
  }
  if type(extra) == "table" then
    for i = 1, #extra do
      local it = extra[i]
      if type(it) == "table" and type(it.id) == "string" then
        items[#items + 1] = it
      end
    end
  end
  items[#items + 1] = {
    id = "hint",
    label = "Copy, cut, and paste use the game's shortcuts: Cmd+C, Cmd+X, and Cmd+V on a Mac, or Ctrl+C, Ctrl+X, and Ctrl+V on Windows.",
    kind = "hint",
    enabled = false,
  }
  return items
end

function ns.NotesEdit_IsClipboardAction(id)
  return id == "copy" or id == "cut" or id == "paste"
end
