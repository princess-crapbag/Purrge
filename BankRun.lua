-- Two trips to the bank. Put in bank: above your bags, a toggle lights up what can wait
-- there (library books, crafting materials, items for quests you haven't started). Take
-- out: above the bank, a toggle lights up what's worth carrying (items for quests in your
-- log, things to mail to an alt). At the bank a second button moves what's lit.
-- Alt-click an item to leave it out of the trip.

local _, ns = ...
local Q, S = ns.Quests, ns.Style

local C = S.colors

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
-- The slots: an accent edge on what goes, a dark veil over the rest, and a thin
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
  if ns.window and ns.window:IsShown() then ns.window:Redraw() end -- its button counts these too
end

-- What's not in the trip goes dark, warm like the window.
local VEIL = { 0.035, 0.028, 0.022, 0.75 }
ns.VEIL = VEIL

local function veilFor(btn)
  local f = veils[btn]
  if f then return f end
  local host = btn._textOverlay or btn
  f = CreateFrame("Frame", nil, host)
  f:SetFrameLevel(host:GetFrameLevel() + 6)
  f:SetAllPoints(btn)
  f.dark = f:CreateTexture(nil, "OVERLAY")
  f.dark:SetAllPoints()
  f.dark:SetColorTexture(unpack(VEIL))
  f.edges = {}
  -- Each edge's two corners, whether it runs across, and the corners of its inner side.
  for i, spec in ipairs({ { "TOPLEFT", "TOPRIGHT", true, "BOTTOMLEFT", "BOTTOMRIGHT" },
                          { "BOTTOMLEFT", "BOTTOMRIGHT", true, "TOPLEFT", "TOPRIGHT" },
                          { "TOPLEFT", "BOTTOMLEFT", false, "TOPRIGHT", "BOTTOMRIGHT" },
                          { "TOPRIGHT", "BOTTOMRIGHT", false, "TOPLEFT", "BOTTOMLEFT" } }) do
    local t = f:CreateTexture(nil, "OVERLAY", nil, 2)
    t:SetPoint(spec[1])
    t:SetPoint(spec[2])
    -- A dark line just inside, so the edge reads on a bright icon.
    local inner = f:CreateTexture(nil, "OVERLAY", nil, 1)
    inner:SetPoint(spec[1], t, spec[4])
    inner:SetPoint(spec[2], t, spec[5])
    if spec[3] then S.ThinH(inner) else S.ThinW(inner) end
    inner:SetColorTexture(0.05, 0.04, 0.03, 1)
    f.edges[i] = { tex = t, inner = inner, across = spec[3] }
  end
  btn:HookScript("OnClick", onSlotClick)
  veils[btn] = f
  return f
end

-- lit: the accent, 2 px. skipped: a dim hairline of it, no veil, so it reads as "left out".
local function edges(f, how)
  for _, e in ipairs(f.edges) do
    if how then
      local w = how == "lit" and 2 or 1
      if e.across then S.ThinH(e.tex, w) else S.ThinW(e.tex, w) end
      local a = how == "lit" and 1 or 0.45
      e.tex:SetColorTexture(C.accent[1] * a, C.accent[2] * a, C.accent[3] * a, 1)
      e.tex:Show()
    else
      e.tex:Hide()
    end
    e.inner:SetShown(how == "lit")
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
-- The buttons: Put in bank beside Purrge above your bags, Take out above the bank
---------------------------------------------------------------------------

local putButton, takeButton, putMover, takeMover

-- How many items the Put button would move now, less what you Alt-clicked out.
function ns.PutCount()
  local n = 0
  for _, e in ipairs(ns.BankRunItems()) do if not trips.put.skip[e.id] then n = n + 1 end end
  return n
end

local function key(text) return S.Paint(text, C.accent) .. " " end

