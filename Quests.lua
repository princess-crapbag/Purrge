-- Quests: which quests use an item (from QuestieDB), and where each one stands for this
-- character (asked of the game itself, so it is exact).

local ADDON, ns = ...
local Q = {}
ns.Quests = Q

local lib
local D = ns.Data

-- itemID -> { [questID] = "needs" | "given" | "starts" }
local index
Q.ready = false

local function safe(fn, ...)
  if not fn then return nil end
  local ok, a, b = pcall(fn, ...)
  if ok then return a, b end
end

local QUEST_FIELDS = {
  "name", "requiredLevel", "questLevel", "requiredRaces", "requiredClasses", "zoneOrSort",
  "preQuestGroup", "preQuestSingle", "exclusiveTo", "finishedBy", "objectives", "sourceItemId",
  "requiredSourceItems", "startedBy", "nextQuestInChain", "specialFlags",
}

function Q.Init()
  if type(GetLibQuestieDB) == "function" then
    lib = safe(GetLibQuestieDB, 6, ADDON)
  end
  if not lib and type(LibQuestieDB) == "table" and LibQuestieDB.Quest then
    lib = LibQuestieDB
  end
  if not (lib and lib.Quest and lib.Quest.GetAllIds and lib.Quest.GetAll) then
    lib = nil
    ns.Print("QuestieDB isn't loaded, so quest items can't be checked. Turn QuestieDB on in your AddOns list.")
    return
  end
  Q.BuildIndex()
end

function Q.Available() return lib ~= nil end

---------------------------------------------------------------------------
-- The reverse index, built once after login a few hundred quests per frame.
---------------------------------------------------------------------------

local function add(itemID, questID, how)
  if type(itemID) ~= "number" or itemID <= 0 then return end
  local list = index[itemID]
  if not list then list = {} index[itemID] = list end
  -- "needs" says the most; keep it over the others.
  if list[questID] ~= "needs" then list[questID] = how end
end

local function indexQuest(questID)
  local v = safe(lib.Quest.GetAll, questID, { "objectives", "requiredSourceItems", "sourceItemId", "startedBy" })
  if type(v) ~= "table" then return end
  local objectives, required, source, startedBy = v[1], v[2], v[3], v[4]
  if type(objectives) == "table" and type(objectives[3]) == "table" then
    for _, o in ipairs(objectives[3]) do
      if type(o) == "table" then add(o[1], questID, "needs") end
    end
  end
  if type(required) == "table" then
    for _, itemID in ipairs(required) do add(itemID, questID, "needs") end
  end
  add(source, questID, "given")
  if type(startedBy) == "table" and type(startedBy[3]) == "table" then
    for _, itemID in ipairs(startedBy[3]) do add(itemID, questID, "starts") end
  end
end

---------------------------------------------------------------------------
-- Library books. Each is picked up from a shelf, so QuestieDB ties its quest to the shelf,
-- not the book. The quest only appears when you bring the book to the librarian.
-- itemID -> { questID, librarian set }. "lib": Garion Wendell (Stormwind Mage Tower) or
-- Owen Thadd (Undercity). "trainer": Jennea Cannon or Oran Snakewrithe, beside them.
---------------------------------------------------------------------------

