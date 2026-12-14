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

-- The known flight master nearest a spot, on the same continent.
local function nearest(area, x, y)
  local cont = D.continent[area]
  local best, bestD
  for _, fm in ipairs(flightMasters()) do
    if D.continent[fm.area] == cont and ns.FlightKnown(fm) then
      local d = apart(area, x, y, fm.area, fm.x, fm.y)
      if not best or d < bestD then best, bestD = fm, d end
    end
  end
  return best, bestD
end
ns.NearestFlight = nearest

---------------------------------------------------------------------------
-- Flights on a route
---------------------------------------------------------------------------

-- Where a stop is, for working out flights; nil for one Purrge can't place.
local function spot(stop)
  local area = stop.mapArea or stop.area
  if not (area and D.uiMap[area]) then return nil end
  return area, stop.x or 50, stop.y or 50
end

local function flyStop(from, to)
  local _, assumed = ns.FlightKnown(from)
  return { kind = "fly", label = "Fly out of " .. Q.ZoneName(from.area), who = from.name, place = placeOf(from),
    node = from.nodes and from.nodes[1], area = from.area, x = from.x, y = from.y, to = to, assumed = assumed }
end

local function landStop(fm, arrive)
  local _, assumed = ns.FlightKnown(fm)
  return { kind = "land", label = placeOf(fm), who = fm.name, area = fm.area, x = fm.x, y = fm.y,
    node = fm.nodes and fm.nodes[1], arrive = arrive, assumed = assumed }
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

-- A copy of a route with flights added: from where you stand to the first stop, between
-- stops far apart, and the flight master to head for on another continent.
function ns.AddFlights(r)
  if not (r and r.legs) then return r end
  local hereArea, hx, hy
  if ns.PlayerSpot then hereArea, hx, hy = ns.PlayerSpot() end
  local out = {}
  for k, v in pairs(r) do out[k] = v end
  out.legs = {}
  for li, leg in ipairs(r.legs) do
    local stops = {}
    local fa, fx, fy
    local first = leg.stops[1]
    local firstArea = first and spot(first)
    if hereArea and hx and firstArea and D.continent[hereArea] == D.continent[firstArea] then
      fa, fx, fy = hereArea, hx, hy
    end
    for i, stop in ipairs(leg.stops) do
      local a, x, y = spot(stop)
      if a then
        if fa then
          local from, to = flight(fa, fx, fy, a, x, y)
          if from then
            stops[#stops + 1] = flyStop(from, to)
            stops[#stops + 1] = landStop(to)
          end
        elseif i == 1 and li > 1 then
          -- Another continent: once you're over there, this is the flight master to make for.
          local to = nearest(a, x, y)
          if to and apart(to.area, to.x, to.y, a, x, y) > 300 then stops[#stops + 1] = landStop(to, leg.continent) end
        end
        fa, fx, fy = a, x, y
      end
      stops[#stops + 1] = stop
    end
    out.legs[li] = { continent = leg.continent, stops = stops }
  end
  return out
end
