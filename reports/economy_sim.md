# Bug Restorers: economy simulation (30 days)

## Changes since last run

- Round 14 (design review: "rewards are flat for all 1000 levels, the luxury decor price keeps growing, the plain Fame steps read as nothing, the hall reward is 10 blestki + a common pack"; parents: "the video task gates the daily chest"). "Previous" below = the RC of 1.1.0 run through the same model (`BR_RC_JSON=<old json>`), so the columns compare values, not model changes.
- RC: `museum_room_done_reward` 10 blestki + common pack -> 300 coins, 10 gems, a rare pack, 25 blestki, and a gold pack on every 3rd hall (meeting values). `reward_level_coins_growth` (new): +3 coins per 100 levels, at most +30 (the review asked +5 / +40: with it F2P (ads) held 5 300 coins on day 14 and 31% never met a coin limit). `level_chest`: +10 coins per 100 levels, at most +100. `decor_luxury_coins`: a ceiling of 2 400 (level 300), `per_level` stays 6 (the review asked 3: F2P (ads) coins on day 30 went 3 204 -> 11 205 and 64% never met a coin limit, the luxury decor is the coin sink of the ad watchers). `fame_step_coins` (new): the coin step 50 + 10 x level (was 50 + 5 x level), the gem step 5 gems + 50 + 5 x level coins (was 50). `museum_wing` (new): 56 stars a wing room (was 68). `ui_reveal_levels.daily_puzzle` 60 -> 25. `daily_tasks_pool` (new): three tasks a day from a pool, the video is a bonus fourth task that no longer gates the chest.
- Model: daily tasks: a player who wins 5 / 3 / 1 levels finishes 3 / 2 / 1 chest tasks (a non-level task of the pool is done on 80% of days); the all-tasks chest (`all_done_gems`, 15) needs the three chest tasks only; an ad watcher also finishes the bonus video task. Before: 2 tasks without a video, 3 and the chest only with one (the chest gems were not modelled at all). Hall reward: `bonus` on every `bonus_every`-th hall. Luxury price: `max`. Level coins / chest growth, Fame steps and the wing room stars read their RC keys.
- Result: progress is unchanged (level on day 30 within 1%). F2P (no ads) coins on day 30 1 857 -> ~2 120, on day 90 1 982 -> ~1 880; F2P (ads) day 30 3 204 -> ~4 640, day 90 3 704 -> ~2 440: more comes in (halls, the third task, growth), the continues and the luxury decor take it back, nothing piles up in the long run. Coin pressure stays (F2P (no ads) could not afford something on day 30: 30% -> 23%, target >= 15%), early pressure is softer (by day 3: 38% -> 31%; the lobby pays 300 coins on day 1). F2P (no ads) gems on day 30 139 -> ~260: the chest of the three tasks (15 gems) is now reachable without a video. Lever if this is too generous: `daily_tasks_reward.all_done_gems`.
- Targets: the row "Lives 8-20% of IAP" is informational now (meeting C15: lives are not tightened, the target is dropped; docs/09 1.7 "Lives").
- Known cost of the meeting values: 25 blestki a hall speeds the blestki pace (F2P (no ads) 1 500 blestki in 75 -> 56 days, the small star chest every 16 -> 12 days = the guard row below turns IMBA). Lever: `museum_room_done_reward.blestki` (15 keeps the chest at ~14 days).
- RC keys read: 78.

Previous run -> this run (medians; previous columns day 1/3/7/14/30):

| Segment | level d7 | level d30 | coins d7 | coins d30 | gems d7 | gems d30 |
|---|---|---|---|---|---|---|
| f2p_noads | 81 -> 82 | 261 -> 265 | 1917 -> 2317 | 1857 -> 2124 | 89 -> 162 | 139 -> 264 |
| f2p_ads | 95 -> 96 | 326 -> 327 | 3597 -> 4513 | 3204 -> 4638 | 210 -> 235 | 392 -> 448 |
| minnow | 121 -> 122 | 413 -> 417 | 1689 -> 2372 | 1997 -> 1997 | 172 -> 186 | 158 -> 204 |
| dolphin | 132 -> 132 | 447 -> 448 | 1388 -> 1634 | 1663 -> 1730 | 494 -> 510 | 228 -> 245 |
| whale | 160 -> 160 | 569 -> 569 | 1183 -> 1358 | 1458 -> 1639 | 2963 -> 3036 | 917 -> 1027 |

Targets, previous run -> this run:

