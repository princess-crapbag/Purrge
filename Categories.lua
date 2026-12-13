-- Bag categories: Turn in now, Quest: still working on, and Can delete, added to
-- EllesmereUI Bags through its public virtual-category API. They sit after your own
-- categories and Junk; EllesmereUI doesn't let another addon's categories move.

local _, ns = ...
local Q = ns.Quests

local sets = { turnin = {}, working = {}, delete = {} }
local signature = ""

-- Which held items belong in each category. Pure, so it can be tested outside the game.
function ns.CategorySets()
  local out = { turnin = {}, working = {}, delete = {} }
  if not Q.Available() or not Q.ready then return out end
  for itemID, holding in pairs(ns.Holdings()) do
    local v = ns.Verdict(itemID, holding)
    if v then
      local state = ns.QuestState(v)
      if state == "turnin" then
        out.turnin[itemID] = true
      elseif state == "working" then
        out.working[itemID] = true
      elseif v.key == "DELETE" and (#(v.rels or {}) > 0 or v.item.classID == 12) then
        out.delete[itemID] = true
      end
    end
  end
  return out
end

local function sign(s)
  local parts = {}
  for name, set in pairs(s) do
    local ids = {}
    for id in pairs(set) do ids[#ids + 1] = id end
    table.sort(ids)
    parts[#parts + 1] = name .. ":" .. table.concat(ids, ",")
  end
  table.sort(parts)
  return table.concat(parts, ";")
end

local function manager()
  local mgr = _G.EUI_CategoryManager
  if mgr and mgr.RegisterVirtualCategory then return mgr end
end

-- Called after every refresh: repaint the bags only when a category actually changed.
-- Called after every refresh: repaint the bags only when a category or a mark actually
-- changed, or when asked to (a mark switched on or off).
function ns.UpdateCategories(force)
  local mgr = manager()
  if not mgr then return end
  local new = ns.CategorySets()
  local sig = sign(new) .. "|" .. (ns.RebuildMarks and ns.RebuildMarks() or "")
  if sig == signature and not force then return end
  sets, signature = new, sig
  if mgr.RefreshVirtualCategories then mgr:RefreshVirtualCategories() end
end

local registered = false
function ns.RegisterCategories()
  local mgr = manager()
  if not mgr or registered then return end
  registered = true
  -- Classify runs for every slot on every repaint: a table lookup and nothing more.
  -- bag is nil for another character's items, which these categories don't cover.
  mgr:RegisterVirtualCategory("ForeverBagCleanup.TurnIn", {
    name = "Turn in now",
    icon = "Interface\\GossipFrame\\ActiveQuestIcon",
    order = 1,
    classify = function(_, itemID, bag) return bag ~= nil and itemID ~= nil and sets.turnin[itemID] == true end,
  })
  mgr:RegisterVirtualCategory("ForeverBagCleanup.Working", {
    name = "Quest: still working on",
    icon = "Interface\\GossipFrame\\IncompleteQuestIcon",
    order = 2,
    classify = function(_, itemID, bag) return bag ~= nil and itemID ~= nil and sets.working[itemID] == true end,
  })
  mgr:RegisterVirtualCategory("ForeverBagCleanup.Delete", {
    name = "Can delete",
    icon = "Interface\\Buttons\\UI-GroupLoot-Pass-Up",
    order = 3,
    classify = function(_, itemID, bag) return bag ~= nil and itemID ~= nil and sets.delete[itemID] == true end,
  })
  ns.UpdateCategories()
end
