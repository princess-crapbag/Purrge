-- Bank tab: what was in your bank the last time you opened it, so you can look from
-- anywhere. Grouped by kind, with Purrge's verdict; other characters' banks too.

local _, ns = ...
local S = ns.Style
local C = S.colors

local tab = { label = "Bank" }
ns.AddTab(tab)

-- Kinds of item, in the order they're listed. Anything else goes last, as Other.
local KINDS = {
  { 12, "Quest items" }, { 7, "Trade goods" }, { 0, "Consumables" }, { 4, "Armor" },
  { 2, "Weapons" }, { 9, "Recipes" }, { 5, "Reagents" }, { 13, "Keys" },
  { 1, "Bags" }, { 15, "Miscellaneous" },
}
local KIND_ORDER = {}
for i, k in ipairs(KINDS) do KIND_ORDER[k[1]] = i end

local ROW_H, MARK_ROW_H, ICON = 22, 29, 16 -- taller when rows have a Mark button
local whose -- the character shown; nil is the one you're playing
local menu, catcher

local function fmtTime(t)
  return ns.ExactTime and ns.ExactTime(t) or date("%b %d", t)
end

-- Characters with a saved bank, yours first, then by name.
local function charsWithBank()
  local me, out = ns.CharName(), {}
  for name, char in pairs(ns.db.chars) do
    if char.bankTime and char.bank and next(char.bank) then out[#out + 1] = name end
  end
  table.sort(out, function(a, b)
    if (a == me) ~= (b == me) then return a == me end
    return a < b
  end)
  return out
end

local function openMenu(anchor)
  if not menu then
    catcher = CreateFrame("Button", nil, UIParent)
    catcher:SetAllPoints(UIParent)
    catcher:SetFrameStrata("DIALOG")
    catcher:SetScript("OnClick", function() menu:Hide() end)
    menu = CreateFrame("Frame", "PurrgeBankPicker", UIParent)
    menu:SetFrameStrata("DIALOG")
    menu:SetFrameLevel(catcher:GetFrameLevel() + 10)
    menu:EnableMouse(true)
    S.Box(menu, { 0.06, 0.07, 0.08, 0.98 }, C.line)
    menu:SetScript("OnHide", function() catcher:Hide() end)
    tinsert(UISpecialFrames, "PurrgeBankPicker")
    menu.rows = {}
    menu:Hide() -- a new frame starts out shown; the first click should open it
  end
  if menu:IsShown() then menu:Hide() return end
  local names, me = charsWithBank(), ns.CharName()
  if not ns.db.chars[me].bankTime then table.insert(names, 1, me) end
  local w = anchor:GetWidth()
  for _, name in ipairs(names) do
    local t = ns.db.chars[name].bankTime
    w = math.max(w, 10 + S.Measure(name, 12) + 16 + S.Measure(t and fmtTime(t) or "not saved yet", 12) + 10)
  end
  local y = 4
  for i, name in ipairs(names) do
    local r = menu.rows[i]
    if not r then
      r = CreateFrame("Button", nil, menu)
      r:SetHeight(22)
      r.hl = S.Rounded(r, "BACKGROUND")
      r.hl:SetAllPoints()
      r.hl:SetVertexColor(unpack(C.hover))
      r.hl:Hide()
      r.name = S.Text(r, 12)
      r.name:SetPoint("LEFT", 10, 0)
      r.note = S.Text(r, 12, C.dim)
      r.note:SetPoint("RIGHT", -10, 0)
      r:SetScript("OnEnter", function(self) self.hl:Show() end)
      r:SetScript("OnLeave", function(self) self.hl:Hide() end)
      r:SetScript("OnClick", function(self)
        whose = self.value ~= ns.CharName() and self.value or nil
        menu:Hide()
        ns.window:Redraw()
      end)
      menu.rows[i] = r
    end
    local t = ns.db.chars[name].bankTime
    local picked = name == (whose or me)
    r.value = name
    r.name:SetText(name)
    r.name:SetTextColor(unpack(picked and C.gold or C.text))
    r.note:SetText(t and fmtTime(t) or "not saved yet")
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 1, -y)
    r:SetWidth(w - 2)
    r:Show()
    y = y + 22
  end
  for i = #names + 1, #menu.rows do menu.rows[i]:Hide() end
  menu:SetSize(w, y + 4)
  menu:ClearAllPoints()
  menu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
  catcher:Show()
  menu:Show()
