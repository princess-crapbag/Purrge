-- Tags: what kind of keeper an item is. Purrge tags from its notes and rules; you add
-- your own from the Keep dialog. And Forever's secrets: which items belong to one, and
-- whether you can let them go yet.

local _, ns = ...

-- The built-in tags, in the order they show, with their colors.
ns.TAG_ORDER = { "Secret", "Rep", "Quest", "Dungeon", "Profession", "Class", "Fun" }
ns.TAG_COLOR = {
  Secret     = { 0.898, 0.549, 1.000 },
  Rep        = { 0.439, 0.710, 1.000 },
  Quest      = { 0.925, 0.902, 0.847 },
  Dungeon    = { 1.000, 0.541, 0.396 },
  Profession = { 0.498, 0.839, 0.761 },
  Class      = { 0.710, 0.549, 1.000 },
  Fun        = { 0.941, 0.757, 0.294 },
}
ns.TAG_MINE = { 0.725, 0.706, 0.659 } -- tags you make yourself

-- Hand-checked tags (the research sweep, 2026-12-14).
ns.ItemTags = {
  [274964] = { "Rep" },                -- Mote of Unstable Magic: Dalaran
  [12846]  = { "Rep" },                -- Argent Dawn Commission
  [11020]  = { "Rep" }, [11022] = { "Rep" }, [11018] = { "Rep" }, [11040] = { "Rep" }, -- Morrowgrain: Darnassus
  [20741]  = { "Quest", "Rep" },       -- Deadwood Ritual Totem: Timbermaw
  [20742]  = { "Quest", "Rep" },       -- Winterfall Ritual Totem: Timbermaw
  [9250]   = { "Quest", "Rep" },       -- Ship Schedule: Gadgetzan
  [264108] = { "Quest", "Rep" },       -- Craftsman's Writ
  [17191]  = { "Dungeon" },            -- Scepter of Celebras: Maraudon
  [9240]   = { "Dungeon" },            -- Mallet of Zul'Farrak
  [12219]  = { "Dungeon", "Quest" },   -- Unadorned Seal of Ascension: the UBRS key
  [12336]  = { "Dungeon", "Quest" },   -- Gemstone of Spirestone: the UBRS key
  [275989] = { "Dungeon" },            -- Tome of Dalaran: summons Lyn the Ignored
  [6265]   = { "Class" },              -- Soul Shard
  [9421]   = { "Class" },              -- Major Healthstone
  [18688]  = { "Class", "Quest" }, [18590] = { "Class", "Quest" }, [18802] = { "Class", "Quest" }, -- Dreadsteed
  [8529]   = { "Fun" },                -- Noggenfogger Elixir
  [280612] = { "Fun" },                -- Night Watchman's Torch
  [286732] = { "Profession" },         -- Shiny Silver Coin: Fishing
  [273128] = { "Profession" },         -- Maker's Spark: Enchanting
}

---------------------------------------------------------------------------
-- Forever secrets. Each item: the secret's name, what to do with it, and, when the
-- secret gives something Purrge can see, the reward that means you've finished.
-- Sources: KeepOrToss's known uses, ItemTree, ForeverDungeonJournal, ForeverDB and the
-- conquestcapped, blazingboost, kami-labs and Icy Veins guides (2026-12-14).
---------------------------------------------------------------------------

