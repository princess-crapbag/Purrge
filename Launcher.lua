-- Launcher: a strip above your bag window, and an entry in the minimap's addon menu.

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

local strip, button
local function attach()
  local host = ns.BagHost()
  if not host then return end
  if not strip then
    strip = S.Strip()
    ns.AttachBankRun(strip)
    button = strip:Add(function(_, mouse) if mouse ~= "RightButton" then ns.Toggle() end end)
    button.tip = "What to keep, sell or delete, and what to bring where you're going."
    button:SetLabel("Purrge")
    L.Paint()
  end
  strip.host = host
  strip:Place(host)
end

-- The button is lit while the window is open.
function L.Paint()
  if button then button:SetOn(ns.window ~= nil and ns.window:IsShown() and true or false) end
end

function L.Init()
  for _, name in ipairs(BAG_FRAMES) do
    local f = _G[name]
    if f then
      f:HookScript("OnShow", attach)
      f:HookScript("OnHide", function()
        if strip and strip.host == f then strip:Hide() end
      end)
    end
  end
  attach()
end
