-- Market Goblin, Oberfläche. Kaufen, Einstellen und Abbrechen passieren nur nach einem Klick des Spielers.
local FF, D = FlipFinder, FlipFinderData
local M, AH = FF.Money, C_AuctionHouse
local ROWS, ROWH = 11, 42
local SETS = { "B", "A", "D", "E" }
local SETNAME = { B = "PvE", A = "PvP", D = "Rollenspiel", E = "Rollenspiel PvP" }
local PROF = { alchemy = "Alchemie", blacksmithing = "Schmiedekunst", cooking = "Kochkunst", enchanting = "Verzauberkunst", engineering = "Ingenieurskunst", ["first-aid"] = "Erste Hilfe", fishing = "Angeln", herbalism = "Kräuterkunde", leatherworking = "Lederverarbeitung", mining = "Bergbau", skinning = "Kürschnerei", tailoring = "Schneiderei" }
local DURATION = { "2 Std.", "8 Std.", "24 Std." }
local WAY = { "Eigenes Auktionshaus", "Von Blackwater hierher", "Von hier nach Blackwater" }
local BUDGET = { 0, 10000, 50000, 200000, 1000000 }
FF.PURSE = { 0, 100000, 500000, 1000000, 5000000, 10000000 } -- Budget der Empfehlungen, 0 = das eigene Gold
local GOLD, RED, GREEN, PEACH = { 0.94, 0.77, 0.33 }, { 1, 0.61, 0.54 }, { 0.51, 0.79, 0.51 }, { 1, 0.75, 0.6 }
local WHITE, SOFT, GREY = { 0.93, 0.93, 0.93 }, { 0.65, 0.66, 0.68 }, { 0.53, 0.54, 0.57 }
local db, faction, atAH, atNeutral
local tab, offset, data, sel, live, stage = "flips", 0, {}, nil, nil, nil
local done, skipped, owned, prof = {}, {}, {}, nil
local trend = 0
local refresh, render, detail, nextRow
local function say(t) print("|cfff0c454Market Goblin:|r " .. t) end

-- ---------- Bausteine ----------
local function fill(p, c, a, layer) local t = p:CreateTexture(nil, layer or "BACKGROUND"); t:SetColorTexture(c[1], c[2], c[3], a or 1); return t end
local function text(p, size, c, align)
  local s = p:CreateFontString(nil, "OVERLAY"); s:SetFont(STANDARD_TEXT_FONT, size, ""); s:SetTextColor(c[1], c[2], c[3]); s:SetJustifyH(align or "LEFT"); s:SetWordWrap(false)
  return s
end
local function color(s, c) s:SetTextColor(c[1], c[2], c[3]) end
local function flat(p, w, h, size, bg, fg, fn)
  local b = CreateFrame("Button", nil, p); b:SetSize(w, h)
  b.bg = fill(b, bg); b.bg:SetAllPoints(); b.colors = { bg, fg }
  b.label = text(b, size, fg, "CENTER"); b.label:SetPoint("CENTER", 0, 0)
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 1, 1, 0.08); hl:SetAllPoints()
  b:SetScript("OnClick", fn)
  return b
end
local function link(p, fn) -- Textknopf ohne Rahmen
  local b = CreateFrame("Button", nil, p); b:SetSize(80, 28)
  b.label = text(b, 14, { 0.8, 0.81, 0.83 }, "RIGHT"); b.label:SetPoint("RIGHT", 0, 0)
  b:SetScript("OnEnter", function() color(b.label, WHITE) end); b:SetScript("OnLeave", function() color(b.label, { 0.8, 0.81, 0.83 }) end)
  b:SetScript("OnClick", fn)
  function b:Set(t) self.label:SetText(t); self:SetWidth(math.max(20, self.label:GetStringWidth() + 4)) end
  return b
end
local function input(p, w, h)
  local e = CreateFrame("EditBox", nil, p); e:SetSize(w, h); e:SetAutoFocus(false); e:SetFont(STANDARD_TEXT_FONT, 13, ""); e:SetTextColor(0.93, 0.93, 0.93); e:SetTextInsets(10, 6, 0, 0)
  local t = fill(e, { 0.055, 0.063, 0.075 }); t:SetAllPoints()
  e:SetScript("OnEscapePressed", e.ClearFocus); e:SetScript("OnEnterPressed", e.ClearFocus)
  return e
end

-- ---------- Fenster ----------
local f = CreateFrame("Frame", "FlipFinderFrame", UIParent)
f:SetSize(1020, 600); f:SetPoint("CENTER", 0, 0); f:SetFrameStrata("HIGH"); f:SetToplevel(true); f:Hide()
f:SetMovable(true); f:EnableMouse(true); f:RegisterForDrag("LeftButton"); f:SetClampedToScreen(true)
local embedded, ahTab = false, nil
f:SetScript("OnDragStart", function() if not embedded then f:StartMoving() end end)
f:SetScript("OnDragStop", function() if embedded then return end f:StopMovingOrSizing(); local p, _, r, x, y = f:GetPoint(1); db.pos = { p, r, x, y } end)
tinsert(UISpecialFrames, "FlipFinderFrame")
fill(f, { 0, 0, 0 }):SetAllPoints()
local function area(x, w, c) local a = CreateFrame("Frame", nil, f); a:SetPoint("TOPLEFT", x, -1); a:SetSize(w, 598); fill(a, c, 1, "BORDER"):SetAllPoints(); return a end
local side, mid, info = area(1, 149, { 0.055, 0.063, 0.075 }), area(150, 540, { 0.082, 0.09, 0.106 }), area(690, 329, { 0.106, 0.118, 0.137 })
local brand = text(side, 17, WHITE); brand:SetPoint("TOPLEFT", 20, -12); brand:SetWordWrap(true); brand:SetText("Market\nGoblin")

local TABS = { { "tour", "Rundgang" }, { "tips", "Empfehlung" }, { "flips", "Flips" }, { "vendor", "Händler" }, { "buy", "Einkaufen" }, { "sell", "Verkaufen" }, { "craft", "Herstellen" }, { "chart", "Kursverlauf" }, { "book", "Buchhaltung" }, { "news", "Neuigkeiten" } }
local tabs, menu = {}, nil
local function cancelQuote() if stage and stage.quote and atAH then AH.CancelCommoditiesPurchase() end stage = nil end
for i, t in ipairs(TABS) do
  local b = CreateFrame("Button", nil, side); b:SetSize(149, 41); b:SetPoint("TOPLEFT", 0, -60 - (i - 1) * 41)
  b.bg = fill(b, { 0.082, 0.09, 0.106 }, 1, "ARTWORK"); b.bg:SetAllPoints()
  b.label = text(b, 14, SOFT); b.label:SetPoint("LEFT", 20, 0); b.label:SetText(t[2])
  b:SetScript("OnClick", function() cancelQuote(); FF.tour = nil; tab, offset, sel, live = t[1], 0, nil, nil; if tab == "sell" then FF.QueryOwned() end refresh(true) end)
  tabs[t[1]] = b
end
local server = CreateFrame("Button", nil, side); server:SetSize(140, 18); server:SetPoint("BOTTOMLEFT", 20, 40)
server.label = text(server, 13, GREY); server.label:SetPoint("LEFT", 0, 0)
local stand = text(side, 13, GREY); stand:SetPoint("BOTTOMLEFT", 20, 24)
local credit = text(side, 9, { 0.4, 0.41, 0.44 }); credit:SetPoint("BOTTOMLEFT", 20, 8); credit:SetText("Data by Umbral Market")
local close = link(info, function() f:Hide() end); close:SetPoint("TOPRIGHT", -8, -4); close:Set("x")

local search = input(mid, 210, 35); search:SetPoint("TOPLEFT", 20, -18)
local ph = text(search, 13, GREY); ph:SetPoint("LEFT", 10, 0); ph:SetText("Item suchen")
local L1, L2, L3 = link(mid), link(mid), link(mid)
L1:SetPoint("TOPRIGHT", -20, -21); L2:SetPoint("RIGHT", L1, "LEFT", -18, 0); L3:SetPoint("RIGHT", L2, "LEFT", -14, 0)
local head = CreateFrame("Frame", nil, mid); head:SetPoint("TOPLEFT", 20, -66); head:SetSize(500, 34)
local function columns(p, size)
  p.c1 = text(p, size, WHITE, "RIGHT"); p.c1:SetPoint("RIGHT", p, "LEFT", 390, 0)
  p.c2 = text(p, size, WHITE, "RIGHT"); p.c2:SetPoint("RIGHT", p, "LEFT", 490, 0)
end
columns(head, 12); head.t = text(head, 12, GREY); head.t:SetPoint("LEFT", 10, 0); color(head.c1, GREY); color(head.c2, GREY)
local hr = fill(head, { 0.17, 0.18, 0.2 }, 1, "ARTWORK"); hr:SetPoint("BOTTOMLEFT", 0, 0); hr:SetSize(500, 1)
local foot = text(mid, 12, GREY); foot:SetPoint("BOTTOMLEFT", 30, 14); foot:SetWidth(480)

local names = {}
local function itemName(id)
  if not id then return nil end
  local n = names[id] or C_Item.GetItemNameByID(id)
  if n then names[id] = n elseif names[id] == nil then names[id] = false; C_Item.RequestLoadItemDataByID(id) end
  return n or nil
end
local function quality(id)
  local q = id and C_Item.GetItemQualityByID(id)
  local c = q and q ~= 1 and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[q]
  return c and { c.r, c.g, c.b } or WHITE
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

local rows = {}
for i = 1, 11 do
  local r = CreateFrame("Button", nil, mid); r:SetSize(500, ROWH); r:SetPoint("TOPLEFT", 20, -100 - (i - 1) * ROWH)
  r.sel = fill(r, { 0.15, 0.17, 0.195 }); r.sel:SetAllPoints()
  local hl = r:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 1, 1, 0.04); hl:SetAllPoints()
  r.line = fill(r, { 0.17, 0.18, 0.2 }, 1, "ARTWORK"); r.line:SetPoint("BOTTOMLEFT", 0, 0); r.line:SetSize(500, 1)
  r.edge = fill(r, WHITE, 1, "BORDER"); r.edge:SetPoint("LEFT", 10, 0); r.edge:SetSize(28, 28)
  r.icon = r:CreateTexture(nil, "ARTWORK"); r.icon:SetSize(26, 26); r.icon:SetPoint("LEFT", 11, 0); r.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  r.name = text(r, 14, WHITE); r.sub = text(r, 12, GREY)
  columns(r, 14)
  r:SetScript("OnClick", function() if r.d and not r.d.head then FF.showOffers = atAH; FF.offersAt = 0; FF.Select(r.d, i + offset) end end)
  r:SetScript("OnEnter", function() if r.d and r.d.id then GameTooltip:SetOwner(r, "ANCHOR_RIGHT"); FF.RowTip(r.d); GameTooltip:Show() end end)
  r:SetScript("OnLeave", function() GameTooltip:Hide() end)
  rows[i] = r
