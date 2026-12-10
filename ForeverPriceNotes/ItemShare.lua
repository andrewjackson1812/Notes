-- ForeverPriceNotes 0.3.49 (Tim t6900s23901): right-click Whisper / Party / Guild
-- on an item row, sending that item's price line the same way the AH chat-tooltip
-- buttons do (ns.AH_ReplySend). Sends only from a button click (taint-safe).
-- Party is listed only when the player is in a party; Guild only when in a guild.
local _, ns = ...

local MENU_NAME = "ForeverPriceNotesItemShareMenu"
local PROMPT_NAME = "ForeverPriceNotesItemSharePrompt"
local ROW_H = 20
local MENU_W = 180

local M = { menu = nil, prompt = nil, link = nil, target = nil, sent = 0 }

local function safe(v)
  return v
end

local function fill(tex, r, g, b, a)
  if not tex then return end
  if tex.SetColorTexture then
    pcall(tex.SetColorTexture, tex, r, g, b, a or 1)
  elseif tex.SetTexture then
    pcall(tex.SetTexture, tex, r, g, b, a or 1)
  end
end

local function fontObject(fs, name)
  if not fs or not fs.SetFontObject then return end
  local obj = name and _G[name]
  if obj then pcall(fs.SetFontObject, fs, obj) end
end

-- A usable item link from a number, "item:123", or a full |Hitem:…|h link.
-- Never hand-build a link: only a real client hyperlink (or one already
-- passed in with |Hitem:) is sent. No cache means request the item and
-- return nil; the caller prints one local line and does not send.
local LOADING_MSG = "Notes: item data is loading, try again in a moment"

local function itemIdOf(idOrLink)
  if type(idOrLink) == "number" then return idOrLink end
  if type(idOrLink) ~= "string" then return nil end
  local id = tonumber(idOrLink) or tonumber(idOrLink:match("item:(%d+)"))
  return id
end

local function requestItemLoad(id)
  id = tonumber(id)
  if not id or id <= 0 then return end
  if C_Item and C_Item.RequestLoadItemDataByID then
    pcall(C_Item.RequestLoadItemDataByID, id)
  end
end

local function warnItemLoading()
  if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
    DEFAULT_CHAT_FRAME:AddMessage(LOADING_MSG)
  else
    print(LOADING_MSG)
  end
end

function ns.ItemShare_RequestAndWarn(idOrLink)
  -- Print and request only for a real positive item id, and only here
  -- (LinkFrom no longer requests, so the caller does this once).
  local id = itemIdOf(idOrLink)
  if not id or id <= 0 then return end
  requestItemLoad(id)
  warnItemLoading()
end

function ns.ItemShare_LinkFrom(idOrLink)
  if type(idOrLink) == "string" then
    if idOrLink:find("|Hitem:", 1, true) then return idOrLink end
    if idOrLink:find("item:", 1, true) then
      local id = tonumber(idOrLink:match("item:(%d+)"))
      if not id then return nil end
      idOrLink = id
    else
      local n = tonumber(idOrLink)
      if not n then return nil end
      idOrLink = n
    end
  end
  local id = tonumber(idOrLink)
  if not id or id <= 0 then return nil end
  if ns.AH_ItemLink then
    local link = ns.AH_ItemLink(id)
    if type(link) == "string" and link:find("|Hitem:", 1, true) then return link end
  end
  if ns.BIS_ClientItem then
    local _, link = ns.BIS_ClientItem(id)
    if type(link) == "string" and link:find("|Hitem:", 1, true) then return link end
  end
  -- The caller requests the load once via RequestAndWarn.
  return nil
end

