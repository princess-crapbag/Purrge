-- Style: flat dark panels with one small 4px corner radius on everything.

local _, ns = ...
local S = {}
ns.Style = S

local ROUND = "Interface\\AddOns\\Purrge\\Media\\Round4.tga"
-- A smooth sans, not the game's spiky Friz Quadrata: the font EllesmereUI is set to
-- when it's installed (so Purrge matches the bags), else the game's Arial Narrow.
local FONT
function S.Font()
  if not FONT then
    local ok, path = pcall(function() return EllesmereUI and EllesmereUI.GetFontPath and EllesmereUI.GetFontPath() end)
    FONT = (ok and type(path) == "string" and path ~= "") and path or "Fonts\\ARIALN.TTF"
  end
  return FONT
end

-- Warm black panels with white text. Every color is solid (already blended), because a box
-- paints its border as a full shape behind the fill, so see-through fills would look milky.
S.colors = {
  bg      = { 0.069, 0.058, 0.047, 0.97 },
  panel   = { 0.089, 0.080, 0.072, 1 },    -- buttons and boxes
  menu    = { 0.103, 0.095, 0.088, 1 },    -- menus, inputs, card headings
  hover   = { 0.150, 0.137, 0.125, 1 },
  stripe  = { 0.105, 0.094, 0.083, 1 },    -- the lighter of two alternating rows
  stripe2 = { 0.052, 0.044, 0.036, 1 },    -- the darker one
  line    = { 0.160, 0.150, 0.140, 1 },    -- dividers and the edges of boxes
  border  = { 0.350, 0.335, 0.320, 1 },    -- the edges of things you click
  off     = { 0.267, 0.267, 0.267, 1 },    -- a switch that's off
  text    = { 1.000, 1.000, 1.000, 1 },
  grey    = { 0.780, 0.765, 0.750, 1 },
  dim     = { 0.620, 0.605, 0.590, 1 },
  quest   = { 1.000, 0.820, 0.120, 1 },    -- quests, and only quests
  teal    = { 0.500, 0.820, 0.780, 1 },    -- travel, and sending to an alt
  green   = { 0.300, 0.800, 0.420, 1 },    -- good news
  red     = { 1.000, 0.420, 0.380, 1 },    -- deleting
  orange  = { 1.000, 0.620, 0.180, 1 },    -- warnings
  -- Selected, on, focused. EllesmereUI's accent when it's installed (see below), else this.
  accent     = { 0.863, 0.655, 0.498, 1 },
  accentFill = { 0.196, 0.154, 0.119, 1 }, -- a light wash of it, behind what's selected
  onAccent   = { 0.106, 0.078, 0.031, 1 }, -- text on a solid accent box
}
local C = S.colors

function S.Hex(c)
  return string.format("%02x%02x%02x", math.floor(c[1] * 255 + 0.5), math.floor(c[2] * 255 + 0.5), math.floor(c[3] * 255 + 0.5))
end
-- Some words in a color, for text that mixes colors.
function S.Paint(text, c) return "|cff" .. S.Hex(c) .. text .. "|r" end

---------------------------------------------------------------------------
-- The accent: one color for whatever is selected or on. It follows EllesmereUI's, live,
-- when that's installed. The tables above are changed in place, so everything drawn on a
-- redraw picks it up; things painted once register with S.OnAccent.
---------------------------------------------------------------------------

