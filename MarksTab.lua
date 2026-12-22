-- Settings tab, in three parts: bag marks (switch each kind on or off), general (auction alt,
-- Wowhead link key, the window's edge), and the choices you made (items, rules, quests).

local _, ns = ...
local S = ns.Style
local C = S.colors

local tab = { label = "Settings", settings = true } -- opened from the cog in the title bar
ns.AddTab(tab)

local ROW_H, ICON, EDGE = 32, 14, 8

local SUBS = { { "marks", "Bag marks" }, { "general", "General" }, { "choices", "Your choices" } }

-- Each sub-tab draws into a frame of its own, so switching only shows and hides frames.
local function pane(page, key)
  page.panes = page.panes or {}
  local p = page.panes[key]
  if not p then
    p = CreateFrame("Frame", nil, page)
    p.texts = {}
    page.panes[key] = p
  end
  return p
end

-- A line of text of the pane's own, made once: a section heading, a title or a note.
local function words(p, key, make)
  local t = p.texts[key]
  if not t then t = make(p) p.texts[key] = t end
  t:Show()
  return t
end

local function put(t, x, y, width, text)
  t:ClearAllPoints()
  t:SetPoint("TOPLEFT", x, -y)
  t:SetWidth(width)
  t:SetText(text)
  return t:GetStringHeight()
end

local function heading(p, key, text, y, width, x)
  return y + put(words(p, key, S.Section), x or 0, y, width, text:upper()) + 6
end

local function title(p, key, text, y, width)
  return y + put(words(p, key, function(f) return S.Text(f, 14) end), 0, y, width, text) + 6
end

local function note(p, key, text, y, width, x)
  return y + put(words(p, key, function(f) return S.Text(f, 12, C.dim) end), x or 0, y, width, text)
end

-- A mark, its name and a switch. The whole row is the button; the switch only shows it.
local function kindRow(p, i)
  p.kinds = p.kinds or {}
  local r = p.kinds[i]
  if r then return r end
  r = CreateFrame("Button", nil, p)
  r.icon = r:CreateTexture(nil, "OVERLAY")
  r.icon:SetPoint("CENTER", r, "LEFT", EDGE + 9, 0)
  r.switch = S.Switch(r)
  r.switch:SetPoint("RIGHT", -EDGE, 0)
  r.label = S.Text(r, 13)
  r.label:SetWordWrap(false)
  r.label:SetPoint("LEFT", EDGE + 28, 0)
  r.label:SetPoint("RIGHT", r.switch, "LEFT", -10, 0)
  r:SetScript("OnClick", function(self)
    ns.SetMarkOn(self.key, not ns.MarkOn(self.key))
    ns.Refresh()
    if ns.window then ns.window:Redraw() end
  end)
  r:SetScript("OnEnter", function(self) S.Stripe(self, nil, true) end)
  r:SetScript("OnLeave", function(self) S.Stripe(self) end)
  p.kinds[i] = r
  return r
end

-- A setting: its name and a line about it at the left, its controls at the right.
-- controls are listed left to right. Returns the y below it.
local function setting(p, key, i, y, width, label, hint, controls)
  p.settings = p.settings or {}
  local r = p.settings[key]
  if not r then
    r = CreateFrame("Frame", nil, p)
    r.label = S.Text(r, 13)
    r.hint = S.Text(r, 12, C.dim)
    p.settings[key] = r
  end
  local right = 6
  for c = #controls, 1, -1 do
    local b = controls[c]
    if b:IsShown() then
      b:SetParent(r)
      b:ClearAllPoints()
      b:SetPoint("RIGHT", -right, 0)
      right = right + b:GetWidth() + 4
    end
  end
  local textW = width - EDGE - right - 8
  r.label:ClearAllPoints()
  r.label:SetPoint("TOPLEFT", EDGE, -9)
  r.label:SetWidth(textW)
  r.label:SetText(label)
  r.hint:ClearAllPoints()
  r.hint:SetPoint("TOPLEFT", EDGE, -(9 + r.label:GetStringHeight() + 3))
  r.hint:SetWidth(textW)
  r.hint:SetText(hint)
  local h = math.max(9 + r.label:GetStringHeight() + 3 + r.hint:GetStringHeight() + 9, 43)
  r:ClearAllPoints()
  r:SetPoint("TOPLEFT", 0, -y)
  r:SetSize(width, h)
  S.Stripe(r, i)
  return y + h
end

local hiddenRows = {}
local function hiddenRow(p, i)
  local r = hiddenRows[i]
  if r then return r end
  r = CreateFrame("Frame", nil, p)
  r.name = S.Text(r, 13)
  r.name:SetWordWrap(false)
  r.name:SetPoint("LEFT", EDGE, 0)
  r.reset = S.Button(r, "Reset", function(self) ns.SetMarkPick(self.itemID, nil, nil) end, 12)
  r.reset.tip = "Let Purrge decide again."
  r.reset:SetPoint("RIGHT", -6, 0)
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
  r.name = S.Text(r, 13)
  r.name:SetWordWrap(false)
  r.name:SetPoint("LEFT", EDGE, 0)
  r.button = S.Button(r, "", function(self) if self.run then self.run() end end, 12)
  r.button:SetPoint("RIGHT", -6, 0)
  r.what = S.Text(r, 12)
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
    S.Stripe(r, i)
    r.button:SetWidth(btnW)
    r.button.tip, r.button.run = e.tip, e.run
    r.what:ClearAllPoints()
    r.what:SetPoint("RIGHT", r.button, "LEFT", -12, 0)
    r.what:SetWidth(whatW)
    r.what:SetText(e.what)
    r.what:SetTextColor(unpack(e.dim and C.dim or C.text))
    r.note:ClearAllPoints()
    r.note:SetPoint("RIGHT", r.what, "LEFT", -12, 0)
    r.note:SetWidth(noteW)
    r.note:SetText(e.note)
    r.name:SetWidth(width - EDGE - 6 - btnW - 12 - whatW - 12 - noteW - 12)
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
    S.Stripe(r, i)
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
    r.name:SetWidth(width - EDGE - 6 - btnW - 12 - noteW - 12)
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
    goodNone:SetText("None. The war effort and other repeatable turn-ins can be skipped for good.")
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

---------------------------------------------------------------------------
-- Bag marks
---------------------------------------------------------------------------

local COL_GAP = 24

-- KeepOrToss draws in the same corner while its own switch is on (read only, never changed).
local function keepOrTossMarks()
  local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
  local db = rawget(_G, "KeepOrTossDB")
  return loaded and loaded("KeepOrToss") and type(db) == "table" and db.bagMarks and true or false
end

local function drawMarks(p, width)
  local y = 0
  -- Say plainly when the marks can't show, or when another addon draws in the same corner.
  local notes = {}
  if not (_G.EUI_Bags and _G.EUI_Bags.RegisterItemOverlayIcon) then
    notes[#notes + 1] = "Marks show in EllesmereUI Bags, which isn't loaded."
  end
  if keepOrTossMarks() then
    notes[#notes + 1] = "KeepOrToss is drawing marks in the same corner. In KeepOrToss, open Settings > Bags and turn off Icon marks."
  end
  if not p.warn then
    p.warn = CreateFrame("Frame", nil, p)
    p.warn.text = S.Text(p.warn, 12, C.text)
    p.warn.text:SetPoint("TOPLEFT", 12, -9)
  end
  p.warn:SetShown(#notes > 0)
  if #notes > 0 then
    p.warn.text:SetWidth(width - 24)
    p.warn.text:SetText(table.concat(notes, "\n"))
    local h = p.warn.text:GetStringHeight() + 18
    p.warn:ClearAllPoints()
    p.warn:SetPoint("TOPLEFT")
    p.warn:SetSize(width, h)
    S.Box(p.warn, C.panel, C.orange)
    y = y + h + 14
  end

  p.allMarks = p.allMarks or ns.SwitchButton(p, function() return not ns.db.ui.marksOff end, function(on)
    ns.SetMarksShown(on)
    ns.GuideChanged()
  end)
  p.allMarks:Paint()
  y = setting(p, "shown", 1, y, width, "Show marks on your bags and bank",
    "Each item gets one mark in its top right corner. An item that starts a quest gets a large ! over it instead.",
    { p.allMarks }) + 14

  -- Two columns: what quests say about an item, and what to do with it.
  local colW = math.floor((width - COL_GAP) / 2)
  local quest, act, keep = {}, {}, nil
  for _, def in ipairs(ns.MARKS) do
    table.insert(def.quest and quest or act, def)
    if def.key == "keep" then keep = def end
  end
  local bottom, n = y, 0
  for c, col in ipairs({ { "QUEST MARKS", quest }, { "WHAT TO DO WITH IT", act } }) do
    local x = (c - 1) * (colW + COL_GAP)
    local cy = heading(p, "col" .. c, col[1], y, colW, x)
    for i, def in ipairs(col[2]) do
      n = n + 1
      local r = kindRow(p, n)
      r.key = def.key
      r:ClearAllPoints()
      r:SetPoint("TOPLEFT", x, -cy)
      r:SetSize(colW, ROW_H)
      S.Stripe(r, i)
      r.icon:SetTexture(def.tex)
      local size = def.large and ICON + 4 or ICON
      r.icon:SetSize(size, size)
      local color = def.color or C.text
      r.icon:SetVertexColor(color[1], color[2], color[3], 1)
      r.label:SetText(def.label)
      r.switch:SetOn(ns.MarkOn(def.key))
      cy = cy + ROW_H
    end
    bottom = math.max(bottom, cy)
  end
  y = bottom + 18

  -- Keep marks: how strong they are, and what each shape means.
  y = heading(p, "keep", "Keep marks", y, width)
  local s = p.strength
  if not s then
    s = CreateFrame("Frame", nil, p)
    s.label = S.Text(s, 13)
    s.label:SetWordWrap(false)
    s.label:SetText("Strength")
    s.hint = S.Text(s, 12, C.dim)
    s.pick = S.Dropdown(s, function(self)
      local quiet = ns.KeepQuiet()
      local function set(value) return function() ns.SetKeepQuiet(value) if ns.window then ns.window:Redraw() end end end
      ns.OpenMenu(self, "keepstrength", {
        { label = "Quiet", note = "small and faint", selected = quiet, run = set(true) },
        { label = "Full", note = "like the others", selected = not quiet, run = set(false) },
      })
    end)
    p.strength = s
  end
  local quiet = ns.KeepQuiet()
  s.pick:SetValue(quiet and "Quiet" or "Full")
  s:ClearAllPoints()
  s:SetPoint("TOPLEFT", 0, -y)
  S.Stripe(s, 1)
  s.pick:ClearAllPoints()
  s.pick:SetPoint("RIGHT", -6, 0)
  local labelW = S.Measure("Strength", 13)
  s.label:ClearAllPoints()
  s.label:SetPoint("LEFT", EDGE, 0)
  s.hint:ClearAllPoints()
  s.hint:SetPoint("LEFT", EDGE + labelW + 14, 0)
  s.hint:SetWidth(width - EDGE - labelW - 14 - s.pick:GetWidth() - 6 - 12)
  s.hint:SetText(not ns.MarkOn("keep") and "Shows once Keep is turned on above."
    or quiet and "Quiet makes them small and faint." or "Full makes them as large as the others.")
  s:SetSize(width, math.max(ROW_H, s.hint:GetStringHeight() + 14))
  y = y + s:GetHeight() + 10

  p.keeps = p.keeps or {}
  local x, line = EDGE, 0
  for i, kind in ipairs(ns.KEEP_KINDS) do
    local k = p.keeps[i]
    if not k then
      k = CreateFrame("Frame", nil, p)
      k.icon = k:CreateTexture(nil, "OVERLAY")
      k.icon:SetSize(ICON, ICON)
      k.icon:SetPoint("LEFT")
      k.label = S.Text(k, 12, C.grey)
      k.label:SetWordWrap(false)
      k.label:SetPoint("LEFT", ICON + 7, 0)
      p.keeps[i] = k
    end
    local tex, color = ns.MarkLook("keep", kind[1])
    color = color or keep.color
    k.icon:SetTexture(tex)
    k.icon:SetVertexColor(color[1], color[2], color[3], 1)
    k.label:SetText(kind[2])
    local w = ICON + 7 + S.Measure(kind[2], 12) + 2
    if x > EDGE and x + w > width - EDGE then x, line = EDGE, line + 1 end
    k:SetSize(w, 18)
    k:ClearAllPoints()
    k:SetPoint("TOPLEFT", x, -(y + line * 22))
    x = x + w + 20
  end
  return y + (line + 1) * 22
end

---------------------------------------------------------------------------
-- General: mailing, the Wowhead key, the window's edge
---------------------------------------------------------------------------

local function drawGeneral(p, width)
  if not p.alt then
    p.alt = S.Dropdown(p, function(self) ns.OpenAltPicker(self) end)
    p.key = S.Button(p, "", function(self)
      self:SetLabel("Press a key…")
      p.reset:Hide() -- the longer words need its room; the redraw brings it back
      self:SetOn(true)
      ns.CaptureKey(function(key)
        if key then ns.db.ui.wowheadKey = key end
        ns.Refresh()
        if ns.window then ns.window:Redraw() end
      end)
    end, 12)
    p.key.tip = "Click, then press the key you want, with Ctrl, Alt or Shift if you like. Escape keeps the one you have."
    p.reset = S.Button(p, "Reset", function()
      ns.db.ui.wowheadKey = nil
      ns.Refresh()
      if ns.window then ns.window:Redraw() end
    end, 12)
    p.reset.bare = true
    p.guide = S.Button(p, "Open", function() ns.OpenGuide() end, 12)
    p.news = S.Button(p, "What's new", function() ns.OpenNews() end, 12)
    p.newsOn = ns.NewsToggle(p)
    p.choices = {}
    for i, def in ipairs({ { "soft", "Soft" }, { "medium", "Medium" }, { "strong", "Strong" } }) do
      local b = S.Button(p, def[2], function(self)
        ns.db.ui.highlight = self.value
        ns.Refresh()
        if ns.window then
          ns.window:Redraw()
          if ns.window.PreviewHighlight then ns.window:PreviewHighlight() end
        end
      end, 12)
      b.value = def[1]
      p.choices[i] = b
    end
  end
  p.alt:SetValue(ns.db.ui.auctionAlt or "Pick an auction alt")
  p.key:SetLabel(ns.KeyText(ns.WowheadKey()))
  p.key:SetOn(false)
  p.reset:SetShown(ns.db.ui.wowheadKey ~= nil)
  p.reset:Paint()
  p.newsOn:Paint()
  local pick = ns.db.ui.highlight or "medium"
  for _, b in ipairs(p.choices) do b:SetOn(b.value == pick) end

  local y = heading(p, "mail", "Mailing", 0, width)
  y = setting(p, "alt", 1, y, width, "Auction alt",
    "The character you mail things to for selling. Saved for all your characters.", { p.alt }) + 18
  y = heading(p, "wowhead", "Wowhead", y, width)
  y = setting(p, "key", 1, y, width, "Wowhead link",
    "Hover any item and press this key to get its Wowhead link, ready to copy into your browser.", { p.reset, p.key }) + 18
  y = heading(p, "window", "Window", y, width)
  y = setting(p, "window", 1, y, width, "Highlight when you can drag the window",
    "Hover the title bar or the window's edge to see it.", p.choices) + 18
  y = heading(p, "help", "Help and news", y, width)
  y = setting(p, "guide", 1, y, width, "How to use Purrge", "What it can do, and how to set it up.", { p.guide })
  return setting(p, "news", 2, y, width, "Show what's new after updates",
    "A short list, once per update. The button opens the latest one.", { p.news, p.newsOn })
end

---------------------------------------------------------------------------
-- Your choices: single items, rules, quests you skip for good
---------------------------------------------------------------------------

local function drawChoices(p, width)
  local y = title(p, "single", "Your choices on single items", 0, width)
  local list = {}
  for itemID, pick in pairs(ns.MarkPicks()) do
    local name = pick.name or C_Item.GetItemInfo(itemID) or ("Item " .. itemID)
    if ns.SearchMatch(name) then list[#list + 1] = { id = itemID, pick = pick, name = name } end
  end
  table.sort(list, function(a, b) return a.name < b.name end)
  for i, e in ipairs(list) do
    local r = hiddenRow(p, i)
    r:ClearAllPoints()
    r:SetPoint("TOPLEFT", 0, -y)
    r:SetSize(width, ROW_H)
    S.Stripe(r, i)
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
    y = y + ROW_H
  end
  for i = #list + 1, #hiddenRows do hiddenRows[i]:Hide() end
  if #list == 0 then
    y = note(p, "none", ns.SearchTerm() and ("None match \"" .. ns.SearchTerm() .. "\".")
      or "None. To choose for one item, use the button on its row in Clean up.", y, width)
  elseif p.texts.none then
    p.texts.none:Hide()
  end
  y = y + 20
  y = y + drawRules(p, width, y) + 20
  return y + drawSkipsForGood(p, width, y)
end

---------------------------------------------------------------------------

local DRAW = { marks = drawMarks, general = drawGeneral, choices = drawChoices }
local wasSearching = false

function tab.Draw(page, width)
  local ui = ns.db.ui
  -- Searching looks through your choices, so starting a search opens them.
  local searching = ns.SearchTerm() ~= nil
  if searching and not wasSearching then ui.settingsSub = "choices" end
  wasSearching = searching
  local picked = DRAW[ui.settingsSub] and ui.settingsSub or "marks"
  local y = S.SubTabs(page, SUBS, picked, width, function(key)
    ui.settingsSub = key
    ns.window:Redraw()
  end)
  for _, def in ipairs(SUBS) do pane(page, def[1]):SetShown(def[1] == picked) end
  local p = pane(page, picked)
  p:ClearAllPoints()
  p:SetPoint("TOPLEFT", 0, -y)
  local h = DRAW[picked](p, width)
  p:SetSize(width, h)
  return y + h + 12
end
