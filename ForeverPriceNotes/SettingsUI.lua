-- Notes 0.3.44: "Settings" tab (Tim, 1 Dec 2026). Every slash-command switch as a checkbox with a
-- plain-English explanation. A click runs the slash command itself (SettingsLogic.Command), so the switch
-- and the command change the same saved setting; the boxes are read back from the saved keys, so a typed
-- command shows here too. Plain frames only: nothing protected, never takes keyboard focus.
local _, ns = ...
ns = ns or {}
local L = ns.SettingsLogic
local UI = {}
ns.SettingsUI = UI

UI.TAB_LABEL = "Settings"
UI.TAB_TIP = "Settings: every on/off switch, with what it does (no slash commands to remember)"
UI.TITLE = "Notes - Settings"
UI.WHEEL_STEP = 40

local PANEL_NAME = "ForeverPriceNotesSettingsPanel"
local panel, list, bar, thumb, ruler
local api, shown = nil, false
local rowsW = {} -- entry id -> widgets
local heads = {} -- group id -> fontstring
local introLines = {}
local W = { lastTop = 78, offset = 0, total = 0, listH = 0, plan = nil, planW = nil, painted = {} }
UI.W = W

local function fill(tex, r, g, b, a)
  if not tex then return end
  if tex.SetColorTexture then tex:SetColorTexture(r, g, b, a or 1) else tex:SetTexture(r, g, b, a or 1) end
end

local function font(fs, name)
  if fs and fs.SetFontObject and _G[name] then pcall(fs.SetFontObject, fs, _G[name]) end
end

local function plain(v)
  if issecretvalue and issecretvalue(v) then return nil end
  return v
end

local function root()
  local r = api and api.getRoot and api.getRoot() or _G.ForeverPriceNotesDB
  return type(r) == "table" and r or {}
end

local function entryById(id)
  for i = 1, #L.ENTRIES do if L.ENTRIES[i].id == id then return L.ENTRIES[i] end end
end

function UI.Measure(text)
  if not ruler then return #(text or "") * 6 end
  ruler:SetText(text or "")
  local ok, w = pcall(ruler.GetStringWidth, ruler)
  w = tonumber(plain(ok and w or nil))
  if not w or w <= 0 then return #(text or "") * 6 end
  return w
end

-- Run the same slash command the player would type.
function UI.Run(via, msg)
  if api and api.run then return api.run(via, msg) end
end

function UI.TestOpacitySlider()
  local w = rowsW.mine_minialpha
  return w and w.slider
end

function UI.Click(id)
  local e = entryById(id)
  if not e then return end
  if e.kind == "slider" then return end
  if e.kind == "choice" then
    -- Quiet: Mining Options direction is silent, so Settings matches it.
    if e.id == "mine_dir" and ns.Mining_ToggleDirectionOrCount then
      ns.Mining_ToggleDirectionOrCount()
    elseif e.id == "mine_dir" and ns.Mining_ToggleRouteDirection then
      ns.Mining_ToggleRouteDirection()
    else
      local cmd = L.Command(e)
      if cmd then UI.Run(e.via, cmd) end
    end
    UI.PaintStates()
    return
  end
  local cur = L.Get(e, root())
  local cmd = L.Command(e, not cur, cur)
  if cmd then UI.Run(e.via, cmd) end
  UI.PaintStates()
end

local function RoadRow()
  return ns.MiningMap and ns.MiningMap.GetRoute
    and ns.MiningLogic and ns.MiningLogic.IsRoadRoute
    and ns.MiningLogic.IsRoadRoute(ns.MiningMap.GetRoute())
end

local function DirRowLabel(e)
  if e and e.id == "mine_dir" and RoadRow() then
    return "Road count", "/fmine count up|down|toggle"
  end
  return e.label, e.slash
end

