-- Bank run, both ways. In your bags: light up what can wait in the bank (library books,
-- crafting materials, items for quests you haven't started); at the bank, one click puts
-- them all in. In the bank: Take out lights up what's worth carrying (items for quests in
-- your log, things to mail to an alt); one click moves them to your bags.
-- Right-click either button to turn it off; Alt-click an item to leave it out of the trip.

local _, ns = ...
local Q, S = ns.Quests, ns.Style

local GOLD = { 0.941, 0.757, 0.294 }

-- One trip each way: on or off, what lights up, and what you Alt-clicked out of it.
local trips = {
  put  = { active = false, set = {}, count = 0, skip = {} }, -- bags -> bank
  take = { active = false, set = {}, count = 0, skip = {} }, -- bank -> bags
}
local isBag, isBank = {}, {}
for _, id in ipairs(ns.bagIDs) do isBag[id] = true end
for _, id in ipairs(ns.bankIDs) do isBank[id] = true end

-- Trade goods that are used up in a fight (explosives, devices) stay with you.
local CARRIED_TRADE = { [2] = true, [3] = true }

-- Why an item in your bags can wait in the bank, or nil if it can't.
function ns.BankRunReason(itemID, holding)
  if not (holding and holding.bags) then return nil end
  if ns.Staying()[itemID] then return nil end -- Keep in bags, from Heading out
  local v = ns.Verdict(itemID, holding)
  if not v then return nil end
  -- Tagged for a quest: it waits in the bank only when you've picked a trip that isn't for it.
  if v.tagged then return ns.TripNeeds(v.tagged) == false and "quest" or nil end
  -- Something to get rid of isn't banked, and anything a quest in your log needs stays.
  if v.key == "DELETE" or v.key == "VENDOR" or v.key == "AUCTION" then return nil end
  if v.live == "log" or v.live == "chain" then return nil end
  local r1 = v.rels and v.rels[1]
  if r1 and r1.q.book then return "book" end
  if ns.MarkKind(itemID, holding) == "notstarted" then return "quest" end
  local item = v.item or {}
  if item.classID == 7 and not CARRIED_TRADE[item.subclassID] then return "material" end
  return nil
end

-- What lights up: { {id, holding, reason}, ... }, books first, then quest items, then materials.
local ORDER = { book = 1, quest = 2, material = 3 }
function ns.BankRunItems()
  local out = {}
  if not (Q.Available() and Q.ready) then return out end
  for itemID, holding in pairs(ns.Holdings()) do
    local reason = ns.BankRunReason(itemID, holding)
    if reason then out[#out + 1] = { id = itemID, holding = holding, reason = reason } end
  end
  table.sort(out, function(a, b)
    if a.reason ~= b.reason then return ORDER[a.reason] < ORDER[b.reason] end
    return a.id < b.id
  end)
  return out
end

-- What's worth taking out of the bank: items a quest in your log needs, and things to
-- mail to an alt. { {id, holding, reason}, ... }, quest items first.
function ns.TakeOutItems()
  local out = {}
  if not (Q.Available() and Q.ready) then return out end
  for itemID, holding in pairs(ns.Holdings()) do
    if holding.bank then
      local v = ns.Verdict(itemID, holding)
      local reason
      if v and v.tagged then
        reason = ns.TripNeeds(v.tagged) and "quest" or nil
      else
        reason = v and ((v.live == "log" or v.live == "chain") and "quest" or (v.key == "ALT" and "alt")) or nil
      end
      if reason then out[#out + 1] = { id = itemID, holding = holding, reason = reason } end
    end
  end
  table.sort(out, function(a, b)
    if a.reason ~= b.reason then return a.reason == "quest" end
    return a.id < b.id
  end)
  return out
end

-- How many in a trip are still lit, after what you Alt-clicked out.
local function litCount(t)
  local n = 0
  for id in pairs(t.set) do if not t.skip[id] then n = n + 1 end end
  return n
end

---------------------------------------------------------------------------
-- The slots: a solid gold edge on what goes, a dark veil over the rest, and a thin
-- outline on what you Alt-clicked out of this trip.
---------------------------------------------------------------------------

local veils = {}                                -- [item button] = frame
local slotItem = setmetatable({}, { __mode = "k" }) -- [item button] = { bag, itemID }, kept off the button itself

local repaintBags

-- Alt-click a lit (or left-out) item: leave it out of the trip, or put it back.
-- A post-hook only: the game's own click has already run, and Alt does nothing there.
local function onSlotClick(btn, mouse)
  if mouse ~= "LeftButton" or not IsAltKeyDown() then return end
  local s = slotItem[btn]
  if not (s and s.itemID) then return end
  local t = isBag[s.bag] and trips.put or isBank[s.bag] and trips.take
  if not (t and t.active and t.set[s.itemID]) then return end
  t.skip[s.itemID] = not t.skip[s.itemID] or nil
  ns.PaintBankRunButtons()
  repaintBags()
end

local function veilFor(btn)
  local f = veils[btn]
  if f then return f end
  local host = btn._textOverlay or btn
  f = CreateFrame("Frame", nil, host)
  f:SetFrameLevel(host:GetFrameLevel() + 6)
  f:SetAllPoints(btn)
  f.dark = f:CreateTexture(nil, "OVERLAY")
  f.dark:SetAllPoints()
  f.dark:SetColorTexture(0, 0, 0, 0.72)
  f.edges = {}
  for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", true }, { "BOTTOMLEFT", "BOTTOMRIGHT", true },
                          { "TOPLEFT", "BOTTOMLEFT", false }, { "TOPRIGHT", "BOTTOMRIGHT", false } }) do
    local t = f:CreateTexture(nil, "OVERLAY", nil, 1)
    t:SetPoint(spec[1])
    t:SetPoint(spec[2])
    f.edges[i] = { tex = t, across = spec[3] }
  end
  btn:HookScript("OnClick", onSlotClick)
  veils[btn] = f
  return f
