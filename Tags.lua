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
  -- Taldramir: the six vessels and the rare reagent each one needs.
  [266144] = { "Profession" }, [266145] = { "Profession" }, [266146] = { "Profession" },
  [266147] = { "Profession" }, [266149] = { "Profession" }, [266150] = { "Profession" },
  [266138] = { "Profession" }, [266139] = { "Profession" }, [266140] = { "Profession" },
  [266141] = { "Profession" }, [266142] = { "Profession" }, [266143] = { "Profession" },
}

-- Tags for the keys and quest items in Notes.lua.
ns.ItemTags[5396] = ns.ItemTags[5396] or { "Quest" }
ns.ItemTags[6893] = ns.ItemTags[6893] or { "Dungeon" }
ns.ItemTags[7146] = ns.ItemTags[7146] or { "Dungeon" }
ns.ItemTags[8703] = ns.ItemTags[8703] or { "Profession" }
ns.ItemTags[9173] = ns.ItemTags[9173] or { "Fun" }
ns.ItemTags[9241] = ns.ItemTags[9241] or { "Dungeon" }
ns.ItemTags[10790] = ns.ItemTags[10790] or { "Profession" }
ns.ItemTags[10791] = ns.ItemTags[10791] or { "Profession" }
ns.ItemTags[11000] = ns.ItemTags[11000] or { "Dungeon" }
ns.ItemTags[11078] = ns.ItemTags[11078] or { "Quest" }
ns.ItemTags[11140] = ns.ItemTags[11140] or { "Dungeon" }
ns.ItemTags[11197] = ns.ItemTags[11197] or { "Dungeon" }
ns.ItemTags[11511] = ns.ItemTags[11511] or { "Quest" }
ns.ItemTags[12344] = ns.ItemTags[12344] or { "Dungeon" }
ns.ItemTags[12382] = ns.ItemTags[12382] or { "Dungeon" }
ns.ItemTags[13209] = ns.ItemTags[13209] or { "Rep" }
ns.ItemTags[13523] = ns.ItemTags[13523] or { "Quest" }
ns.ItemTags[13704] = ns.ItemTags[13704] or { "Dungeon" }
ns.ItemTags[16309] = ns.ItemTags[16309] or { "Dungeon" }
ns.ItemTags[18646] = ns.ItemTags[18646] or { "Class" }
ns.ItemTags[18659] = ns.ItemTags[18659] or { "Class" }
ns.ItemTags[18665] = ns.ItemTags[18665] or { "Class" }
ns.ItemTags[19812] = ns.ItemTags[19812] or { "Rep" }
ns.ItemTags[20422] = ns.ItemTags[20422] or { "Rep" }
ns.ItemTags[20451] = ns.ItemTags[20451] or { "Rep" }
ns.ItemTags[22057] = ns.ItemTags[22057] or { "Dungeon" }
ns.ItemTags[211527] = ns.ItemTags[211527] or { "Fun" }
ns.ItemTags[238345] = ns.ItemTags[238345] or { "Quest" }
ns.ItemTags[255663] = ns.ItemTags[255663] or { "Rep" }
ns.ItemTags[259357] = ns.ItemTags[259357] or { "Quest" }
ns.ItemTags[262888] = ns.ItemTags[262888] or { "Profession" }
ns.ItemTags[262889] = ns.ItemTags[262889] or { "Profession" }
ns.ItemTags[262890] = ns.ItemTags[262890] or { "Profession" }
ns.ItemTags[262902] = ns.ItemTags[262902] or { "Rep" }
ns.ItemTags[263992] = ns.ItemTags[263992] or { "Dungeon" }
ns.ItemTags[265821] = ns.ItemTags[265821] or { "Quest" }
ns.ItemTags[267089] = ns.ItemTags[267089] or { "Dungeon" }
ns.ItemTags[268520] = ns.ItemTags[268520] or { "Quest" }
ns.ItemTags[270312] = ns.ItemTags[270312] or { "Quest" }
ns.ItemTags[270313] = ns.ItemTags[270313] or { "Quest" }
ns.ItemTags[272124] = ns.ItemTags[272124] or { "Quest" }
ns.ItemTags[273801] = ns.ItemTags[273801] or { "Quest" }
ns.ItemTags[274026] = ns.ItemTags[274026] or { "Fun" }
ns.ItemTags[274162] = ns.ItemTags[274162] or { "Quest" }
ns.ItemTags[275957] = ns.ItemTags[275957] or { "Quest" }
ns.ItemTags[277504] = ns.ItemTags[277504] or { "Class" }
ns.ItemTags[277507] = ns.ItemTags[277507] or { "Dungeon" }
ns.ItemTags[281282] = ns.ItemTags[281282] or { "Fun" }
ns.ItemTags[282006] = ns.ItemTags[282006] or { "Fun" }
ns.ItemTags[282285] = ns.ItemTags[282285] or { "Profession" }
ns.ItemTags[284869] = ns.ItemTags[284869] or { "Class" }

