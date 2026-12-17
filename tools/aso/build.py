import json, re, sys
sys.path.insert(0, "tools/aso")
from gen import keywords, phrases, META, SEEDS
KEY = {v["key"]: k for k, v in SEEDS["apps"].items()}
NEW = ["en-GB", "en-AU", "en-CA"]
res = {}
for key, aid in KEY.items():
    m = META.get(aid);  locs = dict(m["locales"]) if m else {}
    en = locs.get("en-US", {})
    plan = list(locs) + [l for l in NEW if l not in locs]
    used_en = set()
    out = {}
    for L in ["en-US"] + [l for l in plan if l != "en-US"]:
        cur = locs.get(L, {}); cjk = L in ("ja", "ko", "zh-Hans", "zh-Hant", "th")
        title = cur.get("name") or en.get("name") or m["name"]; sub = cur.get("subtitle") or en.get("subtitle") or ""
        ex = set(re.findall(r"[^\W_]+", (title + " " + sub).lower()))
        if L in NEW: ex |= used_en
        kw, sc = keywords(key, L, ex)
        picked = kw.split(",") if kw else []
        # fill from current crafted keywords (not for new English locales: they must add NEW words)
        for w in (cur.get("keywords") or "").split(","):
            w = w.strip().lower()
            if not w or w in ex or w in picked: continue
            if len(",".join(picked + [w])) <= 100: picked.append(w)
        if L.startswith("en"): used_en |= set(picked) | ex
        out[L] = {"name": title, "subtitle": sub, "keywords": ",".join(picked), "len": len(",".join(picked)),
                  "data_words": len(kw.split(",")) if kw else 0, "old_keywords": cur.get("keywords"),
                  "top_queries": [p for p, _ in phrases(key, L).most_common(12)]}
    res[key] = out
json.dump(res, open("tools/aso/proposal.json", "w"), ensure_ascii=False, indent=1)
for k, v in res.items():
    print(k, {L: (x["len"], x["data_words"]) for L, x in v.items()})
