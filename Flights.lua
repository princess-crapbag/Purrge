-- Flights: which flight paths each character knows, the flight master nearest a spot,
-- and the flights a route on the world map should take.

local _, ns = ...
local D = ns.Data
local Q = ns.Quests

-- Each flight master friendly to you: { id, name, area, x, y, nodes = {...} }.
local mine
local function flightMasters()
  if mine then return mine end
  mine = {}
  local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
  for id, f in pairs(D.flights or {}) do
    if (f[2] == side or f[2] == "AH") and D.uiMap[f[3]] and D.continent[f[3]] then
      mine[#mine + 1] = { id = id, name = f[1], area = f[3], x = f[4], y = f[5], nodes = f[6] }
    end
  end
  table.sort(mine, function(a, b) return a.id < b.id end)
  return mine
end

-- The game's name for a flight path with the zone left off: "Everlook".
local function placeOf(fm)
  local node = fm.nodes and fm.nodes[1]
  if not node then return fm.name end
  return node:match("^(.-),") or node
end
ns.FlightPlace = placeOf

---------------------------------------------------------------------------
-- What you know
---------------------------------------------------------------------------

-- At a flight master the game lists every flight path on that continent and whether you
-- know it, so Purrge remembers them then. A continent you haven't flown from since
-- Purrge was installed counts as all known.
local function remember()
  local me = ns.Me and ns.Me()
  if not (me and NumTaxiNodes and TaxiNodeName and TaxiNodeGetType) then return end
  local known, seenCont = {}, nil
  for i = 1, NumTaxiNodes() do
    local name, kind = TaxiNodeName(i), TaxiNodeGetType(i)
    if name and (kind == "CURRENT" or kind == "REACHABLE") then known[name] = true end
  end
  -- Which continent this list is: from any flight path on it Purrge has a master for.
  for id, f in pairs(D.flights or {}) do
    for _, node in ipairs(f[6] or {}) do
      if known[node] then seenCont = D.continent[f[3]] break end
    end
    if seenCont then break end
  end
  if not seenCont then return end
  me.flights = me.flights or { known = {}, seen = {} }
  -- Forget this continent's old list first, so a path you somehow lost doesn't linger.
  for id, f in pairs(D.flights or {}) do
    if D.continent[f[3]] == seenCont then
      for _, node in ipairs(f[6] or {}) do me.flights.known[node] = nil end
    end
  end
  for node in pairs(known) do me.flights.known[node] = true end
  me.flights.seen[seenCont] = true
  if ns.RefreshRouteMap then ns.RefreshRouteMap() end
end

local ev = CreateFrame("Frame")
pcall(ev.RegisterEvent, ev, "TAXIMAP_OPENED")
ev:SetScript("OnEvent", remember)

-- Whether you know a flight path, and whether that's from the game or assumed.
function ns.FlightKnown(fm)
  local me = ns.Me and ns.Me()
  local fl = me and me.flights
  local cont = D.continent[fm.area]
  if not (fl and fl.seen and fl.seen[cont]) then return true, true end
  if not fm.nodes or #fm.nodes == 0 then return true, true end
  for _, node in ipairs(fm.nodes) do
    if fl.known[node] then return true, false end
  end
  return false, false
end

---------------------------------------------------------------------------
-- Distances
---------------------------------------------------------------------------

-- A spot's place in the world, in yards, when the game can tell.
local worldCache = {}
local function world(area, x, y)
  local key = area .. ":" .. x .. ":" .. y
  local c = worldCache[key]
  if c ~= nil then return c and c[1], c and c[2] end
  local map = D.uiMap[area]
  local wx, wy
  if map and C_Map and C_Map.GetWorldPosFromMapPos and CreateVector2D then
    local ok, _, pos = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x / 100, y / 100))
    if ok and pos then wx, wy = pos:GetXY() end
  end
  worldCache[key] = wx and { wx, wy } or false
  return wx, wy
end

