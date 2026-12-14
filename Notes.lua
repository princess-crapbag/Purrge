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

-- Keys, reusable items and Forever quest items (2026-12-14). KeepOrToss's list was used
-- only to pick which items to look at; every fact here comes from ForeverDB, ItemTree,
-- MapUtils, ForeverDungeonJournal, Wowhead's Forever quest pages or warcraft.wiki.gg,
-- in Purrge's own words. None of them tells you to get rid of anything.
N[5396] = { "KEEP", "Opens the gate from Loch Modan into Searing Gorge. Reward for At Last! from Mountaineer Pebblebitty. Never used up." } -- Key to Searing Gorge
N[6893] = { "CALL", "Back-door key into Gnomeregan from Electrocutioner 6000; everyone gets one each run. Fine to let go." } -- Workshop Key
N[7146] = { "KEEP", "Opens the locked doors in Scarlet Monastery. Not used up, so keep it while you still run SM." } -- The Scarlet Key
N[8703] = { "CALL", "Calls up a Hammer of Expertise to fight with. Reward from Galvan the Ancient for Expert Blacksmith!. Keepsake only." } -- Signet of Expertise
N[9173] = { "CALL", "With it, Scooty's pad in Booty Bay sends you to Gnomeregan. Reward for Gnomer-gooooone!. Let go once you're done there." } -- Goblin Transponder
N[9241] = { "KEEP", "Use it at the altar atop Jintha'Alor in the Hinterlands to make the Mallet of Zul'Farrak, which summons Gahz'rilla." } -- Sacred Mallet
N[10790] = { "KEEP", "Lets a Gnome engineer learn from Gnome trainers. Wears off; the trainer renews it. Keep while you're a Gnome engineer." } -- Gnome Engineer Membership Card
N[10791] = { "KEEP", "Lets a Goblin engineer learn from Goblin trainers. Wears off; the trainer renews it. Keep while you're a Goblin engineer." } -- Goblin Engineer Membership Card
N[11000] = { "KEEP", "Master key to Blackrock Depths: opens its doors and shortcuts. Reward for Dark Iron Legacy. Never used up." } -- Shadowforge Key
N[11078] = { "KEEP", "Opens the Relic Coffer doors in the Black Vault of Blackrock Depths for The Heart of the Mountain. Let go after." } -- Relic Coffer Key
N[11140] = { "KEEP", "Opens the prison cells in Blackrock Depths. Drops from High Interrogator Gerstahn. Keep while you still run BRD." } -- Prison Cell Key
N[11197] = { "CALL", "Opens the Dark Coffer in the Black Vault of Blackrock Depths. Drops from the Dark Keepers. Let go if you skip it." } -- Dark Keeper Key
N[11511] = { "KEEP", "Carry it in Felwood so corrupted things drop Corrupted Soul Shards for the Cenarion quests. Let go when they're done." } -- Cenarion Beacon
N[12344] = { "KEEP", "Lets you open the door to Upper Blackrock Spire for your group. Reward for Seal of Ascension. Never used up." } -- Seal of Ascension
N[12382] = { "KEEP", "Master key to Stratholme: opens its locked gates. Keep while you still run Stratholme." } -- Key to the City
N[13209] = { "KEEP", "While equipped, Plaguelands undead drop Scourgestones for the Argent Dawn. Keep while you farm that rep." } -- Seal of the Dawn
N[13523] = { "KEEP", "Pour it in the brazier on the Scholomance porch to call Kirtonos the Herald. Let go after Kirtonos the Herald." } -- Blood of Innocents
N[13704] = { "KEEP", "Opens the Scholomance door. The door is often already open, but keep it while you run Scholomance." } -- Skeleton Key
N[16309] = { "KEEP", "Your key into Onyxia's Lair; every raider needs it in their bags. Reward for Drakefire Amulet / Blood of the Black Dragon Champion." } -- Drakefire Amulet
N[18646] = { "KEEP", "Priest only: one of the pieces for Benediction. Keep until you've made the staff." } -- The Eye of Divinity
N[18659] = { "KEEP", "Joins the Eye of Divinity and Eye of Shadow into Benediction. Reward for The Balance of Light and Shadow." } -- Splinter of Nordrassil
N[18665] = { "KEEP", "One of the pieces for the priest staff Benediction. Keep if you or a priest friend need it." } -- The Eye of Shadow
N[19812] = { "KEEP", "While equipped, Plaguelands undead drop Scourgestones for the Argent Dawn. Keep while you farm that rep." } -- Rune of the Dawn
N[20422] = { "KEEP", "Worn with the Twilight Trappings, lets you use a Wind Stone in Silithus. Keep while you summon there." } -- Twilight Cultist Medallion of Station
N[20451] = { "KEEP", "Worn with the Twilight set and Medallion, opens a Greater Wind Stone in Silithus. Keep while you summon there." } -- Twilight Cultist Ring of Lordship
N[22057] = { "KEEP", "Calls up the spirits of the dead at haunted spots, for Bodley's Blackrock bosses. Reward for Return to Bodley. Never used up." } -- Brazier of Invocation
N[211527] = { "KEEP", "Rest in it a minute for bonus experience, stacking three times. Never used up. Let go at max level." } -- Cozy Sleeping Bag
N[238345] = { "KEEP", "Needed with the Staff of Archmage Selwyn for Slithering Looters in Azshara. Let go after." } -- Lady Sesspira's Key
N[255663] = { "KEEP", "Money on Zephras Isle, and a snack that only works in Skywall. Keep while you shop there." } -- Windstone
N[259357] = { "KEEP", "Gets you into Gimashi's tower for Notes on Draenethyst from Azore Aldamort. Let go after." } -- Burning Keystone
N[262888] = { "CALL", "Open it for a Journeyman crafting order. Worth a look if you craft." } -- Sealed Journeyman's Writ
N[262889] = { "CALL", "Open it for an Expert crafting order. Worth a look if you craft." } -- Sealed Expert's Writ
N[262890] = { "CALL", "Open it for an Artisan crafting order. Worth a look if you craft." } -- Sealed Artisan's Writ
N[262902] = { "KEEP", "Stick it on an empty Waylaid Crate to return it to the Azeroth Commerce Authority for 50 rep." } -- Forged Delivery Receipt
N[263992] = { "KEEP", "Opens the door down to Maximum Security in Alcaz Prison. Drops from Overseer Wrex. Keep while you run Alcaz." } -- Overseer's Keyring
N[265821] = { "KEEP", "Frees caged scouts in the Twilight's Shroud, Riverglades, for Break Their Chains / No Soldier Left Behind. Let go after." } -- Twilight Key
N[267089] = { "KEEP", "Opens the Krol'dok Stronghold shortcut to Overlord Mugg. Reward for Key Ingredients in Riverglades. Never used up." } -- Krol'dok Compound Key
N[268520] = { "KEEP", "Unlocks Admiral Lamora's loot for Wharfmaster Whizzbuzz's Admiral Lamora quest. Let go once it's turned in." } -- Lamora's Key
N[270312] = { "CALL", "Lore book given for A Tale Spun Around the Fire (Master Gadrin). No other use found; a keepsake." } -- Translated Tale of I'lalai
N[270313] = { "CALL", "Zandali copy given with the translated tale for A Tale Spun Around the Fire. No other use found." } -- Tale of I'lalai in Zandali
N[272124] = { "CALL", "Loremaster Dibbs' book given for Findings for the Explorer's League. No other use found; a keepsake." } -- Translated Tale of I'lalai
N[273801] = { "KEEP", "Burn it near Archimonde's remains in Hyjal for Arch Absolution. Let go after." } -- Marn's Warding Incense
N[274026] = { "KEEP", "Trade it to Jang in Booty Bay for a fishing contest prize." } -- Extravagant Extravaganza Coin
N[274162] = { "KEEP", "Take it into the Well of Eternity for Power Wash. Let go after." } -- Venom-dripping Heart
N[275957] = { "KEEP", "Briefly transforms a demon in Dae'gun. Keep while questing there." } -- Tuft of Fox Fur
N[277504] = { "KEEP", "Mage only: turns a Witchblade into a stronger weapon." } -- Scroll of Wit
N[277507] = { "KEEP", "Your way into the City of Dalaran. From the Image of Archmage Modera for Heart of Disruption. Never used up." } -- Dalaran Sewer Key
N[281282] = { "CALL", "Just a very strong drink, the reward for Dunemaul Dues. Sells for 2 gold." } -- A Little Somethin'
N[282006] = { "CALL", "One trip home to Stormwind, then it's gone." } -- Crumbling Hearthstone
N[282285] = { "CALL", "Reward from Morin Cloudstalker near Bloodhoof Village. Melt it at a forge for 3 Bronze Bars." } -- Clearcutter Key
N[284869] = { "KEEP", "Paladins and priests can bless it into a Holy Hand Grenade of Alterac." } -- Unsanctified Grenade
