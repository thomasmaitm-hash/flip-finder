"""Lernt das Preismodell neu an und schreibt model.txt nur, wenn die Prüfung bestanden ist.
Aufruf: python3 modell/train.py        braucht numpy, pandas, scikit-learn; höchstens einmal pro Stunde starten.
Daten: Data by Umbral Market (https://umbralmarket.com/forever). Kursdaten werden nicht gespeichert oder veröffentlicht."""
import json, os, subprocess, sys, tempfile, warnings
from multiprocessing import Pool
os.environ.setdefault('OMP_NUM_THREADS', '1')
import numpy as np, pandas as pd
from sklearn.ensemble import HistGradientBoostingRegressor as Boost
warnings.filterwarnings('ignore')
API = 'https://umbralmarket.com/api/forever/v1'
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'model.txt')
OWN, WEIGHT = ('eu', 111), 12  # Auktionshaus des Nutzers (PvE EU Allianz) zählt beim Lernen mehr; am 29.12.2026 in zwei Wochen geprüft: dort genauer, sonst nicht schlechter
HOUSES = (110, 113, 111, 114, 119, 120, 123, 124)
X = 'd1 d2 d3 d7 a3 a7 a14 m7 lo hi vol q1 q7 ql mim mem mim7 rel rel7 o1 mk1 mk7 cls ql2 sold price wd fall'.split()
MODELS = [('p2', 2, None), ('p3', 3, None), ('lo', 3, .125), ('hi', 3, .875)]

def load(job):
    path, file = job
    if not os.path.exists(file):
        subprocess.run(['curl', '-sSf', '--compressed', '--retry', '3', '-A', 'wow-flip-finder/1.0', API + path, '-o', file], check=True)

def region(args):
    """Merkmale je Item, Haus und Tag. Muss zu Forecast.Run in updater/Prices.cs passen."""
    r, tmp = args
    it = json.load(open(f'{tmp}/i_{r}.json')); g = [it['fields'].index(k) for k in ('id', 'sold_per_day', 'cls', 'q')]
    meta = {x[g[0]]: (x[g[1]] or 0, x[g[2]], x[g[3]]) for x in it['rows']}
    ids = np.array(sorted(i for i in meta if meta[i][0] >= 5)); pos = {i: j for j, i in enumerate(ids)}; A = {}
    for h in HOUSES:
        d = json.load(open(f'{tmp}/h_{r}_{h}.json')); days = d['days'][:-1]; n = len(days)  # heute ist unvollständig
        a = np.full((4, n, len(ids)), np.nan)
        for i, v in d['items'].items():
            j = pos.get(int(i))
            if j is not None:
                for t, x in enumerate(v[:n]):
                    if x and x[0] and x[1] and x[2]: a[:, t, j] = (x[0], x[1], x[2], x[3] or 0)
        A[h] = (a, days)
    n = min(len(A[h][1]) for h in HOUSES); L = np.array([np.log(A[h][0][1][-n:]) for h in HOUSES]); out = []
    sold = np.array([meta[i][0] for i in ids]); m = len(ids)
    roll = lambda x, w, k: x.rolling(w, min_periods=k)
    col = lambda v: pd.DataFrame(np.repeat(np.asarray(v)[:, None], m, 1)); row = lambda v: pd.DataFrame(np.repeat(np.asarray(v)[None], n, 0))
    for k, h in enumerate(HOUSES):
        a, days = A[h][0][:, -n:], A[h][1][-n:]
        s, q, mi, me = (pd.DataFrame(x) for x in (np.log(a[1]), np.log1p(a[3]), np.log(a[0]), np.log(a[2])))
        ot = pd.DataFrame(np.nanmedian(np.delete(L, k, 0), axis=0)); rel = s - ot; dm = s.diff().median(axis=1); mk = dm.fillna(0).cumsum()
        f = dict(d1=s.diff(), d2=s.diff(2), d3=s.diff(3), d7=s.diff(7), a3=s - roll(s, 3, 2).mean(), a7=s - roll(s, 7, 4).mean(), a14=s - roll(s, 14, 8).mean(), m7=s - roll(s, 7, 4).median(),
                 lo=s - roll(s, 14, 8).min(), hi=s - roll(s, 14, 8).max(), vol=roll(s.diff(), 10, 5).std(), q1=q.diff(), q7=q - roll(q, 7, 4).mean(), ql=q - np.log1p(sold),
                 mim=mi - s, mem=me - s, mim7=(mi - s) - roll(mi - s, 7, 4).mean(), rel=rel, rel7=rel - roll(rel, 7, 4).mean(), o1=ot.diff(), mk1=col(dm), mk7=col(mk.diff(7)),
                 cls=row([meta[i][1] for i in ids]), ql2=row([meta[i][2] for i in ids]), sold=row(np.log1p(sold)), price=s, t=col(range(n)), wd=col([pd.Timestamp(x, unit='s').dayofweek for x in days]),
                 fall=roll(s, 3, 2).mean() - roll(s.shift(20), 10, 5).mean(), f2=s.shift(-2), f3=s.shift(-3))
        D = pd.DataFrame({c: x.values.ravel().astype('float32') for c, x in f.items()}); D['reg'] = r; D['own'] = (r, h) == OWN
        out.append(D[(D.t >= 8) & D.price.notna() & D.a7.notna()])
    return pd.concat(out)

