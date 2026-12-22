-- News and how-to: a short "what's new" window, once after an update, and a guide for new
-- installs. Settings opens both again. Neither opens or stays up in combat.

local _, ns = ...
local S = ns.Style
local C = S.colors

-- What the window says. For a release worth telling people about, change the version and the
-- list: it shows once for each new version here. Leave it alone and an update stays quiet.
ns.NEWS = {
  version = "0.4.0",
  { "Cat", "A new look", "Calmer pages, which match EllesmereUI's accent color when you have it." },
  { "Route", "Your route, step by step", "Drag stops to reorder, skip one, track a quest or set a waypoint." },
  { "Bank", "See your bank from anywhere", "Bank gear is checked against what you wear." },
  { "Mail", "Fill a letter to your alt in one click", "Put their name in the To box. You still press Send." },
}

local MEDIA = "Interface\\AddOns\\Purrge\\Media\\"
local PAD, BAR_H, FOOT_H = 14, 40, 46
local ICON_X, TEXT_X = 12, 38 -- inside a row

-- A mark as it looks on your bags: its picture and its color.
local function mark(key)
  for _, m in ipairs(ns.MARKS) do if m.key == key then return m.tex, m.color end end
end

local function newsOn() return not ns.db.ui.newsOff end
local function redrawSettings()
  if ns.window and ns.window:IsShown() then ns.window:Redraw() end
end

---------------------------------------------------------------------------
-- Pieces both windows use
---------------------------------------------------------------------------

-- A switch you can click, with words after it if you give any.
function ns.SwitchButton(parent, get, set, words)
  local b = CreateFrame("Button", nil, parent)
  b.switch = S.Switch(b)
  b.switch:SetPoint("LEFT")
  local w = S.SWITCH_W
  if words then
    b.words = S.Text(b, 12, C.grey)
    b.words:SetWordWrap(false)
    b.words:SetPoint("LEFT", S.SWITCH_W + 8, 0)
    b.words:SetText(words)
    w = w + 8 + S.Measure(words, 12)
  end
  b:SetSize(w, 22)
  function b:Paint() self.switch:SetOn(get()) end
  b:SetScript("OnClick", function(self)
    set(not get())
    self:Paint()
  end)
  b:Paint()
  return b
end

function ns.NewsToggle(parent, words)
  return ns.SwitchButton(parent, newsOn, function(on)
    ns.db.ui.newsOff = not on or nil
    redrawSettings()
    ns.GuideChanged()
  end, words)
end

local function dialog(name, title, width)
  local f = CreateFrame("Frame", name, UIParent)
  f:SetFrameStrata("HIGH")
  f:SetToplevel(true)
  f:SetWidth(width)
  f:SetPoint("CENTER", 0, 40)
  f:SetClampedToScreen(true)
  f:SetMovable(true)
  f:EnableMouse(true)
  f:RegisterForDrag("LeftButton")
  f:SetScript("OnDragStart", f.StartMoving)
  f:SetScript("OnDragStop", f.StopMovingOrSizing)
  S.Box(f, C.bg, C.border)
  tinsert(UISpecialFrames, name) -- Escape closes it
  f.cat = f:CreateTexture(nil, "OVERLAY")
  f.cat:SetTexture(MEDIA .. "Cat")
  f.cat:SetSize(18, 18)
  f.cat:SetPoint("LEFT", f, "TOPLEFT", PAD, -BAR_H / 2)
  f.title = S.Text(f, 15)
  f.title:SetWordWrap(false)
  f.title:SetPoint("LEFT", f, "TOPLEFT", PAD + 26, -BAR_H / 2)
  f.title:SetText(title)
  f.close = S.Button(f, "", function() f:Hide() end, 12)
  f.close:SetWidth(f.close:GetHeight())
  f.close.icon = f.close:CreateTexture(nil, "OVERLAY")
  f.close.icon:SetTexture(MEDIA .. "Close")
  f.close.icon:SetSize(12, 12)
  f.close.icon:SetPoint("CENTER")
  f.close.bare = true
  f.close:Paint()
  f.close:SetPoint("RIGHT", f, "TOPRIGHT", -8, -BAR_H / 2)
  f.line1 = f:CreateTexture(nil, "ARTWORK")
  f.line2 = f:CreateTexture(nil, "ARTWORK")
  for _, line in ipairs({ f.line1, f.line2 }) do
    line:SetColorTexture(unpack(C.line))
    S.ThinH(line)
  end
  S.OnScale(f, function(px)
    f.line1:SetPoint("TOPLEFT", px, -BAR_H)
    f.line1:SetPoint("TOPRIGHT", -px, -BAR_H)
    f.line2:SetPoint("BOTTOMLEFT", px, FOOT_H)
    f.line2:SetPoint("BOTTOMRIGHT", -px, FOOT_H)
  end)
  f.rows = {}
  f:SetScript("OnShow", S.Refit)
  f:Hide()
  return f
