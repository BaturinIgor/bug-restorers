#!/usr/bin/env python3
"""App Store Connect API helper for CI (key comes from GitHub secrets, never from the repo).
Env: ASC_KEY_ID, ASC_ISSUER_ID, ASC_KEY_P8, BUNDLE_ID.  Usage: asc.py <command>
Commands:
  status        - team check: lists bundle ids and apps visible to the key
  bundle        - registers BUNDLE_ID (explicit, iOS) if missing and enables Game Center + iCloud
Prints a markdown report (also appended to $GITHUB_STEP_SUMMARY)."""
import os, sys, time, json
import jwt, requests

API = "https://api.appstoreconnect.apple.com/v1"
OUT = []

def say(s):
    print(s); OUT.append(s)

def token():
    now = int(time.time())
    return jwt.encode({"iss": os.environ["ASC_ISSUER_ID"], "iat": now, "exp": now + 1100, "aud": "appstoreconnect-v1"},
                      os.environ["ASC_KEY_P8"].strip() + "\n", algorithm="ES256",
                      headers={"kid": os.environ["ASC_KEY_ID"], "typ": "JWT"})

def call(method, path, body=None, params=None):
    for attempt in range(3):
        try:
            r = requests.request(method, API + path, params=params, json=body,
                                 headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"}, timeout=60)
            break
        except requests.exceptions.RequestException:
            if attempt == 2: raise
            time.sleep(5 * (attempt + 1))
    if r.status_code >= 400:
        errs = r.json().get("errors", []) if r.text else []
        raise RuntimeError(f"{method} {path} -> {r.status_code}: " + "; ".join(e.get("detail", e.get("title", "")) for e in errs))
    return r.json() if r.text else {}

def find_bundle(bid):
    d = call("GET", "/bundleIds", params={"filter[identifier]": bid, "limit": 5, "include": "bundleIdCapabilities"})
    for b in d.get("data", []):
        if b["attributes"]["identifier"] == bid:
            caps = [i["attributes"]["capabilityType"] for i in d.get("included", []) if i["type"] == "bundleIdCapabilities"]
            return b, caps
    return None, []

def cmd_status():
    bid = os.environ.get("BUNDLE_ID", "")
    b, caps = find_bundle(bid)
    say(f"- Key works. Bundle `{bid}`: " + (f"registered, capabilities: {', '.join(caps) or 'none'}" if b else "not registered"))
    if b:
        seed = b["attributes"].get("seedId", "")
        team = os.environ.get("APPLE_TEAM_ID", "")
        say(f"- APPLE_TEAM_ID check: length {len(team)}, stripped length {len(team.strip())}, "
            f"matches bundle seedId: {'yes' if team.strip() == seed else 'NO'}; seedId starts with {seed[:2]}…")
    apps = call("GET", "/apps", params={"limit": 20}).get("data", [])
    say("- Apps: " + (", ".join(f"{a['attributes']['name']} ({a['attributes']['bundleId']}, id {a['id']})" for a in apps) or "none yet (create it in App Store Connect: Apps → + → New App)"))

def cmd_bundle():
    bid = os.environ["BUNDLE_ID"]
    b, caps = find_bundle(bid)
    if not b:
        b = call("POST", "/bundleIds", {"data": {"type": "bundleIds", "attributes": {
            "identifier": bid, "name": "Bug Restorers", "platform": "IOS"}}})["data"]
        say(f"- Registered bundle id `{bid}` (id {b['id']})")
    else:
        say(f"- Bundle id `{bid}` already registered (id {b['id']})")
    for cap in ["GAME_CENTER", "ICLOUD"]:
        if cap in caps:
            say(f"- {cap}: already on"); continue
        body = {"data": {"type": "bundleIdCapabilities", "attributes": {"capabilityType": cap},
                         "relationships": {"bundleId": {"data": {"type": "bundleIds", "id": b["id"]}}}}}
        if cap == "ICLOUD":
            body["data"]["attributes"]["settings"] = [{"key": "ICLOUD_VERSION", "options": [{"key": "XCODE_6", "enabled": True}]}]
        try:
            call("POST", "/bundleIdCapabilities", body); say(f"- {cap}: enabled")
        except RuntimeError as e:
            say(f"- {cap}: FAILED {e}")
    cmd_status()

def app_id():
    bid = os.environ["BUNDLE_ID"]
    d = call("GET", "/apps", params={"filter[bundleId]": bid, "limit": 2}).get("data", [])
    if not d: raise RuntimeError(f"no App Store Connect app for {bid} (Apps -> + -> New App)")
    return d[0]["id"]

def cmd_testflight():
    """Internal TestFlight group 'Team' with access to all builds; adds the account holder/admins as testers."""
    aid = app_id()
    groups = call("GET", f"/apps/{aid}/betaGroups", params={"limit": 50}).get("data", [])
    g = next((x for x in groups if x["attributes"].get("isInternalGroup")), None)
    if not g:
        g = call("POST", "/betaGroups", {"data": {"type": "betaGroups", "attributes": {
            "name": "Team", "isInternalGroup": True, "hasAccessToAllBuilds": True},
            "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}})["data"]
        say("- Created internal TestFlight group `Team` (all builds)")
    else:
        say(f"- Internal group `{g['attributes']['name']}` exists")
    users = call("GET", "/users", params={"limit": 50}).get("data", [])
    for u in users:
        roles = u["attributes"].get("roles", [])
        if not ({"ACCOUNT_HOLDER", "ADMIN"} & set(roles)): continue
        email = u["attributes"]["username"]
        try:
            call("POST", "/betaTesters", {"data": {"type": "betaTesters", "attributes": {
                "email": email, "firstName": u["attributes"].get("firstName", ""), "lastName": u["attributes"].get("lastName", "")},
                "relationships": {"betaGroups": {"data": [{"type": "betaGroups", "id": g["id"]}]}}}})
            say(f"- Added tester {u['attributes'].get('firstName','')} ({'/'.join(roles)})")
        except RuntimeError as e:
            say(f"- Tester {u['attributes'].get('firstName','')}: {e}")
    builds = call("GET", "/builds", params={"filter[app]": aid, "sort": "-uploadedDate", "limit": 3}).get("data", [])
    for b in builds:
        a = b["attributes"]
        say(f"- Build {a.get('version')} uploaded {a.get('uploadedDate','')[:16]}: {a.get('processingState')}")

API2 = "https://api.appstoreconnect.apple.com"

def call2(method, path, body=None, params=None):
    """Same as call() but path is absolute from the host (for /v2/...)."""
    r = requests.request(method, API2 + path, params=params, json=body,
                         headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"}, timeout=60)
    if r.status_code >= 400:
        errs = r.json().get("errors", []) if r.text else []
        raise RuntimeError(f"{method} {path} -> {r.status_code}: " + "; ".join(e.get("detail", e.get("title", "")) for e in errs))
    return r.json() if r.text else {}

def paged(path, params=None):
    params = dict(params or {}); params.setdefault("limit", 200)
    url = API2 + path; out = []
    while url:
        r = requests.get(url, params=params, headers={"Authorization": "Bearer " + token()}, timeout=60)
        if r.status_code >= 400: raise RuntimeError(f"GET {path} -> {r.status_code}: {r.text[:300]}")
        j = r.json(); out += j.get("data", []); url = j.get("links", {}).get("next"); params = None
    return out

def catalog():
    return json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "store_catalog.json")))

_TERR = None
def territories():
    global _TERR
    if _TERR is None: _TERR = [t["id"] for t in paged("/v1/territories")]
    return _TERR

def usd_point(points, usd):
    for p in points:
        if p["attributes"].get("customerPrice") == usd: return p["id"]
    raise RuntimeError(f"no USA price point {usd}")

def cmd_iaps():
    aid = app_id(); cat = catalog()
    have = {x["attributes"]["productId"]: x for x in paged(f"/v1/apps/{aid}/inAppPurchasesV2")}
    for it in cat["iaps"]:
        pid = it["productId"]
        if pid in have:
            say(f"- {it['ref']}: exists ({have[pid]['attributes'].get('state')})"); continue
        try:
            iap = call2("POST", "/v2/inAppPurchases", {"data": {"type": "inAppPurchases", "attributes": {
                "name": it["ref"], "productId": pid, "inAppPurchaseType": it["type"], "familySharable": False,
                "reviewNote": "Bought from the in-game shop or an offer popup; contents are granted instantly. No login."},
                "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}})["data"]
            for loc, v in it["locs"].items():
                call2("POST", "/v1/inAppPurchaseLocalizations", {"data": {"type": "inAppPurchaseLocalizations",
                    "attributes": {"locale": loc, "name": v["name"], "description": v["description"]},
                    "relationships": {"inAppPurchaseV2": {"data": {"type": "inAppPurchases", "id": iap["id"]}}}}})
            pts = paged(f"/v2/inAppPurchases/{iap['id']}/pricePoints", {"filter[territory]": "USA"})
            ppid = usd_point(pts, it["usd"])
            call2("POST", "/v1/inAppPurchasePriceSchedules", {"data": {"type": "inAppPurchasePriceSchedules",
                "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap["id"]}},
                                  "baseTerritory": {"data": {"type": "territories", "id": "USA"}},
                                  "manualPrices": {"data": [{"type": "inAppPurchasePrices", "id": "${p0}"}]}}},
                "included": [{"type": "inAppPurchasePrices", "id": "${p0}", "attributes": {"startDate": None},
                              "relationships": {"inAppPurchasePricePoint": {"data": {"type": "inAppPurchasePricePoints", "id": ppid}}}}]})
            call2("POST", "/v1/inAppPurchaseAvailabilities", {"data": {"type": "inAppPurchaseAvailabilities",
                "attributes": {"availableInNewTerritories": True},
                "relationships": {"inAppPurchase": {"data": {"type": "inAppPurchases", "id": iap["id"]}},
                                  "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories()]}}}})
            say(f"- {it['ref']}: created, ${it['usd']}, {len(it['locs'])} languages")
        except RuntimeError as e:
            say(f"- {it['ref']}: FAILED {e}")

def cmd_subs():
    aid = app_id(); cat = catalog(); g = cat["subscriptionGroup"]
    groups = paged(f"/v1/apps/{aid}/subscriptionGroups")
    grp = next((x for x in groups if x["attributes"]["referenceName"] == g["ref"]), None)
    if not grp:
        grp = call("POST", "/subscriptionGroups", {"data": {"type": "subscriptionGroups", "attributes": {"referenceName": g["ref"]},
            "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}})["data"]
        for loc, v in g["locs"].items():
            try:
                call("POST", "/subscriptionGroupLocalizations", {"data": {"type": "subscriptionGroupLocalizations",
                    "attributes": {"locale": loc, "name": v["name"]},
                    "relationships": {"subscriptionGroup": {"data": {"type": "subscriptionGroups", "id": grp["id"]}}}}})
            except RuntimeError as e: say(f"- group loc {loc}: {e}")
        say(f"- Subscription group `{g['ref']}` created")
    have = {x["attributes"]["productId"]: x for x in paged(f"/v1/subscriptionGroups/{grp['id']}/subscriptions")}
    for it in cat["subscriptions"]:
        if it["productId"] in have:
            say(f"- {it['ref']}: exists ({have[it['productId']]['attributes'].get('state')})"); continue
        try:
            sub = call("POST", "/subscriptions", {"data": {"type": "subscriptions", "attributes": {
                "name": it["ref"], "productId": it["productId"], "subscriptionPeriod": it["period"], "groupLevel": it["level"],
                "familySharable": False, "reviewNote": "Paywall: Shop tab > VIP. Terms, Privacy, Restore and Manage links are on the paywall."},
                "relationships": {"group": {"data": {"type": "subscriptionGroups", "id": grp["id"]}}}}})["data"]
            for loc, v in it["locs"].items():
                call("POST", "/subscriptionLocalizations", {"data": {"type": "subscriptionLocalizations",
                    "attributes": {"locale": loc, "name": v["name"], "description": v["description"]},
                    "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub["id"]}}}}})
            call("POST", "/subscriptionAvailabilities", {"data": {"type": "subscriptionAvailabilities",
                "attributes": {"availableInNewTerritories": True},
                "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub["id"]}},
                                  "availableTerritories": {"data": [{"type": "territories", "id": t} for t in territories()]}}}})
            pts = paged(f"/v1/subscriptions/{sub['id']}/pricePoints", {"filter[territory]": "USA"})
            base = usd_point(pts, it["usd"])
            eq = paged(f"/v1/subscriptionPricePoints/{base}/equalizations")
            allp = [base] + [p["id"] for p in eq]
            ok = 0
            for ppid in allp:
                try:
                    call("POST", "/subscriptionPrices", {"data": {"type": "subscriptionPrices", "attributes": {"preserveCurrentPrice": False},
                        "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub["id"]}},
                                          "subscriptionPricePoint": {"data": {"type": "subscriptionPricePoints", "id": ppid}}}}}); ok += 1
                except RuntimeError: pass
            trial = 0
            if it.get("freeTrial3d"):
                for t in territories():
                    try:
                        call("POST", "/subscriptionIntroductoryOffers", {"data": {"type": "subscriptionIntroductoryOffers",
                            "attributes": {"duration": "THREE_DAYS", "offerMode": "FREE_TRIAL", "numberOfPeriods": 1},
                            "relationships": {"subscription": {"data": {"type": "subscriptions", "id": sub["id"]}},
                                              "territory": {"data": {"type": "territories", "id": t}}}}}); trial += 1
                    except RuntimeError: pass
            say(f"- {it['ref']}: created, ${it['usd']}, prices in {ok} territories" + (f", 3-day trial in {trial}" if trial else ""))
        except RuntimeError as e:
            say(f"- {it['ref']}: FAILED {e}")

def cmd_gamecenter():
    aid = app_id(); cat = catalog()
    try:
        gcd = call("GET", f"/apps/{aid}/gameCenterDetail").get("data")
    except RuntimeError:
        gcd = None
    if not gcd:
        gcd = call("POST", "/gameCenterDetails", {"data": {"type": "gameCenterDetails", "attributes": {},
            "relationships": {"app": {"data": {"type": "apps", "id": aid}}}}})["data"]
        say("- Game Center enabled for the app")
    have_lb = {x["attributes"]["vendorIdentifier"] for x in paged(f"/v1/gameCenterDetails/{gcd['id']}/gameCenterLeaderboards")}
    for lb in cat["leaderboards"]:
        if lb["vendorId"] in have_lb: say(f"- board {lb['ref']}: exists"); continue
        try:
            attrs = {"referenceName": lb["ref"], "vendorIdentifier": lb["vendorId"], "defaultFormatter": "INTEGER",
                     "submissionType": "BEST_SCORE", "scoreSortType": "DESC"}
            if lb["weekly"]:
                attrs.update({"recurrenceStartDate": "2026-12-14T00:00:00Z", "recurrenceDuration": "PT168H", "recurrenceRule": "FREQ=DAILY;INTERVAL=7"})
            b = call("POST", "/gameCenterLeaderboards", {"data": {"type": "gameCenterLeaderboards", "attributes": attrs,
                "relationships": {"gameCenterDetail": {"data": {"type": "gameCenterDetails", "id": gcd["id"]}}}}})["data"]
            for loc, n in lb["names"].items():
                try:
                    call("POST", "/gameCenterLeaderboardLocalizations", {"data": {"type": "gameCenterLeaderboardLocalizations",
                        "attributes": {"locale": loc, "name": n},
                        "relationships": {"gameCenterLeaderboard": {"data": {"type": "gameCenterLeaderboards", "id": b["id"]}}}}})
                except RuntimeError as e: say(f"  - {loc}: {e}")
            say(f"- board {lb['ref']}: created" + (" (weekly)" if lb["weekly"] else ""))
        except RuntimeError as e:
            say(f"- board {lb['ref']}: FAILED {e}")
    have_a = {x["attributes"]["vendorIdentifier"] for x in paged(f"/v1/gameCenterDetails/{gcd['id']}/gameCenterAchievements")}
    for a in cat["achievements"]:
        if a["vendorId"] in have_a: say(f"- achievement {a['ref']}: exists"); continue
        try:
            x = call("POST", "/gameCenterAchievements", {"data": {"type": "gameCenterAchievements", "attributes": {
                "referenceName": a["ref"], "vendorIdentifier": a["vendorId"], "points": a["points"],
                "showBeforeEarned": True, "repeatable": False},
                "relationships": {"gameCenterDetail": {"data": {"type": "gameCenterDetails", "id": gcd["id"]}}}}})["data"]
            for loc, v in a["locs"].items():
                try:
                    call("POST", "/gameCenterAchievementLocalizations", {"data": {"type": "gameCenterAchievementLocalizations",
                        "attributes": {"locale": loc, "name": v["name"], "beforeEarnedDescription": v["description"],
                                       "afterEarnedDescription": v["description"]},
                        "relationships": {"gameCenterAchievement": {"data": {"type": "gameCenterAchievements", "id": x["id"]}}}}})
                except RuntimeError as e: say(f"  - {loc}: {e}")
            say(f"- achievement {a['ref']}: created, {len(a['locs'])} languages")
        except RuntimeError as e:
            say(f"- achievement {a['ref']}: FAILED {e}")

def cmd_builds():
    """Latest builds with processing state and whether they are in the internal group."""
    aid = app_id()
    d = call("GET", "/builds", params={"filter[app]": aid, "sort": "-uploadedDate", "limit": 8,
                                       "include": "betaGroups"})
    for b in d.get("data", []):
        a = b["attributes"]
        groups = [g["id"] for g in b.get("relationships", {}).get("betaGroups", {}).get("data", [])]
        try:
            bd = call("GET", f"/builds/{b['id']}/buildBetaDetail").get("data", {}).get("attributes", {})
        except RuntimeError as e:
            bd = {"err": str(e)}
        say(f"- build {a.get('version')} uploaded {a.get('uploadedDate')} state {a.get('processingState')} expired {a.get('expired')} "
            f"encryption {a.get('usesNonExemptEncryption')} internal {bd.get('internalBuildState')} groups {len(groups)}")

def cmd_compliance():
    """Igor confirmed (Dec 10 2026): the app uses no non-exempt encryption (HTTPS only). Sets it on builds that still ask."""
    aid = app_id()
    d = call("GET", "/builds", params={"filter[app]": aid, "sort": "-uploadedDate", "limit": 10})
    for b in d.get("data", []):
        a = b["attributes"]
        if a.get("usesNonExemptEncryption") is None and a.get("processingState") == "VALID" and not a.get("expired"):
            call("PATCH", f"/builds/{b['id']}", {"data": {"type": "builds", "id": b["id"], "attributes": {"usesNonExemptEncryption": False}}})
            say(f"- build {a.get('version')}: set usesNonExemptEncryption=false")
    cmd_builds()

def cmd_crashes():
    """TestFlight crash reports testers shared (betaFeedbackCrashSubmissions) with the top of each crash log."""
    aid = app_id()
    d = call("GET", f"/apps/{aid}/betaFeedbackCrashSubmissions", params={"limit": 5, "sort": "-createdDate"})
    say(f"- crash submissions: {len(d.get('data', []))} (app {aid})")
    for c in d.get("data", []):
        a = c["attributes"]
        say(f"== crash {c['id']} {a.get('createdDate')} {a.get('deviceModel')} iOS {a.get('osVersion')} comment: {a.get('comment')}")
        try:
            log = call("GET", f"/betaFeedbackCrashSubmissions/{c['id']}/crashLog").get("data", {}).get("attributes", {}).get("logText", "")
        except RuntimeError as e:
            log = f"(no log: {e})"
        lines = log.splitlines()
        # exception header + the crashed thread
        keep = [l for l in lines[:40]]
        crashed = False
        for l in lines:
            if "Crashed:" in l: crashed = True
            if crashed:
                keep.append(l)
                if not l.strip(): break
        for l in keep[:120]: say("    " + l)

def cmd_diag():
    """Screenshot feedback comments + Xcode Organizer diagnostics (hangs etc.) for the latest builds."""
    aid = app_id()
    try:
        d = call("GET", f"/apps/{aid}/betaFeedbackScreenshotSubmissions", params={"limit": 10, "sort": "-createdDate"})
        say(f"- screenshot feedback: {len(d.get('data', []))}")
        for c in d.get("data", []):
            a = c["attributes"]
            say(f"  {a.get('createdDate')} build? {a.get('appPlatform')} {a.get('deviceModel')} comment: {a.get('comment')}")
    except RuntimeError as e:
        say(f"- screenshot feedback: {e}")
    b = call("GET", "/builds", params={"filter[app]": aid, "sort": "-uploadedDate", "limit": 6})
    for bd in b.get("data", []):
        v = bd["attributes"].get("version")
        for t in ("HANGS", "DISK_WRITES", "LAUNCHES"):
            try:
                sig = call("GET", f"/builds/{bd['id']}/diagnosticSignatures", params={"filter[diagnosticType]": t, "limit": 10})
            except RuntimeError as e:
                say(f"- build {v} {t}: {e}"); continue
            for x in sig.get("data", []):
                a = x["attributes"]
                say(f"- build {v} {t} weight {a.get('weight')} sig {a.get('signature')}")
                try:
                    logs = call("GET", f"/diagnosticSignatures/{x['id']}/logs", params={"limit": 1})
                    say("    " + str(logs)[:3000])
                except RuntimeError as e:
                    say(f"    logs: {e}")

def cmd_certs():
    """List signing certificates (type, name, created via, expiry). Read-only."""
    d = call("GET", "/certificates", params={"limit": 200, "fields[certificates]": "certificateType,displayName,name,expirationDate,platform,serialNumber,activated"})
    rows = d.get("data", [])
    say(f"- certificates: {len(rows)}")
    for c in rows:
        a = c["attributes"]
        say(f"  {c['id']} {a.get('certificateType')} '{a.get('displayName')}' name='{a.get('name')}' exp {a.get('expirationDate')} serial {a.get('serialNumber')}")

def _api_dev_certs():
    d = call("GET", "/certificates", params={"limit": 200, "fields[certificates]": "certificateType,displayName"})
    return [c["id"] for c in d.get("data", [])
            if c["attributes"].get("certificateType") in ("DEVELOPMENT", "IOS_DEVELOPMENT")
            and c["attributes"].get("displayName") == "Created via API"]

def cmd_certs_snapshot():
    """Before a signed build: remember the throw-away 'Created via API' dev certs that already exist."""
    ids = _api_dev_certs()
    with open(os.environ.get("CERT_SNAPSHOT", "/tmp/certs_before.txt"), "w") as f:
        f.write("\n".join(ids))
    say(f"- api dev certs before build: {len(ids)}")

def cmd_certs_revoke_new():
    """After a signed build: revoke only the 'Created via API' dev cert(s) this run created (runner keychain is gone anyway)."""
    try:
        before = set(open(os.environ.get("CERT_SNAPSHOT", "/tmp/certs_before.txt")).read().split())
    except FileNotFoundError:
        say("- no snapshot, nothing revoked"); return
    for cid in _api_dev_certs():
        if cid not in before:
            call("DELETE", f"/certificates/{cid}")
            say(f"- revoked this run's cert {cid}")

def cmd_certs_revoke_api():
    """One-off cleanup (Igor approved Dec 10): revoke ALL throw-away 'Created via API' development certs."""
    ids = _api_dev_certs()
    for cid in ids:
        call("DELETE", f"/certificates/{cid}")
    say(f"- revoked {len(ids)} 'Created via API' development certificates")

# Age rating (Igor asked me to fill it himself, Dec 12 01:00 MSK). Cartoon puzzle game:
# no violence/horror/etc., has ads, paid random card packs (loot boxes), no chat/UGC/web.
AGE_SKIP = {"kidsAgeBand", "ageRatingOverride", "ageRatingOverrideV2", "koreaAgeRatingOverride",
            "developerAgeRatingInfoUrl", "seventeenPlus", "gracRatingClassificationNumber"}
AGE_YES = {"advertising", "lootBox"}

def _age_decls():
    out = []
    for info in call("GET", f"/apps/{app_id()}/appInfos").get("data", []):
        st = info["attributes"].get("appStoreState") or info["attributes"].get("state")
        d = call("GET", f"/appInfos/{info['id']}/ageRatingDeclaration").get("data")
        if d: out.append((st, d))
    return out

def cmd_age_show():
    for st, d in _age_decls():
        say(f"- appInfo state {st}, decl {d['id']}")
        for k, v in sorted(d["attributes"].items()):
            say(f"  - {k}: {v}")

def cmd_age_set():
    for st, d in _age_decls():
        attrs = {}
        for k, v in d["attributes"].items():
            if k in AGE_SKIP: continue
            if k in AGE_YES: attrs[k] = True
            elif isinstance(v, bool) or (v is None and k in ("gambling", "unrestrictedWebAccess", "messagingAndChat",
                    "userGeneratedContent", "parentalControls", "ageAssurance", "healthOrWellnessTopics",
                    "datingAndRelationships", "sharedLocation", "socialMedia", "socialMediaAgeRestricted")):
                attrs[k] = False
            elif isinstance(v, str) or v is None:
                attrs[k] = "NONE"
        for k in AGE_YES: attrs[k] = True
        try:
            call("PATCH", f"/ageRatingDeclarations/{d['id']}",
                 {"data": {"type": "ageRatingDeclarations", "id": d["id"], "attributes": attrs}})
            say(f"- {st}: age rating set ({len(attrs)} answers)")
        except Exception as e:
            say(f"- {st}: PATCH failed: {e}")
    cmd_age_show()

if __name__ == "__main__":
    c = sys.argv[1] if len(sys.argv) > 1 else "status"
    try:
        {"status": cmd_status, "bundle": cmd_bundle, "testflight": cmd_testflight,
         "iaps": cmd_iaps, "builds": cmd_builds, "compliance": cmd_compliance, "subs": cmd_subs, "gamecenter": cmd_gamecenter, "crashes": cmd_crashes, "certs": cmd_certs, "diag": cmd_diag, "certs_snapshot": cmd_certs_snapshot, "certs_revoke_new": cmd_certs_revoke_new, "certs_revoke_api": cmd_certs_revoke_api, "age_show": cmd_age_show, "age_set": cmd_age_set}[c]()
        code = 0
    except Exception as e:
        say(f"- ERROR: {e}"); code = 1
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f:
            f.write(f"### asc {c}\n" + "\n".join(OUT) + "\n")
    sys.exit(code)