Q.BOOKS = {
  [203754] = { 79091, "lib" }, -- Archmage Antonidas: The Unabridged Autobiography
  [203755] = { 79092, "lib" }, -- Archmage Theocritus' Research Journal
  [207972] = { 79094, "lib" }, -- The Lessons of Ta'zo
  [208185] = { 79095, "lib" }, -- The Apothecary's Metaphysical Primer
  [208800] = { 79097, "lib" }, -- Baxtan: On Destructive Magics
  [208860] = { 79093, "lib" }, -- Rumi of Gnomeregan: The Collected Works
  [209843] = { 78124, "lib" }, -- Nar'thalas Almanac, Vol. 74
  [209844] = { 78127, "lib" }, -- The Dalaran Digest, Vol. 23
  [209845] = { 78142, "lib" }, -- Bewitchments and Glamours
  [209846] = { 78143, "lib" }, -- Secrets of the Dreamers
  [209847] = { 78145, "lib" }, -- Arcanic Systems Manual
  [209848] = { 78146, "lib" }, -- Goaz Scrolls
  [209849] = { 78147, "lib" }, -- Crimes Against Anatomy
  [209850] = { 78148, "lib" }, -- Runes of the Sorcerer-Kings
  [209851] = { 78149, "lib" }, -- Fury of the Land
  [210177] = { 79096, "lib" }, -- Ataeric: On Arcane Curiosities
  [213165] = { 79535, "lib" }, -- Basilisks: Should Petrification be Feared?
  [215683] = { 79947, "lib" }, -- Geomancy: The Stone-Cold Truth
  [215815] = { 79948, "lib" }, -- Defensive Magics 101
  [215816] = { 79949, "lib" }, -- A Web of Lies: Debunking Myths and Legends
  [215817] = { 79950, "lib" }, -- Demons and You
  [215820] = { 79951, "lib" }, -- Mummies: A Guide to the Unsavory Undead
  [215822] = { 79952, "lib" }, -- RwlRwlRwlRwl!
  [215824] = { 79953, "lib" }, -- A Luddite's Guide to Caring for Your Demonic Pet
  [220345] = { 81947, "lib" }, -- Sanguine Sorcery
  [220346] = { 81949, "lib" }, -- Legends of the Tidesages
  [220347] = { 81951, "lib" }, -- The Liminal and the Arcane
  [220348] = { 81952, "lib" }, -- Everyday Etiquette
  [220349] = { 81953, "lib" }, -- Stonewrought Design
  [220350] = { 81954, "lib" }, -- Venomous Journeys
  [220352] = { 81955, "lib" }, -- A Mind of Metal
  [220353] = { 81956, "lib" }, -- Conjurer's Codex
  [228132] = { 84395, "trainer" }, -- Undead Potatoes
  [228133] = { 84396, "trainer" }, -- Magma or Lava?
  [228134] = { 84397, "trainer" }, -- Northern Kalimdor - A Comprehensive Guide
  [228135] = { 84398, "trainer" }, -- A Study of the Light
  [228136] = { 84399, "trainer" }, -- Ka-Boom!
  [228138] = { 84400, "trainer" }, -- The Knight and the Lady
  [228140] = { 84401, "trainer" }, -- Scourge: Undead Menace or Misunderstood?
  [228141] = { 84402, "trainer" }, -- Necromancy 101
}
local LIBRARIANS = {
  lib = { Alliance = 211033, Horde = 211022 },
  trainer = { Alliance = 5497, Horde = 7825 },
}
local bookQuest = {}
for _, b in pairs(Q.BOOKS) do bookQuest[b[1]] = b[2] end
function Q.IsBook(questID) return bookQuest[questID] ~= nil end

