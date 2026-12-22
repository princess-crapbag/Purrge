-- The route on the world map: numbered pins for each stop, joined by a dashed
-- line in route order. One route at a time, from Turn-ins or from Heading out.

local _, ns = ...
local S = ns.Style
local C = S.colors
local D = ns.Data

local PIN = "PurrgeRoutePinTemplate"
local MEDIA = "Interface\\AddOns\\Purrge\\Media\\"
local DASH, GAP, MAX_DASHES = 7, 5, 400

---------------------------------------------------------------------------
-- Which route shows
---------------------------------------------------------------------------

-- "turnin", "headout" or nil.
function ns.RouteMapShown()
  return ns.db and ns.db.ui and ns.db.ui.routeMap
end

local provider
function ns.SetRouteMap(which)
  ns.db.ui.routeMap = which
  ns.RefreshRouteMap()
  ns.Refresh()
end

local OTHER = { turnin = "Heading out", headout = "Turn-ins" }

-- "Route on world map" and its switch, for a route's title line. Returns the button.
function ns.RouteMapSwitch(parent, which)
  local b = parent.routeMapSwitch
  if not b then
    b = CreateFrame("Button", nil, parent)
    b.switch = S.Switch(b)
    b.switch:SetPoint("LEFT")
    b.text = S.Text(b, 12, C.grey)
    b.text:SetWordWrap(false)
    b.text:SetPoint("LEFT", b.switch, "RIGHT", 8, 0)
    b.text:SetText("Route on world map")
    b:SetSize(S.SWITCH_W + 8 + S.Measure("Route on world map", 12), 20)
    b:SetScript("OnClick", function(self)
      ns.SetRouteMap(ns.RouteMapShown() ~= self.which and self.which or nil)
    end)
    b:SetScript("OnEnter", function(self)
      self.text:SetTextColor(unpack(C.text))
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText(self.tip, 1, 1, 1, 1, true)
      GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function(self) self.text:SetTextColor(unpack(C.grey)) GameTooltip:Hide() end)
    parent.routeMapSwitch = b
  end
  b.which = which
  local on = ns.RouteMapShown() == which
  b.switch:SetOn(on)
  if on then
    b.tip = "On: open your world map to see numbered pins and a dashed line for this route. Click to take it off."
  elseif ns.RouteMapShown() then
    b.tip = "Puts this route on your world map instead of the " .. OTHER[which] .. " one."
  else
    b.tip = "Puts numbered pins and a dashed line for this route on your world map. Hover a pin for what it's for."
  end
  b:Show()
  return b
end

-- Clear route. Returns nil when there's nothing to clear.
function ns.ClearRouteButton(parent, which)
  local c = parent.clearRouteButton
  if not c then
    c = S.Button(parent, "Clear route", function(self)
      if self.which == "headout" and ns.ClearHeadingOut then ns.ClearHeadingOut() end
      if self.which == "turnin" and ns.ClearRoutePlan then ns.ClearRoutePlan("turnin") end
      if ns.RouteMapShown() == self.which then ns.SetRouteMap(nil) end
      local n = ns.ClearOurWaypoints and ns.ClearOurWaypoints() or 0
      if n > 0 then ns.Print("Removed " .. n .. (n == 1 and " TomTom waypoint." or " TomTom waypoints.")) end
      GameTooltip:Hide()
      if ns.window and ns.window:IsShown() then ns.window:Redraw() end
    end, 12)
    c.bare = true
    c:Paint()
    parent.clearRouteButton = c
  end
  c.which = which
  if which == "headout" then
    c.tip = "Turns off every place you picked, takes this route off your world map and removes the TomTom waypoints Purrge set."
  else
    c.tip = "Takes this route off your world map, brings back skipped steps, puts the stops back in Purrge's order and removes the TomTom waypoints Purrge set. Your quests stay in your log."
  end
  local waypoints = ns.HasOurWaypoints and ns.HasOurWaypoints()
  if which == "headout" or ns.RouteMapShown() == which or waypoints then return c end
  c:Hide()
