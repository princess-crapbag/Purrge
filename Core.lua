-- Core: saved data, the character's own facts, and reading bags and bank.

local ADDON, ns = ...
ns.addonName = ADDON
ns.title = "Purrge"

local events = CreateFrame("Frame")
ns.events = events

-- Bags this character carries, and the bank tabs (read only while the bank is open).
ns.bagIDs = { 0, 1, 2, 3, 4 }
if Enum and Enum.BagIndex and Enum.BagIndex.ReagentBag then table.insert(ns.bagIDs, Enum.BagIndex.ReagentBag) end

ns.bankIDs = {}
if Enum and Enum.BagIndex and Enum.BagIndex.CharacterBankTab_1 then
  for i = 1, 9 do
    local id = Enum.BagIndex["CharacterBankTab_" .. i]
    if id then table.insert(ns.bankIDs, id) end
  end
else
  ns.bankIDs = { -1, 6, 7, 8, 9, 10, 11, 12 }
end

-- Skill line IDs for professions, by their English names (the names the rules use).
ns.professionLines = {
  Alchemy = 171, Blacksmithing = 164, Enchanting = 333, Engineering = 202, Herbalism = 182,
  Leatherworking = 165, Mining = 186, Skinning = 393, Tailoring = 197, Cooking = 185,
  ["First Aid"] = 129, Fishing = 356,
}

function ns.Print(text)
  print(ns.Style.Paint(ns.title .. ":", ns.Style.colors.accent) .. " " .. text)
end

-- One refresh at a time, a moment after the last change.
local pending = false
function ns.Refresh()
  if pending then return end
  pending = true
  C_Timer.After(0.25, function()
    pending = false
    ns.ClearVerdicts()
    if ns.window and ns.window:IsShown() then ns.window:Redraw() end
    if ns.UpdateCategories then ns.UpdateCategories() end
    if ns.RefreshRouteMap then ns.RefreshRouteMap() end
    if ns.UpdateBankRun then ns.UpdateBankRun() end
  end)
end

---------------------------------------------------------------------------
-- Saved data
---------------------------------------------------------------------------

