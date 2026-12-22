-- Window: the frame, its title bar, tabs, the scrolling page, and the keep dialog.

local _, ns = ...
local S = ns.Style
local C = S.colors

ns.tabs = {}
function ns.AddTab(tab) table.insert(ns.tabs, tab) end

local W, H = 660, 568 -- the default size, and the smallest it can be dragged to
local BAR_H = 40      -- the title bar
local TABS_Y, TABS_H = 48, 34 -- the tab row; its words sit 18 px under the title bar, so it's not easy to hover the bar by mistake
local PAGE_GAP = 12    -- room over and under a page, inside what scrolls, so rows slide under the edges
local TITLE, TITLE_SIZE, CAT = "Purrge", 16, 18
local MAX_W, MAX_H = 1200, 1100
local PAD = 12
local BAR_W, BAR_GAP = 4, 8 -- the flat scroll bar, and the room left of it

-- Where the window opens the first time: just left of the bag window, tops level,
-- so it covers neither the bags nor your character. Nil when no bag window is open.
local function besideBags(f)
  local host = ns.BagHost and ns.BagHost()
  if not (host and host:GetLeft() and host:GetTop()) then return end
  local s = host:GetEffectiveScale() / UIParent:GetEffectiveScale()
  local left, top = host:GetLeft() * s - 10, host:GetTop() * s
  if left - W < 0 then return end -- no room to its left
  f:SetPoint("TOPRIGHT", UIParent, "BOTTOMLEFT", left, top)
  return true
end

-- "today at 4:12 PM", "yesterday at 9:03 AM", or "Dec 9 at 2:30 PM".
function ns.ExactTime(t)
  if not t then return "not yet" end
  local clock = date("%I:%M %p", t):gsub("^0", "")
  local day = date("%Y%m%d", t)
  if day == date("%Y%m%d") then return "today at " .. clock end
  if day == date("%Y%m%d", time() - 86400) then return "yesterday at " .. clock end
  return date("%b ", t) .. tonumber(date("%d", t)) .. " at " .. clock
end

