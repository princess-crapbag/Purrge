-- Settings tab: bag marks (switch each kind on or off, bring back marks changed on single
-- items), the Wowhead link key, and how the window looks when you can drag it.

local _, ns = ...
local S = ns.Style
local C = S.colors

local tab = { label = "Settings", settings = true } -- opened from the cog in the title bar
ns.AddTab(tab)

local rows, hiddenRows = {}, {}
local intro, warn, hiddenHead, hiddenNone, marksHead

local ROW_H, ICON = 30, 18

-- The On/Off button is as wide as the wider of its two words, so it never jumps.
local function toggleWidth()
  return math.max(S.Measure("On", 12), S.Measure("Off", 12)) + 20
end

local function kindRow(page, i)
  local r = rows[i]
  if r then return r end
  r = CreateFrame("Frame", nil, page)
  r.line = r:CreateTexture(nil, "ARTWORK")
  r.line:SetColorTexture(unpack(C.line))
  r.line:SetPoint("TOPLEFT")
  r.line:SetPoint("TOPRIGHT")
  r.line:SetHeight(1)
  r.swatch = CreateFrame("Frame", nil, r)
  r.swatch:SetSize(ICON + 4, ICON + 4)
  r.swatch:SetPoint("LEFT", 0, 0)
  S.Box(r.swatch, { 0.04, 0.05, 0.06, 1 }, C.line)
  r.icon = r.swatch:CreateTexture(nil, "OVERLAY")
  r.icon:SetPoint("CENTER")
  r.label = S.Text(r, 13)
  r.label:SetWordWrap(false)
  r.label:SetPoint("LEFT", r.swatch, "RIGHT", 10, 0)
  r.toggle = S.Button(r, "On", function(self)
    ns.SetMarkOn(self.key, not ns.MarkOn(self.key))
    ns.Refresh()
  end, 12)
  r.toggle:SetPoint("RIGHT", 0, 0)
  r.label:SetPoint("RIGHT", r.toggle, "LEFT", -10, 0)
  rows[i] = r
  return r
end

local function hiddenRow(page, i)
  local r = hiddenRows[i]
  if r then return r end
  r = CreateFrame("Frame", nil, page)
  r.name = S.Text(r, 13)
  r.name:SetWordWrap(false)
  r.name:SetPoint("LEFT", 0, 0)
  r.reset = S.Button(r, "Reset", function(self) ns.SetMarkPick(self.itemID, nil, nil) end, 12)
  r.reset.tip = "Let Purrge decide again."
  r.reset:SetPoint("RIGHT", 0, 0)
  r.what = S.Text(r, 12, C.dim)
  r.what:SetWordWrap(false)
  r.what:SetJustifyH("RIGHT")
  r.what:SetPoint("RIGHT", r.reset, "LEFT", -10, 0)
  r.icon = r:CreateTexture(nil, "OVERLAY")
  r.icon:SetSize(12, 12)
  r.icon:SetPoint("RIGHT", r.what, "LEFT", -6, 0)
  r.name:SetPoint("RIGHT", r.icon, "LEFT", -10, 0)
  hiddenRows[i] = r
  return r
end

-- A rule or suggestion row: the kind of item, what happens, and one button.
local ruleRows, goodRows = {}, {}
local function ruleRow(page, i, store)
  store = store or ruleRows
  local r = store[i]
  if r then return r end
  r = CreateFrame("Frame", nil, page)
  r.line = r:CreateTexture(nil, "ARTWORK")
  r.line:SetColorTexture(unpack(C.line))
  r.line:SetPoint("TOPLEFT")
  r.line:SetPoint("TOPRIGHT")
  r.line:SetHeight(1)
  r.name = S.Text(r, 13)
  r.name:SetWordWrap(false)
  r.name:SetPoint("LEFT", 0, 0)
  r.button = S.Button(r, "", function(self) if self.run then self.run() end end, 12)
  r.button:SetPoint("RIGHT", 0, 0)
  r.what = S.Text(r, 12, C.teal)
  r.what:SetWordWrap(false)
  r.what:SetJustifyH("RIGHT")
  r.note = S.Text(r, 12, C.dim)
  r.note:SetWordWrap(false)
  r.note:SetJustifyH("RIGHT")
  store[i] = r
  return r
