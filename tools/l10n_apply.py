#!/usr/bin/env python3
"""Merge pending translations into Localizable.xcstrings.

Each workstream keeps its new or changed strings in its own file
`l10n/pending/<name>.json`:

    { "some.key": { "en": "Text", "ru": "Текст", "de": "…", … }, … }

Running this tool writes them into the string catalog (the only source the
app reads). The pending files stay in the repo, so after a merge conflict in
the catalog you take either side and simply run the tool again.

    python3 tools/l10n_apply.py            # apply everything
    python3 tools/l10n_apply.py --check    # fail if a key misses a language
                                           # or the catalog holds a locale
                                           # outside the 20 app languages
"""
import glob, json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "BugRestorers/Resources/Localizable.xcstrings")
LANGS = ["en", "ru", "ar", "de", "es", "fr", "id", "it", "ja", "ko", "nl", "pl",
         "pt-BR", "sv", "th", "tr", "uk", "vi", "zh-Hans", "zh-Hant"]
SPEC = re.compile(r"%(?:\d+\$)?(?:ld|d|@|\.\d+f|f)")


def specs(text):
    return sorted(SPEC.findall(text.replace("%%", "")))


def main():
    check = "--check" in sys.argv
    cat = json.load(open(CATALOG, encoding="utf-8"))
    strings = cat["strings"]
    problems, changed = [], 0
    for path in sorted(glob.glob(os.path.join(ROOT, "l10n/pending/*.json"))):
        name = os.path.basename(path)
        for key, tr in json.load(open(path, encoding="utf-8")).items():
            missing = [l for l in LANGS if not tr.get(l, "").strip()]
            if missing:
                problems.append(f"{name}: {key}: no text for {', '.join(missing)}")
            base = specs(tr.get("en", ""))
            for lang, text in tr.items():
                if lang not in LANGS:
                    problems.append(f"{name}: {key}: unknown language {lang}")
                elif specs(text) != base:
                    problems.append(f"{name}: {key}: {lang} placeholders differ from en")
            entry = strings.setdefault(key, {"extractionState": "manual", "localizations": {}})
            loc = entry.setdefault("localizations", {})
            for lang in LANGS:
                if lang in tr:
                    unit = {"stringUnit": {"state": "translated", "value": tr[lang]}}
                    if loc.get(lang) != unit:
                        loc[lang] = unit
                        changed += 1
    # Catalog hygiene (round 14): only the 20 app languages may sit under "localizations". Three VIP keys
    # carried a "language" named `comment` (a translator note saved as a locale; Xcode builds it as a locale).
    # Apply moves such a note to the key's own "comment" field and drops every other stray locale.
    for key, entry in strings.items():
        loc = entry.get("localizations") or {}
        stray = [l for l in loc if l not in LANGS]
        if not stray:
            continue
        if check:
            problems.append(f"catalog: {key}: unknown language {', '.join(stray)} (run tools/l10n_apply.py)")
            continue
        for lang in stray:
            unit = loc.pop(lang)
            changed += 1
            note = (unit.get("stringUnit") or {}).get("value", "")
            if lang == "comment" and note and "comment" not in entry:
                rest = dict(entry)
                entry.clear()
                entry["comment"] = note
                entry.update(rest)
    for p in problems:
        print("ERROR", p)
    if problems and check:
        sys.exit(1)
    if not check:
        # Same layout as the existing file: indent 2, keys in their current
        # order (new keys go to the end), one trailing newline.
        with open(CATALOG, "w", encoding="utf-8") as f:
            f.write(json.dumps(cat, indent=2, ensure_ascii=False) + "\n")
        print(f"applied: {changed} values changed, {len(strings)} keys in the catalog")


if __name__ == "__main__":
    main()
