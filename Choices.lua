-- Choices: what you said to do with an item, one choice per item. It sorts the item in
-- Clean up, sets its bag mark and decides what the mail button adds.
--
-- Where a choice comes from, strongest first:
--   you    a choice you made on the item's button (db.keeps for Keep, the picks for the rest)
--   seen   what you did with it last time: mailed, sold or deleted it (db.ui.seen)
--   rule   a rule for its kind of item, like "herbs go to my auction alt" (db.ui.rules)
-- What you did last time and your rules never override a quest that still needs the item.

local _, ns = ...

ns.CHOICE_KEY = { delete = "DELETE", sell = "VENDOR", auction = "AUCTION", alt = "ALT", keep = "KEPT", call = "CALL" }
local DECIDES = ns.CHOICE_KEY

---------------------------------------------------------------------------
-- Kinds of item a rule can cover, by the game's item class and subclass.
---------------------------------------------------------------------------

ns.FAMILIES = {
  { key = "herb",      label = "Herbs", noun = "herbs",                c = 7, sc = 9 },
  { key = "cloth",     label = "Cloth", noun = "kinds of cloth",                c = 7, sc = 5 },
  { key = "leather",   label = "Leather", noun = "kinds of leather",              c = 7, sc = 6 },
  { key = "metal",     label = "Metal and stone", noun = "metals and stones",      c = 7, sc = 7 },
  { key = "meat",      label = "Meat", noun = "kinds of meat",                 c = 7, sc = 8 },
  { key = "elemental", label = "Elemental", noun = "elemental materials",            c = 7, sc = 10 },
  { key = "enchant",   label = "Enchanting materials", noun = "enchanting materials", c = 7, sc = 12 },
  { key = "jewel",     label = "Jewelcrafting", noun = "jewelcrafting materials",        c = 7, sc = 4 },
  { key = "gem",       label = "Gems", noun = "gems",                 c = 3 },
  { key = "recipe",    label = "Recipes", noun = "recipes",              c = 9 },
  { key = "potion",    label = "Potions", noun = "potions",              c = 0, sc = 1 },
  { key = "elixir",    label = "Elixirs", noun = "elixirs",              c = 0, sc = 2 },
  { key = "flask",     label = "Flasks", noun = "flasks",               c = 0, sc = 3 },
  { key = "scroll",    label = "Scrolls", noun = "scrolls",              c = 0, sc = 4 },
  { key = "food",      label = "Food and drink", noun = "foods and drinks",       c = 0, sc = 5 },
  { key = "bandage",   label = "Bandages", noun = "bandages",             c = 0, sc = 7 },
}
ns.FAMILY = {}
for _, f in ipairs(ns.FAMILIES) do ns.FAMILY[f.key] = f end

-- The family an item belongs to, or nil.
function ns.Family(itemID)
  local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(itemID)
  if not classID then return nil end
  for _, f in ipairs(ns.FAMILIES) do
    if f.c == classID and (f.sc == nil or f.sc == subclassID) then return f end
  end
end

-- The family a rule would decide an item by, or nil. Items Purrge has its own note
-- for (herb seeds the game files as herbs, Morrowgrain seeds…) aren't covered: a rule
-- is for the plain ones. You can still choose for them one by one.
function ns.RuleFamily(itemID)
  if ns.Notes[itemID] or (ns.Secrets and ns.Secrets[itemID]) then return nil end
  return ns.Family(itemID)
end

---------------------------------------------------------------------------
-- Words
---------------------------------------------------------------------------

local function altName() return ns.db.ui.auctionAlt end

-- The menu's words for a choice.
function ns.ChoiceLabel(kind)
  if kind == "delete" then return "Delete" end
  if kind == "sell" then return "Sell to a vendor" end
  if kind == "auction" then return "Sell on the auction house" end
  if kind == "alt" then return altName() and ("Send to " .. altName()) or "Send to an alt" end
  if kind == "keep" then return "Keep" end
  if kind == "call" then return "Decide later" end
  return kind
end

-- "Your rule for herbs: send to Temporarily Aimee."
local function lc(text) return text:sub(1, 1):lower() .. text:sub(2) end
ns.LowerFirst = lc
local function ruleWords(f, kind)
  return "for " .. f.label:lower() .. ": " .. lc(ns.ChoiceLabel(kind))
end
ns.RuleWords = ruleWords

local function seenWords(s)
  if s.kind == "alt" then return "Last time you mailed it to " .. (s.to or "an alt") .. "." end
  if s.kind == "sell" then return "Last time you sold it to a vendor." end
  if s.kind == "delete" then return "Last time you deleted it." end
  return "Last time you chose " .. lc(ns.ChoiceLabel(s.kind)) .. "."