local function makeChoice(parent, e)
  local b = CreateFrame("Button", nil, parent)
  b:EnableMouse(true)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(b)
  fill(bg, 0.16, 0.15, 0.08, 1)
  local fsLabel = b:CreateFontString(nil, "OVERLAY")
  font(fsLabel, "GameFontHighlightSmall")
  fsLabel:SetPoint("CENTER", b, "CENTER", 0, 0)
  if fsLabel.SetTextColor then fsLabel:SetTextColor(1, 0.82, 0) end
  b.fpnText = fsLabel
  b.fpnId = e.id
  b:SetScript("OnClick", function(self) UI.Click(self.fpnId) end)
  b:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local title = e.label .. "  (" .. e.slash .. ")"
    local help = e.help
    if e.id == "mine_dir" and RoadRow() then
      title = "Road count  (/fmine count up|down|toggle)"
      help = "Node numbers stay the same. Up runs 1, 2, 3. Down runs 3, 2, 1."
    end
    if GameTooltip.SetText then GameTooltip:SetText(title) end
    if GameTooltip.AddLine and help then
      GameTooltip:AddLine(help, 0.9, 0.89, 0.82, true)
    end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  function b:SetChoice(text)
    if self.fpnText then self.fpnText:SetText(text or "") end
  end
  return b
end

local function makeSlider(parent, e)
  local sbar = CreateFrame("Frame", nil, parent)
  sbar:SetSize(180, 14)
  sbar:EnableMouse(true)
  local track = sbar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints(sbar)
  fill(track, 0.16, 0.16, 0.12, 1)
  local fillTex = sbar:CreateTexture(nil, "ARTWORK")
  fillTex:SetPoint("TOPLEFT", sbar, "TOPLEFT", 0, 0)
  fillTex:SetPoint("BOTTOMLEFT", sbar, "BOTTOMLEFT", 0, 0)
  fillTex:SetWidth(60)
  fill(fillTex, 1, 0.82, 0.2, 1)
  local sthumb = CreateFrame("Button", nil, sbar)
  sthumb:SetSize(10, 18)
  sthumb:EnableMouse(true)
  local tbg = sthumb:CreateTexture(nil, "OVERLAY")
  tbg:SetAllPoints(sthumb)
  fill(tbg, 1, 1, 1, 1)
  sbar._lo, sbar._hi, sbar._value = e.min or 0.1, e.max or 1, e.def or 0.6
  sbar._fill, sbar._thumb = fillTex, sthumb
  sbar._entry = e
  sbar._dragging = false
  function sbar:Repaint()
    local width = tonumber(plain(self:GetWidth())) or 180
    local t = 0
    if self._hi > self._lo then
      t = (self._value - self._lo) / (self._hi - self._lo)
    end
    local x = t * width
    if x < 4 then x = 4 end
    if self._fill.SetWidth then self._fill:SetWidth(x) end
    if self._thumb.ClearAllPoints then self._thumb:ClearAllPoints() end
    self._thumb:SetPoint("CENTER", self, "LEFT", x, 0)
  end
  function sbar:SetValue(v, silent)
    v = tonumber(v)
    if type(v) ~= "number" then return end
    if v < self._lo then v = self._lo elseif v > self._hi then v = self._hi end
    local step = self._entry and self._entry.step
    if type(step) == "number" and step > 0 then
      v = math.floor(v / step + 0.5) * step
      v = math.floor(v * 100 + 0.5) / 100
    end
    self._value = v
    self:Repaint()
    if not silent then
      -- Quiet setter: UI sliders must not print the slash confirmation.
      if self._entry and self._entry.id == "mine_minialpha" and ns.Mining_SetMinimapAlpha then
        ns.Mining_SetMinimapAlpha(v)
      else
        local cmd = (self._entry.cmd or "minialpha") .. " " .. tostring(v)
        UI.Run(self._entry.via, cmd)
      end
    end
  end
  function sbar:GetValue()
    return self._value
  end
  local function applyFromCursor()
    local left = tonumber(plain(sbar.GetLeft and sbar:GetLeft()))
    local width = tonumber(plain(sbar:GetWidth())) or 180
    local scale = 1
    if sbar.GetEffectiveScale then
      local ok, s = pcall(sbar.GetEffectiveScale, sbar)
      s = tonumber(plain(ok and s or nil))
      if ok and type(s) == "number" and s > 0 then scale = s end
    end
    if type(GetCursorPosition) ~= "function" or type(left) ~= "number" or width <= 0 then
      return
    end
    local ok, cx = pcall(GetCursorPosition)
    cx = tonumber(plain(ok and cx or nil))
    if type(cx) ~= "number" then return end
    local t = (cx / scale - left) / width
    if t < 0 then t = 0 elseif t > 1 then t = 1 end
    sbar:SetValue(sbar._lo + t * (sbar._hi - sbar._lo))
  end
  local function stopDrag()
    sbar._dragging = false
    sbar:SetScript("OnUpdate", nil)
  end
  local function startDrag()
    sbar._dragging = true
    sbar:SetScript("OnUpdate", function()
      if not sbar._dragging then return end
      if type(_G.IsMouseButtonDown) == "function" and not _G.IsMouseButtonDown("LeftButton") then
        stopDrag()
        return
      end
      applyFromCursor()
    end)
    applyFromCursor()
  end
  sbar:SetScript("OnMouseDown", startDrag)
  sbar:SetScript("OnMouseUp", stopDrag)
  sbar:SetScript("OnHide", stopDrag)
  sthumb:SetScript("OnMouseDown", startDrag)
  sthumb:SetScript("OnMouseUp", stopDrag)
  sbar.StopDrag = stopDrag
  sbar:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    if GameTooltip.SetText then GameTooltip:SetText(e.label .. "  (" .. e.slash .. ")") end
    if GameTooltip.AddLine and e.help then
      GameTooltip:AddLine(e.help, 0.9, 0.89, 0.82, true)
    end
    GameTooltip:Show()
  end)
  sbar:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  sbar:Repaint()
  return sbar
