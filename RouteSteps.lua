-- Route steps: the step list both routes share (your trip in Heading out, and
-- Turn-ins). Numbered as on the world map, a flight and its landing as one step,
-- each quest on its own line with Track, a waypoint button, Skip, and stops you
-- can drag into your own order.

local _, ns = ...
local S = ns.Style
local C = S.colors
local Q = ns.Quests

local OTHER = { headout = "turnin", turnin = "headout" }

---------------------------------------------------------------------------
-- Your plan for a route, per character: your own order of stops ({key, ...}) and the
-- steps you skipped ({ [key] = {label, items, stop = true} }). Your trip's plan ends
-- with the trip; Clear route ends either.
---------------------------------------------------------------------------

local FIELDS = {
  headout = { order = "routeOrder", skip = "routeSkip" },
  turnin = { order = "turnOrder", skip = "turnSkip" },
}

local function perChar(field)
  ns.db.ui[field] = ns.db.ui[field] or {}
  local all = ns.db.ui[field]
  local mine = all[ns.CharName()] or {}
  all[ns.CharName()] = mine
  return mine
end

local function tripOver(which)
  return which == "headout" and ns.TripPicked and not ns.TripPicked()
end

function ns.RouteOrder(which)
  which = which or "headout"
  local mine = perChar(FIELDS[which].order)
  if #mine > 0 and tripOver(which) then wipe(mine) end
  return mine
end

function ns.RouteSkips(which)
  which = which or "headout"
  local mine = perChar(FIELDS[which].skip)
  if next(mine) and tripOver(which) then wipe(mine) end
  return mine
end

function ns.ClearRoutePlan(which)
  wipe(perChar(FIELDS[which].order))
  wipe(perChar(FIELDS[which].skip))
end

-- Legs in your own order: the stops you placed, in your order, then any new ones as
-- Purrge would order them. A leg is each run of stops on one continent.
function ns.ApplyRouteOrder(legs, which)
  local order = ns.RouteOrder(which)
  if #order == 0 then return { legs = legs } end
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

local function travelKey(stop) return stop.kind .. ":" .. stop.label .. ">" .. (stop.toName or "") end

-- The route as steps: travel added, skipped flights and crossings taken out, and each
-- step numbered as on the world map. A landing shares its flight's number.
function ns.RouteSteps(which)
  local r
  if which == "turnin" then r = ns.TurnInRoute() else r = ns.HeadingOutRoute() end
  if ns.AddFlights then r = ns.AddFlights(r) end
  local skips = ns.RouteSkips(which)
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

function ns.HeadingOutSteps() return ns.RouteSteps("headout") end

