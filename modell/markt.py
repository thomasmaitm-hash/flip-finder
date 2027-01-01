"""Täglicher Marktbericht für das Auktionshaus des Nutzers (PvE EU Allianz, Haus 111).
Aufruf: KURSDATEN=<Ordner, den train.py gefüllt hat> python3 modell/markt.py
Lädt höchstens die Rezepte und deutschen Namen nach (einmal je Ordner). Alle Beträge in Gold, Verkauf nach 5 % Gebühr.
Ergebnis nur melden, nicht ins Repository legen. Data by Umbral Market (https://umbralmarket.com/forever)."""
import json, os, statistics as st, subprocess
K = os.environ['KURSDATEN']; API = 'https://umbralmarket.com/api/forever/v1'; HAUS = 111
def get(name, path):
    f = f'{K}/{name}'
    if not os.path.exists(f): subprocess.run(['curl', '-sSf', '--compressed', '--retry', '3', '-A', 'wow-flip-finder/1.0', API + path, '-o', f], check=True)
    return json.load(open(f))
rec = get('rezepte.json', '/recipes?loc=de')['recipes']
de = get('namen.json', '/items?region=eu&set=B&faction=alliance&loc=de'); F = de['fields'].index
name = {r[F('id')]: r[F('name')] for r in de['rows']}
it = json.load(open(f'{K}/i_eu.json')); F = it['fields'].index
info = {r[F('id')]: (r[F('sold_per_day')] or 0, r[F('avg_sale')]) for r in it['rows'] if not r[F('bkey')]}
h = json.load(open(f'{K}/h_eu_{HAUS}.json')); I = h['items']; N = len(h['days']) - 1  # heute ist unvollständig
def at(i, t, k):
    x = I.get(str(i)); x = x and x[t]; return x[k] if x and x[k] else None
def mid(i, k=0, a=7, b=0, need=3):
    v = [x for x in (at(i, t, k) for t in range(N - a, N - b)) if x]; return st.median(v) if len(v) >= need else None
def sell(i):  # vorsichtig: nie über dem Verkaufsschnitt und nie über dem Tief von gestern
    v = [x for x in (mid(i), info.get(i, (0, None))[1], at(i, N - 1, 0)) if x]; return min(v) * .95 if mid(i) and v else None
# Abklingzeit in Stunden (Forever, Januar 2027, nach mehreren Spielerseiten); Gruppe = teilen sich die Zeit
CD = {18560: (95, 'Mondstoff'), 17187: (47, 'Transmutation'), 1317279: (47, 'Transmutation'), 11479: (1, 'Gold'), 11480: (23, 'Transmutation'), 25146: (23, 'Transmutation')}
CD.update({k: (23, 'Transmutation') for k in (17559, 17560, 17561, 17562, 17563, 17564, 17565, 17566)})
cd, jobs = [], {}
for r in rec:
    p, sp, q = r['product'] if 'product' in r else r.get('item'), r['spell'], r.get('qty') or 1
    z = r.get('reagents') or []; z = [(x['id'], x['qty']) if isinstance(x, dict) else (x[0], x[1]) for x in z]
    s = p and sell(p); c = [mid(i, 1) for i, _ in z]
    if not s or not z or None in c: continue
    cost = sum(a * k for a, (_, k) in zip(c, z)) / q; gain = s - cost; good = tot = 0
    for t in range(N - 14, N):
        a, b = at(p, t, 0), [at(i, t, 1) for i, _ in z]
        if a and None not in b: tot += 1; good += a * .95 > 1.05 * sum(x * k for x, (_, k) in zip(b, z)) / q
    if gain <= 0 or tot < 8: continue
    sold = info.get(p, (0,))[0]
    if sold < 2: continue  # verkauft sich praktisch nie
    e = (name.get(p, str(p)), gain, cost, s, good, tot)
    if sp in CD: cd.append((gain * q * min(8, 24 / CD[sp][0]), CD[sp], *e))
    elif good >= tot * .8 and gain >= cost * .08: n = sold * .1; jobs.setdefault(r['profession'], []).append((gain * n, n, *e))
