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

StaticPopupDialogs["FOREVERBAGCLEANUP_DELETE"] = {
  text = "Delete %s?\n\nThis can't be undone.",
  button1 = DELETE or "Delete",
  button2 = CANCEL or "Cancel",
  OnAccept = function(_, data)
    if not data then return end
    local me = ns.Me()
    local entry = me.bags[data.itemID]
    if not entry then return end
    for _, s in ipairs(entry.slots) do
      if holds(s[1], s[2], data.itemID) then
        ClearCursor()
        C_Container.PickupContainerItem(s[1], s[2])
        if CursorHasItem() then DeleteCursorItem() end
      end
    end
    ClearCursor()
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
