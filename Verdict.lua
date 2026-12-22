-- Verdict: one plain answer per item, and the reason in a sentence.

local _, ns = ...
local Q = ns.Quests

-- Verdict keys, their labels and colors, in the order the window lists them.
ns.VERDICTS = {
  { key = "DELETE",   label = "Delete",       color = { 1.00, 0.42, 0.37 } },
  { key = "VENDOR",   label = "Vendor",       color = { 0.73, 0.71, 0.66 } },
  { key = "AUCTION",  label = "Auction house", color = { 0.42, 0.82, 0.48 } },
  { key = "ALT",      label = "Send to alt",  color = { 0.71, 0.55, 1.00 } },
  { key = "OPTIONAL", label = "Optional",     color = { 0.44, 0.71, 1.00 } },
  { key = "CHECK",    label = "Check",        color = { 1.00, 0.62, 0.18 } },
  { key = "CALL",     label = "Your call",    color = { 0.91, 0.83, 0.42 } },
  { key = "KEPT",     label = "Kept by you",  color = { 0.925, 0.902, 0.847 } },
  { key = "KEEP",     label = "Keep",         color = { 0.925, 0.902, 0.847 } },
}
ns.VERDICT = {}
for i, v in ipairs(ns.VERDICTS) do v.order = i ns.VERDICT[v.key] = v end
-- Notes are written with the page's words; map them.
local NOTE_KEY = { ["SEND TO ALT"] = "ALT", ["YOUR CALL"] = "CALL" }

local RECIPE_PROF = { [1] = "Leatherworking", [2] = "Tailoring", [3] = "Engineering", [4] = "Blacksmithing",
  [5] = "Cooking", [6] = "Alchemy", [7] = "First Aid", [8] = "Enchanting", [9] = "Fishing" }