| Target | previous | this run |
|---|---|---|
| F2P (no ads): by day 3 wanted something for coins (continue, booster, luxury decor) and could not afford it: 40-80% | 38% **miss** | 31% **miss** |
| F2P (ads): the same by day 3: 25-60% | 30%  | 24% **miss** |
| F2P (no ads): could not afford a continue / booster (not decor) by day 7: >= 25% | 20% **miss** | 16% **miss** |
| F2P (no ads): coin pressure persists (could not afford on day 30): >= 15% | 30%  | 23%  |
| Levels 61+: a level is not won in 2 plain attempts (= needs a booster / continue) 1 in 6-10 | 1 in 9.1  | 1 in 9.1  |
| F2P no ads after 60: help actually used (boosters + continues) 1 in 3-8 wins | 1 in 2.8 **miss** | 1 in 2.6 **miss** |
| Boss levels 75-500 (mean), bot first-try win without boosters 30-38% | 38%  | 38%  |
| Boss levels 75-500 (mean), bot win with Anthill 70-80% | 76%  | 76%  |
| f2p_noads: share of players stuck on any day <= 35% | 2%  | 2%  |
| f2p_noads: hard stuck on day 30 <= 15% | 2%  | 0%  |
| f2p_ads: share of players stuck on any day <= 35% | 0%  | 0%  |
| f2p_ads: hard stuck on day 30 <= 15% | 0%  | 0%  |
| Ad watchers: rewarded per DAU 5-9 (soft cap 12, hard cap 15) | 7.3  | 7.3  |
| f2p_noads: no imba (stock <= 7 days, coins a constraint) | 1.0 days, 0% never constrained  | 1.0 days, 2% never constrained  |
| f2p_ads: no imba (stock <= 7 days, coins a constraint) | 2.8 days, 16% never constrained  | 3.0 days, 30% never constrained  |
| F2P (no ads): ran out of lives at least once in a week (mean of weeks 1-4): 20-45% (F2P with ads: 9%, all F2P: 11%) | -  | 14% **miss** |
| Lives (gem refills + lives_out offer), share of IAP (no target: lives are a pace limit, not a sales driver) | -  | 0% info |
| "Save the attempt" is the #1 IAP driver, 30-55% of IAP | 27% (#1: continue) **miss** | 25% (#1: continue) **miss** |

Generated by `python3 -I tools/sim_economy.py --players 1000 --days 30 --long-days 90 --long-players 300 --no-blestki` from `tools/level_winrates.json` (human-like bot of `tools/sim_players.py` on the real `levels_bugs.json`). Numbers = RC defaults of `tools/remote_config_defaults.json` (+ the GameCore constants that have no RC key). Medians unless stated. All money is a placeholder model (eCPM rewarded $3.0, interstitial $1.2, fill 95%), useful for comparing variants, not as a forecast.

Segments (share of DAU used for the weighted totals): f2p_noads 30.0%, f2p_ads 63.0%, minnow 5.0%, dolphin 1.6%, whale 0.4%.

## Targets of docs/09 section 5 and the result

| Target | Value | Status |
|---|---|---|
| F2P (no ads): by day 3 wanted something for coins (continue, booster, luxury decor) and could not afford it: 40-80% | 31% | **miss** |
| F2P (ads): the same by day 3: 25-60% | 24% | **miss** |
| F2P (no ads): could not afford a continue / booster (not decor) by day 7: >= 25% | 16% | **miss** |
| F2P (no ads): coin pressure persists (could not afford on day 30): >= 15% | 23% | ok |
| Levels 61+: a level is not won in 2 plain attempts (= needs a booster / continue) 1 in 6-10 | 1 in 9.1 | ok |
| F2P no ads after 60: help actually used (boosters + continues) 1 in 3-8 wins | 1 in 2.6 | **miss** |
| Boss levels 75-500 (mean), bot first-try win without boosters 30-38% | 38% | ok |
| Boss levels 75-500 (mean), bot win with Anthill 70-80% | 76% | ok |
| f2p_noads: share of players stuck on any day <= 35% | 2% | ok |
| f2p_noads: hard stuck on day 30 <= 15% | 0% | ok |
| f2p_ads: share of players stuck on any day <= 35% | 0% | ok |
| f2p_ads: hard stuck on day 30 <= 15% | 0% | ok |
| Ad watchers: rewarded per DAU 5-9 (soft cap 12, hard cap 15) | 7.3 | ok |
| f2p_noads: no imba (stock <= 7 days, coins a constraint) | 1.0 days, 2% never constrained | ok |
| f2p_ads: no imba (stock <= 7 days, coins a constraint) | 3.0 days, 30% never constrained | ok |
| F2P (no ads): ran out of lives at least once in a week (mean of weeks 1-4): 20-45% (F2P with ads: 9%, all F2P: 11%) | 14% | **miss** |
| Lives (gem refills + lives_out offer), share of IAP (no target: lives are a pace limit, not a sales driver) | 0% | info |
| "Save the attempt" is the #1 IAP driver, 30-55% of IAP | 25% (#1: continue) | **miss** |

## Before / after: RC 1.2 (docs/01) against this doc

Same players, same seeds. "Before" = the shipped numbers (level coins 20 + 10/star, continue 600, 3 boosters x2 at start, ad cap 30 with the 1/3/5/10/25 ladder, pass 3 tokens per step) and no boss levels.

