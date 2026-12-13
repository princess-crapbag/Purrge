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
  "requiredSourceItems", "startedBy", "nextQuestInChain",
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

function Q.BuildIndex()
  local ids = safe(lib.Quest.GetAllIds)
  if type(ids) ~= "table" then return end
  index = {}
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
  }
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
    if q and Q.ForMe(q) then table.insert(out, { q = q, how = how }) end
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
  if Q.Done(q.id) then s = "done"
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

-- Ready to hand in right now.
function Q.Ready(questID)
  if C_QuestLog.ReadyForTurnIn then return C_QuestLog.ReadyForTurnIn(questID) == true end
  return C_QuestLog.IsComplete and C_QuestLog.IsComplete(questID) == true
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
    if type(npcs) == "table" and npcs[1] then entity, id = lib.Npc, npcs[1]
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

function Q.Neighbors(areaID)
  return D.near[areaID] or {}
end
