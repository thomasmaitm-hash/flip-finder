{
const $ = i => document.getElementById(i), KEY = 'wowflip3', API = 'https://umbralmarket.com/api/forever/v1';
const esc = s => String(s).replace(/[&<>"']/g, c => '&#' + c.charCodeAt() + ';');
const FIELDS = ['set', 'fac', 'way', 'mode', 'risk', 'budget', 'minp', 'roi', 'sold', 'q', 'sort', 'prof', 'cq', 'cshow', 'csort', 'range'];
const PROF = { alchemy: 'Alchemie', blacksmithing: 'Schmiedekunst', cooking: 'Kochkunst', enchanting: 'Verzauberkunst', engineering: 'Ingenieurskunst', 'first-aid': 'Erste Hilfe', fishing: 'Angeln', herbalism: 'Kräuterkunde', leatherworking: 'Lederverarbeitung', mining: 'Bergbau', skinning: 'Kürschnerei', tailoring: 'Schneiderei' };
let st = { f: {}, lists: null, cur: 0, stock: [], item: 13446 };
try { st = { ...st, ...JSON.parse(localStorage[KEY] || '{}') }; } catch {}
if (!st.lists?.length) st.lists = [{ name: 'Raid: Zauber', items: [], preset: 'Raid: Zauber' }];
const save = () => { st.f = Object.fromEntries(FIELDS.map(i => [i, $(i).value])); try { localStorage[KEY] = JSON.stringify(st); } catch {} };

// ---- Daten: erst live (lokal geöffnete Datei), sonst mitgelieferter Stand
let live = true, recipes = [], names = {}, M = null, H = null, run = 0, limit = 100;
const cache = {};
const local = async p => { const r = await fetch('data/' + p); if (!r.ok) throw Error(p); return r.json(); };
const get = async (key, url, conv, file) => {
  const c = cache[key]; if (c && Date.now() - c.at < 36e5) return c.d;
  let d;
  if (live) try { const r = await fetch(API + url); if (!r.ok) throw 0; d = conv(await r.json()); } catch { live = false; }
  if (!d) d = await local(file);
  cache[key] = { d, at: Date.now() }; return d;
};
const house = f => get($('set').value + f, `/items?region=eu&set=${$('set').value}&faction=${f}&loc=de`, d => slim(d, recipeIds(recipes)), `${$('set').value}-${f}.json`);
const HOUSE = { A: [110, 113], B: [111, 114], D: [119, 120], E: [123, 124] };
const history = () => { const s = $('set').value, f = $('fac').value; return get('h' + s + f, `/history?region=eu&house=${HOUSE[s][+(f === 'horde')]}`, d => ({ days: d.days, items: Object.entries(d.items).map(([id, v]) => [+id, v.map(x => x && x[1]), v.map(x => x && Math.round(x[3]))]) }), `h-${s}-${f}.json`); };
const nameOf = id => M?.get(id)?.name || names[id] || 'Item ' + id;
const itemBtn = id => `<button class="link" type="button" data-item="${+id}">${esc(nameOf(id))}</button>`;
const table = (heads, rows) => `<table><thead><tr>${heads.map(h => `<th>${h}</th>`).join('')}</tr></thead><tbody>${rows.map(r => `<tr${r.done ? ' class="done"' : ''}>${r.map((v, i) => `<td data-l="${i ? heads[i] : ''}">${v}</td>`).join('')}</tr>`).join('')}</tbody></table>`;
const cash = (i, d) => { const v = $(i).value.trim(), n = v ? parseMoney(v) : d; $(i).setAttribute('aria-invalid', Number.isNaN(n)); return Number.isNaN(n) ? d : n; };
const signed = c => (c < 0 ? '−' : '') + money(c);
const find = v => { v = v.trim().toLowerCase(); if (!v) return null; for (const x of M.values()) if (x.name.toLowerCase() === v) return x; const hit = [...M.values()].filter(x => x.name.toLowerCase().includes(v)); return hit.length === 1 ? hit[0] : null; };
const NOTFOUND = 'Item nicht gefunden. Wähle einen Namen aus der Vorschlagsliste.';

// ---- Flips
const drawFlips = () => {
  const way = $('way').value, min = +$('roi').value || 0, bud = cash('budget', Infinity), mp = cash('minp', 0), so = +$('sold').value || 0, q = $('q').value.trim().toLowerCase(), k = $('sort').value;
  const a = way === 'in' ? H.neutral.rows : H.own.rows, b = way === 'same' ? a : way === 'in' ? H.own.rows : H.neutral.rows;
  const all = findFlips(a, b, { cut: way === 'out' ? 15 : 5, deposit: 1, mode: $('mode').value, roi: min }).filter(i => i.name.toLowerCase().includes(q) && i.price <= bud && i.profit >= mp && i.roi >= min && i.sold >= so);
  const r = ($('risk').value === 'show' ? all : all.filter(i => !i.warn.length)).sort((x, y) => y[k] - x[k]), hid = all.length - r.length;
  $('sum').textContent = `${r.length} Items lohnen sich` + (r.length > 100 ? ', die besten 100 sind zu sehen' : '') + (hid ? `. ${hid} riskante sind ausgeblendet.` : '.');
  $('flips').innerHTML = r.length ? table(['Item', 'Kaufen für', 'Verkaufen für', 'Gewinn', 'Rendite', 'Verkäufe/Tag', 'Höchstens zahlen'], r.slice(0, 100).map(i => [
    `<button class="link" type="button" data-item="${+i.id}">${esc(i.name)}</button>` + (i.warn.length ? `<small>${esc(i.warn.join(', '))}</small>` : ''), money(i.price), money(i.target), `<b>${money(i.profit)}</b>`, Math.round(i.roi) + ' %', i.sold.toLocaleString('de-DE', { maximumFractionDigits: 1 }), money(i.max)]))
    : '<p>Mit diesen Filtern lohnt sich gerade nichts. Senke Mindestgewinn oder Rendite, probiere den Weg über Blackwater oder lass riskante Items anzeigen.</p>';
};

// ---- Einkaufen
const list = () => st.lists[st.cur] || st.lists[st.cur = 0];
const cheaper = id => { const r = bestRecipe(id, recipes, M), x = M.get(id); return r && x && r.cost / r.qty < x.mkt ? 'craft' : 'buy'; };
const fill = (l, p) => { l.items = PRESETS[p].filter(([id]) => M.has(id) || bestRecipe(id, recipes, M)).map(([id, n]) => ({ id, n, how: cheaper(id) })); l.done = []; delete l.preset; };
const addTo = (id, n) => { const l = list(), e = l.items.find(x => x.id === id); if (e) e.n += n; else l.items.push({ id, n, how: cheaper(id) }); save(); };
const drawBuy = () => {
  const l = list(); if (l.preset) fill(l, l.preset); l.done ||= [];
  $('list').innerHTML = st.lists.map((x, i) => `<option value="${i}"${i === st.cur ? ' selected' : ''}>${esc(x.name)}</option>`).join('');
  if (document.activeElement !== $('lname')) $('lname').value = l.name;
  $('entries').innerHTML = l.items.length ? table(['Auf der Liste', 'Anzahl', 'Fertig kaufen', 'Selbst herstellen', 'Weg', ''], l.items.map((e, i) => { const x = M.get(e.id), r = bestRecipe(e.id, recipes, M);
    return [itemBtn(e.id), `<input type="number" min="1" value="${+e.n}" data-n="${i}" aria-label="Anzahl">`, x ? money(x.mkt * e.n) : 'kein Angebot', r ? money(r.cost * Math.ceil(e.n / r.qty)) : '–',
      `<select data-how="${i}" aria-label="Weg"><option value="buy">kaufen</option>${r ? `<option value="craft"${e.how === 'craft' ? ' selected' : ''}>herstellen</option>` : ''}</select>`, `<button class="sec" type="button" data-del="${i}">Entfernen</button>`]; }))
    : '<p>Diese Liste ist leer. Füge ein Item hinzu oder lade eine fertige Liste.</p>';
  const m = materials(l.items, recipes, M), open = m.filter(x => !l.done.includes(x.id));
  $('mats').innerHTML = m.length ? `<p class="big">${money(open.reduce((s, x) => s + (x.total || 0), 0))}</p><p class="hint">Geschätzt für alles, was noch nicht abgehakt ist.</p>` + table(['Material', 'Anzahl', 'Stückpreis', 'Zusammen', 'Gekauft'], m.map(x => Object.assign([itemBtn(x.id) + (x.short ? '<small>zu wenig im AH</small>' : ''), x.n, x.unit == null ? 'kein Angebot' : money(x.unit), x.total == null ? '–' : `<b>${money(x.total)}</b>`, `<input type="checkbox" data-done="${x.id}" aria-label="Gekauft"${l.done.includes(x.id) ? ' checked' : ''}>`], { done: l.done.includes(x.id) }))) : '<p>Noch nichts zu kaufen.</p>';
  $('code').value = `FF1|${l.name.replace(/\|/g, ' ')}|${open.map(x => x.id + '*' + x.n).join(',')}`;
};

// ---- Verkaufen
const drawSell = () => {
  $('stock').innerHTML = st.stock.length ? table(['Item', 'Anzahl', 'Einstellen für', 'Ab hier Gewinn', 'Gewinn gesamt', 'Verkäufe/Tag', ''], st.stock.map((s, i) => { const x = M.get(s.id);
    if (!x) return [itemBtn(s.id) + '<small>gerade kein Angebot zum Vergleichen</small>', s.n, '–', '–', '–', '–', `<button class="sec" type="button" data-sdel="${i}">Entfernen</button>`];
    const a = advise(x, s.paid);
    return [itemBtn(s.id) + `<small>${a.tip}</small>`, `<input type="number" min="1" value="${+s.n}" data-sn="${i}" aria-label="Anzahl">`, money(a.price), s.paid ? money(a.even) : '–', a.profit == null ? '–' : `<b>${signed(a.profit * s.n)}</b>`, x.sold_per_day.toLocaleString('de-DE', { maximumFractionDigits: 1 }), `<button class="sec" type="button" data-sdel="${i}">Entfernen</button>`]; }))
    : '<p>Noch nichts eingetragen.</p>';
};

// ---- Herstellen
const drawCraft = () => {
  const p = $('prof').value, q = $('cq').value.trim().toLowerCase(), k = $('csort').value, v = x => x[k] ?? -Infinity;
  const r = recipes.filter(x => (!p || x.prof === p) && (!q || x.name.toLowerCase().includes(q) || (x.product && nameOf(x.product).toLowerCase().includes(q)))).map(x => craft(x, M)).filter(x => $('cshow').value === 'all' || x.profit > 0)
    .sort((a, b) => k === 'name' ? a.name.localeCompare(b.name, 'de') : k === 'skill' ? a.skill - b.skill : (v(b) > v(a)) - (v(b) < v(a)) || a.name.localeCompare(b.name, 'de'));
  $('csum').textContent = `${r.length.toLocaleString('de-DE')} Rezepte. Der Gewinn gilt pro Herstellung, nach 5 % AH-Gebühr. Mondstoff und Transmutationen zählen wegen der Abklingzeit nur einmal pro Tag.`;
  $('crafts').innerHTML = table(['Rezept', 'Material', 'Verkauf', 'Gewinn', 'Verkäufe/Tag', ''], r.slice(0, limit).map(x => [
    (x.product ? `<button class="link" type="button" data-item="${x.product}">${esc(x.name)}</button>` : esc(x.name)) + (x.qty > 1 ? ` × ${x.qty}` : '') + `<div class="hint" style="margin:0;font-size:15px">${PROF[x.prof] || esc(x.prof)}${x.skill ? ' ' + x.skill : ''}: ${x.reagents.map(([i, n]) => n + ' ' + esc(nameOf(i))).join(', ')}</div>`,
    x.missing.length ? 'Zutat nicht im AH' : money(x.cost), x.sell == null ? (x.product ? 'kein Angebot' : 'Verzauberung') : money(x.sell * x.qty), x.profit == null ? '–' : `<b>${signed(x.profit)}</b>`, x.sold ? x.sold.toLocaleString('de-DE', { maximumFractionDigits: 1 }) : '–', x.product && x.reagents.length ? `<button class="sec" type="button" data-list="${x.product}">Auf die Liste</button>` : '']));
  $('more').hidden = r.length <= limit;
};

// ---- Kursverlauf
const drawChart = async () => {
  const id = st.item; if (document.activeElement !== $('hitem')) $('hitem').value = nameOf(id);
  let h; try { h = await history(); } catch { $('chart').textContent = 'Der Verlauf konnte nicht geladen werden.'; return; }
  if (id !== st.item) return;
  const it = h.items.find(x => x[0] === id), n = +$('range').value;
  const all = it ? h.days.map((d, i) => ({ d: d * 1000, p: it[1][i], q: it[2][i], avg: (w => w.length ? w.reduce((a, b) => a + b, 0) / w.length : null)(it[1].slice(Math.max(0, i - 6), i + 1).filter(x => x != null)) })) : [];
  const pts = all.slice(-n), ok = pts.filter(x => x.p != null);
  if (ok.length < 2) { $('chart').innerHTML = `<h2>${esc(nameOf(id))}</h2><p>Für dieses Item gibt es in diesem Zeitraum noch keinen Verlauf.</p>`; return; }
  const last = ok.at(-1), first = ok[0], ch = (last.p / first.p - 1) * 100, hi = Math.max(...ok.map(x => x.p)), lo = Math.min(...ok.map(x => x.p));
  const day = t => new Date(t).toLocaleDateString('de-DE', { day: 'numeric', month: 'short', timeZone: 'UTC' }), pc = (ch > 0 ? '▲ +' : ch < 0 ? '▼ −' : '') + Math.abs(ch).toLocaleString('de-DE', { maximumFractionDigits: 1 }) + ' %';
  $('chart').innerHTML = `<h2>${esc(nameOf(id))}</h2><div class="stats"><div><span>Marktwert</span><strong class="big">${money(last.p)}</strong></div><div><span>seit ${day(first.d)}</span><strong>${pc}</strong></div><div><span>Höchststand</span><strong>${money(hi)}</strong></div><div><span>Tiefststand</span><strong>${money(lo)}</strong></div></div>
    <div class="row" style="gap:18px;margin:0 0 6px"><span><svg width="22" height="4" style="display:inline-block;width:22px;vertical-align:middle"><rect width="22" height="4" fill="#b98c22"/></svg> Marktwert</span><span><svg width="22" height="4" style="display:inline-block;width:22px;vertical-align:middle"><rect width="22" height="4" fill="#4f93d8"/></svg> Schnitt über 7 Tage</span></div>
    <div class="chart" tabindex="0" aria-label="Preisverlauf, mit den Pfeiltasten durch die Tage gehen"><svg id="svg" height="420" role="img" aria-label="Marktwert und Angebotsmenge pro Tag"></svg><div id="tip" hidden></div></div>
    <details><summary>Werte als Tabelle</summary>${table(['Tag', 'Marktwert', 'Im Angebot'], [...ok].reverse().map(x => [day(x.d), money(x.p), x.q.toLocaleString('de-DE')]))}</details><p><a href="https://umbralmarket.com/forever/item/${id}">${esc(nameOf(id))} bei Umbral Market</a></p>`;
  const svg = $('svg'), W = svg.clientWidth, L = 78, R = 12, T = 12, PB = 270, QT = 320, QB = 390, pad = (hi - lo) * 0.1 || hi * 0.1 || 1, mx = Math.max(hi, ...pts.map(x => x.avg || 0)) + pad, mn = Math.max(0, Math.min(lo, ...pts.map(x => x.avg ?? Infinity)) - pad);
  const step = (W - L - R) / pts.length, X = i => L + step * (i + 0.5), Y = p => PB - (p - mn) / (mx - mn) * (PB - T), qm = Math.max(...ok.map(x => x.q)) || 1;
  const path = k => { let s = '', on = 0; pts.forEach((x, i) => { if (x[k] == null) { on = 0; return; } s += `${on ? 'L' : 'M'}${X(i).toFixed(1)} ${Y(x[k]).toFixed(1)}`; on = 1; }); return s; };
  const every = Math.ceil(pts.length / Math.max(2, Math.floor((W - L) / 90)));
  svg.innerHTML = [0, 1, 2, 3].map(i => { const p = mn + (mx - mn) * i / 3; return `<line x1="${L}" x2="${W - R}" y1="${Y(p)}" y2="${Y(p)}" stroke="#2f4c3d"/><text x="${L - 8}" y="${Y(p) + 5}" text-anchor="end">${money(p >= 10000 ? Math.round(p / 100) * 100 : p)}</text>`; }).join('')
    + `<path d="${path('avg')}" fill="none" stroke="#4f93d8" stroke-width="2"/><path d="${path('p')}" fill="none" stroke="#b98c22" stroke-width="2.5" stroke-linejoin="round"/>`
    + `<text x="${L}" y="${QT - 14}">Im Angebot (höchstens ${qm.toLocaleString('de-DE')} Stück)</text>` + pts.map((x, i) => x.q ? `<rect x="${X(i) - Math.min(12, step / 2 - 1)}" width="${Math.min(24, step - 2)}" y="${QB - x.q / qm * (QB - QT)}" height="${x.q / qm * (QB - QT)}" fill="#5f7a6b"/>` : '').join('')
    + pts.map((x, i) => (pts.length - 1 - i) % every ? '' : `<text x="${Math.min(X(i), W - 26)}" y="412" text-anchor="middle">${day(x.d)}</text>`).join('') + `<line id="cur" y1="${T}" y2="${QB}" stroke="#f5efdc" visibility="hidden"/>`;
  const box = svg.parentNode, tip = $('tip'); let at = pts.length - 1;
  const show = i => { at = Math.max(0, Math.min(pts.length - 1, i)); const x = pts[at]; tip.hidden = false; tip.innerHTML = `<strong>${day(x.d)}</strong><br>${x.p == null ? 'kein Angebot' : `Marktwert ${money(x.p)}<br>Schnitt ${money(x.avg)}<br>${x.q.toLocaleString('de-DE')} im Angebot`}`; tip.style.left = Math.max(0, Math.min(W - tip.offsetWidth, X(at) > W / 2 ? X(at) - tip.offsetWidth - 12 : X(at) + 12)) + 'px'; $('cur').setAttribute('x1', X(at)); $('cur').setAttribute('x2', X(at)); $('cur').setAttribute('visibility', 'visible'); };
  const hide = () => { tip.hidden = true; $('cur')?.setAttribute('visibility', 'hidden'); };
  box.onpointermove = box.onpointerdown = e => show(Math.floor((e.clientX - svg.getBoundingClientRect().left - L) / step)); box.onpointerleave = box.onblur = hide;
  box.onkeydown = e => { if (e.key === 'ArrowLeft' || e.key === 'ArrowRight') { e.preventDefault(); show(at + (e.key === 'ArrowLeft' ? -1 : 1)); } };
};

// ---- Steuerung
const VIEWS = { flips: drawFlips, einkaufen: drawBuy, verkaufen: drawSell, herstellen: drawCraft, verlauf: drawChart };
const view = () => VIEWS[location.hash.slice(1)] ? location.hash.slice(1) : 'flips';
const draw = () => { const v = view(); for (const a of document.querySelectorAll('nav a')) a.hash === '#' + v ? a.setAttribute('aria-current', 'page') : a.removeAttribute('aria-current'); for (const k in VIEWS) $('s-' + k).hidden = !M || k !== v; if (M) VIEWS[v](); };
const load = async () => {
  const me = ++run; M = null; draw(); $('wait').hidden = false; $('wait').textContent = 'Preise werden geladen …'; $('note').textContent = '';
  try {
    if (!recipes.length) recipes = await get('r', '/recipes?loc=de', slimRecipes, 'recipes.json');
    if (!live && !Object.keys(names).length) names = await local('names.json').catch(() => ({}));
    for (const r of recipes) if (r.product && !names[r.product]) names[r.product] = r.name;
    if ($('prof').options.length < 2) { $('prof').innerHTML = '<option value="">alle Berufe</option>' + [...new Set(recipes.map(r => r.prof))].map(p => `<option value="${esc(p)}">${esc(PROF[p] || p)}</option>`).join(''); $('prof').value = st.f.prof || ''; }
    const own = await house($('fac').value), neutral = await house('neutral'); if (me !== run) return;
    H = { own, neutral }; M = index(own.rows);
    const ts = Math.min(own.ts, neutral.ts) * 1000, h = Math.floor((Date.now() - ts) / 36e5);
    $('src').textContent = 'Preise vom ' + new Date(ts).toLocaleString('de-DE', { dateStyle: 'medium', timeStyle: 'short' }) + '.';
    $('note').textContent = h >= 3 ? `Diese Preise sind ${h < 48 ? h + ' Stunden' : Math.floor(h / 24) + ' Tage'} alt. Prüfe sie im Spiel, bevor du kaufst.` : '';
    $('wait').hidden = true; draw();
  } catch { if (me === run) $('wait').textContent = 'Die Preise konnten nicht geladen werden. Prüfe deine Verbindung und lade die Seite neu.'; }
};
$('preset').innerHTML = '<option value="">auswählen …</option>' + Object.keys(PRESETS).map(p => `<option>${esc(p)}</option>`).join('');
for (const i of FIELDS) if (i !== 'prof' && st.f[i] != null) $(i).value = st.f[i];
if (!st.f.range) $('range').value = '30';
for (const f of document.forms) f.addEventListener('submit', e => e.preventDefault());
$('top').addEventListener('change', () => { save(); load(); });
$('f').addEventListener('input', () => { save(); if (M) drawFlips(); });
$('c').addEventListener('input', () => { limit = 100; save(); if (M) drawCraft(); });
$('more').onclick = () => { limit += 200; drawCraft(); };
$('range').onchange = () => { save(); drawChart(); };
for (const i of ['bitem', 'sitem', 'hitem']) $(i).addEventListener('input', e => { if (!M) return; const q = e.target.value.trim().toLowerCase(); $('names').innerHTML = q.length < 2 ? '' : [...M.values()].filter(x => x.name.toLowerCase().includes(q)).sort((a, b) => b.sold_per_day - a.sold_per_day).slice(0, 20).map(x => `<option value="${esc(x.name)}">`).join(''); });
$('list').onchange = e => { st.cur = +e.target.value; save(); drawBuy(); };
$('preset').onchange = e => { const p = e.target.value; if (!p) return; const l = { name: p, items: [], done: [] }; fill(l, p); st.lists.push(l); st.cur = st.lists.length - 1; e.target.value = ''; save(); drawBuy(); };
$('lnew').onclick = () => { st.lists.push({ name: 'Neue Liste', items: [], done: [] }); st.cur = st.lists.length - 1; save(); drawBuy(); $('lname').focus(); $('lname').select(); };
let sure = 0; $('ldel').onclick = e => { if (Date.now() - sure > 4000) { sure = Date.now(); e.target.textContent = 'Wirklich löschen?'; setTimeout(() => e.target.textContent = 'Liste löschen', 4000); return; } sure = 0; e.target.textContent = 'Liste löschen'; st.lists.splice(st.cur, 1); if (!st.lists.length) st.lists.push({ name: 'Neue Liste', items: [], done: [] }); st.cur = 0; save(); drawBuy(); };
$('lname').oninput = e => { list().name = e.target.value || 'Ohne Namen'; save(); drawBuy(); };
$('badd').onclick = () => { const x = find($('bitem').value); $('bmsg').textContent = x ? '' : NOTFOUND; if (!x) return; addTo(x.id, Math.max(1, +$('bn').value || 1)); $('bitem').value = ''; $('bn').value = 1; drawBuy(); };
$('sadd').onclick = () => { const x = find($('sitem').value), paid = cash('spaid', 0); if (!x || $('spaid').getAttribute('aria-invalid') === 'true') { $('smsg').textContent = x ? 'Preis nicht lesbar. Schreibe ihn wie 1g 20s 5c.' : NOTFOUND; return; } $('smsg').textContent = ''; st.stock.push({ id: x.id, n: Math.max(1, +$('sn').value || 1), paid }); $('sitem').value = $('spaid').value = ''; $('sn').value = 1; save(); drawSell(); };
$('hitem').onchange = e => { const x = find(e.target.value); $('hmsg').textContent = x ? '' : NOTFOUND; if (x) { st.item = x.id; e.target.blur(); save(); drawChart(); } };
$('hbuy').onclick = () => { addTo(st.item, 1); $('hmsg').textContent = `${nameOf(st.item)} steht jetzt auf „${list().name}“.`; };
$('copy').onclick = async () => { try { await navigator.clipboard.writeText($('code').value); $('cmsg').textContent = 'Kopiert. Im Spiel /flip eingeben, „Import“ wählen und einfügen.'; } catch { $('code').focus(); $('code').select(); $('cmsg').textContent = 'Kopieren ging nicht automatisch. Der Code ist markiert, kopiere ihn von Hand.'; } };
document.addEventListener('change', e => { const d = e.target.dataset, l = list();
  if (d.n) l.items[d.n].n = Math.max(1, +e.target.value || 1); else if (d.how) l.items[d.how].how = e.target.value;
  else if (d.done) l.done = e.target.checked ? [...l.done, +d.done] : l.done.filter(x => x !== +d.done);
  else if (d.sn) { st.stock[d.sn].n = Math.max(1, +e.target.value || 1); save(); return drawSell(); } else return; save(); drawBuy(); });
document.addEventListener('click', e => { const b = e.target.closest('button'), d = b?.dataset; if (!d) return;
  if (d.item) { st.item = +d.item; save(); $('hmsg').textContent = ''; location.hash === '#verlauf' ? drawChart() : location.hash = 'verlauf'; scrollTo(0, 0); }
  else if (d.del) { list().items.splice(d.del, 1); save(); drawBuy(); } else if (d.sdel) { st.stock.splice(d.sdel, 1); save(); drawSell(); }
  else if (d.list) { addTo(+d.list, 1); const e = list().items.find(x => x.id === +d.list); if (bestRecipe(e.id, recipes, M)) e.how = 'craft'; save(); b.textContent = 'Steht drauf'; } });
addEventListener('hashchange', draw);
let w = innerWidth; addEventListener('resize', () => { if (innerWidth !== w) { w = innerWidth; if (M && view() === 'verlauf') drawChart(); } });
load();
}