-- How far apart two spots are: yards when the game can tell, else a rough stand-in
-- (a zone border counts as 1000 yards, a zone's width as 1000 yards).
local function apart(a1, x1, y1, a2, x2, y2)
  local ax, ay = world(a1, x1, y1)
  local bx, by = world(a2, x2, y2)
  if ax and bx then return ((ax - bx) ^ 2 + (ay - by) ^ 2) ^ 0.5 end
  if a1 == a2 then return ((x1 - x2) ^ 2 + (y1 - y2) ^ 2) ^ 0.5 * 10 end
  return (ns.ZoneHops and ns.ZoneHops(a1, a2) or 5) * 1000
end

-- Zones you only reach through a tunnel: close on the map, far to ride. Their flight
-- path counts only for a stop inside them.
local WALLED = { [493] = true } -- Moonglade

-- The known flight master nearest a spot, on the same continent.
local function nearest(area, x, y)
  local cont = D.continent[area]
  local best, bestD
  for _, fm in ipairs(flightMasters()) do
    if D.continent[fm.area] == cont and ns.FlightKnown(fm) and (not WALLED[fm.area] or fm.area == area) then
      local d = apart(area, x, y, fm.area, fm.x, fm.y)
      if not best or d < bestD then best, bestD = fm, d end
    end
  end
  return best, bestD
end
ns.NearestFlight = nearest

---------------------------------------------------------------------------
-- Boats and zeppelins
---------------------------------------------------------------------------

-- A dock as { area, x, y, name }: placed on its zone map by the game, else at the town's
-- flight master.
local dockCache = {}
local function dock(key)
  if dockCache[key] then return dockCache[key] end
  local d = D.docks and D.docks[key]
  if not d then return nil end
  local area, x, y = d[2], nil, nil
  local map = D.uiMap[area]
  if map and C_Map and C_Map.GetMapPosFromWorldPos and CreateVector2D then
    local ok, _, pos = pcall(C_Map.GetMapPosFromWorldPos, d[3], CreateVector2D(d[4], d[5]), map)
    if ok and pos then
      local px, py = pos:GetXY()
      if px and px >= 0 and px <= 1 and py >= 0 and py <= 1 then x, y = px * 100, py * 100 end
    end
  end
  if not x then
    local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
    local f = d[6] and (d[6][side] or d[6].A or d[6].H)
    f = f and D.flights[f]
    if f then area, x, y = f[3], f[4], f[5] end
  end
  if not x then return nil end
  -- Named the way the game names the town's flight path, so a stop reads the same either way.
  local name = d[1] .. ", " .. Q.ZoneName(d[2])
  for _, id in pairs(d[6] or {}) do
    local f = D.flights[id]
    if f and f[6] and f[6][1] and f[6][1]:find(d[1], 1, true) == 1 then name = f[6][1] break end
  end
  local out = { key = key, area = area, x = x, y = y, name = name }
  dockCache[key] = out
  return out
end

-- The crossings you can take from one continent to another, each way round.
local function crossings(fromCont, toCont)
  local side = UnitFactionGroup("player") == "Horde" and "H" or "A"
  local out = {}
  for _, c in ipairs(D.crossings or {}) do
    if c[4] == side or c[4] == "AH" then
      for _, pair in ipairs({ { c[1], c[2] }, { c[2], c[1] } }) do
        local a, b = dock(pair[1]), dock(pair[2])
        if a and b and D.continent[a.area] == fromCont and D.continent[b.area] == toCont then
          out[#out + 1] = { from = a, to = b, kind = c[3] }
        end
      end
    end
  end
  return out
end

---------------------------------------------------------------------------
-- Flights on a route
---------------------------------------------------------------------------

-- Where a stop is, for working out flights; nil for one Purrge can't place.
local function spot(stop)
  local area = stop.mapArea or stop.area
  if not (area and D.uiMap[area]) then return nil end
  return area, stop.x or 50, stop.y or 50
end

-- "Everlook, Winterspring": the game's name for the flight path, else town and zone.
local function fullName(fm)
  return (fm.nodes and fm.nodes[1]) or (placeOf(fm) .. ", " .. Q.ZoneName(fm.area))
end
ns.FlightName = fullName

local function flyStop(from, to)
  local _, assumed = ns.FlightKnown(from)
  return { kind = "fly", label = "Fly from " .. fullName(from), who = from.name, area = from.area, x = from.x, y = from.y,
    toName = fullName(to), assumed = assumed }
end

local function landStop(fm)
  local _, assumed = ns.FlightKnown(fm)
  return { kind = "land", label = "Land at " .. fullName(fm), who = fm.name, area = fm.area, x = fm.x, y = fm.y,
    assumed = assumed }
end

local function crossStop(c)
  local verb = c.kind == "zeppelin" and "Zeppelin" or "Boat"
  return { kind = "cross", label = verb .. " from " .. c.from.name, area = c.from.area, x = c.from.x, y = c.from.y,
    toName = c.to.name, ride = c.kind }
end

-- Flying from A to B is worth it when walking to the flight master and from the one you
-- land at is well under half the walk.
local WALK_MIN = 900 -- yards: closer than this, just ride
local function flight(a1, x1, y1, a2, x2, y2)
  local walk = apart(a1, x1, y1, a2, x2, y2)
  if walk < WALK_MIN then return end
  local from, d1 = nearest(a1, x1, y1)
  local to, d2 = nearest(a2, x2, y2)
  if not (from and to) or from == to then return end
  if d1 + d2 > walk * 0.5 then return end
  return from, to
end

-- Getting from A to B on one continent: a flight when it's worth it.
local function travel(stops, a1, x1, y1, a2, x2, y2)
  local from, to = flight(a1, x1, y1, a2, x2, y2)
  if from then
    stops[#stops + 1] = flyStop(from, to)
    stops[#stops + 1] = landStop(to)
  end
end

-- Roughly how long a trip takes, in yards ridden: a flight counts as half its length,
-- plus the ride to and from the flight masters.
local function cost(a1, x1, y1, a2, x2, y2)
  local walk = apart(a1, x1, y1, a2, x2, y2)
  local from, to = flight(a1, x1, y1, a2, x2, y2)
  if not from then return walk end
  return apart(a1, x1, y1, from.area, from.x, from.y) + apart(from.area, from.x, from.y, to.area, to.x, to.y) * 0.5
    + apart(to.area, to.x, to.y, a2, x2, y2)
end

-- The crossing that makes the shortest trip either side of the water.
local function bestCrossing(a1, x1, y1, a2, x2, y2)
  local best, bestCost
  for _, c in ipairs(crossings(D.continent[a1], D.continent[a2])) do
    local cost = cost(a1, x1, y1, c.from.area, c.from.x, c.from.y) + cost(c.to.area, c.to.x, c.to.y, a2, x2, y2)
    if not best or cost < bestCost then best, bestCost = c, cost end
  end
  return best
end

-- Stops in one zone, nearest first from where you'll come in: where you stand when
-- you're already in that zone, else the flight master nearest them.
local function ordered(list, fa, fx, fy)
  local out, i = {}, 1
  while i <= #list do
    local a = spot(list[i])
    local j = i
    while list[j + 1] and a and spot(list[j + 1]) == a do j = j + 1 end
    local run = {}
    for k = i, j do run[#run + 1] = list[k] end
    if #run > 1 then
      local sx, sy
      if fa == a then
        sx, sy = fx, fy
      else
        local bestD
        for _, s in ipairs(run) do
          local _, x, y = spot(s)
          local fm, d = nearest(a, x, y)
          if fm and fm.area == a and (not bestD or d < bestD) then sx, sy, bestD = fm.x, fm.y, d end
        end
      end
      if sx then
        local sorted = {}
        while #run > 0 do
          local pick, pickD
          for k, s in ipairs(run) do
            local _, x, y = spot(s)
            local d = (x - sx) ^ 2 + (y - sy) ^ 2
            if not pick or d < pickD then pick, pickD = k, d end
          end
          local s = table.remove(run, pick)
          sorted[#sorted + 1] = s
          local _, x, y = spot(s)
          sx, sy = x, y
        end
        run = sorted
      end
    end
    for _, s in ipairs(run) do out[#out + 1] = s end
    -- Where the next run comes in from.
    local last = out[#out]
    if last and spot(last) then fa, fx, fy = spot(last) end
    i = j + 1
  end
  return out
end

-- A copy of a route with travel added: flights from where you stand, between stops far
-- apart, and a boat or zeppelin (with flights either side) between continents.
function ns.AddFlights(r)
  if not (r and r.legs) then return r end
  local fa, fx, fy
  if ns.PlayerSpot then
    local a, x, y = ns.PlayerSpot()
    if a and x and D.uiMap[a] and D.continent[a] then fa, fx, fy = a, x, y end
  end
  local out = {}
  for k, v in pairs(r) do out[k] = v end
  out.legs = {}
  for li, leg in ipairs(r.legs) do
    local stops = {}
    -- A route in your own order keeps it; else stops in one zone go nearest first.
    for _, stop in ipairs(r.fixed and leg.stops or ordered(leg.stops, fa, fx, fy)) do
      local a, x, y = spot(stop)
      if a then
        if fa and D.continent[fa] ~= D.continent[a] then
          local c = bestCrossing(fa, fx, fy, a, x, y)
          if c then
            travel(stops, fa, fx, fy, c.from.area, c.from.x, c.from.y)
            -- Flying in to the dock's town: the boat pin says it all, no landing pin too.
            if stops[#stops] and stops[#stops].kind == "land" then stops[#stops] = nil end
            stops[#stops + 1] = crossStop(c)
            fa, fx, fy = c.to.area, c.to.x, c.to.y
          else
            fa = nil
          end
        end
        if fa then travel(stops, fa, fx, fy, a, x, y) end
        fa, fx, fy = a, x, y
      end
      stops[#stops + 1] = stop
    end
    out.legs[li] = { continent = leg.continent, stops = stops }
  end
  return out
end