-- EllesmereUI's Quick Actions also use Alt-click (to cast on an item); say so when it's on.
local function altHint(what)
  local eui = rawget(_G, "EllesmereUI")
  local p = eui and eui._bagsDB and eui._bagsDB.profile
  if p and p.bagShowQuickIcon then
    return key("Alt-click an item:") .. what .. " (EllesmereUI's Quick Actions use Alt-click too, so turn those off first)."
  end
  return key("Alt-click an item:") .. what .. ", or Alt-click again to put it back."
end

-- "Put in bank · 2", "Take out · 7": the count is what's lit, or what would be.
local function tripLabel(t, words)
  if t.count == 0 then return words end
  return words .. " · " .. (t.active and litCount(t) or t.count)
end

local function putTip()
  local t, n = trips.put, litCount(trips.put)
  if t.count == 0 then
    return "Nothing in your bags needs to wait in the bank right now: no library books, crafting materials or items for quests you haven't started or aren't heading to."
  end
  local lines = n .. (n == 1 and " item" or " items") .. " in your bags can wait in the bank: library books, crafting materials and items for quests you haven't started or aren't heading to."
  if not t.active then return lines .. "\n" .. key("Click:") .. "light them up." end
  return lines
    .. (ns.bankOpen and "" or "\nOpen your bank to put them in.")
    .. "\n" .. key("Click:") .. "turn this off."
    .. "\n" .. altHint("leave it out of this trip")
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
  if not t.active then return lines .. "\n" .. key("Click:") .. "light them up." end
  return lines .. "\n" .. key("Click:") .. "turn this off."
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
  paintOne(putButton, trips.put.active, tripLabel(trips.put, "Put in bank"), putTip())
  paintOne(takeButton, trips.take.active, tripLabel(trips.take, "Take out"), takeTip())
  if putMover then
    local n = litCount(trips.put)
    putMover:SetLabel("Put " .. n .. " in bank")
    putMover:SetShown(trips.put.active and ns.bankOpen and n > 0 or false)
  end
  if takeMover then
    local n = litCount(trips.take)
    takeMover:SetLabel("Move " .. n .. " to bags")
    takeMover:SetShown(trips.take.active and ns.bankOpen and n > 0 or false)
  end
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

-- The light only, for Gear only, which shares the bank with Take out.
function ns.TakeOutOff()
  if trips.take.active then setActive(trips.take, false) end
end

local function putClick(_, mouse)
  if mouse == "RightButton" and not trips.put.active then return end
  setActive(trips.put, not trips.put.active)
end

local function takeClick(_, mouse)
  if mouse == "RightButton" and not trips.take.active then return end
  if not trips.take.active and ns.GearOnlyOff then ns.GearOnlyOff() end
  setActive(trips.take, not trips.take.active)
end

-- Adds Put in bank to the strip above your bags; the launcher calls it before its own.
function ns.AttachBankRun(strip)
  putButton = strip:Add(putClick)
  putMover = strip:AddMover(deposit)
  ns.PaintBankRunButtons()
end

-- The bank window: EllesmereUI's when it's there, else the game's own.
local function bankWindow()
  for _, name in ipairs({ "EUI_BankFrame", "BankFrame" }) do
    local f = _G[name]
    if f and f.IsShown and f:IsShown() then return f end
  end
end

-- The strip above the bank window while the bank is open: Gear only, then Take out.
local bankStrip
local function placeTakeOut()
  local host = bankWindow()
  if not (ns.bankOpen and host) then
    if bankStrip then bankStrip:Hide() end
    return
  end
  if not bankStrip then
    bankStrip = S.Strip()
    ns.AttachGearOnly(bankStrip)
    takeButton = bankStrip:Add(takeClick)
    takeMover = bankStrip:AddMover(withdraw)
  end
  ns.PlaceGearOnly(host)
  ns.PaintBankRunButtons()
  bankStrip:Place(host)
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
  if bankStrip then bankStrip:Hide() end
  if ns.EndGearOnly then ns.EndGearOnly() end
end

function ns.RegisterBankRun()
  local bags = _G.EUI_Bags
  if bags and bags.RegisterItemOverlayIcon then bags.RegisterItemOverlayIcon("PurrgeBankRun", paint) end
end
