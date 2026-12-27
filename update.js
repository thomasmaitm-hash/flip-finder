// Holt alle EU-Preise und baut die Daten für Web-App und Addon: node update.js  (höchstens einmal pro Stunde)
const fs = require('fs'), { execFile } = require('child_process'), f = require('./flip.js');
const B = 'https://umbralmarket.com/api/forever/v1', D = __dirname + '/data/';
const get = u => new Promise((ok, no) => execFile('curl', ['-sSf', '--compressed', '--retry', '3', '-A', 'wow-flip-finder/1.0', B + u], { maxBuffer: 2e8 }, (e, out) => e ? no(e) : ok(JSON.parse(out))));
const lines = a => '[\n' + a.map(x => JSON.stringify(x)).join(',\n') + '\n]';
(async () => {
fs.mkdirSync(D, { recursive: true });
const recipes = f.slimRecipes(await get('/recipes?loc=de')), keep = f.recipeIds(recipes), names = {};
fs.writeFileSync(D + 'recipes.json', lines(recipes));
const jobs = [];
for (const s of (await get('/houses?region=eu')).sets) if (!s.empty) for (const fc of ['alliance', 'horde', 'neutral']) jobs.push([s, fc]);
const work = async () => { for (let j; j = jobs.shift();) {
  const [s, fc] = j;
  const k = s.set + '-' + fc, d = f.slim(await get(`/items?region=eu&set=${s.set}&faction=${fc}&loc=de`), keep), m = f.index(d.rows);
  fs.writeFileSync(`${D}${k}.json`, `{"ts":${d.ts},"rows":${lines(d.rows)}}`);
  for (const x of m.values()) if (keep.has(x.id)) names[x.id] = x.name;
  const h = await get(`/history?region=eu&house=${s.houses[fc]}`);
  // je Item: Marktwert und Angebotsmenge pro Tag
  const items = Object.entries(h.items).filter(([id]) => m.has(+id)).map(([id, v]) => [+id, v.map(x => x && x[1]), v.map(x => x && Math.round(x[3]))]);
  fs.writeFileSync(`${D}h-${k}.json`, `{"days":${JSON.stringify(h.days)},"items":${lines(items)}}`);
  console.log(k, d.rows.length, items.length);
} };
await Promise.all([work(), work(), work()]);
fs.writeFileSync(D + 'names.json', JSON.stringify(names, null, 0).replace(/,"/g, ',\n"'));
})().catch(e => { console.error(e.message); process.exit(1); });
