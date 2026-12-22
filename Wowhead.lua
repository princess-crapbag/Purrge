-- Wowhead links: hover an item and press a key (Ctrl+Shift+C unless you change it), or
-- use the Wowhead button on a Clean-up row. The game can't open a browser, so a small
-- box shows the item's Wowhead Forever link already selected, ready for Ctrl+C.

local _, ns = ...
local S = ns.Style
local C = S.colors

local DEFAULT_KEY = "CTRL-SHIFT-C"

function ns.WowheadURL(itemID)
  return "https://www.wowhead.com/forever/item=" .. itemID
end

---------------------------------------------------------------------------
-- The key
---------------------------------------------------------------------------

function ns.WowheadKey()
  return (ns.db and ns.db.ui and ns.db.ui.wowheadKey) or DEFAULT_KEY
end

-- "CTRL-SHIFT-C" reads as "Ctrl+Shift+C".
function ns.KeyText(key)
  return (key:gsub("CTRL%-", "Ctrl+"):gsub("ALT%-", "Alt+"):gsub("SHIFT%-", "Shift+"))
end

local MODIFIERS = { LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
  LMETA = true, RMETA = true }

local function combo(key)
  return (IsControlKeyDown() and "CTRL-" or "") .. (IsAltKeyDown() and "ALT-" or "")
    .. (IsShiftKeyDown() and "SHIFT-" or "") .. key
end

---------------------------------------------------------------------------
-- The copy box
---------------------------------------------------------------------------

local box
local function makeBox()
  box = CreateFrame("Frame", "PurrgeWowheadBox", UIParent)
  box:SetFrameStrata("DIALOG")
  box:SetSize(400, 110)
  box:SetPoint("CENTER", 0, 120)
  S.OnAccent(function() S.Box(box, C.bg, C.accent) end)
  box:EnableMouse(true)
  box:SetMovable(true)
  box:RegisterForDrag("LeftButton")
  box:SetScript("OnDragStart", box.StartMoving)
  box:SetScript("OnDragStop", box.StopMovingOrSizing)
  box.close = S.Button(box, "", function() box:Hide() end, 12)
  box.close:SetWidth(box.close:GetHeight())
  box.close.icon = box.close:CreateTexture(nil, "OVERLAY")
  box.close.icon:SetTexture("Interface\\AddOns\\Purrge\\Media\\Close")
  box.close.icon:SetSize(12, 12)
  box.close.icon:SetPoint("CENTER")
  box.close.bare = true
  box.close:Paint()
  box.close:SetPoint("TOPRIGHT", -8, -8)
  box.title = S.Text(box, 14)
  box.title:SetWordWrap(false)
  box.title:SetPoint("TOPLEFT", 12, -12)
  box.title:SetPoint("RIGHT", box.close, "LEFT", -10, 0)

  box.edit = CreateFrame("EditBox", nil, box)
  box.edit:SetFont(ns.Style.Font(), 12, "")
  box.edit:SetTextColor(unpack(C.text))
  box.edit:SetAutoFocus(false)
  box.edit:SetTextInsets(8, 8, 0, 0)
  box.edit:SetHeight(24)
  box.edit:SetPoint("TOPLEFT", 12, -40)
  box.edit:SetPoint("TOPRIGHT", -12, -40)
  S.Box(box.edit, C.menu, C.border)
  -- Read only: anything typed puts the link back, selected.
  box.edit:SetScript("OnTextChanged", function(self, user)
    if user and self:GetText() ~= box.url then
      self:SetText(box.url)
      self:HighlightText()
    end
  end)
  box.edit:SetScript("OnEditFocusGained", function(self) self:HighlightText() end)
  box.edit:SetScript("OnMouseUp", function(self) self:HighlightText() end)
  box.edit:SetScript("OnEscapePressed", function() box:Hide() end)
  box.edit:SetScript("OnEnterPressed", function() box:Hide() end)
  box.edit:SetScript("OnKeyUp", function(_, key)
    if key == "C" and IsControlKeyDown() then
      box.note:SetText("Copied. Paste it into your browser.")
      box.note:SetTextColor(unpack(C.green))
      C_Timer.After(0.8, function() if box.copiedFor == box.url then box:Hide() end end)
      box.copiedFor = box.url
    end
  end)

  box.note = S.Text(box, 12, C.dim)
  box.note:SetPoint("TOPLEFT", box.edit, "BOTTOMLEFT", 0, -10)
  box.note:SetPoint("RIGHT", -12, 0)
  box:SetScript("OnHide", function() box.edit:ClearFocus() end)
  tinsert(UISpecialFrames, "PurrgeWowheadBox")
end

function ns.ShowWowhead(itemID, name)
  if not itemID then return end
  if not box then makeBox() end
  name = name or C_Item.GetItemInfo(itemID) or ("Item " .. itemID)
  box.url = ns.WowheadURL(itemID)
  box.copiedFor = nil
  box.title:SetText(name)
  local _, _, quality = C_Item.GetItemInfo(itemID)
  box.title:SetTextColor(unpack(quality and S.QualityText(quality) or C.text))
  box.note:SetText("Already selected: press Ctrl+C, then paste it into your browser. Escape closes this.")
  box.note:SetTextColor(unpack(C.dim))
  box:SetHeight(40 + 24 + 10 + box.note:GetStringHeight() + 14)
  box:Show()
  box.edit:SetText(box.url)
  box.edit:SetFocus()
  box.edit:HighlightText()
end

---------------------------------------------------------------------------
-- Hovering an item and pressing the key
---------------------------------------------------------------------------

local hovered, hoveredName -- the item GameTooltip shows right now

function ns.WowheadHover(itemID, name)
  hovered, hoveredName = itemID, name
end

GameTooltip:HookScript("OnHide", function() hovered, hoveredName = nil, nil end)
if GameTooltip:HasScript("OnTooltipCleared") then
  GameTooltip:HookScript("OnTooltipCleared", function() hovered, hoveredName = nil, nil end)
end

-- Listens to the keyboard and passes every key on to the game, except the Wowhead key
-- while an item tooltip is up, and the one key pressed to set a new Wowhead key.
local capturing -- a function to call with the new key, while setting one
local keyer = CreateFrame("Frame", nil, UIParent)
keyer:EnableKeyboard(true)
if keyer.SetPropagateKeyboardInput then keyer:SetPropagateKeyboardInput(true) end

local function pass(on)
  if not InCombatLockdown() and keyer.SetPropagateKeyboardInput then
    pcall(keyer.SetPropagateKeyboardInput, keyer, on)
  end
  -- Never stay blocking: if a fight starts, keys must still reach the game.
  if not on then C_Timer.After(0, function() pass(true) end) end
end

keyer:SetScript("OnKeyDown", function(_, key)
  if capturing then
    if MODIFIERS[key] then pass(true) return end
    pass(false)
    local done = capturing
    capturing = nil
    done(key ~= "ESCAPE" and combo(key) or nil)
    return
  end
  if hovered and not MODIFIERS[key] and combo(key) == ns.WowheadKey() then
    pass(false)
    ns.ShowWowhead(hovered, hoveredName)
    return
  end
  pass(true)
end)

-- Waits for the next key you press; calls done(key), or done(nil) on Escape.
function ns.CaptureKey(done)
  capturing = done
end
