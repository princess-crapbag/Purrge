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

-- What's left before a quest can be turned in. Not said for a tag: you're bringing the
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
  ns.Refresh() -- the Put in bank count
  ns.window:Redraw()
end

-- Whether a trip is picked: your route's order and skips end when it isn't.
function ns.TripPicked() return next(chosen()) ~= nil end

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
  ns.ClearRoutePlan("headout")
  ns.Refresh()
end

-- The places you picked, as a route for the world map. A place only skipped quests
-- point to stays off it. Dungeons sit on their entrance, picking the entrance in a
-- zone you also picked, or where you are, when there are two.
function ns.HeadingOutRoute()
  local set = chosen()
  local skips = ns.RouteSkips("headout")
  local allKeys = {}
  -- One stop per person you hand things to ("Kernda, Felwood"), for every quest in your
  -- log; a quest you haven't started, or whose turn-in Purrge can't place, gets its zone.
  local byArea, byKey = {}, {}
  for _, e in ipairs(ns.PendingQuestItems()) do
    for _, rel in ipairs(e.quests) do
      for _, area in ipairs(placesOf(rel)) do
        local key, person, fin = stopFor(rel, area)
        if set[area] then allKeys[key] = true end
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
          local q = stop.seenQ[rel.q.name]
          if not q then
            local inLog = Q.InLog(rel.q.id) and true or false
            q = { id = rel.q.id, name = rel.q.name, inLog = inLog, waiting = inLog and waitingOn(rel) or nil, items = {}, seen = {} }
            stop.seenQ[rel.q.name] = q
            stop.quests[#stop.quests + 1] = q
          end
          if not q.seen[e.id] then
            q.seen[e.id] = true
            q.items[#q.items + 1] = e.v.item.name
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
  local r = ns.ApplyRouteOrder(ns.OrderStops(list), "headout")
  r.allKeys = allKeys
  return r
end

local chips, rows, sections = {}, {}, {}

-- The place list shows what you picked, what's on the way, then the busiest places up
-- to SHORT in all; More opens the rest until the window closes.
local SHORT = 6
local showAll, more = false, nil
-- Once you've picked where you're going, the places fold into one line. They stay open
-- while you pick, until Done or until you leave the tab.
local picking = false
function ns.CollapsePlaces() showAll, picking = false, false end

local function chip(page, i)
  local b = chips[i]
  if not b then
    b = S.Button(page, "", function(self)
      local set = chosen()
      set[self.area] = (not set[self.area]) or nil
      ns.window:Redraw()
      ns.Refresh() -- Put in bank follows the trip for items you tagged for a quest
    end, 12)
    chips[i] = b
  end
  return b
end

local function section(page, i)
  local s = sections[i]
  if s then return s end
  s = CreateFrame("Frame", nil, page)
  s.title = S.Text(s, 13)
  s.title:SetWordWrap(false)
  s.action = S.Button(s, "", function(self) if self.run then self.run() end end, 12)
  s.action:SetPoint("TOPRIGHT")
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
local EDGE = 8 -- the room at each end of a row
-- stayRow: a row nothing on this trip needs, with Keep in bags instead of Skip for now.
local function addRow(parent, y, width, e, stayRow, at)
  rowCount = rowCount + 1
  local r = rows[rowCount]
  if not r then
    r = CreateFrame("Frame")
    r.tag = S.Text(r, 12, C.dim)
    r.tag:SetWordWrap(false)
    r.tag:SetPoint("TOPRIGHT", -EDGE, -8)
    r.name = S.Text(r, 13)
    r.name:SetWordWrap(false)
    r.name:SetPoint("TOPLEFT", EDGE, -8)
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
  r:SetPoint("TOPLEFT", 0, -y)
  r:SetWidth(width)
  width = width - 2 * EDGE
  S.Stripe(r, at)
  r.itemID = e.id
  ns.PaintItemRow(r)
  r.name:SetText(ns.Hi(e.v.item.name) .. (e.v.count > 1 and S.Paint("  ×" .. e.v.count, C.grey) or ""))
  r.name:SetTextColor(unpack(S.QualityText(e.v.item.quality)))
  if e.holding.bags then
    r.tag:SetText(e.holding.bank and "bags + bank" or "in bags")
    r.tag:SetTextColor(unpack(C.dim))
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
    or math.max(S.Measure("Skip for now", 12), S.Measure("Skip…", 12)) + 20
  if stayRow and not r.stay then
    r.stay = S.Button(r, "", function(self) toggleStay(self.itemID) end, 12)
    r.stayLine = S.Text(r, 12, C.dim)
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
    r.stay:SetOn(staying)
    r.stay.tip = staying and "Staying in your bags this trip. Click to let it go in the bank."
      or "Leaves this out when you bank the rest, and out of Put in bank, until you clear the route."
    r.stay:ClearAllPoints()
    r.stay:SetPoint("TOPRIGHT", r, "TOPRIGHT", -EDGE, -22)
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
      line:SetPoint("TOPLEFT", EDGE, -qy)
      local skip = r.skips[n]
      if not skip then
        skip = S.Button(r, "Skip for now", function(self)
          if not self.forGood then ns.SkipQuest(self.questName, self.rels) return end
          -- The war effort and other repeatable turn-ins can be skipped for good too.
          local q, rels, name = self.q, self.rels, self.questName
          local options = {
            { label = "Skip for now", note = "this trip", run = function() ns.SkipQuest(name, rels) end },
            { label = "Skip for good", note = "everywhere", run = function() ns.SkipForGood(q) end },
          }
          if ns.IsWarEffort(q) then
            options[#options + 1] = { label = "Skip the whole war effort for good", note = #ns.WarEffortQuests() .. " quests",
              run = function() ns.SkipWarEffortForGood() end }
          end
          ns.OpenMenu(self, "skip:" .. q.id, options)
        end, 12)
        skip.bare = true
        r.skips[n] = skip
      end
      skip.questName, skip.rels, skip.q = rel.q.name, e.quests, rel.q
      skip.forGood = ns.CanSkipForGood(rel.q)
      skip:SetLabel(skip.forGood and "Skip…" or "Skip for now")
      skip.tip = skip.forGood and "Skip it for this trip, or for good: Purrge then stops keeping items for it."
        or "Not doing this quest this trip. Its items can go in the bank."
      skip:SetWidth(skipW)
      skip:Paint()
      skip:ClearAllPoints()
      skip:SetPoint("TOPRIGHT", r, "TOPRIGHT", -EDGE, -(qy - 6))
      skip:SetShown(not stayRow)
      local tags = ns.QuestTags(rel.q, true)
      local lh = line:Set(rel.q.id, rel.q.name, (tags and (tags .. " · ") or "") .. (rel.tagged and "you tagged it for this · " or "") .. (inLog and "in your log" or "not started") .. " · " .. placeText(rel.q), inLog, width - skipW - 10)
      qy = qy + math.max(lh, 18) + 8
      -- What's left before you can turn it in, so you know before you set out.
      r.waits = r.waits or {}
      local wait = r.waits[n]
      local waiting = inLog and waitingOn(rel)
      if waiting then
        if not wait then wait = S.Text(r, 12, C.orange) r.waits[n] = wait end
        wait:ClearAllPoints()
        wait:SetPoint("TOPLEFT", EDGE, -(qy - 6))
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
    line:SetPoint("TOPLEFT", EDGE, -qy)
    local names = {}
    for _, rel in ipairs(e.skipped) do names[rel.q.name] = true end
    local list = {}
    for name in pairs(names) do list[#list + 1] = name end
    table.sort(list)
    qy = qy + math.max(line:Set(nil, "Skipped for now", table.concat(list, ", "), false, stayRow and width - skipW - 10 or width), stayRow and 18 or 0) + 6
  end
  if staying then
    r.stayLine:ClearAllPoints()
    r.stayLine:SetPoint("TOPLEFT", EDGE, -(qy - 4))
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
  table.sort(order)
  local list = {}
  for _, name in ipairs(order) do
    local held = {}
    for item in pairs(byName[name]) do held[#held + 1] = item end
    table.sort(held)
    list[#list + 1] = { text = name, items = table.concat(held, ", "), back = function() ns.UnskipQuest(name) end }
  end
  return ns.DrawSkipList(page, y, width, "Skipped for now", list, function() ns.UnskipQuest(nil) end)
end

-- An item row's edge: lit while its item is under your mouse in your bags or bank.
local CLEAR = { 0, 0, 0, 0 }
function ns.PaintItemRow(r)
  local lit = ns.LitItem and ns.LitItem()
  if lit and r.itemID == lit then S.Box(r, C.hover, C.accent) else S.Box(r, CLEAR, CLEAR) end
end

function ns.RepaintItemRows()
  for _, r in ipairs(rows) do if r:IsShown() then ns.PaintItemRow(r) end end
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
  -- Quests in your log you can't turn in yet, by where they're turned in.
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

  local y = ns.RouteSwitch(page, "headout", width)
  if not next(set) then picking = true end

  local go = page.going
  if not go then
    go = { text = S.Text(page, 12, C.dim) }
    go.button = S.Button(page, "", function()
      picking, showAll = not picking, false
      ns.window:Redraw()
    end, 12)
    page.going = go
  end
  local intro = go.text
  -- What the fold must not hide: how many quests aren't ready, and what's on the way.
  if not Q.ready then
    intro:SetText("Reading QuestieDB… this takes a few seconds after you log in.")
  elseif #places == 0 then
    intro:SetText("None of your quest items are waiting on a quest right now.")
  elseif picking then
    intro:SetText("Where are you heading? Pick as many places as you like. \"Not started\" means you haven't picked up any of the quests there.")
  else
    local picked = {}
    for _, area in ipairs(places) do if set[area] then picked[#picked + 1] = Q.ZoneName(area) end end
    for area in pairs(set) do if not count[area] then picked[#picked + 1] = Q.ZoneName(area) end end
    local nearN = 0
    for area in pairs(near) do if count[area] then nearN = nearN + 1 end end
    local names = table.concat(picked, ", ", 1, math.min(#picked, 3)) .. (#picked > 3 and (" and " .. (#picked - 3) .. (#picked == 4 and " other" or " others")) or "")
    intro:SetText("Going to " .. (#picked == 1 and "" or (#picked .. " places: ")) .. S.Paint(names, C.text)
      .. (nearN > 0 and S.Paint(" · " .. nearN .. " more on the way", C.teal) or ""))
  end
  local canFold = next(set) ~= nil and #places > 0
  go.button:SetShown(canFold)
  go.button:SetLabel(picking and "Done" or "Change places")
  intro:ClearAllPoints()
  intro:SetWidth(width - (canFold and (go.button:GetWidth() + 12) or 0))
  local introH = intro:GetStringHeight()
  local lineH = canFold and math.max(25, introH) or introH
  intro:SetPoint("TOPLEFT", 0, -(y + (lineH - introH) / 2))
  go.button:ClearAllPoints()
  go.button:SetPoint("TOPRIGHT", 0, -y)
  y = y + lineH + (picking and 8 or 6)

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
    if picking and (showAll or visible[area]) then
      n = n + 1
      local b = chip(page, n)
      b.area = area
      local nr = 0
      for _ in pairs(notReady[area] or {}) do nr = nr + 1 end
      -- Said in words: near ones, ones you'd only pick quests up for, and quests not ready.
      local extra = (near[area] and S.Paint("  on the way", C.teal) or "")
        .. (not active[area] and S.Paint("  not started", C.dim) or "")
        .. (nr > 0 and S.Paint("  " .. nr .. " not ready", C.orange) or "")
      b:SetLabel(Q.ZoneName(area) .. " " .. count[area] .. extra)
      b:SetOn(set[area] == true)
      buttons[#buttons + 1] = b
    end
  end
  for i = n + 1, #chips do chips[i]:Hide() end
  if picking and hidden > 0 then
    if not more then
      more = S.Button(page, "", function()
        showAll = not showAll
        ns.window:Redraw()
      end, 12)
    end
    more:SetLabel(showAll and "Fewer" or ("More · " .. hidden))
    more.bare = true
    more.tip = showAll and "Back to the places you picked, the ones on the way, and the busiest." or "Shows every place your quest items point to."
    more:SetOn(false)
    buttons[#buttons + 1] = more
  elseif more then
    more:Hide()
  end
  if #buttons > 0 then y = y + S.Flow(buttons, page, width, 0, y, 4) + 12 end

  -- Say before you set out which quests on this route can't be turned in yet.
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
      box.title:SetPoint("TOPLEFT", 12, -8)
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
    local textW = width - 22 - box.skip:GetWidth() - 10
    box.title:SetWidth(textW)
    box.title:SetText(n == 1 and "1 quest on this route can't be turned in yet"
      or (n .. " quests on this route can't be turned in yet"))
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
    S.Box(box, C.panel, C.orange)
    box:Show()
    y = y + h + 10
  elseif box then
    box:Hide()
  end

  for _, s in ipairs(sections) do s:Hide() end
  for _, r in ipairs(rows) do r:Hide() end
  local pack = page.pack
  if not next(set) then
    ns.HideRouteSteps("headout")
    if pack then pack:Hide() end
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

  -- Packing, in one line: what to take out of the bank, what can go in, and the items
  -- themselves when you ask. A search opens them, since they're what it looks through.
  local stay = ns.Staying()
  local putable = {}
  for _, e in ipairs(canBank) do if not stay[e.id] then putable[#putable + 1] = e end end
  if not pack then
    pack = CreateFrame("Frame", nil, page)
    pack.text = S.Text(pack, 12, C.dim)
    pack.show = S.Button(pack, "", function()
      ns.db.ui.packOpen = not ns.db.ui.packOpen or nil
      ns.window:Redraw()
    end, 12)
    pack.take = S.Button(pack, "", function(self) ns.MoveSlots(slotsOf(self.items, "bank")) end, 12)
    pack.put = S.Button(pack, "", function(self) ns.MoveSlots(slotsOf(self.items, "bags")) end, 12)
    page.pack = pack
  end
  local open = ns.db.ui.packOpen or searching
  pack.show:SetLabel(open and "Hide items" or "Show items")
  pack.show:SetShown(not searching)
  local parts = {}
  if #grab > 0 then parts[#parts + 1] = #grab .. " to take out of the bank" end
  if #putable > 0 then parts[#parts + 1] = #putable .. " can go in the bank" end
  -- A search looks at only some of your items, so it can't say what the whole trip needs.
  local none = searching and ("nothing to move matches \"" .. ns.SearchTerm() .. "\"") or "everything you need is in your bags"
  pack.text:SetText("Pack: " .. S.Paint(#parts > 0 and table.concat(parts, " · ") or none, C.text))
  -- At the bank, the two moves are right here.
  local right = pack.show:IsShown() and pack.show:GetWidth() or 0
  pack.show:ClearAllPoints()
  pack.show:SetPoint("TOPRIGHT")
  for _, m in ipairs({ { pack.put, putable, "Put ", " in bank" }, { pack.take, grab, "Move ", " to bags" } }) do
    local b, list = m[1], m[2]
    b.items = list
    b:SetShown(ns.bankOpen and #list > 0 and not open or false)
    if b:IsShown() then
      b:SetLabel(m[3] .. #list .. m[4])
      b:ClearAllPoints()
      b:SetPoint("TOPRIGHT", -(right > 0 and right + 4 or 0), 0)
      right = right + (right > 0 and 4 or 0) + b:GetWidth()
    end
  end
  pack.text:SetWidth(width - right - 12)
  local ph = pack.text:GetStringHeight()
  local packH = math.max(25, ph)
  pack.text:ClearAllPoints()
  pack.text:SetPoint("TOPLEFT", 0, -(packH - ph) / 2)
  pack:ClearAllPoints()
  pack:SetPoint("TOPLEFT", 0, -y)
  pack:SetSize(width, packH)
  pack:Show()
  y = y + packH + (open and 10 or 14)

  local defs = open and {
    { list = grab, title = "Take out of the bank first", empty = "Nothing in your bank is needed for this trip.",
      action = "Move %d to bags", where = "bank" },
    { list = bring, title = "Bring with you", empty = "Nothing in your bags is needed there." },
    { list = onWay, title = "On the way", empty = "No other quest items are for places next door." },
    { list = canBank, title = "Not needed this trip: these can go in the bank", empty = "Every quest item in your bags is useful on this trip.",
      action = "Put %d in bank", where = "bags", stayRow = true },
  } or {}
  -- While searching, only the groups with a match.
  if searching then
    local found = {}
    for _, d in ipairs(defs) do if #d.list > 0 then found[#found + 1] = d end end
    defs = found
  end
  for i, d in ipairs(defs) do
    local s = section(page, i)
    s:ClearAllPoints()
    s:SetPoint("TOPLEFT", 0, -y)
    s:SetWidth(width)
    -- What the button moves: all of them, less the ones you're keeping in your bags.
    local movers = d.list
    if d.stayRow then
      movers = {}
      for _, e in ipairs(d.list) do if not stay[e.id] then movers[#movers + 1] = e end end
    end
    s.title:SetText(d.title .. " · " .. #movers)
    s.action:Hide()
    s.title:ClearAllPoints()
    s.title:SetPoint("TOPLEFT", 0, -6)
    if d.action and #movers > 0 then
      s.title:SetPoint("RIGHT", s.action, "LEFT", -10, 0)
    else
      s.title:SetPoint("RIGHT", s, "RIGHT", 0, 0)
    end
    if d.action and #movers > 0 then
      s.action.plainWhenOff = true
      s.action:SetLabel(ns.bankOpen and d.action:format(#movers) or "Open your bank to move these")
      s.action:SetEnabled(ns.bankOpen == true)
      local list, where = movers, d.where
      s.action.run = function() ns.MoveSlots(slotsOf(list, where)) end
      s.action:Show()
    end
    local inner = 30
    if #d.list == 0 then
      s.empty:Show()
      s.empty:ClearAllPoints()
      s.empty:SetPoint("TOPLEFT", 0, -inner)
      s.empty:SetWidth(width)
      s.empty:SetText(searching and ("Nothing here matches \"" .. ns.SearchTerm() .. "\".") or d.empty)
      inner = inner + s.empty:GetStringHeight() + 12
    else
      s.empty:Hide()
      for at, e in ipairs(d.list) do
        inner = inner + addRow(s, inner, width, e, d.stayRow, at)
      end
    end
    s:SetHeight(inner)
    s:Show()
    y = y + inner + 12
  end
  y = ns.DrawRouteSteps(page, y, width, "headout")
  y = drawSkipped(page, y, width, items)
  return y + 4
end
