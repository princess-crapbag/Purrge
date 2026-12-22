-- Turn-ins tab: every quest in your log that's ready to hand in, as a route of stops
-- ordered from where you are, with TomTom waypoints.

local _, ns = ...
local S = ns.Style
local C = S.colors
local Q = ns.Quests
local D = ns.Data

-- Turn-ins sits inside Heading out: the switch at the top of either page moves
-- between them, and the tab row shows Heading out lit for both.
local tab = { label = "Turn-ins", under = "Heading out" }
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
  local skips = ns.RouteSkips("turnin")
  local allKeys = {}
  for _, rq in ipairs(ready) do
    local q = Q.Info(rq.id)
    local fin = q and Q.Finisher(q)
    local entry = { id = rq.id, name = (q and q.name) or rq.title or ("Quest " .. rq.id), items = held[rq.id] or {},
      inLog = Q.InLog(rq.id) and true or false }
    if fin and fin.area then
      local key = "t:" .. fin.area .. "|" .. (fin.name or "?")
      allKeys[key] = true
      local stop = byKey[key]
      if not stop and not skips[key] then
        stop = { key = key, who = fin.name or "the quest giver", area = fin.area, x = fin.x, y = fin.y, quests = {}, items = {}, itemIDs = {} }
        byKey[key] = stop
      end
      if stop then
        table.insert(stop.quests, entry)
        for _, it in ipairs(entry.items) do
          if not stop.itemIDs[it.id] then
            stop.itemIDs[it.id] = true
            stop.items[#stop.items + 1] = it.name
          end
        end
      end
    else
      unplaced[#unplaced + 1] = entry
    end
  end

  local list = {}
  for _, stop in pairs(byKey) do list[#list + 1] = stop end
  local r = ns.ApplyRouteOrder(ns.OrderStops(list), "turnin")
  r.unplaced, r.ready, r.notReady, r.allKeys = unplaced, #ready, notReady, allKeys
  return r
end

-- Route items that are only in the bank: { {id, name, stop, quest, slots}, ... } in stop order.
function ns.RouteBankItems(route)
  local out, seen, num = {}, {}, 0
  for _, leg in ipairs(route.legs) do
    for _, stop in ipairs(leg.stops) do
      num = stop.step or (num + 1)
      for _, q in ipairs(stop.quests or {}) do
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
  return uid
end

local function live(uid)
  return not TomTom.IsValidWaypoint or TomTom:IsValidWaypoint(uid)
end

function ns.WaypointLive(uid) return tomtom() and uid and live(uid) and true or false end

-- Removes one waypoint Purrge set.
function ns.RemoveOurWaypoint(uid)
  if not (tomtom() and TomTom.RemoveWaypoint and uid) then return end
  if live(uid) then pcall(TomTom.RemoveWaypoint, TomTom, uid) end
  for i = #ours, 1, -1 do if ours[i] == uid then table.remove(ours, i) end end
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
  return addWaypoint(map, stop.x / 100, stop.y / 100, stop.who .. " (" .. #stop.quests .. (#stop.quests == 1 and " quest)" or " quests)"))
end

ns.HasTomTom = tomtom

-- A waypoint for any route stop: Turn-ins stops by quest giver, Heading out stops by
-- place (the zone's middle, or a dungeon's entrance). Returns its TomTom uid, or false.
function ns.WaypointStop(stop)
  if stop.who and stop.x and stop.quests and not stop.label and D.uiMap[stop.area] then return waypoint(stop) end
  local area, x, y = stop.mapArea or stop.area, stop.x, stop.y
  if not D.uiMap[area] and D.entrance[area] then
    local d = D.entrance[area][1]
    area, x, y = d[1], d[2], d[3]
  elseif stop.who and not stop.x then
    return false -- a quest giver with no known spot
  end
  local map = D.uiMap[area]
  if not (tomtom() and map) then return false end
  return addWaypoint(map, (x or 50) / 100, (y or 50) / 100, stop.label or stop.who)
end

---------------------------------------------------------------------------
-- Drawing
---------------------------------------------------------------------------

function tab.Draw(page, width)
  local y = ns.RouteSwitch(page, "turnin")
  local route = ns.RouteSteps("turnin")

  local top = page.top
  if not top then
    top = CreateFrame("Frame", nil, page)
    top.text = S.Text(top, 14)
    top.text:SetWordWrap(false)
    top.text:SetPoint("TOPLEFT", 0, -6)
    top.text:SetPoint("RIGHT", 0, 0)
    top.sub = S.Text(top, 12, C.dim)
    page.top = top
  end
  top:ClearAllPoints()
  top:SetPoint("TOPLEFT", 0, -y)
  top:SetWidth(width)
  if route.ready == 0 then
    top.text:SetText("Nothing in your quest log is ready to turn in yet.")
  else
    top.text:SetText(route.ready .. " ready to turn in · " .. route.steps .. (route.steps == 1 and " step" or " steps"))
  end
  top.sub:ClearAllPoints()
  top.sub:SetPoint("TOPLEFT", 0, -30)
  top.sub:SetWidth(width)
  top.sub:SetText((route.notReady > 0 and (route.notReady .. " other quests in your log aren't finished yet. ") or "")
    .. "The route starts where you are, goes zone to zone along borders, and takes the nearest stop next within each zone.")
  local th = 30 + top.sub:GetStringHeight() + 10
  if route.steps > 0 then
    th = th + ns.RouteMapButton(top, "turnin", 0, th) + 12
  else
    if top.routeMapButton then top.routeMapButton:Hide() end
    if top.clearRouteButton then top.clearRouteButton:Hide() end
    th = th + 2
  end
  top:SetHeight(th)
  y = y + th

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
  if route.steps > 0 then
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
        r.where:SetText("step " .. it.stop .. " · " .. it.quest)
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

  if route.steps > 0 or next(ns.RouteSkips("turnin")) then
    y = ns.DrawRouteSteps(page, y, width, "turnin", route)
  else
    ns.HideRouteSteps("turnin")
  end

  local box = page.unplaced
  if #route.unplaced > 0 then
    if not box then
      box = CreateFrame("Frame", nil, page)
      box.title = S.Text(box, 14, C.gold)
      box.title:SetWordWrap(false)
      box.title:SetPoint("TOPLEFT", 12, -10)
      box.title:SetPoint("RIGHT", -12, 0)
      box.list = S.Text(box, 12, C.dim)
      page.unplaced = box
    end
    box:ClearAllPoints()
    box:SetPoint("TOPLEFT", 0, -y)
    box:SetWidth(width)
    S.Box(box, C.panel, C.line)
    box.title:SetText("Ready, but QuestieDB doesn't say where to turn them in")
    box.list:ClearAllPoints()
    box.list:SetPoint("TOPLEFT", 12, -34)
    box.list:SetWidth(width - 24)
    local names = {}
    for _, q in ipairs(route.unplaced) do names[#names + 1] = q.name end
    box.list:SetText(table.concat(names, "\n"))
    local h = 34 + box.list:GetStringHeight() + 12
    box:SetHeight(h)
    box:Show()
    y = y + h + 8
  elseif box then
    box:Hide()
  end
  return y + 4
end