-- Current friendly target, if any. Needs UnitExists or UnitIsPlayer so a stub
-- UnitName that always returns the player's name is not treated as a target.
local function currentTargetName()
  if UnitExists then
    local ok, exists = pcall(UnitExists, "target")
    if not (ok and exists) then return nil end
  elseif not UnitIsPlayer then
    return nil
  end
  if UnitIsPlayer then
    local ok, isP = pcall(UnitIsPlayer, "target")
    if not (ok and isP) then return nil end
  end
  if not UnitName then return nil end
  local ok, name = pcall(UnitName, "target")
  if not ok then return nil end
  if ns.AH_WhisperTarget then return ns.AH_WhisperTarget(name) end
  name = safe(name)
  if type(name) ~= "string" then return nil end
  name = name:match("^%s*(.-)%s*$") or name
  if name == "" or name:find("%c") or name:find("|", 1, true) then return nil end
  return name
end

local function inParty()
  return ns.AH_PlayerInParty and ns.AH_PlayerInParty() or false
end

local function inGuild()
  return ns.AH_PlayerInGuild and ns.AH_PlayerInGuild() or false
end

local function hidePrompt()
  if M.prompt then M.prompt:Hide() end
end

function ns.ItemShare_HideMenu()
  hidePrompt()
  if M.menu then M.menu:Hide() end
end

local function sendNow(chatType, target, link)
  -- Only called from a button OnClick (or the prompt's Send OnClick).
  -- The caller passes the item link; never fall back to a leftover M.link.
  if not link or not chatType then return end
  if not ns.AH_ReplySend then return end
  M.sent = (M.sent or 0) + 1
  ns.AH_ReplySend(chatType, target, link)
  ns.ItemShare_HideMenu()
end

local function mouseOver(f)
  if not f or not f.IsShown or not f:IsShown() then return false end
  if type(MouseIsOver) == "function" then
    local ok, v = pcall(MouseIsOver, f)
    if ok and v == true then return true end
  end
  if f.IsMouseOver then
    local ok, v = pcall(f.IsMouseOver, f)
    if ok and v == true then return true end
  end
  return false
end

local function ensurePrompt()
  if M.prompt then return M.prompt end
  local f = CreateFrame("Frame", PROMPT_NAME, UIParent)
  f:SetWidth(260)
  f:SetHeight(64)
  if f.SetFrameStrata then f:SetFrameStrata("FULLSCREEN_DIALOG") end
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:EnableMouse(true)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fill(bg, 0.08, 0.08, 0.10, 0.96)
  local lab = f:CreateFontString(nil, "OVERLAY")
  fontObject(lab, "GameFontHighlightSmall")
  lab:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -6)
  lab:SetText("Whisper the price line to:")
  local box = CreateFrame("EditBox", PROMPT_NAME .. "Box", f, "InputBoxTemplate")
  if not box then box = CreateFrame("EditBox", PROMPT_NAME .. "Box", f) end
  box:SetAutoFocus(false)
  box:SetHeight(20)
  box:SetPoint("TOPLEFT", f, "TOPLEFT", 8, -22)
  box:SetPoint("TOPRIGHT", f, "TOPRIGHT", -8, -22)
  if box.SetMaxLetters then box:SetMaxLetters(48) end
  f.box = box
  local function doSend()
    local name = box.GetText and box:GetText() or ""
    if ns.AH_WhisperTarget then name = ns.AH_WhisperTarget(name) end
    if type(name) ~= "string" or name == "" then
      if DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.AddMessage then
        DEFAULT_CHAT_FRAME:AddMessage("Notes: type a character name to whisper.")
      end
      return
    end
    sendNow("WHISPER", name, f.fpnShareLink)
  end
  -- Enter does not send (not a hardware click). Only the Send button does.
  box:SetScript("OnEscapePressed", function(self)
    if self.ClearFocus then self:ClearFocus() end
    hidePrompt()
  end)
  box:SetScript("OnEnterPressed", function(self)
    if self.ClearFocus then self:ClearFocus() end
  end)
  local send = CreateFrame("Button", nil, f)
  send:SetHeight(18)
  send:SetWidth(50)
  send:SetPoint("BOTTOMLEFT", f, "BOTTOMLEFT", 8, 6)
  local sfs = send:CreateFontString(nil, "OVERLAY")
  fontObject(sfs, "GameFontNormalSmall")
  sfs:SetPoint("CENTER")
  sfs:SetText("Send")
  local sbg = send:CreateTexture(nil, "BACKGROUND")
  sbg:SetAllPoints(send)
  fill(sbg, 0.12, 0.42, 0.2, 1)
  send:SetScript("OnClick", doSend)
  f.send = send
  local cancel = CreateFrame("Button", nil, f)
  cancel:SetHeight(18)
  cancel:SetWidth(60)
  cancel:SetPoint("LEFT", send, "RIGHT", 6, 0)
  local cfs = cancel:CreateFontString(nil, "OVERLAY")
  fontObject(cfs, "GameFontNormalSmall")
  cfs:SetPoint("CENTER")
  cfs:SetText("Cancel")
  local cbg = cancel:CreateTexture(nil, "BACKGROUND")
  cbg:SetAllPoints(cancel)
  fill(cbg, 0.18, 0.22, 0.3, 1)
  cancel:SetScript("OnClick", function() hidePrompt() end)
  f.cancel = cancel
  f:Hide()
  M.prompt = f
  return f
