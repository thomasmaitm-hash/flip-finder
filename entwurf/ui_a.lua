-- Market Goblin, Fenster und Auktionshaus. Kaufen, Einstellen und Abbrechen passieren nur nach einem Klick des Spielers.
local FF, D, K = FlipFinder, FlipFinderData, FlipFinder.K
local M, G, AH = FF.Money, K.Money, C_AuctionHouse
local W, HEAD, NAV, CW = 820, 68, 86, 704 -- Breite, Kopf, Leiste links, Breite der Karten
local SETS = { "B", "A", "D", "E" }
local SETNAME = { B = "PvE", A = "PvP", D = "Rollenspiel", E = "Rollenspiel PvP" }
FF.PROF = { alchemy = "Alchemie", blacksmithing = "Schmieden", cooking = "Kochen", enchanting = "Verzaubern", engineering = "Ingenieur", ["first-aid"] = "Erste Hilfe", fishing = "Angeln", herbalism = "Kräuter", leatherworking = "Leder", mining = "Bergbau", skinning = "Kürschner", tailoring = "Schneider" }
local db, faction, atAH, atNeutral
local page, more, open = "buy", "lists", nil       -- Bereich, Unterbereich von „Mehr“, aufgeklappte Karte
local ents, stage = {}, nil                        -- Inhalt der Liste, laufender Kauf oder laufendes Einstellen
local slots, done, skipped, owned, asked = {}, {}, {}, {}, {}
local scan, pending, ownQuery, prof, sure
local refresh, draw, cancelQuote
local say
local RC = { [0] = "accent", "accent", "amber", "red" }
local RN = { [0] = "Keins", "Gering", "Mittel", "Hoch" }
FF.atAH = function() return atAH end
-- Was zu einer Karte gehört und das Neuzeichnen überlebt: Angebote, gewählte Menge, eingetragener Preis
local function slot(d) local s = slots[d.key]; if not s then s = {}; slots[d.key] = s end return s end

-- ---------- Namen ----------
local names = {}
FF.names = names
local function itemName(id)
  if not id then return nil end
  local n = names[id] or C_Item.GetItemNameByID(id)
  if n then names[id] = n elseif names[id] == nil then names[id] = false; C_Item.RequestLoadItemDataByID(id) end
  return n or nil
end
FF.ItemName = itemName
local function quality(id)
  local q = id and C_Item.GetItemQualityByID(id)
  local c = q and q ~= 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  return c and { c.r, c.g, c.b } or K.C.text
end
local function nameOf(d)
  if d.no then
    -- „… des Bären“: Der volle Name kommt vom Spiel; kennt es den Zusatz nicht, hilft der englische weiter
    local base, full = itemName(d.id), C_Item.GetItemInfo(d.link)
    if not base then return "lädt …" end
    return full and full ~= base and full or base .. (FF.Suffix(d.no) and " (" .. FF.Suffix(d.no) .. ")" or "")
  end
  local k = d.itemKey
  if k and (k.itemSuffix or 0) ~= 0 and not d.link and atAH then
    local base, info = itemName(d.id), AH.GetItemKeyInfo(k)
    local full = info and info.itemName or d.name
    if full and full ~= base then return full end
    if base then return base .. (FF.Suffix(tostring(k.itemSuffix)) and " (" .. FF.Suffix(tostring(k.itemSuffix)) .. ")" or "") end
  end
  return d.name or itemName(d.id) or "lädt …"
end
-- Tooltip genau dieses Items: „des Gorillas“ steckt nur im Link oder im Schlüssel des Auktionshauses, nicht in der Nummer
function FF.RowTip(d)
  local k = d.itemKey
  if d.link then GameTooltip:SetHyperlink(d.link) return end
  if k and (k.itemSuffix or 0) ~= 0 then
    local link = AH.GetItemKeySampleLink and AH.GetItemKeySampleLink(k)
    if type(link) == "string" and link ~= "" then GameTooltip:SetHyperlink(link) return end
    if GameTooltip.SetItemKey then GameTooltip:SetItemKey(k.itemID, k.itemLevel or 0, k.itemSuffix, AH.GetItemKeyRequiredLevel and AH.GetItemKeyRequiredLevel(k) or 0) return end
  end
  GameTooltip:SetItemByID(d.id)
