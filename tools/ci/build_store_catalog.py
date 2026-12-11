#!/usr/bin/env python3
"""Builds tools/ci/store_catalog.json (IAPs, subscriptions, Game Center) for asc.py from
BugRestorers/GameCore/Products.swift data (copied below) and Localizable.xcstrings.
App Store limits: IAP name <= 30, description <= 45 chars; longer strings fall back to SHORT overrides
(en/ru) or the locale is skipped (App Store then shows the English one)."""
import json, os
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
S = json.load(open(os.path.join(ROOT, "BugRestorers/Resources/Localizable.xcstrings")))["strings"]
PREFIX = "com.dawnwell.bugrestorers."
LOC = {"ar": "ar-SA", "de": "de-DE", "en": "en-US", "es": "es-ES", "fr": "fr-FR", "id": "id", "it": "it", "ja": "ja",
       "ko": "ko", "nl": "nl-NL", "pl": "pl", "pt-BR": "pt-BR", "ru": "ru", "sv": "sv", "th": "th", "tr": "tr",
       "uk": "uk", "vi": "vi", "zh-Hans": "zh-Hans", "zh-Hant": "zh-Hant"}
# (id, type, usd) — mirrors ProductID.kind / fallbackPriceUSD
PRODUCTS = [("starter_pack", "CONSUMABLE", "1.99"), ("coins_s", "CONSUMABLE", "0.99"), ("coins_m", "CONSUMABLE", "4.99"),
            ("coins_l", "CONSUMABLE", "9.99"), ("coins_xl", "CONSUMABLE", "19.99"), ("pack_rare", "CONSUMABLE", "2.99"),
            ("no_ads", "NON_CONSUMABLE", "4.99"), ("lives_unlimited_1h", "CONSUMABLE", "0.99"),
            ("gems_xs", "CONSUMABLE", "0.99"), ("gems_s", "CONSUMABLE", "4.99"), ("gems_m", "CONSUMABLE", "9.99"),
            ("gems_l", "CONSUMABLE", "19.99"), ("gems_xl", "CONSUMABLE", "49.99"), ("gems_xxl", "CONSUMABLE", "99.99"),
            ("event_pass", "CONSUMABLE", "4.99"), ("event_pass_platinum", "CONSUMABLE", "9.99"),
            ("event_pass_upgrade", "CONSUMABLE", "4.99"), ("monthly_pass", "CONSUMABLE", "4.99"),
            ("offer_boss_s", "CONSUMABLE", "1.99"), ("offer_boss_m", "CONSUMABLE", "4.99"), ("offer_boss_l", "CONSUMABLE", "9.99"),
            ("joker_bundle", "CONSUMABLE", "4.99"), ("photo_pack", "CONSUMABLE", "2.99"),
            ("collector_monthly", "CONSUMABLE", "19.99"), ("near_miss", "CONSUMABLE", "0.99"),
            ("greenhouse_kit", "CONSUMABLE", "2.99"), ("board_rolls", "CONSUMABLE", "4.99"),
            ("event_finish", "CONSUMABLE", "1.99"), ("gem_piggy", "CONSUMABLE", "2.99")]
SUBS = [("vip_yearly", "ONE_YEAR", "49.99", 1, True), ("vip_monthly", "ONE_MONTH", "7.99", 2, False),
        ("vip_weekly", "ONE_WEEK", "2.99", 3, False)]
