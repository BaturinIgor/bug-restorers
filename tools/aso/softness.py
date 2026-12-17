#!/usr/bin/env python3
"""Chart softness per country x category: for every app in the collected top charts, per-country rating count + release date.
Reads collect_*.json from branch aso-data (fetched by the workflow into aso_in/). Output aso_out/soft_<shard>.json"""
import glob, json, os, time, datetime
import requests
SHARD, N = int(os.environ.get("SHARD", 0)), int(os.environ.get("NSHARD", 1))
data = {}
for f in glob.glob("aso_in/collect_*.json"): data.update(json.load(open(f)))
S = requests.Session(); today = datetime.date.today()
def lookup(cc, ids):
    for a in range(6):
        try:
            r = S.get("https://itunes.apple.com/lookup", params={"id": ",".join(ids), "country": cc}, timeout=40)
            if r.status_code in (403, 429, 503): time.sleep(20 * (a + 1)); continue
            return r.json().get("results", [])
        except Exception: time.sleep(5)
    return []
out = {}
for i, cc in enumerate(sorted(data)):
    if i % N != SHARD: continue
    ch = data[cc].get("charts", {}); ids = sorted({x[0] for g in ch.values() for k in g.values() if k for x in k})
    info = {}
    for b in range(0, len(ids), 150):
        for r in lookup(cc, ids[b:b+150]):
            rel = (r.get("releaseDate") or "")[:10]
            age = (today - datetime.date.fromisoformat(rel)).days if rel else None
            info[str(r["trackId"])] = [r.get("userRatingCount", 0), age, r.get("artistName"), r.get("price", 0)]
        time.sleep(3.2)
    out[cc] = info
    print(cc, len(ids), len(info), flush=True)
    os.makedirs("aso_out", exist_ok=True); json.dump(out, open(f"aso_out/soft_{SHARD}.json", "w"), ensure_ascii=False)