end
local function count(n) return (tostring(n):reverse():gsub("(%d%d%d)", "%1."):reverse():gsub("^%.", "")) end
FF.word = function(x) local d = x and FF.DIR[x.dir]; if not d then return "keine Prognose", "faint" end return d[1], d[2] < 0 and "red" or d[2] > 0 and "accent" or "muted" end

-- ---------- Fenster ----------
local f = CreateFrame("Frame", "FlipFinderFrame", UIParent)
f:SetSize(W, 556); f:SetPoint("CENTER", 0, 0); f:SetFrameStrata("HIGH"); f:SetToplevel(true); f:Hide()
f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
local embedded, ahTab = false, nil
f:SetScript("OnDragStart", function() if not embedded then f:StartMoving() end end)
f:SetScript("OnDragStop", function() if embedded then return end f:StopMovingOrSizing(); local p, _, r, x, y = f:GetPoint(1); db.pos = { p, r, x, y } end)
tinsert(UISpecialFrames, "FlipFinderFrame")
K.Fill(f, 18, "window"); K.Edge(f, 18, "edge")
do local g = K.Image(f, "glow.tga", 260, "accent", "BORDER"); g:SetPoint("TOPLEFT", 0, 0); g:SetAlpha(0.13) end
K.Image(f, "Logo.tga", 42):SetPoint("TOPLEFT", 14, -13)
do local t = K.Text(f, 17, "text", true); t:SetPoint("TOPLEFT", 67, -16); t:SetText("Market Goblin") end
local dot, status = K.Image(f, "disc32.tga", 7, "accent"), K.Text(f, 12, "muted")
dot:SetPoint("TOPLEFT", 68, -43); status:SetPoint("LEFT", dot, "RIGHT", 6, 0); status:SetWidth(430)
local function round(icon, x, tip, fn)
  local b = CreateFrame("Button", nil, f); b:SetSize(32, 32); b:SetPoint("TOPRIGHT", x, -19)
  local fill = K.Fill(b, 16, "card"); K.Image(b, icon, 20, "muted"):SetPoint("CENTER")
  b:SetScript("OnEnter", function() fill:Set("raised"); GameTooltip:SetOwner(b, "ANCHOR_BOTTOM"); GameTooltip:SetText(type(tip) == "function" and tip() or tip); GameTooltip:Show() end)
  b:SetScript("OnLeave", function() fill:Set("card"); GameTooltip:Hide() end)
  b:SetScript("OnClick", fn); b.caption = icon
  return b
end
local search = K.Input(f, 200, 34, "Item suchen"); search:SetPoint("TOPRIGHT", -96, -18)
local side = CreateFrame("Frame", nil, f); side:SetPoint("TOPLEFT", 1, -HEAD); side:SetSize(NAV, 556 - HEAD - 1)
K.Fill(side, 17, "nav")
do -- nur unten links und oben rechts rund
  local a = side:CreateTexture(nil, "BACKGROUND"); a:SetTexture("Interface\\Buttons\\WHITE8X8"); K.Tint(a, "nav"); a:SetPoint("TOPLEFT"); a:SetSize(17, 17)
  local b = side:CreateTexture(nil, "BACKGROUND"); b:SetTexture("Interface\\Buttons\\WHITE8X8"); K.Tint(b, "nav"); b:SetPoint("BOTTOMRIGHT"); b:SetSize(17, 17)
  local l = side:CreateTexture(nil, "BORDER"); l:SetTexture("Interface\\Buttons\\WHITE8X8"); K.Tint(l, "line"); l:SetPoint("TOPRIGHT", 0, -17); l:SetPoint("BOTTOMRIGHT"); l:SetWidth(1)
end
local foot, credit = K.Text(f, 12, "faint"), K.Text(f, 12, "faint")
foot:SetPoint("BOTTOMLEFT", 102, 12); foot:SetWidth(440); credit:SetPoint("BOTTOMRIGHT", -16, 12); credit:SetJustifyH("RIGHT")
local list = K.Scroll(f, CW); list:SetPoint("TOPLEFT", 100, -HEAD); list:SetHeight(556 - HEAD - 36)
-- Meldungen stehen im Chat und kurz unten im Fenster
say = function(t)
  print("|cff3dd6beMarket Goblin:|r " .. t); FF.flash, FF.flashAt = t, GetTime()
  if f:IsShown() then foot:SetText(t); foot:Color("accent"); C_Timer.After(7, function() if FF.flash == t then FF.flash = nil; refresh() end end) end