end

local function makeCheck(parent, e)
  local b = CreateFrame("Button", nil, parent)
  b:EnableMouse(true)
  local box = b:CreateTexture(nil, "ARTWORK")
  box:SetSize(L.CHECK, L.CHECK)
  box:SetPoint("TOPLEFT", b, "TOPLEFT", 2, -2)
  fill(box, 0.08, 0.09, 0.07, 1)
  local edge = b:CreateTexture(nil, "BORDER")
  edge:SetSize(L.CHECK + 2, L.CHECK + 2)
  edge:SetPoint("CENTER", box, "CENTER", 0, 0)
  fill(edge, 0.45, 0.42, 0.30, 1)
  local inner = b:CreateTexture(nil, "OVERLAY")
  inner:SetSize(7, 7)
  inner:SetPoint("CENTER", box, "CENTER", 0, 0)
  fill(inner, 1, 0.82, 0.2, 1)
  inner:Hide()
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  fill(hl, 1, 1, 1, 0.06)
  b.fpnInner, b.fpnEdge = inner, edge
  b.fpnId = e.id
  b:SetScript("OnClick", function(self) UI.Click(self.fpnId) end)
  b:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    local label, slash = DirRowLabel(e)
    if GameTooltip.SetText then GameTooltip:SetText(label .. "  (" .. slash .. ")") end
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  function b:SetChecked(on)
    self.fpnChecked = on and true or false
    if on then self.fpnInner:Show(); fill(self.fpnEdge, 1, 0.82, 0.2, 1)
    else self.fpnInner:Hide(); fill(self.fpnEdge, 0.45, 0.42, 0.30, 1) end
  end
  function b:GetChecked() return self.fpnChecked == true end
  return b
end

local function fs(parent, fontName, r, g, b)
  local f = parent:CreateFontString(nil, "OVERLAY")
  font(f, fontName)
  if f.SetJustifyH then f:SetJustifyH("LEFT") end
  if f.SetWordWrap then f:SetWordWrap(false) end
  if r and f.SetTextColor then f:SetTextColor(r, g, b) end
  return f
end