end

-- Mark, as in Clean up: the bag mark, or the quest it's for.
local function markButton(parent)
  local m = S.Button(parent, "Mark", function(self) ns.OpenMarkPicker(self, self.itemID, self.itemName) end, 12)
  m.tip = "Pick the mark this item shows in your bags, on all your characters, or the quest this character needs it for."
  m.icon = m:CreateTexture(nil, "OVERLAY")
  m.icon:SetSize(12, 12)
  m.icon:SetPoint("LEFT", 10, 0)
  m.label:ClearAllPoints()
  m.label:SetPoint("LEFT", m.icon, "RIGHT", 6, 0)
  m:SetWidth(10 + 12 + 6 + S.Measure("Mark", 12) + 10)
  return m
end

local function paintMark(m, itemID, itemName)
  m.itemID, m.itemName = itemID, itemName
  local _, tex, color = ns.MarkForItem(itemID)
  m.icon:SetShown(tex ~= nil)
  if tex then
    local c = color or { 1, 1, 1 }
    m.icon:SetTexture(tex)
    m.icon:SetVertexColor(c[1], c[2], c[3], 1)
  end
end

local function row(page, i)
  page.bankRows = page.bankRows or {}
  local r = page.bankRows[i]
  if r then return r end
  r = CreateFrame("Button", nil, page)
  r.hl = S.Rounded(r, "BACKGROUND")
  r.hl:SetPoint("TOPLEFT", -6, 0)
  r.hl:SetPoint("BOTTOMRIGHT", 6, 0)
  r.hl:SetVertexColor(unpack(C.hover))
  r.hl:Hide()
  r.icon = r:CreateTexture(nil, "ARTWORK")
  r.icon:SetSize(ICON, ICON)
  r.icon:SetPoint("LEFT")
  r.name = S.Text(r, 13)
  r.name:SetWordWrap(false)
  r.count = S.Text(r, 12, C.dim)
  r.count:SetJustifyH("RIGHT")
  r.verdict = S.Text(r, 12)
  r.verdict:SetWordWrap(false)
  r.verdict:SetJustifyH("RIGHT")
  r:SetScript("OnEnter", function(self)
    self.hl:Show()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function(self)
    self.hl:Hide()
    GameTooltip:Hide()
  end)
  r.mark = markButton(r)
  r.mark:SetPoint("RIGHT")
  page.bankRows[i] = r
  return r
end

local function kindHead(page, i)
  page.bankHeads = page.bankHeads or {}
  local h = page.bankHeads[i]
  if not h then
    h = CreateFrame("Frame", nil, page)
    h.text = S.Text(h, 13, C.grey)
    h.text:SetPoint("BOTTOMLEFT", 0, 4)
    h.line = h:CreateTexture(nil, "ARTWORK")
    h.line:SetColorTexture(unpack(C.line))
    h.line:SetHeight(1)
    h.line:SetPoint("BOTTOMLEFT")
    h.line:SetPoint("BOTTOMRIGHT")
    page.bankHeads[i] = h
  end
  return h
end

---------------------------------------------------------------------------
-- Gear in your own bank, checked against what you wear: a bar that shows the split,
-- then a card for each thing to do, each piece beside the one you wear in that slot.
---------------------------------------------------------------------------