end

local cached
local function route()
  if cached == nil then
    local which = ns.RouteMapShown()
    local r
    -- Flights in, with your order and skips, numbered as in the step list.
    if (which == "turnin" or which == "headout") and ns.RouteSteps then r = ns.RouteSteps(which) end
    cached = r or false
  end
  return cached or nil
end

function ns.RefreshRouteMap()
  cached = nil
  if provider and WorldMapFrame and WorldMapFrame:IsShown() then provider:RefreshAllData() end
end

---------------------------------------------------------------------------
-- Placing a stop on whatever map is open
---------------------------------------------------------------------------

local function onMap(x, y) return x and y and x >= 0 and x <= 1 and y >= 0 and y <= 1 end

-- Where a point {map, x, y} (0 to 1) sits on mapID, or nil when it's not on it.
local function project(map, x, y, mapID)
  if map == mapID then return x, y end
  if C_Map.GetMapRectOnMap then
    local ok, minX, maxX, minY, maxY = pcall(C_Map.GetMapRectOnMap, map, mapID)
    if ok and minX and maxX and maxX > minX and maxY > minY then
      local px, py = minX + (maxX - minX) * x, minY + (maxY - minY) * y
      if onMap(px, py) then return px, py end
    end
  end
  if C_Map.GetWorldPosFromMapPos and C_Map.GetMapPosFromWorldPos and CreateVector2D then
    local ok, cont, world = pcall(C_Map.GetWorldPosFromMapPos, map, CreateVector2D(x, y))
    if ok and cont and world then
      local ok2, _, pos = pcall(C_Map.GetMapPosFromWorldPos, cont, world, mapID)
      if ok2 and pos then
        local px, py = pos:GetXY()
        if onMap(px, py) then return px, py end
      end
    end
  end
end

-- A stop inside a dungeon sits on the dungeon's entrance: the one in a zone the route
-- also visits, when it has two.
local function stopPoint(stop, zones)
  local map = D.uiMap[stop.mapArea or stop.area]
  if map then return map, (stop.x or 50) / 100, (stop.y or 50) / 100 end
  local doors = D.entrance[stop.area]
  if not doors then return end
  local pick = doors[1]
  for _, d in ipairs(doors) do
    if zones[d[1]] then pick = d break end
  end
  map = D.uiMap[pick[1]]
  if map then return map, pick[2] / 100, pick[3] / 100 end
end

---------------------------------------------------------------------------
-- Pins
---------------------------------------------------------------------------

local DARK = { 0.106, 0.078, 0.031, 1 }
local pin = {}
PurrgeRoutePinMixin = pin

local function build(self)
  self.edge = self:CreateTexture(nil, "BACKGROUND")
  self.edge:SetTexture(MEDIA .. "Round4")
  self.edge:SetVertexColor(0.106, 0.078, 0.031, 1)
  self.edge:SetPoint("TOPLEFT", -2, 2)
  self.edge:SetPoint("BOTTOMRIGHT", 2, -2)
  self.fill = self:CreateTexture(nil, "ARTWORK")
  self.fill:SetTexture(MEDIA .. "Round4")
  self.fill:SetVertexColor(unpack(C.accent))
  self.fill:SetAllPoints()
  self.glow = self:CreateTexture(nil, "HIGHLIGHT")
  self.glow:SetTexture(MEDIA .. "Round4")
  self.glow:SetVertexColor(1, 1, 1, 0.35)
  self.glow:SetAllPoints()
  self.num = self:CreateFontString(nil, "OVERLAY")
  self.num:SetFont(ns.Style.Font(), 12, "")
  self.num:SetTextColor(0.106, 0.078, 0.031, 1)
  self.num:SetPoint("CENTER", 0, 0)
  self:SetScript("OnEnter", self.OnMouseEnter)
  self:SetScript("OnLeave", self.OnMouseLeave)
  self:SetScript("OnMouseUp", function(f, button)
    if button ~= "LeftButton" or not f.stop then return end
    local did = ns.ToggleStopWaypoint(f.stop)
    if did == "set" then ns.Print("Waypoint set: " .. ns.StepTitle(f.stop) .. ".")
    elseif did == "removed" then ns.Print("Waypoint removed: " .. ns.StepTitle(f.stop) .. ".") end
    if did and ns.window and ns.window:IsShown() then ns.window:Redraw() end
  end)
  self.built = true