local function BuildPanel()
  if panel then return panel end
  local win = api and api.win
  if not win then return nil end
  panel = CreateFrame("Frame", PANEL_NAME, win)
  panel:Hide()
  local bg = panel:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(panel)
  fill(bg, 0.06, 0.06, 0.08, 0.92) -- 0.3.47: was 0.4 (Tim t6841u)
  ruler = panel:CreateFontString(nil, "OVERLAY")
  font(ruler, "GameFontHighlightSmall")
  ruler:Hide()
  list = CreateFrame("Frame", "ForeverPriceNotesSettingsList", panel)
  if list.SetClipsChildren then pcall(list.SetClipsChildren, list, true) end
  list:EnableMouseWheel(true)
  list:SetScript("OnMouseWheel", function(_, delta)
    UI.ScrollTo(W.offset - (tonumber(plain(delta)) or 0) * UI.WHEEL_STEP)
  end)
  bar = CreateFrame("Frame", "ForeverPriceNotesSettingsBar", panel)
  local track = bar:CreateTexture(nil, "BACKGROUND")
  track:SetAllPoints(bar)
  fill(track, 0.12, 0.12, 0.14, 0.9)
  thumb = CreateFrame("Button", "ForeverPriceNotesSettingsThumb", bar)
  local tt = thumb:CreateTexture(nil, "ARTWORK")
  tt:SetAllPoints(thumb)
  fill(tt, 0.55, 0.50, 0.32, 1)
  thumb:EnableMouse(true)
  bar:EnableMouse(true)
  bar:SetScript("OnMouseDown", function(self)
    -- click above / below the thumb pages up / down
    local cy = 0
    if GetCursorPosition then
      local okc, _, y = pcall(GetCursorPosition)
      if okc then cy = tonumber(plain(y)) or 0 end
    end
    local s = tonumber(plain(self.GetEffectiveScale and self:GetEffectiveScale() or 1)) or 1
    local ty = tonumber(plain(thumb.GetTop and thumb:GetTop() or nil))
    if ty and s > 0 then
      if cy / s > ty then UI.ScrollTo(W.offset - W.listH) else UI.ScrollTo(W.offset + W.listH) end
    end
  end)
  for gi = 1, #L.GROUPS do
    local g = L.GROUPS[gi]
    local h = fs(list, "GameFontNormal")
    h:SetText(g.title)
    heads[g.id] = h
  end
  for i = 1, #L.ENTRIES do
    local e = L.ENTRIES[i]
    local w = {}
    w.check = makeCheck(list, e)
    if e.kind == "slider" then
      w.slider = makeSlider(list, e)
      w.check:Hide()
    elseif e.kind == "choice" then
      w.choice = makeChoice(list, e)
      w.check:Hide()
    end
    w.label = fs(list, "GameFontHighlightSmall", 1, 1, 1)
    w.label:SetText(e.label)
    w.slash = fs(list, "GameFontDisableSmall", 0.55, 0.75, 1)
    w.slash:SetText(e.slash)
    w.help = {}
    rowsW[e.id] = w
  end
  panel:SetScript("OnHide", function()
    local w = rowsW.mine_minialpha
    if w and w.slider and w.slider.StopDrag then
      w.slider.StopDrag()
    end
  end)
  panel:SetScript("OnUpdate", function(_, elapsed)
    W.acc = (W.acc or 0) + (tonumber(elapsed) or 0)
    if W.acc < 0.3 then return end
    W.acc = 0
    if shown then UI.PaintStates() end
  end)
  return panel
end

local function place(f, r, offset)
  if not f or not r then return end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT", list, "TOPLEFT", r.x, -(r.y - offset))
  f:SetSize(math.max(1, r.w), math.max(1, r.h))
end