| Segment | Metric | RC 1.2 | docs/09 |
|---|---|---|---|
| f2p_noads | coins day 7 / 30 (median) | 6621 / 7269 | 2317 / 2124 |
| f2p_noads | boosters in stock day 30 (median) | 17 | 3 |
| f2p_noads | could not afford by day 3 / 30 | 1% / 14% | 31% / 96% |
| f2p_noads | coins never a constraint after day 3 | 72% | 2% |
| f2p_noads | rewarded / interstitial per DAU | 0.2 / 4.8 | 0.3 / 0.0 |
| f2p_noads | median level day 30 | 267 | 265 |
| f2p_ads | coins day 7 / 30 (median) | 10936 / 31149 | 4513 / 4638 |
| f2p_ads | boosters in stock day 30 (median) | 27 | 14 |
| f2p_ads | could not afford by day 3 / 30 | 0% / 0% | 24% / 60% |
| f2p_ads | coins never a constraint after day 3 | 100% | 30% |
| f2p_ads | rewarded / interstitial per DAU | 7.9 / 2.0 | 7.3 / 0.0 |
| f2p_ads | median level day 30 | 328 | 327 |
| minnow | coins day 7 / 30 (median) | 9136 / 16255 | 2372 / 1997 |
| minnow | boosters in stock day 30 (median) | 23 | 5 |
| minnow | could not afford by day 3 / 30 | 0% / 13% | 35% / 99% |
| minnow | coins never a constraint after day 3 | 83% | 1% |
| minnow | rewarded / interstitial per DAU | 4.5 / 1.3 | 4.0 / 0.0 |
| minnow | median level day 30 | 434 | 417 |
| all | ARPDAU (weighted, placeholder model) | $0.050 | $0.057 |

## Boss levels (bot, human-like)

Variant (tools/boss_levels.json, chosen by `gen_levels.py --tune --boss`): `as_is` = the band's parameters, `slack1` = slack 1, `hard1` / `hard2` = slack 1 and +2 / +4 pieces; every boss keeps charges >= par + 1. Win rates: first try, no booster / with Anthill (+2 charges) / with the X-ray magnifier / with +1 undo; c1 = P(win | fail) after one "Save the attempt".

| Level | variant | no booster | Anthill | X-ray | +1 undo | Save x1 | Vacuum at fail | Rainbow at fail |
|---|---|---|---|---|---|---|---|---|
| 30 | slack0 | 96% | 96% | 100% | 100% | 100% | 100% | 100% |
| 45 | slack0 | 12% | 88% | 96% | 12% | 43% | 38% | 81% |
| 75 | slack0 | 75% | 75% | 92% | 54% | 67% | 17% | 67% |
| 100 | slack0 | 54% | 75% | 42% | 46% | 91% | 73% | 100% |
| 125 | slack0 | 33% | 75% | 67% | 46% | 62% | 44% | 94% |
| 150 | slack0 | 42% | 83% | 71% | 50% | 36% | 0% | 14% |
| 175 | strip | 38% | 88% | 29% | 54% | 53% | 33% | 53% |
| 200 | strip | 38% | 71% | 58% | 62% | 47% | 33% | 60% |
| 220 | slack0 | 67% | 100% | 50% | 46% | 12% | 12% | 50% |
| 225 | slack0 | 42% | 50% | 88% | 71% | 79% | 57% | 71% |
| 250 | strip | 25% | 96% | 83% | 83% | 67% | 50% | 67% |
| 260 | slack0 | 25% | 54% | 38% | 46% | 61% | 50% | 83% |
| 275 | strip | 21% | 88% | 46% | 62% | 79% | 68% | 79% |
| 300 | slack0 | 29% | 42% | 46% | 29% | 76% | 29% | 71% |
| 325 | slack0 | 17% | 83% | 62% | 50% | 55% | 35% | 60% |
| 340 | strip | 38% | 88% | 75% | 79% | 73% | 53% | 93% |
| 350 | strip | 42% | 75% | 75% | 42% | 79% | 50% | 57% |
| 375 | slack0 | 38% | 71% | 29% | 29% | 60% | 27% | 80% |
| 380 | slack0 | 46% | 75% | 50% | 42% | 77% | 23% | 77% |
| 400 | slack0 | 46% | 79% | 38% | 46% | 38% | 8% | 69% |
| 420 | slack0 | 29% | 58% | 88% | 38% | 41% | 24% | 41% |
| 425 | slack0 | 33% | 92% | 29% | 25% | 19% | 12% | 56% |
| 450 | strip | 33% | 75% | 62% | 62% | 50% | 31% | 75% |
| 460 | strip | 50% | 62% | 33% | 33% | 17% | 17% | 100% |
| 475 | slack0 | 33% | 79% | 54% | 54% | 81% | 56% | 100% |
| 500 | slack0 | 17% | 79% | 88% | 21% | 35% | 10% | 55% |
| **mean** | | **39%** | **77%** | **61%** | **49%** | **58%** | **37%** | **71%** |

Normal levels by band (bot): first-try win, P(win | fail) after Save x1 / x2, share of near misses among fails, mean layers left at a fail.

