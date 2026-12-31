"""Misst, welche Warengruppen am Wochenende billiger sind als unter der Woche, und schreibt die W-Zeilen in news.txt.
Aufruf: KURSDATEN=<Ordner, den train.py gefüllt hat> python3 modell/wochentag.py
Grundlage sind die Tagestiefs. Aufgenommen wird eine Gruppe nur, wenn sie im Auktionshaus des Nutzers (PvE EU Allianz, Haus 111)
in mindestens 6 Wochen gemessen wurde, in 75 % davon Montag bis Donnerstag teurer war als Samstag und Sonntag, und im Mittel um 5 %.
Lädt nichts herunter. Data by Umbral Market."""
import datetime as dt, json, math, os, statistics as st
K = os.environ['KURSDATEN']; NEWS = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'news.txt')
OWN, HOUSES = 111, (110, 113, 111, 114, 119, 120, 123, 124)
GROUPS = {(7, 9): 'Kräuter', (7, 7): 'Erze und Barren', (7, 5): 'Stoffe', (7, 6): 'Leder', (7, 8): 'Kochzutaten', (7, 10): 'Elementare Waren', (7, 12): 'Entzauberungsware', (0, 1): 'Tränke', (0, 2): 'Elixiere', (0, 5): 'Essen'}
it = json.load(open(f'{K}/i_eu.json')); F = it['fields'].index
item = {r[F('id')]: ((r[F('cls')], r[F('sub')]), r[F('sold_per_day')] or 0) for r in it['rows']}
mid = lambda v: st.median(v) if v else None

def lows(h):
    """je Item {Tag: Logarithmus des Tagestiefs}, ohne den unvollständigen heutigen Tag"""
    d = json.load(open(f'{K}/h_eu_{h}.json')); days = [dt.datetime.fromtimestamp(t, dt.timezone.utc).date() for t in d['days'][:-1]]
    return {int(i): {a: math.log(x[0]) for a, x in zip(days, v) if x and x[0]} for i, v in d['items'].items()}, days

def profile(s, ids):
    """Abweichung vom Schnitt der umliegenden 7 Tage je Wochentag: Mitte der Items je Tag, dann Mitte der Wochen"""
    D = dt.timedelta; day = {}
    for i in ids:
        for a in s.get(i, {}):
            w = [s[i].get(a + D(k)) for k in range(-3, 4)]
            if None not in w: day.setdefault(a, []).append(w[3] - sum(w) / 7)
    wd = [[] for _ in range(7)]
    for a, v in day.items(): wd[a.weekday()].append(st.median(v))
    return [mid(v) or 0 for v in wd]

if __name__ == '__main__':
    data = {h: lows(h) for h in HOUSES}; own, days = data[OWN]; D = dt.timedelta; lines = []
    for g, name in GROUPS.items():
        ids = [i for i, (k, sold) in item.items() if k == g and sold >= 20]; weeks = []
        for sa in days:
            if sa.weekday() != 5 or sa + D(5) > days[-1]: continue
            diff = []
            for i in ids:
                s = own.get(i, {}); a = [s[sa + D(k)] for k in (0, 1) if sa + D(k) in s]; b = [s[sa + D(k)] for k in (2, 3, 4, 5) if sa + D(k) in s]
                if a and len(b) >= 3: diff.append(sum(b) / len(b) - sum(a) / len(a))
            if len(diff) >= 5: weeks.append(st.median(diff))
        if not weeks: continue
        up, gain = sum(w > 0 for w in weeks), math.expm1(st.median(weeks))
        ok = len(weeks) >= 6 and up / len(weeks) >= .75 and gain >= .05
        print(f'{name:18s} {len(ids):3d} Waren, unter der Woche teurer in {up} von {len(weeks)} Wochen, im Mittel {gain:+.1%}', '-> WIRD GENUTZT' if ok else '', [round(100 * w, 1) for w in weeks])
        if ok:
            a = profile(own, ids); b = [profile(data[h][0], ids) for h in HOUSES]
            p = [(a[k] + st.median(x[k] for x in b)) / 2 for k in range(7)]; m = sum(p) / 7
            lines.append(f"W|{name}|{','.join(str(round(100 * (x - m))) for x in p)}|{up},{len(weeks)},{round(100 * gain)}|" + ','.join(str(i) for i, (k, _) in sorted(item.items()) if k == g))
    old = open(NEWS, encoding='utf-8').read().split('\n')
    keep = [l for l in old if not l.startswith('W|')]
    while keep and not keep[-1]: keep.pop()
    open(NEWS, 'w', encoding='utf-8', newline='').write('\n'.join(keep + lines) + '\n')
