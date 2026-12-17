import json, sys
sys.path.insert(0, "tools/aso")
from gen import phrases
P = json.load(open("proposal.json")); C = json.load(open("comp.json")); R = json.load(open("soft_rows.json"))
GEN = {"bugrestorers":"puzzle","pandafalls":"puzzle","hushhoard":"puzzle","sortelier":"puzzle","hearthmend":"casual","harvesthollow":"simulation",
       "dustbloom":"simulation","tidemark":"medical","zenhab":"productivity","dawnwell":"medical","kinledger":"lifestyle","gumption":"productivity","tegami":"utilities"}
out = {}
for app in P:
    us = [p for p, _ in phrases(app, "en-US").most_common(8)]
    gb = [p for p, _ in phrases(app, "en-GB").most_common(8)]
    g = GEN[app]; rows = [x for x in R if x["g"] == g]
    soft_big = sorted([x for x in rows if x["rev"] >= 0.3], key=lambda x: x["r_tail"])[:6]
    soft_any = sorted(rows, key=lambda x: (x["r_tail"], -x["new_small"]))[:8]
    easy = sorted([r for r in C.get(app, []) if r[2] <= 20], key=lambda r: r[2])
    out[app] = {"us_queries": us, "gb_queries": gb, "genre_chart": g,
                "soft_big": [(x["cc"], x["r_tail"]) for x in soft_big], "soft_any": [x["cc"] for x in soft_any],
                "easy_search": [(c, t, m) for c, t, m, mx, w in easy][:10], "n_easy": len(easy)}
json.dump(out, open("summary.json", "w"), ensure_ascii=False, indent=1)
for k, v in out.items(): print(k, json.dumps(v, ensure_ascii=False)[:700])
