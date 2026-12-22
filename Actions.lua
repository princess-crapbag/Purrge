-- Actions you start with a click: sell at a vendor, move between bags and bank, delete.
-- Each one checks the slot still holds the item it expects before touching it.

local _, ns = ...

local function holds(bag, slot, itemID)
  local info = C_Container.GetContainerItemInfo(bag, slot)
  return info and info.itemID == itemID and not info.isLocked
end

-- Sell up to 12 stacks, so every one can still be bought back.
function ns.SellGroup(group)
  if not ns.merchantOpen or ns.bankOpen then return end
  local sold = 0
  for _, e in ipairs(group) do
    local entry = e.holding.bags
    if entry then
      for _, s in ipairs(entry.slots) do
        if sold >= 12 then break end
        if holds(s[1], s[2], e.id) then
          C_Container.UseContainerItem(s[1], s[2])
          sold = sold + 1
        end
      end
    end
    if sold >= 12 then break end
  end
  if sold > 0 then ns.Print("Sold " .. sold .. (sold == 1 and " stack" or " stacks") .. ". The vendor's buyback tab has them if you change your mind.") end
end

-- With the bank open, using a slot moves it across: bank to bags, or bags to bank.
function ns.MoveSlots(slots)
  if not ns.bankOpen then return end
  for _, s in ipairs(slots) do
    local info = C_Container.GetContainerItemInfo(s[1], s[2])
    if info and not info.isLocked then C_Container.UseContainerItem(s[1], s[2]) end
  end
end

-- Delete every stack of one item in your bags. Each slot is checked first.
local function deleteItem(itemID)
  local entry = ns.Me().bags[itemID]
  if not entry then return end
  for _, s in ipairs(entry.slots) do
    if holds(s[1], s[2], itemID) then
      ClearCursor()
      C_Container.PickupContainerItem(s[1], s[2])
      if CursorHasItem() then DeleteCursorItem() end
    end
  end
  ClearCursor()
end

-- Is the item still anywhere in your bags right now? Read live, not from the saved scan.
local function inBagsNow(itemID)
  for bag = 0, NUM_BAG_SLOTS do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID == itemID then return true end
    end
  end
end

StaticPopupDialogs["FOREVERBAGCLEANUP_DELETE"] = {
  text = "Delete %s?\n\nThis can't be undone.",
  button1 = DELETE or "Delete",
  button2 = CANCEL or "Cancel",
  OnAccept = function(_, data)
    if data then deleteItem(data.itemID) end
  end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  showAlert = true,
  preferredIndex = 3,
}

function ns.ConfirmDelete(itemID)
  local me = ns.Me()
  local entry = me.bags[itemID]
  if not entry then return end
  local _, link = C_Item.GetItemInfo(itemID)
  local what = (link or ("item " .. itemID)) .. (entry.count > 1 and (" ×" .. entry.count) or "")
  StaticPopup_Show("FOREVERBAGCLEANUP_DELETE", what, nil, { itemID = itemID })
end

---------------------------------------------------------------------------
-- Delete a whole group: a window names every item first. "Delete all" tries them all
-- in one click; if the game only allowed some, the button turns into "Delete next"
-- and each click deletes one more. Kept items are never in the list.
---------------------------------------------------------------------------

local S = ns.Style
local C = S.colors
local MAX_ROWS = 30
local box

