-- Turn-ins tab: every quest in your log that's ready to hand in, as a route of stops
-- ordered from where you are, with TomTom waypoints.

local _, ns = ...
local S = ns.Style
local C = S.colors
local Q = ns.Quests
local D = ns.Data

local tab = { label = "Turn-ins" }
ns.AddTab(tab)

local CONTINENT = { [1] = "Eastern Kingdoms", [2] = "Kalimdor" }

---------------------------------------------------------------------------
-- Where you are
---------------------------------------------------------------------------

local areaForMap
local function playerSpot()
  if not (C_Map and C_Map.GetBestMapForUnit) then return nil end
  local map = C_Map.GetBestMapForUnit("player")
  if not map then return nil end
  if not areaForMap then
    areaForMap = {}
    for area, ui in pairs(D.uiMap) do
      -- Prefer an area the route knows about when several share one map.
      if not areaForMap[ui] or D.continent[area] then areaForMap[ui] = area end
    end
  end
  local area = areaForMap[map]
  local x, y
  local pos = C_Map.GetPlayerMapPosition and C_Map.GetPlayerMapPosition(map, "player")
  if pos then x, y = pos:GetXY() x, y = x and x * 100, y and y * 100 end
  return area, x, y
end

---------------------------------------------------------------------------
-- The route
---------------------------------------------------------------------------