end

-- One striped line: a picture, what it is, and a dimmer line about it. control: something at
-- its right. Returns the y below it.
local function drawRow(f, i, x, y, width, tex, color, head, text, control)
  local r = f.rows[i]
  if not r then
    r = CreateFrame("Frame", nil, f)
    r.icon = r:CreateTexture(nil, "OVERLAY")
    r.icon:SetSize(16, 16)
    r.head = S.Text(r, 13)
    r.text = S.Text(r, 12, C.dim)
    f.rows[i] = r
  end
  r.icon:SetShown(tex ~= nil)
  if tex then
    r.icon:SetTexture(tex)
    r.icon:SetVertexColor(color[1], color[2], color[3], 1)
  end
  local left = tex and TEXT_X or ICON_X
  local textW = width - left - ICON_X - (control and control:GetWidth() + 12 or 0)
  r.head:SetWidth(textW)
  r.head:SetText(head)
  r.text:SetWidth(textW)
  r.text:SetText(text)
  r.head:ClearAllPoints()
  r.head:SetPoint("TOPLEFT", left, -8)
  r.text:ClearAllPoints()
  r.text:SetPoint("TOPLEFT", left, -(8 + r.head:GetStringHeight() + 2))
  local h = 8 + r.head:GetStringHeight() + 2 + r.text:GetStringHeight() + 8
  r.icon:ClearAllPoints()
  r.icon:SetPoint("LEFT", ICON_X, 0)
  r:ClearAllPoints()
  r:SetPoint("TOPLEFT", x, -y)
  r:SetSize(width, h)
  S.Stripe(r, i)
  if control then
    control:SetParent(r)
    control:ClearAllPoints()
    control:SetPoint("RIGHT", -ICON_X, 0)
    control:Show()
  end
  r:Show()
  return y + h
end

local function hideRows(f, from)
  for i = from, #f.rows do f.rows[i]:Hide() end
end

---------------------------------------------------------------------------
-- What's new
---------------------------------------------------------------------------

local news
local function buildNews()
  news = dialog("PurrgeNews", "What's new in Purrge", 460)
  news.version = S.Text(news, 12, C.dim)
  news.version:SetPoint("LEFT", news.title, "RIGHT", 8, 0)
  news.version:SetText(ns.NEWS.version)
  news.toggle = ns.NewsToggle(news, "Show this after updates")
  news.toggle:SetPoint("LEFT", news, "BOTTOMLEFT", PAD, FOOT_H / 2)
  news.ok = S.Button(news, "Got it", function() news:Hide() end, 12)
  news.ok:SetPoint("RIGHT", news, "BOTTOMRIGHT", -PAD, FOOT_H / 2)
  news.guide = S.Button(news, "How to use Purrge", function() ns.OpenGuide() end, 12)
  news.guide:SetPoint("RIGHT", news.ok, "LEFT", -6, 0)
  function news:Draw()
    self.cat:SetVertexColor(unpack(C.accent))
    self.ok:SetOn(true)
    self.toggle:Paint()
    local y = BAR_H + 12
    for i, n in ipairs(ns.NEWS) do
      y = drawRow(self, i, PAD, y, self:GetWidth() - 2 * PAD, MEDIA .. n[1], C.accent, n[2], n[3])
    end
    self:SetHeight(y + 12 + FOOT_H)
  end
  S.OnAccent(function() news:Draw() end)
end

function ns.OpenNews()
  if not news then buildNews() end
  if ns.HideGuide then ns.HideGuide() end
  ns.db.ui.newsSeen = ns.NEWS.version
  news:Draw()
  news:Show()
  news:Raise()
end

---------------------------------------------------------------------------
-- How to use Purrge
---------------------------------------------------------------------------

