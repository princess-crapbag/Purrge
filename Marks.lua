-- Bag marks: one small mark in the top-right corner of each bag and bank slot in
-- EllesmereUI Bags, saying what the item is for. A quest item you can right-click to
-- accept gets a large "!" over the item instead.

local _, ns = ...
local Q, S = ns.Quests, ns.Style

local M = "Interface\\AddOns\\Purrge\\Media\\Mark-"
local QUEST = S.colors.quest

-- The kinds of mark, in the order the Settings tab lists them: quest marks, then what to do.
ns.MARKS = {
  { key = "accept",  label = "Starts a quest (right-click it)", on = true, quest = true, tex = M .. "accept", color = QUEST, large = true },
  { key = "notstarted", label = "Quest not started", on = true, quest = true, tex = M .. "bang", color = QUEST },
  { key = "turnin",  label = "Turn in now", on = true, quest = true, tex = M .. "ants", color = QUEST, outline = true },
  { key = "working", label = "Quest in progress", on = true, quest = true, tex = M .. "half", color = QUEST },
  { key = "delete",  label = "Delete", on = true, tex = M .. "x", color = { 1.00, 0.36, 0.32 } },
  { key = "sell",    label = "Sell to a vendor", on = true, tex = M .. "vendor", color = { 0.86, 0.79, 0.67 } },
  { key = "auction", label = "Sell on the auction house", on = true, tex = M .. "tag", color = { 0.30, 0.80, 0.42 } },
  { key = "alt",     label = "Send to alt", on = true, tex = M .. "arrow", color = { 0.50, 0.82, 0.78 } },
  { key = "call",    label = "Your call", on = true, tex = M .. "question", color = { 1.00, 0.62, 0.18 } },
  { key = "keep",    label = "Keep", on = false, tex = M .. "dot", color = { 0.56, 0.72, 0.92 } },
}
local byKey = {}
for _, m in ipairs(ns.MARKS) do byKey[m.key] = m end

-- Keep marks show what kind of thing the item is; all of them follow the Keep switch.
local KEEP_ICONS = {
  consumable = M .. "flask",
  key = M .. "key",
  prep = M .. "pack",
  other = M .. "dot",
}
ns.KEEP_KINDS = { { "consumable", "Consumables" }, { "key", "Keys" }, { "prep", "Adventurer prep" }, { "other", "Everything else" } }
local HEARTHSTONE = 6948

-- consumable, key, prep (Hearthstone, and items that open a dungeon or summon its boss) or other.
function ns.KeepKind(v, itemID)
  local item = v.item or {}
  if itemID == HEARTHSTONE or (v.why and v.why:find("^Reusable")) then return "prep" end
  if item.classID == 13 then return "key" end
  if item.classID == 0 then return "consumable" end
  return "other"
end

-- All of them at once; each mark's own switch keeps its setting meanwhile.
function ns.SetMarksShown(on)
  ns.db.ui.marksOff = not on or nil
  ns.UpdateCategories(true)
end

function ns.MarkOn(key)
  local saved = ns.db.ui.marks and ns.db.ui.marks[key]
  if saved == nil then return byKey[key].on end
  return saved
end

function ns.SetMarkOn(key, on)
  ns.db.ui.marks = ns.db.ui.marks or {}
  ns.db.ui.marks[key] = on and true or false
  ns.UpdateCategories(true)
end

-- Keep marks are quiet (small and faint) unless you ask for them full size: they're on most
-- of your bag, and the ones to act on should stand out.
function ns.KeepQuiet() return not ns.db.ui.keepLoud end
function ns.SetKeepQuiet(quiet)
  ns.db.ui.keepLoud = not quiet or nil
  ns.UpdateCategories(true)
end

-- Marks you picked for single items, on all characters:
-- { [itemID] = { kind = "sell" | ... | "none", variant = keep icon or nil, name = item name } }.
-- The first version only hid marks (db.ui.hideMark); those become "none".
function ns.MarkPicks()
  local ui = ns.db.ui
  ui.markPick = ui.markPick or {}
  if ui.hideMark then
    for itemID, name in pairs(ui.hideMark) do
      if not ui.markPick[itemID] then
        ui.markPick[itemID] = { kind = "none", name = type(name) == "string" and name or nil }
      end
    end
    ui.hideMark = nil
  end
  return ui.markPick
end

-- kind nil puts the item back to Automatic.
function ns.SetMarkPick(itemID, name, kind, variant)
  ns.MarkPicks()[itemID] = kind and { kind = kind, variant = variant, name = name } or nil
  ns.UpdateCategories(true)
  ns.Refresh()
end