end

-- lit: gold, 2 px. skipped: a dim gold hairline, no veil, so it reads as "left out".
local function edges(f, how)
  for _, e in ipairs(f.edges) do
    if how then
      local w = how == "lit" and 2 or 1
      if e.across then e.tex:SetHeight(w) else e.tex:SetWidth(w) end
      local a = how == "lit" and 1 or 0.45
      e.tex:SetColorTexture(GOLD[1] * a, GOLD[2] * a, GOLD[3] * a, 1)
      e.tex:Show()
    else
      e.tex:Hide()
    end
  end
end

local function paint(btn, data)
  local f = veils[btn]
  local bag = data and data.bag
  local t = bag and (isBag[bag] and trips.put or isBank[bag] and trips.take)
  local itemID = data and data.info and data.info.itemID
  slotItem[btn] = bag and { bag = bag, itemID = itemID } or nil
  -- Empty slots, and anything outside a trip that's on, stay as they are.
  if not (t and t.active and itemID) then
    if f then f:Hide() end
    return
  end
  f = veilFor(btn)
  local lit = t.set[itemID] == true
  local how = lit and (t.skip[itemID] and "skip" or "lit") or nil
  f.dark:SetShown(not lit)
  edges(f, how)
  f:Show()
end

function repaintBags()
  local bags = _G.EUI_Bags
  if bags and bags.RefreshInventory and bags.IsShown and bags:IsShown() then bags:RefreshInventory() end
  local bank = _G.EUI_BankFrame
  if bank and bank.RefreshBank and bank.IsShown and bank:IsShown() then bank:RefreshBank() end
  if not (trips.put.active or trips.take.active) then
    for _, f in pairs(veils) do f:Hide() end
  end
end

---------------------------------------------------------------------------
-- The buttons: Bank run beside Cleanup above your bags, Take out above the bank
---------------------------------------------------------------------------

local putButton, takeButton

-- EllesmereUI's Quick Actions also use Alt-click (to cast on an item); say so when it's on.
local function altHint(what)
  local eui = rawget(_G, "EllesmereUI")
  local p = eui and eui._bagsDB and eui._bagsDB.profile
  if p and p.bagShowQuickIcon then
    return "|cfff0c14bAlt-click an item:|r " .. what .. " (EllesmereUI's Quick Actions use Alt-click too, so turn those off first)."
  end
  return "|cfff0c14bAlt-click an item:|r " .. what .. ", or Alt-click again to put it back."
end

