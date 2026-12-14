-- Bank run: in town, light up what in your bags can wait in the bank (library books,
-- crafting materials, items for quests you haven't started) and dim the rest. With the
-- bank open, one click puts them all in.

local _, ns = ...
local Q, S = ns.Quests, ns.Style

local GOLD = { 0.941, 0.757, 0.294 }

local active = false
local set, count = {}, 0 -- [itemID] = true for what lights up; how many
local isBag = {}
for _, id in ipairs(ns.bagIDs) do isBag[id] = true end

-- Trade goods that are used up in a fight (explosives, devices) stay with you.
local CARRIED_TRADE = { [2] = true, [3] = true }

-- Why an item in your bags can wait in the bank, or nil if it can't.
function ns.BankRunReason(itemID, holding)
  if not (holding and holding.bags) then return nil end
  local v = ns.Verdict(itemID, holding)
  if not v then return nil end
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

---------------------------------------------------------------------------
-- The bag slots: a solid gold edge on what can go, a dark veil over the rest
---------------------------------------------------------------------------

local veils = {} -- [item button] = frame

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
    t:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1)
    t:SetPoint(spec[1])
    t:SetPoint(spec[2])
    if spec[3] then t:SetHeight(2) else t:SetWidth(2) end
    f.edges[i] = t
  end
  veils[btn] = f
  return f
end

local function paint(btn, data)
  local f = veils[btn]
  if not (active and data and data.bag and isBag[data.bag]) then
    if f then f:Hide() end
    return
  end
  local itemID = data.info and data.info.itemID
  -- Empty slots stay as they are.
  if not itemID then
    if f then f:Hide() end
    return
  end
  f = veilFor(btn)
  local lit = set[itemID] == true
  f.dark:SetShown(not lit)
  for _, t in ipairs(f.edges) do t:SetShown(lit) end
  f:Show()
end

local function repaintBags()
  local bags = _G.EUI_Bags
  if bags and bags.RefreshInventory and bags.IsShown and bags:IsShown() then bags:RefreshInventory() end
  if not active then
    for _, f in pairs(veils) do f:Hide() end
  end
end

---------------------------------------------------------------------------
-- The button, beside Cleanup above the bag window
---------------------------------------------------------------------------

local button

local function label()
  if not active then return count > 0 and ("Bank run · " .. count) or "Bank run" end
  if ns.bankOpen and count > 0 then return "Put " .. count .. " in the bank" end
  return "Bank run · " .. count
end

local function tip()
  if count == 0 then
    return "Nothing in your bags needs to wait in the bank right now: no library books, crafting materials or items for quests you haven't started."
  end
  local lines = count .. (count == 1 and " item" or " items") .. " in your bags can wait in the bank: library books, crafting materials and items for quests you haven't started."
  if not active then return lines .. " Click to light them up." end
  if ns.bankOpen then return lines .. " Click to put them all in." end
  return lines .. " Open your bank to put them in, or click to turn this off."
end

local function paintButton()
  if not button then return end
  button:SetLabel(label())
  button:SetOn(active)
  button.tip = tip()
  if button:IsMouseOver() and button:GetScript("OnEnter") and GameTooltip:IsOwned(button) then
    button:GetScript("OnEnter")(button)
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
    for _, s in ipairs(e.holding.bags.slots) do
      total = total + 1
      slots[#slots + 1] = s
    end
  end
  -- Stacks can still join ones already in the bank, so try them all; say so if it looks full.
  ns.MoveSlots(slots)
  if total > free then
    ns.Print("Your bank may be too full for all of it. Whatever didn't fit is still lit up in your bags.")
  end
end

ns.BankRunDeposit = deposit

local function setActive(on)
  active = on and true or false
  paintButton()
  repaintBags()
end

function ns.BankRunActive() return active end

local function onClick()
  if active and ns.bankOpen and count > 0 then
    deposit()
  else
    setActive(not active)
  end
end

-- Called with the launcher: sits just left of the Cleanup button.
function ns.AttachBankRun(cleanup)
  if not button then
    button = S.Button(UIParent, "Bank run", onClick, 12)
    button:SetFrameStrata("HIGH")
  end
  button:ClearAllPoints()
  button:SetPoint("BOTTOMRIGHT", cleanup, "BOTTOMLEFT", -4, 0)
  button:Show()
  paintButton()
end

function ns.HideBankRun()
  if button then button:Hide() end
end

-- After every refresh: what lights up, and the button's count.
function ns.UpdateBankRun()
  local new, n = {}, 0
  for _, e in ipairs(ns.BankRunItems()) do
    new[e.id] = true
    n = n + 1
  end
  local changed = n ~= count
  if not changed then
    for id in pairs(new) do if not set[id] then changed = true break end end
  end
  set, count = new, n
  -- A run you've finished at the bank ends by itself.
  if active and ns.bankOpen and count == 0 then
    ns.Print("Everything is in the bank.")
    setActive(false)
    return
  end
  paintButton()
  if changed and active then repaintBags() end
end

-- Leaving the bank ends the run.
function ns.EndBankRun()
  if active then setActive(false) end
end

function ns.RegisterBankRun()
  local bags = _G.EUI_Bags
  if bags and bags.RegisterItemOverlayIcon then bags.RegisterItemOverlayIcon("PurrgeBankRun", paint) end
end