end
FF.say = say

-- ---------- Kurve ----------
function FF.Axis(c)
  if c >= 1000000 then return math.floor(c / 10000 + 0.5) .. "g" elseif c >= 10000 then return (("%.1fg"):format(c / 10000):gsub("%.", ",")) end
  return c >= 100 and math.floor(c / 100 + 0.5) .. "s" or math.floor(c + 0.5) .. "c"
end
local function rectOf(p, c, a, layer) local t = p:CreateTexture(nil, layer); t:SetColorTexture(c[1], c[2], c[3], a or 1); return t end
-- Graph mit Fläche, Preisen am Rand und grauen Balken für die angebotene Menge; im Fenster und an den Items derselbe
function FF.NewGraph(p)
  local g, pool, used, LINE = {}, {}, {}, K.C.accent
  local function get(kind, make)
    pool[kind] = pool[kind] or {}
    local n = (used[kind] or 0) + 1; used[kind] = n
    local o = pool[kind][n] or make(); pool[kind][n] = o; o:Show()
    return o
  end
  local function rect(kind, c, a, layer, x, y, w, h)
    local r = get(kind, function() return rectOf(p, c, a, layer) end)
    r:SetColorTexture(c[1], c[2], c[3], a); r:ClearAllPoints(); r:SetPoint("BOTTOMLEFT", x, y); r:SetSize(math.max(1, w), math.max(1, h))
  end
  local function label(s, align, x, y)
    local l = get(align, function() local t = K.Text(p, 11, "faint"); t:SetJustifyH(align); return t end)
    l:ClearAllPoints(); l:SetPoint(align == "CENTER" and "BOTTOM" or "BOTTOM" .. align, p, "BOTTOMLEFT", x, y); l:SetText(s)
  end
  function g.clear() used = {}; for _, k in pairs(pool) do for _, o in ipairs(k) do o:Hide() end end end
  -- fan = { tief, hoch, farbe } ergibt einen Fächer für die nächsten 3 Tage; dates schreibt das Datum darunter
  function g.draw(v, q, W, H, fan, dates)
    g.clear()
    local hi, lo, most, first, last, n = 0, math.huge, 0, nil, nil, 0
    for _, c in ipairs(v) do if c > 0 then hi, lo, n = math.max(hi, c), math.min(lo, c), n + 1; first = first or c; last = c end end
    if n < 2 then return false end
    if fan then hi, lo = math.max(hi, fan[2]), math.min(lo, fan[1]) end
    for _, s in ipairs(q) do most = math.max(most, s) end
    local right = W - 42
    local w = right - (fan and 26 or 0)
    local foot = dates and 15 or 0
    local stock = most > 0 and math.floor(H * 0.17) or 0
    local base, top = foot + (stock > 0 and stock + 6 or 6), H - 7
    if hi == lo then hi, lo = hi * 1.1, lo * 0.9 end
    local function X(i) return 3 + (i - 1) / (#v - 1) * (w - 6) end
    local function Y(c) return base + 3 + (c - lo) / (hi - lo) * (top - base - 3) end
    for k = 0, 2 do
      local c = lo + (hi - lo) * k / 2
      rect("grid", K.C.edge, 0.8, "BACKGROUND", 0, Y(c), right, 1); label(FF.Axis(c), "LEFT", right + 5, Y(c) - 5)
    end
    local px, py, col
    for i, c in ipairs(v) do
      if c > 0 then
        local x, y = X(i), Y(c)
        if px then
          -- ganze Pixel, sonst entstehen Streifen
          while col < x do rect("area", LINE, 0.13, "BORDER", col, base, 2, py + (y - py) * math.max(0, col - px) / (x - px) - base); col = col + 2 end
          local l = get("line", function() return p:CreateLine(nil, "ARTWORK") end)
          l:SetThickness(2); l:SetColorTexture(LINE[1], LINE[2], LINE[3], 1); l:SetStartPoint("BOTTOMLEFT", p, px, py); l:SetEndPoint("BOTTOMLEFT", p, x, y)
        end
        px, py = x, y; col = col or math.floor(x)
      end
      if stock > 0 and (q[i] or 0) > 0 then rect("stock", K.C.raisedOn, 1, "ARTWORK", X(i) - 2.5, foot, 5, q[i] / most * stock) end
    end
    rect("dot", LINE, 1, "OVERLAY", px - 3, py - 3, 6, 6)
    if fan then
      for i = 1, 13 do
        local s = i / 13
        local a, z = Y(last + (fan[1] - last) * s), Y(last + (fan[2] - last) * s)
        rect("fan", fan[3], 0.35, "BORDER", w - 3 + (i - 1) * 2, a, 2, z - a)
      end
    end
    if dates then
      local function day(i) return date("!%d.%m.", D.ts - (#v - i) * 86400) end
      label(day(1), "LEFT", 0, 0); label(day(math.floor(#v / 2)), "CENTER", X(math.floor(#v / 2)), 0); label(day(#v), "RIGHT", w, 0)
    end
    return true, (last / first - 1) * 100
  end
  return g
end

-- ---------- Angebote abfragen ----------
local function send(fn) if AH.IsThrottledMessageSystemReady() then fn() else pending = fn end end
-- Schlüssel eines Items im Auktionshaus. Ausrüstung findet das Spiel nur mit der richtigen Gegenstandsstufe;
-- der letzte Scan kennt sie sicher, sonst hilft die Stufe des Items. nil = die Daten des Items fehlen noch.
FF.keys = {}
function FF.KeyOf(id)
  if FF.keys[id] then return FF.keys[id] end
  local _, _, _, _, _, class = C_Item.GetItemInfoInstant(id)
  if class ~= 2 and class ~= 4 then return AH.MakeItemKey(id) end
  local _, _, _, level = C_Item.GetItemInfo(id)
  if not level then C_Item.RequestLoadItemDataByID(id) return nil end
  return AH.MakeItemKey(id, level)
end
-- Fremde Angebote eines Items, billigste zuerst: { {preis, menge, auktion}, ... }. add bekommt auch die eigenen
function FF.ReadOffers(isCommodity, id, key, add)
  local t = {}
  if isCommodity then
    for i = 1, AH.GetNumCommoditySearchResults(id) do
      local r = AH.GetCommoditySearchResultInfo(id, i)
      if r and add then add(r.unitPrice, r.quantity, r.numOwnerItems) end
      if r and r.quantity > r.numOwnerItems then t[#t + 1] = { r.unitPrice, r.quantity - r.numOwnerItems, r.auctionID } end
    end
  else
    for i = 1, AH.GetNumItemSearchResults(key) do
      local r = AH.GetItemSearchResultInfo(key, i)
      local own = r and (r.containsOwnerItem or r.containsAccountItem)
      if r and r.buyoutAmount and add then add(r.buyoutAmount, r.quantity, own and r.quantity or 0) end
      if r and r.buyoutAmount and not own then t[#t + 1] = { r.buyoutAmount, r.quantity, r.auctionID } end
    end
    table.sort(t, function(a, b) return a[1] < b[1] end)
  end
  return t
end
local soon
-- kurz sammeln, dann einmal neu aufbauen
local function later() if soon then return end soon = true; C_Timer.After(0.2, function() soon = nil; if stage then draw() else refresh() end end) end
-- Antwort des Auktionshauses für eine Karte übernehmen
local function store(d, isCommodity, key)
  local s, all, at = slot(d), {}, {}
  key = key or s.itemKey or d.itemKey
  local function add(price, n, own)
    local e = at[price]
    if not e then e = { price, 0, 0 }; at[price] = e; all[#all + 1] = e end
    e[2], e[3] = e[2] + n, e[3] + own
  end
  local t = FF.ReadOffers(isCommodity, d.id, key, add)
  table.sort(all, function(a, b) return a[1] < b[1] end)
  s.itemKey, s.busy, s.late, asked[d.key] = key, nil, nil, nil
  s.L = { commodity = isCommodity, offers = t, all = all, at = GetTime() }
  local x, plain, now = d.x or FF.items[d.id], isCommodity or (key.itemSuffix or 0) == 0, GetTime()
  if t[1] and plain then
    FF.low[d.id] = t[1][1]
    if x and not atNeutral then x.minp = t[1][1] end -- Preise aus dem Blackwater-AH gehören nicht zum eigenen Haus
  end
  if x and x.sold and not atNeutral then
    if d.green then if t[1] then x.minp = t[1][1] end FF.Depth(x, t, true, now); FF.depth[d.key] = x
    elseif plain then x.wall = FF.Wall(t, x.sold); x.wallAt = now; FF.Depth(x, t, false, now) end
  end
end
local function match(d, id, key)
  if d.id ~= id or d.no then return false end
  if not key then return true end
  local k = d.itemKey or slots[d.key] and slots[d.key].itemKey
  if d.kind == "bag" then return not k or (k.itemSuffix or 0) == (key.itemSuffix or 0) end
  return (not k or (k.itemSuffix or 0) == (key.itemSuffix or 0)) and (not (d.find or d.green) or not k or (k.itemLevel or 0) == (key.itemLevel or 0))
end
function FF.Results(isCommodity, id, key)
  local hit
  if FF.probe and FF.probe.id == id then FF.probe = nil end
  for _, d in pairs(asked) do if match(d, id, key) then hit = hit or {}; hit[d.key] = d end end
  for _, e in ipairs(ents) do if e.d and (e.d.key == open or stage and stage.d.key == e.d.key) and e.d.ask and match(e.d, id, key) then hit = hit or {}; hit[e.d.key] = e.d end end
  if hit then for _, d in pairs(hit) do store(d, isCommodity, key) end later() end
end
-- Manche Antworten hat das Spiel schon und meldet sie nicht noch einmal
local function readHeld(d)
  local key = slot(d).itemKey
  local info = key and AH.GetItemKeyInfo(key)
  if info and info.isCommodity then
    if (AH.GetCommoditySearchResultsQuantity(d.id) or 0) > 0 then store(d, true); later() return true end
  elseif info and AH.HasSearchResults(key) then store(d, false, key); later() return true end
  return false
end
-- sofort abfragen: für die aufgeklappte Karte oder nach einem Klick
local function query(d, try)
  if not atAH or not d.id or d.no or not d.ask then return end
  local s = slot(d)
  if not try then try = 1; s.run = (s.run or 0) + 1 end
  local run = s.run
  local function waiting() return atAH and s.busy and s.run == run and slots[d.key] == s end
  s.busy, s.late, asked[d.key] = true, nil, d
  local key = d.itemKey or s.itemKey or FF.KeyOf(d.id)
  -- Solange das Spiel das Item nicht kennt, beantwortet es die Anfrage nicht
  if not key or not AH.GetItemKeyInfo(key) then
    if try < 20 then C_Timer.After(0.25, function() if waiting() then query(d, try + 1) end end) else s.busy, s.late = nil, true; draw() end
    return
  end
  s.itemKey = key
  C_Timer.After(2, function() if waiting() then readHeld(d) end end)
  C_Timer.After(8, function() if waiting() and not readHeld(d) then s.busy, s.late = nil, true; draw() end end)
  send(function() AH.SendSearchQuery(key, { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }, false) end)
end
local function fresh(d) local L = slot(d).L; return L and GetTime() - L.at < 180 and L or nil end
function FF.Busy() return scan ~= nil or stage ~= nil or pending ~= nil end
-- Angebote der Karten im Hintergrund prüfen, damit echte Preise dastehen und ein Klick reicht
FF.depth, FF.queue = {}, {}
function FF.Probe()
  if FF.probing then return end
  FF.probing = true
  C_Timer.After(0.7, function()
    FF.probing = nil
    if not atAH or not f:IsShown() or #FF.queue == 0 then FF.probe = nil return end
    local p, now = FF.probe, GetTime()
    if p and now - p.at < 5 then FF.Probe() return end
    FF.probe = nil
    if FF.Busy() or FF.find and FF.find.busy or not AH.IsThrottledMessageSystemReady() then FF.Probe() return end
    local d = table.remove(FF.queue, 1)
    local key = d.itemKey or slot(d).itemKey or FF.KeyOf(d.id)
    if key and AH.GetItemKeyInfo(key) and not fresh(d) then
      FF.probe = { id = d.id, at = now }; slot(d).itemKey = key; slot(d).tried = now; asked[d.key] = d
      AH.SendSearchQuery(key, { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }, false)
    end
    FF.Probe()
  end)
end
function FF.QueryOwned() if atAH then C_Timer.After(0.2, function() if atAH then AH.QueryOwnedAuctions({}) end end) end end

-- ---------- Menge, Preis, Kauf ----------
cancelQuote = function() if stage and stage.quote and atAH and not stage.sent then AH.CancelCommoditiesPurchase() end stage = nil end
local function most(d) return d.kind == "bag" and d.n or 99999 end
local function amount(d)
  local s, n = slot(d), nil
  n = s.want
  if not n then
    n = d.n or 1
    local L = s.L
    if L and d.tip then n = math.max(1, d.tip(L)) end
  end
  return math.max(1, math.min(most(d), n))
end
local function setAmount(d, n)
  if stage then if stage.sent or stage.d.key == d.key and stage.wait then return end cancelQuote() end
  n = math.max(1, math.min(most(d), n)); slot(d).want = n
  if d.entry and d.entry.n ~= n then d.entry.n = n end -- auf der Einkaufsliste gilt die neue Zahl gleich dort
  draw()
end
-- Verkaufspreis: eingetragen oder 1 Kupfer unter dem billigsten fremden Angebot; ein einzelner Ausreißer unter 80 % des
-- Marktwerts zählt nicht. Zweiter Wert: true, solange die Angebote noch nicht geladen sind
local function priceOf(d)
  local s, x = slot(d), d.x
  if s.price then return s.price end
  local L = s.L
  if not L then return x and FF.SellNow(x), true end
  local t, step = L.offers, AH.SupportsCopperValues and AH.SupportsCopperValues() == false and 100 or 1
  local price = t[1] and t[1][1] or x and FF.SellNow(x)
  if t[1] and t[2] and x and t[1][1] < x.mkt * 0.8 and t[1][2] < 5 then price = math.max(t[1][1], math.min(t[2][1], x.low3 or t[1][1])) end
  if price and t[1] and price > step then price = math.floor((price - 1) / step) * step end
  return price
end
local function openNext(key)
  if open ~= key then return end
  local seen
  for _, e in ipairs(ents) do
    if seen and e.t == "card" and e.d.buy == seen.buy and e.d.kind == seen.kind then open = e.d.key; query(e.d) return end
    if e.d and e.d.key == key then seen = e.d end
  end
  open = nil
end
-- Kaufen: ein Klick. Handelsware wird nur zum Preis auf der Karte (oder billiger) bestätigt, sonst fragt das Addon noch einmal.
local function buy(d)
  if not atAH or stage then return end
  local L, n = fresh(d), amount(d)
  if not L then query(d); draw() return end
  local sum, got = FF.CostFor(L.offers, n)
  if got < 1 then return end
  if got < n then n = got; sum = FF.CostFor(L.offers, n) end
  if L.commodity then stage = { d = d, quote = true, n = n, max = sum }; AH.StartCommoditiesPurchase(d.id, n)
  else
    -- jede Auktion einzeln, billigste zuerst; gleiche Angebote stehen in einer Zeile und kommen in der nächsten Runde dran
    local s, picks = { d = d, n = 0, total = 0, batch = true, want = n, open = {}, left = 0 }, {}
    for _, o in ipairs(L.offers) do if #picks < n and o[3] and not s.open[o[3]] then picks[#picks + 1] = o; s.open[o[3]] = o[1]; s.left = s.left + 1 end end
    stage = s
    for i, o in ipairs(picks) do
      if i == 1 or not db.single then AH.PlaceBid(o[3], o[1]) end
      if i > 1 and db.single and s.open[o[3]] then s.open[o[3]] = nil; s.left = s.left - 1 end
    end
    C_Timer.After(6, function() if stage == s then FF.EndBatch() end end)
  end
  draw()
end
function FF.Confirm()
  if not stage or not stage.total then return end
  stage.ask = nil; stage.sent = true
  AH.ConfirmCommoditiesPurchase(stage.d.id, stage.n); if stage then draw() end
end
local function bought()
  local s = stage
  if not s then return end
  local d, n, want = s.d, s.n, s.want or 0
  FF.Bought(d.id, n, s.total); stage = nil
  local rest = s.batch and want > n and want - n or 0
  say(n .. "x " .. nameOf(d) .. " für " .. M(s.total) .. " gekauft. Die Ware kommt per Post." .. (rest > 0 and " Es fehlen noch " .. rest .. ", klicke dafür noch einmal." or ""))
  slot(d).L = nil; slot(d).want = rest > 0 and rest or nil
  if d.entry then
    local e, l = d.entry, d.list
    e.n = e.n - n
    if e.n <= 0 then FF.DropEntry(l, e) elseif rest == 0 then slot(d).want = nil end
    if e.n <= 0 then openNext(d.key) else query(d) end
  elseif rest > 0 or d.find then query(d)
  else done[d.key] = GetTime(); openNext(d.key) end
  refresh()
end
-- Rückmeldung zu einem der gekauften Teile
function FF.BatchDone(auction)
  local s = stage
  if not s or not s.batch or not s.open[auction] then return end
  s.n, s.total, s.left = s.n + 1, s.total + s.open[auction], s.left - 1; s.open[auction] = nil
  if s.left <= 0 then FF.EndBatch() end
end
-- Alles gemeldet oder zu lange gewartet: verbuchen, was wirklich gekauft wurde
function FF.EndBatch()
  if stage.n > 0 then bought() else local d = stage.d; stage = nil; say("Der Kauf hat nicht geklappt. Der Preis wird neu geladen."); slot(d).L = nil; query(d); draw() end
end
-- Handelsware kommt als ein Bündel ins Auktionshaus, Ausrüstung Stück für Stück. Welche Art es ist, sagt das Spiel
-- für genau das Item in der Tasche; die Antwort der Preissuche zählt nur, wenn es das nicht weiß
function FF.Bundle(d)
  local s = AH.GetItemCommodityStatus and d.loc and d.loc:IsValid() and AH.GetItemCommodityStatus(d.loc)
  if s == 2 then return true elseif s == 1 then return false end
  local L, info = slot(d).L, d.itemKey and AH.GetItemKeyInfo(d.itemKey)
  return L ~= nil and L.commodity or info ~= nil and info.isCommodity == true
end
-- Anzahlung für die ganze Menge, das Spiel rechnet sie aus. Sie kommt zurück, sobald die Ware verkauft ist.
function FF.Deposit(d, n)
  if not atAH or not d.loc or not d.loc:IsValid() then return end
  local dep
  if FF.Bundle(d) then dep = AH.CalculateCommodityDeposit and AH.CalculateCommodityDeposit(d.id, db.dur, n)
  else dep = AH.CalculateItemDeposit and AH.CalculateItemDeposit(d.loc, db.dur, n) end
  if dep and dep > 0 then FF.LearnDeposit(d.id, dep / n) end
  return dep
end
local function post(d)
  if not atAH or stage and not (stage.post and not stage.wait and stage.d.key == d.key) then return end
  local price, guess = priceOf(d)
  if guess then query(d); draw() return end
  if not price then open = d.key; refresh() return end
  if not d.loc:IsValid() or C_Item.GetItemID(d.loc) ~= d.id then say("Das Item liegt nicht mehr dort. Versuche es noch einmal."); refresh() return end
  local n = math.min(amount(d), AH.GetAvailablePostCount(d.loc)); if n < 1 then return end
  local name = itemName(d.id); if name then db.names[name] = d.id end
  if d.name then db.names[d.name] = d.id end
  local again
  if FF.Bundle(d) then
    if stage then AH.ConfirmPostCommodity(d.loc, db.dur, n, price) else again = AH.PostCommodity(d.loc, db.dur, n, price) end
  else
    if stage then AH.ConfirmPostItem(d.loc, db.dur, n, nil, price) else again = AH.PostItem(d.loc, db.dur, n, nil, price) end
  end
  stage = { d = d, post = true, wait = not again }
  draw()
end