end

local function youWords(kind)
  if kind == "alt" then return "You chose to send it to " .. (altName() or "an alt") .. "." end
  if kind == "auction" then return "You chose to sell it on the auction house." end
  if kind == "sell" then return "You chose to sell it to a vendor." end
  if kind == "delete" then return "You chose to delete it." end
  if kind == "keep" then return "You chose to keep it." end
  return "You chose to decide later."
end

---------------------------------------------------------------------------
-- Stores
---------------------------------------------------------------------------

local function rules() ns.db.ui.rules = ns.db.ui.rules or {} return ns.db.ui.rules end
local function seen() ns.db.ui.seen = ns.db.ui.seen or {} return ns.db.ui.seen end
local function asks() ns.db.ui.ruleAsk = ns.db.ui.ruleAsk or {} return ns.db.ui.ruleAsk end
ns.Rules, ns.Seen = rules, seen

-- Your own choice on the item's button: kind, keep mark (with its note and tags) or nil.
function ns.YourChoice(itemID)
  local mark = ns.KeepMark(itemID)
  if mark then return "keep", mark end
  local pick = ns.MarkPicks()[itemID]
  if pick and DECIDES[pick.kind] then return pick.kind end
end

-- Make a choice for an item on all your characters, or nil to let Purrge decide.
-- One choice at a time: Keep lives with its note in the keeps; the rest in the picks.
-- Letting Purrge decide also forgets what you did with it last time.
local function apply(itemID, name, kind)
  local picks = ns.MarkPicks()
  if kind == "keep" then
    if not ns.KeepMark(itemID) then
      ns.db.keeps["all-" .. itemID] = { item = itemID, name = name, at = time() }
    end
    if picks[itemID] and DECIDES[picks[itemID].kind] then picks[itemID] = nil end
  else
    ns.db.keeps["all-" .. itemID] = nil
    ns.db.keeps[ns.CharName() .. "-" .. itemID] = nil
    picks[itemID] = kind and { kind = kind, name = name, at = time() } or nil
  end
  if kind == nil then seen()[itemID] = nil end
end

local function refresh()
  if ns.UpdateCategories then ns.UpdateCategories(true) end
  ns.Refresh()
end

function ns.Choose(itemID, name, kind)
  if ns.QuestFor(itemID) then ns.SetQuestFor(itemID, nil) end
  apply(itemID, name, kind)
  refresh()
end

---------------------------------------------------------------------------
-- One choice for a whole list
---------------------------------------------------------------------------

