-- Gear: each piece judged against what you're wearing in that slot. Item level first,
-- then the things item level doesn't show: armor you can't wear, set pieces, trinkets,
-- off hands next to a two-hand weapon, resistance gear, and quests that need the piece.

local _, ns = ...
local Q = ns.Quests

-- Where each kind of gear goes: a name to show, and the slots it's compared against.
local SLOTS = {
  INVTYPE_HEAD = { "Head", { 1 } },
  INVTYPE_NECK = { "Neck", { 2 } },
  INVTYPE_SHOULDER = { "Shoulders", { 3 } },
  INVTYPE_CHEST = { "Chest", { 5 } },
  INVTYPE_ROBE = { "Chest", { 5 } },
  INVTYPE_WAIST = { "Waist", { 6 } },
  INVTYPE_LEGS = { "Legs", { 7 } },
  INVTYPE_FEET = { "Feet", { 8 } },
  INVTYPE_WRIST = { "Wrists", { 9 } },
  INVTYPE_HAND = { "Hands", { 10 } },
  INVTYPE_FINGER = { "Ring", { 11, 12 } },
  INVTYPE_TRINKET = { "Trinket", { 13, 14 } },
  INVTYPE_CLOAK = { "Back", { 15 } },
  INVTYPE_2HWEAPON = { "Two-hand", { 16 } },
  INVTYPE_WEAPON = { "One-hand", { 16 } },
  INVTYPE_WEAPONMAINHAND = { "Main hand", { 16 } },
  INVTYPE_WEAPONOFFHAND = { "Off hand", { 17 } },
  INVTYPE_SHIELD = { "Shield", { 17 } },
  INVTYPE_HOLDABLE = { "Off hand", { 17 } },
  INVTYPE_RANGED = { "Ranged", { 18 } },
  INVTYPE_RANGEDRIGHT = { "Ranged", { 18 } },
  INVTYPE_THROWN = { "Thrown", { 18 } },
  INVTYPE_RELIC = { "Relic", { 18 } },
}
local OFF_HAND = { INVTYPE_WEAPONOFFHAND = true, INVTYPE_SHIELD = true, INVTYPE_HOLDABLE = true }
local ONE_HAND = { INVTYPE_WEAPON = true, INVTYPE_WEAPONMAINHAND = true }

local ARMOR = { [1] = "Cloth", [2] = "Leather", [3] = "Mail", [4] = "Plate", [6] = "Shield",
  [7] = "Libram", [8] = "Idol", [9] = "Totem" }
local WEAPON = { [0] = "One-hand axe", [1] = "Two-hand axe", [2] = "Bow", [3] = "Gun", [4] = "One-hand mace",
  [5] = "Two-hand mace", [6] = "Polearm", [7] = "One-hand sword", [8] = "Two-hand sword", [10] = "Staff",
  [13] = "Fist weapon", [15] = "Dagger", [16] = "Thrown", [18] = "Crossbow", [19] = "Wand" }
local WEAPON_PLURAL = { [0] = "one-hand axes", [1] = "two-hand axes", [2] = "bows", [3] = "guns",
  [4] = "one-hand maces", [5] = "two-hand maces", [6] = "polearms", [7] = "one-hand swords",
  [8] = "two-hand swords", [10] = "staves", [13] = "fist weapons", [15] = "daggers", [16] = "thrown weapons",
  [18] = "crossbows", [19] = "wands" }

-- What each class can wear and wield (class IDs: 1 Warrior, 2 Paladin, 3 Hunter, 4 Rogue,
-- 5 Priest, 7 Shaman, 8 Mage, 9 Warlock, 11 Druid). Armor: the heaviest type, and the level
-- a heavier one opens up. Weapons: every type the class can learn.
local function set(...) local t = {} for i = 1, select("#", ...) do t[select(i, ...)] = true end return t end
local CLASS = {
  [1] = { armor = 3, heavier = 4, at = 40, shield = true, weapons = set(0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18) },
  [2] = { armor = 3, heavier = 4, at = 40, shield = true, relic = 7, weapons = set(0, 1, 4, 5, 6, 7, 8) },
  [3] = { armor = 2, heavier = 3, at = 40, weapons = set(0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18) },
  [4] = { armor = 2, weapons = set(2, 3, 4, 7, 13, 15, 16, 18) },
  [5] = { armor = 1, weapons = set(4, 10, 15, 19) },
  [7] = { armor = 2, heavier = 3, at = 40, shield = true, relic = 9, weapons = set(0, 1, 4, 5, 10, 13, 15) },
  [8] = { armor = 1, weapons = set(7, 10, 15, 19) },
  [9] = { armor = 1, weapons = set(7, 10, 15, 19) },
  [11] = { armor = 2, relic = 8, weapons = set(4, 5, 10, 13, 15) },
}

