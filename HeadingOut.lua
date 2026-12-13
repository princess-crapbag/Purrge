-- Heading out tab: pick every place you're going; see what to bring, what to take out of the
-- bank first, what's on the way, and which quest items can stay in the bank.

local _, ns = ...
local S = ns.Style
local C = S.colors
local Q = ns.Quests

local tab = { label = "Heading out" }
ns.AddTab(tab)

-- Quest items this character holds that a quest still wants: { id, v, holding, places = {area=true}, quests = {...}, active }
function ns.PendingQuestItems()
  local out = {}
  for itemID, holding in pairs(ns.Holdings()) do
    local v = ns.Verdict(itemID, holding)
    if v and v.live and v.rels then
      local e = { id = itemID, v = v, holding = holding, places = {}, quests = {}, placeList = {} }
      for _, r in ipairs(v.rels) do
        local st = Q.Status(r.q)
        if st == "log" or st == "open" then
          e.quests[#e.quests + 1] = r
          if st == "log" then e.active = true end
          for _, area in ipairs(Q.Places(r.q)) do
            if not e.places[area] then
              e.places[area] = true
              e.placeList[#e.placeList + 1] = area
            end
          end
        end
      end
      if #e.quests > 0 then out[#out + 1] = e end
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

local chips, rows, sections = {}, {}, {}

local function chip(page, i)
  local b = chips[i]
  if not b then
    b = S.Button(page, "", function(self)
      local set = chosen()
      set[self.area] = (not set[self.area]) or nil
      ns.window:Redraw()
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
local function addRow(parent, y, width, e)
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
    rows[rowCount] = r
  end
  r:SetParent(parent)
  r:ClearAllPoints()
  r:SetPoint("TOPLEFT", 12, -y)
  r:SetWidth(width)
  r.name:SetText(ns.Hi(e.v.item.name) .. (e.v.count > 1 and ("  ×" .. e.v.count) or ""))
  r.name:SetTextColor(unpack(S.QualityColor(e.v.item.quality)))
  if e.holding.bags then
    r.tag:SetText(e.holding.bank and "bags + bank" or "in bags")
    r.tag:SetTextColor(unpack(C.teal))
  else
    r.tag:SetText("in bank")
    r.tag:SetTextColor(unpack(C.orange))
  end
  -- One line per quest; the ones in your log open it when clicked.
  for _, l in ipairs(r.qlines) do l:Hide() end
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
      qy = qy + line:Set(rel.q.id, rel.q.name, (inLog and "in your log" or "not started") .. " · " .. placeText(rel.q), inLog, width) + 6
    end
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
  -- Forget picks that no longer have anything.
  for area in pairs(set) do if not count[area] then set[area] = nil end end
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

  local buttons = {}
  for i, area in ipairs(places) do
    local b = chip(page, i)
    b.area = area
    b.dashed = not active[area]
    b:SetLabel(Q.ZoneName(area) .. "  " .. count[area] .. (near[area] and "  · on the way" or ""))
    b.textColor = near[area] and C.teal or nil
    b:SetOn(set[area] == true)
    buttons[#buttons + 1] = b
  end
  for i = #places + 1, #chips do chips[i]:Hide() end
  y = y + S.Flow(buttons, page, width, 0, y, 4) + 14

  for _, s in ipairs(sections) do s:Hide() end
  for _, r in ipairs(rows) do r:Hide() end
  if not next(set) then
    return y + 8
  end

  local bring, grab, onWay, canBank = {}, {}, {}, {}
  local searching = ns.SearchTerm() ~= nil
  for _, e in ipairs(items) do
    if searching and not ns.SearchItem(e.id, e.v) then
      -- Not shown while searching; the buttons move only what's shown.
    else
    local here, nearby = false, false
    for _, area in ipairs(e.placeList) do
      if set[area] then here = true elseif near[area] then nearby = true end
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
      action = "Put these in the bank", where = "bags" },
  }
  for i, d in ipairs(defs) do
    local s = section(page, i)
    s:ClearAllPoints()
    s:SetPoint("TOPLEFT", 0, -y)
    s:SetWidth(width)
    S.Box(s, C.panel, C.line)
    s.title:SetText(d.title .. " · " .. #d.list)
    s.title:SetTextColor(unpack(d.color))
    s.action:Hide()
    s.title:ClearAllPoints()
    s.title:SetPoint("TOPLEFT", 12, -10)
    if d.action and #d.list > 0 then
      s.title:SetPoint("RIGHT", s.action, "LEFT", -10, 0)
    else
      s.title:SetPoint("RIGHT", s, "RIGHT", -12, 0)
    end
    if d.action and #d.list > 0 then
      s.action:SetLabel(ns.bankOpen and d.action or "Open your bank to move these")
      s.action:SetEnabled(ns.bankOpen == true)
      local list, where = d.list, d.where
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
        inner = inner + addRow(s, inner, width - 24, e)
      end
      inner = inner + 6
    end
    s:SetHeight(inner)
    s:Show()
    y = y + inner + 8
  end
  return y + 4
end