| Levels | first try | Save x1 | Save x2 | near miss | layers left | Anthill | X-ray | +1 undo |
|---|---|---|---|---|---|---|---|---|
| 1-30 | 99% | 98% | 98% | 8% | 0.4 | 98% | 99% | 100% |
| 31-60 | 90% | 75% | 95% | 30% | 4.2 | 92% | 95% | 90% |
| 61-100 | 80% | 81% | 97% | 78% | 3.7 | 92% | 87% | 83% |
| 101-140 | 75% | 74% | 94% | 70% | 4.7 | 88% | 87% | 77% |
| 141-200 | 73% | 67% | 95% | 72% | 5.2 | 83% | 89% | 86% |
| 201-300 | 75% | 65% | 94% | 76% | 5.1 | 88% | 84% | 80% |
| 301-400 | 73% | 65% | 94% | 77% | 5.0 | 82% | 77% | 82% |
| 401-500 | 69% | 62% | 93% | 72% | 5.9 | 85% | 81% | 77% |

## Progress (median level reached; levels per active day)

| Segment | day 1 | day 3 | day 7 | day 14 | day 30 | levels/day d1 | d7 | d30 |
|---|---|---|---|---|---|---|---|---|
| f2p_noads | 16 | 41 | 82 | 144 | 265 | 15.4 | 9.7 | 7.7 |
| f2p_ads | 20 | 47 | 96 | 170 | 327 | 18.3 | 11.5 | 9.8 |
| minnow | 24 | 60 | 122 | 213 | 417 | 23.2 | 15.3 | 12.4 |
| dolphin | 26 | 65 | 132 | 229 | 448 | 25.1 | 16.5 | 13.0 |
| whale | 32 | 80 | 160 | 286 | 569 | 31.0 | 18.1 | 17.4 |

## Coins (median at the end of the day)

| Segment | day 1 | day 3 | day 7 | day 14 | day 30 |
|---|---|---|---|---|---|
| f2p_noads | 1030 | 2567 | 2317 | 1944 | 2124 |
| f2p_ads | 1133 | 3255 | 4513 | 5174 | 4638 |
| minnow | 1040 | 2940 | 2372 | 2179 | 1997 |
| dolphin | 1097 | 2677 | 1634 | 2014 | 1730 |
| whale | 1031 | 1431 | 1358 | 1804 | 1639 |

## Gems (median at the end of the day)

| Segment | day 1 | day 3 | day 7 | day 14 | day 30 |
|---|---|---|---|---|---|
| f2p_noads | 32 | 89 | 162 | 198 | 264 |
| f2p_ads | 38 | 110 | 235 | 304 | 448 |
| minnow | 42 | 117 | 186 | 248 | 204 |
| dolphin | 42 | 184 | 510 | 379 | 245 |
| whale | 65 | 3388 | 3036 | 1769 | 1027 |

## Boosters in stock (all kinds) (median at the end of the day)

| Segment | day 1 | day 3 | day 7 | day 14 | day 30 |
|---|---|---|---|---|---|
| f2p_noads | 3 | 4 | 2 | 4 | 3 |
| f2p_ads | 4 | 7 | 8 | 12 | 14 |
| minnow | 4 | 5 | 5 | 7 | 5 |
| dolphin | 3 | 4 | 3 | 7 | 3 |
| whale | 4 | 4 | 4 | 8 | 2 |

## Lives at the end of the day (median at the end of the day)

| Segment | day 1 | day 3 | day 7 | day 14 | day 30 |
|---|---|---|---|---|---|
| f2p_noads | 4 | 4 | 4 | 4 | 4 |
| f2p_ads | 4 | 4 | 4 | 4 | 4 |
| minnow | 4 | 4 | 4 | 4 | 4 |
| dolphin | 4 | 4 | 4 | 4 | 4 |
| whale | 4 | 4 | 4 | 5 | 6 |

## Museum stars not yet spent (rooms open with their level range) (median at the end of the day)

| Segment | day 1 | day 3 | day 7 | day 14 | day 30 |
|---|---|---|---|---|---|
| f2p_noads | 5 | 5 | 4 | 4 | 5 |
| f2p_ads | 5 | 4 | 3 | 4 | 5 |
| minnow | 4 | 3 | 4 | 4 | 4 |
| dolphin | 4 | 3 | 4 | 4 | 5 |
| whale | 4 | 3 | 4 | 4 | 4 |

## Museum Fame level (1-50) (median at the end of the day)

| Segment | day 1 | day 3 | day 7 | day 14 | day 30 |
|---|---|---|---|---|---|
| f2p_noads | 3 | 5 | 8 | 11 | 17 |
| f2p_ads | 3 | 6 | 9 | 12 | 19 |
| minnow | 4 | 7 | 10 | 14 | 22 |
| dolphin | 4 | 7 | 10 | 15 | 23 |
| whale | 5 | 8 | 12 | 17 | 26 |

## Album sets completed in the running season (of 12) (median at the end of the day)

| Segment | day 1 | day 3 | day 7 | day 14 | day 30 |
|---|---|---|---|---|---|
| f2p_noads | 0 | 0 | 0 | 1 | 5 |
| f2p_ads | 0 | 0 | 0 | 2 | 8 |
| minnow | 0 | 0 | 0 | 3 | 8 |
| dolphin | 0 | 0 | 0 | 4 | 10 |
| whale | 0 | 0 | 1 | 6 | 12 |

