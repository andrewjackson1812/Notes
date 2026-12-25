-- ForeverPriceNotes 0.15.0: the PvP tab.
-- Built the first time the tab is shown. ForeverPriceNotes_PvPDB loads then, and
-- never during combat. Opening the tab in combat arms one PLAYER_REGEN_ENABLED
-- retry. Rows use the item id for the game tooltip, chat link, and dressing room.
-- 0.19.8: list and grid scroll bars replace UIPanelScrollBarTemplate's default
-- OnValueChanged before SetMinMaxValues or SetValue. That default calls
-- GetParent():SetVerticalScroll, and the PvP panel is a plain Frame.
local _, ns = ...
local P = ns.PvP

local S = {
  shown = false, built = false, view = "gear", cls = nil, spec = 1, variant = 1,
  offset = 0, rows = {}, cells = {}, picks = {}, pop = false, detail = nil,
}
local api, panel

local function plain(v)
  local ok, out = pcall(function()
    if v == nil then return nil end
    local sec = rawget(_G, "issecretvalue")
    if type(sec) == "function" then
      local oks, s = pcall(sec, v)
      if not oks or s == true then return nil end
    end
    return v
  end)
  if not ok then return nil end
  return out
end

local function say(msg)
  if api and api.say then api.say(msg) return end
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
    DEFAULT_CHAT_FRAME:AddMessage("|cff88ccffNotes:|r " .. tostring(msg))
  end
end

local function fill(tex, r, g, b, a)
  if not tex then return end
  a = a or 1
  if tex.SetColorTexture and pcall(tex.SetColorTexture, tex, r, g, b, a) then
    return
  end
  if tex.SetTexture then
    pcall(tex.SetTexture, tex, r, g, b, a)
  end
end

local function font(fs, name)
  local f = _G[name]
  if fs and fs.SetFontObject and f then fs:SetFontObject(f) end
end

local function oneLine(fs)
  if not fs then return end
  if fs.SetWordWrap then pcall(fs.SetWordWrap, fs, false) end
  if fs.SetHeight then pcall(fs.SetHeight, fs, 14) end
end

local function root()
  local db = api and api.getDB and api.getDB() or _G.ForeverPriceNotesDB
  if type(db) ~= "table" then
    _G.ForeverPriceNotesDB = {}
    db = _G.ForeverPriceNotesDB
  end
  return db
end

local function toggles()
  return P.Toggles(root())
end

local VIEWS = {
  { key = "gear", toggle = "viewGear", label = "Gear" },
  { key = "bis", toggle = "viewBis", label = "BiS" },
  { key = "talents", toggle = "viewTalents", label = "Talents" },
  { key = "ranks", toggle = "viewRanks", label = "Ranks" },
}

local function viewOn(key)
  local t = toggles()
  for i = 1, #VIEWS do
    if VIEWS[i].key == key then return t[VIEWS[i].toggle] == true end
  end
  return false
end

local function firstView()
  for i = 1, #VIEWS do
    if viewOn(VIEWS[i].key) then return VIEWS[i].key end
  end
  return nil
end

local function ensureClass()
  if S.cls and P.ClassIndex(S.cls) then return end
  S.cls = P.PlayerClass() or "PALADIN"
  S.spec = 1
  S.variant = 1
end

-- ---------------------------------------------------------------- item link behavior
local function itemInfo(id)
  local fn = (C_Item and C_Item.GetItemInfo) or GetItemInfo
  if type(fn) ~= "function" or not id then return nil end
  local ok, name, link, quality = pcall(fn, id)
  if not ok then return nil end
  name, link, quality = plain(name), plain(link), tonumber(plain(quality))
  if type(name) ~= "string" then return nil end
  return name, link, quality
end

local function showTip(owner, id, text)
  if not GameTooltip or not owner then return end
  GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
  if id then
    local ok = pcall(GameTooltip.SetHyperlink, GameTooltip, "item:" .. id)
    if ok then
      if text and GameTooltip.AddLine then GameTooltip:AddLine(text, 0.8, 0.8, 0.8, true) end
      GameTooltip:Show()
      return
    end
  end
  if GameTooltip.SetText then GameTooltip:SetText(text or "") end
  GameTooltip:Show()
end

local function onItemClick(frame, id, button)
  if not id then
    say("This row has no verified item id.")
    return
  end
  local _, link = itemInfo(id)
  button = button or "LeftButton"
  if button == "RightButton" then
    if ns.ItemShare_OnRowClick then ns.ItemShare_OnRowClick(frame, button, id) end
    return
  end
  if IsModifiedClick and IsModifiedClick("CHATLINK") then
    if ns.BIS_InsertLink and link then ns.BIS_InsertLink(link) end
    return
  end
  if IsModifiedClick and IsModifiedClick("DRESSUP") then
    if DressUpItemLink and link then pcall(DressUpItemLink, link) end
    return
  end
  if ItemRefTooltip and ItemRefTooltip.SetHyperlink then
    pcall(ItemRefTooltip.SetHyperlink, ItemRefTooltip, "item:" .. id)
    if ItemRefTooltip.Show then ItemRefTooltip:Show() end
  end
end

-- ---------------------------------------------------------------- rows
local ROW_H = 34

local function listViewH()
  if S.scroll and S.scroll.GetHeight then
    local ok, h = pcall(S.scroll.GetHeight, S.scroll)
    h = ok and tonumber(plain(h)) or nil
    if h and h > 0 then return h end
  end
  return S.listViewH or 230
end

local function rowHeightNow()
  local t = toggles()
  local compact = (S.view == "bis" and t.bisCompact) or (S.view == "talents" and t.talCompact)
  return compact and 18 or ROW_H
end

local function visibleCount()
  return P.VisibleRows(listViewH(), rowHeightNow())
end

local function makeRow(parent, i)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(ROW_H - 2)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  fill(bg, 0.08, 0.08, 0.1, i % 2 == 0 and 0.35 or 0.15)
  b.bg = bg
  local slot = b:CreateFontString(nil, "OVERLAY")
  font(slot, "GameFontNormalSmall")
  slot:SetPoint("TOPLEFT", 6, -2)
  slot:SetWidth(120)
  slot:SetJustifyH("LEFT")
  oneLine(slot)
  b.slot = slot
  local name = b:CreateFontString(nil, "OVERLAY")
  font(name, "GameFontHighlightSmall")
  name:SetPoint("TOPLEFT", 128, -2)
  name:SetPoint("RIGHT", -8, 0)
  name:SetJustifyH("LEFT")
  oneLine(name)
  b.name = name
  local sub = b:CreateFontString(nil, "OVERLAY")
  font(sub, "GameFontDisableSmall")
  sub:SetPoint("BOTTOMLEFT", 6, 2)
  sub:SetPoint("RIGHT", -8, 0)
  sub:SetJustifyH("LEFT")
  oneLine(sub)
  b.sub = sub
  b:SetScript("OnEnter", function(self)
    if self.tipId or self.tip then showTip(self, self.tipId, self.tip) end
  end)
  b:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  b:SetScript("OnClick", function(self, button) onItemClick(self, self.tipId, button) end)
  b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
  return b
end

local function ensurePool(n)
  if not S.child then return end
  for i = #S.rows + 1, n do
    S.rows[i] = makeRow(S.child, i)
  end
end

local function hexColor(q)
  local map = ns.BIS_QUALITY_HEX or P.HEX
  local hex = map[q]
  if type(hex) ~= "string" or #hex ~= 6 then return 1, 1, 1 end
  return tonumber(hex:sub(1, 2), 16) / 255, tonumber(hex:sub(3, 4), 16) / 255, tonumber(hex:sub(5, 6), 16) / 255
end

local function itemColor(id, on)
  if not on or not id then return nil end
  local _, _, q = itemInfo(id)
  if not q then
    local rec = P.Item(id)
    q = rec and rec.quality
  end
  if not q or q < 0 then return nil end
  return hexColor(q)
end

