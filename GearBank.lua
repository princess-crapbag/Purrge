-- Gear only: a button above the bank that fades everything but gear, so the pieces you're
-- deciding about stand out. Each piece keeps its mark; hover one for how it compares.
-- It starts off on every visit.

local _, ns = ...
local S = ns.Style

local on = false
local button
local isBank = {}
for _, id in ipairs(ns.bankIDs) do isBank[id] = true end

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
  f.dark:SetColorTexture(0.04, 0.05, 0.06, 0.8)
  veils[btn] = f
  return f
end

local function paint(btn, data)
  local bag = data and data.bag
  local itemID = data and data.info and data.info.itemID
  local f = veils[btn]
  if not (on and bag and isBank[bag]) or (itemID and ns.IsGear(itemID)) then
    if f then f:Hide() end
    return
  end
  veilFor(btn):Show()
end

local function repaint()
  local bank = _G.EUI_BankFrame
  if bank and bank.RefreshBank and bank.IsShown and bank:IsShown() then bank:RefreshBank() end
  if not on then for _, f in pairs(veils) do f:Hide() end end
end

-- How many stacks of gear are in the bank right now.
local function gearCount()
  local n = 0
  for itemID, entry in pairs((ns.Me() or {}).bank or {}) do
    if ns.IsGear(itemID) then n = n + #(entry.slots or { 1 }) end
  end
  return n
end

local function paintButton()
  if not button then return end
  local n = gearCount()
  button:SetLabel("Gear only · " .. n)
  button:SetOn(on)
  button.tip = on and "Showing only gear. Hover a piece to see how it compares with what you wear.\n|cfff0c14bClick:|r show everything again."
    or "Fade everything in your bank but gear, so you can see what to keep and what to sell. Purrge's Bank tab lists them with what you wear in each slot."
end

local function setOn(value)
  on = value and true or false
  paintButton()
  repaint()
end

-- Sits beside Take out, above the bank's top right corner. Only with EllesmereUI's bank,
-- which is where the fading is drawn.
function ns.PlaceGearOnly(host, beside)
  local bags = _G.EUI_Bags
  if not (bags and bags.RegisterItemOverlayIcon and host and host == _G.EUI_BankFrame) then
    if button then button:Hide() end
    return
  end
  if not button then
    button = S.Button(UIParent, "Gear only", function() setOn(not on) end, 12)
    button:SetFrameStrata("HIGH")
  end
  button:ClearAllPoints()
  if beside and beside:IsShown() then
    button:SetPoint("BOTTOMRIGHT", beside, "BOTTOMLEFT", -4, 0)
  else
    button:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, 4)
  end
  paintButton()
  button:Show()
end

-- Leaving the bank turns it off.
function ns.EndGearOnly()
  if on then setOn(false) end
  if button then button:Hide() end
end

function ns.RegisterGearOnly()
  local bags = _G.EUI_Bags
  if bags and bags.RegisterItemOverlayIcon then bags.RegisterItemOverlayIcon("PurrgeGearOnly", paint) end
end
