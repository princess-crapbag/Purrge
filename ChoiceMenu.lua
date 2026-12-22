-- The choice button on each item row, and the menu under it: what happens to the item,
-- on all your characters. One button does it all: the choice sorts the item in Clean up,
-- sets its bag mark and decides what the mail button adds.

local _, ns = ...
local S = ns.Style
local C = S.colors

local M = "Interface\\AddOns\\Purrge\\Media\\Mark-"
local ROW_H, ICON, PAD, GAP = 24, 14, 6, 8
local INDENT, HEAD_H = 12, 24 -- rows run edge to edge; their words start this far in

---------------------------------------------------------------------------
-- The button
---------------------------------------------------------------------------

-- What the button says for each verdict, and its mark.
local SHORT = {
  DELETE = "Delete", VENDOR = "Vendor", AUCTION = "Auction", ALT = "Send to alt",
  OPTIONAL = "Optional", CHECK = "Decide", CALL = "Decide", KEPT = "Keep", KEEP = "Keep",
}
-- The mark that goes with each verdict.
local LOOK = {
  DELETE = "delete", VENDOR = "sell", AUCTION = "auction", ALT = "alt",
  OPTIONAL = "keep", CHECK = "call", CALL = "call", KEPT = "keep", KEEP = "keep",
}
ns.CHOICE_LOOK = LOOK

local BTN_ICON, BTN_PAD, CHEV = 12, 9, 10
local fixed
-- One width for every choice button, from the longest word it can say, measured.
function ns.ChoiceButtonWidth()
  if not fixed then
    local w = 0
    for _, text in pairs(SHORT) do w = math.max(w, S.Measure(text, 12)) end
    fixed = BTN_PAD + BTN_ICON + 6 + w + 8 + CHEV + BTN_PAD
  end
  return fixed
end

function ns.ChoiceButton(parent)
  local b = S.Button(parent, "", function(self) ns.OpenChoiceMenu(self, self.itemID, self.itemName) end, 12)
  b.icon = b:CreateTexture(nil, "OVERLAY")
  b.icon:SetSize(BTN_ICON, BTN_ICON)
  b.icon:SetPoint("LEFT", BTN_PAD, 0)
  b.label:ClearAllPoints()
  b.label:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
  b.chev = S.Chevron(b)
  b.chev:SetPoint("RIGHT", -BTN_PAD, 0)
  b:SetWidth(ns.ChoiceButtonWidth())
  return b
end

-- Paint the button for an item and its verdict.
function ns.PaintChoice(b, itemID, itemName, v)
  b.itemID, b.itemName = itemID, itemName
  local key = v and v.key or "KEEP"
  b:SetLabel(SHORT[key] or "Decide")
  b:SetWidth(ns.ChoiceButtonWidth())
  local tex, color = ns.MarkLook(LOOK[key] or "call")
  color = color or { 1, 1, 1 }
  b.icon:SetTexture(tex)
  b.icon:SetVertexColor(color[1], color[2], color[3], 1)
  local from = v and v.choice and v.choice.source
  b:Paint()
  b.tip = (from == "you" and "Your choice. " or from == "rule" and "From your rule. "
    or from == "seen" and "From what you did last time. " or "Purrge's pick. ")
    .. "Click to choose what happens to it, on all your characters."
end

---------------------------------------------------------------------------
-- The menu
---------------------------------------------------------------------------

local menu, catcher