end

function pin:OnAcquired(info)
  if not self.built then build(self) end
  self.stop, self.n, self.nextStop, self.nextN = info.stop, info.n, info.nextStop, info.nextN
  self.num:SetText(info.n)
  self.num:SetTextColor(unpack(info.stop and info.stop.kind and DARK or C.onAccent))
  -- Teal for travel (a flight master), the accent for a stop with something to turn in.
  local c = info.stop and info.stop.kind and C.teal or C.accent
  self.fill:SetVertexColor(c[1], c[2], c[3], 1)
  if self.UseFrameLevelType then pcall(self.UseFrameLevelType, self, "PIN_FRAME_LEVEL_TOPMOST") end
  if self.SetScalingLimits then self:SetScalingLimits(1, 1, 1.25) end
  self:SetPosition(info.x, info.y)
end

function pin:OnReleased()
  self.stop, self.nextStop = nil, nil
  if MapCanvasPinMixin and MapCanvasPinMixin.OnReleased then MapCanvasPinMixin.OnReleased(self) end
end

-- Every stop reads "Place, Zone" or "Person, Zone"; travel says what to do first.
local function stopName(stop)
  if stop.label then return stop.label end
  if stop.who then return stop.who .. ", " .. (ns.Quests.ZoneName(stop.area) or "?") end
  return "?"
end

-- A stop as something to do: "Run to NPC Kernda", "Take the boat from Auberdine, Darkshore".
local function action(stop)
  if stop.kind == "fly" then return stop.label .. " to " .. stop.toName end
  if stop.kind == "land" then return stop.label end
  if stop.kind == "cross" then
    return "Take the " .. (stop.ride == "zeppelin" and "zeppelin" or "boat") .. " from " .. stop.label:gsub("^%a+ from ", "")
  end
  if stop.who then return "Run to NPC " .. stop.who end
  return "Head into " .. stopName(stop)
end

function pin:OnMouseEnter()
  local stop = self.stop
  if not stop then return end
  GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
  -- AddLine, not SetText, for the title: other addons that add to tooltips hook SetText,
  -- and their lines would land between ours.
  GameTooltip:ClearLines()
  GameTooltip:AddLine(self.n .. ". " .. stopName(stop), C.accent[1], C.accent[2], C.accent[3])
  if stop.kind == "fly" or stop.kind == "cross" then
    GameTooltip:AddLine("to " .. stop.toName .. ".", 1, 1, 1)
  elseif not stop.kind then
    if stop.who and stop.label then
      GameTooltip:AddLine("Turn in:", C.dim[1], C.dim[2], C.dim[3])
    end
    for _, q in ipairs(stop.quests or {}) do
      GameTooltip:AddLine(q.name, 1, 1, 1)
      if q.waiting then GameTooltip:AddLine("Not ready: " .. q.waiting, 1.00, 0.62, 0.18, true) end
    end
    if stop.items and #stop.items > 0 then
      GameTooltip:AddLine(table.concat(stop.items, ", "), C.dim[1], C.dim[2], C.dim[3], true)
    end
  end
  if self.nextStop then
    GameTooltip:AddLine("Next: " .. action(self.nextStop) .. ".", C.teal[1], C.teal[2], C.teal[3])
  else
    GameTooltip:AddLine("Last stop.", C.teal[1], C.teal[2], C.teal[3])
  end
  if stop.assumed then
    GameTooltip:AddLine("Purrge assumes you know this flight path until you next talk to a flight master.",
      C.dim[1], C.dim[2], C.dim[3], true)
  end
  if ns.HasTomTom and ns.HasTomTom() then
    GameTooltip:AddLine(ns.StopWaypoint(stop) and "Click to remove the waypoint here." or "Click for a TomTom waypoint here.",
      C.dim[1], C.dim[2], C.dim[3])
  end
  GameTooltip:Show()
