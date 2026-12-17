#!/usr/bin/env python3
"""Per-country public App Store data for every app (shard SHARD of NSHARD):
hints (search autocomplete, popularity-ordered) for local + English seeds, top-25 search results for the
first seeds (competitors, per-country rating counts, our rank), top charts per relevant genre, our apps' ratings per country.
Output aso_out/collect_<shard>.json"""
import json, os, re, sys, time, html
import requests
sys.path.insert(0, os.path.dirname(__file__))
from storefronts import SF, LANG, ALL
SEEDS = json.load(open(os.path.join(os.path.dirname(__file__), "seeds.json")))
LI = {l: i for i, l in enumerate(SEEDS["langs"])}
SHARD, N = int(os.environ.get("SHARD", 0)), int(os.environ.get("NSHARD", 1))
S = requests.Session(); S.headers["User-Agent"] = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)"
stats = {"calls": 0, "fail": 0}

def get(url, params=None, headers=None, as_json=True):
    for a in range(6):
        try:
            r = S.get(url, params=params, headers=headers, timeout=30); stats["calls"] += 1
            if r.status_code in (403, 429, 503): time.sleep(20 * (a + 1)); continue
            if r.status_code != 200: stats["fail"] += 1; return None
            return r.json() if as_json else r.text
        except Exception:
            time.sleep(5 * (a + 1))
    stats["fail"] += 1; return None

def hints(cc, term):
    t = get("https://search.itunes.apple.com/WebObjects/MZSearchHints.woa/wa/hints",
            {"clientApplication": "Software", "term": term}, {"X-Apple-Store-Front": f"{SF[cc]},29"}, as_json=False)
    time.sleep(0.25)
    return [html.unescape(x) for x in re.findall(r"<key>term</key>\s*<string>(.*?)</string>", t or "")]

def search(cc, term):
    j = get("https://itunes.apple.com/search", {"term": term, "country": cc, "entity": "software", "limit": 25})
    time.sleep(3.2)  # public limit ~20/min
    if not j: return None
    return [{"id": r["trackId"], "n": r.get("trackName"), "r": r.get("userRatingCount", 0), "s": r.get("averageUserRating"),
             "g": r.get("primaryGenreName"), "p": r.get("price"), "dev": r.get("artistName"), "rel": (r.get("releaseDate") or "")[:10]}
            for r in j.get("results", [])]

GENRES = {"puzzle": 7012, "casual": 7003, "simulation": 7015, "health": 6013, "productivity": 6007, "lifestyle": 6012, "medical": 6020, "utilities": 6002}
def chart(cc, kind, g):
    j = get(f"https://itunes.apple.com/{cc.lower()}/rss/{kind}/limit=100/genre={g}/json")
    time.sleep(0.3)
    if not j: return None
    return [[e["id"]["attributes"]["im:id"], e["im:name"]["label"]] for e in j.get("feed", {}).get("entry", []) if isinstance(e, dict)]

LIVE = [a for a in SEEDS["apps"]]
countries = [c for i, c in enumerate(ALL) if i % N == SHARD]
out = {}
for cc in countries:
    t0 = time.time(); d = {"lang": LANG.get(cc, "en"), "hints": {}, "search": {}, "charts": {}}
    lang = d["lang"]
    j = get("https://itunes.apple.com/lookup", {"id": ",".join(LIVE), "country": cc})
    d["own"] = {str(r["trackId"]): [r.get("userRatingCount", 0), r.get("averageUserRating")] for r in (j or {}).get("results", [])}
    for aid, app in SEEDS["apps"].items():
        if app.get("only") and cc not in app["only"]: continue
        terms = []
        for k in app.get("concepts", []):
            v = SEEDS["concepts"][k]; terms.append(v[0])
            if lang != "en": terms.append(v[LI[lang]])
        terms += app.get("extra_en", [])
        terms = list(dict.fromkeys(terms))
        if cc in SF:
            d["hints"][app["key"]] = {t: hints(cc, t) for t in terms}
        # searches: first concept in local language and in English (+ extra for tegami)
        q = list(dict.fromkeys(terms[:2] if lang != "en" else terms[:1] + terms[1:2]))
        d["search"][app["key"]] = {t: search(cc, t) for t in q}
    for name, g in GENRES.items():
        d["charts"][name] = {"free": chart(cc, "topfreeapplications", g), "grossing": chart(cc, "topgrossingapplications", g)}
    out[cc] = d
    print(cc, lang, f"{time.time()-t0:.0f}s", stats, flush=True)
    os.makedirs("aso_out", exist_ok=True)
    json.dump(out, open(f"aso_out/collect_{SHARD}.json", "w"), ensure_ascii=False)
print("done", stats)
