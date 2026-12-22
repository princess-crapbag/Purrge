-- For a quest: tie an item to the quest you need it for, when the item itself doesn't say
-- (cloth, rocket fuel). Per character. Heading out brings it for that quest's places only,
-- and the tag ends when you turn the quest in or drop it.

local _, ns = ...
local S = ns.Style
local C = S.colors
local Q = ns.Quests
local D = ns.Data

---------------------------------------------------------------------------
-- The tags: { [itemID] = { id = questID, name, area } }
---------------------------------------------------------------------------

local function tags()
  ns.db.ui.forQuest = ns.db.ui.forQuest or {}
  local all = ns.db.ui.forQuest
  local mine = all[ns.CharName()] or {}
  all[ns.CharName()] = mine
  return mine
end

-- An area from the name your quest log files a quest under ("Blackrock Depths").
local areaByName
local function areaNamed(name)
  if not name then return nil end
  if not areaByName then
    areaByName = {}
    for _, list in ipairs({ D.uiMap, D.zoneName, D.dungeons }) do
      for area in pairs(list) do
        local id = Q.NormalizeArea(area)
        if id then areaByName[Q.ZoneName(id):lower()] = id end
      end
    end
  end
  return areaByName[name:lower()]
end

-- The quest an item is tagged for, shaped like the ones from Q.ForItem, or nil:
-- { q, how, tagged = true, places }. A tag whose quest is finished is dropped here.
function ns.QuestFor(itemID)
  if not (itemID and ns.db) then return nil end
  local t = tags()[itemID]
  if not t then return nil end
  local rels = Q.ForItem(itemID)
  -- Some quests come in several versions: follow the one you took.
  if not Q.InLog(t.id) then
    for _, r in ipairs(rels) do
      if r.q.name == t.name and Q.InLog(r.q.id) then t.id = r.q.id break end
    end
  end
  -- Forever's newest quests aren't in QuestieDB; the quest log's own words will do.
  local q = Q.Info(t.id) or { id = t.id, name = t.name, reqLevel = 0, level = 0, zone = t.area }
  local st = Q.Status(q)
  if st == "done" or st == "closed" then
    tags()[itemID] = nil
    return nil
  end
  local how = "tagged"
  for _, r in ipairs(rels) do if r.q.id == t.id then how = r.how end end
  -- You need it where the quest is done, not only where it's turned in.
  local places = Q.Ready(t.id) and Q.PlacesNow(q) or Q.Places(q)
  if #places == 0 and t.area then places = { t.area } end
  return { q = q, how = how, tagged = true, places = places }
end

function ns.SetQuestFor(itemID, questID, name, area)
  tags()[itemID] = questID and { id = questID, name = name, area = area } or nil
  ns.ClearVerdicts()
  ns.UpdateCategories(true)
  ns.Refresh()
end

-- A quest left your log, turned in or dropped: its tags end.
function ns.EndQuestFor(questID)
  if not (questID and ns.db) then return end
  for itemID, t in pairs(tags()) do
    if t.id == questID then tags()[itemID] = nil end
  end
end

---------------------------------------------------------------------------
-- The quests to pick from
---------------------------------------------------------------------------