local function makeRow(parent)
  local b = CreateFrame("Button", nil, parent)
  b:SetHeight(ROW_H)
  b.hl = b:CreateTexture(nil, "BACKGROUND", nil, 2)
  b.hl:SetAllPoints()
  -- What's picked has the accent's edge at its left.
  b.edge = b:CreateTexture(nil, "ARTWORK")
  b.edge:SetPoint("TOPLEFT")
  b.edge:SetPoint("BOTTOMLEFT")
  S.ThinW(b.edge, 2)
  b.icon = b:CreateTexture(nil, "OVERLAY")
  b.icon:SetSize(ICON, ICON)
  b.icon:SetPoint("LEFT", INDENT, 0)
  b.label = S.Text(b, 12)
  b.label:SetWordWrap(false)
  b.note = S.Text(b, 12, C.dim)
  b.note:SetWordWrap(false)
  b.note:SetJustifyH("RIGHT")
  b.note:SetPoint("RIGHT", -INDENT, 0)
  b:SetScript("OnEnter", function(self) self.hover = true self:Paint() end)
  b:SetScript("OnLeave", function(self) self.hover = false self:Paint() end)
  function b:Paint()
    self.hl:SetShown(self.selected or self.hover or false)
    self.hl:SetColorTexture(unpack(self.hover and C.hover or C.accentFill))
    self.edge:SetShown(self.selected or false)
    self.edge:SetColorTexture(unpack(C.accent))
    self.label:SetTextColor(unpack(self.textColor or self.selected and C.accent or C.text))
  end
  return b
end

local function build()
  catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("DIALOG")
  catcher:SetScript("OnClick", function() menu:Hide() end)
  catcher:Hide()

  menu = CreateFrame("Frame", "PurrgeChoiceMenu", UIParent)
  menu:SetFrameStrata("DIALOG")
  menu:SetFrameLevel(catcher:GetFrameLevel() + 10)
  menu:EnableMouse(true)
  S.Box(menu, C.menu, C.border)
  menu:SetScript("OnHide", function() catcher:Hide() end)
  tinsert(UISpecialFrames, "PurrgeChoiceMenu")
  menu.rows = {}
  menu.seps = {}
  menu.heads = {}
  menu:Hide()
end

-- What Purrge would say without you, for the first row.
local function autoNote(itemID, v)
  local f = ns.RuleFamily(itemID)
  local rule = f and ns.Rules()[f.key]
  if rule then return "your rule: " .. ns.LowerFirst(ns.ChoiceLabel(rule.kind)) end
  local def = v and ns.VERDICT[v.autoKey or v.key]
  return def and def.label:lower() or nil
end

