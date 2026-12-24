"""Public App Store search: position of own apps (top 200) + top-10 strength, per country and term."""
import json, os, sys, time, requests
sys.path.insert(0, os.path.dirname(__file__))
from storefronts import LANG
H = os.path.dirname(__file__)
S = json.load(open(f"{H}/seeds.json")); LI = {l: i for i, l in enumerate(S["langs"])}
EXTRA = json.load(open(f"{H}/extra.json")) if os.path.exists(f"{H}/extra.json") else {}
OWN = {int(k): v["key"] for k, v in S["apps"].items()}
CC = "US GB CA AU DE AT CH FR BE ES MX BR IT NL PL TR SE DK NO FI JP KR CN TW HK TH ID VN RU UA SA KZ".split()
shard, n = int(os.environ["SHARD"]), int(os.environ["NSHARD"])
jobs = []
for c in CC:
    l = LANG.get(c, "en"); seen = set()
    for a, x in S["apps"].items():
        if x["key"] == "tegami": continue
        for k in x["concepts"]:
            for t in {S["concepts"][k][0], S["concepts"][k][LI[l]]}: seen.add(t.lower())
    for t in EXTRA.get(l, []): seen.add(t.lower())
    jobs += [(c, t) for t in sorted(seen)]
jobs = jobs[shard::n]; out = []; s = requests.Session()
for c, t in jobs:
    j = None
    for a in range(4):
        try:
            r = s.get("https://itunes.apple.com/search", params={"term": t, "country": c, "entity": "software", "limit": 200}, timeout=30)
            if r.status_code == 200: j = r.json(); break
        except Exception: pass
        time.sleep(15 * (a + 1))
    time.sleep(3.1)
    if j is None: out.append([c, t, None]); continue
    R = j["results"]
    own = {OWN[x["trackId"]]: [i + 1, x.get("trackName")] for i, x in enumerate(R) if x["trackId"] in OWN}
    top = sorted(x.get("userRatingCount", 0) for x in R[:10])
    out.append([c, t, len(R), own, top[len(top)//2] if top else 0, sum(1 for v in top if v < 20)])
os.makedirs("out", exist_ok=True)
json.dump(out, open(f"out/ranks_{shard}.json", "w"), ensure_ascii=False)
print(len(out), sum(1 for o in out if o[2] is None))