local function build()
  box = CreateFrame("Frame", "PurrgeDeleteGroup", UIParent)
  box:SetFrameStrata("DIALOG")
  box:SetPoint("CENTER", 0, 80)
  box:EnableMouse(true)
  S.OnAccent(function() S.Box(box, C.bg, C.accent) end)
  tinsert(UISpecialFrames, "PurrgeDeleteGroup")
  box.title = S.Text(box, 14)
  box.title:SetPoint("TOPLEFT", 14, -14)
  box.hint = S.Text(box, 12, C.dim)
  box.list = CreateFrame("Frame", nil, box)
  S.Box(box.list, C.panel, C.line)
  box.rows = {}
  box.more = S.Text(box.list, 12, C.dim)
  box.go = S.Button(box, "", function() box:Go() end)
  box.go.textColor = C.red
  box.go:Paint()
  box.cancel = S.Button(box, CANCEL or "Cancel", function() box:Hide() end)
  box.note = S.Text(box, 12, C.dim)
  box:Hide()

  function box:Layout()
    local n = #self.items
    local w = 400
    self.title:SetText(self.step and ("Delete these " .. n .. (n == 1 and " item one at a time" or " items one at a time"))
      or ("Delete " .. (n == 1 and "this item?" or ("these " .. n .. " items?"))))
    self.hint:SetText("This can't be undone. Items you marked Keep are never in this list.")
    -- Width from the longest name, measured; never narrower than 400.
    for _, e in ipairs(self.items) do
      w = math.max(w, 14 + 8 + S.Measure(e.text, 13) + 8 + 14)
    end
    w = math.min(w, 640)
    self:SetWidth(w)
    self.title:SetWidth(w - 28)
    self.hint:ClearAllPoints()
    self.hint:SetPoint("TOPLEFT", 14, -(14 + self.title:GetStringHeight() + 4))
    self.hint:SetWidth(w - 28)
    local y = 14 + self.title:GetStringHeight() + 4 + self.hint:GetStringHeight() + 8
    self.list:ClearAllPoints()
    self.list:SetPoint("TOPLEFT", 14, -y)
    self.list:SetWidth(w - 28)
    local ly = 6
    for i, e in ipairs(self.items) do
      if i > MAX_ROWS then break end
      local r = self.rows[i] or S.Text(self.list, 13)
      self.rows[i] = r
      r:SetWordWrap(false)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 8, -ly)
      r:SetWidth(w - 28 - 16)
      r:SetText(e.text)
      r:SetTextColor(unpack(S.QualityText(e.quality)))
      r:Show()
      ly = ly + 18
    end
    for i = math.min(n, MAX_ROWS) + 1, #self.rows do self.rows[i]:Hide() end
    if n > MAX_ROWS then
      self.more:ClearAllPoints()
      self.more:SetPoint("TOPLEFT", 8, -ly)
      self.more:SetText("and " .. (n - MAX_ROWS) .. " more")
      self.more:Show()
      ly = ly + 18
    else
      self.more:Hide()
    end
    self.list:SetHeight(ly + 4)
    y = y + ly + 4 + 12
    if self.step then
      local e = self.items[1]
      self.go:SetLabel("Delete next: " .. e.name .. " (" .. (self.total - n + 1) .. " of " .. self.total .. ")")
      self.note:SetText("The game deletes one item per click, so click once for each.")
    else
      self.go:SetLabel("Delete all " .. n)
      self.note:SetText("")
    end
    -- The Delete label can be long: widen to fit it beside Cancel, measured.
    local need = 28 + self.go:GetWidth() + 12 + self.cancel:GetWidth()
    if need > self:GetWidth() then
      self:SetWidth(math.min(need, 760))
      w = self:GetWidth()
      self.list:SetWidth(w - 28)
      self.title:SetWidth(w - 28)
      self.hint:SetWidth(w - 28)
    end
    self.go:ClearAllPoints()
    self.go:SetPoint("TOPLEFT", 14, -y)
    self.cancel:ClearAllPoints()
    self.cancel:SetPoint("TOPRIGHT", -14, -y)
    y = y + self.go:GetHeight()
    if self.note:GetText() ~= "" then
      self.note:ClearAllPoints()
      self.note:SetPoint("TOPLEFT", 14, -(y + 8))
      self.note:SetWidth(w - 28)
      self.note:Show()
      y = y + 8 + self.note:GetStringHeight()
    else
      self.note:Hide()
    end
    self:SetHeight(y + 14)
  end

  -- What's left after a try: read live, a moment later, once the bags have updated.
  function box:Check(before)
    local left = {}
    for _, e in ipairs(self.items) do
      if inBagsNow(e.id) then left[#left + 1] = e end
    end
    local done = before - #left
    self.items = left
    if #left == 0 then
      self:Hide()
      ns.Print("Deleted " .. self.total .. (self.total == 1 and " item." or " items."))
      return
    end
    if done == 0 and not self.step then
      ns.Print("The game didn't delete anything. Try again, or use each row's Delete button.")
    end
    self.step = true
    self:Layout()
    self.go:Enable()
  end

  function box:Go()
    if InCombatLockdown and InCombatLockdown() then return end
    local before = #self.items
    self.go:Disable()
    if self.step then
      deleteItem(self.items[1].id)
    else
      for _, e in ipairs(self.items) do deleteItem(e.id) end
    end
    C_Timer.After(0.5, function() if box:IsShown() then box:Check(before) end end)
  end
end

-- Open the window for a Delete group: only what's in your bags, never kept items.
function ns.ConfirmDeleteGroup(group)
  if not box then build() end
  local items = {}
  for _, e in ipairs(group) do
    if e.holding.bags and not ns.KeepMark(e.id) then
      local name = e.v.item.name
      items[#items + 1] = { id = e.id, name = name, quality = e.v.item.quality,
        text = name .. (e.holding.bags.count > 1 and ("  ×" .. e.holding.bags.count) or "") }
    end
  end
  if #items == 0 then return end
  box.items, box.total, box.step = items, #items, false
  box:Layout()
  box.go:Enable()
  box:Show()
end