local function money(copper)
  copper = copper or 0
  if copper <= 0 then return "nothing" end
  local g, s, c = math.floor(copper / 10000), math.floor(copper / 100) % 100, copper % 100
  local parts = {}
  if g > 0 then parts[#parts + 1] = g .. "g" end
  if s > 0 then parts[#parts + 1] = s .. "s" end
  if c > 0 and g == 0 then parts[#parts + 1] = c .. "c" end
  return table.concat(parts, " ")
end
ns.Money = money

local function joinNames(names)
  if #names <= 1 then return names[1] end
  return table.concat(names, ", ", 1, #names - 1) .. " or " .. names[#names]
end

local function sendTo(what, profs)
  local who = ns.WhoHas(unpack(profs))
  local profText = joinNames(profs):gsub(" or ", " or ")
  local seller = ns.AuctionAlt and ns.AuctionAlt()
  if #who > 0 then
    return "ALT", what .. ": mail it to " .. joinNames(who) .. " (" .. profText .. ")"
      .. (seller and (", or to " .. seller .. " to sell on the auction house") or "") .. "."
  end
  if seller then
    return "CALL", what .. " for " .. profText .. ". None of your characters with it has logged in with Purrge yet, so mail it to " .. seller .. " to sell, or hold it."
  end
  return "CALL", what .. " for " .. profText .. ". None of your other characters with it has logged in with this addon yet, so sell it or hold it."
end

-- Read the item's tooltip for "Already known" (pets, toys, recipes you've learned).
local knownCache = {}
local function alreadyKnown(itemID, holding)
  if knownCache[itemID] ~= nil then return knownCache[itemID] end
  local entry = (holding.bags or (ns.bankOpen and holding.bank))
  local slot = entry and entry.slots and entry.slots[1]
  if not (slot and C_TooltipInfo and C_TooltipInfo.GetBagItem) then return nil end
  local ok, data = pcall(C_TooltipInfo.GetBagItem, slot[1], slot[2])
  local known = false
  if ok and data and data.lines then
    for _, line in ipairs(data.lines) do
      if line.leftText == ITEM_SPELL_KNOWN then known = true break end
    end
  end
  knownCache[itemID] = known
  return known
end

---------------------------------------------------------------------------
-- Quest part of the verdict. Returns verdict, reason, quest list, and whether it is a live need.
---------------------------------------------------------------------------

local function questVerdict(itemID, classID, count)
  if not Q.Available() then return nil end
  local rels, anyAtAll = Q.ForItem(itemID)
  local isQuestItem = classID == 12
  for _, r in ipairs(rels) do
    if r.how == "starts" then isQuestItem = true end
  end
  -- Library books: the librarian's quest only shows up when you bring the book.
  local r1 = rels[1]
  if r1 and r1.q.book then
    local fin = Q.Finisher(r1.q)
    if Q.Status(r1.q) == "done" then
      return "DELETE", "A library book you've already handed in. A second copy counts for nothing.", rels
    end
    local where = fin and fin.name and (" to " .. fin.name .. (fin.area and (" in " .. Q.ZoneName(fin.area)) or "")) or " to your faction's librarian"
    return "KEEP", "A library book. Hand it in" .. where .. ": every book counts toward the Friend of the Library rewards.", rels, "book"
  end

  if #rels == 0 then
    if isQuestItem and anyAtAll then
      return "DELETE", "Only characters of another race or class can use the quest it's for.", rels
    end
    if isQuestItem and Q.ready then
      return "CHECK", "No quest database knows what this is for yet. Keep it until you find out.", rels
    end
    return nil
  end

  -- In the log, or the next step of a chain that is underway: keep, and say so.
  for _, r in ipairs(rels) do
    local st = Q.Status(r.q)
    if st == "log" then
      if r.how == "starts" then
        -- Some starters are handed in with the quest, so while it's in the log, keep it.
        return "KEEP", "It started " .. r.q.name .. ", which is in your quest log. Keep it until you turn that in.", rels, "log"
      end
      return "KEEP", "Needed for " .. r.q.name .. ", which is in your quest log.", rels, "log"
    end
  end
  for _, r in ipairs(rels) do
    if Q.Status(r.q) == "open" and r.how ~= "starts" then
      local pre = Q.ChainUnderway(r.q)
      if pre then
        local preInfo = Q.Info(pre)
        return "KEEP", "The next step of your chain, " .. r.q.name .. ", needs it (" .. (preInfo and preInfo.name or "the step before") .. " is in your quest log).", rels, "chain"
      end
    end
  end

  local open = {}
  for _, r in ipairs(rels) do
    local st = Q.Status(r.q)
    if st == "open" then open[#open + 1] = r end
  end

  -- Handed to you by a quest that's neither in your log nor done: you dropped that quest.
  local allGiven = #open > 0
  for _, r in ipairs(open) do
    if r.how ~= "given" then allGiven = false end
  end
  if allGiven then
    return "CHECK", "It came from " .. open[1].q.name .. ", which isn't in your quest log and isn't done. If you abandoned it, delete this: taking the quest again gives you a new one.", rels
  end

  if #open == 0 then
    if not isQuestItem then return nil end
    local r = rels[1]
    local st = Q.Status(r.q)
    if r.how == "starts" and st == "log" then
      return "DELETE", "You've already started " .. r.q.name .. " with it.", rels
    end
    if st == "closed" then
      return "DELETE", "It was for " .. r.q.name .. ", which you can no longer get: you did the other version.", rels
    end
    return "DELETE", "It was for " .. r.q.name .. ", which you've turned in.", rels
  end

  -- Quests you haven't started. Trade goods for far-off quests (cloth donations and the like)
  -- are judged as trade goods instead.
  if not isQuestItem then return nil end
  -- Keep it when the quest is ahead of you or right at your level; otherwise it's optional.
  local level = ns.Me().level or 1
  for _, r in ipairs(open) do
    if (r.q.reqLevel or 0) > level then
      return "KEEP", "For " .. r.q.name .. ", which you can pick up at level " .. r.q.reqLevel .. ".", rels, "open"
    end
  end
  for _, r in ipairs(open) do
    if (r.q.level or 0) >= level - 4 then
      return "KEEP", "You haven't done " .. r.q.name .. " yet, and it's at your level.", rels, "open"
    end
  end
  local r = open[1]
  local gray = Q.Trivial(r.q) and " It's gray for you now." or ""
  return "OPTIONAL", "Only for " .. r.q.name .. " (level " .. (r.q.level or "?") .. "), which you haven't started." .. gray .. " Keep it only if you want that quest.", rels, "open"
end

---------------------------------------------------------------------------
-- Everything else, by type.
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- ItemTree (optional): what an item is used for, from its own database of recipes,
-- tools, quests and vendors. Purrge asks it before ever saying to get rid of something.
---------------------------------------------------------------------------

local function itemTree(itemID, link)
  local api = rawget(_G, "ItemTreeAPI")
  if type(api) ~= "table" or api.version ~= 1 or not api.IsReady or not api.IsReady() then return nil end
  local ok, facts = pcall(api.GetItemFacts, itemID, link)
  if not ok or type(facts) ~= "table" or type(facts.keep) ~= "table" then return nil end
  return facts
end

local USE_WORDS = { reagent = "a crafting reagent", tool = "a profession tool", teaches = "it teaches something",
  lock = "it opens something", quest = "a quest needs it", spell = "a class ability uses it" }

-- ItemTree's reason in a few words: its own reason lines, else the kinds of use it knows.
local function itemTreeWhy(facts)
  local lines = facts.keep.lines or {}
  if #lines > 1 then
    local parts = {}
    for i = 2, #lines do parts[#parts + 1] = lines[i] end
    return table.concat(parts, "; ")
  end
  local parts = {}
  for kind, n in pairs((facts.uses and facts.uses.kinds) or {}) do
    if type(n) == "number" and n > 0 and USE_WORDS[kind] then parts[#parts + 1] = USE_WORDS[kind] end
  end
  table.sort(parts)
  return #parts > 0 and table.concat(parts, ", ") or nil
end

-- Does ItemTree know a use still ahead? Returns "mine" (a use of this character's,
-- which ItemTree keeps it for), "any" (a use for someone), or nil.
local function itemTreeUse(facts)
  if not facts or facts.keep.never or facts.keep.off then return nil end
  if facts.keep.byUse then return "mine" end
  if facts.uses and (facts.uses.current or 0) > 0 then return "any" end
  return nil
end

-- ItemTree confirms the item has no use at all: its verdict is a sale and it knows none.
local function itemTreeNoUse(facts)
  if not facts or facts.keep.byUse then return false end
  local state = facts.keep.state
  return (state == "vendor" or state == "worthless" or state == "sell") and (facts.uses and (facts.uses.current or 0) == 0)
end
ns.ItemTreeFacts = itemTree

---------------------------------------------------------------------------
-- Morrowgrain farming: with an Evergreen Pouch, Tharlendris Seeds and Un'Goro Soil grow
-- Morrowgrain, which Darnassus takes for reputation. Holding the pouch means you farm it.
---------------------------------------------------------------------------

local POUCH = 11020
local MORROW_FARM = {
  [11020] = "Your Evergreen Pouch: with Tharlendris Seeds and Un'Goro Soil it grows Morrowgrain for Darnassus reputation.",
  [11022] = "Seeds for your Evergreen Pouch: with Un'Goro Soil it grows Morrowgrain from them.",
  [11018] = "Soil for your Evergreen Pouch: with Tharlendris Seeds it grows Morrowgrain from it.",
  [11040] = "Morrowgrain from your Evergreen Pouch: turn it in for Darnassus reputation.",
}

-- Profession tools: white gear (or trade goods) a profession needs in your bags. The
-- general rules would call them junk. Names checked against QuestieDB 2026-12-14.
local TOOLS = {
  [2901] = { "Mining", "Mining Pick: you need it in your bags to mine." },
  [7005] = { "Skinning", "Skinning Knife: you need it in your bags to skin." },
  [5956] = { "Blacksmithing", "Blacksmith Hammer: most Blacksmithing recipes need it in your bags." },
  [6219] = { "Engineering", "Arclight Spanner: many Engineering recipes need it in your bags." },
  [10498] = { "Engineering", "Gyromatic Micro-Adjustor: some Engineering recipes need it in your bags." },
  [9149] = { "Alchemy", "Philosopher's Stone: Alchemy transmutes, like Arcanite, need it in your bags." },
  [6218] = { "Enchanting", "Runed Copper Rod: Enchanting recipes need a rod in your bags." },
  [6339] = { "Enchanting", "Runed Silver Rod: Enchanting recipes need a rod in your bags." },
  [11130] = { "Enchanting", "Runed Golden Rod: Enchanting recipes need a rod in your bags." },
  [11145] = { "Enchanting", "Runed Truesilver Rod: Enchanting recipes need a rod in your bags." },
  [16207] = { "Enchanting", "Runed Arcanite Rod: Enchanting recipes need a rod in your bags." },
  [6256] = { "Fishing", "A fishing pole." },
  [6365] = { "Fishing", "A fishing pole." },
  [6366] = { "Fishing", "A fishing pole." },
  [6367] = { "Fishing", "A fishing pole." },
  [12225] = { "Fishing", "A fishing pole." },
  [19022] = { "Fishing", "A fishing pole." },
  [19970] = { "Fishing", "A fishing pole." },
}

-- Trade goods filed as "other", where the item itself says which craft uses it.
local MATERIAL_PROF = {
  [4471] = "Cooking",   -- Flint and Tinder: lights a Basic Campfire
  [3713] = "Cooking",   -- Soothing Spices
  [3371] = "Alchemy",   -- Empty Vial
  [3372] = "Alchemy",   -- Leaded Vial
  [8925] = "Alchemy",   -- Crystal Vial
  [18256] = "Alchemy",  -- Imbued Vial
  [12363] = "Alchemy",  -- Arcane Crystal: the Arcanite transmute
}

-- What using the item does, by the name of its spell ("Use: ..."), or nil.
local function useOf(itemID)
  if not GetItemSpell then return nil end
  local ok, name = pcall(GetItemSpell, itemID)
  return ok and type(name) == "string" and name ~= "" and name or nil
end

local function typeVerdict(itemID, item, holding)
  local me = ns.Me()
  local level = me.level or 1
  local quality, classID, subID = item.quality or 1, item.classID, item.subclassID
  local req, sell = item.reqLevel or 0, item.sellPrice or 0

  if quality == 0 then return "SELL", "Gray item, only worth vendoring (" .. money(sell) .. ")." end
  local tool = TOOLS[itemID]
  if tool then
    if ns.HasProfession(tool[1]) then return "KEEP", tool[2] .. " You have " .. tool[1] .. "." end
    local v, why = sendTo(tool[1] .. " tool", { tool[1] })
    return v, tool[2] .. " " .. why
  end
  if itemID == 6265 then return "KEEP", "Soul shards. Keep 10 to 15 and let the rest go." end
  if classID == 13 then return "KEEP", "Key: it opens a dungeon or door." end

  if classID == 1 then
    if level < 60 then return "KEEP", "Bag. Equip it, or sell it once you have bigger bags." end
    return "CALL", "Spare bag. Sells for " .. money(sell) .. ", or give it to a lower-level character."
  end

  if classID == 9 then
    local prof = RECIPE_PROF[subID]
    if alreadyKnown(itemID, holding) then
      if prof then
        local who = ns.WhoHas(prof)
        if #who > 0 then return "ALT", "You already know this recipe. Mail it to " .. joinNames(who) .. " (" .. prof .. ") or sell it." end
      end
      return "SELL", "You already know this recipe. Sell it on the auction house."
    end
    if prof and ns.HasProfession(prof) then return "KEEP", "Learn it (" .. prof .. "), then it's gone from your bags." end
    if prof then
      local v, why = sendTo(prof .. " recipe", { prof })
      return v, why
    end
    return "SELL", "A recipe nobody on your account uses. Sell it on the auction house."
  end

  if classID == 0 then
    local trivialItem = level >= 30 and req > 0 and level - req >= 25
    if subID == 5 then
      if trivialItem then return "SELL", "Low-level food or drink. Your level " .. level .. " character has much better." end
      return "KEEP", "Food or drink at your level."
    end
    if subID == 1 or subID == 2 or subID == 3 or subID == 4 or subID == 7 then
      if trivialItem then return "SELL", "Low-level potion, scroll or bandage. Too weak for this character now." end
      return "KEEP", "Potion, scroll or bandage you can still use."
    end
    local use = useOf(itemID)
    if use then return "KEEP", "You can use it: " .. use .. "." end
    return "CALL", "A consumable with no use Purrge can find. Keep it only if you know what it's for."
  end

  if classID == 2 or classID == 4 then
    -- Green and better: judged against what you wear. White gear keeps the rules below.
    if quality >= 2 and ns.GearVerdict then
      local key, why = ns.GearVerdict(itemID, item, item.gear)
      if key then return key, why end
    end
    if item.bindType == 1 and req == 0 and quality >= 3 then
      return "CALL", "Bind-on-pickup gear. If you no longer wear it, vendor it for " .. money(sell) .. "."
    end
    if req > 0 and level - req >= 10 then
      if quality <= 1 and not itemTreeNoUse(itemTree(itemID, item.link)) then
        return "CALL", "White gear for level " .. req .. ". Nothing Purrge can check confirms it has no other use, so it's your call. It vendors for " .. money(sell) .. "."
      end
      return "SELL", "Gear for level " .. req .. ". You're " .. level .. ". Vendor it for " .. money(sell) .. " or put it on the auction house."
    end
    if quality >= 2 and level < req then return "KEEP", "An upgrade for later: you can wear it at level " .. req .. "." end
    if quality <= 1 and level >= 5 then
      local use = useOf(itemID)
      if use then
        return "CALL", "White gear with a use: " .. use .. ". Keep it if you use that; otherwise vendor it for " .. money(sell) .. "."
      end
      if itemTreeNoUse(itemTree(itemID, item.link)) then
        return "SELL", "White gear with no special effect, and ItemTree knows no use for it. Vendor it for " .. money(sell) .. "."
      end
      return "CALL", "White gear with no special effect Purrge can see. Nothing confirms it has no other use, so it's your call. It vendors for " .. money(sell) .. "."
    end
    return "CALL", "Gear" .. (req > 0 and (" for level " .. req) or "") .. ". Keep it if you wear it or plan to. Otherwise vendor it for " .. money(sell) .. "."
  end

  if classID == 7 then
    if subID == 9 then
      if ns.HasProfession("Alchemy") then return "KEEP", "Herb, gathered by Herbalism. Used in Alchemy, which you have." end
      return sendTo("Herb, gathered by Herbalism", { "Alchemy" })
    end
    if subID == 5 then
      if ns.HasProfession("Tailoring") then return "KEEP", "Cloth for your Tailoring." end
      return sendTo("Cloth", { "Tailoring" })
    end
    if subID == 6 then
      if ns.HasProfession("Leatherworking") then return "KEEP", "Leather, gathered by Skinning. Used in Leatherworking, which you have." end
      return sendTo("Leather, gathered by Skinning", { "Leatherworking" })
    end
    if subID == 7 then
      if ns.HasProfession("Blacksmithing") or ns.HasProfession("Engineering") or ns.HasProfession("Mining") then
        return "KEEP", "Ore, metal or stone, from Mining. Used in your crafting."
      end
      return sendTo("Ore, metal or stone, from Mining", { "Blacksmithing", "Engineering", "Mining" })
    end
    if subID == 12 then
      if ns.HasProfession("Enchanting") then return "KEEP", "Material for your Enchanting." end
      return sendTo("Enchanting material", { "Enchanting" })
    end
    if subID == 8 then
      if ns.HasProfession("Cooking") then return "KEEP", "Cooking ingredient." end
      return sendTo("Cooking ingredient", { "Cooking" })
    end
    local prof = MATERIAL_PROF[itemID]
    if prof then
      if ns.HasProfession(prof) then return "KEEP", "Used in " .. prof .. ", which you have." end
      return sendTo(prof .. " material", { prof })
    end
    return "KEEP", "A general crafting material several professions use, so Purrge keeps it."
  end

  if classID == 5 then return "KEEP", "Reagent." end

  if classID == 15 then
    if alreadyKnown(itemID, holding) then
      return "DELETE", "You've already learned this, so the item itself does nothing more. Delete it or vendor it for " .. money(sell) .. "."
    end
    if subID == 2 then return "KEEP", "A companion pet you can summon." end
    if subID == 5 then return "KEEP", "A mount." end
    if subID == 3 then return "KEEP", "A holiday item." end
    local use = useOf(itemID)
    if use then return "KEEP", "You can use it: " .. use .. "." end
    return "CALL", "Purrge can't find a use or a quest for it. It may be a Forever item Purrge doesn't know yet, so keep it if you're not sure."
      .. (sell > 0 and (" It sells for " .. money(sell) .. ".") or "")
  end

  return "CALL", "No rule covers this kind of item. Your call."
end

---------------------------------------------------------------------------
-- Public: verdict for an item this character holds (or would hold).
---------------------------------------------------------------------------

---------------------------------------------------------------------------
-- Sell: to a vendor, or on the auction house.
---------------------------------------------------------------------------

-- The item's auction price from your price addons: Auctionator first, then Auctioneer.
-- Returns price, a phrase naming where it came from ("Auctionator's last price, 3 days
-- ago"), or nil when neither has seen it.
local function call(fn, ...)
  if not fn then return nil end
  local ok, a = pcall(fn, ...)
  if ok then return a end
end

local function auctionator(itemID, link)
  local api = Auctionator and Auctionator.API and Auctionator.API.v1
  if not api then return nil end
  local price = link and call(api.GetAuctionPriceByItemLink, "Purrge", link)
  if not price then price = call(api.GetAuctionPriceByItemID, "Purrge", itemID) end
  if type(price) ~= "number" or price <= 0 then return nil end
  -- Days since Auctionator saw it; nil once it's over three weeks.
  local age = link and call(api.GetAuctionAgeByItemLink, "Purrge", link)
  if age == nil then age = call(api.GetAuctionAgeByItemID, "Purrge", itemID) end
  local when
  if type(age) ~= "number" then when = "over three weeks ago"
  elseif age < 1 then when = "today"
  elseif age < 2 then when = "yesterday"
  else when = math.floor(age) .. " days ago" end
  return price, "Auctionator's last price (" .. when .. ")"
end

local function auctioneer(link)
  local api = AucAdvanced and AucAdvanced.API
  if not (api and link) then return nil end
  local price = call(api.GetMarketValue, link)
  if type(price) ~= "number" or price <= 0 then return nil end
  return math.floor(price), "Auctioneer's market price"
end

local function auctionPrice(itemID, link)
  local price, source = auctionator(itemID, link)
  if price then return price, source end
  return auctioneer(link)
end
ns.AuctionPrice = auctionPrice

-- Bound to you, by what the bags said, or always (bind on pickup, quest items).
local function bound(item, holding)
  if (holding.bags and holding.bags.bound) or (holding.bank and holding.bank.bound) then return true end
  return item.bindType == 1 or item.bindType == 4
end

-- The auction house takes 5%; it has to beat the vendor by half again and 5s, or the
-- trip isn't worth it.
local function worthListing(price, sell)
  local net = price * 0.95
  return net >= sell * 1.5 and net - sell >= 500
end

-- Turns a "SELL" into "VENDOR" or "AUCTION", and says where in the reason.
local function sellWhere(itemID, item, holding, why)
  local sell = item.sellPrice or 0
  local vendorText = "Vendor it for " .. money(sell) .. "."
  why = why or ""
  local mentionsAH = why:find("auction house") ~= nil
  local function forVendor(extra)
    local text = why:gsub(" or put it on the auction house", "")
    text = text:gsub("Sell (%a+) on the auction house", "Vendor %1 for " .. money(sell))
    if not text:lower():find("vendor") and sell > 0 then text = text .. " " .. vendorText end
    if extra then text = text .. " " .. extra end
    return "VENDOR", text
  end
  if (item.quality or 1) == 0 then return "VENDOR", why end
  if bound(item, holding) then
    return forVendor(mentionsAH and "It's bound to you, so it can't go on the auction house." or nil)
  end
  local price, source = auctionPrice(itemID, item.link)
  if price then
    if worthListing(price, sell) then
      local seller = ns.AuctionAlt and ns.AuctionAlt()
      local ah = source .. " is " .. money(price) .. ", against " .. money(sell) .. " from a vendor: put it on the auction house"
        .. (seller and (", or mail it to " .. seller .. ", your auction alt") or "") .. "."
      local text, n = why:gsub("Vendor it for [^%.]- or put it on the auction house%.", ah)
      if n == 0 then text, n = why:gsub("Vendor it for [^%.]*%.", ah) end
      if n == 0 then
        text = mentionsAH and (why .. " " .. source .. " is " .. money(price) .. "."
          .. (seller and (" Or mail it to " .. seller .. ", your auction alt.") or "")) or (why .. " " .. ah)
      end
      return "AUCTION", text, price
    end
    return forVendor(mentionsAH and (source .. " is only " .. money(price) .. ", not worth listing.") or nil)
  end
  -- No price to go on: trust the reason.
  if mentionsAH and not why:find("Vendor it") then
    local seller = ns.AuctionAlt and ns.AuctionAlt()
    return "AUCTION", why .. (seller and (" Or mail it to " .. seller .. ", your auction alt.") or "")
  end
  return forVendor()
end

local cache = {}
function ns.ClearVerdicts() wipe(cache) wipe(knownCache) end

-- Returns a table { key, why, rels, live, item } or nil while the item's info loads.
function ns.Verdict(itemID, holding)
  local cached = cache[itemID]
  if cached then return cached end
  holding = holding or ns.Holdings()[itemID] or {}

  local name, link, quality, itemLevel, reqLevel, _, _, _, equipLoc, icon, sellPrice, classID, subclassID, bindType, _, setID =
    C_Item.GetItemInfo(itemID)
  if not name then
    if C_Item.RequestLoadItemDataByID then C_Item.RequestLoadItemDataByID(itemID) end
    return nil
  end
  local item = { name = name, link = link, quality = quality, reqLevel = reqLevel, icon = icon,
    sellPrice = sellPrice, classID = classID, subclassID = subclassID, bindType = bindType,
    itemLevel = itemLevel, equipLoc = equipLoc, setID = setID }
  -- Gear, against what you're wearing in that slot.
  item.gear = ns.GearInfo and ns.GearInfo(itemID, item) or nil
  local count = ((holding.bags and holding.bags.count) or 0) + ((holding.bank and holding.bank.count) or 0)

  local v = { item = item, count = count, gear = item.gear }
  local qKey, qWhy, rels, live = questVerdict(itemID, classID, count)
  -- Trade goods a step of your Tier 0.5 chain still needs (Dark Runes and the like):
  -- the quest check leaves trade goods alone, but these are kept, and said why.
  if not qKey and Q.Available() then
    local all = Q.ForItem(itemID)
    local best
    for _, r in ipairs(all) do
      local n = ns.Tier05Step(r.q.id)
      local st = n and Q.Status(r.q)
      if n and (st == "log" or st == "open") and r.how ~= "starts" and (not best or n < best.n) then
        best = { n = n, r = r }
      end
    end
    if best then
      qKey, qWhy, rels, live = "KEEP", "For " .. best.r.q.name .. ".", all, Q.Status(best.r.q) == "log" and "log" or "open"
    end
  end
  -- Say when a quest it's kept for is a step of your Tier 0.5 chain, or repeatable.
  if qKey == "KEEP" and rels and qWhy then
    local t05, rep
    for _, r in ipairs(rels) do
      local st = Q.Status(r.q)
      if st == "log" or st == "open" then
        local n = ns.Tier05Step(r.q.id)
        if n and (not t05 or n < t05.n) then t05 = { n = n, name = r.q.name } end
        if r.q.repeatable and not rep and qWhy:find(r.q.name, 1, true) then rep = r.q.name end
      end
    end
    if t05 then
      qWhy = qWhy .. " " .. t05.name .. " is step " .. t05.n .. " of " .. ns.TIER05_STEPS .. " of your Tier 0.5 chain."
    elseif rep then
      qWhy = qWhy .. " " .. rep .. " is repeatable, so you can hand it in again."
    end
  end
  -- Your own tag says which quest it's for; Purrge's guesses don't count then.
  local tag = ns.QuestFor(itemID)
  if tag then
    v.tagged = tag
    live = Q.Status(tag.q) == "log" and "log" or "tag"
    qKey, qWhy, rels = "KEEP", "You tagged it for " .. tag.q.name .. (live == "log" and ", which is in your quest log." or ", which you haven't started."), { tag }
  end
  v.rels, v.live = rels or {}, live

  if qKey == "KEEP" and (tag or live == "log" or live == "chain" or live == "book") then
    v.key, v.why = qKey, qWhy
  elseif ns.Secrets[itemID] then
    v.key, v.why = ns.SecretVerdict(itemID)
  elseif MORROW_FARM[itemID] and (itemID == POUCH or ns.Holdings()[POUCH]) then
    v.key, v.why = "KEEP", MORROW_FARM[itemID]
  elseif ns.Notes[itemID] then
    local note = ns.Notes[itemID]
    local k, why = note[1], note[2]
    if note.when and not note.when() then
      local o = note.otherwise
      if type(o) == "function" then k, why = o() else k, why = o[1], o[2] end
    end
    v.key, v.why = NOTE_KEY[k] or k, why
  elseif qKey then
    v.key, v.why = qKey, qWhy
  else
    v.key, v.why = typeVerdict(itemID, item, holding)
  end
  -- The safety net: never say to vendor or delete what ItemTree knows a use for. A use
  -- of your own makes it a Keep; a use for anyone makes it your call. (Auction house
  -- stays: selling it there is how someone who needs it gets it.)
  if v.key == "SELL" or v.key == "DELETE" then
    local facts = itemTree(itemID, link)
    local use = itemTreeUse(facts)
    if use then
      local why = itemTreeWhy(facts)
      if use == "mine" then
        v.key, v.why = "KEEP", "ItemTree says you still have a use for it" .. (why and (": " .. why) or "") .. "."
      else
        v.key, v.why = "CALL", "ItemTree knows a use for it" .. (why and (": " .. why) or "") .. ". Keep it, sell it on the auction house, or mail it to someone who can use it."
      end
    end
  end
  if v.key == "SELL" then v.key, v.why, v.ahPrice = sellWhere(itemID, item, holding, v.why) end
  -- Purrge's own answer, then yours: a choice you made, what you did last time, or a rule.
  v.autoKey, v.autoWhy = v.key, v.why
  local choice = ns.ChoiceFor and ns.ChoiceFor(itemID, item, v)
  if choice then
    v.choice, v.key, v.why, v.mark = choice, choice.key, choice.why, choice.mark
    if v.key == "AUCTION" and not v.ahPrice then
      local _, _, price = sellWhere(itemID, item, holding, "")
      v.ahPrice = price
    end
  end
  v.tool = TOOLS[itemID] ~= nil
  v.tags = ns.TagsFor(itemID, v)
  cache[itemID] = v
  return v
end
