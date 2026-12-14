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
  r.icon:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetItemByID(self.itemID)
    GameTooltip:Show()
  end)
  r.icon:SetScript("OnLeave", function() GameTooltip:Hide() end)
  r.keep = S.Button(r, "Keep", function(self) ns.KeepDialog(self.itemID, self.itemName) end, 12)
  r.delete = S.Button(r, "Delete", function(self) ns.ConfirmDelete(self.itemID) end, 12)
  r.delete.textColor = { 1.00, 0.55, 0.50, 1 }
  -- Mark: shows the item's mark in the bags; click to pick another.
  r.mark = S.Button(r, "Mark", function(self) ns.OpenMarkPicker(self, self.itemID, self.itemName) end, 12)
  r.mark.tip = "Pick the mark this item shows in your bags, on all your characters."
  r.mark.icon = r.mark:CreateTexture(nil, "OVERLAY")
  r.mark.icon:SetSize(12, 12)
  r.mark.icon:SetPoint("LEFT", 10, 0)
  r.mark.label:ClearAllPoints()
  r.mark.label:SetPoint("LEFT", r.mark.icon, "RIGHT", 6, 0)
  r.mark.fixedWidth = 10 + 12 + 6 + S.Measure("Mark", 12) + 10
  -- Wowhead: a square link icon, so the name gets the room a word would take.
  r.wowhead = S.Button(r, "", function(self) ns.ShowWowhead(self.itemID, self.itemName) end, 12)
  r.wowhead:SetWidth(r.wowhead:GetHeight())
  r.wowhead.icon = r.wowhead:CreateTexture(nil, "OVERLAY")
  r.wowhead.icon:SetTexture("Interface\\AddOns\\Purrge\\Media\\Link")
  r.wowhead.icon:SetSize(14, 14)
  r.wowhead.icon:SetPoint("CENTER")
  r.wowhead.icon:SetVertexColor(unpack(C.text))
  r.wowhead.tip = "Wowhead: shows this item's link, ready to copy into your browser."
  r.where = S.Text(r, 12, C.dim)
  r.where:SetWordWrap(false)
  r.name = S.Text(r, 13) -- wraps to a second line when it doesn't fit; never cut off
  r.why = S.Text(r, 12, C.dim)
  rows[i] = r
  return r
end

local searchFilter -- while searching, a verdict chip narrows the results; nil = all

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

  local y = 0
  if clean then
    cleanText = cleanText or S.Text(page, 14, C.teal)
    cleanSub = cleanSub or S.Text(page, 12, C.dim)
    cleanText:ClearAllPoints()
    cleanText:SetPoint("TOPLEFT", 0, -4)
    cleanText:SetWidth(width)
    cleanText:SetText("Your bags are clean.")
    cleanSub:ClearAllPoints()
    cleanSub:SetPoint("TOPLEFT", 0, -(4 + cleanText:GetStringHeight() + 6))
    cleanSub:SetWidth(width)
    cleanSub:SetText("Nothing to delete, vendor, put on the auction house, send to an alt, or check.")
    cleanText:Show()
    cleanSub:Show()
    y = 4 + cleanText:GetStringHeight() + 6 + cleanSub:GetStringHeight() + 12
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
    r.keep.itemID, r.keep.itemName = e.id, item.name
    r.keep:SetLabel(e.v.mark and "Kept" or "Keep")
    r.keep:SetOn(e.v.mark ~= nil)
    r.delete.itemID = e.id
    local k = searching and e.v.key or filter
    local canDelete = e.holding.bags and (k == "DELETE" or k == "VENDOR" or k == "AUCTION" or k == "OPTIONAL" or k == "CALL")
    r.delete:SetShown(canDelete and true or false)
    r.keep:ClearAllPoints()
    r.keep:SetPoint("TOPRIGHT", 0, -8)
    -- Mark button, with the icon the item shows now (none when it shows no mark).
    r.mark.itemID, r.mark.itemName = e.id, item.name
    r.mark:SetWidth(r.mark.fixedWidth)
    local _, markTex, markColor = ns.MarkForItem(e.id)
    if markTex then
      local c = markColor or { 1, 1, 1 }
      r.mark.icon:SetTexture(markTex)
      r.mark.icon:SetVertexColor(c[1], c[2], c[3], 1)
      r.mark.icon:Show()
    else
      r.mark.icon:Hide()
    end
    r.wowhead.itemID, r.wowhead.itemName = e.id, item.name
    r.wowhead:ClearAllPoints()
    r.wowhead:SetPoint("RIGHT", r.keep, "LEFT", -4, 0)
    r.mark:ClearAllPoints()
    r.mark:SetPoint("RIGHT", r.wowhead, "LEFT", -4, 0)
    local leftOfKeep = r.mark
    r.delete:ClearAllPoints()
    r.delete:SetPoint("RIGHT", leftOfKeep, "LEFT", -4, 0)
    r.where:SetText(where(e.holding))
    r.where:ClearAllPoints()
    r.where:SetPoint("RIGHT", canDelete and r.delete or leftOfKeep, "LEFT", -10, 0)
    r.name:SetText(ns.Hi(item.name) .. (e.v.count > 1 and ("  ×" .. e.v.count) or ""))
    r.name:SetTextColor(unpack(S.QualityColor(item.quality)))
    r.name:ClearAllPoints()
    r.name:SetPoint("TOPLEFT", 38, -12)
    -- Measured, not anchored: the name gets what the buttons and "bags"/"bank" leave.
    local right = r.keep:GetWidth() + 4 + r.wowhead:GetWidth() + 4 + r.mark.fixedWidth
      + (canDelete and (r.delete:GetWidth() + 4) or 0) + 10 + S.Measure(where(e.holding), 12) + 10
    r.name:SetWidth(width - 38 - right)
    local nameH = math.max(15, r.name:GetStringHeight())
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