end

local function openPrompt(anchor, link)
  local f = ensurePrompt()
  f.fpnShareLink = link
  f:ClearAllPoints()
  if anchor then
    f:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -4)
  elseif M.menu then
    f:SetPoint("TOPLEFT", M.menu, "BOTTOMLEFT", 0, -4)
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
  if f.box and f.box.SetText then f.box:SetText("") end
  if f.box and f.box.ClearFocus then f.box:ClearFocus() end
  f:Show()
  if ns.RaiseMenu then ns.RaiseMenu(f) end
end

local function makeRow(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(ROW_H)
  local hl = b:CreateTexture(nil, "HIGHLIGHT")
  hl:SetAllPoints(b)
  fill(hl, 1, 1, 1, 0.12)
  local fs = b:CreateFontString(nil, "OVERLAY")
  fontObject(fs, "GameFontHighlightSmall")
  fs:SetPoint("LEFT", b, "LEFT", 6, 0)
  fs:SetPoint("RIGHT", b, "RIGHT", -6, 0)
  if fs.SetJustifyH then fs:SetJustifyH("LEFT") end
  if fs.SetWordWrap then fs:SetWordWrap(false) end
  b.fpnLabel = fs
  return b
end

local function ensureMenu()
  if M.menu then return M.menu end
  local f = CreateFrame("Frame", MENU_NAME, UIParent)
  f:SetWidth(MENU_W)
  f:SetHeight(ROW_H * 3 + 4)
  if f.SetFrameStrata then f:SetFrameStrata("FULLSCREEN_DIALOG") end
  if f.SetClampedToScreen then f:SetClampedToScreen(true) end
  f:EnableMouse(true)
  local bg = f:CreateTexture(nil, "BACKGROUND")
  bg:SetAllPoints(f)
  fill(bg, 0.08, 0.08, 0.10, 0.96)
  f.rows = {}
  for i = 1, 3 do
    local b = makeRow(f)
    b:SetPoint("TOPLEFT", f, "TOPLEFT", 2, -2 - (i - 1) * ROW_H)
    b:SetPoint("TOPRIGHT", f, "TOPRIGHT", -2, -2 - (i - 1) * ROW_H)
    f.rows[i] = b
  end
  local dismiss = CreateFrame("Frame")
  dismiss:SetScript("OnEvent", function(_, event)
    if event ~= "GLOBAL_MOUSE_DOWN" or not f:IsShown() then return end
    if mouseOver(f) or mouseOver(M.prompt) then return end
    ns.ItemShare_HideMenu()
  end)
  f.dismiss = dismiss
  f:SetScript("OnShow", function()
    if not f.dismissOn then
      local ok = pcall(dismiss.RegisterEvent, dismiss, "GLOBAL_MOUSE_DOWN")
      f.dismissOn = ok and true or false
    end
  end)
  f:SetScript("OnHide", function()
    hidePrompt()
    if f.dismissOn then
      pcall(dismiss.UnregisterEvent, dismiss, "GLOBAL_MOUSE_DOWN")
      f.dismissOn = false
    end
  end)
  if type(UISpecialFrames) == "table" then
    local present = false
    for i = 1, #UISpecialFrames do
      if UISpecialFrames[i] == MENU_NAME then present = true end
    end
    if not present then UISpecialFrames[#UISpecialFrames + 1] = MENU_NAME end
  end
  f:Hide()
  M.menu = f
  return f
end

-- Paint Whisper / Party / Guild onto a list of already-created buttons.
-- Used by this menu and by existing right-click menus (Professions, KEEP).
-- Returns how many buttons are shown.
function ns.ItemShare_PaintButtons(btns, idOrLink)
  local link = ns.ItemShare_LinkFrom(idOrLink)
  if not link then
    ns.ItemShare_RequestAndWarn(idOrLink)
    for i = 1, #(btns or {}) do
      if btns[i] then btns[i]:Hide() end
    end
    return 0
  end
  local n = 0
  local function show(label, chatType, target, onClick)
    n = n + 1
    local b = btns[n]
    if not b then return end
    if b.fpnLabel and b.fpnLabel.SetText then b.fpnLabel:SetText(label) end
    if b.SetText then pcall(b.SetText, b, label) end
    b.fpnShareType = chatType
    b.fpnShareTarget = target
    b.fpnShareLink = link
    b.fpnShareLabel = label
    b:SetScript("OnClick", onClick or function()
      sendNow(chatType, target, link)
    end)
    b:Show()
  end
  local tgt = currentTargetName()
  M.target = tgt
  if tgt then
    show("Whisper " .. tgt, "WHISPER", tgt)
  else
    show("Whisper…", "WHISPER", nil, function(self)
      -- Prompt Send uses this button's item, never a leftover M.link.
      openPrompt(self, self.fpnShareLink)
    end)
  end
  if inParty() then
    show("Party", "PARTY", nil)
  end
  if inGuild() then
    show("Guild", "GUILD", nil)
  end
  for i = n + 1, #btns do
    if btns[i] then btns[i]:Hide() end
  end
  return n
end

function ns.ItemShare_ShowMenu(anchor, idOrLink)
  local link = ns.ItemShare_LinkFrom(idOrLink)
  if not link then
    ns.ItemShare_RequestAndWarn(idOrLink)
    return false
  end
  hidePrompt()
  M.link = link
  local f = ensureMenu()
  local n = ns.ItemShare_PaintButtons(f.rows, link)
  if n < 1 then
    f:Hide()
    return false
  end
  f:SetHeight(n * ROW_H + 4)
  f:ClearAllPoints()
  if anchor then
    f:SetPoint("TOPLEFT", anchor, "BOTTOMLEFT", 0, -2)
  else
    f:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
  end
  f:Show()
  if ns.RaiseMenu then ns.RaiseMenu(f) end
  return true
end

-- Right-click helper for item rows. Returns true when the share menu opened,
-- so the caller can skip its own left-click action.
function ns.ItemShare_OnRowClick(frame, button, idOrLink)
  if button ~= "RightButton" then return false end
  if not idOrLink or not ns.ItemShare_ShowMenu then return false end
  return ns.ItemShare_ShowMenu(frame, idOrLink) and true or false
end

function ns.ItemShare_MenuState()
  local f = M.menu
  local shown = f and f:IsShown() and true or false
  local labels = {}
  if shown then
    for i = 1, #(f.rows or {}) do
      local b = f.rows[i]
      if b and b:IsShown() then
        labels[#labels + 1] = b.fpnShareLabel or (b.fpnLabel and b.fpnLabel.GetText and b.fpnLabel:GetText())
      end
    end
  end
  return {
    shown = shown,
    labels = labels,
    link = M.link,
    target = M.target,
    prompt = M.prompt and M.prompt:IsShown() and true or false,
    sent = M.sent or 0,
    width = f and f.GetWidth and f:GetWidth() or MENU_W,
    height = f and f.GetHeight and f:GetHeight() or 0,
  }
end

function ns.ItemShare_TestHook()
  return M
end
