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

-- Forever herb seeds (ItemTree's data, 2026-12-14): they grow in a Greenhouse, or combine
-- at a Seed Hybridizer at a camp. The game files them as herbs, which they aren't.
for _, itemID in ipairs({ 268415, 268416, 268417, 268418 }) do
  ns.Notes[itemID] = { "KEEP", "Forever herb seeds: grow them in a Greenhouse, or combine them at a Seed Hybridizer at a camp." }
end

-- Pages and chapters of The Green Hills of Stranglethorn, for Hemet Nesingwary's book quests.
for _, itemID in ipairs({ 2725, 2728, 2730, 2732, 2734, 2735, 2738, 2740, 2742, 2744, 2745, 2748, 2749, 2750, 2751, 2755, 2756, 2757, 2758, 2759 }) do
  ns.Notes[itemID] = { "KEEP", "Part of The Green Hills of Stranglethorn. Collect the pages for Hemet Nesingwary's book quests, which give gear." }
end