local onAccent = {}
-- Runs paint now, and again whenever the accent changes.
function S.OnAccent(paint)
  onAccent[#onAccent + 1] = paint
  paint()
end

local function setAccent(r, g, b)
  local a, bg = C.accent, C.bg
  if a[1] == r and a[2] == g and a[3] == b then return false end
  a[1], a[2], a[3] = r, g, b
  for i = 1, 3 do C.accentFill[i] = bg[i] + (a[i] - bg[i]) * 0.16 end
  -- Dark words on a light accent, white on a dark one.
  local light = 0.299 * r + 0.587 * g + 0.114 * b > 0.45
  local on = light and { 0.106, 0.078, 0.031 } or { 1, 1, 1 }
  for i = 1, 3 do C.onAccent[i] = on[i] end
  return true
end

function S.ReadAccent()
  local eui = rawget(_G, "EllesmereUI")
  if type(eui) ~= "table" or type(eui.GetAccentColor) ~= "function" then return end
  local ok, r, g, b = pcall(eui.GetAccentColor)
  if not (ok and type(r) == "number" and type(g) == "number" and type(b) == "number") then return end
  local function unit(v) return math.max(0, math.min(1, v)) end
  if not setAccent(unit(r), unit(g), unit(b)) then return end
  for _, paint in ipairs(onAccent) do pcall(paint) end
  if ns.window and ns.window:IsShown() then pcall(ns.window.Redraw, ns.window) end
end

-- At login: EllesmereUI only knows a class or custom accent by then. It calls back on every
-- change, many times while its color picker is dragged, so repaints wait a moment.
function S.FollowAccent()
  S.ReadAccent()
  C_Timer.After(1, S.ReadAccent)
  local eui = rawget(_G, "EllesmereUI")
  if type(eui) ~= "table" or type(eui.RegAccent) ~= "function" then return end
  local waiting = false
  pcall(eui.RegAccent, { type = "callback", fn = function()
    if waiting then return end
    waiting = true
    C_Timer.After(0.05, function() waiting = false pcall(S.ReadAccent) end)
  end })
end

local function rounded(parent, layer, sub)
  local t = parent:CreateTexture(nil, layer, nil, sub)
  t:SetTexture(ROUND)
  if t.SetTextureSliceMargins then
    t:SetTextureSliceMargins(4, 4, 4, 4)
    if t.SetTextureSliceMode then t:SetTextureSliceMode(Enum.UITextureSliceMode and Enum.UITextureSliceMode.Stretched or 0) end
  end
  return t
end

S.Rounded = rounded -- one rounded texture, for drawing shapes Box doesn't cover

-- A rounded box: a border color behind a fill inset by one pixel.
function S.Box(frame, fill, border)
  if not frame.fbcBorder then
    frame.fbcBorder = rounded(frame, "BACKGROUND", 0)
    frame.fbcBorder:SetAllPoints()
    frame.fbcFill = rounded(frame, "BACKGROUND", 1)
    frame.fbcFill:SetPoint("TOPLEFT", 1, -1)
    frame.fbcFill:SetPoint("BOTTOMRIGHT", -1, 1)
  end
  fill, border = fill or C.panel, border or C.line
  frame.fbcBorder:SetVertexColor(unpack(border))
  frame.fbcFill:SetVertexColor(unpack(fill))
end

function S.Text(parent, size, color, layer)
  local fs = parent:CreateFontString(nil, layer or "OVERLAY")
  fs:SetFont(S.Font(), size or 13, "")
  fs:SetSpacing(2) -- room between wrapped lines
  fs:SetTextColor(unpack(color or C.text))
  fs:SetJustifyH("LEFT")
  fs:SetJustifyV("TOP")
  fs:SetWordWrap(true)
  return fs
end

-- How wide a string draws, for sizing buttons to their words (never guessed).
local measure
function S.Measure(text, size)
  if not measure then
    measure = UIParent:CreateFontString(nil, "OVERLAY")
    measure:Hide()
  end
  measure:SetFont(S.Font(), size or 13, "")
  measure:SetText(text)
  local width = measure.GetUnboundedStringWidth and measure:GetUnboundedStringWidth() or measure:GetStringWidth()
  return math.ceil(width)
end

local NONE = { 0, 0, 0, 0 }

-- A flat button sized to its label.
function S.Button(parent, label, onClick, size)
  local b = CreateFrame("Button", nil, parent)
  b.label = S.Text(b, size or 13)
  b.label:SetPoint("CENTER")
  b.label:SetWordWrap(false)
  b.size = size or 13
  function b:SetLabel(text)
    self.label:SetText(text)
    self:SetSize(S.Measure(text, self.size) + 20, self.size + 13)
  end
  function b:SetOn(on, color)
    self.on = on
    self.onColor = color
    self:Paint()
  end
  -- On is the accent's edge over a light wash of it, with white words. b.bare has no box
  -- until you point at it, for the quieter buttons beside a main one.
  function b:Paint()
    local t = self.label
    if not self:IsEnabled() and self.plainWhenOff then
      -- A hint, not a button: no box, so it doesn't look clickable.
      S.Box(self, NONE, NONE)
      t:SetTextColor(unpack(C.dim))
    elseif not self:IsEnabled() then
      S.Box(self, C.panel, C.line)
      t:SetTextColor(C.dim[1], C.dim[2], C.dim[3], 0.7)
    elseif self.on then
      S.Box(self, self.hovered and C.hover or C.accentFill, self.onColor or C.accent)
      t:SetTextColor(unpack(self.onText or C.text))
    elseif self.bare then
      local lit = self.hovered or self.rowHovered
      S.Box(self, lit and C.panel or NONE, lit and C.border or NONE)
      t:SetTextColor(unpack(self.textColor or (lit and C.text) or C.dim))
    else
      S.Box(self, self.hovered and C.hover or C.panel, C.border)
      t:SetTextColor(unpack(self.textColor or C.text))
    end
  end
  b:SetScript("OnEnter", function(self)
    self.hovered = true
    self:Paint()
    if self.tip then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end
  end)
  b:SetScript("OnLeave", function(self)
    self.hovered = false
    self:Paint()
    if self.tip then GameTooltip:Hide() end
  end)
  b:SetScript("OnEnable", function(self) self:Paint() end)
  b:SetScript("OnDisable", function(self) self:Paint() end)
  if onClick then b:SetScript("OnClick", onClick) end
  b:SetLabel(label)
  b:Paint()
  return b
end

-- Lay buttons left to right, wrapping at width. Returns the height used.
-- b.withNext: a label, which never ends a line without the button after it.
function S.Flow(buttons, parent, width, x0, y0, gap)
  gap = gap or 4
  local x, y, rowH = x0 or 0, y0 or 0, 0
  for i, b in ipairs(buttons) do
    local w, h = b:GetWidth(), b:GetHeight()
    local need = b.withNext and buttons[i + 1] and w + gap + buttons[i + 1]:GetWidth() or w
    if x > (x0 or 0) and x + need > width then
      x = x0 or 0
      y = y + rowH + gap
      rowH = 0
    end
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", parent, "TOPLEFT", x, -y)
    b:Show()
    x = x + w + gap
    rowH = math.max(rowH, h)
  end
  return y + rowH - (y0 or 0)
end

-- Item quality color.
function S.QualityColor(quality)
  local c = ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality or 1]
  if c then return { c.r, c.g, c.b, 1 } end
  return C.text