-- Resistances in the stats table, and their names.
local RESIST = { RESISTANCE2_NAME = "fire", RESISTANCE3_NAME = "nature", RESISTANCE4_NAME = "frost",
  RESISTANCE5_NAME = "shadow", RESISTANCE6_NAME = "arcane" }

---------------------------------------------------------------------------
-- What you're wearing, read from the game: { [slot] = itemID }.
---------------------------------------------------------------------------

local worn
local function readWorn()
  worn = {}
  for slot = 1, 18 do
    local id = GetInventoryItemID and GetInventoryItemID("player", slot)
    if id then worn[slot] = id end
  end
  return worn
end
function ns.ClearWorn() worn = nil end

-- A worn piece's name, level and quality, or false while its info loads.
local function wornPiece(slot)
  local id = (worn or readWorn())[slot]
  if not id then return nil end
  local name, _, quality, level, _, _, _, _, equipLoc, _, _, _, subID, _, _, setID = C_Item.GetItemInfo(id)
  if not name then
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(id) end
    return false
  end
  return { id = id, name = name, quality = quality, level = level or 0, equipLoc = equipLoc, subID = subID, setID = setID }
end

-- How many pieces of a set you're wearing.
local function setCount(setID)
  if not setID or setID == 0 then return 0 end
  local n = 0
  for slot = 1, 18 do
    local p = wornPiece(slot)
    if p and p.setID == setID then n = n + 1 end
  end
  return n
end

local function className() return (ns.Me() or {}).class or "your class" end

-- Why this character can't wear it, or nil when it can.
local function cantWear(item, cls, level)
  local c = CLASS[cls]
  if not c then return nil end
  local sub, loc = item.subclassID, item.equipLoc
  if item.classID == 4 then
    if loc == "INVTYPE_CLOAK" then return nil end
    if sub == 6 and not c.shield then return "Shields", nil end
    if (sub == 7 or sub == 8 or sub == 9) and c.relic ~= sub then return ARMOR[sub] .. "s", nil end
    if sub >= 1 and sub <= 4 then
      if sub > (c.heavier or c.armor) then return ARMOR[sub], nil end
      if sub > c.armor and level < c.at then return ARMOR[sub], c.at end
    end
  elseif item.classID == 2 then
    if WEAPON[sub] and not c.weapons[sub] then return WEAPON_PLURAL[sub], nil end
  end
  return nil
end

local function resistOf(link)
  local get = (C_Item and C_Item.GetItemStats) or rawget(_G, "GetItemStats")
  if not (get and link) then return nil end
  local ok, stats = pcall(get, link)
  if not ok or type(stats) ~= "table" then return nil end
  local best, amount
  for key, name in pairs(RESIST) do
    local n = stats[key]
    if type(n) == "number" and n > 0 and (not amount or n > amount) then best, amount = name, n end
  end
  return best
end

-- The open quests that need this piece, by name (a quest can have several versions).
local function questsNeeding(itemID)
  if not (Q.Available() and Q.ready) then return nil end
  local rels = Q.ForItem(itemID)
  for _, r in ipairs(rels or {}) do
    if r.how == "needs" and Q.Status(r.q) == "open" then return r.q.name end
  end
end

---------------------------------------------------------------------------
-- The comparison. Returns a table the Bank tab and tooltips read:
--   kind: wearing | worse | same | better | set | empty | cantwear | offhand | onehand
--         | twohand | trinket | looks | resist | quest
--   slot (name shown), level, worn = { name, level, quality } when there is one.
-- nil for anything that isn't gear you put on.
---------------------------------------------------------------------------