local function putLabel()
  local t, n = trips.put, litCount(trips.put)
  if not t.active then return t.count > 0 and ("Bank run · " .. t.count) or "Bank run" end
  if ns.bankOpen and n > 0 then return "Put " .. n .. " in the bank" end
  return "Bank run · " .. n
end

local function putTip()
  local t, n = trips.put, litCount(trips.put)
  if t.count == 0 then
    return "Nothing in your bags needs to wait in the bank right now: no library books, crafting materials or items for quests you haven't started or aren't heading to."
  end
  local lines = n .. (n == 1 and " item" or " items") .. " in your bags can wait in the bank: library books, crafting materials and items for quests you haven't started or aren't heading to."
  if not t.active then return lines .. "\n|cfff0c14bClick:|r light them up." end
  return lines
    .. (ns.bankOpen and "\n|cfff0c14bClick:|r put them all in." or "\nOpen your bank to put them in.")
    .. "\n|cfff0c14bRight-click:|r turn Bank run off."
    .. "\n" .. altHint("leave it out of this trip")
end

local function takeLabel()
  local t, n = trips.take, litCount(trips.take)
  if not t.active then return t.count > 0 and ("Take out · " .. t.count) or "Take out" end
  return n > 0 and ("Take " .. n .. " out") or "Take out · 0"
end

local function takeTip()
  local t, n = trips.take, litCount(trips.take)
  if t.count == 0 then
    return "Nothing in your bank needs to come with you: no items for quests in your log, and nothing to mail to an alt."
  end
  local quest, alt = 0, 0
  for _, e in ipairs(ns.TakeOutItems()) do
    if not t.skip[e.id] then
      if e.reason == "quest" then quest = quest + 1 else alt = alt + 1 end
    end
  end
  local lines = n .. (n == 1 and " item" or " items") .. " in your bank are worth taking with you:"
  if quest > 0 then lines = lines .. "\n· " .. quest .. " for your quests" end
  if alt > 0 then lines = lines .. "\n· " .. alt .. " to mail to an alt" end
  if not t.active then return lines .. "\n|cfff0c14bClick:|r light them up." end
  return lines .. "\n|cfff0c14bClick:|r move them all to your bags."
    .. "\n|cfff0c14bRight-click:|r turn it off."
    .. "\n" .. altHint("leave it in the bank")
end

local function paintOne(b, active, label, tip)
  if not b then return end
  b:SetLabel(label)
  b:SetOn(active)
  b.tip = tip
  if b:IsMouseOver() and b:GetScript("OnEnter") and GameTooltip:IsOwned(b) then
    b:GetScript("OnEnter")(b)
  end
end

function ns.PaintBankRunButtons()
  paintOne(putButton, trips.put.active, putLabel(), putTip())
  paintOne(takeButton, trips.take.active, takeLabel(), takeTip())
end

