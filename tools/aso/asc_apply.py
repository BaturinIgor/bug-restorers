#!/usr/bin/env python3
"""Apply curated per-locale store metadata (Igor approved Dec 17 18:57 MSK) to live apps.
Per app: reuse an editable version or create the next patch version (no build, NEVER submits),
set categories, update/create name+subtitle (appInfo) and keywords (version) per locale.
Output aso_out/asc_apply.json (log)."""
import json, os, sys, re
sys.path.insert(0, "tools/ci")
import asc
CUR = json.load(open("tools/aso/curated.json"))
KEYS = {k: v["key"] for k, v in json.load(open("tools/aso/seeds.json"))["apps"].items()}
SKIP = {"pandafalls", "hushhoard", "tegami"}          # own threads / locked in review
CATS = {"dawnwell": ("MEDICAL", "HEALTH_AND_FITNESS"), "tidemark": ("MEDICAL", "HEALTH_AND_FITNESS"),
        "kinledger": ("LIFESTYLE", "MEDICAL")}
EDITABLE = {"PREPARE_FOR_SUBMISSION", "DEVELOPER_REJECTED", "REJECTED", "METADATA_REJECTED", "INVALID_BINARY"}
BUSY = {"WAITING_FOR_REVIEW", "IN_REVIEW", "PENDING_DEVELOPER_RELEASE", "PROCESSING_FOR_APP_STORE"}
log = {}
def vkey(s): return tuple(int(x) for x in re.findall(r"\d+", s)) + (0, 0, 0)
def rel(t, i): return {"data": {"type": t, "id": i}}

