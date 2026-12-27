// Preise immer in Kupfer (1g = 100s = 10000c)
const F = ['id', 'sfx', 'name', 'minp', 'mkt', 'med', 'qty', 'chg24', 'sold_per_day', 'avg_sale', 'bkey'];
const parseMoney = s => {
  s = String(s).trim().toLowerCase();
  if (/^(\d+([.,]\d+)?\s*[gsck]\s*)+$/.test(s)) {
    let c = 0;
    for (const [, n, u] of s.matchAll(/(\d+(?:[.,]\d+)?)\s*([gsck])/g)) c += parseFloat(n.replace(',', '.')) * { g: 10000, s: 100, c: 1, k: 1 }[u];
    return Math.round(c);
  }
  return /^\d+([.,]\d+)?$/.test(s) ? Math.round(parseFloat(s.replace(',', '.')) * 10000) : NaN;
};
const money = c => {
  c = Math.abs(Math.round(c));
  const g = Math.floor(c / 10000), s = Math.floor(c / 100) % 100, k = c % 100;
  return [g && g.toLocaleString('de-DE') + 'g', s && s + 's', k && g < 1 && k + 'c'].filter(Boolean).join(' ') || '0c';
};
// Nur Items, die sich regelmäßig verkaufen, plus alles aus Rezepten (keep)
const slim = (d, keep = new Set()) => {
  const ix = F.map(f => d.fields.indexOf(f)), s = d.fields.indexOf('sold_per_day'), a = d.fields.indexOf('avg_sale'), m = d.fields.indexOf('minp');
  return { ts: d.ts, rows: d.rows.filter(r => r[m] > 0 && (r[s] >= 0.5 && r[a] > 0 || keep.has(r[0]) && !r[1])).map(r => ix.map(i => r[i])) };
};
const obj = r => Object.fromEntries(F.map((f, i) => [f, r[i]]));
// buy/sell: Zeilen des Kauf- und Verkaufshauses. o: {cut %, deposit c, mode 'safe'|'normal', roi %}
const findFlips = (buy, sell, o) => {
  const key = r => r.id + '|' + r.bkey + '|' + r.sfx, S = new Map(sell.map(r => { const x = obj(r); return [key(x), x]; })), same = buy === sell, out = [];
  for (const r of buy) {
    const b = obj(r), s = S.get(key(b)); if (!s) continue;
    // Nie mehr ansetzen, als Käufer laut TSM im Schnitt zahlen; in einem fremden Haus höchstens das dort günstigste Angebot
    const target = Math.min(s.avg_sale, o.mode === 'safe' ? s.mkt : s.med, same ? Infinity : s.minp);
    const net = Math.floor(target * (1 - o.cut / 100)) - o.deposit, profit = net - b.minp;
    if (profit <= 0) continue;
    const warn = [];
    if (s.chg24 != null && s.chg24 < -25) warn.push(`Preis fällt: ${Math.round(s.chg24)} % in 24 Stunden`);
    if (same && s.mkt < target * 0.7) warn.push('viele billigere Angebote vor dir');
    if (s.qty > s.sold_per_day * 10) warn.push('Markt ist überfüllt');
    if (b.sfx || b.bkey) warn.push('Variante, Verkaufspreis nur geschätzt');
    out.push({ id: b.id, name: b.name + (b.sfx ? ' ' + b.sfx : ''), price: b.minp, target, profit, roi: profit / b.minp * 100,
      sold: s.sold_per_day, qty: s.qty, day: profit * Math.min(s.sold_per_day, 5), max: Math.floor(net / (1 + o.roi / 100)), warn });
  }
  return out;
};
const slimRecipes = d => d.recipes.map(r => ({ id: r.spell, name: r.name, prof: r.profession, product: r.product, qty: r.qty || 1, skill: r.skill || r.yellow || 0, reagents: r.reagents }));
const recipeIds = rs => new Set(rs.flatMap(r => [r.product, ...r.reagents.map(x => x[0])]).filter(Boolean));
// Grundversionen eines Hauses als Map id -> Item
const index = rows => { const m = new Map(); for (const r of rows) { const x = obj(r); if (!x.sfx && !x.bkey) m.set(x.id, x); } return m; };
const fair = x => x.avg_sale > 0 ? Math.min(x.mkt, x.avg_sale) : x.mkt;
// Mondstoff und Transmutationen haben eine Abklingzeit: höchstens einmal am Tag gerechnet
const cooldown = r => r.product === 14342 || /^Transmutieren|transmutieren$/.test(r.name);
// Kosten und Gewinn eines Rezepts; missing = Zutaten ohne AH-Angebot
const craft = (r, m) => {
  let cost = 0; const missing = [];
  for (const [id, n] of r.reagents) { const x = m.get(id); if (x) cost += x.mkt * n; else missing.push(id); }
  const p = r.product && m.get(r.product), sell = p ? fair(p) : null;
  const profit = p && !missing.length ? Math.floor(sell * r.qty * 0.95) - 1 - cost : null;
  return { ...r, cost, missing, sell, profit, sold: p ? p.sold_per_day : 0, day: profit == null ? -Infinity : profit * Math.min(p.sold_per_day / r.qty, cooldown(r) ? 1 : 5) };
};
// Günstigstes vollständig bezahlbares Rezept für ein Produkt
const bestRecipe = (id, rs, m) => rs.filter(r => r.product === id).map(r => craft(r, m)).filter(r => !r.missing.length).sort((a, b) => a.cost / a.qty - b.cost / b.qty)[0] || null;
// Einkaufsliste [{id,n,how}] -> zusammengefasste Materialien
const materials = (list, rs, m) => {
  const need = new Map(), add = (id, n) => need.set(id, (need.get(id) || 0) + n);
  for (const e of list) { const r = e.how === 'craft' && bestRecipe(e.id, rs, m); if (r) for (const [id, n] of r.reagents) add(id, n * Math.ceil(e.n / r.qty)); else add(e.id, e.n); }
  return [...need].map(([id, n]) => { const x = m.get(id); return { id, n, unit: x ? x.mkt : null, total: x ? x.mkt * n : null, short: x ? x.qty < n : false }; });
};
// Verkaufsempfehlung; paid = bezahlter Stückpreis oder 0
const advise = (x, paid) => {
  const lone = x.minp < x.mkt * 0.8, price = lone ? x.mkt : x.minp, even = paid ? Math.ceil((paid + 1) / 0.95) : 0;
  const usual = x.avg_sale || x.med, net = Math.floor(price * 0.95) - 1;
  const tip = even && price < even ? 'Warten: unter deiner Kostendeckung' : price < usual * 0.7 ? 'Eher warten: Preis ist gerade niedrig' : lone ? 'Einstellen, einzelnes Billigangebot ignorieren' : 'Jetzt einstellen';
  return { price, even, net, profit: paid ? net - paid : null, tip };
};
if (typeof module !== 'undefined') module.exports = { parseMoney, money, slim, findFlips, F, obj, slimRecipes, recipeIds, index, fair, craft, bestRecipe, materials, advise };