## Museum Fame, album, live events (per player over 30 days)

Fame (MuseumFame.swift): +stars per counted win, +20 per painting (4 levels), +10 per museum task, +30 per album set, +50 per completed live event; rewards of every level are claimed at once. Events: rolling calendar of EventCalendar.swift (main event of the ISO week: pass -> puzzle -> pass -> stamps -> pass -> masterpiece, a weekend race, double cards Fri-Sun every other week); tokens earned while no pass runs become 2 coins each.

| Segment | fame level d7 (p25-p75) | d30 (p25-p75) | fame by source (level / painting / task / set / event) | fame frames | museum rooms done d30 | album sets d7 / d30 (this season) | album completed | events done: puzzle / stamps / masterpiece / pass / race | tokens converted to coins |
|---|---|---|---|---|---|---|---|---|---|---|
| f2p_noads | 8 (8-8) | 17 (16-17) | 503 / 1311 / 579 / 160 / 330 | 1.0 | 7 | 0 / 5 | 0% | 0.8 / 0.7 / 0.2 / 2.1 / 2.8 | 441 (= 882 coins) |
| f2p_ads | 9 (8-9) | 19 (18-19) | 600 / 1622 / 679 / 234 / 380 | 1.2 | 8 | 0 / 8 | 1% | 0.8 / 0.7 / 0.2 / 2.2 / 3.6 | 556 (= 1113 coins) |
| minnow | 10 (10-10) | 22 (21-22) | 759 / 2068 / 842 / 246 / 414 | 2.0 | 10 | 0 / 8 | 2% | 0.8 / 0.8 / 0.3 / 2.3 / 4.2 | 615 (= 1230 coins) |
| dolphin | 10 (10-11) | 23 (22-23) | 813 / 2227 / 897 / 301 / 417 | 2.0 | 11 | 0 / 10 | 12% | 0.8 / 0.8 / 0.3 / 2.2 / 4.2 | 613 (= 1227 coins) |
| whale | 12 (11-12) | 26 (25-27) | 1014 / 2833 / 1113 / 342 / 427 | 2.0 | 13 | 1 / 12 | 55% | 0.8 / 0.8 / 0.3 / 2.3 / 4.3 | 666 (= 1332 coins) |

## Long run (90 days, 300 players per segment)

Same model, run for 90 days (the album season restarts on day 56). Medians.

| Segment | level d30 / d90 | coins d30 / d90 | gems d30 / d90 | museum stars unspent d30 / d90 | fame level d7 / d30 / d90 | fame 50 reached by d90 | album sets since install d90 | rooms done d90 |
|---|---|---|---|---|---|---|---|---|
| f2p_noads | 266 / 697 | 2122 / 1881 | 203 / 88 | 4 / 3 | 8 / 17 / 31 | 0% | 13 | 17 |
| f2p_ads | 331 / 890 | 4816 / 2443 | 379 / 248 | 5 / 3 | 9 / 19 / 36 | 0% | 19 | 23 |
| minnow | 417 / 1145 | 1958 / 1872 | 182 / 95 | 4 / 3 | 10 / 22 / 41 | 0% | 19 | 31 |
| dolphin | 452 / 1252 | 1783 / 1861 | 222 / 198 | 5 / 3 | 10 / 23 / 44 | 0% | 22 | 34 |
| whale | 570 / 1626 | 1592 / 1684 | 974 / 1057 | 4 / 3 | 12 / 26 / 50 | 65% | 24 | 46 |

## Pressure: coins below one continue (900), stuck without lives

"Stuck" = a session ended because lives were 0 and the player did not refill (ad, coins, gems). "Hard stuck" = the same and coins below a refill.

"Could not afford" = wanted a coin continue, a coin booster or a luxury decor and had too few coins (cumulative by the day); the next three columns count only continues and boosters.

| Segment | could not afford by d1 | d3 | d7 | d14 | d30 | of it a continue / booster: by d3 | d7 | d30 | coins < continue d3 | d30 | stuck d1 | d3 | d7 | d14 | d30 | hard stuck d7 | d30 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| f2p_noads | 26% | 31% | 48% | 78% | 96% | 3% | 16% | 72% | 6% | 11% | 0% | 0% | 1% | 1% | 1% | 0% | 0% |
| f2p_ads | 20% | 24% | 29% | 39% | 60% | 2% | 4% | 17% | 2% | 3% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| minnow | 27% | 35% | 59% | 85% | 99% | 5% | 24% | 76% | 8% | 12% | 0% | 1% | 1% | 0% | 1% | 0% | 1% |
| dolphin | 28% | 40% | 76% | 94% | 99% | 7% | 46% | 92% | 12% | 16% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |
| whale | 34% | 63% | 95% | 99% | 100% | 31% | 82% | 99% | 25% | 16% | 0% | 0% | 0% | 0% | 0% | 0% | 0% |

Stuck share by day (all days):

