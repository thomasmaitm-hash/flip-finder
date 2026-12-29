-- Reserve Roller, Seite "Verlauf": alle Drops eines Raids, automatisch und von Hand vergebene.
local _, NS = ...
local K = NS.K
local W = NS.PAGE_W
local shown = 1        -- 1 = neuester Raid
local filter = "all"
local FILTERS = { { "all", "Alle", 0.22 }, { "res", "Reserviert", 0.33 }, { "free", "Frei", 0.21 }, { "open", "Offen", 0.24 } }
local HOW = {
  auto = { "Automatisch", "accent" }, ms = { "Mainspec", "text" }, os = { "Offspec", "text" },
  enchant = { "Entzaubert", "amber" }, hand = { "Von Hand", "text" },
}

local function Match(e, which)
  return which == "all" or which == "res" and e.res ~= nil or which == "free" and e.res == nil or which == "open" and not e.done
end

local function Row(parent)
  local f = K.Card(parent, W, 52)
  f:EnableMouse(true)
  f.icon = K.ItemIconFrame(f)
  f.icon:SetPoint("LEFT", 9, 0)
  f.head, f.sub = K.Lines(f, 55, 92)
  f.how = K.Text(f, 12, "text", true)
  f.how:SetPoint("RIGHT", -12, 8)
  f.time = K.Text(f, 12, "faint")
  f.time:SetPoint("RIGHT", -12, -9)
  f:SetScript("OnEnter", function()
    local e = f.entry
    if not e.link:find("item:%d") then return end
    GameTooltip:SetOwner(f, "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(e.link)
    if e.src then GameTooltip:AddLine("Beute von: " .. e.src, 1, 1, 1) end
    if e.res then GameTooltip:AddLine("Reserviert von: " .. table.concat(e.res, ", "), 1, 1, 1, true) end
    GameTooltip:Show()
  end)
  f:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return f
end

local function Colored(name, class)
  local c = K.ClassColor(class)
  return ("|cff%02x%02x%02x%s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, name)
end

local function Detail(e)
  if not e.done then return e.res and "Reserviert von " .. table.concat(e.res, ", ") or "Nicht reserviert" end
  if not e.winner then return "Empfänger unbekannt" end
  local text = Colored(e.winner, e.class)
  if e.roll then return text .. "  ·  Wurf " .. e.roll end
  if e.how == "auto" then return text .. "  ·  ohne Wurf" end
  return text
end

NS.pages.log = {
  build = function(page)
    local top = K.Card(page, W, 58)
    top:SetPoint("TOPLEFT", 0, -4)
    page.raid, page.info = K.Lines(top, 14, 78)
    page.newer = K.Button(top, "›", 28, 28, "plain", function() shown = shown - 1; page.scroll:To(0); NS.Render() end)
    page.newer:SetPoint("RIGHT", -12, 0)
    page.older = K.Button(top, "‹", 28, 28, "plain", function() shown = shown + 1; page.scroll:To(0); NS.Render() end)
    page.older:SetPoint("RIGHT", -46, 0)
    page.top = top

    local seg = CreateFrame("Frame", nil, page)
    seg:SetSize(W, 36)
    seg:SetPoint("TOPLEFT", 0, -70)
    K.Fill(seg, 10, "well")
    page.seg, page.tabs = seg, {}
    local x = 3
    for _, t in ipairs(FILTERS) do
      local w = (W - 6) * t[3]
      local b = K.Button(seg, t[2], w, 30, "plain", function() filter = t[1]; page.scroll:To(0); NS.Render() end)
      b:SetPoint("LEFT", x, 0)
      x = x + w
      page.tabs[t[1]] = b
    end
    page.scroll = K.Scroll(page, W)
    page.scroll:SetPoint("TOPLEFT", 0, -114)
    page.scroll:SetHeight(NS.PAGE_H - 114 - 6)
    page.rows = K.Pool(function() return Row(page.scroll.child) end)
    page.empty = K.Text(page, 13, "muted")
    page.empty:SetWidth(280)
    page.empty:SetWordWrap(true)
    page.empty:SetJustifyH("CENTER")
    page.empty:SetPoint("CENTER", 0, -10)
  end,
  open = function(page) shown = 1; page.scroll:To(0) end,
  render = function(page)
    local raids = NS.History()
    shown = math.max(1, math.min(shown, #raids))
    local raid = raids[shown]
    page.top:SetShown(raid ~= nil)
    page.seg:SetShown(raid ~= nil)
    local count, list = { all = 0, res = 0, free = 0, open = 0 }, {}
    for _, e in ipairs(raid and raid.items or {}) do
      for which in pairs(count) do if Match(e, which) then count[which] = count[which] + 1 end end
      if Match(e, filter) then table.insert(list, 1, e) end -- neueste oben
    end
    if raid then
      page.raid:SetText(raid.iname)
      page.info:SetText(("%s  ·  %d %s"):format(date("%d.%m.%Y", raid.t), count.all, count.all == 1 and "Item" or "Items"))
      page.newer:Active(shown > 1)
      page.older:Active(shown < #raids)
      for _, t in ipairs(FILTERS) do
        page.tabs[t[1]]:Label(t[2] .. " " .. count[t[1]])
        page.tabs[t[1]]:Style(filter == t[1] and "plain" or "tab")
      end
    end
    for i, e in ipairs(list) do
      local row = page.rows:Get(i)
      row.entry = e
      row:ClearAllPoints()
      row:SetPoint("TOPLEFT", 0, -(i - 1) * 58)
      local color = K.QualityColor(e.q or K.ItemQuality(e.id))
      row.icon:Set(K.ItemIcon(e.id), color)
      row.head:SetText(K.LinkName(e.link))
      row.head:Color(color)
      row.sub:SetText(Detail(e))
      local how = e.done and HOW[e.how] or { "Offen", "red" }
      row.how:SetText(how[1])
      row.how:Color(how[2])
      row.time:SetText(date("%H:%M", e.done or e.t))
    end
    page.rows:Trim(#list)
    page.empty:SetShown(#list == 0)
    page.empty:SetText(raid and "Hier ist nichts dabei."
      or "Noch keine Beute erfasst. Sobald du als Plündermeister Beute öffnest, erscheint hier jedes Item mit Gewinner und Wurf.")
    page.scroll:Fit(#list * 58 - 6)
  end,
}