local GICON, PAD, HEAD_H = 28, 10, 30
local CARD_FILL = { 0.102, 0.122, 0.141, 1 }
local HEAD_FILL = { 0.114, 0.137, 0.161, 1 }
local LV_FILL = { 0.137, 0.169, 0.196, 1 }
local CHIP = { quest = "Keep", try = "Try on", call = "Decide", keep = "Keep" }

local function chipLabel(group, v)
  if group == "sell" then
    if v and v.key == "AUCTION" then return "Auction" end
    if v and v.key == "DELETE" then return "Delete" end
    return "Vendor"
  end
  return CHIP[group]
end

local function gearHead(page)
  local h = page.gearHead
  if h then return h end
  h = CreateFrame("Frame", nil, page)
  h.title = S.Text(h, 14)
  h.title:SetWordWrap(false)
  h.note = S.Text(h, 12, C.dim)
  h.note:SetWordWrap(false)
  h.segs, h.keys = {}, {}
  page.gearHead = h
  return h
end

local function lvBox(parent)
  local b = CreateFrame("Frame", nil, parent)
  S.Box(b, LV_FILL, LV_FILL)
  b.text = S.Text(b, 12)
  b.text:SetPoint("CENTER", 0, 0)
  b.text:SetJustifyH("CENTER")
  b.text:SetWordWrap(false)
  return b
end

local function gearRow(card, i)
  local r = card.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, card)
  r.hl = r:CreateTexture(nil, "BACKGROUND")
  r.hl:SetAllPoints()
  r.hl:SetColorTexture(unpack(C.hover))
  r.hl:Hide()
  r.sep = r:CreateTexture(nil, "ARTWORK")
  r.sep:SetColorTexture(unpack(C.line))
  r.sep:SetHeight(1)
  r.sep:SetPoint("TOPLEFT")
  r.sep:SetPoint("TOPRIGHT")
  r.edge = r:CreateTexture(nil, "ARTWORK")
  r.edge:SetSize(GICON, GICON)
  r.icon = r:CreateTexture(nil, "ARTWORK", nil, 1)
  r.icon:SetSize(GICON - 2, GICON - 2)
  r.icon:SetPoint("CENTER", r.edge, "CENTER")
  r.name = S.Text(r, 13)
  r.sub = S.Text(r, 12, C.dim)
  r.lv1, r.lv2 = lvBox(r), lvBox(r)
  r.arrow = r:CreateTexture(nil, "ARTWORK")
  r.arrow:SetTexture("Interface\\AddOns\\Purrge\\Media\\Mark-arrow")
  r.arrow:SetSize(10, 10)
  r.arrow:SetVertexColor(unpack(C.dim))
  r.chip = CreateFrame("Frame", nil, r)
  r.chip.text = S.Text(r.chip, 12)
  r.chip.text:SetPoint("CENTER")
  r.chip.text:SetWordWrap(false)
  r.mark = markButton(r)
  r:SetScript("OnEnter", function(self)
    self.hl:Show()
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function(self)
    self.hl:Hide()
    GameTooltip:Hide()
  end)
  card.rows[i] = r
  return r
end

local function gearCard(page, i)
  page.gearCards = page.gearCards or {}
  local c = page.gearCards[i]
  if c then return c end
  c = CreateFrame("Frame", nil, page)
  S.Box(c, CARD_FILL, C.line)
  c.headFill = c:CreateTexture(nil, "BACKGROUND", nil, 2)
  c.headFill:SetColorTexture(unpack(HEAD_FILL))
  c.headFill:SetPoint("TOPLEFT", 1, -1)
  c.headFill:SetPoint("TOPRIGHT", -1, -1)
  c.headFill:SetHeight(HEAD_H - 1)
  c.edge = c:CreateTexture(nil, "ARTWORK")
  c.edge:SetPoint("TOPLEFT", 1, -1)
  c.edge:SetSize(3, HEAD_H - 1)
  c.title = S.Text(c, 13)
  c.title:SetWordWrap(false)
  c.title:SetPoint("LEFT", c, "TOPLEFT", PAD + 2, -HEAD_H / 2)
  c.note = S.Text(c, 12, C.dim)
  c.note:SetWordWrap(false)
  c.note:SetPoint("LEFT", c.title, "RIGHT", 6, 0)
  c.button = S.Button(c, "", function(self) if self.run then self.run() end end, 12)
  c.button:SetPoint("RIGHT", c, "TOPRIGHT", -PAD + 4, -HEAD_H / 2)
  c.rows = {}
  page.gearCards[i] = c
  return c