-- Re-read every switch from its saved key (a typed command shows here too).
function UI.PaintStates()
  if not panel then return end
  local rt = root()
  for i = 1, #L.ENTRIES do
    local e = L.ENTRIES[i]
    local w = rowsW[e.id]
    if e.kind == "slider" then
      local v = L.GetNumber(e, rt)
      if w and w.slider and W.painted[e.id] ~= v then
        w.slider:SetValue(v, true)
        W.painted[e.id] = v
      end
    elseif e.kind == "choice" then
      local text
      if e.id == "mine_dir" and RoadRow() then
        local count = "up"
        if ns.Mining_DB then
          local db = ns.Mining_DB()
          if db and ns.MiningLogic.NormalizeRoadCount then
            count = ns.MiningLogic.NormalizeRoadCount(db.roadCount)
          end
        end
        text = (count == "down") and "Count: Down" or "Count: Up"
      else
        local dir, isDefault
        if e.id == "mine_dir" and ns.Mining_EffectiveDirection then
          dir, isDefault = ns.Mining_EffectiveDirection()
        else
          dir = L.Get(e, rt)
          isDefault = dir == nil
        end
        if dir ~= "cw" and dir ~= "ccw" then
          text = "Direction: Not set"
        else
          local name = (dir == "ccw") and "Counterclockwise" or "Clockwise"
          text = isDefault and ("Direction: " .. name .. " (default)") or ("Direction: " .. name)
        end
      end
      if w and w.choice and W.painted[e.id] ~= text then
        w.choice:SetChoice(text)
        W.painted[e.id] = text
      end
      if e.id == "mine_dir" and w then
        local label, slash = DirRowLabel(e)
        if w.label and w.label:GetText() ~= label then
          w.label:SetText(label)
          W.planW = nil
        end
        if w.slash and w.slash:GetText() ~= slash then
          w.slash:SetText(slash)
          W.planW = nil
        end
        if W.planW == nil and shown then
          UI.Layout()
        end
      end
    else
      local on = L.Get(e, rt)
      if w and w.check and W.painted[e.id] ~= on then
        w.check:SetChecked(on)
        W.painted[e.id] = on
      end
    end
  end
end

function UI.ScrollTo(off)
  local maxOff = math.max(0, (W.total or 0) - (W.listH or 0))
  off = tonumber(off) or 0
  if off < 0 then off = 0 end
  if off > maxOff then off = maxOff end
  W.offset = math.floor(off + 0.5)
  UI.PaintRows()
end