end

-- The same for item names, which are small words on black: rare and epic lightened so they
-- read. Borders keep the game's own color.
function S.QualityText(quality)
  if quality == 3 then return { 0.29, 0.61, 0.95, 1 } end
  if quality == 4 then return { 0.76, 0.45, 0.96, 1 } end
  return S.QualityColor(quality)
end

---------------------------------------------------------------------------
-- Tabs, switches, headings and rows, shared by every page
---------------------------------------------------------------------------

-- A tab: plain words, white with an accent line under them when it's the one you're on.
-- thick: the line's height. Its height is the row's, so the line sits on the row's divider.
function S.Tab(parent, label, onClick, size, height, thick)
  local b = CreateFrame("Button", nil, parent)
  b.size = size
  b.label = S.Text(b, size)
  b.label:SetWordWrap(false)
  b.label:SetPoint("LEFT", 0, 0)
  b.under = b:CreateTexture(nil, "OVERLAY")
  b.under:SetPoint("BOTTOMLEFT")
  b.under:SetPoint("BOTTOMRIGHT")
  b.under:SetHeight(thick)
  function b:SetLabel(text)
    self.label:SetText(text)
    self:SetSize(S.Measure(text, self.size), height)
  end
  function b:Paint()
    self.label:SetTextColor(unpack(self.on and C.text or self.hovered and C.grey or C.dim))
    self.under:SetColorTexture(unpack(C.accent))
    self.under:SetShown(self.on == true)
  end
  function b:SetOn(on) self.on = on and true or false self:Paint() end
  b:SetScript("OnEnter", function(self) self.hovered = true self:Paint() end)
  b:SetScript("OnLeave", function(self) self.hovered = false self:Paint() end)
  b:SetScript("OnClick", onClick)
  b:SetLabel(label)
  b:Paint()
  return b
end

-- A row of tabs inside a page. defs: { { key, label }, ... }. Returns the height it took.
local SUB_H = 28
function S.SubTabs(page, defs, picked, width, onPick)
  local f = page.subTabs
  if not f then
    f = CreateFrame("Frame", nil, page)
    f.line = f:CreateTexture(nil, "ARTWORK")
    f.line:SetColorTexture(unpack(C.line))
    f.line:SetHeight(1)
    f.line:SetPoint("BOTTOMLEFT")
    f.line:SetPoint("BOTTOMRIGHT")
    f.tabs = {}
    page.subTabs = f
  end
  f:ClearAllPoints()
  f:SetPoint("TOPLEFT")
  f:SetSize(width, SUB_H)
  local x = 0
  for i, def in ipairs(defs) do
    local b = f.tabs[i]
    if not b then
      b = S.Tab(f, "", function(self) f.onPick(self.key) end, 13, SUB_H, 1)
      f.tabs[i] = b
    end
    b.key = def[1]
    b:SetLabel(def[2])
    b:SetOn(def[1] == picked)
    b:ClearAllPoints()
    b:SetPoint("TOPLEFT", x, 0)
    x = x + b:GetWidth() + 18
  end
  f.onPick = onPick
  f:Show()
  return SUB_H + 12
