-- The Mark picker: a small list under an item's Mark button. Automatic (what the addon
-- picks), every mark, and No mark.

local _, ns = ...
local S = ns.Style
local C = S.colors

local ROW_H, ICON, PAD, GAP = 22, 14, 6, 8
local picker, catcher

-- A label and what the addon would pick, for the Automatic row.
local function autoText(itemID)
  local kind, variant = ns.AutoMark(itemID)
  if not kind then return "no mark" end
  for _, c in ipairs(ns.MARK_CHOICES) do
    if c[1] == kind and c[2] == variant then return c[3]:lower() end
  end
  for _, m in ipairs(ns.MARKS) do
    if m.key == kind then return m.label:lower() end
  end
  return kind
end

local function makeRow(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(ROW_H)
  b.hl = b:CreateTexture(nil, "BACKGROUND")
  b.hl:SetTexture("Interface\\AddOns\\Purrge\\Media\\Round4.tga")
  if b.hl.SetTextureSliceMargins then b.hl:SetTextureSliceMargins(4, 4, 4, 4) end
  b.hl:SetAllPoints()
  b.icon = b:CreateTexture(nil, "OVERLAY")
  b.icon:SetSize(ICON, ICON)
  b.icon:SetPoint("LEFT", PAD, 0)
  b.label = S.Text(b, 12)
  b.label:SetWordWrap(false)
  b.label:SetPoint("LEFT", b.icon, "RIGHT", GAP, 0)
  b.note = S.Text(b, 12, C.dim)
  b.note:SetWordWrap(false)
  b.note:SetJustifyH("RIGHT")
  b.note:SetPoint("RIGHT", -PAD, 0)
  b:SetScript("OnEnter", function(self) self.hover = true self:Paint() end)
  b:SetScript("OnLeave", function(self) self.hover = false self:Paint() end)
  function b:Paint()
    local c = (self.selected or self.hover) and C.hover or { 0, 0, 0, 0 }
    self.hl:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
  end
  return b
end

local function build()
  catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("DIALOG")
  catcher:SetScript("OnClick", function() picker:Hide() end)
  catcher:Hide()

  picker = CreateFrame("Frame", "PurrgeMarkPicker", UIParent)
  picker:SetFrameStrata("DIALOG")
  picker:SetFrameLevel(catcher:GetFrameLevel() + 10)
  picker:EnableMouse(true)
  S.Box(picker, { 0.06, 0.07, 0.08, 0.98 }, C.line)
  picker:SetScript("OnHide", function() catcher:Hide() end)
  tinsert(UISpecialFrames, "PurrgeMarkPicker")
  picker.rows = {}
  picker.seps = {}
  picker:Hide()
end

-- Open the picker under a button for one item.
function ns.OpenMarkPicker(anchor, itemID, itemName)
  if not picker then build() end
  if picker:IsShown() and picker.itemID == itemID then picker:Hide() return end
  picker.itemID = itemID

  local tag = ns.QuestFor(itemID)
  local pick = not tag and ns.MarkPicks()[itemID] or nil
  -- Any other choice ends the quest tag.
  local function setMark(kind, variant)
    if tag then ns.SetQuestFor(itemID, nil) end
    ns.SetMarkPick(itemID, itemName, kind, variant)
  end
  local options = {}
  local autoKind, autoVariant = ns.AutoMark(itemID)
  local autoTex, autoColor
  if autoKind then autoTex, autoColor = ns.MarkLook(autoKind, autoVariant) end
  options[#options + 1] = { label = "Automatic", note = not tag and autoText(itemID) or nil, tex = not tag and autoTex or nil, color = autoColor,
    selected = pick == nil and not tag, run = function() setMark(nil) end }
  options[#options + 1] = { sep = true }
  for _, c in ipairs(ns.MARK_CHOICES) do
    local tex, color = ns.MarkLook(c[1], c[2])
    options[#options + 1] = { label = c[3], tex = tex, color = color,
      selected = pick ~= nil and pick.kind == c[1] and pick.variant == c[2],
      run = function() setMark(c[1], c[2]) end }
  end
  options[#options + 1] = { sep = true }
  local tagTex, tagColor = ns.MarkLook("notstarted")
  options[#options + 1] = { label = "For a quest…", note = tag and tag.q.name or nil, tex = tagTex, color = tagColor,
    selected = tag ~= nil, run = function() ns.OpenQuestPicker(anchor, itemID) end }
  options[#options + 1] = { sep = true }
  options[#options + 1] = { label = "No mark", selected = pick ~= nil and pick.kind == "none",
    run = function() setMark("none") end }

  -- As wide as the longest row, measured.
  local width = 0
  for _, o in ipairs(options) do
    if not o.sep then
      local w = PAD + ICON + GAP + S.Measure(o.label, 12) + PAD
      if o.note then w = w + 16 + S.Measure(o.note, 12) end
      width = math.max(width, w)
    end
  end
  width = math.ceil(width) + 2 * PAD

  local y, r, s = PAD, 0, 0
  for _, o in ipairs(options) do
    if o.sep then
      s = s + 1
      local line = picker.seps[s]
      if not line then
        line = picker:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(unpack(C.line))
        line:SetHeight(1)
        picker.seps[s] = line
      end
      line:ClearAllPoints()
      line:SetPoint("TOPLEFT", PAD, -(y + 3))
      line:SetPoint("TOPRIGHT", -PAD, -(y + 3))
      line:Show()
      y = y + 7
    else
      r = r + 1
      local row = picker.rows[r]
      if not row then row = makeRow(picker) picker.rows[r] = row end
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", PAD, -y)
      row:SetPoint("TOPRIGHT", -PAD, -y)
      row.label:SetText(o.label)
      row.note:SetText(o.note or "")
      if o.tex then
        row.icon:SetTexture(o.tex)
        local c = o.color or { 1, 1, 1 }
        row.icon:SetVertexColor(c[1], c[2], c[3], 1)
        row.icon:Show()
      else
        row.icon:Hide()
      end
      row.selected = o.selected
      row:Paint()
      row:SetScript("OnClick", function() picker:Hide() o.run() end)
      row:Show()
      y = y + ROW_H
    end
  end
  for i = r + 1, #picker.rows do picker.rows[i]:Hide() end
  for i = s + 1, #picker.seps do picker.seps[i]:Hide() end

  picker:SetSize(width, y + PAD)
  picker:ClearAllPoints()
  picker:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
  picker:SetClampedToScreen(true)
  catcher:Show()
  picker:Show()
end

function ns.CloseMarkPicker()
  if picker then picker:Hide() end
end
