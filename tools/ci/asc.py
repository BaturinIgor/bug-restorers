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
    r = requests.request(method, API + path, params=params, json=body,
                         headers={"Authorization": "Bearer " + token(), "Content-Type": "application/json"}, timeout=60)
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

if __name__ == "__main__":
    c = sys.argv[1] if len(sys.argv) > 1 else "status"
    try:
        {"status": cmd_status, "bundle": cmd_bundle}[c]()
        code = 0
    except Exception as e:
        say(f"- ERROR: {e}"); code = 1
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as f:
            f.write(f"### asc {c}\n" + "\n".join(OUT) + "\n")
    sys.exit(code)