end

-- An on/off switch, square like everything else. It only shows the state: the row it sits
-- in takes the click, so nothing toggles twice.
S.SWITCH_W, S.SWITCH_H = 34, 16
function S.Switch(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(S.SWITCH_W, S.SWITCH_H)
  f.track = rounded(f, "ARTWORK", 0)
  f.track:SetAllPoints()
  f.knob = rounded(f, "ARTWORK", 1)
  f.knob:SetSize(12, 12)
  f.knob:SetVertexColor(1, 1, 1, 1)
  function f:SetOn(on)
    self.on = on and true or false
    self.track:SetVertexColor(unpack(self.on and C.accent or C.off))
    self.knob:SetAlpha(self.on and 1 or 0.65)
    self.knob:ClearAllPoints()
    self.knob:SetPoint(self.on and "RIGHT" or "LEFT", self.on and -2 or 2, 0)
  end
  f:SetOn(false)
  return f
end

-- A small capitals heading over a group of rows.
function S.Section(parent, text)
  local fs = S.Text(parent, 11, C.dim)
  fs:SetWordWrap(false)
  if text then fs:SetText(text:upper()) end
  return fs
end

-- Alternating row backgrounds: i is the row's place in its list, lit while hovered.
function S.Stripe(row, i, lit)
  if not row.stripe then
    row.stripe = row:CreateTexture(nil, "BACKGROUND", nil, -1)
    row.stripe:SetAllPoints()
  end
  row.stripeAt = i or row.stripeAt
  row.stripe:SetColorTexture(unpack(lit and C.hover or row.stripeAt % 2 == 1 and C.stripe or C.stripe2))
end

-- The small arrow that points down, on anything that opens a list.
function S.Chevron(parent)
  local t = parent:CreateTexture(nil, "OVERLAY")
  t:SetTexture("Interface\\AddOns\\Purrge\\Media\\Chevron")
  t:SetSize(10, 10)
  t:SetVertexColor(unpack(C.dim))
  return t
end

-- A button that opens a list: its value at the left, the arrow at the right. width: how
-- wide to be; leave it out to fit the words.
function S.Dropdown(parent, onClick)
  local b = S.Button(parent, "", onClick, 12)
  b.chev = S.Chevron(b)
  b.chev:SetPoint("RIGHT", -8, 0)
  function b:SetValue(text, width)
    self:SetLabel(text)
    self.label:ClearAllPoints()
    self.label:SetPoint("LEFT", 10, 0)
    self:SetWidth(width or (10 + S.Measure(text, 12) + 6 + 10 + 8))
  end
  return b
end

---------------------------------------------------------------------------
-- A strip of toggles attached to the top right of another window (your bags, your bank).
-- It's a child of that window, so it moves, scales, layers and hides with it. What's on
-- has accent words and a line under them.
---------------------------------------------------------------------------

local STRIP_H = 24
function S.Strip()
  local f = CreateFrame("Frame", nil, UIParent)
  S.Box(f, { C.bg[1], C.bg[2], C.bg[3], 1 }, C.border)
  f.segs = {}
  -- mover: a button left of the strip, for the action a toggle leads to. It comes and goes
  -- without moving the toggles.
  function f:AddMover(onClick)
    self.mover = S.Button(self, "", onClick, 12)
    self.mover:SetPoint("RIGHT", self, "LEFT", -6, 0)
    self.mover:SetOn(true)
    self.mover:Hide()
    return self.mover
  end
  function f:Add(onClick)
    local b = CreateFrame("Button", nil, self)
    b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    b.label = S.Text(b, 12)
    b.label:SetWordWrap(false)
    b.label:SetPoint("CENTER")
    b.under = b:CreateTexture(nil, "OVERLAY")
    b.under:SetPoint("BOTTOMLEFT")
    b.under:SetPoint("BOTTOMRIGHT")
    b.under:SetHeight(2)
    b.sep = b:CreateTexture(nil, "ARTWORK")
    b.sep:SetColorTexture(unpack(C.border))
    b.sep:SetWidth(1)
    b.sep:SetPoint("TOPLEFT")
    b.sep:SetPoint("BOTTOMLEFT")
    function b:SetLabel(text)
      if self.words == text then return end
      self.words = text
      self.label:SetText(text)
      self:SetSize(S.Measure(text, 12) + 24, STRIP_H - 2)
      f:Layout()
    end
    function b:Paint()
      self.label:SetTextColor(unpack(self.on and C.accent or self.hovered and C.text or C.grey))
      self.under:SetColorTexture(unpack(C.accent))
      self.under:SetShown(self.on == true)
    end
    function b:SetOn(on) self.on = on and true or false self:Paint() end
    b:SetScript("OnEnter", function(self)
      self.hovered = true
      self:Paint()
      if self.tip then
        GameTooltip:SetOwner(self, "ANCHOR_TOP")
        GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
        GameTooltip:Show()
      end
    end)
    b:SetScript("OnLeave", function(self) self.hovered = false self:Paint() GameTooltip:Hide() end)
    b:SetScript("OnClick", onClick)
    S.OnAccent(function() b:Paint() end)
    self.segs[#self.segs + 1] = b
    return b
  end
  function f:Layout()
    local x = 1
    for _, b in ipairs(self.segs) do
      if b:IsShown() then
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", x, -1)
        b.sep:SetShown(x > 1)
        x = x + b:GetWidth()
      end
    end
    self:SetSize(x + 1, STRIP_H)
  end
  -- Above the window, or below it when the top of the screen is in the way.
  function f:Place(host)
    self:SetParent(host)
    self:SetFrameStrata(host:GetFrameStrata() or "MEDIUM")
    self:SetFrameLevel((host:GetFrameLevel() or 1) + 30)
    self:ClearAllPoints()
    local top, screen = host:GetTop(), UIParent:GetHeight() * UIParent:GetEffectiveScale()
    if top and (top + STRIP_H) * host:GetEffectiveScale() > screen then
      self:SetPoint("TOPRIGHT", host, "BOTTOMRIGHT", 0, 0)
    else
      self:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, 0)
    end
    self:Show()
    self:Layout()
  end
  return f
end

---------------------------------------------------------------------------
-- A quest line: the quest's name, then dim details. When clickable, the name is gold,
-- the line highlights on hover, and a click opens the quest in your quest log.
---------------------------------------------------------------------------

function S.QuestLine(parent)
  local b = CreateFrame("Button", nil, parent)
  b.hl = b:CreateTexture(nil, "BACKGROUND")
  b.hl:SetTexture("Interface\\AddOns\\Purrge\\Media\\Round4.tga")
  if b.hl.SetTextureSliceMargins then b.hl:SetTextureSliceMargins(4, 4, 4, 4) end
  b.hl:SetVertexColor(unpack(C.hover))
  b.hl:SetPoint("TOPLEFT", -6, 2)
  b.hl:SetPoint("BOTTOMRIGHT", 6, -2)
  b.hl:Hide()
  b.text = S.Text(b, 12, C.dim)
  b.text:SetPoint("TOPLEFT")
  b.under = b:CreateTexture(nil, "OVERLAY")
  b.under:SetColorTexture(unpack(C.quest))
  b.under:SetHeight(1)
  b.under:Hide()
  -- b.onToggle: set before Set, for a line that stands for several quests and opens on a click.
  b:SetScript("OnEnter", function(self)
    if not (self.clickable or self.onToggle) then return end
    self.hl:Show()
    self.under:SetShown(self.clickable)
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:SetText(self.onToggle and "Click to show or hide each quest" or "Open in your quest log", 1, 1, 1)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self)
    self.hl:Hide()
    self.under:Hide()
    GameTooltip:Hide()
  end)
  b:SetScript("OnClick", function(self)
    if self.onToggle then self.onToggle()
    elseif self.clickable and self.questID then ns.OpenQuest(self.questID) end
  end)
  -- Returns the line's height.
  function b:Set(questID, name, details, clickable, width)
    self.questID, self.clickable = questID, clickable and true or false
    local nameColor = clickable and C.quest or C.grey
    self.text:SetWidth(width)
    local hi = ns.Hi or function(t) return t end
    self.text:SetText(hi("|cff" .. S.Hex(nameColor) .. name .. "|r" .. (details and details ~= "" and (" · " .. details) or "")))
    -- The underline runs under the name only, as far as the first line goes.
    self.under:ClearAllPoints()
    self.under:SetPoint("TOPLEFT", self.text, "TOPLEFT", 0, -14)
    self.under:SetWidth(math.min(S.Measure(name, 12), width))
    self:EnableMouse(self.clickable or self.onToggle ~= nil)
    if not self:IsMouseOver() then self.hl:Hide() self.under:Hide() end
    local h = math.ceil(self.text:GetStringHeight())
    self:SetSize(width, h)
    self:Show()
    return h
  end
  return b
end