---------------------------------------------------------------------------
-- Forever secrets. Each item: the secret's name, what to do with it, and, when the
-- secret gives something Purrge can see, the reward that means you've finished.
-- Sources: KeepOrToss's known uses, ItemTree, ForeverDungeonJournal, ForeverDB and the
-- conquestcapped, blazingboost, kami-labs and Icy Veins guides (2026-12-14).
-- Added 2026-12-21: Taldramir (Zockify and Skycoach guides, both updated mid-December).
---------------------------------------------------------------------------

-- Dawn Waker was solved on 2026-12-10 (Eluvi'tor). Guides don't say which items the
-- final ritual uses up, so once you have Eluvi'tor the leftovers are your call, not tossed.
local DAWN = "Dawn Waker secret"
local dawnKeep = " Keep it until you've finished the secret."
local DAWN_DONE = { 284042 }
local dawnDone = "you have Eluvi'tor, so you've finished it. Guides don't say whether more follows, so it's your call."

-- Taldramir, the healer legendary staff. Its end isn't confirmed yet, so only having
-- Taldramir itself counts as done, and even then the leftovers are your call.
local TAL = "Taldramir secret"
local talKeep = " Keep it until you have Taldramir."
local TAL_DONE = { 266153 }
local talDone = "you have Taldramir, so you've finished it. Guides don't say what the ritual uses up, so it's your call."
local talVessel = "One of the six vessels Elaren Stargrove needs for the Taldramir ritual in Moonglade." .. talKeep
local talReagent = "A rare reagent the crafter needs to make one of the six Taldramir vessels. Give it to them." .. talKeep
ns.Secrets = {
  [280612] = { DAWN, "Light it to reveal hidden things, like the Ancient Hilt on Zephras Isle. It's never used up." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [264908] = { DAWN, "Wear it to see hidden people and objects. Keep it: it may matter for what comes next." },
  [272313] = { DAWN, "Take it to Ealaane Nimbuswalker." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [282315] = { DAWN, "The hilt Ealaane gives back." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [264501] = { DAWN, "Take it to Ealaane Nimbuswalker." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [276188] = { DAWN, "The blade Ealaane gives back; channel it at Altairus's lair in the final ritual. Keep it." },
  [18348]  = { DAWN, "One player channels Quel'Serrar in the final ritual at Altairus's lair. Keep it." },
  [282291] = { DAWN, "The Shen'dorei Wisp, from finishing it. It glows with Ancient Wisdom at the Ruins of Isildien and the Tower of Althalaxx, which may lead somewhere. Keep it." },
  [279276] = { DAWN, "20 make the Mathystral Amulet." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [279277] = { DAWN, "Use it at the Fathom Stone to call Baron Marinous." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [282337] = { DAWN, "Cleanse it into the Cleansed Water Globe." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [282699] = { DAWN, "A later step needs it again." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [282406] = { DAWN, "Opens Narassin's Strongbox in the Tower of Althalaxx." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [282404] = { DAWN, "From Narassin's Strongbox." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [282548] = { DAWN, "Used in the Shrine of Coalescence ritual." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [282547] = { DAWN, "Used in the Shrine of Coalescence ritual." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [282431] = { DAWN, "20 are used in the Shrine of Coalescence ritual." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [282712] = { DAWN, "A later step, by one guide's account, and a level 50 enchant quest item worth a lot on the auction house." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [282707] = { DAWN, "From Lorekeeper Lydros: use it on the Ancient Hilt for the final ritual." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },
  [283387] = { DAWN, "A later step, by one guide's account." .. dawnKeep, done = DAWN_DONE, doneKey = "CALL", doneWhy = dawnDone },

  [266151] = { TAL, "From Nythus the Dreambound in Hyjal Summit. Priests, shamans and druids equip it and talk to Noruu by the Mount Hyjal inn to start the Taldramir chain. Keep it." },
  [266152] = { TAL, "The middle stage of the Taldramir staff. Keep it." },
  [266436] = { TAL, "Bring 25 from Hyjal Summit to Zavirax, south of the Stormrage Barrow Dens in Moonglade." .. talKeep, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone },
  [266144] = { TAL, talVessel, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Blessed Moonwell Water (Alchemy)
  [266145] = { TAL, talVessel, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Dark Iron Brazier (Blacksmithing)
  [266146] = { TAL, talVessel, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Wisplight Lantern (Enchanting)
  [266147] = { TAL, talVessel, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Moongazer's Lens (Engineering)
  [266149] = { TAL, talVessel, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Drums of Glory (Leatherworking)
  [266150] = { TAL, talVessel, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Shroud of Stars (Tailoring)
  [266138] = { TAL, talReagent, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Peculiar Fungus
  [266139] = { TAL, talReagent, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Incendius' Fury
  [266140] = { TAL, talReagent, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Scholomance Ritual Candle
  [266141] = { TAL, talReagent, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Radiant Power Crystal
  [266142] = { TAL, talReagent, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Smoldering Hide of the Beast
  [266143] = { TAL, talReagent, done = TAL_DONE, doneKey = "CALL", doneWhy = talDone }, -- Hexxed Cloth

  [276561] = { "Lyn the Ignored secret", "Use it at the Ambermill Leyline Focus to make the Tome of Dalaran." },
  [275989] = { "Lyn the Ignored secret", "Summons Lyn, a hidden boss in City of Dalaran. Use it on the purple rune past Atrexis. It's never used up, so keep it." },

  [274029] = { "Alcaz Prison secret", "Bring it back to Mason Connery.", done = { 279471 } },
  [274077] = { "Alcaz Prison secret", "It points you to Moonbrook.", done = { 279471 } },
  [274041] = { "Alcaz Prison secret", "Hand it in for State Secrets.", done = { 279471 } },
  [279450] = { "Alcaz Prison secret", "6 make the Alcaz Operative Insignia toy.", done = { 279471 },
    doneKey = "SELL", doneWhy = "you've made the Alcaz Operative Insignia, so these are spare. Sell or trade them." },

  [221314] = { "Traveler's Symbols secret", "A clue for the hidden quest Ever After in Blackrock Depths. Guides disagree on whether it's needed, so it's your call.",
    key = "CALL", done = { 221315 }, doneKey = "DELETE", doneWhy = "you have the Traveler's Symbols toy, so you're done with it." },


  [215425] = { "Scarlet Monastery echoes secret", "Use it on the Warrior statue in the library (order: Swamp, Arathi, Theramore, Graveyard) for the Scarlet Banner.", done = { 278030 } },
  [215427] = { "Scarlet Monastery echoes secret", "Use it on the Mage statue in the library (order: Swamp, Arathi, Theramore, Graveyard) for the Scarlet Banner.", done = { 278030 } },
  [215428] = { "Scarlet Monastery echoes secret", "Use it on the Paladin statue in the library (order: Swamp, Arathi, Theramore, Graveyard) for the Scarlet Banner.", done = { 278030 } },
  [215426] = { "Scarlet Monastery echoes secret", "Use it on the Priest statue in the library (order: Swamp, Arathi, Theramore, Graveyard) for the Scarlet Banner.", done = { 278030 } },

  [281350] = { "Sleeping Bag secret", "Opens a satchel in Riverglades. Unsolved, so keep it." },
  [284092] = { "Sleeping Bag secret", "Opens a satchel in Riverglades. Unsolved, so keep it." },
  [284093] = { "Sleeping Bag secret", "Opens a satchel in Riverglades. Unsolved, so keep it." },
  [281358] = { "Sleeping Bag secret", "Nobody has found the lock it opens yet, so keep it." },
  [281356] = { "Sleeping Bag secret", "Read it at Dreadmaul Hold. Unsolved, so keep it." },
  [281347] = { "Sleeping Bag secret", "The clue from the Undercity sewers that points to Blackrock Mountain. Unsolved, so keep it." },
  [271745] = { "Bloody Map secret", "From Open the Maw. Nobody has found where its X leads yet, so keep it." },

  [277490] = { "Coldflame Saber secret", "Mages: right-click it with the Blade of Silverlaine in your bags to make the Coldflame Saber.", done = { 276631 },
    doneKey = "SELL", doneWhy = "you have the Coldflame Saber, so this is spare." },
  [273637] = { "Coldflame Saber secret", "Mages turn it into the Coldflame Saber with a Scroll of the Saber.", done = { 276631 },
    doneKey = "SELL", doneWhy = "you have the Coldflame Saber, so this is spare." },
  [278051] = { "Silver of the Waves secret", "Take it to Khara Deepwater in Loch Modan.", done = { 281256 },
    doneKey = "DELETE", doneWhy = "you have the Repurposed Hair Band, so you're done with it." },
  [279537] = { "Malignant Root secret", "Trade them to Rethiel the Greenwarden in the Wetlands for the Malignant Root ring.", done = { 282283 },
    doneKey = "DELETE", doneWhy = "you have the Malignant Root, so you're done with them." },
  [213421] = { "Strahnbrad secret", "A clue: hit both forge bellows in Strahnbrad with fire to call the Ancient Fire Elemental.", done = { 277206 },
    doneKey = "DELETE", doneWhy = "you have the Brilliant Cloak, so you're done with it." },
  [268812] = { "Whispering Horror secret", "Bring it to Father Lankester in Undercity for reputation." },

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