end

function pin:OnMouseLeave()
  GameTooltip:Hide()
end

---------------------------------------------------------------------------
-- The dashed line
---------------------------------------------------------------------------

local lineFrame, dashes, used = nil, {}, 0

local function dash(i)
  local d = dashes[i]
  if not d then
    d = {
      shade = lineFrame:CreateLine(nil, "ARTWORK", nil, 1),
      front = lineFrame:CreateLine(nil, "ARTWORK", nil, 2),
    }
    d.shade:SetColorTexture(0.06, 0.05, 0.03, 0.85)
    d.front:SetColorTexture(C.accent[1], C.accent[2], C.accent[3], 1)
    dashes[i] = d
  end
  return d
end

local function clearLines()
  for i = 1, #dashes do dashes[i].shade:Hide() dashes[i].front:Hide() end
  used = 0
end

-- segments: { {x1, y1, x2, y2}, ... } in 0 to 1 on the canvas.
local function drawLines(map, segments)
  local canvas = map:GetCanvas()
  local w, h = canvas:GetWidth(), canvas:GetHeight()
  local scale = map.GetCanvasScale and map:GetCanvasScale() or 1
  if scale <= 0 then scale = 1 end
  local unit = 1 / scale
  -- Keep the dash count sane when zoomed far out on a long route.
  local total = 0
  for _, s in ipairs(segments) do
    total = total + (((s[3] - s[1]) * w) ^ 2 + ((s[4] - s[2]) * h) ^ 2) ^ 0.5
  end
  local step = (DASH + GAP) * unit
  if total / step > MAX_DASHES then step = total / MAX_DASHES end
  local on = step * DASH / (DASH + GAP)
  clearLines()
  for _, s in ipairs(segments) do
    local x1, y1, x2, y2 = s[1] * w, -s[2] * h, s[3] * w, -s[4] * h
    local len = ((x2 - x1) ^ 2 + (y2 - y1) ^ 2) ^ 0.5
    -- Start and end clear of the pins.
    local pad = 13 * unit
    if len > 2 * pad then
      local ux, uy = (x2 - x1) / len, (y2 - y1) / len
      local t = pad
      while t < len - pad do
        local t2 = math.min(t + on, len - pad)
        used = used + 1
        local d = dash(used)
        local ax, ay, bx, by = x1 + ux * t, y1 + uy * t, x1 + ux * t2, y1 + uy * t2
        local c = s[5] and C.teal or C.accent
        d.front:SetColorTexture(c[1], c[2], c[3], 1)
        for _, l in ipairs({ d.shade, d.front }) do
          l:SetStartPoint("TOPLEFT", canvas, ax, ay)
          l:SetEndPoint("TOPLEFT", canvas, bx, by)
          l:Show()
        end
        d.shade:SetThickness(4 * unit)
        d.front:SetThickness(2 * unit)
        t = t + step
      end
    end
  end
end

---------------------------------------------------------------------------
-- The data provider
---------------------------------------------------------------------------

local segments = {}

