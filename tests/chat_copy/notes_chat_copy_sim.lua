-- Notes 0.17.0 copy chat check. Usage: lua5.1 notes_chat_copy_sim.lua --addon <ForeverPriceNotes dir>
-- Findings: [secret] [strip] [ring] [source] [format] [line] [selection] [plan] [autofocus]
--           [focus] [close] [insert] [clipboard] [taint] [button] [layout] [version]
--           [resize] [drag] [scroll]
local here = arg[0]:match("^(.*)/[^/]+$") or "."
local A = {}
do local i = 1 while i <= #arg do A[arg[i]:gsub("^%-%-", "")] = arg[i + 1]; i = i + 2 end end
local ADDON = assert(A.addon, "--addon")
local H = dofile((os.getenv("WOW_ADDON_CHECKS_ROOT") or "/workspace/wow_addon_checks") .. "/lua/ui_frame_harness.lua")
local fails, passes = 0, 0
local function ok(kind, cond, msg)
  if cond then passes = passes + 1 else fails = fails + 1; print("FAIL [" .. kind .. "] " .. tostring(msg)) end
end
local function read(p) local f = io.open(p, "r"); if not f then return nil end local s = f:read("*a"); f:close(); return s end

-- secret values: a table marked secret; issecretvalue recognizes it
local SECRETS = setmetatable({}, { __mode = "k" })
local function secret(s) local t = setmetatable({ s = s }, { __tostring = function() error("secret used as string") end,
  __concat = function() error("secret concatenated") end, __eq = function() error("secret compared") end })
  SECRETS[t] = true; return t end

local listeners = {}
local chatReads = { n = 0 }
local chatFrame
local noteInserted = {}
local noteReady = true

local function stubs()
  _G.issecretvalue = function(v) return SECRETS[v] == true end
  _G.UISpecialFrames = _G.UISpecialFrames or {}
  _G.CopyToClipboard = function() error("CopyToClipboard called") end
end

H.install(1280, 800)
stubs()
-- record focus state (the kit stubs ignore it)
do
  local cf = _G.CreateFrame
  _G.CreateFrame = function(...)
    local f = cf(...)
    if type(f) == "table" and not f._fpnFocusWrapped then
      f._fpnFocusWrapped = true
      f.SetAutoFocus = function(self, v) self._autoFocus = v and true or false end
      f.IsAutoFocus = function(self) return self._autoFocus ~= false end
      f.SetFocus = function(self) self._focus = true end
      f.ClearFocus = function(self) self._focus = false end
      f.HasFocus = function(self) return self._focus == true end
      f.HighlightText = function(self, a, b) self._hl = { a, b } end
      f.SetToplevel = function(self, v) self._topLevel = v and true or false end
      f.SetCursorPosition = function(self, p) self._cursor = p end
      f.GetCursorPosition = function(self) return self._cursor or 0 end
      -- Forever 1.60.1: SetHeight on the Copy chat EditBox leaves a laid-out
      -- height that differs from the value set. Install this before the
      -- window is built so the first SetHeight already uses the model.
      local frameName = f._name or (f.GetName and f:GetName())
      if frameName == "ForeverPriceNotesChatCopyScroll" then
        -- The kit harness has no ScrollFrame model: range and scroll can be
        -- nil or no-ops. Model them here so the last-line checks are real.
        f._fpnScrollModel = true
        f._vscroll = 0
        local function childHeight()
          local child = f._scrollChild
          if not child and f.GetScrollChild then child = f:GetScrollChild() end
          return child and tonumber(child.GetHeight and child:GetHeight()) or 0
        end
        local function viewHeight()
          return tonumber(f.GetHeight and f:GetHeight()) or 0
        end
        local function scrollRange()
          local r = childHeight() - viewHeight()
          if r < 0 then r = 0 end
          return r
        end
        local function clampScroll(v)
          v = tonumber(v) or 0
          local r = scrollRange()
          if v < 0 then v = 0 end
          if v > r then v = r end
          return v
        end
        f.GetVerticalScrollRange = function() return scrollRange() end
        f.GetVerticalScroll = function(self) return self._vscroll or 0 end
        f.SetVerticalScroll = function(self, v) self._vscroll = clampScroll(v) end
        local rawRect = f.UpdateScrollChildRect
        f.UpdateScrollChildRect = function(self, ...)
          self._vscroll = clampScroll(self._vscroll or 0)
          if type(rawRect) == "function" then return rawRect(self, ...) end
        end
        local rawSetChild = f.SetScrollChild
        f.SetScrollChild = function(self, child)
          self._scrollChild = child
          if type(rawSetChild) == "function" then rawSetChild(self, child) end
          if child and child.SetHeight and not child._fpnScrollChildWrapped then
            child._fpnScrollChildWrapped = true
            local rawH = child.SetHeight
            child.SetHeight = function(c, h)
              if type(rawH) == "function" then rawH(c, h) else c._h = h end
              self._vscroll = clampScroll(self._vscroll or 0)
            end
          end
          self._vscroll = clampScroll(self._vscroll or 0)
        end
      end
      if frameName == "ForeverPriceNotesChatCopyEdit" then
        local rawH = f.SetHeight
        f._fpnHeightModel = true
        f._fpnLaidOutExtra = 3
        f.SetHeight = function(self, h)
          rawH(self, h)
          local extra = tonumber(self._fpnLaidOutExtra) or 3
          self._h = (tonumber(h) or 0) + extra
          self._fpnPendingTC = true
          if self._scripts.OnSizeChanged then
            self._scripts.OnSizeChanged(self, self:GetWidth(), self._h)
          end
        end
      end
    end
    return f
  end
end
local ns = {}
assert(loadfile(ADDON .. "/ChatCopyLogic.lua"))("ForeverPriceNotes", ns)

------------------------------------------------------------------ logic
-- strip
local S = ns.ChatCopy_Strip
ok("strip", S("|cffa335ee|Hitem:1234:0|h[Thorium Bar]|h|r x2") == "[Thorium Bar] x2", "item link strip: " .. S("|cffa335ee|Hitem:1234:0|h[Thorium Bar]|h|r x2"))
ok("strip", S("|cffffff00|Hquest:2773:40|h[The Mithril Kid]|h|r") == "[The Mithril Kid]", "quest link strip")
ok("strip", S("|cnIQ1:Plain|r and |cff00ff00green|r") == "Plain and green", "color strip: " .. S("|cnIQ1:Plain|r and |cff00ff00green|r"))
ok("strip", S("a || b") == "a | b", "escaped pipe")
ok("strip", S("|TInterface\\Icons\\x:0|t icon") == " icon", "texture strip: " .. S("|TInterface\\Icons\\x:0|t icon"))
ok("strip", S("say |cff|x") == "say |cff|x", "lone pipe kept")
ok("strip", ns.ChatCopy_Join({ "a|cff00ff00b|r", "c" }, true) == "a|cff00ff00b|r\nc", "keep codes joins")
ok("strip", ns.ChatCopy_Join({ "|cff00ff00b|r", "c" }, false) == "b\nc", "plain joins")