| Segment | 1 | 2 | 3 | 4 | 5 | 6 | 7 | 8 | 9 | 10 | 11 | 12 | 13 | 14 | 15 | 16 | 17 | 18 | 19 | 20 | 21 | 22 | 23 | 24 | 25 | 26 | 27 | 28 | 29 | 30 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| f2p_noads | 0 | 0 | 0 | 2 | 0 | 0 | 1 | 0 | 0 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 1 | 0 | 1 | 1 | 1 | 1 | 0 | 1 | 0 | 1 | 1 |
| f2p_ads | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 |
| minnow | 0 | 0 | 1 | 0 | 0 | 0 | 1 | 1 | 1 | 1 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 1 |
| dolphin | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 0 | 1 | 0 |
| whale | 0 | 1 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 0 | 1 | 1 | 1 | 0 | 0 | 1 | 0 | 0 | 0 |

## Lives (lives_max 4, regen 30 min, VIP +2 / 20 min)

"Ran out" = 0 lives after a fail, or a session that ended without lives. Refills per DAU: +1 life for a video (cap 3 a day), full refill for 30 gems, for 900 coins, the lives_out offer (lives_unlimited_1h). Showcase = cosmetics a non-payer bought for gems over the run (the gem goal of the ad watchers).

| Segment | ran out wk1 | wk2 | wk3 | wk4 | times out of lives / DAU | refill ad | gems | coins | offer | lives d30 | showcase items |
|---|---|---|---|---|---|---|---|---|---|---|---|
| f2p_noads | 10% | 15% | 15% | 15% | 0.02 | 0.00 | 0.01 | 0.00 | 0.000 | 4 | 0.40 |
| f2p_ads | 14% | 9% | 7% | 6% | 0.01 | 0.01 | 0.00 | 0.00 | 0.000 | 4 | 1.08 |
| minnow | 11% | 15% | 14% | 13% | 0.02 | 0.01 | 0.00 | 0.00 | 0.000 | 4 | 0.00 |
| dolphin | 6% | 10% | 6% | 9% | 0.01 | 0.00 | 0.00 | 0.00 | 0.000 | 4 | 0.00 |
| whale | 5% | 4% | 3% | 9% | 0.01 | 0.00 | 0.00 | 0.00 | 0.000 | 6 | 0.00 |

## Help per win after level 60 (boosters + continues), boss levels

| Segment | wins/day | fails/day | near-miss share of fails | help per win (60+) | boosters per win (60+) | continues ad / coins / gems per day | rescued fails | boss win, no booster | boss win, booster | boss attempts with booster |
|---|---|---|---|---|---|---|---|---|---|---|
| f2p_noads | 8.8 | 2.2 | 71% | 1 in 2.6 | 1 in 4.3 | 0.07 / 0.75 / 0.31 | 42% | 45% | 63% | 92% |
| f2p_ads | 10.9 | 2.6 | 72% | 1 in 1.8 | 1 in 3.2 | 1.37 / 0.81 / 0.15 | 75% | 46% | 55% | 99% |
| minnow | 13.8 | 3.4 | 73% | 1 in 2.1 | 1 in 3.9 | 1.13 / 1.22 / 0.48 | 67% | 41% | 57% | 96% |
| dolphin | 14.9 | 3.6 | 73% | 1 in 2.1 | 1 in 4.0 | 0.73 / 1.47 / 0.93 | 69% | 43% | 60% | 95% |
| whale | 18.9 | 4.7 | 72% | 1 in 2.1 | 1 in 4.4 | 0.31 / 2.09 / 2.00 | 72% | 43% | 61% | 94% |

## Ads per DAU

| Segment | rewarded | of it: ladder | continue | life | x2 | interstitial |
|---|---|---|---|---|---|---|
| f2p_noads | 0.25 | 0.00 | 0.07 | 0.00 | 0.11 | 0.00 |
| f2p_ads | 7.33 | 3.96 | 1.37 | 0.01 | 0.83 | 0.00 |
| minnow | 4.04 | 1.40 | 1.13 | 0.01 | 0.77 | 0.00 |
| dolphin | 2.29 | 0.50 | 0.73 | 0.00 | 0.62 | 0.00 |
| whale | 1.01 | 0.20 | 0.31 | 0.00 | 0.34 | 0.00 |
| **weighted** | **4.94** | | | | | **0.00** |

## Revenue model (placeholder)

| Segment | payers | IAP $/DAU | ads $/DAU | ARPDAU |
|---|---|---|---|---|
| f2p_noads | 0% | $0.000 | $0.0007 | $0.001 |
| f2p_ads | 0% | $0.000 | $0.0209 | $0.021 |
| minnow | 92% | $0.212 | $0.0115 | $0.223 |
| dolphin | 100% | $1.254 | $0.0065 | $1.261 |
| whale | 100% | $2.995 | $0.0029 | $2.997 |
| **weighted** | | **$0.043** | **$0.0141** | **$0.057** |

IAP by driver (gem packs attributed to what the gems were spent on):

| Driver | share of IAP |
|---|---|
| continue | 25% |
| pass_gold | 21% |
| vip_yearly | 15% |
| no_ads | 9% |
| vip_monthly | 9% |
| joker | 7% |
| skins | 6% |
| starter_pack | 4% |
| decor | 4% |
| photo | 1% |
| booster | 0% |
| lives_unlimited_1h | 0% |
| lives | 0% |
| showcase | 0% |

