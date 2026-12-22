-- Kinds of quest: the Tier 0.5 chain (Dungeon Set 2), repeatable quests, and the war
-- effort. And Skip for good: hand-ins like the war effort that you never mean to do,
-- which Purrge then leaves out everywhere.

local _, ns = ...
local Q = ns.Quests

---------------------------------------------------------------------------
-- The Tier 0.5 chain, step by step. Each class and faction has its own quest for some
-- steps, so a step can have several IDs. (The same list as ForeverDungeonJournal's;
-- Purrge keeps its own copy so it doesn't need that addon.)
---------------------------------------------------------------------------

ns.TIER05_STEPS = 29

local T05 = {}
local function step(n, ...)
  for _, id in ipairs({ ... }) do T05[id] = n end
end
step(1, 84147, 84148, 84149, 84150, 84151, 84152, 84153, 84154, 97447,             -- An Earnest Proposition
  84155, 84156, 84157, 84158, 84159, 84160, 84161, 84162, 97411)
step(2, 8922, 8923)                                                                -- A Supernatural Device
step(3, 8921)                                                                      -- The Ectoplasmic Distiller
step(4, 8924)                                                                      -- Hunting for Ectoplasm
step(5, 8925)                                                                      -- A Portable Power Source
step(6, 8928)                                                                      -- A Shifty Merchant
step(7, 8977, 8978)                                                                -- Return to Deliana / Mokvar
step(8, 84163, 84164, 84165, 84166, 84167, 84168, 84169, 84170, 97448,             -- Just Compensation
  84171, 84172, 84173, 84174, 84175, 84176, 84177, 84178, 97412)
step(9, 8929, 8930)                                                                -- In Search of Anthion
step(10, 8945)                                                                     -- Dead Man's Plea
step(11, 8946)                                                                     -- Proof of Life
step(12, 8947)                                                                     -- Anthion's Strange Request
step(13, 8948)                                                                     -- Anthion's Old Friend
step(14, 8949)                                                                     -- Falrin's Vendetta
step(15, 8950)                                                                     -- The Instigator's Enchantment
step(16, 9015)                                                                     -- The Challenge
step(17, 84179, 84180, 84181, 84182, 84183, 84184, 84185, 84186, 97449,            -- Anthion's Parting Words
  84187, 84188, 84189, 84190, 84191, 84192, 84193, 84194, 97413)
step(18, 8960, 9032)                                                               -- Bodley's Unfortunate Fate
step(19, 8961)                                                                     -- Three Kings of Flame
step(20, 8962, 8963, 8964, 8965)                                                   -- Components of Importance
step(21, 8966, 8967, 8968, 8969)                                                   -- The Left Piece of Lord Valthalak's Amulet
step(22, 8970)                                                                     -- I See Alcaz Island In Your Future...
step(23, 8985, 8986, 8987, 8988)                                                   -- More Components of Importance
step(24, 8989, 8990, 8991, 8992)                                                   -- The Right Piece of Lord Valthalak's Amulet
step(25, 8994)                                                                     -- Final Preparations
step(26, 8995)                                                                     -- Mea Culpa, Lord Valthalak
step(27, 8996)                                                                     -- Return to Bodley
step(28, 8997, 8998)                                                               -- Back to the Beginning
step(29, 84195, 84196, 84197, 84198, 84199, 84200, 84201, 84202, 97450,            -- Saving the Best for Last
  84203, 84204, 84205, 84206, 84207, 84208, 84209, 84210, 97414)

function ns.Tier05Step(questID) return questID and T05[questID] end

---------------------------------------------------------------------------
-- Repeatable quests and the war effort
---------------------------------------------------------------------------

function ns.IsRepeatable(q) return q and q.repeatable or false end

-- "The Alliance Needs More Thorium Bars!" and the rest; not "...Needs Your Help!", which
-- takes nothing from your bags.
function ns.IsWarEffort(q)
  local name = q and q.name
  if not name then return false end
  if not (name:find("^The Alliance Needs") or name:find("^The Horde Needs")) then return false end
  return not name:find("Your Help")
end

-- Hand-ins like the war effort: you give a stack of goods for reputation, again and
-- again. (Many repeatable quests aren't like that, such as Naxxramas tier pieces and
-- the Dire Maul librams, so being repeatable isn't enough.)
local DONATIONS = {
  ["A Donation of Wool"] = true, ["A Donation of Silk"] = true, ["A Donation of Mageweave"] = true,
  ["A Donation of Runecloth"] = true, ["Additional Runecloth"] = true,
  ["Minion's Scourgestones"] = true, ["Invader's Scourgestones"] = true, ["Corruptor's Scourgestones"] = true,
  ["Beads for Salfa"] = true, ["Feathers for Nafien"] = true, ["Feathers for Grazle"] = true,
  ["Morrowgrain to Darnassus"] = true, ["Morrowgrain to Feathermoon Stronghold"] = true,
  ["Uniform Supplies"] = true, ["Encrypted Twilight Texts"] = true,
}

-- Skip for good is only for the war effort and hand-ins like it. Never the Tier 0.5 chain.
function ns.CanSkipForGood(q)
  if not q or ns.Tier05Step(q.id) then return false end
  return ns.IsWarEffort(q) or DONATIONS[q.name] == true
end

---------------------------------------------------------------------------
-- Skip for good: { [questID] = quest name }, for every character on the account.
---------------------------------------------------------------------------

local function store()
  ns.db.ui.skipGood = ns.db.ui.skipGood or {}
  return ns.db.ui.skipGood
end

function ns.SkippedForGood(questID)
  return ns.db and ns.db.ui and ns.db.ui.skipGood and ns.db.ui.skipGood[questID] ~= nil or false
end

function ns.SkipsForGood() return store() end

local function changed()
  if ns.ClearVerdicts then ns.ClearVerdicts() end
  if ns.Refresh then ns.Refresh() end
  if ns.window and ns.window:IsShown() then ns.window:Redraw() end
end

function ns.SkipForGood(q)
  store()[q.id] = q.name
  changed()
end

function ns.UnskipForGood(questID)
  store()[questID] = nil
  changed()
end

-- Every war effort quest (QuestieDB files them between 8490 and 8620).
local warEffort
function ns.WarEffortQuests()
  if warEffort then return warEffort end
  local list = {}
  for id = 8490, 8620 do
    local q = Q.Info(id)
    if q and ns.IsWarEffort(q) and Q.ForMe(q) then list[#list + 1] = q end
  end
  if #list > 0 then warEffort = list end
  return list
end

function ns.SkipWarEffortForGood()
  local s = store()
  for _, q in ipairs(ns.WarEffortQuests()) do s[q.id] = q.name end
  changed()
end

function ns.UnskipWarEffort()
  local s = store()
  for id, name in pairs(s) do
    if name:find("^The Alliance Needs") or name:find("^The Horde Needs") then s[id] = nil end
  end
  changed()
end

---------------------------------------------------------------------------
-- Tags, as colored words after a quest's name
---------------------------------------------------------------------------

ns.TIER05_COLOR = { 0.722, 0.612, 1.000, 1 } -- violet
local T05_HEX, REP_HEX = "b89cff", "7fd1c7"

-- "Tier 0.5 · step 3 of 29", "repeatable", or nil. colored: wrapped in color codes.
function ns.QuestTags(q, colored)
  if not q then return nil end
  local parts = {}
  local n = ns.Tier05Step(q.id)
  if n then
    local t = "Tier 0.5 · step " .. n .. " of " .. ns.TIER05_STEPS
    parts[#parts + 1] = colored and ("|cff" .. T05_HEX .. t .. "|r") or t
  end
  if ns.IsRepeatable(q) then
    parts[#parts + 1] = colored and ("|cff" .. REP_HEX .. "repeatable|r") or "repeatable"
  end
  if #parts == 0 then return nil end
  return table.concat(parts, " · ")
end