local DAWN = "Dawn Waker secret"
local dawnKeep = " Nobody has solved it yet, so keep it."
ns.Secrets = {
  [280612] = { DAWN, "Light it to reveal hidden things, like the Ancient Hilt on Zephras Isle. It's never used up." .. dawnKeep },
  [264908] = { DAWN, "Wear it to see hidden people and objects." .. dawnKeep },
  [272313] = { DAWN, "Take it to Ealaane Nimbuswalker." .. dawnKeep },
  [282315] = { DAWN, "The hilt Ealaane gives back." .. dawnKeep },
  [264501] = { DAWN, "Take it to Ealaane Nimbuswalker." .. dawnKeep },
  [276188] = { DAWN, "The blade Ealaane gives back." .. dawnKeep },
  [279276] = { DAWN, "20 make the Mathystral Amulet." .. dawnKeep },
  [279277] = { DAWN, "Use it at the Fathom Stone to call Baron Marinous." .. dawnKeep },
  [282337] = { DAWN, "Cleanse it into the Cleansed Water Globe." .. dawnKeep },
  [282699] = { DAWN, "A later step needs it again." .. dawnKeep },
  [282406] = { DAWN, "Opens Narassin's Strongbox in the Tower of Althalaxx." .. dawnKeep },
  [282404] = { DAWN, "From Narassin's Strongbox." .. dawnKeep },
  [282548] = { DAWN, "Used in the Shrine of Coalescence ritual." .. dawnKeep },
  [282547] = { DAWN, "Used in the Shrine of Coalescence ritual." .. dawnKeep },
  [282431] = { DAWN, "20 are used in the Shrine of Coalescence ritual." .. dawnKeep },
  [282712] = { DAWN, "A later step, by one guide's account, and a level 50 enchant quest item worth a lot on the auction house." .. dawnKeep },
  [282707] = { DAWN, "A later step, by one guide's account." .. dawnKeep },
  [283387] = { DAWN, "A later step, by one guide's account." .. dawnKeep },

  [276561] = { "Lyn the Ignored secret", "Use it at the Ambermill Leyline Focus to make the Tome of Dalaran." },
  [275989] = { "Lyn the Ignored secret", "Summons Lyn, a hidden boss in City of Dalaran. Use it on the purple rune past Atrexis. It's never used up, so keep it." },

  [274029] = { "Alcaz Prison secret", "Bring it back to Mason Connery.", done = { 279471 } },
  [274077] = { "Alcaz Prison secret", "It points you to Moonbrook.", done = { 279471 } },
  [274041] = { "Alcaz Prison secret", "Hand it in for State Secrets.", done = { 279471 } },
  [279450] = { "Alcaz Prison secret", "6 make the Alcaz Operative Insignia toy.", done = { 279471 },
    doneKey = "SELL", doneWhy = "you've made the Alcaz Operative Insignia, so these are spare. Sell or trade them." },

  [221314] = { "Traveler's Symbols secret", "A clue for the hidden quest Ever After in Blackrock Depths. Guides disagree on whether it's needed, so it's your call.",
    key = "CALL", done = { 221315 }, doneKey = "DELETE", doneWhy = "you have the Traveler's Symbols toy, so you're done with it." },

  [215425] = { "Scarlet Monastery echoes secret", "Part of an unsolved secret, so keep it." },
  [215426] = { "Scarlet Monastery echoes secret", "Part of an unsolved secret, so keep it." },
  [215427] = { "Scarlet Monastery echoes secret", "Part of an unsolved secret, so keep it." },
  [215428] = { "Scarlet Monastery echoes secret", "Part of an unsolved secret, so keep it." },

  [281350] = { "Sleeping Bag secret", "Opens a satchel in Riverglades. Unsolved, so keep it." },
  [284092] = { "Sleeping Bag secret", "Opens a satchel in Riverglades. Unsolved, so keep it." },
  [284093] = { "Sleeping Bag secret", "Opens a satchel in Riverglades. Unsolved, so keep it." },
  [281358] = { "Sleeping Bag secret", "Nobody has found the lock it opens yet, so keep it." },
  [281356] = { "Sleeping Bag secret", "Read it at Dreadmaul Hold. Unsolved, so keep it." },
  [271745] = { "Sleeping Bag secret", "Part of an unsolved secret, so keep it." },

  [284715] = { "Partners in Crime secret", "Unsolved, so keep it." },
  [284716] = { "Partners in Crime secret", "Unsolved, so keep it." },
  [276909] = { "Ta'shkal secret", "With a Lonely Lantern it summons Ta'shkal, a hunter pet." },
  [278265] = { "Excitable Slime secret", "Hand it over in Undercity for the Excitable Slime pet." },
}

-- Does any of your characters hold the item, or know it as a toy?
local function anyoneHas(itemID)
  if PlayerHasToy then
    local ok, has = pcall(PlayerHasToy, itemID)
    if ok and has then return true end
  end
  for _, char in pairs(ns.db.chars) do
    if (char.bags and char.bags[itemID]) or (char.bank and char.bank[itemID]) then return true end
  end
end

-- A secret item's verdict: Keep (or its own key) until you've finished, then let it go.
-- Never says to toss one unless the reward shows you're done.
function ns.SecretVerdict(itemID)
  local s = ns.Secrets[itemID]
  if not s then return nil end
  if s.done then
    for _, reward in ipairs(s.done) do
      if anyoneHas(reward) then
        return s.doneKey or "SELL", s[1] .. ": " .. (s.doneWhy or "you've finished it, so you don't need this anymore.")
      end
    end
  end
  return s.key or "KEEP", s[1] .. ": " .. s[2]:sub(1, 1):lower() .. s[2]:sub(2)
end

-- The tags for one item: hand-checked, secret, from the rules, then yours.
function ns.TagsFor(itemID, v)
  local tags, seen = {}, {}
  local function add(t) if t and not seen[t] then seen[t] = true tags[#tags + 1] = t end end
  if ns.Secrets[itemID] then add("Secret") end
  for _, t in ipairs(ns.ItemTags[itemID] or {}) do add(t) end
  local item = v.item or {}
  if (v.rels and next(v.rels)) or item.classID == 12 then add("Quest") end
  if item.classID == 7 or item.classID == 9 or v.tool then add("Profession") end
  local mark = v.mark or ns.KeepMark(itemID)
  for _, t in ipairs((mark and mark.tags) or {}) do add(t) end
  -- Built-in order first, then yours as you made them.
  local rank = {}
  for i, t in ipairs(ns.TAG_ORDER) do rank[t] = i end
  local mine = {}
  for i, t in ipairs(tags) do mine[t] = i end
  table.sort(tags, function(a, b)
    local ra, rb = rank[a] or (100 + mine[a]), rank[b] or (100 + mine[b])
    return ra < rb
  end)
  return tags
end

-- Every tag you've made yourself, across all your keeps, for the Keep dialog.
function ns.MyTags()
  local list, seen = {}, {}
  for _, t in ipairs(ns.TAG_ORDER) do seen[t] = true end
  for _, mark in pairs(ns.db.keeps or {}) do
    for _, t in ipairs(mark.tags or {}) do
      if not seen[t] then seen[t] = true list[#list + 1] = t end
    end
  end
  table.sort(list)
  return list
end