end

-- What the Sell card's button does here: take the pieces out at the bank, or sell the
-- ones in your bags at a vendor. Returns label, tip, action, or nil.
local function sellAction(list)
  local holdings = ns.Holdings()
  if ns.bankOpen then
    local slots = {}
    for _, it in ipairs(list) do
      local h = holdings[it.id]
      for _, sl in ipairs((h and h.bank and h.bank.slots) or {}) do slots[#slots + 1] = sl end
    end
    if #slots == 0 then return nil end
    return "Take out " .. #slots, "Moves these from your bank to your bags, so you can sell them at a vendor.",
      function() ns.MoveSlots(slots) end
  end
  if ns.merchantOpen then
    local group = {}
    for _, it in ipairs(list) do
      local h = holdings[it.id]
      if h and h.bags and it.v and it.v.key == "VENDOR" then group[#group + 1] = { id = it.id, holding = h } end
    end
    if #group == 0 then return nil end
    return "Sell " .. #group, "Sells the ones you've taken out of the bank. The vendor's buyback tab has them if you change your mind.",
      function() ns.SellGroup(group) end
  end
end

-- Draws the gear section from y down; returns the y below it.
local function drawGear(page, width, list, y)
  local h = gearHead(page)
  local parts = page.gearCards or {}
  if #list == 0 then
    h:Hide()
    for _, c in ipairs(parts) do c:Hide() end
    return y
  end

  local byGroup, counts = {}, {}
  for _, it in ipairs(list) do
    it.group = it.v and ns.GearGroup(it.v) or "call"
    byGroup[it.group] = byGroup[it.group] or {}
    table.insert(byGroup[it.group], it)
    counts[it.group] = (counts[it.group] or 0) + 1
  end

  -- Title, the bar and its key.
  h:ClearAllPoints()
  h:SetPoint("TOPLEFT", 0, -y)
  h:SetWidth(width)
  h.title:SetText("Gear · " .. #list)
  h.title:ClearAllPoints()
  h.title:SetPoint("TOPLEFT")
  -- The note sits to the right of the title, or under it when there isn't room.
  local noteText = "checked against what you wear"
  h.note:SetText(noteText)
  h.note:ClearAllPoints()
  local hy = 14 + 8
  if S.Measure(h.title:GetText(), 14) + 16 + S.Measure(noteText, 12) <= width then
    h.note:SetPoint("TOPRIGHT", 0, -2)
  else
    h.note:SetPoint("TOPLEFT", 0, -(14 + 4))
    hy = hy + 12 + 4
  end
  local gaps, segN = 0, 0
  for _, g in ipairs(ns.GEAR_GROUPS) do if counts[g.key] then segN = segN + 1 end end
  gaps = (segN - 1) * 2
  local x, used = 0, 0
  for i, g in ipairs(ns.GEAR_GROUPS) do
    local seg = h.segs[i] or h:CreateTexture(nil, "ARTWORK")
    h.segs[i] = seg
    local n = counts[g.key]
    if n then
      used = used + 1
      local w = used == segN and (width - x) or math.floor((width - gaps) * n / #list + 0.5)
      seg:SetColorTexture(g.color[1], g.color[2], g.color[3], 1)
      seg:ClearAllPoints()
      seg:SetPoint("TOPLEFT", x, -hy)
      seg:SetSize(math.max(w, 1), 8)
      seg:Show()
      x = x + w + 2
    else
      seg:Hide()
    end
  end
  hy = hy + 8 + 8
  -- The key, wrapping when it runs out of room.
  local kx, ky = 0, hy
  for i, g in ipairs(ns.GEAR_GROUPS) do
    local k = h.keys[i]
    if not k then
      k = CreateFrame("Frame", nil, h)
      k.dot = k:CreateTexture(nil, "ARTWORK")
      k.dot:SetSize(8, 8)
      k.dot:SetPoint("LEFT", 0, 0)
      k.text = S.Text(k, 12, C.dim)
      k.text:SetWordWrap(false)
      k.text:SetPoint("LEFT", k.dot, "RIGHT", 5, 0)
      h.keys[i] = k
    end
    local n = counts[g.key]
    if n then
      local label = g.short .. " " .. n
      local w = 8 + 5 + S.Measure(label, 12)
      if kx > 0 and kx + w > width then kx, ky = 0, ky + 18 end
      k.dot:SetColorTexture(g.color[1], g.color[2], g.color[3], 1)
      k.text:SetText(label)
      k:ClearAllPoints()
      k:SetPoint("TOPLEFT", kx, -ky)
      k:SetSize(w, 14)
      k:Show()
      kx = kx + w + 14
    else
      k:Hide()
    end
  end
  hy = ky + 14
  h:SetHeight(hy)
  h:Show()
  y = y + hy + 10

  -- Measured columns, the same in every card so they line up.
  local lvW, chipW = 0, 0
  for _, it in ipairs(list) do
    local g = it.v and it.v.gear
    if g and ns.GearCompares(g) then
      lvW = math.max(lvW, S.Measure(tostring(g.level), 12), S.Measure(tostring(g.worn.level), 12))
    end
    local label = chipLabel(it.group, it.v)
    if label then chipW = math.max(chipW, S.Measure(label, 12)) end
  end
  lvW = lvW > 0 and math.max(lvW + 10, 26) or 0
  chipW = chipW + 18
  local cmpW = lvW > 0 and (lvW * 2 + 4 + 10 + 4) or 0
  local markW = 10 + 12 + 6 + S.Measure("Mark", 12) + 10
  local right = PAD + markW + 10 + chipW + (cmpW > 0 and (10 + cmpW) or 0) + 10
  local textX = PAD + GICON + 10
  local textW = width - textX - right

  local nCards = 0
  for _, g in ipairs(ns.GEAR_GROUPS) do
    local items = byGroup[g.key]
    if items then
      table.sort(items, function(a, b) return a.name < b.name end)
      nCards = nCards + 1
      local c = gearCard(page, nCards)
      c.edge:SetColorTexture(g.color[1], g.color[2], g.color[3], 1)
      c.title:SetText(g.label)
      c.title:SetTextColor(g.color[1], g.color[2], g.color[3], 1)
      local note = "· " .. #items
      if g.key == "sell" then
        local copper = 0
        for _, it in ipairs(items) do
          if it.v and it.v.key == "VENDOR" then copper = copper + (it.v.item.sellPrice or 0) * math.max(it.count, 1) end
        end
        if copper > 0 then note = note .. " · " .. ns.Money(copper) .. " at a vendor" end
      end
      c.note:SetText(note)
      local label, tip, run
      if g.key == "sell" then label, tip, run = sellAction(items) end
      c.button:SetShown(label ~= nil)
      if label then
        c.button:SetLabel(label)
        c.button.tip, c.button.run = tip, run
      end

      local cy = HEAD_H
      for i, it in ipairs(items) do
        local r = gearRow(c, i)
        r.itemID = it.id
        local v, gi = it.v, it.v and it.v.gear
        r.edge:ClearAllPoints()
        r.edge:SetPoint("LEFT", PAD, 0)
        local q = S.QualityColor(it.quality)
        r.edge:SetColorTexture(q[1], q[2], q[3], 1)
        if it.icon then r.icon:SetTexture(it.icon) r.icon:Show() else r.icon:Hide() end
        r.name:SetWidth(textW)
        r.name:SetText(ns.Hi(it.name) .. (it.count > 1 and ("|cff9d978a  ×" .. it.count .. "|r") or ""))
        r.name:SetTextColor(q[1], q[2], q[3], 1)
        local line = v and ns.GearLine(v) or nil
        r.sub:SetWidth(textW)
        r.sub:SetText(line or "")
        r.sub:SetShown(line ~= nil)
        local textH = r.name:GetStringHeight() + (line and (2 + r.sub:GetStringHeight()) or 0)
        local rowH = math.max(GICON, textH) + 12
        r.name:ClearAllPoints()
        r.name:SetPoint("TOPLEFT", textX, -(rowH - textH) / 2)
        r.sub:ClearAllPoints()
        r.sub:SetPoint("TOPLEFT", r.name, "BOTTOMLEFT", 0, -2)

        paintMark(r.mark, it.id, it.name)
        r.mark:ClearAllPoints()
        r.mark:SetPoint("RIGHT", -PAD, 0)
        local chip = chipLabel(it.group, v)
        r.chip:ClearAllPoints()
        r.chip:SetPoint("RIGHT", -(PAD + markW + 10), 0)
        r.chip:SetSize(chipW, 20)
        r.chip:SetShown(chip ~= nil)
        if chip then
          S.Box(r.chip, CARD_FILL, g.color)
          r.chip.text:SetText(chip)
          r.chip.text:SetTextColor(g.color[1], g.color[2], g.color[3], 1)
        end
        local cmp = gi and ns.GearCompares(gi)
        r.lv1:SetShown(cmp)
        r.lv2:SetShown(cmp)
        r.arrow:SetShown(cmp)
        if cmp then
          local cx = PAD + markW + 10 + chipW + 10
          r.lv2:ClearAllPoints()
          r.lv2:SetPoint("RIGHT", -cx, 0)
          r.lv2:SetSize(lvW, 18)
          r.arrow:ClearAllPoints()
          r.arrow:SetPoint("RIGHT", r.lv2, "LEFT", -4, 0)
          r.lv1:ClearAllPoints()
          r.lv1:SetPoint("RIGHT", r.arrow, "LEFT", -4, 0)
          r.lv1:SetSize(lvW, 18)
          r.lv1.text:SetText(tostring(gi.level))
          r.lv2.text:SetText(tostring(gi.worn.level))
          -- The higher number is the bright one; green when the bank piece wins.
          local better = gi.level > gi.worn.level
          r.lv1.text:SetTextColor(unpack(better and { 0.42, 0.82, 0.48, 1 } or C.dim))
          r.lv2.text:SetTextColor(unpack(gi.worn.level >= gi.level and C.text or C.dim))
        end
        r.sep:SetShown(true)
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 1, -cy)
        r:SetSize(width - 2, rowH)
        r:Show()
        cy = cy + rowH
      end
      for i = #items + 1, #c.rows do c.rows[i]:Hide() end
      c:ClearAllPoints()
      c:SetPoint("TOPLEFT", 0, -y)
      c:SetSize(width, cy + 1)
      c:Show()
      y = y + cy + 1 + 10
    end
  end
  for i = nCards + 1, #(page.gearCards or {}) do page.gearCards[i]:Hide() end
  return y + 4
end

function tab.Draw(page, width)
  local me = ns.CharName()
  if whose and not ns.db.chars[whose] then whose = nil end
  local name = whose or me
  local char = ns.db.chars[name] or {}
  local mine = name == me

  -- Header: whose bank, when it was saved, and the picker.
  if not page.bankTitle then
    page.bankTitle = S.Text(page, 14)
    page.bankSub = S.Text(page, 12, C.dim)
    page.bankPick = S.Button(page, "", function(self) openMenu(self) end, 12)
    page.bankPick.chev = page.bankPick:CreateTexture(nil, "OVERLAY")
    page.bankPick.chev:SetTexture("Interface\\AddOns\\Purrge\\Media\\Mark-arrow")
    page.bankPick.chev:SetSize(10, 10)
    page.bankPick.chev:SetRotation(-math.pi / 2)
    page.bankPick.chev:SetVertexColor(unpack(C.dim))
    page.bankPick.chev:SetPoint("RIGHT", -8, 0)
    page.bankPick.tip = "See another character's bank. Each one is saved when that character opens a bank."
  end
  local pick = page.bankPick
  pick:SetLabel(name)
  pick:SetWidth(10 + S.Measure(name, 12) + 6 + 10 + 8)
  pick.label:ClearAllPoints()
  pick.label:SetPoint("LEFT", 10, 0)
  pick:ClearAllPoints()
  pick:SetPoint("TOPRIGHT", page, "TOPRIGHT", 0, 0)
  pick:SetShown(#charsWithBank() > 1 or (whose ~= nil))

  -- Every saved stack, by item.
  local items, kinds, slots = {}, 0, 0
  for itemID, entry in pairs(char.bank or {}) do
    items[#items + 1] = { id = itemID, count = entry.count or 0 }
    slots = slots + #(entry.slots or {})
  end
  kinds = #items

  local textW = width - (pick:IsShown() and (pick:GetWidth() + 12) or 0)
  local title, sub = page.bankTitle, page.bankSub
  title:ClearAllPoints()
  title:SetPoint("TOPLEFT")
  title:SetWidth(textW)
  sub:ClearAllPoints()
  sub:SetWidth(textW)
  if not char.bankTime then
    title:SetText(name .. "'s bank")
    sub:SetText("Not saved yet. Open a bank on " .. name .. " and Purrge keeps a copy you can look at from anywhere.")
  elseif ns.bankOpen and mine then
    title:SetText(name .. "'s bank · " .. kinds .. (kinds == 1 and " item" or " items") .. " in " .. slots .. " slots")
    sub:SetText("Your bank is open, so this is what's in it right now.")
  else
    title:SetText(name .. "'s bank · " .. kinds .. (kinds == 1 and " item" or " items") .. " in " .. slots .. " slots")
    sub:SetText("Saved " .. fmtTime(char.bankTime) .. ", the last time " .. (mine and "you" or name) .. " opened it. "
      .. "It updates every time " .. (mine and "you visit." or (name .. " visits.")))
  end
  sub:SetPoint("TOPLEFT", 0, -(title:GetStringHeight() + 4))
  local y = math.max(title:GetStringHeight() + 4 + sub:GetStringHeight(), pick:IsShown() and pick:GetHeight() or 0) + 14

  -- Group by kind, matching the search; names come from the game, which may still be loading.
  local groups, order, gearList = {}, {}, {}
  local holdings = mine and ns.Holdings() or nil
  for _, it in ipairs(items) do
    local itemName, _, quality = C_Item.GetItemInfo(it.id)
    local _, _, _, _, icon, classID = C_Item.GetItemInfoInstant(it.id)
    it.name, it.quality, it.icon = itemName or ("Item " .. it.id), quality or 1, icon
    it.v = holdings and ns.Verdict(it.id, holdings[it.id]) or nil
    local match
    if mine then match = ns.SearchItem(it.id, it.v) else match = ns.SearchMatch(it.name) end
    if match and mine and ns.IsGear and ns.IsGear(it.id) then
      gearList[#gearList + 1] = it
    elseif match then
      local k = KIND_ORDER[classID] and classID or "other"
      if not groups[k] then groups[k] = {} order[#order + 1] = k end
      table.insert(groups[k], it)
    end
  end
  table.sort(order, function(a, b) return (KIND_ORDER[a] or 99) < (KIND_ORDER[b] or 99) end)
  y = drawGear(page, width, gearList, y)

  -- Column widths, measured: the count, then the verdict, and the name gets the rest.
  local countW, verdictW = 0, 0
  for _, k in ipairs(order) do
    for _, it in ipairs(groups[k]) do
      if it.count > 1 then countW = math.max(countW, S.Measure("×" .. it.count, 12)) end
      local def = it.v and ns.VERDICT[it.v.key]
      if def then verdictW = math.max(verdictW, S.Measure(def.label, 12)) end
    end
  end

  local rowH = mine and MARK_ROW_H or ROW_H
  local markW = mine and (10 + 12 + 6 + S.Measure("Mark", 12) + 10 + 12) or 0
  local n, heads = 0, 0
  for _, k in ipairs(order) do
    local list = groups[k]
    table.sort(list, function(a, b) return a.name < b.name end)
    heads = heads + 1
    local h = kindHead(page, heads)
    local label = "Other"
    for _, def in ipairs(KINDS) do if def[1] == k then label = def[2] end end
    h.text:SetText(label .. " · " .. #list)
    h:ClearAllPoints()
    h:SetPoint("TOPLEFT", 0, -y)
    h:SetSize(width, 22)
    h:Show()
    y = y + 26
    for _, it in ipairs(list) do
      n = n + 1
      local r = row(page, n)
      r.itemID = it.id
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -y)
      r:SetSize(width, rowH)
      r.mark:SetShown(mine)
      if mine then paintMark(r.mark, it.id, it.name) end
      if it.icon then r.icon:SetTexture(it.icon) r.icon:Show() else r.icon:Hide() end
      local def = it.v and ns.VERDICT[it.v.key]
      r.verdict:ClearAllPoints()
      r.verdict:SetPoint("RIGHT", -markW, 0)
      r.verdict:SetWidth(verdictW)
      r.verdict:SetText(def and def.label or "")
      if def then r.verdict:SetTextColor(def.color[1], def.color[2], def.color[3], 1) end
      r.count:ClearAllPoints()
      r.count:SetPoint("RIGHT", -markW - (verdictW > 0 and verdictW + 16 or 0), 0)
      r.count:SetWidth(countW)
      r.count:SetText(it.count > 1 and ("×" .. it.count) or "")
      r.name:ClearAllPoints()
      r.name:SetPoint("LEFT", ICON + 8, 0)
      r.name:SetWidth(width - markW - ICON - 8 - 12 - countW - (verdictW > 0 and verdictW + 16 or 0))
      r.name:SetText(ns.Hi(it.name))
      r.name:SetTextColor(unpack(S.QualityColor(it.quality)))
      r:Show()
      y = y + rowH
    end
    y = y + 8
  end
  for i = n + 1, #(page.bankRows or {}) do page.bankRows[i]:Hide() end
  for i = heads + 1, #(page.bankHeads or {}) do page.bankHeads[i]:Hide() end

  local none = page.bankNone or S.Text(page, 12, C.dim)
  page.bankNone = none
  if char.bankTime and n == 0 and #gearList == 0 then
    none:ClearAllPoints()
    none:SetPoint("TOPLEFT", 0, -y)
    none:SetWidth(width)
    none:SetText(ns.SearchTerm() and ("Nothing in this bank matches \"" .. ns.SearchTerm() .. "\".") or "This bank was empty.")
    none:Show()
    y = y + none:GetStringHeight() + 8
  else
    none:Hide()
  end
  return y + 4
end

-- The count in your saved bank, for item tooltips anywhere: count, when it was saved.
function ns.BankCount(itemID)
  local me = ns.Me()
  local entry = me and me.bank and me.bank[itemID]
  if entry and (entry.count or 0) > 0 then return entry.count, me.bankTime end
end