end
mid:EnableMouseWheel(true)
mid:SetScript("OnMouseWheel", function(_, d) offset = math.max(0, math.min(#data - ROWS, offset - d * 3)); render() end)

render = function()
  for i, r in ipairs(rows) do
    local d = i <= ROWS and data[i + offset] or nil
    r.d = d; r:SetShown(d ~= nil)
    if d then
      local h = d.head ~= nil
      r.edge:SetShown(not h); r.icon:SetShown(not h); r.sel:SetShown(not h and sel ~= nil and sel.key == d.key)
      r.name:ClearAllPoints(); r.sub:ClearAllPoints()
      r.name:SetPoint("LEFT", h and 10 or 48, d.sub and 8 or 0); r.sub:SetPoint("LEFT", 48, -9)
      r.name:SetWidth(d.wide and 300 or 245); r.sub:SetWidth(d.wide and 300 or 260)
      r.name:SetText(h and d.head or nameOf(d)); color(r.name, h and GREY or d.id and quality(d.id) or WHITE)
      r.sub:SetText(d.sub or ""); color(r.sub, d.subc or GREY)
      r.c1:SetText(d.c1 or ""); r.c2:SetText(d.c2 or ""); color(r.c1, h and GREY or WHITE); color(r.c2, h and GREY or d.cc or GOLD)
      if not h then r.icon:SetTexture(d.icon or d.id and C_Item.GetItemIconByID(d.id) or 134400); local e = quality(d.id); r.edge:SetColorTexture(e[1], e[2], e[3], 0.8) end
    end
  end
end

-- ---------- Auswahlmenü ----------
local blocker = CreateFrame("Button", nil, f); blocker:SetAllPoints(); blocker:SetFrameLevel(50); blocker:Hide()
local pop = CreateFrame("Frame", nil, blocker); fill(pop, { 0.25, 0.27, 0.3 }):SetAllPoints()
local popIn = fill(pop, { 0.13, 0.145, 0.165 }, 1, "BORDER"); popIn:SetPoint("TOPLEFT", 1, -1); popIn:SetPoint("BOTTOMRIGHT", -1, 1)
blocker:SetScript("OnClick", function() blocker:Hide() end)
local opts = {}
-- entries: { text, funktion, gewählt } oder { überschrift }
menu = function(anchor, entries)
  for _, o in ipairs(opts) do o:Hide() end
  local w = 120
  for i, e in ipairs(entries) do
    local o = opts[i]
    if not o then
      o = CreateFrame("Button", nil, pop); o:SetHeight(26); o:SetPoint("TOPLEFT", 1, -5 - (i - 1) * 26)
      o.label = text(o, 13, WHITE); o.label:SetPoint("LEFT", 12, 0)
      local hl = o:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 1, 1, 0.07); hl:SetAllPoints(); opts[i] = o
    end
    o.label:SetText(e[1]); color(o.label, not e[2] and GREY or e[3] and GOLD or WHITE)
    o:SetScript("OnClick", e[2] and function() blocker:Hide(); e[2]() end or nil); o:EnableMouse(e[2] ~= nil); o:Show()
    w = math.max(w, o.label:GetStringWidth() + 26)
  end
  for i = 1, #entries do opts[i]:SetWidth(w) end
  pop:SetSize(w + 2, #entries * 26 + 10); pop:ClearAllPoints()
  if anchor == server then pop:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, 4) else pop:SetPoint("TOPRIGHT", anchor, "BOTTOMRIGHT", 0, -2) end
  blocker:Show()
end
server:SetScript("OnClick", function()
  local t = {}
  for _, s in ipairs(SETS) do t[#t + 1] = { SETNAME[s], function() cancelQuote(); db.set, db.manual = s, true; sel = nil; FF.Load(s .. "-" .. faction); refresh(true) end, db.set == s } end
  menu(server, t)
end)

-- ---------- Kurve ----------
local chart = CreateFrame("Frame", nil, info); chart:SetSize(284, 100); chart:SetPoint("TOPLEFT", 22, -86)
local capL, capR = text(info, 12, GREY), text(info, 12, GREY, "RIGHT")
capL:SetPoint("TOPLEFT", chart, "BOTTOMLEFT", 0, -6); capR:SetPoint("TOPRIGHT", chart, "BOTTOMRIGHT", 0, -6)
function FF.Axis(c)
  if c >= 1000000 then return math.floor(c / 10000 + 0.5) .. "g" elseif c >= 10000 then return (("%.1fg"):format(c / 10000):gsub("%.", ",")) end
  return c >= 100 and math.floor(c / 100 + 0.5) .. "s" or math.floor(c + 0.5) .. "c"
end
-- Graph mit Fläche, Preisen am Rand und grauen Balken für die angebotene Menge; im Fenster und an den Items derselbe
local function newGraph(p)
  local g, pool, used = {}, {}, {}
  local function get(kind, make)
    pool[kind] = pool[kind] or {}
    local n = (used[kind] or 0) + 1; used[kind] = n
    local o = pool[kind][n] or make(); pool[kind][n] = o; o:Show()
    return o
  end
  local function rect(kind, c, a, layer, x, y, w, h)
    local r = get(kind, function() return fill(p, c, a, layer) end)
    r:SetColorTexture(c[1], c[2], c[3], a); r:ClearAllPoints(); r:SetPoint("BOTTOMLEFT", x, y); r:SetSize(math.max(1, w), math.max(1, h))
  end
  local function label(s, align, x, y)
    local l = get(align, function() return text(p, 11, GREY, align) end)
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
      rect("grid", { 0.24, 0.26, 0.29 }, 1, "BACKGROUND", 0, Y(c), right, 1); label(FF.Axis(c), "LEFT", right + 5, Y(c) - 5)
    end
    local px, py, col
    for i, c in ipairs(v) do
      if c > 0 then
        local x, y = X(i), Y(c)
        if px then
          -- ganze Pixel, sonst entstehen Streifen
          while col < x do rect("area", GOLD, 0.16, "BORDER", col, base, 2, py + (y - py) * math.max(0, col - px) / (x - px) - base); col = col + 2 end
          local l = get("line", function() return p:CreateLine(nil, "ARTWORK") end)
          l:SetThickness(2); l:SetColorTexture(GOLD[1], GOLD[2], GOLD[3], 1); l:SetStartPoint("BOTTOMLEFT", p, px, py); l:SetEndPoint("BOTTOMLEFT", p, x, y)
        end
        px, py = x, y; col = col or math.floor(x)
      end
      if stock > 0 and (q[i] or 0) > 0 then rect("stock", { 0.36, 0.39, 0.44 }, 1, "ARTWORK", X(i) - 2.5, foot, 5, q[i] / most * stock) end
    end
    rect("dot", GOLD, 1, "OVERLAY", px - 3, py - 3, 6, 6)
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
local graph, bars, barText = newGraph(chart), {}, {}
local function clearChart() graph.clear(); for _, t in ipairs({ bars, barText }) do for _, x in ipairs(t) do x:Hide() end end capL:SetText(""); capR:SetText("") end
local function drawLine(id, H, fan)
  clearChart(); chart:SetHeight(H)
  local v, q = {}, {}
  if id then v, q = FF.History(id) end
  local ok, ch = graph.draw(v, q, 284, H, fan)
  if not ok then capL:SetText("Kein Verlauf vorhanden") end
  return ok, ch
end
local function drawBars(days, n)
  clearChart(); chart:SetHeight(120)
  local top = 1
  for i = 0, n - 1 do top = math.max(top, math.abs(days[i] or 0)) end
  local w = 284 / n
  for i = 1, n do
    local ago, b = n - i, bars[i] or fill(chart, WHITE, 1, "ARTWORK"); bars[i] = b
    local v = days[ago] or 0; local c = v < 0 and RED or GOLD
    b:SetColorTexture(c[1], c[2], c[3], v == 0 and 0.25 or 1); b:ClearAllPoints(); b:SetPoint("BOTTOMLEFT", (i - 1) * w, 0); b:SetSize(w - (n > 10 and 2 or 8), math.max(2, math.abs(v) / top * 118)); b:Show()
    if n <= 7 then
      local t = barText[i] or text(chart, 12, GREY, "CENTER"); barText[i] = t
      t:ClearAllPoints(); t:SetPoint("TOP", chart, "BOTTOMLEFT", (i - 0.5) * w - 4, -6); t:SetText(({ "So", "Mo", "Di", "Mi", "Do", "Fr", "Sa" })[date("*t", GetServerTime() - ago * 86400).wday]); t:Show()
    end
  end
  if n > 7 then capL:SetText("vor " .. n .. " Tagen"); capR:SetText("heute") end
end

-- ---------- Detailspalte ----------
local dEdge = fill(info, WHITE, 0.8, "ARTWORK"); dEdge:SetSize(44, 44); dEdge:SetPoint("TOPLEFT", 22, -22)
local dIcon = info:CreateTexture(nil, "OVERLAY"); dIcon:SetSize(42, 42); dIcon:SetPoint("CENTER", dEdge, "CENTER", 0, 0); dIcon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
local dName, dSub = text(info, 17, WHITE), text(info, 13, SOFT)
FF.make = text(info, 12, GREY); FF.make:SetPoint("TOPLEFT", 78, -64); FF.make:SetWidth(228)
local big = text(info, 32, GOLD); big:SetPoint("TOPLEFT", 22, -42)
local kv = {}
for i = 1, 10 do
  local r = CreateFrame("Frame", nil, info); r:SetSize(284, 30)
  r.l = text(r, 13.5, SOFT); r.l:SetPoint("LEFT", 0, 0); r.r = text(r, 13.5, WHITE, "RIGHT"); r.r:SetPoint("RIGHT", 0, 0)
  local s = fill(r, { 0.19, 0.2, 0.22 }, 1, "ARTWORK"); s:SetPoint("BOTTOMLEFT", 0, 0); s:SetSize(284, 1); kv[i] = r
end
local itemLinks, linkHead = {}, text(info, 12, GREY) -- anklickbare Items unter „Neuigkeiten“
local box = CreateFrame("Frame", nil, info); box:SetSize(284, 60); local boxBg = fill(box, { 0.23, 0.13, 0.125 }); boxBg:SetAllPoints()
local boxT, boxB = text(box, 13, RED), text(box, 12.5, { 0.9, 0.86, 0.85 })
boxT:SetPoint("TOPLEFT", 12, -9); boxB:SetPoint("TOPLEFT", 12, -26); boxB:SetWidth(260); boxB:SetWordWrap(true)
local inp = CreateFrame("Frame", nil, info); inp:SetSize(284, 54); inp:SetPoint("BOTTOMLEFT", 22, 122)
local priceBox, qtyBox = input(inp, 112, 34), input(inp, 64, 34); qtyBox:SetNumeric(true); qtyBox:SetMaxLetters(5)
local inpOn, tip, minus, plus, hint = false, nil, nil, nil, nil
local pL, qL, tL = text(inp, 12, GREY), text(inp, 12, GREY), text(inp, 12, GREY)
FF.need = text(inp, 12, WHITE, "RIGHT"); FF.need:SetPoint("TOPRIGHT", 0, 0)
pL:SetText("Preis pro Stück"); qL:SetText("Anzahl"); tL:SetText("Laufzeit")
pL:SetPoint("TOPLEFT", 0, 0); priceBox:SetPoint("BOTTOMLEFT", 0, 0)
local durBtn = flat(inp, 92, 34, 13, { 0.055, 0.063, 0.075 }, WHITE, function() db.dur = db.dur % 3 + 1; stage = nil; detail() end); durBtn:SetPoint("BOTTOMRIGHT", 0, 0); tL:SetPoint("TOPLEFT", durBtn, "TOPLEFT", 0, 20)
local B = {
  flat(info, 284, 43, 14.5, { 0.94, 0.77, 0.33 }, { 0.09, 0.08, 0.04 }), flat(info, 284, 35, 13.5, { 0.165, 0.18, 0.205 }, { 0.83, 0.84, 0.86 }), flat(info, 284, 35, 13.5, { 0.165, 0.18, 0.205 }, { 0.83, 0.84, 0.86 }) }
B[1]:SetPoint("BOTTOMLEFT", 22, 65); B[2]:SetPoint("BOTTOMLEFT", 22, 22); B[3]:SetPoint("BOTTOMLEFT", 22, 116)
local function setButton(i, t, fn, on)
  local b = B[i]; b:SetShown(t ~= nil)
  if not t then return end
  b.label:SetText(t); b:SetScript("OnClick", fn); b:SetEnabled(on ~= false); b.bg:SetAlpha(on ~= false and 1 or 0.35); b.label:SetAlpha(on ~= false and 1 or 0.6)
end
local yPos
local function lineAt(i, l, r, c, lc)
  local x = kv[i]; x:SetShown(l ~= nil)
  if l then x:ClearAllPoints(); x:SetPoint("TOPLEFT", 22, yPos); x:SetHeight(FF.step or 30); yPos = yPos - (FF.step or 30); x.l:SetText(l); x.r:SetText(r or ""); color(x.r, c or WHITE); color(x.l, lc or SOFT); x.l:SetWidth(r and 170 or 284) end
end
local function setLines(t) for i = 1, #kv do local l = t[i] or {}; lineAt(i, l[1], l[2], l[3], l[4]) end end
local function setBox(titel, body, kind)
  box:SetShown(titel ~= nil)
  if not titel then return end
  local bg, fg = kind == "good" and { 0.12, 0.2, 0.14 } or kind == "info" and { 0.15, 0.17, 0.195 } or { 0.23, 0.13, 0.125 }, kind == "good" and GREEN or kind == "info" and GOLD or RED
  boxBg:SetColorTexture(bg[1], bg[2], bg[3], 1); boxT:SetText(titel); color(boxT, fg); boxB:SetText(body or "")
  box:SetHeight(36 + boxB:GetStringHeight()); box:ClearAllPoints(); box:SetPoint("TOPLEFT", 22, yPos - 10)
end
local function word(x) local d = x and FF.DIR[x.dir]; if not d then return "keine Prognose", GREY end return d[1], d[2] < 0 and RED or d[2] > 0 and GREEN or GREY end
local function qty() return math.max(1, tonumber(qtyBox:GetText()) or 1) end
local function openAH()
  if atAH and sel and sel.late then setButton(1, "Keine Antwort, noch einmal", function() FF.Again() end) return end
  setButton(1, atAH and "Preis wird geprüft …" or "Nur im Auktionshaus möglich", nil, false)
end

-- Eigene Menge merken. Fern vom Auktionshaus ändert sie auf der Einkaufsliste die Zahl, die dort steht;
-- am Auktionshaus gilt sie für diesen Kauf, der Rest bleibt auf der Liste.
function FF.OwnQty()
  if not sel then return end
  sel.own = true
  if tab ~= "buy" or atAH or sel.found or not sel.index or qtyBox:GetText() == "" then return end
  local e = FF.List().items[sel.index]
  if e and e.id == sel.id and e.n ~= qty() then e.n = qty(); refresh() end
end
-- Mengenwahl beim Kaufen: weniger, mehr, Vorschlag übernehmen
local function setQty(n) if stage and stage.sent then return end cancelQuote(); qtyBox:SetText(tostring(math.max(1, math.min(99999, n)))); FF.OwnQty(); detail() end
minus = flat(inp, 34, 34, 17, { 0.165, 0.18, 0.205 }, WHITE, function() setQty(qty() - 1) end); minus:SetPoint("BOTTOMLEFT", 0, 0); minus.label:SetText("-")
plus = flat(inp, 34, 34, 17, { 0.165, 0.18, 0.205 }, WHITE, function() setQty(qty() + 1) end); plus:SetPoint("BOTTOMLEFT", 106, 0); plus.label:SetText("+")
hint = flat(inp, 132, 34, 13, { 0.165, 0.18, 0.205 }, { 0.83, 0.84, 0.86 }, function() if tip then setQty(tip) end end); hint:SetPoint("BOTTOMRIGHT", 0, 0)
local function buyInputs(on) minus:SetShown(on); plus:SetShown(on); hint:SetShown(on and tip ~= nil); if tip then hint.label:SetText("Vorschlag: " .. tip) end end

local D_ = {}
local body
-- Das Eingabefeld darf beim Tippen nie kurz verschwinden, sonst verliert es im Spiel den Cursor
detail = function() inpOn = false; body(); inp:SetShown(inpOn); FF.Offers() end
-- ---------- Alle Angebote eines Items, rechts neben dem Fenster ----------
do
  local o, N = CreateFrame("Frame", nil, f), 21
  FF.offerBox = o
  o:SetSize(270, 600); o:SetPoint("TOPLEFT", f, "TOPRIGHT", 6, 0); o:SetClampedToScreen(true); o:EnableMouse(true); o:EnableMouseWheel(true); o:SetFrameLevel(f:GetFrameLevel() + 20); o:Hide()
  fill(o, { 0, 0, 0 }):SetAllPoints()
  local bg = fill(o, { 0.082, 0.09, 0.106 }, 1, "BORDER"); bg:SetPoint("TOPLEFT", 1, -1); bg:SetSize(268, 598)
  local title, sub = text(o, 17, WHITE), text(o, 13, SOFT)
  title:SetPoint("TOPLEFT", 18, -18); title:SetText("Angebote"); sub:SetPoint("TOPLEFT", 18, -42); sub:SetWidth(234)
  local h1, h2 = text(o, 12, GREY), text(o, 12, GREY, "RIGHT")
  h1:SetPoint("TOPLEFT", 18, -72); h1:SetText("Menge"); h2:SetPoint("TOPRIGHT", -18, -72); h2:SetText("Preis pro Stück")
  local note = text(o, 12, SOFT); note:SetPoint("BOTTOMLEFT", 18, 14); note:SetWidth(234); note:SetWordWrap(true)
  local x = link(o, function() FF.showOffers = false; o:Hide() end); x:SetPoint("TOPRIGHT", -8, -4); x:Set("x")
  local lines = {}
  for i = 1, N do
    local r = CreateFrame("Frame", nil, o); r:SetSize(234, 22); r:SetPoint("TOPLEFT", 18, -90 - (i - 1) * 22)
    r.mark = fill(r, { 0.94, 0.77, 0.33 }, 0.16); r.mark:SetPoint("TOPLEFT", -8, 0); r.mark:SetSize(250, 22)
    r.n = text(r, 13.5, WHITE); r.n:SetPoint("LEFT", 0, 0); r.p = text(r, 13.5, WHITE, "RIGHT"); r.p:SetPoint("RIGHT", 0, 0)
    local s = fill(r, { 0.17, 0.18, 0.2 }, 1, "ARTWORK"); s:SetPoint("BOTTOMLEFT", 0, 0); s:SetSize(234, 1); lines[i] = r
  end
  o:SetScript("OnMouseWheel", function(_, d) FF.offersAt = (FF.offersAt or 0) - d * 3; FF.Offers() end)
  function FF.Offers()
    local function Count(n) return (tostring(n):reverse():gsub("(%d%d%d)", "%1."):reverse():gsub("^%.", "")) end
    local on = FF.showOffers and atAH and sel and sel.id and (tab == "tips" or tab == "flips" or tab == "buy" or tab == "sell" or tab == "vendor")
    o:SetShown(on and true or false)
    if not on then return end
    local all, count = live and live.all or {}, 0
    for _, e in ipairs(all) do count = count + e[2] end
    local at = math.max(0, math.min(FF.offersAt or 0, #all - N)); FF.offersAt = at
    -- bis zu diesem Preis lohnt sich der Kauf
    local fl = live and tab == "flips" and FF.Flip(sel.id, db.way, live.offers[1] and live.offers[1][1], sel.green and sel.x)
    local max = fl and fl.max or (tab == "vendor" or sel.price and tab == "tips") and sel.max or tab == "tips" and sel.tip and sel.tip.max
    -- aus welchen Angeboten die eingetragene Menge käme, billigste zuerst, ohne die eigenen
    local need, take = live and tab ~= "sell" and not sel.recipe and not sel.no and qty() or 0, {}
    for i, e in ipairs(all) do take[i] = math.min(e[2] - e[3], need); need = need - take[i] end
    for i, r in ipairs(lines) do
      local e = all[at + i]; r:SetShown(e ~= nil)
      if e then
        local k = take[at + i]
        r.mark:SetShown(k > 0)
        r.n:SetText((k > 0 and k < e[2] - e[3] and Count(k) .. " von " or "") .. Count(e[2]) .. (e[3] == 0 and "" or e[3] == e[2] and " (deine)" or " (" .. e[3] .. " deine)")); r.p:SetText(M(e[1]))
        color(r.p, max and (e[1] <= max and GOLD or GREY) or WHITE)
      end
    end
    if sel.no then sub:SetText("Drücke „Im Auktionshaus suchen“,"); note:SetText("dann siehst du die Angebote genau dieser Variante.")
    elseif not live then sub:SetText(sel.late and "Keine Antwort vom Auktionshaus." or "Wird geladen …"); note:SetText("")
    else
      sub:SetText(#all == 0 and "Gerade kein Angebot" or (live.part and "Mindestens " or "") .. Count(count) .. " Stück, " .. #all .. (#all == 1 and " Preis" or " Preise"))
      note:SetText((max and #all > 0 and "Gold = lohnt sich, bis " .. M(max) .. ". " or "") .. (#all > N and "Weiter mit dem Mausrad." or ""))
    end
  end
end
body = function()
  local d = sel
  local item = tab ~= "book" and tab ~= "news" and d ~= nil
  dEdge:SetShown(item or tab == "news" and d ~= nil); dIcon:SetShown(dEdge:IsShown()); big:SetShown(tab == "book"); box:Hide()
  for i = 1, 3 do setButton(i) end
  for _, r in ipairs(kv) do r:Hide() end
  for _, b in ipairs(itemLinks) do b:Hide() end
  linkHead:SetText(""); FF.make:SetText("")
  inp:SetPoint("BOTTOMLEFT", 22, tab == "craft" and 68 or 122); qL:SetText(tab == "craft" and "Wie viele willst du herstellen?" or "Anzahl")
  dName:ClearAllPoints(); dSub:ClearAllPoints(); dName:SetText(""); dSub:SetText(""); clearChart()
  if tab == "book" then dSub:SetPoint("TOPLEFT", 22, -22); D_.book() return end
  dName:SetPoint("TOPLEFT", 78, -25); dSub:SetPoint("TOPLEFT", 78, -47); dName:SetWidth(210); dSub:SetWidth(228)
  if not d then
    dSub:ClearAllPoints(); dSub:SetPoint("TOPLEFT", 22, -28); dSub:SetWidth(280)
    dSub:SetText(#data > 0 and "Wähle links etwas aus." or ""); return
  end
  dName:SetText(nameOf(d)); color(dName, quality(d.id))
  local q = quality(d.id); dEdge:SetColorTexture(q[1], q[2], q[3], 0.8)
  dIcon:SetTexture(d.icon or d.id and C_Item.GetItemIconByID(d.id) or 134400)
  if tab == "news" then D_.news(d) return end
  if tab == "tour" then yPos = -84; D_.tour(d) return end
  local x = d.x or d.id and FF.items[d.id]
  dSub:SetText(x and ((d.no and "Alle Varianten: " or "") .. x.sold .. " Verkäufe pro Tag") or "Keine Verkaufsdaten")
  if d.id and tab ~= "craft" then
    local t, cheap = FF.MakeText(d.id, x)
    if t then FF.make:SetText("Herstellen kostet " .. t); color(FF.make, cheap and GREEN or GREY) end
  end
  local tall = tab == "chart"
  local height = tall and 140 or (tab == "sell" or tab == "buy" or tab == "tips" or tab == "flips" or tab == "vendor") and 60 or 90
  local dir = x and FF.DIR[x.dir]
  local ok, ch = drawLine(not d.no and d.id or nil, height, tall and dir and { x.lo, x.hi, dir[2] < 0 and RED or dir[2] > 0 and GREEN or SOFT } or nil)
  if ok then
    capL:SetText(tall and "vor 30 Tagen" or "Marktwert, 30 Tage. Grau: Menge")
    capR:SetText(tall and "heute, dann 3 Tage Prognose" or ("%+.0f %%"):format(ch):gsub("%-", "−"))
  end
  yPos = -86 - height - 26
  FF.need:SetText(""); FF.step = tab == "sell" and (FF.tour or db.keep[d.id]) and 22 or (tab == "flips" or tab == "tips") and 22 or (tab == "sell" or tab == "buy") and 25 or 30
  D_[tab](d, x)
  FF.step = nil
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
FF.atAH = function() return atAH end
FF.RCOLOR = { GREEN, PEACH, RED }
-- zweite Zeile unter dem Namen: Verkäufe und farbiges Risiko
function FF.RiskSub(x, level)
  local c = FF.RCOLOR[level]
  dSub:SetText((x and x.sold .. " Verkäufe/Tag, " or "") .. ("|cff%02x%02x%02xRisiko %s|r"):format(c[1] * 255, c[2] * 255, c[3] * 255, FF.RISK[level][1]))
end
-- die Quote ist nur an normalen Käufen gemessen, nicht an Varianten und nicht beim Verkaufen
function FF.RiskBox(level, note, measured) setBox("Risiko " .. FF.RISK[level][1], note .. (measured and " " .. FF.RISK[level][3] or ""), level == 1 and "good" or level == 2 and "info" or "bad") end
-- die Anzahlung kommt beim Verkauf zurück; abgezogen wird nur, was davon im Schnitt verloren geht
function FF.DepLine(dep, lost, n)
  if not dep then return { "Anzahlung", "noch unbekannt", GREY } end
  return { "Anzahlung", M(math.ceil(dep * n)) .. (lost > 0 and " (etwa " .. M(lost * n) .. " weg)" or "") }
end
-- lohnt ein Hinweis? Nur wenn die Anzahlung mehr als ein Viertel des Gewinns ausmacht
function FF.DepBox(dep, gain)
  if not dep or gain <= 0 or dep * 4 <= gain then return false end
  local k = math.max(1, math.ceil(gain / dep))
  setBox("Anzahlung beachten", "Läuft die Auktion ab, ist sie weg. Nach " .. (k == 1 and "einem Fehlversuch" or k .. " Fehlversuchen") .. " ist der Gewinn aufgebraucht.")
  return true
end
local function noteBox(d, x, selling)
  local t, b = FF.Note(d.id)
  if t then setBox(t, b, "info") return end
  local dir = x and FF.DIR[x.dir]
  if not dir or dir[2] == 0 or x.dir == 4 then return end
  if selling then setBox(dir[2] < 0 and "Besser jetzt verkaufen" or "Warten kann sich lohnen", "Prognose: " .. dir[1] .. ". " .. dir[3], dir[2] < 0 and "bad" or "good")
  else setBox(dir[2] < 0 and "Warten kann sich lohnen" or "Besser heute kaufen", "Prognose: " .. dir[1] .. ". " .. dir[3], dir[2] < 0 and "bad" or "good") end
end

-- Was das Auktionshaus beim Verkauf behält, dazu die Summe für die gewählte Menge
function FF.FeeLine(target, cut, n)
  cut = cut or FF.CUT
  local fee = target - FF.Net(target, cut)
  return { n and n > 1 and "AH-Gebühr" or ("AH-Gebühr (%d %%)"):format(cut * 100 + 0.5), M(fee) .. (n and n > 1 and " (" .. n .. "x: " .. M(fee * n) .. ")" or "") }
end
-- Gewinn je Stück und für die gewählte Menge. Teurere Angebote weiter hinten sind in der Summe schon drin.
function FF.GainLine(fl, n)
  if n < 2 then return { "Gewinn nach Gebühr", M(fl.profit), fl.profit > 0 and GOLD or RED } end
  local all = fl.profit * n
  if atAH and live then
    local sum, got = FF.CostFor(live.offers, n)
    if got >= n then all = (fl.profit + fl.buy) * n - sum end
  end
  return { "Reingewinn", M(fl.profit) .. " (" .. n .. "x: " .. M(all) .. ")", all > 0 and GOLD or RED }
end
-- Mengenfeld zum Kaufen; immer da, auch solange der Preis noch geladen wird
function FF.ShowQty()
  inpOn = true; priceBox:Hide(); pL:Hide(); durBtn:Hide(); tL:Hide(); qtyBox:ClearAllPoints(); qtyBox:SetPoint("BOTTOMLEFT", 38, 0); qL:ClearAllPoints(); qL:SetPoint("TOPLEFT", 0, 0); buyInputs(true)
end
local function listButton(i, d) setButton(i, "Auf die Einkaufsliste", function() local n = qty(); FF.AddItem(d.id, n); say(n .. "x " .. (itemName(d.id) or "Das Item") .. " steht auf „" .. FF.Home().name .. "“.") end) end
-- gemeinsamer Kaufknopf; max = höchster sinnvoller Stückpreis oder nil
local function buyButton(d, max)
  FF.ShowQty()
  if not atAH or not live then openAH() return end
  local o = live.offers[1]
  if not o then setButton(1, "Gerade kein Angebot", nil, false) return end
  if max and o[1] > max and tab == "buy" then setButton(1, "Zu teuer geworden, weg damit", function() tremove(FF.List().items, d.index); nextRow() end) return end
  if max and o[1] > max then setButton(1, (tab == "flips" or tab == "vendor" or d.price) and "Lohnt sich gerade nicht, weiter" or "Zu teuer geworden, weiter", function() done[d.key] = GetTime(); nextRow() end) return end
  local want = qty()
  -- Ausrüstung liegt einzeln im Auktionshaus. Ein Klick kauft alle gewünschten Stücke; nur wenn das Spiel das
  -- einmal verboten hat (db.single), ist es ein Stück je Klick
  local n = (live.commodity or not db.single) and want or 1
  local sum, got = FF.CostFor(live.offers, n)
  if stage then
    if stage.ask then setButton(1, "Bestätigen: " .. stage.n .. "x für " .. M(stage.total), FF.Confirm)
    else setButton(1, "Wird gekauft …", nil, false) end
  elseif got < n then setButton(1, "Nur " .. got .. " im Angebot, übernehmen", function() setQty(got) end)
  elseif sum > GetMoney() then setButton(1, "Dafür fehlt dir Gold", nil, false)
  else setButton(1, (want > n and "1 von " .. want .. " kaufen für " or n .. "x kaufen für ") .. M(sum), function() FF.Buy(n, sum) end) end
end

-- Wie viel davon gerade im Auktionshaus liegt; die Zahl des Spiels ist frischer als die der Preisquelle
function FF.StockLine(x)
  local n = x and x.qty
  if live and sel and sel.itemKey then
    local now = live.commodity and AH.GetCommoditySearchResultsQuantity(sel.id) or not live.commodity and AH.GetItemSearchResultsQuantity(sel.itemKey)
    if now and now > 0 then n = now end
  end
  if not n then return { "Im Auktionshaus", "–", GREY } end
  local s, k = tostring(n), 1
  while k > 0 do s, k = s:gsub("^(%d+)(%d%d%d)", "%1.%2") end
  return { "Im Auktionshaus", s .. " Stück" }
end
-- Zutaten kaufen, herstellen, einstellen
function D_.make(d, x)
  local r, n = d.recipe, math.ceil(qty() / d.recipe.qty) * d.recipe.qty
  tip = d.n; FF.ShowQty(); FF.need:SetText("Gold: " .. M(GetMoney()))
  local cost = FF.Craft(r)
  if not cost or not x then return end
  local m = FF.MakeSum(r, cost)
  local function both(v) return M(math.floor(v)) .. (n > 1 and " (" .. n .. "x: " .. M(math.floor(v * n)) .. ")" or "") end
  FF.RiskSub(x, m.risk)
  setLines({ { "Zutaten", both(m.cost) }, { "Verkaufen für", M(m.target) }, FF.FeeLine(m.target, nil, n), FF.DepLine(m.dep, m.lost, n), { n > 1 and "Reingewinn" or "Gewinn nach Gebühr", both(m.gain), m.gain > 0 and GOLD or RED } })
  local t = {}
  for _, z in ipairs(r.reagents) do t[#t + 1] = z[2] * n / r.qty .. "x " .. (itemName(z[1]) or "lädt …") end
  if cost * n / r.qty > GetMoney() then setBox("Dafür fehlt dir Gold", "Die Zutaten kosten zusammen etwa " .. M(math.floor(m.cost * n)) .. ".")
  elseif n > math.max(d.n, x.sold / 4) then setBox("Das dauert beim Verkaufen", "Davon werden nur etwa " .. x.sold .. " Stück am Tag verkauft.")
  elseif not FF.DepBox(m.dep, m.gain) then
    setBox("So geht's", "1. Kaufen: " .. (#t <= 3 and table.concat(t, ", ") or #t .. " Zutaten, siehe Einkaufsreiter") .. ".\n2. " .. n .. " Stück herstellen" .. (FF.Slow(r) and " (hat eine Abklingzeit)" or "") .. ".\n3. Für " .. M(m.target) .. " einstellen.", "good")
  end
  setButton(1, "Einkaufsreiter für " .. n .. " anlegen", function()
    if not FF.Build(r, n, nameOf(d)) then say("Du hast schon alles Material dafür.") return end
    cancelQuote(); tab, offset, sel, live = "buy", 0, nil, nil; refresh(true)
  end)
  setButton(2, "Überspringen", function() done[d.key] = GetTime(); nextRow() end)
end
function D_.tips(d, x)
  if d.recipe then D_.make(d, x) return end
  if d.price then D_.vendor(d, x) return end
  local c = d.tip
  local buy = live and live.offers[1] and live.offers[1][1] or x and x.minp or c.buy
  setLines({ { "Jetzt im Angebot ab", M(buy) }, { "Höchstens zahlen", M(c.max) }, FF.StockLine(x), { "Verkaufen für", M(c.target) .. " (" .. c.sell .. ")" }, FF.DepLine(c.dep, c.lost, qty()), { "Gewinn pro Stück", M(FF.Net(c.target) - c.lost - buy), GOLD } })
  FF.RiskSub(x, c.risk)
  setBox("Warum: " .. c.why, c.body .. (c.risk > 1 and " " .. c.note or ""), c.risk < 3 and "good" or "bad")
  buyButton(d, c.max)
  if #FF.tips > 0 then setButton(2, #FF.tips == 1 and "Als Einkaufsreiter" or "Alle " .. #FF.tips .. " als Einkaufsreiter", function() cancelQuote(); FF.TipList(FF.tips); tab, offset, sel, live = "buy", 0, nil, nil; refresh(true) end) end
end
function D_.variant(d)
  local fl = FF.Flip(d.id, 1, nil, d.x)
  if not fl then return end
  setLines({ { "Günstigstes Angebot", M(fl.buy) }, { "Höchstens zahlen", M(fl.max) }, FF.StockLine(d.x), { "Verkaufen für (geschätzt)", M(fl.target) }, FF.FeeLine(fl.target), FF.DepLine(fl.dep, fl.lost, 1), { "Gewinn nach Gebühr", M(fl.profit), GOLD } })
  FF.RiskSub(nil, 3)
  setBox(fl.risky and "Riskant" or "Grün mit Zusatz", (fl.risky and "Der Marktwert liegt weit unter dem üblichen Preis. " or "") .. "Die Verkaufszahlen gelten für alle Varianten zusammen. Genau diese verkauft sich seltener.", not fl.risky and "info" or nil)
  setButton(1, atAH and "Im Auktionshaus suchen" or "Nur im Auktionshaus möglich", function()
    local name = itemName(d.id)
    if name then search:SetText(name); FF.Search() else say("Der Name wird noch geladen. Klicke gleich noch einmal.") end
  end, atAH)
end
function D_.flips(d, x)
  if d.no then D_.variant(d) return end
  local fl = FF.Flip(d.id, db.way, live and live.offers[1] and live.offers[1][1], d.green and x)
  if not fl then return end
  setLines({ { "Günstigstes Angebot", M(fl.buy) }, { "Höchstens zahlen", M(fl.max) }, FF.StockLine(db.way == 2 and FF.neutral[d.id] or x), { (db.way ~= 1 or x and x.nextAt) and "Verkaufen für" or "Verkaufen für (geschätzt)", M(fl.target) }, FF.FeeLine(fl.target, db.way == 3 and 0.15, qty()), FF.DepLine(fl.dep, fl.lost, qty()), FF.GainLine(fl, qty()) })
  if not fl.note then fl.risk, fl.note = FF.Risk(d.id, x) end
  FF.RiskSub(x, fl.risk)
  if fl.risky then setBox("Risiko hoch", fl.why) else
    local t, b = FF.Note(d.id); if t then setBox(t, b, "info") elseif x and x.dir == 1 then setBox("Schnell weiterverkaufen", "Der Preis fällt wohl in den nächsten Tagen.") elseif not FF.DepBox(fl.dep, fl.profit) then FF.RiskBox(fl.risk, fl.note, not x.rare and x.sold >= 1) end
  end
  if live and live.offers[1] and x and x.nextAt and db.way == 1 and fl.target == x.next and fl.target < live.offers[1][1] then
    setBox("Kein Gewinn möglich", "Darüber liegt gleich das nächste billige Angebot. Du müsstest zu viel aufkaufen, um teurer zu verkaufen.", "bad")
  elseif live and x and x.nextAt and db.way == 1 and not fl.risky and fl.target == x.next and qty() <= math.max(1, tip or 1) then
    for _, o in ipairs(live.offers) do if o[1] == fl.target + 1 then setBox("So entsteht der Preis", "Nach deinem Kauf kostet das nächste Angebot " .. M(o[1]) .. ". Du bietest 1 Kupfer weniger.", "good") break end end
  elseif live and not fl.risky then
    local n, good = qty(), 0
    for _, o in ipairs(live.offers) do if o[1] > fl.max then break end good = good + o[2] end
    if good > 0 and n > good then setBox("Die Menge ist zu groß", "Nur die ersten " .. good .. " Stück kosten höchstens " .. M(fl.max) .. ".")
    elseif n > fl.sold then setBox("Das dauert beim Verkaufen", "Davon werden nur etwa " .. fl.sold .. " Stück am Tag verkauft.") end
  end
  buyButton(d, fl.max)
  if d.green then setButton(2, "Überspringen", function() done[d.key] = GetTime(); nextRow() end) else listButton(2, d) end
  -- so viel Gold braucht die gewählte Menge, wenn jedes Stück den Höchstpreis kostet
  FF.need:SetText("Höchstens nötig: " .. M(fl.max * qty()))
end
-- Weiterverkauf an den Händler, oder (d.shop) billiger einkaufen als beim Händler
function D_.vendor(d, x)
  local buy = live and live.offers[1] and live.offers[1][1] or x.minp
  local gain, n, good = d.price - buy, qty(), 0
  if live then for _, o in ipairs(live.offers) do if o[1] <= d.max then good = good + o[2] end end end
  local all = gain * n
  if live then local sum, got = FF.CostFor(live.offers, n); if got >= n then all = d.price * n - sum end end
  local t = { { "Günstigstes Angebot", M(buy) }, { d.shop and "Beim Händler kostet es" or "Händler zahlt dir", M(d.price) } }
  if live then t[3] = { "Billiger als der Händler", good .. " Stück" } end
  t[#t + 1] = { d.shop and "Du sparst" or "Gewinn", M(gain) .. (n > 1 and " (" .. n .. "x: " .. M(all) .. ")" or ""), all > 0 and GOLD or RED }
  setLines(t)
  if not d.shop then dSub:SetText("|cff82c982Kein Risiko|r") end
  if d.no then
    setBox("Nur bis " .. M(d.max) .. " kaufen", "Diese Ausrüstung gibt es in mehreren Varianten. Suche sie und kaufe nur, was billiger ist.", "info")
    setButton(1, atAH and "Im Auktionshaus suchen" or "Nur im Auktionshaus möglich", function()
      local name = itemName(d.id)
      if name then search:SetText(name); FF.Search() else say("Der Name wird noch geladen. Klicke gleich noch einmal.") end
    end, atAH)
    return
  end
  if d.shop then setBox("Zum Selbstverbrauchen", "Der Händler kauft es dir billiger ab, als er es verkauft. Kaufe nur, was du brauchst.", "info")
  else setBox("Sicherer Gewinn", "Jeder Händler nimmt es zu diesem Preis, sooft du willst. Keine AH-Gebühr.", "good") end
  buyButton(d, d.max)
  if d.green then setButton(2, "Überspringen", function() done[d.key] = GetTime(); nextRow() end) else listButton(2, d) end
end
function D_.found(d)
  local x = d.x
  local o = live and live.offers[1]
  dSub:SetText(x and x.sold .. " Verkäufe pro Tag" or "Keine Verkaufsdaten")
  setLines({ { "Günstigstes Angebot", M(o and o[1] or d.minPrice) }, { "Im Angebot", d.c1 .. " Stück" }, { "Im Besitz", C_Item.GetItemCount(d.id, true) .. " Stück" }, { "Marktwert", x and M(x.mkt) or "–" }, x and { "Risiko beim Weiterverkauf", FF.RISK[FF.Risk(d.id, x)][1], FF.RCOLOR[FF.Risk(d.id, x)] } or nil })
  local sum, got = 0, 0
  if live then sum, got = FF.CostFor(live.offers, qty()) end
  if x and got > 0 and sum / got > x.mkt * 1.2 then setBox("Teurer als sonst", "Üblich sind " .. M(x.mkt) .. " pro Stück.") elseif d.plain then noteBox(d, x) end
  buyButton(d); if d.plain then listButton(2, d) end
end
function D_.buy(d, x)
  if d.found then D_.found(d) return end
  local o = live and live.offers[1]
  setLines({ { "Noch zu kaufen", d.n .. " Stück" }, { "Im Besitz", C_Item.GetItemCount(d.id, true) .. " Stück" }, { "Günstigstes Angebot", o and M(o[1]) or x and M(x.minp) or "–" }, { d.max and "Höchstens zahlen" or "Marktwert", d.max and M(d.max) or x and M(x.mkt) or "–" }, x and { "Risiko beim Weiterverkauf", FF.RISK[FF.Risk(d.id, x)][1], FF.RCOLOR[FF.Risk(d.id, x)] } or d.max and FF.StockLine(x) or nil, x and d.max and FF.StockLine(x) or nil })
  local sum, got = 0, 0
  if live then sum, got = FF.CostFor(live.offers, qty()) end
  if x and got > 0 and sum / got > x.mkt * 1.2 then setBox("Teurer als sonst", "Üblich sind " .. M(x.mkt) .. " pro Stück.") else noteBox(d, x) end
  buyButton(d, d.max)
  setButton(2, "Von der Liste entfernen", function() tremove(FF.List().items, d.index); nextRow() end)
  local r = FF.BestRecipe(d.id)
  if r and not d.max then inp:SetPoint("BOTTOMLEFT", 22, 160); setButton(3, "Lieber die Zutaten kaufen", function()
    tremove(FF.List().items, d.index)
    if FF.List().build and #FF.List().items == 0 then FF.RemoveList(db.cur) end
    if not FF.Build(r, d.own and qty() or d.n, itemName(d.id) or "Item") then say("Du hast schon alles Material dafür.") end
    sel, live = nil, nil; refresh(true)
  end) end
end
-- Anzahlung für die ganze Menge, das Spiel rechnet sie aus. Sie kommt zurück, sobald die Ware verkauft ist.
-- Handelsware kommt als ein Bündel ins Auktionshaus, Ausrüstung Stück für Stück. Welche Art es ist, sagt das Spiel
-- für genau das Item in der Tasche; die Antwort der Preissuche zählt nur, wenn es das nicht weiß
function FF.Bundle(d)
  local s = AH.GetItemCommodityStatus and d.loc and d.loc:IsValid() and AH.GetItemCommodityStatus(d.loc)
  if s == 2 then return true elseif s == 1 then return false end
  local info = d.itemKey and AH.GetItemKeyInfo(d.itemKey)
  return live ~= nil and live.commodity or info ~= nil and info.isCommodity == true
end
function FF.Deposit(d, n)
  if not atAH or not live or not d.loc or not d.loc:IsValid() then return end
  local dep
  if FF.Bundle(d) then dep = AH.CalculateCommodityDeposit and AH.CalculateCommodityDeposit(d.id, db.dur, n)
  else dep = AH.CalculateItemDeposit and AH.CalculateItemDeposit(d.loc, db.dur, n) end
  if dep and dep > 0 then FF.LearnDeposit(d.id, dep / n) end
  return dep
end
function D_.sell(d, x)
  if d.auction then
    local low = FF.low[d.id]
    setLines({ { "Dein Preis", M(d.price) }, { "Billigstes Angebot", low and M(low) or "–" }, { "Anzahl", d.n } })
    if d.under then
      local cost = AH.GetCancelCost(d.auction) or 0
      noteBox(d, x, true)
      setButton(1, "Auktion abbrechen" .. (cost > 0 and " (kostet " .. M(cost) .. ")" or ""), function() if atAH and AH.CanCancelAuction(d.auction) then AH.CancelAuction(d.auction); say("Auktion abgebrochen. Die Ware kommt per Post."); if FF.tour then FF.tour.cancel = FF.tour.cancel + 1 end skipped[d.key] = true; nextRow() end end, atAH)
      setButton(2, "Überspringen", function() skipped[d.key] = true; nextRow() end)
    end
    return
  end
  local o, paid, price = live and live.offers[1], FF.Paid(d.id), FF.Parse(priceBox:GetText())
  local n, t = math.min(qty(), d.n), { { "Billigstes Angebot", o and M(o[1]) or live and "keins" or x and x.minp and M(x.minp) or "–" } }
  local dep, risk, note = FF.Deposit(d, n), FF.Risk(d.id, x)
  local lost = dep and math.ceil(dep / n * FF.RISK[risk][2] * 24 / FF.HOURS[db.dur]) or 0
  FF.RiskSub(x, risk)
  if paid then
    t[2] = { "Du hast bezahlt", M(paid) }
    if price then local g = FF.Net(price) - paid - lost; t[3] = { n > 1 and "Reingewinn" or "Gewinn nach Gebühr", M(g) .. (n > 1 and " (" .. n .. "x: " .. M(g * n) .. ")" or ""), g < 0 and RED or GOLD } end
  else t[2] = { "Üblicher Preis", x and M(x.usual or x.target) or "–" }; if price then t[3] = { "Du bekommst für " .. n .. " Stück", M(FF.Net(price) * n), GOLD } end end
  if price then table.insert(t, 3, FF.FeeLine(price, nil, n)) end
  if dep then table.insert(t, price and 4 or 3, { "Anzahlung", M(dep) .. (lost > 0 and " (etwa " .. M(lost * n) .. " weg)" or ""), dep > GetMoney() and RED or WHITE }) end
  setLines(t)
  local shop = db.vendor[d.id] or select(11, C_Item.GetItemInfo(d.id)) or 0
  if price and shop > FF.Net(price) then setBox("Besser zum Händler", "Er zahlt " .. M(shop) .. " pro Stück. Hier bleiben dir nach der Gebühr nur " .. M(FF.Net(price)) .. ".")
  elseif x and o and o[1] < (x.usual or x.target) * 0.7 and x.dir ~= 1 and x.dir ~= 2 then setBox("Preis ist gerade niedrig", "Üblich sind " .. M(x.usual or x.target) .. ". Warten kann sich lohnen.") else
    noteBox(d, x, true)
    -- wird oft neu eingestellt: dann zählt, was der Händler sofort zahlt
    if price and shop > 0 and shop > FF.Net(price) - lost then setBox("Besser zum Händler", "Er zahlt " .. M(shop) .. " pro Stück. Hier bleiben nach Gebühr und verlorener Anzahlung etwa " .. M(math.max(0, FF.Net(price) - lost)) .. ".")
    elseif not box:IsShown() and not (FF.tour or db.keep[d.id]) then FF.RiskBox(risk, note) end
  end
  if not atAH or not live then openAH() else
    inpOn = true; buyInputs(false); priceBox:Show(); pL:Show(); durBtn:Show(); tL:Show(); durBtn.label:SetText(DURATION[db.dur]); qtyBox:ClearAllPoints(); qtyBox:SetPoint("BOTTOMLEFT", 120, 0); qL:ClearAllPoints(); qL:SetPoint("TOPLEFT", 120, 0)
    setButton(1, stage and (stage.wait and "Wird eingestellt …" or "Bestätigen: " .. n .. "x einstellen") or n .. (n == 1 and "x einstellen" or FF.Bundle(d) and "x als Bündel einstellen" or "x einzeln einstellen"), FF.Post, price ~= nil and not (stage and stage.wait))
  end
  setButton(2, "Überspringen", function() skipped[d.key] = true; nextRow() end)
  if FF.tour or db.keep[d.id] then
    inp:SetPoint("BOTTOMLEFT", 22, 160)
    if FF.tour then setButton(3, "Behalten, nie mehr vorschlagen", function() db.keep[d.id] = true; nextRow() end)
    else setButton(3, "Im Rundgang wieder vorschlagen", function() db.keep[d.id] = nil; detail() end) end
  end
end
function D_.tour(d)
  dSub:SetText("Schritt " .. d.pos .. " von 3")
  setLines({ { "Zu tun", d.c1 }, { d.what, d.c2 } }); setBox(d.title, d.body, "info")
  if not atAH then setButton(1, "Nur im Auktionshaus möglich", nil, false) return end
  if FF.Scanning() then setButton(1, "Preise werden eingelesen …", nil, false); setButton(2, "Ohne Warten starten", FF.TourStart)
  else setButton(1, FF.tourAll > 0 and "Rundgang starten" or "Gerade nichts zu tun", FF.TourStart, FF.tourAll > 0) end
end
function D_.craft(d, x)
  local r = d.recipe
  dSub:SetText((PROF[r.prof] or r.prof) .. (x and ", " .. x.sold .. " Verkäufe pro Tag" or ""))
  local cost, profit, usual = FF.Craft(r)
  local n = math.ceil(qty() / r.qty)
  if x then FF.RiskSub(x, FF.Risk(r.id, x)) end
  FF.need:SetText("")
  if cost then cost = cost * n end
  if profit then profit = profit * n end
  local t = {}
  for i, z in ipairs(r.reagents) do if i <= 6 then t[#t + 1] = { z[2] * n .. "x " .. (itemName(z[1]) or "lädt …"), FF.items[z[1]] and M(FF.items[z[1]].mkt * z[2] * n) or "nicht im AH" } end end
  t[#t + 1] = { "Material zusammen", cost and M(cost) or "–", WHITE, WHITE }
  if x then t[#t + 1] = { "Verkauf jetzt", M(x.minp * r.qty * n) .. (usual and " (sonst " .. M(usual * r.qty * n) .. ")" or ""), usual and RED or WHITE, WHITE } end
  if x then local lost, dep = FF.Lost(r.id, x); t[#t + 1] = FF.DepLine(dep, lost, r.qty * n) end
  if profit then t[#t + 1] = { "Gewinn nach Gebühr", M(profit), profit < 0 and RED or GOLD, WHITE } end
  if #t > 8 then FF.step = 25 end
  setLines(t)
  inpOn = true; tip = x and cost and FF.MakeCount(r, cost / n, GetMoney()) or nil; priceBox:Hide(); pL:Hide(); durBtn:Hide(); tL:Hide(); qtyBox:ClearAllPoints(); qtyBox:SetPoint("BOTTOMLEFT", 38, 0); qL:ClearAllPoints(); qL:SetPoint("TOPLEFT", 0, 0); buyInputs(true)
  setButton(2, "Einkaufsreiter anlegen", function()
    if not FF.Build(r, qty(), nameOf(d)) then say("Du hast schon alles Material dafür.") return end
    tab, offset, sel, live = "buy", 0, nil, nil; refresh(true)
  end)
end
function D_.chart(d, x)
  local s, n, v = 0, 0, FF.History(d.id)
  for i = math.max(1, #v - 6), #v do if v[i] > 0 then s, n = s + v[i], n + 1 end end
  local dir = x and FF.DIR[x.dir]; local w, c = word(x)
  local t = { { "Heute", x and M(x.mkt) or "–" }, { "Schnitt über 7 Tage", n > 0 and M(s / n) or "–" } }
  if dir then t[3] = { "In 3 Tagen", M(x.lo) .. " bis " .. M(x.hi), c } end
  setLines(t)
  local nt, nb = FF.Note(d.id)
  if dir then setBox("Prognose: " .. w, dir[3] .. (nt and "\n" .. nt .. ": " .. nb or ""), dir[2] < 0 and "bad" or dir[2] > 0 and "good" or "info") elseif nt then setBox(nt, nb, "info") end
  FF.ShowQty(); listButton(2, d)
end
function D_.book()
  local r = FF.report
  dSub:SetText("Dein Gewinn" .. (db.days == 0 and " insgesamt" or " in " .. db.days .. " Tagen"))
  big:SetText(M(r.profit)); color(big, r.profit < 0 and RED or GOLD)
  drawBars(r.days, db.days == 7 and 7 or 30)
  yPos = -240
  setLines({ { "Verkauft für", M(r.inn) }, { "AH-Gebühren", M(-r.fee) }, { "Gewinn", M(r.profit), r.profit < 0 and RED or GOLD }, { "Einkäufe", M(r.out) }, { "Ohne bekannten Einkauf", M(r.own) } })
  setBox("So wird gerechnet", "Ware zählt erst beim Verkauf. Selbst Gesammeltes oder Hergestelltes steht extra, weil der Einkaufspreis fehlt.", "info")
end
-- sucht das Item auf Blizzards Kaufseite, so als hätte der Spieler den Namen eingetippt
function FF.SearchAH(id)
  local name, a = itemName(id), AuctionHouseFrame
  if not atAH or not a or not a.SearchBar or not a.BuyTab then say("Öffne zuerst das Auktionshaus, dann sucht ein Klick das Item.") return end
  if not name then say("Der Name wird noch geladen. Klicke gleich noch einmal.") return end
  f:Hide()
  a.BuyTab:Click()
  local list = a.GetCategoriesList and a:GetCategoriesList()
  if list and list.SetSelectedCategory then list:SetSelectedCategory(nil) end -- sonst sucht es nur in der gewählten Kategorie
  a.SearchBar:SetSearchText(name)
  a.SearchBar.SearchButton:Click()
end
local function itemLink(i)
  local b = itemLinks[i]
  if b then return b end
  b = CreateFrame("Button", nil, info); b:SetSize(284, 27); itemLinks[i] = b
  local hl = b:CreateTexture(nil, "HIGHLIGHT"); hl:SetColorTexture(1, 1, 1, 0.08); hl:SetAllPoints()
  b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetSize(20, 20); b.icon:SetPoint("LEFT", 2, 0); b.icon:SetTexCoord(0.07, 0.93, 0.07, 0.93)
  b.name, b.price = text(b, 13.5, WHITE), text(b, 13, WHITE, "RIGHT")
  b.name:SetPoint("LEFT", 29, 0); b.name:SetWidth(165); b.name:SetWordWrap(false); b.price:SetPoint("RIGHT", -2, 0)
  local s = fill(b, { 0.19, 0.2, 0.22 }, 1, "ARTWORK"); s:SetPoint("BOTTOMLEFT", 0, 0); s:SetSize(284, 1)
  b:SetScript("OnClick", function(self) FF.SearchAH(self.id) end)
  b:SetScript("OnEnter", function(self) GameTooltip:SetOwner(self, "ANCHOR_LEFT"); GameTooltip:SetItemByID(self.id); GameTooltip:Show() end)
  b:SetScript("OnLeave", function() GameTooltip:Hide() end)
  return b
end
function D_.news(d)
  dSub:SetText(d.span); dName:SetWidth(228)
  yPos = -76; setBox(d.kind, d.body, "info"); yPos = yPos - 14 - box:GetHeight() - 10
  local ids = d.ids or {}
  if #ids == 0 then return end
  linkHead:ClearAllPoints(); linkHead:SetPoint("TOPLEFT", 22, yPos)
  linkHead:SetText(atAH and "Anklicken, um im Auktionshaus zu suchen" or "Am Auktionshaus anklicken, um zu suchen")
  yPos = yPos - 20
  for i = 1, math.min(#ids, 12) do
    local b, id = itemLink(i), ids[i]
    local x = FF.items[id]
    b.id = id; b.icon:SetTexture(C_Item.GetItemIconByID(id) or 134400)
    b.name:SetText(itemName(id) or "lädt …"); color(b.name, quality(id)); b.price:SetText(x and M(x.mkt) or "")
    b:ClearAllPoints(); b:SetPoint("TOPLEFT", 22, yPos); b:Show(); yPos = yPos - 27
  end
end

-- ---------- Verbindung zum Auktionshaus ----------
local pending, scan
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
local query
-- Manche Antworten hat das Spiel schon und meldet sie nicht noch einmal
function FF.ReadHeld()
  local info = sel.itemKey and AH.GetItemKeyInfo(sel.itemKey)
  if info and info.isCommodity then
    if (AH.GetCommoditySearchResultsQuantity(sel.id) or 0) > 0 then FF.Read(true) return true end
  elseif info and AH.HasSearchResults(sel.itemKey) then FF.Read(false) return true end
  return false
end
query = function(try)
  live = nil
  if not atAH or not sel or not sel.id or sel.no or sel.auction and not FF.showOffers or not (tab == "tips" or tab == "flips" or tab == "buy" or tab == "sell" or tab == "vendor") then return end
  try = try or 1
  local id, key = sel.key, sel.itemKey or FF.KeyOf(sel.id)
  local function waiting() return atAH and sel and sel.key == id and not live and not stage end
  sel.late = nil
  -- Solange das Spiel das Item nicht kennt, beantwortet es die Anfrage nicht
  if not key or not AH.GetItemKeyInfo(key) then
    if try < 20 then C_Timer.After(0.25, function() if waiting() then query(try + 1) end end)
    else sel.late = true; detail() end
    return
  end
  sel.itemKey = key
  C_Timer.After(2, function() if waiting() then FF.ReadHeld() end end)
  C_Timer.After(8, function() if waiting() and not FF.ReadHeld() then sel.late = true; detail() end end)
  send(function() AH.SendSearchQuery(key, { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }, false) end)
end
function FF.Again() query(); detail() end
function FF.QueryOwned() if atAH then C_Timer.After(0.2, function() if atAH then AH.QueryOwnedAuctions({}) end end) end end
function FF.Select(d, index)
  cancelQuote()
  sel, live, tip = d, nil, nil
  sel.pos = index; sel.own = nil
  priceBox:SetText(""); qtyBox:SetText(tostring((tab == "flips" or tab == "tips" and not d.recipe or tab == "vendor") and 1 or d.n or 1))
  query(); render(); detail()
end
nextRow = function()
  local l = FF.List()
  if tab == "buy" and l.build and #l.items == 0 then say("Alle Zutaten für „" .. l.name .. "“ sind erledigt."); cancelQuote(); FF.RemoveList(db.cur); sel, live, offset = nil, nil, 0; refresh(true) return end
  local pos = not FF.tour and sel and sel.pos or 1
  cancelQuote(); sel, live = nil, nil; refresh()
  for step = 0, #data do
    local d = data[pos + step]
    if d and not d.head then
      if pos + step > offset + ROWS then offset = math.max(0, math.min(#data - ROWS, pos + step - 3)) end
      FF.Select(d, pos + step) return
    end
  end
  if FF.tour then FF.TourNext() return end
  detail()
end

-- ---------- Rundgang: Unterbotenes abbrechen, Taschen verkaufen, Empfehlungen kaufen ----------
function FF.TourStart()
  if not atAH then return end
  cancelQuote(); search:SetText("")
  FF.tour, FF.tourText = { step = 1, cancel = 0, post = 0, buy = 0, spent = 0 }, nil
  tab, offset, sel, live = "sell", 0, nil, nil; refresh(true)
  if not sel then FF.TourNext() end
end
function FF.TourNext()
  local t = FF.tour
  cancelQuote(); offset, sel, live = 0, nil, nil
  if t.step == 1 then
    -- nur die Empfehlungen vom Anfang: nach jedem Kauf rücken sonst immer neue nach
    t.step = 2; tab = "tips"; refresh()
    t.ids = {}; for _, d in ipairs(data) do t.ids[d.id] = true end
    refresh(true)
    if sel then return end
  end
  FF.tour = nil; tab = "tour"
  FF.tourText = "Fertig: " .. t.cancel .. " abgebrochen, " .. t.post .. " eingestellt, " .. t.buy .. " gekauft" .. (t.spent > 0 and " für " .. M(t.spent) or "") .. "."
  say("Rundgang " .. FF.tourText:gsub("^F", "f")); refresh(true)
end
-- Was der Rundgang aus den Taschen anbietet: nichts von der eigenen Einkaufsliste, nichts Behaltenes, nichts unter dem Einkaufspreis
function FF.TourSells(d, fest)
  local x = d.x
  local price = x and (x.minp or x.target)
  if not price or price * d.n < 100 or db.keep[d.id] or fest[d.id] or (x.dir or 0) >= 5 then return false end
  if (db.vendor[d.id] or 0) > FF.Net(price) then return false end -- gehört zum Händler
  local paid = FF.Paid(d.id)
  if paid and FF.Net(price) < paid then return false end
  local home = FF.Home()
  for _, l in ipairs(db.lists) do if l == home or l.build then for _, e in ipairs(l.items) do if e.id == d.id then return false end end end end
  return true
end
-- Eine Taste für alles: drückt den gelben Knopf. Geht dort nichts, springt der Rundgang weiter.
local keyBtn = CreateFrame("Button", "FlipFinderKey", f); keyBtn:SetSize(1, 1); keyBtn:SetPoint("BOTTOMLEFT", 0, 0)
keyBtn:SetScript("OnClick", function()
  if not atAH or FF.keyAt and GetTime() - FF.keyAt < 0.4 then return end
  FF.keyAt = GetTime()
  -- teurer als angezeigt oder eine Warnung des Spiels: das soll nicht aus Versehen durchgehen
  if stage and (stage.ask and stage.total > stage.max or stage.post and not stage.wait) then say("Bitte sieh dir das an und bestätige mit der Maus.") return end
  if B[1]:IsShown() and B[1]:IsEnabled() then B[1]:GetScript("OnClick")(B[1])
  elseif FF.tour and live and sel and not stage then
    if tab == "sell" then skipped[sel.key] = true else done[sel.key] = GetTime() end
    nextRow()
  end
end)
FF.KEYS = { { "SPACE", "Leertaste" }, { "F", "F" }, { "MOUSEWHEELDOWN", "Mausrad" }, { "", "aus" } }
function FF.KeyName() for _, k in ipairs(FF.KEYS) do if k[1] == db.key then return k[2] end end return "aus" end
function FF.SetKey()
  if not db or InCombatLockdown() then return end
  ClearOverrideBindings(f)
  if atAH and f:IsShown() and db.key ~= "" then SetOverrideBindingClick(f, true, db.key, "FlipFinderKey") end
end

-- Angebote anderer Spieler, billigste zuerst: { {preis, menge, auktion}, ... }
-- Fremde Angebote eines Items, billigste zuerst. add bekommt auch die eigenen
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
local function readResults(isCommodity)
  local list, at = {}, {}
  -- für die Liste der Angebote: gleiche Preise zusammen, eigene Ware mitgezählt
  local function add(price, n, own)
    local e = at[price]
    if not e then e = { price, 0, 0 }; at[price] = e; list[#list + 1] = e end
    e[2], e[3] = e[2] + n, e[3] + own
  end
  local t = FF.ReadOffers(isCommodity, sel.id, sel.itemKey, add)
  table.sort(list, function(a, b) return a[1] < b[1] end)
  local full; if isCommodity then full = AH.HasFullCommoditySearchResults and AH.HasFullCommoditySearchResults(sel.id) else full = AH.HasFullItemSearchResults and AH.HasFullItemSearchResults(sel.itemKey) end
  live = { commodity = isCommodity, offers = t, all = list, part = full == false }
  local x, plain = sel.x or FF.items[sel.id], isCommodity or (sel.itemKey.itemSuffix or 0) == 0
  if t[1] and plain then
    FF.low[sel.id] = t[1][1]
    -- Preise aus dem Blackwater-AH gehören nicht zum eigenen Haus
    if not atNeutral and x then x.minp = t[1][1] elseif atNeutral and FF.neutral[sel.id] then FF.neutral[sel.id].minp = t[1][1] end
  end
  if sel.green and x then if t[1] then x.minp = t[1][1] end FF.Depth(x, t, true, GetTime()); FF.depth[sel.key] = x end
  if x and plain and x.sold and not atNeutral then
    x.wall = FF.Wall(t, x.sold); x.wallAt = GetTime(); FF.Depth(x, t, false, GetTime())
    local c = tab == "tips" and sel.tip
    if c and x.wall and c.why ~= "Feiertag" and c.target > x.wall then c.target = x.wall; c.max = math.min(c.max, math.floor(FF.Net(x.wall) / FF.MARGIN)); c.gain = FF.Net(x.wall) - c.lost - c.buy end
  end
  if tab == "sell" and priceBox:GetText() == "" then
    -- billigstes Angebot unterbieten; einen einzelnen Ausreißer unter 80 % des Marktwerts ignorieren
    local price = t[1] and t[1][1] or x and x.target
    local step = AH.SupportsCopperValues and AH.SupportsCopperValues() == false and 100 or 1
    if t[1] and t[2] and x and t[1][1] < x.mkt * 0.8 and t[1][2] < 5 then price = t[2][1] end
    -- 1 Kupfer unter das billigste fremde Angebot (1 Silber, falls das Spiel hier keine Kupferpreise annimmt)
    if price and t[1] and price > step then price = math.floor((price - 1) / step) * step end
    if price then priceBox:SetText(M(price)) end
  elseif tab == "vendor" and not sel.shop or tab == "tips" and sel.price then
    -- alles unter dem Händlerpreis, der Händler nimmt jede Menge
    tip = math.max(1, FF.FlipCount(t, sel.max, 1e7, GetMoney())); if not sel.own then qtyBox:SetText(tostring(tip)) end
  elseif tab == "tips" and isCommodity and sel.tip then
    tip = math.max(1, math.min(sel.n, FF.FlipCount(t, sel.tip.max, sel.n * 10, GetMoney()))); if not sel.own then qtyBox:SetText(tostring(tip)) end
  elseif tab == "flips" and isCommodity then
    local fl = FF.Flip(sel.id, db.way, t[1] and t[1][1], sel.green and sel.x)
    if fl then tip = math.max(1, FF.FlipCount(t, fl.max, fl.sold, BUDGET[db.budget] > 0 and math.min(BUDGET[db.budget], GetMoney()) or GetMoney())); if not sel.own then qtyBox:SetText(tostring(tip)) end end
  end
  detail()
end
FF.Read = readResults

-- Kaufen: ein Klick. Handelsware wird nur zum Preis auf dem Knopf (oder billiger) bestätigt, sonst fragt das Addon noch einmal.
function FF.Buy(n, sum)
  if not atAH or not sel or not live or stage then return end
  if live.commodity then stage = { quote = true, n = n, max = sum }; AH.StartCommoditiesPurchase(sel.id, n)
  else
    -- jede Auktion einzeln, billigste zuerst; gleiche Angebote stehen in einer Zeile und kommen in der nächsten Runde dran
    local s, picks = { n = 0, total = 0, batch = true, want = qty(), open = {}, left = 0 }, {}
    for _, o in ipairs(live.offers) do if #picks < n and o[3] and not s.open[o[3]] then picks[#picks + 1] = o; s.open[o[3]] = o[1]; s.left = s.left + 1 end end
    stage = s
    for i, o in ipairs(picks) do
      if i == 1 or not db.single then AH.PlaceBid(o[3], o[1]) end
      if i > 1 and db.single and s.open[o[3]] then s.open[o[3]] = nil; s.left = s.left - 1 end
    end
    C_Timer.After(6, function() if stage == s then FF.EndBatch() end end)
  end
  detail()
end
function FF.Confirm()
  if not stage or not stage.total then return end
  stage.ask = nil; stage.sent = true
  AH.ConfirmCommoditiesPurchase(sel.id, stage.n); if stage then detail() end
end
local function bought()
  if not sel or not stage then return end
  local id, n, single, want = sel.id, stage.n, stage.batch, stage.want or 0
  FF.Bought(id, n, stage.total)
  if FF.tour then FF.tour.buy = FF.tour.buy + n; FF.tour.spent = FF.tour.spent + stage.total end
  say(n .. "x " .. (itemName(id) or "Ware") .. " für " .. M(stage.total) .. " gekauft. Die Ware kommt per Post." .. (single and want > n and " Es fehlen noch " .. want - n .. ", klicke dafür noch einmal." or ""))
  stage = nil
  if single and (tab ~= "buy" or sel.found) then qtyBox:SetText(tostring(math.max(1, qty() - n))) end
  if sel.found then query(); render(); detail() return end
  if tab == "buy" then
    local l, rest = FF.List().items, 0
    for i, e in ipairs(l) do if e.id == id then e.n = e.n - n; rest = e.n; if e.n <= 0 then tremove(l, i) end break end end
    if single and want > n and rest > 0 then qtyBox:SetText(tostring(want - n)); sel.own = true; refresh(); query(); detail() return end
  elseif single and (tab ~= "tips" or want > n) then query(); render(); detail() return
  else done[sel.key] = GetTime() end
  nextRow()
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
  if stage.n > 0 then bought() else stage = nil; say("Der Kauf hat nicht geklappt. Der Preis wird neu geladen."); query(); detail() end
end
function FF.Post()
  local n, price, d = math.min(qty(), sel.n), FF.Parse(priceBox:GetText()), sel
  if not price or not atAH then return end
  if not d.loc:IsValid() or C_Item.GetItemID(d.loc) ~= d.id then say("Das Item liegt nicht mehr dort. Wähle es neu aus."); sel = nil; refresh() return end
  n = math.min(n, AH.GetAvailablePostCount(d.loc)); if n < 1 then return end
  local name = itemName(d.id); if name then db.names[name] = d.id end
  if d.name then db.names[d.name] = d.id end
  local again
  if FF.Bundle(d) then
    if stage then AH.ConfirmPostCommodity(d.loc, db.dur, n, price) else again = AH.PostCommodity(d.loc, db.dur, n, price) end
  else
    if stage then AH.ConfirmPostItem(d.loc, db.dur, n, nil, price) else again = AH.PostItem(d.loc, db.dur, n, nil, price) end
  end
  stage = again and { post = true } or { post = true, wait = true }
  detail()
end
local function edited(e, user) if user then if stage and stage.sent then return end if stage and not stage.wait then cancelQuote() end if e == qtyBox then FF.OwnQty() end detail() end end
qtyBox:SetScript("OnTextChanged", edited); priceBox:SetScript("OnTextChanged", edited)

-- ---------- Inhalte der Bereiche ----------
local build = {}
-- Sortierung im Kursverlauf; Items ohne Prognose stehen bei den Prognosen immer unten
local SORT = {
  { "Meistgehandelt", function(d) return d.score end },
  { "Stärkster Anstieg", function(d) return d.dir end },
  { "Stärkster Fall", function(d) return d.dir == 0 and -9 or -d.dir end },
  { "Teuerste zuerst", function(d) return d.mkt end },
  { "Billigste zuerst", function(d) return -d.mkt end },
  { "Meiste Verkäufe", function(d) return d.sold end },
}
-- Sortierung der Flips: Name, Kopf der rechten Spalte, Reihenfolge, Text der rechten Spalte (sonst der Gewinn)
FF.FSORT = {
  { "Beste Mischung", "Gewinn", function(d) return d.profit * math.min(d.each, 5) end },
  { "Gewinn pro Stück", "Gewinn", function(d) return d.profit end },
  { "Gewinn in Prozent", "Gewinn in %", function(d) return d.profit / d.buy end, function(d) return math.floor(d.profit / d.buy * 100 + 0.5) .. " %" end },
  { "Gewinn mal Verkäufe", "Zusammen/Tag", function(d) return d.profit * d.each end, function(d) return M(math.floor(d.profit * d.each)) end },
  { "Meiste Verkäufe", "Verkäufe/Tag", function(d) return d.each end, function(d) return d.each < 1 and "unter 1" or tostring(math.floor(d.each + 0.5)) end },
  { "Billigster Einkauf", "Gewinn", function(d) return -d.buy end },
}
function build.tips(match)
  local now, money = GetTime(), FF.PURSE[db.purse] or 0
  FF.tips, FF.tipCost, FF.tipGain = FF.Tips(money > 0 and money or GetMoney(), function(id) return done["t" .. id] and now - done["t" .. id] < 900 end)
  local flips = {}
  for _, c in ipairs(FF.tips) do
    if match(c.id) and not (FF.tour and FF.tour.ids and not FF.tour.ids[c.id]) then flips[#flips + 1] = { key = "t" .. c.id, id = c.id, tip = c, n = c.n, c1 = M(c.max), c2 = M(c.n * c.gain), sub = c.n .. " Stück, " .. c.why .. ", Risiko " .. FF.RISK[c.risk][1], subc = FF.RCOLOR[c.risk] } end
  end
  -- der Rundgang kauft nur die Flips
  if FF.tour then for _, d in ipairs(flips) do data[#data + 1] = d end return "Kaufe jetzt", "Kaufen bis", "Gewinn gesamt" end
  local own, gone = money > 0 and math.min(money, GetMoney()) or GetMoney(), function(key) return done[key] and now - done[key] < 900 end
  local function add(t, h) if #t > 0 then data[#data + 1] = h; for _, d in ipairs(t) do data[#data + 1] = d end end end
  local makes, shop = {}, {}
  for _, m in ipairs(FF.Makes(own, function(r) return gone("m" .. r.spell) end)) do
    local r = m.recipe
    if #makes < 4 and match(r.id) then makes[#makes + 1] = { key = "m" .. r.spell, id = r.id, recipe = r, n = m.n, c1 = M(math.floor(m.cost)), c2 = M(m.gain), sub = (FF.Slow(r) and "mit Abklingzeit, Risiko " or FF.items[r.id].sold .. " Verkäufe/Tag, Risiko ") .. FF.RISK[m.risk][1], subc = FF.RCOLOR[m.risk] } end
  end
  for _, v in ipairs(FF.VendorStock()) do
    local price, key = db.vendor[v.id], "v" .. v.id .. ":"
    if price and not v.no and v.x.minp > 0 and price - v.x.minp >= 20 and v.x.minp <= own and not gone(key) and match(v.id) then
      shop[#shop + 1] = { key = key, id = v.id, x = v.x, price = price, max = price - 1, score = price - v.x.minp, c1 = M(v.x.minp), c2 = M(price - v.x.minp), sub = "Kein Risiko", subc = GREEN }
    end
  end
  table.sort(shop, function(a, b) if a.score == b.score then return a.key < b.key end return a.score > b.score end)
  while #shop > 3 do tremove(shop) end
  add(makes, { head = "Herstellen", c1 = "Zutaten", c2 = "Gewinn/Stück" })
  add(shop, { head = "An Händler verkaufen", c1 = "Kostet", c2 = "Gewinn/Stück" })
  add(flips, { head = "Flippen", c1 = "Kaufen bis", c2 = "Gewinn gesamt" })
  local last = 0
  FF.VendorLoad(function(ready) if (tab == "tips" or tab == "vendor") and not stage and not FF.tour and (ready or GetTime() - last > 2) then last = GetTime(); refresh(ready) end end)
  return "", "", ""
end
function FF.TipFoot()
  if not next(FF.Known()) then return "Öffne einmal dein Berufsfenster, dann kommen deine Rezepte dazu." end
  local p = FF.PURSE[db.purse] or 0
  return "Ausgewählt für " .. M(p > 0 and math.min(p, GetMoney()) or GetMoney()) .. " und deine Rezepte."
end
-- Zeile für eine Variante aus dem eigenen Scan: der Schlüssel ist bekannt, sie lässt sich direkt kaufen
function FF.GreenRow(kind, v)
  local k = v.key
  return { key = kind .. "g" .. k.itemID .. ":" .. (k.itemLevel or 0) .. ":" .. k.itemSuffix, id = k.itemID, name = v.name, icon = v.icon, itemKey = k, found = true, green = true, x = v.x }
end
-- Angebote der Flips im Hintergrund prüfen, damit schon in der Liste echte Verkaufspreise stehen
FF.depth = {}
function FF.Probe()
  if FF.probing then return end
  FF.probing = true
  C_Timer.After(1, function()
    FF.probing = nil
    if not atAH or atNeutral or not db.autoscan or tab ~= "flips" or db.way ~= 1 or not f:IsShown() then FF.probe = nil return end
    local p, now = FF.probe, GetTime()
    if p and now - p.at < 5 then FF.Probe() return end
    FF.probe = nil
    if FF.Busy() or FF.find or not AH.IsThrottledMessageSystemReady() then FF.Probe() return end
    local d = table.remove(FF.queue or {}, 1)
    if not d then return end
    local key = d.itemKey or FF.KeyOf(d.id)
    if key and AH.GetItemKeyInfo(key) and not d.x.nextAt then
      FF.probe = { d = d, key = key, at = now }
      AH.SendSearchQuery(key, { { sortOrder = Enum.AuctionHouseSortOrder.Buyout, reverseSort = false } }, false)
    end
    FF.Probe()
  end)
end
function FF.Checked(d, x, check, queue)
  if db.way ~= 1 then return end
  if x.nextAt then return end
  d.guess, d.cc = true, GREY
  if d.sub then d.sub = d.sub .. ", geschätzt" else d.sub, d.subc = "geschätzt", GREY end
  if check then queue[#queue + 1] = { key = d.key, id = d.id, x = x, itemKey = d.itemKey, green = d.green, score = d.score } end
end
function FF.ProbeRead(isCommodity, id, key)
  local p = FF.probe
  if not p or p.key.itemID ~= id then return end
  if key and ((key.itemSuffix or 0) ~= (p.key.itemSuffix or 0) or p.d.green and (key.itemLevel or 0) ~= (p.key.itemLevel or 0)) then return end
  FF.probe = nil
  local d = p.d
  local t = FF.ReadOffers(isCommodity, id, key or p.key)
  if t[1] then d.x.minp = t[1][1] end
  FF.Depth(d.x, t, d.green, GetTime())
  if d.green then FF.depth[d.key] = d.x end
  FF.probed = (FF.probed or 0) + 1
  -- nicht nach jedem Item neu zeichnen, sonst springt die Liste
  if tab == "flips" and not FF.Busy() and (FF.probed % 5 == 0 or #FF.queue == 0) then refresh(sel == nil) end
end
function build.flips(match)
  local queue, check = {}, atAH and not atNeutral and db.autoscan and db.way == 1
  local s = FF.FSORT[db.fsort] or FF.FSORT[1]
  local from, budget, now = db.way == 2 and FF.neutral or FF.items, BUDGET[db.budget], GetTime()
  for id in pairs(from) do
    if not (done["f" .. id] and now - done["f" .. id] < 900) then
      local fl = FF.Flip(id, db.way)
      local good = fl and fl.profit >= 500 and fl.buy <= fl.max
      if fl and (good or sel and sel.key == "f" .. id) and (budget == 0 or fl.buy <= budget) and (db.risk or not fl.risky) and match(id) then
        local note = FF.Note(id)
        fl.each = fl.sold
        data[#data + 1] = { key = "f" .. id, id = id, score = s[3](fl), c1 = M(fl.max), c2 = s[4] and s[4](fl) or M(fl.profit), cc = fl.risky and GREY or GOLD, sub = not good and "lohnt sich nicht" or note or "Risiko " .. FF.RISK[fl.risk][1], subc = not good and RED or note and PEACH or FF.RCOLOR[fl.risk] }
        FF.Checked(data[#data], from[id], check, queue)
      end
    end
  end
  -- grüne Ausrüstung mit Namenszusatz, nur wenn wenigstens 10 Silber Gewinn drin sind
  -- aus dem eigenen Scan, sonst aus den stündlichen Preisen
  local function green(v, d, each)
    local fl = FF.Flip(v.id, 1, nil, v.x)
    if done[d.key] and now - done[d.key] < 900 then return end
    local good = fl and fl.profit >= 300 and fl.profit <= fl.buy * 3 and fl.buy <= fl.max
    if fl and (good or sel and sel.key == d.key) and (budget == 0 or fl.buy <= budget) and match(v.id, nameOf(d)) then
      fl.each = each
      d.score = s[3](fl); d.c1 = M(fl.max); d.c2 = s[4] and s[4](fl) or M(fl.profit); d.cc = fl.risky and GREY or GOLD
      d.sub = not good and "lohnt sich nicht" or "grün, Risiko hoch"; d.subc = RED
      data[#data + 1] = d
      if d.itemKey then FF.Checked(d, d.x, check, queue) else d.guess, d.cc = true, GREY; d.sub = d.sub .. ", geschätzt" end
    end
  end
  if db.greens and db.way == 1 and FF.greens then
    for _, v in ipairs(FF.greens) do green(v, FF.GreenRow("f", v), v.x.sold / 5) end
  elseif db.greens and db.way == 1 then
    for _, v in ipairs(FF.Variants()) do
      green(v, { key = "f" .. v.id .. ":" .. v.no, id = v.id, no = v.no, link = v.link, x = v.x }, v.each)
    end
  end
  -- geprüfte zuerst, alles andere ist nur geschätzt
  local function order(a, b)
    if (a.guess or false) ~= (b.guess or false) then return not a.guess end
    if a.score == b.score then return a.key < b.key end
    return a.score > b.score
  end
  table.sort(data, order); table.sort(queue, order)
  while #queue > 40 do table.remove(queue) end
  FF.queue = queue
  if #queue > 0 then FF.Probe() end
  return "Item", "Kaufen bis", s[2]
end
-- Freie Suche im ganzen Auktionshaus. FF.find = { q, rows, busy }; jede Variante eines Items ist eine eigene Zeile
function build.found()
  for _, r in ipairs(FF.find.rows) do
    local k, info = r.itemKey, AH.GetItemKeyInfo(r.itemKey)
    local x = (k.itemSuffix or 0) == 0 and FF.items[k.itemID] or nil
    if not x and info then local v, known = FF.Variant(k.itemID, nil, info.itemName); x = known and v or nil end
    local cheap = x and r.minPrice <= x.mkt * 0.8
    data[#data + 1] = { key = "s" .. k.itemID .. ":" .. (k.itemLevel or 0) .. ":" .. (k.itemSuffix or 0), id = k.itemID, name = info and info.itemName, icon = info and info.iconFileID, itemKey = k, found = true, x = x, plain = (k.itemSuffix or 0) == 0,
      c1 = tostring(r.totalQuantity), c2 = M(r.minPrice), minPrice = r.minPrice, sub = cheap and "günstig" or nil, subc = GREEN }
  end
  return "Item", "Angeboten", "Ab"
end
function FF.Search()
  local q = strtrim(search:GetText())
  if q == "" then return end
  if not atAH then say("Öffne zuerst das Auktionshaus.") return end
  cancelQuote(); search:ClearFocus(); FF.StopScan()
  FF.find = { q = q, rows = {}, busy = true }; tab, sel, live, offset = "buy", nil, nil, 0
  FF.SendBrowse(q); refresh()
end
function FF.Found(results, new)
  local s = FF.find
  if new then s.rows = {} end
  for _, r in ipairs(results or {}) do if r.minPrice and r.minPrice > 0 and r.totalQuantity > 0 then s.rows[#s.rows + 1] = r end end
  s.busy = not AH.HasFullBrowseResults() and #s.rows < 500
  if s.busy then if AH.IsThrottledMessageSystemReady() then AH.RequestMoreBrowseResults() else s.more = true end end
  if tab == "buy" and not stage then refresh(sel == nil) end
end
function FF.EndSearch() if FF.find then cancelQuote(); FF.find = nil; sel, live, offset = nil, nil, 0 end end
function build.buy(match)
  if FF.find then return build.found() end
  local sum = 0
  for i, e in ipairs(FF.List().items) do
    local x = FF.items[e.id]
    sum = sum + (x and x.mkt * e.n or 0)
    if match(e.id) then
      local dir = x and x.dir or 0
      data[#data + 1] = { key = "b" .. e.id, id = e.id, n = e.n, max = e.max, index = i, c1 = tostring(e.n), c2 = x and M(x.mkt * e.n) or "–", sub = (dir == 1 or dir == 2) and "wird wohl billiger" or (dir == 5 or dir == 6) and "wird wohl teurer" or nil, subc = dir <= 2 and GREEN or PEACH }
    end
  end
  if #data > 0 then data[#data + 1] = { head = "Alles zusammen", c2 = M(sum) } end
  return "Material", "Anzahl", "Zusammen"
end
function build.tour()
  local keep, tour, now = data, FF.tour, {}
  data, FF.tour = {}, {}
  build.sell(function() return true end)
  local cost, worth, n, under = 0, 0, 0, 0
  for _, d in ipairs(data) do if d.auction then under = under + 1; cost = cost + (atAH and AH.GetCancelCost(d.auction) or 0) elseif not d.head then n = n + 1; worth = worth + d.score end end
  data, FF.tour = {}, nil
  build.tips(function() return true end)
  local tips = #data
  data, FF.tour = keep, tour; FF.tourAll = under + n + tips
  data[1] = { key = "r1", name = "Unterbotenes abbrechen", icon = "Interface\\Icons\\INV_Misc_Note_01", c1 = tostring(under), c2 = M(cost), what = "Kosten zusammen", title = "Wozu?", body = "Jemand bietet billiger an. Du bekommst die Ware per Post zurück und kannst sie neu einstellen." }
  data[2] = { key = "r2", name = "Taschen verkaufen", icon = "Interface\\Icons\\INV_Misc_Bag_08", c1 = tostring(n), c2 = M(worth), what = "Wert zusammen", title = "Was dabei ist", body = "Nicht dabei: Ware von deiner Liste, für Feiertage, unter Einkaufspreis oder mit steigendem Preis." }
  data[3] = { key = "r3", name = "Empfehlungen kaufen", icon = "Interface\\Icons\\INV_Misc_Coin_01", c1 = tostring(tips), c2 = M(FF.tipCost), what = "Einsatz zusammen", title = "Was dabei ist", body = "Die Liste aus „Empfehlung“ mit dem Budget, das dort eingestellt ist." }
  return "Schritt", "Anzahl", "Gold"
end
function build.vendor(match)
  local shop, now = db.vmode == 2, GetTime()
  -- Varianten aus dem eigenen Scan sind frischer und direkt kaufbar
  if FF.scanned and not shop then
    for _, r in pairs(FF.scanned) do
      local price = db.vendor[r.key.itemID]
      if price and r.minp < price then
        local info = AH.GetItemKeyInfo(r.key)
        local d = FF.GreenRow("v", { key = r.key, name = info and info.itemName, icon = info and info.iconFileID, x = { minp = r.minp, mkt = r.minp, target = r.minp, sold = 0, dir = 0, lo = 0, hi = 0, qty = r.qty, rare = true } })
        d.price, d.max, d.score = price, price - 1, price - r.minp
        if not (done[d.key] and now - done[d.key] < 900) and match(d.id, d.name) then d.c1, d.c2, d.sub, d.subc = M(price), M(d.score), "grün mit Zusatz", GREEN; data[#data + 1] = d end
      end
    end
  end
  for _, v in ipairs(FF.VendorStock()) do
    local price = (shop and db.merchant or db.vendor)[v.id]
    local key = "v" .. v.id .. ":" .. (v.no or "")
    if price and v.x.minp > 0 and v.x.minp < price and not (v.no and (shop or FF.scanned)) and not (done[key] and now - done[key] < 900) then
      local d = { key = key, id = v.id, no = v.no, link = v.link, x = v.x, price = price, max = price - 1, shop = shop, score = price - v.x.minp }
      if match(v.id, v.no and nameOf(d) or nil) then
        d.c1, d.c2 = M(price), M(d.score); if v.no then d.sub, d.subc = "grün mit Zusatz", GREEN end
        data[#data + 1] = d
      end
    end
  end
  table.sort(data, function(a, b) if a.score == b.score then return a.key < b.key end return a.score > b.score end)
  if not shop then
    local last = 0
    FF.VendorLoad(function(ready) if (tab == "tips" or tab == "vendor") and not stage and not FF.tour and (ready or GetTime() - last > 2) then last = GetTime(); refresh(ready) end end)
  end
  return "Item", shop and "Händler kostet" or "Händler zahlt", shop and "Du sparst" or "Gewinn"
end
function build.sell(match)
  local fest = FF.tour and FF.Fest()
  local under, rest = {}, {}
  for _, o in ipairs(owned) do
    local low = FF.low[o.id]
    o.under = o.plain and low ~= nil and low < o.price
    if match(o.id) and not (o.under and skipped[o.key]) then
      o.c1, o.c2, o.cc = tostring(o.n), M(o.price), WHITE
      o.sub, o.subc = o.under and "unterboten um " .. M(o.price - low) or nil, RED
      table.insert(o.under and under or rest, o)
    end
  end
  local seen, bags = {}, {}
  for bag = 0, 5 do
    for slot = 1, C_Container.GetContainerNumSlots(bag) do
      local c = C_Container.GetContainerItemInfo(bag, slot)
      if c and not c.isBound and match(c.itemID) and not skipped["s" .. c.hyperlink] then
        local loc = ItemLocation:CreateFromBagAndSlot(bag, slot)
        if not atAH or AH.IsSellItemValid(loc, false) then
          local d = seen[c.hyperlink]
          if d then d.n = d.n + c.stackCount
          else
            local v, known = FF.Variant(c.itemID, c.hyperlink, c.hyperlink:match("%[(.-)%]"))
            local x = known and v or FF.items[c.itemID] or v
            d = { key = "s" .. c.hyperlink, link = c.hyperlink, id = c.itemID, n = c.stackCount, name = c.hyperlink:match("%[(.-)%]"), loc = loc, itemKey = atAH and AH.GetItemKeyFromItem(loc) or nil, x = x }
            seen[c.hyperlink] = d; bags[#bags + 1] = d
          end
        end
      end
    end
  end
  if FF.tour then local t = {}; for _, d in ipairs(bags) do if FF.TourSells(d, fest) then t[#t + 1] = d end end bags, rest = t, {} end
  for _, d in ipairs(bags) do
    local x = d.x
    d.c1, d.c2, d.score = tostring(d.n), x and M(x.minp or x.target) or "–", x and (x.minp or x.target) * d.n or 0
    if x and (x.dir == 1 or x.dir == 2) then d.sub, d.subc = "fällt wohl, jetzt verkaufen", RED elseif x and x.dir >= 5 then d.sub, d.subc = "steigt wohl, warten", GREEN end
  end
  table.sort(bags, function(a, b) if a.score == b.score then return a.key < b.key end return a.score > b.score end)
  FF.sellHeads = (#under > 0 and 1 or 0) + (#bags > 0 and 1 or 0)
  local function add(t, h) if #t > 0 then data[#data + 1] = h; for _, d in ipairs(t) do data[#data + 1] = d end end end
  add(under, { head = "Unterboten", c1 = "Anzahl", c2 = "Dein Preis" }); add(bags, { head = "In deinen Taschen", c1 = "Anzahl", c2 = "Einstellen für" }); add(rest, { head = "Eingestellt", c1 = "Anzahl", c2 = "Dein Preis" })
end
function build.craft(match)
  for _, r in ipairs(FF.recipes) do
    if (not prof or r.prof == prof) then
      local name = r.id == 0 and (C_Spell.GetSpellName(r.spell) or "Verzauberung") or nil
      if match(r.id > 0 and r.id or nil, name) then
        local cost, profit, usual = FF.Craft(r)
        -- überteuerte Angebote sollen die Liste nicht anführen: sortiert wird dann nach dem üblichen Preis
        local rank = usual and profit and FF.Net(usual * r.qty) - cost or profit
        local sold = FF.items[r.id] and FF.items[r.id].sold or 0
        data[#data + 1] = { key = "c" .. r.spell .. "-" .. r.id, id = r.id > 0 and r.id or nil, name = name, recipe = r, score = rank and (rank > 0 and rank * math.min(sold, 5) or rank) or -math.huge, c1 = cost and M(cost) or "–", c2 = profit and M(profit) or "–", cc = profit and (profit < 0 and RED or GOLD) or GREY, sub = not cost and "Zutat nicht im AH" or profit and sold < 1 and "wird kaum gekauft" or usual and "sonst viel billiger" or nil }
      end
    end
  end
  table.sort(data, function(a, b) if a.score == b.score then return a.key < b.key end return a.score > b.score end)
  return "Rezept", "Material", "Gewinn"
end
function build.chart(match)
  for id, x in pairs(FF.items) do
    local dir = FF.DIR[x.dir]
    if (trend == 0 or dir and dir[2] == trend) and (dir or FF.history[id]) and match(id) then
      local w, c = word(x)
      data[#data + 1] = { key = "k" .. id, id = id, score = x.mkt * x.sold, mkt = x.mkt, sold = x.sold, dir = x.dir, c1 = M(x.mkt), c2 = w, cc = c }
    end
  end
  local s = SORT[db.sort] or SORT[1]
  for _, d in ipairs(data) do d.v = s[2](d) end
  table.sort(data, function(a, b) if a.v ~= b.v then return a.v > b.v end if a.score ~= b.score then return a.score > b.score end return a.id < b.id end)
  return "Item", "Marktwert", "Nächste 3 Tage"
end
function build.book(match)
  FF.report = FF.Report(db.days)
  for i, e in ipairs(FF.report.items) do
    if match(e.id, e.name) then
      local free = e.cost == 0 and e.profit == 0
      data[#data + 1] = { key = "l" .. i, id = e.id, name = not e.id and e.name or nil, c1 = tostring(e.n), c2 = free and M(e.own) or (e.profit > 0 and "+" or "") .. M(e.profit), cc = free and WHITE or e.profit < 0 and RED or GOLD, sub = free and "ohne Einkauf" or "gekauft für " .. M(e.cost) }
    end
  end
  return "Item", "Verkauft", "Gewinn"
end
function build.news()
  local now = GetServerTime()
  local function day(t) return date("%d.%m.", t) end
  local function add(t, h) if #t > 0 then data[#data + 1] = { head = h }; for _, d in ipairs(t) do data[#data + 1] = d end end end
  local cal, news = {}, {}
  for i, e in ipairs(FF.calendar) do
    cal[#cal + 1] = { key = "e" .. i, name = e.title, icon = e.icon, wide = true, c2 = e.from <= now and "läuft" or "in " .. math.ceil((e.from - now) / 86400) .. " Tagen", cc = e.from <= now and GREEN or SOFT, sub = day(e.from) .. " bis " .. day(e.to), ids = e.ids, kind = "Feiertag im Spiel", body = e.text or "Zu diesem Ereignis kenne ich keine Auswirkung auf Preise.", span = day(e.from) .. " bis " .. day(e.to) }
  end
  for i, n in ipairs(D.news or {}) do
    if now <= n[2] then news[#news + 1] = { key = "n" .. i, name = n[3], icon = 134939, wide = true, c2 = day(n[1]), cc = SOFT, sub = #n[4] > 0 and #n[4] .. (#n[4] == 1 and " Item betroffen" or " Items betroffen") or nil, ids = n[4], kind = "Was sich ändert", body = n[3], span = "Meldung vom " .. day(n[1]) } end
  end
  add(news, "Patchnotes und Ankündigungen"); add(cal, "Feiertage im Spielkalender")
end

-- Reiter unter „Einkaufen“: die eigene Liste und je Bauvorhaben einer
local bar = CreateFrame("Frame", nil, mid); bar:SetSize(500, 30); bar:SetPoint("TOPLEFT", 20, -62)
local chips = {}
local function chip(i, name, w, on, fn, del)
  local c = chips[i]
  if not c then
    c = CreateFrame("Button", nil, bar); c.bg = fill(c, WHITE); c.bg:SetAllPoints()
    c.mark = fill(c, GOLD, 1, "ARTWORK"); c.mark:SetPoint("BOTTOMLEFT", 0, 0); c.mark:SetHeight(2)
    c.label = text(c, 13, WHITE); c.label:SetPoint("LEFT", 10, 0)
    c.x = link(c, nil); c.x:SetPoint("RIGHT", -8, 0); c.x:Set("x"); c.x:SetWidth(18)
    chips[i] = c
  end
  c:SetSize(w, 30); c.mark:SetWidth(w); c.mark:SetShown(on); c.label:SetWidth(w - (del and 34 or 16)); c.label:SetText(name); color(c.label, on and WHITE or SOFT)
  local b = on and 0.17 or 0.11; c.bg:SetColorTexture(b, b + 0.01, b + 0.03, 1)
  c.x:SetShown(del ~= nil); c.x:SetScript("OnClick", del); c:SetScript("OnClick", fn); c:Show()
  return c
end
local function strip()
  local jobs, home, hi = {}, FF.Home()
  for i = #db.lists, 1, -1 do if db.lists[i].build then jobs[#jobs + 1] = i end end
  local on = tab == "buy" and #jobs > 0 and not FF.find
  bar:SetShown(on); ROWS = on and 10 or 11
  head:ClearAllPoints(); head:SetPoint("TOPLEFT", 20, on and -96 or -66)
  for i, r in ipairs(rows) do r:ClearAllPoints(); r:SetPoint("TOPLEFT", 20, (on and -130 or -100) - (i - 1) * ROWH) end
  for _, c in ipairs(chips) do c:Hide() end
  if not on then return end
  local function go(i) return function() cancelQuote(); db.cur, offset, sel, live = i, 0, nil, nil; refresh(true) end end
  -- drei Bau-Reiter passen nebeneinander; der offene ist immer dabei, die übrigen stehen im Menü
  local show, rest = {}, {}
  for _, i in ipairs(jobs) do if i == db.cur or #show < ((db.cur == hi or #show > 0 and show[1] == db.cur) and 3 or 2) then show[#show + 1] = i else rest[#rest + 1] = i end end
  while #show > 3 do rest[#rest + 1] = tremove(show, 1) end
  local more = #rest > 0
  local x, w = 114, math.min(170, ((more and 446 or 500) - 114 - (#show - 1) * 4) / #show)
  chip(1, home.name, 110, db.cur == hi, go(hi)):SetPoint("TOPLEFT", 0, 0)
  for k, i in ipairs(show) do
    chip(k + 1, db.lists[i].name, w, db.cur == i, go(i), function() cancelQuote(); local cur = db.cur; local l = db.lists[cur]; FF.RemoveList(i); if i ~= cur then for j, z in ipairs(db.lists) do if z == l then db.cur = j end end end sel, live, offset = nil, nil, 0; refresh(true) end):SetPoint("TOPLEFT", x, 0)
    x = x + w + 4
  end
  if more then
    local c; c = chip(#show + 2, "+" .. #rest, 46, false, function()
      local t = { { "Weitere Bauvorhaben" } }
      for _, i in ipairs(rest) do t[#t + 1] = { db.lists[i].name, go(i) } end
      menu(c, t)
    end); c:SetPoint("TOPLEFT", 454, 0)
  end
end

local EMPTY = { tips = "Gerade lohnt sich nichts sicher genug. Schau später noch einmal.", flips = "Gerade lohnt sich kein Flip. Der Dauer-Scan sucht weiter.", vendor = "Gerade ist nichts billiger als beim Händler.", buy = "Die Liste ist leer. Lege Items über „Auf die Einkaufsliste“ hinein.", sell = "Nichts Verkäufliches in den Taschen.", craft = "Kein Rezept gefunden.", chart = "Kein Item gefunden.", book = "Noch keine Verkäufe. Sie zählen ab jetzt, sobald du die Post abholst.", news = "Gerade keine Neuigkeiten." }
refresh = function(first)
  if not db or not f:IsShown() then return end
  for k, b in pairs(tabs) do b.bg:SetShown(k == tab); color(b.label, k == tab and WHITE or SOFT) end
  server.label:SetText(SETNAME[db.set] .. (faction == "horde" and ", Horde" or ", Allianz")); stand:SetText("Stand " .. date(GetServerTime() - FF.Stand() > 86400 and "%d.%m. %H:%M" or "%H:%M", FF.Stand()))
  data = {}
  strip()
  local q = search:GetText():lower()
  local a, b, c = build[tab](function(id, n) if q == "" then return true end n = n or itemName(id); return n ~= nil and n:lower():find(q, 1, true) ~= nil end)
  head.t:SetText(a or ""); head.c1:SetText(b or ""); head.c2:SetText(c or ""); hr:SetShown(a ~= nil)
  offset = math.max(0, math.min(offset, #data - ROWS))
  search:SetShown(tab ~= "news" and tab ~= "tour")
  L1:Show(); L2:Show(); L3:SetShown(tab == "flips"); search:SetWidth(tab == "flips" and 150 or 210)
  if tab == "tips" then local b = FF.PURSE[db.purse] or 0; L1:Set(scan and scan.n .. " Items …" or "Aktualisieren"); L2:Set("Budget: " .. (b == 0 and "mein Gold" or M(b)))
  elseif tab == "tour" then L1:Set("Einstellungen"); L2:Hide()
  elseif tab == "flips" then L3:Set((FF.FSORT[db.fsort] or FF.FSORT[1])[1]); L1:Set(FF.ScanText()); L2:Set("Filter")
  elseif tab == "vendor" then L1:Set(FF.ScanText()); L2:Set(db.vmode == 2 and "Einkaufen statt Händler" or "An Händler verkaufen")
  elseif tab == "sell" then L1:Set(FF.ScanText()); L2:Hide()
  elseif tab == "buy" and FF.find then L1:Set("Zurück zur Liste"); L2:Hide()
  elseif tab == "buy" then L1:Set("Import"); L2:Set("Liste: " .. FF.Home().name)
  elseif tab == "craft" then L1:Set(PROF[prof] or prof or "Alle Berufe"); L2:Hide()
  elseif tab == "chart" then L1:Set(trend == 0 and "Alle Prognosen" or trend < 0 and "Nur fallende" or "Nur steigende"); L2:Set((SORT[db.sort] or SORT[1])[1])
  elseif tab == "book" then L1:Set(db.days == 0 and "Alles" or "Letzte " .. db.days .. " Tage"); L2:Hide()
  else L1:Hide(); L2:Hide() end
  foot:SetText(#data == 0 and (q ~= "" and "Nichts gefunden. Namen laden beim ersten Suchen kurz nach." or EMPTY[tab]) or #data > ROWS and (offset + 1) .. " bis " .. math.min(#data, offset + ROWS) .. " von " .. #data .. ", weiter mit dem Mausrad" or "")
  ph:SetText(tab == "buy" and "Alles im AH suchen" or "Item suchen")
  if tab == "buy" and FF.find then foot:SetText(FF.find.busy and "Sucht nach „" .. FF.find.q .. "“ …" or #data == 0 and "Nichts im Angebot für „" .. FF.find.q .. "“." or #data .. " Treffer für „" .. FF.find.q .. "“" .. (#data > ROWS and ", weiter mit dem Mausrad" or ""))
  elseif tab == "buy" and q ~= "" then foot:SetText("Eingabetaste drücken, um das ganze Auktionshaus zu durchsuchen.") end
  if tab == "flips" and FF.queue and #FF.queue > 0 and #data <= ROWS then foot:SetText("Prüft die Angebote, noch " .. #FF.queue .. " …")
  elseif tab == "flips" and FF.queue and #FF.queue > 0 then foot:SetText((offset + 1) .. " bis " .. math.min(#data, offset + ROWS) .. " von " .. #data .. ", prüft noch " .. #FF.queue .. " Angebote …") end
  if tab == "tips" and q == "" and not FF.tour and (#data <= ROWS or not next(FF.Known())) then foot:SetText((#data == 0 and "Gerade lohnt sich nichts sicher genug. " or "") .. FF.TipFoot()) end
  if tab == "vendor" and q == "" then
    if db.vmode == 2 then if not next(db.merchant) then foot:SetText("Öffne einmal einen Händler, dann merkt sich das Addon seine Preise.") end
    elseif FF.vendorLeft then foot:SetText("Händlerpreise werden geladen, noch " .. FF.vendorLeft .. " …") end
  end
  local hint = atAH and db.key ~= "" and (db.key == "MOUSEWHEELDOWN" and "Mausrad rechts im Fenster" or FF.KeyName()) .. " = gelber Knopf"
  if tab == "tour" then foot:SetText(FF.tourText or hint and hint .. ". So gehst du alles nacheinander durch." or "Öffne das Auktionshaus, um loszulegen.")
  elseif FF.tour then foot:SetText("Rundgang, noch " .. (tab == "tips" and #data .. " Empfehlungen" or #data - (FF.sellHeads or 0) .. " Posten") .. (hint and ". " .. hint or "") .. ".") end
  -- Auswahl behalten oder auf die erste Zeile setzen
  if sel then
    local found
    for i, d in ipairs(data) do if d.key == sel.key then found = d; if d ~= sel then d.itemKey, d.own = sel.itemKey, sel.own; sel = d end sel.pos = i break end end
    if not found and not stage then sel, live = nil, nil end
  end
  if not sel and first then for i, d in ipairs(data) do if not d.head then FF.Select(d, i) return end end end
  render(); detail()
end
search:SetScript("OnTextChanged", function() ph:SetShown(search:GetText() == ""); if FF.find and strtrim(search:GetText()) ~= FF.find.q then FF.EndSearch() end offset = 0; refresh() end)
search:SetScript("OnEnterPressed", function() if tab == "buy" then FF.Search() else search:ClearFocus() end end)

-- ---------- Import ----------
local import = CreateFrame("Frame", nil, blocker); import:SetSize(420, 150); import:SetPoint("CENTER", 0, 0); import:EnableMouse(true); import:Hide()
fill(import, { 0.13, 0.145, 0.165 }):SetAllPoints()
local iT = text(import, 14, WHITE); iT:SetPoint("TOPLEFT", 20, -18); iT:SetText("Listen-Code einfügen (Strg+V)")
local code = input(import, 380, 35); code:SetPoint("TOPLEFT", 20, -46); code:SetMaxLetters(0)
local function hideImport() import:Hide(); blocker:Hide() end
local iOk = flat(import, 185, 35, 13.5, { 0.94, 0.77, 0.33 }, { 0.09, 0.08, 0.04 }, function()
  local l = FF.ParseList(code:GetText())
  if not l then say("Der Code ist nicht lesbar. Kopiere ihn noch einmal.") return end
  db.lists[#db.lists + 1] = l; db.cur = #db.lists; hideImport(); sel = nil; refresh(true)
end)
local iNo = flat(import, 185, 35, 13.5, { 0.2, 0.215, 0.24 }, WHITE, hideImport)
iOk:SetPoint("BOTTOMLEFT", 20, 18); iNo:SetPoint("BOTTOMRIGHT", -20, 18); iOk.label:SetText("Übernehmen"); iNo.label:SetText("Abbrechen")
blocker:SetScript("OnHide", function() import:Hide(); pop:Hide() end); blocker:SetScript("OnShow", function() pop:SetShown(not import:IsShown()) end)

-- ---------- Knöpfe oben rechts ----------
local ownQuery
local function startScan(quiet)
  if not atAH then if not quiet then say("Öffne zuerst das Auktionshaus.") end return end
  if scan or quiet and FF.find then return end
  FF.armed = db.autoscan
  if FF.find then FF.find.busy = false end
  scan = { key = db.set .. "-" .. (atNeutral and "neutral" or faction), p = {}, n = 0, v = {}, loop = quiet == "loop" }
  send(function() ownQuery = true; AH.SendBrowseQuery({ searchString = "", sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Name, reverseSort = false } }, filters = {}, itemClassFilters = {} }); ownQuery = false end)
  refresh()
end
function FF.Scanning() return scan ~= nil and not scan.loop end
L1:SetScript("OnClick", function()
  if tab == "tips" then
    -- unterwegs liegen die neuen Preise des Updaters bereit, das Spiel liest sie nur beim Neuladen der Oberfläche
    if atAH then startScan() else ReloadUI() end
  elseif tab == "tour" then
    local t = { { "Taste für den gelben Knopf" } }
    for _, k in ipairs(FF.KEYS) do t[#t + 1] = { k[2], function() db.key = k[1]; FF.SetKey(); refresh() end, db.key == k[1] } end
    t[#t + 1] = { "Automatik" }
    t[#t + 1] = { db.autoscan and "Dauer-Scan: an" or "Dauer-Scan: aus", function() db.autoscan = not db.autoscan; if db.autoscan and atAH then FF.armed = true; FF.LoopScan(1) end end, db.autoscan }
    menu(L1, t)
  elseif tab == "flips" or tab == "sell" or tab == "vendor" then startScan()
  elseif tab == "buy" and FF.find then FF.EndSearch(); search:SetText(""); refresh(true)
  elseif tab == "buy" then import:Show(); blocker:Show(); pop:Hide(); code:SetText(""); code:SetFocus()
  elseif tab == "craft" then
    local t, seen = { { "Alle Berufe", function() prof = nil; sel = nil; offset = 0; refresh(true) end, not prof } }, {}
    for _, r in ipairs(FF.recipes) do if not seen[r.prof] then seen[r.prof] = true; t[#t + 1] = { PROF[r.prof] or r.prof, function() prof = r.prof; sel = nil; offset = 0; refresh(true) end, prof == r.prof } end end
    menu(L1, t)
  elseif tab == "chart" then
    local t = {}
    for _, e in ipairs({ { 0, "Alle Prognosen" }, { -1, "Nur fallende" }, { 1, "Nur steigende" } }) do t[#t + 1] = { e[2], function() trend = e[1]; sel = nil; offset = 0; refresh(true) end, trend == e[1] } end
    menu(L1, t)
  else
    local t = {}
    for _, e in ipairs({ { 7, "Letzte 7 Tage" }, { 30, "Letzte 30 Tage" }, { 0, "Alles" } }) do t[#t + 1] = { e[2], function() db.days = e[1]; offset = 0; refresh() end, db.days == e[1] } end
    menu(L1, t)
  end
end)
L2:SetScript("OnClick", function()
  local t = {}
  local function again() cancelQuote(); sel = nil; offset = 0; refresh(true) end
  if tab == "tips" then
    t[1] = { "Budget für den Einkauf" }
    for i, b in ipairs(FF.PURSE) do t[#t + 1] = { b == 0 and "mein Gold" or M(b), function() db.purse = i; again() end, db.purse == i } end
    menu(L2, t) return
  end
  if tab == "vendor" then
    for i, n in ipairs({ "An Händler verkaufen", "Einkaufen statt Händler" }) do t[i] = { n, function() db.vmode = i; again() end, (db.vmode or 1) == i } end
    menu(L2, t) return
  end
  if tab == "flips" then
    t[1] = { "Wo kaufen und verkaufen" }
    for i, w in ipairs(WAY) do t[#t + 1] = { w, function() db.way = i; again() end, db.way == i } end
    t[#t + 1] = { "Höchstpreis pro Stück" }
    for i, b in ipairs(BUDGET) do t[#t + 1] = { b == 0 and "egal" or "bis " .. M(b), function() db.budget = i; again() end, db.budget == i } end
    t[#t + 1] = { "Sonstiges" }
    t[#t + 1] = { db.risk and "Hohes Risiko: sichtbar" or "Hohes Risiko: ausgeblendet", function() db.risk = not db.risk; again() end, db.risk }
    t[#t + 1] = { db.greens and "Grüne mit Zusatz: sichtbar" or "Grüne mit Zusatz: ausgeblendet", function() db.greens = not db.greens; again() end, db.greens }
    t[#t + 1] = { db.autoscan and "Dauer-Scan: an" or "Dauer-Scan: aus", function() db.autoscan = not db.autoscan; if db.autoscan and atAH then FF.armed = true; FF.LoopScan(1) end refresh() end, db.autoscan }
  elseif tab == "chart" then
    t[1] = { "Sortieren nach" }
    for i, s in ipairs(SORT) do t[#t + 1] = { s[1], function() db.sort = i; again() end, (db.sort or 1) == i } end
  else
    for i, l in ipairs(db.lists) do if not l.build then t[#t + 1] = { l.name, function() db.cur = i; again() end, db.cur == i } end end
    t[#t + 1] = { "Liste bearbeiten" }
    t[#t + 1] = { "Neue Liste anlegen", function() db.lists[#db.lists + 1] = { name = "Liste " .. (#t - 1), items = {} }; db.cur = #db.lists; again() end }
    t[#t + 1] = { "„" .. FF.List().name .. "“ löschen", function() menu(L2, { { "Wirklich löschen?" }, { "Ja, löschen", function() FF.RemoveList(db.cur); again() end }, { "Nein", function() end } }) end }
  end
  menu(L2, t)
end)

L3:SetScript("OnClick", function()
  local t = { { "Sortieren nach" } }
  for i, s in ipairs(FF.FSORT) do t[#t + 1] = { s[1], function() cancelQuote(); db.fsort = i; sel = nil; offset = 0; refresh(true) end, db.fsort == i } end
  menu(L3, t)
end)
-- Klick auf die Spaltenköpfe sortiert, ein zweiter Klick dreht um
for i, e in ipairs({ { 300, 4, 5, 6, 1 }, { 400, 2, 3, 2, 3 } }) do
  local b = CreateFrame("Button", nil, head); b:SetSize(95, 34); b:SetPoint("LEFT", e[1], 0)
  b:SetScript("OnClick", function() if tab == "chart" then db.sort = db.sort == e[2] and e[3] or e[2] elseif tab == "flips" then db.fsort = db.fsort == e[4] and e[5] or e[4] else return end cancelQuote(); sel = nil; offset = 0; refresh(true) end)
  FF["head" .. i] = b
end

-- ---------- Scan: günstigster Preis jedes Items im offenen Auktionshaus ----------
-- Nächste Seite holen. Ein Kauf geht vor, der Scan wartet so lange.
function FF.MorePages(ready)
  if not scan or not atAH then return end
  if stage and (FF.held or 0) < 20 then FF.held = (FF.held or 0) + 1; C_Timer.After(0.5, function() FF.MorePages() end) return end
  FF.held = 0
  if ready or AH.IsThrottledMessageSystemReady() then AH.RequestMoreBrowseResults()
  else scan.more = true end
end
-- Dauer-Scan: 20 Sekunden nach dem letzten Durchgang kommt der nächste, solange das Fenster offen ist
function FF.LoopScan(wait)
  FF.loopId = (FF.loopId or 0) + 1
  local id = FF.loopId
  C_Timer.After(wait or 20, function()
    if id ~= FF.loopId or not atAH or not db.autoscan then return end
    local held = tab == "flips" and FF.queue and #FF.queue > 0 and (FF.waited or 0) < 12
    if scan or stage or FF.find or not f:IsShown() or held then FF.waited = (FF.waited or 0) + (held and 1 or 0); FF.LoopScan(5) else FF.waited = 0; startScan("loop") end
  end)
end
-- Grüne mit Zusatz aus dem Scan. Erst grob über den Verkaufsschnitt aussieben, dann in kleinen Schritten die Namen auflösen.
function FF.FindGreens(list)
  local todo, out, i, round, again = {}, {}, 0, 1, {}
  for _, r in pairs(list) do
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
    if (tab == "flips" or tab == "vendor") and not stage then refresh(sel == nil) end
  end
  step()
end
local function scanStep(results)
  if not scan then return end
  for _, r in ipairs(results or {}) do
    local id = r.itemKey.itemID
    if r.minPrice and r.minPrice > 0 and r.itemKey.itemSuffix == 0 and r.totalQuantity > 0 then
      if not scan.p[id] then scan.n = scan.n + 1 end
      if r.minPrice < (scan.p[id] or math.huge) then scan.p[id] = r.minPrice; FF.keys[id] = r.itemKey end
    elseif r.minPrice and r.minPrice > 0 and r.totalQuantity > 0 then
      local k = id .. ":" .. (r.itemKey.itemLevel or 0) .. ":" .. r.itemKey.itemSuffix
      scan.v[k] = { key = r.itemKey, minp = r.minPrice, qty = r.totalQuantity }
    end
  end
  if tab == "flips" or tab == "sell" or tab == "vendor" then L1:Set(FF.ScanText()) end
  if AH.HasFullBrowseResults() then
    local t = {}
    for id, p in pairs(scan.p) do t[#t + 1] = id .. ":" .. p end
    db.scans[scan.key] = { ts = GetServerTime(), data = table.concat(t, ";") }
    local s = scan
    scan = nil
    if s.loop then
      FF.Merge(atNeutral and FF.neutral or FF.items, s.p, GetTime())
      if not atNeutral then for id, p in pairs(s.p) do FF.low[id] = p end end
    else
      say("Scan fertig: " .. s.n .. " Items mit frischen Preisen.")
      done, skipped = {}, {}; FF.Load(db.set .. "-" .. faction)
    end
    if not atNeutral then FF.scanned = s.v; FF.FindGreens(s.v) end
    if db.autoscan then FF.LoopScan() end
    if not stage then refresh(sel == nil) end
  else FF.MorePages() end
end
function FF.SendBrowse(q)
  send(function() ownQuery = true; AH.SendBrowseQuery({ searchString = q, sorts = { { sortOrder = Enum.AuctionHouseSortOrder.Price, reverseSort = false } }, filters = {}, itemClassFilters = {} }); ownQuery = false end)
end
function FF.Busy() return scan ~= nil or stage ~= nil or pending ~= nil end
function FF.StopScan() scan = nil; if db.autoscan and atAH then FF.LoopScan() end end
function FF.ScanText() return scan and (scan.loop and "Dauer-Scan läuft" or scan.n .. " Items …") or db.autoscan and FF.armed and atAH and "Dauer-Scan an" or "AH scannen" end
local function scanStop() if scan then scan = nil; refresh() end end
-- Sucht der Spieler selbst, gehören die Ergebnisse nicht mehr zum Scan
local function foreign() if FF.find and FF.find.busy and not ownQuery then FF.find.busy = false end if scan and not ownQuery then local loop = scan.loop; scanStop(); if db.autoscan then FF.LoopScan(120) elseif not loop then say("Scan beendet, weil du selbst suchst. Mit „AH scannen“ startest du ihn neu.") end end end
hooksecurefunc(AH, "SendBrowseQuery", foreign); hooksecurefunc(AH, "SearchForFavorites", foreign)

-- ---------- Post ----------
local mailOpen, mailBtn, taking, tries, lastMail
local function pattern(s) return s and "^" .. s:gsub("([%(%)%.%%%+%-%*%?%[%^%$])", "%%%1"):gsub("%%%%s", ".+") .. "$" end
local SUBJECTS = { pattern(AUCTION_EXPIRED_MAIL_SUBJECT), pattern(AUCTION_REMOVED_MAIL_SUBJECT), pattern(AUCTION_SOLD_MAIL_SUBJECT), pattern(AUCTION_WON_MAIL_SUBJECT) }
local function auctionMail(i)
  local _, _, _, subject, money, cod, _, count = GetInboxHeaderInfo(i)
  if (cod or 0) > 0 or (money or 0) == 0 and (count or 0) == 0 then return false end
  local kind = GetInboxInvoiceInfo(i)
  if kind == "seller" or kind == "buyer" then return true, count end
  if kind then return false end
  for _, p in pairs(SUBJECTS) do if subject and subject:find(p) then return true, count end end
  return false
end
local function idOf(name)
  if db.names[name] then return db.names[name] end
  for id in pairs(FF.items) do if names[id] == name then return id end end
  if C_Item.GetItemInfoInstant then return (C_Item.GetItemInfoInstant(name)) end
end
local recorded = {}
-- läuft bei jedem Entnehmen mit, auch wenn du Post von Hand holst
local function record(i)
  local _, _, _, subject, money, cod, _, count = GetInboxHeaderInfo(i)
  if (cod or 0) > 0 then return end
  local kind, name, _, bid, _, _, cut, _, _, _, n = GetInboxInvoiceInfo(i)
  if kind == "seller" and (money or 0) == 0 or kind == "buyer" and (count or 0) == 0 or kind ~= "seller" and kind ~= "buyer" then return end
  local key = kind .. i .. "/" .. GetInboxNumItems() .. subject .. money
  if recorded[key] and GetTime() - recorded[key] < 5 then return end
  recorded[key] = GetTime()
  if kind == "seller" then FF.Sold(name and idOf(name), name, math.max(1, n or 1), bid, cut or 0)
  else
    local id, q = nil, 0
    for a = 1, ATTACHMENTS_MAX_RECEIVE or 16 do local _, item, _, m = GetInboxItem(i, a); if item then id = id or item; q = q + (m or 1) end end
    if id and bid and bid > 0 then FF.Bought(id, math.max(1, q), bid, true) end
  end
  if f:IsShown() and tab == "book" then refresh() end
end
hooksecurefunc("TakeInboxMoney", record); hooksecurefunc("AutoLootMailItem", record); hooksecurefunc("TakeInboxItem", record)
local function freeSlots() local n = 0; for b = 0, 4 do n = n + (C_Container.GetContainerNumFreeSlots(b) or 0) end return n end
local function stopMail(t) taking = false; if mailBtn then mailBtn.label:SetText("Auktionspost abholen"); mailBtn:SetEnabled(true) end if t then say(t) end end
local function takeMail()
  if not mailOpen or not taking then return end
  local num, total = GetInboxNumItems()
  for i = num, 1, -1 do
    local ok, count = auctionMail(i)
    if ok then
      if (count or 0) > 0 and freeSlots() == 0 then stopMail("Deine Taschen sind voll.") return end
      local key = i .. "/" .. num
      tries = key == lastMail and tries + 1 or 0; lastMail = key
      if tries > 5 then stopMail("Ein Brief lässt sich gerade nicht leeren. Versuche es gleich noch einmal.") return end
      AutoLootMailItem(i); C_Timer.After(0.6, takeMail) return
    end
  end
  stopMail((total or 0) > num and "Fertig. Es warten noch Briefe, sie erscheinen nach etwa einer Minute." or "Auktionspost abgeholt.")
end

-- ---------- Ereignisse ----------
local function detect()
  local function rule(n) local g = Enum.GameRule and Enum.GameRule[n]; return g and C_GameRules and C_GameRules.IsGameRuleActive(g) end
  local pvp, rp = rule("PvPRuleset"), rule("RPRuleset")
  return rp and (pvp and "E" or "D") or (pvp and "A" or "B")
end
-- Reiter im Auktionshaus: legt das Fenster genau über das von Blizzard
local function lookSelected()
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
f:SetScript("OnShow", function()
  if embedded then
    local a = AuctionHouseFrame
    local s = a:GetEffectiveScale() / UIParent:GetEffectiveScale() * (a:GetHeight() + 8) / 600
    FF.SetKey(); f:SetScale(s); f:ClearAllPoints(); f:SetPoint("TOPLEFT", a, "TOPLEFT", -6 / s, 8 / s)
    refresh(true) return
  end
  FF.SetKey(); f:SetScale(math.min(1, UIParent:GetWidth() / 1060, UIParent:GetHeight() / 640))
  f:ClearAllPoints()
  if db.pos then f:SetPoint(db.pos[1], UIParent, db.pos[2], db.pos[3], db.pos[4]) else f:SetPoint("CENTER", 0, 0) end
  refresh(true)
end)
-- ---------- Berufsfenster ----------
local bySpell, craftUI, craftForm
local function recipeOf(info)
  if not info or not FF.recipes then return nil end
  if not bySpell then bySpell = {}; for _, r in ipairs(FF.recipes) do bySpell[r.spell] = r end end
  return bySpell[info.recipeID]
end
-- kurz für die Rezeptliste: nur die größte Einheit
local function short(c)
  local a = math.abs(c)
  return (c < 0 and "−" or "+") .. (a >= 10000 and math.floor(a / 10000) .. "g" or a >= 100 and math.floor(a / 100) .. "s" or math.floor(a) .. "c")
end
local function craftRow(row, node)
  local d = node and node.GetData and node:GetData()
  if not d or not d.recipeInfo or not row.Label then if row.goblin then row.goblin:SetText("") end return end
  local t = row.goblin
  if not t then t = text(row, 11, GOLD, "RIGHT"); row.goblin = t end
  local r = recipeOf(d.recipeInfo)
  local _, p, usual
  if r then _, p, usual = FF.Craft(r) end
  if not p then t:SetText("") return end
  p = p / r.qty; t:SetText(short(p)); color(t, p > 0 and not usual and GOLD or GREY)
  local lock = row.LockedIcon and row.LockedIcon:IsShown() and 18 or 0
  t:ClearAllPoints(); t:SetPoint("RIGHT", -6 - lock, 0)
  local count = row.Count and row.Count:IsShown() and row.Count:GetStringWidth() or 0
  local w = row:GetWidth() - t:GetStringWidth() - count - lock - 36
  if w > 40 and row.Label:GetWidth() > w then row.Label:SetWidth(w) end
end
local function craftPanel(form)
  local p = CreateFrame("Frame", nil, form); p:SetHeight(104); p:EnableMouse(true); p:SetFrameLevel(form:GetFrameLevel() + 30)
  fill(p, { 0.082, 0.09, 0.106 }):SetAllPoints()
  local t = text(p, 12, GOLD); t:SetPoint("TOPLEFT", 10, -7); t:SetText("Market Goblin")
  p.rows = {}
  for i = 1, 4 do
    local l, v = text(p, 12, SOFT), text(p, 12, WHITE, "RIGHT")
    l:SetPoint("TOPLEFT", 10, -8 - i * 18); v:SetPoint("TOPRIGHT", p, "TOPLEFT", 166, -8 - i * 18); p.rows[i] = { l = l, v = v }
  end
  p.box = input(p, 76, 30); p.box:SetNumeric(true); p.box:SetMaxLetters(4); p.box:SetPoint("TOPRIGHT", -44, -26)
  local function step(d) return function() p.box:SetText(tostring(math.max(1, math.min(9999, p.n() + d)))); p.show() end end
  local mi, pl = flat(p, 32, 30, 16, { 0.165, 0.18, 0.205 }, WHITE, step(-1)), flat(p, 32, 30, 16, { 0.165, 0.18, 0.205 }, WHITE, step(1))
  mi:SetPoint("TOPRIGHT", -122, -26); pl:SetPoint("TOPRIGHT", -10, -26); mi.label:SetText("-"); pl.label:SetText("+")
  local many = text(p, 11, GREY, "RIGHT"); many:SetPoint("TOPRIGHT", -10, -8); many:SetText("Wie viele?")
  function p.n() return math.max(1, tonumber(p.box:GetText()) or 1) end
  local function line(i, l, v, c) p.rows[i].l:SetText(l or ""); p.rows[i].v:SetText(v or ""); color(p.rows[i].v, c or WHITE) end
  function p.show()
    local r, x = p.recipe, FF.items[p.recipe.id]
    local times = math.ceil(p.n() / r.qty)
    local cost, profit, usual = FF.Craft(r)
    line(1, "Material", cost and M(cost * times) or "–")
    line(2, "Verkauf jetzt", x and M(x.minp * r.qty * times) or "–")
    line(3, "Gewinn", profit and M(profit * times) or "–", profit and (profit > 0 and GOLD or RED) or GREY)
    local w, c = word(x)
    if usual then line(4, "Sonst nur", M(usual * r.qty * times), RED) else line(4, "Prognose", w, c) end
  end
  p.box:SetScript("OnTextChanged", function(_, user) if user then p.show() end end)
  local buy = flat(p, 144, 32, 12, { 0.94, 0.77, 0.33 }, { 0.09, 0.08, 0.04 }, function()
    local l = FF.Build(p.recipe, p.n(), p.name)
    if not l then say("Du hast schon alles Material dafür.") return end
    cancelQuote(); tab, offset, sel, live = "buy", 0, nil, nil
    if f:IsShown() then refresh(true)
    elseif atAH then if ahTab then embed() else f:Show() end
    else FF.stay = true; say("Der Einkaufsreiter „" .. l.name .. "“ ist angelegt und wartet im Auktionshaus auf dich.") end
  end)
  buy:SetPoint("BOTTOMRIGHT", -10, 8); buy.label:SetText("Material kaufen")
  function p.set(info)
    local r = recipeOf(info)
    p:SetShown(r ~= nil)
    if not r then return end
    if p.recipe ~= r then p.box:SetText(tostring(r.qty)) end
    p.recipe, p.name = r, r.id > 0 and itemName(r.id) or info.name or "Verzauberung"
    -- im Fenster unten; ist dort zu wenig Platz, darunter
    p:ClearAllPoints(); p:SetPoint("BOTTOMLEFT", 8, 8); p:SetPoint("BOTTOMRIGHT", -8, 8)
    local low, base = form.Reagents and form.Reagents:IsShown() and form.Reagents:GetBottom(), form:GetBottom()
    if low and base and low < base + 114 then
      p:ClearAllPoints(); p:SetPoint("TOPLEFT", ProfessionsFrame, "BOTTOMLEFT", 0, -2); p:SetPoint("TOPRIGHT", ProfessionsFrame, "BOTTOMRIGHT", 0, -2)
    end
    p.show()
  end
  return p
end
local function addCraft()
  local page = ProfessionsFrame and ProfessionsFrame.CraftingPage
  if craftUI or not page or not page.SchematicForm then return craftUI ~= nil end
  craftForm = page.SchematicForm
  craftUI = craftPanel(craftForm)
  hooksecurefunc(craftForm, "Init", function(_, info)
    craftUI.set(info)
    C_Timer.After(0, function() craftUI.set(craftForm:GetRecipeInfo()) end) -- Reagenzien haben erst jetzt ihren Platz
  end)
  craftUI.set(craftForm:GetRecipeInfo())
  local list = page.RecipeList and page.RecipeList.ScrollBox
  if list and ScrollUtil and ScrollUtil.AddInitializedFrameCallback then
    if list:GetView() then list:ForEachFrame(craftRow) end
    ScrollUtil.AddInitializedFrameCallback(list, function(_, row, node) craftRow(row, node) end, FF)
  end
  return true
end

f:SetScript("OnHide", function() FF.SetKey(); FF.tour = nil; cancelQuote(); sel, live = nil, nil; blocker:Hide(); if embedded and not f:IsShown() then embedded = false; lookSelected() end end)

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
function E.CALENDAR_UPDATE_EVENT_LIST() E.CALENDAR_UPDATE_EVENT_LIST = function() end; C_Timer.After(1, function() FF.ReadCalendar(); refresh() end) end
function E.AUCTION_HOUSE_SHOW()
  atAH = true; local g = UnitFactionGroup("npc"); atNeutral = g ~= "Alliance" and g ~= "Horde"
  -- wer gerade Material zum Kaufen vorgemerkt hat, landet dort statt im Rundgang
  if not FF.stay then tab, offset, sel, live = "tour", 0, nil, nil end
  FF.stay = nil; FF.SetKey()
  -- Blizzards Fenster wird erst beim ersten Öffnen geladen, deshalb kurz warten
  local open, tries = f:IsShown(), 0
  local function try()
    if not atAH then return end
    if addTab() then if open then embed() end return end
    tries = tries + 1
    if tries < 20 then C_Timer.After(0.1, try) elseif not f:IsShown() then f:Show() end
  end
  C_Timer.After(0, try)
  -- andere Addons legen ihre Reiter teils erst etwas später an
  for _, t in ipairs({ 0.1, 0.5, 1.5, 3 }) do C_Timer.After(t, function() if atAH then placeTab() end end) end
  FF.QueryOwned()
  if db.autoscan then
    local s = db.scans[db.set .. "-" .. (atNeutral and "neutral" or faction)]
    if not s or GetServerTime() - s.ts > 1800 then C_Timer.After(1.5, function() startScan(true) end) else FF.armed = true; FF.LoopScan(3) end
  end
end
function E.PLAYER_REGEN_ENABLED() FF.SetKey() end
function E.AUCTION_HOUSE_CLOSED() atAH = false; FF.queue, FF.probe, FF.depth = nil, nil, {}; FF.armed, FF.greens, FF.scanned, FF.loopId = nil, nil, nil, (FF.loopId or 0) + 1; FF.showOffers = false; FF.tour, FF.tourText = nil, nil; FF.find = nil; pending = nil; scan = nil; stage, sel, live = nil, nil, nil; f:Hide() end
function E.AUCTION_HOUSE_BROWSE_RESULTS_UPDATED() if scan then scanStep(AH.GetBrowseResults()) elseif FF.find and FF.find.busy then FF.Found(AH.GetBrowseResults(), true) end end
function E.AUCTION_HOUSE_BROWSE_RESULTS_ADDED(r) if scan then scanStep(r) elseif FF.find and FF.find.busy then FF.Found(r) end end
function E.AUCTION_HOUSE_BROWSE_FAILURE() if scan then say("Der Scan wurde abgebrochen. Versuche es gleich noch einmal."); scanStop() end end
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
  if (tab == "sell" or tab == "tour") and not stage then refresh() end
end
function E.AUCTION_CANCELED() FF.QueryOwned() end
function E.COMMODITY_SEARCH_RESULTS_UPDATED(id) FF.ProbeRead(true, id); if sel and id == sel.id and sel.itemKey and not stage then readResults(true) end end
function E.ITEM_KEY_ITEM_INFO_RECEIVED()
  if FF.greens and (tab == "flips" or tab == "vendor") and not FF.nameWait then FF.nameWait = true; C_Timer.After(0.5, function() FF.nameWait = nil; render() end) end
  if FF.find and not FF.find.wait and tab == "buy" and not stage then FF.find.wait = true; C_Timer.After(0.3, function() if FF.find then FF.find.wait = nil; if tab == "buy" and not stage then refresh() end end end) end end
function E.ITEM_SEARCH_RESULTS_UPDATED(key) FF.ProbeRead(false, key.itemID, key); if sel and key.itemID == sel.id and (not sel.found or (key.itemSuffix or 0) == (sel.itemKey.itemSuffix or 0) and (key.itemLevel or 0) == (sel.itemKey.itemLevel or 0)) and sel.itemKey and not stage then sel.itemKey = key; readResults(false) end end
function E.COMMODITY_PRICE_UPDATED(_, total)
  if not stage or not stage.quote or stage.sent then return end
  stage.total = total
  if total <= stage.max and not db.twoClicks then FF.Confirm() else stage.ask = true; detail() end
end
local function failed(t) if stage and stage.quote then stage = nil; say(t); query(); detail() end end
function E.COMMODITY_PRICE_UNAVAILABLE() failed("Dieses Angebot ist weg. Der Preis wird neu geladen.") end
function E.COMMODITY_PURCHASE_FAILED() failed("Der Kauf hat nicht geklappt. Der Preis wird neu geladen.") end
function E.COMMODITY_PURCHASE_SUCCEEDED() if stage and stage.quote then bought() end end
function E.AUCTION_HOUSE_PURCHASE_COMPLETED(id) FF.BatchDone(id) end
function E.AUCTION_HOUSE_AUCTION_CREATED()
  FF.QueryOwned()
  if tab == "sell" and stage and stage.post then say((itemName(sel.id) or "Ware") .. " eingestellt."); if FF.tour then FF.tour.post = FF.tour.post + 1 end stage = nil; C_Timer.After(0.3, function() if tab == "sell" and f:IsShown() then nextRow() end end) end
end
function E.AUCTION_HOUSE_SHOW_ERROR() if stage and stage.batch then local s = stage; C_Timer.After(1.5, function() if stage == s then FF.EndBatch() end end) elseif stage then local buy = not stage.post; stage = nil; if buy then query() end detail() end end
-- Sollte das Spiel die Bestätigung ohne Klick verbieten, fragt das Addon ab dann immer nach
local function blocked(addon)
  if addon == "FlipFinder" and stage and stage.batch and not db.single then db.single = true; say("Das Spiel erlaubt bei solcher Ware nur ein Stück je Klick.") return end
  if addon == "FlipFinder" and stage and stage.sent then db.twoClicks = true; stage.sent, stage.ask = nil, true; detail() end end
E.ADDON_ACTION_BLOCKED, E.ADDON_ACTION_FORBIDDEN = blocked, blocked
function E.BAG_UPDATE_DELAYED() if f:IsShown() and not stage and (tab == "sell" or tab == "buy") then refresh() end end
function E.TRADE_SKILL_SHOW()
  local tries = 0
  local function try() tries = tries + 1; if not addCraft() and tries < 20 then C_Timer.After(0.1, try) end end
  C_Timer.After(0, try)
  -- die Rezepte sind nicht sofort da
  for _, s in ipairs({ 0.5, 2, 5 }) do C_Timer.After(s, FF.Learn) end
end
-- merkt sich, was Händler verlangen: nur Ware für Gold, die nicht ausgeht
function E.MERCHANT_SHOW()
  if not C_MerchantFrame or not C_MerchantFrame.GetItemInfo then return end
  for i = 1, GetMerchantNumItems() do
    local id, m = GetMerchantItemID(i), C_MerchantFrame.GetItemInfo(i)
    if id and m and (m.price or 0) > 0 and not m.hasExtendedCost and m.numAvailable == -1 then db.merchant[id] = math.ceil(m.price / math.max(1, m.stackCount or 1)) end
  end
end
E.MERCHANT_UPDATE = E.MERCHANT_SHOW
function E.MAIL_SHOW()
  mailOpen = true
  if not mailBtn then
    mailBtn = flat(MailFrame, 190, 28, 13, { 0.94, 0.77, 0.33 }, { 0.09, 0.08, 0.04 }, function() if taking then return end taking, tries, lastMail = true, 0, nil; mailBtn.label:SetText("Post wird geholt …"); mailBtn:SetEnabled(false); takeMail() end)
    mailBtn:SetPoint("BOTTOMLEFT", MailFrame, "TOPLEFT", 60, 4)
  end
  stopMail()
end
function E.MAIL_CLOSED() mailOpen, taking = false, false end
local queued
function E.ITEM_DATA_LOAD_RESULT(id)
  if names[id] == false then names[id] = nil; names[id] = C_Item.GetItemNameByID(id) or false end
  if f:IsShown() and not queued then queued = true; C_Timer.After(0.3, function() queued = nil; if search:GetText() ~= "" and not stage then refresh() else render(); if not stage then detail() end end end) end
end
for n in pairs(E) do f:RegisterEvent(n) end
f:SetScript("OnEvent", function(_, e, ...) if db or e == "PLAYER_LOGIN" then E[e](...) end end)

-- Alle Daten an jedem Item, auch fern vom Auktionshaus: Taschen, Bank, Beute, Berufe, Links im Chat
-- Der Graph sitzt in leeren Zeilen des Tooltips, damit der Rahmen von selbst mitwächst
local tipGraphs, TIP_H = {}, 104
local function hideGraph(tt) local h = tipGraphs[tt]; if h then h:Hide() end end
local function addGraph(tt, id)
  if not FF.history[id] then return end
  local v, q = FF.History(id)
  local n = 0
  for _, c in ipairs(v) do if c > 0 then n = n + 1 end end
  local name = tt:GetName()
  if n < 2 or not name then return end
  local h = tipGraphs[tt]
  if not h then
    h = CreateFrame("Frame", nil, tt); tipGraphs[tt] = h; h.graph = newGraph(h)
    if tt:HasScript("OnTooltipCleared") then tt:HookScript("OnTooltipCleared", hideGraph) end
    tt:HookScript("OnHide", hideGraph)
    -- die Breite steht erst fest, wenn der Tooltip fertig ist
    h:SetScript("OnUpdate", function(self)
      local w = tt:GetWidth()
      if issecretvalue and issecretvalue(w) then w = 260 end
      w = math.floor(math.max(210, math.min(w - 20, 420)))
      if self.drawn == self.want and self.w == w then return end
      self.drawn, self.w = self.want, w
      self:SetSize(w, TIP_H); self.graph.draw(self.v, self.q, w, TIP_H, nil, true)
    end)
  end
  tt:AddLine("Marktwert, 30 Tage. Grau: angebotene Menge", GREY[1], GREY[2], GREY[3])
  tt:AddLine(" ")
  local at = tt:NumLines()
  local line = _G[name .. "TextLeft" .. at]
  if not line then return end
  local size = line:GetStringHeight()
  if issecretvalue and issecretvalue(size) or not size or size < 8 then size = 12 end
  for _ = 2, math.ceil((TIP_H + 4) / (size + 2)) do tt:AddLine(" ") end
  h.v, h.q, h.want = v, q, FF.key .. id .. ":" .. FF.Stand()
  h:ClearAllPoints(); h:SetPoint("TOPLEFT", line, "TOPLEFT", 0, -2); h:SetSize(h.w or 210, TIP_H); h:Show()
end
-- Gebundene Items lassen sich nicht verkaufen, dort steht nur der Entzauberungswert
local BOUND = {}
for _, k in ipairs({ "ITEM_SOULBOUND", "ITEM_BIND_ON_PICKUP", "ITEM_BIND_QUEST", "ITEM_ACCOUNTBOUND", "ITEM_BIND_TO_ACCOUNT", "ITEM_BNETACCOUNTBOUND", "ITEM_BIND_TO_BNETACCOUNT" }) do if _G[k] then BOUND[_G[k]] = true end end
local function isBound(tt, id, link)
  local info = { C_Item.GetItemInfo(link or id) }
  local bind = info[14]
  if bind == 1 or bind == 4 then return true end -- beim Aufheben gebunden, Questgegenstand
  -- Rezepte zeigen weiter unten auch die Bindung des fertigen Items, die zählt nicht
  local name = tt:GetName()
  for i = 2, math.min(tt:NumLines(), info[12] == 9 and 3 or 7) do
    local l = name and _G[name .. "TextLeft" .. i]
    local s = l and l:GetText()
    if s and not (issecretvalue and issecretvalue(s)) and BOUND[s] then return true end
  end
  return false
end
local function addInfo(tt, id, link)
  if not id or not db or not FF.items then return false end
  local bound = isBound(tt, id, link)
  local x = FF.items[id]
  local title = tt:GetName() and _G[tt:GetName() .. "TextLeft1"]
  title = title and title:GetText()
  if issecretvalue and issecretvalue(title) then title = nil end
  local v, known = FF.Variant(id, link, title)
  if v and (known or not x) then x = v end
  if bound then x = nil end
  local ench, mat = FF.Disenchant(link or id)
  if not ench and link then ench, mat = FF.Disenchant(id) end
  -- Ausrüstung ab grün bekommt immer eine Antwort, auch wenn nichts bekannt ist
  local _, _, _, _, _, class = C_Item.GetItemInfoInstant(id)
  local gear = (class == 2 or class == 4) and (C_Item.GetItemQualityByID(link or id) or 0) >= 2
  local make, cheap
  if not bound then make, cheap = FF.MakeText(id, x) end
  if not x and not ench and not make and (bound or not gear) then return false end
  local function row(l, v, c) c = c or WHITE; tt:AddDoubleLine(l, v, SOFT[1], SOFT[2], SOFT[3], c[1], c[2], c[3]) end
  tt:AddLine(" ")
  tt:AddDoubleLine("Market Goblin", "Stand " .. date(GetServerTime() - FF.Stand() > 86400 and "%d.%m. %H:%M" or "%H:%M", FF.Stand()), GOLD[1], GOLD[2], GOLD[3], GREY[1], GREY[2], GREY[3])
  if ench then
    local sale = x and FF.Net(math.min(x.mkt, x.target)) or 0
    row("Entzaubern bringt etwa", M(ench), ench > sale and GOLD or WHITE)
    row("Meist", (mat[2] == mat[3] and mat[2] or mat[2] .. "-" .. mat[3]) .. "x " .. (itemName(mat[1]) or "lädt …") .. " (" .. math.floor(mat[4] * 100 + 0.5) .. " %)", GREY)
    if x and x.sold > 0 then row("Besser", ench > sale and "entzaubern" or "verkaufen", ench > sale and GOLD or GREEN) end
  end
  if bound then return true end
  if make then row("Herstellungskosten", make, cheap and GREEN or nil) end
  if not x then row("Marktwert", "keine Daten", GREY) return true end
  row(x.mixed and "Marktwert (alle Varianten)" or "Marktwert", M(x.mkt)); row("Günstigstes Angebot", x.minp and M(x.minp) or "gerade keins", x.minp and WHITE or GREY)
  -- gekauft wird bei Varianten nur auf den gemeinsamen Verkaufsschnitt hin, nicht auf den geschätzten höheren Preis
  local careful = x
  if x.safe and x.safe < x.target then careful = {}; for k, e in pairs(x) do careful[k] = e end; careful.target = x.safe end
  local fl = FF.Flip(id, 1, nil, careful)
  if not fl then row("Verkaufen für", M(x.target)) end
  if fl then
    row("Kaufen bis", M(fl.max)); row("Verkaufen für", M(careful == x and not known and fl.target or x.target))
    row("Flip-Gewinn", fl.profit > 0 and M(fl.profit) or "lohnt nicht", fl.profit > 0 and GOLD or GREY)
    local dep = FF.DepositOne(id); if dep then row("Anzahlung", M(math.ceil(dep))) end
    if fl.profit > 0 then row("Risiko", FF.RISK[fl.risk][1], FF.RCOLOR[fl.risk]) end
  end
  row((known or x.mixed) and "Verkäufe pro Tag (alle Varianten)" or "Verkäufe pro Tag", x.sold > 0 and tostring(x.sold) or "weniger als 1")
  local w, c = word(x); row("Prognose", w, c)
  if x.dir > 0 then row("In 3 Tagen etwa", M(x.lo) .. " bis " .. M(x.hi), c) end
  local paid = FF.Paid(id); if paid then row("Du hast bezahlt", M(paid)) end
  local nt, nb = FF.Note(id); if nt then tt:AddLine(nt .. ": " .. nb, PEACH[1], PEACH[2], PEACH[3], true) end
  if not known and not x.mixed then addGraph(tt, id) end
  return true
end
-- Vollständiger Link des gezeigten Items, nur er verrät „des Bären“. Im Beutel nennt das Spiel statt des Links oft nur
-- die Kennung (guid). Ein Link mit anderer ID gehört zum Ergebnis eines Rezepts und zählt nicht.
function FF.LinkOf(tt, d, link)
  if not d then return link end
  local function good(l)
    if issecretvalue and issecretvalue(l) then return nil end
    return type(l) == "string" and tonumber(l:match("item:(%d+)")) == d.id and l or nil
  end
  local function try(fn, ...)
    if not fn then return nil end
    local ok, a, b = pcall(fn, ...)
    return ok and (good(a) or good(b)) or nil
  end
  local guid = d.guid
  if issecretvalue and issecretvalue(guid) then guid = nil end
  local l = guid and try(C_Item.GetItemLinkByGUID, guid) or good(link)
  local info = tt.processingInfo
  local a = type(info) == "table" and info.getterArgs
  if not l and type(a) == "table" then
    local get = ({ GetBagItem = C_Container.GetContainerItemLink, GetInventoryItem = GetInventoryItemLink, GetLootItem = GetLootSlotLink, GetLootRollItem = GetLootRollItemLink })[info.getterName]
    l = try(get, a[1], a[2])
  end
  return l or try(tt.GetItem, tt)
end
-- Die angelegten Taschen selbst bleiben ohne Preise, eine gleiche Tasche zum Verkaufen im Beutel nicht
function FF.IsWornBag(tt, d)
  local o = tt.GetOwner and tt:GetOwner()
  local name = o and o.GetName and o:GetName()
  if type(name) == "string" and not (issecretvalue and issecretvalue(name)) and name:find("^CharacterBag%dSlot$") then return true end
  local guid = d and d.guid
  if not guid or issecretvalue and issecretvalue(guid) then return false end
  for bag = 1, 5 do
    local slot = C_Container.ContainerIDToInventoryID(bag)
    local loc = slot and ItemLocation:CreateFromEquipmentSlot(slot)
    if loc and loc:IsValid() and C_Item.GetItemGUID(loc) == guid then return true end
  end
  return false
end
TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Item, function(tt, d)
  if tt ~= GameTooltip and tt ~= ItemRefTooltip then return end
  local id = d and d.id
  if issecretvalue and issecretvalue(id) then return end
  local link = d and d.hyperlink
  if issecretvalue and issecretvalue(link) then link = nil end
  if tt == GameTooltip and FF.IsWornBag(tt, d) then return end
  addInfo(tt, id, FF.LinkOf(tt, d, link))
end)
-- Lootfenster und Würfelfenster: Fehlen die Zeilen dort, kommen sie über den Link des Items dazu
local function hasInfo(tt)
  for i = 1, tt:NumLines() do
    local l = _G["GameTooltipTextLeft" .. i]
    local s = l and l:GetText()
    if s and not (issecretvalue and issecretvalue(s)) and s == "Market Goblin" then return true end
  end
  return false
end
local function fromLink(getLink)
  return function(tt, slot)
    local link = slot and getLink(slot)
    local id = link and tonumber(link:match("item:(%d+)"))
    if id and not hasInfo(tt) and addInfo(tt, id, link) then tt:Show() end
  end
end
if GameTooltip.SetLootItem then hooksecurefunc(GameTooltip, "SetLootItem", fromLink(GetLootSlotLink)) end
if GameTooltip.SetLootRollItem then hooksecurefunc(GameTooltip, "SetLootRollItem", fromLink(GetLootRollItemLink)) end

SLASH_FLIPFINDER1 = "/goblin"
SLASH_FLIPFINDER2 = "/flip"
SLASH_FLIPFINDER3 = "/auktion"
SlashCmdList.FLIPFINDER = function() if f:IsShown() then f:Hide() elseif atAH and ahTab then embed() else f:Show() end end