-- Each page: its name at the left, a heading, a line, then rows. A row's picture is a file in
-- Media, a bag mark ("mark:sell"), or nothing for a setting, whose control is named last.
local PAGES = {
  { "Start here", "Purrge tells you what every item is for", "Open it from the Purrge button on your bags, or from the addon menu on your minimap.", {
    { "Cat", "The Purrge button", "On the corner of your bags. Click it again to close Purrge." },
    { "Mark-question", "Hover any item", "Its tooltip says what Purrge would do with it, and why." },
    { "Cog", "Settings", "The cog at the top right of the Purrge window." },
  } },
  { "Clean up", "Decide what goes", "Items are grouped by what to do with them, each with the reason.", {
    { "List", "Pick a group", "Such as Vendor, Delete or Send to alt." },
    { "Chevron", "Disagree?", "Change any item with the menu on its row." },
    { "Repeat", "It remembers", "When you keep making the same choice for one kind of item, it offers a rule." },
  } },
  { "Heading out", "Plan a trip", "Pick where you're going. Purrge lists what to bring, then your stops in order.", {
    { "Route", "Pick your places", "Then follow the numbered stops here or on your world map." },
    { "Mark-pack", "Pack", "See what to take out of the bank before you leave." },
    { "Mark-bang", "Turn-ins", "A route for the quests you've already finished." },
  } },
  { "Your bags", "Read the marks", "Small marks show what each item is for. They need EllesmereUI Bags.", {
    { "mark:notstarted", "Quest", "Gold always means a quest." },
    { "mark:sell", "Vendor", "Not worth listing on the auction house." },
    { "mark:auction", "Auction house", "Worth more there than at a vendor." },
    { "mark:alt", "Send to alt", "One click adds these to a letter at the mailbox." },
    { "mark:call", "Your call", "Purrge isn't sure, so you decide." },
  } },
  { "Set it up", "Make it yours", "You can change these any time in Settings.", {
    { nil, "Marks on your bags", "The small pictures on the page before this one.", "marks" },
    { nil, "Auction alt", "The character who gets things to sell, for all your characters.", "alt" },
    { nil, "Show what's new after updates", "A short list, once per update.", "news" },
  } },
}

