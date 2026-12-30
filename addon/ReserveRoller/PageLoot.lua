-- Reserve Roller, Seite "Beute": oben live die reservierten Items, darunter freie Items, darunter die Würfe nach Mainspec und Offspec.
local _, NS = ...
local K = NS.K
local W = NS.PAGE_W

local function ItemCard(parent)
  local f = K.Card(parent, W, 56)
  f:EnableMouse(true)
  f.icon = K.ItemIconFrame(f)
  f.icon:SetPoint("LEFT", 10, 0)
  f.head, f.sub = K.Lines(f, 57, 118)
  f.post = K.Button(f, "Posten", nil, 32, "gold", function() if f.sole then NS.GiveSole(f.item) else NS.Post(f.item) end end)
  f.post:SetPoint("RIGHT", -10, 0)
  -- Restzeit als Balken am unteren Rand, läuft zwischen den Sekunden weich weiter
  f.bar = CreateFrame("Frame", nil, f)
  f.bar:SetPoint("BOTTOMLEFT", 12, 3)
  f.bar:SetSize(1, 2)
  f.bar.fill = f.bar:CreateTexture(nil, "ARTWORK")
  f.bar.fill:SetTexture("Interface\\Buttons\\WHITE8X8")
  f.bar.fill:SetAllPoints()
  function f.bar:Set(left, limit)
    self:SetShown(left ~= nil)
    if not left then return end
    self.left, self.limit = left, limit
    self:SetWidth(math.max(1, (W - 24) * left / limit))
    K.Tint(self.fill, left <= 5 and "red" or "accent")
  end
  f.bar:SetScript("OnUpdate", function(b, elapsed)
    b.left = math.max(0, b.left - elapsed)
    b:SetWidth(math.max(1, (W - 24) * b.left / b.limit))
  end)
  f.status = K.Text(f, 12, "muted", true)
  f.status:SetPoint("RIGHT", -14, 0)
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
  f.give = K.Button(f, "Zuteilen", nil, 26, "plain", function() NS.Assign(f.entry) end)
  f.give:SetPoint("RIGHT", -10, 0)
  f.note = K.Text(f, 12, "accent", true)
  f.note:SetPoint("RIGHT", -14, 0)
  return f
end

local STATE = {
  wait = { "Wartet", "faint" }, roll = { "Würfelt …", "accent" }, give = { "Übergabe …", "accent" },
  done = { "Vergeben", "accent" }, fail = { "Nicht angekommen", "red" },
}

local function AutoDetail(e)
  if e.winner then
    return K.Colored(e.winner, K.PlayerColor(e.winner)) .. "  ·  " .. (e.roll and "Wurf " .. e.roll or "einzige Reserve")
  end
  if e.state ~= "roll" then return "Reserviert" end
  if e.tie then return "Gleichstand, neuer Wurf" end
  if e.away and #e.away > 0 then return "Nicht da: " .. table.concat(e.away, ", ") end
  return #e.rolls .. " Reservierer"
end

local function BonusNote(r)
  if not r.bonus or r.bonus == 0 then return "" end
  return K.Colored(("   %d %s %d Bonus"):format(r.roll, r.bonus > 0 and "+" or "-", math.abs(r.bonus)), K.C.faint)
end

local function EnchantRow(parent)
  local f = K.Card(parent, W, 48)
  f.head, f.sub = K.Lines(f, 14, 128)
  f.button = K.Button(f, "", nil, 26, "accent", function()
    if NS.Enchanter() then NS.Disenchant() else NS.Open("enchant") end
  end)
  f.button:SetPoint("RIGHT", -10, 0)
  return f
end

-- Gold und Items unter der Plünderschwelle, solange das Beutefenster von Blizzard ausgeblendet ist
local function SmallRow(parent)
  local f = K.Card(parent, W, 48)
  f.head, f.sub = K.Lines(f, 14, 128)
  f.head:SetText("Kleine Beute")
  f.button = K.Button(f, "Aufnehmen", nil, 26, "plain", function() NS.TakeSmallLoot() end)
  f.button:SetPoint("RIGHT", -10, 0)
  return f
end