local function register()
  if provider or not (WorldMapFrame and WorldMapFrame.AddDataProvider and MapCanvasDataProviderMixin
    and MapCanvasPinMixin and CreateFromMixins) then return end
  for k, v in pairs(MapCanvasPinMixin) do
    if pin[k] == nil then pin[k] = v end
  end
  provider = CreateFromMixins(MapCanvasDataProviderMixin)

  function provider:RemoveAllData()
    local map = self:GetMap()
    if map then map:RemoveAllPinsByTemplate(PIN) end
    if lineFrame then clearLines() end
    segments = {}
  end

  function provider:RefreshAllData()
    self:RemoveAllData()
    local map = self:GetMap()
    local r = map and route()
    if not r then return end
    local mapID = map:GetMapID()
    if not mapID then return end
    local canvas = map:GetCanvas()
    if not lineFrame then
      lineFrame = CreateFrame("Frame", nil, canvas)
      lineFrame:SetAllPoints(canvas)
    end
    local zones = {}
    for _, leg in ipairs(r.legs or {}) do
      for _, stop in ipairs(leg.stops) do zones[stop.mapArea or stop.area] = true end
    end
    -- Stops on the same spot (one quest hub, one dungeon door) sit side by side.
    local w, h = canvas:GetWidth(), canvas:GetHeight()
    local scale = map.GetCanvasScale and map:GetCanvasScale() or 1
    if not scale or scale <= 0 then scale = 1 end
    local placed = {}
    local function nudge(px, py)
      local k = 0
      for _, p in ipairs(placed) do
        if math.abs(p[1] - px) * w * scale < 4 and math.abs(p[2] - py) * h * scale < 4 then k = k + 1 end
      end
      placed[#placed + 1] = { px, py }
      return px + k * 28 / (w * scale), py
    end
    -- n is the number on the pin: a landing shares its flight's. idx counts every pin,
    -- so the line joins each pin to the one before it.
    local n, idx, firstPin = 0, 0, nil
    for _, leg in ipairs(r.legs or {}) do
      local prev
      for i, stop in ipairs(leg.stops) do
        idx = idx + 1
        if stop.kind ~= "land" then n = n + 1 end
        n = stop.step or n
        local m, x, y = stopPoint(stop, zones)
        local px, py
        if m then px, py = project(m, x, y, mapID) end
        if px then
          px, py = nudge(px, py)
          -- What you do next. A flight's landing is part of the flight, so a flight
          -- says what comes after you land.
          local function after(li, si)
            local l = r.legs[li]
            if l and l.stops[si + 1] then return l.stops[si + 1], li, si + 1 end
            local nl = r.legs[li + 1]
            if nl and nl.stops[1] then return nl.stops[1], li + 1, 1 end
          end
          local li
          for k, l in ipairs(r.legs) do if l == leg then li = k end end
          local nextStop, nli, nsi = after(li, i)
          if stop.kind == "fly" and nextStop and nextStop.kind == "land" then nextStop = after(nli, nsi) end
          local p = map:AcquirePin(PIN, { stop = stop, n = n, x = px, y = py, nextStop = nextStop, nextN = n + 1 })
          firstPin = firstPin or p
          if prev and prev.idx == idx - 1 then
            segments[#segments + 1] = { prev.x, prev.y, px, py, prev.travel }
          end
          -- The line out of a flight or a crossing is teal: you're riding, not walking.
          prev = { idx = idx, x = px, y = py, travel = stop.kind == "fly" or stop.kind == "cross" }
        else
          prev = nil
        end
      end
    end
    if firstPin then
      lineFrame:SetFrameLevel(math.max(firstPin:GetFrameLevel() - 1, 1))
      lineFrame:Show()
      drawLines(map, segments)
    end
  end

  function provider:OnMapChanged()
    self:RefreshAllData()
  end

  -- Zooming changes how far apart side-by-side pins and dashes must be.
  function provider:OnCanvasScaleChanged()
    if route() then self:RefreshAllData() end
  end

  WorldMapFrame:AddDataProvider(provider)
  -- Work the route out afresh each time the map opens.
  WorldMapFrame:HookScript("OnHide", function() cached = nil end)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("ADDON_LOADED")
ev:SetScript("OnEvent", function(_, event, name)
  if event == "PLAYER_LOGIN" or name == "Blizzard_WorldMap" then register() end
end)
