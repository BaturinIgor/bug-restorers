#!/usr/bin/env python3
"""Prints the UDID of an iOS simulator for a screenshot size (CI mode `screens`).

    python3 tools/ci/pick_sim.py <phone|se|promax|store|ipad>

The screenshot test draws every screen in a window of the wanted size, but code that reads the device
screen (`UIScreen.main.bounds`: compact home layout on small phones, popup width limits) follows the
simulator. So each size runs on a simulator with the same screen: an existing one, else one created on
the newest iOS runtime. Falls back to the first iPhone (with a warning on stderr) when no match exists.
"""
import json
import subprocess
import sys

# Simulators whose screen in points equals the capture size (ScreenshotTests.devices), best first.
WANTED = {
    "phone": ["iPhone 16", "iPhone 15", "iPhone 15 Pro", "iPhone 14 Pro"],                # 393 x 852
    "se": ["iPhone SE (3rd generation)", "iPhone SE (2nd generation)", "iPhone 8"],       # 375 x 667
    "promax": ["iPhone 17 Pro Max", "iPhone 16 Pro Max"],                                 # 440 x 956
    "store": ["iPhone 17 Pro Max", "iPhone 16 Pro Max"],                                  # 440 x 956
}


def simctl(*args):
    return subprocess.run(["xcrun", "simctl", *args], capture_output=True, text=True)


def listing(what):
    out = simctl("list", what, "-j")
    try:
        return json.loads(out.stdout or "{}").get(what, {} if what == "devices" else [])
    except json.JSONDecodeError:
        return {} if what == "devices" else []


def version_key(text):
    return [int(p) if p.isdigit() else 0 for p in text.replace("-", ".").split(".")]


def main():
    size = sys.argv[1] if len(sys.argv) > 1 else "phone"
    devices = listing("devices")
    # Runtime keys look like com.apple.CoreSimulator.SimRuntime.iOS-26-0; newest iOS first.
    ios = sorted((k for k in devices if "iOS" in k), key=lambda k: version_key(k.rsplit("iOS", 1)[-1]), reverse=True)
    names = WANTED.get(size, [])

    for name in names:
        for runtime in ios:
            for dev in devices[runtime]:
                if dev.get("name") == name and dev.get("isAvailable", True):
                    print(dev["udid"])
                    return

    runtimes = [r for r in listing("runtimes") if r.get("isAvailable") and r.get("platform", "iOS") == "iOS"]
    runtimes.sort(key=lambda r: version_key(r.get("version", "0")), reverse=True)
    types = {t.get("name"): t.get("identifier") for t in listing("devicetypes")}
    for name in names:
        if name not in types:
            continue
        for runtime in runtimes[:2]:
            made = simctl("create", "shots-" + size, types[name], runtime["identifier"])
            udid = made.stdout.strip()
            if made.returncode == 0 and udid:
                print("pick_sim: created %s on iOS %s for size %s" % (name, runtime.get("version"), size), file=sys.stderr)
                print(udid)
                return

    pool = [d for runtime in ios for d in devices[runtime]
            if d.get("name", "").startswith("iPhone") and d.get("isAvailable", True)]
    if size in ("promax", "store"):
        pool = [d for d in pool if "Pro Max" in d["name"]] or pool
    if not pool:
        sys.exit("pick_sim: no iPhone simulator available")
    if names:
        print("pick_sim: WARNING no simulator with the %s screen; using %s (UIScreen-dependent layout will differ)"
              % (size, pool[0]["name"]), file=sys.stderr)
    print(pool[0]["udid"])


if __name__ == "__main__":
    main()
