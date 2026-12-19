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
  -- Mark, as in Clean up: the bag mark, or the quest it's for.
  r.mark = S.Button(r, "Mark", function(self) ns.OpenMarkPicker(self, self.itemID, self.itemName) end, 12)
  r.mark.tip = "Pick the mark this item shows in your bags, on all your characters, or the quest this character needs it for."
  r.mark.icon = r.mark:CreateTexture(nil, "OVERLAY")
  r.mark.icon:SetSize(12, 12)
  r.mark.icon:SetPoint("LEFT", 10, 0)
  r.mark.label:ClearAllPoints()
  r.mark.label:SetPoint("LEFT", r.mark.icon, "RIGHT", 6, 0)
  r.mark:SetWidth(10 + 12 + 6 + S.Measure("Mark", 12) + 10)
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
  local groups, order = {}, {}
  local holdings = mine and ns.Holdings() or nil
  for _, it in ipairs(items) do
    local itemName, _, quality = C_Item.GetItemInfo(it.id)
    local _, _, _, _, icon, classID = C_Item.GetItemInfoInstant(it.id)
    it.name, it.quality, it.icon = itemName or ("Item " .. it.id), quality or 1, icon
    it.v = holdings and ns.Verdict(it.id, holdings[it.id]) or nil
    local match
    if mine then match = ns.SearchItem(it.id, it.v) else match = ns.SearchMatch(it.name) end
    if match then
      local k = KIND_ORDER[classID] and classID or "other"
      if not groups[k] then groups[k] = {} order[#order + 1] = k end
      table.insert(groups[k], it)
    end
  end
  table.sort(order, function(a, b) return (KIND_ORDER[a] or 99) < (KIND_ORDER[b] or 99) end)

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
      if mine then
        r.mark.itemID, r.mark.itemName = it.id, it.name
        local _, tex, color = ns.MarkForItem(it.id)
        r.mark.icon:SetShown(tex ~= nil)
        if tex then
          local c = color or { 1, 1, 1 }
          r.mark.icon:SetTexture(tex)
          r.mark.icon:SetVertexColor(c[1], c[2], c[3], 1)
        end
      end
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
  if char.bankTime and n == 0 then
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