NS.pages.loot = {
  build = function(page)
    page.scroll = K.Scroll(page, W)
    page.auto = K.Check(page, W, "Automatisch würfeln", function() NS.SetOn(not NS.DB().on) end)
    page.auto:SetPoint("TOPLEFT", 0, -2)
    page.scroll:SetPoint("TOPLEFT", 0, -36)
    page.scroll:SetHeight(NS.PAGE_H - 42)
    local child = page.scroll.child
    page.autoLabel = K.Section(child)
    page.label = K.Section(child)
    page.items = K.Pool(function() return ItemCard(child) end)
    page.specs = K.Pool(function() return SpecRow(child) end)
    page.rolls = K.Pool(function() return RollRow(child) end)

    page.enchant = EnchantRow(child)
    page.small = SmallRow(child)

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
    local items, auto, round, giving = NS.ManualItems(), NS.AutoItems(), NS.Round()
    page.auto:Set(NS.DB().on, NS.DB().on and "Addon würfelt" or "Spieler würfeln selbst")
    page.empty:SetShown(#items + #auto == 0)
    page.scroll:SetShown(#items + #auto > 0)
    page.test:Label(NS.test and "Test beenden" or "Testlauf starten")
    local y, nItem, nSpec, nRoll = 0, 0, 0, 0
    page.enchant:Hide()

    -- Reservierte Items. Die Würfe stehen nur beim laufenden oder zuletzt ausgewürfelten.
    page.autoLabel:SetShown(#auto > 0)
    local open
    for _, e in ipairs(auto) do if e.rolls and (not open or e.state ~= "wait") then open = e end end
    if #auto > 0 then
      page.autoLabel:ClearAllPoints()
      page.autoLabel:SetPoint("TOPLEFT", 2, -4)
      page.autoLabel:Set("Reserviert", #auto)
      y = 28
    end
    for _, e in ipairs(auto) do
      nItem = nItem + 1
      local card = page.items:Get(nItem)
      card.item = e
      card:ClearAllPoints()
      card:SetPoint("TOPLEFT", 0, -y)
      card:Highlight(e.state == "roll" or e.state == "give")
      local color = K.QualityColor(K.ItemQuality(e.id))
      card.icon:Set(e.icon or K.ItemIcon(e.id), color)
      card.head:SetText(K.LinkName(e.link))
      card.head:Color(color)
      card.sub:SetText(AutoDetail(e))
      card.post:Hide()
      card.bar:Set(nil)
      card.status:Show()
      card.status:SetText(STATE[e.state][1])
      card.status:Color(STATE[e.state][2])
      y = y + 56 + 8
      if e == open then
        local list, best = {}, nil
        for i, r in ipairs(e.rolls) do
          list[i] = r
          if r.total and (not best or r.total > best) then best = r.total end
        end
        if e.winner then table.sort(list, function(a, b) -- fertig: nach Ergebnis statt nach Reihenfolge
          if a.total ~= b.total then return a.total > b.total end
          return a.player < b.player
        end) end
        for _, r in ipairs(list) do
          nRoll = nRoll + 1
          local line = page.rolls:Get(nRoll)
          local lead = r.total and r.total == best
          line:ClearAllPoints()
          line:SetPoint("TOPLEFT", 0, -y)
          line.badge.edge:Set(lead and "accent" or "line")
          line.roll:SetText(r.total or "–")
          line.roll:Color(lead and "accent" or "muted")
          line.name:SetText(r.player .. BonusNote(r))
          line.name:Color(K.PlayerColor(r.player))
          line.give:Hide()
          line.note:Show()
          line.note:SetText(lead and (e.winner and "Gewinnt" or "Führt") or "")
          y = y + 34
        end
        y = y + 8
      end
    end

    page.label:SetShown(#items > 0)
    if #items > 0 then
      page.label:ClearAllPoints()
      page.label:SetPoint("TOPLEFT", 2, -(y + 4))
      page.label:Set(NS.DB().on and "Freie Beute" or "Beute", #items)
      y = y + 28
    end
    for _, e in ipairs(items) do
      nItem = nItem + 1
      local card = page.items:Get(nItem)
      card.post:Show()
      card.status:Hide()
      local on = round and round.key == e.key
      card.item = e
      card:ClearAllPoints()
      card:SetPoint("TOPLEFT", 0, -y)
      card:Highlight(on)
      local color = K.QualityColor(K.ItemQuality(e.id))
      card.icon:Set(e.icon or (GetLootSlotInfo(e.slot)), color)
      card.head:SetText(K.LinkName(e.link))
      card.head:Color(color)
      local n = on and #round.rolls or 0
      card.sub:SetText((e.count > 1 and e.count .. "×  ·  " or "")
        .. (not on and (e.res and "Reserviert von " .. table.concat(e.res, ", ") or "nicht reserviert") or n == 0 and (round.over and "keine Würfe" or "warte auf Würfe") or n == 1 and "1 Wurf" or n .. " Würfe")
        .. (on and round.left and "  ·  noch " .. round.left .. " s" or on and round.over and "  ·  Zeit um" or ""))
      card.bar:Set(on and round.left or nil, on and round.limit)
      card.sole = not on and e.res and #e.res == 1
      card.post:Label(on and "Neu posten" or card.sole and "Vergeben" or "Posten")
      card.post:Style(on and "plain" or "gold")
      card.post:Active(not giving)
      y = y + 56 + 8
      if on then
        for spec, s in ipairs(round.specs) do
          local count = 0
          for _, r in ipairs(round.rolls) do if r.spec == spec then count = count + 1 end end
          if round.allowed and spec == 2 and count == 0 then break end -- Würfe ohne Reserve nur zeigen, wenn es welche gibt
          nSpec = nSpec + 1
          local row = page.specs:Get(nSpec)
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
              line.give:Show()
              line.note:Hide()
              line:ClearAllPoints()
              line:SetPoint("TOPLEFT", 0, -y)
              line.badge.edge:Set(s.color)
              line.roll:SetText(r.total)
              line.roll:Color(s.color)
              line.name:SetText(r.player .. BonusNote(r) .. (r.late and K.Colored("   zu spät", K.C.faint) or ""))
              line.name:Color(K.PlayerColor(r.player))
              line.give:Style(r == round.rolls[1] and "gold" or "plain")
              line.give:Active(not giving)
              y = y + 34
            end
          end
          y = y + 6
        end
        if n == 0 and (not round.allowed or not round.left) then -- bei Reserven erst nach Ablauf der Zeit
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
    local small = NS.SmallLoot()
    page.small:SetShown(#small > 0)
    if #small > 0 then
      page.small:ClearAllPoints()
      page.small:SetPoint("TOPLEFT", 0, -y)
      page.small.sub:SetText(#small == 1 and "1 Teil, Kleines oder Gold" or ("%d Teile, Kleines oder Gold"):format(#small))
      y = y + 48 + 8
    end
    page.items:Trim(nItem)
    page.specs:Trim(nSpec)
    page.rolls:Trim(nRoll)
    page.scroll:Fit(y)
  end,
}
