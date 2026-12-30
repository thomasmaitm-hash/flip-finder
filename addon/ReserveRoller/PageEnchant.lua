-- Reserve Roller, Unterseite von "Mehr": Entzauberer und Ersatz auswählen.
local _, NS = ...
local L = NS.L
local K = NS.K
local W = NS.PAGE_W
local source

local function Set(slot, name)
  local db = NS.DB()
  db.enchant = db.enchant or {}
  local other = slot == "main" and "backup" or "main"
  if db.enchant[slot] == name then
    db.enchant[slot] = nil
  else
    db.enchant[slot] = name
    if db.enchant[other] == name then db.enchant[other] = nil end
  end
  NS.Render()
end

local function Row(parent)
  local f = K.Card(parent, W, 48)
  f.avatar = K.Avatar(f)
  f.avatar:SetPoint("LEFT", 10, 0)
  f.head, f.sub = K.Lines(f, 52, 168)
  f.main = K.Button(f, L"Erster", nil, 26, "plain", function() Set("main", f.entry.name) end)
  f.backup = K.Button(f, L"Ersatz", nil, 26, "plain", function() Set("backup", f.entry.name) end)
  f.backup:SetPoint("RIGHT", -10, 0)
  f.main:SetPoint("RIGHT", f.backup, "LEFT", -6, 0)
  return f
end

NS.pages.enchant = {
  tab = "more",
  build = function(page)
    local title = K.Text(page, 15, "text", true)
    title:SetPoint("TOPLEFT", 2, -8)
    title:SetText(L"Entzauberer wählen")
    local sub = K.Text(page, 12, "muted")
    sub:SetPoint("TOPLEFT", 2, -32)
    sub:SetWidth(W - 4)
    sub:SetText(L"Fehlt der Erste, bekommt der Ersatz die Items.")
    page.raid = K.Button(page, "Raid", 70, 34, "accent", function() source = "raid"; NS.Render() end)
    page.raid:SetPoint("TOPLEFT", 0, -56)
    page.guild = K.Button(page, L"Gilde", 70, 34, "plain", function() source = "guild"; NS.Render() end)
    page.guild:SetPoint("TOPLEFT", 76, -56)
    page.search = K.Input(page, W - 152, 34, L"Name suchen")
    page.search:SetPoint("TOPRIGHT", 0, -56)
    page.search:OnChange(function() page.scroll:To(0); NS.Render() end)
    page.scroll = K.Scroll(page, W)
    page.scroll:SetPoint("TOPLEFT", 0, -100)
    page.scroll:SetHeight(NS.PAGE_H - 100 - 62)
    page.rows = K.Pool(function() return Row(page.scroll.child) end)
    page.empty = K.Text(page, 13, "muted")
    page.empty:SetPoint("CENTER", 0, 10)
    K.Button(page, L"Fertig", W, 38, "gold", function() NS.Open("more") end):SetPoint("BOTTOMLEFT", 0, 12)
  end,
  open = function() source = IsInGroup() and "raid" or "guild" end,
  render = function(page)
    page.raid:Style(source == "raid" and "accent" or "plain")
    page.guild:Style(source == "guild" and "accent" or "plain")
    local chosen, list = NS.DB().enchant or {}, {}
    local all = NS.TrustList(source, page.search:Value(), true)
    -- Ausgewählte zuerst, auch wenn sie gerade nicht in der Liste stehen
    for _, slot in ipairs({ "main", "backup" }) do
      local name = chosen[slot]
      if name then
        local found = { name = name, info = L"nicht in der Liste" }
        for _, e in ipairs(all) do if e.name == name then found = e end end
        list[#list + 1] = found
      end
    end
    for _, e in ipairs(all) do
      if #list < 100 and e.name ~= chosen.main and e.name ~= chosen.backup then list[#list + 1] = e end
    end
    for i, e in ipairs(list) do
      local row = page.rows:Get(i)
      row.entry = e
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 0, -(i - 1) * 54)
      local color = K.ClassColor(e.class)
      row.avatar:Set(e.name, color)
      row.head:SetText(e.name)
      row.head:Color(color)
      row.sub:SetText(e.info or e.online and "online" or "offline")
      row:Highlight(e.name == chosen.main or e.name == chosen.backup)
      row.main:Style(e.name == chosen.main and "accent" or "plain")
      row.backup:Style(e.name == chosen.backup and "accent" or "plain")
    end
    page.rows:Trim(#list)
    page.empty:SetText(source == "raid" and L"Du bist in keiner Gruppe." or L"Niemand gefunden.")
    page.empty:SetShown(#list == 0)
    page.scroll:Fit(#list * 54 - 6)
  end,
}
