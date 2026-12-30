-- Reserve Roller, Seite "Mehr": Einstellungen, Testlauf, Export und Import.
local _, NS = ...
local K = NS.K
local W = NS.PAGE_W

local function Entry(page, y, head, sub, right)
  local f = K.Card(page, W, 54)
  f:SetPoint("TOPLEFT", 0, -y)
  local a, b = K.Lines(f, 14, right)
  a:SetText(head)
  b:SetText(sub)
  f.sub = b
  return f
end

-- Textfeld für Export und Import, liegt über der Seite
local function ShowBox(page, export)
  page.box:Show()
  page.main:Hide()
  page.boxTitle:SetText(export and "Bonusliste exportieren" or "Bonusliste importieren")
  page.boxHint:SetText(export and "Mit Strg+C kopieren und zum Beispiel über Discord verschicken."
    or "Den Text mit Strg+V einfügen und auf Importieren klicken.")
  page.edit:SetText(export and NS.ExportBonus() or "")
  page.import:SetShown(not export)
  page.edit:SetFocus()
  if export then page.edit:HighlightText() end
end

NS.pages.more = {
  build = function(page)
    local m = CreateFrame("Frame", nil, page)
    m:SetAllPoints()
    page.main = m
    local a = Entry(m, 4, "Automatisch würfeln", "Aus: Reservierer würfeln selbst", 66)
    page.auto = K.Switch(a, function() NS.SetOn(not NS.DB().on) end)
    page.auto:SetPoint("RIGHT", -12, 0)
    page.auto.caption = "Automatikschalter"
    local h = Entry(m, 64, "Blizzard-Beutefenster ausblenden", "Solange dieses Fenster offen ist", 66)
    page.cover = K.Switch(h, function() NS.SetHideLoot(not NS.HideLoot()) end)
    page.cover:SetPoint("RIGHT", -12, 0)
    page.cover.caption = "Beutefensterschalter"
    local i = Entry(m, 124, "Symbol an der Minimap", "Zurückholen mit /srloot symbol", 66)
    page.icon = K.Switch(i, function() NS.ToggleIcon(); NS.Render() end)
    page.icon:SetPoint("RIGHT", -12, 0)
    page.icon.caption = "Symbolschalter"
    local t = Entry(m, 184, "Testlauf", "Beute durchspielen, nur für dich", 116)
    page.test = K.Button(t, "", nil, 32, "accent", function() NS.ToggleTest(); NS.Render() end)
    page.test:SetPoint("RIGHT", -12, 0)
    local r = Entry(m, 244, "Reserven", "Liste im Chat, nur für dich", 116)
    K.Button(r, "Anzeigen", nil, 32, "plain", function() NS.ShowReserves() end):SetPoint("RIGHT", -12, 0)
    local d = Entry(m, 304, "Entzauberer", "", 116)
    page.enchanter = d.sub
    K.Button(d, "Wählen", nil, 32, "plain", function() NS.Open("enchant") end):SetPoint("RIGHT", -12, 0)
    local z = Entry(m, 364, "Würfelzeit", "Nach dem Posten", 136)
    K.Button(z, "+", 28, 28, "plain", function() NS.SetRollTime(NS.RollTime() + 5) end):SetPoint("RIGHT", -12, 0)
    page.time = K.Text(z, 13, "text", true)
    page.time:SetPoint("CENTER", z, "RIGHT", -68, 0)
    K.Button(z, "−", 28, 28, "plain", function() NS.SetRollTime(NS.RollTime() - 5) end):SetPoint("RIGHT", -96, 0)
    local e = Entry(m, 424, "Bonusliste", "Weitergeben", 186)
    local import = K.Button(e, "Import", nil, 32, "plain", function() ShowBox(page, false) end)
    import:SetPoint("RIGHT", -12, 0)
    K.Button(e, "Export", nil, 32, "plain", function() ShowBox(page, true) end):SetPoint("RIGHT", import, "LEFT", -6, 0)

    local b = CreateFrame("Frame", nil, page)
    b:SetAllPoints()
    b:Hide()
    page.box = b
    page.boxTitle = K.Text(b, 15, "text", true)
    page.boxTitle:SetPoint("TOPLEFT", 2, -8)
    page.boxHint = K.Text(b, 12, "muted")
    page.boxHint:SetPoint("TOPLEFT", 2, -32)
    page.boxHint:SetWidth(W - 4)
    page.boxHint:SetWordWrap(true)
    local well = CreateFrame("Frame", nil, b)
    well:SetPoint("TOPLEFT", 0, -70)
    well:SetSize(W, NS.PAGE_H - 70 - 62)
    K.Fill(well, 12, "well")
    K.Edge(well, 12, "line")
    local scroll = CreateFrame("ScrollFrame", nil, well)
    scroll:SetPoint("TOPLEFT", 10, -10)
    scroll:SetPoint("BOTTOMRIGHT", -10, 10)
    page.edit = CreateFrame("EditBox", nil, scroll)
    page.edit:SetMultiLine(true)
    page.edit:SetFontObject("ChatFontNormal")
    page.edit:SetWidth(W - 20)
    page.edit:SetAutoFocus(false)
    page.edit:SetScript("OnEscapePressed", function(x) x:ClearFocus() end)
    scroll:SetScrollChild(page.edit)
    scroll:EnableMouse(true)
    scroll:SetScript("OnMouseDown", function() page.edit:SetFocus() end)
    local function Back() page.edit:ClearFocus(); page.box:Hide(); page.main:Show() end
    page.back = Back
    local half = (W - 8) / 2
    K.Button(b, "Zurück", half, 38, "plain", Back):SetPoint("BOTTOMLEFT", 0, 12)
    page.import = K.Button(b, "Importieren", half, 38, "gold", function() if NS.ImportBonus(page.edit:GetText()) then Back() end end)
    page.import:SetPoint("BOTTOMRIGHT", 0, 12)
  end,
  open = function(page) page.back() end,
  render = function(page)
    page.auto:Set(NS.DB().on)
    page.cover:Set(NS.HideLoot())
    local sec = NS.RollTime()
    page.time:SetText(sec > 0 and sec .. " s" or "Aus")
    page.icon:Set(NS.IconShown())
    local d = NS.DB().enchant or {}
    page.enchanter:SetText(not d.main and not d.backup and "Bekommt Items, die keiner will"
      or (d.main or "niemand") .. (d.backup and ", Ersatz: " .. d.backup or ""))
    page.test:Label(NS.test and "Beenden" or "Starten")
  end,
}
