#!/usr/bin/env python3
"""Checks l10n/appstore_metadata.json against App Store Connect limits.
Usage: python3 -I tools/ci/check_store_meta.py [--fix-lengths]
  name <= 30, subtitle <= 30, promotional_text <= 170, description <= 4000, whats_new <= 4000 chars,
  keywords <= 100 UTF-8 bytes (comma separated, no empty terms, no duplicates), no emoji, no "<placeholder>",
  URLs must be https. --fix-lengths rewrites each locale's "lengths" block. Exit code 1 on any error."""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
PATH = os.path.join(ROOT, "l10n", "appstore_metadata.json")
LIMITS = {"name": 30, "subtitle": 30, "promotional_text": 170, "description": 4000, "whats_new": 4000}
REQUIRED = ["name", "subtitle", "promotional_text", "description", "keywords"]
EMOJI = re.compile("[\U0001F000-\U0001FAFF☀-➿⬀-⯿️‍]")


def check(d):
    errs, rows = [], []
    for loc, v in d["locales"].items():
        for f in REQUIRED:
            if not v.get(f, "").strip(): errs.append(f"{loc}: {f} empty")
        for f, lim in LIMITS.items():
            n = len(v.get(f, ""))
            if n > lim: errs.append(f"{loc}: {f} {n} > {lim}")
        kw = v.get("keywords", "")
        kb = len(kw.encode("utf-8"))
        if kb > 100: errs.append(f"{loc}: keywords {kb} bytes > 100")
        terms = [t.strip() for t in kw.split(",")]
        if any(not t for t in terms): errs.append(f"{loc}: empty keyword term")
        if len(set(t.lower() for t in terms)) != len(terms): errs.append(f"{loc}: duplicate keyword")
        for f in REQUIRED + ["whats_new"]:
            s = v.get(f, "")
            if EMOJI.search(s): errs.append(f"{loc}: emoji in {f}")
            if re.search(r"<[^<>\n]{1,40}>", s): errs.append(f"{loc}: placeholder in {f}: " + re.search(r"<[^<>\n]{1,40}>", s).group(0))
            for u in re.findall(r"\w+://\S+", s):
                if not u.startswith("https://"): errs.append(f"{loc}: non-https URL in {f}: {u}")
        for f in ("support_url", "privacy_url"):
            if v.get(f) and not v[f].startswith("https://"): errs.append(f"{loc}: {f} not https")
        rows.append((loc, len(v["name"]), len(v["subtitle"]), len(v["promotional_text"]), len(v["description"]), kb))
    return errs, rows


def main():
    d = json.load(open(PATH, encoding="utf-8"))
    errs, rows = check(d)
    print(f"{'locale':8} name sub promo  desc kwB")
    for r in rows: print(f"{r[0]:8} {r[1]:4} {r[2]:3} {r[3]:5} {r[4]:5} {r[5]:3}")
    if "--fix-lengths" in sys.argv:
        for loc, v in d["locales"].items():
            v["lengths"] = {"name": len(v["name"]), "subtitle": len(v["subtitle"]),
                            "promotional_text": len(v["promotional_text"]), "description": len(v["description"]),
                            "whats_new": len(v.get("whats_new", "")), "keywords_bytes": len(v["keywords"].encode("utf-8")),
                            "captions": [len(c) for c in v.get("screenshot_captions", [])],
                            "kw_terms": len(v["keywords"].split(","))}
        with open(PATH, "w", encoding="utf-8") as f:
            json.dump(d, f, ensure_ascii=False, indent=1); f.write("\n")
        print("lengths updated")
    for e in errs: print("ERROR", e)
    print(f"{len(d['locales'])} locales, {len(errs)} errors")
    sys.exit(1 if errs else 0)


if __name__ == "__main__":
    main()
