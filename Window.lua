-- Window: the frame, its title bar, tabs, the scrolling page, and the keep dialog.

local _, ns = ...
local S = ns.Style
local C = S.colors

ns.tabs = {}
function ns.AddTab(tab) table.insert(ns.tabs, tab) end

local W, H = 660, 560
local PAD = 12

local function ago(t)
  if not t then return "not seen yet" end
  local s = time() - t
  if s < 60 then return "just now" end
  if s < 3600 then return math.floor(s / 60) .. " min ago" end
  if s < 86400 then
    local h = math.floor(s / 3600)
    return h .. (h == 1 and " hour ago" or " hours ago")
  end
  local d = math.floor(s / 86400)
  return d == 1 and "yesterday" or (d .. " days ago")
end

local function build()
  local f = CreateFrame("Frame", "PurrgeFrame", UIParent)
  f:SetSize(W, H)
  -- The bags' layer: whichever of Purrge and the bags you clicked last is in front.
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetToplevel(true)
  local pos = ns.db.ui.point
  if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4]) else f:SetPoint("CENTER") end
  S.Box(f, C.bg, C.line)
  table.insert(UISpecialFrames, "PurrgeFrame")

  -- Title bar (drag to move)
  local bar = CreateFrame("Frame", nil, f)
  bar:SetPoint("TOPLEFT", 1, -1)
  bar:SetPoint("TOPRIGHT", -1, -1)
  bar:SetHeight(40)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() f:StartMoving() end)
  bar:SetScript("OnDragStop", function()
    f:StopMovingOrSizing()
    local p, _, rp, x, y = f:GetPoint()
    ns.db.ui.point = { p, rp, x, y }
  end)
  local line = bar:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(unpack(C.line))
  line:SetPoint("BOTTOMLEFT")
  line:SetPoint("BOTTOMRIGHT")
  line:SetHeight(1)

  f.close = S.Button(bar, "Close", function() f:Hide() end)
  f.close:SetPoint("RIGHT", -PAD + 1, 0)
  f.scan = S.Button(bar, "Scan", function() ns.ScanNow() end)
  f.scan:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
  f.scan.tip = "Read your bags again now. Your bank is read whenever it's open."

  f.title = S.Text(bar, 14)
  f.title:SetText(ns.title)
  f.title:SetWordWrap(false)
  f.title:SetPoint("LEFT", PAD, 0)
  f.sub = S.Text(bar, 12, C.dim)
  f.sub:SetWordWrap(false)
  f.sub:SetPoint("LEFT", f.title, "RIGHT", 10, 0)
  f.sub:SetPoint("RIGHT", f.scan, "LEFT", -10, 0)

  -- Tabs
  f.tabButtons = {}
  local x = PAD
  for i, tab in ipairs(ns.tabs) do
    local b = S.Button(f, tab.label, function() f:SelectTab(i) end)
    b:SetPoint("TOPLEFT", PAD + (x - PAD), -50)
    x = x + b:GetWidth() + 4
    f.tabButtons[i] = b
  end

  -- Search, at the right end of the tab row: shared by every tab.
  local box = CreateFrame("EditBox", nil, f)
  box:SetAutoFocus(false)
  box:SetFont(ns.Style.Font(), 13, "")
  box:SetTextColor(unpack(C.text))
  box:SetTextInsets(26, 24, 0, 0)
  box:SetHeight(26)
  -- Wide enough for its hint, measured, and never into the tabs.
  local want = 26 + S.Measure("Search items and quests", 12) + 24 + 8
  box:SetWidth(math.min(math.max(want, 200), W - PAD - x - 12))
  box:SetPoint("TOPRIGHT", -PAD, -50)
  S.Box(box, C.panel, C.line)
  box.glass = box:CreateTexture(nil, "OVERLAY")
  box.glass:SetTexture("Interface\\Common\\UI-Searchbox-Icon")
  box.glass:SetSize(14, 14)
  box.glass:SetPoint("LEFT", 8, -1)
  box.glass:SetVertexColor(unpack(C.dim))
  box.hint = S.Text(box, 12, C.dim)
  box.hint:SetWordWrap(false)
  box.hint:SetPoint("LEFT", 26, 0)
  box.hint:SetPoint("RIGHT", -24, 0)
  box.hint:SetText("Search items and quests")
  box.clear = CreateFrame("Button", nil, box)
  box.clear:SetSize(18, 18)
  box.clear:SetPoint("RIGHT", -4, 0)
  box.clear.x = S.Text(box.clear, 13, C.dim)
  box.clear.x:SetPoint("CENTER")
  box.clear.x:SetText("x")
  box.clear:SetScript("OnEnter", function(self) self.x:SetTextColor(unpack(C.text)) end)
  box.clear:SetScript("OnLeave", function(self) self.x:SetTextColor(unpack(C.dim)) end)
  box.clear:SetScript("OnClick", function() box:SetText("") box:ClearFocus() end)
  local pending
  box:SetScript("OnTextChanged", function(self)
    local text = self:GetText()
    local empty = text == ""
    self.hint:SetShown(empty and not self:HasFocus())
    self.clear:SetShown(not empty)
    S.Box(self, C.panel, empty and C.line or C.gold)
    ns.SetSearch(text)
    -- Redraw once typing pauses, not on every key.
    if pending then pending:Cancel() end
    pending = C_Timer.NewTimer(0.15, function()
      pending = nil
      f.scroll:SetVerticalScroll(0)
      f:Redraw()
    end)
  end)
  box:SetScript("OnEditFocusGained", function(self) self.hint:Hide() end)
  box:SetScript("OnEditFocusLost", function(self) self.hint:SetShown(self:GetText() == "") end)
  box:SetScript("OnEscapePressed", function(self)
    if self:GetText() ~= "" then self:SetText("") end
    self:ClearFocus()
  end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box.clear:Hide()
  f.search = box

  -- The page: a scroll frame whose child each tab draws into.
  local scroll = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
  scroll:SetPoint("TOPLEFT", PAD, -86)
  scroll:SetPoint("BOTTOMRIGHT", -PAD - 22, PAD)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(W - 2 * PAD - 22, 10)
  scroll:SetScrollChild(child)
  f.scroll, f.child = scroll, child
  f.pages = {}

  function f:SelectTab(i)
    self.tabIndex = i
    ns.db.ui.tab = i
    self.scroll:SetVerticalScroll(0)
    self:Redraw()
  end

  function f:Redraw()
    local me = ns.Me()
    if not me then return end
    local free, total = ns.BagSpace()
    local space = free .. " of " .. total .. " bag slots free"
    local frees = ns.SlotsCleanupFrees and ns.SlotsCleanupFrees() or 0
    if frees > 0 then space = space .. ", " .. (free + frees) .. " after cleanup" end
    self.sub:SetText(ns.CharName() .. " · " .. space .. " · bank " .. (ns.bankOpen and "open now" or ago(me.bankTime)))
    for i, b in ipairs(self.tabButtons) do b:SetOn(i == self.tabIndex) end
    for i, page in pairs(self.pages) do page:SetShown(i == self.tabIndex) end
    local i = self.tabIndex
    local page = self.pages[i]
    if not page then
      page = CreateFrame("Frame", nil, self.child)
      page:SetPoint("TOPLEFT")
      page:SetWidth(self.child:GetWidth())
      self.pages[i] = page
    end
    page:Show()
    local h = ns.tabs[i].Draw(page, page:GetWidth()) or 10
    page:SetHeight(h)
    self.child:SetHeight(h)
  end

  f:SetScript("OnShow", function(self) self:Redraw() end)
  f:SetScript("OnHide", function() if ns.EndBrowsing then ns.EndBrowsing() end end)
  f.tabIndex = math.min(ns.db.ui.tab or 1, #ns.tabs)
  ns.window = f
  return f
end

function ns.Toggle()
  local f = ns.window or build()
  if f:IsShown() then f:Hide() else f:Show() end
end

function ns.OpenTab(i)
  local f = ns.window or build()
  f.tabIndex = i
  f:Show()
  f:Redraw()
end

-- Key bindings (Bindings.xml): the names the Key Bindings menu shows, and what they run.
BINDING_HEADER_PURRGE = "Purrge"
BINDING_NAME_PURRGE_TOGGLE = "Open or close Purrge"
BINDING_NAME_PURRGE_TURNINS = "Open or close Turn-ins"
function Purrge_ToggleWindow() ns.Toggle() end
function Purrge_ToggleTurnIns()
  local i
  for n, t in ipairs(ns.tabs) do if t.label == "Turn-ins" then i = n end end
  if not i then return ns.Toggle() end
  local f = ns.window
  if f and f:IsShown() and f.tabIndex == i then f:Hide() else ns.OpenTab(i) end
end

-- Out of the way in combat: hides when a fight starts, comes back when it ends.
local combat = CreateFrame("Frame")
combat:RegisterEvent("PLAYER_REGEN_DISABLED")
combat:RegisterEvent("PLAYER_REGEN_ENABLED")
combat:SetScript("OnEvent", function(_, event)
  local f = ns.window
  if event == "PLAYER_REGEN_DISABLED" then
    if f and f:IsShown() then
      combat.wasOpen = true
      f:Hide()
    end
  elseif combat.wasOpen then
    combat.wasOpen = false
    if f then f:Show() end
  end
end)

---------------------------------------------------------------------------
-- Keep dialog: a reason, then keep on this character or on all of them.
---------------------------------------------------------------------------

local dialog
function ns.KeepDialog(itemID, name)
  if not dialog then
    dialog = CreateFrame("Frame", "PurrgeKeepDialog", UIParent)
    dialog:SetSize(380, 170)
    dialog:SetFrameStrata("DIALOG")
    dialog:SetPoint("CENTER", 0, 80)
    dialog:EnableMouse(true)
    S.Box(dialog, C.bg, C.gold)
    table.insert(UISpecialFrames, "PurrgeKeepDialog")
    dialog.title = S.Text(dialog, 14)
    dialog.title:SetPoint("TOPLEFT", 14, -14)
    dialog.title:SetPoint("RIGHT", -14, 0)
    dialog.hint = S.Text(dialog, 12, C.dim)
    dialog.hint:SetPoint("TOPLEFT", dialog.title, "BOTTOMLEFT", 0, -6)
    dialog.hint:SetPoint("RIGHT", -14, 0)
    dialog.hint:SetText("Why are you keeping it? (optional)")
    local box = CreateFrame("Frame", nil, dialog)
    box:SetPoint("TOPLEFT", dialog.hint, "BOTTOMLEFT", 0, -6)
    box:SetPoint("RIGHT", -14, 0)
    box:SetHeight(28)
    S.Box(box, C.panel, C.line)
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetPoint("TOPLEFT", 8, -2)
    edit:SetPoint("BOTTOMRIGHT", -8, 2)
    edit:SetFont(ns.Style.Font(), 13, "")
    edit:SetTextColor(unpack(C.text))
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(200)
    edit:SetScript("OnEscapePressed", function() dialog:Hide() end)
    dialog.edit = edit
    dialog.one = S.Button(dialog, "Keep on this character", function()
      ns.SetKeep(dialog.itemID, dialog.name, false, dialog.edit:GetText())
      dialog:Hide()
    end)
    dialog.all = S.Button(dialog, "Keep on all characters", function()
      ns.SetKeep(dialog.itemID, dialog.name, true, dialog.edit:GetText())
      dialog:Hide()
    end)
    dialog.stop = S.Button(dialog, "Stop keeping", function()
      ns.ClearKeep(dialog.itemID)
      dialog:Hide()
    end)
    dialog.cancel = S.Button(dialog, "Cancel", function() dialog:Hide() end)
    dialog.one:SetPoint("BOTTOMLEFT", 14, 14)
    dialog.all:SetPoint("LEFT", dialog.one, "RIGHT", 6, 0)
    dialog.cancel:SetPoint("BOTTOMRIGHT", -14, 14)
    dialog.stop:SetPoint("BOTTOMLEFT", 14, 14)
  end
  dialog.itemID, dialog.name = itemID, name
  local mark = ns.KeepMark(itemID)
  dialog.title:SetText((mark and "Kept: " or "Keep ") .. name)
  dialog.edit:SetText(mark and mark.note or "")
  dialog.one:SetLabel("Keep on " .. ns.CharName())
  -- Stop keeping replaces the two keep buttons when it's already kept; Save happens through them otherwise.
  dialog.stop:SetShown(mark ~= nil)
  dialog.one:ClearAllPoints()
  if mark then
    dialog.one:SetPoint("LEFT", dialog.stop, "RIGHT", 6, 0)
    dialog.all:SetLabel(mark.char and "Keep on all" or "Keep on all characters")
  else
    dialog.one:SetPoint("BOTTOMLEFT", 14, 14)
    dialog.all:SetLabel("Keep on all characters")
  end
  -- Widen to fit every button on one row, measured.
  local need = 28 + dialog.one:GetWidth() + 6 + dialog.all:GetWidth() + 12 + dialog.cancel:GetWidth()
  if mark then need = need + dialog.stop:GetWidth() + 6 end
  dialog:SetWidth(math.max(380, need))
  dialog:Show()
  dialog.edit:SetFocus()
end