-- The options for one item, in order; exposed so the tests can read them.
function ns.ChoiceOptions(anchor, itemID, itemName)
  local v = ns.Verdict(itemID)
  local yours, mark = ns.YourChoice(itemID)
  local tag = ns.QuestFor(itemID)
  local noted = mark and (mark.note or (mark.tags and #mark.tags > 0)) and true or false
  local function choose(kind) ns.Choose(itemID, itemName, kind) end

  local options = {}
  options[#options + 1] = { label = "Let Purrge decide", note = autoNote(itemID, v),
    selected = yours == nil and not tag, run = function() choose(nil) end }
  options[#options + 1] = { sep = true }
  options[#options + 1] = { head = "ON ALL YOUR CHARACTERS" }
  for _, kind in ipairs({ "delete", "sell", "auction", "alt", "keep" }) do
    local tex, color = ns.MarkLook(kind)
    options[#options + 1] = { label = kind == "delete" and "Mark to delete" or ns.ChoiceLabel(kind), tex = tex, color = color,
      note = kind == "delete" and "nothing deleted yet" or nil,
      selected = yours == kind and not (kind == "keep" and noted), run = function() choose(kind) end }
  end
  local tex, color = ns.MarkLook("keep")
  options[#options + 1] = { label = "Keep, with a note or tag…", tex = tex, color = color,
    note = noted and (mark.note and "noted" or "tagged") or nil, selected = noted,
    run = function() ns.KeepDialog(itemID, itemName) end }
  local qtex, qcolor = ns.MarkLook("notstarted")
  options[#options + 1] = { label = "For a quest…", note = tag and tag.q.name or nil, tex = qtex, color = qcolor,
    selected = tag ~= nil, run = function() ns.OpenQuestPicker(anchor, itemID) end }
  -- Skip for good, for the war effort and other repeatable turn-ins this item is for.
  local warN, other = 0, nil
  for _, r in ipairs(ns.Quests.ForItem(itemID)) do
    if ns.IsWarEffort(r.q) then warN = warN + 1
    elseif not other and ns.CanSkipForGood(r.q) and ns.Quests.Status(r.q) ~= "log" then other = r.q end
  end
  if warN > 0 then
    options[#options + 1] = { label = "Skip the war effort for good", note = #ns.WarEffortQuests() .. " quests",
      tex = M .. "x", color = C.dim, run = function() ns.SkipWarEffortForGood() end }
  end
  if other then
    options[#options + 1] = { label = "Skip " .. other.name .. " for good", tex = M .. "x", color = C.dim,
      run = function() ns.SkipForGood(other) end }
  end
  local held = ns.Holdings()[itemID]
  if held and held.bags then
    options[#options + 1] = { sep = true }
    options[#options + 1] = { head = "RIGHT NOW" }
    options[#options + 1] = { label = "Delete it now…", note = "asks first", textColor = C.red, run = function() ns.ConfirmDelete(itemID) end }
  end
  return options
end

-- Where the words start: after the icon column, when any option has an icon.
local function labelX(options)
  for _, o in ipairs(options) do if o.tex then return INDENT + ICON + GAP end end
  return INDENT
end

-- The menu's width for its options, measured.
function ns.ChoiceMenuWidth(options)
  local width, x = 0, labelX(options)
  for _, o in ipairs(options) do
    if o.head then
      width = math.max(width, 2 * INDENT + S.Measure(o.head, 11))
    elseif not o.sep then
      local w = x + S.Measure(o.label, 12) + INDENT
      if o.note then w = w + 20 + S.Measure(o.note, 12) end
      width = math.max(width, w)
    end
  end
  return math.ceil(width) + 2
end

-- Open the menu under a button for one item.
function ns.OpenChoiceMenu(anchor, itemID, itemName)
  ns.OpenMenu(anchor, itemID, ns.ChoiceOptions(anchor, itemID, itemName))
end

-- Any small menu of options under a button; key: a click on the same thing closes it.
function ns.OpenMenu(anchor, key, options)
  if not menu then build() end
  if menu:IsShown() and menu.itemID == key then menu:Hide() return end
  menu.itemID = key
  local width = ns.ChoiceMenuWidth(options)

  local y, r, s, h = PAD, 0, 0, 0
  local px = S.Px(menu)
  for _, o in ipairs(options) do
    if o.sep then
      s = s + 1
      local line = menu.seps[s]
      if not line then
        line = menu:CreateTexture(nil, "ARTWORK")
        line:SetColorTexture(unpack(C.line))
        S.ThinH(line)
        menu.seps[s] = line
      end
      line:ClearAllPoints()
      line:SetPoint("TOPLEFT", px, -(y + 4))
      line:SetPoint("TOPRIGHT", -px, -(y + 4))
      line:Show()
      y = y + 9
    elseif o.head then
      h = h + 1
      local head = menu.heads[h] or S.Section(menu)
      menu.heads[h] = head
      head:SetText(o.head)
      head:ClearAllPoints()
      head:SetPoint("TOPLEFT", INDENT, -(y + 6))
      head:Show()
      y = y + HEAD_H
    else
      r = r + 1
      local row = menu.rows[r]
      if not row then row = makeRow(menu) menu.rows[r] = row end
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", px, -y)
      row:SetPoint("TOPRIGHT", -px, -y)
      row.label:SetPoint("LEFT", labelX(options), 0)
      row.label:SetText(o.label)
      row.textColor = o.textColor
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
      row:SetScript("OnClick", function() menu:Hide() o.run() end)
      row:Show()
      y = y + ROW_H
    end
  end
  for i = r + 1, #menu.rows do menu.rows[i]:Hide() end
  for i = s + 1, #menu.seps do menu.seps[i]:Hide() end
  for i = h + 1, #menu.heads do menu.heads[i]:Hide() end

  menu:SetSize(width, y + PAD)
  menu:ClearAllPoints()
  menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
  menu:SetClampedToScreen(true)
  catcher:Show()
  menu:Show()
end

function ns.CloseChoiceMenu()
  if menu then menu:Hide() end
end
