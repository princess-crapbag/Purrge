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
function ns.RouteSwitch(page, which, width)
  local ready = ns.ReadyQuests and select(1, ns.ReadyQuests()) or {}
  return S.SubTabs(page, { { "headout", "Your trip" }, { "turnin", "Turn-ins · " .. #ready .. " ready" } }, which, width, function(w)
    local i = tabIndex(TAB[w])
    if i and ns.window then ns.window:SelectTab(i) end
  end)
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
  for _, t in ipairs(r.grip) do t:SetShown(r.draggable and r.hovered or false) end
  if lit then S.Box(r, C.hover, C.accent)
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
    S.Box(row, C.hover, C.accent)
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
local MEDIA = "Interface\\AddOns\\Purrge\\Media\\"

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
-- it in your quest log), what it turns in, and Track.
local function questLine(row, i)
  local l = row.quests[i]
  if l then return l end
  l = {}
  l.mark = row:CreateTexture(nil, "OVERLAY")
  l.mark:SetSize(13, 13)
  l.line = S.QuestLine(row)
  l.track = CreateFrame("Button", nil, row)
  l.track.box = CreateFrame("Frame", nil, l.track)
  l.track.box:SetSize(14, 14)
  l.track.box:SetPoint("LEFT", 0, 0)
  l.track.tick = l.track.box:CreateTexture(nil, "OVERLAY")
  l.track.tick:SetPoint("CENTER")
  l.track.tick:SetSize(10, 10)
  l.track.tick:SetTexture(MEDIA .. "Check")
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
  S.Box(t.box, on and C.accentFill or C.panel, on and C.accent or C.border)
  t.tick:SetShown(on and true or false)
  t.tick:SetVertexColor(unpack(C.accent))
  t.text:SetText(on and "Tracked" or "Track")
  t.text:SetTextColor(unpack(on and C.text or C.dim))
end

local function trackWidth() return 14 + 5 + math.max(S.Measure("Tracked", 12), S.Measure("Track", 12)) end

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
    if #hands > 0 then parts[#parts + 1] = "turn in " .. joinNames(hands) end
    if #inBank > 0 then parts[#parts + 1] = S.Paint("take " .. joinNames(inBank) .. " out of the bank first", C.orange) end
    if #parts == (tags and 1 or 0) then parts[#parts + 1] = "ready to turn in" end
  else
    local items = q.items or {}
    if q.inLog then
      if #items > 0 then parts[#parts + 1] = "turn in " .. joinNames(items) end
    else
      parts[#parts + 1] = "not started"
      if #items > 0 then parts[#parts + 1] = "bring " .. joinNames(items) end
    end
    if q.waiting then parts[#parts + 1] = S.Paint("not ready: " .. q.waiting:gsub("^%u", string.lower), C.orange) end
  end
  return table.concat(parts, " · ")
end

local function stepRow(list, i)
  local r = list.rows[i]
  if r then return r end
  r = CreateFrame("Frame", nil, list.box)
  r.list = list
  -- The step you're on has the accent's edge at its left.
  r.edge = r:CreateTexture(nil, "ARTWORK")
  r.edge:SetPoint("TOPLEFT")
  r.edge:SetPoint("BOTTOMLEFT")
  S.ThinW(r.edge, 2)
  r.chip = CreateFrame("Frame", nil, r)
  r.num = S.Text(r.chip, 12)
  r.num:SetPoint("CENTER", 0, 0)
  r.num:SetWordWrap(false)
  r.grip = {}
  for k = 1, 6 do
    local t = r:CreateTexture(nil, "ARTWORK")
    t:SetColorTexture(unpack(C.dim))
    t:SetSize(GRIP, GRIP)
    t:SetPoint("TOPLEFT", 4 + ((k - 1) % 2) * 4, -(11 + math.floor((k - 1) / 2) * 4))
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
  r.wp.onText = C.accent
  r.skip.bare = true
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
  if not t then t = S.Section(list.box) list.legs[i] = t end
  return t
end

local HINT = "Drag a stop to reorder. Numbers match your map pins."

local function getList(page, which)
  local l = lists[which]
  if l then return l end
  l = { which = which, rows = {}, legs = {}, skipRows = {} }
  l.box = CreateFrame("Frame", nil, page)
  l.title = S.Text(l.box, 14)
  l.title:SetWordWrap(false)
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
  l.over = CreateFrame("Frame", nil, l.box) -- above the rows, which would hide the line
  l.over:SetAllPoints()
  l.over:SetFrameLevel(l.box:GetFrameLevel() + 20)
  l.insert = l.over:CreateTexture(nil, "OVERLAY")
  S.OnAccent(function() l.insert:SetColorTexture(unpack(C.accent)) end)
  S.ThinH(l.insert, 2)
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

-- The quests under a stop, in the order they're drawn: the ones in your log, then the rest.
-- Three or more you haven't started that need the same items share one line ("Imperial
-- Plate, 7 quests"), which opens on a click: { q = quest } or { group = {...}, key, name }.
local openGroups = {}

-- The words every name starts with: "Imperial Plate" for Imperial Plate Belt, Boots, Helm.
local function sharedWords(quests)
  local words
  for _, q in ipairs(quests) do
    local w = {}
    for word in q.name:gmatch("%S+") do w[#w + 1] = word end
    if not words then words = w
    else
      local n = 0
      while n < math.min(#words, #w) and words[n + 1] == w[n + 1] do n = n + 1 end
      for k = #words, n + 1, -1 do words[k] = nil end
    end
  end
  return #words > 0 and table.concat(words, " ") or nil
end

local function questRows(stop)
  local out, byItems, order = {}, {}, {}
  for _, q in ipairs(stop.quests or {}) do
    if q.inLog ~= false then
      out[#out + 1] = { q = q }
    else
      local need = joinNames(q.items or {})
      if not byItems[need] then byItems[need] = {} order[#order + 1] = need end
      table.insert(byItems[need], q)
    end
  end
  for _, need in ipairs(order) do
    if #byItems[need] < 3 then for _, q in ipairs(byItems[need]) do out[#out + 1] = { q = q } end end
  end
  for _, need in ipairs(order) do
    local g = byItems[need]
    if #g >= 3 then
      local key, shared = stop.key .. "|" .. need, sharedWords(g)
      -- A search that finds one of them by its own name shows them all.
      local open = openGroups[key]
      if ns.SearchTerm and ns.SearchTerm() then
        for _, q in ipairs(g) do if ns.SearchMatch(q.name) then open = true end end
      end
      out[#out + 1] = { group = g, key = key, open = open, name = (shared and (shared .. ", ") or "") .. #g .. " quests",
        details = "not started" .. (need ~= "" and (" · bring " .. need) or "") }
      if open then for _, q in ipairs(g) do out[#out + 1] = { q = q, inside = true } end end
    end
  end
  return out
end

-- Draws the step list at y; returns the y below it. r is ns.RouteSteps(which).
local function drawList(page, y, width, which, r)
  local l = getList(page, which)
  local box = l.box
  box:SetParent(page)
  box:ClearAllPoints()
  box:SetPoint("TOPLEFT", 0, -y)
  box:SetWidth(width)
  for _, row in ipairs(l.rows) do row:Hide() end
  for _, t in ipairs(l.legs) do t:Hide() end
  for _, b in ipairs({ l.trackAll, l.setAll, l.removeAll, l.reset }) do b:Hide() end
  if box.clearRouteButton then box.clearRouteButton:Hide() end
  l.empty:Hide()
  l.intro:Hide()

  local term = ns.SearchTerm and ns.SearchTerm()
  local shown, first = {}, nil
  local nShown, stops, rides = 0, 0, 0
  for _, leg in ipairs(r.legs) do
    for _, stop in ipairs(leg.stops) do
      if stop.kind ~= "land" then
        first = first or stop
        if stop.kind then rides = rides + 1 else stops = stops + 1 end
        if not term or (not stop.kind and searchHit(stop)) then shown[stop] = true nShown = nShown + 1 end
      end
    end
  end
  local noun = which == "turnin" and "Turn-in route" or "Your route"
  if term then
    l.title:SetText(noun .. " · " .. nShown .. " of " .. r.steps .. " steps match")
  else
    l.title:SetText(noun .. " · " .. stops .. (stops == 1 and " stop" or " stops")
      .. (rides > 0 and (", " .. rides .. (rides == 1 and " ride" or " rides")) or ""))
  end
  l.title:ClearAllPoints()
  l.title:SetPoint("TOPLEFT", 0, -3)
  local map = ns.RouteMapSwitch(box, which)
  map:SetShown(r.steps > 0)
  map:ClearAllPoints()
  map:SetPoint("TOPRIGHT", 0, 0)
  l.title:SetPoint("RIGHT", map, "LEFT", -10, 0)
  local inner = 28

  local clear = ns.ClearRouteButton(box, which)
  if r.steps == 0 then
    l.empty:Show()
    l.empty:ClearAllPoints()
    l.empty:SetPoint("TOPLEFT", 0, -inner)
    l.empty:SetWidth(width)
    l.empty:SetText(next(ns.RouteSkips(which)) and "Every stop is skipped. Bring one back below." or "No stops on this route.")
    inner = inner + l.empty:GetStringHeight() + 8
    if clear then inner = inner + S.Flow({ clear }, box, width, 0, inner, 4) + 8 end
    box:SetHeight(inner)
    box:Show()
    return y + inner + 4
  end

  -- The buttons for the whole route: beside the hint when they fit, else under it.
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
  if clear then buttons[#buttons + 1] = clear end
  local buttonsW = -4
  for _, b in ipairs(buttons) do buttonsW = buttonsW + b:GetWidth() + 4 end
  local hintW = S.Measure(HINT, 12)
  l.intro:Show()
  l.intro:ClearAllPoints()
  l.intro:SetWidth(width)
  l.intro:SetText(HINT)
  if hintW + 16 + buttonsW <= width then
    l.intro:SetPoint("TOPLEFT", 0, -(inner + 6))
    S.Flow(buttons, box, width, width - math.max(buttonsW, 0), inner, 4)
    inner = inner + 25 + 10
  else
    l.intro:SetPoint("TOPLEFT", 0, -inner)
    inner = inner + l.intro:GetStringHeight() + 6
    if #buttons > 0 then inner = inner + S.Flow(buttons, box, width, 0, inner, 4) + 10 end
  end

  local chipW = math.max(S.Measure(tostring(r.steps), 12) + 12, 22)
  local skipW = S.Measure("Skip", 12) + 20
  local wpW = math.max(S.Measure("Waypoint", 12), S.Measure("Waypoint set", 12)) + 20
  local tomtom = ns.HasTomTom()
  local EDGE = 6 -- the room at a row's right
  local rightW = EDGE + skipW + (tomtom and (wpW + 4) or 0)
  local chipX = 14
  local textX = chipX + chipW + 10
  local textW = width - textX - rightW - 10
  local trackW = trackWidth()

  local dragRows = {}
  local n, nl, legs = 0, 0, 0
  for _, leg in ipairs(r.legs) do
    for _, stop in ipairs(leg.stops) do if shown[stop] then legs = legs + 1 break end end
  end
  local function heading(leg)
    nl = nl + 1
    local t = legLabel(l, nl)
    t:ClearAllPoints()
    t:SetPoint("TOPLEFT", 0, -(inner + (n > 0 and 10 or 0)))
    t:SetWidth(width)
    t:SetText(leg.continent:upper())
    t:Show()
    inner = inner + (n > 0 and 10 or 0) + 19
  end
  for _, leg in ipairs(r.legs) do
    -- A continent's name comes after the boat that takes you there.
    local crossAt = 0
    for i, stop in ipairs(leg.stops) do if stop.kind == "cross" then crossAt = i end end
    local due = legs > 1
    for i, stop in ipairs(leg.stops) do
      if shown[stop] then
        if due and i > crossAt then heading(leg) due = false end
        n = n + 1
        local row = stepRow(l, n)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -inner)
        row:SetWidth(width)
        row.stop = stop
        local travel = stop.kind ~= nil
        row.draggable = not travel and not term
        S.Stripe(row, n)
        paintRow(row)
        local isNext = stop == first and not term
        row.edge:SetColorTexture(unpack(C.accent))
        row.edge:SetShown(isNext)
        row.chip:ClearAllPoints()
        row.chip:SetPoint("TOPLEFT", chipX, -7)
        row.chip:SetSize(chipW, 18)
        -- A ride is an outlined number, a stop a solid one.
        S.Box(row.chip, travel and C.menu or C.accent, travel and C.teal or C.accent)
        row.num:SetTextColor(unpack(travel and C.teal or C.onAccent))
        row.num:SetText(tostring(stop.step))
        local title = ns.StepTitle(stop)
        if stop.who and stop.x and not travel then
          title = title .. S.Paint("   " .. math.floor(stop.x + 0.5) .. ", " .. math.floor(stop.y + 0.5), C.dim)
        end
        if isNext then title = title .. S.Paint("   Next", C.accent) end
        row.title:ClearAllPoints()
        row.title:SetPoint("TOPLEFT", textX, -9)
        row.title:SetWidth(textW)
        row.title:SetTextColor(unpack(travel and C.grey or C.text))
        row.title:SetText(title)
        local h = 9 + row.title:GetStringHeight()
        -- One line per quest, under the buttons, so it can use the whole width.
        for _, ql in ipairs(row.quests) do ql.mark:Hide() ql.line:Hide() ql.track:Hide() end
        for qi, item in ipairs(travel and {} or questRows(stop)) do
          local q, ql = item.q, questLine(row, qi)
          local qy = math.max(h + 6, 33)
          local x = textX + (item.inside and 16 or 0)
          ql.mark:ClearAllPoints()
          ql.mark:SetPoint("TOPLEFT", x, -qy)
          ql.line.onToggle = nil
          local lh
          if item.group then
            ql.mark:SetTexture(MEDIA .. "Chevron")
            ql.mark:SetRotation(item.open and 0 or math.pi / 2)
            ql.mark:SetVertexColor(unpack(C.grey))
            ql.line.onToggle = function()
              openGroups[item.key] = not item.open or nil
              ns.window:Redraw()
            end
            lh = ql.line:Set(nil, item.name, item.details, false, width - x - 20 - EDGE)
            ql.track:Hide()
          else
            ql.mark:SetTexture(MEDIA .. "Mark-bang")
            ql.mark:SetRotation(0)
            ql.mark:SetVertexColor(unpack(q.inLog and C.quest or C.dim))
            local canTrack = q.inLog and q.id
            local lineW = width - x - 20 - EDGE - (canTrack and (trackW + 14) or 0)
            lh = ql.line:Set(q.id, q.name, questDetails(q, which), q.inLog and q.id and true or false, lineW)
            if canTrack then
              ql.track.questID = q.id
              paintTrack(ql.track, ns.QuestWatched(q.id))
              ql.track:SetSize(trackW, 14)
              ql.track:ClearAllPoints()
              ql.track:SetPoint("TOPRIGHT", -EDGE - 6, -qy)
              ql.track:Show()
            else
              ql.track:Hide()
            end
          end
          ql.mark:Show()
          ql.line:ClearAllPoints()
          ql.line:SetPoint("TOPLEFT", x + 20, -qy)
          h = qy + math.max(lh, 14)
        end
        h = math.max(h + 9, 32)
        row.skip.stop = stop
        row.skip:SetWidth(skipW)
        row.skip.tip = travel and "Ride this stretch instead. The route won't add another flight here."
          or (which == "headout" and "Takes this stop off the route and the map. Its items move to the ones that could go in the bank."
            or "Takes this stop off the route and the map.")
        row.skip:Paint()
        row.skip:ClearAllPoints()
        row.skip:SetPoint("TOPRIGHT", -EDGE, -4)
        row.wp.stop = stop
        if tomtom then
          local set = ns.StopWaypoint(stop) ~= nil
          row.wp:SetLabel(set and "Waypoint set" or "Waypoint")
          row.wp:SetWidth(wpW)
          row.wp:SetOn(set)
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
    l.empty:SetPoint("TOPLEFT", 0, -inner)
    l.empty:SetWidth(width)
    l.empty:SetText("No stop matches \"" .. term .. "\".")
    inner = inner + l.empty:GetStringHeight() + 6
  end
  box:SetHeight(inner)
  box:Show()
  return y + inner + 14
end

---------------------------------------------------------------------------
-- What you skipped: a title with a count, folded until you open it, and a line for each
-- with Bring back. Shared by skipped steps and skipped quests.
-- list: { { text, items, back = function }, ... }. Returns the y below it.
---------------------------------------------------------------------------

function ns.DrawSkipList(page, y, width, title, list, backAll, forceOpen)
  page.skipLists = page.skipLists or {}
  local box = page.skipLists[title]
  if #list == 0 then
    if box then box:Hide() end
    return y
  end
  if not box then
    box = CreateFrame("Frame", nil, page)
    box.title = S.Text(box, 13, C.grey)
    box.title:SetWordWrap(false)
    box.title:SetPoint("TOPLEFT", 0, -6)
    box.all = S.Button(box, "Bring all back", function(self) self.run() end, 12)
    box.all:SetPoint("TOPRIGHT")
    box.fold = S.Button(box, "", function()
      box.open = not box.open
      ns.window:Redraw()
    end, 12)
    box.fold.bare = true
    box.fold:SetPoint("RIGHT", box.all, "LEFT", -4, 0)
    box.title:SetPoint("RIGHT", box.fold, "LEFT", -10, 0)
    box.rows = {}
    page.skipLists[title] = box
  end
  local open = box.open or forceOpen
  box.all.run = backAll
  box.fold:SetLabel(open and "Hide" or "Show")
  box.fold:Paint()
  box.fold:SetShown(not forceOpen)
  box:ClearAllPoints()
  box:SetPoint("TOPLEFT", 0, -y)
  box:SetWidth(width)
  box.title:SetText(title .. " · " .. #list)
  for _, row in ipairs(box.rows) do row:Hide() end
  local backW = S.Measure("Bring back", 12) + 20
  local inner = 31
  for i, e in ipairs(open and list or {}) do
    local row = box.rows[i]
    if not row then
      row = CreateFrame("Frame", nil, box)
      row.back = S.Button(row, "Bring back", function(self) self.run() end, 12)
      row.back:SetPoint("TOPRIGHT", -6, -4)
      row.text = S.Text(row, 12, C.grey)
      box.rows[i] = row
    end
    S.Stripe(row, i)
    row.back.run = e.back
    row.back:SetWidth(backW)
    row.text:SetWidth(width - 8 - backW - 6 - 10)
    row.text:SetText(ns.Hi(e.text) .. (e.items and e.items ~= "" and S.Paint("|n" .. e.items, C.dim) or ""))
    local h = math.max(row.text:GetStringHeight() + 14, 33)
    row.text:ClearAllPoints()
    row.text:SetPoint("TOPLEFT", 8, -(h - row.text:GetStringHeight()) / 2)
    row:ClearAllPoints()
    row:SetPoint("TOPLEFT", 0, -inner)
    row:SetSize(width, h)
    row:Show()
    inner = inner + h
  end
  box:SetHeight(inner)
  box:Show()
  return y + inner + 8
end

-- Skipped steps, with Bring back.
local function drawSkips(page, y, width, which, r)
  local skips = ns.RouteSkips(which)
  -- A skipped stop that's no longer on the route at all (its place unpicked, its quest
  -- turned in) is forgotten.
  local live = r.allKeys or {}
  for key, s in pairs(skips) do
    if s.stop and not live[key] then skips[key] = nil end
  end
  local list = {}
  for key, s in pairs(skips) do
    list[#list + 1] = { text = s.label, items = s.items, back = function() ns.RouteSkips(which)[key] = nil redraw() end }
  end
  table.sort(list, function(a, b) return a.text < b.text end)
  return ns.DrawSkipList(page, y, width, "Skipped steps", list, function()
    wipe(ns.RouteSkips(which))
    redraw()
  end, r.steps == 0)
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
  local page = l.box:GetParent()
  local skips = page and page.skipLists and page.skipLists["Skipped steps"]
  if skips then skips:Hide() end
end