function Q.BuildIndex()
  local ids = safe(lib.Quest.GetAllIds)
  if type(ids) ~= "table" then return end
  index = {}
  for itemID, b in pairs(Q.BOOKS) do add(itemID, b[1], "needs") end
  local i = 1
  local function step()
    local last = math.min(i + 249, #ids)
    for n = i, last do indexQuest(ids[n]) end
    i = last + 1
    if i <= #ids then
      C_Timer.After(0, step)
    else
      Q.ready = true
      ns.Refresh()
    end
  end
  step()
end

---------------------------------------------------------------------------
-- Quest facts
---------------------------------------------------------------------------

local info = {}

function Q.Info(questID)
  local cached = info[questID]
  if cached ~= nil then return cached or nil end
  local v = lib and safe(lib.Quest.GetAll, questID, QUEST_FIELDS)
  if type(v) ~= "table" or not v[1] then
    info[questID] = false
    return nil
  end
  local q = {
    id = questID, name = v[1], reqLevel = v[2] or 0, level = v[3] or 0, races = v[4], classes = v[5],
    zone = v[6], preGroup = v[7], preSingle = v[8], exclusive = v[9], finishedBy = v[10],
    -- QuestieDB's specialFlags: 1 means you can do it again and again.
    repeatable = type(v[16]) == "number" and v[16] % 2 == 1 or nil,
  }
  -- A book goes to your own faction's librarian; QuestieDB files them all under Undercity.
  local set = bookQuest[questID]
  if set then
    q.book = true
    q.zone = nil
    local npc = LIBRARIANS[set][UnitFactionGroup("player")]
    if npc then q.finishedBy = { { npc } } end
  end
  info[questID] = q
  return q
end

-- Race masks reach past bit 31, so test bits with plain arithmetic.
local function hasBit(mask, bit)
  return math.floor(mask / bit) % 2 == 1
end

function Q.ForMe(q)
  local me = ns.Me()
  if q.races and q.races ~= 0 and lib.Enum and lib.Enum.raceMaskById and me.raceID then
    local bit = lib.Enum.raceMaskById[me.raceID]
    if bit and not hasBit(q.races, bit) then return false end
  end
  if q.classes and q.classes ~= 0 and me.classID then
    if not hasBit(q.classes, 2 ^ (me.classID - 1)) then return false end
  end
  return true
end

-- The quests that use an item and this character could ever have: { {q = info, how = "needs"}, ... }
function Q.ForItem(itemID)
  local out = {}
  if not index then return out, false end
  local list = index[itemID]
  local starts = lib and safe(lib.Item.startQuest, itemID)
  if type(starts) == "number" and starts > 0 then
    list = list or {}
    list[starts] = list[starts] or "starts"
  end
  local anyAtAll = list ~= nil and next(list) ~= nil
  for questID, how in pairs(list or {}) do
    local q = Q.Info(questID)
    -- A quest you skipped for good (the war effort and the like) doesn't count at all.
    if q and Q.ForMe(q) and not (ns.SkippedForGood and ns.SkippedForGood(questID)) then
      table.insert(out, { q = q, how = how })
    end
  end
  table.sort(out, function(a, b) return a.q.id < b.q.id end)
  return out, anyAtAll
end

---------------------------------------------------------------------------
-- Where a quest stands: "log", "done", "closed" (a quest it excludes is done) or "open"
---------------------------------------------------------------------------

local status = {}
function Q.ClearStatus() wipe(status) end

function Q.InLog(questID)
  return C_QuestLog.GetLogIndexForQuestID(questID) ~= nil
end

function Q.Done(questID)
  return C_QuestLog.IsQuestFlaggedCompleted(questID) == true
end

function Q.Status(q)
  local s = status[q.id]
  if s then return s end
  -- A repeatable quest is never done for good: you can turn it in again.
  if Q.Done(q.id) and not q.repeatable then s = "done"
  elseif Q.InLog(q.id) then s = "log"
  else
    s = "open"
    if type(q.exclusive) == "table" then
      for _, other in ipairs(q.exclusive) do
        if Q.Done(other) then s = "closed" break end
      end
    end
  end
  status[q.id] = s
  return s
end

-- Open a quest in the game's quest log, the way Forever's own quest tracker does.
function ns.OpenQuest(questID)
  if not Q.InLog(questID) then return end
  if QuestMapFrame_OpenToQuestDetails then
    QuestMapFrame_OpenToQuestDetails(questID)
    return
  end
  if C_QuestLog.SetSelectedQuest then C_QuestLog.SetSelectedQuest(questID) end
  if QuestLogFrame and not QuestLogFrame:IsShown() then
    ShowUIPanel(QuestLogFrame)
  elseif ToggleQuestLog then
    ToggleQuestLog()
  end
  if QuestLog_Update then QuestLog_Update() end
end

-- Ready to turn in right now.
function Q.Ready(questID)
  if C_QuestLog.ReadyForTurnIn and C_QuestLog.ReadyForTurnIn(questID) == true then return true end
  if C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID) == true then return true end
  -- A quest that only asks you to take something to someone (Winterfall Ritual Totem,
  -- Return to Tinkee) has no objectives, so the game never calls it complete: it's
  -- ready the moment it's in your log.
  if Q.InLog(questID) and C_QuestLog.GetQuestObjectives then
    local ok, objectives = pcall(C_QuestLog.GetQuestObjectives, questID)
    if ok and type(objectives) == "table" and #objectives == 0 then return true end
  end
  return false
end

-- A step before this quest is in the log: the chain is underway.
function Q.ChainUnderway(q)
  for _, list in ipairs({ q.preSingle, q.preGroup }) do
    if type(list) == "table" then
      for _, pre in ipairs(list) do
        if Q.InLog(pre) then return pre end
      end
    end
  end
end

-- Gray for this character.
function Q.Trivial(q)
  local level = ns.Me().level or UnitLevel("player")
  local range = UnitQuestTrivialLevelRange and UnitQuestTrivialLevelRange("player") or 8
  return (q.level or 0) > 0 and (q.level or 0) < level - range
end

