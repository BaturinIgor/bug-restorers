#!/usr/bin/env python3
"""ASO probe: which free Apple data sources answer from a CI runner, and which apps the ASC key sees."""
import json, os, re, sys, time
import requests
sys.path.insert(0, "tools/ci")
out = {}
# 1. ASC apps (read-only GETs)
try:
    import asc
    rows = []
    for a in asc.paged("/v1/apps"):
        at = a["attributes"]
        vs = asc.call("GET", f"/apps/{a['id']}/appStoreVersions", params={"limit": 5})["data"]
        rows.append({"id": a["id"], "name": at.get("name"), "bundle": at.get("bundleId"), "primaryLocale": at.get("primaryLocale"),
                     "versions": [(v["attributes"]["versionString"], v["attributes"].get("appStoreState")) for v in vs]})
    out["asc_apps"] = rows
except Exception as e:
    out["asc_apps_error"] = repr(e)[:500]
def get(url, **kw):
    try:
        r = requests.get(url, timeout=30, **kw); return r.status_code, r.text
    except Exception as e: return -1, str(e)

# 2. iTunes search / lookup
c, t = get("https://itunes.apple.com/search", params={"term": "jigsaw puzzle", "country": "de", "entity": "software", "limit": 5})
out["search"] = [c, t[:300]]
c, t = get("https://itunes.apple.com/lookup", params={"id": "6844979693", "country": "us"})
out["lookup"] = [c, t[:600]]
# 3. search hints (popularity)
c, t = get("https://search.itunes.apple.com/WebObjects/MZSearchHints.woa/wa/hints",
           params={"clientApplication": "Software", "term": "puzzle"}, headers={"X-Apple-Store-Front": "143443-4,29"})
out["hints_de"] = [c, t[:800]]
# 4. RSS top charts
c, t = get("https://itunes.apple.com/de/rss/topfreeapplications/limit=10/genre=7012/json")
out["rss_old"] = [c, t[:300]]
c, t = get("https://rss.marketingtools.apple.com/api/v2/de/apps/top-free/10/apps.json")
out["rss_new"] = [c, t[:300]]
# 5. amp-api suggestions via web token
c, t = get("https://apps.apple.com/us/iphone/today")
m = re.search(r'token%22%3A%22([^%]+)%22', t) or re.search(r'"token":"([^"]+)"', t)
out["web"] = [c, bool(m)]
if m:
    tok = m.group(1)
    c, t = get("https://amp-api-edge.apps.apple.com/v1/catalog/de/search/suggestions",
               params={"kinds": "terms", "term": "puzz", "platform": "iphone", "l": "de-DE"},
               headers={"Authorization": "Bearer " + tok, "Origin": "https://apps.apple.com"})
    out["amp_sugg"] = [c, t[:800]]
print(json.dumps(out, ensure_ascii=False, indent=1))
os.makedirs("aso_out", exist_ok=True)
json.dump(out, open("aso_out/probe.json", "w"), ensure_ascii=False, indent=1)