local function initDB()
  local first = PurrgeDB == nil -- a new install
  PurrgeDB = PurrgeDB or {}
  local db = PurrgeDB
  db.chars = db.chars or {}
  db.keeps = db.keeps or {}
  db.ui = db.ui or {}
  ns.db = db
  ns.StartNews(first)

  -- Forever's character names are one word ("Apparently"); the first saved data used the
  -- two-word names other addons show ("Apparently Aimee"). Fold those into the game's names.
  -- Collect first: adding keys to a table while walking it with pairs isn't safe.
  local oldChars, oldKeeps = {}, {}
  for key in pairs(db.chars) do
    if key:match("^%S+%s") then oldChars[#oldChars + 1] = key end
  end
  for key in pairs(db.keeps) do
    if key:match("^%S+%s.-%-%d+$") then oldKeeps[#oldKeeps + 1] = key end
  end
  for _, key in ipairs(oldChars) do
    local char, first = db.chars[key], key:match("^(%S+)")
    local target = db.chars[first]
    if target then
      if not target.profs then target.profs = char.profs end
    else
      db.chars[first] = char
    end
    db.chars[key] = nil
  end
  for _, key in ipairs(oldKeeps) do
    local mark = db.keeps[key]
    local first, itemID = key:match("^(%S+)%s.-%-(%d+)$")
    local newKey = first .. "-" .. itemID
    mark.char = first
    if not db.keeps[newKey] then db.keeps[newKey] = mark end
    db.keeps[key] = nil
  end
end

function ns.CharName() return UnitName("player") end

-- The character you mail things to for selling, picked in Clean up; saved for the
-- whole account. Nil when none is picked, or when you're playing it.
function ns.AuctionAlt()
  local name = ns.db and ns.db.ui and ns.db.ui.auctionAlt
  -- A typed name can have a last name too ("Chasing Aimee"); yours is its first word.
  if name and name:match("^%S+") ~= ns.CharName() then return name end
end
function ns.SetAuctionAlt(name)
  ns.db.ui.auctionAlt = name
  ns.Refresh()
  ns.GuideChanged()
end

-- Free and total slots across your bags (the backpack and the four bag slots).
function ns.BagSpace()
  local free, total = 0, 0
  for bag = 0, NUM_BAG_SLOTS or 4 do
    total = total + (C_Container.GetContainerNumSlots(bag) or 0)
    free = free + (C_Container.GetContainerNumFreeSlots(bag) or 0)
  end
  return free, total
end
function ns.Me() return ns.db.chars[ns.CharName()] end

local function updateCharacter()
  local name = ns.CharName()
  local me = ns.db.chars[name] or {}
  ns.db.chars[name] = me
  local _, classFile, classID = UnitClass("player")
  local _, _, raceID = UnitRace("player")
  me.class, me.classID, me.raceID = classFile, classID, raceID
  me.level = UnitLevel("player")
  -- Forever's last name, which mail needs. The game gives it as UnitName's second value.
  local _, surname = UnitName("player")
  if type(surname) == "string" and surname ~= "" then me.surname = surname end
  me.faction = UnitFactionGroup("player")
  me.bags = me.bags or {}
  me.bank = me.bank or {}
  return me
end

local function readProfessions()
  local me = ns.Me()
  local found = {}
  local byLine = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
  for prof, line in pairs(ns.professionLines) do
    if byLine then
      local ok, info = pcall(byLine, line)
      if ok and type(info) == "table" then
        local rank = info.rank or info.skillLineRank
        if type(rank) == "number" and rank > 0 then found[prof] = rank end
      end
    end
  end
  if not next(found) and GetNumSkillLines and GetSkillLineInfo then
    for i = 1, GetNumSkillLines() do
      local skillName, isHeader, _, rank = GetSkillLineInfo(i)
      if not isHeader and ns.professionLines[skillName] then found[skillName] = rank end
    end
  end
  -- An empty read happens before skills load; never wipe what was known.
  if next(found) then me.profs = found end
end

---------------------------------------------------------------------------
-- Reading containers
---------------------------------------------------------------------------

-- Returns { [itemID] = { count = n, slots = { {bag, slot, count}, ... } } }
local function readContainers(ids)
  local items = {}
  for _, bag in ipairs(ids) do
    local slots = C_Container.GetContainerNumSlots(bag) or 0
    for slot = 1, slots do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      if info and info.itemID then
        local entry = items[info.itemID]
        if not entry then
          entry = { count = 0, slots = {} }
          items[info.itemID] = entry
        end
        local count = info.stackCount or 1
        entry.count = entry.count + count
        table.insert(entry.slots, { bag, slot, count })
        -- Bound to you: it can't go on the auction house.
        if info.isBound then entry.bound = true end
      end
    end
  end
  return items
end

function ns.ScanBags()
  local me = ns.Me()
  me.bags = readContainers(ns.bagIDs)
  me.bagTime = time()
end

function ns.ScanBank()
  if not ns.bankOpen then return end
  local me = ns.Me()
  me.bank = readContainers(ns.bankIDs)
  me.bankTime = time()
end

-- The Scan button: read everything the game lets us read right now.
function ns.ScanNow()
  updateCharacter()
  readProfessions()
  ns.ScanBags()
  ns.ScanBank()
  ns.ClearVerdicts()
  if ns.window and ns.window:IsShown() then ns.window:Redraw() end
end

-- Every item this character holds: { itemID = { bags = entry?, bank = entry? } }
function ns.Holdings(char)
  char = char or ns.Me()
  local all = {}
  for itemID, entry in pairs(char.bags or {}) do
    all[itemID] = all[itemID] or {}
    all[itemID].bags = entry
  end
  for itemID, entry in pairs(char.bank or {}) do
    all[itemID] = all[itemID] or {}
    all[itemID].bank = entry
  end
  return all
end

---------------------------------------------------------------------------
-- Other characters
---------------------------------------------------------------------------

-- Names of your other characters with a profession, from what each saw on its last login.
function ns.WhoHas(...)
  local names, seen = {}, {}
  local me = ns.CharName()
  for i = 1, select("#", ...) do
    local prof = select(i, ...)
    for name, char in pairs(ns.db.chars) do
      if name ~= me and char.profs and char.profs[prof] and not seen[name] then
        seen[name] = true
        table.insert(names, name)
      end
    end
  end
  table.sort(names)
  return names
end

function ns.HasProfession(prof)
  local me = ns.Me()
  return me and me.profs and me.profs[prof] ~= nil
end

---------------------------------------------------------------------------
-- Keep marks: "all-<itemID>" applies to every character, "<Name>-<itemID>" to one.
---------------------------------------------------------------------------

function ns.KeepMark(itemID, charName)
  charName = charName or ns.CharName()
  return ns.db.keeps[charName .. "-" .. itemID] or ns.db.keeps["all-" .. itemID]
end

function ns.SetKeep(itemID, name, allChars, note, tags)
  local key = (allChars and "all" or ns.CharName()) .. "-" .. itemID
  -- A mark is one or the other, never both.
  ns.db.keeps["all-" .. itemID] = nil
  ns.db.keeps[ns.CharName() .. "-" .. itemID] = nil
  ns.db.keeps[key] = { item = itemID, name = name, char = (not allChars) and ns.CharName() or nil, note = note ~= "" and note or nil,
    tags = (tags and #tags > 0) and tags or nil, at = time() }
  -- Keep is the item's one choice now: any other you picked goes.
  local pick = ns.MarkPicks and ns.MarkPicks()[itemID]
  if pick and ns.CHOICE_KEY and ns.CHOICE_KEY[pick.kind] then ns.MarkPicks()[itemID] = nil end
  ns.Refresh()
end

function ns.ClearKeep(itemID)
  local mark = ns.KeepMark(itemID)
  if not mark then return end
  ns.db.keeps[(mark.char or "all") .. "-" .. itemID] = nil
  ns.Refresh()
end

---------------------------------------------------------------------------
-- Events
---------------------------------------------------------------------------

local bankEvents = {}
for _, id in ipairs(ns.bankIDs) do bankEvents[id] = true end

events:SetScript("OnEvent", function(_, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 == ADDON then initDB() end
  elseif event == "PLAYER_LOGIN" then
    updateCharacter()
    ns.ScanBags()
    C_Timer.After(3, readProfessions)
    ns.Quests.Init()
    ns.Style.FollowAccent()
    ns.Launcher.Init()
    ns.RegisterMarks()
    ns.RegisterBankRun()
    ns.RegisterGearOnly()
    ns.RegisterRemember()
    -- ItemTree's data loads a moment after login, and its answers can change with its
    -- settings: judge everything again when either happens.
    local api = rawget(_G, "ItemTreeAPI")
    if type(api) == "table" and api.version == 1 then
      if api.RegisterReadyCallback then pcall(api.RegisterReadyCallback, function() ns.Refresh() end) end
      if api.RegisterChangeCallback then pcall(api.RegisterChangeCallback, function() ns.Refresh() end) end
    end
    ns.RegisterCategories()
  elseif event == "BAG_UPDATE_DELAYED" then
    ns.ScanBags()
    if ns.bankOpen then ns.ScanBank() end
    ns.Refresh()
  elseif event == "BAG_UPDATE" then
    if ns.bankOpen and bankEvents[arg1] then ns.ScanBank() ns.Refresh() end
  elseif event == "BANKFRAME_OPENED" then
    ns.bankOpen = true
    C_Timer.After(0.3, function() ns.ScanBank() ns.Refresh() end)
  elseif event == "BANKFRAME_CLOSED" then
    ns.bankOpen = false
    ns.EndBankRun()
    ns.Refresh()
  elseif event == "PLAYERBANKSLOTS_CHANGED" then
    ns.ScanBank()
    ns.Refresh()
  elseif event == "MERCHANT_SHOW" then
    ns.merchantOpen = true
    ns.Refresh()
  elseif event == "MERCHANT_CLOSED" then
    ns.merchantOpen = false
    ns.Refresh()
  elseif event == "PLAYER_LEVEL_UP" then
    ns.Me().level = arg1 or UnitLevel("player")
    ns.Refresh()
  elseif event == "SKILL_LINES_CHANGED" then
    readProfessions()
    ns.Refresh()
  elseif event == "QUEST_LOG_UPDATE" or event == "QUEST_TURNED_IN" or event == "QUEST_ACCEPTED" or event == "QUEST_REMOVED" then
    if event == "QUEST_TURNED_IN" or event == "QUEST_REMOVED" then ns.EndQuestFor(arg1) end
    ns.Quests.ClearStatus()
    ns.Refresh()
  elseif event == "GET_ITEM_INFO_RECEIVED" then
    ns.Refresh()
  end
end)

for _, event in ipairs({
  "ADDON_LOADED", "PLAYER_LOGIN", "BAG_UPDATE_DELAYED", "BAG_UPDATE", "BANKFRAME_OPENED", "BANKFRAME_CLOSED",
  "PLAYERBANKSLOTS_CHANGED", "MERCHANT_SHOW", "MERCHANT_CLOSED", "PLAYER_LEVEL_UP", "SKILL_LINES_CHANGED",
  "QUEST_LOG_UPDATE", "QUEST_TURNED_IN", "QUEST_ACCEPTED", "QUEST_REMOVED", "GET_ITEM_INFO_RECEIVED",
}) do
  pcall(events.RegisterEvent, events, event)
end

-- Typing it is never required: the bag button and the minimap's addon menu open the window too.
SLASH_PURRGE1 = "/purrge"
SlashCmdList.PURRGE = function() ns.Toggle() end
