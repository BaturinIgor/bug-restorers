"""READ-ONLY (GET) snapshot of store texts: live and draft versions."""
import json, os, time, jwt, requests
B = "https://api.appstoreconnect.apple.com"
def get(path, p=None):
    t = jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": int(time.time()), "exp": int(time.time()) + 900, "aud": "appstoreconnect-v1"},
                   os.environ["ASC_KEY_P8"].strip() + "\n", algorithm="ES256", headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})
    r = requests.get(B + path, params=p, headers={"Authorization": "Bearer " + t}, timeout=60); r.raise_for_status(); return r.json()
res = {}
for a in get("/v1/apps", {"limit": 200})["data"]:
    i = a["id"]; app = res[i] = {"name": a["attributes"]["name"], "infos": [], "versions": []}
    try:
        for inf in get(f"/v1/apps/{i}/appInfos", {"include": "primaryCategory,secondaryCategory"})["data"]:
            rel = inf["relationships"]
            cat = [((rel.get(k) or {}).get("data") or {}).get("id") for k in ("primaryCategory", "secondaryCategory")]
            L = get(f"/v1/appInfos/{inf['id']}/appInfoLocalizations", {"limit": 200})["data"]
            app["infos"].append({"state": inf["attributes"].get("state") or inf["attributes"].get("appStoreState"), "cat": cat,
                "loc": {l["attributes"]["locale"]: [l["attributes"].get("name"), l["attributes"].get("subtitle")] for l in L}})
        for v in get(f"/v1/apps/{i}/appStoreVersions", {"limit": 3})["data"]:
            L = get(f"/v1/appStoreVersions/{v['id']}/appStoreVersionLocalizations", {"limit": 200})["data"]
            app["versions"].append({"v": v["attributes"]["versionString"], "state": v["attributes"].get("appStoreState"),
                "created": v["attributes"].get("createdDate"), "kw": {l["attributes"]["locale"]: l["attributes"].get("keywords") for l in L}})
    except Exception as e: app["error"] = str(e)[:200]
json.dump(res, open("/tmp/dump.json", "w"), ensure_ascii=False)
print(len(res), "apps", [k for k, v in res.items() if v.get("error")])
