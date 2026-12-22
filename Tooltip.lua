-- Tooltip: one line with the verdict and its reason, on every item tooltip.

local _, ns = ...
local S = ns.Style
local C = S.colors

-- A mark to put in a line of text, in its color.
local function inline(tex, c)
  return ("|T%s:12:12:0:0:32:32:0:32:0:32:%d:%d:%d|t "):format(tex, c[1] * 255, c[2] * 255, c[3] * 255)
end

-- The Wowhead key, said under every item, and the item it would look up.
function ns.WowheadHint(tooltip, itemID)
  if not itemID then return end
  ns.WowheadHover(itemID, (tooltip:GetItem()))
  tooltip:AddLine(ns.KeyText(ns.WowheadKey()) .. ": Wowhead link", C.dim[1], C.dim[2], C.dim[3])
  tooltip:Show()
end

local function addLine(tooltip, itemID)
  if not itemID or not ns.db then return end
  local holding = ns.Holdings()[itemID]
  local v = ns.Verdict(itemID, holding)
  if not v then return end
  local def = ns.VERDICT[v.key]
  local tex, color = ns.MarkLook(ns.CHOICE_LOOK[v.key])
  tooltip:AddLine(" ")
  tooltip:AddDoubleLine("Purrge", (tex and inline(tex, color) or "") .. def.label, C.accent[1], C.accent[2], C.accent[3],
    def.color[1], def.color[2], def.color[3])
  tooltip:AddLine(ns.RowReason(v), C.grey[1], C.grey[2], C.grey[3], true)
  -- Gear: its item level, which the game's tooltip doesn't show. The reason above already
  -- names the piece you wear, except for resistance gear.
  local gear = v.gear
  if gear and (gear.level or 0) > 0 then
    local text = "Item level " .. gear.level
    if gear.kind == "resist" and gear.worn then
      text = text .. " · you wear " .. gear.worn.name .. " (" .. gear.worn.level .. ")"
    end
    tooltip:AddLine(text, C.dim[1], C.dim[2], C.dim[3], true)
  end
  -- How many wait in your bank, from the last time you opened it; skipped while it's open.
  local inBank = not ns.bankOpen and ns.BankCount and ns.BankCount(itemID)
  if inBank then tooltip:AddLine("In your bank: " .. inBank, C.dim[1], C.dim[2], C.dim[3]) end
  -- For a live quest item, say where it goes.
  if v.live and v.rels and v.rels[1] then
    for _, rel in ipairs(v.rels) do
      local st = ns.Quests.Status(rel.q)
      if st == "log" or st == "open" then
        local tags = ns.QuestTags and ns.QuestTags(rel.q, true)
        if tags then tooltip:AddLine(rel.q.name .. " · " .. tags, C.dim[1], C.dim[2], C.dim[3], true) end
        local fin = ns.Quests.Finisher(rel.q)
        local zone = ns.Quests.NormalizeArea(rel.q.zone)
        local text = zone and ns.Quests.ZoneName(zone) or nil
        if fin and fin.area then
          text = (text and text ~= ns.Quests.ZoneName(fin.area)) and (text .. " · turn in at " .. (fin.name or "the quest giver") .. ", " .. ns.Quests.ZoneName(fin.area))
            or (ns.Quests.ZoneName(fin.area) .. (fin.name and (" · " .. fin.name) or ""))
        end
        if text then tooltip:AddLine(text, C.dim[1], C.dim[2], C.dim[3], true) end
        break
      end
    end
  end
  tooltip:Show()
end

-- Your mouse on an item outside Purrge (bags, bank): its rows in Heading out light up.
local function insidePurrge(frame)
  local w = ns.window
  while frame do
    if frame == w then return true end
    frame = frame.GetParent and frame:GetParent()
  end
  return false
end

local function lightRows(tooltip, itemID)
  if tooltip ~= GameTooltip or not ns.LightHeadingOut then return end
  if not (ns.window and ns.window:IsShown()) then return end
  if insidePurrge(tooltip:GetOwner()) then return end
  ns.LightHeadingOut(itemID)
end

GameTooltip:HookScript("OnHide", function()
  if ns.LightHeadingOut then ns.LightHeadingOut(nil) end
end)

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum.TooltipDataType then
  TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tooltip, data)
    if tooltip ~= GameTooltip and tooltip ~= ItemRefTooltip then return end
    local itemID = data and data.id
    if not itemID and tooltip.GetItem then
      local _, link = tooltip:GetItem()
      itemID = link and C_Item.GetItemInfoInstant(link)
    end
    pcall(addLine, tooltip, itemID)
    if tooltip == GameTooltip then pcall(ns.WowheadHint, tooltip, itemID) end
    pcall(lightRows, tooltip, itemID)
  end)
else
  GameTooltip:HookScript("OnTooltipSetItem", function(tooltip)
    local _, link = tooltip:GetItem()
    if link then
      local itemID = C_Item.GetItemInfoInstant(link)
      pcall(addLine, tooltip, itemID)
      pcall(ns.WowheadHint, tooltip, itemID)
      pcall(lightRows, tooltip, itemID)
    end
  end)
end
