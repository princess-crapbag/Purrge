-- The mailbox button: with one of your characters in the To box, one click attaches the
-- items you marked "Send to an alt" (and, for your auction alt, what Purrge sorted into
-- Auction house). It only fills the mail; you always press Send yourself.

local _, ns = ...
local S = ns.Style
local C = S.colors

local MAX = ATTACHMENTS_MAX_SEND or 12
local STEP = 0.1 -- seconds between attachments; the game drops some when they come faster

local button, driver
local busy = false
local refused = {} -- [itemID] = true: the game wouldn't attach it; forgotten when the mailbox closes

---------------------------------------------------------------------------
-- Who the mail is for
---------------------------------------------------------------------------

-- "Chasing Aimee" -> "Chasing", "Aimee"
local function split(name)
  return (name or ""):match("^%s*(%S+)%s*(.-)%s*$")
end

-- Is the To box one of your characters? Returns first name, isAuctionAlt, sure.
-- sure is false when Purrge doesn't know that character's last name yet: characters save
-- it when they log in, and someone else could have the same first name.
function ns.MailRecipient(text)
  local first, last = split(text)
  if not first then return nil end
  local lowFirst, lowLast = first:lower(), last:lower()
  local function same(name, surname)
    if name:lower() ~= lowFirst then return false end
    if surname and surname ~= "" then return surname:lower() == lowLast, true end
    return true, false
  end

  local me = ns.CharName()
  local known, sure
  for name, char in pairs(ns.db.chars) do
    if name ~= me then
      local ok, certain = same(name, char.surname)
      if ok then known, sure = name, certain end
    end
  end
  local alt = ns.AuctionAlt()
  local isAlt = false
  if alt then
    local altFirst, altLast = split(alt)
    local char = ns.db.chars[altFirst]
    local ok, certain = same(altFirst, altLast ~= "" and altLast or (char and char.surname))
    if ok then
      isAlt = true
      known, sure = known or altFirst, sure or certain
    end
  end
  if not known then return nil end
  return known, isAlt, sure or false
end

---------------------------------------------------------------------------
-- What goes in it
---------------------------------------------------------------------------

local function wanted(itemID, holding, isAlt)
  if refused[itemID] or ns.KeepMark(itemID) or ns.QuestFor(itemID) then return false end
  -- Your choice, what you did last time, or your rule: Send to alt always goes in;
  -- auction house items go to your auction alt.
  local v = ns.Verdict(itemID, holding)
  if v and v.choice then return v.choice.kind == "alt" or (isAlt and v.choice.kind == "auction") or false end
  if not (isAlt and holding) then return false end
  return v ~= nil and v.key == "AUCTION"
end

-- Stacks in your bags right now that belong in this mail: { {bag, slot, id, count, name}, ... }.
-- Soulbound stacks can't be mailed; locked ones are already attached or on the move.
function ns.MailStacks(isAlt)
  local out, holdings, want = {}, ns.Holdings(), {}
  for _, bag in ipairs(ns.bagIDs) do
    for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
      local info = C_Container.GetContainerItemInfo(bag, slot)
      local id = info and info.itemID
      if id and not info.isLocked and not info.isBound then
        if want[id] == nil then want[id] = wanted(id, holdings[id], isAlt) end
        if want[id] then
          local pick = ns.MarkPicks()[id]
          out[#out + 1] = { bag = bag, slot = slot, id = id, count = info.stackCount or 1,
            name = C_Item.GetItemInfo(id) or (pick and pick.name) or ("Item " .. id) }
        end
      end
    end
  end
  return out
end

local function attachedCount()
  local n = 0
  for i = 1, MAX do
    if GetSendMailItem(i) then n = n + 1 end
  end
  return n
end

local function sendPageOpen()
  return MailFrame and MailFrame:IsShown() and SendMailFrame and SendMailFrame:IsVisible()
end

local function recipient()
  return ns.MailRecipient(SendMailNameEditBox and SendMailNameEditBox:GetText())
end

---------------------------------------------------------------------------
-- Attaching
---------------------------------------------------------------------------

local function plural(n) return n .. (n == 1 and " stack" or " stacks") end