local hopCache = {}
local function hops(a, b)
  if a == b then return 0 end
  local key = a .. ":" .. b
  if hopCache[key] then return hopCache[key] end
  local seen, frontier, depth = { [a] = true }, { a }, 0
  while #frontier > 0 and depth < 30 do
    depth = depth + 1
    local nextFrontier = {}
    for _, z in ipairs(frontier) do
      for _, n in ipairs(D.near[z] or {}) do
        if n == b then hopCache[key] = depth return depth end
        if not seen[n] then seen[n] = true nextFrontier[#nextFrontier + 1] = n end
      end
    end
    frontier = nextFrontier
  end
  hopCache[key] = 99
  return 99
end

ns.PlayerSpot = playerSpot
ns.ZoneHops = hops

local function dist(ax, ay, bx, by) return ((ax - bx) ^ 2 + (ay - by) ^ 2) ^ 0.5 end

-- Ready quests in the log, in your quest log's order.
function ns.ReadyQuests()
  local ready, notReady = {}, 0
  local n = C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0
  for i = 1, n do
    local info = C_QuestLog.GetInfo(i)
    if info and not info.isHeader and info.questID and info.questID > 0 then
      if Q.Ready(info.questID) then
        ready[#ready + 1] = { id = info.questID, title = info.title }
      else
        notReady = notReady + 1
      end
    end
  end
  return ready, notReady
end

-- Items you hold that a quest takes: [questID] = { {name, where}, ... }
local function itemsByQuest()
  local map = {}
  for itemID, holding in pairs(ns.Holdings()) do
    local rels = Q.ForItem(itemID)
    for _, r in ipairs(rels) do
      if r.how == "needs" or r.how == "given" then
        local name = C_Item.GetItemInfo(itemID)
        if name then
          map[r.q.id] = map[r.q.id] or {}
          table.insert(map[r.q.id], { id = itemID, name = name, bags = holding.bags ~= nil, bank = holding.bank ~= nil, bankEntry = holding.bank })
        end
      end
    end
  end
  return map
end

-- Orders stops ({area, x, y} in percent) into legs, one per continent: your continent
-- first, zone to zone along borders, nearest stop next within a zone.
function ns.OrderStops(list)
  -- Group stops by continent, then zone.
  local here, px, py = playerSpot()
  local hereCont = here and D.continent[here]
  local conts = {}
  for _, stop in ipairs(list) do
    local c = D.continent[stop.area] or 0
    conts[c] = conts[c] or { zones = {}, count = 0 }
    conts[c].zones[stop.area] = conts[c].zones[stop.area] or {}
    table.insert(conts[c].zones[stop.area], stop)
    conts[c].count = conts[c].count + 1
  end
  local contOrder = {}
  for c in pairs(conts) do contOrder[#contOrder + 1] = c end
  table.sort(contOrder, function(a, b)
    if a == 0 or b == 0 then return b == 0 and a ~= 0 end
    if (a == hereCont) ~= (b == hereCont) then return a == hereCont end
    return conts[a].count > conts[b].count
  end)

  local legs = {}
  for _, c in ipairs(contOrder) do
    local zones = conts[c].zones
    local left = {}
    for area in pairs(zones) do left[area] = true end
    -- Start in your zone if it's on this continent, else the zone with the most stops.
    local current = (hereCont == c and here) or nil
    local order = {}
    while next(left) do
      local best, bestHops, bestCount
      for area in pairs(left) do
        local h = current and hops(current, area) or 0
        local count = #zones[area]
        if not best or h < bestHops or (h == bestHops and count > bestCount) or (h == bestHops and count == bestCount and Q.ZoneName(area) < Q.ZoneName(best)) then
          best, bestHops, bestCount = area, h, count
        end
      end
      order[#order + 1] = { area = best, hops = current and bestHops or nil }
      left[best] = nil
      current = best
    end
    -- Within a zone: nearest stop next, from where you stand if you're there, else from the west.
    local stops = {}
    for zi, z in ipairs(order) do
      local pool = zones[z.area]
      local x, y
      if z.area == here and px then x, y = px, py end
      local remaining = {}
      for _, s in ipairs(pool) do remaining[#remaining + 1] = s end
      local first = true
      while #remaining > 0 do
        local pick, pickD
        for i, s in ipairs(remaining) do
          local d
          if s.x and x then d = dist(x, y, s.x, s.y)
          elseif s.x then d = s.x
          else d = 1000 end
          if not pick or d < pickD then pick, pickD = i, d end
        end
        local s = table.remove(remaining, pick)
        if first and zi > 1 then s.travel = z.hops end
        first = false
        stops[#stops + 1] = s
        if s.x then x, y = s.x, s.y end
      end
    end
    legs[#legs + 1] = { continent = CONTINENT[c] or "Elsewhere", stops = stops }
  end
  return legs
end

-- Returns { legs = { {continent = name, stops = {...}} }, readyCount, notReady }
function ns.TurnInRoute()
  local ready, notReady = ns.ReadyQuests()
  local held = itemsByQuest()
  local byKey, unplaced = {}, {}
  -- Library books you carry are ready the moment you reach the librarian.
  local seen, holdings = {}, ns.Holdings()
  for _, rq in ipairs(ready) do seen[rq.id] = true end
  for itemID, b in pairs(Q.BOOKS) do
    if holdings[itemID] and not seen[b[1]] and not Q.Done(b[1]) then
      seen[b[1]] = true
      ready[#ready + 1] = { id = b[1] }
    end
  end
  for _, rq in ipairs(ready) do
    local q = Q.Info(rq.id)
    local fin = q and Q.Finisher(q)
    local entry = { id = rq.id, name = (q and q.name) or rq.title or ("Quest " .. rq.id), items = held[rq.id] or {} }
    if fin and fin.area then
      local key = (fin.name or "?") .. "|" .. fin.area
      local stop = byKey[key]
      if not stop then
        stop = { who = fin.name or "the quest giver", area = fin.area, x = fin.x, y = fin.y, quests = {} }
        byKey[key] = stop
      end
      table.insert(stop.quests, entry)
    else
      unplaced[#unplaced + 1] = entry
    end
  end

  local list = {}
  for _, stop in pairs(byKey) do list[#list + 1] = stop end
  local legs = ns.OrderStops(list)
  return { legs = legs, unplaced = unplaced, ready = #ready, notReady = notReady }
end

-- Route items that are only in the bank: { {id, name, stop, quest, slots}, ... } in stop order.
function ns.RouteBankItems(route)
  local out, seen, num = {}, {}, 0
  for _, leg in ipairs(route.legs) do
    for _, stop in ipairs(leg.stops) do
      num = num + 1
      for _, q in ipairs(stop.quests) do
        for _, it in ipairs(q.items) do
          if it.bank and not it.bags and not seen[it.id] then
            seen[it.id] = true
            out[#out + 1] = { id = it.id, name = it.name, stop = num, quest = q.name, slots = it.bankEntry and it.bankEntry.slots or {} }
          end
        end
      end
    end
  end
  return out
end

---------------------------------------------------------------------------
-- Waypoints
---------------------------------------------------------------------------

-- The game font has no arrow character (→ draws as an empty box), so travel lines use
-- the send-to-alt arrow texture, tinted to match their blue text.
local TRAVEL_ARROW = "|TInterface\\AddOns\\Purrge\\Media\\Mark-arrow:12:12:0:-1:32:32:0:32:0:32:112:181:255|t "

local function tomtom() return TomTom and TomTom.AddWaypoint and true or false end

-- The waypoints Purrge added, so Clear route removes only ours, never the player's own.
local ours = {}
local redrawSoon = false

local function addWaypoint(map, x, y, title)
  local uid = TomTom:AddWaypoint(map, x, y, { title = title, from = ns.title, persistent = false })
  if uid then ours[#ours + 1] = uid end
  -- One redraw after a batch of waypoints, so Clear route shows.
  if not redrawSoon then
    redrawSoon = true
    C_Timer.After(0, function()
      redrawSoon = false
      if ns.window and ns.window:IsShown() then ns.window:Redraw() end
    end)
  end
end

local function live(uid)
  return not TomTom.IsValidWaypoint or TomTom:IsValidWaypoint(uid)
end

function ns.HasOurWaypoints()
  if not tomtom() then return false end
  for _, uid in ipairs(ours) do if live(uid) then return true end end
  return false
end

-- Removes the waypoints Purrge added. Returns how many were still there.
function ns.ClearOurWaypoints()
  local n = 0
  if tomtom() and TomTom.RemoveWaypoint then
    for _, uid in ipairs(ours) do
      if live(uid) and pcall(TomTom.RemoveWaypoint, TomTom, uid) then n = n + 1 end
    end
  end
  wipe(ours)
  return n
end

local function waypoint(stop)
  local map = D.uiMap[stop.area]
  if not (tomtom() and map and stop.x) then return false end
  addWaypoint(map, stop.x / 100, stop.y / 100, stop.who .. " (" .. #stop.quests .. (#stop.quests == 1 and " quest)" or " quests)"))
  return true
end

ns.HasTomTom = tomtom

-- A waypoint for any route stop: Turn-ins stops by quest giver, Heading out stops by
-- place (the zone's middle, or a dungeon's entrance).
function ns.WaypointStop(stop)
  if stop.who and stop.x and stop.quests and not stop.label and D.uiMap[stop.area] then return waypoint(stop) end
  local area, x, y = stop.mapArea or stop.area, stop.x, stop.y
  if not D.uiMap[area] and D.entrance[area] then
    local d = D.entrance[area][1]
    area, x, y = d[1], d[2], d[3]
  elseif stop.who then
    return false -- a quest giver with no known spot
  end
  local map = D.uiMap[area]
  if not (tomtom() and map) then return false end
  addWaypoint(map, (x or 50) / 100, (y or 50) / 100, stop.label or stop.who)
  return true
end

local function waypointAll(route)
  local n = 0
  for _, leg in ipairs(route.legs) do
    for _, stop in ipairs(leg.stops) do
      if waypoint(stop) then n = n + 1 end
    end
  end
  if n > 0 and TomTom.SetClosestWaypoint then TomTom:SetClosestWaypoint() end
  ns.Print("Set " .. n .. (n == 1 and " waypoint." or " waypoints.") .. " TomTom's arrow points to the closest one.")
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

local parts = { legs = {}, stops = {} }

local function stopRow(i)
  local r = parts.stops[i]
  if r then return r end
  r = CreateFrame("Frame")
  r.line = r:CreateTexture(nil, "ARTWORK")
  r.line:SetColorTexture(unpack(C.line))
  r.line:SetPoint("TOPLEFT")
  r.line:SetPoint("TOPRIGHT")
  r.line:SetHeight(1)
  r.travel = S.Text(r, 12, { 0.44, 0.71, 1.00, 1 })
  r.travel:SetPoint("TOPLEFT", 0, -6)
  r.num = S.Text(r, 13, C.teal)
  r.num:SetWordWrap(false)
  r.wp = S.Button(r, "Waypoint", function(self) if self.stop then waypoint(self.stop) end end, 12)
  r.count = S.Text(r, 12, C.dim)
  r.count:SetWordWrap(false)
  r.who = S.Text(r, 13)
  r.who:SetWordWrap(false)
  parts.stops[i] = r
  return r
end

local function legBox(i)
  local b = parts.legs[i]
  if b then return b end
  b = CreateFrame("Frame")
  b.title = S.Text(b, 14, C.gold)
  b.title:SetWordWrap(false)
  b.title:SetPoint("TOPLEFT", 12, -10)
  b.title:SetPoint("RIGHT", -12, 0)
  parts.legs[i] = b
  return b
end

function tab.Draw(page, width)
  for _, b in ipairs(parts.legs) do b:Hide() end
  for _, r in ipairs(parts.stops) do r:Hide() end

  local route = ns.TurnInRoute()
  local stopCount = 0
  for _, leg in ipairs(route.legs) do
    for _, stop in ipairs(leg.stops) do
      stopCount = stopCount + 1
      stop.num = stopCount -- numbers stay as on the full route while searching
    end
  end

  -- Searching: only quests whose name or items match, and the stops that have one.
  local searching = ns.SearchTerm() ~= nil
  local shownStops = stopCount
  if searching then
    local function questMatches(q)
      if ns.SearchMatch(q.name) then return true end
      for _, it in ipairs(q.items or {}) do
        if ns.SearchMatch(it.name) then return true end
      end
    end
    local legs = {}
    shownStops = 0
    for _, leg in ipairs(route.legs) do
      local stops = {}
      for _, stop in ipairs(leg.stops) do
        local quests = {}
        for _, q in ipairs(stop.quests) do
          if questMatches(q) then quests[#quests + 1] = q end
        end
        if #quests > 0 then
          local copy = {}
          for k, v in pairs(stop) do copy[k] = v end
          copy.quests = quests
          stops[#stops + 1] = copy
        end
      end
      if #stops > 0 then
        legs[#legs + 1] = { continent = leg.continent, stops = stops }
        shownStops = shownStops + #stops
      end
    end
    local unplaced = {}
    for _, q in ipairs(route.unplaced or {}) do
      if questMatches(q) then unplaced[#unplaced + 1] = q end
    end
    route = { legs = legs, unplaced = unplaced, ready = route.ready, notReady = route.notReady }
  end

  local top = page.top
  if not top then
    top = CreateFrame("Frame", nil, page)
    top.text = S.Text(top, 14)
    top.text:SetWordWrap(false)
    top.text:SetPoint("TOPLEFT", 0, -6)
    top.sub = S.Text(top, 12, C.dim)
    top.all = S.Button(top, "Set TomTom waypoints", function() waypointAll(ns.TurnInRoute()) end, 12)
    top.all:SetPoint("TOPRIGHT")
    top.text:SetPoint("RIGHT", top.all, "LEFT", -10, 0)
    page.top = top
  end
  top:ClearAllPoints()
  top:SetPoint("TOPLEFT")
  top:SetWidth(width)
  if route.ready == 0 then
    top.text:SetText("Nothing in your quest log is ready to turn in yet.")
  elseif searching then
    top.text:SetText(shownStops == 0 and ("No stop matches \"" .. ns.SearchTerm() .. "\"")
      or (shownStops .. " of " .. stopCount .. " stops match \"" .. ns.SearchTerm() .. "\""))
  else
    top.text:SetText(route.ready .. " ready to turn in · " .. stopCount .. (stopCount == 1 and " stop" or " stops") .. " · " .. #route.legs .. (#route.legs == 1 and " continent" or " continents"))
  end
  top.all:SetShown(stopCount > 0)
  top.all:SetEnabled(tomtom())
  top.all.tip = tomtom() and "Adds a TomTom waypoint for every stop, and points the arrow at the closest." or "Turn on TomTom to get waypoints."
  top.sub:ClearAllPoints()
  top.sub:SetPoint("TOPLEFT", 0, -30)
  top.sub:SetWidth(width)
  top.sub:SetText((route.notReady > 0 and (route.notReady .. " other quests in your log aren't finished yet. ") or "")
    .. "The route starts where you are, goes zone to zone along borders, and takes the nearest stop next within each zone.")
  local y = 30 + top.sub:GetStringHeight() + 10
  if stopCount > 0 then
    y = y + ns.RouteMapButton(top, "turnin", 0, y) + 12
  else
    if top.routeMapButton then top.routeMapButton:Hide() end
    if top.clearRouteButton then top.clearRouteButton:Hide() end
    y = y + 2
  end
  top:SetHeight(y)

  -- Before you leave: what the route needs that's still in the bank.
  local leave = page.leave
  if not leave then
    leave = CreateFrame("Frame", nil, page)
    leave.title = S.Text(leave, 14)
    leave.title:SetWordWrap(false)
    leave.action = S.Button(leave, "", function(self) if self.run then self.run() end end, 12)
    leave.action:SetPoint("TOPRIGHT", -10, -6)
    leave.list = {}
    page.leave = leave
  end
  for _, r in ipairs(leave.list) do r:Hide() end
  leave:Hide()
  if shownStops > 0 then
    local needs = ns.RouteBankItems(route)
    leave:ClearAllPoints()
    leave:SetPoint("TOPLEFT", 0, -y)
    leave:SetWidth(width)
    leave.title:ClearAllPoints()
    leave.title:SetPoint("TOPLEFT", 12, -10)
    local inner
    if #needs == 0 then
      S.Box(leave, C.panel, C.teal)
      leave.title:SetTextColor(unpack(C.teal))
      leave.title:SetPoint("RIGHT", -12, 0)
      leave.title:SetText("Everything this route needs is in your bags.")
      leave.action:Hide()
      inner = 34
    else
      S.Box(leave, C.panel, C.orange)
      leave.title:SetTextColor(unpack(C.orange))
      leave.title:SetPoint("RIGHT", leave.action, "LEFT", -10, 0)
      leave.title:SetText("Before you leave: " .. #needs .. (#needs == 1 and " item is" or " items are") .. " in your bank")
      leave.action.plainWhenOff = true
      leave.action:SetLabel(ns.bankOpen and "Take these out" or "Open your bank to take these out")
      leave.action:SetEnabled(ns.bankOpen == true)
      leave.action.run = function()
        local slots = {}
        for _, it in ipairs(needs) do
          for _, sl in ipairs(it.slots) do slots[#slots + 1] = sl end
        end
        ns.MoveSlots(slots)
      end
      leave.action:Show()
      inner = 36
      for i, it in ipairs(needs) do
        local r = leave.list[i]
        if not r then
          r = CreateFrame("Frame", nil, leave)
          r.line = r:CreateTexture(nil, "ARTWORK")
          r.line:SetColorTexture(unpack(C.line))
          r.line:SetPoint("TOPLEFT")
          r.line:SetPoint("TOPRIGHT")
          r.line:SetHeight(1)
          r.where = S.Text(r, 12, C.dim)
          r.where:SetWordWrap(false)
          r.where:SetPoint("TOPRIGHT", 0, -6)
          r.name = S.Text(r, 13)
          r.name:SetWordWrap(false)
          r.name:SetPoint("TOPLEFT", 0, -6)
          r.name:SetPoint("RIGHT", r.where, "LEFT", -10, 0)
          leave.list[i] = r
        end
        r:ClearAllPoints()
        r:SetPoint("TOPLEFT", 12, -inner)
        r:SetSize(width - 24, 26)
        r.name:SetText(it.name)
        r.where:SetText("stop " .. it.stop .. " · " .. it.quest)
        -- Long quest names give way to the item name, never the other way round.
        r.where:SetWidth(math.min(S.Measure(r.where:GetText(), 12) + 2, math.floor((width - 24) * 0.55)))
        r:Show()
        inner = inner + 26
      end
      inner = inner + 6
    end
    leave:SetHeight(inner)
    leave:Show()
    y = y + inner + 8
  end

  local n, num = 0, 0
  for li, leg in ipairs(route.legs) do
    local box = legBox(li)
    box:SetParent(page)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 0, -y)
    box:SetWidth(width)
    S.Box(box, C.panel, C.line)
    if box.list then box.list:Hide() end
    box.title:SetText(leg.continent .. " · " .. #leg.stops .. (#leg.stops == 1 and " stop" or " stops"))
    local inner = 34
    for _, stop in ipairs(leg.stops) do
      n, num = n + 1, stop.num or (num + 1)
      local r = stopRow(n)
      r:SetParent(box)
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 12, -inner)
      r:SetWidth(width - 24)
      local yy = 0
      if stop.travel and stop.travel > 0 then
        r.travel:SetText(TRAVEL_ARROW .. Q.ZoneName(stop.area) .. (stop.travel == 1 and ", next door" or (", " .. stop.travel .. " zones over")))
        r.travel:Show()
        yy = 22
      else
        r.travel:Hide()
      end
      r.num:ClearAllPoints()
      r.num:SetPoint("TOPLEFT", 0, -(yy + 8))
      r.num:SetText(num)
      r.wp.stop = stop
      local canWp = tomtom() and D.uiMap[stop.area] and stop.x
      r.wp:SetShown(canWp and true or false)
      r.wp:ClearAllPoints()
      r.wp:SetPoint("TOPRIGHT", 0, -(yy + 4))
      r.count:ClearAllPoints()
      r.count:SetPoint("TOPRIGHT", canWp and r.wp or r, canWp and "TOPLEFT" or "TOPRIGHT", canWp and -10 or 0, canWp and -4 or -(yy + 8))
      r.count:SetText(#stop.quests .. (#stop.quests == 1 and " quest" or " quests"))
      r.who:ClearAllPoints()
      r.who:SetPoint("TOPLEFT", 26, -(yy + 8))
      r.who:SetPoint("RIGHT", r.count, "LEFT", -10, 0)
      local spot = stop.x and (" " .. math.floor(stop.x + 0.5) .. ", " .. math.floor(stop.y + 0.5)) or (D.dungeons[stop.area] and " (inside)" or "")
      r.who:SetText(stop.who .. " · " .. Q.ZoneName(stop.area) .. spot)
      -- One clickable line per quest, with what it hands in.
      r.qlines = r.qlines or {}
      for _, l in ipairs(r.qlines) do l:Hide() end
      local qy = yy + 30
      for qi, q in ipairs(stop.quests) do
        local inBank, hands = {}, {}
        for _, it in ipairs(q.items) do
          if it.bags then hands[#hands + 1] = it.name elseif it.bank then inBank[#inBank + 1] = it.name end
        end
        local details = {}
        if #hands > 0 then details[#details + 1] = "hands in your " .. table.concat(hands, ", ") end
        if #inBank > 0 then details[#details + 1] = "|cffff9f2etake " .. table.concat(inBank, ", ") .. " out of the bank first|r" end
        local line = r.qlines[qi]
        if not line then line = S.QuestLine(r) r.qlines[qi] = line end
        line:ClearAllPoints()
        line:SetPoint("TOPLEFT", 26, -qy)
        qy = qy + line:Set(q.id, q.name, table.concat(details, " · "), true, width - 24 - 26) + 6
      end
      local h = qy + 4
      r:SetHeight(h)
      r:Show()
      inner = inner + h
    end
    box:SetHeight(inner + 6)
    box:Show()
    y = y + inner + 6 + 8
  end

  if #route.unplaced > 0 then
    local box = legBox(#route.legs + 1)
    box:SetParent(page)
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 0, -y)
    box:SetWidth(width)
    S.Box(box, C.panel, C.line)
    box.title:SetText("Ready, but QuestieDB doesn't say where to turn them in")
    box.list = box.list or S.Text(box, 12, C.dim)
    box.list:ClearAllPoints()
    box.list:SetPoint("TOPLEFT", 12, -34)
    box.list:SetWidth(width - 24)
    local names = {}
    for _, q in ipairs(route.unplaced) do names[#names + 1] = q.name end
    box.list:SetText(table.concat(names, "\n"))
    box.list:Show()
    local h = 34 + box.list:GetStringHeight() + 12
    box:SetHeight(h)
    box:Show()
    y = y + h + 8
  end
  return y + 4
end
