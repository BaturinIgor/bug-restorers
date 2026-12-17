import json, glob, statistics, sys
sys.path.insert(0, "tools/aso"); from idx import REV
D = {}; S = {}
for f in glob.glob("aso_in/collect_*.json"): D.update(json.load(open(f)))
for f in glob.glob("aso_in/soft_*.json"): S.update(json.load(open(f)))
rows = []
for cc, d in D.items():
    info = S.get(cc, {})
    for g, k in d["charts"].items():
        lst = k.get("free") or []
        if len(lst) < 90: continue
        r = [info.get(a, [None])[0] for a, _ in lst]
        ages = [info.get(a, [0, None])[1] for a, _ in lst]
        r100 = [x for x in r[80:100] if x is not None]; r50 = [x for x in r[40:60] if x is not None]
        if not r100: continue
        new_small = sum(1 for x, a in zip(r, ages) if a is not None and a <= 90 and (x or 0) < 20)
        zero = sum(1 for x in r if x == 0)
        rows.append({"cc": cc, "g": g, "r_tail": int(statistics.median(r100)), "r_mid": int(statistics.median(r50)) if r50 else None,
                     "new_small": new_small, "zero": zero, "rev": REV.get(cc, 0)})
json.dump(rows, open("tools/aso/soft_rows.json", "w"))
print(len(rows), "charts")
for g in ["puzzle", "casual", "simulation", "health", "productivity", "lifestyle", "medical", "utilities"]:
    R = [x for x in rows if x["g"] == g]
    R.sort(key=lambda x: (x["r_tail"], -x["new_small"]))
    print("\n==", g, "| softest (median ratings of #81-100, new<90d&<20 ratings in top100, apps with 0 ratings):")
    print("  ", [(x["cc"], x["r_tail"], x["new_small"], x["zero"]) for x in R[:14]])
    B = sorted([x for x in R if x["rev"] >= 0.5], key=lambda x: x["r_tail"])
    print("   big markets:", [(x["cc"], x["r_tail"], x["new_small"]) for x in B])