local function paintList(lines)
  local t = toggles()
  local compact = (S.view == "bis" and t.bisCompact) or (S.view == "talents" and t.talCompact)
  local h = compact and 18 or ROW_H
  local n = #lines
  local vis = visibleCount()
  ensurePool(vis)
  local maxOff
  S.offset, maxOff = P.ClampOffset(S.offset, n, vis)
  S.lineCount = n
  S.rowH = h
  S.visibleRows = vis
  local width = 400
  if S.scroll and S.scroll.GetWidth then
    local ok, w = pcall(S.scroll.GetWidth, S.scroll)
    w = ok and tonumber(plain(w)) or nil
    if w and w > 40 then width = w end
  end
  -- The child is only as tall as the rows on screen. Scrolling changes which
  -- data index each pooled row reads, not where that row sits.
  if S.child then
    S.child:SetSize(width, math.max(1, vis * h))
  end
  if S.scroll and S.scroll.SetVerticalScroll then
    pcall(S.scroll.SetVerticalScroll, S.scroll, 0)
  end
  if S.listBar and S.listBar.SetMinMaxValues then
    S.barLock = true
    pcall(S.listBar.SetMinMaxValues, S.listBar, 0, maxOff)
    pcall(S.listBar.SetValue, S.listBar, S.offset)
    if maxOff > 0 then S.listBar:Show() else S.listBar:Hide() end
    S.barLock = false
  end
  for i = 1, #S.rows do
    local b = S.rows[i]
    local line = (i <= vis) and lines[P.ListDataIndex(i, S.offset)] or nil
    if not line then
      b:Hide()
    else
      b:Show()
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", S.child, "TOPLEFT", 0, P.ListRowTop(i, h))
      b:SetPoint("RIGHT", S.child, "RIGHT", -4, 0)
      b:SetHeight(h - 2)
      b.slot:SetText(line.left or "")
      b.name:SetText(line.mid or "")
      b.sub:SetText(compact and "" or (line.sub or ""))
      b.tipId = line.id
      local full = (line.mid or "") .. ((line.sub and line.sub ~= "") and ("\n" .. line.sub) or "")
      b.tip = full ~= "" and full or line.tip
      local colorOn = S.view ~= "bis" or toggles().bisQuality == true
      local r, g, bC = itemColor(line.id, colorOn)
      if r then b.name:SetTextColor(r, g, bC) else b.name:SetTextColor(1, 1, 1) end
    end
  end
end

