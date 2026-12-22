-- Clean up tab: every item you hold, grouped by verdict, with the reason and what to do.

local _, ns = ...
local S = ns.Style
local C = S.colors

local tab = { label = "Clean up" }
ns.AddTab(tab)

local ACTION_ORDER = { "DELETE", "VENDOR", "AUCTION", "ALT", "OPTIONAL", "CALL", "KEPT", "KEEP" }
-- Check and Your call both mean "you decide", so they share a group.
local function groupOf(key) return key == "CHECK" and "CALL" or key end
-- What a group is called here. Tooltips and the choice button have their own words.
local GROUP_NAME = { KEPT = "You kept", KEEP = "Purrge keeps" }
local function groupName(key) return GROUP_NAME[key] or ns.VERDICT[key].label end

-- Keep and Kept by you need nothing done, so picking one lasts only while the window
-- stays open; it always opens on the first group with something to do.
local BROWSE = { KEPT = true, KEEP = true }
local browsing
function ns.EndBrowsing() browsing = nil end

local function where(holding)
  if holding.bags and holding.bank then return "bags + bank" end
  return holding.bags and "bags" or "bank"
end

-- Everything held, with verdicts. Returns list, counts, and how many are still loading.
-- Worked out once per frame: the title bar and the Clean up tab both ask on a redraw.
local memo
function ns.AllVerdicts()
  if memo and memo.t == GetTime() then return memo.list, memo.counts, memo.loading end
  local list, counts, loading = {}, {}, 0
  for itemID, holding in pairs(ns.Holdings()) do
    local v = ns.Verdict(itemID, holding)
    if v then
      list[#list + 1] = { id = itemID, v = v, holding = holding }
      counts[v.key] = (counts[v.key] or 0) + 1
    else
      loading = loading + 1
    end
  end
  table.sort(list, function(a, b)
    local qa, qb = a.v.item.quality or 1, b.v.item.quality or 1
    if qa ~= qb then return qa > qb end
    return a.v.item.name < b.v.item.name
  end)
  memo = { t = GetTime(), list = list, counts = counts, loading = loading }
  return list, counts, loading
end

-- Bag slots that a cleanup would empty: every stack in your bags that's to be
-- deleted, vendored, put on the auction house or sent to an alt.
local LEAVES = { DELETE = true, VENDOR = true, AUCTION = true, ALT = true }
function ns.SlotsCleanupFrees()
  local n = 0
  for _, e in ipairs((ns.AllVerdicts())) do
    if LEAVES[e.v.key] and e.holding.bags and not e.v.mark then n = n + #(e.holding.bags.slots or {}) end
  end
  return n
end

local chips, rows, header = {}, {}, nil
local lightRow, unlightRow, drawOffer
local searchFilter -- while searching, a verdict chip narrows the results; nil = all
local nothing, cleanText, cleanSub

local function chip(page, i)
  local b = chips[i]
  if not b then
    b = S.Button(page, "", function(self)
      if ns.SearchTerm() then
        searchFilter = searchFilter ~= self.key and self.key or nil
      elseif BROWSE[self.key] then
        browsing = self.key
      else
        ns.db.ui.filter, browsing = self.key, nil
      end
      ns.window:Redraw()
    end, 12)
    b.icon = b:CreateTexture(nil, "OVERLAY")
    b.icon:SetSize(12, 12)
    b.icon:SetPoint("LEFT", 9, 0)
    chips[i] = b
  end
  return b
end

-- A chip shows its group's mark; the picked one shows a check instead.
local function paintChip(b, key, count, picked)
  b.key = key
  local text = count .. " " .. groupName(key)
  b:SetLabel(text)
  b.label:ClearAllPoints()
  b.label:SetPoint("LEFT", b.icon, "RIGHT", 6, 0)
  b:SetWidth(9 + 12 + 6 + S.Measure(text, 12) + 10)
  b.textColor = C.grey
  b:SetOn(picked)
  if picked then
    b.icon:SetTexture("Interface\\AddOns\\Purrge\\Media\\Check")
    b.icon:SetVertexColor(unpack(C.accent))
  else
    local tex, color = ns.MarkLook(ns.CHOICE_LOOK[key])
    b.icon:SetTexture(tex)
    b.icon:SetVertexColor(color[1], color[2], color[3], 1)
  end
end

-- A row under the mouse: its background lifts, and its quiet buttons get their boxes.
function ns.HoverRow(r, on)
  S.Stripe(r, nil, on)
  for _, b in ipairs({ r.choice or r.mark, r.wowhead }) do
    b.rowHovered = on
    b:Paint()
  end
end

lightRow = function(r)
  if not r.itemID then return end
  ns.HoverRow(r, true)
  ns.ShowInBags(r.itemID)
end
unlightRow = function(r)
  if r:IsMouseOver() then return end -- still on it, over one of its buttons
  ns.HoverRow(r, false)
  ns.HideInBags()
end

local ICON, ICON_X, TEXT_X = 26, 8, 44
local function row(page, i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Frame", nil, page)
  r.icon = CreateFrame("Button", nil, r)
  r.icon:SetSize(ICON + 2, ICON + 2)
  r.icon:SetPoint("TOPLEFT", ICON_X, -6)
  r.icon.edge = r.icon:CreateTexture(nil, "BORDER")
  r.icon.edge:SetAllPoints()
  r.icon.tex = r.icon:CreateTexture(nil, "ARTWORK")
  S.Inset(r.icon.tex)
  -- Hovering the row lights up the item's slots in your open bags and bank.
  r:EnableMouse(true)
  r:SetScript("OnEnter", lightRow)
  r:SetScript("OnLeave", unlightRow)
  r.icon:SetScript("OnEnter", function(self)
    lightRow(r)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:Show()
  end)
  r.icon:SetScript("OnLeave", function() GameTooltip:Hide() unlightRow(r) end)
  -- One button: what happens to the item. Click to choose.
  r.choice = ns.ChoiceButton(r)
  r.choice.bare = true
  r.choice:HookScript("OnEnter", function() lightRow(r) end)
  r.choice:HookScript("OnLeave", function() unlightRow(r) end)
  -- Wowhead: a square link icon, so the name gets the room a word would take.
  r.wowhead = S.Button(r, "", function(self) ns.ShowWowhead(self.itemID, self.itemName) end, 12)
  r.wowhead:SetWidth(r.wowhead:GetHeight())
  r.wowhead.icon = r.wowhead:CreateTexture(nil, "OVERLAY")
  r.wowhead.icon:SetTexture("Interface\\AddOns\\Purrge\\Media\\Link")
  r.wowhead.icon:SetSize(14, 14)
  r.wowhead.icon:SetPoint("CENTER")
  r.wowhead.bare = true
  local paint = r.wowhead.Paint
  function r.wowhead:Paint()
    paint(self)
    self.icon:SetVertexColor(unpack(self.hovered and C.text or C.dim))
  end
  r.wowhead:Paint()
  r.wowhead.tip = "Wowhead: shows this item's link, ready to copy into your browser."
  r.wowhead:HookScript("OnEnter", function() lightRow(r) end)
  r.wowhead:HookScript("OnLeave", function() unlightRow(r) end)
  r.where = S.Text(r, 12, C.dim)
  r.where:SetWordWrap(false)
  r.name = S.Text(r, 13) -- wraps to a second line when it doesn't fit; never cut off
  r.why = S.Text(r, 12, C.dim)
  rows[i] = r
  return r
end

-- The tag filter chips under a Keep group's title.
local tagChips, tagFilter, tagGroup = {}, nil, nil
local function tagChip(page, i)
  local b = tagChips[i]
  if not b then
    b = S.Button(page, "", function(self)
      tagFilter = self.tag
      ns.window:Redraw()
    end, 12)
    b.textColor = C.grey
    tagChips[i] = b
  end
  return b
end

---------------------------------------------------------------------------
-- The rule offer: when your choices for one kind of item agree, offer to make it a rule.
---------------------------------------------------------------------------

local offer
local OFFER_PAD = 12

-- "Temporarily Aimee and Arthas' Tears" style lists: the first two names, then a count.
local function someNames(names)
  if #names == 0 then return nil end
  if #names == 1 then return names[1] end
  if #names == 2 then return names[1] .. " and " .. names[2] end
  return names[1] .. ", " .. names[2] .. " and " .. (#names - 2) .. " more"
end

-- The words of an offer: the line, and the question under it.
function ns.OfferWords(s)
  local f = s.family
  local line = "You've picked " .. ns.ChoiceLabel(s.kind) .. " for " .. s.n .. " " .. f.noun .. "."
  if s.of > s.n then line = line .. " (" .. (s.of - s.n) .. " got something else.)" end
  local ask = "Do the same for every one from now on?"
  local takes = someNames(ns.RuleWouldTake(f.key, s.kind))
  if takes then ask = ask .. " That also takes " .. takes .. "." end
  return line, ask
end

-- Draws the offer at the top of the tab; returns the height it took (0 when none).
drawOffer = function(page, width)
  local s = ns.RuleOffer()
  if not s then
    if offer then offer:Hide() end
    return 0
  end
  if not offer then
    offer = CreateFrame("Frame", nil, page)
    S.Box(offer, C.panel, C.line)
    offer.edge = offer:CreateTexture(nil, "ARTWORK")
    S.OnScale(offer, function(px)
      offer.edge:SetPoint("TOPLEFT", px, -4) -- clear of the rounded corners
      offer.edge:SetPoint("BOTTOMLEFT", px, 4)
    end)
    S.ThinW(offer.edge, 3)
    S.OnAccent(function() offer.edge:SetColorTexture(unpack(C.accent)) end)
    offer.line = S.Text(offer, 13)
    offer.ask = S.Text(offer, 12, C.dim)
    offer.yes = S.Button(offer, "Make it a rule", function() ns.AnswerRuleOffer(offer.s, "yes") end, 12)
    S.OnAccent(function() offer.yes:SetOn(true) end)
    offer.later = S.Button(offer, "Not now", function() ns.AnswerRuleOffer(offer.s, "later") end, 12)
    offer.later.tip = "Asks again after two more choices like these."
    offer.never = S.Button(offer, "Don't ask again", function() ns.AnswerRuleOffer(offer.s, "never") end, 12)
    offer.never.tip = "Never asks about this kind of item again. You can still make the rule in Settings."
  end
  offer.s = s
  local line, ask = ns.OfferWords(s)
  local inner = width - 2 * OFFER_PAD - 3
  offer.line:SetWidth(inner)
  offer.line:SetText(line)
  offer.ask:SetWidth(inner)
  offer.ask:SetText(ask)
  offer:ClearAllPoints()
  offer:SetPoint("TOPLEFT", 0, 0)
  offer:SetWidth(width)
  local x0 = OFFER_PAD + 3
  offer.line:ClearAllPoints()
  offer.line:SetPoint("TOPLEFT", x0, -OFFER_PAD)
  local y = OFFER_PAD + offer.line:GetStringHeight() + 4
  offer.ask:ClearAllPoints()
  offer.ask:SetPoint("TOPLEFT", x0, -y)
  y = y + offer.ask:GetStringHeight() + 10
  y = y + S.Flow({ offer.yes, offer.later, offer.never }, offer, width - OFFER_PAD, x0, y, 6) + OFFER_PAD
  offer:SetHeight(y)
  offer:Show()
  return y + 12
end

function tab.Draw(page, width)
  local list, counts, loading = ns.AllVerdicts()
  local searching = ns.SearchTerm() ~= nil
  if searching then
    local found, n = {}, {}
    for _, e in ipairs(list) do
      local how, q = ns.SearchItem(e.id, e.v)
      if how then
        e.how, e.matchQuest = how, q
        found[#found + 1] = e
        n[e.v.key] = (n[e.v.key] or 0) + 1
      end
    end
    list, counts = found, n
  end
  if counts.CHECK then
    local merged = {}
    for key, n in pairs(counts) do merged[groupOf(key)] = (merged[groupOf(key)] or 0) + n end
    counts = merged
  end
  if searching then
    if searchFilter and not counts[searchFilter] then searchFilter = nil end
  else
    searchFilter = nil
  end

  -- Pick a filter: a Keep group you clicked, else the saved one, else the first group
  -- with something to do. Nothing to do and nothing clicked: the tab says so.
  local filter = browsing
  if not filter or not counts[filter] then
    browsing = nil
    filter = ns.db.ui.filter and groupOf(ns.db.ui.filter)
    if not filter or BROWSE[filter] or not counts[filter] then
      filter = nil
      for _, key in ipairs(ACTION_ORDER) do
        if counts[key] and not BROWSE[key] then filter = key break end
      end
    end
  end
  local clean = not searching and not filter and loading == 0

  -- Group chips: only groups with something in them; the ones that need nothing come last.
  local shown, n, split = {}, 0, false
  for _, key in ipairs(ACTION_ORDER) do
    if counts[key] then
      if BROWSE[key] and not split and not searching then
        split = true
        if not nothing then
          nothing = CreateFrame("Frame", nil, page)
          nothing.withNext = true
          nothing.text = S.Text(nothing, 12, C.dim)
          nothing.text:SetWordWrap(false)
          nothing.lead = 8
          nothing.text:SetPoint("LEFT", 0, 0)
          nothing.text:SetText("Nothing to do:")
          nothing:SetSize(S.Measure("Nothing to do:", 12) + 4, 25)
        end
        shown[#shown + 1] = nothing
      end
      n = n + 1
      local b = chip(page, n)
      paintChip(b, key, counts[key], key == (searching and searchFilter or filter))
      b:Show()
      shown[#shown + 1] = b
    end
  end
  for i = n + 1, #chips do chips[i]:Hide() end
  if nothing then nothing:SetShown(split) end

  local y = searching and 0 or drawOffer(page, width)
  if not searching and offer then offer:SetShown(y > 0) elseif offer then offer:Hide() end
  if clean then
    cleanText = cleanText or S.Text(page, 14, C.green)
    cleanSub = cleanSub or S.Text(page, 12, C.dim)
    cleanText:ClearAllPoints()
    cleanText:SetPoint("TOPLEFT", 0, -(y + 4))
    cleanText:SetWidth(width)
    cleanText:SetText("Your bags are clean.")
    cleanSub:ClearAllPoints()
    cleanSub:SetPoint("TOPLEFT", 0, -(y + 4 + cleanText:GetStringHeight() + 6))
    cleanSub:SetWidth(width)
    cleanSub:SetText("Nothing to delete, vendor, put on the auction house, send to an alt, or check.")
    cleanText:Show()
    cleanSub:Show()
    y = y + 4 + cleanText:GetStringHeight() + 6 + cleanSub:GetStringHeight() + 12
  elseif cleanText then
    cleanText:Hide()
    cleanSub:Hide()
  end
  -- Flow only places buttons; it starts below the clean message when there is one.
  y = y + (#shown > 0 and S.Flow(shown, page, width, 0, y, 6) or 0) + 12

  -- Group header with its one-click action
  if not header then
    header = CreateFrame("Frame", nil, page)
    header.text = S.Text(header, 14)
    header.text:SetWordWrap(false)
    header.action = S.Button(header, "", function(self) if self.run then self.run() end end, 12)
    header.action:SetPoint("TOPRIGHT")
    header.text:SetPoint("TOPLEFT", 0, -4)
    header.text:SetPoint("RIGHT", header.action, "LEFT", -10, 0)
  end
  header:ClearAllPoints()
  header:SetPoint("TOPLEFT", 0, -y)
  header:SetSize(width, 26)
  header:Show()

  local group, value, inBags = {}, 0, 0
  for _, e in ipairs(list) do
    if (searching and (not searchFilter or groupOf(e.v.key) == searchFilter)) or (not searching and groupOf(e.v.key) == filter) then
      group[#group + 1] = e
      if e.v.key == "AUCTION" then
        value = value + (e.v.ahPrice or 0) * e.v.count
      else
        value = value + (e.v.item.sellPrice or 0) * e.v.count
      end
      if e.holding.bags then inBags = inBags + 1 end
    end
  end
  local def = filter and ns.VERDICT[filter]
  if searching then
    def = searchFilter and ns.VERDICT[searchFilter]
    header.text:SetTextColor(unpack(C.text))
    local what = #group == 0 and "Nothing matches" or (#group .. (#group == 1 and " item matches" or " items match"))
    header.text:SetText(what .. " \"" .. ns.SearchTerm() .. "\"" .. (def and (" · " .. groupName(searchFilter)) or ""))
  elseif def then
    header.text:SetTextColor(unpack(C.text))
    local text = groupName(filter) .. " · " .. #group .. (#group == 1 and " item" or " items")
    if (filter == "VENDOR" or filter == "AUCTION") and value > 0 then text = text .. " · about " .. ns.Money(value) end
    header.text:SetText(text)
  else
    header.text:SetTextColor(unpack(C.dim))
    header.text:SetText(loading > 0 and "Reading your items…" or "Nothing in your bags yet.")
  end
  header.action:Hide()
  header.action.run = nil
  -- Auction alt picker, at the right of the Send to alt and Auction house titles.
  if not header.pick then
    header.pick = S.Dropdown(header, function(self) ns.OpenAltPicker(self) end)
    header.pickLabel = S.Text(header, 12, C.dim)
    header.pickLabel:SetWordWrap(false)
    header.pickLabel:SetText("Auction alt")
  end
  local showPick = not searching and (filter == "ALT" or filter == "AUCTION")
  header.text:ClearAllPoints()
  header.text:SetPoint("TOPLEFT", 0, -4)
  if showPick then
    local alt = ns.db.ui.auctionAlt
    local pick = header.pick
    pick:SetValue(alt or "Pick an auction alt")
    pick.tip = "If you mail things to one character to sell, pick it here. Purrge then offers it beside your crafters."
    pick:ClearAllPoints()
    pick:SetPoint("TOPRIGHT")
    pick:Show()
    header.pickLabel:ClearAllPoints()
    header.pickLabel:SetPoint("RIGHT", pick, "LEFT", -6, 0)
    header.pickLabel:SetShown(alt ~= nil)
  else
    header.pick:Hide()
    header.pickLabel:Hide()
  end

  header.action.textColor = nil
  if not searching and filter == "DELETE" and inBags > 0 then
    header.action:SetLabel("Delete these " .. inBags .. "…")
    header.action.textColor = C.red
    header.action:SetEnabled(true)
    header.action.tip = "Lists every item first. Nothing is deleted until you click Delete in that window."
    header.action.run = function() ns.ConfirmDeleteGroup(group) end
    header.action:Show()
    header.action:Paint()
  end
  if not searching and filter == "VENDOR" and inBags > 0 then
    header.action:SetLabel(ns.merchantOpen and ("Sell the " .. math.min(inBags, 12) .. " in your bags") or "Talk to a vendor to sell")
    header.action:SetEnabled(ns.merchantOpen and not ns.bankOpen)
    header.action.tip = "Sells up to 12 at a time, so every sale stays in the vendor's buyback tab."
    header.action.run = function() ns.SellGroup(group) end
    header.action:Show()
  end
  if clean then
    header:Hide() -- the clean message says it all
  else
    y = y + 30
  end

  -- Tag filter, in the Keep groups: All, then only the tags something here has.
  if filter ~= tagGroup or searching then tagFilter, tagGroup = nil, filter end
  local usedChips = 0
  if not searching and BROWSE[filter] then
    local n, order = {}, {}
    for _, e in ipairs(group) do
      for _, t in ipairs(e.v.tags or {}) do
        if not n[t] then n[t] = 0 order[#order + 1] = t end
        n[t] = n[t] + 1
      end
    end
    if #order > 0 then
      local rank = {}
      for i, t in ipairs(ns.TAG_ORDER) do rank[t] = i end
      table.sort(order, function(a, b)
        local ra, rb = rank[a] or 100, rank[b] or 100
        if ra ~= rb then return ra < rb end
        return a < b
      end)
      if tagFilter and not n[tagFilter] then tagFilter = nil end
      local shownTags = {}
      usedChips = 1
      local all = tagChip(page, 1)
      all.tag = nil
      all:SetLabel("All " .. #group)
      all:SetOn(tagFilter == nil)
      shownTags[1] = all
      for _, t in ipairs(order) do
        usedChips = usedChips + 1
        local b = tagChip(page, usedChips)
        b.tag = t
        b:SetLabel(t .. " " .. n[t])
        b:SetOn(tagFilter == t)
        shownTags[#shownTags + 1] = b
      end
      y = y + S.Flow(shownTags, page, width, 0, y, 4) + 10
      if tagFilter then
        local only = {}
        for _, e in ipairs(group) do
          for _, t in ipairs(e.v.tags or {}) do
            if t == tagFilter then only[#only + 1] = e break end
          end
        end
        group = only
      end
    end
  end
  for i = usedChips + 1, #tagChips do tagChips[i]:Hide() end

  -- One choice for everything listed, beside the group's own button.
  local all = header.setAll
  if not all then
    all = S.Button(header, "", function(self) ns.SetAllMenu(self, self.items) end, 12)
    all.tip = "Choose one thing for every item listed here. It asks first. Items a quest needs, and items you wrote a note on, are left out."
    header.setAll = all
  end
  all.items = ns.SetAllItems(group)
  all:SetShown(not clean and #all.items > 1)
  all:SetLabel("Set all " .. #all.items .. "…")
  local beside = header.pickLabel:IsShown() and header.pickLabel or header.pick:IsShown() and header.pick
    or header.action:IsShown() and header.action or nil
  all:ClearAllPoints()
  if beside then all:SetPoint("RIGHT", beside, "LEFT", -6, 0) else all:SetPoint("TOPRIGHT") end
  if all:IsShown() then beside = all end
  if beside then header.text:SetPoint("RIGHT", beside, "LEFT", -10, 0) else header.text:SetPoint("RIGHT") end

  -- Rows
  local used = 0
  for _, e in ipairs(group) do
    used = used + 1
    local r = row(page, used)
    local item = e.v.item
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetWidth(width)
    r.icon.itemID = e.id
    r.icon.tex:SetTexture(item.icon)
    local q = S.QualityColor(item.quality)
    r.icon.edge:SetColorTexture(q[1], q[2], q[3], 1)
    S.Stripe(r, used)
    r.itemID = e.id
    ns.PaintChoice(r.choice, e.id, item.name, e.v)
    r.choice:ClearAllPoints()
    r.choice:SetPoint("TOPRIGHT", -6, -8)
    r.wowhead.itemID, r.wowhead.itemName = e.id, item.name
    r.wowhead:ClearAllPoints()
    r.wowhead:SetPoint("RIGHT", r.choice, "LEFT", -4, 0)
    r.where:SetText(where(e.holding))
    r.where:ClearAllPoints()
    r.where:SetPoint("RIGHT", r.wowhead, "LEFT", -10, 0)
    -- Your tags follow the name, quietly.
    local tags = #(e.v.tags or {}) > 0 and not tagFilter and S.Paint("   " .. table.concat(e.v.tags, ", "), C.dim) or ""
    r.name:SetText(ns.Hi(item.name) .. (e.v.count > 1 and S.Paint("  ×" .. e.v.count, C.grey) or "") .. tags)
    r.name:SetTextColor(unpack(S.QualityText(item.quality)))
    -- Measured, not anchored: the words get what the buttons and "bags"/"bank" leave.
    local right = 6 + r.choice:GetWidth() + 4 + r.wowhead:GetWidth() + 10 + S.Measure(where(e.holding), 12) + 12
    local avail = width - TEXT_X - right
    r.name:SetWidth(avail)
    r.why:SetWidth(avail)
    local why = ns.RowReason(e.v)
    if searching and e.how == "quest" and e.matchQuest then
      local st = ns.Quests.Status(e.matchQuest)
      local where = st == "log" and "in your log" or st == "done" and "done" or "not started"
      why = S.Paint("Matches quest: ", C.quest) .. e.matchQuest.name .. " (" .. where .. ") · " .. why
    end
    r.why:SetText(ns.Hi(why))
    local nameH = r.name:GetStringHeight()
    local textH = nameH + 3 + r.why:GetStringHeight()
    local h = math.max(ICON + 2, textH) + 12
    r.name:ClearAllPoints()
    r.name:SetPoint("TOPLEFT", TEXT_X, -(h - textH) / 2)
    r.why:ClearAllPoints()
    r.why:SetPoint("TOPLEFT", TEXT_X, -((h - textH) / 2 + nameH + 3))
    r:SetHeight(h)
    r:Show()
    y = y + h
  end
  for i = used + 1, #rows do rows[i]:Hide() end

  if loading > 0 and def then
    y = y + 8
  end
  return y + 8
end

---------------------------------------------------------------------------
-- The auction alt list: every character that has logged in with Purrge, and none.
---------------------------------------------------------------------------

local altMenu, altCatcher
local function altRow(i)
  local r = altMenu.rows[i]
  if r then return r end
  r = CreateFrame("Button", nil, altMenu)
  r:SetHeight(22)
  r.hl = r:CreateTexture(nil, "BACKGROUND")
  r.hl:SetAllPoints()
  r.hl:SetColorTexture(C.hover[1], C.hover[2], C.hover[3], 1)
  r.hl:Hide()
  r.name = S.Text(r, 12)
  r.name:SetWordWrap(false)
  r.name:SetPoint("LEFT", 10, 0)
  r.note = S.Text(r, 12, C.dim)
  r.note:SetWordWrap(false)
  r.note:SetPoint("RIGHT", -10, 0)
  r:SetScript("OnEnter", function(self) self.hl:Show() end)
  r:SetScript("OnLeave", function(self) self.hl:Hide() end)
  r:SetScript("OnClick", function(self)
    if self.typing then
      self:Hide()
      altMenu.input.edit:SetText("")
      altMenu.input:Show()
      altMenu.input.edit:SetFocus()
      return
    end
    altMenu:Hide()
    ns.SetAuctionAlt(self.value)
  end)
  altMenu.rows[i] = r
  return r
end

function ns.OpenAltPicker(anchor)
  if not altMenu then
    altCatcher = CreateFrame("Button", nil, UIParent)
    altCatcher:SetAllPoints(UIParent)
    altCatcher:SetFrameStrata("DIALOG")
    altCatcher:SetScript("OnClick", function() altMenu:Hide() end)
    altMenu = CreateFrame("Frame", "PurrgeAltPicker", UIParent)
    altMenu:SetFrameStrata("DIALOG")
    altMenu:SetFrameLevel(altCatcher:GetFrameLevel() + 10)
    altMenu:EnableMouse(true)
    S.Box(altMenu, C.menu, C.border)
    altMenu:SetScript("OnHide", function() altCatcher:Hide() end)
    tinsert(UISpecialFrames, "PurrgeAltPicker")
    altMenu.rows = {}
    altMenu.sep = altMenu:CreateTexture(nil, "ARTWORK")
    altMenu.sep:SetColorTexture(unpack(C.line))
    S.ThinH(altMenu.sep)
    altMenu.hint = S.Text(altMenu, 12, C.dim)
    altMenu:Hide() -- new frames start out shown, and then the first click would close it
  end
  if altMenu:IsShown() then altMenu:Hide() return end

  local me, picked = ns.CharName(), ns.db.ui.auctionAlt
  local names = {}
  for name in pairs(ns.db.chars) do names[#names + 1] = name end
  table.sort(names)
  local items = {}
  for _, name in ipairs(names) do
    local lvl = ns.db.chars[name].level
    items[#items + 1] = { value = name, text = name,
      note = name == picked and "picked" or name == me and "you" or (lvl and tostring(lvl) or "") }
  end
  -- A name you typed (a character on another WoW account) shows while it's picked.
  if picked and not ns.db.chars[picked] then
    items[#items + 1] = { value = picked, text = picked, note = "picked" }
  end

  -- Width measured from the words, never narrower than the button it opens from.
  local w = anchor:GetWidth()
  for _, it in ipairs(items) do w = math.max(w, 10 + S.Measure(it.text, 12) + 16 + S.Measure(it.note, 12) + 10) end
  w = math.max(w, 10 + S.Measure("No auction alt", 12) + 10)
  w = math.max(w, 10 + S.Measure("Type a name…", 12) + 16 + S.Measure("other account", 12) + 10)
  local hintText = "Characters on this WoW account show here once they've logged in with Purrge. For one on another account, type its first and last name."
  w = math.max(w, 200)
  local px = S.Px(altMenu)

  local y = 4
  for i, it in ipairs(items) do
    local r = altRow(i)
    r.value, r.typing = it.value, nil
    r.name:SetText(it.text)
    r.name:SetTextColor(unpack(it.value == picked and C.accent or C.text))
    r.note:SetText(it.note)
    r.note:SetTextColor(unpack(it.value == picked and C.accent or C.dim))
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", px, -y)
    r:SetWidth(w - 2 * px)
    r:Show()
    y = y + 22
  end
  altMenu.sep:ClearAllPoints()
  altMenu.sep:SetPoint("TOPLEFT", 8, -(y + 4))
  altMenu.sep:SetPoint("TOPRIGHT", -8, -(y + 4))
  y = y + 9
  local none = altRow(#items + 1)
  none.value, none.typing = nil, nil
  none.name:SetText("No auction alt")
  none.name:SetTextColor(unpack(picked and C.dim or C.accent))
  none.note:SetText("")
  none:ClearAllPoints()
  none:SetPoint("TOPLEFT", px, -y)
  none:SetWidth(w - 2 * px)
  none:Show()
  y = y + 22
  -- Type a name: for a character on another WoW account, which Purrge can't see.
  local typeRow = altRow(#items + 2)
  typeRow.value = nil
  typeRow.typing = true
  typeRow.name:SetText("Type a name…")
  typeRow.name:SetTextColor(unpack(C.text))
  typeRow.note:SetText("other account")
  typeRow:ClearAllPoints()
  typeRow:SetPoint("TOPLEFT", px, -y)
  typeRow:SetWidth(w - 2 * px)
  typeRow:Show()
  if not altMenu.input then
    local box = CreateFrame("Frame", nil, altMenu)
    box:SetHeight(22)
    S.OnAccent(function() S.Box(box, C.panel, C.accent) end)
    local edit = CreateFrame("EditBox", nil, box)
    edit:SetPoint("TOPLEFT", 8, -2)
    edit:SetPoint("BOTTOMRIGHT", -8, 2)
    edit:SetFont(S.Font(), 12, "")
    edit:SetTextColor(unpack(C.text))
    edit:SetAutoFocus(false)
    edit:SetMaxLetters(32) -- room for a first and last name
    edit:SetScript("OnEnterPressed", function(self)
      -- "chasing  aimee" -> "Chasing Aimee": mail needs the last name too.
      local words = {}
      for word in (self:GetText() or ""):gmatch("%S+") do
        words[#words + 1] = word:sub(1, 1):upper() .. word:sub(2):lower()
      end
      self:ClearFocus()
      altMenu:Hide()
      if #words > 0 then ns.SetAuctionAlt(table.concat(words, " ")) end
    end)
    edit:SetScript("OnEscapePressed", function(self) self:ClearFocus() altMenu:Hide() end)
    box.edit = edit
    box:Hide()
    altMenu.input = box
  end
  altMenu.input:ClearAllPoints()
  altMenu.input:SetPoint("TOPLEFT", 4, -y)
  altMenu.input:SetWidth(w - 8)
  altMenu.input:Hide()
  y = y + 22
  for i = #items + 3, #altMenu.rows do altMenu.rows[i]:Hide() end
  altMenu.hint:ClearAllPoints()
  altMenu.hint:SetPoint("TOPLEFT", 10, -(y + 6))
  altMenu.hint:SetWidth(w - 20)
  altMenu.hint:SetText(hintText)
  y = y + 6 + altMenu.hint:GetStringHeight() + 8

  altMenu:SetSize(w, y)
  altMenu:ClearAllPoints()
  altMenu:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -4)
  altCatcher:Show()
  altMenu:Show()
end