def fit(job):
    (name, H, q), until = job
    y = D[f'f{H}'] - D.price; ok = y.notna() & (D.t + H <= until); tr = D[ok]; tr = tr.sample(min(len(tr), 400000), random_state=1)
    tr = pd.concat([tr[~tr.own], D[ok & D.own]]); w = np.where(tr.own, WEIGHT, 1.0)
    m = Boost(loss='quantile' if q else 'absolute_error', quantile=q, max_iter=150, learning_rate=.08, max_leaf_nodes=31, min_samples_leaf=200, l2_regularization=5, random_state=1).fit(tr[X].astype('float64'), y[tr.index].clip(-1.2, 1.2), sample_weight=w)
    lines = [f'M {name} {float(np.ravel(m._baseline_prediction)[0]):.9g}']
    for p in m._predictors:
        lines.append(' '.join(f"{v['value']:.6g}" if v['is_leaf'] else f"{v['feature_idx']},{min(max(v['num_threshold'], -1e30), 1e30):.9g},{v['left']},{v['right']},{v['missing_go_to_left']}" for v in p[0].nodes))
    return name, '\n'.join(lines)

def predict(text, name, V):
    """Rechnet mit der fertigen Textdatei, genau wie der Updater auf dem PC."""
    cur, s = None, None
    for line in text.split('\n'):
        if line.startswith('M '):
            cur = line.split()[1]
            if cur == name: s = np.full(len(V), float(line.split()[2]))
        elif cur == name and line and line[0] not in '#F':
            N = [c.split(',') for c in line.split(' ')]; i = np.zeros(len(V), int); leaf = np.array([len(c) == 1 for c in N])
            F, T, Lf, R, ML = (np.array([float(c[k]) if len(c) > 1 else 0 for c in N]) for k in range(5)); F, Lf, R = F.astype(int), Lf.astype(int), R.astype(int)
            while (go := np.flatnonzero(~leaf[i])).size:
                j = i[go]; x = V[go, F[j]]; left = np.where(np.isnan(x), ML[j] == 1, x <= T[j]); i[go] = np.where(left, Lf[j], R[j])
            s += np.array([float(c[0]) if len(c) == 1 else 0 for c in N])[i]
    return s

def train(pool, until): return 'F ' + ' '.join(X) + '\n' + '\n'.join(t for _, t in pool.map(fit, [(m, until) for m in MODELS])) + '\n# Ende\n'

if __name__ == '__main__':
    with tempfile.TemporaryDirectory() as tmp:
        tmp = os.environ.get('KURSDATEN', tmp)
        jobs = [(f'/items?region={r}&set=B&faction=alliance', f'{tmp}/i_{r}.json') for r in ('eu', 'us')] + [(f'/history?region={r}&house={h}', f'{tmp}/h_{r}_{h}.json') for r in ('eu', 'us') for h in HOUSES]
        with Pool(3) as p: p.map(load, jobs)
        with Pool(2) as p: D = pd.concat(p.map(region, [('eu', tmp), ('us', tmp)]), ignore_index=True)
    last = int(D.t.max())
    with Pool(min(4, os.cpu_count())) as p:
        # ehrliche Probe: lernen bis vor 7 Tagen, prüfen an den Tagen danach
        probe = train(p, last - 7); new = train(p, last)
    te = D[(D.t >= last - 7) & D.f3.notna()].reset_index(drop=True); V = te[X].values.astype('float64'); y = (te.f3 - te.price).values
    err = lambda z: (np.exp(np.median(np.abs(z))) - 1) * 100
    p3 = predict(probe, 'p3', V); clear = (p3 < -.1) | (p3 > .15); hit = 100 * ((p3 > 0) == (y > 0))[clear].mean()
    print(f'Zeilen {len(D)}, Prüftage {te.t.nunique()}. Preisfehler nach 3 Tagen: Modell {err(y - p3):.1f} %, "Preis bleibt gleich" {err(y):.1f} %. Richtung richtig: {hit:.1f} %')
    o = te.own.values; print(f'Nur PvE EU Allianz: Modell {err((y - p3)[o]):.1f} %, "Preis bleibt gleich" {err(y[o]):.1f} %. Richtung richtig: {100 * ((p3 > 0) == (y > 0))[clear & o].mean():.1f} %')
    ok = len(D) > 300000 and err(y - p3) < err(y) * .95 and hit > 65 and all(np.isfinite(predict(new, n, V[:5000])).all() for n, _, _ in MODELS)
    if ok and os.path.exists(OUT):
        # das neue Modell darf an denselben Tagen nicht schlechter sein als das bisherige
        old = err(y - predict(open(OUT).read(), 'p3', V)); cur = err(y - predict(new, 'p3', V)); ok = cur <= old * 1.05
        print(f'An denselben Tagen: bisheriges Modell {old:.1f} %, neues {cur:.1f} %')
    if not ok: sys.exit('Prüfung nicht bestanden, das bisherige Modell bleibt.')
    open(OUT, 'w').write(new); print('Neues Modell übernommen:', OUT)
