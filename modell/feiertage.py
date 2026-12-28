"""Zeigt Feiertage der nächsten 28 Tage und welche Waren sich als Einkauf lohnen.
Aufruf: KURSDATEN=<Ordner, den train.py gefüllt hat> python3 modell/feiertage.py [Datum JJJJ-MM-TT]
        ... feiertage.py messen JJJJ-MM-TT ID,ID,...   misst die Wirkung eines gelaufenen Feiertags
Lädt nichts herunter. Preise in Kupfer, Median der acht EU-Häuser. Data by Umbral Market."""
import datetime as dt, json, os, statistics as st, sys
HOUSES = (110, 113, 111, 114, 119, 120, 123, 124)
K = os.environ['KURSDATEN']; day = lambda s: dt.date.fromisoformat(s)
hist = [json.load(open(f'{K}/h_eu_{h}.json')) for h in HOUSES]
it = json.load(open(f'{K}/i_eu.json')); F = it['fields'].index
item = {x[F('id')]: (x[F('name')], x[F('sold_per_day')] or 0) for x in it['rows']}

def series(h, i): return {dt.datetime.fromtimestamp(t, dt.timezone.utc).date(): x[1] for t, x in zip(h['days'], h['items'].get(str(i), [])) if x and x[1] and x[3]}
def mid(s, a, b, k=2):
    v = [p for d, p in s.items() if a <= d <= b]
    return st.median(v) if len(v) >= k else None
def gold(c): c = round(c); return f'{c // 10000}g {c // 100 % 100}s {c % 100}c'

def measure(start, ids):
    D = dt.timedelta
    for i in ids:
        r = []
        for h in hist:
            s = series(h, i); a = mid(s, start - D(28), start - D(22)); b = mid(s, start - D(15), start - D(9)); x = mid(s, start - D(2), start + D(1)); n = mid(s, start + D(10), start + D(18))
            if b and x: r.append((x * .95 / b - 1, a and x * .95 / a - 1, n and x / n))
        if not r: print(i, 'zu wenig Daten'); continue
        m = lambda k: [x[k] for x in r if x[k] is not None]
        f = lambda v, t: format(st.median(v), t) if v else '-'
        print(i, item.get(i, ('?',))[0], '| Kauf 4 Wochen vorher', f(m(1), '+.0%'), '| 2 Wochen vorher', f(m(0), '+.0%'), f'({sum(x > 0 for x in m(0))}/{len(r)} Häuser im Plus) | Faktor', f(m(2), '.1f'))

def upcoming(today):
    D = dt.timedelta
    rows = [x.rstrip('\n').split('|') for x in open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'feiertage.txt'), encoding='utf8') if x[0] != '#']
    rows = [p for p in rows if len(p) == 5]
    for p in rows:
        left = (day(p[0]) - today).days
        if not 0 < left <= 28: continue
        print(f'\n{p[2]} {p[0]} bis {p[1]} (in {left} Tagen, {p[3]})', 'ERSTER HINWEIS' if left == 28 else 'ERINNERUNG' if left == 14 else '')
        # Tage rund um denselben Feiertag zählen nicht zum normalen Preis
        busy = [(day(q[0]) - D(7), day(q[1]) + D(3)) for q in rows if q[2] == p[2]]
        if not p[4]: print('  keine lohnende Ware bekannt')
        for pair in filter(None, p[4].split(',')):
            i, f = pair.split('='); i = int(i); now, norm = [], []
            for h in hist:
                s = series(h, i); last = max(s) if s else None
                calm = {d: x for d, x in s.items() if not any(a <= d <= b for a, b in busy)}
                if last and (a := mid(s, last - D(1), last, 1)) and (b := mid(calm, last - D(28), last, 4)): now.append(a); norm.append(b)
            if not now: print(' ', i, 'keine Kurse'); continue
            a, start = st.median(now), st.median(norm) * float(f); limit = start * .95 / 1.15  # 15 % Gewinn nach Gebühr
            print(f'  {i} {item.get(i, ("?", 0))[0]}: jetzt {gold(a)}, Kaufen bis {gold(limit)}, erwartet zum Start {gold(start)}, {item.get(i, ("?", 0))[1]:.0f} Verkäufe am Tag ->', 'LOHNT' if a <= limit else 'zu teuer')

if sys.argv[1:2] == ['messen']: measure(day(sys.argv[2]), [int(x) for x in sys.argv[3].split(',')])
else: upcoming(day(sys.argv[1]) if len(sys.argv) > 1 else dt.date.today())