g = lambda c: f'{c / 1e4:.2f}g'
print('STAND', __import__('datetime').datetime.fromtimestamp(h['days'][-1], __import__('datetime').timezone.utc).date(), 'Haus', HAUS)
print('\n== Abklingzeiten (Gewinn je Tag umgerechnet; gleiche Gruppe = nur eines davon) ==')
for d, (std, grp), n, gain, cost, s, good, tot in sorted(cd, reverse=True): print(f'{g(d)}/Tag | {n} | alle {std} Std., {grp} | Gewinn {g(gain)}, Zutaten {g(cost)} | an {good} von {tot} Tagen lohnend')
print('\n== Herstellen je Beruf (ein Zehntel der EU-Verkäufe eines Tages) ==')
for b, l in sorted(jobs.items(), key=lambda x: -sum(y[0] for y in x[1])):
    l.sort(reverse=True); print(f'-- {b}: {g(sum(x[0] for x in l))}/Tag')
    for d, n, nm, gain, cost, s, good, tot in l[:5]: print(f'   {g(d)}/Tag | {nm} | {n:.1f} am Tag | Gewinn {g(gain)}, Zutaten {g(cost)}, Verkauf netto {g(s)} | {good}/{tot}')
SAMMELN = (13468, 248821, 248823, 8846, 13463, 8839, 8845, 13464, 13466, 13467, 13465, 8838, 4625, 248815, 10620, 11370, 12363, 248819, 3858, 2772, 2770, 7080, 12803, 7076, 7078, 7082, 12808, 8170, 4304, 4234, 2319, 8396, 18512, 14256, 14047, 4306, 2592, 13888, 13889, 13422, 6522, 12820, 20520, 16203, 14344)
print('\n== Sammelware und Beute (netto je Stück, letzte 7 Tage gegen die 7 davor) ==')
for i in SAMMELN:
    a, b, s, q = mid(i), mid(i, 0, 14, 7), info.get(i, (0,))[0], at(i, N - 1, 3) or 0
    if a: print(f'{i} | {name.get(i)} | {a * .95 / 1e4:.3f}g | {(a / b - 1) * 100 if b else 0:+.0f}% | {s:.0f} Verkäufe/Tag EU | Vorrat {q}')
print('\n== Auffällig: gestern stark unter oder über dem üblichen Preis (mindestens 20 Verkäufe/Tag, ab 2 Silber) ==')
o = []
for i, (s, avg) in info.items():
    a, b = at(i, N - 1, 0), mid(i, 0, 14, 1, 8)
    if s >= 20 and a and b and b >= 200 and not .6 < a / b < 1.6: o.append((a / b, name.get(i), a, b, s))
for r, n, a, b, s in sorted(o)[:12] + sorted(o)[-12:]: print(f'{r:.2f}x | {n} | gestern {g(a)}, sonst {g(b)} | {s:.0f}/Tag')
print('\n== Schnäppchen: billigstes Angebot weit unter einem stabilen Preis (Stand der Datei, kann schon weg sein) ==')
# am 01.01.2027 über 35 Tage nachgerechnet: etwa 4 % der Käufe mit Verlust, der Großteil des Gewinns bei selten verkauften Waren
L = [(i, x[-1], [y for y in x[-11:-1] if y and y[0] and y[1]]) for i, x in ((int(k), v) for k, v in I.items()) if x[-1] and x[-1][0] and x[-1][1]]
o = []
for i, x, v in L:
    s, avg = info.get(i, (0, None))
    if s < 1 or len(v) < 8 or x[1] < .85 * st.median(y[1] for y in v): continue
    ref = min(z for z in (st.median(y[0] for y in v), avg, x[1]) if z) * .9; gain = ref * .95 - x[0]
    if x[0] < .8 * ref / .9 and gain >= 300: o.append((gain, name.get(i), x[0], ref, s))
for a, n, c, r, s in sorted(o, reverse=True)[:12]: print(f'{n} | kaufen {g(c)}, einstellen {g(r)}, Gewinn {g(a)} | {s:.0f} Verkäufe/Tag EU')