function ns.GearInfo(itemID, item)
  if not (item and (item.classID == 2 or item.classID == 4)) then return nil end
  local where = SLOTS[item.equipLoc or ""]
  if not where then return nil end
  -- Fishing poles and odd weapons aren't for fighting; the general rules judge them.
  if item.classID == 2 and not WEAPON[item.subclassID] then return nil end
  local me = ns.Me() or {}
  local level = me.level or 1
  local g = { slot = where[1], level = item.itemLevel or 0, armor = item.classID == 4 and ARMOR[item.subclassID] or nil }

  -- The piece you have on right now.
  for _, slot in ipairs(where[2]) do
    if (worn or readWorn())[slot] == itemID then g.kind = "wearing" return g end
  end

  local quest = questsNeeding(itemID)
  if quest then g.kind, g.quest = "quest", quest return g end

  local cant, at = cantWear(item, me.classID, level)
  if cant then g.kind, g.cant, g.at = "cantwear", cant, at return g end

  if item.equipLoc == "INVTYPE_TRINKET" then g.kind = "trinket" return g end
  if (item.itemLevel or 0) <= 1 then g.kind = "looks" return g end

  -- The piece you're wearing there: the weaker of two rings, or of two trinkets.
  local pick
  for _, slot in ipairs(where[2]) do
    local p = wornPiece(slot)
    if p == false then return nil end -- still loading
    if not p then pick = nil g.kind = "empty" break end
    if not pick or p.level < pick.level then pick = p end
  end
  local main = wornPiece(16)
  if main == false then return nil end
  local twoHanded = main and main.equipLoc == "INVTYPE_2HWEAPON"

  -- Off hands and one-hand weapons beside a two-hander, and the other way round.
  if twoHanded and OFF_HAND[item.equipLoc] then
    g.kind, g.worn = "offhand", { name = main.name, level = main.level, quality = main.quality }
    return g
  end
  if twoHanded and ONE_HAND[item.equipLoc] then
    g.kind, g.worn = "onehand", { name = main.name, level = main.level, quality = main.quality }
    return g
  end
  if item.equipLoc == "INVTYPE_2HWEAPON" and main and not twoHanded then
    g.kind, g.worn = "twohand", { name = main.name, level = main.level, quality = main.quality }
    return g
  end
  if g.kind == "empty" then return g end
  if not pick then g.kind = "empty" return g end

  g.worn = { name = pick.name, level = pick.level, quality = pick.quality }
  local resist = resistOf(item.link)
  if resist then g.kind, g.resist = "resist", resist return g end
  if g.level < pick.level then g.kind = "worse"
  elseif g.level == pick.level then g.kind = "same"
  elseif setCount(pick.setID) >= 2 then g.kind = "set"
  else g.kind = "better" end
  return g
end

-- The verdict for gear, from the comparison: key, reason. nil to use the general rules.
function ns.GearVerdict(itemID, item, g)
  if not g then return nil end
  local level = (ns.Me() or {}).level or 1
  if (item.reqLevel or 0) > level and g.kind ~= "cantwear" then return nil end
  local money, sell = ns.Money, item.sellPrice or 0
  local vendor = sell > 0 and (" Vendor it for " .. money(sell) .. ".") or ""
  local w = g.worn
  local k = g.kind
  if k == "wearing" then
    return "KEEP", "You're wearing it."
  elseif k == "quest" then
    return "KEEP", g.quest .. " needs it, and you haven't done that quest yet. Keep it until you turn it in."
  elseif k == "cantwear" then
    if g.at then
      return "KEEP", g.cant .. ": a " .. className() .. " can wear it from level " .. g.at .. "."
    end
    return "SELL", g.cant .. ", which a " .. className() .. " can't use." .. vendor
  elseif k == "trinket" then
    return "CALL", "A trinket: it's worth what it does, not its item level. Keep it if you use that."
  elseif k == "looks" then
    return "CALL", "Item level 1, so it's worn for its look or its effect, not its stats. Keep it if you like it."
  elseif k == "offhand" then
    return "CALL", "An off hand, but you use a two-hand weapon (" .. w.name .. "). Keep it only if you'd pair it with a one-hand weapon."
  elseif k == "onehand" then
    return "CALL", "A one-hand weapon, but you use a two-hand weapon (" .. w.name .. "). Keep it only if you'd pair it with an off hand."
  elseif k == "twohand" then
    return "CALL", "A two-hand weapon, item level " .. g.level .. ". You use " .. w.name .. " and an off hand, so compare it against both."
  elseif k == "empty" then
    return "KEEP", "You have nothing in your " .. g.slot:lower() .. " slot. Put it on."
  elseif k == "resist" then
    return "CALL", "It has " .. g.resist .. " resistance. Keep it if you go where that matters, like a raid that hits with " .. g.resist .. "."
  elseif k == "worse" then
    return "SELL", "Worse than your " .. w.name .. ": item level " .. g.level .. " against " .. w.level .. "." .. vendor
  elseif k == "same" then
    return "CALL", "The same item level as your " .. w.name .. " (" .. g.level .. "). Compare the stats and keep the one that suits you."
  elseif k == "set" then
    return "CALL", "Higher than your " .. w.name .. " (" .. g.level .. " against " .. w.level .. "), but that's part of a set you wear. Taking it off may cost you the set bonus."
  elseif k == "better" then
    return "CALL", "Higher than your " .. w.name .. ": item level " .. g.level .. " against " .. w.level .. ". Try it on, and if the stats suit you, wear it."
  end