for aid, key in KEYS.items():
    if key in SKIP or key not in CUR: continue
    L = log[key] = {"app": aid, "done": [], "errors": []}
    def ok(m): L["done"].append(m); print(key, "OK", m, flush=True)
    def err(m): L["errors"].append(m); print(key, "ERR", m, flush=True)
    try:
        vs = asc.paged(f"/v1/apps/{aid}/appStoreVersions", {"limit": 50, "filter[platform]": "IOS"})
        states = {v["attributes"]["appStoreState"] for v in vs}
        if states & BUSY: err(f"version busy {states & BUSY}, skipped"); continue
        ed = [v for v in vs if v["attributes"]["appStoreState"] in EDITABLE]
        if ed:
            ver = ed[0]; ok(f"using editable version {ver['attributes']['versionString']}")
        else:
            top = max(vs, key=lambda v: vkey(v["attributes"]["versionString"]))["attributes"]["versionString"]
            n = list(vkey(top)[:3]); n[2] += 1; vs_new = ".".join(map(str, n))
            ver = asc.call("POST", "/appStoreVersions", {"data": {"type": "appStoreVersions",
                  "attributes": {"platform": "IOS", "versionString": vs_new},
                  "relationships": {"app": rel("apps", aid)}}})["data"]
            ok(f"created version {vs_new} (draft, not submitted)")
        L["version"] = ver["attributes"]["versionString"]
        infos = asc.call("GET", f"/apps/{aid}/appInfos")["data"]
        live = {"READY_FOR_DISTRIBUTION", "READY_FOR_SALE"}
        inf = next((i for i in infos if (i["attributes"].get("state") or i["attributes"].get("appStoreState")) not in live), None)
        if not inf: err("no editable appInfo"); continue
        if key in CATS:
            p, s = CATS[key]
            try:
                asc.call("PATCH", f"/appInfos/{inf['id']}", {"data": {"type": "appInfos", "id": inf["id"], "relationships": {
                    "primaryCategory": rel("appCategories", p), "secondaryCategory": rel("appCategories", s)}}})
                ok(f"categories {p}+{s}")
            except Exception as e: err(f"categories: {e}"[:400])
        ail = {l["attributes"]["locale"]: l for l in asc.paged(f"/v1/appInfos/{inf['id']}/appInfoLocalizations")}
        vl = {l["attributes"]["locale"]: l for l in asc.paged(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")}
        en_desc = (vl.get("en-US") or next(iter(vl.values())))["attributes"].get("description") if vl else None
        for loc, x in sorted(CUR[key].items(), key=lambda t: t[0] in ail):  # new locales first
            if loc not in ail and loc.startswith("en-"): pass
            # name + subtitle
            try:
                if loc in ail:
                    a = ail[loc]["attributes"]
                    if a.get("name") != x["name"] or a.get("subtitle") != x["subtitle"]:
                        asc.call("PATCH", f"/appInfoLocalizations/{ail[loc]['id']}", {"data": {"type": "appInfoLocalizations",
                            "id": ail[loc]["id"], "attributes": {"name": x["name"], "subtitle": x["subtitle"]}}})
                        ok(f"{loc} name/subtitle")
                elif loc.startswith("en-"):
                    asc.call("POST", "/appInfoLocalizations", {"data": {"type": "appInfoLocalizations",
                        "attributes": {"locale": loc, "name": x["name"], "subtitle": x["subtitle"]},
                        "relationships": {"appInfo": rel("appInfos", inf["id"])}}})
                    ok(f"{loc} NEW locale name/subtitle")
                else:
                    err(f"{loc} not in ASC, skipped (no translated description)"); continue
            except Exception as e:
                # name collision etc.: retry subtitle only
                err(f"{loc} name: {e}"[:400])
                if loc in ail:
                    try:
                        asc.call("PATCH", f"/appInfoLocalizations/{ail[loc]['id']}", {"data": {"type": "appInfoLocalizations",
                            "id": ail[loc]["id"], "attributes": {"subtitle": x["subtitle"]}}}); ok(f"{loc} subtitle only")
                    except Exception as e2: err(f"{loc} subtitle: {e2}"[:300])
            # keywords
            try:
                if loc in vl:
                    at = {"keywords": x["keywords"]}
                    if not vl[loc]["attributes"].get("description") and en_desc: at["description"] = en_desc
                    if vl[loc]["attributes"].get("keywords") != x["keywords"] or "description" in at:
                        asc.call("PATCH", f"/appStoreVersionLocalizations/{vl[loc]['id']}", {"data": {"type": "appStoreVersionLocalizations",
                            "id": vl[loc]["id"], "attributes": at}}); ok(f"{loc} keywords" + (" +desc" if "description" in at else ""))
                else:
                    attrs = {"locale": loc, "keywords": x["keywords"]}
                    if en_desc: attrs["description"] = en_desc
                    asc.call("POST", "/appStoreVersionLocalizations", {"data": {"type": "appStoreVersionLocalizations",
                        "attributes": attrs, "relationships": {"appStoreVersion": rel("appStoreVersions", ver["id"])}}})
                    ok(f"{loc} NEW version locale + keywords")
            except Exception as e: err(f"{loc} keywords: {e}"[:400])
        vl2 = asc.paged(f"/v1/appStoreVersions/{ver['id']}/appStoreVersionLocalizations")
        L["draft_keywords"] = {l["attributes"]["locale"]: l["attributes"].get("keywords") for l in vl2}
        L["draft_missing_desc"] = [l["attributes"]["locale"] for l in vl2 if not l["attributes"].get("description")]
        inf2 = asc.call("GET", f"/appInfos/{inf['id']}", params={"include": "primaryCategory,secondaryCategory"})
        L["draft_categories"] = [i["id"] for i in inf2.get("included", [])]
    except Exception as e:
        err(f"fatal: {e}"[:500])
os.makedirs("aso_out", exist_ok=True)
json.dump(log, open("aso_out/asc_apply.json", "w"), ensure_ascii=False, indent=1)
print(json.dumps({k: (v.get("version"), len(v["done"]), len(v["errors"])) for k, v in log.items()}, indent=1))