-- Put everything lit into the bank, as far as there's room.
local function deposit()
  if not ns.bankOpen then return end
  local free = 0
  for _, bag in ipairs(ns.bankIDs) do
    free = free + (C_Container.GetContainerNumFreeSlots(bag) or 0)
  end
  local slots, total = {}, 0
  for _, e in ipairs(ns.BankRunItems()) do
    if not trips.put.skip[e.id] then
      for _, s in ipairs(e.holding.bags.slots) do
        total = total + 1
        slots[#slots + 1] = s
      end
    end
  end
  -- Stacks can still join ones already in the bank, so try them all; say so if it looks full.
  ns.MoveSlots(slots)
  if total > free then
    ns.Print("Your bank may be too full for all of it. Whatever didn't fit is still lit up in your bags.")
  end
end

ns.BankRunDeposit = deposit

-- Move everything lit in the bank to your bags, as far as there's room.
local function withdraw()
  if not ns.bankOpen then return end
  local free = 0
  for _, bag in ipairs(ns.bagIDs) do
    free = free + (C_Container.GetContainerNumFreeSlots(bag) or 0)
  end
  local slots, total = {}, 0
  for _, e in ipairs(ns.TakeOutItems()) do
    if not trips.take.skip[e.id] then
      for _, s in ipairs(e.holding.bank.slots or {}) do
        total = total + 1
        slots[#slots + 1] = s
      end
    end
  end
  ns.MoveSlots(slots)
  if total > free then
    ns.Print("Your bags may be too full for all of it. Whatever didn't fit is still lit up in your bank.")
  end
end

local function setActive(t, on)
  t.active = on and true or false
  if not t.active then wipe(t.skip) end
  ns.PaintBankRunButtons()
  repaintBags()
end

function ns.BankRunActive() return trips.put.active end

local function putClick(_, mouse)
  local t = trips.put
  if mouse == "RightButton" then
    if t.active then setActive(t, false) end
  elseif t.active and ns.bankOpen and litCount(t) > 0 then
    deposit()
  else
    setActive(t, not t.active)
  end
end

local function takeClick(_, mouse)
  local t = trips.take
  if mouse == "RightButton" then
    if t.active then setActive(t, false) end
  elseif t.active and litCount(t) > 0 then
    withdraw()
  else
    setActive(t, not t.active)
  end
end

-- Called with the launcher: sits just left of the Cleanup button.
function ns.AttachBankRun(cleanup)
  if not putButton then
    putButton = S.Button(UIParent, "Bank run", putClick, 12)
    putButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    putButton:SetFrameStrata("HIGH")
  end
  putButton:ClearAllPoints()
  putButton:SetPoint("BOTTOMRIGHT", cleanup, "BOTTOMLEFT", -4, 0)
  putButton:Show()
  ns.PaintBankRunButtons()
end

function ns.HideBankRun()
  if putButton then putButton:Hide() end
end

-- The bank window: EllesmereUI's when it's there, else the game's own.
local function bankWindow()
  for _, name in ipairs({ "EUI_BankFrame", "BankFrame" }) do
    local f = _G[name]
    if f and f.IsShown and f:IsShown() then return f end
  end
end

-- Take out sits just above the bank window's top right corner while the bank is open.
local function placeTakeOut()
  local host = bankWindow()
  if not (ns.bankOpen and host) then
    if takeButton then takeButton:Hide() end
    return
  end
  if not takeButton then
    takeButton = S.Button(UIParent, "Take out", takeClick, 12)
    takeButton:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    takeButton:SetFrameStrata("HIGH")
  end
  takeButton:ClearAllPoints()
  takeButton:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, 4)
  takeButton:Show()
  ns.PaintBankRunButtons()
  if ns.PlaceGearOnly then ns.PlaceGearOnly(host, takeButton) end
end

-- After every refresh: what lights up each way, and the buttons' counts.
local function refreshTrip(t, items)
  local new, n = {}, 0
  for _, e in ipairs(items) do
    new[e.id] = true
    n = n + 1
  end
  local changed = n ~= t.count
  if not changed then
    for id in pairs(new) do if not t.set[id] then changed = true break end end
  end
  for id in pairs(t.skip) do if not new[id] then t.skip[id] = nil end end
  t.set, t.count = new, n
  return changed
end

function ns.UpdateBankRun()
  local c1 = refreshTrip(trips.put, ns.BankRunItems())
  local c2 = refreshTrip(trips.take, ns.bankOpen and ns.TakeOutItems() or {})
  -- A trip you've finished at the bank ends by itself.
  if trips.put.active and ns.bankOpen and litCount(trips.put) == 0 and trips.put.count == 0 then
    ns.Print("Everything is in the bank.")
    setActive(trips.put, false)
  end
  if trips.take.active and trips.take.count == 0 then
    ns.Print("Everything you need is in your bags.")
    setActive(trips.take, false)
  end
  if ns.bankOpen then placeTakeOut() end
  ns.PaintBankRunButtons()
  if (c1 and trips.put.active) or (c2 and trips.take.active) then repaintBags() end
end

-- Leaving the bank ends both trips.
function ns.EndBankRun()
  if trips.put.active then setActive(trips.put, false) end
  if trips.take.active then setActive(trips.take, false) end
  if takeButton then takeButton:Hide() end
  if ns.EndGearOnly then ns.EndGearOnly() end
end

function ns.RegisterBankRun()
  local bags = _G.EUI_Bags
  if bags and bags.RegisterItemOverlayIcon then bags.RegisterItemOverlayIcon("PurrgeBankRun", paint) end
end