-- The items in a list that one choice may cover: not what a quest needs, and not what
-- you wrote a note on.
function ns.SetAllItems(group)
  local out = {}
  for _, e in ipairs(group) do
    local v = e.v
    if not (v.live or v.tagged or (v.mark and v.mark.note)) then out[#out + 1] = { id = e.id, name = v.item.name, mark = v.mark } end
  end
  return out
end

function ns.ChooseMany(items, kind)
  for _, it in ipairs(items) do apply(it.id, it.name, kind) end
  refresh()
end

StaticPopupDialogs["PURRGE_SET_ALL"] = {
  text = "%s",
  button1 = YES or "Yes",
  button2 = CANCEL or "Cancel",
  OnAccept = function(_, data) if data then ns.ChooseMany(data.items, data.kind) end end,
  timeout = 0,
  whileDead = true,
  hideOnEscape = true,
  preferredIndex = 3,
}

-- What the question says: the choice, how many, and what it changes about kept items.
function ns.SetAllQuestion(items, kind)
  local kept, tagged = 0, 0
  for _, it in ipairs(items) do
    if it.mark then kept = kept + 1 if it.mark.tags and #it.mark.tags > 0 then tagged = tagged + 1 end end
  end
  local text = (kind and ("Set " .. #items .. " items to \"" .. ns.ChoiceLabel(kind) .. "\"?")
    or ("Let Purrge decide for " .. #items .. " items?"))
  if kind ~= "keep" and kept > 0 then
    text = text .. "\n\nYou chose to keep " .. kept .. " of them. That choice goes" .. (tagged > 0 and ", and so do their tags." or ".")
  end
  if kind == "delete" then text = text .. "\n\nThis only marks them. Nothing is deleted yet." end
  return text
end

function ns.SetAllMenu(anchor, items)
  local options = { { head = "ALL " .. #items .. ", ON ALL YOUR CHARACTERS" } }
  local function add(kind, label, tex, color)
    options[#options + 1] = { label = label, tex = tex, color = color, run = function()
      StaticPopup_Show("PURRGE_SET_ALL", ns.SetAllQuestion(items, kind), nil, { items = items, kind = kind })
    end }
  end
  add(nil, "Let Purrge decide")
  for _, kind in ipairs({ "delete", "sell", "auction", "alt", "keep" }) do
    local tex, color = ns.MarkLook(kind)
    add(kind, kind == "delete" and "Mark to delete" or ns.ChoiceLabel(kind), tex, color)
  end
  ns.OpenMenu(anchor, "all", options)
end

---------------------------------------------------------------------------
-- The reason on a row. "You chose to keep it." says nothing you don't know, so a plain
-- keep says what the item is instead, and what Purrge would do if you let it.
---------------------------------------------------------------------------

local WOULD = { DELETE = "delete it", VENDOR = "vendor it", AUCTION = "auction it", ALT = "send it to an alt" }

function ns.RowReason(v)
  local why = v.why or ""
  if why ~= "You chose to keep it." or not v.autoKey then return why end
  local text = ns.GearShort(v) or v.autoWhy or why
  local would = WOULD[v.autoKey]
  if would then
    text = text:gsub("%.$", "") .. " · " .. ns.Style.Paint("Purrge would say: " .. would, ns.VERDICT[v.autoKey].color)
  end
  return text
end

---------------------------------------------------------------------------
-- What the verdict uses
---------------------------------------------------------------------------

-- Bound items can't be mailed or listed, so a rule or a memory never sends them.
local function cantTrade(item)
  return item.bindType == 1 or item.bindType == 4
end

-- The choice that decides an item, or nil: { kind, key, why, source, mark, family }.
-- v is Purrge's own verdict so far, so a quest that needs the item can win.
function ns.ChoiceFor(itemID, item, v)
  local kind, mark = ns.YourChoice(itemID)
  if kind then
    local why = youWords(kind)
    if mark then
      why = mark.note and ('You marked it: "' .. mark.note .. '"') or "You chose to keep it."
      if v.tagged then why = why .. " You also tagged it for " .. v.tagged.q.name .. "." end
    end
    return { kind = kind, key = DECIDES[kind], why = why, source = "you", mark = mark }
  end
  -- A quest you're on (or tagged it for) still needs it: that comes first.
  if v.tagged or v.live == "log" or v.live == "chain" or v.live == "book" then return nil end
  local s = seen()[itemID]
  if s and DECIDES[s.kind] and not ((s.kind == "alt" or s.kind == "auction") and cantTrade(item)) then
    return { kind = s.kind, key = DECIDES[s.kind], why = seenWords(s), source = "seen", seen = s }
  end
  local f = ns.RuleFamily(itemID)
  local r = f and rules()[f.key]
  if r and DECIDES[r.kind] and not ((r.kind == "alt" or r.kind == "auction") and cantTrade(item)) then
    local words = ruleWords(f, r.kind)
    return { kind = r.kind, key = DECIDES[r.kind], why = "Your rule " .. words .. ".", source = "rule", family = f }
  end
end

---------------------------------------------------------------------------
-- Rules
---------------------------------------------------------------------------

function ns.SetRule(familyKey, kind)
  rules()[familyKey] = kind and { kind = kind, at = time() } or nil
  asks()[familyKey] = nil
  ns.Refresh()
end

-- Choices you've made, by family: { [familyKey] = { [kind] = { names... } } }.
local function evidence()
  local by = {}
  local function add(itemID, kind, name)
    if not DECIDES[kind] or kind == "call" then return end
    local f = ns.Family(itemID)
    if not f then return end
    by[f.key] = by[f.key] or {}
    by[f.key][kind] = by[f.key][kind] or {}
    by[f.key][kind][itemID] = name or C_Item.GetItemInfo(itemID) or ("Item " .. itemID)
  end
  for itemID, pick in pairs(ns.MarkPicks()) do add(itemID, pick.kind, pick.name) end
  for _, mark in pairs(ns.db.keeps) do
    if not mark.char or mark.char == ns.CharName() then add(mark.item, "keep", mark.name) end
  end
  for itemID, s in pairs(seen()) do add(itemID, s.kind, s.name) end
  return by
end

local function count(t) local n = 0 for _ in pairs(t) do n = n + 1 end return n end

-- What your choices suggest for each family with no rule yet, best first:
-- { { family, kind, n, of, names }, ... }. Three or more of the same choice, and at
-- least three in four of the choices made for that kind of item.
function ns.RuleSuggestions()
  local out = {}
  for key, kinds in pairs(evidence()) do
    if not rules()[key] then
      local total, best, bestN = 0, nil, 0
      for kind, items in pairs(kinds) do
        local n = count(items)
        total = total + n
        if n > bestN then best, bestN = kind, n end
      end
      if bestN >= 3 and bestN * 4 >= total * 3 then
        out[#out + 1] = { family = ns.FAMILY[key], kind = best, n = bestN, of = total, items = kinds[best] }
      end
    end
  end
  table.sort(out, function(a, b)
    if a.n ~= b.n then return a.n > b.n end
    return a.family.label < b.family.label
  end)
  return out
end

-- The items you hold that a rule would change: names, sorted.
function ns.RuleWouldTake(familyKey, kind)
  local names = {}
  for itemID, holding in pairs(ns.Holdings()) do
    local f = ns.RuleFamily(itemID)
    if f and f.key == familyKey and not ns.YourChoice(itemID) then
      local v = ns.Verdict(itemID, holding)
      if v and v.key ~= DECIDES[kind] and not (v.choice and v.choice.source == "seen") then
        names[#names + 1] = v.item.name
      end
    end
  end
  table.sort(names)
  return names
end

-- The one suggestion to offer now in Clean up, or nil. "Not now" waits for two more
-- choices like it; "Don't ask again" never offers that kind of item again.
function ns.RuleOffer()
  for _, s in ipairs(ns.RuleSuggestions()) do
    local ask = asks()[s.family.key]
    if not (ask and (ask.never or (ask.kind == s.kind and s.n < (ask.after or 0) + 2))) then return s end
  end
end

function ns.AnswerRuleOffer(s, answer)
  if answer == "yes" then
    ns.SetRule(s.family.key, s.kind)
  else
    asks()[s.family.key] = answer == "never" and { never = true } or { kind = s.kind, after = s.n }
    ns.Refresh()
  end
end

---------------------------------------------------------------------------
-- Remember what you did: mail, vendor sales and deletes. Only when it differs from
-- what Purrge would say anyway, and never for gray junk.
---------------------------------------------------------------------------

local function remember(itemID, kind, to)
  if not itemID or not ns.db then return end
  local name, _, quality = C_Item.GetItemInfo(itemID)
  if (quality or 1) == 0 then return end
  if ns.YourChoice(itemID) then return end -- your own choice stays
  local v = ns.Verdict(itemID)
  if v and v.key == DECIDES[kind] and not (v.choice and v.choice.source == "seen") then
    seen()[itemID] = nil -- Purrge says so already
    return
  end
  if v and kind == "alt" and v.key == "AUCTION" and to == altName() then return end
  seen()[itemID] = { kind = kind, to = to, at = time(), name = name }
end
ns.Remember = remember

-- Mail: what's attached when you press Send, kept once the game says it went.
local outgoing
local function onSendMail(to)
  outgoing = { to = to and to:gsub("%-.*$", "") or nil, ids = {} }
  for i = 1, ATTACHMENTS_MAX_SEND or 12 do
    local link = GetSendMailItemLink and GetSendMailItemLink(i)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id then outgoing.ids[#outgoing.ids + 1] = id end
  end
end

-- Vendor: right-clicking an item while a vendor is open sells it.
local function onUse(bag, slot)
  if not ns.merchantOpen or ns.bankOpen then return end
  if MailFrame and MailFrame:IsShown() then return end
  local info = C_Container.GetContainerItemInfo(bag, slot)
  if not (info and info.itemID) then return end
  local sell = select(11, C_Item.GetItemInfo(info.itemID))
  if (sell or 0) > 0 then remember(info.itemID, "sell") end
end

-- Delete: the item on the cursor when you delete it.
local onCursor
local function onPickup()
  local what, id = GetCursorInfo()
  onCursor = what == "item" and id or nil
end

local events = CreateFrame("Frame")
function ns.RegisterRemember()
  if SendMail then hooksecurefunc("SendMail", onSendMail) end
  if C_Container and C_Container.UseContainerItem then hooksecurefunc(C_Container, "UseContainerItem", onUse) end
  if C_Container and C_Container.PickupContainerItem then hooksecurefunc(C_Container, "PickupContainerItem", onPickup) end
  if DeleteCursorItem then
    hooksecurefunc("DeleteCursorItem", function()
      if onCursor then remember(onCursor, "delete") end
      onCursor = nil
    end)
  end
  events:RegisterEvent("MAIL_SEND_SUCCESS")
  events:RegisterEvent("MAIL_FAILED")
end
events:SetScript("OnEvent", function(_, event)
  if event == "MAIL_SEND_SUCCESS" and outgoing then
    for _, id in ipairs(outgoing.ids) do remember(id, "alt", outgoing.to) end
    ns.Refresh()
  end
  outgoing = nil
end)
