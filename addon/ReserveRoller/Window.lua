-- Reserve Roller, Fenster für Items ohne Reserve: posten, Würfe sehen, per Knopf zuteilen.
local _, NS = ...
local LR = LootReserve
local S = LR.Server
local MAX_AGE = 600 -- Würfe nach 10 Minuten vergessen

local active  -- { key, id, link, time, rolls = { { player, roll }, ... } }
local giving  -- { key, player, roll }
local frame
local pinned  -- von Hand geöffnet, bleibt auch ohne Beute offen

local function Find(key)
  for _, e in ipairs(NS.ManualItems()) do if e.key == key then return e end end
end

-- ---------- Ablauf ----------
function NS.Post(e)
  if NS.Busy() then return NS.Print("Erst sind die reservierten Items dran, gleich noch einmal klicken.") end
  if giving then return end
  active = { key = e.key, id = e.id, link = e.link, time = time(), rolls = {} }
  NS.Say(e.link .. (e.count > 1 and " x" .. e.count or "") .. ": nicht reserviert, bei Bedarf jetzt /roll")
  NS.Refresh()
  if NS.test then NS.TestRolls(active) end
end

function NS.ResetRolls() active, giving = nil, nil end

function NS.OnRoll(text, pattern)
  if not active or issecretvalue and issecretvalue(text) then return end
  local who, roll, min, max = text:match(pattern)
  if not who or tonumber(min) ~= 1 or tonumber(max) ~= 100 then return end
  NS.AddRoll(active, LR:Player(who), tonumber(roll))
end

function NS.AddRoll(target, who, roll)
  if not active or active ~= target then return end
  for _, r in ipairs(active.rolls) do if r.player == who then return end end -- nur der erste Wurf zählt
  table.insert(active.rolls, { player = who, roll = roll })
  table.sort(active.rolls, function(a, b)
    if a.roll ~= b.roll then return a.roll > b.roll end
    return a.player < b.player
  end)
  NS.Refresh()
end

function NS.Assign(r)
  local e = active and Find(active.key)
  if not e then return NS.Print("Das Item liegt nicht im offenen Beutefenster.") end
  if NS.Busy() or giving then return NS.Print("Es wird gerade noch ein Item verteilt.") end
  local g = { key = e.key, player = r.player, roll = r.roll, link = e.link }
  giving = g
  if NS.test then return NS.TestGive(e) end
  C_Timer.After(1.5, function()
    local now = giving == g and Find(g.key)
    if now then NS.GiveDirect(now.slot, g.player) end
  end)
  C_Timer.After(4, function()
    if giving ~= g then return end
    giving = nil
    NS.Print(g.link .. " ging nicht an " .. g.player .. " (zu weit weg oder Taschen voll?).")
    NS.Refresh()
  end)
  S:MasterLootItem(LR.ItemCache:Item(e.link), r.player)
  NS.Refresh()
end

-- Ein Lootplatz mit diesem Item wurde geleert
function NS.Cleared(key)
  local g = giving
  if g and g.key == key then
    giving = nil
    NS.Say(("%s geht an %s (Wurf %d)"):format(g.link, g.player, g.roll))
    if active and active.key == key then
      for i, r in ipairs(active.rolls) do
        if r.player == g.player then table.remove(active.rolls, i); break end
      end
    end
  end
  if active and active.key == key and NS.Looting() and not Find(key) then active = nil end
  NS.Refresh()
end

-- ---------- Anzeige ----------
local ROW, WIDTH, ROLLS_HEIGHT = 24, 340, 170
local itemRows, rollRows = {}, {}

local function Button(parent, text, width)
  local b = CreateFrame("Button", nil, parent, "UIPanelButtonTemplate")
  b:SetSize(width, 20)
  b:SetText(text)
  return b
end

local function Build()
  frame = CreateFrame("Frame", "ReserveRollerFrame", UIParent, "BackdropTemplate")
  frame:SetWidth(WIDTH)
  frame:SetFrameStrata("HIGH")
  frame:SetClampedToScreen(true)
  frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8", edgeFile = "Interface\\Buttons\\WHITE8X8", edgeSize = 1 })
  frame:SetBackdropColor(0.06, 0.06, 0.08, 0.95)
  frame:SetBackdropBorderColor(0.35, 0.35, 0.4, 1)
  local p = NS.DB().point
  if p then frame:SetPoint(p[1], UIParent, p[2], p[3], p[4]) else frame:SetPoint("CENTER", 300, 0) end
  frame:EnableMouse(true)
  frame:SetMovable(true)
  frame:RegisterForDrag("LeftButton")
  frame:SetScript("OnDragStart", frame.StartMoving)
  frame:SetScript("OnDragStop", function(f)
    f:StopMovingOrSizing()
    local a, _, b, x, y = f:GetPoint()
    NS.DB().point = { a, b, x, y }
  end)
  frame.title = frame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  frame.title:SetPoint("TOPLEFT", 10, -10)
  local close = CreateFrame("Button", nil, frame, "UIPanelCloseButton")
  close:SetPoint("TOPRIGHT", 0, 0)
  close:SetScript("OnClick", function() pinned = false; frame:Hide(); NS.EndTest() end)

  frame.status = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  frame.status:SetWidth(WIDTH - 20)
  frame.status:SetJustifyH("LEFT")
  frame.scroll = CreateFrame("ScrollFrame", "ReserveRollerScroll", frame, "UIPanelScrollFrameTemplate")
  frame.scroll:SetSize(WIDTH - 42, ROLLS_HEIGHT)
  frame.content = CreateFrame("Frame", nil, frame.scroll)
  frame.content:SetSize(WIDTH - 42, 1)
  frame.scroll:SetScrollChild(frame.content)
