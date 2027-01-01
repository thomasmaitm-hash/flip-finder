-- Market Goblin, Fenster und Auktionshaus. Kaufen, Einstellen und Abbrechen passieren nur nach einem Klick des Spielers.
local FF, D, K = FlipFinder, FlipFinderData, FlipFinder.K
local M, G, AH = FF.Money, K.Money, C_AuctionHouse
local W, HEAD, NAV, CW = 820, 68, 86, 704 -- Breite, Kopf, Leiste links, Breite der Karten
local SETS = { "B", "A", "D", "E" }
local SETNAME = { B = "PvE", A = "PvP", D = "Rollenspiel", E = "Rollenspiel PvP" }
FF.PROF = { alchemy = "Alchemie", blacksmithing = "Schmieden", cooking = "Kochen", enchanting = "Verzaubern", engineering = "Ingenieur", ["first-aid"] = "Erste Hilfe", fishing = "Angeln", herbalism = "Kräuter", leatherworking = "Leder", mining = "Bergbau", skinning = "Kürschner", tailoring = "Schneider" }
local db, faction, atAH, atNeutral
local page, more, open = "buy", "log", nil       -- Bereich, Unterbereich von „Mehr“, aufgeklappte Karte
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
  end
  table.sort(t, function(a, b) return a[1] < b[1] end)
  return t