local function build()
  local f = CreateFrame("Frame", "PurrgeFrame", UIParent)
  local size = ns.db.ui.size
  -- Once: a size saved before the tabs moved down 8 px grows by 8, so the list keeps its height.
  if size and not ns.db.ui.tabsGap18 then size[2] = size[2] + 8 end
  ns.db.ui.tabsGap18 = true
  f:SetSize(size and size[1] or W, size and size[2] or H)
  -- The bags' layer: whichever of Purrge and the bags you clicked last is in front.
  f:SetFrameStrata("MEDIUM")
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:SetToplevel(true)
  local pos = ns.db.ui.point
  if pos then f:SetPoint(pos[1], UIParent, pos[2], pos[3], pos[4])
  elseif not besideBags(f) then f:SetPoint("CENTER") end
  S.Box(f, C.bg, C.border)
  table.insert(UISpecialFrames, "PurrgeFrame")

  -- Title bar (drag to move)
  local bar = CreateFrame("Frame", nil, f)
  S.OnScale(f, function(px)
    bar:SetPoint("TOPLEFT", px, -px)
    bar:SetPoint("TOPRIGHT", -px, -px)
  end)
  bar:SetHeight(BAR_H)
  bar:EnableMouse(true)
  bar:RegisterForDrag("LeftButton")
  bar:SetScript("OnDragStart", function() GameTooltip:Hide() f:StartMoving() end)
  local function savePlace()
    local p, _, rp, x, y = f:GetPoint()
    ns.db.ui.point = { p, rp, x, y }
  end
  local function dragStop()
    f:StopMovingOrSizing()
    savePlace()
  end
  bar:SetScript("OnDragStop", dragStop)
  -- Hovering the title bar says it can be dragged, so nobody thinks the window is stuck.
  -- Above the window, so it never covers the tabs you're reaching for.
  local function moveHint(owner)
    GameTooltip:SetOwner(owner, "ANCHOR_NONE")
    GameTooltip:ClearAllPoints()
    GameTooltip:SetPoint("BOTTOM", f, "TOP", 0, 16)
    GameTooltip:AddLine("Drag the title bar or the window's edge to move it.", 1, 1, 1)
    GameTooltip:Show()
  end
  bar:SetScript("OnEnter", moveHint)
  bar:SetScript("OnLeave", function() GameTooltip:Hide() end)
  -- The bar's wash and the line under it: they light up while it can be dragged.
  f.barFill = S.Rounded(bar, "BACKGROUND") -- rounded, so the window keeps its top corners
  f.barFill:SetAllPoints()
  local line = bar:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(1, 1, 1, 1)
  line:SetPoint("BOTTOMLEFT")
  line:SetPoint("BOTTOMRIGHT")
  S.ThinH(line)
  f.barLine = line
  -- The grip: two columns of three dots at the left edge, while the bar can be dragged.
  f.dots = {}
  for col = 0, 1 do
    for row = -1, 1 do
      local d = bar:CreateTexture(nil, "OVERLAY")
      d:SetSize(2, 2)
      d:SetColorTexture(1, 1, 1, 1)
      d:SetPoint("CENTER", bar, "LEFT", 4 + col * 4, row * 4)
      f.dots[#f.dots + 1] = d
    end
  end

  -- A square button with an icon and no box until you point at it.
  local function iconButton(media, size, onClick)
    local b = S.Button(bar, "", onClick, 12)
    b:SetSize(b:GetHeight(), b:GetHeight())
    b.bare = true
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetTexture("Interface\\AddOns\\Purrge\\Media\\" .. media)
    b.icon:SetSize(size, size)
    b.icon:SetPoint("CENTER")
    local paint = b.Paint
    function b:Paint()
      local on = self.on
      self.on = nil -- lit by its icon, not by a box
      paint(self)
      self.on = on
      self.icon:SetVertexColor(unpack(on and C.accent or self.hovered and C.text or C.grey))
    end
    b:Paint()
    return b
  end

  f.close = iconButton("Close", 12, function() f:Hide() end)
  f.close.tip = "Close"
  f.close:SetPoint("RIGHT", -PAD + 4, 0)
  -- One button for where you're standing: sell at a vendor, bank at the bank.
  f.here = S.Button(bar, "", function(self) if self.run then self.run() end end, 12)
  -- Settings: a cog left of the close button, in the accent while Settings is open.
  f.cog = iconButton("Cog", 14, function()
    if f.tabIndex == f.settingsIndex then f:SelectTab(f.lastTab or 1) else f:SelectTab(f.settingsIndex) end
  end)
  f.cog.tip = "Settings"
  f.cog:SetPoint("RIGHT", f.close, "LEFT", -6, 0)
  f.here:SetPoint("RIGHT", f.cog, "LEFT", -6, 0)
  f.here:Hide()

  f.cat = bar:CreateTexture(nil, "OVERLAY")
  f.cat:SetTexture("Interface\\AddOns\\Purrge\\Media\\Cat")
  f.cat:SetSize(CAT, CAT)
  f.cat:SetPoint("LEFT", PAD, 0)
  S.OnAccent(function() f.cat:SetVertexColor(unpack(C.accent)) end)
  f.title = S.Text(bar, TITLE_SIZE)
  f.title:SetText(TITLE)
  f.title:SetWordWrap(false)
  f.title:SetPoint("LEFT", PAD + CAT + 8, 0)
  f.sub = S.Text(bar, 12, C.dim)
  f.sub:SetWordWrap(false)
  f.sub:SetPoint("LEFT", f.title, "RIGHT", 10, 0)
  f.sub:SetPoint("RIGHT", f.cog, "LEFT", -10, 0)
  -- Hover the status line for the exact times your bags and bank were read.
  f.subHit = CreateFrame("Frame", nil, bar)
  f.subHit:SetAllPoints(f.sub)
  f.subHit:EnableMouse(true)
  -- It catches the mouse for its tooltip, so it must pass dragging on to the window.
  f.subHit:RegisterForDrag("LeftButton")
  f.subHit:SetScript("OnDragStart", function() GameTooltip:Hide() f:StartMoving() end)
  f.subHit:SetScript("OnDragStop", dragStop)
  f.subHit:SetScript("OnEnter", function(self)
    local me = ns.Me()
    if not me then return moveHint(self) end
    GameTooltip:SetOwner(self, "ANCHOR_BOTTOM")
    GameTooltip:AddLine("Bags read: " .. ns.ExactTime(me.bagTime), 1, 1, 1)
    GameTooltip:AddLine("Bank read: " .. (ns.bankOpen and "open now" or ns.ExactTime(me.bankTime)), 1, 1, 1)
    GameTooltip:AddLine("Drag the title bar or the window's edge to move it.", unpack(C.dim, 1, 3))
    GameTooltip:Show()
  end)
  f.subHit:SetScript("OnLeave", function() GameTooltip:Hide() end)

  -- The edge: a 6 px strip around the whole window that drags it too. It can't be seen until
  -- you point at it or the title bar; then it lights up in the accent, with a soft glow
  -- outside it. All drawn on the window itself, under its own box, so it can never cover it;
  -- four thin strips just outside the window catch the mouse.
  local RING = 6
  f:SetClampRectInsets(-RING - 8, RING + 8, RING + 8, -RING - 8) -- keep the edge and glow on screen
  local function under(inset, sub)
    local t = S.Rounded(f, "BACKGROUND", sub)
    t:SetPoint("TOPLEFT", -inset, inset)
    t:SetPoint("BOTTOMRIGHT", inset, -inset)
    return t
  end
  local glowOuter = under(RING + 8, -8)
  local glowInner = under(RING + 3, -7)
  local ringEdge = under(RING, -6)
  local ringFill = under(RING - 1, -5)
  local strips = {}
  for _, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
    local st = CreateFrame("Frame", nil, f)
    if side == "TOP" or side == "BOTTOM" then
      st:SetPoint(side .. "LEFT", f, side .. "LEFT", -RING, side == "TOP" and RING or -RING)
      st:SetPoint(side .. "RIGHT", f, side .. "RIGHT", RING, side == "TOP" and RING or -RING)
      st:SetHeight(RING)
    else
      st:SetPoint("TOP" .. side, f, "TOP" .. side, side == "LEFT" and -RING or RING, 0)
      st:SetPoint("BOTTOM" .. side, f, "BOTTOM" .. side, side == "LEFT" and -RING or RING, 0)
      st:SetWidth(RING)
    end
    st:EnableMouse(true)
    st:RegisterForDrag("LeftButton")
    st:SetScript("OnDragStart", function() GameTooltip:Hide() f:StartMoving() end)
    st:SetScript("OnDragStop", dragStop)
    st:SetScript("OnEnter", moveHint)
    st:SetScript("OnLeave", function() GameTooltip:Hide() end)
    strips[st] = true
  end

  -- How strongly it lights at each strength you can pick in Settings: how much of the accent
  -- goes into the edge's fill and the bar, how thick the edge and line get, and the glow.
  local STRENGTH = {
    soft   = { fill = 0.10, bar = 0.06, edgeW = 1, lineW = 1, glowIn = 0,    glowOut = 0 },
    medium = { fill = 0.18, bar = 0.10, edgeW = 2, lineW = 1, glowIn = 0.10, glowOut = 0.12 },
    strong = { fill = 0.30, bar = 0.18, edgeW = 2, lineW = 2, glowIn = 0.28, glowOut = 0.16 },
  }
  local level, target = -1, 0
  -- t: 0 at rest, 1 fully lit.
  local function paintEdge(t)
    local look = STRENGTH[ns.db.ui.highlight or "medium"] or STRENGTH.medium
    local a, bg, d = C.accent, C.bg, C.line
    local function wash(part)
      return bg[1] + (a[1] - bg[1]) * part, bg[2] + (a[2] - bg[2]) * part, bg[3] + (a[3] - bg[3]) * part
    end
    local r, g, b = wash(look.fill)
    ringFill:SetVertexColor(r, g, b, t)
    ringEdge:SetVertexColor(a[1], a[2], a[3], t)
    local inset = RING - S.Px(f, look.edgeW)
    ringFill:ClearAllPoints()
    ringFill:SetPoint("TOPLEFT", -inset, inset)
    ringFill:SetPoint("BOTTOMRIGHT", inset, -inset)
    glowInner:SetVertexColor(a[1], a[2], a[3], look.glowIn * t)
    glowOuter:SetVertexColor(a[1], a[2], a[3], look.glowOut * t)
    r, g, b = wash(look.bar)
    f.barFill:SetVertexColor(r, g, b, t)
    f.barLine:SetVertexColor(d[1] + (a[1] - d[1]) * t, d[2] + (a[2] - d[2]) * t, d[3] + (a[3] - d[3]) * t, 1)
    S.ThinH(f.barLine, t > 0.5 and look.lineW or 1)
    for _, dot in ipairs(f.dots) do dot:SetVertexColor(a[1], a[2], a[3], t) end
  end
  S.OnAccent(function() paintEdge(math.max(level, 0)) end)

  -- Lit while the mouse is on something that drags (the bar, the status line or the
  -- edge: not a button on it, and not a window covering it), or while you're dragging.
  local grabbing = false
  local function overDrag()
    local foci = GetMouseFoci and GetMouseFoci()
    local focus = foci and foci[1] or (GetMouseFocus and GetMouseFocus())
    return focus == bar or focus == f.subHit or (focus and strips[focus]) or false
  end
  local watcher = CreateFrame("Frame", nil, f)
  watcher:SetScript("OnHide", function()
    -- Closing the window while hovered: the cursor and the look go back to normal.
    if target == 1 then pcall(ResetCursor) end
    target, level, grabbing = 0, 0, false
    paintEdge(0)
  end)
  -- Settings shows a strength by lighting the edge for a moment, without moving the cursor.
  local previewUntil = 0
  function f:PreviewHighlight()
    previewUntil = GetTime() + 1.2
    level = 0
  end
  watcher:SetScript("OnUpdate", function(_, elapsed)
    local previewing = GetTime() < previewUntil
    local want = (grabbing or overDrag() or previewing) and 1 or 0
    if want ~= target then
      target = want
      -- The game's four-way move cursor while you can drag.
      if want == 1 and not previewing then pcall(SetCursor, "Interface\\CURSOR\\UI-Cursor-Move") elseif want == 0 then pcall(ResetCursor) end
    end
    if level ~= target then
      local step = elapsed / 0.1 -- a tenth of a second to fade
      level = level < 0 and target or (target > level and math.min(target, level + step) or math.max(target, level - step))
      paintEdge(level)
    end
  end)
  local regions = { bar, f.subHit }
  for st in pairs(strips) do regions[#regions + 1] = st end
  for _, region in ipairs(regions) do
    region:HookScript("OnDragStart", function() grabbing = true end)
    region:HookScript("OnDragStop", function() grabbing = false end)
  end

  -- Tabs
  f.tabButtons = {}
  local x = PAD
  for i, tab in ipairs(ns.tabs) do
    -- Settings opens from the cog, not the tab row.
    if tab.settings then
      f.settingsIndex = i
    elseif tab.under then
      -- A page inside another tab (Turn-ins in Heading out): no button of its own.
    else
      local b = S.Tab(f, tab.label, function() f:SelectTab(i) end, 14, TABS_H, 2)
      b:SetPoint("TOPLEFT", x, -TABS_Y)
      x = x + b:GetWidth() + 20
      f.tabButtons[i] = b
    end
  end

  local under = f:CreateTexture(nil, "ARTWORK")
  under:SetColorTexture(unpack(C.line))
  S.ThinH(under)
  S.OnScale(f, function(px)
    under:SetPoint("TOPLEFT", px, -(TABS_Y + TABS_H))
    under:SetPoint("TOPRIGHT", -px, -(TABS_Y + TABS_H))
  end)

  -- Search, at the right end of the tab row: shared by every tab.
  local box = CreateFrame("EditBox", nil, f)
  box:SetAutoFocus(false)
  box:SetFont(ns.Style.Font(), 13, "")
  box:SetTextColor(unpack(C.text))
  box:SetTextInsets(26, 24, 0, 0)
  box:SetHeight(24)
  -- Wide enough for its hint, measured, and never into the tabs.
  local want = 26 + S.Measure("Search items and quests", 12) + 24 + 8
  box:SetWidth(math.min(math.max(want, 200), W - PAD - x - 12))
  box:SetPoint("TOPRIGHT", -PAD, -(TABS_Y + 4))
  local function paintBox()
    S.Box(box, C.menu, (box:HasFocus() or box:GetText() ~= "") and C.accent or C.border)
  end
  S.OnAccent(paintBox)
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
  box.clear.x = box.clear:CreateTexture(nil, "OVERLAY")
  box.clear.x:SetTexture("Interface\\AddOns\\Purrge\\Media\\Close")
  box.clear.x:SetSize(10, 10)
  box.clear.x:SetPoint("CENTER")
  box.clear.x:SetVertexColor(unpack(C.dim))
  box.clear:SetScript("OnEnter", function(self) self.x:SetVertexColor(unpack(C.text)) end)
  box.clear:SetScript("OnLeave", function(self) self.x:SetVertexColor(unpack(C.dim)) end)
  box.clear:SetScript("OnClick", function() box:SetText("") box:ClearFocus() end)
  local pending
  box:SetScript("OnTextChanged", function(self)
    local text = self:GetText()
    local empty = text == ""
    self.hint:SetShown(empty and not self:HasFocus())
    self.clear:SetShown(not empty)
    paintBox()
    ns.SetSearch(text)
    -- Redraw once typing pauses, not on every key.
    if pending then pending:Cancel() end
    pending = C_Timer.NewTimer(0.15, function()
      pending = nil
      f.ScrollTo(0)
      f:Redraw()
    end)
  end)
  box:SetScript("OnEditFocusGained", function(self) self.hint:Hide() paintBox() end)
  box:SetScript("OnEditFocusLost", function(self) self.hint:SetShown(self:GetText() == "") paintBox() end)
  box:SetScript("OnEscapePressed", function(self)
    if self:GetText() ~= "" then self:SetText("") end
    self:ClearFocus()
  end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  box.clear:Hide()
  f.search = box

  -- The page: a scroll frame whose child each tab draws into, with a thin flat bar
  -- at the right that shows only when the page is longer than the window.
  local scroll = CreateFrame("ScrollFrame", nil, f)
  -- From the tabs' divider to the window's own edge, a pixel short of both lines.
  S.OnScale(f, function(px)
    scroll:SetPoint("TOPLEFT", PAD, -(TABS_Y + TABS_H + px))
    scroll:SetPoint("BOTTOMRIGHT", -PAD - BAR_W - BAR_GAP, px)
  end)
  local child = CreateFrame("Frame", nil, scroll)
  child:SetSize(f:GetWidth() - 2 * PAD - BAR_W - BAR_GAP, 10)
  scroll:SetScrollChild(child)
  f.scroll, f.child = scroll, child
  f.pages = {}

  local track = CreateFrame("Frame", nil, f)
  track:SetPoint("TOPRIGHT", -PAD, -(TABS_Y + TABS_H + PAGE_GAP))
  track:SetPoint("BOTTOMRIGHT", -PAD, PAD + 14) -- clear of the resize corner
  track:SetWidth(BAR_W)
  S.Box(track, C.panel, C.panel)
  local thumb = CreateFrame("Frame", nil, track)
  thumb:SetWidth(BAR_W)
  thumb:EnableMouse(true)
  S.Box(thumb, C.border, C.border)
  thumb:SetScript("OnEnter", function(self) S.Box(self, C.dim, C.dim) end)
  thumb:SetScript("OnLeave", function(self) if not self.dragging then S.Box(self, C.border, C.border) end end)

  local function range() return math.max(0, child:GetHeight() - scroll:GetHeight()) end
  local function placeThumb()
    local r = range()
    track:SetShown(r > 0)
    if r <= 0 then return end
    local th = track:GetHeight()
    local h = math.max(24, th * scroll:GetHeight() / child:GetHeight())
    thumb:SetHeight(h)
    thumb:ClearAllPoints()
    thumb:SetPoint("TOP", 0, -(th - h) * scroll:GetVerticalScroll() / r)
  end
  local function scrollTo(v)
    scroll:SetVerticalScroll(math.max(0, math.min(range(), v)))
    placeThumb()
  end
  f.ScrollTo, f.PlaceThumb = scrollTo, placeThumb
  scroll:EnableMouseWheel(true)
  scroll:SetScript("OnMouseWheel", function(_, delta) scrollTo(scroll:GetVerticalScroll() - delta * 48) end)
  thumb:SetScript("OnMouseDown", function(self)
    self.dragging = true
    local _, y = GetCursorPosition()
    self.fromY, self.fromV = y / self:GetEffectiveScale(), scroll:GetVerticalScroll()
    self:SetScript("OnUpdate", function()
      local _, cy = GetCursorPosition()
      local moved = self.fromY - cy / self:GetEffectiveScale()
      local room = track:GetHeight() - self:GetHeight()
      if room > 0 then scrollTo(self.fromV + moved * range() / room) end
    end)
  end)
  thumb:SetScript("OnMouseUp", function(self)
    self.dragging = false
    self:SetScript("OnUpdate", nil)
    if not self:IsMouseOver() then S.Box(self, C.border, C.border) end
  end)

  -- Resize from the bottom-right corner. Never smaller than the default size, which
  -- everything is measured to fit.
  f:SetResizable(true)
  if f.SetResizeBounds then f:SetResizeBounds(W, H, MAX_W, MAX_H)
  else
    if f.SetMinResize then f:SetMinResize(W, H) end
    if f.SetMaxResize then f:SetMaxResize(MAX_W, MAX_H) end
  end
  local grip = CreateFrame("Button", nil, f)
  grip:SetSize(14, 14)
  grip:SetPoint("BOTTOMRIGHT", -3, 3)
  grip:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Up")
  grip:SetHighlightTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Highlight")
  grip:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIM-SizeGrabber-Down")
  grip:GetNormalTexture():SetVertexColor(unpack(C.dim))
  grip:SetScript("OnMouseDown", function() f:StartSizing("BOTTOMRIGHT") end)
  grip:SetScript("OnMouseUp", function()
    f:StopMovingOrSizing()
    ns.db.ui.size = { math.floor(f:GetWidth() + 0.5), math.floor(f:GetHeight() + 0.5) }
    savePlace()
    f:Redraw()
  end)

  function f:SelectTab(i)
    if i ~= self.tabIndex and ns.CollapsePlaces then ns.CollapsePlaces() end
    -- Settings isn't remembered: the window opens on the page you were working in.
    if i ~= self.settingsIndex then self.lastTab, ns.db.ui.tab = i, i end
    self.tabIndex = i
    self.ScrollTo(0)
    self:Redraw()
  end

  -- The where-you-are button: sell the Vendor group at a vendor, bank what Put in bank
  -- would light up at the bank, hidden anywhere else.
  function f:UpdateHere()
    local b = self.here
    b.run = nil
    if ns.bankOpen and ns.BankRunItems then
      local n = ns.PutCount()
      if n > 0 then
        b:SetLabel("Put " .. n .. " in bank")
        b.tip = "Puts in the bank what can wait there: library books, crafting materials, and items for quests you haven't started."
        b.run = ns.BankRunDeposit
      end
    elseif ns.merchantOpen and ns.AllVerdicts then
      local group, stacks, value = {}, 0, 0
      for _, e in ipairs((ns.AllVerdicts())) do
        if e.v.key == "VENDOR" and e.holding.bags then
          group[#group + 1] = e
          stacks = stacks + #(e.holding.bags.slots or {})
          value = value + (e.v.item.sellPrice or 0) * (e.holding.bags.count or e.v.count)
        end
      end
      if stacks > 0 then
        local n = math.min(stacks, 12)
        b:SetLabel("Sell " .. n .. (stacks > 12 and (" of " .. stacks) or "") .. (stacks == 1 and " stack" or " stacks")
          .. (value > 0 and (" · about " .. ns.Money(value)) or ""))
        b.tip = "Sells your Vendor group, 12 stacks at a time, so every sale stays in the vendor's buyback tab."
        b.run = function() ns.SellGroup(group) end
      end
    end
    b:SetShown(b.run ~= nil)
    self.sub:SetPoint("RIGHT", b.run and b or self.cog, "LEFT", -10, 0)
  end

  function f:Redraw()
    local me = ns.Me()
    if not me then return end
    self:UpdateHere()
    -- The status line, measured against the room left: it drops "after cleanup", then your
    -- name, rather than ever being cut off. When the bags and bank were read is in its tooltip.
    local free, total = ns.BagSpace()
    local frees = ns.SlotsCleanupFrees and ns.SlotsCleanupFrees() or 0
    local slots = free .. " of " .. total .. " bag slots free"
    -- Your name in your class color; the color codes don't change its measured width.
    local name = ns.CharName()
    local cc = me.class and (RAID_CLASS_COLORS and RAID_CLASS_COLORS[me.class])
    if cc then name = string.format("|cff%02x%02x%02x%s|r", cc.r * 255, cc.g * 255, cc.b * 255, name) end
    local after = frees > 0 and (", " .. (free + frees) .. " after cleanup") or ""
    local room = self:GetWidth() - PAD - CAT - 8 - S.Measure(TITLE, TITLE_SIZE) - 10 - 10
      - (self.here:IsShown() and (self.here:GetWidth() + 6) or 0)
      - self.close:GetWidth() - PAD + 4 - self.cog:GetWidth() - 6
    local text
    for _, t in ipairs({ name .. "   " .. slots .. after, name .. "   " .. slots, slots }) do
      text = t
      if S.Measure(t, 12) <= room then break end
    end
    self.sub:SetText(text)
    local current = ns.tabs[self.tabIndex]
    for i, b in pairs(self.tabButtons) do
      b:SetOn(i == self.tabIndex or (current and current.under == ns.tabs[i].label))
    end
    self.cog:SetOn(self.tabIndex == self.settingsIndex)
    for i, page in pairs(self.pages) do page:SetShown(i == self.tabIndex) end
    local i = self.tabIndex
    local page = self.pages[i]
    if not page then
      page = CreateFrame("Frame", nil, self.child)
      page:SetPoint("TOPLEFT", 0, -PAGE_GAP)
      self.pages[i] = page
    end
    -- Widths follow the window, which can be resized.
    local width = self:GetWidth() - 2 * PAD - BAR_W - BAR_GAP
    self.child:SetWidth(width)
    page:SetWidth(width)
    page:Show()
    local h = ns.tabs[i].Draw(page, width) or 10
    page:SetHeight(h)
    self.child:SetHeight(h + 2 * PAGE_GAP)
    self.ScrollTo(self.scroll:GetVerticalScroll()) -- keeps the place, within the new length
  end

  f:SetScript("OnShow", function(self) S.Refit() self:Redraw() ns.Launcher.Paint() end)
  f:SetScript("OnHide", function()
    ns.Launcher.Paint()
    if ns.EndBrowsing then ns.EndBrowsing() end
    if ns.CollapsePlaces then ns.CollapsePlaces() end
  end)
  f.tabIndex = math.min(ns.db.ui.tab or 1, #ns.tabs)
  if f.tabIndex == f.settingsIndex then f.tabIndex = 1 end
  ns.window = f
  f:Hide() -- new frames start out shown, and then the first click after login would close it
  return f
end

function ns.Toggle()
  local f = ns.window or build()
  if f:IsShown() then f:Hide() else f:Show() end
  ns.Launcher.Paint()
end

function ns.OpenTab(i)
  local f = ns.window or build()
  f.tabIndex = i
  f:Show()
  f:Redraw()
  ns.Launcher.Paint()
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
    S.OnAccent(function() S.Box(dialog, C.bg, C.accent) end)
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
    S.Box(box, C.menu, C.border)
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetPoint("TOPLEFT", 8, -2)
    edit:SetPoint("BOTTOMRIGHT", -8, 2)
    edit:SetFont(ns.Style.Font(), 13, "")
    edit:SetTextColor(unpack(C.text))
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(200)
    edit:SetScript("OnEscapePressed", function() dialog:Hide() end)
    dialog.edit = edit
    dialog.box = box
    -- Tags: click to add or remove. A tagged item is a kept item, so they save with the keep.
    dialog.tagsLabel = S.Text(dialog, 12, C.dim)
    dialog.tagsLabel:SetText("Tags (optional)")
    dialog.tagButtons = {}
    dialog.newTag = S.Button(dialog, "New tag…", function()
      dialog.newTag:Hide()
      dialog.adding = true
      dialog:Layout()
      dialog.newEdit:SetText("")
      dialog.newEdit:SetFocus()
    end, 12)
    local nb = CreateFrame("Frame", nil, dialog)
    nb:SetSize(130, 25)
    S.OnAccent(function() S.Box(nb, C.menu, C.accent) end)
    local ne = CreateFrame("EditBox", nil, nb)
    ne:SetPoint("TOPLEFT", 8, -2)
    ne:SetPoint("BOTTOMRIGHT", -8, 2)
    ne:SetFont(ns.Style.Font(), 12, "")
    ne:SetTextColor(unpack(C.text))
    ne:SetAutoFocus(false)
    ne:SetMaxLetters(20)
    local function finish(add)
      local t = (ne:GetText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
      if add and t ~= "" then
        t = t:sub(1, 1):upper() .. t:sub(2)
        dialog.sel[t] = true
        local known = false
        for _, x in ipairs(dialog.choices) do if x == t then known = true end end
        if not known then table.insert(dialog.choices, t) end
      end
      dialog.adding = false
      ne:ClearFocus()
      dialog:Layout()
    end
    ne:SetScript("OnEnterPressed", function() finish(true) end)
    ne:SetScript("OnEscapePressed", function() finish(false) end)
    ne:SetScript("OnEditFocusLost", function() if dialog.adding then finish(true) end end)
    nb:Hide()
    dialog.newBox, dialog.newEdit = nb, ne
    local function chosen()
      local list = {}
      for _, t in ipairs(dialog.choices) do if dialog.sel[t] then list[#list + 1] = t end end
      return list
    end
    dialog.one = S.Button(dialog, "Keep on this character", function()
      ns.SetKeep(dialog.itemID, dialog.name, false, dialog.edit:GetText(), chosen())
      dialog:Hide()
    end)
    dialog.all = S.Button(dialog, "Keep on all characters", function()
      ns.SetKeep(dialog.itemID, dialog.name, true, dialog.edit:GetText(), chosen())
      dialog:Hide()
    end)
    -- Places the tag buttons and sizes the dialog to fit them, measured.
    function dialog:Layout()
      local inner = self:GetWidth() - 28
      local y = 14 + self.title:GetStringHeight() + 6 + self.hint:GetStringHeight() + 6 + 28 + 14
      self.tagsLabel:ClearAllPoints()
      self.tagsLabel:SetPoint("TOPLEFT", 14, -y)
      y = y + self.tagsLabel:GetStringHeight() + 6
      local flow = {}
      for i, t in ipairs(self.choices) do
        local b = self.tagButtons[i]
        if not b then
          b = S.Button(self, "", function(btn)
            self.sel[btn.tag] = not self.sel[btn.tag] or nil
            self:Layout()
          end, 12)
          self.tagButtons[i] = b
        end
        b.tag = t
        b:SetLabel(t)
        b:SetOn(self.sel[t] == true)
        flow[#flow + 1] = b
      end
      for i = #self.choices + 1, #self.tagButtons do self.tagButtons[i]:Hide() end
      if self.adding then
        self.newTag:Hide()
        flow[#flow + 1] = self.newBox
      else
        self.newBox:Hide()
        flow[#flow + 1] = self.newTag
      end
      local h = S.Flow(flow, self, 14 + inner, 14, y, 4)
      self:SetHeight(y + h + 16 + self.one:GetHeight() + 14)
    end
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
  dialog.choices = {}
  for _, t in ipairs(ns.TAG_ORDER) do dialog.choices[#dialog.choices + 1] = t end
  for _, t in ipairs(ns.MyTags()) do dialog.choices[#dialog.choices + 1] = t end
  dialog.sel = {}
  for _, t in ipairs((mark and mark.tags) or {}) do dialog.sel[t] = true end
  dialog.adding = false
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
  dialog:Layout()
  dialog:Show()
  dialog.edit:SetFocus()
end