-- ring cap
local ring = ns.ChatCopy_RingNew(5)
for i = 1, 12 do ns.ChatCopy_RingPush(ring, "line " .. i) end
ok("ring", #ring.lines == 5 and ring.lines[1] == "line 8" and ring.lines[5] == "line 12", "ring cap keeps the newest 5")

-- secret handling in events
local okS, line, hidden = pcall(ns.ChatCopy_FormatEvent, "CHAT_MSG_SAY", secret("hi"), "Bob")
ok("secret", okS, "secret text raised an error: " .. tostring(line))
ok("secret", line == ns.CHAT_COPY_SECRET_LINE and hidden == true, "secret text -> placeholder")
local okS2
okS2, line, hidden = pcall(ns.ChatCopy_FormatEvent, "CHAT_MSG_WHISPER", "hi", secret("Bob"))
ok("secret", okS2, "secret sender raised an error")
ok("secret", line == ns.CHAT_COPY_SECRET_LINE and hidden == true, "secret sender -> placeholder")
line = ns.ChatCopy_FormatEvent("CHAT_MSG_SAY", "hello", "Bob-Realm")
ok("format", line == "[Say] Bob: hello", "say format: " .. tostring(line))
line = ns.ChatCopy_FormatEvent("CHAT_MSG_CHANNEL", "wtb", "Ann", "Trade")
ok("format", line == "[Trade] Ann: wtb", "channel format: " .. tostring(line))
line = ns.ChatCopy_FormatEvent("CHAT_MSG_LOOT", "You receive loot: x", "Ann")
ok("format", line == "You receive loot: x", "loot format")
line = ns.ChatCopy_FormatEvent("CHAT_MSG_WHISPER_INFORM", "yo", "Cy")
ok("format", line == "[To] To Cy: yo", "inform format: " .. tostring(line))
local r2 = ns.ChatCopy_RingNew(3)
ns.ChatCopy_RingPush(r2, ns.CHAT_COPY_SECRET_LINE, true)
ns.ChatCopy_RingPush(r2, "a") ns.ChatCopy_RingPush(r2, "b") ns.ChatCopy_RingPush(r2, "c")
ok("ring", r2.hidden == 0 and #r2.lines == 3, "hidden count drops when the placeholder leaves the ring")

-- chat frame reading
local function mkFrame(msgs, failNum)
  return {
    GetNumMessages = function() if failNum then error("nope") end return #msgs end,
    GetMessageInfo = function(_, i) chatReads.n = chatReads.n + 1; return msgs[i], 1, 1, 1 end,
  }
end
local lines, hid, okf = ns.ChatCopy_ReadFrame(mkFrame({ "one", "two", secret("x"), "four" }), 200)
ok("secret", okf and #lines == 4 and lines[3] == ns.CHAT_COPY_SECRET_LINE and hid == 1, "secret history line -> placeholder")
lines = ns.ChatCopy_ReadFrame(mkFrame({ "1", "2", "3", "4", "5" }), 2)
ok("source", #lines == 2 and lines[1] == "4" and lines[2] == "5", "history keeps the newest lines")
local _, _, okE = ns.ChatCopy_ReadFrame(mkFrame({ "1" }, true), 5)
ok("source", okE == false, "GetNumMessages error -> not ok")
local _, _, okM = ns.ChatCopy_ReadFrame({}, 5)
ok("source", okM == false, "missing methods -> not ok")
local _, _, okS = ns.ChatCopy_ReadFrame(nil, 5)
ok("source", okS == false, "no frame -> not ok")
local rb = ns.ChatCopy_RingNew(10)
ns.ChatCopy_RingPush(rb, "cap1")
local l, _, src = ns.ChatCopy_Collect(mkFrame({ "hist" }), rb, 10)
ok("source", src == "chat" and l[1] == "hist", "history preferred")
l, _, src = ns.ChatCopy_Collect(mkFrame({}), rb, 10)
ok("source", src == "captured" and l[1] == "cap1", "empty history -> ring")
l, _, src = ns.ChatCopy_Collect(mkFrame({ secret("s") }), rb, 10)
ok("source", src == "chat" and l[1] == ns.CHAT_COPY_SECRET_LINE, "all-secret history stays placeholder, no crash")
l, _, src = ns.ChatCopy_Collect(mkFrame({}, true), rb, 10)
ok("source", src == "captured", "history error -> ring")

-- line at cursor / selection
local T = "aa\nbbb\n\ncc"
ok("line", ns.ChatCopy_LineAt(T, 0) == "aa", "line at 0")
ok("line", ns.ChatCopy_LineAt(T, 2) == "aa", "line at end of first")
ok("line", ns.ChatCopy_LineAt(T, 4) == "bbb", "line in second")
ok("line", ns.ChatCopy_LineAt(T, 7) == "", "blank line")
ok("line", ns.ChatCopy_LineAt(T, 99) == "cc", "past end")
ok("selection", ns.ChatCopy_Selection("abcdef", { text = "abcdef", a = 4, b = 1 }) == "bcd", "selection reversed drag")
ok("selection", ns.ChatCopy_Selection("abcdef", { text = "abc", a = 1, b = 2 }) == nil, "stale selection ignored")
ok("selection", ns.ChatCopy_Selection("abcdef", { text = "abcdef", a = 2, b = 2 }) == nil, "empty selection")

-- popup plan
for _, sz in ipairs({ { 360, 240 }, { 480, 340 }, { 700, 500 }, { 1000, 800 }, { 300, 100 } }) do
  local p = ns.ChatCopy_Plan(sz[1], sz[2])
  local iss = ns.ChatCopy_PlanIssues(p)
  ok("plan", #iss == 0, "popup " .. sz[1] .. "x" .. sz[2] .. ": " .. table.concat(iss, "; "))
end

------------------------------------------------------------------ title bar
local LP = read(ADDON .. "/LayoutPlan.lua") or ""
local nsL = {}
local okLP = pcall(function() assert(loadfile(ADDON .. "/LayoutPlan.lua"))("ForeverPriceNotes", nsL) end)
ok("layout", okLP and nsL.Layout_NotesPlan ~= nil, "LayoutPlan loads")
if okLP and nsL.Layout_NotesPlan then
  local function ov(a, b) return a.x < b.x + b.w and b.x < a.x + a.w and a.y < b.y + b.h and b.y < a.y + a.h end
  for w = 480, 1400, 10 do
    for _, mv in ipairs({ false, true }) do
      local plan = nsL.Layout_NotesPlan(w, 440, { mapVisible = mv, showMap = mv })
      local chat, title, share
      for _, r in ipairs(plan.rects) do
        if r.name == "chatBtn" then chat = r elseif r.name == "titleText" then title = r elseif r.name == "shareBtn" then share = r end
      end
      ok("button", chat ~= nil, "chatBtn in notes plan at " .. w)
      if chat then
        for _, r in ipairs(plan.rects) do
          if r ~= chat and r.name ~= "window" and r.name ~= "titleBar" and ov(chat, r) then
            ok("button", false, "chatBtn overlaps " .. tostring(r.name) .. " at width " .. w)
          end
        end
        if title then
          local gap = chat.x - (title.x + title.w)
          ok("button", gap >= 6, string.format("chatBtn gap to title %.0f at width %d", gap, w))
        end
        if share then ok("button", chat.x + chat.w <= share.x, "chatBtn left of Share at " .. w) end
      end
    end
  end
end

------------------------------------------------------------------ UI
local src = read(ADDON .. "/ChatCopy.lua") or ""
local function callsCopy(s) for line in (s .. "\n"):gmatch("(.-)\n") do if not line:match("^%s*%-%-") and line:find("CopyToClipboard", 1, true) then return true end end return false end
ok("clipboard", not callsCopy(src), "CopyToClipboard used")
ok("clipboard", not src:find('"Copy"') and not src:find('"Paste"'), "fake Copy/Paste button")
ok("taint", not src:find("ChatFrame%d*[:.]Set") and not src:find("ChatFrame1%.%w+%s*="), "writes to a ChatFrame")
ok("taint", not src:find("hooksecurefunc", 1, true) and not src:find("OnKeyDown", 1, true) and not src:find("OnKeyUp", 1, true), "hooks or key scripts")
local core = read(ADDON .. "/Core.lua") or ""
ok("insert", core:find("function ns.Note_ReadyForInsert") ~= nil and core:find("S.loadedTabId == nil or tab.id ~= S.loadedTabId then return false end") ~= nil,
  "insert guard on the loaded note missing")

local toc = read(ADDON .. "/ForeverPriceNotes.toc") or ""
ok("version", toc:find("ChatCopyLogic.lua", 1, true) and toc:find("ChatCopy.lua", 1, true), "toc lists ChatCopy files")
local logic = read(ADDON .. "/Logic.lua") or ""
local VER = toc:match("## Version: (%S+)") or ""
ok("version", VER ~= "" and logic:find('ns.VERSION = "' .. VER .. '"', 1, true) ~= nil, "Logic.lua version differs from TOC " .. VER)

chatFrame = mkFrame({ "|cff00ff00Loot|r one", "|cffa335ee|Hitem:1234|h[Thorium Bar]|h|r", secret("hidden"), "four" })
_G.ChatFrame1 = chatFrame
local okUI, err = pcall(function() assert(loadfile(ADDON .. "/ChatCopy.lua"))("ForeverPriceNotes", ns) end)
ok("layout", okUI, "ChatCopy.lua loads: " .. tostring(err))
if okUI then
  ns.ChatCopy_Init({ say = function() end, noteReady = function() return noteReady end,
    insertNote = function(t) noteInserted[#noteInserted + 1] = t end })
  ns.ChatCopy_Toggle()
  local C = ns._ChatCopy
  local f, edit = C.frame, C.edit
  ok("close", f and f:IsShown(), "popup opens")
  ok("autofocus", edit and edit._autoFocus == false or (edit and edit.IsAutoFocus and edit:IsAutoFocus() == false),
    "chat edit box SetAutoFocus(false)")
  ok("focus", not (edit.HasFocus and edit:HasFocus()), "opening does not focus the box")
  local txt = edit:GetText()
  ok("source", txt == "Loot one\n[Thorium Bar]\n" .. ns.CHAT_COPY_SECRET_LINE .. "\nfour", "plain text shown: " .. tostring(txt))
  local special = false
  for _, n in ipairs(UISpecialFrames) do if n == "ForeverPriceNotesChatCopy" then special = true end end
  ok("close", special, "popup in UISpecialFrames (Escape)")

  -- links keep
  C.links._scripts.OnClick(C.links)
  ok("strip", edit:GetText() == "|cff00ff00Loot|r one\n|cffa335ee|Hitem:1234|h[Thorium Bar]|h|r\n" .. ns.CHAT_COPY_SECRET_LINE .. "\nfour",
    "Links: Keep shows codes: " .. tostring(edit:GetText()))
  C.links._scripts.OnClick(C.links)

  -- Select All from its mouse-up focuses and selects
  local saUp = C.selectAll._scripts.OnMouseUp
  ok("focus", saUp ~= nil, "Select All focuses only from its own OnMouseUp")
  if saUp then saUp(C.selectAll, "LeftButton") end
  ok("focus", edit:HasFocus(), "Select All focuses from its own mouse-up")
  ok("selection", C.sel and C.sel.a == 0 and C.sel.b == #edit:GetText(), "Select All records the selection")

  -- Insert selection (all) goes to the note
  C.insert._scripts.OnClick(C.insert)
  ok("insert", #noteInserted == 1 and noteInserted[1] == edit:GetText(), "insert all")
  -- Insert a line at the cursor
  edit:SetCursorPosition(10);
  C.insertLine._scripts.OnClick(C.insertLine)
  ok("insert", noteInserted[2] == "[Thorium Bar]", "insert line: " .. tostring(noteInserted[2]))

  -- not ready: nothing inserted
  noteReady = false
  local before = #noteInserted
  C.insert._scripts.OnClick(C.insert)
  C.insertLine._scripts.OnClick(C.insertLine)
  ok("insert", #noteInserted == before, "insert refused when the note is not loaded / not shown")
  noteReady = true

  -- close paths: Close button, X, toggle, Escape on the box, ChatCopy_Close
  C.close._scripts.OnClick(C.close)
  ok("close", not f:IsShown(), "Close button closes")
  ns.ChatCopy_Toggle()
  ok("close", f:IsShown(), "reopens")
  ok("focus", not edit:HasFocus(), "reopen does not focus")
  C.closeX._scripts.OnClick(C.closeX)
  ok("close", not f:IsShown(), "X closes")
  ns.ChatCopy_Toggle()
  ns.ChatCopy_Toggle()
  ok("close", not f:IsShown(), "Chat button toggles closed")
  ns.ChatCopy_Toggle()
  edit._scripts.OnEscapePressed(edit)
  ok("close", not f:IsShown(), "Escape in the box closes")
  ns.ChatCopy_Toggle()
  ns.ChatCopy_Close()
  ok("close", not f:IsShown(), "owner close")


  -- live geometry from the anchor-resolving harness vs the plan, at several sizes
  ns.ChatCopy_Toggle()
  for _, sz in ipairs({ { 360, 240 }, { 480, 340 }, { 700, 500 }, { 1000, 800 } }) do
    f:SetSize(sz[1], sz[2])
    ns.ChatCopy_Layout()
    local fr = H.rect(f)
    local tag = "popup " .. sz[1] .. "x" .. sz[2]
    local plan = ns.ChatCopy_Plan(sz[1], sz[2])
    local function pr(name) for _, r in ipairs(plan.rects) do if r.name == name then return r end end end
    local map = { refresh = C.refresh, selectAll = C.selectAll, links = C.links, scroll = C.scroll,
      status = C.status, insert = C.insert, insertLine = C.insertLine, close = C.close, grip = C.grip,
      closeX = C.closeX, title = C.title }
    local live = {}
    for name, wdg in pairs(map) do
      local rr = H.rect(wdg)
      local want = pr(name)
      ok("layout", rr ~= nil, tag .. ": " .. name .. " has no rect")
      if rr and want then
        local gx, gy = rr.l - fr.l, rr.t - fr.t
        ok("layout", math.abs(gx - want.x) <= 1 and math.abs(gy - want.y) <= 1,
          string.format("%s: %s at %.0f,%.0f plan %.0f,%.0f", tag, name, gx, gy, want.x, want.y))
        ok("layout", rr.l >= fr.l - 0.5 and rr.r <= fr.r + 0.5 and rr.t >= fr.t - 0.5 and rr.b <= fr.b + 0.5,
          tag .. ": " .. name .. " outside the popup")
        live[#live + 1] = { name = name, r = rr }
      end
    end
    -- edit box width ends before the gutter
    local er = H.rect(C.edit)
    local g = pr("gutter")
    if er and g then
      ok("layout", er.r - fr.l <= g.x + 1, tag .. ": edit box runs into the scroll gutter")
    end
    local sb = C.scroll.ScrollBar
    if type(sb) == "table" then
      local br = H.rect(sb)
      if br and g then
        ok("layout", br.l - fr.l >= g.x - 0.5 and br.r - fr.l <= g.x + g.w + 0.5, tag .. ": scroll bar outside its gutter")
        if er then ok("layout", br.l >= er.r - 0.5, tag .. ": scroll bar overlaps the text") end
      end
    end
    for i = 1, #live do
      for j = i + 1, #live do
        local a, b = live[i], live[j]
        local ov = math.min(a.r.r, b.r.r) - math.max(a.r.l, b.r.l)
        local oh = math.min(a.r.b, b.r.b) - math.max(a.r.t, b.r.t)
        local inside = (a.name == "scroll" or b.name == "scroll")
        ok("layout", inside or not (ov > 0.5 and oh > 0.5), tag .. ": " .. a.name .. " overlaps " .. b.name)
      end
    end
    -- button labels fit
    for _, nm in ipairs({ "refresh", "selectAll", "links", "insert", "insertLine", "close" }) do
      local wdg = map[nm]
      local rr = H.rect(wdg)
      local lab = wdg.GetText and wdg:GetText() or ""
      if rr and lab ~= "" then
        ok("layout", H.textWidth(lab, 12) + 8 <= rr.r - rr.l + 0.5, tag .. ": label '" .. lab .. "' does not fit")
      end
    end
  end
  C.links._scripts.OnClick(C.links)
  local lab = C.links:GetText()
  local rr = H.rect(C.links)
  ok("layout", H.textWidth(lab, 12) + 8 <= rr.r - rr.l + 0.5, "label '" .. tostring(lab) .. "' does not fit")
  C.links._scripts.OnClick(C.links)
  ns.ChatCopy_Close()
  -- ring fallback when the chat history cannot be read
  ns.ChatCopy_Toggle()
  _G.ChatFrame1 = nil
  local L = C.ring
  ns.ChatCopy_RingPush(L, "[Say] Bob: hi")
  ns.ChatCopy_Refresh()
  ok("source", edit:GetText() == "[Say] Bob: hi" and C.source == "captured", "fallback to captured lines: " .. tostring(edit:GetText()))
  ns.ChatCopy_Close()
end

-- Dynamic active chat tab selection (SELECTED_CHAT_FRAME with ChatFrame1 fallback)
do
  local raidFrame = { name = "Raid", _m = { "[Raid] Leader: stack on star" } }
  function raidFrame:GetNumMessages() return #self._m end
  function raidFrame:GetMessageInfo(i) return self._m[i] end
  local genFrame = { name = "General", _m = { "Welcome to General" } }
  function genFrame:GetNumMessages() return #self._m end
  function genFrame:GetMessageInfo(i) return self._m[i] end

  local picked, tabName = ns.ChatCopy_PickFrame(raidFrame, genFrame)
  ok("source", picked == raidFrame and tabName == "Raid", "PickFrame should choose SELECTED_CHAT_FRAME when readable")
  local picked2, tabName2 = ns.ChatCopy_PickFrame(nil, genFrame)
  ok("source", picked2 == genFrame and tabName2 == "General", "PickFrame should fall back to ChatFrame1 when SELECTED_CHAT_FRAME is nil")

  local prevSel, prevCF1 = _G.SELECTED_CHAT_FRAME, _G.ChatFrame1
  _G.SELECTED_CHAT_FRAME = raidFrame
  _G.ChatFrame1 = genFrame
  ns.ChatCopy_Refresh()
  ok("source", ns._ChatCopy.tabName == "Raid" and ns._ChatCopy.lines[1] == "[Raid] Leader: stack on star", "Refresh should read active SELECTED_CHAT_FRAME")
  _G.SELECTED_CHAT_FRAME = nil
  ns.ChatCopy_Refresh()
  ok("source", ns._ChatCopy.tabName == "General" and ns._ChatCopy.lines[1] == "Welcome to General", "Refresh should fall back to ChatFrame1")
  -- Claude R2 nit 2: selected tab readable but empty -> General -> ring buffer
  local emptyWhispers = { name = "Whispers", _m = {} }
  function emptyWhispers:GetNumMessages() return #self._m end
  function emptyWhispers:GetMessageInfo(i) return self._m[i] end
  local emptyGeneral = { name = "General", _m = {} }
  function emptyGeneral:GetNumMessages() return #self._m end
  function emptyGeneral:GetMessageInfo(i) return self._m[i] end
  _G.SELECTED_CHAT_FRAME = emptyWhispers
  _G.ChatFrame1 = genFrame
  if ns._ChatCopy.ring then for k = #ns._ChatCopy.ring.lines, 1, -1 do ns._ChatCopy.ring.lines[k] = nil end end
  ns.ChatCopy_RingPush(ns._ChatCopy.ring, "[Say] Captured: hi")
  ns.ChatCopy_Refresh()
  ok("source", ns._ChatCopy.source == "chat" and ns._ChatCopy.lines[1] == "Welcome to General" and ns._ChatCopy.tabName == "General",
    "empty selected tab -> General fallback: source=" .. tostring(ns._ChatCopy.source) .. " tab=" .. tostring(ns._ChatCopy.tabName) .. " line=" .. tostring(ns._ChatCopy.lines[1]))
  ok("source", (ns._ChatCopy.status:GetText() or ""):find("(General)", 1, true) ~= nil,
    "status names General after empty-tab fallback: " .. tostring(ns._ChatCopy.status:GetText()))
  _G.ChatFrame1 = emptyGeneral
  ns.ChatCopy_Refresh()
  ok("source", ns._ChatCopy.source == "captured" and ns._ChatCopy.lines[1] == "[Say] Captured: hi",
    "empty selected tab and empty General -> ring buffer: source=" .. tostring(ns._ChatCopy.source))
  -- selected tab with lines is still preferred over General
  _G.SELECTED_CHAT_FRAME = raidFrame
  _G.ChatFrame1 = genFrame
  ns.ChatCopy_Refresh()
  ok("source", ns._ChatCopy.tabName == "Raid" and ns._ChatCopy.lines[1] == "[Raid] Leader: stack on star", "non-empty selected tab still preferred")
  _G.SELECTED_CHAT_FRAME, _G.ChatFrame1 = prevSel, prevCF1
end

-- Claude review fixes: emotes, overflow check, cursor-at-end, short status
do
  local te, h1 = ns.ChatCopy_FormatEvent("CHAT_MSG_TEXT_EMOTE", "Bob waves at you.", "Bob-Realm")
  ok("format", te == "Bob waves at you." and not h1, "TEXT_EMOTE should not duplicate sender: " .. tostring(te))
  local be, h2 = ns.ChatCopy_FormatEvent("CHAT_MSG_RAID_BOSS_EMOTE", "%s takes a deep breath...", "Onyxia")
  ok("format", be == "Onyxia takes a deep breath..." and not h2, "RAID_BOSS_EMOTE should substitute %s: " .. tostring(be))

  -- Overflow through Core.lua's REAL insertNote wrappers (Claude R2 must-fix 1,
  -- minor 3): extract the wrappers Core.lua passes to ns.ChatCopy_Init and
  -- ns.Calc_Build and run them, so a wrapper that drops Note_InsertAtCursor's
  -- false, room is caught.
  local function extractFn(src, marker, decl)
    local at = src:find(marker, 1, true)
    if not at then return nil end
    local fs = src:find(decl, at, true)
    if not fs then return nil end
    fs = fs + #decl - #"function(text)"
    local depth, pos = 0, fs
    while true do
      local a, b, w = src:find("(%f[%a][%a]+%f[^%a])", pos)
      if not a then return nil end
      if w == "function" or w == "if" or w == "for" or w == "while" or w == "do" then depth = depth + 1
      elseif w == "end" then depth = depth - 1; if depth == 0 then return src:sub(fs, b) end end
      pos = b + 1
    end
  end
  local function compile(src) if not src then return nil end local f = loadstring("return " .. src); if not f then return nil end setfenv(f, setmetatable({ ns = ns }, { __index = _G })); return f() end
  local coreSrc2 = read(ADDON .. "/Core.lua") or ""
  local chatWrapSrc = extractFn(coreSrc2, "ns.ChatCopy_Init({", "insertNote = function(text)")
  local calcWrapSrc = extractFn(coreSrc2, "ns.Calc_Build(win, S, {", "insertNote = function(text)")
  ok("insert", chatWrapSrc ~= nil, "Core.lua Copy chat insertNote wrapper found")
  ok("calc", calcWrapSrc ~= nil, "Core.lua Calc insertNote wrapper found")
  local chatWrap, calcWrap = compile(chatWrapSrc), compile(calcWrapSrc)
  ok("insert", type(chatWrap) == "function", "Core.lua Copy chat insertNote wrapper compiles")

  -- Stand-in for the note insert: refuses pieces over 10 chars with false, room.
  local savedIns, savedReady = ns.Note_InsertAtCursor, ns.Note_ReadyForInsert
  local calls, readyVal = 0, true
  ns.Note_InsertAtCursor = function(piece)
    calls = calls + 1
    if #piece > 10 then return false, 10 end
    return true, 10 - #piece
  end
  ns.Note_ReadyForInsert = function() return readyVal end
  if type(chatWrap) == "function" then
    local wOk, wRoom = chatWrap(string.rep("x", 50))
    ok("insert", wOk == false and wRoom == 10,
      "Core.lua Copy chat wrapper must pass back false, room on overflow, got " .. tostring(wOk) .. "," .. tostring(wRoom))
    local wOk2, wRoom2 = chatWrap("hello")
    ok("insert", wOk2 == true and wRoom2 == 5, "Core.lua Copy chat wrapper returns true, room when inserted: " .. tostring(wOk2) .. "," .. tostring(wRoom2))
    readyVal = false
    local before = calls
    local wOk3 = chatWrap("again")
    ok("insert", wOk3 == false and calls == before, "Core.lua Copy chat wrapper returns false and inserts nothing when the note is not ready")
    readyVal = true
  end
  if type(calcWrap) == "function" then
    local cOk, cRoom = calcWrap(string.rep("y", 50))
    ok("calc", cOk == false and cRoom == 10,
      "Core.lua Calc wrapper must pass back false, room on overflow, got " .. tostring(cOk) .. "," .. tostring(cRoom))
    ok("calc", calcWrap("hello") == true, "Core.lua Calc wrapper returns true when inserted")
  end
  ns.Note_InsertAtCursor, ns.Note_ReadyForInsert = savedIns, savedReady

  -- Copy chat end to end: the real Core.lua wrapper wired into the popup, so an
  -- overflow shows "Too long" and never "inserted".
  if type(chatWrap) == "function" then
    local prevApi = ns._ChatCopy.api
    local insCalls = 0
    ns.Note_InsertAtCursor = function(piece) insCalls = insCalls + 1; if #piece > 10 then return false, 10 end return true end
    ns.Note_ReadyForInsert = function() return true end
    ns._ChatCopy.api = { noteReady = function() return true end, insertNote = chatWrap, say = function() end }
    ns.ChatCopy_Toggle()
    ns._ChatCopy.edit:SetText("12345678901234567890")
    ns._ChatCopy.insert._scripts.OnClick(ns._ChatCopy.insert)
    local st = ns._ChatCopy.status:GetText() or ""
    ok("insert", insCalls == 1 and st:find("Too long", 1, true) ~= nil and st:find("10 chars left", 1, true) ~= nil,
      "popup with Core.lua's real wrapper must report overflow: " .. tostring(st))
    ns._ChatCopy.edit:SetText("short")
    ns._ChatCopy.insert._scripts.OnClick(ns._ChatCopy.insert)
    st = ns._ChatCopy.status:GetText() or ""
    ok("insert", st:find("inserted into the note", 1, true) ~= nil, "popup with Core.lua's real wrapper reports success when inserted: " .. tostring(st))
    ns.ChatCopy_Close()
    ns._ChatCopy.api = prevApi
    ns.Note_InsertAtCursor, ns.Note_ReadyForInsert = savedIns, savedReady
  end

  -- Minor 2: Note_InsertAtCursor's two early returns give false, not nil.
  local insBody = coreSrc2:match("function ns%.Note_InsertAtCursor%(piece%)(.-)\nend\n") or ""
  ok("insert", insBody:find("if not edit then return false end", 1, true) ~= nil, "Note_InsertAtCursor: no note box returns false")
  ok("insert", insBody:find("if not ns.noteInsertAt or not ns.noteInsertPadding then\n    return false\n", 1, true) ~= nil,
    "Note_InsertAtCursor: insert helpers missing returns false")

  -- Calc.lua: "Note is full" when insert returns false (Claude R2 minor 3)
  local calcSrc = read(ADDON .. "/Calc.lua") or ""
  local iin = calcSrc:match("local function insertIntoNote%(%)(.-)\nend\n") or ""
  ok("calc", iin:find("okIns == false", 1, true) ~= nil and iin:find('say("Note is full")', 1, true) ~= nil,
    "Calc insertIntoNote shows 'Note is full' when insert returns false")

  -- Overflow check in insertIntoNote: when api.insertNote returns false, room, status reports overflow
  local prevApi = ns._ChatCopy.api
  local insertedCount = 0
  ns._ChatCopy.api = {
    noteReady = function() return true end,
    insertNote = function(piece)
      if #piece > 10 then return false, 10 end
      insertedCount = insertedCount + 1
      return true, 10 - #piece
    end,
    say = function() end,
  }
  ns.ChatCopy_Toggle()
  ns._ChatCopy.edit:SetText("12345678901234567890")
  ns._ChatCopy.insert._scripts.OnClick(ns._ChatCopy.insert)
  local st = ns._ChatCopy.status:GetText() or ""
  ok("insert", insertedCount == 0 and st:find("Too long", 1, true) ~= nil, "Overflow must not report success: " .. tostring(st))
  ns.ChatCopy_Close()
  ns._ChatCopy.api = prevApi

  -- Status line fits at minimum width (360px -> status rect is 336px)
  local prevSel, prevCF1 = _G.SELECTED_CHAT_FRAME, _G.ChatFrame1
  local big = { name = "General", _m = {} }
  for i = 1, 200 do big._m[i] = "line " .. i end
  function big:GetNumMessages() return #self._m end
  function big:GetMessageInfo(i) return self._m[i] end
  _G.SELECTED_CHAT_FRAME = big
  ns.ChatCopy_Refresh()
  local statusTxt = ns._ChatCopy.status:GetText() or ""
  ok("layout", #statusTxt <= 50, "Status line should stay concise for 360px popup: " .. tostring(statusTxt))
  _G.SELECTED_CHAT_FRAME, _G.ChatFrame1 = prevSel, prevCF1
end

-- 0.17.0 in-game fixes: popup z-order and click-and-drag selection
do
  local C = ns._ChatCopy
  local f, edit = C.frame, C.edit
  -- popup on top of the main Notes window (DIALOG + toplevel)
  ok("strata", f:GetFrameStrata() == "FULLSCREEN_DIALOG",
    "Copy chat popup strata must be FULLSCREEN_DIALOG, got " .. tostring(f:GetFrameStrata()))
  ok("strata", f._topLevel == true, "Copy chat popup must call SetToplevel(true)")
  ns.ChatCopy_Close()
  f._raised = nil
  ns.ChatCopy_Toggle()
  ok("strata", f:IsShown() and f._raised == true, "opening the popup must Raise() it")
  ok("strata", f._scripts.OnUpdate == nil, "no OnUpdate while idle (popup just opened)")

  -- client model for a drag in the box
  local mouse = { x = 100, y = 100 }
  local btnDown = true
  local savedGCP, savedIMBD = _G.GetCursorPosition, _G.IsMouseButtonDown
  _G.GetCursorPosition = function() return mouse.x, mouse.y end
  _G.IsMouseButtonDown = function() return btnDown end
  local focusCalls, hlCalls = 0, {}
  local echoCursor = nil -- if set, HighlightText fires OnCursorChanged with this cursor
  local realSetFocus = edit.SetFocus
  edit.SetFocus = function(self) focusCalls = focusCalls + 1; self._focus = true end
  edit.HighlightText = function(self, a, b)
    hlCalls[#hlCalls + 1] = { a, b }
    self._hl = { a, b }
    if echoCursor ~= nil then
      self._cursor = echoCursor
      if self._scripts.OnCursorChanged then self._scripts.OnCursorChanged(self, 0, 0, 0, 12) end
    end
  end
  local function clientCursor(p)
    edit._cursor = p
    if edit._scripts.OnCursorChanged then edit._scripts.OnCursorChanged(edit, 0, 0, 0, 12) end
  end
  local function tick()
    local ou = f._scripts.OnUpdate
    if ou then ou(f, 0.016) end
  end
  local TEXT = "alpha bravo charlie delta echo foxtrot"
  local function openFresh(focused)
    ns.ChatCopy_Close()
    ns.ChatCopy_Toggle()
    edit:SetText(TEXT)
    C.sel = nil
    edit._focus = focused and true or false
    edit._hl = nil
    hlCalls, focusCalls = {}, 0
    mouse.x, mouse.y, btnDown, echoCursor = 100, 100, true, nil
  end
  local function down(p) edit._cursor = p; edit._scripts.OnMouseDown(edit, "LeftButton") end
  local function up(p) if p then edit._cursor = p end; edit._scripts.OnMouseUp(edit, "LeftButton") end
  local function lastHl() return hlCalls[#hlCalls] end
  local function hlStr() local h = lastHl(); return h and (tostring(h[1]) .. "," .. tostring(h[2])) or "none" end
  local function selStr() local s = C.sel; return s and (tostring(s.a) .. "," .. tostring(s.b)) or "nil" end

  -- forward drag: press at 6, client places cursor at 6, drag to 17
  openFresh(false)
  down(6)
  ok("focus", focusCalls == 1 and edit:HasFocus(), "press on an unfocused box focuses it once")
  ok("drag", f._scripts.OnUpdate ~= nil, "press attaches the drag OnUpdate")
  clientCursor(6) -- client places the cursor at the press
  tick()
  ok("drag", #hlCalls == 0, "no highlight before the mouse moves")
  mouse.x = 160
  clientCursor(17)
  tick()
  ok("drag", hlStr() == "6,17", "live drag highlights 6..17 via HighlightText, got " .. hlStr())
  mouse.x = 200
  clientCursor(24)
  tick()
  ok("drag", hlStr() == "6,24", "live drag extends to 6..24, got " .. hlStr())
  btnDown = false
  up(24)
  ok("drag", hlStr() == "6,24" and edit._hl and edit._hl[1] == 6 and edit._hl[2] == 24,
    "highlight stays 6..24 after release, got " .. hlStr())
  ok("drag", selStr() == "6,24", "release records C.sel 6..24, got " .. selStr())
  ok("drag", f._scripts.OnUpdate == nil, "OnUpdate cleared on mouse-up")
  ok("drag", C.drag == nil, "C.drag cleared on mouse-up")
  local ins = C.insert
  local beforeN = #noteInserted
  ins._scripts.OnClick(ins)
  ok("drag", noteInserted[beforeN + 1] == TEXT:sub(7, 24), "Insert into note uses the drag selection: " .. tostring(noteInserted[beforeN + 1]))

  -- anchor: the cursor sat at 2 before the press; the client moves it to 6 on the press
  openFresh(false)
  down(2)
  clientCursor(6)
  mouse.x = 160
  clientCursor(17)
  tick()
  btnDown = false
  up(17)
  ok("drag", selStr() == "6,17" and hlStr() == "6,17", "anchor is the client's cursor after the press: sel " .. selStr() .. " hl " .. hlStr())

  -- released before the next frame: mouse-up itself applies the final highlight
  openFresh(false)
  down(6)
  clientCursor(6)
  mouse.x = 160
  clientCursor(17)
  btnDown = false
  up(17)
  ok("drag", hlStr() == "6,17" and selStr() == "6,17", "mouse-up applies the final highlight 6..17: sel " .. selStr() .. " hl " .. hlStr())

  -- backward drag while already focused: no second SetFocus
  openFresh(true)
  down(24)
  ok("focus", focusCalls == 0, "press on an already focused box must not call SetFocus again, calls=" .. focusCalls)
  clientCursor(24)
  mouse.x = 40
  clientCursor(6)
  tick()
  ok("drag", hlStr() == "6,24", "backward drag highlights 6..24, got " .. hlStr())
  btnDown = false
  up(6)
  ok("drag", selStr() == "6,24", "backward drag records C.sel 6..24, got " .. selStr())

  -- client moved the cursor before OnMouseDown ran: first CursorChanged after the press is the anchor
  openFresh(false)
  down(11) -- client already placed it at 11
  clientCursor(11)
  mouse.x = 150
  clientCursor(20)
  tick()
  btnDown = false
  up(20)
  ok("drag", selStr() == "11,20", "anchor from the press cursor: " .. selStr())

  -- our own HighlightText echo must not move the anchor or the end
  openFresh(false)
  down(6)
  clientCursor(6)
  echoCursor = 0
  mouse.x = 160
  clientCursor(17)
  tick()
  tick()
  btnDown = false
  up(17)
  ok("drag", selStr() == "6,17" and hlStr() == "6,17", "HighlightText echo ignored: sel " .. selStr() .. " hl " .. hlStr())
  echoCursor = nil

  -- a plain click (no movement) selects nothing
  openFresh(false)
  down(6)
  clientCursor(6)
  btnDown = false
  up(6)
  ok("drag", C.sel == nil and #hlCalls == 0, "plain click makes no selection: sel " .. selStr() .. " hl " .. #hlCalls)
  ok("drag", f._scripts.OnUpdate == nil, "OnUpdate cleared after a plain click")

  -- released outside the box: the tick sees the button up and keeps the selection
  openFresh(false)
  down(6)
  clientCursor(6)
  mouse.x = 170
  clientCursor(19)
  tick()
  btnDown = false
  tick()
  ok("drag", selStr() == "6,19" and hlStr() == "6,19", "release outside keeps 6..19: sel " .. selStr() .. " hl " .. hlStr())
  ok("drag", C.drag == nil and f._scripts.OnUpdate == nil, "release outside clears C.drag and OnUpdate")

  -- hide and focus loss mid-drag clear C.drag and OnUpdate
  openFresh(false)
  down(6)
  ns.ChatCopy_Close()
  ok("drag", C.drag == nil and f._scripts.OnUpdate == nil, "OnHide clears C.drag and OnUpdate")
  openFresh(false)
  down(6)
  if edit._scripts.OnEditFocusLost then edit._scripts.OnEditFocusLost(edit) end
  ok("drag", C.drag == nil and f._scripts.OnUpdate == nil, "OnEditFocusLost clears C.drag and OnUpdate")

  -- secret cursor / mouse values never raise
  openFresh(false)
  _G.GetCursorPosition = function() return secret(1), secret(2) end
  local okD = pcall(function()
    down(6)
    clientCursor(6)
    tick()
    btnDown = false
    up(6)
  end)
  ok("secret", okD, "secret mouse position raised an error during a press")
  openFresh(false)
  _G.GetCursorPosition = function() return mouse.x, mouse.y end
  local okS3 = pcall(function()
    edit._cursor = secret(3)
    edit._scripts.OnMouseDown(edit, "LeftButton")
    if edit._scripts.OnCursorChanged then edit._scripts.OnCursorChanged(edit, secret(0), secret(0), 0, 12) end
    mouse.x = 160
    tick()
    btnDown = false
    up(nil)
  end)
  ok("secret", okS3, "secret cursor position raised an error during a drag")

  edit.SetFocus = realSetFocus
  _G.GetCursorPosition, _G.IsMouseButtonDown = savedGCP, savedIMBD
  ns.ChatCopy_Close()
end

-- 0.20.11: Forever 1.60.1 Copy chat drag-select. 128 General lines, 15
-- protected Battle.net KString presence lines, item links, and Tim's last
-- line. SetHeight fires OnTextChanged(self, false) on the next frame, and
-- the client's laid-out height differs from the measure height plus 12.
do
  local C = ns._ChatCopy
  local LAST = "[Raid Warning] [Ima Gaslighter]: https://discord.gg/sSxzCxvrTK"
  local URL = "https://discord.gg/sSxzCxvrTK"
  local TOKEN = "BNET_KSTRING_TOKEN"
  local PROT = ns.CHAT_COPY_PROTECTED_LINE
  ok("resize", C.copyLogOn ~= true, "chatcopylog is off by default")

  local function shownOf(raw)
    if type(raw) == "string" and raw:find(TOKEN, 1, true) then return PROT end
    return ns.ChatCopy_Strip(raw)
  end

  local msgs = {}
  for i = 1, 15 do
    msgs[i] = TOKEN .. " Friend" .. i .. " has come online."
  end
  msgs[16] = "|cffa335ee|Hitem:1234:0|h[Thorium Bar]|h|r x2"
  msgs[17] = "|cff1eff00|Hitem:2589|h[Linen Cloth]|h|r"
  msgs[18] = "|cff0070dd|Hitem:4306|h[Silk Cloth]|h|r please"
  for i = 19, 127 do
    msgs[i] = "[General] Player" .. i .. ": line " .. i
  end
  msgs[128] = LAST

  local shownLines = {}
  for i = 1, 128 do shownLines[i] = shownOf(msgs[i]) end
  local joined = table.concat(shownLines, "\n")
  local need = 6022 - #joined
  ok("resize", need >= 0, "constructed chat is already longer than 6022: " .. #joined)
  if need > 0 then
    msgs[19] = msgs[19] .. string.rep("x", need)
    shownLines[19] = shownOf(msgs[19])
    joined = table.concat(shownLines, "\n")
  end
  ok("resize", #joined == 6022, "padded shown text length is 6022, got " .. #joined)
  local urlAt = joined:find(URL, 1, true)
  ok("drag", urlAt == 5994, "discord.gg URL starts at byte 5994 (cursor 5993), got " .. tostring(urlAt))

  local gen = { name = "General", _m = msgs }
  function gen:GetNumMessages() return #self._m end
  function gen:GetMessageInfo(i) return self._m[i] end
  local prevSel, prevCF1 = _G.SELECTED_CHAT_FRAME, _G.ChatFrame1
  _G.SELECTED_CHAT_FRAME = gen
  _G.ChatFrame1 = gen

  local timers = {}
  local savedTimer = _G.C_Timer
  _G.C_Timer = { After = function(_, fn) timers[#timers + 1] = fn end }

  ns.ChatCopy_Close()
  ns.ChatCopy_Toggle()
  local f, edit, scroll = C.frame, C.edit, C.scroll
  ok("resize", edit ~= nil and scroll ~= nil, "copy chat box exists for the 128-line case")
  ok("resize", C.scrollChild ~= nil and C.scrollChild ~= edit, "scroll child is a plain Frame, not the EditBox")
  ok("resize", C.titleBar ~= nil, "title-bar drag region exists")
  ok("resize", f._drag == nil, "popup itself is not RegisterForDrag")
  ok("resize", edit.IsMouseEnabled == nil or edit:IsMouseEnabled() ~= false, "edit EnableMouse(true)")
  ok("resize", edit._fpnHeightModel == true, "Forever height model was installed before the window was built")

  -- Count writes on top of the height model installed at CreateFrame time.
  local pendingTC = false
  local setH, rectN, measureN = 0, 0, 0
  local rawH = edit.SetHeight
  edit.SetHeight = function(self, h)
    setH = setH + 1
    rawH(self, h)
    pendingTC = true
    self._hl = nil
  end

  -- Forever 1.60.1 EditBox: reject a combined string that contains a KString.
  local rawSet = edit.SetText
  edit.SetText = function(self, s)
    s = s or ""
    if type(s) == "string" and s:find(TOKEN, 1, true) then
      self._text = ""
    else
      self._text = s
    end
    local fn = self._scripts and self._scripts.OnTextChanged
    if fn then fn(self, false) end
  end
  ns.ChatCopy_Refresh()
  local text = edit:GetText() or ""
  ok("resize", #text == 6022, "shown 128-line text length 6022, got " .. #text)
  ok("resize", (C.protected or 0) == 15, "15 protected lines, got " .. tostring(C.protected))
  ok("resize", text:sub(-#LAST) == LAST, "last line is the raid warning Discord line")
  ok("resize", text:find("[Thorium Bar]", 1, true) ~= nil, "item links are shown")

  local rawRect = scroll.UpdateScrollChildRect
  scroll.UpdateScrollChildRect = function(self, ...)
    rectN = rectN + 1
    edit._hl = nil
    if rawRect then return rawRect(self, ...) end
  end
  local rawGSH = edit.GetStringHeight
  local inTextChanged = false
  local textMeasureN = 0
  edit.GetStringHeight = function(self, ...)
    measureN = measureN + 1
    if inTextChanged then textMeasureN = textMeasureN + 1 end
    if rawGSH then return rawGSH(self, ...) end
    return 0
  end

  local function flushTimers()
    local q = timers
    timers = {}
    for i = 1, #q do q[i]() end
  end
  local function idleFrame()
    -- Forever 1.60.1: a multi-line EditBox keeps sending OnTextChanged(self,
    -- false) on later frames after SetHeight, and the laid-out height differs.
    pendingTC = false
    inTextChanged = true
    if edit._scripts.OnTextChanged then edit._scripts.OnTextChanged(edit, false) end
    inTextChanged = false
    -- Layout still runs on size checks; fitEditHeight must no-op when the
    -- cached size is unchanged, even if GetHeight differs.
    if f._scripts.OnSizeChanged then f._scripts.OnSizeChanged(f, f:GetWidth(), f:GetHeight()) end
    flushTimers()
  end

  flushTimers()
  idleFrame()
  setH, rectN, measureN, textMeasureN = 0, 0, 0, 0
  for _ = 1, 10 do idleFrame() end
  ok("resize", setH == 0, "zero SetHeight writes over 10 idle frames, got " .. setH)
  ok("resize", rectN == 0, "zero UpdateScrollChildRect writes over 10 idle frames, got " .. rectN)
  ok("resize", textMeasureN == 0, "unchanged non-user OnTextChanged does not remeasure, got " .. textMeasureN)

  -- Drag across the discord.gg URL on the last line, then let one frame pass.
  local mouse = { x = 100, y = 100 }
  local btnDown = true
  local savedGCP, savedIMBD = _G.GetCursorPosition, _G.IsMouseButtonDown
  _G.GetCursorPosition = function() return mouse.x, mouse.y end
  _G.IsMouseButtonDown = function() return btnDown end
  local function clientCursor(p)
    edit._cursor = p
    if edit._scripts.OnCursorChanged then edit._scripts.OnCursorChanged(edit, 0, 0, 0, 12) end
  end
  local function tick()
    local ou = f._scripts.OnUpdate
    if ou then ou(f, 0.016) end
  end

  edit._cursor = #text
  edit._hl = nil
  mouse.x, mouse.y, btnDown = 100, 100, true
  edit._scripts.OnMouseDown(edit, "LeftButton")
  clientCursor(5993)
  mouse.x = 180
  clientCursor(#text)
  tick()
  btnDown = false
  edit._scripts.OnMouseUp(edit, "LeftButton")
  ok("drag", edit._hl and edit._hl[1] == 5993 and edit._hl[2] == 6022,
    "release highlights the discord.gg URL, got " .. tostring(edit._hl and (edit._hl[1] .. "," .. edit._hl[2]) or "none"))
  idleFrame()
  ok("drag", edit._hl and edit._hl[1] == 5993 and edit._hl[2] == 6022,
    "highlight on the discord.gg URL survives the frame after release, got "
      .. tostring(edit._hl and (edit._hl[1] .. "," .. edit._hl[2]) or "none"))
  ok("drag", C.sel and C.sel.a == 5993 and C.sel.b == 6022,
    "release records the URL selection, got " .. tostring(C.sel and (C.sel.a .. "," .. C.sel.b) or "nil"))

  -- Fast drag: mouse moves more than 4 px before the press OnCursorChanged.
  ns.ChatCopy_Close()
  ns.ChatCopy_Toggle()
  edit.SetText = function(self, s)
    s = s or ""
    if type(s) == "string" and s:find(TOKEN, 1, true) then
      self._text = ""
    else
      self._text = s
    end
    local fn = self._scripts and self._scripts.OnTextChanged
    if fn then fn(self, false) end
  end
  ns.ChatCopy_Refresh()
  flushTimers()
  idleFrame()
  text = edit:GetText() or ""
  edit._cursor = #text
  mouse.x, mouse.y, btnDown = 100, 100, true
  edit._scripts.OnMouseDown(edit, "LeftButton")
  ok("drag", C.drag and C.drag.anchor == #text, "press starts with the native cursor at #text")
  mouse.x = 160
  tick()
  ok("drag", C.drag and C.drag.pending == true, "fast drag keeps pending until the press OnCursorChanged")
  clientCursor(5993)
  ok("drag", C.drag and C.drag.anchor == 5993,
    "fast-drag anchor equals the press position 5993, got " .. tostring(C.drag and C.drag.anchor))
  clientCursor(#text)
  tick()
  btnDown = false
  edit._scripts.OnMouseUp(edit, "LeftButton")
  ok("drag", C.sel and C.sel.a == 5993, "fast-drag selection starts at the press position, got " .. tostring(C.sel and C.sel.a))

  -- m1: no press OnCursorChanged at all. Anchor stays at the pre-press cursor.
  ns.ChatCopy_Refresh()
  flushTimers()
  idleFrame()
  text = edit:GetText() or ""
  edit._cursor = #text
  edit._hl = nil
  mouse.x, mouse.y, btnDown = 100, 100, true
  edit._scripts.OnMouseDown(edit, "LeftButton")
  mouse.x = 160
  tick()
  btnDown = false
  edit._scripts.OnMouseUp(edit, "LeftButton")
  local emptyHl = edit._hl == nil or edit._hl[1] == edit._hl[2]
  ok("drag", C.sel == nil and emptyHl,
    "fast drag with no press OnCursorChanged makes no highlight: sel "
      .. tostring(C.sel and (C.sel.a .. "," .. C.sel.b) or "nil")
      .. " hl " .. tostring(edit._hl and (edit._hl[1] .. "," .. edit._hl[2]) or "none"))

  -- m1: press OnCursorChanged arrives in the same frame as the press.
  edit._cursor = #text
  edit._hl = nil
  mouse.x, mouse.y, btnDown = 100, 100, true
  edit._scripts.OnMouseDown(edit, "LeftButton")
  clientCursor(5993)
  ok("drag", C.drag and C.drag.anchor == 5993 and C.drag.pending == false,
    "same-frame press OnCursorChanged sets the anchor to 5993, got " .. tostring(C.drag and C.drag.anchor))
  mouse.x = 180
  clientCursor(#text)
  tick()
  btnDown = false
  edit._scripts.OnMouseUp(edit, "LeftButton")
  ok("drag", C.sel and C.sel.a == 5993 and C.sel.b == 6022,
    "same-frame press drag selects 5993..6022, got " .. tostring(C.sel and (C.sel.a .. "," .. C.sel.b) or "nil"))

  -- M1: a +14 px laid-out difference must leave the last line reachable.
  ok("scroll", scroll._fpnScrollModel == true, "sim models the Copy chat ScrollFrame")
  local viewH = tonumber(scroll:GetHeight()) or 0
  local beforeRange = tonumber(scroll:GetVerticalScrollRange()) or 0
  scroll:SetVerticalScroll(beforeRange)
  local pinnedBefore = (tonumber(scroll:GetVerticalScroll()) or 0) >= beforeRange - 1
  ok("scroll", pinnedBefore and beforeRange > 0,
    "setup starts at the bottom with a real scroll range, scroll="
      .. tostring(scroll:GetVerticalScroll()) .. " range=" .. tostring(beforeRange))
  edit._fpnLaidOutExtra = 14
  edit:SetHeight(C.editSetH)
  local childH = C.scrollChild and tonumber(C.scrollChild:GetHeight()) or 0
  local editH = tonumber(edit:GetHeight()) or 0
  ok("scroll", childH + 0.5 >= editH,
    "scroll child grows to the laid-out text height: child=" .. tostring(childH) .. " edit=" .. tostring(editH))
  local range = tonumber(scroll:GetVerticalScrollRange()) or 0
  ok("scroll", range > 0 and range + viewH + 0.5 >= childH,
    "last line is reachable: range=" .. tostring(range) .. " view=" .. tostring(viewH) .. " child=" .. tostring(childH))
  local cur = tonumber(scroll:GetVerticalScroll()) or 0
  ok("scroll", pinnedBefore and cur >= range - 1,
    "view stays pinned to the bottom after the child grows, scroll=" .. tostring(cur) .. " range=" .. tostring(range))

  -- If the view was not at the bottom, growing the child must not jump it.
  scroll:SetVerticalScroll(0)
  local held = tonumber(scroll:GetVerticalScroll()) or 0
  edit._fpnLaidOutExtra = 28
  edit:SetHeight(C.editSetH)
  local afterHold = tonumber(scroll:GetVerticalScroll()) or 0
  local afterRange = tonumber(scroll:GetVerticalScrollRange()) or 0
  ok("scroll", held == 0 and afterHold == 0 and afterRange > range,
    "view that was not at the bottom does not jump, scroll=" .. tostring(afterHold)
      .. " range=" .. tostring(afterRange))
  edit._fpnLaidOutExtra = 3

  -- Diagnostic log: opt-in, capped, never stores chat text.
  ok("resize", C.copyLogOn ~= true, "chatcopylog stays off until /pnotes chatcopylog on")
  local said = {}
  local prevApi = C.api
  C.api = { say = function(m) said[#said + 1] = m end, noteReady = function() return false end }
  ns.ChatCopy_LogSlash("on")
  ok("resize", C.copyLogOn == true, "chatcopylog on enables the log")
  mouse.x, mouse.y, btnDown = 100, 100, true
  edit._cursor = 10
  edit._scripts.OnMouseDown(edit, "LeftButton")
  clientCursor(10)
  mouse.x = 140
  clientCursor(20)
  tick()
  btnDown = false
  edit._scripts.OnMouseUp(edit, "LeftButton")
  local blob = ""
  local k = C.copyLog
  if type(k) == "table" and type(k.log) == "table" then
    for i = 1, #k.log do blob = blob .. tostring(k.log[i] or "") .. "\n" end
  end
  ok("resize", blob:find("OnMouseDown", 1, true) ~= nil and blob:find("press=", 1, true) ~= nil,
    "chatcopylog records the press position")
  ok("resize", blob:find("OnCursorChanged", 1, true) ~= nil and blob:find("first=", 1, true) ~= nil,
    "chatcopylog records the first OnCursorChanged")
  ok("resize", blob:find("HighlightText", 1, true) ~= nil and blob:find("a=", 1, true) ~= nil,
    "chatcopylog records HighlightText ranges")
  ok("resize", blob:find("discord.gg", 1, true) == nil and blob:find("Ima Gaslighter", 1, true) == nil
    and blob:find(TOKEN, 1, true) == nil, "chatcopylog never stores chat text")
  local seq = k and tonumber(k.seq) or 0
  for _ = 1, 250 do
    if edit._scripts.OnTextChanged then edit._scripts.OnTextChanged(edit, false) end
  end
  local kept = 0
  if type(C.copyLog.log) == "table" then
    for i = 1, 400 do if C.copyLog.log[i] then kept = kept + 1 end end
  end
  ok("resize", kept <= 200, "chatcopylog caps entries at 200, kept " .. kept)
  ns.ChatCopy_LogSlash("off")
  ok("resize", C.copyLogOn ~= true, "chatcopylog off disables the log")
  said = {}
  ns.ChatCopy_LogSlash("")
  local printed = table.concat(said, "\n")
  ok("resize", printed:find("Copy chat log is off", 1, true) ~= nil and printed:find("OnTextChanged", 1, true) ~= nil,
    "chatcopylog prints entries while logging is off")
  C.api = prevApi

  edit.SetText = rawSet
  edit.SetHeight = rawH
  edit.GetStringHeight = rawGSH
  scroll.UpdateScrollChildRect = rawRect
  _G.GetCursorPosition, _G.IsMouseButtonDown = savedGCP, savedIMBD
  _G.C_Timer = savedTimer
  _G.SELECTED_CHAT_FRAME, _G.ChatFrame1 = prevSel, prevCF1
  ns.ChatCopy_Close()
end

print(string.format("notes_chat_copy: TOTAL %d passed, %d failed", passes, fails))
print(string.format("notes_chat_copy: %d passed, %d failed", passes, fails))
if fails > 0 then os.exit(1) end
