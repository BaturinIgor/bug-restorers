import json, glob, statistics, sys
sys.path.insert(0, "tools/aso")
from idx import weight, REV
D = {}
for f in glob.glob("aso_in/collect_*.json"): D.update(json.load(open(f)))
OWN = {"6844979693","6847880330","6847894919","6829664688","6835631114","6829664428","6839416707","6840007777","6831041474","6836491975","6836509249","6838479482","6842664294"}
# own apps in any chart / search top-25
hits = []
for cc, d in D.items():
    for g, k in d["charts"].items():
        for kind, lst in k.items():
            for i, (aid, n) in enumerate(lst or []):
                if aid in OWN: hits.append((cc, g, kind, i + 1, n))
    for app, s in d["search"].items():
        for t, res in s.items():
            for i, r in enumerate(res or []):
                if str(r["id"]) in OWN: hits.append((cc, "search", t, i + 1, r["n"]))
print("own hits", len(hits)); print(hits[:40])
# competition per app: median ratings of top-10 for each searched term, by country
comp = {}
for cc, d in D.items():
    for app, s in d["search"].items():
        for t, res in s.items():
            if not res: continue
            top = [r["r"] for r in res[:10]]
            comp.setdefault(app, []).append((cc, t, int(statistics.median(top)), max(top), sum(1 for r in res[:10] if r["r"] < 50)))
json.dump(comp, open("tools/aso/comp.json", "w"), ensure_ascii=False)
for app, rows in comp.items():
    big = [r for r in rows if r[0] in REV]
    big.sort(key=lambda r: r[2])
    print(app, "easiest big markets (median top10 ratings):", [(c, t, m, weak) for c, t, m, mx, weak in big[:6]])
    print("   hardest:", [(c, t, m) for c, t, m, mx, weak in big[-3:]])
