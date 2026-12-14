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

S.colors = {
  bg     = { 0.078, 0.094, 0.110, 0.97 },
  panel  = { 0.106, 0.129, 0.149, 1 },
  line   = { 0.173, 0.208, 0.239, 1 },
  text   = { 0.925, 0.902, 0.847, 1 },
  dim    = { 0.616, 0.592, 0.541, 1 },
  gold   = { 0.941, 0.757, 0.294, 1 },
  teal   = { 0.498, 0.820, 0.780, 1 },
  orange = { 1.000, 0.624, 0.180, 1 },
  grey   = { 0.725, 0.706, 0.659, 1 },
  hover  = { 0.150, 0.180, 0.205, 1 },
}
local C = S.colors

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

-- A flat button sized to its label. Pass a color for a filled ("on") look.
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
    self.onColor = color or C.gold
    self:Paint()
  end
  function b:Paint()
    if not self:IsEnabled() and self.plainWhenOff then
      -- A hint, not a button: no box, so it doesn't look clickable.
      S.Box(self, { 0, 0, 0, 0 }, { 0, 0, 0, 0 })
      self.label:SetTextColor(unpack(C.dim))
    elseif not self:IsEnabled() then
      S.Box(self, C.panel, C.line)
      self.label:SetTextColor(C.dim[1], C.dim[2], C.dim[3], 0.6)
    elseif self.on and self.outlineOn then
      S.Box(self, self.hovered and C.hover or C.panel, self.onColor)
      self.label:SetTextColor(unpack(self.onColor))
    elseif self.on then
      S.Box(self, self.onColor, self.onColor)
      self.label:SetTextColor(0.106, 0.078, 0.031, 1)
    else
      S.Box(self, self.hovered and C.hover or C.panel, self.dashed and C.dim or C.line)
      self.label:SetTextColor(unpack(self.textColor or (self.outlineOn and C.dim) or C.text))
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
function S.Flow(buttons, parent, width, x0, y0, gap)
  gap = gap or 4
  local x, y, rowH = x0 or 0, y0 or 0, 0
  for _, b in ipairs(buttons) do
    local w, h = b:GetWidth(), b:GetHeight()
    if x > (x0 or 0) and x + w > width then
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

---------------------------------------------------------------------------
-- A quest line: the quest's name, then dim details. When clickable, the name is gold,
-- the line highlights on hover, and a click opens the quest in your quest log.
---------------------------------------------------------------------------

local function hex(c) return string.format("%02x%02x%02x", c[1] * 255, c[2] * 255, c[3] * 255) end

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
  b.under:SetColorTexture(unpack(C.gold))
  b.under:SetHeight(1)
  b.under:Hide()
  b:SetScript("OnEnter", function(self)
    if not self.clickable then return end
    self.hl:Show()
    self.under:Show()
    GameTooltip:SetOwner(self, "ANCHOR_TOPLEFT")
    GameTooltip:SetText("Open in your quest log", 1, 1, 1)
    GameTooltip:Show()
  end)
  b:SetScript("OnLeave", function(self)
    self.hl:Hide()
    self.under:Hide()
    GameTooltip:Hide()
  end)
  b:SetScript("OnClick", function(self)
    if self.clickable and self.questID then ns.OpenQuest(self.questID) end
  end)
  -- Returns the line's height.
  function b:Set(questID, name, details, clickable, width)
    self.questID, self.clickable = questID, clickable and true or false
    local nameColor = clickable and C.gold or C.dim
    self.text:SetWidth(width)
    local hi = ns.Hi or function(t) return t end
    self.text:SetText(hi("|cff" .. hex(nameColor) .. name .. "|r" .. (details and details ~= "" and (" · " .. details) or "")))
    -- The underline runs under the name only, as far as the first line goes.
    self.under:ClearAllPoints()
    self.under:SetPoint("TOPLEFT", self.text, "TOPLEFT", 0, -14)
    self.under:SetWidth(math.min(S.Measure(name, 12), width))
    self:EnableMouse(self.clickable)
    if not self.clickable then self.hl:Hide() self.under:Hide() end
    local h = math.ceil(self.text:GetStringHeight())
    self:SetSize(width, h)
    self:Show()
    return h
  end
  return b
end
