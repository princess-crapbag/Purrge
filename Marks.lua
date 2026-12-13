-- Bag marks: one small mark in the top-right corner of each bag and bank slot in
-- EllesmereUI Bags, saying what the item is for. A quest item you can right-click to
-- accept gets a large "!" over the item instead.

local _, ns = ...
local Q, S = ns.Quests, ns.Style

-- The kinds of mark, in the order the Marks tab lists them.
ns.MARKS = {
  { key = "accept",  label = "Right-click to accept its quest", on = true,
    tex = "Interface\\GossipFrame\\AvailableQuestIcon", large = true },
  { key = "notstarted", label = "Quest not started", on = true,
    tex = "Interface\\GossipFrame\\AvailableQuestIcon" },
  { key = "turnin",  label = "Turn in now", on = true, tex = "Interface\\RaidFrame\\ReadyCheck-Ready" },
  { key = "working", label = "Still working on", on = true, tex = "Interface\\COMMON\\Indicator-Yellow" },
  { key = "delete",  label = "Can delete", on = true, tex = "Interface\\RaidFrame\\ReadyCheck-NotReady" },
  { key = "sell",    label = "Sell", on = true, tex = "Interface\\MoneyFrame\\UI-GoldIcon" },
  { key = "call",    label = "Your call, or check", on = true, tex = "Interface\\RaidFrame\\ReadyCheck-Waiting" },
  { key = "alt",     label = "Send to an alt", on = true,
    tex = "Interface\\ChatFrame\\ChatFrameExpandArrow", color = { 0.50, 0.82, 0.78 } },
  { key = "keep",    label = "Keep (keys, Hearthstone…)", on = false, tex = "Interface\\COMMON\\Indicator-Gray" },
}
local byKey = {}
for _, m in ipairs(ns.MARKS) do byKey[m.key] = m end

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

-- Items whose mark you hid one at a time: { [itemID] = name }.
function ns.HiddenMarks()
  ns.db.ui.hideMark = ns.db.ui.hideMark or {}
  return ns.db.ui.hideMark
end

function ns.SetMarkHidden(itemID, name, hidden)
  ns.HiddenMarks()[itemID] = hidden and (name or true) or nil
  ns.UpdateCategories(true)
  ns.Refresh()
end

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
      if r.how ~= "starts" and Q.Ready(r.q.id) then ready = true end
    end
  end
  if ready then return "turnin" end
  if inLog or v.live == "chain" then return "working" end
end

local VERDICT_MARK = { DELETE = "delete", SELL = "sell", CALL = "call", CHECK = "call", ALT = "alt",
  KEEP = "keep", KEPT = "keep", OPTIONAL = "keep" }

-- The kind of mark an item gets, whether or not that kind is switched on.
function ns.MarkKind(itemID, holding)
  local v = ns.Verdict(itemID, holding)
  if not v then return nil end
  local state = ns.QuestState(v)
  if state then return state end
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
  if v.key == "KEPT" then return "keep" end
  if notStarted and v.key ~= "DELETE" then return "notstarted" end
  return VERDICT_MARK[v.key]
end

---------------------------------------------------------------------------
-- Painting the slots
---------------------------------------------------------------------------

local marks = {} -- [itemID] = mark kind for this character's held items
local slotMarks = {} -- [item button] = our mark frame

function ns.MarkForItem(itemID)
  if not itemID or ns.HiddenMarks()[itemID] then return nil end
  local kind = marks[itemID]
  if kind and ns.MarkOn(kind) then return kind end
end

-- Rebuilt with the categories; returns a string that changes when any mark does.
function ns.RebuildMarks()
  wipe(marks)
  if not Q.Available() or not Q.ready then return "" end
  local parts = {}
  for itemID, holding in pairs(ns.Holdings()) do
    local kind = ns.MarkKind(itemID, holding)
    if kind then
      marks[itemID] = kind
      parts[#parts + 1] = itemID .. "=" .. kind
    end
  end
  table.sort(parts)
  return table.concat(parts, ",")
end

local TEX = "Interface\\AddOns\\ForeverBagCleanup\\Media\\Round4.tga"
local SMALL, LARGE = 15, 26

local function markFrame(btn)
  local m = slotMarks[btn]
  if m then return m end
  local host = btn._textOverlay or btn
  m = CreateFrame("Frame", nil, host)
  m:SetFrameLevel(host:GetFrameLevel() + 2)
  m.bg = m:CreateTexture(nil, "ARTWORK")
  m.bg:SetTexture(TEX)
  if m.bg.SetTextureSliceMargins then m.bg:SetTextureSliceMargins(4, 4, 4, 4) end
  m.bg:SetVertexColor(0.04, 0.05, 0.06, 0.92)
  m.bg:SetAllPoints()
  m.icon = m:CreateTexture(nil, "OVERLAY")
  slotMarks[btn] = m
  return m
end

local function paint(btn, data)
  local info = data and data.info
  local itemID = info and info.itemID
  local kind = data and data.bag and ns.MarkForItem(itemID)
  local m = slotMarks[btn]
  if not kind then
    if m then m:Hide() end
    return
  end
  m = markFrame(btn)
  local def = byKey[kind]
  m:ClearAllPoints()
  m.icon:ClearAllPoints()
  if def.large then
    m:SetSize(LARGE, LARGE)
    m:SetPoint("CENTER", btn, "CENTER", 0, 0)
    m.bg:Hide()
    m.icon:SetAllPoints()
  else
    m:SetSize(SMALL, SMALL)
    m:SetPoint("TOPRIGHT", btn, "TOPRIGHT", 0, 0)
    m.bg:Show()
    m.icon:SetPoint("CENTER")
    m.icon:SetSize(SMALL - 3, SMALL - 3)
  end
  m.icon:SetTexture(def.tex)
  local c = def.color or { 1, 1, 1 }
  m.icon:SetVertexColor(c[1], c[2], c[3], 1)
  m:Show()
end

function ns.RegisterMarks()
  local bags = _G.EUI_Bags
  if not (bags and bags.RegisterItemOverlayIcon) then return end
  bags.RegisterItemOverlayIcon("ForeverBagCleanup", paint)
end