-- What the picker offers, in order: { kind, variant, label }.
ns.MARK_CHOICES = {
  { "notstarted", nil, "Quest not started" },
  { "working", nil, "Quest in progress" },
  { "turnin", nil, "Turn in now (crawling outline)" },
  { "delete", nil, "Delete" },
  { "sell", nil, "Sell to a vendor" },
  { "auction", nil, "Sell on the auction house" },
  { "call", nil, "Your call" },
  { "alt", nil, "Send to an alt" },
  { "keep", "consumable", "Keep · consumable" },
  { "keep", "key", "Keep · key" },
  { "keep", "prep", "Keep · adventurer prep" },
  { "keep", "other", "Keep · other" },
}

---------------------------------------------------------------------------
-- What each item gets
---------------------------------------------------------------------------

local function allDone(list)
  for _, id in ipairs(list) do if not Q.Done(id) then return false end end
  return true
end

local function anyDone(list)
  for _, id in ipairs(list) do if Q.Done(id) then return true end end
  return false
end

-- Whether right-clicking a starter item would give you its quest now: not done or in
-- your log, meant for your race and class, your level is high enough, and the steps
-- before it are done.
function ns.CanAccept(q)
  if Q.Status(q) ~= "open" or not Q.ForMe(q) then return false end
  local level = ns.Me().level or UnitLevel("player") or 0
  if (q.reqLevel or 0) > level then return false end
  if type(q.preGroup) == "table" and #q.preGroup > 0 and not allDone(q.preGroup) then return false end
  if type(q.preSingle) == "table" and #q.preSingle > 0 and not anyDone(q.preSingle) then return false end
  return true
end

-- "turnin", "working" or nil, from the quests in your log.
function ns.QuestState(v)
  local ready, inLog = false, false
  for _, r in ipairs(v.rels or {}) do
    if Q.Status(r.q) == "log" then
      inLog = true
      if r.how ~= "starts" and r.how ~= "tagged" and Q.Ready(r.q.id) then ready = true end
    end
  end
  if ready then return "turnin" end
  if inLog or v.live == "chain" then return "working" end
end

local VERDICT_MARK = { DELETE = "delete", VENDOR = "sell", AUCTION = "auction", CALL = "call", CHECK = "call", ALT = "alt",
  KEEP = "keep", KEPT = "keep", OPTIONAL = "keep" }

-- The kind of mark an item gets, whether or not that kind is switched on.
function ns.MarkKind(itemID, holding)
  local v = ns.Verdict(itemID, holding)
  if not v then return nil end
  local state = ns.QuestState(v)
  if state then return state end
  if v.tagged then return "notstarted" end -- for a quest you haven't picked up
  local isQuestItem = v.item and v.item.classID == 12
  local notStarted = false
  for _, r in ipairs(v.rels or {}) do
    if Q.Status(r.q) == "open" then
      if r.how == "starts" then
        if ns.CanAccept(r.q) then return "accept" end
        notStarted = true
      elseif isQuestItem then
        notStarted = true
      end
    end
  end
  -- Something you've marked to keep is never "can delete" or "sell".
  if v.key == "KEPT" then return "keep", ns.KeepKind(v, itemID) end
  if notStarted and v.key ~= "DELETE" then return "notstarted" end
  local kind = VERDICT_MARK[v.key]
  if kind == "keep" then return kind, ns.KeepKind(v, itemID) end
  return kind
end

---------------------------------------------------------------------------
-- Painting the slots
---------------------------------------------------------------------------

local marks = {} -- [itemID] = { kind, keep variant } for this character's held items
local slotMarks = {} -- [item button] = our mark frame

-- The icon and color for a kind of mark (and keep variant).
function ns.MarkLook(kind, variant)
  local def = byKey[kind]
  if not def then return nil end
  return variant and KEEP_ICONS[variant] or def.tex, def.color
end

-- What the addon would pick for an item: kind, variant.
function ns.AutoMark(itemID)
  local m = marks[itemID]
  if m then return m[1], m[2] end
end

-- The kind of mark to draw for an item, and its icon and color; nil when none shows.
-- A mark you picked always shows, whatever the switches say.
function ns.MarkForItem(itemID)
  if not itemID then return nil end
  local pick = ns.MarkPicks()[itemID]
  local m = marks[itemID]
  if pick and not ns.QuestFor(itemID) then -- a quest tag comes first while it lasts
    if pick.kind == "none" or not byKey[pick.kind] then return nil end
    -- A choice (sell, send to alt…) is in the verdict already, so the mark follows it;
    -- quest marks you picked are drawn as picked.
    if ns.CHOICE_KEY[pick.kind] and m then return m[1], ns.MarkLook(m[1], m[2]) end
    return pick.kind, ns.MarkLook(pick.kind, pick.variant)
  end
  if not (m and ns.MarkOn(m[1])) then return nil end
  return m[1], ns.MarkLook(m[1], m[2])