end

-- How many items you hold of one kind.
local function heldOf(familyKey)
  local n = 0
  for itemID in pairs(ns.Holdings()) do
    local f = ns.RuleFamily(itemID)
    if f and f.key == familyKey then n = n + 1 end
  end
  return n
end

-- Your rules, then what your choices suggest. Returns the height used.
local rulesHead, rulesIntro, rulesNone
local function drawRules(page, width, y0)
  rulesHead = rulesHead or S.Text(page, 14)
  rulesIntro = rulesIntro or S.Text(page, 12, C.dim)
  rulesNone = rulesNone or S.Text(page, 12, C.dim)
  local y = y0
  rulesHead:ClearAllPoints()
  rulesHead:SetPoint("TOPLEFT", 0, -y)
  rulesHead:SetText("Your rules")
  y = y + rulesHead:GetStringHeight() + 6
  rulesIntro:ClearAllPoints()
  rulesIntro:SetPoint("TOPLEFT", 0, -y)
  rulesIntro:SetWidth(width)
  rulesIntro:SetText("A rule decides every item of one kind, on all your characters. A choice you make on one item, "
    .. "and what you did with it last time, still come first, and so does a quest that needs it.")
  y = y + rulesIntro:GetStringHeight() + 8

  local list = {}
  local keys = {}
  for key in pairs(ns.Rules()) do keys[#keys + 1] = key end
  table.sort(keys)
  for _, key in ipairs(keys) do
    local f, rule = ns.FAMILY[key], ns.Rules()[key]
    if f then
      local n = heldOf(key)
      list[#list + 1] = { name = f.label, what = ns.ChoiceLabel(rule.kind), note = n .. " held",
        button = "Remove", tip = "Stop deciding " .. f.label:lower() .. " by a rule.", run = function() ns.SetRule(key, nil) end }
    end
  end
  for _, sug in ipairs(ns.RuleSuggestions()) do
    local key, kind = sug.family.key, sug.kind
    list[#list + 1] = { name = sug.family.label, what = ns.ChoiceLabel(kind), note = sug.n .. " of " .. sug.of .. " picked",
      dim = true, button = "Make it a rule", tip = "Suggested from your choices. Not a rule yet.",
      run = function() ns.SetRule(key, kind) end }
  end

  -- Columns measured: the button, then what happens, then the note; the name gets the rest.
  local btnW, whatW, noteW = 0, 0, 0
  for i, e in ipairs(list) do
    local r = ruleRow(page, i)
    r.button:SetLabel(e.button)
    btnW = math.max(btnW, r.button:GetWidth())
    whatW = math.max(whatW, S.Measure(e.what, 12))
    noteW = math.max(noteW, S.Measure(e.note, 12))
  end
  for i, e in ipairs(list) do
    local r = ruleRow(page, i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetSize(width, ROW_H)
    r.button:SetWidth(btnW)
    r.button.tip, r.button.run = e.tip, e.run
    r.what:ClearAllPoints()
    r.what:SetPoint("RIGHT", r.button, "LEFT", -12, 0)
    r.what:SetWidth(whatW)
    r.what:SetText(e.what)
    r.what:SetTextColor(unpack(e.dim and C.dim or C.teal))
    r.note:ClearAllPoints()
    r.note:SetPoint("RIGHT", r.what, "LEFT", -12, 0)
    r.note:SetWidth(noteW)
    r.note:SetText(e.note)
    r.name:SetWidth(width - btnW - 12 - whatW - 12 - noteW - 12)
    r.name:SetText(e.name)
    r.name:SetTextColor(unpack(e.dim and C.dim or C.text))
    r:Show()
    y = y + ROW_H
  end
  for i = #list + 1, #ruleRows do ruleRows[i]:Hide() end
  rulesNone:ClearAllPoints()
  rulesNone:SetPoint("TOPLEFT", 0, -y)
  rulesNone:SetWidth(width)
  if #list == 0 then
    rulesNone:SetText("None yet. When you choose the same thing for three items of one kind, Clean up offers a rule.")
    rulesNone:Show()
    y = y + rulesNone:GetStringHeight()
  else
    rulesNone:Hide()
  end
  return y - y0
end

-- Quests you skip for good: the war effort as one row, then each other quest.
local goodHead, goodIntro, goodNone
local function drawSkipsForGood(page, width, y0)
  goodHead = goodHead or S.Text(page, 14)
  goodIntro = goodIntro or S.Text(page, 12, C.dim)
  goodNone = goodNone or S.Text(page, 12, C.dim)
  local y = y0
  goodHead:ClearAllPoints()
  goodHead:SetPoint("TOPLEFT", 0, -y)
  goodHead:SetText("Quests you skip for good")
  y = y + goodHead:GetStringHeight() + 6
  goodIntro:ClearAllPoints()
  goodIntro:SetPoint("TOPLEFT", 0, -y)
  goodIntro:SetWidth(width)
  goodIntro:SetText("Purrge leaves these out everywhere, on all your characters: it stops keeping items for them, and they never "
    .. "come up in Heading out or Turn-ins. Skip… in Heading out, or an item's menu in Clean up, adds one.")
  y = y + goodIntro:GetStringHeight() + 8

  local list, war = {}, {}
  for id, name in pairs(ns.SkipsForGood()) do
    if name:find("^The Alliance Needs") or name:find("^The Horde Needs") then
      war[#war + 1] = name
    else
      list[#list + 1] = { name = name, note = "", run = function() ns.UnskipForGood(id) end,
        tip = "Purrge counts this quest again." }
    end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  if #war > 0 then
    table.insert(list, 1, { name = "The war effort", note = #war .. (#war == 1 and " quest" or " quests"),
      run = function() ns.UnskipWarEffort() end, tip = "Purrge counts every war effort quest again." })
  end
  local btnW, noteW = 0, 0
  for i, e in ipairs(list) do
    local r = ruleRow(page, i, goodRows)
    r.button:SetLabel("Bring back")
    btnW = math.max(btnW, r.button:GetWidth())
    noteW = math.max(noteW, S.Measure(e.note, 12))
  end
  for i, e in ipairs(list) do
    local r = ruleRow(page, i, goodRows)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetSize(width, ROW_H)
    r.button:SetWidth(btnW)
    r.button.tip, r.button.run = e.tip, e.run
    r.what:SetText("")
    r.what:SetWidth(1)
    r.what:ClearAllPoints()
    r.what:SetPoint("RIGHT", r.button, "LEFT", 0, 0)
    r.note:ClearAllPoints()
    r.note:SetPoint("RIGHT", r.button, "LEFT", -12, 0)
    r.note:SetWidth(noteW)
    r.note:SetText(e.note)
    r.name:SetWidth(width - btnW - 12 - noteW - 12)
    r.name:SetText(e.name)
    r.name:SetTextColor(unpack(C.text))
    r:Show()
    y = y + ROW_H
  end
  for i = #list + 1, #goodRows do goodRows[i]:Hide() end
  goodNone:ClearAllPoints()
  goodNone:SetPoint("TOPLEFT", 0, -y)
  goodNone:SetWidth(width)
  if #list == 0 then
    goodNone:SetText("None. The war effort and other repeatable hand-ins can be skipped for good.")
    goodNone:Show()
    y = y + goodNone:GetStringHeight()
  else
    goodNone:Hide()
  end
  return y - y0
end

-- The words for a picked mark.
local function pickLabel(pick)
  if pick.kind == "none" then return "no mark" end
  if ns.CHOICE_KEY[pick.kind] then return ns.LowerFirst(ns.ChoiceLabel(pick.kind)) end
  for _, c in ipairs(ns.MARK_CHOICES) do
    if c[1] == pick.kind and c[2] == pick.variant then return c[3]:lower() end
  end
  return pick.kind
end

function tab.Draw(page, width)
  -- Mailing: the auction alt, always here. Clean up's picker hides with its group.
  local mail = page.mailing
  if not mail then
    mail = CreateFrame("Frame", nil, page)
    mail.head = S.Text(mail, 14)
    mail.head:SetPoint("TOPLEFT")
    mail.head:SetText("Mailing")
    mail.line = mail:CreateTexture(nil, "ARTWORK")
    mail.line:SetColorTexture(unpack(C.line))
    mail.line:SetHeight(1)
    mail.label = S.Text(mail, 13)
    mail.label:SetText("Auction alt")
    mail.hint = S.Text(mail, 12, C.dim)
    mail.hint:SetText("The character you mail things to for selling. Saved for all your characters.")
    mail.pick = S.Button(mail, "", function(self) ns.OpenAltPicker(self) end, 12)
    mail.pick.chev = mail.pick:CreateTexture(nil, "OVERLAY")
    mail.pick.chev:SetTexture("Interface\\AddOns\\Purrge\\Media\\Mark-arrow")
    mail.pick.chev:SetSize(10, 10)
    mail.pick.chev:SetRotation(-math.pi / 2)
    mail.pick.chev:SetVertexColor(unpack(C.dim))
    mail.pick.chev:SetPoint("RIGHT", -8, 0)
    page.mailing = mail
  end
  mail:ClearAllPoints()
  mail:SetPoint("TOPLEFT")
  mail:SetWidth(width)
  local my = mail.head:GetStringHeight() + 6
  mail.line:ClearAllPoints()
  mail.line:SetPoint("TOPLEFT", 0, -my)
  mail.line:SetPoint("TOPRIGHT", 0, -my)
  my = my + 7
  local altText = ns.db.ui.auctionAlt or "Pick an auction alt"
  mail.pick:SetLabel(altText)
  mail.pick:SetWidth(10 + S.Measure(altText, 12) + 6 + 10 + 8)
  mail.pick.label:ClearAllPoints()
  mail.pick.label:SetPoint("LEFT", 10, 0)
  mail.pick:ClearAllPoints()
  mail.pick:SetPoint("TOPRIGHT", 0, -my)
  local mailW = width - mail.pick:GetWidth() - 12
  mail.label:ClearAllPoints()
  mail.label:SetPoint("TOPLEFT", 0, -my)
  mail.label:SetWidth(mailW)
  mail.hint:ClearAllPoints()
  mail.hint:SetPoint("TOPLEFT", 0, -(my + mail.label:GetStringHeight() + 2))
  mail.hint:SetWidth(mailW)
  my = my + math.max(mail.pick:GetHeight(), mail.label:GetStringHeight() + 2 + mail.hint:GetStringHeight())
  mail:SetHeight(my)
  mail:Show()

  local y = my + 20
  y = y + drawRules(page, width, y) + 20
  y = y + drawSkipsForGood(page, width, y) + 20
  if not intro then
    marksHead = S.Text(page, 14)
    marksHead:SetText("Bag marks")
    intro = S.Text(page, 12, C.dim)
    warn = S.Text(page, 12, { 1.00, 0.62, 0.18, 1 })
    hiddenHead = S.Text(page, 13)
    hiddenNone = S.Text(page, 12, C.dim)
  end

  marksHead:ClearAllPoints()
  marksHead:SetPoint("TOPLEFT", 0, -y)
  y = y + marksHead:GetStringHeight() + 6
  intro:ClearAllPoints()
  intro:SetPoint("TOPLEFT", 0, -y)
  intro:SetWidth(width)
  intro:SetText("Each item in your bags and bank gets one mark in its top-right corner. "
    .. "A quest item you can right-click to accept gets a large ! over it instead.")
  y = y + intro:GetStringHeight() + 10

  -- Say plainly when the marks can't show, or when another addon draws in the same corner.
  local notes = {}
  if not (_G.EUI_Bags and _G.EUI_Bags.RegisterItemOverlayIcon) then
    notes[#notes + 1] = "Marks show in EllesmereUI Bags, which isn't loaded."
  end
  local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  if loaded and loaded("KeepOrToss") then
    notes[#notes + 1] = "KeepOrToss is on and draws its own marks in the same corner. "
      .. "Turn it off in the AddOns list at the character screen."
  end
  if #notes > 0 then
    warn:ClearAllPoints()
    warn:SetPoint("TOPLEFT", 0, -y)
    warn:SetWidth(width)
    warn:SetText(table.concat(notes, "\n"))
    warn:Show()
    y = y + warn:GetStringHeight() + 10
  else
    warn:Hide()
  end

  local tw = toggleWidth()
  for i, def in ipairs(ns.MARKS) do
    local r = kindRow(page, i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetSize(width, ROW_H)
    r.icon:SetTexture(def.tex)
    local size = def.large and ICON + 2 or ICON - 4
    r.icon:SetSize(size, size)
    local c = def.color or { 1, 1, 1 }
    r.icon:SetVertexColor(c[1], c[2], c[3], 1)
    r.label:SetText(def.label)
    local on = ns.MarkOn(def.key)
    r.toggle.key = def.key
    r.toggle:SetLabel(on and "On" or "Off")
    r.toggle:SetWidth(tw)
    r.toggle.outlineOn = true
    r.toggle:SetOn(on, C.teal)
    r:Show()
    y = y + ROW_H
  end
  y = y + 16

  -- Single items whose mark you picked in Clean up.
  hiddenHead:ClearAllPoints()
  hiddenHead:SetPoint("TOPLEFT", 0, -y)
  hiddenHead:SetText("Your choices on single items")
  y = y + 22
  local list = {}
  for itemID, pick in pairs(ns.MarkPicks()) do
    local name = pick.name or C_Item.GetItemInfo(itemID) or ("Item " .. itemID)
    if ns.SearchMatch(name) then list[#list + 1] = { id = itemID, pick = pick, name = name } end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  for i, e in ipairs(list) do
    local r = hiddenRow(page, i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetSize(width, ROW_H - 4)
    r.name:SetText(ns.Hi(e.name))
    r.what:SetText(pickLabel(e.pick))
    local tex, color = ns.MarkLook(e.pick.kind, e.pick.variant)
    if tex then
      local c = color or { 1, 1, 1 }
      r.icon:SetTexture(tex)
      r.icon:SetVertexColor(c[1], c[2], c[3], 1)
      r.icon:Show()
    else
      r.icon:Hide()
    end
    r.reset.itemID = e.id
    r:Show()
    y = y + ROW_H - 2
  end
  for i = #list + 1, #hiddenRows do hiddenRows[i]:Hide() end
  hiddenNone:ClearAllPoints()
  hiddenNone:SetPoint("TOPLEFT", 0, -y)
  hiddenNone:SetWidth(width)
  if #list == 0 then
    hiddenNone:SetText(ns.SearchTerm() and ("None match \"" .. ns.SearchTerm() .. "\".")
      or "None. To choose for one item, use the button on its row in Clean up.")
    hiddenNone:Show()
    y = y + hiddenNone:GetStringHeight()
  else
    hiddenNone:Hide()
  end
  y = y + 12

  -- The Wowhead link key.
  local wh = page.wowhead
  if not wh then
    wh = CreateFrame("Frame", nil, page)
    wh.head = S.Text(wh, 13)
    wh.head:SetPoint("TOPLEFT")
    wh.head:SetText("Wowhead link")
    wh.text = S.Text(wh, 12, C.dim)
    wh.text:SetPoint("TOPLEFT", 0, -22)
    wh.key = S.Button(wh, "", function(self)
      self:SetLabel("Press a key…")
      self:SetOn(true)
      ns.CaptureKey(function(key)
        if key then ns.db.ui.wowheadKey = key end
        ns.Refresh()
      end)
    end, 12)
    wh.key.tip = "Click, then press the key you want, with Ctrl, Alt or Shift if you like. Escape keeps the one you have."
    wh.reset = S.Button(wh, "Reset", function()
      ns.db.ui.wowheadKey = nil
      ns.Refresh()
    end, 12)
    page.wowhead = wh
  end
  wh:ClearAllPoints()
  wh:SetPoint("TOPLEFT", 0, -y)
  wh:SetWidth(width)
  wh.text:SetWidth(width)
  wh.text:SetText("Hover any item and press this key to get its Wowhead link, ready to copy into your browser. "
    .. "Clean up rows have a Wowhead button too.")
  local ky = 22 + wh.text:GetStringHeight() + 8
  wh.key:SetLabel(ns.KeyText(ns.WowheadKey()))
  wh.key:SetOn(false)
  wh.key:ClearAllPoints()
  wh.key:SetPoint("TOPLEFT", 0, -ky)
  wh.reset:SetShown(ns.db.ui.wowheadKey ~= nil)
  wh.reset:ClearAllPoints()
  wh.reset:SetPoint("LEFT", wh.key, "RIGHT", 6, 0)
  wh:SetHeight(ky + wh.key:GetHeight())
  wh:Show()
  y = y + ky + wh.key:GetHeight() + 20

  -- Window: how strongly the edge and title bar light up when you can drag the window.
  local win = page.windowSection
  if not win then
    win = CreateFrame("Frame", nil, page)
    win.head = S.Text(win, 14)
    win.head:SetPoint("TOPLEFT")
    win.head:SetText("Window")
    win.line = win:CreateTexture(nil, "ARTWORK")
    win.line:SetColorTexture(unpack(C.line))
    win.line:SetHeight(1)
    win.label = S.Text(win, 13)
    win.hint = S.Text(win, 12, C.dim)
    win.choices = {}
    for i, def in ipairs({ { "soft", "Soft" }, { "medium", "Medium" }, { "strong", "Strong" } }) do
      local b = S.Button(win, def[2], function(self)
        ns.db.ui.highlight = self.value
        ns.Refresh()
        if ns.window and ns.window.PreviewHighlight then ns.window:PreviewHighlight() end
      end, 12)
      b.value = def[1]
      b.outlineOn = true
      win.choices[i] = b
    end
    page.windowSection = win
  end
  win:ClearAllPoints()
  win:SetPoint("TOPLEFT", 0, -y)
  win:SetWidth(width)
  local wy = win.head:GetStringHeight() + 6
  win.line:ClearAllPoints()
  win.line:SetPoint("TOPLEFT", 0, -wy)
  win.line:SetPoint("TOPRIGHT", 0, -wy)
  wy = wy + 7
  -- The three choices sit at the right; the words get what's left, measured.
  local pick = ns.db.ui.highlight or "strong"
  local segW = 0
  for i, b in ipairs(win.choices) do
    b:SetOn(b.value == pick, C.teal)
    segW = segW + b:GetWidth() + (i > 1 and 4 or 0)
  end
  local x = width
  for i = #win.choices, 1, -1 do
    local b = win.choices[i]
    b:ClearAllPoints()
    b:SetPoint("TOPRIGHT", win, "TOPRIGHT", -(width - x), -wy)
    x = x - b:GetWidth() - 4
  end
  local textW = width - segW - 12
  win.label:ClearAllPoints()
  win.label:SetPoint("TOPLEFT", 0, -wy)
  win.label:SetWidth(textW)
  win.label:SetText("Highlight when you can drag the window")
  win.hint:ClearAllPoints()
  win.hint:SetPoint("TOPLEFT", 0, -(wy + win.label:GetStringHeight() + 2))
  win.hint:SetWidth(textW)
  win.hint:SetText("Hover the title bar or the window's edge to see it.")
  local rowH = math.max(win.choices[1]:GetHeight(), win.label:GetStringHeight() + 2 + win.hint:GetStringHeight())
  win:SetHeight(wy + rowH)
  win:Show()
  return y + wy + rowH + 12
end