-- With Send Mail open, using a bag slot attaches it. Anywhere else it would use the item,
-- so every step checks the page is still open and the mail is still for the same person.
local function attach()
  if busy or not sendPageOpen() or InCombatLockdown() then return end
  local who, isAlt = recipient()
  if not who then return end
  local room = MAX - attachedCount()
  local stacks = ns.MailStacks(isAlt)
  if room <= 0 or #stacks == 0 then return end
  busy = true
  local tried = {}

  local function finish()
    C_Timer.After(0.6, function()
      busy = false
      if not sendPageOpen() then return end
      -- Still sitting unlocked in its slot: the game said no (conjured items, for one).
      local names = {}
      for _, s in ipairs(tried) do
        local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
        if info and info.itemID == s.id and not info.isLocked and not refused[s.id] then
          refused[s.id] = true
          names[#names + 1] = s.name
        end
      end
      if #names > 0 then ns.Print("The game wouldn't attach " .. table.concat(names, ", ") .. ".") end
    end)
  end

  local i = 0
  local function step()
    i = i + 1
    local s = stacks[i]
    if not s or #tried >= room or not sendPageOpen() or InCombatLockdown() or recipient() ~= who then
      return finish()
    end
    local info = C_Container.GetContainerItemInfo(s.bag, s.slot)
    if info and info.itemID == s.id and not info.isLocked and not info.isBound then
      C_Container.UseContainerItem(s.bag, s.slot)
      tried[#tried + 1] = s
    end
    C_Timer.After(STEP, step)
  end
  step()
end

---------------------------------------------------------------------------
-- The button, just above the mail window
---------------------------------------------------------------------------

-- What the button says: label, hover text, kind ("go", "done" or "idle").
function ns.MailButtonText(who, isAlt, sure, stacks, attached)
  local n, room = #stacks, MAX - attached
  if n == 0 and attached > 0 then
    return attached == 1 and "Added" or ("All " .. attached .. " added"), "Everything for " .. who .. " is in this mail. Press Send when you're ready.", "done"
  elseif n == 0 then
    return "Nothing for " .. who, "No items in your bags are marked Send to an alt"
      .. (isAlt and " or sorted into Auction house" or "")
      .. ". To add one, choose Send to alt on its row in Clean up. Soulbound items and items you keep are left out.", "idle"
  elseif room <= 0 then
    return "Mail full · " .. n .. " more", "A mail holds " .. MAX .. ". Press Send, then add the rest.", "idle"
  end
  local adding = math.min(n, room)
  local lines = { S.Paint("Add " .. plural(adding) .. " to this mail", C.accent) }
  for i = 1, adding do
    local s = stacks[i]
    lines[#lines + 1] = s.name .. (s.count > 1 and (" ×" .. s.count) or "")
  end
  if n > adding then lines[#lines + 1] = S.Paint((n - adding) .. " more after you send this one.", C.dim) end
  if not sure then
    lines[#lines + 1] = S.Paint("Purrge doesn't know " .. who .. "'s last name yet, so check the To box. Logging in to " .. who .. " once teaches it.", C.orange)
  end
  lines[#lines + 1] = S.Paint("You still press Send yourself.", C.dim)
  return "Add " .. (n > adding and (adding .. " of " .. n) or n) .. " for " .. who, table.concat(lines, "\n"), "go"
end

local function paint()
  local who, isAlt, sure
  if sendPageOpen() then who, isAlt, sure = recipient() end
  if not who then
    if button then button:Hide() end
    return
  end
  if not button then
    button = S.Button(UIParent, "Add", attach, 12)
    button:SetFrameStrata("HIGH")
    button:SetClampedToScreen(true)
    button:SetPoint("BOTTOMRIGHT", MailFrame, "TOPRIGHT", 0, 4)
  end
  local label, tip, kind = "Adding…", nil, "idle"
  if not busy then label, tip, kind = ns.MailButtonText(who, isAlt, sure, ns.MailStacks(isAlt), attachedCount()) end
  if button.shownLabel ~= label or button.tip ~= tip then
    button.shownLabel, button.tip = label, tip
    button.textColor = kind == "done" and C.green or kind == "idle" and C.dim or nil
    button:SetLabel(label)
    button:SetOn(kind == "go")
    if GameTooltip:IsOwned(button) then
      if tip then button:GetScript("OnEnter")(button) else GameTooltip:Hide() end
    end
  end
  button:Show()
end

-- Looked at a few times a second while a mailbox is open, instead of hooking the game's
-- own mail boxes, which other addons and the game's secure Send also use.
driver = CreateFrame("Frame")
driver:Hide()
driver.wait = 0
driver:SetScript("OnUpdate", function(self, elapsed)
  self.wait = self.wait - elapsed
  if self.wait > 0 then return end
  self.wait = 0.2
  paint()
end)
driver:SetScript("OnEvent", function(self, event)
  if event == "MAIL_SHOW" then
    self.wait = 0
    self:Show()
  else
    self:Hide()
    wipe(refused)
    if button then button:Hide() end
  end
end)
driver:RegisterEvent("MAIL_SHOW")
driver:RegisterEvent("MAIL_CLOSED")
