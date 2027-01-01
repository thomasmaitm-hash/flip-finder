
-- ---------- Was auf einer Karte steht ----------
-- sub = Zeile unter dem Namen, risk, gain + gl = Zahl rechts, btn + style + go = Knopf, warn = Farbe der Unterzeile
local FACE, MORE = {}, {}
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
      if good == 0 then c.sub, c.warn, c.style = "Zu teuer geworden, es lohnt sich nicht mehr", "amber", "plain"
      elseif n > good then c.sub, c.warn = "Nur die ersten " .. good .. " Stück lohnen sich", "amber" end
    end
  elseif slot(d).late then c.sub, c.warn = "Keine Antwort vom Auktionshaus, klicke noch einmal", "amber" end
  return c
end
local function first(d) local L = slot(d).L; return L and L.offers[1] and L.offers[1][1] end
function FACE.flip(d, n)
  local fl = FF.Flip(d.id, 1, first(d), d.green and d.x)
  d.fl = fl
  if not fl then return buyFace(d, { sub = "Keine Verkaufsdaten" }, n) end
  local sure = d.x.nextAt and not d.no
  return buyFace(d, { sub = "Einkauf " .. G(fl.buy) .. " · Verkauf " .. G(fl.target) .. (sure and "" or " · geschätzt"), risk = fl.risk, gain = G(fl.profit), gl = "Gewinn pro Stück", bad = fl.profit < 0 }, n, fl.max)
end
function FACE.fest(d, n)
  local c, b = d.c, first(d) or d.x.minp
  return buyFace(d, { sub = "Einkauf " .. G(b) .. " · Verkauf " .. G(c.target) .. " " .. c.sell, risk = c.risk, gain = G(FF.Net(c.target) - c.lost - b), gl = "Gewinn pro Stück" }, n, c.max)
end
function FACE.vendor(d, n)
  local b = first(d) or d.x.minp
  return buyFace(d, { sub = "Einkauf " .. G(b) .. " · Händler zahlt " .. G(d.price), risk = 0, gain = G(d.price - b), gl = "Gewinn pro Stück", bad = d.price < b }, n, d.price - 1)
end
function FACE.shop(d, n)
  local b = first(d) or d.x.minp
  return buyFace(d, { sub = "Hier " .. G(b) .. " · beim Händler " .. G(d.price), gain = G(d.price - b), gl = "Du sparst pro Stück", bad = d.price < b }, n, d.price - 1)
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
    c.sub = "Zutaten " .. G(math.floor(m.cost)) .. " · Verkauf " .. G(m.target)
    c.risk, c.gain, c.gl, c.bad = m.risk, G(m.gain), m.gain < 0 and "Verlust pro Stück" or "Gewinn pro Stück", m.gain < 0
    if m.gain <= 0 then c.style = "plain" end
    if d.mine and m.cost * n > GetMoney() then c.sub, c.warn = "Die Zutaten kosten zusammen etwa " .. G(math.floor(m.cost * n)), "amber"
    elseif x.sold < 1 then c.sub, c.warn = "Wird kaum gekauft", "amber" end
  end
  return c
end
function FACE.bag(d, n)
  local price, guess = priceOf(d)
  local w, x = wait(d), d.x
  local risk = FF.Risk(d.id, x)
  local c = { btn = w or "Einstellen", style = "gold", off = not atAH or w and w ~= "Bestätigen", go = function() post(d) end }
  if not price then c.sub, c.warn, c.btn, c.style = "Kein Preis bekannt", "amber", w or "Preis", "plain"; c.off = w ~= nil return c end
  local net = FF.Net(price)
  local lost = FF.Lost(d.id, x or { sold = 0 }, risk)
  c.sub = G(price) .. " pro Stück" .. (n > 1 and FF.Bundle(d) and " · als Bündel" or "") .. (guess and " · geschätzt" or "")
  c.risk, c.gain, c.gl = risk, G(net * n), "Du bekommst"
  local shop = db.vendor[d.id] or select(11, C_Item.GetItemInfo(d.id)) or 0
  if shop > 0 and shop > net - lost then c.sub, c.warn, c.style, d.shop = "Besser zum Händler, er zahlt " .. G(shop), "amber", "plain", shop end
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
  return { sub = count(x.sold) .. " Verkäufe am Tag", word = w, wc = col, gain = G(x.mkt), gl = "Marktwert", btn = "Merken", style = "plain", go = function() note(d) end }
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
  return { offers = true, max = d.price - 1, t3 = { { "Einkauf zusammen", G(sum) }, { "Händler zahlt", G(d.price * n) }, { "AH-Gebühr", "keine" }, { "Gewinn zusammen", G(d.price * n - sum), "accent" } }, note = d.no and "Suche diese Ausrüstung und kaufe nur, was weniger als " .. G(d.price) .. " kostet." or "Sicherer Gewinn: Jeder Händler nimmt es zu diesem Preis, sooft du willst." }
end
function MORE.shop(d, n)
  return { offers = true, max = d.price - 1, t3 = { { "Beim Händler", G(d.price * n) } }, note = "Zum Selbstverbrauchen: Der Händler verkauft es teurer, als es hier kostet.", a = { "Auf die Liste", function() note(d) end } }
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
    t2[i] = { req[id] .. "x " .. (itemName(id) or "lädt …"), FF.items[id] and G(FF.items[id].mkt * req[id]) or "nicht im AH" }
  end
  local t3, text = {}, nil
  if m then
    t3 = { { "Zutaten zusammen", G(math.floor(m.cost * n)) }, { "AH-Gebühr", G((m.target - FF.Net(m.target)) * n) }, (depositLine(m.dep, m.lost, n)), { "Verkäufe am Tag", count(x.sold) }, { m.gain < 0 and "Verlust zusammen" or "Gewinn zusammen", G(m.gain * n), m.gain > 0 and "accent" or "red" } }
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
  local t = { { "Heute verkaufen für", G(FF.SellNow(x)) }, { "Schnitt über 7 Tage", n > 0 and G(s / n) or "–" } }
  if dir then t[3] = { "In 3 Tagen", G(x.lo) .. " bis " .. G(x.hi), col } end
  local make, cheap = FF.MakeText(d.id, x); if make then t[#t + 1] = { "Selbst herstellen", make, cheap and "accent" or nil } end
  local a, b = FF.Note(d.id)
  return { offers = true, t3 = t, fan = dir and { x.lo, x.hi, K.C[col] } or nil, note = a and a .. ": " .. b or dirNote(x) }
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
