-- Market Goblin für WoW: Forever, Rechenteil. Preise: Data by Umbral Market (umbralmarket.com/forever)
local D = FlipFinderData
local FF = { CUT = 0.05, items = {}, neutral = {}, history = {}, low = {} }
FlipFinder = FF

-- ---------- Geld ----------
function FF.Money(c)
  c = math.floor((c or 0) + 0.5)
  local neg = c < 0 and "-" or ""
  c = math.abs(c)
  local g, s, k = math.floor(c / 10000), math.floor(c / 100) % 100, c % 100
  local t = {}
  if g > 0 then t[#t + 1] = g .. "g" end
  if s > 0 then t[#t + 1] = s .. "s" end
  if k > 0 and g < 100 or #t == 0 then t[#t + 1] = k .. "c" end
  return neg .. table.concat(t, " ")
end
function FF.Parse(s)
  s = (s or ""):lower():gsub(",", ".")
  local sum = 0
  for n, u in s:gmatch("([%d%.]+)%s*([gsc])") do
    n = tonumber(n)
    if not n then return nil end
    sum = sum + n * (u == "g" and 10000 or u == "s" and 100 or 1)
  end
  local rest = s:gsub("[%d%.]+%s*[gsc]", ""):gsub("%s", "")
  if rest ~= "" or sum <= 0 then return nil end
  return math.floor(sum + 0.5)
end
function FF.Net(price, cut) return math.floor(price * (1 - (cut or FF.CUT))) - 1 end

-- ---------- Prognose ----------
-- Trefferquoten aus dem Test auf den letzten 14 Tagen (EU)
FF.DIR = {
  { "fällt stark", -1, "In 86 % ähnlicher Fälle stand der Preis nach 3 Tagen nicht höher." },
  { "fällt", -1, "In 73 % ähnlicher Fälle stand der Preis nach 3 Tagen nicht höher." },
  { "unklar", 0, "Hier ist keine Richtung erkennbar." },
  { "steigt leicht", 1, "In 59 % ähnlicher Fälle stieg der Preis in 3 Tagen." },
  { "steigt klar", 1, "In 68 % ähnlicher Fälle stieg der Preis in 3 Tagen." },
  { "steigt stark", 1, "In 75 % ähnlicher Fälle stieg der Preis in 3 Tagen." },
}

-- ---------- Preise laden ----------
local function readHouse(key)
  local h = {}
  for id, minp, mkt, target, sold, dir, lo, hi, qty, low, low3, bar in (D.houses[key] or ""):gmatch("(%d+):(%d+):(%d+):(%d+):(%d+):(%d):(%d+):(%d+):?(%d*):?(%d*):?(%d*):?(%d*)") do
    h[tonumber(id)] = { minp = tonumber(minp), mkt = tonumber(mkt), target = tonumber(target), sold = tonumber(sold), dir = tonumber(dir), lo = tonumber(lo), hi = tonumber(hi), qty = tonumber(qty), bar = bar ~= "0" and tonumber(bar) or nil, low3 = low3 ~= "0" and tonumber(low3) or nil, usual = low ~= "" and low ~= "0" and math.floor(tonumber(low) * 1.1) or nil }
  end
  -- der eigene Scan aus dem Spiel ist frischer als die mitgelieferten Preise
  local s = FF.db and FF.db.scans[key]
  if s and s.ts > D.ts then
    for id, p in s.data:gmatch("(%d+):(%d+)") do
      local x = h[tonumber(id)]
      if x then x.minp = tonumber(p); x.mkt = math.max(x.mkt, x.minp) end
    end
  end
  return h
end
function FF.Load(key)
  FF.stock = nil
  FF.key, FF.items, FF.neutral, FF.history, FF.low = key, readHouse(key), readHouse(key:sub(1, 1) .. "-neutral"), {}, {}
  for id, v in (D.history[key] or ""):gmatch("(%d+):([%d,/]+)") do FF.history[tonumber(id)] = v end
  local s = FF.db and FF.db.scans[key]
  if s and s.ts > D.ts then for id, p in s.data:gmatch("(%d+):(%d+)") do FF.low[tonumber(id)] = tonumber(p) end end
  if not FF.recipes then
    FF.recipes, FF.byProduct = {}, {}
    for product, spell, qty, prof, reag in D.recipes:gmatch("(%d+):(%d+):(%d+):([%a%-]+):([%d%*,]*)") do
      local r = { id = tonumber(product), spell = tonumber(spell), qty = tonumber(qty), prof = prof, reagents = {} }
      for i, n in reag:gmatch("(%d+)%*(%d+)") do r.reagents[#r.reagents + 1] = { tonumber(i), tonumber(n) } end
      FF.recipes[#FF.recipes + 1] = r
      FF.byProduct[r.id] = FF.byProduct[r.id] or {}; table.insert(FF.byProduct[r.id], r)
    end
  end
  return FF.items, FF.recipes
end
-- Preise aus dem laufenden Scan übernehmen, ohne alles neu einzulesen
function FF.Merge(items, prices, now)
  for id, x in pairs(items) do
    local p = prices[id]
    if p then x.base = x.base or x.mkt; x.minp = p; x.mkt = math.max(x.base, p) end
    if x.wall and now - (x.wallAt or 0) > 900 then x.wall = nil end
    -- neuer Preis oder zu alt: die Angebote müssen neu geprüft werden
    if x.nextAt and (p and p ~= x.seen or now - x.nextAt > 900) then x.next, x.nextAt = nil, nil end
    x.seen = p or x.seen
  end
end
function FF.Stand()
  local s = FF.db.scans[FF.key]
  return math.max(D.ts, s and s.ts or 0)
end
-- Marktwert und angebotene Menge je Tag, der letzte Eintrag ist der Tag von D.ts
function FF.History(id)
  local v, q = {}, {}
  local prices, stock = (FF.history[id] or ""):match("^([%d,]+)/?([%d,]*)")
  for p in (prices or ""):gmatch("%d+") do v[#v + 1] = tonumber(p) end
  for n in (stock or ""):gmatch("%d+") do q[#q + 1] = tonumber(n) end
  return v, q
end

-- ---------- Flips ----------
-- Wofür man die Ware wirklich los wird. Der Marktwert ist ein Durchschnitt, verkauft wird aber zuerst das billigste
-- Angebot. x.usual = sonst übliches billigstes Angebot: Mitte der Tagestiefs aus 7 Tagen plus 10 %, denn das Tagestief
-- liegt etwa so weit unter dem, was man tagsüber antrifft. An drei Preisständen Ende Dezember 2026 geprüft (vier Häuser):
-- der Marktwert wurde in 1-3 Tagen bei 50 % der Flips erreicht, dieser Preis bei 63 %, in PvE Allianz bei 70 %.
-- x.wall = Grenze durch billigere Ware, siehe FF.Wall
-- Von einem Schnäppchenpreis erholt sich eine Ware meist nur zur Hälfte. Gerechnet wird mit der Mitte zwischen dem Preis jetzt
-- und dem tiefsten Preis der letzten 3 Tage. Gemessen am 01.01.2027 über 25 Tage im Auktionshaus PvE EU Allianz: Der alte Preis
-- (übliches Tagestief) wurde in 3 Tagen nur bei 36 bis 65 % erreicht, dieser bei 78 bis 81 %.
FF.MIN = 100 -- so viel Kupfer muss jedes einzelne gekaufte Stück mindestens bringen
FF.MARGIN = 1.08 -- mindestens 8 % Gewinn nach Gebühr; mehr wäre beim vorsichtigen Preis selten
-- nur ein Viertel des Wegs zurück zum früheren Preis: das Tagestief lag in 86 % der Fälle binnen 3 Tagen so hoch,
-- beim halben Weg waren es im eigenen Haus nur 72 %
function FF.Halfway(now, ref) return now and now < ref and math.floor(now * (ref / now) ^ 0.25) or ref end
-- wofür Ware, die man schon hat, heute weggeht: 1 Kupfer unter dem billigsten Angebot, nie über dem Tief der letzten Tage.
-- Ohne Angebot zählt der niedrigste bekannte Preis statt des Durchschnitts
function FF.SellNow(x)
  local p = math.min(x.target, x.low3 or x.target, x.minp and x.minp > 1 and x.minp - 1 or x.mkt or x.target)
  return math.max(1, math.floor(p))
end
-- Preis, zu dem man Ware jetzt einstellt: 1 Kupfer unter dem billigsten Angebot. Zweiter Wert: was sonst üblich ist, falls der
-- Preis gerade deutlich darüber liegt. Ohne Angebot
-- zählt der vorsichtige Preis
function FF.Now(x)
  if not x.minp or x.minp <= 1 then return FF.SellNow(x) end
  local p = x.minp - 1
  return p, x.target < p * 0.9 and x.target or nil
end
-- Gemessen am 01.01.2027 über 25 Tage in drei Häusern an herstellbaren Waren: So oft stand der Preis am nächsten Tag noch so hoch
function FF.Peak(p, usual) local r = p / usual; return r < 1.3 and 5 or r < 1.6 and 3 or r < 2.2 and 2 or 1 end
function FF.SellAt(x)
  local ref = x.low3 or x.usual and math.floor(x.usual / 1.1)
  local p = ref and FF.Halfway(x.minp, math.min(x.target, ref)) or math.min(x.target, x.minp or x.target)
  return x.wall and math.min(p, x.wall) or p
end
-- Liegt nach dem eigenen Einkauf noch mehr als ein halber Tagesverkauf billiger im Auktionshaus, muss man sich davor einreihen
function FF.Wall(offers, sold)
  local free = math.max(1, math.floor(sold / 10)) + sold / 2
  local n = 0
  for _, o in ipairs(offers) do n = n + o[2]; if n > free then return math.max(1, o[1] - 1) end end
end
-- Verkaufspreis beim Flippen: alles unter einer Preislücke kaufen und das nächste Angebot um 1 Kupfer unterbieten.
-- Der Einkauf darf höchstens ein Zehntel eines Tagesverkaufs sein. Gibt es keine solche Lücke, bleibt nur, das billigste Angebot zu unterbieten.
function FF.Next(offers, sold, cap)
  if not offers[1] then return 1 end
  local free, best, n = math.max(1, math.floor(sold / 10)), math.max(1, offers[1][1] - 1), 0
  for i, o in ipairs(offers) do
    n = n + o[2]
    if n > free then break end
    local nxt = offers[i + 1]
    local sell = nxt and math.min(cap, nxt[1] - 1) or cap
    if o[1] <= math.floor(FF.Net(sell) / FF.MARGIN) then best = math.max(best, sell) end
  end
  return best
end
function FF.Depth(x, offers, own, now, id)
  local ref, calm
  if id and not own then ref, calm = FF.Usual(id, x) end
  x.next, x.nextAt = FF.Next(offers, x.sold, own and FF.Halfway(x.minp, x.target) or calm and math.floor(ref * FF.AIM) or FF.SellAt(x)), now
  x.seen = x.seen or offers[1] and offers[1][1]
end
-- way: 1 = eigenes AH, 2 = von Blackwater, 3 = zu Blackwater

-- ---------- Schnäppchen ----------
-- Ein einzelnes Angebot liegt weit unter dem üblichen Preis, während der übrige Markt ruhig bleibt. Gemessen am 01.01.2027 über
-- 35 Tage im Auktionshaus PvE EU Allianz: Verlust bei etwa 4 von 100 Käufen. Fällt dagegen der ganze Markt, fiel er meist
-- weiter, und solche Käufe brachten Verlust. Darum zählen sie nicht.
FF.CHEAP, FF.AIM = 0.8, 0.9 -- kaufen unter 80 %, verkaufen für 90 % des üblichen billigsten Angebots
-- üblicher Preis vom Updater; fehlt er, war der Markt zuletzt unruhig oder es gibt zu wenig Daten
function FF.Usual(id, x)
  if x.rare or not x.bar or x.sold < 1 or x.dir == 1 then return nil end
  return x.bar, true
end
-- Gold für eine Ware: höchstens ein Fünftel von dem, was man hat
function FF.Share(money) return math.floor(money / 5) end

-- ---------- Risiko und Anzahlung ----------
-- Gemessen an 1.600 Käufen der letzten 25 Tage (EU): wie oft der vorsichtige Preis in 3 Tagen nicht erreicht wurde,
-- wie oft es Verlust gab und wie viele Auktionen zu 24 Stunden bis dahin im Schnitt abgelaufen sind
FF.RISK = {
  { "gering", 0.4, "Verlust bei etwa 7 von 100 ähnlichen Käufen." },
  { "mittel", 0.55, "Verlust bei etwa 11 von 100 ähnlichen Käufen." },
  { "hoch", 1.25, "Verlust bei etwa 34 von 100 ähnlichen Käufen." },
}
FF.HOURS = { 2, 8, 24 }
-- Stufe 1 bis 3 und der Grund dafür
function FF.Risk(id, x)
  if not x then return 3, "Es gibt keine Verkaufsdaten." end
  if x.rare then return 3, "Wie oft genau diese Variante verkauft wird, ist nicht bekannt." end
  if (x.sold or 0) < 1 then return 3, "Wird kaum gekauft." end
  local p, why = 0, {}
  if x.qty and x.qty > x.sold * 10 then p = 2; why[1] = "Im Auktionshaus liegt Ware für mehr als 10 Tage." end
  if not x.riskTrend then
    -- die 7 vollen Tage vor heute
    local v, old, last, sum, sq, n = FF.History(id), {}, nil, 0, 0, 0
    for i = math.max(1, #v - 7), #v - 1 do
      if v[i] > 0 then
        if last then local s = math.log(v[i] / last); sum, sq, n = sum + s, sq + s * s, n + 1 end
        last = v[i]; if i <= #v - 4 then old[#old + 1] = v[i] end
      else last = nil end
    end
    table.sort(old)
    local yesterday, m = v[#v - 1] or 0, #old
    x.riskTrend = yesterday > 0 and m > 0 and math.log(yesterday / ((old[math.ceil(m / 2)] + old[math.floor(m / 2) + 1]) / 2)) or 0
    x.riskSwing = n >= 3 and math.sqrt(math.max(0, sq / n - (sum / n) ^ 2)) or -1
  end
  if x.riskTrend < -0.5 then p = p + 1; why[#why + 1] = "Der Preis ist in den letzten Tagen stark gefallen." end
  if x.riskSwing > 0.35 then p = p + 1; why[#why + 1] = "Der Preis schwankt stark." elseif x.riskSwing < 0 then p = p + 1; why[#why + 1] = "Es gibt erst wenige Preisdaten." end
  return math.min(3, p + 1), why[1] or "Der Preis ist ruhig, und es liegt nicht zu viel Ware im Auktionshaus."
end
-- Anzahlung für ein Stück bei der eingestellten Laufzeit. Das Spiel rechnet sie nur für Handelsware vorab aus;
-- für alles andere zählt das zuletzt gesehene Verhältnis zum Händlerpreis. nil = noch unbekannt
FF.deps = {}
function FF.LearnDeposit(id, each)
  local shop = FF.db.vendor[id]
  if shop and shop >= 20 and each > 0 then FF.db.depRate[FF.db.dur] = each / shop end
end
function FF.DepositOne(id)
  local db = FF.db
  if not db or not id then return nil end
  local key = id * 10 + db.dur
  if FF.deps[key] then return FF.deps[key] end
  if FF.atAH and FF.atAH() and C_AuctionHouse.CalculateCommodityDeposit then
    local d = C_AuctionHouse.CalculateCommodityDeposit(id, db.dur, 5)
    if d and d > 0 then FF.deps[key] = d / 5; FF.LearnDeposit(id, d / 5); return d / 5 end
  end
  local rate, shop = db.depRate[db.dur], db.vendor[id]
  return rate and shop and rate * shop or nil
end
-- Anzahlung, die im Schnitt verloren geht, bis ein Stück verkauft ist: abgelaufene Tage mal Auktionen am Tag
function FF.Lost(id, x, level)
  local each = FF.DepositOne(id)
  local days = FF.RISK[level or FF.Risk(id, x)][2]
  -- im eigenen Haus wird etwa ein Fünftel der EU-Menge verkauft; was selten weggeht, läuft mehrmals ab
  if x.sold and x.sold >= 1 and x.sold < 5 then days = math.max(days, math.min(7, 5 / x.sold)) end
  return each and math.ceil(each * days * 24 / FF.HOURS[FF.db.dur]) or 0, each
end

function FF.Flip(id, way, minp, own)
  local from, to = way == 2 and FF.neutral or FF.items, way == 3 and FF.neutral or FF.items
  local b, x = own or from[id], own or to[id]
  if not b or not x or x.sold < 1 then return nil end
  -- in einem fremden Haus höchstens das dort günstigste Angebot ansetzen
  local target = own and FF.Halfway(minp or x.minp, x.target) or from == to and FF.SellAt(x) or math.min(x.target, x.minp, x.low3 or x.target)
  local ref, calm
  if not own and from == to then ref, calm = FF.Usual(id, x) end
  if calm then target = math.max(1, math.floor(ref * FF.AIM)) end
  if x.next and (own or from == to) then target = math.min(target, x.next) end
  local income = FF.Net(target, way == 3 and 0.15 or FF.CUT)
  minp = minp or b.minp
  if not minp then return nil end
  local profit, why, risk, note, lost, dep = income - minp, nil, nil, nil, 0, nil
  -- nur rechnen, wo es etwas zu gewinnen gibt; in einem fremden Haus gelten andere Anzahlungen
  if profit > 0 then
    risk, note = FF.Risk(id, x)
    if calm then
      risk, note = 1, "Der Markt ist ruhig, nur dieses Angebot ist zu billig. In der Nachrechnung brachten 4 von 100 solchen Käufen Verlust."
      if x.sold < 5 then risk, note = 2, "Wird selten verkauft. Rechne mit ein paar Tagen, bis es weg ist. In der Nachrechnung brachten 4 von 100 solchen Käufen Verlust." end
    end
    if way ~= 3 then lost, dep = FF.Lost(id, x, risk) end
    profit, income = profit - lost, income - lost
  end
  -- über 300 % Gewinn steckt meist ein einzelner Fantasiepreis dahinter; im Test waren solche Flips ausgeschlossen
  if profit > minp * 3 then why = "Der Gewinn ist unglaubwürdig hoch. Meist steckt ein einzelnes Fantasie-Angebot dahinter."
  elseif not own and from == to and x.qty and x.qty > x.sold * 10 then why = "Es liegt mehr Ware im Auktionshaus, als in 10 Tagen verkauft wird."
  elseif x.dir == 0 and x.mkt < target * 0.7 then why = "Wird selten verkauft, und der Marktwert liegt weit unter dem üblichen Preis." end
  if calm and why and profit <= minp * 3 then why = nil end
  if why then risk, note = 3, why elseif risk == 3 and not own and not x.rare then why = note end
  local max = math.min(math.floor(income / FF.MARGIN), income - FF.MIN)
  if calm then max = math.min(max, math.floor(ref * FF.CHEAP)) end
  return { deal = calm and not why, ref = ref, buy = minp, max = max, target = target, profit = profit, sold = x.sold, risky = why ~= nil, why = why, risk = risk or 3, note = note, dep = dep, lost = lost }
end
-- Kosten für n Stück aus den Angeboten { {preis, menge}, ... }, billigste zuerst
function FF.CostFor(offers, n)
  local sum, got = 0, 0
  for _, o in ipairs(offers) do
    local take = math.min(n - got, o[2]); sum, got = sum + take * o[1], got + take
    if got >= n then break end
  end
  return sum, got
end
-- sinnvolle Menge: alles unter dem Höchstpreis, aber höchstens ein Zehntel der Tagesverkäufe
function FF.FlipCount(offers, max, sold, gold)
  local cap, n = math.max(1, math.floor(sold / 25)), 0
  for _, o in ipairs(offers) do
    if o[1] > max then break end
    local take = math.min(o[2], cap - n, math.floor(gold / o[1]))
    if take < 1 then break end
    n, gold = n + take, gold - take * o[1]
  end
  return n
end

-- ---------- Entzaubern ----------
-- Klassische Tabelle nach Gegenstandsstufe. Blizzard hat für Forever keine Quoten veröffentlicht, es sind Schätzwerte.
-- bis Stufe, Staub, min, max, Essenz, min, max, Splitter, Chance Splitter bei Rüstung, bei Waffen
local GREEN_DE = {
  { 15, 10940, 1, 2, 10938, 1, 2, nil, 0, 0 },
  { 20, 10940, 2, 3, 10939, 1, 2, 10978, .05, .05 },
  { 25, 10940, 4, 6, 10998, 1, 2, 10978, .10, .10 },
  { 30, 11083, 1, 2, 11082, 1, 2, 11084, .05, .05 },
  { 35, 11083, 2, 5, 11134, 1, 2, 11138, .05, .05 },
  { 40, 11137, 1, 2, 11135, 1, 2, 11139, .05, .05 },
  { 45, 11137, 2, 5, 11174, 1, 2, 11177, .05, .05 },
  { 50, 11176, 1, 2, 11175, 1, 2, 11178, .05, .05 },
  { 55, 11176, 2, 5, 16202, 1, 2, 14343, .05, .03 },
  { 60, 16204, 1, 2, 16203, 1, 2, 14344, .05, .03 },
  { 999, 16204, 2, 5, 16203, 2, 3, 14344, .05, .03 },
}
local BLUE_DE = { { 25, 10978 }, { 30, 11084 }, { 35, 11138 }, { 40, 11139 }, { 45, 11177 }, { 50, 11178 }, { 55, 14343 }, { 999, 14344 } }
local EPIC_DE = { { 45, 11177, 2, 4 }, { 50, 11178, 2, 4 }, { 55, 14343, 2, 4 }, { 60, 20725, 1, 1 }, { 999, 20725, 1, 2 } }
local function band(t, level) for _, b in ipairs(t) do if level <= b[1] then return b end end end
-- mögliche Materialien: { {id, min, max, chance}, ... }, wahrscheinlichstes zuerst
function FF.Shatter(quality, level, weapon)
  if quality == 2 then
    local b = band(GREEN_DE, level)
    local shard = weapon and b[10] or b[9]
    local low = b[1] == 15 and .2 or b[1] == 25 and .15 or .2
    local high = 1 - low - shard
    if weapon and b[1] >= 55 then low, high = .22, .75 end
    local dust, ess = { b[2], b[3], b[4], weapon and low or high }, { b[5], b[6], b[7], weapon and high or low }
    local t = weapon and { ess, dust } or { dust, ess }
    if b[8] then t[3] = { b[8], 1, 1, shard } end
    return t
  elseif quality == 3 then
    local b = band(BLUE_DE, level)
    if level > 55 then return { { b[2], 1, 1, .995 }, { 20725, 1, 1, .005 } } end
    return { { b[2], 1, 1, 1 } }
  elseif quality == 4 then
    local b = band(EPIC_DE, level); return { { b[2], b[3], b[4], 1 } }
  end
end
-- Ausrüstung mit Namenszusatz („des Bären“) und seltene Ware: Werte wie in FF.items oder nil, dazu ob die Variante erkannt wurde.
-- Die Variante steht als Zahl im Link des Items. Wird genau sie nicht angeboten, fehlt minp, und es zählt der Verkaufsschnitt aller Varianten.
local rare = {}
-- Üblicher Preis einer Variante. Die Quelle kennt nur den Verkaufsschnitt aller Varianten zusammen; er wird danach
-- verschoben, wie teuer die Variante im Vergleich zu den anderen angeboten wird, höchstens auf das Halbe oder Doppelte.
local function middle(t) table.sort(t); return t[math.ceil(#t / 2)] end
local function variantTarget(med, mid, avg)
  if not avg then return med end
  return math.floor(math.min(med, avg * (mid and mid > 0 and math.max(0.5, math.min(2, med / mid)) or 1)) + 0.5)
end
local function variantLink(id, no) return ("item:%s::::::::%d::::1:%s"):format(id, UnitLevel("player") or 1, no) end
-- Variante über den sichtbaren Namen („… des Bären“), wenn der Link sie nicht verrät
local function byName(id, v, name)
  if not v.names or not v.full then
    v.names, v.full = {}, true
    for no in pairs(v.list) do
      if no ~= "0" then
        local n = C_Item.GetItemInfo(variantLink(id, no))
        if n then v.names[n] = no else v.full = false end
      end
    end
  end
  return v.names[name]
end
function FF.Variant(id, link, name)
  if rare.key ~= FF.key then rare = { key = FF.key } end
  local v = rare[id]
  if v == nil then
    v = false
    local all, sales = D.variants and D.variants[FF.key] or "", D.sales or ""
    local a, b = all:find(";" .. id .. "=", 1, true)
    local c, d = sales:find(";" .. id .. ":", 1, true)
    if a or c then
      v = { list = {}, sold = 0 }
      if c then
        local sold, avg = sales:match("^([%d%.]+):(%d+)", d + 1)
        v.sold, v.avg = math.floor(tonumber(sold) + 0.5), tonumber(avg)
      end
      if a then
        for no, minp, mkt, med, qty in all:sub(b + 1, all:find(";", b, true) - 1):gmatch("(%d+):(%d+):(%d+):(%d+):?(%d*)") do
          if no ~= "0" then v.meds = v.meds or {}; table.insert(v.meds, tonumber(med)) end
          v.list[no] = { minp = tonumber(minp), mkt = tonumber(mkt), med = tonumber(med), qty = tonumber(qty) }
        end
      end
    end
    if v and v.meds then v.mid = middle(v.meds) end
    rare[id] = v
  end
  if not v then return nil end
  local hit
  local numbers = type(link) == "string" and link:match("item:%d+:([%-%d:]*)")
  if numbers then for no in numbers:gmatch("%d+") do hit = hit or no ~= "0" and v.list[no] or nil end end
  -- dieselbe Endung gibt es unter mehreren Nummern
  local ending
  if not hit and numbers and D.suffix then
    for no in numbers:gmatch("%d+") do ending = ending or D.suffix[no] end
    if ending then for no, e in pairs(v.list) do if D.suffix[no] == ending and (not hit or e.minp < hit.minp) then hit = e end end end
  end
  if not hit and not ending and name and next(v.list) then local no = byName(id, v, name); hit = no and v.list[no] end
  local known = hit ~= nil or ending ~= nil
  local mixed = not known and next(v.list, v.list["0"] and "0" or nil) ~= nil
  hit = hit or v.list["0"]
  local target = hit and variantTarget(hit.med, known and v.mid, v.avg) or v.avg
  if not target then return nil end
  return { minp = hit and hit.minp, mkt = hit and hit.mkt or target, target = target, sold = v.sold, dir = 0, lo = 0, hi = 0, rare = true, qty = hit and hit.qty, mixed = mixed, safe = math.min(target, v.avg or target) }, known
end
-- Alle Varianten mit Namenszusatz im eigenen Haus: { id, no, link, x = Werte wie in FF.items, each = Verkäufe pro Tag und Variante }
local variants = {}
-- ---------- Händler ----------
-- Was der Händler für ein Stück zahlt, kennt nur das Spiel. Es wird einmal je Spielversion abgefragt und gemerkt.
-- db.merchant = was Händler selbst verlangen, gelernt beim Öffnen eines Händlers
function FF.VendorStock()
  local stock = FF.stock
  if stock then return stock end
  stock = {}; FF.stock = stock
  for id, x in pairs(FF.items) do if x.minp > 0 then stock[#stock + 1] = { id = id, x = x } end end
  for id, list in (D.variants and D.variants[FF.key] or ""):gmatch(";(%d+)=([%d:,]+)") do
    for no, minp, mkt, med, qty in list:gmatch("(%d+):(%d+):(%d+):(%d+):?(%d*)") do
      local v = { id = tonumber(id), x = { minp = tonumber(minp), mkt = tonumber(mkt), target = tonumber(med), sold = 0, dir = 0, lo = 0, hi = 0, rare = true, qty = tonumber(qty) } }
      if no ~= "0" then v.no, v.link = no, variantLink(id, no) end
      if no ~= "0" or not FF.items[v.id] then stock[#stock + 1] = v end
    end
  end
  return stock
end
-- Lädt die fehlenden Händlerpreise in kleinen Schritten; each() nach jedem Schritt, FF.vendorLeft = wie viele noch fehlen
function FF.VendorLoad(each)
  if FF.vendorLeft or FF.vendorDone and FF.vendorDone == FF.stock then return end -- je Preisstand nur ein Durchgang
  local db, build = FF.db, GetBuildInfo and select(2, GetBuildInfo()) or ""
  if db.vendorBuild ~= build then db.vendor, db.gear, db.vendorBuild = {}, {}, build end
  local seen, todo = {}, {}
  for _, v in ipairs(FF.VendorStock()) do if not seen[v.id] and (not db.vendor[v.id] or db.gear[v.id] == nil and FF.IsGear(v.id)) then seen[v.id] = true; todo[#todo + 1] = v.id end end
  if #todo == 0 then return end
  local round, again, i = 1, {}, 0
  FF.vendorLeft = #todo
  local function step()
    for _ = 1, 40 do
      i = i + 1
      local id = todo[i]
      if not id then break end
      local price = select(11, C_Item.GetItemInfo(id))
      if price then db.vendor[id] = price; FF.LearnGear(id); FF.vendorLeft = FF.vendorLeft - 1 else again[#again + 1] = id end
    end
    if i >= #todo then
      -- was das Spiel erst beim Server nachfragen musste, kommt in der nächsten Runde dran
      if #again == 0 or round >= 6 then FF.vendorLeft, FF.vendorDone = nil, FF.stock; each(true) return end
      todo, again, i, round = again, {}, 0, round + 1
      C_Timer.After(1, step)
    else C_Timer.After(0.1, step) end
    each(false)
  end
  step()
end
-- Verkaufsschnitt aller Varianten zusammen: Verkäufe pro Tag und Preis
function FF.Sales(id)
  if not FF.salesOf then
    FF.salesOf = {}
    for i, sold, avg in (D.sales or ""):gmatch("(%d+):([%d%.]+):(%d+)") do FF.salesOf[tonumber(i)] = { tonumber(sold), tonumber(avg) } end
  end
  return FF.salesOf[id]
end
function FF.Variants()
  if variants.key == FF.key then return variants end
  variants = { key = FF.key }
  local sales = {}
  for id, sold, avg in (D.sales or ""):gmatch("(%d+):([%d%.]+):(%d+)") do sales[id] = { tonumber(sold), tonumber(avg) } end
  for id, list in (D.variants and D.variants[FF.key] or ""):gmatch(";(%d+)=([%d:,]+)") do
    local s, all = sales[id], {}
    if s and s[1] >= 1 then
      for no, minp, mkt, med, qty in list:gmatch("(%d+):(%d+):(%d+):(%d+):?(%d*)") do
        if no ~= "0" then all[#all + 1] = { id = tonumber(id), no = no, link = variantLink(id, no),
          x = { minp = tonumber(minp), mkt = tonumber(mkt), target = tonumber(med), sold = math.floor(s[1] + 0.5), dir = 0, lo = 0, hi = 0, rare = true, qty = tonumber(qty) } } end
      end
      local meds = {}
      for i, v in ipairs(all) do meds[i] = v.x.target end
      local mid = #all > 0 and middle(meds)
      for _, v in ipairs(all) do v.x.target = math.min(variantTarget(v.x.target, mid, s[2]), s[2]); v.each = s[1] / #all; variants[#variants + 1] = v end
    end
  end
  return variants
end
function FF.Suffix(no) return D.suffix and D.suffix[no] end

-- Preis, den eine Ware im eigenen Auktionshaus hatte, als derselbe Feiertag das letzte Mal begann; nil = nicht gemessen
function FF.LastStart(start, id)
  local s = D.laststart and D.laststart[FF.key]
  return s and tonumber(s:match((";%d:%d:(%%d+);"):format(start, id)))
end
-- Einkäufe für kommende Feiertage, beste zuerst; dazu Einsatz und erwarteter Gewinn.
function FF.Fest()
  local fest, now = {}, GetServerTime()
  for _, p in ipairs(D.plans or {}) do
    local days = math.floor((p[1] - now) / 86400)
    if p[1] - now > 86400 and days < 14 then for _, e in ipairs(p[3]) do fest[e[1]] = fest[e[1]] or { p[2], e[2], days, p[1] } end end
  end
  return fest
end
function FF.Tips(money, skip)
  local all, fest = {}, FF.Fest()
  for id, x in pairs(FF.items) do
    local c, e = nil, fest[id]
    if e and x.sold >= 1 then
      -- normaler Preis = mittlerer Tagespreis; vom gemessenen Anstieg zählen nur vier Fünftel, weil es erst eine Messung gibt
      local v, hist = {}, (FF.History(id))
      for _, p in ipairs(hist) do if p > 0 then v[#v + 1] = p end end
      table.sort(v)
      if #v >= 10 then
        local base = math.min(v[math.ceil(#v / 2)], x.mkt)
        -- gemessen ist der Marktwert, verkauft wird zum billigsten Angebot: um diesen Abstand kleiner rechnen
        local w, k = {}, 1
        for i = math.max(1, #hist - 6), #hist do if hist[i] > 0 then w[#w + 1] = hist[i] end end
        table.sort(w)
        if x.usual and #w > 0 then k = math.min(1, x.usual / w[math.ceil(#w / 2)]) end
        local target, own = math.floor(base * e[2] * 0.8), FF.LastStart(e[4], id)
        -- im eigenen Haus gemessen: genau dieser Preis, wenn er zum heutigen Preisniveau noch passt
        if own then target = math.floor(math.min(own, base * e[2])) end
        target = math.floor(target * k)
        c = { why = "Feiertag", target = target, max = math.floor(FF.Net(target) / (own and 1.15 or 1.5)), sell = date("!am %d.%m.", e[4]), body = e[1] .. " beginnt am " .. date("!%d.%m.", e[4]) .. (own and " Zum letzten Start kostete es bei dir etwa " .. FF.Money(own) .. ". Erst einmal gemessen." or " Beim letzten Mal war es zum Start viel teurer. Das ist erst einmal gemessen.") }
      end
    end
    if c and not (skip and skip(id)) and x.minp >= 100 and x.minp <= c.max then
      c.risk, c.note = FF.Risk(id, x)
      if c.why == "Feiertag" and c.risk == 1 then c.risk, c.note = 2, "Der Anstieg zum Feiertag ist erst einmal gemessen." end
      c.lost, c.dep = FF.Lost(id, x, c.risk)
      c.id, c.buy, c.sold, c.gain = id, x.minp, x.sold, FF.Net(c.target) - x.minp - c.lost
      c.max = math.min(c.max, FF.Net(c.target) - c.lost - FF.MIN)
      local have = FF.db.stock[id] and FF.db.stock[id][1] or 0
      c.n = math.floor(math.min(x.sold * 0.25, money * 0.1 / x.minp)) - have
      if c.gain >= FF.MIN and c.gain <= c.buy * 3 and c.n > 0 and c.n * c.gain >= 2000 then c.score = c.gain * c.n * math.min(1, c.gain / c.buy + 0.3); all[#all + 1] = c end
    end
  end
  table.sort(all, function(a, b) if a.score == b.score then return a.id < b.id end return a.score > b.score end)
  while #all > 9 do table.remove(all) end
  local cost, gain = 0, 0
  for _, c in ipairs(all) do cost = cost + c.n * c.buy; gain = gain + c.n * c.gain end
  return all, cost, gain
end
-- alle Empfehlungen als eigener Einkaufsreiter, jede mit ihrem Höchstpreis; ein alter wird ersetzt
-- Was der angemeldete Charakter herstellen kann; gemerkt, sobald sein Berufsfenster offen war
function FF.Known()
  local who = UnitGUID and UnitGUID("player") or "?"
  FF.db.known[who] = FF.db.known[who] or {}
  return FF.db.known[who]
end
function FF.Learn()
  local T = C_TradeSkillUI
  if not T or not T.GetAllRecipeIDs or not T.GetRecipeInfo then return end
  if T.IsTradeSkillLinked and T.IsTradeSkillLinked() or T.IsTradeSkillGuild and T.IsTradeSkillGuild() or T.IsNPCCrafting and T.IsNPCCrafting() then return end
  local known = FF.Known()
  for _, id in ipairs(T.GetAllRecipeIDs() or {}) do local i = T.GetRecipeInfo(id); if i and i.learned then known[id] = true end end
end
-- Verwandlungen, Mondstoff und Salzstreuer haben eine Abklingzeit von Tagen
local SLOW = { [18560] = 1, [19566] = 1 }
for _, id in ipairs({ 11479, 11480, 17187, 17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566, 25146 }) do SLOW[id] = 2 end
function FF.Slow(r)
  if r.slow == nil then r.slow = SLOW[r.spell] or (C_Spell.GetSpellName(r.spell) or ""):find("[Tt]ransmut") and 2 or false end
  return r.slow or nil
end
-- Günstigster Weg zu den Zutaten: kaufen, oder selbst herstellen, wenn der Charakter das Rezept kann und es wenigstens
-- 5 % spart. Ergebnis: Kosten (nil, wenn etwas fehlt) und je Zutat, die selbst hergestellt wird, ihr Rezept.
function FF.Source(r, price)
  price = price or function(id) local i = FF.items[id]; return i and i.mkt end
  local known, cost, sub = FF.Known(), 0, nil
  for _, z in ipairs(r.reagents) do
    local best = price(z[1])
    for _, q in ipairs(FF.byProduct[z[1]] or {}) do
      if known[q.spell] and q ~= r and #q.reagents > 0 and not FF.Slow(q) then
        local c = 0
        for _, y in ipairs(q.reagents) do local p = price(y[1]); c = c and p and c + p * y[2] end
        c = c and c / q.qty
        if c and (not best or c < best * 0.95) then best, sub = c, sub or {}; sub[z[1]] = q end
      end
    end
    cost = cost and best and cost + best * z[2]
  end
  return cost, sub
end
-- was für so viele Durchgänge gekauft werden muss; have(id) = was schon da ist. Dazu, was vorher herzustellen ist.
function FF.Needs(r, times, have)
  local _, sub = FF.Source(r)
  local req, order, steps = {}, {}, {}
  local function add(id, n) if n > 0 then if not req[id] then order[#order + 1] = id end req[id] = (req[id] or 0) + n end end
  for _, z in ipairs(r.reagents) do
    local n, q = z[2] * times, sub and sub[z[1]]
    if q then
      local own = have and math.min(n, have(z[1])) or 0
      add(z[1], own); n = n - own
      local k = math.ceil(n / q.qty)
      if k > 0 then steps[#steps + 1] = { id = z[1], n = k * q.qty }; for _, y in ipairs(q.reagents) do add(y[1], y[2] * k) end end
    else add(z[1], n) end
  end
  return req, order, steps
end
-- eine sinnvolle Menge: höchstens ein Zehntel der Tagesverkäufe und nur, was das Gold hergibt
function FF.MakeCount(r, cost, money)
  local x = FF.items[r.id]
  if not x or not cost then return 1 end
  local n = math.max(1, math.floor(x.sold / 10 / r.qty))
  if cost > 0 then n = math.min(n, math.floor(money / cost)) end
  if FF.Slow(r) then n = math.min(n, 1) end
  for id, need in pairs((FF.Needs(r, 1))) do local q = FF.items[id] and FF.items[id].qty; if q and q > 0 then n = math.min(n, math.floor(q / need)) end end
  return math.max(1, n) * r.qty
end
-- lohnende Rezepte, die dieser Charakter kann und bezahlen kann
function FF.Makes(money, skip)
  local out, known = {}, FF.Known()
  for _, r in ipairs(FF.recipes) do
    local x = known[r.spell] and FF.items[r.id]
    if x and x.sold >= 10 and not (skip and skip(r)) then
      local cost = FF.Craft(r)
      if cost and cost > 0 and cost <= money then
        local m = FF.MakeSum(r, cost)
        local safe = m.sure >= 200 and m.sure * r.qty >= cost * (FF.MARGIN - 1) and m.risk < 3
        if safe or m.peak and m.gain >= 200 and FF.Risk(r.id, x) < 3 then
          m.recipe, m.n = r, FF.MakeCount(r, cost, money)
          if not safe then m.n = math.max(1, math.floor(m.n / 4 / r.qty)) * r.qty end
          m.score = (safe and m.sure or m.gain * 0.2) * m.n * (m.new and 0.5 or 1); out[#out + 1] = m
        end
      end
    end
  end
  table.sort(out, function(a, b) if a.score == b.score then return a.recipe.spell < b.recipe.spell end return a.score > b.score end)
  -- jedes Item nur einmal, und nur eine Verwandlung, weil sich alle dieselbe Abklingzeit teilen
  local best, seen, slow = {}, {}, false
  for _, m in ipairs(out) do
    local s = FF.Slow(m.recipe) == 2
    if not seen[m.recipe.id] and not (s and slow) then seen[m.recipe.id] = true; slow = slow or s; best[#best + 1] = m end
  end
  return best
end
-- alles je Stück: Zutaten, Verkaufspreis, verlorene Anzahlung, Gewinn
function FF.MakeSum(r, cost)
  local x = FF.items[r.id]
  local m = { cost = cost / r.qty }
  m.target, m.usual = FF.Now(x)
  m.risk, m.note = FF.Risk(r.id, x)
  -- Gemessen über 25 Tage im Auktionshaus PvE EU Allianz: Lohnte sich das Rezept schon am Tag davor, gab es bei 1 von 100
  -- Verlust, sonst bei 15 von 100
  local old = FF.Source(r, function(id) local v = FF.History(id); local p = v[#v - 1]; return p and p > 0 and p end)
  m.new = not (old and x.low3 and FF.Net(x.low3) >= old / r.qty * FF.MARGIN)
  if m.new and m.risk < 2 then m.risk, m.note = 2, "Gestern hat sich das noch nicht gelohnt." end
  m.lost, m.dep = FF.Lost(r.id, x, m.risk)
  m.gain = math.floor(FF.Net(m.target) - m.lost - m.cost)
  -- bleibt auch beim vorsichtigen Preis etwas übrig? Wenn nicht, lohnt es sich nur, solange der Preis so hoch steht
  m.sure = math.floor(FF.Net(math.min(m.target, FF.SellNow(x))) - m.lost - m.cost)
  if m.usual and m.gain > 0 and FF.Net(m.usual) - m.lost < m.cost then
    local k = FF.Peak(m.target, m.usual)
    m.peak, m.risk = true, math.max(m.risk, k < 5 and 3 or 2)
    m.note = "Der Preis ist gerade höher als sonst, üblich sind " .. FF.Money(m.usual) .. ". So ein Preis hielt in der Nachrechnung nur in " .. k .. " von 10 Fällen bis zum nächsten Tag. Stelle nur wenige her und verkaufe sie sofort."
  end
  return m
end
function FF.TipList(tips)
  local db, l = FF.db, { build = "tips", id = 0, n = #tips, name = "Empfohlene Ware", items = {} }
  FF.Home()
  for _, c in ipairs(tips) do l.items[#l.items + 1] = { id = c.id, n = c.n, max = c.max } end
  local at = #db.lists + 1
  for i, x in ipairs(db.lists) do if x.build == "tips" then at = i end end
  db.lists[at] = l; db.cur = at
end

-- Hergestellte Zauberstäbe lassen sich nicht entzaubern. Die vier vom Verzauberer stehen fest da, falls die Rezepte fehlen
local WANDS = { [11287] = true, [11288] = true, [11289] = true, [11290] = true }
function FF.NoMelt(id)
  if not id or WANDS[id] then return id ~= nil end
  if not (FF.byProduct and FF.byProduct[id]) then return false end
  local _, _, _, _, _, class, sub = C_Item.GetItemInfoInstant(id)
  return class == 2 and sub == 19
end
-- Güte, Stufe und Art der Ausrüstung; false = lässt sich nicht entzaubern, nil = das Spiel kennt das Item noch nicht
local function gearOf(item)
  if FF.NoMelt(tonumber(item) or tonumber(tostring(item):match("item:(%d+)"))) then return false end
  local _, _, quality, level, need, _, _, _, slot, _, _, class, sub = C_Item.GetItemInfo(item)
  if not quality then return nil end
  if not level or level < 1 then level = (need or 0) + 5 end
  if quality < 2 or quality > 4 or not (class == 2 and sub ~= 20 or class == 4) then return false end
  if not slot or slot == "" or slot == "INVTYPE_NON_EQUIP_IGNORE" or slot == "INVTYPE_BODY" or slot == "INVTYPE_TABARD" then return false end
  return quality, level, class == 2
end
-- merkt sich die Werte je Spielversion wie die Händlerpreise, damit nicht jedes Mal tausende Items nachgefragt werden
function FF.LearnGear(id)
  local quality, level, weapon = gearOf(id)
  if quality ~= nil then FF.db.gear[id] = quality and quality * 10000 + level * 10 + (weapon and 1 or 0) or 0 end
end
function FF.IsGear(id) local _, _, _, _, _, class = C_Item.GetItemInfoInstant(id); return class == 2 or class == 4 end
-- was ein Material nach Gebühr und verlorener Anzahlung vorsichtig gerechnet bringt; je Preisstand einmal
local mats = {}
local function matNet(id)
  local stamp = FF.key .. ":" .. FF.Stand() .. ":" .. (FF.rev or 0)
  if mats.stamp ~= stamp then mats = { stamp = stamp } end
  if mats[id] == nil then
    local x = FF.items[id]
    mats[id] = x and x.sold >= 1 and math.max(0, FF.Net(FF.SellNow(x)) - FF.Lost(id, x)) or false
  end
  return mats[id]
end
-- mittlerer Erlös der Materialien; nil, wenn für ein wichtiges kein Preis bekannt ist
local function worth(t)
  local sum = 0
  for _, m in ipairs(t) do
    local net = matNet(m[1])
    if net then sum = sum + net * (m[2] + m[3]) / 2 * m[4] elseif m[4] > .1 then return nil end
  end
  return math.floor(sum)
end
-- mittlerer Erlös nach Gebühr und das wahrscheinlichste Material; nil, wenn es nichts zu entzaubern gibt
function FF.Disenchant(item)
  local quality, level, weapon = gearOf(item)
  local t = quality and FF.Shatter(quality, level, weapon)
  local sum = t and worth(t)
  if sum then return sum, t[1], t end
end
-- Dasselbe für die Kaufvorschläge, aus den gemerkten Werten. Der Puffer ist größer als beim Flippen, weil es ein Mittelwert ist.
-- Ergebnis: Erlös, Höchstpreis, mögliche Materialien
FF.ENCH = 1.15
local asks, asksAt = 0, 0
local shapes = {}
function FF.Melt(id, level)
  if FF.NoMelt(id) then return nil end
  local g = FF.db.gear[id]
  if g == nil then
    if not FF.IsGear(id) then return nil end
    -- unbekannte Items nur in kleinen Mengen nachfragen
    if GetTime() - asksAt > 1 then asks, asksAt = 0, GetTime() end
    if asks >= 20 then return nil end
    asks = asks + 1; FF.LearnGear(id); g = FF.db.gear[id]
  end
  if not g or g == 0 then return nil end
  if level and level > 0 then g = math.floor(g / 10000) * 10000 + level * 10 + g % 10 end
  local t = shapes[g]
  if not t then t = FF.Shatter(math.floor(g / 10000), math.floor(g % 10000 / 10), g % 10 == 1); shapes[g] = t end
  local sum = t and worth(t)
  if sum then return sum, math.min(math.floor(sum / FF.ENCH), sum - FF.MIN), t end
end
-- wie oft ein einzelnes Teil weniger bringt, als es kostet (0 bis 1)
function FF.MeltLoss(t, price)
  local p = 0
  for _, m in ipairs(t) do
    local net = matNet(m[1]) or 0
    for k = m[2], m[3] do if net * k < price then p = p + m[4] / (m[3] - m[2] + 1) end end
  end
  return p
end

-- ---------- Rezepte und Listen ----------
-- Materialkosten, Gewinn nach Gebühr beim jetzt billigsten Angebot, dazu der übliche Stückpreis, aber nur wenn er
-- viel niedriger ist als das Angebot (dann steht gerade nur teure Ware da, die kaum jemand kauft)
function FF.Craft(r)
  local cost = FF.Source(r)
  if not cost then return nil end
  local p = FF.items[r.id]
  if not p then return cost end
  return cost, FF.Net(p.minp * r.qty) - cost - FF.Lost(r.id, p) * r.qty, (p.usual or p.target) < p.minp * 0.8 and (p.usual or p.target) or nil
end
-- Herstellungskosten pro Stück zum Marktwert. Zutaten, die nicht im Auktionshaus sind, werden wenn möglich selbst
-- hergestellt gerechnet; was gar nicht zu kaufen ist, steht im zweiten Wert als { id, anzahl }.
function FF.MakeCost(id, deep)
  local best, bestOut
  for _, r in ipairs(FF.byProduct[id] or {}) do
    local cost, out = 0, {}
    for _, z in ipairs(r.reagents) do
      local i, c, o = FF.items[z[1]], nil, nil
      if i then c = i.mkt elseif (deep or 0) < 2 then c, o = FF.MakeCost(z[1], (deep or 0) + 1); if o and #o > 0 then c = nil end end
      if c then cost = cost + c * z[2] else out[#out + 1] = z end
    end
    cost = cost / r.qty
    if #r.reagents > 0 and (not best or #out < #bestOut or #out == #bestOut and cost < best) then best, bestOut = cost, out end
  end
  return best, bestOut
end
function FF.BestRecipe(id)
  local best, bc
  for _, r in ipairs(FF.byProduct[id] or {}) do
    local c = FF.Craft(r)
    if c and (not bc or c / r.qty < bc) then best, bc = r, c / r.qty end
  end
  return best
end
function FF.ParseList(s)
  local name, body = (s or ""):match("^%s*FF1|([^|]*)|([%d%*,]*)%s*$")
  if not name then return nil end
  local l = { name = name ~= "" and name or "Import", items = {} }
  for id, n in body:gmatch("(%d+)%*(%d+)") do l.items[#l.items + 1] = { id = tonumber(id), n = tonumber(n) } end
  return #l.items > 0 and l or nil
end
function FF.List() return FF.db.lists[FF.db.cur] end
local function put(l, id, n)
  for _, e in ipairs(l.items) do if e.id == id then e.n = e.n + n return end end
  table.insert(l.items, { id = id, n = n })
end
-- Eigene Listen und Bau-Reiter liegen zusammen in db.lists; ein Bau-Reiter hat das Feld build.
-- Home ist die zuletzt benutzte eigene Liste, dorthin gehen einzelne Items.
function FF.Home()
  local db = FF.db
  if not FF.List().build then db.home = db.cur end
  local l = db.lists[db.home or 0]
  if not l or l.build then
    db.home = nil
    for i, x in ipairs(db.lists) do if not x.build then db.home = i break end end
    if not db.home then db.lists[#db.lists + 1] = { name = "Meine Liste", items = {} }; db.home = #db.lists end
  end
  return db.lists[db.home], db.home
end
function FF.AddItem(id, n) local l = FF.Home(); l.open = true; put(l, id, n) end
-- löscht eine Liste oder einen Reiter und zeigt danach die eigene Liste
function FF.RemoveList(i)
  local db = FF.db
  local _, home = FF.Home()
  table.remove(db.lists, i)
  if home > i then home = home - 1 elseif home == i then home = nil end
  if not db.lists[1] then db.lists[1] = { name = "Meine Liste", items = {} } end
  db.home = home; db.cur = home or 1
  local _, h = FF.Home(); db.cur = h
end
-- Was für andere Bau-Reiter schon da ist, zählt nicht noch einmal
local function free(id, own)
  local n = C_Item.GetItemCount(id, true, false, true) + (FF.db.pend[id] or 0)
  for _, l in ipairs(FF.db.lists) do
    if l.build and l ~= own and l.req and l.req[id] then
      local open = 0
      for _, e in ipairs(l.items) do if e.id == id then open = e.n end end
      n = n - math.max(0, l.req[id] - open)
    end
  end
  return math.max(0, n)
end
-- Bau-Reiter für n Stück, nur mit dem fehlenden Material. Für dasselbe Rezept wird die Menge im
-- vorhandenen Reiter erhöht. Fehlt nichts, entsteht kein Reiter und das Ergebnis ist nil.
function FF.Build(r, n, name)
  local db, times, l, at = FF.db, math.ceil(n / r.qty), nil, nil
  FF.Home()
  for i, x in ipairs(db.lists) do if x.build == r.spell and x.id == r.id then l, at = x, i end end
  l = l or { build = r.spell, id = r.id, n = 0 }
  l.n = l.n + times * r.qty; l.name = l.n .. "x " .. name; l.items = {}
  local order
  l.req, order, l.steps = FF.Needs(r, l.n / r.qty, function(id) return free(id, l) end)
  for _, id in ipairs(order) do
    local miss = l.req[id] - free(id, l)
    if miss > 0 then l.items[#l.items + 1] = { id = id, n = miss } end
  end
  if #l.items == 0 then if at then FF.RemoveList(at) end return nil end
  if not at then db.lists[#db.lists + 1] = l; at = #db.lists end
  db.cur = at
  return l
end

-- ---------- Buchhaltung ----------
-- stock[id] = { n, kosten }: gekaufte, noch nicht verkaufte Ware
local function addStock(id, n, cost)
  local s = FF.db.stock[id] or { 0, 0 }
  s[1], s[2] = s[1] + n, s[2] + cost
  FF.db.stock[id] = s
end
local function log(e)
  local b = FF.db.book
  b[#b + 1] = e
  if #b > 3000 then table.remove(b, 1) end
end
function FF.Paid(id)
  local s = FF.db.stock[id]
  if s and s[1] > 0 then return s[2] / s[1] end
  return FF.db.paid[id]
end
-- plan = angepeilter Verkaufspreis, shop = Ware, die zum Händler soll und deshalb nicht auf den Verkauf im AH wartet
function FF.Bought(id, n, total, byMail, plan, shop, melt)
  if byMail then
    -- im Addon gekaufte Ware ist schon verbucht, ihre Post nicht noch einmal zählen
    local known = math.min(n, FF.db.pend[id] or 0)
    FF.db.pend[id] = (FF.db.pend[id] or 0) - known
    if FF.db.pend[id] <= 0 then FF.db.pend[id] = nil end
    if known >= n then return end
    total, n = total * (n - known) / n, n - known
  else FF.db.pend[id] = (FF.db.pend[id] or 0) + n end
  total = math.floor(total + 0.5)
  if not shop then addStock(id, n, total) end
  FF.db.paid[id] = math.floor(total / n + 0.5)
  log({ t = GetServerTime(), k = "B", id = id, n = n, sum = total, plan = plan, shop = shop, melt = melt or nil, left = not shop and n or nil })
end
function FF.Sold(id, name, n, gross, fee)
  local e = { t = GetServerTime(), k = "S", id = id, name = name, n = n, sum = gross - fee, fee = fee, cost = 0, own = n }
  local s = id and FF.db.stock[id]
  if s and s[1] > 0 then
    local m = math.min(n, s[1]); local c = math.floor(s[2] * m / s[1] + 0.5)
    e.cost, e.own = c, n - m
    -- im Verlauf steht bei jedem Einkauf, wie viel davon noch nicht verkauft ist
    local rest = m
    for _, b in ipairs(FF.db.book) do
      if rest <= 0 then break end
      if b.k == "B" and b.id == id and (b.left or 0) > 0 then local k = math.min(rest, b.left); b.left, rest = b.left - k, rest - k end
    end
    s[1], s[2] = s[1] - m, s[2] - c
    if s[1] <= 0 then FF.db.stock[id] = nil end
  end
  log(e)
end
-- days = 0: alles. own = Einnahmen aus Ware ohne bekannten Einkauf, zählt nicht als Gewinn
function FF.Report(days)
  local now = GetServerTime()
  local today = date("*t", now); local midnight = time({ year = today.year, month = today.month, day = today.day, hour = 0 })
  local r = { inn = 0, out = 0, fee = 0, profit = 0, own = 0, days = {}, items = {} }
  local by = {}
  for _, e in ipairs(FF.db.book) do
    local ago = e.t >= midnight and 0 or math.floor((midnight - e.t) / 86400) + 1
    if days == 0 or ago < days then
      if e.k == "B" then r.out = r.out + e.sum
      else
        local part = (e.n - e.own) / e.n
        local own, profit = e.sum * (1 - part), e.sum * part - e.cost
        r.inn, r.fee, r.own, r.profit = r.inn + e.sum + e.fee, r.fee + e.fee, r.own + own, r.profit + profit
        r.days[ago] = (r.days[ago] or 0) + profit
        local key = e.id or e.name
        local x = by[key]
        if not x then x = { id = e.id, name = e.name, n = 0, cost = 0, profit = 0, own = 0, last = 0 }; by[key] = x; r.items[#r.items + 1] = x end
        x.n, x.cost, x.profit, x.own, x.last = x.n + e.n, x.cost + e.cost, x.profit + profit, x.own + own, e.t
      end
    end
  end
  table.sort(r.items, function(a, b) if a.profit == b.profit then return a.own > b.own end return a.profit > b.profit end)
  return r
end

-- ---------- Neuigkeiten und Feiertage ----------
-- D.news: { von, bis, text, { ids } }   D.events: { { "Name", ... }, text, { ids } } (Name = Teil des Titels im Spielkalender)
FF.calendar = {}
local function stamp(t) return time({ year = t.year, month = t.month, day = t.monthDay, hour = t.hour or 0, min = t.minute or 0 }) end
function FF.ReadCalendar()
  if not C_Calendar or not C_DateAndTime or not C_DateAndTime.GetCurrentCalendarTime then return end
  if CalendarFrame and CalendarFrame:IsShown() then return end -- den offenen Kalender des Spielers nicht umblättern
  local now, list, seen = C_DateAndTime.GetCurrentCalendarTime(), {}, {}
  C_Calendar.SetAbsMonth(now.month, now.year)
  for m = 0, 2 do
    local info = C_Calendar.GetMonthInfo(m)
    for day = m == 0 and now.monthDay or 1, info and info.numDays or 0 do
      for i = 1, C_Calendar.GetNumDayEvents(m, day) or 0 do
        local e = C_Calendar.GetDayEvent(m, day, i)
        if e and e.calendarType == "HOLIDAY" and e.title and e.startTime and e.endTime then
          local from, to = stamp(e.startTime), stamp(e.endTime)
          local key = e.title .. from
          if not seen[key] and to > stamp(now) then
            seen[key] = true
            local x = { title = e.title, from = from, to = to, icon = e.iconTexture, ids = {} }
            for _, k in ipairs(D.events or {}) do
              for _, word in ipairs(k[1]) do if e.title:lower():find(word:lower(), 1, true) then x.text, x.ids = k[2], k[3] end end
            end
            list[#list + 1] = x
          end
        end
      end
    end
  end
  table.sort(list, function(a, b) return a.from < b.from end)
  FF.calendar = list
end
-- Hinweis zu einem Item: laufende Neuigkeit oder Feiertag, der läuft oder in 7 Tagen beginnt
function FF.Note(id)
  local now = GetServerTime()
  for _, n in ipairs(D.news or {}) do
    if n[1] <= now and now <= n[2] then for _, i in ipairs(n[4]) do if i == id then return "Neuigkeit", n[3] end end end
  end
  for _, e in ipairs(FF.calendar) do
    if e.from - now < 604800 then for _, i in ipairs(e.ids) do if i == id then return e.title, e.text end end end
  end
end

-- ---------- Einstellungen ----------
function FF.Init()
  FlipFinderDB = FlipFinderDB or {}
  local db = FlipFinderDB
  FF.db = db
  if not db.lists then
    db.lists = {}
    for _, p in ipairs(D.presets) do db.lists[#db.lists + 1] = FF.ParseList("FF1|" .. p[1] .. "|" .. p[2]) end
    db.lists[#db.lists + 1] = { name = "Meine Liste", items = {} }
  end
  db.cur = math.min(db.cur or 1, #db.lists)
  for k, v in pairs({ dur = 3, days = 7, fsort = 1 }) do if db[k] == nil then db[k] = v end end
  for _, k in ipairs({ "paid", "scans", "stock", "book", "pend", "names", "vendor", "gear", "merchant", "known", "depRate" }) do db[k] = db[k] or {} end
  if db.autoscan == nil then db.autoscan = true end
  -- seit 4.1.2 laufen nur die besten 500 Waren im Kreis, einmal für alle umgestellt; der Schalter steht auf der Kaufen-Seite
  if not db.loop then db.loop, db.hotonly, db.autoscan = true, true, true end
  if db.melt == nil then db.melt = true end -- Ausrüstung zum Entzaubern vorschlagen
  db.automail = nil -- die Post wird nur noch auf Knopfdruck geholt
  if db.key ~= "F" and db.key ~= "" then db.key = "SPACE" end; db.keep = db.keep or {}
  if db.auto == nil then db.auto = true end -- öffnet sich mit dem Auktionshaus
  for k, v in pairs({ sound = true }) do if db[k] == nil then db[k] = v end end
  db.greens, db.budget, db.purse, db.way = nil, nil, nil, nil -- gab es nur bis Version 3
  return db
end