---------------------------------------------------------------------------
-- Places
---------------------------------------------------------------------------

local function normalizeArea(areaID)
  if type(areaID) ~= "number" or areaID <= 0 then return nil end
  return D.dungeonAlias[areaID] or areaID
end
Q.NormalizeArea = normalizeArea

local zoneNames = {}
function Q.ZoneName(areaID)
  if not areaID then return nil end
  local name = zoneNames[areaID]
  if name then return name end
  name = D.dungeons[areaID] and D.dungeons[areaID][1]
  if not name and C_Map and C_Map.GetAreaInfo then name = C_Map.GetAreaInfo(areaID) end
  if not name or name == "" then name = D.zoneName[areaID] end
  if (not name or name == "") and lib and lib.Enum and lib.Enum.zoneIDs then
    for key, id in pairs(lib.Enum.zoneIDs) do
      if id == areaID then
        name = key:lower():gsub("_", " "):gsub("(%a)([%w']*)", function(a, b) return a:upper() .. b end)
        break
      end
    end
  end
  name = name or ("Zone " .. areaID)
  zoneNames[areaID] = name
  return name
end

-- Who takes the quest in, and where: { name, area, x, y }
local finishers = {}
function Q.Finisher(q)
  local cached = finishers[q.id]
  if cached ~= nil then return cached or nil end
  local result = false
  local by = q.finishedBy
  if type(by) == "table" then
    local npcs, objects = by[1], by[2]
    local entity, id
    if type(npcs) == "table" and npcs[1] then
      entity, id = lib.Npc, npcs[1]
      -- Several can take it in (one per faction): pick the one friendly to you.
      if npcs[2] then
        local mine = UnitFactionGroup("player") == "Horde" and "H" or "A"
        for _, npc in ipairs(npcs) do
          local f = safe(lib.Npc.GetAll, npc, { "friendlyToFaction" })
          f = type(f) == "table" and f[1]
          if f == mine then id = npc break end
        end
      end
    elseif type(objects) == "table" and objects[1] then entity, id = lib.Object, objects[1] end
    if entity and id then
      local v = safe(entity.GetAll, id, { "name", "zoneID", "spawns" })
      if type(v) == "table" then
        local area = v[2]
        local spawns = type(v[3]) == "table" and v[3] or {}
        if not area or area == 0 then area = next(spawns) end
        local spot = area and type(spawns[area]) == "table" and spawns[area][1]
        local x, y
        if type(spot) == "table" and (spot[1] or -1) >= 0 then x, y = spot[1], spot[2] end
        result = { name = v[1], area = normalizeArea(area), x = x, y = y }
      end
    end
  end
  finishers[q.id] = result
  return result or nil
end

-- Every place this quest sends you: where it's done, and where it's turned in.
function Q.Places(q)
  local places = {}
  local zone = normalizeArea(q.zone)
  if zone then places[#places + 1] = zone end
  local fin = Q.Finisher(q)
  if fin and fin.area and fin.area ~= zone then places[#places + 1] = fin.area end
  return places
end

-- Where a quest still sends you: once it's in your log, where you turn it in. The zone
-- it's filed under doesn't count; a quest you haven't started still points there.
function Q.PlacesNow(q)
  if q.id and Q.InLog(q.id) then
    local fin = Q.Finisher(q)
    if fin and fin.area then return { fin.area } end
  end
  return Q.Places(q)
end

-- What's left before you can hand a quest in, in words, or nil when it's ready.
-- "Needs Neutral with Timbermaw Hold (you're Unfriendly)", "Winterfall Spirit Beads: 3/6".
function Q.Waiting(questID)
  if not Q.InLog(questID) or Q.Ready(questID) then return nil end
  local ok, objectives = pcall(C_QuestLog.GetQuestObjectives, questID)
  if not (ok and type(objectives) == "table") then return nil end
  local left = {}
  for _, o in ipairs(objectives) do
    if not o.finished and o.text then
      local have, want, faction = o.text:match("^(.-) / (%a+) (.+)$")
      if o.type == "reputation" and have then
        left[#left + 1] = "Needs " .. want .. " with " .. faction .. " (you're " .. have .. ")"
      else
        left[#left + 1] = o.text
      end
    end
  end
  return #left > 0 and table.concat(left, "; ") or nil
end

function Q.Neighbors(areaID)
  return D.near[areaID] or {}
end