## Sources and sinks (per player over 30 days, mean)

**f2p_noads.** Coins in: level 15021, daily 3100, album 3073, daily_tasks 2663, pass 2549, events 2461, room_done 2061, fame 1556, surprise_chest 1542, chest 1535, museum_cash 1464, wheel 1292, daily_puzzle 1009, tokens_to_coins 883, ad_ladder 344, race 297, ad_double 224, ad_goal 0.8, booster_overflow 0.7. Coins out: continue 20254, decor_luxury 16191, booster_anthill 2289, lives 38, booster_undo 6.5. Gems in: daily_tasks 337, achievements 188, streak_milestone 70, room_done 69, album 54, race 51, fame 45, wheel 27, pass 23, surprise_chest 21, daily 20, lb_weekly 7.2. Gems out: continue 481, showcase 102, booster 39, lives 5.3. Boosters in: streak 44, pass 12, album 11, wheel 5.1, daily 4.0, fame 3.9, star_chest 3.0, surprise_chest 1.9, events 1.6. Boosters used: net 36, ladybug 16, anthill 16, magnifier 12, undo 8.7, vacuum 1.1, rainbow 0.8.

**f2p_ads.** Coins in: level 18721, album 4484, ad_ladder 3972, daily_tasks 3405, daily 3100, pass 2637, wheel 2617, events 2535, room_done 2430, chest 2002, fame 1947, surprise_chest 1914, ad_double 1831, museum_cash 1475, tokens_to_coins 1114, daily_puzzle 1018, ad_goal 630, race 280, booster_overflow 175, album_complete 90. Coins out: decor_luxury 28335, continue 21781, booster_anthill 54, lives 11, booster_undo 1.4. Gems in: daily_tasks 354, achievements 195, room_done 81, album 78, streak_milestone 70, race 65, wheel 60, ad_chest 53, fame 49, surprise_chest 25, pass 24, daily 20, lb_weekly 7.0, album_complete 0.9, ad_ladder 0.1. Gems out: continue 312, showcase 286, lives 0.8, booster 0.6. Boosters in: streak 51, ad_ladder 25, ad_goal 14, album 13, pass 11, ad_chest 11, wheel 9.6, daily 4.0, star_chest 3.8, fame 3.4, surprise_chest 2.5, events 1.5. Boosters used: net 48, undo 35, ladybug 22, vacuum 13, anthill 13, magnifier 5.9, xray 1.7, rainbow 1.1.

**minnow.** Coins in: level 24553, album 4735, daily_tasks 3387, daily 3100, room_done 3048, chest 2736, pass 2682, events 2623, fame 2566, surprise_chest 2427, ad_ladder 2179, wheel 2086, ad_double 1761, museum_cash 1544, tokens_to_coins 1231, daily_puzzle 1033, ad_goal 528, iap 456, race 275, pass_gold 253, album_complete 180, booster_overflow 27. Coins out: continue 32859, decor_luxury 27501, booster_anthill 818, lives 33, booster_undo 4.5. Gems in: daily_tasks 360, achievements 189, iap 127, room_done 102, album 82, race 74, streak_milestone 70, fame 51, wheel 46, surprise_chest 32, ad_chest 28, pass 25, vip 20, daily 20, lb_weekly 7.0, pass_gold 6.1, album_complete 1.8. Gems out: continue 864, decor 86, booster 3.2, lives 2.2. Boosters in: streak 67, album 16, ad_goal 12, pass 12, ad_ladder 12, wheel 8.1, ad_chest 5.6, star_chest 4.9, daily 4.0, fame 3.9, surprise_chest 3.6, pass_gold 3.2, events 1.6, near_miss 1.6, iap 1.5. Boosters used: net 57, undo 27, ladybug 25, anthill 19, magnifier 17, vacuum 8.9, rainbow 1.7, xray 1.6.

**dolphin.** Coins in: level 26689, album 5782, room_done 3250, daily_tasks 3130, daily 3100, chest 3023, fame 2743, events 2659, pass 2659, surprise_chest 2607, museum_cash 1947, ad_ladder 1940, wheel 1737, ad_double 1411, tokens_to_coins 1228, album_complete 1160, pass_gold 1154, daily_puzzle 1034, iap 705, ad_goal 273, race 255, booster_overflow 35. Coins out: continue 39572, decor_luxury 24630, booster_anthill 2017, lives 11, booster_undo 8.5. Gems in: iap 1874, daily_tasks 359, achievements 193, vip 170, room_done 108, album 101, race 77, streak_milestone 70, fame 53, wheel 38, surprise_chest 35, pass_gold 27, pass 24, daily 20, ad_chest 15, album_complete 12, lb_weekly 6.8. Gems out: continue 1706, joker 569, skins 306, decor 262, photo 53, booster 14, lives 3.5. Boosters in: streak 73, album 19, pass_gold 15, pass 12, wheel 6.7, ad_goal 6.5, star_chest 5.1, surprise_chest 4.1, fame 4.0, daily 4.0, near_miss 3.0, ad_chest 3.0, iap 2.4, events 1.7, ad_ladder 0.6. Boosters used: net 59, ladybug 31, anthill 23, undo 21, magnifier 20, vacuum 5.9, rainbow 1.9, xray 0.8.