-- ---------------------------------------------------------------- gear / bis / ranks lines
local function gearLines()
  local lines = {}
  local rows = P.GearRows(root(), P.PlayerSide(), P.PlayerClass())
  local last
  for i = 1, #rows do
    local row = rows[i]
    local g = P.GearGroup(row.kind)
    if g ~= last then
      lines[#lines + 1] = { left = g, mid = "", sub = "" }
      last = g
    end
    local id = row.id
    local label = row.name or ""
    if row.side == "A" then label = label .. "  (Alliance)"
    elseif row.side == "H" then label = label .. "  (Horde)" end
    -- Names come from the database. Item lookup runs only for rows on screen.
    lines[#lines + 1] = {
      left = row.slot or "", mid = label, sub = row.note or "",
      id = id, tip = row.note,
    }
  end
  if #lines == 0 then
    lines[1] = { left = "", mid = "Nothing matches these filters.", sub = "Turn a group back on in Customize." }
  end
  return lines
end

local function bisLines()
  ensureClass()
  local t = toggles()
  local which = t.list == "prebis" and "prebis" or "endgame"
  local spec = select(1, P.SpecKey(S.cls, S.spec))
  local rows = P.BisRows(S.cls, spec or "", which)
  local faction = P.Faction(root(), P.PlayerSide())
  local lines = {}
  if #rows == 0 then
    lines[1] = { left = "", mid = "No " .. (which == "prebis" and "just-dinged" or "end-game") .. " list is stored for this spec.", sub = "The other list may still have rows." }
    return lines
  end
  for i = 1, #rows do
    local row = rows[i]
    local name = row.aname or ""
    local id = row.a
    if faction == "H" then
      name = row.hname or name
      -- A shared piece stores one id on the Alliance field. A different Horde
      -- name uses only its own id, never the Alliance item.
      if row.same then id = row.a else id = row.h end
    end
    local sub = P.BisLineText(row.source, t.bisSource == true, t.bisCost == true)
    if (t.bisAlt or faction == "B") and not row.same and row.hname and row.hname ~= row.aname and faction ~= "H" then
      sub = "Horde: " .. row.hname .. (sub ~= "" and "  " or "") .. sub
    end
    if t.bisAlt and faction == "H" and not row.same and row.aname and row.aname ~= row.hname then
      sub = "Alliance: " .. row.aname .. (sub ~= "" and "  " or "") .. sub
    end
    if not id then
      sub = (sub ~= "" and (sub .. "  ") or "") .. "Item id not verified."
    end
    if (faction ~= "H" and row.aIds) or (faction == "H" and row.hIds) then
      sub = (sub ~= "" and (sub .. "  ") or "") .. "More than one item id shares this name."
    end
    local r, g, b
    if t.bisQuality then r, g, b = itemColor(id, true) end
    lines[#lines + 1] = { left = row.slot or "", mid = name, sub = sub, id = id, tip = sub, r = r, g = g, b = b }
  end
  return lines
end

local function rankLines()
  local t = toggles()
  local faction = P.Faction(root(), P.PlayerSide())
  local lines = {}
  local rows = P.RankRows()
  for i = 1, #rows do
    local r = rows[i]
    local title = ""
    if t.rankTitles then
      if t.rankBoth or faction == "B" then title = r.a .. " / " .. r.h
      elseif faction == "H" then title = r.h
      else title = r.a end
    end
    local sub = string.format("%d Rank Points, %d total. %s", r.rp, r.cum, r.reward)
    lines[#lines + 1] = { left = "Rank " .. r.rank, mid = title, sub = sub, tip = sub }
  end
  if t.rankSeals and P.DB() and P.DB().seals then
    lines[#lines + 1] = { left = "Seals", mid = "Emboldened Seals", sub = "" }
    for i = 1, #P.DB().seals do
      local s = P.DB().seals[i]
      lines[#lines + 1] = {
        left = s.slot, mid = "Premier Emboldened " .. s.slot .. " Seal",
        sub = string.format("Rank %d, %d Honor", s.rank, s.honor),
        id = s.id, tip = "Verified Wowhead Forever tooltip.",
      }
    end
  end
  if t.rankR14 and P.DB() and P.DB().rank14 then
    lines[#lines + 1] = { left = "Weapons", mid = "Rank 14 costs", sub = "" }
    for i = 1, #P.DB().rank14 do
      local r = P.DB().rank14[i]
      lines[#lines + 1] = {
        left = r.kind, mid = string.format("%d Honor", r.honor),
        sub = string.format("%d %s marks", r.marks, P.BG_NAME[r.bg] or ""),
      }
    end
  end
  if t.rankVendors and P.DB() and P.DB().armorVendors then
    lines[#lines + 1] = { left = "Vendors", mid = "Armor", sub = "" }
    for i = 1, #P.DB().armorVendors do
      local v = P.DB().armorVendors[i]
      local side = v.side == "A" and "Alliance" or (v.side == "H" and "Horde" or "Both")
      lines[#lines + 1] = { left = side, mid = v.name, sub = v.city }
    end
  end
  return lines
end

-- ---------------------------------------------------------------- talents
local function currentBuild()
  ensureClass()
  local spec = select(1, P.SpecKey(S.cls, S.spec))
  local list = P.Builds(S.cls, spec or "")
  if S.variant > #list then S.variant = 1 end
  if S.variant < 1 then S.variant = 1 end
  return list[S.variant], spec, list
end

local function talentLines()
  local t = toggles()
  local build, spec = currentBuild()
  local lines = {}
  if not build then
    lines[1] = { left = "", mid = "No PvP build is stored for this spec.", sub = "" }
    return lines
  end
  local exp = P.Expand(S.cls, build)
  if not exp then
    lines[1] = { left = "", mid = "This build could not be expanded.", sub = "" }
    return lines
  end
  lines[#lines + 1] = {
    left = build.label or "PvP",
    mid = string.format("%s %d | %s %d | %s %d  (%d points)",
      exp.trees[1].name, exp.totals[1], exp.trees[2].name, exp.totals[2],
      exp.trees[3].name, exp.totals[3], exp.sum),
    sub = P.DB().disclaimer or "",
  }
  if build.warn then
    lines[#lines + 1] = { left = "Note", mid = build.warn, sub = "" }
  end
  S.buildWarn = build.warn
  if t.talKeys and type(build.keys) == "table" and #build.keys > 0 then
    local bits = {}
    for i = 1, #build.keys do bits[i] = build.keys[i] end
    lines[#lines + 1] = { left = "Key talents", mid = table.concat(bits, ", "), sub = "" }
  end
  if t.talNotes and build.note then
    lines[#lines + 1] = { left = "Notes", mid = build.note, sub = "Wowhead Forever, PvP Build, read 2026-12-12" }
  end
  if t.talView == "list" or t.talNodes then
    for ti = 1, 3 do
      local tree = exp.trees[ti]
      for i = 1, #tree.nodes do
        local n = tree.nodes[i]
        if t.talUnpicked or n.pts > 0 then
          local ch = P.Change(n.name)
          local sub = n.desc or ""
          if t.talChanges and ch then sub = ch end
          lines[#lines + 1] = {
            left = tree.name,
            mid = string.format("%s  %d/%d", n.name, n.pts, n.max),
            sub = sub,
            tip = sub,
          }
        end
      end
    end
  end
  if t.talNodes then
    local order = P.Order(S.cls, spec or "")
    if order and #order > 0 then
      local bits = {}
      for i = 1, #order do
        bits[i] = string.format("%s %d", order[i][1] or "", order[i][2] or 0)
      end
      lines[#lines + 1] = { left = "Learn order", mid = table.concat(bits, "; "), sub = "Wowhead talent order, 51 points." }
    else
      lines[#lines + 1] = { left = "Learn order", mid = "No clean 51-point learn order was stored for this spec.", sub = "" }
    end
  end
  return lines
end

local function borderColor(state)
  if state == "gold" then return 1, 0.82, 0 end
  if state == "green" then return 0.2, 0.9, 0.3 end
  return 0.35, 0.35, 0.35
end

local function paintGrid()
  if not S.grid then return end
  local t = toggles()
  local build = currentBuild()
  S.buildWarn = build and build.warn or nil
  if S.gridHead then
    local head = ""
    if build and build.label then head = build.label end
    if S.buildWarn and S.buildWarn ~= "" then
      head = (head ~= "" and (head .. "  ") or "") .. S.buildWarn
    end
    S.gridHead:SetText(head)
  end
  local exp = build and P.Expand(S.cls, build) or nil
  S.detailFromCompare = false
  if not t.talCompare then
    if S.detailBar and S.detailWasCompare then
      S.detailBar:SetText("")
      S.detailWasCompare = false
    end
  elseif S.cls ~= P.PlayerClass() then
    if S.detailBar then
      S.detailBar:SetText("Compare My Talents is only for your own class.")
      S.detailWasCompare = true
    end
  elseif exp then
    local mine, why = P.ReadTalents()
    if mine then
      local summary = P.Compare(exp, mine)
      if S.detailBar and summary then
        S.detailBar:SetText(string.format("Compared: %d match, %d fewer, %d more.",
          summary.same or 0, summary.fewer or 0, summary.more or 0))
        S.detailWasCompare = true
      end
    elseif S.detailBar then
      S.detailBar:SetText(why or "Talent read failed.")
      S.detailWasCompare = true
    end
  end
  for ti = 1, 3 do
    local tree = exp and exp.trees[ti]
    local title = S.gridTitles[ti]
    if title then
      title:SetText(tree and string.format("%s (%d)", tree.name, tree.total) or "")
    end
    local byPos = {}
    if tree then
      for i = 1, #tree.nodes do
        local n = tree.nodes[i]
        byPos[n.row .. ":" .. n.col] = n
      end
    end
    for row = 0, 6 do
      for col = 0, 3 do
        local cell = S.cells[ti][row * 4 + col + 1]
        local n = byPos[row .. ":" .. col]
        if not n or (n.pts == 0 and not t.talUnpicked) then
          cell:Hide()
        else
          cell:Show()
          local compactCell = S.gridPlan and S.gridPlan.cellH and S.gridPlan.cellH < 40
          local r, g, b = borderColor(n.state)
          if n.diff == "fewer" then r, g, b = 0.95, 0.25, 0.2
          elseif n.diff == "more" then r, g, b = 0.35, 0.65, 1 end
          fill(cell.border, r, g, b, n.pts == 0 and 0.45 or 1)
          if n.have and not compactCell then
            cell.badge:SetText(string.format("%d/%d you %d", n.pts, n.max, n.have))
          elseif n.have and compactCell then
            cell.badge:SetText(string.format("%d/%d", n.have, n.max))
          else
            cell.badge:SetText(string.format("%d/%d", n.pts, n.max))
          end
          cell.badge:SetTextColor(r, g, b)
          cell.label:SetText(n.name)
          cell.label:SetTextColor(n.pts == 0 and 0.55 or 1, n.pts == 0 and 0.55 or 1, n.pts == 0 and 0.55 or 1)
          if cell.icon.SetTexture and n.icon and n.icon ~= "" then
            pcall(cell.icon.SetTexture, cell.icon, "Interface\\Icons\\" .. n.icon)
          end
          cell.node = n
          cell.treeName = tree.name
          cell.needName = nil
          if n.req then
            local req = tree.nodes[n.req]
            cell.needName = req and req.name or nil
          end
          if cell.arrow then
            if n.req and not compactCell then
              cell.arrow:Show()
              local ar, ag, ab = n.reqMet and 1 or 0.45, n.reqMet and 0.82 or 0.45, n.reqMet and 0 or 0.45
              cell.arrow:SetTextColor(ar, ag, ab)
              cell.arrow:SetText(cell.needName and ("Needs: " .. cell.needName) or "Needs")
            else
              cell.arrow:Hide()
            end
          end
        end
      end
    end
  end
  local showGrid = t.talView ~= "list"
  if S.grid then S.grid:SetShown(showGrid) end
  if S.scroll then S.scroll:SetShown(not showGrid) end
end

local function setDetail(n, treeName)
  if not S.detailBar or not n then return end
  S.detailWasCompare = false
  local ch = toggles().talChanges and P.Change(n.name) or nil
  local req = ""
  if n.req then req = " Requires another talent." end
  S.detailBar:SetText(string.format("%s  %d/%d  %s row %d.%s %s%s",
    n.name, n.pts, n.max, treeName or "", (n.row or 0) + 1, req, n.desc or "", ch and ("  " .. ch) or ""))
end

function ns.PvP_SyncSearch()
  if not S.search or not S.search.SetText then return end
  local want = toggles().gearSearch or ""
  if type(want) ~= "string" then want = "" end
  local cur = ""
  if S.search.GetText then
    local ok, text = pcall(S.search.GetText, S.search)
    text = ok and plain(text) or nil
    if type(text) == "string" then cur = text end
  end
  if cur == want then return end
  S.searchSync = true
  pcall(S.search.SetText, S.search, want)
  S.searchSync = false
end

-- ---------------------------------------------------------------- paint
local function paintChrome()
  local t = toggles()
  for i = 1, #S.viewBtns do
    local b = S.viewBtns[i]
    local on = S.view == b.key and viewOn(b.key)
    fill(b.bg, on and 0.28 or 0.12, on and 0.22 or 0.12, on and 0.08 or 0.14, 1)
    b:SetShown(viewOn(b.key))
  end
  local fac = P.Faction(root(), P.PlayerSide())
  if S.facLabel then
    local word = fac == "H" and "Horde" or (fac == "B" and "Both" or "Alliance")
    S.facLabel:SetText(word)
  end
  ensureClass()
  if S.clsLabel then S.clsLabel:SetText(P.ClassLabel(S.cls)) end
  local specs = P.Specs(S.cls)
  local label = specs[S.spec] and specs[S.spec].label or ""
  if S.specLabel then S.specLabel:SetText(label) end
  local build, _, list = currentBuild()
  if S.varLabel then
    if list and #list > 1 and build then
      S.varLabel:SetText(string.format("%s (%d/%d)", build.label or "PvP", S.variant, #list))
      S.varPrev:Show(); S.varNext:Show(); S.varLabel:Show()
    else
      if S.varPrev then S.varPrev:Hide(); S.varNext:Hide(); S.varLabel:Hide() end
    end
  end
  if S.listBtn then
    S.listBtn:SetText(t.list == "prebis" and "Just dinged 60" or "End-game")
    S.listBtn:SetShown(S.view == "bis")
  end
  if S.slotBtn then
    S.slotBtn:SetText("Slot: " .. (t.gearSlot or "all"))
    S.slotBtn:SetShown(S.view == "gear")
  end
  if S.srcBtn then
    S.srcBtn:SetText("Source: " .. (t.gearSource or "all"))
    S.srcBtn:SetShown(S.view == "gear")
  end
  if S.useBtn then
    S.useBtn:SetText(t.gearUsable and "My class: on" or "My class: off")
    S.useBtn:SetShown(S.view == "gear")
  end
  if S.search then
    S.search:SetShown(S.view == "gear")
    ns.PvP_SyncSearch()
  end
  if S.gridToggle then
    S.gridToggle:SetText(t.talView == "list" and "Compact List" or "Tree Grid")
    S.gridToggle:SetShown(S.view == "talents")
  end
  if S.unpickedBtn then
    S.unpickedBtn:SetText(t.talUnpicked and "Unpicked: on" or "Unpicked: off")
    S.unpickedBtn:SetShown(S.view == "talents" and t.talView ~= "list")
  end
  if S.compareBtn then
    local own = S.cls == P.PlayerClass()
    S.compareBtn:SetText(t.talCompare and "Compare: on" or "Compare: off")
    S.compareBtn:SetShown(S.view == "talents")
    S.compareBtn:SetAlpha(own and 1 or 0.45)
  end
end

local function linesKey()
  local t = toggles()
  return table.concat({
    S.view or "", S.cls or "", tostring(S.spec), tostring(S.variant),
    P.Faction(root(), P.PlayerSide()) or "", P.PlayerClass() or "",
    t.list or "", t.gearSlot or "", t.gearSource or "", t.gearSearch or "",
    t.tierRare and "1" or "0", t.tierEpic and "1" or "0", t.tierR14 and "1" or "0",
    t.bgWsg and "1" or "0", t.bgAb and "1" or "0", t.bgAv and "1" or "0", t.bgDi and "1" or "0",
    t.catWorld and "1" or "0", t.catRankRewards and "1" or "0", t.catConsumables and "1" or "0",
    t.gearUsable and "1" or "0", t.bisSource and "1" or "0", t.bisCost and "1" or "0",
    t.bisAlt and "1" or "0", t.bisCompact and "1" or "0", t.talCompact and "1" or "0",
    t.talKeys and "1" or "0", t.talNodes and "1" or "0", t.talNotes and "1" or "0",
    t.talChanges and "1" or "0", t.talUnpicked and "1" or "0", t.talView or "",
    t.rankTitles and "1" or "0", t.rankSeals and "1" or "0", t.rankR14 and "1" or "0",
    t.rankVendors and "1" or "0", t.rankBoth and "1" or "0",
  }, "\1")
end

local function takeLines()
  local key = linesKey()
  if S.cacheKey == key and S.cachedLines then return S.cachedLines end
  local lines
  if S.view == "bis" then lines = bisLines()
  elseif S.view == "ranks" then lines = rankLines()
  elseif S.view == "talents" then lines = talentLines()
  else lines = gearLines() end
  S.cachedLines = lines
  S.cacheKey = key
  return lines
end

local function frameWidth(frame, fallback)
  if frame and frame.GetWidth then
    local ok, w = pcall(frame.GetWidth, frame)
    w = ok and tonumber(plain(w)) or nil
    if w and w > 40 then return w end
  end
  return fallback or 400
end

local function gridMetrics()
  local contentH = (S.gridPlan and S.gridPlan.height) or P.GRID_H
  local viewH = 200
  if S.gridScroll and S.gridScroll.GetHeight then
    local ok, h = pcall(S.gridScroll.GetHeight, S.gridScroll)
    h = ok and tonumber(plain(h)) or nil
    if h and h > 0 then viewH = h end
  end
  return contentH, viewH
end

local function placeCellChrome(cell, plan)
  if not cell or not plan then return end
  local compact = plan.cellH < 40
  if cell.icon and cell.icon.SetSize then
    if compact then
      cell.icon:SetSize(1, 1)
      if cell.icon.Hide then cell.icon:Hide() end
    else
      if cell.icon.Show then cell.icon:Show() end
      cell.icon:SetSize(18, 18)
    end
  end
  if cell.badge and cell.badge.ClearAllPoints then
    cell.badge:ClearAllPoints()
    oneLine(cell.badge)
    if cell.badge.SetJustifyH then cell.badge:SetJustifyH("RIGHT") end
    if compact then
      cell.badge:SetPoint("RIGHT", cell, "RIGHT", -2, 0)
      if cell.badge.SetWidth then cell.badge:SetWidth(40) end
    else
      cell.badge:SetPoint("TOPRIGHT", cell, "TOPRIGHT", -2, -2)
      if cell.badge.SetWidth then cell.badge:SetWidth(54) end
    end
  end
  if cell.label and cell.label.ClearAllPoints then
    cell.label:ClearAllPoints()
    oneLine(cell.label)
    if compact and cell.badge then
      cell.label:SetPoint("LEFT", cell, "LEFT", 2, 0)
      cell.label:SetPoint("RIGHT", cell.badge, "LEFT", -2, 0)
    else
      cell.label:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", 2, 14)
      cell.label:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -2, 14)
    end
  end
  if cell.arrow and cell.arrow.ClearAllPoints then
    cell.arrow:ClearAllPoints()
    oneLine(cell.arrow)
    cell.arrow:SetPoint("BOTTOMLEFT", cell, "BOTTOMLEFT", 2, 1)
    cell.arrow:SetPoint("BOTTOMRIGHT", cell, "BOTTOMRIGHT", -2, 1)
    if compact and cell.arrow.Hide then cell.arrow:Hide() end
  end
end

local function syncGridBar()
  if not S.gridBar or not S.gridBar.SetMinMaxValues then return end
  local contentH, viewH = gridMetrics()
  local off, maxOff = P.ClampScroll(S.gridOffset or 0, contentH, viewH)
  S.gridOffset = off
  S.barLock = true
  pcall(S.gridBar.SetMinMaxValues, S.gridBar, 0, maxOff)
  if S.gridBar.SetValue then pcall(S.gridBar.SetValue, S.gridBar, off) end
  S.barLock = false
  if S.gridScroll and S.gridScroll.SetVerticalScroll then
    pcall(S.gridScroll.SetVerticalScroll, S.gridScroll, off)
  end
end

local function applyGridLayout()
  if not S.grid or not S.cells then return end
  local viewW = frameWidth(S.gridScroll or panel, 400)
  local plan = P.GridLayout(viewW)
  S.gridPlan = plan
  if S.grid.SetSize then pcall(S.grid.SetSize, S.grid, plan.width, plan.height) end
  for ti = 1, 3 do
    local title = S.gridTitles and S.gridTitles[ti]
    local x = (ti - 1) * (plan.treeW + plan.gap)
    if title and title.ClearAllPoints then
      title:ClearAllPoints()
      title:SetPoint("TOPLEFT", S.grid, "TOPLEFT", x, 0)
      if title.SetWidth then title:SetWidth(plan.treeW) end
      oneLine(title)
    end
    local cells = S.cells[ti]
    if cells then
      for n = 1, #cells do
        local cell = cells[n]
        local row = math.floor((n - 1) / 4)
        local col = (n - 1) % 4
        if cell.ClearAllPoints then cell:ClearAllPoints() end
        if cell.SetSize then cell:SetSize(math.max(12, plan.cellW - 2), math.max(16, plan.cellH - 2)) end
        if cell.SetPoint then
          cell:SetPoint("TOPLEFT", S.grid, "TOPLEFT", x + col * plan.cellW, -(plan.titleH + row * plan.rowStep))
        end
        placeCellChrome(cell, plan)
      end
    end
  end
  syncGridBar()
end

local function layoutToolbar()
  if not panel then return end
  local width = frameWidth(panel, 480)
  if S.view == "gear" and S.slotBtn then
    S.slotBtn:ClearAllPoints()
    S.slotBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -50)
    if S.search then
      local used = 8 + 90 + 4 + 90 + 4 + 100 + 6
      if used + 140 > width - 8 then
        S.search:ClearAllPoints()
        S.search:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -72)
        S.search:SetWidth(math.max(80, width - 16))
        S.listTop = 96
      else
        S.search:ClearAllPoints()
        S.search:SetPoint("LEFT", S.useBtn, "RIGHT", 6, 0)
        S.search:SetWidth(140)
        S.listTop = 74
      end
    end
  elseif S.view == "bis" and S.listBtn then
    S.listBtn:ClearAllPoints()
    S.listBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -50)
    S.listTop = 74
  else
    S.listTop = 74
  end
  if S.scroll then
    S.scroll:ClearAllPoints()
    S.scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -(S.listTop or 74))
    S.scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 36)
  end
  if S.listBar then
    S.listBar:ClearAllPoints()
    -- 16 px keeps the template's arrow buttons inside the list, same as Tier.
    S.listBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -(S.listTop or 74) - 16)
    S.listBar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 36 + 16)
  end
  if S.gridBar then
    S.gridBar:ClearAllPoints()
    S.gridBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -92 - 16)
    S.gridBar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 36 + 16)
  end
end

local function paint()
  if not S.built or not S.shown then return end
  paintChrome()
  layoutToolbar()
  if S.detailWasCompare and not (S.view == "talents" and toggles().talCompare) and S.detailBar then
    S.detailBar:SetText("")
    S.detailWasCompare = false
  end
  local t = toggles()
  local lines = takeLines()
  if S.view == "talents" and t.talView ~= "list" then
    if S.scroll then S.scroll:Hide() end
    if S.listBar then S.listBar:Hide() end
    if S.gridScroll then S.gridScroll:Show() end
    if S.gridHead then S.gridHead:Show() end
    if S.gridBar then S.gridBar:Show() end
    if S.grid then S.grid:Show() end
    applyGridLayout()
    paintGrid()
  else
    if S.gridScroll then S.gridScroll:Hide() end
    if S.gridHead then S.gridHead:Hide() end
    if S.gridBar then S.gridBar:Hide() end
    if S.grid then S.grid:Hide() end
    if S.scroll then S.scroll:Show() end
    paintList(lines)
  end
  if S.readLine then
    S.readLine:SetText("Data read 2026-12-12. Build 1.60.1.71346. " .. (P.DB() and P.DB().disclaimer or ""))
  end
end

local function setView(key)
  if not viewOn(key) then key = firstView() end
  if not key then
    ns.PvP_SetShown(false)
    say(P.HiddenReason(root()) or "The PvP tab is hidden.")
    return
  end
  S.view = key
  S.offset = 0
  paint()
end

local function stepClass(dir)
  ensureClass()
  local order = P.ClassOrder(P.PlayerClass())
  local idx = 1
  for i = 1, #order do if order[i] == S.cls then idx = i end end
  idx = idx + dir
  if idx < 1 then idx = #order end
  if idx > #order then idx = 1 end
  S.cls = order[idx]
  S.spec = 1
  S.variant = 1
  paint()
end

local function stepSpec(dir)
  ensureClass()
  local _, idx, n = P.SpecKey(S.cls, S.spec + dir)
  if S.spec + dir < 1 then idx = n end
  if S.spec + dir > n then idx = 1 end
  S.spec = idx
  S.variant = 1
  paint()
end

local function cycleFaction()
  local cur = P.Faction(root(), P.PlayerSide())
  local nxt = cur == "A" and "H" or (cur == "H" and "B" or "A")
  P.Set(root(), "faction", nxt)
  paint()
end

-- ---------------------------------------------------------------- customize
local POP_ROWS = {
  { "tab", "PvP tab" },
  { "viewGear", "Gear view" },
  { "viewBis", "BiS view" },
  { "viewTalents", "Talents view" },
  { "viewRanks", "Ranks view" },
  { "tierRare", "Rare Premier" },
  { "tierEpic", "Epic Emboldened" },
  { "tierR14", "Rank 14 weapons" },
  { "bgWsg", "Warsong Gulch" },
  { "bgAb", "Arathi Basin" },
  { "bgAv", "Alterac Valley" },
  { "bgDi", "Darkspear Islands" },
  { "catWorld", "World PvP" },
  { "catRankRewards", "Rank rewards" },
  { "catConsumables", "Consumables and engineering" },
  { "gearUsable", "Usable by my class" },
  { "bisSource", "BiS source" },
  { "bisCost", "BiS costs" },
  { "bisAlt", "BiS alternatives" },
  { "bisQuality", "BiS quality colors" },
  { "bisCompact", "BiS compact rows" },
  { "talUnpicked", "Show unpicked (0/X)" },
  { "talCompare", "Compare my talents" },
  { "talKeys", "Key talents" },
  { "talNodes", "Full node list" },
  { "talChanges", "Forever changes" },
  { "talNotes", "Talent notes" },
  { "talCompact", "Compact talent rows" },
  { "rankTitles", "Rank titles" },
  { "rankSeals", "Emboldened Seals" },
  { "rankR14", "Rank 14 weapon costs" },
  { "rankVendors", "Vendors" },
  { "rankBoth", "Both faction titles" },
}

local function paintPop()
  if not S.popRows then return end
  local t = toggles()
  for i = 1, #S.popRows do
    local b = S.popRows[i]
    local on = t[b.key] == true
    b.check:SetText(on and "On" or "Off")
    b.check:SetTextColor(on and 0.4 or 0.7, on and 1 or 0.7, on and 0.5 or 0.7)
  end
end

local function toggleKey(key)
  local t = toggles()
  P.Set(root(), key, (t[key] ~= true))
  if not P.TabVisible(root()) then
    ns.PvP_SetShown(false)
    say(P.HiddenReason(root()))
    if api and api.layout then api.layout() end
    return
  end
  if not viewOn(S.view) then S.view = firstView() or S.view end
  paintPop()
  paint()
  if api and api.layout then api.layout() end
end

-- ---------------------------------------------------------------- build
-- UIPanelScrollBarTemplate (Forever 1.60.1 SecureScrollTemplates.lua) ships
-- OnValueChanged as self:GetParent():SetVerticalScroll(value). The PvP bars
-- are parented to panel, a Frame with no SetVerticalScroll, so the custom
-- handler must be attached before SetMinMaxValues or SetValue. barLock keeps
-- that handler from painting while the bar is first configured.
-- ScrollUpButton / ScrollDownButton call the slider's SetValue (not
-- GetParent():GetParent()). After the custom handler is in place those clicks
-- stay on the bar. The wrappers below keep a click from reaching panel.
local function guardScrollButtons(bar)
  if not bar then return end
  local function bind(btn, dir)
    if type(btn) ~= "table" or type(btn.SetScript) ~= "function" then return end
    btn:SetScript("OnClick", function(self)
      local parent = (self and self.GetParent and self:GetParent()) or bar
      if not parent or type(parent.SetValue) ~= "function" then return end
      local step = tonumber(parent.scrollStep) or 1
      local cur = 0
      if type(parent.GetValue) == "function" then
        local ok, v = pcall(parent.GetValue, parent)
        if ok then cur = tonumber(plain(v)) or 0 end
      end
      pcall(parent.SetValue, parent, cur + dir * step)
    end)
  end
  bind(bar.ScrollUpButton, -1)
  bind(bar.ScrollDownButton, 1)
end

local function setupTemplateBar(bar, scrollStep, onChanged)
  S.barLock = true
  bar:SetScript("OnValueChanged", onChanged)
  if bar.SetMinMaxValues then bar:SetMinMaxValues(0, 0) end
  if bar.SetValue then bar:SetValue(0) end
  if bar.SetValueStep then bar:SetValueStep(1) end
  bar.scrollStep = scrollStep
  guardScrollButtons(bar)
  S.barLock = false
end

local function button(parent, text, w, fn)
  local b = CreateFrame("Button", nil, parent)
  b:SetSize(w, 18)
  local bg = b:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  fill(bg, 0.14, 0.13, 0.1, 1)
  b.bg = bg
  local fs = b:CreateFontString(nil, "OVERLAY")
  font(fs, "GameFontNormalSmall")
  fs:SetPoint("CENTER")
  fs:SetText(text)
  b.label = fs
  b:SetScript("OnClick", fn)
  b.SetText = function(_, t) fs:SetText(t) end
  return b
end

local function buildPanel(win)
  panel = CreateFrame("Frame", "ForeverPriceNotesPvPPanel", win)
  panel:Hide()
  local bg = panel:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  fill(bg, 0.05, 0.05, 0.07, 0.92)
  S.viewBtns = {}
  local x = 8
  for i = 1, #VIEWS do
    local v = VIEWS[i]
    local b = button(panel, v.label, 64, function() setView(v.key) end)
    b.key = v.key
    b:SetPoint("TOPLEFT", panel, "TOPLEFT", x, -6)
    x = x + 68
    S.viewBtns[i] = b
  end
  S.customBtn = button(panel, "Customize", 78, function()
    S.pop = not S.pop
    if S.popFrame then S.popFrame:SetShown(S.pop) end
    if S.pop and ns.RaiseMenu then ns.RaiseMenu(S.popFrame) end
    paintPop()
  end)
  S.customBtn:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -6)

  S.facBtn = button(panel, "Alliance", 72, cycleFaction)
  S.facBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -28)
  S.facLabel = S.facBtn.label
  S.clsPrev = button(panel, "<", 18, function() stepClass(-1) end)
  S.clsPrev:SetPoint("LEFT", S.facBtn, "RIGHT", 8, 0)
  S.clsLabel = panel:CreateFontString(nil, "OVERLAY")
  font(S.clsLabel, "GameFontNormalSmall")
  S.clsLabel:SetPoint("LEFT", S.clsPrev, "RIGHT", 4, 0)
  S.clsLabel:SetWidth(70)
  S.clsNext = button(panel, ">", 18, function() stepClass(1) end)
  S.clsNext:SetPoint("LEFT", S.clsLabel, "RIGHT", 2, 0)
  S.specPrev = button(panel, "<", 18, function() stepSpec(-1) end)
  S.specPrev:SetPoint("LEFT", S.clsNext, "RIGHT", 8, 0)
  S.specLabel = panel:CreateFontString(nil, "OVERLAY")
  font(S.specLabel, "GameFontHighlightSmall")
  S.specLabel:SetPoint("LEFT", S.specPrev, "RIGHT", 4, 0)
  S.specLabel:SetWidth(110)
  S.specNext = button(panel, ">", 18, function() stepSpec(1) end)
  S.specNext:SetPoint("LEFT", S.specLabel, "RIGHT", 2, 0)

  S.listBtn = button(panel, "End-game", 110, function()
    local t = toggles()
    P.Set(root(), "list", t.list == "prebis" and "endgame" or "prebis")
    paint()
  end)
  S.listBtn:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -50)
  S.slotBtn = button(panel, "Slot: all", 90, function()
    local t = toggles()
    local slots = P.SLOTS
    local idx = 1
    for i = 1, #slots do if slots[i] == t.gearSlot then idx = i end end
    idx = idx % #slots + 1
    P.Set(root(), "gearSlot", slots[idx])
    paint()
  end)
  S.slotBtn:SetPoint("LEFT", S.listBtn, "RIGHT", 4, 0)
  S.srcBtn = button(panel, "Source: all", 90, function()
    local t = toggles()
    local srcs = P.SOURCES
    local idx = 1
    for i = 1, #srcs do if srcs[i] == t.gearSource then idx = i end end
    idx = idx % #srcs + 1
    P.Set(root(), "gearSource", srcs[idx])
    paint()
  end)
  S.srcBtn:SetPoint("LEFT", S.slotBtn, "RIGHT", 4, 0)
  S.useBtn = button(panel, "My class: off", 100, function() toggleKey("gearUsable") end)
  S.useBtn:SetPoint("LEFT", S.srcBtn, "RIGHT", 4, 0)

  S.search = CreateFrame("EditBox", nil, panel)
  S.search:SetSize(140, 18)
  S.search:SetPoint("LEFT", S.useBtn, "RIGHT", 6, 0)
  S.search:SetAutoFocus(false)
  S.search:SetFontObject(GameFontHighlightSmall)
  local sbg = S.search:CreateTexture(nil, "BACKGROUND")
  sbg:SetAllPoints()
  fill(sbg, 0.02, 0.02, 0.03, 1)
  S.search:SetScript("OnTextChanged", function(self)
    if S.searchSync then return end
    local text = plain(self:GetText()) or ""
    if toggles().gearSearch ~= text then
      P.Set(root(), "gearSearch", text)
      if S.view == "gear" then paint() end
    end
  end)
  ns.PvP_SyncSearch()
  S.search:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)

  S.gridToggle = button(panel, "Tree Grid", 90, function()
    local t = toggles()
    P.Set(root(), "talView", t.talView == "list" and "grid" or "list")
    paint()
  end)
  S.gridToggle:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -50)
  S.unpickedBtn = button(panel, "Unpicked: on", 100, function() toggleKey("talUnpicked") end)
  S.unpickedBtn:SetPoint("LEFT", S.gridToggle, "RIGHT", 4, 0)
  S.compareBtn = button(panel, "Compare: off", 100, function()
    if S.cls ~= P.PlayerClass() then
      say("Compare My Talents is only for your own class.")
      return
    end
    toggleKey("talCompare")
  end)
  S.compareBtn:SetPoint("LEFT", S.unpickedBtn, "RIGHT", 4, 0)
  S.varPrev = button(panel, "<", 18, function()
    S.variant = S.variant - 1
    paint()
  end)
  S.varPrev:SetPoint("LEFT", S.compareBtn, "RIGHT", 6, 0)
  S.varLabel = panel:CreateFontString(nil, "OVERLAY")
  font(S.varLabel, "GameFontHighlightSmall")
  S.varLabel:SetPoint("LEFT", S.varPrev, "RIGHT", 2, 0)
  S.varLabel:SetWidth(140)
  S.varLabel:SetJustifyH("LEFT")
  S.varNext = button(panel, ">", 18, function()
    S.variant = S.variant + 1
    paint()
  end)
  S.varNext:SetPoint("LEFT", S.varLabel, "RIGHT", 2, 0)

  local scroll = CreateFrame("ScrollFrame", nil, panel)
  scroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -74)
  scroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 36)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(400, 8 * ROW_H)
  scroll:SetScrollChild(child)
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(_, delta)
    ns.PvP_WheelList(delta)
  end)
  S.scroll, S.child = scroll, child
  local listOk, listBar = pcall(CreateFrame, "Slider", "ForeverPriceNotesPvPListBar", panel, "UIPanelScrollBarTemplate")
  if not listOk or not listBar then
    listBar = CreateFrame("Slider", "ForeverPriceNotesPvPListBar", panel)
  end
  listBar:SetOrientation("VERTICAL")
  if listBar.SetThumbTexture then
    pcall(listBar.SetThumbTexture, listBar, "Interface\\Buttons\\UI-ScrollBar-Knob")
  end
  listBar:SetWidth(12)
  listBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -74 - 16)
  listBar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 36 + 16)
  setupTemplateBar(listBar, 1, function(_, value)
    if S.barLock then return end
    S.offset = P.ClampOffset(value, S.lineCount or 0, visibleCount())
    paint()
  end)
  S.listBar = listBar
  for i = 1, 8 do
    S.rows[i] = makeRow(child, i)
  end

  local gridScroll = CreateFrame("ScrollFrame", nil, panel)
  gridScroll:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -92)
  gridScroll:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -24, 36)
  local grid = CreateFrame("Frame", nil, gridScroll)
  grid:SetSize(760, P.GRID_H)
  gridScroll:SetScrollChild(grid)
  gridScroll:EnableMouseWheel(true)
  gridScroll:SetScript("OnMouseWheel", function(_, delta)
    ns.PvP_WheelGrid(delta)
  end)
  S.gridScroll, S.grid = gridScroll, grid
  S.gridHead = panel:CreateFontString(nil, "OVERLAY")
  font(S.gridHead, "GameFontHighlightSmall")
  S.gridHead:SetPoint("TOPLEFT", panel, "TOPLEFT", 8, -74)
  S.gridHead:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -74)
  S.gridHead:SetJustifyH("LEFT")
  S.gridHead:SetHeight(16)
  local gridOk, gridBar = pcall(CreateFrame, "Slider", "ForeverPriceNotesPvPGridBar", panel, "UIPanelScrollBarTemplate")
  if not gridOk or not gridBar then
    gridBar = CreateFrame("Slider", "ForeverPriceNotesPvPGridBar", panel)
  end
  gridBar:SetOrientation("VERTICAL")
  if gridBar.SetThumbTexture then
    pcall(gridBar.SetThumbTexture, gridBar, "Interface\\Buttons\\UI-ScrollBar-Knob")
  end
  gridBar:SetWidth(12)
  gridBar:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -92 - 16)
  gridBar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 36 + 16)
  setupTemplateBar(gridBar, 48, function(_, value)
    if S.barLock then return end
    local contentH, viewH = gridMetrics()
    S.gridOffset = P.ClampScroll(value, contentH, viewH)
    if S.gridScroll and S.gridScroll.SetVerticalScroll then
      pcall(S.gridScroll.SetVerticalScroll, S.gridScroll, S.gridOffset)
    end
  end)
  S.gridBar = gridBar
  S.gridTitles = {}
  S.cells = { {}, {}, {} }
  for ti = 1, 3 do
    local title = grid:CreateFontString(nil, "OVERLAY")
    font(title, "GameFontNormalSmall")
    title:SetPoint("TOPLEFT", grid, "TOPLEFT", (ti - 1) * 250, 0)
    S.gridTitles[ti] = title
    for n = 1, 28 do
      local row = math.floor((n - 1) / 4)
      local col = (n - 1) % 4
      local cell = CreateFrame("Button", nil, grid)
      cell:SetSize(58, 46)
      cell:SetPoint("TOPLEFT", grid, "TOPLEFT", (ti - 1) * 250 + col * 60, -16 - row * 48)
      local border = cell:CreateTexture(nil, "BACKGROUND")
      border:SetAllPoints()
      cell.border = border
      local icon = cell:CreateTexture(nil, "ARTWORK")
      icon:SetPoint("TOPLEFT", 3, -3)
      icon:SetSize(18, 18)
      cell.icon = icon
      local badge = cell:CreateFontString(nil, "OVERLAY")
      font(badge, "GameFontNormalSmall")
      badge:SetPoint("TOPRIGHT", -2, -2)
      cell.badge = badge
      local label = cell:CreateFontString(nil, "OVERLAY")
      font(label, "GameFontHighlightSmall")
      label:SetPoint("BOTTOMLEFT", 2, 8)
      label:SetPoint("BOTTOMRIGHT", -2, 8)
  label:SetJustifyH("LEFT")
  oneLine(label)
  cell.label = label
      local arrow = cell:CreateFontString(nil, "OVERLAY")
      font(arrow, "GameFontDisableSmall")
      arrow:SetPoint("BOTTOMLEFT", 2, 1)
      arrow:SetPoint("BOTTOMRIGHT", -2, 1)
  arrow:SetJustifyH("LEFT")
  oneLine(arrow)
  cell.arrow = arrow
      cell:SetScript("OnEnter", function(self)
        setDetail(self.node, self.treeName)
        if self.node then
          local tip = self.node.name .. " " .. self.node.pts .. "/" .. self.node.max
          if self.needName and self.needName ~= "" then tip = tip .. "\nNeeds: " .. self.needName end
          if self.node.have then tip = tip .. "\nYou: " .. self.node.have end
          showTip(self, nil, tip)
        end
      end)
      cell:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
      cell:SetScript("OnClick", function(self) setDetail(self.node, self.treeName) end)
      S.cells[ti][n] = cell
    end
  end
  S.detailBar = panel:CreateFontString(nil, "OVERLAY")
  font(S.detailBar, "GameFontHighlightSmall")
  S.detailBar:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 8, 16)
  S.detailBar:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 16)
  S.detailBar:SetJustifyH("LEFT")
  S.readLine = panel:CreateFontString(nil, "OVERLAY")
  font(S.readLine, "GameFontDisableSmall")
  S.readLine:SetPoint("BOTTOMLEFT", panel, "BOTTOMLEFT", 8, 2)
  S.readLine:SetPoint("BOTTOMRIGHT", panel, "BOTTOMRIGHT", -8, 2)
  S.readLine:SetJustifyH("LEFT")

  S.popFrame = CreateFrame("Frame", "ForeverPriceNotesPvPToggles", panel)
  S.popFrame:SetSize(300, 220)
  S.popFrame:SetPoint("TOPRIGHT", panel, "TOPRIGHT", -8, -28)
  S.popFrame:SetFrameStrata("FULLSCREEN_DIALOG")
  local pbg = S.popFrame:CreateTexture(nil, "BACKGROUND")
  pbg:SetAllPoints()
  fill(pbg, 0.07, 0.07, 0.09, 0.98)
  local ptitle = S.popFrame:CreateFontString(nil, "OVERLAY")
  font(ptitle, "GameFontNormal")
  ptitle:SetPoint("TOPLEFT", 8, -6)
  ptitle:SetText("Customize / Toggles")
  local popScroll = CreateFrame("ScrollFrame", nil, S.popFrame)
  popScroll:SetPoint("TOPLEFT", 4, -24)
  popScroll:SetPoint("BOTTOMRIGHT", -4, 4)
  local popChild = CreateFrame("Frame", nil, popScroll)
  popChild:SetSize(280, #POP_ROWS * 16)
  popScroll:SetScrollChild(popChild)
  popScroll:EnableMouseWheel(true)
  popScroll:SetScript("OnMouseWheel", function(self, delta)
    local viewH = 280
    if self.GetHeight then
      local ok, h = pcall(self.GetHeight, self)
      if ok and tonumber(h) and tonumber(h) > 0 then viewH = tonumber(h) end
    end
    local cur = S.popOffset or 0
    if self.GetVerticalScroll then
      local ok, v = pcall(self.GetVerticalScroll, self)
      if ok and tonumber(v) then cur = tonumber(v) end
    end
    local nextOff = P.ClampScroll(cur - (tonumber(delta) or 0) * 16, #POP_ROWS * 16, viewH)
    S.popOffset = nextOff
    if self.SetVerticalScroll then pcall(self.SetVerticalScroll, self, nextOff) end
  end)
  S.popScroll = popScroll
  S.popRows = {}
  for i = 1, #POP_ROWS do
    local key, label = POP_ROWS[i][1], POP_ROWS[i][2]
    local b = CreateFrame("Button", nil, popChild)
    b:SetSize(264, 16)
    b:SetPoint("TOPLEFT", 4, -((i - 1) * 16))
    local fs = b:CreateFontString(nil, "OVERLAY")
    font(fs, "GameFontHighlightSmall")
    fs:SetPoint("LEFT", 36, 0)
    fs:SetText(label)
    local ck = b:CreateFontString(nil, "OVERLAY")
    font(ck, "GameFontNormalSmall")
    ck:SetPoint("LEFT", 0, 0)
    ck:SetWidth(32)
    b.check = ck
    b.key = key
    b:SetScript("OnClick", function() toggleKey(key) end)
    S.popRows[i] = b
  end
  S.popFrame:Hide()
  S.built = true
end

local function itemNow()
  if type(GetTime) ~= "function" then return 0 end
  local ok, t = pcall(GetTime)
  if ok then return tonumber(plain(t)) or 0 end
  return 0
end

local function scheduleItemRepaint(wait)
  if S.itemTrail then return end
  S.itemTrail = true
  local delay = tonumber(wait) or 0.1
  if delay < 0 then delay = 0 end
  local function fire()
    S.itemTrail = false
    S.itemTrailLeft = nil
    if S.itemUsedUpdate and S.ev and S.ev.SetScript then
      S.ev:SetScript("OnUpdate", nil)
    end
    S.itemUsedUpdate = false
    if not S.shown then return end
    S.itemPaintAt = itemNow()
    paint()
  end
  if type(C_Timer) == "table" and type(C_Timer.After) == "function" then
    local ok = pcall(C_Timer.After, delay, fire)
    if ok then return end
  end
  S.itemTrailLeft = delay
  S.itemUsedUpdate = true
  if S.ev and S.ev.SetScript then
    S.ev:SetScript("OnUpdate", function(_, elapsed)
      S.itemTrailLeft = (S.itemTrailLeft or 0) - (tonumber(elapsed) or 0)
      if (S.itemTrailLeft or 0) > 0 then return end
      fire()
    end)
  else
    fire()
  end
end

local function onRegen(_, event)
  if event == "GET_ITEM_INFO_RECEIVED" then
    if not S.shown then return end
    local now = itemNow()
    local allow, at, wait = P.ShouldRepaintItems(now, S.itemPaintAt, 0.1)
    if not allow then
      scheduleItemRepaint(wait)
      return
    end
    S.itemPaintAt = at
    paint()
    return
  end
  if event == "PLAYER_REGEN_ENABLED" and S.retryFn then
    local fn = S.retryFn
    S.retryFn = nil
    if S.ev and S.ev.UnregisterEvent then S.ev:UnregisterEvent("PLAYER_REGEN_ENABLED") end
    fn()
  end
end

-- The combat retry frame exists before the panel is built, including the
-- first time the tab is opened while in combat.
local function ensureEventFrame()
  if S.ev then return S.ev end
  if type(CreateFrame) == "function" then
    S.ev = CreateFrame("Frame")
    S.ev:SetScript("OnEvent", onRegen)
  else
    S.ev = {
      RegisterEvent = function(self, event)
        self.registered = event
        return true
      end,
      UnregisterEvent = function(self)
        self.registered = nil
      end,
      SetScript = function(self, _, fn)
        self.handler = fn
      end,
    }
    S.ev:SetScript("OnEvent", onRegen)
  end
  return S.ev
end

function ns.PvP_WheelList(delta)
  local vis = visibleCount()
  S.offset = P.ClampOffset((S.offset or 0) - (tonumber(delta) or 0), S.lineCount or 0, vis)
  if S.scroll and S.scroll.SetVerticalScroll then
    pcall(S.scroll.SetVerticalScroll, S.scroll, 0)
  end
  paint()
  return S.offset
end

function ns.PvP_WheelGrid(delta)
  local contentH, viewH = gridMetrics()
  local cur = S.gridOffset or 0
  if S.gridScroll and S.gridScroll.GetVerticalScroll then
    local ok, v = pcall(S.gridScroll.GetVerticalScroll, S.gridScroll)
    if ok and tonumber(v) then cur = tonumber(v) end
  end
  local nextOff = P.ClampScroll(cur - (tonumber(delta) or 0) * 48, contentH, viewH)
  S.gridOffset = nextOff
  if S.gridScroll and S.gridScroll.SetVerticalScroll then
    pcall(S.gridScroll.SetVerticalScroll, S.gridScroll, nextOff)
  end
  if S.gridBar and S.gridBar.SetValue then
    S.barLock = true
    local _, maxOff = P.ClampScroll(0, contentH, viewH)
    pcall(S.gridBar.SetMinMaxValues, S.gridBar, 0, maxOff)
    pcall(S.gridBar.SetValue, S.gridBar, nextOff)
    S.barLock = false
  end
  return nextOff
end

local function tryLoad()
  ensureEventFrame()
  if P.Load() then return true end
  say(P.LoadError() or "PvP data could not load.")
  P.ArmCombatRetry(function(event, fn)
    ensureEventFrame()
    if not S.ev or not S.ev.RegisterEvent then return false end
    S.retryFn = fn
    S.ev:RegisterEvent(event)
    return true
  end, function()
    if not P.Load() then
      say(P.LoadError() or "PvP data could not load.")
      return
    end
    -- Reopen only if PvP is still the tab the player asked for and the window is open.
    if not S.pendingOpen then return end
    if not (api and api.win and api.win.IsShown) then return end
    local okShown, shown = pcall(api.win.IsShown, api.win)
    if not okShown or shown ~= true then return end
    ns.PvP_SetShown(true)
  end)
  return false
end

function ns.PvP_Build(win, pnApi)
  api = pnApi or {}
  api.win = win
  return nil
end

function ns.PvP_IsShown() return S.shown == true end

function ns.PvP_SetShown(want)
  want = want == true
  if want and not P.TabVisible(root()) then
    say(P.HiddenReason(root()) or "The PvP tab is hidden.")
    want = false
  end
  S.pendingOpen = want == true
  if want == S.shown and (not want or panel) then
    if want and api and api.layout then api.layout() end
    return
  end
  if want and not tryLoad() then return end
  if want then
    if not (api and api.win) then
      if ns.Notes_ShowWindow then ns.Notes_ShowWindow("pvp") end
    end
    if not (api and api.win) then
      return
    end
    if ns.Views_HideOthers then ns.Views_HideOthers("PvP") end
    if not S.built then buildPanel(api.win) end
    if not panel then return end
    ensureClass()
    if not viewOn(S.view) then S.view = firstView() or "gear" end
    panel:Show()
    S.shown = true
    if S.ev and S.ev.RegisterEvent then S.ev:RegisterEvent("GET_ITEM_INFO_RECEIVED") end
  else
    if S.ev and S.ev.UnregisterEvent then S.ev:UnregisterEvent("GET_ITEM_INFO_RECEIVED") end
    S.shown = false
    if panel then panel:Hide() end
    if S.popFrame then S.popFrame:Hide() end
    S.pop = false
  end
  if api and api.onShownChanged then api.onShownChanged(S.shown) end
  if api and api.layout then api.layout() end
  if want then paint() end
end

function ns.PvP_Layout(top)
  if not panel or not api or not api.win then return end
  if not S.shown then panel:Hide() return end
  if type(top) == "number" then S.lastTop = top end
  top = S.lastTop or top or 78
  local right = 10
  if ns.Map_IsVisible and ns.Map_IsVisible() and ns.Map_ReservedWidth then
    right = (ns.Map_ReservedWidth() or 0) + 16
  end
  panel:ClearAllPoints()
  panel:SetPoint("TOPLEFT", api.win, "TOPLEFT", 10, -(top + 4))
  panel:SetPoint("BOTTOMRIGHT", api.win, "BOTTOMRIGHT", -right, 42)
  panel:Show()
  local popH = 220
  if panel.GetHeight then
    local ok, h = pcall(panel.GetHeight, panel)
    h = ok and tonumber(plain(h)) or nil
    if h and h > 80 then
      popH = math.min(280, math.max(120, h - 36))
    end
  end
  if S.popFrame and S.popFrame.SetHeight then S.popFrame:SetHeight(popH) end
  applyGridLayout()
  paint()
end

function ns.PvP_Open()
  if not P.TabVisible(root()) then
    say(P.HiddenReason(root()) or "The PvP tab is hidden.")
    return
  end
  if not (api and api.win) and ns.Notes_ShowWindow then
    ns.Notes_ShowWindow("pvp")
  end
  if api and api.open then api.open() end
  ns.PvP_SetShown(true)
end

function ns.PvP_Slash(rest)
  rest = type(rest) == "string" and rest:lower() or ""
  local a, b = rest:match("^(%S*)%s*(%S*)")
  a, b = a or "", b or ""
  local map = {
    tab = "tab", gear = "viewGear", bis = "viewBis", talents = "viewTalents", ranks = "viewRanks",
  }
  if a == "" then
    ns.PvP_Open()
    return
  end
  if a == "on" or a == "off" then
    P.Set(root(), "tab", a == "on")
    if not P.TabVisible(root()) then
      say(P.HiddenReason(root()) or "The PvP tab is hidden.")
    else
      say(a == "on" and "PvP tab on." or "PvP tab off.")
    end
    if api and api.layout then api.layout() end
    if a == "off" and S.shown then ns.PvP_SetShown(false) end
    return
  end
  local key = map[a]
  if key and (b == "on" or b == "off") then
    P.Set(root(), key, b == "on")
    say(a .. " " .. b .. ".")
    if S.shown and not viewOn(S.view) then
      local nxt = firstView()
      if nxt then S.view = nxt else ns.PvP_SetShown(false) end
    end
    if not P.TabVisible(root()) then
      say(P.HiddenReason(root()))
      if S.shown then ns.PvP_SetShown(false) end
    elseif S.shown then
      paint()
    end
    if api and api.layout then api.layout() end
    return
  end
  say("Use /pnotes pvp, /pnotes pvp on|off, or /pnotes pvp gear|bis|talents|ranks on|off.")
end

function ns.PvP_CreateTab(win, helpers)
  helpers = helpers or {}
  local fillColor = helpers.fillColor or fill
  local fontObject = helpers.fontObject or font
  local tab = CreateFrame("Button", "ForeverPriceNotesPvPTab", win)
  tab:SetHeight(20)
  local bg = tab:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints()
  tab.fpnBg = bg
  local hl = tab:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints()
  fillColor(hl, 1, 1, 1, 0.12)
  local fs = tab:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontNormalSmall")
  fs:SetPoint("CENTER")
  fs:SetText("PvP")
  tab:SetWidth(36)
  tab.fpnWidth = 36
  tab:SetScript("OnClick", function()
    if helpers.hideTabMenu then helpers.hideTabMenu() end
    local more = helpers.getMore and helpers.getMore()
    if more and more.Hide then more:Hide() end
    if ns.PvP_SetShown then ns.PvP_SetShown(true) end
  end)
  tab:SetScript("OnEnter", function(self)
    if not GameTooltip then return end
    GameTooltip:SetOwner(self, "ANCHOR_LEFT")
    if GameTooltip.SetText then GameTooltip:SetText("PvP - gear, BiS, talents, and ranks") end
    GameTooltip:Show()
  end)
  tab:SetScript("OnLeave", function() if GameTooltip then GameTooltip:Hide() end end)
  local host = helpers.state
  if host then
    host.pvpTab = tab
    host.paintPvpTab = function(on)
      if on then
        fillColor(bg, 0.28, 0.12, 0.12, 1)
        if fs.SetTextColor then fs:SetTextColor(1, 1, 1) end
      else
        fillColor(bg, 0.16, 0.08, 0.08, 1)
        if fs.SetTextColor then fs:SetTextColor(1, 0.65, 0.55) end
      end
    end
    host.paintPvpTab(false)
  end
  return tab
end

ns.PvP_State = S
function ns.PvP_ResetUI()
  S.shown = false
  S.built = false
  S.ev = nil
  S.offset = 0
  S.gridOffset = 0
  S.lineCount = 0
  S.search = nil
  S.scroll = nil
  S.gridScroll = nil
  S.rows = {}
  api = nil
  panel = nil
end

-- Kit hooks.
ns.PvP_StepClass = stepClass
ns.PvP_StepSpec = stepSpec