function UI.PaintRows()
  if not panel or not W.plan then return end
  local off, h = W.offset, W.listH
  for _, r in ipairs(W.plan) do
    local vis = (r.y + r.h > off) and (r.y < off + h)
    if r.kind == "head" then
      local f = heads[r.id]
      if f then
        if vis then place(f, { x = r.x + 2, y = r.y + 3, w = r.w, h = r.h - 4 }, off); f:Show() else f:Hide() end
      end
    else
      local w = rowsW[r.id]
      if w then
        local parts = { w.check, w.label, w.slash }
        if w.slider then parts[#parts + 1] = w.slider end
        if w.choice then parts[#parts + 1] = w.choice end
        if vis then
          if w.slider and r.slider then
            w.check:Hide()
            place(w.slider, r.slider, off)
            w.slider:Show()
          elseif w.choice then
            w.check:Hide()
            place(w.choice, r.choice or { x = r.label.x, y = r.label.y + 16, w = 220, h = 18 }, off)
            w.choice:Show()
          else
            place(w.check, r.hit, off)
            w.check:Show()
          end
          place(w.label, r.label, off)
          place(w.slash, r.slash, off)
          w.label:Show()
          w.slash:Show()
          for li = 1, #r.lines do
            local hf = w.help[li]
            if not hf then
              hf = fs(list, "GameFontHighlightSmall", 0.80, 0.80, 0.74)
              w.help[li] = hf
            end
            hf:SetText(r.lines[li])
            place(hf, { x = r.help.x, y = r.help.y + (li - 1) * L.LINE_H, w = r.help.w, h = L.LINE_H }, off)
            hf:Show()
          end
          for li = #r.lines + 1, #w.help do w.help[li]:Hide() end
        else
          for _, p in ipairs(parts) do p:Hide() end
          for li = 1, #w.help do w.help[li]:Hide() end
        end
      end
    end
  end
  -- scroll bar
  if bar and thumb then
    local total = math.max(1, W.total)
    if total <= h then
      bar:Hide()
    else
      bar:Show()
      local bh = h
      local th = math.max(20, math.floor(bh * h / total))
      local ty = math.floor((bh - th) * off / math.max(1, total - h))
      thumb:ClearAllPoints()
      thumb:SetPoint("TOPLEFT", bar, "TOPLEFT", 0, -ty)
      thumb:SetSize(L.GUTTER - 4, th)
    end
  end
  UI.PaintStates()
end

-- Panel geometry (pure numbers; the kit checks it at every window size).
function UI.Geometry(pw, ph, measure)
  local G = {}
  local lines = L.Wrap(L.INTRO, math.max(60, pw - 8), measure)
  G.introLines = lines
  G.intro = { x = 4, y = 4, w = pw - 8, h = #lines * L.LINE_H }
  local listTop = 4 + #lines * L.LINE_H + 6
  G.list = { x = 4, y = listTop, w = pw - 8, h = math.max(20, ph - listTop - 4) }
  G.bar = { x = pw - 4 - (L.GUTTER - 4), y = listTop, w = L.GUTTER - 4, h = G.list.h }
  return G
end

function UI.Layout()
  if not panel or not shown then return end
  local pw = tonumber(plain(panel:GetWidth())) or 0
  local ph = tonumber(plain(panel:GetHeight())) or 0
  if pw <= 0 or ph <= 0 then return end
  local G = UI.Geometry(pw, ph, UI.Measure)
  for i = 1, #G.introLines do
    local f = introLines[i]
    if not f then f = fs(panel, "GameFontHighlightSmall", 0.9, 0.85, 0.6); introLines[i] = f end
    f:ClearAllPoints()
    f:SetPoint("TOPLEFT", panel, "TOPLEFT", G.intro.x, -(G.intro.y + (i - 1) * L.LINE_H))
    f:SetSize(G.intro.w, L.LINE_H)
    f:SetText(G.introLines[i])
    f:Show()
  end
  for i = #G.introLines + 1, #introLines do introLines[i]:Hide() end
  list:ClearAllPoints()
  list:SetPoint("TOPLEFT", panel, "TOPLEFT", G.list.x, -G.list.y)
  list:SetSize(G.list.w, G.list.h)
  bar:ClearAllPoints()
  bar:SetPoint("TOPLEFT", panel, "TOPLEFT", G.bar.x, -G.bar.y)
  bar:SetSize(G.bar.w, G.bar.h)
  if W.planW ~= G.list.w then
    local entries = L.ENTRIES
    if RoadRow() then
      entries = {}
      for i = 1, #L.ENTRIES do
        local e = L.ENTRIES[i]
        if e.id == "mine_dir" then
          local copy = {}
          for k, v in pairs(e) do copy[k] = v end
          copy.label, copy.slash = DirRowLabel(e)
          entries[i] = copy
        else
          entries[i] = e
        end
      end
    end
    W.plan, W.total = L.Plan(G.list.w, entries, L.GROUPS, UI.Measure)
    W.planW = G.list.w
  end
  W.listH = G.list.h
  W.geometry = G
  UI.ScrollTo(W.offset)
end

function ns.Settings_Build(win, pnApi)
  api = pnApi or {}
  api.win = win
  BuildPanel()
  return panel
end

function ns.Settings_IsShown()
  return shown == true
end

function ns.Settings_SetShown(want)
  want = want == true
  if want == shown then
    if want and api and api.layout then api.layout() end
    return
  end
  shown = want
  if want then
    if ns.Views_HideOthers then ns.Views_HideOthers("Settings") end -- 0.3.48: one place (Logic.lua)
    BuildPanel()
    W.painted = {}
    if panel then panel:Show() end
  else
    if panel then panel:Hide() end
  end
  if api and api.onShownChanged then api.onShownChanged(shown) end
  if api and api.layout then api.layout() end
end

function ns.Settings_Layout(top)
  if not panel or not api or not api.win then return end
  if not shown then panel:Hide(); return end
  if type(top) == "number" then W.lastTop = top end
  top = W.lastTop or top or 78
  local right = 10
  if ns.Map_IsVisible and ns.Map_IsVisible() and ns.Map_ReservedWidth then
    right = (ns.Map_ReservedWidth() or 0) + 16
  end
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", api.win, "TOPLEFT", 10, -(top + 4))
  panel:SetPoint("BOTTOMRIGHT", api.win, "BOTTOMRIGHT", -right, 42)
  panel:Show()
  UI.Layout()
end