end

-- Rebuilt with the categories; returns a string that changes when any mark does.
function ns.RebuildMarks()
  wipe(marks)
  if not Q.Available() or not Q.ready then return "" end
  local parts = {}
  for itemID, holding in pairs(ns.Holdings()) do
    local kind, variant = ns.MarkKind(itemID, holding)
    if kind then
      marks[itemID] = { kind, variant }
      parts[#parts + 1] = itemID .. "=" .. kind .. (variant or "")
    end
  end
  table.sort(parts)
  return table.concat(parts, ",")
end

local SMALL, LARGE, QUIET = 16, 26, 11
local DASH = "Interface\\AddOns\\Purrge\\Media\\Dash-"
local ANT_GOLD = QUEST
local ANT_LINE, ANT_PERIOD, ANT_SPEED = 1, 16, 24 -- pixels thick, pixels per dash, pixels a second

---------------------------------------------------------------------------
-- The crawling outline: four dashed edges whose dashes slide around the slot.
---------------------------------------------------------------------------

local antFrames = {} -- [ant frame] = true while shown
local antOffset = 0
local driver = CreateFrame("Frame")
driver:Hide()

local function placeDashes(a)
  local w, h = a:GetWidth(), a:GetHeight()
  if w <= 0 or h <= 0 then return end
  local o = antOffset / ANT_PERIOD
  local hx, vy = w / ANT_PERIOD, h / ANT_PERIOD
  -- Clockwise: the top runs right, the right side down, the bottom left, the left side up.
  a.top:SetTexCoord(-o, hx - o, 0, 1)
  a.bottom:SetTexCoord(o, hx + o, 0, 1)
  a.right:SetTexCoord(0, 1, -o, vy - o)
  a.left:SetTexCoord(0, 1, o, vy + o)
end

driver:SetScript("OnUpdate", function(_, elapsed)
  antOffset = (antOffset + elapsed * ANT_SPEED) % ANT_PERIOD
  local any = false
  for a in pairs(antFrames) do
    if a:IsVisible() then placeDashes(a) any = true end
  end
  if not any and not next(antFrames) then driver:Hide() end
end)

local function edge(a, file, layer)
  local back = a:CreateTexture(nil, "ARTWORK")
  back:SetColorTexture(0.05, 0.04, 0.02, 1)
  local t = a:CreateTexture(nil, "OVERLAY")
  t:SetTexture(DASH .. file, "REPEAT", "REPEAT")
  if t.SetHorizTile then t:SetHorizTile(true) t:SetVertTile(true) end
  t:SetVertexColor(ANT_GOLD[1], ANT_GOLD[2], ANT_GOLD[3], 1)
  return t, back
end

local function antFrame(m, btn)
  if m.ants then return m.ants end
  local a = CreateFrame("Frame", nil, m:GetParent())
  a:SetFrameLevel(m:GetFrameLevel())
  a:SetAllPoints(btn)
  local L = ANT_LINE
  -- A dark strip under each edge covers the gold quest border, so the gaps between
  -- dashes read as gaps.
  local pieces = {}
  a.top, pieces.top = edge(a, "H")
  a.bottom, pieces.bottom = edge(a, "H")
  a.left, pieces.left = edge(a, "V")
  a.right, pieces.right = edge(a, "V")
  for _, name in ipairs({ "top", "bottom" }) do
    for _, t in ipairs({ a[name], pieces[name] }) do
      S.ThinH(t, t == a[name] and L or 2)
      t:SetPoint("LEFT", a, "LEFT", 0, 0)
      t:SetPoint("RIGHT", a, "RIGHT", 0, 0)
      t:SetPoint(name == "top" and "TOP" or "BOTTOM", a, name == "top" and "TOP" or "BOTTOM", 0, 0)
    end
  end
  for _, name in ipairs({ "left", "right" }) do
    for _, t in ipairs({ a[name], pieces[name] }) do
      S.ThinW(t, t == a[name] and L or 2)
      t:SetPoint("TOP", a, "TOP", 0, 0)
      t:SetPoint("BOTTOM", a, "BOTTOM", 0, 0)
      t:SetPoint(name == "left" and "LEFT" or "RIGHT", a, name == "left" and "LEFT" or "RIGHT", 0, 0)
    end
  end
  a:SetScript("OnShow", function(self) antFrames[self] = true placeDashes(self) driver:Show() end)
  a:SetScript("OnHide", function(self) antFrames[self] = nil end)
  a:SetScript("OnSizeChanged", placeDashes)
  m.ants = a
  return a
end

---------------------------------------------------------------------------

local function markFrame(btn)
  local m = slotMarks[btn]
  if m then return m end
  local host = btn._textOverlay or btn
  m = CreateFrame("Frame", nil, host)
  m:SetFrameLevel(host:GetFrameLevel() + 2)
  -- A soft dark edge behind the icon, so it reads on bright items without a box.
  m.shadow = m:CreateTexture(nil, "ARTWORK")
  m.shadow:SetVertexColor(0, 0, 0, 0.85)
  m.icon = m:CreateTexture(nil, "OVERLAY")
  slotMarks[btn] = m
  return m
end

-- Every slot button and the item in it, so a Clean up row can light up its slots.
local slotItems = setmetatable({}, { __mode = "k" })
local lit = {} -- [item button] = its light frame

local function paint(btn, data)
  local info = data and data.info
  local itemID = info and info.itemID
  slotItems[btn] = itemID
  if lit[btn] and lit[btn]:IsShown() and lit[btn].itemID ~= itemID then lit[btn]:Hide() end
  local kind, tex, color
  if data and data.bag and not ns.db.ui.marksOff then kind, tex, color = ns.MarkForItem(itemID) end
  local m = slotMarks[btn]
  if not kind then
    if m then
      m:Hide()
      if m.ants then m.ants:Hide() end
    end
    return
  end
  m = markFrame(btn)
  local def = byKey[kind]
  if def.outline then
    m:Hide()
    -- A new frame is already shown, so its OnShow never runs: start it crawling here.
    local ants = antFrame(m, btn)
    ants:Show()
    antFrames[ants] = true
    placeDashes(ants)
    driver:Show()
    return
  end
  if m.ants then m.ants:Hide() end
  m:ClearAllPoints()
  m.icon:ClearAllPoints()
  m.shadow:ClearAllPoints()
  local quiet = kind == "keep" and ns.KeepQuiet()
  local size = def.large and LARGE or quiet and QUIET or SMALL
  m:SetSize(size, size)
  if def.large then m:SetPoint("CENTER", btn, "CENTER", 0, 0)
  else m:SetPoint("TOPRIGHT", btn, "TOPRIGHT", quiet and -2 or 0, quiet and -2 or 0) end
  m:SetAlpha(quiet and 0.6 or 1)
  m.icon:SetAllPoints()
  -- The same shape in black, a pixel larger all round, sits behind the icon.
  m.shadow:SetTexture(tex)
  m.shadow:SetPoint("TOPLEFT", m, "TOPLEFT", -1, 1)
  m.shadow:SetPoint("BOTTOMRIGHT", m, "BOTTOMRIGHT", 1, -1)
  m.shadow:Show()
  m.icon:SetTexture(tex)
  local c = color or { 1, 1, 1 }
  m.icon:SetVertexColor(c[1], c[2], c[3], 1)
  m:Show()
end

function ns.RegisterMarks()
  local bags = _G.EUI_Bags
  if not (bags and bags.RegisterItemOverlayIcon) then return end
  bags.RegisterItemOverlayIcon("Purrge", paint)
end

---------------------------------------------------------------------------
-- Show where an item is: a box around each of its slots in the open bags and bank,
-- while you hover its row.
---------------------------------------------------------------------------

local function light(btn)
  local f = lit[btn]
  if f then return f end
  local host = btn._textOverlay or btn
  f = CreateFrame("Frame", nil, host)
  f:SetFrameLevel(host:GetFrameLevel() + 4)
  f:SetPoint("TOPLEFT", btn, "TOPLEFT", -2, 2)
  f:SetPoint("BOTTOMRIGHT", btn, "BOTTOMRIGHT", 2, -2)
  f.edges = {}
  for i, side in ipairs({ "TOP", "BOTTOM", "LEFT", "RIGHT" }) do
    local t = f:CreateTexture(nil, "OVERLAY")
    S.OnAccent(function() t:SetColorTexture(unpack(S.colors.accent)) end)
    if side == "TOP" or side == "BOTTOM" then
      S.ThinH(t, 2)
      t:SetPoint(side .. "LEFT")
      t:SetPoint(side .. "RIGHT")
    else
      S.ThinW(t, 2)
      t:SetPoint("TOP" .. side)
      t:SetPoint("BOTTOM" .. side)
    end
    f.edges[i] = t
  end
  lit[btn] = f
  return f
end

-- How many open slots it lit. itemID may be a set, { [itemID] = true }, to light several.
function ns.ShowInBags(itemID)
  ns.HideInBags()
  local n = 0
  if not itemID then return 0 end
  local set = type(itemID) == "table" and itemID or { [itemID] = true }
  for btn, id in pairs(slotItems) do
    if set[id] and btn:IsVisible() then
      local f = light(btn)
      f.itemID = id
      f:Show()
      n = n + 1
    end
  end
  return n
end

function ns.HideInBags()
  for _, f in pairs(lit) do f:Hide() end
end
