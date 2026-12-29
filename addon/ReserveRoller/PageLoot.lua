-- Reserve Roller, Seite "Beute": freie Items, darunter die Würfe nach Mainspec und Offspec.
local _, NS = ...
local K = NS.K
local W = NS.PAGE_W

local function ItemCard(parent)
  local f = K.Card(parent, W, 56)
  f:EnableMouse(true)
  f.icon = f:CreateTexture(nil, "ARTWORK")
  f.icon:SetSize(36, 36)
  f.icon:SetPoint("LEFT", 10, 0)
  f.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  f.head, f.sub = K.Lines(f, 57, 118)
  f.post = K.Button(f, "Posten", 102, 32, "gold", function() NS.Post(f.item) end)
  f.post:SetPoint("RIGHT", -10, 0)
  f:SetScript("OnEnter", function()
    if not f.item.link:find("item:%d") then return end
    GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(f.item.link)
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return f
end

local function SpecRow(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(W, 24)
  f.bar = f:CreateTexture(nil, "ARTWORK")
  f.bar:SetTexture("Interface\\Buttons\\WHITE8X8")
  f.bar:SetSize(3, 14)
  f.bar:SetPoint("LEFT", 5, 0)
  f.head = K.Text(f, 13, "text", true)
  f.head:SetPoint("LEFT", 15, 0)
  f.cmd = K.Text(f, 12, "faint")
  f.cmd:SetPoint("LEFT", f.head, "RIGHT", 7, 0)
  f.count = K.Text(f, 12, "faint")
  f.count:SetPoint("RIGHT", -10, 0)
  return f
end

local function RollRow(parent)
  local f = CreateFrame("Frame", nil, parent)
  f:SetSize(W, 34)
  f.badge = CreateFrame("Frame", nil, f)
  f.badge:SetSize(38, 26)
  f.badge:SetPoint("LEFT", 5, 0)
  f.badge.fill = K.Fill(f.badge, 8, "well")
  f.badge.edge = K.Edge(f.badge, 8, "accent")
  f.roll = K.Text(f.badge, 13, "accent", true)
  f.roll:SetPoint("CENTER")
  f.name = K.Text(f, 13, "text", true)
  f.name:SetPoint("LEFT", 55, 0)
  f.name:SetPoint("RIGHT", -100, 0)
  f.give = K.Button(f, "Zuteilen", 80, 26, "plain", function() NS.Assign(f.entry) end)
  f.give:SetPoint("RIGHT", -10, 0)
  return f
end

local function EnchantRow(parent)
  local f = K.Card(parent, W, 48)
  f.head, f.sub = K.Lines(f, 14, 128)
  f.button = K.Button(f, "", 112, 28, "accent", function()
    if NS.Enchanter() then NS.Disenchant() else NS.Open("enchant") end
  end)
  f.button:SetPoint("RIGHT", -10, 0)
  return f
end

NS.pages.loot = {
  build = function(page)
    page.scroll = K.Scroll(page, W)
    page.scroll:SetPoint("TOPLEFT")
    page.scroll:SetPoint("BOTTOMLEFT", 0, 6)
    page.scroll:SetHeight(NS.PAGE_H - 6)
    local child = page.scroll.child
    page.label = K.Section(child)
    page.label:SetPoint("TOPLEFT", 2, -4)
    page.items = K.Pool(function() return ItemCard(child) end)
    page.specs = K.Pool(function() return SpecRow(child) end)
    page.rolls = K.Pool(function() return RollRow(child) end)

    page.enchant = EnchantRow(child)

    local e = CreateFrame("Frame", nil, page)
    e:SetSize(W, 260)
    e:SetPoint("CENTER", 0, 10)
    local logo = K.Image(e, "Logo.tga", 96)
    logo:SetPoint("TOP")
    local head = K.Text(e, 16, "text", true)
    head:SetPoint("TOP", 0, -114)
    head:SetText("Keine freie Beute")
    local sub = K.Text(e, 13, "muted")
    sub:SetPoint("TOP", 0, -140)
    sub:SetWidth(270)
    sub:SetWordWrap(true)
    sub:SetJustifyH("CENTER")
    sub:SetText("Items ohne Reserve erscheinen hier, sobald du als Plündermeister Beute öffnest.")
    page.test = K.Button(e, "", 150, 34, "plain", function() NS.ToggleTest() end)
    page.test:SetPoint("TOP", 0, -196)
    page.empty = e
  end,
  render = function(page)
    local items, round, giving = NS.ManualItems(), NS.Round()
    page.empty:SetShown(#items == 0)
    page.scroll:SetShown(#items > 0)
    page.test:Label(NS.test and "Test beenden" or "Testlauf starten")
    page.label:Set("Freie Beute", #items)
    local y, nSpec, nRoll = 28, 0, 0
    page.enchant:Hide()
    for i, e in ipairs(items) do
      local card = page.items:Get(i)
      local on = round and round.key == e.key
      card.item = e
      card:ClearAllPoints()
      card:SetPoint("TOPLEFT", 0, -y)
      card:Highlight(on)
      card.icon:SetTexture(e.icon or (GetLootSlotInfo(e.slot)))
      card.head:SetText(K.LinkName(e.link))
      card.head:Color(K.QualityColor(K.ItemQuality(e.id)))
      local n = on and #round.rolls or 0
      card.sub:SetText((e.count > 1 and e.count .. "×  ·  " or "")
        .. (not on and "nicht reserviert" or n == 0 and "warte auf Würfe" or n == 1 and "1 Wurf" or n .. " Würfe"))
      card.post:Label(on and "Neu posten" or "Posten")
      card.post:Style(on and "plain" or "gold")
      card.post:Active(not giving)
      y = y + 56 + 8
      if on then
        for spec, s in ipairs(NS.SPECS) do
          nSpec = nSpec + 1
          local row, count = page.specs:Get(nSpec), 0
          for _, r in ipairs(round.rolls) do if r.spec == spec then count = count + 1 end end
          row:ClearAllPoints()
          row:SetPoint("TOPLEFT", 0, -y)
          K.Tint(row.bar, s.color)
          row.head:SetText(s.name)
          row.cmd:SetText("/roll " .. s.max)
          row.count:SetText(count > 0 and count or "noch keiner")
          y = y + 26
          for _, r in ipairs(round.rolls) do
            if r.spec == spec then
              nRoll = nRoll + 1
              local line = page.rolls:Get(nRoll)
              line.entry = r
              line:ClearAllPoints()
              line:SetPoint("TOPLEFT", 0, -y)
              line.badge.edge:Set(s.color)
              line.roll:SetText(r.roll)
              line.roll:Color(s.color)
              line.name:SetText(r.player)
              line.name:Color(K.PlayerColor(r.player))
              line.give:Style(r == round.rolls[1] and "gold" or "plain")
              line.give:Active(not giving)
              y = y + 34
            end
          end
          y = y + 6
        end
        if n == 0 then
          local who = NS.Enchanter()
          page.enchant:ClearAllPoints()
          page.enchant:SetPoint("TOPLEFT", 0, -y)
          page.enchant.head:SetText("Will es keiner?")
          page.enchant.sub:SetText(who and "Ohne Wurf an " .. who or "Kein Entzauberer in der Gruppe")
          page.enchant.button:Label(who and "Entzaubern" or "Auswählen")
          page.enchant.button:Active(not giving)
          page.enchant:Show()
          y = y + 48 + 8
        end
        y = y + 4
      end
    end
    page.items:Trim(#items)
    page.specs:Trim(nSpec)
    page.rolls:Trim(nRoll)
    page.scroll:Fit(y)
  end,
}
