-- Reserve Roller, Seite "Bonus": Schalter, Auswahl nach Schlachtzug, alle Boni zum Korrigieren.
local _, NS = ...
local L = NS.L
local K = NS.K
local W = NS.PAGE_W
local filter -- Schlachtzug, nil = alle

local function Row(parent)
  local f = K.Card(parent, W, 48)
  f.avatar = K.Avatar(f)
  f.avatar:SetPoint("LEFT", 10, 0)
  f.head, f.sub = K.Lines(f, 52, 116)
  f.plus = K.Button(f, "+", 24, 24, "plain", function() NS.AdjustBonus(f.entry, 10) end)
  f.plus:SetPoint("RIGHT", -10, 0)
  f.value = K.Text(f, 15, "gold", true)
  f.value:SetPoint("CENTER", f, "RIGHT", -60, 0)
  f.minus = K.Button(f, "−", 24, 24, "plain", function() NS.AdjustBonus(f.entry, -10) end)
  f.minus:SetPoint("RIGHT", -86, 0)
  return f
end

NS.pages.bonus = {
  build = function(page)
    local top = K.Card(page, W, 58)
    top:SetPoint("TOPLEFT", 0, -4)
    local head, sub = K.Lines(top, 14, 66)
    head:SetText(L"Bad-Luck-Bonus")
    sub:SetText(L"+10 pro verlorenem Wurf, höchstens +50")
    page.switch = K.Switch(top, function() NS.SetBonus(not NS.BonusDB().on) end)
    page.switch:SetPoint("RIGHT", -12, 0)
    page.switch.caption = "Bonusschalter"
    page.chips = K.Pool(function()
      return K.Button(page, "", nil, 26, "plain", function(b) filter = b.inst; page.scroll:To(0); NS.Render() end, true)
    end)
    page.label = K.Section(page)
    page.scroll = K.Scroll(page, W)
    page.rows = K.Pool(function() return Row(page.scroll.child) end)
    page.empty = K.Text(page, 13, "muted")
    page.empty:SetWidth(280)
    page.empty:SetWordWrap(true)
    page.empty:SetJustifyH("CENTER")
    page.empty:SetPoint("CENTER", 0, -10)
    page.empty:SetText(L"Noch keine Boni. Wer bei eingeschaltetem Bonus einen Wurf auf ein reserviertes Item verliert, erscheint hier.")
    page.last = K.Text(page, 12, "faint")
    page.last:SetPoint("BOTTOMLEFT", 2, 58)
    page.last:SetWidth(W - 4)
    local half = (W - 8) / 2
    K.Button(page, L"Liste posten", half, 38, "plain", function() NS.PostBonus(filter) end):SetPoint("BOTTOMLEFT", 0, 12)
    K.Button(page, L"Regel posten", half, 38, "gold", function() NS.PostRule() end):SetPoint("BOTTOMRIGHT", 0, 12)
  end,
  render = function(page)
    page.switch:Set(NS.BonusDB().on)
    local all, insts, known = NS.BonusRows(), { { nil, L"Alle" } }, {}
    for _, r in ipairs(all) do
      if not known[r.inst] then known[r.inst] = true; insts[#insts + 1] = { r.inst, r.iname } end
    end
    if filter and not known[filter] then filter = nil end
    local x, y = 0, 70
    for i, t in ipairs(insts) do
      local chip = page.chips:Get(i)
      chip.inst = t[1]
      chip:Label(t[2])
      chip:Style(filter == t[1] and "accent" or "chip")
      local w = math.min(W, chip:GetWidth())
      if x > 0 and x + w > W then x, y = 0, y + 32 end
      chip:SetWidth(w)
      chip:ClearAllPoints()
      chip:SetPoint("TOPLEFT", x, -y)
      x = x + w + 6
    end
    page.chips:Trim(#insts)
    y = y + 34

    local n = 0
    for _, r in ipairs(all) do
      if not filter or r.inst == filter then
        n = n + 1
        local row = page.rows:Get(n)
        row.entry = r
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", 0, -(n - 1) * 54)
        local color = K.PlayerColor(r.player)
        row.avatar:Set(r.player, color)
        row.head:SetText(r.player)
        row.head:Color(color)
        row.value:SetText("+" .. r.value)
        row.sub:SetText("Item " .. r.item)
        row.sub:Color("muted")
        LootReserve.ItemCache:Item(r.item):OnCache(function(item)
          if row.entry ~= r then return end
          row.sub:SetText(K.LinkName(item:GetLink()))
          row.sub:Color(K.QualityColor(item:GetQuality()))
        end)
      end
    end
    page.rows:Trim(n)
    page.label:SetPoint("TOPLEFT", 2, -y)
    page.label:Set(L"Boni", n)
    page.label:SetShown(n > 0)
    page.empty:SetShown(n == 0)
    y = y + 24
    page.scroll:ClearAllPoints()
    page.scroll:SetPoint("TOPLEFT", 0, -y)
    page.scroll:SetHeight(NS.PAGE_H - y - 82)
    page.scroll:Fit(n * 54 - 6)
    local last = NS.LastEntry()
    page.last:SetText(last and (L"Letzter Eintrag: %s von %s"):format(date(L"%d.%m. %H:%M", last.t), last.by) or "")
  end,
}
