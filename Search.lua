-- Search: one box shared by every tab. It matches item names and the names of the quests
-- an item is tied to. What you type lasts until you clear it or reload.

local _, ns = ...

local term -- lowercased, trimmed; nil when the box is empty

function ns.SetSearch(text)
  text = (text or ""):gsub("^%s+", ""):gsub("%s+$", ""):lower()
  term = text ~= "" and text or nil
end

function ns.SearchTerm() return term end

-- Whether some text contains the search (true when there's no search).
function ns.SearchMatch(text)
  if not term then return true end
  return text ~= nil and text:lower():find(term, 1, true) ~= nil
end

-- How an item matches: "item" (its name), or "quest" and the first quest whose name matches.
-- Nil when it doesn't; "all" when there's no search.
function ns.SearchItem(itemID, v)
  if not term then return "all" end
  local name = v and v.item and v.item.name or C_Item.GetItemInfo(itemID)
  if name and name:lower():find(term, 1, true) then return "item" end
  for _, r in ipairs(v and v.rels or {}) do
    if r.q.name and r.q.name:lower():find(term, 1, true) then return "quest", r.q end
  end
end

-- Show where the search matched, in the accent. Color codes already in the text are kept,
-- and the color in force is restored after each match.
function ns.Hi(text)
  if not term or not text or text == "" then return text end
  local out, color, i, n = {}, nil, 1, #text
  local HI = "|cff" .. ns.Style.Hex(ns.Style.colors.accent)
  local lower = text:lower()
  while i <= n do
    local code = text:match("^|c%x%x%x%x%x%x%x%x", i)
    if code then
      color = code
      out[#out + 1] = code
      i = i + #code
    elseif text:sub(i, i + 1) == "|r" then
      color = nil
      out[#out + 1] = "|r"
      i = i + 2
    elseif lower:sub(i, i + #term - 1) == term and not text:sub(i, i + #term - 1):find("|", 1, true) then
      out[#out + 1] = HI .. text:sub(i, i + #term - 1) .. "|r" .. (color or "")
      i = i + #term
    else
      out[#out + 1] = text:sub(i, i)
      i = i + 1
    end
  end
  return table.concat(out)
end
