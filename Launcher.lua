-- Launcher: a small button above your bag window, and an entry in the minimap's addon menu.

local _, ns = ...
local S = ns.Style
local L = {}
ns.Launcher = L

function Purrge_OnCompartmentClick() ns.Toggle() end
function Purrge_OnCompartmentEnter(_, button)
  GameTooltip:SetOwner(button or UIParent, "ANCHOR_LEFT")
  GameTooltip:SetText(ns.title, 1, 1, 1)
  GameTooltip:AddLine("What to keep, sell or delete, and what to bring where you're going.", nil, nil, nil, true)
  GameTooltip:Show()
end
function Purrge_OnCompartmentLeave() GameTooltip:Hide() end

-- Bag windows the button can sit on, in order of preference.
local BAG_FRAMES = { "EUI_MainBagFrame", "ContainerFrameCombinedBags", "ContainerFrame1" }

-- The bag window that's open now, if any.
function ns.BagHost()
  for _, name in ipairs(BAG_FRAMES) do
    local f = _G[name]
    if f and f:IsShown() then return f end
  end
end

local button
local function attach()
  local host = ns.BagHost()
  if not host then return end
  if not button then
    button = S.Button(UIParent, "Cleanup", function() ns.Toggle() end, 12)
    button.tip = ns.title .. ": what to keep, sell or delete, and what to bring where you're going."
    button:SetFrameStrata("HIGH")
  end
  -- Sits just above the bag window's top-right corner, outside it, so it covers nothing in it.
  button:ClearAllPoints()
  button:SetPoint("BOTTOMRIGHT", host, "TOPRIGHT", 0, 4)
  button:Show()
  button.host = host
  ns.AttachBankRun(button)
end

function L.Init()
  for _, name in ipairs(BAG_FRAMES) do
    local f = _G[name]
    if f then
      f:HookScript("OnShow", attach)
      f:HookScript("OnHide", function()
        if button and button.host == f then
          button:Hide()
          ns.HideBankRun()
        end
      end)
    end
  end
  attach()
end