**whale.** Coins in: level 34826, album 6560, album_complete 5460, chest 4188, room_done 4060, fame 3332, surprise_chest 3314, daily 3100, daily_tasks 2861, pass 2717, events 2681, museum_cash 2288, ad_ladder 1818, pass_gold 1584, wheel 1379, tokens_to_coins 1332, daily_puzzle 1038, ad_double 792, iap 756, race 278, booster_overflow 27, ad_goal 21. Coins out: continue 56371, decor_luxury 22125, booster_anthill 3664, booster_undo 16, lives 3.6. Gems in: iap 6349, daily_tasks 360, vip 299, achievements 211, room_done 135, album 114, race 77, fame 70, streak_milestone 70, album_complete 55, surprise_chest 43, pass_gold 38, wheel 29, pass 25, daily 20, lb_weekly 7.9, ad_chest 5.1. Gems out: continue 3677, skins 1561, joker 962, decor 525, photo 109, booster 46, lives 3.1. Boosters in: streak 93, album 22, pass_gold 20, pass 12, star_chest 6.1, surprise_chest 5.6, near_miss 5.4, wheel 5.3, fame 5.0, daily 4.0, iap 2.5, events 1.7, ad_chest 1.0, ad_goal 0.5. Boosters used: net 72, ladybug 38, anthill 32, undo 23, magnifier 23, vacuum 4.0, rainbow 2.6.

## Imba check

Flag if the median booster stock covers more than 7 days of use, or if more than half of the segment never drops below 2 continues of coins after day 3.

| Segment | stock in days of use (day 30) | coins never a constraint | flag |
|---|---|---|---|
| f2p_noads | 1.0 | 2% | ok |
| f2p_ads | 3.0 | 30% | ok |
| minnow | 1.0 | 1% | ok |
| dolphin | 0.5 | 0% | ok |
| whale | 0.3 | 0% | ok |

## Blestki (docs/10 4.2, 4.11)

Generated by `python3 -I tools/sim_economy.py` (part 3): 200 players per segment, 240 days. Duplicates use the real card rarities of `cards_bugs.json` and the pack odds of the game (55/27/12/5/1, the last card of a pack at least `min_rarity`), the album restarts every 56 days. Mastery sources: `blestki_sources` (gold frame 2, first boss win 5, museum room 10 + a common pack, weekly masterpiece 10 from level 60). From level 10 half of the players set a 1 500 Dream and save; the other half decide weekly: big chest (800, 30%) or small chest (300) when affordable.

| Target | Value | Status |
|---|---|---|
| F2P (no ads): median days to 1 500 earned blestki 140-200 | 56 | **miss** |
| F2P (ads): median days to 1 500 earned blestki 80-120 | 38 | **miss** |
| f2p_noads: a chest opener gets the small star chest at most every 14 days | 12 days per chest | **IMBA** |
| f2p_ads: a chest opener gets the small star chest at most every 14 days | 8 days per chest | **IMBA** |

| Segment | median days to 1 500 (p25-p75) | reached in 240 days | blestki / day | duplicates | gold frame | boss | rooms | masterpiece | small chests per opener | days per small chest | first small chest (median day) | Dreams bought per dreamer | median level day 240 |
|---|---|---|---|---|---|---|---|---|---|---|---|---|---|
| f2p_noads | 56 (53-63) | 100% | 25.4 | 15.81 | 1.80 | 2.07 | 5.21 | 0.11 | 20.1 | 12 | 14 | 3.44 | 1753 |
| f2p_ads | 38 (37-40) | 100% | 39.5 | 26.65 | 2.39 | 2.77 | 6.90 | 0.11 | 31.2 | 8 | 14 | 5.71 | 2317 |
| minnow | 35 (34-37) | 100% | 44.7 | 28.01 | 3.09 | 3.62 | 9.18 | 0.11 | 31.3 | 8 | 14 | 6.45 | 2965 |

Gold frames: the model gives the gold frame to 50% of finished paintings (`gold_frame_share`, the assumption of docs/10 4.2: players replay levels for 3 stars). Rooms: 15 rooms exist, so `room_done` dries up after the last room (~day 80-120); the per-day figure is the 240-day average.

Sensitivity (lower bound): gold frames only from the bot's first-try stars (s3 0.2-0.36, no replays):
- f2p_noads: median days to 1 500 63, 23.8 blestki / day (gold frame 0.13 / day)
- f2p_ads: median days to 1 500 41, 37.3 blestki / day (gold frame 0.14 / day)
- minnow: median days to 1 500 38, 41.7 blestki / day (gold frame 0.18 / day)
  If live data shows few gold frames (the bot case), apply the rule of docs/10 4.11 below.

Rule of docs/10 4.11: if the no-ads median is > 220 days raise `blestki_sources.gold_frame` to 3; if < 120 lower `room_done` to 5.
