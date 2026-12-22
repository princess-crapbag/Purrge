-- Heading out tab: pick every place you're going; see what to bring, what to take out of the
-- bank first, what's on the way, and which quest items can stay in the bank.

local _, ns = ...
local S = ns.Style
local C = S.colors
local Q = ns.Quests

local tab = { label = "Heading out" }
ns.AddTab(tab)

---------------------------------------------------------------------------
-- Skip for now: quests you aren't doing this run, per character, by quest name.
-- { [name] = { ids = {questID, ...}, inLog = true when it was in your log } }
-- A skip lasts until you bring it back, or a quest that was in your log leaves it.
---------------------------------------------------------------------------

function ns.Skips()
  ns.db.ui.skip = ns.db.ui.skip or {}
  local all = ns.db.ui.skip
  local mine = all[ns.CharName()] or {}
  all[ns.CharName()] = mine
  return mine
end

function ns.SkipQuest(name, rels)
  local ids, inLog = {}, false
  for _, r in ipairs(rels) do
    if r.q.name == name then
      ids[#ids + 1] = r.q.id
      if Q.Status(r.q) == "log" then inLog = true end
    end
  end
  ns.Skips()[name] = { ids = ids, inLog = inLog }
  ns.Refresh()
end

function ns.UnskipQuest(name)
  if name then ns.Skips()[name] = nil else wipe(ns.Skips()) end
  ns.Refresh()
end

-- Drop skips whose quest was in your log and no longer is (turned in or abandoned).
local function tidySkips()
  for name, skip in pairs(ns.Skips()) do
    if skip.inLog then
      local still = false
      for _, id in ipairs(skip.ids or {}) do
        if Q.InLog(id) then still = true break end
      end
      if not still then ns.Skips()[name] = nil end
    end
  end
end

-- Where a quest link points: a tag of your own says so itself.
local function placesOf(rel) return rel.places or Q.PlacesNow(rel.q) end

-- What's left before a quest can be handed in. Not said for a tag: you're bringing the
-- item to do the quest, so of course it isn't finished.
local function waitingOn(rel) return not rel.tagged and Q.Waiting(rel.q.id) or nil end

-- Quest items this character holds that a quest still wants:
-- { id, v, holding, places = {area=true}, placeList, quests = {rel...}, skipped = {rel...}, active, allPlaces }
-- quests and places leave out skipped quests; allPlaces counts them too.
function ns.PendingQuestItems()
  tidySkips()
  local skips = ns.Skips()
  local out = {}
  for itemID, holding in pairs(ns.Holdings()) do
    local v = ns.Verdict(itemID, holding)
    if v and v.live and v.rels then
      local e = { id = itemID, v = v, holding = holding, places = {}, quests = {}, placeList = {}, skipped = {}, allPlaces = {} }
      for _, r in ipairs(v.rels) do
        local st = Q.Status(r.q)
        if st == "log" or st == "open" then
          for _, area in ipairs(placesOf(r)) do e.allPlaces[area] = true end
          if skips[r.q.name] then
            e.skipped[#e.skipped + 1] = r
          else
            e.quests[#e.quests + 1] = r
            if st == "log" then e.active = true end
            for _, area in ipairs(placesOf(r)) do
              if not e.places[area] then
                e.places[area] = true
                e.placeList[#e.placeList + 1] = area
              end
            end
          end
        end
      end
      if #e.quests > 0 or #e.skipped > 0 then out[#out + 1] = e end
    end
  end
  table.sort(out, function(a, b) return a.v.item.name < b.v.item.name end)
  return out
end

local function chosen()
  local all = ns.db.ui.dest or {}
  ns.db.ui.dest = all
  local mine = all[ns.CharName()] or {}
  all[ns.CharName()] = mine
  return mine
end

-- Whether the trip you picked needs a tagged item: true, false, or nil when there's no trip
-- or the quest's place is next door to one you picked.
function ns.TripNeeds(rel)
  local set = chosen()
  if not next(set) then return nil end
  if ns.Skips()[rel.q.name] then return false end
  for _, area in ipairs(rel.places) do
    if set[area] and not ns.RouteSkips()[area .. "|" .. (ns.StopPerson(rel, area) or "")] then return true end
  end
  for _, area in ipairs(rel.places) do
    for _, n in ipairs(Q.Neighbors(area)) do if set[n] then return nil end end
  end
  if #rel.places == 0 then return nil end
  return false
end

-- Keep in bags: items that stay in your bags this trip though nothing on it needs them.
-- { [itemID] = true }, per character. The trip ends, and this empties, when no place is picked.
function ns.Staying()
  ns.db.ui.stay = ns.db.ui.stay or {}
  local all = ns.db.ui.stay
  local mine = all[ns.CharName()] or {}
  all[ns.CharName()] = mine
  if next(mine) and not next(chosen()) then wipe(mine) end
  return mine
end

local function toggleStay(itemID)
  local stay = ns.Staying()
  stay[itemID] = not stay[itemID] or nil
  ns.Refresh() -- Bank run's count
  ns.window:Redraw()
end

-- Route steps, per character: your own order of stops ({key, ...}) and the steps you
-- skipped ({ [key] = {label, items} }). Both end with the trip, like Keep in bags.
local function perChar(field)
  ns.db.ui[field] = ns.db.ui[field] or {}
  local all = ns.db.ui[field]
  local mine = all[ns.CharName()] or {}
  all[ns.CharName()] = mine
  return mine
end

function ns.RouteOrder()
  local mine = perChar("routeOrder")
  if #mine > 0 and not next(chosen()) then wipe(mine) end
  return mine
end

function ns.RouteSkips()
  local mine = perChar("routeSkip")
  if next(mine) and not next(chosen()) then wipe(mine) end
  return mine
end

-- One stop per person you hand things to in a place, else one for the place itself.
-- Returns its key ("area|person"), and the person and where they stand when known.
local function stopFor(rel, area)
  local fin = Q.Finisher(rel.q)
  local person = Q.InLog(rel.q.id) and fin and fin.area == area and fin.x and fin.name
  return area .. "|" .. (person or ""), person, fin
end

function ns.StopPerson(rel, area) local _, person = stopFor(rel, area) return person end

-- Whether a quest's place is on the route: picked, and its stop not skipped.
local function onRoute(rel, area)
  if not chosen()[area] then return false end
  return not ns.RouteSkips()[(stopFor(rel, area))]
end

-- Clear route: turn off every place picked, and what you kept in your bags for it.
function ns.ClearHeadingOut()
  wipe(chosen())
  wipe(ns.Staying())
  wipe(perChar("routeOrder"))
  wipe(perChar("routeSkip"))
  ns.Refresh()
end

-- The places you picked, as a route for the world map. A place only skipped quests
-- point to stays off it. Dungeons sit on their entrance, picking the entrance in a
-- zone you also picked, or where you are, when there are two.
function ns.HeadingOutRoute()
  local set = chosen()
  local skips = ns.RouteSkips()
  -- One stop per person you hand things to ("Kernda, Felwood"), for every quest in your
  -- log; a quest you haven't started, or whose hand-in Purrge can't place, gets its zone.
  local byArea, byKey = {}, {}
  for _, e in ipairs(ns.PendingQuestItems()) do
    for _, rel in ipairs(e.quests) do
      for _, area in ipairs(placesOf(rel)) do
        local key, person, fin = stopFor(rel, area)
        if set[area] and not skips[key] then
          local stop = byKey[key]
          if not stop then
            stop = { key = key, area = area, items = {}, quests = {}, seenQ = {}, seenI = {} }
            if person then
              stop.who, stop.x, stop.y = person, fin.x, fin.y
              stop.label = person .. ", " .. Q.ZoneName(area)
            else
              stop.label = Q.ZoneName(area)
            end
            byKey[key] = stop
            byArea[key] = stop
          end
          if not stop.seenI[e.id] then
            stop.seenI[e.id] = true
            stop.items[#stop.items + 1] = e.v.item.name
          end
          stop.itemIDs = stop.seenI
          if not stop.seenQ[rel.q.name] then
            stop.seenQ[rel.q.name] = true
            stop.quests[#stop.quests + 1] = { name = rel.q.name, waiting = waitingOn(rel) }
          end
        end
      end
    end
  end
  local here = C_Map and C_Map.GetBestMapForUnit and C_Map.GetBestMapForUnit("player")
  local list = {}
  for _, stop in pairs(byArea) do
    local area = stop.area
    local doors = ns.Data.entrance[area]
    if doors then
      local pick = doors[1]
      for _, d in ipairs(doors) do
        if set[d[1]] or (here and ns.Data.uiMap[d[1]] == here) then pick = d break end
      end
      stop.mapArea, stop.x, stop.y = pick[1], pick[2], pick[3]
    elseif ns.Data.uiMap[area] then
      stop.mapArea = area
    end
    if stop.mapArea then
      table.sort(stop.items)
      list[#list + 1] = stop
    end
  end
  local legs = ns.OrderStops(list)
  local order = ns.RouteOrder()
  if #order == 0 then return { legs = legs } end
  -- Your own order: the stops you placed, in your order, then any new ones as Purrge
  -- would order them. A leg is each run of stops on one continent.
  local at, flat, cont = {}, {}, {}
  for i, key in ipairs(order) do at[key] = i end
  for _, leg in ipairs(legs) do
    for _, stop in ipairs(leg.stops) do
      flat[#flat + 1] = stop
      cont[stop] = leg.continent
    end
  end
  for i, stop in ipairs(flat) do stop.default = i end
  table.sort(flat, function(a, b)
    local x, y = at[a.key], at[b.key]
    if x and y then return x < y end
    if x or y then return x ~= nil end
    return a.default < b.default
  end)
  local out = {}
  for _, stop in ipairs(flat) do
    local last = out[#out]
    if last and last.continent == cont[stop] then
      last.stops[#last.stops + 1] = stop
    else
      out[#out + 1] = { continent = cont[stop], stops = { stop } }
    end
  end
  return { legs = out, fixed = true }
end

-- The route as steps: travel added, skipped flights and crossings taken out, and each
-- stop numbered as on the world map. A landing shares its flight's number.
local function travelKey(stop) return stop.kind .. ":" .. stop.label .. ">" .. (stop.toName or "") end
ns.TravelKey = travelKey

function ns.HeadingOutSteps()
  local r = ns.HeadingOutRoute()
  if ns.AddFlights then r = ns.AddFlights(r) end
  local skips = ns.RouteSkips()
  local n = 0
  for _, leg in ipairs(r.legs) do
    local stops, dropLand = {}, false
    for _, stop in ipairs(leg.stops) do
      if stop.kind == "land" and dropLand then
        dropLand = false
      else
        dropLand = false
        if stop.kind == "fly" or stop.kind == "cross" then
          stop.key = travelKey(stop)
          if skips[stop.key] then dropLand = stop.kind == "fly" stop = nil end
        end
        if stop then
          if stop.kind ~= "land" then n = n + 1 end
          stop.step = n
          stops[#stops + 1] = stop
        end
      end
    end
    leg.stops = stops
  end
  r.steps = n
  return r
end

local chips, rows, sections = {}, {}, {}

-- The place list shows what you picked, what's on the way, then the busiest places up
-- to SHORT in all; More opens the rest until the window closes.
local SHORT = 6
local showAll, more = false, nil
function ns.CollapsePlaces() showAll = false end

local function chip(page, i)
  local b = chips[i]
  if not b then
    b = S.Button(page, "", function(self)
      local set = chosen()
      set[self.area] = (not set[self.area]) or nil
      ns.window:Redraw()
      ns.Refresh() -- Bank run follows the trip for items you tagged for a quest
    end, 12)
    chips[i] = b
  end
  return b
end

local function section(page, i)
  local s = sections[i]
  if s then return s end
  s = CreateFrame("Frame", nil, page)
  s.title = S.Text(s, 14)
  s.title:SetWordWrap(false)
  s.title:SetPoint("TOPLEFT", 12, -10)
  s.action = S.Button(s, "", function(self) if self.run then self.run() end end, 12)
  s.action:SetPoint("TOPRIGHT", -10, -6)
  s.title:SetPoint("RIGHT", s.action, "LEFT", -10, 0)
  s.empty = S.Text(s, 12, C.dim)
  sections[i] = s
  return s
end

-- Where a quest sends you, in words.
local function placeText(q)
  local zone = Q.NormalizeArea(q.zone)
  local fin = Q.Finisher(q)
  if fin and fin.area and zone and fin.area ~= zone then
    return Q.ZoneName(zone) .. ", turn in at " .. (fin.name or "the quest giver") .. " (" .. Q.ZoneName(fin.area) .. ")"
  elseif fin and fin.area then
    return Q.ZoneName(fin.area) .. (fin.name and (", " .. fin.name) or "")
  elseif zone then
    return Q.ZoneName(zone)
  end
  return "no place on record"
end

local rowCount
-- stayRow: a row nothing on this trip needs, with Keep in bags instead of Skip for now.
local function addRow(parent, y, width, e, stayRow)
  rowCount = rowCount + 1
  local r = rows[rowCount]
  if not r then
    r = CreateFrame("Frame")
    r.line = r:CreateTexture(nil, "ARTWORK")
    r.line:SetColorTexture(unpack(C.line))
    r.line:SetPoint("TOPLEFT")
    r.line:SetPoint("TOPRIGHT")
    r.line:SetHeight(1)
    r.tag = S.Text(r, 12, C.teal)
    r.tag:SetWordWrap(false)
    r.tag:SetPoint("TOPRIGHT", 0, -8)
    r.name = S.Text(r, 13)
    r.name:SetWordWrap(false)
    r.name:SetPoint("TOPLEFT", 0, -8)
    r.name:SetPoint("RIGHT", r.tag, "LEFT", -10, 0)
    r.qlines = {}
    -- Hovering the item's row lights it in your bags; the quest lines and buttons on it
    -- count as the row (IsMouseOver), so moving onto them keeps the light.
    r:EnableMouse(true)
    r:SetScript("OnEnter", function(self) if ns.ShowInBags then ns.ShowInBags(self.itemID) end end)
    r:SetScript("OnLeave", function(self)
      C_Timer.After(0, function()
        if not self:IsMouseOver() and ns.HideInBags then ns.HideInBags() end
      end)
    end)
    rows[rowCount] = r
  end
  r:SetParent(parent)
  r:ClearAllPoints()
  r:SetPoint("TOPLEFT", 12, -y)
  r:SetWidth(width)
  r.itemID = e.id
  ns.PaintItemRow(r)
  r.name:SetText(ns.Hi(e.v.item.name) .. (e.v.count > 1 and ("  ×" .. e.v.count) or ""))
  r.name:SetTextColor(unpack(S.QualityColor(e.v.item.quality)))
  if e.holding.bags then
    r.tag:SetText(e.holding.bank and "bags + bank" or "in bags")
    r.tag:SetTextColor(unpack(C.teal))
  else
    r.tag:SetText("in bank")
    r.tag:SetTextColor(unpack(C.orange))
  end
  -- One line per quest, each with Skip for now; the ones in your log open it when clicked.
  for _, l in ipairs(r.qlines) do l:Hide() end
  for _, w in ipairs(r.waits or {}) do w:Hide() end
  r.skips = r.skips or {}
  for _, b in ipairs(r.skips) do b:Hide() end
  local staying = stayRow and ns.Staying()[e.id] or false
  local skipW = stayRow and math.max(S.Measure("Keep in bags", 12), S.Measure("Keeping", 12)) + 20
    or S.Measure("Skip for now", 12) + 20
  if stayRow and not r.stay then
    r.stay = S.Button(r, "", function(self) toggleStay(self.itemID) end, 12)
    r.stay.outlineOn = true
    r.stay.textColor = C.text
    r.stayLine = S.Text(r, 12, C.teal)
    r.stayLine:SetText("Staying in your bags this trip")
  end
  if r.stay then
    r.stay:SetShown(stayRow == true)
    r.stayLine:SetShown(staying)
  end
  if stayRow then
    r.stay.itemID = e.id
    r.stay:SetLabel(staying and "Keeping" or "Keep in bags")
    r.stay:SetWidth(skipW)
    r.stay:SetOn(staying, C.teal)
    r.stay.tip = staying and "Staying in your bags this trip. Click to let it go in the bank."
      or "Leaves this out when you bank the rest, and out of Bank run, until you clear the route."
    r.stay:ClearAllPoints()
    r.stay:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -24)
  end
  local qy, seen, n = 28, {}, 0
  for _, rel in ipairs(e.quests) do
    if not seen[rel.q.name] then
      seen[rel.q.name] = true
      n = n + 1
      local inLog = Q.Status(rel.q) == "log"
      local line = r.qlines[n]
      if not line then line = S.QuestLine(r) r.qlines[n] = line end
      line:ClearAllPoints()
      line:SetPoint("TOPLEFT", 0, -qy)
      local skip = r.skips[n]
      if not skip then
        skip = S.Button(r, "Skip for now", function(self) ns.SkipQuest(self.questName, self.rels) end, 12)
        skip.tip = "Not doing this quest this trip. Its items can go in the bank."
        r.skips[n] = skip
      end
      skip.questName, skip.rels = rel.q.name, e.quests
      skip:SetWidth(skipW)
      skip:ClearAllPoints()
      skip:SetPoint("TOPRIGHT", r, "TOPRIGHT", 0, -(qy - 4))
      skip:SetShown(not stayRow)
      local lh = line:Set(rel.q.id, rel.q.name, (rel.tagged and "you tagged it for this · " or "") .. (inLog and "in your log" or "not started") .. " · " .. placeText(rel.q), inLog, width - skipW - 10)
      qy = qy + math.max(lh, 18) + 8
      -- What's left before you can hand it in, so you know before you set out.
      r.waits = r.waits or {}
      local wait = r.waits[n]
      local waiting = inLog and waitingOn(rel)
      if waiting then
        if not wait then wait = S.Text(r, 12, C.orange) r.waits[n] = wait end
        wait:ClearAllPoints()
        wait:SetPoint("TOPLEFT", 0, -(qy - 6))
        wait:SetWidth(width - skipW - 10)
        wait:SetText("Not ready: " .. waiting)
        wait:Show()
        qy = qy + wait:GetStringHeight() + 4
      elseif wait then
        wait:Hide()
      end
    end
  end
  if n == 0 then
    -- Every quest for this item is skipped.
    n = 1
    local line = r.qlines[1]
    if not line then line = S.QuestLine(r) r.qlines[1] = line end
    line:ClearAllPoints()
    line:SetPoint("TOPLEFT", 0, -qy)
    local names = {}
    for _, rel in ipairs(e.skipped) do names[rel.q.name] = true end
    local list = {}
    for name in pairs(names) do list[#list + 1] = name end
    table.sort(list)
    qy = qy + math.max(line:Set(nil, "Skipped for now", table.concat(list, ", "), false, stayRow and width - skipW - 10 or width), stayRow and 18 or 0) + 6
  end
  if staying then
    r.stayLine:ClearAllPoints()
    r.stayLine:SetPoint("TOPLEFT", 0, -(qy - 4))
    r.stayLine:SetWidth(width - skipW - 10)
    qy = qy + r.stayLine:GetStringHeight() + 4
  end
  local h = qy + 2
  r:SetHeight(h)
  r:Show()
  return h
end

local function slotsOf(list, where)
  local slots = {}
  for _, e in ipairs(list) do
    local entry = e.holding[where]
    if entry then
      for _, s in ipairs(entry.slots) do slots[#slots + 1] = s end
    end
  end
  return slots
end

-- Skipped for now: one line per skipped quest, with the items you hold for it.
local skippedBox
local function drawSkipped(page, y, width, items)
  local byName, order = {}, {}
  for _, e in ipairs(items) do
    for _, rel in ipairs(e.skipped) do
      local name = rel.q.name
      if not byName[name] then byName[name] = {} order[#order + 1] = name end
      byName[name][e.v.item.name] = true
    end
  end
  for name in pairs(ns.Skips()) do
    if not byName[name] then byName[name] = {} order[#order + 1] = name end
  end
  if not skippedBox then
    skippedBox = CreateFrame("Frame", nil, page)
    skippedBox.title = S.Text(skippedBox, 14, C.grey)
    skippedBox.title:SetWordWrap(false)
    skippedBox.title:SetPoint("TOPLEFT", 12, -10)
    skippedBox.all = S.Button(skippedBox, "Bring all back", function() ns.UnskipQuest(nil) end, 12)
    skippedBox.all:SetPoint("TOPRIGHT", -10, -6)
    skippedBox.title:SetPoint("RIGHT", skippedBox.all, "LEFT", -10, 0)
    skippedBox.rows = {}
  end
  local box = skippedBox
  for _, r in ipairs(box.rows) do r:Hide() end
  if #order == 0 then box:Hide() return y end
  table.sort(order)
  box:SetParent(page)
  box:ClearAllPoints()
  box:SetPoint("TOPLEFT", 0, -y)
  box:SetWidth(width)
  S.Box(box, C.panel, C.line)
  box.title:SetText("Skipped for now · " .. #order)
  local backW = S.Measure("Bring back", 12) + 20
  local inner = 38
  for i, name in ipairs(order) do
    local r = box.rows[i]
    if not r then
      r = CreateFrame("Frame", nil, box)
      r.line = r:CreateTexture(nil, "ARTWORK")
      r.line:SetColorTexture(unpack(C.line))
      r.line:SetPoint("TOPLEFT")
      r.line:SetPoint("TOPRIGHT")
      r.line:SetHeight(1)
      r.back = S.Button(r, "Bring back", function(self) ns.UnskipQuest(self.questName) end, 12)
      r.back:SetPoint("TOPRIGHT", 0, -6)
      r.text = S.Text(r, 12, C.dim)
      r.text:SetPoint("TOPLEFT", 0, -8)
      box.rows[i] = r
    end
    r.back.questName = name
    r.back:SetWidth(backW)
    local items = {}
    for item in pairs(byName[name]) do items[#items + 1] = item end
    table.sort(items)
    r.text:SetWidth(width - 24 - backW - 10)
    r.text:SetText(ns.Hi(name) .. (#items > 0 and ("|n|cff9d978a" .. table.concat(items, ", ") .. "|r") or ""))
    local h = math.max(r.text:GetStringHeight(), 18) + 14
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 12, -inner)
    r:SetSize(width - 24, h)
    r:Show()
    inner = inner + h
  end
  box:SetHeight(inner + 6)
  box:Show()
  return y + inner + 6 + 8
end

---------------------------------------------------------------------------
-- Your route, step by step: numbered as on the world map, each with Skip, and stops
-- you can drag into your own order.
---------------------------------------------------------------------------

local stepBox, skipBox
local stepRows, legLabels, skipRows = {}, {}, {}

-- The item your mouse is over in your bags or bank: its steps and rows get a gold edge.
local litItem

local CLEAR = { 0, 0, 0, 0 }
local function paintRow(r, lit)
  if r.dragging then return end
  if lit then S.Box(r, C.hover, C.gold)
  elseif r.hovered then S.Box(r, C.hover, C.hover)
  else S.Box(r, CLEAR, CLEAR) end
end

local function stepLit(r)
  return litItem and r.stop and r.stop.itemIDs and r.stop.itemIDs[litItem] and true or false
end

-- An item row's edge: gold while its item is under your mouse in your bags or bank.
function ns.PaintItemRow(r)
  if litItem and r.itemID == litItem then
    S.Box(r, C.hover, C.gold)
  else
    S.Box(r, CLEAR, CLEAR)
  end
end

-- Called while your mouse is over an item outside Purrge (nil when it leaves).
function ns.LightHeadingOut(itemID)
  if itemID == litItem then return end
  litItem = itemID
  for _, r in ipairs(stepRows) do if r:IsShown() then paintRow(r, stepLit(r)) end end
  for _, r in ipairs(rows) do if r:IsShown() then ns.PaintItemRow(r) end end
end

local function redraw()
  if ns.RefreshRouteMap then ns.RefreshRouteMap() end
  ns.Refresh()
  if ns.window and ns.window:IsShown() then ns.window:Redraw() end
end

local function skipStep(stop)
  local items
  if not stop.kind and stop.items and #stop.items > 0 then items = table.concat(stop.items, ", ") end
  ns.RouteSkips()[stop.key] = { label = ns.StepTitle(stop), items = items }
  redraw()
end

local function bringBack(key)
  if key then ns.RouteSkips()[key] = nil else wipe(ns.RouteSkips()) end
  redraw()
end

-- What a step says: "Kernda, Felwood", "Fly Everlook → Talonbranch Glade, Felwood".
local function short(name) return (name:gsub(",.*$", "")) end
function ns.StepTitle(stop)
  if stop.kind == "fly" then
    return "Fly " .. short(stop.label:gsub("^Fly from ", "")) .. " → " .. stop.toName
  elseif stop.kind == "cross" then
    return (stop.ride == "zeppelin" and "Zeppelin " or "Boat ") .. short(stop.label:gsub("^%a+ from ", "")) .. " → " .. stop.toName
  elseif stop.kind == "land" then
    return stop.label
  end
  return stop.label or (stop.who .. ", " .. Q.ZoneName(stop.area))
end

-- Dragging: the stop being moved, and where it would land.
local drag
local insertLine

local function cursorY()
  local _, y = GetCursorPosition()
  return y
end

-- The gap the cursor is over: before the first stop row whose middle is below it.
local function dropIndex()
  local y = cursorY()
  local list = drag.rows
  for i, r in ipairs(list) do
    local _, mid = r:GetCenter()
    if mid and y > mid * r:GetEffectiveScale() then return i end
  end
  return #list + 1
end

local function placeInsert(i)
  local list = drag.rows
  insertLine:ClearAllPoints()
  if list[i] then
    insertLine:SetPoint("BOTTOMLEFT", list[i], "TOPLEFT", 0, -1)
    insertLine:SetPoint("BOTTOMRIGHT", list[i], "TOPRIGHT", 0, -1)
  else
    insertLine:SetPoint("TOPLEFT", list[#list], "BOTTOMLEFT", 0, 1)
    insertLine:SetPoint("TOPRIGHT", list[#list], "BOTTOMRIGHT", 0, 1)
  end
  insertLine:Show()
end

local function dragUpdate(row)
  if not drag then return end
  if not drag.moving then
    if math.abs(cursorY() - drag.startY) < 4 * row:GetEffectiveScale() then return end
    drag.moving = true
    S.Box(row, C.hover, C.gold)
    row.dragging = true
    GameTooltip:Hide()
  end
  -- Near the top or bottom of the page, scroll it.
  local w = ns.window
  if w and w.scroll then
    local sc = w.scroll:GetEffectiveScale()
    local y = cursorY() / sc
    local top, bottom = w.scroll:GetTop(), w.scroll:GetBottom()
    if top and y > top - 24 then w.ScrollTo(w.scroll:GetVerticalScroll() - 8)
    elseif bottom and y < bottom + 24 then w.ScrollTo(w.scroll:GetVerticalScroll() + 8) end
  end
  drag.target = dropIndex()
  placeInsert(drag.target)
end

local function dragEnd(row)
  local d = drag
  drag = nil
  row:SetScript("OnUpdate", nil)
  insertLine:Hide()
  row.dragging = nil
  paintRow(row, stepLit(row))
  if not d or not d.moving then
    -- A click, not a drag: a TomTom waypoint, as on the map.
    if row.stop and ns.HasTomTom and ns.HasTomTom() and ns.WaypointStop(row.stop) then
      ns.Print("Waypoint set: " .. ns.StepTitle(row.stop) .. ".")
    end
    return
  end
  local keys = {}
  for _, r in ipairs(d.rows) do keys[#keys + 1] = r.stop.key end
  local from, to = d.index, d.target
  if to == from or to == from + 1 then return end
  local key = table.remove(keys, from)
  if to > from then to = to - 1 end
  table.insert(keys, to, key)
  local order = ns.RouteOrder()
  wipe(order)
  for i, k in ipairs(keys) do order[i] = k end
  redraw()
end

local GRIP = 2 -- dot size of the drag grip


local function stepRow(i)
  local r = stepRows[i]
  if r then return r end
  r = CreateFrame("Frame")
  r.line = r:CreateTexture(nil, "ARTWORK")
  r.line:SetColorTexture(unpack(C.line))
  r.line:SetPoint("TOPLEFT")
  r.line:SetPoint("TOPRIGHT")
  r.line:SetHeight(1)
  r.chip = CreateFrame("Frame", nil, r)
  r.num = S.Text(r.chip, 12)
  r.num:SetPoint("CENTER", 0, 0)
  r.num:SetWordWrap(false)
  r.grip = {}
  for k = 1, 6 do
    local t = r:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(unpack(C.dim))
    t:SetSize(GRIP, GRIP)
    t:SetPoint("TOPLEFT", 2 + ((k - 1) % 2) * 4, -(9 + math.floor((k - 1) / 2) * 4))
    r.grip[k] = t
  end
  r.title = S.Text(r, 13)
  r.sub = S.Text(r, 12, C.dim)
  r.skip = S.Button(r, "Skip", function(self) skipStep(self.stop) end, 12)
  r:EnableMouse(true)
  r:SetScript("OnEnter", function(self)
    if drag then return end
    self.hovered = self.draggable
    paintRow(self, stepLit(self))
    -- Light this stop's items in your open bags and bank.
    if self.stop.itemIDs and ns.ShowInBags then ns.ShowInBags(self.stop.itemIDs) end
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:ClearLines()
    GameTooltip:AddLine(ns.StepTitle(self.stop), C.gold[1], C.gold[2], C.gold[3])
    if self.draggable then GameTooltip:AddLine("Drag to change the order.", 1, 1, 1) end
    if ns.HasTomTom and ns.HasTomTom() then GameTooltip:AddLine("Click for a TomTom waypoint here.", C.dim[1], C.dim[2], C.dim[3]) end
    GameTooltip:Show()
  end)
  r:SetScript("OnLeave", function(self)
    self.hovered = false
    if not drag then paintRow(self, stepLit(self)) end
    if ns.HideInBags then ns.HideInBags() end
    GameTooltip:Hide()
  end)
  r:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" then return end
    if not self.draggable then
      drag = { rows = {}, index = 0, startY = cursorY() }
    else
      drag = { rows = self.dragRows, index = self.dragIndex, startY = cursorY() }
    end
    self:SetScript("OnUpdate", self.draggable and dragUpdate or nil)
  end)
  r:SetScript("OnMouseUp", function(self) dragEnd(self) end)
  r:SetScript("OnHide", function(self)
    if drag and drag.rows == self.dragRows then drag = nil self:SetScript("OnUpdate", nil) if insertLine then insertLine:Hide() end end
  end)
  stepRows[i] = r
  return r
end

local function legLabel(i)
  local t = legLabels[i]
  if not t then t = S.Text(stepBox, 12, C.dim) t:SetWordWrap(false) legLabels[i] = t end
  return t
end

-- What a stop is for, under its name: its quests, then the items you bring.
local function stopDetails(stop)
  local qs = {}
  for _, q in ipairs(stop.quests or {}) do qs[#qs + 1] = q.name end
  local text = table.concat(qs, "; ")
  if stop.items and #stop.items > 0 then
    text = text .. (text ~= "" and "  ·  " or "") .. table.concat(stop.items, ", ")
  end
  return text
end

local function drawSteps(page, y, width)
  if not stepBox then
    stepBox = CreateFrame("Frame", nil, page)
    stepBox.title = S.Text(stepBox, 14, C.gold)
    stepBox.title:SetWordWrap(false)
    stepBox.title:SetPoint("TOPLEFT", 12, -10)
    stepBox.fold = S.Button(stepBox, "Hide steps", function()
      ns.db.ui.stepsFolded = not ns.db.ui.stepsFolded or nil
      ns.window:Redraw()
    end, 12)
    stepBox.fold:SetPoint("TOPRIGHT", -10, -6)
    stepBox.reset = S.Button(stepBox, "Purrge's order", function()
      wipe(ns.RouteOrder())
      redraw()
    end, 12)
    stepBox.reset.tip = "Puts the stops back in the order Purrge picks: from where you are, zone to zone."
    stepBox.reset:SetPoint("RIGHT", stepBox.fold, "LEFT", -6, 0)
    stepBox.intro = S.Text(stepBox, 12, C.dim)
    insertLine = stepBox:CreateTexture(nil, "OVERLAY")
    insertLine:SetColorTexture(unpack(C.gold))
    insertLine:SetHeight(2)
    insertLine:Hide()
  end
  local box = stepBox
  box:SetParent(page)
  box:ClearAllPoints()
  box:SetPoint("TOPLEFT", 0, -y)
  box:SetWidth(width)
  S.Box(box, C.panel, C.line)
  for _, r in ipairs(stepRows) do r:Hide() end
  for _, t in ipairs(legLabels) do t:Hide() end

  local r = ns.HeadingOutSteps()
  local folded = ns.db.ui.stepsFolded
  local custom = #ns.RouteOrder() > 0
  box.title:SetText("Your route · " .. r.steps .. (r.steps == 1 and " step" or " steps"))
  box.fold:SetLabel(folded and "Show steps" or "Hide steps")
  box.reset:SetShown(custom and not folded)
  box.title:SetPoint("RIGHT", (custom and not folded) and box.reset or box.fold, "LEFT", -10, 0)
  if folded or r.steps == 0 then
    box.intro:Hide()
    local h = 36
    if r.steps == 0 then
      box.intro:Show()
      box.intro:ClearAllPoints()
      box.intro:SetPoint("TOPLEFT", 12, -36)
      box.intro:SetWidth(width - 24)
      box.intro:SetText("Every stop is skipped. Bring one back below.")
      h = 36 + box.intro:GetStringHeight() + 10
    end
    box:SetHeight(h)
    box:Show()
    return y + h + 8
  end

  box.intro:Show()
  box.intro:ClearAllPoints()
  box.intro:SetPoint("TOPLEFT", 12, -36)
  box.intro:SetWidth(width - 24)
  box.intro:SetText("Numbers match the pins on your world map. Drag a stop to change the order. Skip takes a step off the route and the map; a skipped stop's items can go in the bank.")
  local inner = 36 + box.intro:GetStringHeight() + 8

  local chipW = S.Measure(tostring(r.steps), 12) + 12
  chipW = math.max(chipW, 24)
  local skipW = S.Measure("Skip", 12) + 20
  local textX = 10 + chipW + 10
  local textW = width - 24 - textX - skipW - 10
  -- Stops you can drag, in route order; flights follow from them.
  local dragRows = {}
  local n, nl = 0, 0
  local legs = 0
  for _, leg in ipairs(r.legs) do if #leg.stops > 0 then legs = legs + 1 end end
  for _, leg in ipairs(r.legs) do
    if #leg.stops > 0 then
      if legs > 1 then
        nl = nl + 1
        local t = legLabel(nl)
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT", 12, -(inner + 2))
        t:SetWidth(width - 24)
        t:SetText(leg.continent)
        t:Show()
        inner = inner + 20
      end
      for _, stop in ipairs(leg.stops) do
        if stop.kind ~= "land" then
          n = n + 1
          local row = stepRow(n)
          row:SetParent(box)
          row:ClearAllPoints()
          row:SetPoint("TOPLEFT", 12, -inner)
          row:SetWidth(width - 24)
          row.stop = stop
          paintRow(row, stepLit(row))
          local travel = stop.kind ~= nil
          row.draggable = not travel
          for _, t in ipairs(row.grip) do t:SetShown(not travel) end
          row.chip:ClearAllPoints()
          row.chip:SetPoint("TOPLEFT", 10, -6)
          row.chip:SetSize(chipW, 18)
          local c = travel and C.teal or C.gold
          S.Box(row.chip, c, c)
          row.num:SetTextColor(0.106, 0.078, 0.031, 1)
          row.num:SetText(tostring(stop.step))
          local title = ns.StepTitle(stop)
          if stop.who and stop.x and not travel then
            title = title .. "  |cff9d978a" .. math.floor(stop.x + 0.5) .. ", " .. math.floor(stop.y + 0.5) .. "|r"
          end
          row.title:ClearAllPoints()
          row.title:SetPoint("TOPLEFT", textX, -7)
          row.title:SetWidth(textW)
          row.title:SetText(title)
          local h = 7 + row.title:GetStringHeight()
          local details = not travel and stopDetails(stop) or ""
          if details ~= "" then
            row.sub:Show()
            row.sub:ClearAllPoints()
            row.sub:SetPoint("TOPLEFT", textX, -(h + 3))
            row.sub:SetWidth(textW)
            row.sub:SetText(details)
            h = h + 3 + row.sub:GetStringHeight()
          else
            row.sub:Hide()
          end
          h = math.max(h + 8, 30)
          row.skip.stop = stop
          row.skip:SetWidth(skipW)
          row.skip.tip = travel and "Ride this stretch instead. The route won't add another flight here."
            or "Takes this stop off the route and the map. Its items move to the ones that could go in the bank."
          row.skip:ClearAllPoints()
          row.skip:SetPoint("TOPRIGHT", 0, -4)
          row:SetHeight(h)
          row:Show()
          if not travel then
            dragRows[#dragRows + 1] = row
            row.dragIndex = #dragRows
          end
          inner = inner + h
        end
      end
    end
  end
  for _, row in ipairs(dragRows) do row.dragRows = dragRows end
  inner = inner + 6
  box:SetHeight(inner)
  box:Show()
  return y + inner + 8
end

-- Skipped steps, with Bring back.
local function drawStepSkips(page, y, width)
  local skips = ns.RouteSkips()
  -- A stop whose place you unpicked is no longer skipped: it isn't on the route at all.
  local set = chosen()
  for key in pairs(skips) do
    local area = tonumber(key:match("^(%d+)|"))
    if area and not set[area] then skips[key] = nil end
  end
  local keys = {}
  for key in pairs(skips) do keys[#keys + 1] = key end
  if not skipBox then
    skipBox = CreateFrame("Frame", nil, page)
    skipBox.title = S.Text(skipBox, 14, C.grey)
    skipBox.title:SetWordWrap(false)
    skipBox.title:SetPoint("TOPLEFT", 12, -10)
    skipBox.all = S.Button(skipBox, "Bring all back", function() bringBack(nil) end, 12)
    skipBox.all:SetPoint("TOPRIGHT", -10, -6)
    skipBox.title:SetPoint("RIGHT", skipBox.all, "LEFT", -10, 0)
  end
  local box = skipBox
  for _, r in ipairs(skipRows) do r:Hide() end
  if #keys == 0 then box:Hide() return y end
  table.sort(keys, function(a, b) return skips[a].label < skips[b].label end)
  box:SetParent(page)
  box:ClearAllPoints()
  box:SetPoint("TOPLEFT", 0, -y)
  box:SetWidth(width)
  S.Box(box, C.panel, C.line)
  box.title:SetText("Skipped steps · " .. #keys)
  local backW = S.Measure("Bring back", 12) + 20
  local inner = 38
  for i, key in ipairs(keys) do
    local r = skipRows[i]
    if not r then
      r = CreateFrame("Frame", nil, box)
      r.line = r:CreateTexture(nil, "ARTWORK")
      r.line:SetColorTexture(unpack(C.line))
      r.line:SetPoint("TOPLEFT")
      r.line:SetPoint("TOPRIGHT")
      r.line:SetHeight(1)
      r.back = S.Button(r, "Bring back", function(self) bringBack(self.key) end, 12)
      r.back:SetPoint("TOPRIGHT", 0, -6)
      r.text = S.Text(r, 12, C.dim)
      r.text:SetPoint("TOPLEFT", 0, -8)
      skipRows[i] = r
    end
    r:SetParent(box)
    r.back.key = key
    r.back:SetWidth(backW)
    local s = skips[key]
    r.text:SetWidth(width - 24 - backW - 10)
    r.text:SetText(ns.Hi(s.label) .. (s.items and ("|n|cff9d978a" .. s.items .. "|r") or ""))
    local h = math.max(r.text:GetStringHeight(), 18) + 14
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 12, -inner)
    r:SetSize(width - 24, h)
    r:Show()
    inner = inner + h
  end
  box:SetHeight(inner + 6)
  box:Show()
  return y + inner + 6 + 8
end

function tab.Draw(page, width)
  rowCount = 0
  local items = ns.PendingQuestItems()
  local set = chosen()

  -- Places and how many of your items each one wants
  local count, active = {}, {}
  for _, e in ipairs(items) do
    for _, area in ipairs(e.placeList) do
      count[area] = (count[area] or 0) + 1
      if e.active then active[area] = true end
    end
  end
  -- Quests in your log you can't hand in yet, by where they're handed in.
  -- notReady[area] = { [quest name] = true }; waits = { [quest name] = { why, rels } }
  local notReady, waits = {}, {}
  for _, e in ipairs(items) do
    for _, rel in ipairs(e.quests) do
      local why = Q.Status(rel.q) == "log" and waitingOn(rel)
      if why then
        waits[rel.q.name] = waits[rel.q.name] or { why = why, rels = e.quests }
        for _, area in ipairs(Q.PlacesNow(rel.q)) do
          notReady[area] = notReady[area] or {}
          notReady[area][rel.q.name] = true
        end
      end
    end
  end
  -- Forget picks that no longer have anything, skipped quests included, so a pick
  -- comes back with its quests when you bring them back.
  local anyAt = {}
  for _, e in ipairs(items) do for area in pairs(e.allPlaces) do anyAt[area] = true end end
  if Q.ready then -- before that, nothing is known yet, so nothing is forgotten
    for area in pairs(set) do if not anyAt[area] then set[area] = nil end end
  end
  local near = {}
  for area in pairs(set) do
    for _, n in ipairs(Q.Neighbors(area)) do
      if not set[n] then near[n] = true end
    end
  end
  local places = {}
  for area in pairs(count) do places[#places + 1] = area end
  table.sort(places, function(a, b)
    if (active[a] and 1 or 0) ~= (active[b] and 1 or 0) then return active[a] ~= nil end
    if count[a] ~= count[b] then return count[a] > count[b] end
    return Q.ZoneName(a) < Q.ZoneName(b)
  end)

  local intro = page.intro or S.Text(page, 12, C.dim)
  page.intro = intro
  intro:SetPoint("TOPLEFT")
  intro:SetWidth(width)
  if not Q.ready then
    intro:SetText("Reading QuestieDB… this takes a few seconds after you log in.")
  elseif #places == 0 then
    intro:SetText("None of your quest items are waiting on a quest right now.")
  else
    intro:SetText("Where are you heading? Pick as many places as you like. A dashed outline means only quests you haven't started point there.")
  end
  local y = intro:GetStringHeight() + 10

  -- Which places show: picked and on the way always, then the busiest (places is
  -- already busiest first), up to SHORT; the rest wait behind More.
  local visible, shownCount = {}, 0
  for _, area in ipairs(places) do
    if set[area] or near[area] then visible[area] = true shownCount = shownCount + 1 end
  end
  for _, area in ipairs(places) do
    if shownCount >= SHORT then break end
    if not visible[area] then visible[area] = true shownCount = shownCount + 1 end
  end
  local hidden = #places - shownCount

  local buttons, n = {}, 0
  for _, area in ipairs(places) do
    if showAll or visible[area] then
      n = n + 1
      local b = chip(page, n)
      b.area = area
      b.dashed = not active[area]
      local nr = 0
      for _ in pairs(notReady[area] or {}) do nr = nr + 1 end
      -- Orange on a plain chip, dark brown on a picked (gold) one, so it reads on both.
      local nrText = nr > 0 and ("  |cff" .. (set[area] and "7a3d00" or "ff9e2e") .. "· " .. nr .. " not ready|r") or ""
      b:SetLabel(Q.ZoneName(area) .. "  " .. count[area] .. (near[area] and "  · on the way" or "") .. nrText)
      b.textColor = near[area] and C.teal or nil
      b:SetOn(set[area] == true)
      buttons[#buttons + 1] = b
    end
  end
  for i = n + 1, #chips do chips[i]:Hide() end
  if hidden > 0 then
    if not more then
      more = S.Button(page, "", function()
        showAll = not showAll
        ns.window:Redraw()
      end, 12)
    end
    more:SetLabel(showAll and "Fewer" or ("More · " .. hidden))
    more.textColor = C.dim
    more.tip = showAll and "Back to the places you picked, the ones on the way, and the busiest." or "Shows every place your quest items point to."
    more:SetOn(false)
    buttons[#buttons + 1] = more
  elseif more then
    more:Hide()
  end
  y = y + S.Flow(buttons, page, width, 0, y, 4) + 14
  if next(set) then
    y = y + ns.RouteMapButton(page, "headout", 0, y) + 14
    y = drawSteps(page, y, width)
    y = drawStepSkips(page, y, width)
  else
    if page.routeMapButton then
      page.routeMapButton:Hide()
      if page.clearRouteButton then page.clearRouteButton:Hide() end
    end
    if stepBox then stepBox:Hide() end
    if skipBox then skipBox:Hide() end
  end

  -- Say before you set out which quests on this route can't be handed in yet.
  local held = {}
  for area in pairs(set) do
    for name in pairs(notReady[area] or {}) do held[name] = true end
  end
  local heldNames = {}
  for name in pairs(held) do heldNames[#heldNames + 1] = name end
  table.sort(heldNames)
  local box = page.notReady
  if #heldNames > 0 then
    if not box then
      box = CreateFrame("Frame", nil, page)
      box.title = S.Text(box, 13, C.orange)
      box.title:SetPoint("TOPLEFT", 10, -8)
      box.text = S.Text(box, 12, C.dim)
      box.skip = S.Button(box, "", function(self)
        for _, name in ipairs(self.names) do ns.SkipQuest(name, waits[name] and waits[name].rels or {}) end
      end, 12)
      box.skip.tip = "Not doing these this run: their items leave this trip until you bring them back."
      page.notReady = box
    end
    local n = #heldNames
    box.skip.names = heldNames
    box.skip:SetLabel(n == 1 and "Skip it for now" or n == 2 and "Skip both for now" or ("Skip all " .. n .. " for now"))
    -- Group the quests by what they're waiting on: "A and B: needs Neutral with ...".
    local byWhy, whys = {}, {}
    for _, name in ipairs(heldNames) do
      local why = waits[name].why
      if not byWhy[why] then byWhy[why] = {} whys[#whys + 1] = why end
      table.insert(byWhy[why], name)
    end
    local lines = {}
    for _, why in ipairs(whys) do
      local list = byWhy[why]
      local names = #list == 1 and list[1] or (table.concat(list, ", ", 1, #list - 1) .. " and " .. list[#list])
      lines[#lines + 1] = names .. ": " .. why:gsub("^%u", string.lower) .. "."
    end
    local textW = width - 20 - box.skip:GetWidth() - 10
    box.title:SetWidth(textW)
    box.title:SetText(n == 1 and "1 quest on this route can't be handed in yet"
      or (n .. " quests on this route can't be handed in yet"))
    box.text:ClearAllPoints()
    box.text:SetPoint("TOPLEFT", box.title, "BOTTOMLEFT", 0, -3)
    box.text:SetWidth(textW)
    box.text:SetText(table.concat(lines, "|n"))
    local h = 8 + box.title:GetStringHeight() + 3 + box.text:GetStringHeight() + 8
    h = math.max(h, box.skip:GetHeight() + 16)
    box.skip:ClearAllPoints()
    box.skip:SetPoint("RIGHT", box, "RIGHT", -10, 0)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 0, -y)
    box:SetSize(width, h)
    S.Box(box, { 0.165, 0.122, 0.071, 1 }, { 0.420, 0.290, 0.118, 1 })
    box:Show()
    y = y + h + 10
  elseif box then
    box:Hide()
  end

  for _, s in ipairs(sections) do s:Hide() end
  for _, r in ipairs(rows) do r:Hide() end
  if not next(set) then
    return drawSkipped(page, y, width, items) + 8
  end

  local bring, grab, onWay, canBank = {}, {}, {}, {}
  local searching = ns.SearchTerm() ~= nil
  for _, e in ipairs(items) do
    if searching and not ns.SearchItem(e.id, e.v) then
      -- Not shown while searching; the buttons move only what's shown.
    else
    local here, nearby = false, false
    for _, rel in ipairs(e.quests) do
      for _, area in ipairs(placesOf(rel)) do
        if onRoute(rel, area) then here = true elseif near[area] and not set[area] then nearby = true end
      end
    end
    if here then
      if e.holding.bags then bring[#bring + 1] = e else grab[#grab + 1] = e end
    elseif nearby then
      onWay[#onWay + 1] = e
    elseif e.holding.bags then
      canBank[#canBank + 1] = e
    end
    end
  end

  local names = {}
  for area in pairs(set) do names[#names + 1] = Q.ZoneName(area) end
  table.sort(names)

  local defs = {
    { list = bring, title = "Bring to " .. table.concat(names, ", "), color = C.gold, empty = "Nothing in your bags is needed there." },
    { list = grab, title = "Take out of the bank first", color = C.orange, empty = "Nothing in your bank is needed for this trip.",
      action = "Take these out", where = "bank" },
    { list = onWay, title = "On the way", color = C.teal, empty = "No other quest items are for places next door." },
    { list = canBank, title = "Not needed this trip: these could go in the bank", color = C.grey, empty = "Every quest item in your bags is useful on this trip.",
      action = "Put these in the bank", where = "bags", stayRow = true },
  }
  local stay = ns.Staying()
  for i, d in ipairs(defs) do
    local s = section(page, i)
    s:ClearAllPoints()
    s:SetPoint("TOPLEFT", 0, -y)
    s:SetWidth(width)
    S.Box(s, C.panel, C.line)
    -- What the button moves: all of them, less the ones you're keeping in your bags.
    local movers = d.list
    if d.stayRow then
      movers = {}
      for _, e in ipairs(d.list) do if not stay[e.id] then movers[#movers + 1] = e end end
    end
    s.title:SetText(d.title .. " · " .. #movers)
    s.title:SetTextColor(unpack(d.color))
    s.action:Hide()
    s.title:ClearAllPoints()
    s.title:SetPoint("TOPLEFT", 12, -10)
    if d.action and #movers > 0 then
      s.title:SetPoint("RIGHT", s.action, "LEFT", -10, 0)
    else
      s.title:SetPoint("RIGHT", s, "RIGHT", -12, 0)
    end
    if d.action and #movers > 0 then
      s.action.plainWhenOff = true
      s.action:SetLabel(ns.bankOpen and (d.stayRow and ("Put " .. #movers .. " in the bank") or d.action) or "Open your bank to move these")
      s.action:SetEnabled(ns.bankOpen == true)
      local list, where = movers, d.where
      s.action.run = function() ns.MoveSlots(slotsOf(list, where)) end
      s.action:Show()
    end
    local inner = 36
    if #d.list == 0 then
      s.empty:Show()
      s.empty:ClearAllPoints()
      s.empty:SetPoint("TOPLEFT", 12, -inner)
      s.empty:SetWidth(width - 24)
      s.empty:SetText(searching and ("Nothing here matches \"" .. ns.SearchTerm() .. "\".") or d.empty)
      inner = inner + s.empty:GetStringHeight() + 12
    else
      s.empty:Hide()
      for _, e in ipairs(d.list) do
        inner = inner + addRow(s, inner, width - 24, e, d.stayRow)
      end
      inner = inner + 6
    end
    s:SetHeight(inner)
    s:Show()
    y = y + inner + 8
  end
  y = drawSkipped(page, y, width, items)
  return y + 4
end
