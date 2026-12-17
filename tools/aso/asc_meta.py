#!/usr/bin/env python3
"""Read-only: current store metadata of every app on the ASC account (names, subtitles, keywords per locale,
categories, territories count). Only GET requests. Output aso_out/asc_meta.json"""
import json, os, sys
sys.path.insert(0, "tools/ci")
import asc
res = {}
for a in asc.paged("/v1/apps"):
    at = a["attributes"]; aid = a["id"]
    if at["bundleId"] == "com.dawnwell.bloomplot": continue
    app = {"name": at["name"], "bundle": at["bundleId"], "locales": {}}
    try:
        infos = asc.call("GET", f"/apps/{aid}/appInfos", params={"include": "primaryCategory,secondaryCategory"})
        inf = infos["data"][0]
        app["info_state"] = inf["attributes"].get("state") or inf["attributes"].get("appStoreState")
        app["categories"] = [i["id"] for i in infos.get("included", [])]
        for l in asc.paged(f"/v1/appInfos/{inf['id']}/appInfoLocalizations"):
            la = l["attributes"]; app["locales"].setdefault(la["locale"], {}).update({"name": la.get("name"), "subtitle": la.get("subtitle")})
        vs = asc.call("GET", f"/apps/{aid}/appStoreVersions", params={"limit": 1})["data"]
        if vs:
            v = vs[0]; app["version"] = [v["attributes"]["versionString"], v["attributes"].get("appStoreState")]
            for l in asc.paged(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations"):
                la = l["attributes"]; app["locales"].setdefault(la["locale"], {}).update(
                    {"keywords": la.get("keywords"), "promo": la.get("promotionalText"), "desc": (la.get("description") or "")[:400]})
        try:
            av = asc.call2("GET", f"/v1/apps/{aid}/appAvailabilityV2")
            app["avail_id"] = av["data"]["id"]
            t = asc.paged(f"/v2/appAvailabilities/{av['data']['id']}/territoryAvailabilities", {"limit": 200, "fields[territoryAvailabilities]": "available"})
            app["territories_available"] = sum(1 for x in t if x["attributes"].get("available"))
        except Exception as e: app["avail_err"] = str(e)[:200]
    except Exception as e:
        app["error"] = str(e)[:300]
    res[aid] = app
os.makedirs("aso_out", exist_ok=True)
json.dump(res, open("aso_out/asc_meta.json", "w"), ensure_ascii=False, indent=1)
print(json.dumps({k: (v["name"], len(v["locales"]), v.get("territories_available")) for k, v in res.items()}, ensure_ascii=False, indent=1))