end

---------------------------------------------------------------------------
-- How the Bank tab groups gear, and the short line under each piece's name.
---------------------------------------------------------------------------

ns.GEAR_GROUPS = {
  { key = "sell",  label = "Sell",        short = "Sell",        color = { 0.79, 0.72, 0.60 } },
  { key = "quest", label = "For a quest", short = "For a quest", color = { 1.00, 0.82, 0.12 } },
  { key = "try",   label = "Try it on",   short = "Try on",      color = { 0.30, 0.80, 0.42 } },
  { key = "call",  label = "Your call",   short = "Your call",   color = { 1.00, 0.62, 0.18 } },
  { key = "keep",  label = "Keep",        short = "Keep",        color = { 0.56, 0.72, 0.92 } },
}
ns.GEAR_GROUP = {}
for i, g in ipairs(ns.GEAR_GROUPS) do g.order = i ns.GEAR_GROUP[g.key] = g end

function ns.GearGroup(v)
  local key, g = v.key, v.gear
  if key == "VENDOR" or key == "AUCTION" or key == "DELETE" then return "sell" end
  if (g and g.kind == "quest") or v.live then return "quest" end
  if key == "KEEP" or key == "KEPT" then return "keep" end
  if g and g.kind == "better" then return "try" end
  return "call"
end

-- The line under the name: the slot, then what it's up against.
function ns.GearLine(v)
  local g = v.gear
  if not g then return nil end
  local k, w = g.kind, g.worn
  if k == "wearing" then return g.slot .. " · you're wearing it" end
  if k == "quest" then return "For " .. g.quest end
  if k == "cantwear" then
    return g.cant .. (g.at and (" · you can wear these from level " .. g.at) or (" · a " .. className() .. " can't use these"))
  end
  if k == "trinket" then return "Trinket · worth what it does, not its item level" end
  if k == "looks" then return g.slot .. " · item level 1, worn for its look" end
  if k == "offhand" or k == "onehand" then return g.slot .. " · you use a two-hand weapon" end
  if k == "twohand" then return "Two-hand · you use a one-hand weapon and an off hand" end
  if k == "empty" then return g.slot .. " · nothing worn there" end
  if k == "resist" then return g.slot .. " · " .. g.resist .. " resistance" end
  if k == "set" then return g.slot .. " · you wear " .. w.name .. ", part of a set" end
  return g.slot .. " · you wear " .. w.name
end

-- The same with the comparison in words, for rows that don't show the two levels.
function ns.GearShort(v)
  local g = v.gear
  if not g then return nil end
  local k, w = g.kind, g.worn
  if k == "worse" then return g.slot .. " · worse than your " .. w.name .. ", " .. g.level .. " against " .. w.level end
  if k == "same" then return g.slot .. " · same level as your " .. w.name .. ", " .. w.level end
  if k == "better" then return g.slot .. " · higher than your " .. w.name .. ", " .. g.level .. " against " .. w.level end
  if k == "set" then return g.slot .. " · your " .. w.name .. " is part of a set you wear" end
  return ns.GearLine(v)
end

-- Two item levels side by side make sense for these.
function ns.GearCompares(g)
  return g and g.worn and (g.kind == "worse" or g.kind == "same" or g.kind == "better" or g.kind == "set"
    or g.kind == "resist") and true or false
end

-- Is this item gear you put on, by its info alone (for the bank's Gear only view)?
function ns.IsGear(itemID)
  local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(itemID)
  return (classID == 2 or classID == 4) and SLOTS[equipLoc or ""] ~= nil
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
events:SetScript("OnEvent", function()
  worn = nil
  ns.Refresh()
end)
