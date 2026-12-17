#!/usr/bin/env python3
"""Probe 2: full hints plist (popularity priority?), hints by cc param, top-chart genre feed sizes."""
import json, os, requests
out = {}
H = "https://search.itunes.apple.com/WebObjects/MZSearchHints.woa/wa/hints"
r = requests.get(H, params={"clientApplication": "Software", "term": "habit"}, headers={"X-Apple-Store-Front": "143441-1,29"}, timeout=30)
out["hints_us_full"] = r.text[:2500]
r = requests.get(H, params={"clientApplication": "Software", "term": "habit", "cc": "jp"}, timeout=30)
out["hints_cc_jp"] = r.text[:800]
r = requests.get(H, params={"clientApplication": "Software", "term": "習慣"}, headers={"X-Apple-Store-Front": "143462-9,29"}, timeout=30)
out["hints_sf_jp"] = r.text[:800]
r = requests.get("https://itunes.apple.com/jp/rss/topfreeapplications/limit=200/genre=7012/json", timeout=30)
out["rss_jp_puzzle_n"] = len(r.json()["feed"].get("entry", []))
os.makedirs("aso_out", exist_ok=True)
json.dump(out, open("aso_out/probe2.json", "w"), ensure_ascii=False, indent=1)
