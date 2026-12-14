-- Hand-checked notes for items the general rules get wrong. Each was checked against
-- QuestieDB, ForeverDB and the item's own tooltip on 2026-12-13.
-- A quest in your log that needs the item still wins over a note here.

local _, ns = ...

ns.Notes = {
  [6948]   = { "KEEP", "Your hearthstone." },
  [11108]  = { "DELETE", "Faded Photograph has no use: no quest, spell or vendor takes it. It's flavor loot." },
  [11482]  = { "DELETE", "A reward from Making Sense of It. It's a readable book with no further quest." },
  [275730] = { "KEEP", "Your Arcane Censer: its Use is Magical Awareness (per ItemTree's data)." },
  [12846]  = { "CALL", "Wear it in the Plaguelands to pick up Scourgestones, which you turn in for Argent Dawn reputation. Keep it while you still want that reputation." },
  [221314] = { "DELETE", "A leftover Season of Discovery item still in the game files. Forever has no quest for it." },
  [17191]  = { "KEEP", "A reusable key: it opens the portal to inner Maraudon for your group on every run. Keep it while you still run Maraudon." },
  [9240]   = { "KEEP", "Reusable: it summons Gahz'rilla in Zul'Farrak on every run. Keep it while you still run Zul'Farrak." },
  [11022]  = { "SELL", "These seeds only grow Morrowgrain, a repeatable Darnassus reputation turn-in. Sell them on the auction house unless you farm that reputation." },
  [11020]  = { "SELL", "The Evergreen Pouch only grows Morrowgrain. It vendors for nothing, so delete it if you don't farm Morrowgrain." },
  [11018]  = { "OPTIONAL", "Un'Goro Soil feeds the Evergreen Pouch (Morrowgrain) and the quest Bungle in the Jungle. Keep it only if you're doing either." },
  [5117]   = { "OPTIONAL", "A Darkmoon Faire turn-in at Yebb Neblegear: 5 plumes buy tickets. Keep them only if you're saving up for Faire tickets." },
  [276561] = { "CHECK", "New Forever item: use it at the Ambermill Leyline Focus to create the Tome of Dalaran. No quest is linked to it yet, so keep it until you've used it." },
  [11754]  = { "KEEP", "Black Diamond is a reagent for the Libram quests. Keep it for a level 50 or higher character." },
  [260347] = { "OPTIONAL", "Starts the Forever quest Tattered Journal (level 45). Use it to start the quest, or delete it." },
  [282712] = { "KEEP", "Libram of Binding, a level 50 enchant quest item. Worth keeping, or worth a lot on the auction house." },
}

-- From the research sweep (2026-12-14): each checked against two sources among ItemTree,
-- KeepOrToss, ForeverDB, Wowhead's Forever pages, warcraft.wiki.gg and Icy Veins.
local N = ns.Notes
N[274964] = { "KEEP", "Hand in 10 to Archmage Celindra (Alliance) or Nuara Tremorhoof (Horde) in Dalaran for Dalaran reputation, then 5 at a time until Honored. After Honored, vendor them." }
N[286732] = { "KEEP", "Toss it into water for +30 Fishing for 30 minutes.",
  when = function() return ns.HasProfession("Fishing") end,
  otherwise = { "SELL", "Toss it into water for +30 Fishing for 30 minutes. You don't fish, so sell it." } }
N[280612] = { "KEEP", "A reusable light from the Duskwood quest An Unfortunate End. Forever's secrets use it too." }
N[275989] = { "KEEP", "Summons Lyn the Ignored, a hidden boss in the City of Dalaran dungeon: use it on the purple rune past Atrexis. It isn't used up." }
N[275903] = { "KEEP", "Starts a level 55 quest: use it, then take it to the druid at the summit of Mount Hyjal." }
N[272017] = { "KEEP", "With Overseer's License and the Bronzebeard Wedding Contract (from Emperor Thaurissan in Blackrock Depths), hand it to Pix Xizzix in Booty Bay for an Undermine Satchel." }
N[272018] = { "KEEP", "With Nefarion's Remit and the Bronzebeard Wedding Contract (from Emperor Thaurissan in Blackrock Depths), hand it to Pix Xizzix in Booty Bay for an Undermine Satchel." }
N[281241] = { "KEEP", "Bring 5 with 5 Winterspring Owl Feathers to Evie Whirlbrew in Everlook for a Potion of Winterspring Shrouding, which hides you from Winterspring's creatures." }
N[264108] = { "KEEP", "Bring it with an Enchanted Mageweave Pouch to Impsy in Felwood for a Coin Pouch and trade reputation. Or sell the writ on the auction house." }
N[273128] = { "KEEP", "One of three reagents for the Arcane Forge camp item (Enchanting 300, with Blueprint: Arcane Forge). You have Enchanting.",
  when = function() return ns.HasProfession("Enchanting") end,
  otherwise = function()
    local who = ns.WhoHas("Enchanting")
    if #who > 0 then
      return "ALT", "One of three reagents for the Arcane Forge camp item (Enchanting 300, with Blueprint: Arcane Forge): mail it to " .. table.concat(who, " or ") .. " (Enchanting), or sell it on the auction house."
    end
    return "SELL", "One of three reagents for the Arcane Forge camp item (Enchanting 300). None of your characters enchants, so sell it on the auction house."
  end }
N[9421] = { "KEEP", "A warlock's healthstone: an instant heal on its own cooldown, apart from potions. Use it in an emergency." }
N[8529] = { "CALL", "Each drink turns you into a skeleton, shrinks you, or gives you slow fall. People keep it for fun and safe jumps. It only vendors for 1s 75c." }
N[9250] = { "KEEP", "Starts Ship Schedules: hand it to Security Chief Bilgewhizzle in Steamwheedle Port, Tanaris. No fighting, free gold and Gadgetzan reputation." }
N[12445] = { "KEEP", "Bring it to Tinkee Steamboil at Flame Crest in Burning Steppes to finish Return to Tinkee." }
-- The warlock Dreadsteed epic mount quests.
local function warlock() return select(2, UnitClass("player")) == "WARLOCK" end
for itemID, step in pairs({ [18688] = "Imp Delivery: take it to the alchemy lab in Scholomance, then back to Gorzeeki Wildeyes in Burning Steppes",
    [18590] = "Rage of Blood wants 30, for Mor'zul Bloodbringer in Burning Steppes",
    [18802] = "sold by Gorzeeki Wildeyes in Burning Steppes" }) do
  N[itemID] = { "KEEP", "For the warlock Dreadsteed epic mount quests: " .. step .. ".",
    when = warlock,
    otherwise = { "DELETE", "Only warlocks use it, for the Dreadsteed epic mount quests." } }
end

-- Forever herb seeds (ItemTree's data, 2026-12-14): they grow in a Greenhouse, or combine
-- at a Seed Hybridizer at a camp. The game files them as herbs, which they aren't.
for _, itemID in ipairs({ 268415, 268416, 268417, 268418 }) do
  ns.Notes[itemID] = { "KEEP", "Forever herb seeds: grow them in a Greenhouse, or combine them at a Seed Hybridizer at a camp." }
end

-- Pages and chapters of The Green Hills of Stranglethorn, for Hemet Nesingwary's book quests.
for _, itemID in ipairs({ 2725, 2728, 2730, 2732, 2734, 2735, 2738, 2740, 2742, 2744, 2745, 2748, 2749, 2750, 2751, 2755, 2756, 2757, 2758, 2759 }) do
  ns.Notes[itemID] = { "KEEP", "Part of The Green Hills of Stranglethorn. Collect the pages for Hemet Nesingwary's book quests, which give gear." }
end