-- What a step says: "Kernda, Felwood", "Fly Everlook to Talonbranch Glade, Felwood".
-- (The game font has no arrow character, so it's "to".)
local function short(name) return (name:gsub(",.*$", "")) end
function ns.StepTitle(stop)
  if stop.kind == "fly" then
    return "Fly " .. short((stop.label:gsub("^Fly from ", ""))) .. " to " .. stop.toName
  elseif stop.kind == "cross" then
    return (stop.ride == "zeppelin" and "Zeppelin " or "Boat ") .. short((stop.label:gsub("^%a+ from ", ""))) .. " to " .. stop.toName
  elseif stop.kind == "land" then
    return stop.label
  end
  return stop.label or (stop.who .. ", " .. Q.ZoneName(stop.area))
end

---------------------------------------------------------------------------
-- Waypoints, one per step, so each can be taken away again
---------------------------------------------------------------------------

local stepWaypoint = {} -- [step key] = TomTom uid

local function waypointKey(stop)
  return stop.key or ((stop.who or stop.label or "?") .. "|" .. (stop.area or 0))
end

function ns.StopWaypoint(stop)
  local uid = stepWaypoint[waypointKey(stop)]
  if uid and ns.WaypointLive and ns.WaypointLive(uid) then return uid end
  stepWaypoint[waypointKey(stop)] = nil
end

-- Sets a waypoint at a step, or takes it away when it has one. Returns "set",
-- "removed" or nil when no waypoint can go there.
function ns.ToggleStopWaypoint(stop)
  local uid = ns.StopWaypoint(stop)
  if uid then
    ns.RemoveOurWaypoint(uid)
    stepWaypoint[waypointKey(stop)] = nil
    return "removed"
  end
  uid = ns.WaypointStop(stop)
  if uid then
    stepWaypoint[waypointKey(stop)] = uid
    return "set"
  end
end

local function setAll(r)
  local n = 0
  for _, leg in ipairs(r.legs) do
    for _, stop in ipairs(leg.stops) do
      if stop.kind ~= "land" and not ns.StopWaypoint(stop) then
        local uid = ns.WaypointStop(stop)
        if uid then stepWaypoint[waypointKey(stop)] = uid n = n + 1 end
      end
    end
  end
  if n > 0 and TomTom.SetClosestWaypoint then TomTom:SetClosestWaypoint() end
  ns.Print("Set " .. n .. (n == 1 and " waypoint." or " waypoints.") .. " TomTom's arrow points to the closest one.")
end

---------------------------------------------------------------------------
-- Tracking quests in the game's quest tracker
---------------------------------------------------------------------------

-- WoW Forever has the newer quest-watch API (by quest ID); the older one, by log index,
-- is only a fallback. Its IsQuestWatched answered "no" for tracked quests in Forever.
local function logIndex(id)
  if GetQuestLogIndexByID then return GetQuestLogIndexByID(id) end
end

function ns.QuestWatched(id)
  if not id then return false end
  if C_QuestLog.GetQuestWatchType then return C_QuestLog.GetQuestWatchType(id) ~= nil end
  if C_QuestLog.IsQuestWatched then
    local ok, v = pcall(C_QuestLog.IsQuestWatched, id)
    if ok then return v and true or false end
  end
  local i = logIndex(id)
  if IsQuestWatched and i and i > 0 then return IsQuestWatched(i) and true or false end
  return false
end

-- Questie's tracker shows every tracked quest; the game's has a limit.
local function watchRoom()
  if Questie or QuestieLoader then return math.huge end
  local max = Constants and Constants.QuestWatchConsts and Constants.QuestWatchConsts.MAX_QUEST_WATCHES
    or MAX_WATCHABLE_QUESTS or 5
  local n = C_QuestLog.GetNumQuestWatches and C_QuestLog.GetNumQuestWatches()
    or GetNumQuestWatches and GetNumQuestWatches() or 0
  return max - n, max
end

local function updateTracker()
  if QuestWatch_Update then pcall(QuestWatch_Update) end
end

-- Returns true when it changed.
function ns.SetQuestWatched(id, on)
  if ns.QuestWatched(id) == on then return false end
  local i = logIndex(id)
  if on then
    local room, max = watchRoom()
    if room <= 0 then
      ns.Print("The quest tracker shows " .. max .. " quests at most. Untrack one to add another.")
      return false
    end
    if C_QuestLog.AddQuestWatch then pcall(C_QuestLog.AddQuestWatch, id)
    elseif AddQuestWatch and i and i > 0 then AddQuestWatch(i) end
  else
    if C_QuestLog.RemoveQuestWatch then pcall(C_QuestLog.RemoveQuestWatch, id)
    elseif RemoveQuestWatch and i and i > 0 then RemoveQuestWatch(i) end
  end
  updateTracker()
  return true
end

local function redraw()
  if ns.RefreshRouteMap then ns.RefreshRouteMap() end
  ns.Refresh()
  if ns.window and ns.window:IsShown() then ns.window:Redraw() end
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("QUEST_WATCH_LIST_CHANGED")
ev:SetScript("OnEvent", function()
  if ns.window and ns.window:IsShown() then ns.window:Redraw() end
end)

---------------------------------------------------------------------------
-- Which route: the switch at the top of Heading out
---------------------------------------------------------------------------

local function tabIndex(label)
  for i, t in ipairs(ns.tabs) do if t.label == label then return i end end
end

local TAB = { headout = "Heading out", turnin = "Turn-ins" }

-- Returns the height it used.
function ns.RouteSwitch(page, which)
  local sw = page.routeSwitch
  if not sw then
    sw = {}
    for _, w in ipairs({ "headout", "turnin" }) do
      sw[w] = S.Button(page, "", function()
        local i = tabIndex(TAB[w])
        if i and ns.window then ns.window:SelectTab(i) end
      end, 12)
    end
    page.routeSwitch = sw
  end
  local ready = ns.ReadyQuests and select(1, ns.ReadyQuests()) or {}
  sw.headout:SetLabel("Your trip")
  sw.turnin:SetLabel("Turn-ins · " .. #ready .. " ready")
  sw.headout.tip = "Pick where you're heading: what to bring, what to bank, and the route there."
  sw.turnin.tip = "Every quest in your log that's ready to hand in, as a route from where you are."
  for w, b in pairs(sw) do b:SetOn(w == which) end
  sw.headout:ClearAllPoints()
  sw.headout:SetPoint("TOPLEFT", 0, 0)
  sw.turnin:ClearAllPoints()
  sw.turnin:SetPoint("TOPLEFT", sw.headout, "TOPRIGHT", 4, 0)
  sw.headout:Show()
  sw.turnin:Show()
  return sw.headout:GetHeight() + 12
end

---------------------------------------------------------------------------
-- Lighting: the item under your mouse in your bags edges its steps
---------------------------------------------------------------------------

local lists = {} -- [which] = the list's parts
local litItem
function ns.LitItem() return litItem end

local CLEAR = { 0, 0, 0, 0 }
local function paintRow(r)
  if r.dragging then return end
  local lit = litItem and r.stop and r.stop.itemIDs and r.stop.itemIDs[litItem]
  if lit then S.Box(r, C.hover, C.gold)
  elseif r.hovered then S.Box(r, C.hover, C.hover)
  else S.Box(r, CLEAR, CLEAR) end
end

-- Called while your mouse is over an item outside Purrge (nil when it leaves).
function ns.LightHeadingOut(itemID)
  if itemID == litItem then return end
  litItem = itemID
  for _, l in pairs(lists) do
    for _, r in ipairs(l.rows) do if r:IsShown() then paintRow(r) end end
  end
  if ns.RepaintItemRows then ns.RepaintItemRows() end
end

---------------------------------------------------------------------------
-- Dragging a stop into a new place
---------------------------------------------------------------------------

local drag

local function cursorY()
  local _, y = GetCursorPosition()
  return y
end

-- The gap the cursor is over: before the first stop row whose middle is below it.
local function dropIndex()
  local y = cursorY()
  for i, r in ipairs(drag.rows) do
    local _, mid = r:GetCenter()
    if mid and y > mid * r:GetEffectiveScale() then return i end
  end
  return #drag.rows + 1
end

local function placeInsert(line, i)
  local list = drag.rows
  line:ClearAllPoints()
  if list[i] then
    line:SetPoint("BOTTOMLEFT", list[i], "TOPLEFT", 0, -1)
    line:SetPoint("BOTTOMRIGHT", list[i], "TOPRIGHT", 0, -1)
  else
    line:SetPoint("TOPLEFT", list[#list], "BOTTOMLEFT", 0, 1)
    line:SetPoint("TOPRIGHT", list[#list], "BOTTOMRIGHT", 0, 1)
  end
  line:Show()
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
    local y = cursorY() / w.scroll:GetEffectiveScale()
    local top, bottom = w.scroll:GetTop(), w.scroll:GetBottom()
    if top and y > top - 24 then w.ScrollTo(w.scroll:GetVerticalScroll() - 8)
    elseif bottom and y < bottom + 24 then w.ScrollTo(w.scroll:GetVerticalScroll() + 8) end
  end
  drag.target = dropIndex()
  placeInsert(row.list.insert, drag.target)
end

local function dragEnd(row)
  local d = drag
  drag = nil
  row:SetScript("OnUpdate", nil)
  row.list.insert:Hide()
  row.dragging = nil
  paintRow(row)
  if not (d and d.moving) then return end
  local keys = {}
  for _, r in ipairs(d.rows) do keys[#keys + 1] = r.stop.key end
  local from, to = d.index, d.target
  if not to or to == from or to == from + 1 then return end
  local key = table.remove(keys, from)
  if to > from then to = to - 1 end
  table.insert(keys, to, key)
  local order = ns.RouteOrder(row.list.which)
  wipe(order)
  for i, k in ipairs(keys) do order[i] = k end
  redraw()
end

---------------------------------------------------------------------------
-- The list
---------------------------------------------------------------------------

local GRIP = 2 -- dot size of the drag grip

local function skipStep(list, stop)
  local items
  if not stop.kind and stop.items and #stop.items > 0 then items = table.concat(stop.items, ", ") end
  ns.RouteSkips(list.which)[stop.key] = { label = ns.StepTitle(stop), items = items, stop = not stop.kind or nil }
  redraw()
end

-- Leaving a row, or a button on it, ends its hover once the mouse is off the row.
local function rowLeave(row)
  C_Timer.After(0, function()
    if row:IsMouseOver() then return end
    row.hovered = false
    if not drag then paintRow(row) end
    if ns.HideInBags then ns.HideInBags() end
  end)
end

-- One quest under a stop: a ! mark (gold when it's in your log), its name (click to open
-- it in your quest log), what it hands in, and Track.
local function questLine(row, i)
  local l = row.quests[i]
  if l then return l end
  l = {}
  l.mark = CreateFrame("Frame", nil, row)
  l.mark:SetSize(14, 14)
  l.bang = S.Text(l.mark, 11)
  l.bang:SetPoint("CENTER", 0, 0)
  l.bang:SetText("!")
  l.line = S.QuestLine(row)
  l.track = CreateFrame("Button", nil, row)
  l.track.box = CreateFrame("Frame", nil, l.track)
  l.track.box:SetSize(12, 12)
  l.track.box:SetPoint("LEFT", 0, 0)
  l.track.tick = l.track.box:CreateTexture(nil, "OVERLAY")
  l.track.tick:SetPoint("TOPLEFT", 3, -3)
  l.track.tick:SetPoint("BOTTOMRIGHT", -3, 3)
  l.track.tick:SetColorTexture(0.106, 0.078, 0.031, 1)
  l.track.text = S.Text(l.track, 12, C.dim)
  l.track.text:SetWordWrap(false)
  l.track.text:SetPoint("LEFT", l.track.box, "RIGHT", 5, 0)
  l.track:SetScript("OnClick", function(self)
    if ns.SetQuestWatched(self.questID, not ns.QuestWatched(self.questID)) then
      if ns.window then ns.window:Redraw() end
    end
  end)
  l.track:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_TOP")
    GameTooltip:SetText(ns.QuestWatched(self.questID) and "In your quest tracker. Click to take it out."
      or "Puts this quest in your quest tracker.", 1, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  l.track:SetScript("OnLeave", function() GameTooltip:Hide() rowLeave(row) end)
  l.line:HookScript("OnLeave", function() rowLeave(row) end)
  row.quests[i] = l
  return l
end

local function paintTrack(t, on)
  S.Box(t.box, on and C.teal or C.panel, on and C.teal or C.dim)
  t.tick:SetShown(false)
  t.text:SetText(on and "Tracked" or "Track")
  t.text:SetTextColor(unpack(on and C.teal or C.dim))
end

local function trackWidth() return 12 + 5 + math.max(S.Measure("Tracked", 12), S.Measure("Track", 12)) end

local function joinNames(list) return table.concat(list, ", ") end

-- What a quest line says after its name.
local function questDetails(q, which)
  local parts = {}
  local tags = q.id and ns.QuestTags(Q.Info(q.id), true)
  if tags then parts[1] = tags end
  if which == "turnin" then
    local hands, inBank = {}, {}
    for _, it in ipairs(q.items or {}) do
      if it.bags then hands[#hands + 1] = it.name elseif it.bank then inBank[#inBank + 1] = it.name end
    end
    if #hands > 0 then parts[#parts + 1] = "hand in " .. joinNames(hands) end
    if #inBank > 0 then parts[#parts + 1] = "|cffff9f2etake " .. joinNames(inBank) .. " out of the bank first|r" end
    if #parts == (tags and 1 or 0) then parts[#parts + 1] = "ready to hand in" end
  else
    local items = q.items or {}
    if q.inLog then
      if #items > 0 then parts[#parts + 1] = "hand in " .. joinNames(items) end
    else
      parts[#parts + 1] = "not started"
      if #items > 0 then parts[#parts + 1] = "bring " .. joinNames(items) end
    end
    if q.waiting then parts[#parts + 1] = "|cffff9f2enot ready: " .. q.waiting:gsub("^%u", string.lower) .. "|r" end
  end
  return table.concat(parts, " · ")
end

local function stepRow(list, i)
  local r = list.rows[i]
  if r then return r end
  r = CreateFrame("Frame", nil, list.box)
  r.list = list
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
  r.quests = {}
  r.skip = S.Button(r, "Skip", function(self) skipStep(list, self.stop) end, 12)
  r.wp = S.Button(r, "Waypoint", function(self)
    local did = ns.ToggleStopWaypoint(self.stop)
    if did == "set" then ns.Print("Waypoint set: " .. ns.StepTitle(self.stop) .. ".") end
    if ns.window then ns.window:Redraw() end
  end, 12)
  r.wp.outlineOn = true
  r:EnableMouse(true)
  r:SetScript("OnEnter", function(self)
    if drag then return end
    self.hovered = self.draggable
    paintRow(self)
    -- Light this stop's items in your open bags and bank.
    if self.stop.itemIDs and ns.ShowInBags then ns.ShowInBags(self.stop.itemIDs) end
    if self.draggable then
      GameTooltip:SetOwner(self, "ANCHOR_TOP")
      GameTooltip:SetText("Drag to change the order.", 1, 1, 1)
      GameTooltip:Show()
    end
  end)
  r:SetScript("OnLeave", function(self)
    rowLeave(self)
    GameTooltip:Hide()
  end)
  r.skip:HookScript("OnLeave", function() rowLeave(r) end)
  r.wp:HookScript("OnLeave", function() rowLeave(r) end)
  r:SetScript("OnMouseDown", function(self, button)
    if button ~= "LeftButton" or not self.draggable then return end
    drag = { rows = self.dragRows, index = self.dragIndex, startY = cursorY() }
    self:SetScript("OnUpdate", dragUpdate)
  end)
  r:SetScript("OnMouseUp", function(self) if self.draggable then dragEnd(self) end end)
  r:SetScript("OnHide", function(self)
    if drag and drag.rows == self.dragRows then
      drag = nil
      self:SetScript("OnUpdate", nil)
      self.list.insert:Hide()
    end
  end)
  list.rows[i] = r
  return r
end

local function legLabel(list, i)
  local t = list.legs[i]
  if not t then t = S.Text(list.box, 12, C.dim) t:SetWordWrap(false) list.legs[i] = t end
  return t
end

local INTRO = {
  headout = "Numbers match the pins on your world map. Drag a stop to change the order. Skip takes a step off the route and the map; a skipped stop's items can go in the bank.",
  turnin = "Numbers match the pins on your world map. Drag a stop to change the order. Skip takes a step off the route and the map.",
}

local function getList(page, which)
  local l = lists[which]
  if l then return l end
  l = { which = which, rows = {}, legs = {}, skipRows = {} }
  l.box = CreateFrame("Frame", nil, page)
  l.title = S.Text(l.box, 14, C.gold)
  l.title:SetWordWrap(false)
  l.title:SetPoint("TOPLEFT", 12, -10)
  l.fold = S.Button(l.box, "Hide steps", function()
    ns.db.ui.stepsFolded = not ns.db.ui.stepsFolded or nil
    ns.window:Redraw()
  end, 12)
  l.fold:SetPoint("TOPRIGHT", -10, -6)
  l.title:SetPoint("RIGHT", l.fold, "LEFT", -10, 0)
  l.intro = S.Text(l.box, 12, C.dim)
  l.trackAll = S.Button(l.box, "", function(self)
    local on = not self.allOn
    local n = 0
    for _, id in ipairs(self.ids) do if ns.SetQuestWatched(id, on) then n = n + 1 end end
    ns.window:Redraw()
  end, 12)
  l.setAll = S.Button(l.box, "Set all waypoints", function()
    setAll(ns.RouteSteps(which))
    ns.window:Redraw()
  end, 12)
  l.setAll.tip = "A TomTom waypoint at every step, with the arrow pointing to the closest."
  l.removeAll = S.Button(l.box, "", function()
    local n = ns.ClearOurWaypoints()
    wipe(stepWaypoint)
    ns.Print("Removed " .. n .. (n == 1 and " waypoint." or " waypoints."))
    ns.window:Redraw()
  end, 12)
  l.removeAll.tip = "Removes every waypoint Purrge set. Your own TomTom waypoints stay."
  l.reset = S.Button(l.box, "Purrge's order", function()
    wipe(ns.RouteOrder(which))
    redraw()
  end, 12)
  l.reset.tip = "Puts the stops back in the order Purrge picks: from where you are, zone to zone."
  l.insert = l.box:CreateTexture(nil, "OVERLAY")
  l.insert:SetColorTexture(unpack(C.gold))
  l.insert:SetHeight(2)
  l.insert:Hide()
  l.empty = S.Text(l.box, 12, C.dim)
  lists[which] = l
  return l
end

local function countOurs()
  local n = 0
  for key in pairs(stepWaypoint) do
    if ns.WaypointLive(stepWaypoint[key]) then n = n + 1 else stepWaypoint[key] = nil end
  end
  return n
end

local function searchHit(stop)
  for _, q in ipairs(stop.quests or {}) do
    if ns.SearchMatch(q.name) then return true end
    for _, it in ipairs(q.items or {}) do
      if ns.SearchMatch(type(it) == "table" and it.name or it) then return true end
    end
  end
  return false
end

-- Draws the step list at y; returns the y below it. r is ns.RouteSteps(which).
local function drawList(page, y, width, which, r)
  local l = getList(page, which)
  local box = l.box
  box:SetParent(page)
  box:ClearAllPoints()
  box:SetPoint("TOPLEFT", 0, -y)
  box:SetWidth(width)
  S.Box(box, C.panel, C.line)
  for _, row in ipairs(l.rows) do row:Hide() end
  for _, t in ipairs(l.legs) do t:Hide() end
  for _, b in ipairs({ l.trackAll, l.setAll, l.removeAll, l.reset }) do b:Hide() end
  l.empty:Hide()

  local folded = ns.db.ui.stepsFolded
  local term = ns.SearchTerm and ns.SearchTerm()
  local shown = {}
  for _, leg in ipairs(r.legs) do
    for _, stop in ipairs(leg.stops) do
      if stop.kind ~= "land" and (not term or (not stop.kind and searchHit(stop))) then shown[stop] = true end
    end
  end
  local nShown = 0
  for _ in pairs(shown) do nShown = nShown + 1 end
  local noun = which == "turnin" and "Turn-in route" or "Your route"
  if term and not folded then
    l.title:SetText(noun .. " · " .. nShown .. " of " .. r.steps .. " steps match")
  else
    l.title:SetText(noun .. " · " .. r.steps .. (r.steps == 1 and " step" or " steps"))
  end
  l.fold:SetLabel(folded and "Show steps" or "Hide steps")
  if folded or r.steps == 0 then
    local h = 36
    if r.steps == 0 then
      l.empty:Show()
      l.empty:ClearAllPoints()
      l.empty:SetPoint("TOPLEFT", 12, -36)
      l.empty:SetWidth(width - 24)
      l.empty:SetText(next(ns.RouteSkips(which)) and "Every stop is skipped. Bring one back below." or "No stops on this route.")
      h = 36 + l.empty:GetStringHeight() + 10
    end
    box:SetHeight(h)
    box:Show()
    return y + h + 8
  end

  l.intro:Show()
  l.intro:ClearAllPoints()
  l.intro:SetPoint("TOPLEFT", 12, -36)
  l.intro:SetWidth(width - 24)
  l.intro:SetText(INTRO[which])
  local inner = 36 + l.intro:GetStringHeight() + 8

  -- The buttons for the whole route, flowing onto more lines as the window narrows.
  local inLog, seenQ = {}, {}
  for _, leg in ipairs(r.legs) do
    for _, stop in ipairs(leg.stops) do
      for _, q in ipairs(stop.quests or {}) do
        if q.inLog and q.id and not seenQ[q.id] then seenQ[q.id] = true inLog[#inLog + 1] = q.id end
      end
    end
  end
  local buttons = {}
  if #inLog > 0 then
    local all = true
    for _, id in ipairs(inLog) do if not ns.QuestWatched(id) then all = false break end end
    l.trackAll.ids, l.trackAll.allOn = inLog, all
    l.trackAll:SetLabel((all and "Untrack all " or "Track all ") .. #inLog)
    l.trackAll.tip = all and "Takes this route's quests out of your quest tracker."
      or "Puts every quest on this route that's in your log in your quest tracker."
    buttons[#buttons + 1] = l.trackAll
  end
  if ns.HasTomTom() then buttons[#buttons + 1] = l.setAll end
  local ours = countOurs()
  if ours > 0 then
    l.removeAll:SetLabel("Remove waypoints · " .. ours)
    buttons[#buttons + 1] = l.removeAll
  end
  if #ns.RouteOrder(which) > 0 then buttons[#buttons + 1] = l.reset end
  if #buttons > 0 then
    inner = inner + S.Flow(buttons, box, width - 12, 12, inner, 4) + 10
  end

  local chipW = math.max(S.Measure(tostring(r.steps), 12) + 12, 24)
  local skipW = S.Measure("Skip", 12) + 20
  local wpW = math.max(S.Measure("Waypoint", 12), S.Measure("Waypoint set", 12)) + 20
  local tomtom = ns.HasTomTom()
  local rightW = skipW + (tomtom and (wpW + 4) or 0)
  local textX = 10 + chipW + 10
  local rowW = width - 24
  local textW = rowW - textX - rightW - 10
  local trackW = trackWidth()

  local dragRows = {}
  local n, nl, legs = 0, 0, 0
  for _, leg in ipairs(r.legs) do
    for _, stop in ipairs(leg.stops) do if shown[stop] then legs = legs + 1 break end end
  end
  for _, leg in ipairs(r.legs) do
    local any = false
    for _, stop in ipairs(leg.stops) do if shown[stop] then any = true break end end
    if any and legs > 1 then
      nl = nl + 1
      local t = legLabel(l, nl)
      t:ClearAllPoints()
      t:SetPoint("TOPLEFT", 12, -(inner + 2))
      t:SetWidth(width - 24)
      t:SetText(leg.continent)
      t:Show()
      inner = inner + 20
    end
    for _, stop in ipairs(leg.stops) do
      if shown[stop] then
        n = n + 1
        local row = stepRow(l, n)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 12, -inner)
        row:SetWidth(rowW)
        row.stop = stop
        paintRow(row)
        local travel = stop.kind ~= nil
        row.draggable = not travel and not term
        for _, t in ipairs(row.grip) do t:SetShown(row.draggable) end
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
        -- One line per quest.
        for _, ql in ipairs(row.quests) do ql.mark:Hide() ql.line:Hide() ql.track:Hide() end
        for qi, q in ipairs(stop.quests or {}) do
          local ql = questLine(row, qi)
          local qy = h + 6
          ql.mark:ClearAllPoints()
          ql.mark:SetPoint("TOPLEFT", textX, -(qy - 1))
          if q.inLog then
            S.Box(ql.mark, C.gold, C.gold)
            ql.bang:SetTextColor(0.106, 0.078, 0.031, 1)
          else
            S.Box(ql.mark, C.panel, C.dim)
            ql.bang:SetTextColor(unpack(C.dim))
          end
          ql.mark:Show()
          local canTrack = q.inLog and q.id
          local lineW = textW - 20 - (canTrack and (trackW + 8) or 0)
          ql.line:ClearAllPoints()
          ql.line:SetPoint("TOPLEFT", textX + 20, -qy)
          local lh = ql.line:Set(q.id, q.name, questDetails(q, which), q.inLog and q.id and true or false, lineW)
          if canTrack then
            ql.track.questID = q.id
            paintTrack(ql.track, ns.QuestWatched(q.id))
            ql.track:SetSize(trackW, 14)
            ql.track:ClearAllPoints()
            ql.track:SetPoint("TOPLEFT", textX + textW - trackW, -(qy - 1))
            ql.track:Show()
          else
            ql.track:Hide()
          end
          h = qy + math.max(lh, 14)
        end
        h = math.max(h + 8, 32)
        row.skip.stop = stop
        row.skip:SetWidth(skipW)
        row.skip.tip = travel and "Ride this stretch instead. The route won't add another flight here."
          or (which == "headout" and "Takes this stop off the route and the map. Its items move to the ones that could go in the bank."
            or "Takes this stop off the route and the map.")
        row.skip:ClearAllPoints()
        row.skip:SetPoint("TOPRIGHT", 0, -4)
        row.wp.stop = stop
        if tomtom then
          local set = ns.StopWaypoint(stop) ~= nil
          row.wp:SetLabel(set and "Waypoint set" or "Waypoint")
          row.wp:SetWidth(wpW)
          row.wp:SetOn(set, C.teal)
          row.wp.tip = set and "Click to remove this waypoint." or "A TomTom waypoint here. Click again to remove it."
          row.wp:ClearAllPoints()
          row.wp:SetPoint("TOPRIGHT", row.skip, "TOPLEFT", -4, 0)
          row.wp:Show()
        else
          row.wp:Hide()
        end
        row:SetHeight(h)
        row:Show()
        if row.draggable then
          dragRows[#dragRows + 1] = row
          row.dragIndex = #dragRows
        end
        inner = inner + h
      end
    end
  end
  for _, row in ipairs(dragRows) do row.dragRows = dragRows end
  if term and n == 0 then
    l.empty:Show()
    l.empty:ClearAllPoints()
    l.empty:SetPoint("TOPLEFT", 12, -inner)
    l.empty:SetWidth(width - 24)
    l.empty:SetText("No stop matches \"" .. term .. "\".")
    inner = inner + l.empty:GetStringHeight() + 6
  end
  inner = inner + 6
  box:SetHeight(inner)
  box:Show()
  return y + inner + 8
end

-- Skipped steps, with Bring back.
local function drawSkips(page, y, width, which, r)
  local l = getList(page, which)
  local skips = ns.RouteSkips(which)
  -- A skipped stop that's no longer on the route at all (its place unpicked, its quest
  -- handed in) is forgotten.
  local live = r.allKeys or {}
  for key, s in pairs(skips) do
    if s.stop and not live[key] then skips[key] = nil end
  end
  local keys = {}
  for key in pairs(skips) do keys[#keys + 1] = key end
  if not l.skipBox then
    local b = CreateFrame("Frame", nil, page)
    b.title = S.Text(b, 14, C.grey)
    b.title:SetWordWrap(false)
    b.title:SetPoint("TOPLEFT", 12, -10)
    b.all = S.Button(b, "Bring all back", function()
      wipe(ns.RouteSkips(which))
      redraw()
    end, 12)
    b.all:SetPoint("TOPRIGHT", -10, -6)
    b.title:SetPoint("RIGHT", b.all, "LEFT", -10, 0)
    l.skipBox = b
  end
  local box = l.skipBox
  for _, row in ipairs(l.skipRows) do row:Hide() end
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
    local row = l.skipRows[i]
    if not row then
      row = CreateFrame("Frame", nil, box)
      row.line = row:CreateTexture(nil, "ARTWORK")
      row.line:SetColorTexture(unpack(C.line))
      row.line:SetPoint("TOPLEFT")
      row.line:SetPoint("TOPRIGHT")
      row.line:SetHeight(1)
      row.back = S.Button(row, "Bring back", function(self)
        ns.RouteSkips(which)[self.key] = nil
        redraw()
      end, 12)
      row.back:SetPoint("TOPRIGHT", 0, -6)
      row.text = S.Text(row, 12, C.dim)
      row.text:SetPoint("TOPLEFT", 0, -8)
      l.skipRows[i] = row
    end
    row.back.key = key
    row.back:SetWidth(backW)
    local s = skips[key]
    row.text:SetWidth(width - 24 - backW - 10)
    row.text:SetText(ns.Hi(s.label) .. (s.items and ("|n|cff9d978a" .. s.items .. "|r") or ""))
    local h = math.max(row.text:GetStringHeight(), 18) + 14
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 12, -inner)
    row:SetSize(width - 24, h)
    row:Show()
    inner = inner + h
  end
  box:SetHeight(inner + 6)
  box:Show()
  return y + inner + 6 + 8
end

-- The step list and the skipped steps for a route, at y. Returns the y below, and the
-- route it drew (so the page can use its step numbers).
function ns.DrawRouteSteps(page, y, width, which, r)
  r = r or ns.RouteSteps(which)
  y = drawList(page, y, width, which, r)
  y = drawSkips(page, y, width, which, r)
  return y, r
end

function ns.HideRouteSteps(which)
  local l = lists[which]
  if not l then return end
  l.box:Hide()
  if l.skipBox then l.skipBox:Hide() end
end