local guide
local function buildGuide()
  local navW = 0
  for _, p in ipairs(PAGES) do navW = math.max(navW, S.Measure(p[1], 13)) end
  navW = navW + 2 * PAD
  guide = dialog("PurrgeGuide", "How to use Purrge", navW + 470)
  guide.page = 1
  guide.nav = {}
  guide.side = guide:CreateTexture(nil, "ARTWORK")
  guide.side:SetColorTexture(unpack(C.line))
  S.ThinW(guide.side)
  guide.side:SetPoint("TOP", guide, "TOPLEFT", navW, -BAR_H)
  guide.side:SetPoint("BOTTOM", guide, "BOTTOMLEFT", navW, FOOT_H)
  for i, p in ipairs(PAGES) do
    local b = CreateFrame("Button", nil, guide)
    b.hl = b:CreateTexture(nil, "BACKGROUND")
    b.hl:SetAllPoints()
    b.edge = b:CreateTexture(nil, "ARTWORK")
    b.edge:SetPoint("TOPLEFT")
    b.edge:SetPoint("BOTTOMLEFT")
    S.ThinW(b.edge, 2)
    b.label = S.Text(b, 13)
    b.label:SetWordWrap(false)
    b.label:SetPoint("LEFT", PAD, 0)
    b.label:SetText(p[1])
    S.OnScale(guide, function(px)
      b:SetPoint("TOPLEFT", px, -(BAR_H + 10 + (i - 1) * 30))
      b:SetSize(navW - px, 30)
    end)
    function b:Paint()
      local on = guide.page == i
      self.hl:SetShown(on or self.hovered or false)
      self.hl:SetColorTexture(unpack(on and C.accentFill or C.hover))
      self.edge:SetShown(on)
      self.edge:SetColorTexture(unpack(C.accent))
      self.label:SetTextColor(unpack(on and C.text or C.grey))
    end
    b:SetScript("OnEnter", function(self) self.hovered = true self:Paint() end)
    b:SetScript("OnLeave", function(self) self.hovered = false self:Paint() end)
    b:SetScript("OnClick", function() guide.page = i guide:Draw() end)
    guide.nav[i] = b
  end
  guide.head = S.Text(guide, 15)
  guide.intro = S.Text(guide, 13, C.grey)
  guide.count = S.Text(guide, 12, C.dim)
  guide.count:SetPoint("LEFT", guide, "BOTTOMLEFT", PAD, FOOT_H / 2)
  guide.next = S.Button(guide, "Next", function()
    if guide.page == #PAGES then guide:Hide() return end
    guide.page = guide.page + 1
    guide:Draw()
  end, 12)
  guide.next:SetPoint("RIGHT", guide, "BOTTOMRIGHT", -PAD, FOOT_H / 2)
  guide.back = S.Button(guide, "Back", function() guide.page = guide.page - 1 guide:Draw() end, 12)
  guide.back:SetPoint("RIGHT", guide.next, "LEFT", -6, 0)

  local controls = {
    marks = ns.SwitchButton(guide, function() return not ns.db.ui.marksOff end, function(on)
      ns.SetMarksShown(on)
      redrawSettings()
    end),
    news = ns.NewsToggle(guide),
    alt = S.Dropdown(guide, function(self) ns.OpenAltPicker(self) end),
  }

  local x, w = navW + PAD + 4, 470 - 2 * PAD - 4
  local function drawPage(p)
    for _, c in pairs(controls) do c:Hide() end
    guide.head:ClearAllPoints()
    guide.head:SetPoint("TOPLEFT", x, -(BAR_H + 16))
    guide.head:SetWidth(w)
    guide.head:SetText(p[2])
    local y = BAR_H + 16 + guide.head:GetStringHeight() + 4
    guide.intro:ClearAllPoints()
    guide.intro:SetPoint("TOPLEFT", x, -y)
    guide.intro:SetWidth(w)
    guide.intro:SetText(p[3])
    y = y + guide.intro:GetStringHeight() + 14
    for i, r in ipairs(p[4]) do
      local tex, color
      local key = r[1] and r[1]:match("^mark:(.+)")
      if key then tex, color = mark(key)
      elseif r[1] then tex, color = MEDIA .. r[1], C.accent end
      y = drawRow(guide, i, x, y, w, tex, color, r[2], r[3], r[4] and controls[r[4]])
    end
    hideRows(guide, #p[4] + 1)
    return y
  end
  function guide:Draw()
    self.cat:SetVertexColor(unpack(C.accent))
    controls.alt:SetValue(ns.db.ui.auctionAlt or "Pick a character")
    controls.marks:Paint()
    controls.news:Paint()
    -- As tall as the longest page, so the buttons stay put while you turn pages.
    local tall = 0
    for _, p in ipairs(PAGES) do tall = math.max(tall, drawPage(p)) end
    drawPage(PAGES[self.page])
    self:SetHeight(tall + 16 + FOOT_H)
    for _, b in ipairs(self.nav) do b:Paint() end
    self.count:SetText(self.page .. " of " .. #PAGES)
    self.back:SetShown(self.page > 1)
    self.next:SetLabel(self.page == #PAGES and "Done" or "Next")
    self.next:SetOn(true)
  end
  S.OnAccent(function() guide:Draw() end)
end

function ns.OpenGuide()
  if not guide then buildGuide() end
  if news then news:Hide() end
  ns.db.ui.guideDue = nil
  guide.page = 1
  guide:Draw()
  guide:Show()
  guide:Raise()
end
function ns.HideGuide() if guide then guide:Hide() end end

-- Something the guide's last page shows was changed.
function ns.GuideChanged()
  if guide and guide:IsShown() then guide:Draw() end
end

---------------------------------------------------------------------------
-- When they open by themselves
---------------------------------------------------------------------------

-- First: whether this is a new install. A new one gets the guide, and no news about versions
-- it never had.
function ns.StartNews(first)
  local ui = ns.db.ui
  if first then ui.guideDue, ui.newsSeen = true, ns.NEWS.version end
end

local waiting
local function openDue()
  if InCombatLockdown() then waiting = true return end
  waiting = nil
  local ui = ns.db.ui
  if ui.guideDue then ns.OpenGuide()
  elseif ui.newsSeen ~= ns.NEWS.version and newsOn() then ns.OpenNews() end
end

-- After login, once the loading screen's rush is over. A fight puts them away until it ends.
local events, hidden = CreateFrame("Frame"), nil
events:RegisterEvent("PLAYER_LOGIN")
events:RegisterEvent("PLAYER_REGEN_DISABLED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
  if event == "PLAYER_LOGIN" then
    C_Timer.After(4, openDue)
  elseif event == "PLAYER_REGEN_DISABLED" then
    hidden = news and news:IsShown() and news or guide and guide:IsShown() and guide or nil
    if hidden then hidden:Hide() end
  else
    if hidden then hidden:Show() hidden = nil end
    if waiting then openDue() end
  end
end)