end
local soon
-- kurz sammeln, dann einmal neu aufbauen
local function later() if soon then return end soon = true; C_Timer.After(0.05, function() soon = nil; if stage then draw() else refresh() end end) end
-- Das Spiel schickt zuerst nur einen Teil der Angebote. Solange der letzte Preis noch unter dem Händlerpreis liegt oder für die
-- gewünschte Menge zu wenig da ist, wird der Rest nachgeladen; bis dahin warten die anderen Prüfungen
local function loadMore(d, isCommodity, key, t, again)
  local m, got = FF.more, 0
  for _, o in ipairs(t) do got = got + o[2] end
  local last = t[#t]
  local need = last and (d.kind == "vendor" and last[1] <= d.price - FF.MIN or d.kind == "ench" and last[1] <= d.max or d.kind ~= "vendor" and d.kind ~= "ench" and got < (slot(d).want or d.list and d.n or 0))
  local full
  if isCommodity then full = AH.HasFullCommoditySearchResults(d.id) else full = AH.HasFullItemSearchResults(key) end
  if not need or full then if m and m.key == d.key then FF.more = nil end return end
  if m and m.key ~= d.key and GetTime() - m.at < 4 then
    -- gerade lädt eine andere Ware nach: später noch einmal, sonst bliebe die Menge dieser Karte zu klein
    local L = slot(d).L
    if (again or 0) < 40 then C_Timer.After(1, function() if atAH and slot(d).L == L then loadMore(d, isCommodity, key, t, (again or 0) + 1) end end) end
    return
  end
  local pages = m and m.key == d.key and m.pages + 1 or 1
  if pages > 30 then FF.more = nil return end
  m = { key = d.key, at = GetTime(), pages = pages }; FF.more = m; asked[d.key] = d
  local function go(try)
    if not atAH or FF.more ~= m then return end
    if stage or not AH.IsThrottledMessageSystemReady() then
      m.at = GetTime()
      if try < 150 then C_Timer.After(0.2, function() go(try + 1) end) else FF.more = nil end
      return
    end
    m.at = GetTime()
    if isCommodity then AH.RequestMoreCommoditySearchResults(d.id) else AH.RequestMoreItemSearchResults(key) end
  end
  go(1)
end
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
    elseif plain then x.wall = FF.Wall(t, x.sold); x.wallAt = now; FF.Depth(x, t, false, now, d.id) end
  end
  loadMore(d, isCommodity, key, t)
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
-- Ausrüstung besteht aus einzelnen Auktionen, die schnell weg sind: Diese Angebote gelten nur kurz als aktuell
local function fresh(d, max) local L = slot(d).L; return L and GetTime() - L.at < (max or L.commodity and 180 or 45) and L or nil end
function FF.Busy() return scan ~= nil and not FF.pause or stage ~= nil or pending ~= nil end
-- Angebote der Karten im Hintergrund prüfen, damit echte Preise dastehen und ein Klick reicht
FF.depth, FF.queue, FF.rush = {}, {}, {}
-- Das Spiel erlaubt etwa 100 Abfragen in der Minute. Der Hintergrund nimmt höchstens 80, damit ein Kauf nie warten muss
local asksMade = {}
local function active() return page ~= "buy" or db.autoscan or GetTime() - (FF.asked or -999) < 180 end
local function mayAsk(urgent) -- 30 davon bleiben für ganz frische Funde frei
  local now = GetTime()
  while asksMade[1] and now - asksMade[1] > 60 do table.remove(asksMade, 1) end
  return #asksMade < (urgent and 80 or 50)
end
function FF.Probe()
  if FF.probing then return end
  FF.probing = true
  C_Timer.After(0.1, function()
    FF.probing = nil
    if not atAH or not f:IsShown() or #FF.queue == 0 or not active() then FF.probe = nil return end
    local p, now = FF.probe, GetTime()
    if p and now - p.at < 5 then FF.Probe() return end
    FF.probe = nil
    if FF.Busy() or FF.more and now - FF.more.at < 3 or FF.find and FF.find.busy or not mayAsk(FF.queue[1] and GetTime() - (FF.rush[FF.queue[1].id] or -99) < 60) or not AH.IsThrottledMessageSystemReady() then FF.Probe() return end
    local d = table.remove(FF.queue, 1)
    local key = d.itemKey or slot(d).itemKey or FF.KeyOf(d.id)
    if key and AH.GetItemKeyInfo(key) and not fresh(d) then
      FF.probe = { id = d.id, at = now }; slot(d).itemKey = key; slot(d).tried = now; asked[d.key] = d; asksMade[#asksMade + 1] = now
      AH.SendSearchQuery(key, { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }, false)
    end
    FF.Probe()
  end)
end
-- Waren, deren Preis gerade erst unter den Höchstpreis gefallen ist: Sie werden vor allen anderen geprüft
local function rushed(d) local at = FF.rush[d.id]; return at and GetTime() - at < 60 end
-- Der schnelle Blick kennt den neuesten Preis: Passt er nicht mehr zu den geprüften Angeboten, wird sofort neu geprüft;
-- ist alles unverändert, gelten sie weiter und müssen nicht noch einmal abgefragt werden
function FF.Seen(keys, price, qty)
  for _, key in ipairs(keys) do
    local s = slots[key]
    local L = s and s.L
    if s and not (stage and stage.d.key == key) then
      if L and L.all[1] and L.all[1][1] == price then
        local n = 0
        for _, o in ipairs(L.all) do n = n + o[2] end
        -- bei Ausrüstung kann es trotz gleichem Preis schon eine andere Auktion sein
        if n == qty and L.commodity then L.at = GetTime() end
      elseif L and price then L.at, s.tried, done[key] = -1e6, nil, nil
      elseif price and s.seen and s.seen ~= price then s.tried, done[key] = nil, nil end
      s.seen = price
    end
  end
end
-- Der nächste Kauf wird laufend nachgeprüft, damit kein verkauftes Angebot dasteht; die zwei dahinter etwas seltener
function FF.Keep()
  if not atAH or page ~= "buy" or not f:IsShown() or not active() or stage or pending or FF.probe or FF.more or not FF.next then return end
  local now, pick = GetTime(), nil
  for i, d in ipairs(FF.ahead or {}) do
    local L = slot(d).L
    local wait = (i == 1 and 4 or 12) * (L and L.commodity and 2 or 1)
    if L and now - L.at > wait and now - (slot(d).kept or 0) > wait then pick = d break end
  end
  if not pick or not mayAsk(true) or not AH.IsThrottledMessageSystemReady() then return end
  local s = slot(pick)
  local key = pick.itemKey or s.itemKey or FF.KeyOf(pick.id)
  if not key or not AH.GetItemKeyInfo(key) then return end
  s.kept, s.itemKey, asked[pick.key], asksMade[#asksMade + 1] = now, key, pick, now
  AH.SendSearchQuery(key, { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }, false)
end
function FF.KeepLoop(id)
  if not atAH or id ~= FF.keepId then return end
  FF.Keep(); C_Timer.After(0.5, function() FF.KeepLoop(id) end)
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
  if not L then return x and (FF.Now(x)), true end
  local t, step = L.offers, AH.SupportsCopperValues and AH.SupportsCopperValues() == false and 100 or 1
  local price = t[1] and t[1][1] or x and (FF.Now(x))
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
  -- Bei Handelsware nennt das Spiel vor dem Kauf ohnehin den heutigen Preis; da reichen auch ältere Angebote für den ersten Klick
  local old = slot(d).L
  local L, n = fresh(d, 180) or old and old.commodity and old.offers[1] and old or nil, amount(d)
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
  FF.Bought(d.id, n, s.total, nil, d.kind == "flip" and d.fl and d.fl.target or d.kind == "fest" and d.c.target or nil, (d.kind == "vendor" or d.kind == "ench") and d.price or nil, d.kind == "ench"); stage = nil
  local rest = s.batch and want > n and want - n or 0
  local plan = d.kind == "flip" and d.fl and d.fl.target or d.kind == "fest" and d.c.target
  local where = d.kind == "vendor" and " Verkaufe sie beim Händler, er zahlt " .. M(d.price) .. " pro Stück." or d.kind == "ench" and " Entzaubere sie und verkaufe die Materialien im Auktionshaus, das bringt im Schnitt etwa " .. M(d.price) .. " pro Stück." or plan and " Verkaufe sie im Auktionshaus für etwa " .. M(plan) .. " pro Stück, nicht beim Händler." or ""
  say(n .. "x " .. nameOf(d) .. " für " .. M(s.total) .. " gekauft. Die Ware kommt per Post." .. where .. (rest > 0 and " Es fehlen noch " .. rest .. ", klicke dafür noch einmal." or ""))
  -- Ausrüstung: gekaufte Teile streichen, dann geht der nächste Klick sofort. Steckten mehrere gleiche in einer Zeile, neu laden
  local L, keep = slot(d).L, nil
  if rest > 0 and s.got and L then
    keep = true
    for i = #L.offers, 1, -1 do
      local o = L.offers[i]
      if s.got[o[3]] then
        if o[2] > 1 then keep = nil end
        for k, a in ipairs(L.all) do if a[1] == o[1] then a[2] = a[2] - 1; if a[2] < 1 then table.remove(L.all, k) end break end end
        table.remove(L.offers, i)
      end
    end
    if not L.offers[1] then keep = nil end
  end
  if not keep then slot(d).L = nil end
  slot(d).want = rest > 0 and rest or nil
  if d.entry then
    local e, l = d.entry, d.list
    e.n = e.n - n
    if e.n <= 0 then FF.DropEntry(l, e) elseif rest == 0 then slot(d).want = nil end
    if e.n <= 0 then openNext(d.key) else query(d) end
  elseif keep then draw()
  elseif rest > 0 or d.find or d.kind == "vendor" or d.kind == "ench" then query(d) -- Händlerware bleibt stehen, solange noch etwas Billiges da ist
  else done[d.key] = GetTime(); openNext(d.key) end
  refresh()
end
-- Rückmeldung zu einem der gekauften Teile
function FF.BatchDone(auction)
  local s = stage
  if not s or not s.batch or not s.open[auction] then return end
  s.n, s.total, s.left = s.n + 1, s.total + s.open[auction], s.left - 1; s.open[auction] = nil; s.got = s.got or {}; s.got[auction] = true
  if s.left <= 0 then FF.EndBatch() end
end
-- Alles gemeldet oder zu lange gewartet: verbuchen, was wirklich gekauft wurde
-- nach einem verpassten Kauf: wie lange das Angebot schon bereitlag
function FF.Waited(d)
  return FF.readyKey == d.key and " Es lag seit " .. math.floor(GetTime() - FF.readyAt) .. " s bereit." or ""
end
function FF.EndBatch()
  if stage.n > 0 then bought() else local d = stage.d; stage = nil; say("Der Kauf hat nicht geklappt. Der Preis wird neu geladen." .. FF.Waited(d)); slot(d).L = nil; query(d); refresh() end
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

-- ---------- Was auf einer Karte steht ----------
-- sub = Zeile unter dem Namen, risk, gain + gl = Zahl rechts, btn + style + go = Knopf, warn = Farbe der Unterzeile
local FACE, MORE = {}, {}
-- gerundet, wo wenig Platz ist und das letzte Kupfer nicht zählt
local function R(c) return G(c >= 10000 and math.floor(c / 100 + 0.5) * 100 or c) end
local function wait(d)
  local s = slot(d)
  if stage and stage.d.key == d.key then return stage.ask and "Bestätigen" or "Moment …" end
  return s.busy and "Lädt …" or nil
end
local function note(d) local n = amount(d); FF.AddItem(d.id, n); say(n .. "x " .. nameOf(d) .. " steht auf „" .. FF.Home().name .. "“.") end
-- gemeinsamer Kaufknopf; top = höchster sinnvoller Stückpreis
local function buyFace(d, c, n, top)
  local L, w = slot(d).L, wait(d)
  c.btn, c.style, c.go = "Kaufen", "gold", function() buy(d) end
  if not atAH then
    if d.list then c.btn = nil else c.btn, c.style, c.go = "Merken", "plain", function() note(d) end end
  elseif d.no then c.btn, c.style, c.go = "Suchen", "plain", function() FF.Search(itemName(d.id)) end
  elseif w then
    c.btn, c.off = w, w ~= "Bestätigen"
    if stage and stage.ask then c.sub, c.warn, c.go = "Kostet jetzt " .. G(stage.total) .. " für " .. stage.n .. " Stück", "amber", FF.Confirm end
  elseif L then
    local sum, got = FF.CostFor(L.offers, n)
    if got == 0 then c.btn, c.off, c.sub, c.warn = "Ausverkauft", true, "Gerade kein Angebot", "muted"
    elseif sum > GetMoney() then c.btn, c.off, c.sub, c.warn = "Zu wenig Gold", true, got .. " Stück kosten " .. G(sum), "amber"
    elseif got < n then c.sub, c.warn = "Nur " .. got .. " im Angebot, zusammen " .. G(sum), "amber"
    elseif top then
      local good = 0
      for _, o in ipairs(L.offers) do if o[1] > top then break end good = good + o[2] end
      if d.kind == "ench" and n > good then c.sub, c.warn, c.style, c.off = good == 0 and "Lohnt nicht mehr, Entzaubern bringt nur etwa " .. G(d.price) or "Nur " .. good .. " lohnen sich, höchstens " .. G(top) .. " pro Stück", "amber", "plain", true
      elseif d.kind == "vendor" and n > good then c.sub, c.warn, c.style, c.off = good == 0 and "Lohnt nicht mehr, der Händler zahlt nur " .. G(d.price) or "Nur " .. good .. " bringen je mindestens " .. G(FF.MIN), "amber", "plain", true
      elseif good == 0 then c.sub, c.warn, c.style = "Zu teuer geworden, es lohnt sich nicht mehr", "amber", "plain"
      elseif n > good then c.sub, c.warn = "Nur die ersten " .. good .. " Stück lohnen sich", "amber" end
    end
  elseif d.tip then
    -- die Menge ist noch nicht bekannt: erst prüfen, dann steht sie von selbst im Feld
    c.btn, c.style = "Prüfen", "plain"
    if slot(d).late then c.sub, c.warn = "Keine Antwort vom Auktionshaus, klicke noch einmal", "amber" end
  elseif slot(d).late then c.sub, c.warn = "Keine Antwort vom Auktionshaus, klicke noch einmal", "amber" end
  return c
end
local function first(d) local L = slot(d).L; return L and L.offers[1] and L.offers[1][1] end
function FACE.flip(d, n)
  local fl = FF.Flip(d.id, 1, first(d), d.green and d.x)
  d.fl = fl
  if not fl then return buyFace(d, { sub = "Keine Verkaufsdaten" }, n) end
  local sure = d.x.nextAt and not d.no
  return buyFace(d, { sub = "Einkauf " .. G(fl.buy) .. " · im AH " .. G(fl.target) .. (sure and "" or " · geschätzt"), risk = fl.risk, gain = G(fl.profit), net = fl.profit + fl.buy, sell = fl.target, gl = "Gewinn pro Stück", bad = fl.profit < 0 }, n, fl.max)
end
function FACE.fest(d, n)
  local c, b = d.c, first(d) or d.x.minp
  return buyFace(d, { sub = "Einkauf " .. G(b) .. " · im AH " .. G(c.target) .. " " .. c.sell, risk = c.risk, gain = G(FF.Net(c.target) - c.lost - b), net = FF.Net(c.target) - c.lost, sell = c.target, gl = "Gewinn pro Stück" }, n, c.max)
end
function FACE.vendor(d, n)
  local b = first(d) or d.x.minp
  local c = { sub = "Einkauf " .. G(b) .. " · Händler zahlt " .. G(d.price), word = "Händler", wc = "accent", wl = "sicherer Gewinn", risk = 0, gain = G(d.price - b), net = d.price, sell = d.price, gl = "Gewinn pro Stück", bad = d.price < b }
  -- eingetragen ist jedes Stück, das mindestens FF.MIN Gewinn bringt; deshalb stehen hier die Summen
  local L = slot(d).L
  if L and not d.no then
    local sum, got = FF.CostFor(L.offers, n)
    if got >= n then c.sub, c.gain, c.gl = "Kostet " .. R(sum) .. " · Händler zahlt " .. R(d.price * n), G(d.price * n - sum), "Gewinn zusammen" end
  elseif atAH and d.ask then c.sub = c.sub .. " · Menge wird geprüft" end
  return buyFace(d, c, n, d.price - FF.MIN)
end
-- kaufen, entzaubern, Materialien verkaufen: der Erlös ist ein Mittelwert
function FACE.ench(d, n)
  local b = first(d) or d.x.minp
  local c = { sub = "Einkauf " .. G(b) .. " · Materialien etwa " .. G(d.price), word = "Entzaubern", wc = "gold", wl = "im Schnitt", risk = d.risk, gain = G(d.price - b), net = d.price, sell = d.price, gl = "Gewinn pro Stück", bad = d.price < b }
  local L = slot(d).L
  if L and not d.no then
    local sum, got = FF.CostFor(L.offers, n)
    if got >= n then c.sub, c.gain, c.gl = "Kostet " .. R(sum) .. " · Materialien etwa " .. R(d.price * n), G(d.price * n - sum), "Gewinn zusammen" end
  elseif atAH and d.ask then c.sub = c.sub .. " · wird geprüft" end
  return buyFace(d, c, n, d.max)
end
function FACE.shop(d, n)
  local b = first(d) or d.x.minp
  return buyFace(d, { sub = "Hier " .. G(b) .. " · beim Händler " .. G(d.price), gain = G(d.price - b), gl = "Ersparnis pro Stück", bad = d.price < b }, n, d.price - 1)
end
function FACE.list(d, n)
  local L, x, b = slot(d).L, FF.items[d.id], first(d)
  b = b or x and x.minp
  local sum, got = nil, 0
  if L then sum, got = FF.CostFor(L.offers, n) end
  if got < n then sum = b and b * n end
  local have = C_Item.GetItemCount(d.id, true)
  local c = { sub = (b and "Ab " .. G(b) or "Nicht im Auktionshaus") .. (have > 0 and " · du hast " .. have or ""), gain = sum and G(sum) or "–", gl = "Zusammen" }
  if sum and x and sum / n > x.mkt * 1.2 then c.sub, c.warn = "Teurer als sonst, üblich sind " .. G(x.mkt), "amber" end
  return buyFace(d, c, n, d.entry.max)
end
function FACE.find(d, n)
  local b, x = first(d) or d.minPrice, d.x
  return buyFace(d, { sub = "Ab " .. G(b) .. " · " .. count(d.total) .. " im Angebot", risk = nil, gain = x and G(x.mkt) or "–", gl = "Üblicher Preis" }, n)
end
function FACE.make(d, n)
  local r, x = d.recipe, d.x
  local cost = d.cost
  local c = { btn = "Zutaten", style = "gold", go = function() FF.MakeList(d, amount(d)) end }
  if not cost then c.sub, c.style = "Eine Zutat gibt es nicht im Auktionshaus", "plain"
  elseif not x then c.sub, c.gain, c.gl, c.style = "Kein Item zum Verkaufen", G(math.floor(cost)), "Zutaten", "plain"
  else
    local m = d.m
    c.sub = "Zutaten " .. R(math.floor(m.cost)) .. " · Verkauf " .. R(m.target)
    c.risk, c.gain, c.gl, c.bad = m.risk, G(m.gain), m.gain < 0 and "Verlust pro Stück" or "Gewinn pro Stück", m.gain < 0
    if m.gain <= 0 then c.style = "plain" end
    if m.peak then c.sub, c.warn = "Verkauf " .. G(m.target) .. ", üblich nur " .. G(m.usual), "amber" end
    if d.mine and m.cost * n > GetMoney() then c.sub, c.warn = "Die Zutaten kosten zusammen etwa " .. G(math.floor(m.cost * n)), "amber"
    elseif x.sold < 1 then c.sub, c.warn = "Wird kaum gekauft", "amber" end
  end
  return c
end
-- Was der Händler für ein Stück aus der Tasche zahlt, wenn das mehr ist, als im Auktionshaus übrig bleibt
local function toShop(d)
  local price, x = priceOf(d), d.x
  local shop = db.vendor[d.id] or select(11, C_Item.GetItemInfo(d.id)) or 0
  if not price or shop <= 0 then return nil end
  return shop > FF.Net(price) - FF.Lost(d.id, x or { sold = 0 }, (FF.Risk(d.id, x))) and shop or nil
end
-- Was Entzaubern für ein Stück aus der Tasche bringt, wenn das mehr ist als Auktionshaus und Händler
local function toMelt(d)
  if not db.melt or not d.link then return nil end
  local price, x = priceOf(d), d.x
  if not price then return nil end
  local sum = FF.Disenchant(d.link)
  if not sum then return nil end
  local shop = db.vendor[d.id] or select(11, C_Item.GetItemInfo(d.id)) or 0
  local sale = FF.Net(price) - FF.Lost(d.id, x or { sold = 0 }, (FF.Risk(d.id, x)))
  return sum / FF.ENCH > math.max(shop, sale) and sum or nil
end
function FACE.bag(d, n)
  local price, guess = priceOf(d)
  local w, x = wait(d), d.x
  local risk = FF.Risk(d.id, x)
  local c = { btn = w or "Einstellen", style = "gold", off = not atAH or w and w ~= "Bestätigen", go = function() post(d) end }
  if not price then c.sub, c.warn, c.btn, c.style = "Kein Preis bekannt", "amber", w or "Preis", "plain"; c.off = w ~= nil return c end
  local net = FF.Net(price)
  c.sub = G(price) .. " pro Stück" .. (n > 1 and FF.Bundle(d) and " · als Bündel" or "") .. (guess and " · geschätzt" or "")
  c.risk, c.gain, c.gl = risk, G(net * n), "Du bekommst"
  d.melt = toMelt(d); d.shop = not d.melt and toShop(d) or nil
  if d.melt then c.sub, c.style, c.word, c.wc, c.wl, c.gain, c.gl = "Entzaubern bringt etwa " .. G(d.melt) .. " · im AH bleiben " .. G(net), "plain", "Entzaubern", "gold", "bringt mehr", G(d.melt * n), "im Schnitt" end
  if d.shop then c.sub, c.style, c.word, c.wc, c.wl, c.gain, c.gl = "Händler zahlt " .. G(d.shop) .. " · im AH bleiben " .. G(net), "plain", "Händler", "accent", "zahlt mehr", G(d.shop * n), "Händler zahlt" end
  if w == "Bestätigen" then c.sub, c.warn = "Das Spiel fragt nach: wirklich so einstellen?", "amber" end
  return c
end
function FACE.own(d)
  local low = FF.low[d.id]
  local c = { gain = G(d.price), gl = "Dein Preis", btn = "Abbrechen", style = "plain", off = not atAH, fixed = d.n }
  c.sub = d.under and "Jemand bietet " .. G(d.price - low) .. " weniger" or not d.plain and "Variante, Preise siehst du unter Kaufen" or low and "Du bist der Billigste" or "Wird noch verglichen"
  if d.under then c.warn = "amber" end
  c.go = function()
    if not atAH or not AH.CanCancelAuction(d.auction) then return end
    AH.CancelAuction(d.auction); skipped[d.key] = true; openNext(d.key); say("Auktion abgebrochen. Die Ware kommt per Post."); refresh()
  end
  return c
end
function FACE.price(d)
  local x = d.x
  local w, col = FF.word(x)
  return { sub = count(x.sold) .. " Verkäufe am Tag" .. (x.dir > 0 and x.dir ~= 3 and " · " .. K.Colored(w, col) or ""), risk = (FF.Risk(d.id, x)), fixed = x.qty or 0, fl = "im Angebot", gain = G(x.mkt), gl = "Marktwert", btn = "Merken", style = "plain", go = function() note(d) end }
end
function FACE.sold(d)
  local e = d.e
  local free = e.cost == 0 and e.profit == 0
  return { sub = free and "Ohne bekannten Einkauf" or "Gekauft für " .. G(e.cost), gain = free and G(e.own) or G(e.profit), gl = free and "Eingenommen" or "Gewinn", bad = e.profit < 0, fixed = e.n }
end

-- ---------- Was die aufgeklappte Karte zeigt ----------
-- { h2, offers = true oder t2 = { {links, rechts}, ... }, t3 = { ... }, note, a = { text, funktion } }
local function depositLine(each, lost, n)
  return { "Anzahlung", each and G(math.ceil(each * n)) or "unbekannt" }, lost and lost > 0 and { "davon geht verloren", "etwa " .. G(lost * n) } or nil
end
local function dirNote(x)
  local dir = x and FF.DIR[x.dir]
  if dir and dir[2] ~= 0 and x.dir ~= 4 then return "Prognose: Der Preis " .. dir[1] .. ". " .. dir[3] end
end
function MORE.flip(d, n)
  local fl, x = d.fl, d.x
  if not fl then return { offers = true, t3 = {} } end
  local L, sum = slot(d).L, nil
  if L then local s, got = FF.CostFor(L.offers, n); if got >= n then sum = s end end
  local t = { { "Einkauf zusammen", G(sum or fl.buy * n) }, { "Höchstens pro Stück", G(fl.max) }, { "AH-Gebühr", G((fl.target - FF.Net(fl.target)) * n) } }
  t[#t + 1] = (depositLine(fl.dep, fl.lost, n))
  t[#t + 1] = { "Verkäufe am Tag", d.green and "alle Varianten: " .. x.sold or count(x.sold) }
  if (db.vendor[d.id] or 0) > 0 then t[#t + 1] = { "Händler zahlt nur", G(db.vendor[d.id]), "red" } end
  t[#t + 1] = { "Gewinn zusammen", G(sum and (fl.profit + fl.buy) * n - sum or fl.profit * n), fl.profit > 0 and "accent" or "red" }
  local a, b = FF.Note(d.id)
  local text = a and a .. ": " .. b or fl.note and "Risiko " .. FF.RISK[fl.risk][1] .. ": " .. fl.note .. (not x.rare and x.sold >= 1 and not fl.why and " " .. FF.RISK[fl.risk][3] or "") or nil
  if L and x.next and x.next == fl.target then for _, o in ipairs(L.offers) do if o[1] == fl.target + 1 then text = "Nach deinem Kauf kostet das nächste Angebot " .. G(o[1]) .. ". Du bietest 1 Kupfer weniger. " .. (fl.risk > 1 and fl.note or "") break end end end
  if d.no then text = "Die Zahlen gelten für alle Varianten zusammen. Genau diese verkauft sich seltener." end
  if fl.dep and fl.profit > 0 and fl.dep * 4 > fl.profit then text = "Läuft die Auktion ab, ist die Anzahlung weg. Nach " .. math.max(1, math.ceil(fl.profit / fl.dep)) .. " Fehlversuchen ist der Gewinn aufgebraucht." end
  return { offers = true, max = fl.max, t3 = t, note = text, a = not d.green and { "Auf die Liste", function() note(d) end } or nil }
end
function MORE.fest(d, n)
  local c = d.c
  return { offers = true, max = c.max, t3 = { { "Höchstens pro Stück", G(c.max) }, { "AH-Gebühr", G((c.target - FF.Net(c.target)) * n) }, (depositLine(c.dep, c.lost, n)), { "Verkäufe am Tag", count(d.x.sold) } }, note = c.body, a = { "Auf die Liste", function() note(d) end } }
end
function MORE.vendor(d, n)
  local L, b = slot(d).L, first(d) or d.x.minp
  local sum, got = b * n, 0
  if L then sum, got = FF.CostFor(L.offers, n) end
  return { offers = true, max = d.price - FF.MIN, t3 = { { "Einkauf zusammen", G(sum) }, { "Händler zahlt", G(d.price * n) }, { "AH-Gebühr", "keine" }, { "Gewinn zusammen", G(d.price * n - sum), "accent" } }, note = d.no and "Suche diese Ausrüstung und kaufe nur, was höchstens " .. G(d.price - FF.MIN) .. " kostet." or "Sicherer Gewinn: Jeder Händler nimmt es zu diesem Preis, sooft du willst." }
end
-- „75 %: 2-3x Seltsamer Staub“
local function meltRows(t, shapes)
  for _, m in ipairs(shapes) do if m[4] >= .01 then t[#t + 1] = { math.floor(m[4] * 100 + 0.5) .. " % Chance", (m[2] == m[3] and m[2] or m[2] .. "-" .. m[3]) .. "x " .. (itemName(m[1]) or "lädt …") } end end
  return t
end
function MORE.ench(d, n)
  local L, b = slot(d).L, first(d) or d.x.minp
  local sum, got = b * n, 0
  if L then sum, got = FF.CostFor(L.offers, n) end
  local t = meltRows({ { "Einkauf zusammen", G(sum) } }, d.shapes)
  t[#t + 1] = { "Materialien im Schnitt", G(d.price * n) }
  t[#t + 1] = { "Gewinn im Schnitt", G(d.price * n - sum), "accent" }
  return { offers = true, max = d.max, t3 = t, note = "Ein Mittelwert: Bei etwa " .. math.floor(FF.MeltLoss(d.shapes, b) * 100 + 0.5) .. " von 100 Teilen ist das Material weniger wert als der Einkauf. Entzaubern kann nur ein Charakter mit Verzauberkunst." }
end
function MORE.shop(d, n)
  return { offers = true, max = d.price - 1, t3 = { { "Beim Händler kostet es", G(d.price * n) }, (db.vendor[d.id] or 0) > 0 and { "Händler zahlt nur", G(db.vendor[d.id] * n), "red" } or nil }, note = "Nur zum Selbstverbrauchen, nicht zum Weiterverkaufen: Der Händler verkauft es teurer, kauft es dir aber billiger ab.", a = { "Auf die Liste", function() note(d) end } }
end
local function plain(d, n)
  local x, L = d.x or FF.items[d.id], slot(d).L
  local t = {}
  if L then local sum, got = FF.CostFor(L.offers, n); t[1] = { got < n and "Alle " .. got .. " Stück" or n .. " Stück kosten", G(sum) } end
  if x then
    t[#t + 1] = { "Marktwert", G(x.mkt) }; t[#t + 1] = { "Verkäufe am Tag", count(x.sold) }
    local r = FF.Risk(d.id, x); t[#t + 1] = { "Risiko beim Verkaufen", RN[r], RC[r] }
  end
  local make, cheap = FF.MakeText(d.id, x)
  if make then t[#t + 1] = { "Selbst herstellen", make, cheap and "accent" or nil } end
  t[#t + 1] = { "Du hast", C_Item.GetItemCount(d.id, true) .. " Stück" }
  local a, b = FF.Note(d.id)
  return { offers = true, t3 = t, note = a and a .. ": " .. b or dirNote(x) }
end
function MORE.find(d, n) local m = plain(d, n); if d.plain then m.a = { "Auf die Liste", function() note(d) end } end return m end
function MORE.list(d, n)
  local m, r = plain(d, n), not d.entry.max and FF.BestRecipe(d.id)
  m.max = d.entry.max
  m.a = { "Entfernen", function() FF.DropEntry(d.list, d.entry); open = nil; refresh() end }
  if r then m.b = { "Zutaten stattdessen", function()
    FF.DropEntry(d.list, d.entry); open = nil
    if not FF.Build(r, n, nameOf(d)) then say("Du hast schon alle Zutaten dafür.") end
    refresh()
  end } end
  return m
end
function MORE.make(d, n)
  local r, x, m = d.recipe, d.x, d.m
  local times = math.ceil(n / r.qty)
  local req, order, steps = FF.Needs(r, times)
  local t2 = {}
  for i, id in ipairs(order) do
    if i == 6 and #order > 6 then t2[6] = { "und " .. #order - 5 .. " weitere", "" } break end
    t2[i] = { req[id] .. "x " .. (itemName(id) or "lädt …"), FF.items[id] and R(FF.items[id].mkt * req[id]) or "nicht im AH" }
  end
  local t3, text = {}, nil
  if m then
    t3 = { { "Zutaten zusammen", G(math.floor(m.cost * n)) }, { "Verkauf zusammen", G(m.target * n) }, { "AH-Gebühr", G((m.target - FF.Net(m.target)) * n) }, (depositLine(m.dep, m.lost, n)), { "Verkäufe am Tag", count(x.sold) }, { m.gain < 0 and "Verlust zusammen" or "Gewinn zusammen", G(m.gain * n), m.gain > 0 and "accent" or "red" } }
    text = n > math.max(d.n, x.sold / 4) and "Davon werden nur etwa " .. count(x.sold) .. " Stück am Tag verkauft." or m.risk > 1 and m.note or nil
  elseif d.cost then t3 = { { "Zutaten zusammen", G(math.floor(d.cost * times)) } } end
  if steps[1] then
    local o = {}
    for _, s in ipairs(steps) do o[#o + 1] = s.n .. "x " .. (itemName(s.id) or "lädt …") end
    text = "Stelle zuerst " .. table.concat(o, " und ") .. " selbst her, das ist billiger als kaufen."
  end
  if FF.Slow(r) then text = (text and text .. " " or "") .. "Das Rezept hat eine Abklingzeit." end
  return { h2 = "Zutaten", t2 = t2, t3 = t3, note = text }
end
function MORE.bag(d, n)
  local price, x, paid = priceOf(d), d.x, FF.Paid(d.id)
  local dep, risk, why = FF.Deposit(d, n), FF.Risk(d.id, x)
  local lost = dep and math.ceil(dep / n * FF.RISK[risk][2] * 24 / FF.HOURS[db.dur]) or 0
  local t = {}
  if price then t[1] = { "AH-Gebühr", G((price - FF.Net(price)) * n) } end
  t[#t + 1] = { "Anzahlung", dep and G(dep) or "unbekannt", dep and dep > GetMoney() and "red" or nil }
  if x then t[#t + 1] = { "Tief der letzten 3 Tage", x.low3 and G(x.low3) or "–" }; t[#t + 1] = { "Verkäufe am Tag", count(x.sold) } end
  if paid then
    t[#t + 1] = { "Du hast bezahlt", G(math.floor(paid * n)) }
    if price then local g = (FF.Net(price) - paid - lost) * n; t[#t + 1] = { "Gewinn zusammen", G(g), g < 0 and "red" or "accent" } end
  end
  local o, a, b = first(d), FF.Note(d.id)
  local text = a and a .. ": " .. b or x and o and x.usual and o < x.usual * 0.7 and x.dir ~= 1 and x.dir ~= 2 and "Der Preis ist gerade niedrig, üblich sind " .. G(x.usual) .. ". Warten kann sich lohnen." or dirNote(x) or why
  return { offers = true, t3 = t, note = text, price = true }
end
function MORE.own(d)
  local low, cost = FF.low[d.id], atAH and AH.GetCancelCost(d.auction) or 0
  return { offers = true, t3 = { { "Billigstes Angebot", low and G(low) or "–" }, { "Du bekommst", G(FF.Net(d.price) * d.n) }, { "Abbrechen kostet", cost > 0 and G(cost) or "nichts" } }, note = d.under and "Brich ab und stelle die Ware billiger neu ein. Sie kommt per Post zurück." or nil }
end
function MORE.price(d)
  local x, v = d.x, FF.History(d.id)
  local s, n = 0, 0
  for i = math.max(1, #v - 6), #v do if v[i] > 0 then s, n = s + v[i], n + 1 end end
  local dir, _, col = FF.DIR[x.dir], FF.word(x)
  local t = { { "Jetzt verkaufen für", G((FF.Now(x))) }, { "Schnitt über 7 Tage", n > 0 and G(s / n) or "–" } }
  if dir then t[3] = { "In 3 Tagen", R(x.lo) .. " bis " .. R(x.hi), col } end
  local make, cheap = FF.MakeText(d.id, x); if make then t[#t + 1] = { "Selbst herstellen", make, cheap and "accent" or nil } end
  local a, b = FF.Note(d.id)
  local risk, why = FF.Risk(d.id, x)
  return { offers = true, t3 = t, fan = dir and { x.lo, x.hi, K.C[col] } or nil, note = "Risiko " .. RN[risk] .. ": " .. why .. " " .. (a and a .. ": " .. b or dirNote(x) or "") }
end
-- Text der Herstellungskosten oder nil, dazu ob Selbermachen billiger als Kaufen ist
function FF.MakeText(id, x)
  local cost, out = FF.MakeCost(id)
  if not cost then return nil end
  local buy = x and (x.minp or x.mkt)
  if #out == 0 then return M(cost), buy and cost < buy end
  local name = itemName(out[1][1]) or "lädt …"
  local rest = (#out > 1 and "ohne " .. name .. " u. a." or "ohne " .. name)
  return cost > 0 and M(cost) .. " (" .. rest .. ")" or "Zutaten nicht im AH", false
end

-- ---------- Liste ----------
-- ents: { t = Art, h = Höhe, y = Lage, ... }. Gezeichnet wird nur, was zu sehen ist; jede Zeile behält ihr Feld, solange sie sichtbar ist.
local GAP, CARD = 8, 56
local pools, live, det = {}, {}, nil
local POOL = {}
local function lines(parent, n, w)
  local t = {}
  for i = 1, n do
    local l, v = K.Text(parent, 12, "muted"), K.Text(parent, 12, "text")
    v:SetJustifyH("RIGHT"); t[i] = { l = l, v = v, w = w }
  end
  return t
end
-- Aufgeklappter Teil: Verlauf, Angebote, Rechnung. Es ist immer nur eine Karte offen, deshalb genügt einer.
local OFFERS, BILL = 6, 8
-- Unter „Verkaufen“ stehen die Einzelheiten in einem eigenen Fenster rechts daneben, sonst in der Karte
local PW = 330
local panel
-- Plätze in der Karte (nebeneinander) oder im Fenster rechts (untereinander)
local function layout(aside)
  if det.aside == aside then return end
  det.aside = aside
  local x2, x3, w = aside and 16 or 282, aside and 16 or 460, aside and PW - 32 or 162
  det:SetWidth(aside and PW or CW); det.plotW, det.plotH, det.most = aside and PW - 32 or 244, aside and 92 or 112, aside and 4 or OFFERS; det.plot:SetSize(det.plotW, det.plotH)
  det.h2:ClearAllPoints(); det.h2:SetPoint("TOPLEFT", x2, aside and -126 or 0)
  for i, b in ipairs(det.rows) do b:SetWidth(aside and w + 12 or w); b:ClearAllPoints(); b:SetPoint("TOPLEFT", x2 - 6, (aside and -146 or -20) - (i - 1) * 19) end
  det.billY = nil
  det.billX = x3; det.note:SetWidth((aside and PW or CW) - 32)
end
-- Rechnung unter y einreihen
local function placeBill(y)
  if det.billY == y then return end
  det.billY = y
  det.h3:ClearAllPoints(); det.h3:SetPoint("TOPLEFT", det.billX, -y)
  for i, r in ipairs(det.bill) do
    r.l:ClearAllPoints(); r.l:SetPoint("TOPLEFT", det.billX, -y - 22 - (i - 1) * 19)
    r.v:ClearAllPoints(); r.v:SetPoint("TOPRIGHT", -16, -y - 22 - (i - 1) * 19)
  end
end
local function makeDetail()
  det = CreateFrame("Frame", nil, list.child); det:SetSize(CW, 10); det:Hide()
  det.h1, det.h2, det.h3 = K.Text(det, 12, "text", true), K.Text(det, 12, "text", true), K.Text(det, 12, "text", true)
  det.h1:SetPoint("TOPLEFT", 16, 0); det.h2:SetPoint("TOPLEFT", 282, 0); det.h3:SetPoint("TOPLEFT", 460, 0)
  det.plot = CreateFrame("Frame", nil, det); det.plot:SetPoint("TOPLEFT", 16, -22); det.plot:SetSize(244, 112); det.graph = FF.NewGraph(det.plot)
  det.empty = K.Text(det, 12, "faint"); det.empty:SetPoint("TOPLEFT", 16, -24); det.empty:SetWidth(230); det.empty:SetWordWrap(true)
  det.rows = {}
  for i = 1, OFFERS + 1 do
    local b = CreateFrame("Button", nil, det); b:SetSize(162, 18); b:SetPoint("TOPLEFT", 276, -20 - (i - 1) * 19)
    b.mark = b:CreateTexture(nil, "BACKGROUND"); b.mark:SetTexture("Interface\\Buttons\\WHITE8X8"); K.Tint(b.mark, "accent", 0.18); b.mark:SetAllPoints()
    b.l, b.v = K.Text(b, 12, "muted"), K.Text(b, 12, "text"); b.l:SetPoint("LEFT", 6, 0); b.v:SetPoint("RIGHT", -4, 0); b.v:SetJustifyH("RIGHT")
    b:SetScript("OnClick", function(self) if self.upTo and det.d then setAmount(det.d, self.upTo) end end)
    det.rows[i] = b
  end
  det.bill = lines(det, BILL)
  for i, r in ipairs(det.bill) do r.l:SetPoint("TOPLEFT", 460, -22 - (i - 1) * 19); r.v:SetPoint("TOPRIGHT", -16, -22 - (i - 1) * 19) end
  det.note = K.Text(det, 12, "muted"); det.note:SetWidth(CW - 32); det.note:SetWordWrap(true)
  det.a, det.b = K.Button(det, "", nil, 28, "plain", function() det.fa() end), K.Button(det, "", nil, 28, "plain", function() det.fb() end)
  -- Preis und Laufzeit beim Verkaufen
  det.pl = K.Text(det, 12, "muted"); det.pl:SetText("Preis pro Stück")
  det.price = K.Field(det, 112, 28, "RIGHT")
  det.price.box:SetScript("OnTextChanged", function(e, user)
    if not user or not det.d or stage then return end
    local p = FF.Parse(e:GetText()); slot(det.d).price = p; det.price.edge:Set(p and "accent" or "red"); draw(true)
  end)
  det.time = {}
  for i, h in ipairs(FF.HOURS) do det.time[i] = K.Button(det, h .. " Std.", nil, 28, "chip", function() if stage then return end db.dur = i; draw() end) end
  det:EnableMouseWheel(true)
  det:SetScript("OnMouseWheel", function(_, delta)
    local d = det.d
    local L = d and slot(d).L
    if L and det.offers and #L.all > det.most + 1 and det.overOffers() then det.from = math.max(0, math.min(#L.all - det.most - 1, (det.from or 0) - delta * 3)); draw()
    elseif not det.aside then list:To(list.offset - delta * 64) end
  end)
  function det.overOffers()
    if det.aside then return true end
    if not GetCursorPosition or not det:GetLeft() then return false end
    local x = GetCursorPosition() / det:GetEffectiveScale() - det:GetLeft()
    return x > 270 and x < 446
  end
end
local function noteHeight(t) det.note:SetText(t or ""); return t and t ~= "" and math.ceil(det.note:GetStringHeight()) + 10 or 0 end
-- füllt den aufgeklappten Teil und gibt seine Höhe zurück
local function fillDetail(d, n, keepPrice)
  local m = MORE[d.kind] and MORE[d.kind](d, n) or { t3 = {} }
  if det.d == nil or det.d.key ~= d.key then det.from = 0 end
  det.d, det.offers = d, m.offers
  -- Verlauf
  local v, q = FF.History(d.id or 0)
  local has = det.graph.draw(v, q, det.plotW, det.plotH, m.fan, true)
  det.h1:SetText("Preis der letzten 30 Tage"); det.empty:SetText(has and "" or d.green or d.no and "Für einzelne Varianten gibt es keinen Verlauf." or "Für dieses Item gibt es keinen Verlauf.")
  -- Angebote oder Zutaten
  for _, r in ipairs(det.rows) do r:Hide(); r.upTo = nil; r.mark:Hide() end
  local function put(i, l, val, c, upTo, on)
    local r = det.rows[i]; r.v:SetText(val); r.l:SetWidth(148 - (val ~= "" and math.ceil(r.v:GetStringWidth()) + 6 or 0)); r.l:SetText(l); r.l:Color(on and "text" or "muted"); r.v:Color(c or "text"); r.upTo = upTo; r.mark:SetShown(on or false); r:Show()
  end
  local used = 0
  if m.offers then
    local s = slot(d)
    local L = s.L
    det.h2:SetText("Angebote")
    if not atAH then put(1, "Siehst du im Auktionshaus", ""); used = 1
    elseif d.no then put(1, "Erst suchen", ""); used = 1
    elseif not L then put(1, s.busy and "Lädt …" or s.late and "Keine Antwort" or "Noch nicht geladen", ""); used = 1
    elseif #L.all == 0 then put(1, "Gerade keine", ""); used = 1
    else
      local max, seen, from = #L.all > det.most + 1 and det.most or det.most + 1, 0, det.from or 0
      local buying = d.kind ~= "bag" and d.kind ~= "own"
      for i, o in ipairs(L.all) do
        local free = o[2] - o[3]
        local take = buying and math.max(0, math.min(free, n - seen)) or 0
        seen = seen + free
        if i > from and i <= from + max then
          local text = take > 0 and take < free and count(take) .. " von " .. count(o[2]) or count(o[2]) .. " Stück"
          if o[3] > 0 then text = text .. (o[3] == o[2] and " (deine)" or " (" .. o[3] .. " deine)") end
          used = used + 1; put(used, text, G(o[1]), m.max and o[1] > m.max and "faint" or nil, buying and free > 0 and seen or nil, take > 0)
        end
      end
      if #L.all > det.most + 1 then local left = #L.all - from - max; used = used + 1; put(used, left > 0 and "und " .. left .. " weitere Preise" or "Ende der Liste", "", "faint") end
    end
  else
    det.h2:SetText(m.h2 or "")
    for i, l in ipairs(m.t2 or {}) do if i <= det.most + 1 then put(i, l[1], l[2]); used = i end end
  end
  -- Rechnung
  det.h3:SetText(#m.t3 > 0 and "Rechnung" or "")
  local k = 0
  for i = 1, 12 do
    local l = m.t3[i]
    if l and k < BILL then k = k + 1; local r = det.bill[k]; r.l:SetText(l[1]); r.v:SetText(l[2]); r.v:Color(l[3] or "text") end
  end
  for i = k + 1, BILL do det.bill[i].l:SetText(""); det.bill[i].v:SetText("") end
  local h
  if det.aside then
    placeBill(146 + used * 19 + 14); h = det.billY + 22 + k * 19
  else placeBill(0); h = 22 + math.max(118, k * 19, used * 19) end
  det.note:ClearAllPoints(); det.note:SetPoint("TOPLEFT", 16, -h - 4)
  h = h + noteHeight(m.note)
  -- Preisfeld und Knöpfe
  local bag = m.price and true or false
  det.pl:SetShown(bag); det.price:SetShown(bag)
  for _, b in ipairs(det.time) do b:SetShown(bag) end
  det.a:SetShown(m.a ~= nil); det.b:SetShown(m.b ~= nil)
  local x = -12
  if m.a then det.fa = m.a[2]; det.a:Label(m.a[1]); det.a:ClearAllPoints(); det.a:SetPoint("TOPRIGHT", x, -h - 4); x = x - det.a:GetWidth() - 8 end
  if m.b then det.fb = m.b[2]; det.b:Label(m.b[1]); det.b:ClearAllPoints(); det.b:SetPoint("TOPRIGHT", x, -h - 4) end
  if bag then
    det.pl:ClearAllPoints(); det.pl:SetPoint("TOPLEFT", 16, -h - 11)
    det.price:ClearAllPoints(); det.price:SetPoint("TOPLEFT", 116, -h - 4)
    if not keepPrice then local p = priceOf(d); det.price.box:SetText(p and M(p) or ""); det.price.edge:Set("line") end
    local tx = det.aside and 16 or 244
    if det.aside then h = h + 38 end
    for i, b in ipairs(det.time) do b:ClearAllPoints(); b:SetPoint("TOPLEFT", tx, -h - 4); b:Style(db.dur == i and "accent" or "chip"); tx = tx + b:GetWidth() + 6 end
  end
  if bag or m.a or m.b then h = h + 36 end
  h = h + 10
  det:SetHeight(h)
  return h
end

-- Fenster direkt rechts neben der angeklickten Zeile
local function makePanel()
  panel = CreateFrame("Frame", nil, f); panel:SetSize(PW, 556); panel:EnableMouse(true); panel:SetClampedToScreen(true); panel:Hide()
  panel:SetFrameLevel(f:GetFrameLevel() + 40)
  K.Fill(panel, 18, "window"); K.Edge(panel, 18, "edge")
  panel.ic = K.ItemIconFrame(panel); panel.ic:SetPoint("TOPLEFT", 16, -16); panel.ic:EnableMouse(true)
  panel.ic:SetScript("OnEnter", function(self) if det.d and det.d.id then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); FF.RowTip(det.d); GameTooltip:Show() end end)
  panel.ic:SetScript("OnLeave", function() GameTooltip:Hide() end)
  panel.name, panel.sub = K.Text(panel, 14, "text", true), K.Text(panel, 12, "muted")
  panel.name:SetPoint("TOPLEFT", 62, -18); panel.name:SetWidth(PW - 110); panel.sub:SetPoint("TOPLEFT", 62, -37); panel.sub:SetWidth(PW - 80)
  local x = CreateFrame("Button", nil, panel); x:SetSize(28, 28); x:SetPoint("TOPRIGHT", -12, -12)
  local icon = K.Image(x, "i_x.tga", 18, "muted"); icon:SetPoint("CENTER")
  x:SetScript("OnEnter", function() K.Tint(icon, "text") end); x:SetScript("OnLeave", function() K.Tint(icon, "muted") end)
  x:SetScript("OnClick", function() open = nil; draw() end)
  panel.close = x
  panel.go = K.Button(panel, "", PW - 32, 36, "gold", function() local o = panel.face; if o and o.go and not o.off then o.go() end end); panel.go:SetPoint("BOTTOM", 0, 16)
end
local function showPanel(d, n, o, col, keepPrice, y)
  if not panel then makePanel() end
  layout(true)
  panel.face = o
  panel.ic:Set(d.icon or C_Item.GetItemIconByID(d.id) or 134400, col)
  panel.name:SetText(nameOf(d)); panel.name:Color(col)
  panel.sub:SetText(d.kind == "own" and count(d.n) .. " Stück eingestellt" or "Du hast " .. count(d.n) .. " Stück")
  panel.go:Label(d.kind == "bag" and o.btn == "Einstellen" and n .. " Stück einstellen" or o.btn); panel.go:Style(o.style or "gold"); panel.go:Active(not o.off)
  det:SetParent(panel); det:ClearAllPoints(); det:SetPoint("TOPLEFT", 0, -70); det:SetFrameLevel(panel:GetFrameLevel() + 2); det:Show()
  -- auf Höhe der Zeile, auch beim Scrollen nie weiter oben oder unten als die Liste; der Bildschirmrand schiebt es nur so weit wie nötig
  panel:ClearAllPoints(); panel:SetPoint("TOPLEFT", f, "TOPRIGHT", 4, -math.max(HEAD, math.min(556 - 92, HEAD + y - list.offset)))
  panel:SetHeight(math.max(400, 70 + fillDetail(d, n, keepPrice) + 58)); panel:Show()
end

function POOL.card()
  local c = K.Card(list.child, CW, CARD)
  c:EnableMouse(true)
  c:SetScript("OnMouseUp", function(_, btn)
    local d = c.d
    if not d or stage or btn == "RightButton" then return end
    if MORE[d.kind] == nil then return end
    open = open ~= d.key and d.key or nil
    if open and d.ask and not fresh(d) then query(d) end
    draw()
  end)
  c.ic = K.ItemIconFrame(c); c.ic:SetPoint("TOPLEFT", 10, -10); c.ic:EnableMouse(true)
  c.ic:SetScript("OnEnter", function(self) if c.d and c.d.id then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); FF.RowTip(c.d); GameTooltip:Show() end end)
  c.ic:SetScript("OnLeave", function() GameTooltip:Hide() end)
  c.ic:SetScript("OnMouseUp", function(_, btn) c:GetScript("OnMouseUp")(c, btn) end)
  -- wie viele man davon hat, unten rechts am Symbol wie in der Tasche
  c.have = CreateFrame("Frame", nil, c); c.have:SetHeight(16); c.have:SetPoint("BOTTOMRIGHT", c.ic, "BOTTOMRIGHT", 5, -5); c.have:SetFrameLevel(c.ic:GetFrameLevel() + 3); K.Fill(c.have, 7, "window")
  c.have.t = K.Text(c.have, 12, "text", true); c.have.t:SetPoint("CENTER")
  c.name, c.sub = K.Text(c, 14, "text", true), K.Text(c, 12, "muted"); c.name:SetPoint("TOPLEFT", 56, -12); c.sub:SetPoint("TOPLEFT", 56, -31)
  c.risk, c.rl = K.Text(c, 13, "accent", true), K.Text(c, 11, "faint"); c.risk:SetPoint("TOPLEFT", 326, -13); c.rl:SetPoint("TOPLEFT", 326, -31)
  c.gain, c.gl = K.Text(c, 13, "text", true), K.Text(c, 11, "faint")
  c.gain:SetPoint("TOPRIGHT", c, "TOPLEFT", 486, -13); c.gl:SetPoint("TOPRIGHT", c, "TOPLEFT", 486, -31); c.gain:SetJustifyH("RIGHT"); c.gl:SetJustifyH("RIGHT")
  c.minus = K.Button(c, "−", 26, 26, "plain", function() setAmount(c.d, amount(c.d) - (c.d.step or 1)) end); c.minus:SetPoint("TOPLEFT", 498, -15)
  c.plus = K.Button(c, "+", 26, 26, "plain", function() setAmount(c.d, amount(c.d) + (c.d.step or 1)) end); c.plus:SetPoint("TOPLEFT", 564, -15)
  c.qty = K.Box(c, 14, "CENTER", true); c.qty:SetSize(40, 26); c.qty:SetPoint("TOPLEFT", 524, -15); c.qty:SetNumeric(true); c.qty:SetMaxLetters(5); c.qty:SetTextColor(K.C.gold[1], K.C.gold[2], K.C.gold[3])
  c.qty:SetScript("OnEditFocusGained", function(e) c.typing = true; e:HighlightText() end)
  c.qty:SetScript("OnEditFocusLost", function(e) c.typing = nil; e:HighlightText(0, 0); if c.d then draw() end end)
  c.qty:SetScript("OnTextChanged", function(e, user) local n = user and tonumber(e:GetText()); if n and n > 0 and c.d then setAmount(c.d, n) end end)
  c.fixed = K.Text(c, 14, "gold", true); c.fl = K.Text(c, 11, "faint"); c.fl:SetPoint("TOP", c, "TOPLEFT", 544, -31)
  c.btn = K.Button(c, "Kaufen", 92, 32, "gold", function() if c.face and c.face.go and not c.face.off then c.face.go() end end); c.btn:SetPoint("TOPLEFT", 602, -12)
  function c.show(e, keepPrice)
    local d = e.d
    c.d = d
    local n = amount(d)
    local o = FACE[d.kind](d, n)
    c.face = o
    -- der nächste Kauf zeigt die ganze Menge: was sie kostet und was übrig bleibt
    local L = e.first and o.net and not o.warn and slot(d).L
    if L then
      local sum, got = FF.CostFor(L.offers, n)
      if got >= n and d.kind ~= "vendor" and d.kind ~= "ench" then o.sub, o.gain, o.gl = "Kostet " .. G(sum) .. " · im AH je " .. G(o.sell), G(o.net * n - sum), "Gewinn zusammen" end
    end
    c.ic.icon:SetTexture(d.icon or d.id and C_Item.GetItemIconByID(d.id) or 134400)
    local col = d.id and quality(d.link and not d.no and d.link or d.id) or K.C.text
    c.ic:Set(d.icon or d.id and C_Item.GetItemIconByID(d.id) or 134400, col)
    local stock = d.kind == "bag" or d.kind == "own"
    c.have:SetShown(stock); if stock then c.have.t:SetText(count(d.n)); c.have:SetWidth(math.ceil(c.have.t:GetStringWidth()) + 10) end
    c.name:SetText(nameOf(d)); c.name:Color(col); c.sub:SetText(o.sub or ""); c.sub:Color(o.warn or "muted")
    local word, wc = o.word, o.wc
    if o.risk and not word then word, wc = RN[o.risk], RC[o.risk] end
    c.name:SetWidth(word and 262 or 300); c.sub:SetWidth(word and 266 or 320)
    c.risk:SetText(word or ""); c.risk:Color(wc or "muted"); c.rl:SetText(word and (o.wl or o.risk and "Risiko" or "Nächste 3 Tage") or "")
    c.gain:SetText(o.gain or ""); c.gain:Color(o.bad and "red" or "text"); c.gl:SetText(o.gl or "")
    local pick = not o.fixed and d.kind ~= "price" and d.kind ~= "log" and o.btn ~= nil
    c.minus:SetShown(pick); c.plus:SetShown(pick); c.qty:SetShown(pick); c.fixed:SetShown(o.fixed ~= nil); c.fixed:SetText(o.fixed and count(o.fixed) or ""); c.fixed:ClearAllPoints(); c.fixed:SetPoint("TOP", c, "TOPLEFT", 544, o.fl and -13 or -20); c.fl:SetText(o.fl or "")
    if pick then c.minus:Active(n > 1); c.plus:Active(n < most(d)); if not c.typing then c.qty:SetText(tostring(n)) end end
    c.btn:SetShown(o.btn ~= nil)
    if o.btn then c.btn:Label(o.btn); c.btn:Style(o.style or "gold"); c.btn:Active(not o.off) end
    c:Highlight(open == d.key or e.first or false)
    local h = CARD
    if open == d.key and stock then showPanel(d, n, o, col, keepPrice, e.y)
    elseif open == d.key then
      if panel then panel:Hide() end
      layout(false)
      det:SetParent(c); det:ClearAllPoints(); det:SetPoint("TOPLEFT", 0, -64); det:SetFrameLevel(c:GetFrameLevel() + 2); det:Show()
      h = 64 + fillDetail(d, n, keepPrice)
    end
    c:SetHeight(h)
    return h
  end
  return c
end
function POOL.head()
  local h = CreateFrame("Frame", nil, list.child); h:SetSize(CW, 20)
  h.t, h.n = K.Text(h, 13, "muted", true), K.Text(h, 13, "faint"); h.t:SetPoint("LEFT", 2, 0); h.n:SetPoint("LEFT", h.t, "RIGHT", 6, 0)
  h.r = K.Button(h, "", nil, 22, "chip", function() h.go() end, true); h.r:SetPoint("RIGHT", 0, 0)
  function h.show(e) h.t:SetText(e.text); h.t:Color(e.color or "muted"); h.n:SetText(e.n and tostring(e.n) or e.sub or ""); h.r:SetShown(e.link ~= nil); if e.link then h.r:Label(e.link[1]); h.go = e.link[2] end return 20 end
  return h
end
function POOL.chips()
  local h = CreateFrame("Frame", nil, list.child); h:SetSize(CW, 28); h.b = {}
  function h.show(e)
    for _, b in ipairs(h.b) do b:Hide() end
    local x, y = 0, 0
    if e.label then h.l = h.l or K.Text(h, 13, "text", true); h.l:SetPoint("TOPLEFT", 2, -7); x = 250 end
    if h.l then h.l:SetText(e.label or "") end
    for i, o in ipairs(e.items) do
      local b = h.b[i]
      if not b then b = K.Button(h, "", nil, 28, "chip", function() h.b[i].go() end, true); h.b[i] = b end
      b.go = o[3]; b:Label(o[1]); b:Style(o[2] and "accent" or o[4] or "chip")
      if x + b:GetWidth() > CW then x, y = 0, y + 34 end
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -y); b:Show(); x = x + b:GetWidth() + 6
    end
    return y + 28
  end
  return h
end
function POOL.text()
  local h = CreateFrame("Frame", nil, list.child); h:SetSize(CW, 20); h.t = K.Text(h, 13, "faint"); h.t:SetPoint("TOPLEFT", 2, -2); h.t:SetWidth(CW - 10); h.t:SetWordWrap(true)
  function h.show(e) h.t:SetText(e.text); h.t:Color(e.color or "faint"); return math.ceil(h.t:GetStringHeight()) + 4 end
  return h
end
-- Schalter und Zeilen mit Knöpfen: Einkaufslisten, Einstellungen
function POOL.row()
  local h = K.Card(list.child, CW, 52)
  h.t, h.sub = K.Text(h, 14, "text", true), K.Text(h, 12, "muted"); h.t:SetPoint("TOPLEFT", 14, -10); h.sub:SetPoint("TOPLEFT", 14, -29); h.sub:SetWidth(440)
  h.sw = K.Switch(h, function() h.e.set(not h.e.on); refresh() end); h.sw:SetPoint("RIGHT", -14, 0)
  h.a = K.Button(h, "", nil, 32, "gold", function() h.e.a[2]() end); h.b = K.Button(h, "", nil, 32, "plain", function() h.e.b[2]() end); h.a:SetPoint("RIGHT", -12, 0); h.b:SetPoint("RIGHT", h.a, "LEFT", -8, 0)
  function h.show(e)
    h.e = e; h.t:SetText(e.text); h.sub:SetText(e.sub or ""); h.sw:SetShown(e.set ~= nil); if e.set then h.sw:Set(e.on) end
    h.a:SetShown(e.a ~= nil); h.b:SetShown(e.b ~= nil); if e.a then h.a:Label(e.a[1]); h.a:Style(e.a[3] or "gold") end if e.b then h.b:Label(e.b[1]) end
    return 52
  end
  return h
end
function POOL.field()
  local h = CreateFrame("Frame", nil, list.child); h:SetSize(CW, 34)
  h.f = K.Field(h, 470, 34); h.b = K.Button(h, "", nil, 32, "plain", function() h.e.go(h.f.box:GetText()); h.f.box:SetText(""); h.f.box:ClearFocus() end); h.f:SetPoint("TOPLEFT", 0, 0); h.b:SetPoint("LEFT", h.f, "RIGHT", 8, 0)
  h.hint = K.Text(h.f, 12, "faint"); h.hint:SetPoint("LEFT", 9, 0); h.f.box:SetMaxLetters(0)
  h.f.box:SetScript("OnTextChanged", function(e) h.hint:SetShown(e:GetText() == "") end)
  function h.show(e) h.e = e; h.hint:SetText(e.hint); h.b:Label(e.button); return 34 end
  return h
end
-- Zahlen nebeneinander, darunter der Gewinn je Tag als Balken
function POOL.stats()
  local h = K.Card(list.child, CW, 150); h.c, h.bars, h.days = {}, {}, {}
  for i = 1, 4 do local v, l = K.Text(h, 16, "text", true), K.Text(h, 11, "faint"); v:SetPoint("TOPLEFT", 16 + (i - 1) * 172, -13); l:SetPoint("TOPLEFT", 16 + (i - 1) * 172, -35); h.c[i] = { v = v, l = l } end
  h.zero = h:CreateTexture(nil, "ARTWORK"); h.zero:SetTexture("Interface\\Buttons\\WHITE8X8"); K.Tint(h.zero, "edge"); h.zero:SetSize(CW - 32, 1)
  function h.show(e)
    for i, c in ipairs(h.c) do local s = e.stats[i]; c.v:SetText(s[2]); c.v:Color(s[3] or "text"); c.l:SetText(s[1]) end
    local hi, lo = 1, 0
    for i = 0, e.days - 1 do local p = e.by[i] or 0; hi, lo = math.max(hi, p), math.min(lo, p) end
    local H, w = 62, (CW - 32) / e.days
    local base = 20 + H * -lo / (hi - lo)
    h.zero:ClearAllPoints(); h.zero:SetPoint("BOTTOMLEFT", 16, base)
    for i = 1, 30 do
      local b, l = h.bars[i], h.days[i]
      if not b then b = h:CreateTexture(nil, "ARTWORK"); b:SetTexture("Interface\\Buttons\\WHITE8X8"); h.bars[i] = b; l = K.Text(h, 10, "faint"); h.days[i] = l end
      local p = i <= e.days and (e.by[e.days - i] or 0) or nil
      b:SetShown(p ~= nil and p ~= 0); l:SetShown(p ~= nil and (e.days <= 7 or i % 5 == 1))
      if p then
        local x = 16 + (i - 1) * w
        b:ClearAllPoints(); b:SetSize(math.max(3, math.min(40, w - 4)), math.max(2, math.abs(p) / (hi - lo) * H)); b:SetPoint(p >= 0 and "BOTTOMLEFT" or "TOPLEFT", h, "BOTTOMLEFT", x + math.max(0, (w - math.min(40, w - 4)) / 2), base); K.Tint(b, p >= 0 and "accent" or "red")
        l:ClearAllPoints(); l:SetPoint("BOTTOM", h, "BOTTOMLEFT", x + w / 2, 5); l:SetText(e.days - i == 0 and "heute" or date("%d.%m.", GetServerTime() - (e.days - i) * 86400))
      end
    end
    return 150
  end
  return h
end
-- Neuigkeit mit anklickbaren Items
function POOL.news()
  local h = K.Card(list.child, CW, 60); h.b = {}
  h.t, h.d, h.sub = K.Text(h, 13, "text", true), K.Text(h, 11, "faint"), K.Text(h, 12, "muted")
  h.t:SetPoint("TOPLEFT", 14, -11); h.t:SetWidth(540); h.t:SetWordWrap(true); h.d:SetPoint("TOPRIGHT", -14, -12); h.d:SetJustifyH("RIGHT"); h.sub:SetWidth(CW - 28); h.sub:SetWordWrap(true)
  function h.show(e)
    h.t:SetText(e.text); h.d:SetText(e.when); h.sub:SetText(e.body or "")
    local y = 11 + math.ceil(h.t:GetStringHeight()) + 6
    h.sub:ClearAllPoints(); h.sub:SetPoint("TOPLEFT", 14, -y); if e.body then y = y + math.ceil(h.sub:GetStringHeight()) + 6 end
    for _, b in ipairs(h.b) do b:Hide() end
    local x = 12
    for i, id in ipairs(e.ids or {}) do
      if i > 12 then break end
      local b = h.b[i]
      if not b then b = K.Button(h, "", nil, 26, "plain", function(self) FF.SearchAH(self.id) end); h.b[i] = b; b:HookScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_TOP"); GameTooltip:SetItemByID(self.id); GameTooltip:Show() end); b:HookScript("OnLeave", function() GameTooltip:Hide() end) end
      b.id = id; b:Label(itemName(id) or "lädt …")
      if x + b:GetWidth() > CW - 12 then x, y = 12, y + 32 end
      b:ClearAllPoints(); b:SetPoint("TOPLEFT", x, -y); b:Show(); x = x + b:GetWidth() + 6
    end
    if #(e.ids or {}) > 0 then y = y + 32 end
    h:SetHeight(y + 6)
    return y + 6
  end
  return h
end
local ESTIMATE = { head = 20, card = CARD, chips = 28, text = 24, row = 52, field = 34, stats = 150, news = 70 }
local function keyOf(e, i) return e.t .. (e.d and e.d.key or e.id or i) end
-- Feld für eine Zeile: dasselbe wie vorher, sonst ein freies
local function widget(e, i, used)
  local key = keyOf(e, i)
  local w = live[key]
  if w then return w, key end
  pools[e.t] = pools[e.t] or {}
  for _, p in ipairs(pools[e.t]) do if not used[p] and not (p.key and live[p.key] == p and used.keep[p.key]) then w = p break end end
  if not w then w = POOL[e.t](); table.insert(pools[e.t], w) end
  if w.key and live[w.key] == w then live[w.key] = nil end
  if w.qty and w.key ~= key then w.qty:ClearFocus(); w.typing = nil end
  w.key = key; live[key] = w
  return w, key
end
local drawing
local function paint(keepPrice)
  if drawing then return end
  drawing = true
  local view = f:IsShown() and list:GetHeight() or 0
  -- Höhen: gezeichnete Zeilen kennen ihre genaue Höhe, der Rest ist geschätzt
  local used, y = { keep = {} }, 2
  for i, e in ipairs(ents) do used.keep[keyOf(e, i)] = true end
  local seenOpen
  local top = list.offset
  for i, e in ipairs(ents) do
    if e.t == "head" and i > 1 then y = y + 8 end
    local h = e.h or ESTIMATE[e.t]
    local isOpen = e.d and e.d.key == open
    if y + h >= top - 60 and y <= top + view + 60 or isOpen then
      local w = widget(e, i, used)
      used[w] = true
      if isOpen then seenOpen = true end
      e.y = y
      e.h = w.show(e, keepPrice); h = e.h
      w:ClearAllPoints(); w:SetPoint("TOPLEFT", 0, -y); w:Show()
    end
    y = y + h + GAP
  end
  for _, p in pairs(pools) do for _, w in ipairs(p) do if not used[w] then w:Hide(); if w.key and live[w.key] == w then live[w.key] = nil end w.key = nil end end end
  if not seenOpen and det then det:Hide(); det.d = nil; if panel then panel:Hide() end end
  drawing = nil
  list:Fit(y + 4)
end
local lastOffset = 0
list.OnMove = function() if not drawing and list.offset ~= lastOffset then lastOffset = list.offset; paint(true) end end
draw = function(keepPrice) if db and f:IsShown() then FF.Head(); paint(keepPrice or det and det.price.box.HasFocus and det.price.box:HasFocus()) end end

-- ---------- Inhalte der Bereiche ----------
local BUILD = {}
local filter = "" -- Text im Suchfeld
local function add(t, e) e.t = t; ents[#ents + 1] = e; return e end
local function hit(id, name)
  if filter == "" then return true end
  name = name or itemName(id)
  return name ~= nil and name:lower():find(filter, 1, true) ~= nil
end
-- Bis zu welchem Preis sich eine Ware überhaupt lohnen kann (Auktionshaus, Händler oder Entzaubern), für alle Waren auf einmal
-- und höchstens alle 20 Sekunden gerechnet. Damit reicht sonst ein Vergleich, statt jedes Mal tausende Waren durchzurechnen
local limits = {}
local function limitOf(id, x, level)
  local top, shop = 0, db.vendor[id] or 0
  if x and x.bar and x.sold >= 1 and x.dir ~= 1 then top = x.bar * FF.CHEAP end
  if shop > FF.MIN then top = math.max(top, shop - FF.MIN) end
  if db.melt then local _, max = FF.Melt(id, level); if max then top = math.max(top, max * 1.03) end end
  return top
end
function FF.Limits()
  local now = GetTime()
  local stamp = FF.key .. FF.Stand() .. tostring(db.melt) .. tostring(FF.vendorLeft == nil) .. tostring(FF.vendorDone)
  if limits.stamp ~= stamp or limits.items ~= FF.items or limits.rows ~= FF.scanned or now - limits.at > (FF.vendorLeft and 3 or 20) then
    limits = { stamp = stamp, items = FF.items, rows = FF.scanned, at = now, id = {}, row = {} }
    for id, x in pairs(FF.items) do local top = limitOf(id, x); if top > 0 then limits.id[id] = top end end
    for k, v in pairs(FF.scanned or {}) do local top = limitOf(v.key.itemID, nil, v.key.itemLevel); if top > 0 then limits.row[k] = top end end
  end
  return limits.id, limits.row
end
local function gone(key) local at = done[key]; return at and GetTime() - at < 900 end
-- Gold, das für eine Ware noch ausgegeben werden darf; was davon schon auf Lager liegt, zählt mit
local function room(id, price)
  local s = db.stock[id]
  return math.max(0, math.floor((FF.Share(GetMoney()) - (s and s[2] or 0)) / price)), s and s[1] or 0
end
-- sinnvolle Menge zum Flippen: höchstens ein Fünftel dessen, was im eigenen Haus am Tag verkauft wird, und ein Fünftel des Goldes
local function flipN(d, x, fl, L)
  local most, have = room(d.id, fl.buy)
  local cap = math.max(1, math.floor(x.sold / 25)) - (x.sold >= 50 and have or 0)
  if L then return math.min(FF.FlipCount(L.offers, fl.max, x.sold, GetMoney()), math.max(1, math.min(cap, most))) end
  return math.max(1, math.min(cap, most))
end
local SORTS = {
  { "Gewinn zusammen", function(e) return e.gain * e.n end },
  { "Gewinn pro Stück", function(e) return e.gain end },
  { "Risiko", function(e) return -e.risk * 1e9 + e.gain * e.n end },
}
-- alles, was sich gerade zu kaufen lohnt
local function deals()
  local out, money = {}, GetMoney()
  local top, topRow = FF.Limits()
  local function put(d, gain, n, risk) d.ask, d.buy = not d.no, true; d.n = n; if fresh(d) then n = amount(d) end out[#out + 1] = { d = d, gain = gain, n = n, risk = risk, sure = fresh(d) ~= nil or (d.x.nextAt ~= nil) } end
  -- Entzaubern nur, wenn es mehr bringt als der Händler, der sicher zahlt
  local flips = {}
  local function melt(id, minp, level)
    if not db.melt or not minp or minp <= 0 then return nil end
    local sum, max, shapes = FF.Melt(id, level)
    if sum and minp <= max and sum / FF.ENCH > (db.vendor[id] or 0) then return sum, max, shapes end
  end
  for id, x in pairs(FF.items) do
    local key = "f" .. id
    if x.usual and not x.none and x.minp <= (top[id] or 0) and x.minp <= money and not gone(key) then
      local fl = FF.Flip(id, 1)
      -- zahlt der Händler mindestens so viel, wie im Auktionshaus übrig bleibt, steht die Ware nur dort
      local shop = db.vendor[id] or 0
      if fl and fl.deal and fl.profit >= 300 and fl.buy <= fl.max and not (shop - x.minp >= FF.MIN and shop >= fl.profit + fl.buy) and (melt(id, x.minp) or 0) <= fl.profit + fl.buy and hit(id) then
        flips[id] = true
        local most, have = room(id, fl.buy)
        if most > 0 and (have == 0 or x.sold >= 50 and have < x.sold / 25) then
          local d = { key = key, kind = "flip", id = id, x = x }
          d.tip = function(L) local now = FF.Flip(id, 1, L.offers[1] and L.offers[1][1]); return now and flipN(d, x, now, L) or 1 end
          put(d, fl.profit, flipN(d, x, fl), fl.risk)
        end
      end
    end
  end
  for _, c in ipairs((FF.Tips(money, function(id) return gone("t" .. id) end))) do
    if hit(c.id) then
      local d = { key = "t" .. c.id, kind = "fest", id = c.id, x = FF.items[c.id], c = c }
      d.tip = function(L) local n, got = c.n, 0; for _, o in ipairs(L.offers) do if o[1] > c.max then break end got = got + o[2] end return math.min(n, math.max(1, got)) end
      put(d, c.gain, c.n, c.risk)
    end
  end
  -- der Händler zahlt mehr: kein Risiko, deshalb so viel wie da ist
  local function shopDeal(d, price)
    local x = d.x
    if gone(d.key) or x.none or x.minp <= 0 or price - x.minp < FF.MIN or x.minp > money then return end
    d.kind, d.price = "vendor", price
    d.tip = function(L) local n, gold = 0, GetMoney(); for _, o in ipairs(L.offers) do local k = math.min(o[2], math.floor(gold / o[1])); if o[1] > price - FF.MIN or k < 1 then break end n, gold = n + k, gold - k * o[1] end return n end
    -- Rangfolge nach dem wirklichen Gewinn der ganzen Menge, nicht nach dem billigsten Stück
    local L, each = fresh(d), price - x.minp
    if L and d.tip(L) < 1 then return end
    if L then local n = amount(d); local sum, got = FF.CostFor(L.offers, n); if got > 0 then each = price - sum / got end end
    put(d, each, 1, 0)
  end
  for _, v in ipairs(FF.VendorStock()) do
    local price = not v.no and v.x.minp <= (top[v.id] or 0) and db.vendor[v.id]
    if price and v.x.minp < price and not melt(v.id, v.x.minp) and hit(v.id) then shopDeal({ key = "v" .. v.id, id = v.id, x = v.x }, price) end
  end
  if atAH and not atNeutral and FF.scanned then
    for k, r in pairs(FF.scanned) do
      local price = r.minp <= (topRow[k] or 0) and db.vendor[r.key.itemID]
      if price and price - r.minp >= FF.MIN and not melt(r.key.itemID, r.minp, r.key.itemLevel) then
        local info = AH.GetItemKeyInfo(r.key)
        if hit(r.key.itemID, info and info.itemName) then shopDeal({ key = "vg" .. k, id = r.key.itemID, itemKey = r.key, name = info and info.itemName, icon = info and info.iconFileID, green = true, x = { minp = r.minp, mkt = r.minp, target = r.minp, sold = 0, dir = 0, lo = 0, hi = 0, qty = r.qty, rare = true } }, price) end
      end
    end
  end
  -- entzaubern: höchstens so viele, wie sich die Materialien am Tag verkaufen, und ein Fünftel des Goldes
  local function enchDeal(d, level)
    local x = d.x
    if gone(d.key) or x.none or x.minp > money then return end
    local sum, max, shapes = melt(d.id, x.minp, level)
    if not sum then return end
    local m = shapes[1]
    local mat = FF.items[m[1]]
    local cap = math.max(1, math.floor(mat.sold / 25 / ((m[2] + m[3]) / 2 * m[4])))
    d.kind, d.price, d.max, d.shapes = "ench", sum, max, shapes
    d.tip = function(L) return FF.FlipCount(L.offers, max, cap * 25, FF.Share(GetMoney())) end
    local L, each = fresh(d), sum - x.minp
    if x.minp > FF.Share(money) or L and d.tip(L) < 1 then return end
    if L then local n = amount(d); local cost, got = FF.CostFor(L.offers, n); if got > 0 then each = sum - cost / got end end
    local loss = FF.MeltLoss(shapes, x.minp)
    d.risk = math.max(loss <= 0.15 and 1 or loss <= 0.5 and 2 or 3, (FF.Risk(m[1], mat)))
    put(d, each, 1, d.risk)
  end
  if db.melt then
    for id, x in pairs(FF.items) do if x.minp <= (top[id] or 0) and not flips[id] and hit(id) then enchDeal({ key = "e" .. id, id = id, x = x }) end end
    if atAH and not atNeutral and FF.scanned then
      for k, r in pairs(FF.scanned) do
        if r.minp > 0 and r.minp <= (topRow[k] or 0) and FF.Melt(r.key.itemID, r.key.itemLevel) then
          local info = AH.GetItemKeyInfo(r.key)
          if hit(r.key.itemID, info and info.itemName) then enchDeal({ key = "eg" .. k, id = r.key.itemID, itemKey = r.key, name = info and info.itemName, icon = info and info.iconFileID, green = true, x = { minp = r.minp, mkt = r.minp, target = r.minp, sold = 0, dir = 0, lo = 0, hi = 0, qty = r.qty, rare = true } }, r.key.itemLevel) end
        end
      end
    end
  end
  -- grüne Ausrüstung mit Zusatz: kein Verlauf bekannt, deshalb immer hohes Risiko und nur ein Stück
  local function green(d, v)
    if gone(d.key) then return end
    local fl = FF.Flip(d.id, 1, nil, v.x)
    if fl and fl.profit >= 500 and fl.profit <= fl.buy * 3 and fl.buy <= fl.max and fl.buy <= FF.Share(money) and (v.x.qty or 0) <= v.x.sold * 10 and hit(d.id, nameOf(d)) then
      d.kind, d.x, d.tip = "flip", v.x, function() return 1 end
      put(d, fl.profit, 1, 3)
    end
  end
  if db.risk and atAH and FF.greens then
    for _, v in ipairs(FF.greens) do local k = v.key; green({ key = "fg" .. k.itemID .. ":" .. (k.itemLevel or 0) .. ":" .. k.itemSuffix, id = k.itemID, name = v.name, icon = v.icon, itemKey = k, green = true }, v) end
  elseif db.risk and not atAH then
    for _, v in ipairs(FF.Variants()) do green({ key = "f" .. v.id .. ":" .. v.no, id = v.id, no = v.no, link = v.link }, v) end
  end
  local s = SORTS[db.fsort] or SORTS[1]
  for _, e in ipairs(out) do e.score = s[2](e) end
  table.sort(out, function(a, b) if a.score == b.score then return a.d.key < b.d.key end return a.score > b.score end)
  return out
end
-- Was die Kauftaste als Nächstes kauft: geprüft, mit Gewinn, kein hohes Risiko
function FF.NextDeal(all)
  local at, e1, o1
  FF.ahead = {}
  for i, e in ipairs(all) do
    if e.risk < 3 and not e.d.no then
      local L = fresh(e.d)
      if L and L.offers[1] then
        local n = amount(e.d)
        local o = FACE[e.d.kind](e.d, n)
        if o.btn == "Kaufen" and o.style == "gold" and not o.bad and not o.warn then
          if not at then at, e1, o1 = i, e, o end
          FF.ahead[#FF.ahead + 1] = e.d
          if #FF.ahead >= 3 then break end
        end
      end
    end
  end
  return at, e1, o1
end
local function listSection(l, i)
  local e = add("head", { text = l.name, n = nil, id = "l" .. i, color = "text", link = { l.build and "Fertig, entfernen" or "Ausblenden", function() cancelQuote(); open = nil; if l.build then FF.RemoveList(i) else l.open = nil end refresh() end } })
  local sum, missing = 0, 0
  for _, it in ipairs(l.items) do local L, x = slots["b" .. i .. ":" .. it.id] and slots["b" .. i .. ":" .. it.id].L, FF.items[it.id]; local c, got; if L then c, got = FF.CostFor(L.offers, it.n) end if c and got >= it.n then sum = sum + c elseif x then sum = sum + x.minp * it.n else missing = missing + 1 end end
  e.sub = #l.items > 0 and "zusammen etwa " .. G(sum) .. (missing > 0 and ", " .. missing .. " nicht im Angebot" or "") or "leer"
  for _, it in ipairs(l.items) do
    if hit(it.id) then add("card", { d = { key = "b" .. i .. ":" .. it.id, kind = "list", id = it.id, n = it.n, entry = it, list = l, x = FF.items[it.id], ask = true, buy = true } }) end
  end
  if l.build then
    local t = {}
    for _, s in ipairs(l.steps or {}) do t[#t + 1] = s.n .. "x " .. (itemName(s.id) or "lädt …") end
    add("text", { text = "Danach " .. (#t > 0 and "zuerst " .. table.concat(t, " und ") .. ", dann " or "") .. l.name .. " herstellen." })
  end
end
function FF.DropEntry(l, e)
  for k, x in ipairs(l.items) do if x == e then table.remove(l.items, k) break end end
  if #l.items == 0 and l.build then
    for i, x in ipairs(db.lists) do if x == l then FF.RemoveList(i) break end end
    local t = {}
    for _, s in ipairs(l.steps or {}) do t[#t + 1] = s.n .. "x " .. (itemName(s.id) or "?") end
    if e.n <= 0 then say("Alles für " .. l.name .. " ist gekauft. Hol die Post ab" .. (#t > 0 and ", stelle zuerst " .. table.concat(t, " und ") .. " her" or "") .. " und stelle es her.") end
  end
end
function FF.MakeList(d, n)
  local l = FF.Build(d.recipe, n, d.id and d.id > 0 and (itemName(d.id) or "Item") or d.name or "Verzauberung")
  if not l then say("Du hast schon alle Zutaten dafür.") return end
  FF.Go("buy")
end
-- in welchen Abschnitt der Kaufen-Seite ein Fund gehört
local function sect(d) return (d.kind == "vendor" or d.kind == "ench") and d.kind or "flip" end
function BUILD.buy()
  if FF.find then
    local s = FF.find
    add("head", { text = "Suche „" .. s.q .. "“", n = #s.rows, link = { "Zurück", function() FF.EndSearch(); search.box:SetText(""); refresh() end } })
    for _, r in ipairs(s.rows) do
      local k, info = r.itemKey, AH.GetItemKeyInfo(r.itemKey)
      local plain = (k.itemSuffix or 0) == 0
      local x = plain and FF.items[k.itemID] or nil
      if not x and info then local v, known = FF.Variant(k.itemID, nil, info.itemName); x = known and v or nil end
      add("card", { d = { key = "s" .. k.itemID .. ":" .. (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0), kind = "find", id = k.itemID, name = info and info.itemName, icon = info and info.iconFileID, itemKey = k, find = true, x = x, plain = plain, total = r.totalQuantity, minPrice = r.minPrice, ask = true, buy = true } })
    end
    if #s.rows == 0 then add("text", { text = s.busy and "Sucht …" or "Nichts im Angebot für „" .. s.q .. "“." }) end
    return s.busy and "Sucht nach „" .. s.q .. "“ …" or #s.rows .. " Treffer im Auktionshaus"
  end
  if atNeutral then
    if filter ~= "" then add("chips", { items = { { "Im ganzen Auktionshaus suchen", true, function() FF.Search() end } } }) end
    add("text", { text = "Das ist das neutrale Auktionshaus von Blackwater. Die Gebühr ist hier viel höher (15 statt 5 %), deshalb schlägt Market Goblin nichts vor. Suchen und kaufen kannst du trotzdem." })
    return "Neutrales Auktionshaus"
  end
  if filter ~= "" then add("chips", { items = { { "Im ganzen Auktionshaus suchen", true, function() FF.Search() end } } }) end
  FF.Home()
  add("chips", { id = "was", items = {
    { "Automatisch suchen: " .. (db.autoscan and "an" or "aus"), db.autoscan, function() FF.SetAuto(not db.autoscan) end },
    { "Entzaubern: " .. (db.melt and "an" or "aus"), db.melt, function() db.melt = not db.melt; cancelQuote(); open = nil; refresh() end },
    { "Nur für mich selbst: " .. (db.own and "an" or "aus"), db.own, function() db.own = not db.own; cancelQuote(); open = nil; refresh() end },
  } })
  for i = #db.lists, 1, -1 do if db.lists[i].build then listSection(db.lists[i], i) end end
  for i, l in ipairs(db.lists) do if not l.build and l.open then listSection(l, i) end end
  local all, queue, now = deals(), {}, GetTime()
  FF.all = all
  local at, nxt = nil, nil
  if atAH then at, nxt = FF.NextDeal(all) end
  FF.next = nxt and nxt.d or nil
  if nxt and FF.readyKey ~= nxt.d.key then FF.readyKey, FF.readyAt = nxt.d.key, now end
  local key = FF.KeyName()
  if nxt then
    local to = nxt.d.kind == "vendor" and "für den Händler" or nxt.d.kind == "ench" and "zum Entzaubern" or "fürs Auktionshaus"
    add("head", { text = "Nächster Kauf: " .. to, sub = key and key .. " kauft, Tab überspringt" or "geprüft und günstig", color = "accent" })
    add("card", { d = nxt.d, first = true })
    if FF.rang ~= nxt.d.key then FF.rang = nxt.d.key; if db.sound and PlaySound then PlaySound(SOUNDKIT and SOUNDKIT.LOOT_WINDOW_COIN_SOUND or 120, "Master") end end
  end
  -- für den eigenen Verbrauch
  local shop = {}
  for id, price in pairs(db.own and db.merchant or {}) do
    local x = FF.items[id]
    if x and x.minp > 0 and x.minp < price * 0.95 and hit(id) then shop[#shop + 1] = { key = "h" .. id, kind = "shop", id = id, x = x, price = price, ask = true, buy = true, step = 5, n = 20, g = price - x.minp } end
  end
  table.sort(shop, function(a, b) if a.g == b.g then return a.id < b.id end return a.g > b.g end)
  if db.own and #shop == 0 then add("text", { text = "Nur für dich selbst: Gerade ist nichts billiger als beim Händler. Verglichen wird, was du bei Händlern schon gesehen hast." }) end
  if #shop > 0 then
    add("head", { text = "Nur für dich selbst", sub = "billiger als beim Händler, nicht weiterverkaufen", id = "shop" })
    for i, d in ipairs(shop) do if i <= 5 then add("card", { d = d }) end end
  end
  -- getrennt danach, wo die Ware teurer verkauft wird
  local s = SORTS[db.fsort] or SORTS[1]
  local link = #all > 1 and { "Sortiert: " .. s[1], function() db.fsort = (db.fsort or 1) % #SORTS + 1; refresh() end } or nil
  for _, part in ipairs({ { "vendor", "An den Händler verkaufen", "Jeder Händler zahlt dir dafür mehr, als es hier kostet. Der Gewinn ist sicher." }, { "ench", "Kaufen und entzaubern", "Entzaubere die Teile und verkaufe die Materialien im Auktionshaus. Das kann nur ein Charakter mit Verzauberkunst." }, { "flip", "Im Auktionshaus verkaufen", "Gewinn gibt es nur im Auktionshaus. Nicht zum Händler bringen, er zahlt dafür weniger." } }) do
    local n, shown = 0, 0
    for i, e in ipairs(all) do if i ~= at and sect(e.d) == part[1] then n = n + 1 end end
    if n > 0 then
      add("head", { text = part[2], n = n, color = part[1] == "vendor" and "accent" or "gold", link = link }); link = nil
      add("text", { text = part[3] })
      for pass = 1, 2 do -- geprüfte zuerst
        for i, e in ipairs(all) do if i ~= at and sect(e.d) == part[1] and e.sure == (pass == 1) and shown < 40 then shown = shown + 1; add("card", { d = e.d }) end end
      end
    end
  end
  for pass = 0, 2 do -- ganz frische Funde, dann Händlerware: der Gewinn ist sicher, und die Menge steht erst nach der Prüfung fest
    for _, e in ipairs(all) do
      local s2 = slot(e.d)
      if (pass == 0 and rushed(e.d) or pass > 0 and not rushed(e.d) and (e.d.kind == "vendor") == (pass == 1)) and atAH and e.d.ask and not fresh(e.d) and not (s2.tried and now - s2.tried < (s2.L and not s2.L.commodity and 40 or 120)) and #queue < 40 then queue[#queue + 1] = e.d end
    end
  end
  FF.queue = queue
  if #queue > 0 then FF.Probe() end
  if #all == 0 then
    add("text", { text = filter ~= "" and "Nichts davon lohnt sich gerade." or atAH and (scan and "Market Goblin prüft gerade die Preise. Gleich stehen hier die Funde." or db.autoscan and "Gerade ist nichts billig genug. Market Goblin sucht weiter und meldet sich, sobald etwas auftaucht." or "Gerade ist nichts billig genug. Schalte oben „Automatisch suchen“ ein, oder klicke auf den Kreispfeil für eine einzelne Suche.") or "In den stündlichen Preisen ist gerade nichts billig genug. Im Auktionshaus sucht Market Goblin laufend nach neuen Angeboten." })
    if next(FF.Known()) and filter == "" then add("chips", { items = { { "Stattdessen etwas herstellen", false, function() FF.Go("make") end } } }) end
  end
  if not FF.vendorWait then FF.VendorLoad(function(ready) if ready and page == "buy" and not stage then refresh() end end) end
  return "Du hast " .. G(GetMoney()) .. " · " .. (#all == 1 and "1 Sache lohnt sich" or #all .. " Sachen lohnen sich"), FF.ScanText()
end
-- Alle Rezepte mit Gewinn, gerechnet einmal je Preisstand
local function recipes()
  local stamp = FF.key .. FF.Stand() .. ":" .. (FF.rev or 0)
  if FF.craftAt == stamp then return FF.crafts end
  local t = {}
  for _, r in ipairs(FF.recipes) do
    local cost = FF.Craft(r)
    local x = FF.items[r.id]
    local m = cost and x and FF.MakeSum(r, cost) or nil
    t[#t + 1] = { r = r, cost = cost, m = m, score = m and (m.sure > 0 and m.sure * math.min(x.sold / 10, 50) * (m.risk == 3 and 0.1 or 1) or m.gain) or cost and -1e8 or -1e9 }
  end
  table.sort(t, function(a, b) if a.score == b.score then return a.r.spell < b.r.spell end return a.score > b.score end)
  FF.crafts, FF.craftAt = t, stamp
  return t
end
local function makeCard(r, cost, m, n, mine)
  local id = r.id > 0 and r.id or nil
  return { key = "m" .. r.spell .. "-" .. r.id, kind = "make", id = id, name = not id and (C_Spell.GetSpellName(r.spell) or "Verzauberung") or nil, recipe = r, cost = cost and cost / r.qty, m = m, n = n, step = r.qty, x = id and FF.items[id], mine = mine }
end
function BUILD.make()
  local mine, seen = FF.Makes(GetMoney()), {}
  local shown = 0
  for _, m in ipairs(mine) do if hit(m.recipe.id) then shown = shown + 1 end end
  add("head", { text = "Kannst du bauen und bezahlen", n = shown })
  for _, m in ipairs(mine) do seen[m.recipe] = true; if hit(m.recipe.id) then add("card", { d = makeCard(m.recipe, m.cost * m.recipe.qty, m, m.n, true) }) end end
  if not next(FF.Known()) then add("text", { text = "Öffne einmal dein Berufsfenster, dann kennt Market Goblin deine Rezepte." })
  elseif shown == 0 then add("text", { text = "Keins deiner Rezepte bringt gerade sicher Gewinn." }) end
  add("head", { text = "Andere Rezepte", id = "other" })
  local have, chips = {}, { { "Alle", prof == nil, function() prof = nil; list:To(0); refresh() end } }
  for _, r in ipairs(FF.recipes) do have[r.prof] = true end
  for _, p in ipairs({ "alchemy", "enchanting", "blacksmithing", "engineering", "leatherworking", "tailoring", "cooking", "first-aid", "fishing", "mining", "herbalism", "skinning" }) do
    if have[p] then chips[#chips + 1] = { FF.PROF[p] or p, prof == p, function() prof = p; refresh() end } end
  end
  add("chips", { items = chips, id = "prof" })
  local n = 0
  for _, e in ipairs(recipes()) do
    local r = e.r
    if n < 200 and not seen[r] and (not prof or r.prof == prof) and (prof or filter ~= "" or e.m and e.m.gain > 0 and FF.items[r.id].sold >= 1) then
      local c = makeCard(r, e.cost, e.m, r.qty)
      if hit(r.id, c.name) then n = n + 1; add("card", { d = c }) end
    end
  end
  if n == 0 then add("text", { text = "Kein Rezept gefunden." }) end
  return shown == 1 and "1 deiner Rezepte bringt Gewinn" or shown .. " deiner Rezepte bringen Gewinn", "„Zutaten“ kauft ein, was dir fehlt."
end
function BUILD.sell()
  local seen, bags, under = {}, {}, 0
  for bag = 0, 5 do
    for place = 1, C_Container.GetContainerNumSlots(bag) do
      local c = C_Container.GetContainerItemInfo(bag, place)
      if c and c.hyperlink and not c.isBound and not skipped["s" .. c.hyperlink] then
        local name = c.hyperlink:match("%[(.-)%]")
        local loc = ItemLocation:CreateFromBagAndSlot(bag, place)
        if hit(c.itemID, name) and (not atAH or AH.IsSellItemValid(loc, false)) then
          local d = seen[c.hyperlink]
          if d then d.n = d.n + c.stackCount
          else
            local v, known = FF.Variant(c.itemID, c.hyperlink, name)
            d = { key = "s" .. c.hyperlink, kind = "bag", link = c.hyperlink, id = c.itemID, n = c.stackCount, name = name, loc = loc, itemKey = atAH and AH.GetItemKeyFromItem(loc) or nil, x = known and v or FF.items[c.itemID] or v, ask = true }
            seen[c.hyperlink] = d; bags[#bags + 1] = d
          end
        end
      end
    end
  end
  for _, d in ipairs(bags) do d.score = d.x and (FF.Now(d.x)) * d.n or 0 end
  table.sort(bags, function(a, b) if a.score == b.score then return a.key < b.key end return a.score > b.score end)
  -- echte Preise für die Taschen im Hintergrund holen
  if atAH then
    FF.queue = {}
    for _, d in ipairs(bags) do local s = slot(d); if not fresh(d) and not (s.tried and GetTime() - s.tried < 120) and #FF.queue < 40 then FF.queue[#FF.queue + 1] = d end end
    if #FF.queue > 0 then FF.Probe() end
  end
  local melt, shop, house = {}, {}, {}
  for _, d in ipairs(bags) do local t = toMelt(d) and melt or toShop(d) and shop or house; t[#t + 1] = d end
  if #melt > 0 then
    add("head", { text = "Entzaubern", n = #melt, color = "gold" }); add("text", { text = "Die Materialien bringen im Auktionshaus mehr als das ganze Teil. Entzaubern kann nur ein Charakter mit Verzauberkunst." })
    for _, d in ipairs(melt) do add("card", { d = d }) end
  end
  if #shop > 0 then
    add("head", { text = "Beim Händler verkaufen", n = #shop, color = "accent" }); add("text", { text = "Hier zahlt der Händler mehr, als dir im Auktionshaus übrig bleibt." })
    for _, d in ipairs(shop) do add("card", { d = d }) end
  end
  if #house > 0 then add("head", { text = "Im Auktionshaus verkaufen", n = #house, color = "gold" }) end
  for _, d in ipairs(house) do add("card", { d = d }) end
  if #bags == 0 then add("text", { text = "Nichts Verkäufliches in den Taschen." }) end
  local mine = {}
  for _, o in ipairs(owned) do
    local low = FF.low[o.id]
    o.kind, o.ask, o.under = "own", true, o.plain and low ~= nil and low < o.price
    if not skipped[o.key] and hit(o.id, o.name) then mine[#mine + 1] = o; if o.under then under = under + 1 end end
  end
  table.sort(mine, function(a, b) if a.under ~= b.under then return a.under end if a.price * a.n ~= b.price * b.n then return a.price * a.n > b.price * b.n end return a.key < b.key end)
  if atAH or #mine > 0 then
    add("head", { text = "Schon eingestellt", n = #mine, id = "own" })
    for _, o in ipairs(mine) do add("card", { d = o }) end
  end
  return (#bags == 1 and "1 Sache" or #bags .. " Sachen") .. " in deinen Taschen" .. (under > 0 and " · " .. (under == 1 and "1 Auktion" or under .. " Auktionen") .. " unterboten" or ""), "Laufzeit " .. FF.HOURS[db.dur] .. " Stunden"
end
local PSORT = {
  { "Meistgehandelt", function(x) return x.mkt * x.sold end },
  { "Steigt", function(x) return x.dir >= 4 and x.dir * 1e9 + math.min(1e8, x.mkt * x.sold / 100) end },
  { "Fällt", function(x) return (x.dir == 1 or x.dir == 2) and (3 - x.dir) * 1e9 + math.min(1e8, x.mkt * x.sold / 100) end },
  { "Teuerste", function(x) return x.sold >= 1 and x.mkt end },
}
function BUILD.price()
  local chips, s = {}, PSORT[db.psort or 1] or PSORT[1]
  for i, p in ipairs(PSORT) do chips[i] = { p[1], s == p, function() db.psort = i; list:To(0); refresh() end } end
  add("chips", { items = chips, id = "sort" })
  local t, up, down = {}, 0, 0
  for id, x in pairs(FF.items) do
    if x.dir >= 4 then up = up + 1 elseif x.dir == 1 or x.dir == 2 then down = down + 1 end
    local v = (filter ~= "" and s ~= PSORT[1]) and (s[2](x) or 0) or s[2](x)
    if v and hit(id) then t[#t + 1] = { id = id, x = x, v = v } end
  end
  table.sort(t, function(a, b) if a.v == b.v then return a.id < b.id end return a.v > b.v end)
  for i, e in ipairs(t) do if i > 200 then break end add("card", { d = { key = "k" .. e.id, kind = "price", id = e.id, x = e.x, ask = true } }) end
  if #t == 0 then add("text", { text = "Nichts gefunden. Namen lädt das Spiel beim ersten Suchen kurz nach." }) end
  return count(up) .. " Waren steigen wohl, " .. count(down) .. " fallen wohl", "Prognose für die nächsten 3 Tage."
end
-- Zeile im Verlauf: ein Einkauf oder ein Verkauf
function FACE.log(d)
  local e = d.e
  local when = date(GetServerTime() - e.t < 86400 and "%H:%M" or "%d.%m. %H:%M", e.t)
  if e.k == "B" then
    local left = e.left or 0
    if e.shop then return { sub = when .. " · je " .. G(e.sum / e.n) .. (e.melt and " · Materialien etwa " or " · Händler zahlt ") .. G(e.shop), word = "Gekauft", wc = "gold", wl = e.melt and "zum Entzaubern" or "für den Händler", gain = G(e.sum), gl = "Ausgegeben", fixed = e.n } end
    local state = e.left == nil and "" or left <= 0 and " · verkauft" or left < e.n and " · noch " .. left .. " da" or " · noch alle da"
    return { sub = when .. " · je " .. G(e.sum / e.n) .. (e.plan and " · im AH geplant " .. G(e.plan) or ""), word = "Gekauft", wc = "gold", wl = (state:gsub("^ · ", "")), gain = G(e.sum), gl = "Ausgegeben", fixed = e.n }
  end
  local free = e.own >= e.n
  local profit = e.sum * (e.n - e.own) / e.n - e.cost
  return { sub = when .. " · je " .. G((e.sum + e.fee) / e.n) .. " · Gebühr " .. G(e.fee), word = "Verkauft", wc = "accent", wl = free and "ohne Einkauf" or "", gain = free and G(e.sum) or G(profit), gl = free and "Eingenommen" or profit < 0 and "Verlust" or "Gewinn", bad = profit < 0, fixed = e.n }
end
function MORE.log(d, n)
  local m = plain(d, n)
  m.offers, m.h2, m.t2 = nil, "Dieser Eintrag", {}
  local e = d.e
  m.t2[1] = { e.k == "B" and "Bezahlt" or "Verkauft für", G(e.k == "B" and e.sum or e.sum + e.fee) }
  if e.k == "B" then
    if e.shop then m.t2[2] = { e.melt and "Materialien im Schnitt" or "Händler zahlt", G(e.shop * e.n) }; m.t2[3] = { "Gewinn", G(e.shop * e.n - e.sum) } elseif e.plan then m.t2[2] = { "Geplanter Verkauf", G(e.plan * e.n) }; m.t2[3] = { "Gewinn, wenn es klappt", G(FF.Net(e.plan) * e.n - e.sum) } end
  else m.t2[2] = { "AH-Gebühr", G(e.fee) }; m.t2[3] = { "Einkauf", e.cost > 0 and G(e.cost) or "unbekannt" } end
  return m
end
local MOREPAGE = {}
function BUILD.more()
  local chips = {}
  for _, p in ipairs({ { "log", "Verlauf" }, { "lists", "Einkaufslisten" }, { "news", "Neuigkeiten" }, { "set", "Einstellungen" } }) do chips[#chips + 1] = { p[2], more == p[1], function() more = p[1]; open = nil; list:To(0); refresh() end } end
  add("chips", { items = chips, id = "more" })
  return MOREPAGE[more]()
end
function MOREPAGE.log()
  local r = FF.Report(db.days)
  local stock, open_ = 0, 0
  for _, s in pairs(db.stock) do stock = stock + s[2]; open_ = open_ + 1 end
  local function d(n, t) return { t, db.days == n, function() db.days = n; refresh() end } end
  add("chips", { items = { d(7, "7 Tage"), d(30, "30 Tage"), d(0, "Alles") }, id = "days" })
  add("stats", { stats = { { "Gewinn", G(r.profit), r.profit < 0 and "red" or "accent" }, { "Ausgegeben", G(r.out) }, { "Eingenommen", G(r.inn - r.fee) }, { "Noch nicht verkauft", G(stock), "gold" } }, by = r.days, days = db.days == 7 and 7 or 30 })
  local kind, now, n, sub = FF.logKind, GetServerTime(), 0, nil
  add("head", { text = "Jeder Kauf und Verkauf", sub = "neueste zuerst", id = "log" })
  add("chips", { id = "kind", items = { { "Alles", not kind, function() FF.logKind = nil; refresh() end }, { "Gekauft", kind == "B", function() FF.logKind = "B"; refresh() end }, { "Verkauft", kind == "S", function() FF.logKind = "S"; refresh() end } } })
  for i = #db.book, 1, -1 do
    local e = db.book[i]
    if db.days > 0 and now - e.t > db.days * 86400 or n >= 300 then break end
    if (not kind or e.k == kind) and hit(e.id, e.name) then n = n + 1; add("card", { d = { key = "l" .. i, kind = "log", id = e.id, name = not e.id and e.name or nil, e = e, n = e.n } }) end
  end
  if n == 0 then add("text", { text = "Noch keine Einträge. Käufe stehen sofort hier, Verkäufe, sobald du die Post abholst." }) end
  return "Gewinn " .. (db.days == 0 and "insgesamt " or "in " .. db.days .. " Tagen ") .. G(r.profit)
end
function MOREPAGE.lists()
  for i, l in ipairs(db.lists) do
    if not l.build then
      local n, t = #l.items, {}
      for k, e in ipairs(l.items) do if k <= 4 then t[#t + 1] = e.n .. "x " .. (itemName(e.id) or "…") end end
      add("row", { id = "list" .. i, text = l.name, sub = n == 0 and "leer" or table.concat(t, ", ") .. (n > 4 and " und " .. n - 4 .. " weitere" or ""),
        a = { l.open and "Ausblenden" or "Einkaufen", function() l.open = not l.open or nil; db.cur, db.home = i, i; if l.open then FF.Go("buy") else refresh() end end, l.open and "plain" or "gold" },
        b = { sure == i and "Wirklich löschen?" or "Löschen", function() if sure ~= i then sure = i; C_Timer.After(4, function() if sure == i then sure = nil; draw() end end) else sure = nil; FF.RemoveList(i) end refresh() end } })
    end
  end
  add("field", { id = "new", hint = "Name der neuen Liste", button = "Liste anlegen", go = function(t) t = strtrim(t); db.lists[#db.lists + 1] = { name = t ~= "" and t or "Neue Liste", items = {} }; db.cur, db.home = #db.lists, #db.lists; refresh() end })
  add("field", { id = "import", hint = "Listen-Code einfügen (Strg+V)", button = "Liste übernehmen", go = function(t) local l = FF.ParseList(t); if not l then say("Der Code ist nicht lesbar. Kopiere ihn noch einmal.") return end db.lists[#db.lists + 1] = l; db.cur, db.home = #db.lists, #db.lists; refresh() end })
  return "Einkaufslisten", "„Auf die Liste“ legt Ware in „" .. FF.Home().name .. "“."
end
function MOREPAGE.news()
  local now = GetServerTime()
  local function day(t) return date("%d.%m.", t) end
  local n = 0
  for i, e in ipairs(D.news or {}) do
    if now <= e[2] then
      if n == 0 then add("head", { text = "Patchnotes und Ankündigungen" }) end
      n = n + 1; add("news", { id = "n" .. i, text = e[3], when = day(e[1]), ids = e[4] })
    end
  end
  if #FF.calendar > 0 then add("head", { text = "Feiertage im Spielkalender", id = "cal" }) end
  for i, e in ipairs(FF.calendar) do add("news", { id = "e" .. i, text = e.title, when = e.from <= now and "läuft bis " .. day(e.to) or "in " .. math.ceil((e.from - now) / 86400) .. " Tagen", body = e.text or day(e.from) .. " bis " .. day(e.to), ids = e.ids }) end
  if n + #FF.calendar == 0 then add("text", { text = "Gerade keine Neuigkeiten." }) end
  return "Was sich im Spiel ändert", "Ein Klick auf ein Item sucht es im Auktionshaus."
end
function MOREPAGE.set()
  local function switch(k, text, sub, fn) add("row", { id = k, text = text, sub = sub, on = db[k] and true or false, set = function(v) db[k] = v; if fn then fn(v) end end }) end
  switch("auto", "Mit dem Auktionshaus öffnen", "Aus: Du öffnest es selbst über den Reiter unten am Auktionshaus.")
  switch("autoscan", "Automatisch suchen", "Prüft die besten Waren immer wieder neu, solange dieses Fenster offen ist.", function(v) FF.SetAuto(v) end)
  switch("hotonly", "Nur die 500 besten Waren", "Aus: Danach wird auch das übrige Auktionshaus gelesen, das dauert länger.", function(v) FF.SetLoop(v) end)
  switch("sound", "Ton bei einem Fund", "Spielt einen Ton, sobald etwas Günstiges geprüft ist.")
  switch("risk", "Auch hohes Risiko zeigen", "Grüne Ausrüstung mit Zusatz wie „des Bären“. Die Kauftaste kauft sie nie.")
  local keys, dur, set = {}, {}, {}
  for _, k in ipairs(FF.KEYS) do keys[#keys + 1] = { k[2], db.key == k[1], function() db.key = k[1]; FF.SetKey(); refresh() end } end
  for i, h in ipairs(FF.HOURS) do dur[i] = { h .. " Stunden", db.dur == i, function() db.dur = i; refresh() end } end
  for _, s in ipairs(SETS) do set[#set + 1] = { SETNAME[s], db.set == s, function() db.manual = true; db.set = s; FF.Load(s .. "-" .. faction); slots, done = {}, {}; refresh() end } end
  add("chips", { label = "Kauftaste", items = keys, id = "key" }); add("chips", { label = "Laufzeit beim Einstellen", items = dur, id = "dur" }); add("chips", { label = "Art deines Realms", items = set, id = "realm" })
  return "Einstellungen", "Version " .. (C_AddOns and C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata("FlipFinder", "Version") or "4")
end

-- ---------- Kopf, Leiste, Aufbau ----------
local nav = {}
for i, p in ipairs({ { "buy", "Kaufen", "i_cart.tga" }, { "make", "Herstellen", "i_flask.tga" }, { "sell", "Verkaufen", "i_tag.tga" }, { "price", "Preise", "i_trend.tga" }, { "more", "Mehr", "i_more.tga" } }) do
  local b = CreateFrame("Button", nil, side); b:SetSize(NAV, 74); b:SetPoint("TOPLEFT", 0, -10 - (i - 1) * 74)
  b.icon, b.label = K.Image(b, p[3], 26, "faint"), K.Text(b, 12, "faint", true); b.icon:SetPoint("TOP", 0, -12); b.label:SetPoint("TOP", 0, -43)
  b.page = p[1]
  function b.paint(on) local c = page == b.page and "accent" or on and "text" or "faint"; K.Tint(b.icon, c); b.label:Color(c) end
  b:SetScript("OnEnter", function() b.paint(true) end); b:SetScript("OnLeave", function() b.paint() end); b:SetScript("OnClick", function() FF.Go(p[1]) end)
  b.label:SetText(p[2]); nav[i] = b
end
function FF.Go(p)
  cancelQuote(); page, open = p, nil
  if FF.find then FF.EndSearch() end
  if search:Value() ~= "" then search.box:SetText("") end
  list:To(0); refresh()
end
local head, hint = "", nil
function FF.Head()
  status:SetText(head); credit:SetText("Data by Umbral Market, " .. date(GetServerTime() - FF.Stand() > 86400 and "%d.%m. %H:%M" or "%H:%M", FF.Stand()) .. " Uhr")
  K.Tint(dot, scan and "gold" or "accent")
  for _, b in ipairs(nav) do b.paint() end
  if FF.flash and GetTime() - FF.flashAt < 7 then return end
  foot:Color("faint"); foot:SetText(page == "buy" and FF.ScanText() or hint or "Klick auf ein Item zeigt die Einzelheiten.")
end
refresh = function()
  if not db or not f:IsShown() then return end
  if not det then makeDetail() end
  filter = search:Value():lower()
  ents = {}; FF.next = page == "buy" and FF.next or nil
  head, hint = BUILD[page]()
  -- ein laufender Kauf behält seine Karte, auch wenn sie gerade nicht mehr dazugehört
  if stage then
    local seen
    for _, e in ipairs(ents) do if e.d and e.d.key == stage.d.key then seen = true end end
    if not seen then table.insert(ents, 1, { t = "card", d = stage.d }) end
  end
  if open then local seen; for _, e in ipairs(ents) do if e.d and e.d.key == open then seen = true end end if not seen then open = nil end end
  FF.Head(); paint(det.price.box.HasFocus and det.price.box:HasFocus())
end
search:OnChange(function()
  if FF.find and search:Value() ~= FF.find.q then FF.EndSearch() end
  list.offset = 0; refresh()
end)
search.box:SetScript("OnEnterPressed", function(e) e:ClearFocus(); if atAH and search:Value() ~= "" and page == "buy" then FF.Search() end end)

-- ---------- Kauftaste ----------
-- Ein Druck kauft den nächsten geprüften Fund oder drückt den Knopf der aufgeklappten Karte. Ohne Tastendruck kauft das Addon nichts.
FF.KEYS = { { "SPACE", "Leertaste" }, { "F", "F" }, { "", "aus" } }
function FF.KeyName() if db.key == "" then return nil end for _, k in ipairs(FF.KEYS) do if k[1] == db.key then return k[2] end end end
function FF.Target()
  if open then for _, e in ipairs(ents) do if e.d and e.d.key == open then return e.d end end end
  return page == "buy" and not FF.find and FF.next or nil
end
local function press(name, fn)
  local b = CreateFrame("Button", name, f); b:SetSize(1, 1); b:SetPoint("BOTTOMLEFT", 0, 0)
  b:SetScript("OnClick", function() if not atAH or FF.keyAt and GetTime() - FF.keyAt < 0.4 then return end FF.keyAt = GetTime(); fn() end)
end
press("FlipFinderKey", function()
  if stage then
    -- teurer als angezeigt oder eine Warnung des Spiels: das soll nicht aus Versehen durchgehen
    if stage.ask and stage.total <= stage.max then FF.Confirm() elseif stage.ask or stage.post and not stage.wait then say("Bitte sieh dir das an und bestätige mit der Maus.") end
    return
  end
  local d = FF.Target()
  if not d then if page == "buy" then FF.flash, FF.flashAt = "x", GetTime(); foot:SetText("Noch kein geprüfter Fund. Market Goblin sucht weiter."); foot:Color("amber"); C_Timer.After(3, function() if FF.flash == "x" then FF.flash = nil; draw() end end) end return end
  local o = FACE[d.kind](d, amount(d))
  if o.warn then say("Bitte sieh dir das an und klicke mit der Maus.") return end
  if o.go and not o.off and (o.style or "gold") == "gold" then o.go() end
end)
press("FlipFinderSkip", function()
  if stage then return end
  local d = FF.Target()
  if not d then return end
  if d.buy then done[d.key] = GetTime() end
  open = nil; refresh()
end)
function FF.SetKey()
  if not db or InCombatLockdown() then return end
  ClearOverrideBindings(f)
  if atAH and f:IsShown() and db.key ~= "" then SetOverrideBindingClick(f, true, db.key, "FlipFinderKey"); SetOverrideBindingClick(f, true, "TAB", "FlipFinderSkip") end
end

-- ---------- Suchen und laufend scannen ----------
-- Zwei Arten: Der schnelle Blick fragt nur Waren ab, bei denen Gewinn möglich ist, 100 auf einmal (mehr erlaubt das Spiel nicht).
-- Der ganze Bestand kommt höchstens alle 20 Minuten dran, eine Warengruppe nach der anderen, dazwischen wieder der schnelle Blick.
local GROUPS, ONCE, QUICK = { 7, 0, 5, 15, 9, 1, 12, 13, 3, 6, 11, 16, 4, 2 }, 100, 500
-- die aussichtsreichsten Waren zuerst: wie nah der letzte Preis an dem liegt, ab dem sich ein Kauf lohnt
function FF.Hot()
  local all, t, fest = {}, {}, FF.Fest and FF.Fest() or {}
  local top, topRow = FF.Limits()
  for id, x in pairs(FF.items) do
    if x.minp and x.minp > 0 then
      local score = top[id] and x.minp / top[id] or 99
      if db.own and db.merchant[id] then score = math.min(score, x.minp / db.merchant[id]) end
      if fest[id] then score = math.min(score, 1) end
      if score < 2.5 then all[#all + 1] = { id = id, score = score } end
    end
  end
  -- Ausrüstung mit Zusatz, die der letzte ganze Durchgang gesehen hat
  for k, v in pairs(FF.scanned or {}) do
    local score = topRow[k] and v.minp / topRow[k] or 99
    if score < 1.5 then all[#all + 1] = { id = v.key.itemID, key = v.key, v = k, score = score } end
  end
  table.sort(all, function(a, b) if a.score == b.score then if a.id == b.id then return (a.v or "") < (b.v or "") end return a.id < b.id end return a.score < b.score end)
  -- höchstens 200 Plätze für das, was schon billig genug ist; der Rest gehört Waren, die kurz davor stehen
  local cheap, rest = 0, {}
  for _, e in ipairs(all) do
    if e.score <= 1 then cheap = cheap + 1 end
    if e.score > 1 or cheap <= 200 then
      if #t < QUICK - 100 then
        e.key = e.key or FF.KeyOf(e.id)
        if e.key then t[#t + 1] = e end
      else rest[#rest + 1] = e end
    end
  end
  -- die letzten 100 Plätze wechseln jede Runde, so kommen nach und nach alle anderen aussichtsreichen Waren dran
  local from = #rest > 100 and (FF.round or 0) * 100 % #rest or 0
  for i = 1, math.min(100, #rest) do
    local e = rest[(from + i - 1) % #rest + 1]
    e.key = e.key or FF.KeyOf(e.id)
    if e.key then t[#t + 1] = e end
  end
  return t
end
-- schickt die nächste Abfrage des schnellen Blicks ab
local function askHot()
  local keys, from = {}, (scan.part - 1) * ONCE
  for i = from + 1, math.min(#scan.hot, from + ONCE) do keys[#keys + 1] = scan.hot[i].key end
  scan.at = GetTime(); scan.p, scan.q, scan.v = {}, {}, {}
  AH.SearchForItemKeys(keys, { { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false } })
end
local lastQuick
local function fullDue()
  if db.hotonly then return false end -- Schalter: nur die aussichtsreichsten Waren, ohne Pause im Kreis
  if FF.full then return true end
  local s = db.scans[db.set .. "-" .. faction]
  return FF.scanned == nil or not s or GetServerTime() - s.ts > 1200
end
local function startScan(now)
  if not atAH or atNeutral or scan or FF.find then return end
  local hot = AH.SearchForItemKeys and (now == true or not lastQuick or GetTime() - lastQuick > 30 or not fullDue()) and FF.Hot() or {}
  FF.pause = nil
  if #hot == 0 and db.hotonly then return end
  if #hot > 0 then
    -- die besten 100 kommen zwischen den anderen immer wieder dran, dort tauchen die meisten Funde auf
    local total = #hot
    if total > 2 * ONCE then
      local t = {}
      for part = 2, math.ceil(total / ONCE) do
        for i = 1, ONCE do t[#t + 1] = hot[i] end
        for i = (part - 1) * ONCE + 1, math.min(total, part * ONCE) do t[#t + 1] = hot[i] end
      end
      hot = t
    end
    scan = { hot = hot, total = total, begun = GetTime(), part = 1, p = {}, q = {}, n = 0, v = {}, at = GetTime() }
    send(function() if scan and scan.hot then askHot() end end)
  else
    lastQuick = lastQuick or GetTime()
    FF.full = FF.full or { part = 1, p = {}, q = {}, v = {} }
    scan = { p = {}, q = {}, v = {}, n = 0, at = GetTime() }
    send(function()
      if not scan or scan.hot then return end
      scan.at = GetTime(); ownQuery = true
      AH.SendBrowseQuery({ searchString = "", sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false } }, filters = {}, itemClassFilters = { { classID = GROUPS[FF.full.part] } } })
      ownQuery = false
    end)
  end
  FF.Head()
end
-- alles anhalten, auch einen angefangenen Durchgang
function FF.Halt() scan, FF.full, FF.pause, FF.loopId = nil, nil, nil, (FF.loopId or 0) + 1 end
-- Schalter auf der Kaufen-Seite: nur wenn er an ist, sucht Market Goblin von selbst
function FF.SetAuto(v)
  db.autoscan = v
  if v then if atAH then FF.LoopScan(0.1) end else FF.Halt(); FF.asked = nil end
  refresh()
end
-- nur die aussichtsreichsten Waren; aus = danach folgt das ganze Auktionshaus
function FF.SetLoop(v)
  db.hotonly = v
  if v then
    FF.full = nil
    if scan and not scan.hot then scan, FF.pause = nil, nil end
  end
  if atAH and db.autoscan then FF.LoopScan(1) end
  refresh()
end
function FF.StopScan() scan = nil; if db.autoscan and atAH then FF.LoopScan() end end
function FF.ScanText()
  if not atAH then return "Im Auktionshaus sucht Market Goblin laufend nach neuen Angeboten." end
  if atNeutral then return "" end
  if scan and scan.hot then return (db.hotonly and "Runde " .. (FF.round or 0) + 1 .. (FF.took and " (letzte " .. math.ceil(FF.took) .. " s)" or "") .. ": prüft die " or "Prüft die ") .. scan.total .. " aussichtsreichsten Waren … " .. scan.part .. " von " .. math.ceil(#scan.hot / ONCE) end
  if #FF.queue > 0 and active() then return "Prüft noch " .. #FF.queue .. (#FF.queue == 1 and " Fund …" or " Funde …") end
  if FF.full then return "Die aussichtsreichsten Waren sind geprüft. Im Hintergrund folgt der Rest: " .. FF.full.part .. " von " .. #GROUPS end
  if db.autoscan and db.hotonly then return "Runde " .. (FF.round or 0) .. " fertig, gleich beginnt die nächste." end
  return db.autoscan and "Sucht laufend nach günstigen Angeboten." or "Die automatische Suche ist aus. Der Kreispfeil oben sucht einmal."
end
-- Nächste Seite oder nächste 100 Waren holen. Ein Kauf geht vor, der Scan wartet so lange.
function FF.MorePages(ready)
  if not scan or not atAH then return end
  scan.at = GetTime()
  local s = scan
  local function again() if scan == s then FF.MorePages() end end
  if stage and (FF.held or 0) < 50 then FF.held = (FF.held or 0) + 1; C_Timer.After(0.2, again) return end
  FF.held = 0
  -- Funde prüfen geht vor, erst danach steht die richtige Menge da. Der Scan wartet dafür nur kurz
  if page == "buy" and #FF.queue > 0 and f:IsShown() and (scan.rest or 0) < (not scan.hot and 75 or rushed(FF.queue[1]) and 20 or 5) then
    scan.rest = (scan.rest or 0) + 1; FF.pause = true; FF.Probe()
    C_Timer.After(0.2, again) return
  end
  FF.pause = nil
  if not ready and not AH.IsThrottledMessageSystemReady() then scan.more = true
  elseif scan.hot then askHot() else AH.RequestMoreBrowseResults() end
end
-- 20 Sekunden nach dem letzten schnellen Blick kommt der nächste, solange das Fenster offen ist. Erst werden die Funde geprüft.
function FF.LoopScan(wait)
  FF.loopId = (FF.loopId or 0) + 1
  local id = FF.loopId
  C_Timer.After(wait or 20, function()
    if id ~= FF.loopId or not atAH or not (db.autoscan or fullDue()) then return end
    -- keine Antwort vom Spiel: nicht ewig warten
    if scan and not stage and GetTime() - scan.at > 20 then
      FF.pause = nil
      if scan.hot then scan = nil; lastQuick = GetTime() else FF.GroupDone() end
    end
    local held = #FF.queue > 0 and (not db.hotonly or rushed(FF.queue[1])) and (FF.waited or 0) < 16
    if scan or stage or FF.find or not f:IsShown() or held then FF.waited = (FF.waited or 0) + (held and 1 or 0); FF.LoopScan(0.5) else FF.waited = 0; startScan(); FF.LoopScan(21) end
  end)
end
-- Grüne mit Zusatz aus dem Scan. Erst grob über den Verkaufsschnitt aussieben, dann in kleinen Schritten die Namen auflösen.
function FF.FindGreens(found)
  local todo, out, i, round, again = {}, {}, 0, 1, {}
  for _, r in pairs(found) do
    local s = FF.Sales(r.key.itemID)
    if s and s[1] >= 1 and FF.Net(s[2]) - r.minp >= 300 then todo[#todo + 1] = r end
  end
  FF.greenRun = (FF.greenRun or 0) + 1
  local run = FF.greenRun
  local function step()
    if run ~= FF.greenRun or not atAH then return end
    for _ = 1, 8 do
      i = i + 1
      local r = todo[i]
      if not r then break end
      local info = AH.GetItemKeyInfo(r.key)
      local v, known
      if info and info.itemName then v, known = FF.Variant(r.key.itemID, "item:" .. r.key.itemID .. ":" .. r.key.itemSuffix, info.itemName) end
      if known then
        v.minp, v.qty, v.target = r.minp, r.qty, v.safe
        local o = FF.depth["fg" .. r.key.itemID .. ":" .. (r.key.itemLevel or 0) .. ":" .. r.key.itemSuffix]
        if o and o.nextAt and o.seen == r.minp and GetTime() - o.nextAt < 900 then v.next, v.nextAt, v.seen, v.minp = o.next, o.nextAt, o.seen, o.minp end
        out[#out + 1] = { id = r.key.itemID, key = r.key, x = v, name = info.itemName, icon = info.iconFileID }
      else again[#again + 1] = r end
    end
    if i < #todo then C_Timer.After(0.05, step) return end
    if #again > 0 and round < 4 then todo, again, i, round = again, {}, 0, round + 1; C_Timer.After(1, step) return end
    FF.greens = out
    if page == "buy" and not stage then refresh() end
  end
  step()
end
local function scanStep(results)
  for _, r in ipairs(results or {}) do
    local id = r.itemKey.itemID
    if r.minPrice and r.minPrice > 0 and r.totalQuantity > 0 then
      if r.itemKey.itemSuffix == 0 then
        if not scan.p[id] then scan.n = scan.n + 1 end
        scan.q[id] = (scan.q[id] or 0) + r.totalQuantity
        if r.minPrice < (scan.p[id] or math.huge) then scan.p[id] = r.minPrice; FF.keys[id] = r.itemKey end
      else scan.v[id .. ":" .. (r.itemKey.itemLevel or 0) .. ":" .. r.itemKey.itemSuffix] = { key = r.itemKey, minp = r.minPrice, qty = r.totalQuantity } end
    end
  end
  if scan.hot then
    local s, hits = scan, 0
    if not AH.HasFullBrowseResults() and (s.pages or 0) < 5 then
      s.pages = (s.pages or 0) + 1; s.at = GetTime()
      if AH.IsThrottledMessageSystemReady() then AH.RequestMoreBrowseResults() else C_Timer.After(0.3, function() if scan == s and atAH then AH.RequestMoreBrowseResults() end end) end
      return
    end
    s.pages = 0
    local from = (s.part - 1) * ONCE
    local to = math.min(#s.hot, from + ONCE)
    for i = from + 1, to do local h = s.hot[i]; if h.v and s.v[h.v] or not h.v and s.p[h.id] then hits = hits + 1 end end
    -- beim ersten Mal kennt das Spiel manche Waren noch nicht und meldet sie als nicht verfügbar: einmal wiederholen
    if hits * 2 < to - from and not s.twice then s.twice = true; C_Timer.After(0.5, function() if scan == s then FF.MorePages() end end) return end
    for i = from + 1, to do
      local id, k = s.hot[i].id, s.hot[i].v
      local x, p = FF.items[id], s.p[id]
      if k then
        if FF.scanned and (s.v[k] or hits * 2 >= to - from) then FF.scanned[k] = s.v[k] end
        if s.v[k] then FF.Seen({ "vg" .. k, "eg" .. k, "fg" .. k }, s.v[k].minp, s.v[k].qty) end
      elseif p then
        local cap = FF.Limits()[id] or 0
        if p <= cap and (x.none or x.minp ~= p) and (FF.round or 0) > 0 then FF.rush[id] = GetTime() end
        x.none, x.qty, FF.low[id] = nil, s.q[id], p
        FF.Seen({ "f" .. id, "v" .. id, "e" .. id, "t" .. id, "h" .. id }, p, s.q[id])
      elseif hits * 2 >= to - from then x.none = true end
    end
    FF.Merge(FF.items, s.p, GetTime()); FF.rev = (FF.rev or 0) + 1
    if to < #s.hot then s.part, s.twice = s.part + 1, nil else scan, lastQuick, FF.round, FF.took = nil, GetTime(), (FF.round or 0) + 1, GetTime() - s.begun end
    if stage then draw() else refresh() end
    if scan then FF.MorePages() else FF.LoopScan(fullDue() and 1 or db.hotonly and 0.3 or 20) end
    return
  end
  if not AH.HasFullBrowseResults() then FF.Head(); FF.MorePages() return end
  FF.GroupDone()
end
-- Eine Warengruppe ist gelesen (oder kam nicht an); nach der letzten wird alles übernommen
function FF.GroupDone()
  local s, t, g = FF.full, {}, scan
  scan = nil
  if not s then return end
  for _, k in ipairs({ "p", "q", "v" }) do for a, b in pairs(g[k]) do s[k][a] = b end end
  if s.part < #GROUPS then s.part = s.part + 1; FF.Head(); FF.LoopScan(1) return end
  FF.full = nil
  for id, p in pairs(s.p) do t[#t + 1] = id .. ":" .. p; FF.low[id] = p end
  db.scans[db.set .. "-" .. faction] = { ts = GetServerTime(), data = table.concat(t, ";") }
  FF.Merge(FF.items, s.p, GetTime())
  for id, x in pairs(FF.items) do x.qty = s.q[id] or 0; x.none = not s.p[id] or nil end
  FF.rev = (FF.rev or 0) + 1
  FF.scanned = s.v; FF.FindGreens(s.v)
  if db.autoscan then FF.LoopScan() end
  if stage then draw() else refresh() end
end
function FF.Search(name)
  local q = name or search:Value()
  if not q or q == "" then return end
  if not atAH then say("Öffne zuerst das Auktionshaus.") return end
  cancelQuote(); FF.StopScan(); page, open = "buy", nil
  FF.find = { q = q, rows = {}, busy = true }
  if name then search.box:SetText(q) end
  search.box:ClearFocus(); list:To(0)
  send(function() ownQuery = true; AH.SendBrowseQuery({ searchString = q, sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }, filters = {}, itemClassFilters = {} }); ownQuery = false end)
  refresh()
end
function FF.Found(results, new)
  local s = FF.find
  if new then s.rows = {} end
  for _, r in ipairs(results or {}) do if r.minPrice and r.minPrice > 0 and r.totalQuantity > 0 then s.rows[#s.rows + 1] = r end end
  s.busy = not AH.HasFullBrowseResults() and #s.rows < 500
  if s.busy then if AH.IsThrottledMessageSystemReady() then AH.RequestMoreBrowseResults() else s.more = true end end
  if not stage then refresh() end
end
function FF.EndSearch() if FF.find then cancelQuote(); FF.find = nil; open = nil; list:To(0) end end
-- Link in den Neuigkeiten: sucht das Item hier im Fenster
function FF.SearchAH(id)
  local name = itemName(id)
  if not atAH then say("Öffne zuerst das Auktionshaus, dann sucht ein Klick das Item.") return end
  if not name then say("Der Name wird noch geladen. Klicke gleich noch einmal.") return end
  FF.Search(name)
end
-- Sucht der Spieler auf Blizzards Seite, gehören die Ergebnisse nicht mehr zum Scan
local function foreign()
  if ownQuery then return end
  if FF.find then FF.find.busy = false end
  if scan then scan = nil; FF.Head(); if db.autoscan then FF.LoopScan(120) end end
end
hooksecurefunc(AH, "SendBrowseQuery", foreign); hooksecurefunc(AH, "SearchForFavorites", foreign)

-- ---------- Reiter im Auktionshaus ----------
-- Das Fenster liegt über dem von Blizzard, dessen Reiter bleiben unten sichtbar
local function lookSelected()
  if not ahTab then return end
  if not embedded then PanelTemplates_DeselectTab(ahTab); PanelTemplates_UpdateTabs(AuctionHouseFrame) return end
  for _, k in ipairs({ "BuyTab", "SellTab", "AuctionsTab" }) do if AuctionHouseFrame[k] then PanelTemplates_DeselectTab(AuctionHouseFrame[k]) end end
  PanelTemplates_SelectTab(ahTab)
end
local function embed()
  if f:IsShown() then f:Hide() end
  embedded = true; f:Show(); lookSelected()
end
-- Der Reiter steht rechts neben allen Reitern, auch denen anderer Addons. Mit der Maus gezogen bleibt er, wo der Spieler ihn hinlegt.
local dragging
local function placeTab()
  if not ahTab or dragging then return end
  local last = AuctionHouseFrame.AuctionsTab
  local s = last:GetEffectiveScale()
  local left, right, top, bottom = last:GetLeft(), last:GetRight(), last:GetTop(), last:GetBottom()
  if not left or not right then return end
  local offset = -15
  if db.tabX then offset = db.tabX else
    local far = right
    local function look(p, depth)
      for _, c in ipairs({ p:GetChildren() }) do
        if c ~= ahTab and not (c.IsForbidden and c:IsForbidden()) and c:IsVisible() then
          local l, rr, t, b = c:GetLeft(), c:GetRight(), c:GetTop(), c:GetBottom()
          if l and rr and t and b and c:IsObjectType("Button") then
            local k = c:GetEffectiveScale() / s
            l, rr, t, b = l * k, rr * k, t * k, b * k
            if c ~= last and l > left + 5 and rr > far and rr - l < 300 and t - b < 60 and t > bottom + 4 and b < top - 4 then far = rr; offset = far - right + 2 end
          elseif depth > 0 then look(c, depth - 1) end
        end
      end
    end
    look(AuctionHouseFrame, 2)
  end
  ahTab:ClearAllPoints(); ahTab:SetPoint("LEFT", last, "RIGHT", offset, 0)
end
local function addTab()
  local a = AuctionHouseFrame
  if ahTab or not a or not a.AuctionsTab then return ahTab ~= nil end
  local holder = CreateFrame("Frame", nil, a); holder:SetAllPoints()
  local b = CreateFrame("Button", nil, holder, "AuctionHouseFrameTabTemplate"); ahTab = b
  b:SetText("Market Goblin"); b:SetPoint("LEFT", a.AuctionsTab, "RIGHT", -15, 0)
  b:Hide(); b:Show(); PanelTemplates_DeselectTab(b)
  b:SetScript("OnClick", embed)
  b:RegisterForDrag("LeftButton")
  b:SetScript("OnDragStart", function(self)
    local start, from = GetCursorPosition(), self:GetLeft() - a.AuctionsTab:GetRight()
    dragging = true
    self:SetScript("OnUpdate", function()
      db.tabX = from + (GetCursorPosition() - start) / self:GetEffectiveScale()
      self:ClearAllPoints(); self:SetPoint("LEFT", a.AuctionsTab, "RIGHT", db.tabX, 0)
    end)
  end)
  local function drop(self) dragging = nil; self:SetScript("OnUpdate", nil) end
  b:SetScript("OnDragStop", drop); b:HookScript("OnHide", drop)
  for _, k in ipairs({ "BuyTab", "SellTab", "AuctionsTab" }) do if a[k] then a[k]:HookScript("OnClick", function() if embedded then f:Hide() end end) end end
  -- Rechtsklick auf Ware in der Tasche öffnet Blizzards Verkaufsseite
  hooksecurefunc(a, "SetDisplayMode", function(_, mode)
    if not embedded then return end
    local m = AuctionHouseFrameDisplayMode
    if m and (mode == m.ItemSell or mode == m.CommoditiesSell) then f:Hide() else lookSelected() end
  end)
  return true
end
-- Öffnen von außen: Berufsfenster, Chatbefehl
function FF.Toggle(p)
  if p then page, open = p, nil; if f:IsShown() then refresh() return true end if not atAH then FF.stay = true return false end end
  if f:IsShown() then f:Hide() elseif atAH and ahTab then embed() else f:Show() end
  return true
end
function FF.Refresh() if not stage then refresh() end end
function FF.Cancel() cancelQuote() end
f:SetScript("OnShow", function()
  f:ClearAllPoints()
  if embedded then
    local a = AuctionHouseFrame
    local w, h = a:GetWidth(), a:GetHeight()
    local rel = a:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local s = math.max((w + 20) / W, (h + 18) / 556) * rel
    f:SetScale(s); f:SetPoint("BOTTOM", a, "BOTTOM", 0, -3 * rel / s)
  else
    f:SetScale(math.min(1, UIParent:GetWidth() / 860, UIParent:GetHeight() / 600))
    if db.pos then f:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4]) else f:SetPoint("CENTER", 0, 0) end
  end
  FF.SetKey(); refresh()
  if atAH and db.autoscan then FF.LoopScan(0.3) end
end)
f:SetScript("OnHide", function()
  if scan then scan = nil end -- auf Blizzards Seiten läuft nichts im Hintergrund
  FF.loopId = (FF.loopId or 0) + 1
  FF.SetKey(); cancelQuote(); open = nil
  if embedded and not f:IsShown() then embedded = false; lookSelected() end
end)
round("i_x.tga", -16, "Schließen", function() local all = embedded; f:Hide(); if all and AH.CloseAuctionHouse then AH.CloseAuctionHouse() end end)
-- unterwegs liegen die neuen Preise des Updaters bereit, das Spiel liest sie nur beim Neuladen der Oberfläche
round("i_reload.tga", -54, function() return atAH and "Jetzt neu suchen" or "Neue Preise laden" end, function()
  if not atAH then ReloadUI() return end
  done, skipped = {}, {}; for _, s in pairs(slots) do s.tried = nil end
  if FF.find then FF.Search(FF.find.q) return end
  if scan and not scan.hot then scan = nil end -- der schnelle Blick geht vor, die Warengruppe kommt danach noch einmal
  FF.asked = GetTime(); startScan(true); FF.QueryOwned(); refresh()
end)

-- ---------- Ereignisse ----------
local function detect()
  local function rule(n) local g = Enum.GameRule and Enum.GameRule[n]; return g and C_GameRules and C_GameRules.IsGameRuleActive(g) end
  local pvp, rp = rule("PvPRuleset"), rule("RPRuleset")
  return rp and (pvp and "E" or "D") or (pvp and "A" or "B")
end
local E = {}
function E.PLAYER_LOGIN()
  db = FF.Init()
  faction = UnitFactionGroup("player") == "Horde" and "horde" or "alliance"
  if not db.manual or not SETNAME[db.set] then db.set = detect() end
  FF.Load(db.set .. "-" .. faction)
  if GetCurrentRegion and GetCurrentRegion() ~= 3 then say("Die mitgelieferten Preise gelten nur für EU-Server.") end
  if GetServerTime() - D.ts > 172800 then say("Die Preise sind älter als zwei Tage. Prüfe, ob der Updater auf deinem PC läuft.") end
  if C_Calendar and C_Calendar.OpenCalendar then C_Timer.After(5, function() C_Calendar.OpenCalendar() end) end
end
function E.CALENDAR_UPDATE_EVENT_LIST() E.CALENDAR_UPDATE_EVENT_LIST = function() end; C_Timer.After(1, function() FF.ReadCalendar(); FF.Refresh() end) end
function E.AUCTION_HOUSE_SHOW()
  atAH = true; local g = UnitFactionGroup("npc"); atNeutral = g ~= "Alliance" and g ~= "Horde"
  -- wer gerade Zutaten zum Kaufen vorgemerkt hat, will das Fenster auf jeden Fall sehen
  local show = db.auto or FF.stay or f:IsShown()
  if not f:IsShown() then page, open = "buy", nil end
  FF.stay = nil; FF.SetKey()
  -- Blizzards Fenster wird erst beim ersten Öffnen geladen, deshalb kurz warten
  local tries = 0
  local function try()
    if not atAH then return end
    if addTab() then if show then embed() end return end
    tries = tries + 1
    if tries < 20 then C_Timer.After(0.1, try) elseif show and not f:IsShown() then f:Show() end
  end
  C_Timer.After(0, try)
  -- andere Addons legen ihre Reiter teils erst etwas später an
  for _, t in ipairs({ 0.1, 0.5, 1.5, 3 }) do C_Timer.After(t, function() if atAH then placeTab() end end) end
  FF.QueryOwned()
  if not atNeutral then FF.keepId = (FF.keepId or 0) + 1; FF.KeepLoop(FF.keepId) end
end
function E.PLAYER_REGEN_ENABLED() FF.SetKey() end
function E.AUCTION_HOUSE_CLOSED()
  atAH = false; FF.queue, FF.probe, FF.depth, asked = {}, nil, {}, {}
  FF.greens, FF.scanned, FF.find, FF.next, FF.rang, FF.loopId = nil, nil, nil, nil, nil, (FF.loopId or 0) + 1
  FF.ahead, FF.keepId = nil, (FF.keepId or 0) + 1
  pending, scan, stage, FF.full, FF.pause, lastQuick, FF.round = nil, nil, nil, nil, nil, nil, nil
  for _, s in pairs(slots) do s.L, s.busy, s.tried, s.want = nil, nil, nil, nil end -- beim nächsten Besuch steht wieder die volle Menge da
  f:Hide()
end
function E.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED() if scan then scanStep(AH.GetBrowseResults()) elseif FF.find and FF.find.busy then FF.Found(AH.GetBrowseResults(), true) end end
function E.AUCTION_HOUSE_BROWSE_RESULTS_ADDED(r) if scan then scanStep(r) elseif FF.find and FF.find.busy then FF.Found(r) end end
function E.AUCTION_HOUSE_BROWSE_FAILURE()
  if scan then scan = nil; FF.Head(); if db.autoscan then FF.LoopScan(30) end
  elseif FF.find then FF.find.busy = false; refresh() end
end
function E.AUCTION_HOUSE_THROTTLED_SYSTEM_READY()
  if pending then local fn = pending; pending = nil; fn()
  elseif FF.find and FF.find.more then FF.find.more = nil; AH.RequestMoreBrowseResults()
  elseif scan and scan.more then scan.more = nil; FF.MorePages(true) end
end
function E.OWNED_AUCTIONS_UPDATED()
  owned = {}
  for i = 1, AH.GetNumOwnedAuctions() do
    local o = AH.GetOwnedAuctionInfo(i)
    if o and o.status == Enum.AuctionStatus.Active and o.buyoutAmount then
      local id, name = o.itemKey.itemID, o.itemLink and o.itemLink:match("%[(.-)%]") or itemName(o.itemKey.itemID)
      if name then db.names[name] = id end
      owned[#owned + 1] = { key = "o" .. o.auctionID, auction = o.auctionID, id = id, name = name, n = o.quantity, price = o.buyoutAmount, plain = (o.itemKey.itemSuffix or 0) == 0, itemKey = o.itemKey, link = o.itemLink }
    end
  end
  if page == "sell" and not stage then refresh() end
end
function E.AUCTION_CANCELED() FF.QueryOwned() end
function E.COMMODITY_SEARCH_RESULTS_UPDATED(id) FF.Results(true, id) end
E.COMMODITY_SEARCH_RESULTS_ADDED = E.COMMODITY_SEARCH_RESULTS_UPDATED
function E.ITEM_SEARCH_RESULTS_ADDED(key) FF.Results(false, key.itemID, key) end
function E.ITEM_SEARCH_RESULTS_UPDATED(key) FF.Results(false, key.itemID, key) end
function E.ITEM_KEY_ITEM_INFO_RECEIVED()
  if page ~= "buy" or FF.nameWait then return end
  FF.nameWait = true; C_Timer.After(0.4, function() FF.nameWait = nil; if FF.find and not stage then refresh() else draw() end end)
end
function E.COMMODITY_PRICE_UPDATED(_, total)
  if not stage or not stage.quote or stage.sent then return end
  stage.total = total
  if total <= stage.max and not db.twoClicks then FF.Confirm() return end
  -- jemand war schneller, und der Rest lohnt sich nicht mehr: nicht erst nachfragen, sondern gleich weiter
  local d = stage.d
  local top = d.kind == "vendor" and d.price - FF.MIN or d.kind == "ench" and d.max or d.kind == "flip" and d.fl and d.fl.max or d.kind == "fest" and d.c.max
  if top and total > stage.max and total > top * stage.n then
    cancelQuote(); say("Jemand war schneller, der Rest von " .. nameOf(d) .. " ist zu teuer." .. FF.Waited(d)); slot(d).L = nil; query(d); refresh()
  else stage.ask = true; draw() end
end
local function failed(t) if stage and stage.quote then local d = stage.d; stage = nil; say(t .. FF.Waited(d)); slot(d).L = nil; query(d); refresh() end end
function E.COMMODITY_PRICE_UNAVAILABLE() failed("Dieses Angebot ist weg. Der Preis wird neu geladen.") end
function E.COMMODITY_PURCHASE_FAILED() failed("Der Kauf hat nicht geklappt. Der Preis wird neu geladen.") end
function E.COMMODITY_PURCHASE_SUCCEEDED() if stage and stage.quote then bought() end end
function E.AUCTION_HOUSE_PURCHASE_COMPLETED(id) FF.BatchDone(id) end
function E.AUCTION_HOUSE_AUCTION_CREATED()
  FF.QueryOwned()
  if not stage or not stage.post then return end
  local d = stage.d
  stage = nil; say(nameOf(d) .. " eingestellt."); openNext(d.key); slots[d.key] = nil
  C_Timer.After(0.3, FF.Refresh)
end
function E.AUCTION_HOUSE_SHOW_ERROR()
  local s = stage
  if not s then return end
  s.errs = (s.errs or 0) + 1
  if s.batch then C_Timer.After(s.errs >= s.left and 0.1 or 1.5, function() if stage == s then FF.EndBatch() end end) return end
  stage = nil
  if not s.post then slot(s.d).L = nil; query(s.d) end
  refresh()
end
-- Sollte das Spiel die Bestätigung ohne Klick verbieten, fragt das Addon ab dann immer nach
local function blocked(addon)
  if addon ~= "FlipFinder" or not stage then return end
  if stage.batch and not db.single then db.single = true; say("Das Spiel erlaubt bei solcher Ware nur ein Stück je Klick.")
  elseif stage.sent then db.twoClicks = true; stage.sent, stage.ask = nil, true; say("Das Spiel verlangt einen zweiten Druck zum Bestätigen."); draw() end
end
E.ADDON_ACTION_BLOCKED, E.ADDON_ACTION_FORBIDDEN = blocked, blocked
local bagWait
function E.BAG_UPDATE_DELAYED()
  if bagWait or not f:IsShown() or page ~= "sell" and page ~= "buy" then return end
  bagWait = true; C_Timer.After(0.3, function() bagWait = nil; FF.Refresh() end)
end
local nameSoon
function E.ITEM_DATA_LOAD_RESULT(id)
  if names[id] == false then names[id] = nil; names[id] = C_Item.GetItemNameByID(id) or false end
  if f:IsShown() and not nameSoon then nameSoon = true; C_Timer.After(0.3, function() nameSoon = nil; if search:Value() ~= "" and not stage then refresh() else draw() end end) end
end
for n in pairs(E) do f:RegisterEvent(n) end
f:SetScript("OnEvent", function(_, e, ...) if db or e == "PLAYER_LOGIN" then E[e](...) end end)

SLASH_FLIPFINDER1 = "/goblin"
SLASH_FLIPFINDER2 = "/flip"
SLASH_FLIPFINDER3 = "/auktion"
SlashCmdList.FLIPFINDER = function() FF.Toggle() end