end

local function ItemRow(i)
  local row = itemRows[i]
  if row then return row end
  row = CreateFrame("Button", nil, frame)
  row:SetSize(WIDTH - 20, ROW)
  row:SetPoint("TOPLEFT", 10, -32 - (i - 1) * ROW)
  row.icon = row:CreateTexture(nil, "ARTWORK")
  row.icon:SetSize(20, 20)
  row.icon:SetPoint("LEFT")
  row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.text:SetPoint("LEFT", 26, 0)
  row.text:SetWidth(WIDTH - 130)
  row.text:SetJustifyH("LEFT")
  row.text:SetWordWrap(false)
  row.post = Button(row, "Posten", 74)
  row.post:SetPoint("RIGHT")
  row.post:SetScript("OnClick", function() NS.Post(row.item) end)
  row:SetScript("OnEnter", function()
    if not row.item.link:find("item:%d") then return end
    GameTooltip:SetOwner(row, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(row.item.link)
    GameTooltip:Show()
  end)
  row:SetScript("OnLeave", function() GameTooltip:Hide() end)
  itemRows[i] = row
  return row
end

local function RollRow(i)
  local row = rollRows[i]
  if row then return row end
  row = CreateFrame("Frame", nil, frame.content)
  row:SetSize(WIDTH - 46, ROW)
  row:SetPoint("TOPLEFT", 0, -(i - 1) * ROW)
  row.roll = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
  row.roll:SetPoint("LEFT", 4, 0)
  row.name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
  row.name:SetPoint("LEFT", 44, 0)
  row.give = Button(row, "Zuteilen", 80)
  row.give:SetPoint("RIGHT")
  row.give:SetScript("OnClick", function() NS.Assign(row.entry) end)
  rollRows[i] = row
  return row
end

function NS.Toggle()
  if frame and frame:IsShown() then
    pinned = false
    frame:Hide()
    NS.EndTest()
  else
    pinned = true
    NS.Refresh()
    frame:Show()
  end
end

function NS.Refresh()
  if active and time() - active.time > MAX_AGE then active = nil end
  local items = NS.ManualItems()
  if #items == 0 and not pinned then
    if frame then frame:Hide() end
    return
  end
  if not frame then Build() end
  if #items > 0 and NS.shownFor ~= NS.Looting() then -- mit X geschlossen bleibt es bis zur nächsten Beute zu
    NS.shownFor = NS.Looting()
    frame:Show()
  end

  frame.title:SetText(NS.test and "TEST: Nicht reservierte Beute" or "Nicht reservierte Beute")
  local current
  for i, e in ipairs(items) do
    local row = ItemRow(i)
    row.item = e
    row.icon:SetTexture(e.icon or (GetLootSlotInfo(e.slot)))
    row.text:SetText(e.link .. (e.count > 1 and " x" .. e.count or ""))
    local isActive = active and active.key == e.key
    if isActive then current = e end
    row.post:SetText(isActive and "Neu posten" or "Posten")
    row.post:SetEnabled(not giving)
    row:Show()
  end
  for i = #items + 1, #itemRows do itemRows[i]:Hide() end

  local y = 32 + #items * ROW + 8
  frame.status:ClearAllPoints()
  frame.status:SetPoint("TOPLEFT", 10, -y)
  local rolls = current and active.rolls or {}
  frame.status:SetText(#items == 0 and "Gerade ist keine unreservierte Beute offen."
    or not current and "Item posten, dann erscheinen hier die Würfe."
    or #rolls == 0 and "Warte auf Würfe für " .. current.link
    or #rolls .. (#rolls == 1 and " Wurf für " or " Würfe für ") .. current.link)
  y = y + 20
  for i, r in ipairs(rolls) do
    local row = RollRow(i)
    row.entry = r
    row.roll:SetText(r.roll)
    row.name:SetText(r.player)
    row.give:SetEnabled(not giving)
    row:Show()
  end
  for i = #rolls + 1, #rollRows do rollRows[i]:Hide() end
  frame.scroll:SetShown(current ~= nil)
  frame.scroll:ClearAllPoints()
  frame.scroll:SetPoint("TOPLEFT", 10, -y)
  frame.content:SetHeight(math.max(1, #rolls * ROW))
  frame:SetHeight(current and y + ROLLS_HEIGHT + 10 or y + 4)
end
