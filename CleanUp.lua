-- Clean up tab: every item you hold, grouped by verdict, with the reason and what to do.

local _, ns = ...
local S = ns.Style
local C = S.colors

local tab = { label = "Clean up" }
ns.AddTab(tab)

local ACTION_ORDER = { "DELETE", "VENDOR", "AUCTION", "ALT", "OPTIONAL", "CHECK", "CALL", "KEPT", "KEEP" }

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
local dot, cleanText, cleanSub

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
    chips[i] = b
  end
  return b
end

lightRow = function(r)
  if r.itemID then ns.ShowInBags(r.itemID) end
end
unlightRow = function(r)
  if not r:IsMouseOver() then ns.HideInBags() end
end

local function row(page, i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Frame", nil, page)
  r.line = r:CreateTexture(nil, "ARTWORK")
  r.line:SetColorTexture(unpack(C.line))
  r.line:SetPoint("TOPLEFT")
  r.line:SetPoint("TOPRIGHT")
  r.line:SetHeight(1)
  r.icon = CreateFrame("Button", nil, r)
  r.icon:SetSize(28, 28)
  r.icon:SetPoint("TOPLEFT", 0, -7)
  r.icon.tex = r.icon:CreateTexture(nil, "ARTWORK")
  r.icon.tex:SetAllPoints()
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
  r.choice:HookScript("OnEnter", function() lightRow(r) end)
  r.choice:HookScript("OnLeave", function() unlightRow(r) end)
  -- Wowhead: a square link icon, so the name gets the room a word would take.
  r.wowhead = S.Button(r, "", function(self) ns.ShowWowhead(self.itemID, self.itemName) end, 12)
  r.wowhead:SetWidth(r.wowhead:GetHeight())
  r.wowhead.icon = r.wowhead:CreateTexture(nil, "OVERLAY")
  r.wowhead.icon:SetTexture("Interface\\AddOns\\Purrge\\Media\\Link")
  r.wowhead.icon:SetSize(14, 14)
  r.wowhead.icon:SetPoint("CENTER")
  r.wowhead.icon:SetVertexColor(unpack(C.text))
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

-- A tag label: a small outlined box, in the tag's color.
local TAG_SIZE, TAG_H, TAG_PAD = 11, 17, 6
local function tagColor(t) return ns.TAG_COLOR[t] or ns.TAG_MINE end
local function tagWidth(t) return S.Measure(t, TAG_SIZE) + 2 * TAG_PAD end
local function tagBox(r, i)
  r.tagBoxes = r.tagBoxes or {}
  local b = r.tagBoxes[i]
  if b then return b end
  b = CreateFrame("Frame", nil, r)
  b:SetHeight(TAG_H)
  b.text = S.Text(b, TAG_SIZE)
  b.text:SetWordWrap(false)
  b.text:SetPoint("CENTER", 0, 0)
  r.tagBoxes[i] = b
  return b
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
    b.outlineOn = true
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
    offer.edge:SetPoint("TOPLEFT", 1, -1)
    offer.edge:SetPoint("BOTTOMLEFT", 1, 1)
    offer.edge:SetWidth(3)
    offer.edge:SetColorTexture(unpack(C.teal))
    offer.line = S.Text(offer, 13)
    offer.ask = S.Text(offer, 12, C.dim)
    offer.yes = S.Button(offer, "Make it a rule", function() ns.AnswerRuleOffer(offer.s, "yes") end, 12)
    offer.yes.outlineOn = true
    offer.yes:SetOn(true, C.teal)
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
    if searchFilter and not counts[searchFilter] then searchFilter = nil end
  else
    searchFilter = nil
  end

  -- Pick a filter: a Keep group you clicked, else the saved one, else the first group
  -- with something to do. Nothing to do and nothing clicked: the tab says so.
  local filter = browsing
  if not filter or not counts[filter] then
    browsing = nil
    filter = ns.db.ui.filter
    if not filter or BROWSE[filter] or not counts[filter] then
      filter = nil
      for _, key in ipairs(ACTION_ORDER) do
        if counts[key] and not BROWSE[key] then filter = key break end
      end
    end
  end
  local clean = not searching and not filter and loading == 0

  -- Verdict chips: only groups with something in them; Keep groups last, after a dot.
  local shown, n, dotShown = {}, 0, false
  for _, key in ipairs(ACTION_ORDER) do
    if counts[key] then
      if BROWSE[key] and n > 0 and not dotShown and not clean then
        dotShown = true
        dot = dot or S.Button(page, "·", nil, 12)
        dot.plainWhenOff = true
        dot:Disable()
        shown[#shown + 1] = dot
      end
      n = n + 1
      local b = chip(page, n)
      local def = ns.VERDICT[key]
      b.key = key
      b:SetLabel(counts[key] .. "  " .. def.label)
      b.textColor = { def.color[1], def.color[2], def.color[3], 1 }
      b:SetOn(key == (searching and searchFilter or filter), { def.color[1], def.color[2], def.color[3], 1 })
      b:Show()
      shown[#shown + 1] = b
    end
  end
  for i = n + 1, #chips do chips[i]:Hide() end
  if dot then dot:SetShown(dotShown) end

  local y = searching and 0 or drawOffer(page, width)
  if not searching and offer then offer:SetShown(y > 0) elseif offer then offer:Hide() end
  if clean then
    cleanText = cleanText or S.Text(page, 14, C.teal)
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
  y = y + (#shown > 0 and S.Flow(shown, page, width, 0, y, 4) or 0) + 14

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
    if (searching and (not searchFilter or e.v.key == searchFilter)) or (not searching and e.v.key == filter) then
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
    if def then
      header.text:SetTextColor(def.color[1], def.color[2], def.color[3], 1)
    else
      header.text:SetTextColor(unpack(C.text))
    end
    local what = #group == 0 and "Nothing matches" or (#group .. (#group == 1 and " item matches" or " items match"))
    header.text:SetText(what .. " \"" .. ns.SearchTerm() .. "\"" .. (def and (" · " .. def.label) or ""))
  elseif def then
    header.text:SetTextColor(def.color[1], def.color[2], def.color[3], 1)
    local text = def.label .. " · " .. #group .. (#group == 1 and " item" or " items")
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
    header.pick = S.Button(header, "", function(self) ns.OpenAltPicker(self) end, 12)
    header.pick.chev = header.pick:CreateTexture(nil, "OVERLAY")
    header.pick.chev:SetTexture("Interface\\AddOns\\Purrge\\Media\\Mark-arrow")
    header.pick.chev:SetSize(10, 10)
    header.pick.chev:SetRotation(-math.pi / 2) -- the right-pointing arrow, turned to point down
    header.pick.chev:SetVertexColor(unpack(C.dim))
    header.pick.chev:SetPoint("RIGHT", -8, 0)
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
    pick:SetLabel(alt or "Pick an auction alt")
    pick.label:ClearAllPoints()
    pick.label:SetPoint("LEFT", 10, 0)
    pick:SetWidth(10 + S.Measure(alt or "Pick an auction alt", 12) + 6 + 10 + 8)
    pick.tip = "If you mail things to one character to sell, pick it here. Purrge then offers it beside your crafters."
    pick:ClearAllPoints()
    pick:SetPoint("TOPRIGHT")
    pick:Show()
    header.pickLabel:ClearAllPoints()
    header.pickLabel:SetPoint("RIGHT", pick, "LEFT", -6, 0)
    header.pickLabel:SetShown(alt ~= nil)
    header.text:SetPoint("RIGHT", alt and header.pickLabel or pick, "LEFT", -10, 0)
  else
    header.pick:Hide()
    header.pickLabel:Hide()
    header.text:SetPoint("RIGHT", header.action, "LEFT", -10, 0)
  end

  header.action.textColor = nil
  if not searching and filter == "DELETE" and inBags > 0 then
    header.action:SetLabel("Delete these " .. inBags .. "…")
    header.action.textColor = { 1.00, 0.55, 0.50, 1 }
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
      all:SetOn(tagFilter == nil, C.teal)
      shownTags[1] = all
      for _, t in ipairs(order) do
        usedChips = usedChips + 1
        local b = tagChip(page, usedChips)
        local c = tagColor(t)
        b.tag = t
        b:SetLabel(t .. " " .. n[t])
        b:SetOn(tagFilter == t, { c[1], c[2], c[3], 1 })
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
    r.itemID = e.id
    ns.PaintChoice(r.choice, e.id, item.name, e.v)
    r.choice:ClearAllPoints()
    r.choice:SetPoint("TOPRIGHT", 0, -8)
    r.wowhead.itemID, r.wowhead.itemName = e.id, item.name
    r.wowhead:ClearAllPoints()
    r.wowhead:SetPoint("RIGHT", r.choice, "LEFT", -4, 0)
    r.where:SetText(where(e.holding))
    r.where:ClearAllPoints()
    r.where:SetPoint("RIGHT", r.wowhead, "LEFT", -10, 0)
    r.name:SetText(ns.Hi(item.name) .. (e.v.count > 1 and ("  ×" .. e.v.count) or ""))
    r.name:SetTextColor(unpack(S.QualityColor(item.quality)))
    r.name:ClearAllPoints()
    r.name:SetPoint("TOPLEFT", 38, -12)
    -- Measured, not anchored: the name gets what the buttons and "bags"/"bank" leave.
    local right = r.choice:GetWidth() + 4 + r.wowhead:GetWidth() + 10 + S.Measure(where(e.holding), 12) + 10
    local avail = width - 38 - right
    r.name:SetWidth(avail)
    local nameH = math.max(15, r.name:GetStringHeight())
    -- Tags follow the name when both fit on its line; otherwise they get a line of their own.
    local tags = e.v.tags or {}
    local tagsW = 0
    for _, t in ipairs(tags) do tagsW = tagsW + 6 + tagWidth(t) end
    local plainW = S.Measure(item.name .. (e.v.count > 1 and ("  ×" .. e.v.count) or ""), 13)
    local inline = plainW + tagsW <= avail
    local tx, ty = inline and (38 + plainW + 6) or 38, inline and -11 or -(12 + nameH + 4)
    local tagH = (#tags > 0 and not inline) and (TAG_H + 4) or 0
    for i, t in ipairs(tags) do
      local b = tagBox(r, i)
      local w = tagWidth(t)
      if not inline and tx > 38 and tx + w > width then
        tx, ty, tagH = 38, ty - (TAG_H + 4), tagH + TAG_H + 4
      end
      local c = tagColor(t)
      S.Box(b, C.bg, { c[1] * 0.45, c[2] * 0.45, c[3] * 0.45, 1 })
      b.text:SetText(t)
      b.text:SetTextColor(c[1], c[2], c[3], 1)
      b:SetWidth(w)
      b:ClearAllPoints()
      b:SetPoint("TOPLEFT", tx, ty)
      b:Show()
      tx = tx + w + 6
    end
    for i = #tags + 1, #(r.tagBoxes or {}) do r.tagBoxes[i]:Hide() end
    nameH = nameH + tagH
    r.why:ClearAllPoints()
    r.why:SetPoint("TOPLEFT", 38, -(12 + nameH + 7))
    r.why:SetWidth(width - 38)
    local why = e.v.why or ""
    if searching and e.how == "quest" and e.matchQuest then
      local st = ns.Quests.Status(e.matchQuest)
      local where = st == "log" and "in your log" or st == "done" and "done" or "not started"
      why = "|cfff0c14bMatches quest:|r " .. e.matchQuest.name .. " (" .. where .. ") · " .. why
    end
    r.why:SetText(ns.Hi(why))
    local h = 12 + nameH + 7 + r.why:GetStringHeight() + 8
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
    S.Box(altMenu, { 0.06, 0.07, 0.08, 0.98 }, C.line)
    altMenu:SetScript("OnHide", function() altCatcher:Hide() end)
    tinsert(UISpecialFrames, "PurrgeAltPicker")
    altMenu.rows = {}
    altMenu.sep = altMenu:CreateTexture(nil, "ARTWORK")
    altMenu.sep:SetColorTexture(unpack(C.line))
    altMenu.sep:SetHeight(1)
    altMenu.hint = S.Text(altMenu, 12, C.dim)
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

  local y = 4
  for i, it in ipairs(items) do
    local r = altRow(i)
    r.value, r.typing = it.value, nil
    r.name:SetText(it.text)
    r.name:SetTextColor(unpack(it.value == picked and C.gold or C.text))
    r.note:SetText(it.note)
    r.note:SetTextColor(unpack(it.value == picked and C.gold or C.dim))
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 1, -y)
    r:SetWidth(w - 2)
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
  none.name:SetTextColor(unpack(picked and C.dim or C.gold))
  none.note:SetText("")
  none:ClearAllPoints()
  none:SetPoint("TOPLEFT", 1, -y)
  none:SetWidth(w - 2)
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
  typeRow:SetPoint("TOPLEFT", 1, -y)
  typeRow:SetWidth(w - 2)
  typeRow:Show()
  if not altMenu.input then
    local box = CreateFrame("Frame", nil, altMenu)
    box:SetHeight(22)
    S.Box(box, C.panel, C.gold)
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