SHORT = {  # (name, desc) overrides when the game string is too long or missing
    ("event_finish", "en"): (None, "The rest of the event progress and all rewards"),
    ("event_finish", "ru"): (None, "Остаток прогресса события и все награды"),
    ("near_miss", "en"): ("Almost there!", "Save this attempt and get 1 Ladybug"),
    ("near_miss", "ru"): ("Почти получилось!", "Спасти попытку и 1 божья коровка"),
    ("collector_monthly", "en"): (None, "Legend of the week, 2,000 gems, gold joker"),
    ("collector_monthly", "ru"): (None, "Легенда недели, 2000 кристаллов, джокер"),
    ("event_pass_platinum", "en"): (None, "Gold + platinum tracks, 5 tiers at once"),
    ("event_pass_platinum", "ru"): (None, "Золотая и платиновая дорожки, +5 ступеней"),
    ("event_pass_upgrade", "ru"): (None, "Платиновая дорожка к золотому пропуску"),
    ("no_ads", "en"): (None, "No ads between levels, forever"),
    ("no_ads", "ru"): (None, "Навсегда без рекламы между уровнями"),
    ("offer_boss_l", "en"): (None, "12 Anthills, 4 Vacuums, 3 Rainbow Bugs, 2 h"),
    ("offer_boss_l", "ru"): (None, "12 муравейников, 4 пылесоса, 3 радуги, 2 ч"),
    ("offer_boss_m", "en"): (None, "5 Anthills, 2 Vacuums, 1 Rainbow Bug, 1 h"),
    ("offer_boss_m", "ru"): (None, "5 муравейников, 2 пылесоса, 1 радуга, 1 ч"),
    ("offer_boss_s", "en"): (None, "2 Anthills, 1 Vacuum, 30 min of lives"),
    ("offer_boss_s", "ru"): (None, "2 муравейника, пылесос и 30 мин жизней"),
    ("photo_pack", "en"): (None, "3 photo puzzles + Golden Family frame"),
    ("photo_pack", "ru"): (None, "3 фото-уровня и рама «Золотая семья»"),
    ("starter_pack", "en"): (None, "Coins, boosters, rare pack, 2 h of lives"),
    ("starter_pack", "ru"): (None, "Монеты, бустеры, редкий пак, 2 ч жизней"),
}

def val(key, lang):
    u = S.get(key, {}).get("localizations", {}).get(lang, {}).get("stringUnit", {})
    return u.get("value")

def locs(pid, name_lim=30, desc_lim=45, name_key=None, desc_key=None):
    out = {}
    for lang, asc in LOC.items():
        n = val(name_key or f"product.{pid}", lang); d = val(desc_key or f"product.{pid}.desc", lang)
        o = SHORT.get((pid, lang))
        if o: n = o[0] or n; d = o[1] or d
        if not n or not d or len(n) > name_lim or len(d) > desc_lim: continue
        out[asc] = {"name": n, "description": d}
    return out

cat = {"prefix": PREFIX, "iaps": [], "subscriptions": [], "leaderboards": [], "achievements": []}
for pid, t, usd in PRODUCTS:
    l = locs(pid)
    assert "en-US" in l, pid
    cat["iaps"].append({"productId": PREFIX + pid, "ref": pid, "type": t, "usd": usd, "locs": l})
for pid, per, usd, lvl, trial in SUBS:
    l = locs(pid); assert "en-US" in l, pid
    cat["subscriptions"].append({"productId": PREFIX + pid, "ref": pid, "period": per, "usd": usd, "level": lvl,
                                 "freeTrial3d": trial, "locs": l})
cat["subscriptionGroup"] = {"ref": "Restorers Club", "locs": {a: {"name": "Restorers Club"} for a in LOC.values()}}
LB = [("lb.total_stars", False), ("lb.levels_completed", False), ("lb.daily_puzzle", False), ("lb.weekly_stars", True)]
LB_EN = {"lb.daily_puzzle": "Daily Puzzle"}
for lb, weekly in LB:
    names = {}
    for lang, asc in LOC.items():
        n = val("lb.board." + lb, lang) or (LB_EN.get(lb) if lang == "en" else None)
        if n and len(n) <= 30: names[asc] = n
    cat["leaderboards"].append({"vendorId": PREFIX + lb, "ref": lb, "weekly": weekly, "names": names})
ACH = ["first_win", "levels_10", "levels_50", "levels_100", "levels_200", "first_set", "album_complete", "login_7_days",
       "ads_25_day", "first_painting", "paintings_10", "paintings_25", "paintings_50", "stars3_10", "stars3_50",
       "race_win_first", "race_win_10", "star_chest_first", "unique_cards_50", "daily_puzzle_7"]
for a in ACH:
    l = {}
    for lang, asc in LOC.items():
        n, d = val("ach." + a, lang), val(f"ach.{a}.desc", lang)
        if n and d and len(n) <= 30 and len(d) <= 200: l[asc] = {"name": n, "description": d}
    cat["achievements"].append({"vendorId": PREFIX + "ach." + a, "ref": a, "points": 50, "locs": l})
json.dump(cat, open(os.path.join(ROOT, "tools/ci/store_catalog.json"), "w"), ensure_ascii=False, indent=1)
print(len(cat["iaps"]), "iaps,", len(cat["subscriptions"]), "subs,", len(cat["leaderboards"]), "boards,",
      len(cat["achievements"]), "achievements; locales per iap:", min(len(i["locs"]) for i in cat["iaps"]))