-- Your quest log: { {title, quests = { {id, name, area}, ... }}, ... }, as the log groups it.
local function logGroups()
  local groups, group = {}, nil
  local n = C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0
  for i = 1, n do
    local info = C_QuestLog.GetInfo(i)
    if info and info.isHeader then
      group = { title = info.title or "Other", quests = {} }
      groups[#groups + 1] = group
    elseif info and info.questID and info.questID > 0 and not info.isHidden then
      if not group then group = { title = "Other", quests = {} } groups[1] = group end
      local q = Q.Info(info.questID)
      group.quests[#group.quests + 1] = { id = info.questID, name = q and q.name or info.title or "Quest " .. info.questID,
        area = areaNamed(group.title) }
    end
  end
  return groups
end

-- Quests Purrge knows use the item that you could still do, the ones in your log first.
local function knownQuests(itemID)
  local out, at = {}, {}
  for _, r in ipairs(Q.ForItem(itemID)) do
    local st = Q.Status(r.q)
    if st == "log" or st == "open" then
      local e = { id = r.q.id, name = r.q.name, inLog = st == "log", area = Q.Places(r.q)[1] }
      local i = at[e.name]
      if not i then
        out[#out + 1] = e
        at[e.name] = #out
      elseif e.inLog and not out[i].inLog then
        out[i] = e
      end
    end
  end
  table.sort(out, function(a, b)
    if a.inLog ~= b.inLog then return a.inLog end
    return a.name < b.name
  end)
  return out
end

---------------------------------------------------------------------------
-- The picker: a search box over a scrolling list
---------------------------------------------------------------------------

local ROW_H, HEAD_H, PAD, MAX_LIST, KNOWN_SHORT = 22, 24, 6, 308, 4
local picker, catcher
local showAllKnown = false

local function matches(text, term)
  return term == "" or (text ~= nil and text:lower():find(term, 1, true) ~= nil)
end

local function known_label(e)
  return e.name .. " · " .. (e.inLog and "in your log" or e.area and Q.ZoneName(e.area) or "not started")
end

-- What to list: { head = text } or { quest = entry, label } or { more = count }.
local function listing(term)
  local out = {}
  local found = {}
  for _, e in ipairs(picker.known) do if matches(known_label(e), term) then found[#found + 1] = e end end
  if #found > 0 then
    out[#out + 1] = { head = "Purrge knows these use it · " .. #found }
    local limit = (showAllKnown or term ~= "" or #found <= KNOWN_SHORT + 1) and #found or KNOWN_SHORT
    for i = 1, limit do out[#out + 1] = { quest = found[i], label = known_label(found[i]) } end
    if limit < #found then out[#out + 1] = { more = #found - limit } end
  end
  for _, g in ipairs(picker.groups) do
    local list = {}
    for _, e in ipairs(g.quests) do
      if matches(e.name, term) or matches(g.title, term) then list[#list + 1] = e end
    end
    if #list > 0 then
      out[#out + 1] = { head = g.title .. " · " .. #list }
      for _, e in ipairs(list) do out[#out + 1] = { quest = e, label = e.name } end
    end
  end
  return out
end

local function scrollTo(v)
  local range = math.max(0, picker.child:GetHeight() - picker.scroll:GetHeight())
  v = math.max(0, math.min(range, v))
  picker.at = v
  picker.scroll:SetVerticalScroll(v)
  picker.thumb:SetShown(range > 0)
  if range > 0 then
    local view = picker.scroll:GetHeight()
    local h = math.max(24, view * view / picker.child:GetHeight())
    picker.thumb:SetHeight(h)
    picker.thumb:ClearAllPoints()
    picker.thumb:SetPoint("TOPRIGHT", picker.scroll, "TOPRIGHT", 8, -(view - h) * v / range)
  end
end

local function row(i)
  local r = picker.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, picker.child)
  r.hl = S.Rounded(r, "BACKGROUND")
  r.hl:SetAllPoints()
  r.hl:SetVertexColor(unpack(C.hover))
  r.label = S.Text(r, 12)
  r.label:SetWordWrap(false)
  r:SetScript("OnEnter", function(self) self.hl:Show() end)
  r:SetScript("OnLeave", function(self) self.hl:SetShown(self.selected) end)
  r:SetScript("OnClick", function(self)
    if self.quest then
      local e = self.quest
      picker:Hide()
      ns.SetQuestFor(picker.itemID, e.id, e.name, e.area)
    elseif self.isMore then
      showAllKnown = true
      picker.Fill()
    end
  end)
  picker.rows[i] = r
  return r
end

local function build()
  catcher = CreateFrame("Button", nil, UIParent)
  catcher:SetAllPoints(UIParent)
  catcher:SetFrameStrata("DIALOG")
  catcher:SetScript("OnClick", function() picker:Hide() end)
  catcher:Hide()

  picker = CreateFrame("Frame", "PurrgeQuestPicker", UIParent)
  picker:SetFrameStrata("DIALOG")
  picker:SetFrameLevel(catcher:GetFrameLevel() + 10)
  picker:EnableMouse(true)
  picker:SetClampedToScreen(true)
  S.Box(picker, C.menu, C.border)
  picker:SetScript("OnHide", function() catcher:Hide() picker.box:ClearFocus() end)
  tinsert(UISpecialFrames, "PurrgeQuestPicker")
  picker.rows, picker.at = {}, 0

  local box = CreateFrame("EditBox", nil, picker)
  box:SetAutoFocus(false)
  box:SetFont(S.Font(), 12, "")
  box:SetTextColor(unpack(C.text))
  box:SetTextInsets(8, 8, 0, 0)
  box:SetHeight(24)
  box:SetPoint("TOPLEFT", PAD, -PAD)
  box:SetPoint("TOPRIGHT", -PAD, -PAD)
  S.Box(box, C.panel, C.border)
  box.hint = S.Text(box, 12, C.dim)
  box.hint:SetWordWrap(false)
  box.hint:SetPoint("LEFT", 8, 0)
  box.hint:SetText("Search your quests")
  box:SetScript("OnTextChanged", function(self)
    self.hint:SetShown(self:GetText() == "" and not self:HasFocus())
    if picker:IsShown() then picker.at = 0 picker.Fill() end
  end)
  box:SetScript("OnEditFocusGained", function(self) self.hint:Hide() end)
  box:SetScript("OnEditFocusLost", function(self) self.hint:SetShown(self:GetText() == "") end)
  box:SetScript("OnEscapePressed", function(self)
    if self:GetText() ~= "" then self:SetText("") else picker:Hide() end
    self:ClearFocus()
  end)
  box:SetScript("OnEnterPressed", function(self) self:ClearFocus() end)
  picker.box = box

  picker.scroll = CreateFrame("ScrollFrame", nil, picker)
  picker.scroll:SetPoint("TOPLEFT", PAD, -(PAD + 24 + 4))
  picker.child = CreateFrame("Frame", nil, picker.scroll)
  picker.scroll:SetScrollChild(picker.child)
  picker.scroll:EnableMouseWheel(true)
  picker.scroll:SetScript("OnMouseWheel", function(_, delta) scrollTo(picker.at - delta * ROW_H * 2) end)

  -- The bar beside the list: drag it, or use the wheel.
  local thumb = CreateFrame("Button", nil, picker)
  thumb:SetWidth(4)
  thumb:SetHitRectInsets(-4, -4, 0, 0)
  thumb.tex = S.Rounded(thumb, "ARTWORK")
  thumb.tex:SetAllPoints()
  thumb.tex:SetVertexColor(unpack(C.dim))
  thumb:SetScript("OnMouseDown", function(self)
    local scale = self:GetEffectiveScale()
    local _, startY = GetCursorPosition()
    local from = picker.at
    self:SetScript("OnUpdate", function()
      if not IsMouseButtonDown("LeftButton") then self:SetScript("OnUpdate", nil) return end
      local _, now = GetCursorPosition()
      local track = picker.scroll:GetHeight() - self:GetHeight()
      local range = picker.child:GetHeight() - picker.scroll:GetHeight()
      if track > 0 then scrollTo(from + (startY - now) / scale * range / track) end
    end)
  end)
  thumb:SetScript("OnHide", function(self) self:SetScript("OnUpdate", nil) end)
  picker.thumb = thumb

  picker.none = S.Text(picker.child, 12, C.dim)
  picker.none:SetPoint("TOPLEFT", PAD, -6)

  function picker.Fill()
    local list = listing(picker.box:GetText():lower())
    local tag = ns.QuestFor(picker.itemID)
    local y = 0
    for i, o in ipairs(list) do
      local r = row(i)
      local h = o.head and HEAD_H or ROW_H
      r.quest, r.isMore = o.quest, o.more ~= nil
      r.selected = o.quest ~= nil and tag ~= nil and tag.q.id == o.quest.id
      r.hl:SetShown(r.selected)
      r:EnableMouse(o.head == nil)
      r.label:ClearAllPoints()
      r.label:SetPoint("LEFT", o.head and PAD or 2 * PAD, o.head and -3 or 0)
      r.label:SetText(o.head or o.label or ("Show " .. o.more .. " more"))
      r.label:SetTextColor(unpack(o.head and C.grey or o.more and C.dim or r.selected and C.accent or C.text))
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", 0, -y)
      r:SetSize(picker.child:GetWidth(), h)
      r:Show()
      y = y + h
    end
    for i = #list + 1, #picker.rows do picker.rows[i]:Hide() end
    picker.none:SetShown(#list == 0)
    picker.none:SetText(picker.box:GetText() == "" and "Your quest log is empty." or "No quest matches.")
    picker.child:SetHeight(math.max(y, ROW_H))
    scrollTo(picker.at)
  end
  picker:Hide()
end

-- Open the quest list under a button, for one item.
function ns.OpenQuestPicker(anchor, itemID)
  if not picker then build() end
  picker.itemID = itemID
  picker.groups, picker.known = logGroups(), knownQuests(itemID)
  showAllKnown = false
  picker.at = 0
  picker.box:SetText("")

  -- As wide as the longest row, measured over everything it could list, and as tall as
  -- the list up to MAX_LIST. Searching doesn't resize it.
  local width = math.max(8 + S.Measure("Search your quests", 12) + 8, 2 * PAD + S.Measure("Your quest log is empty.", 12))
  showAllKnown = true
  for _, o in ipairs(listing("")) do
    width = math.max(width, (o.head and PAD or 2 * PAD) + S.Measure(o.head or o.label, 12) + PAD)
  end
  showAllKnown = false
  local tall = 0
  for _, o in ipairs(listing("")) do tall = tall + (o.head and HEAD_H or ROW_H) end
  tall = math.max(ROW_H, math.min(MAX_LIST, tall))
  picker.child:SetWidth(width)
  picker.scroll:SetSize(width, tall)
  picker:SetSize(PAD + width + PAD + 6, PAD + 24 + 4 + tall + PAD)
  picker:ClearAllPoints()
  picker:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
  catcher:Show()
  picker:Show()
  picker.Fill()
end
