# Difficulty curve, levels 1-200 (re-tune 11 Dec 2026)

Owner feedback (level 36): "everything is easy so far; we need levels where you really have to think."

**Method.** The bot models are in `tools/sim_players.py`. *Human-like* is the smart one-step-lookahead bot with 15% slips. It uses the free undos the UI offers on a dead end (3 per level up to 60, then 1), and its result is the "first-try win". *Greedy* always plays the move that eats the most cells, with random tie-breaks. The *optimal* solver always wins in par. The tables below use 36 runs per level, measured with bot seeds that differ from the tuner's seeds. One level's rate has a standard error of about 8 points. **Slack** = charges − par, i.e. spare moves. **Groups** = same-colour connected pieces. **Greedy fails** = the deterministic max-cells order fails or needs par + 1. A 201–1000 sample (every 7th level, 8 runs) showed 54–78% per 100 levels; those levels already follow the Dec 2026 curve and are unchanged.

## Genre benchmark

Royal Match / Candy Crush-style curve, from public level-design write-ups ([Gamigion: Royal Match level design](https://www.gamigion.com/royal-match-level-design-insights/), [Gamigion: match-3 principles](https://www.gamigion.com/match-3-level-design-principles/), [Royal Match analysis](https://medium.com/@ekinmelissezer/game-analysis-for-royal-match-and-toon-blast-9c4bff8ef48b)):
- first-try win about 95% through level 20, about 85% by level 50, 70–80% later;
- a saw-tooth pattern with a hard level every 5–10 levels and a "super hard" one every 10–20 levels (about 40–50% first try);
- a new element every 20–30 levels.

**Before.** Levels 21–40 were at 96–100%, so the curve was flat right where the owner is playing. The hard levels 25, 35 and 40 and the first boss 30 were won 97–100% of the time, and the random-tie greedy bot beat many orange and red levels (50, 70, 105, 110, 140 …). Those levels were harder only on paper (1 spare charge); a greedy player still cleared them.

## What changed

- Levels 25–200, in `tools/curve_1_200.py` → `tools/curve_1_200.json` (49 levels):
  - **Hard (orange, difficulty 1)**: every 5th level that is not a 20th. 21 levels, aim 60% (35–60) / 52% (61+); level 25 is the gentle first one.
  - **Very hard (red, difficulty 2)**: every 20th level. 6 levels, aim 50% (level 40) / 40%.
  - **First boss, level 30**: aim 60%.
  - **Normal levels 26–60** (except the breather after a hard level): re-seeded to aim 88% instead of 97–100%.
- **Brain-teaser rule** for hard, very hard and boss 30: the deterministic greedy order must fail, the random-tie greedy bot may win at most 30% of runs, and the exact solver still clears the board in par moves within the charges (`verify_level`).
- **Levers**: board variants from the boss tuner. `slack1`: charges = par + 1. `hard1` / `hard2`: slack 1 plus 2 / 4 extra decoy pieces, which touch same-colour pieces so the move order matters. Plus the choice of seed.
- **Unchanged**:
  - levels 1–24, other bosses and 201–1000 (byte-identical JSON lines);
  - level ids, paintings and fragments;
  - stars (3 at par, 2 at par + 1);
  - the owner rule that charges are always ≥ par + 1;
  - `params_for_level` and the Swift generator, so the golden tests still hold.
- **Level 120** (heart frame) keeps its old very hard board: none of 700 candidates made the greedy bot fail.
- **Difficulty badges** come from the JSON `difficulty` field (the start popup and the home card already show hard/very hard), so the new hard levels are labelled automatically.

## Before / after per 10 levels

### Before
| Levels | size | colours | groups | par | slack | hard/super/boss | human-like first try | 3 stars | no-undo | greedy | random | greedy fails/loses move |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1-10 | 6 | 3.2 | 3.8 | 3.9 | 3.0 | 0/0/0 | 100% | 86% | 100% | 100% | 100% | 0/10 |
| 11-20 | 7 | 3.8 | 6.2 | 7.3 | 2.7 | 1/1/0 | 100% | 68% | 77% | 100% | 16% | 3/10 |
| 21-30 | 7 | 4.2 | 5.5 | 7.2 | 2.9 | 1/0/1 | 99% | 74% | 83% | 94% | 0% | 0/10 |
| 31-40 | 8 | 4.3 | 6.0 | 8.6 | 2.0 | 1/1/0 | 96% | 40% | 53% | 39% | 0% | 10/10 |
| 41-50 | 8 | 4.5 | 6.2 | 10.9 | 2.0 | 1/0/1 | 84% | 16% | 43% | 70% | 0% | 9/10 |
| 51-60 | 8 | 4.7 | 5.8 | 9.9 | 2.0 | 1/1/0 | 86% | 10% | 41% | 91% | 0% | 9/10 |
| 61-70 | 8 | 4.2 | 5.0 | 10.2 | 2.0 | 2/0/0 | 79% | 11% | 58% | 90% | 0% | 8/10 |
| 71-80 | 8 | 4.7 | 7.1 | 11.2 | 2.0 | 0/1/1 | 81% | 16% | 59% | 90% | 1% | 8/10 |
| 81-90 | 9 | 5.0 | 8.0 | 12.6 | 2.0 | 2/0/0 | 81% | 5% | 56% | 88% | 0% | 10/10 |
| 91-100 | 9 | 5.1 | 7.6 | 14.0 | 2.0 | 1/0/1 | 75% | 19% | 52% | 89% | 0% | 10/10 |
| 101-110 | 9 | 5.0 | 8.0 | 13.0 | 1.2 | 2/0/0 | 69% | 13% | 39% | 80% | 0% | 8/10 |
| 111-120 | 9 | 4.9 | 8.4 | 14.4 | 1.2 | 1/1/0 | 72% | 21% | 45% | 86% | 0% | 7/10 |
| 121-130 | 9 | 5.2 | 7.5 | 13.9 | 1.2 | 1/0/1 | 69% | 16% | 44% | 79% | 0% | 8/10 |
| 131-140 | 9 | 5.6 | 8.3 | 14.4 | 1.2 | 1/1/0 | 75% | 18% | 45% | 91% | 0% | 6/10 |
| 141-150 | 10 | 5.5 | 9.8 | 15.4 | 1.2 | 1/0/1 | 66% | 25% | 36% | 64% | 0% | 8/10 |
| 151-160 | 10 | 5.8 | 10.1 | 15.8 | 1.2 | 1/1/0 | 72% | 7% | 42% | 79% | 0% | 9/10 |
| 161-170 | 10 | 5.4 | 10.2 | 16.2 | 1.2 | 2/0/0 | 71% | 15% | 45% | 65% | 0% | 10/10 |
| 171-180 | 10 | 5.4 | 10.3 | 15.7 | 1.2 | 0/1/1 | 67% | 9% | 42% | 73% | 0% | 10/10 |
| 181-190 | 10 | 5.3 | 10.8 | 16.6 | 1.2 | 2/0/0 | 71% | 22% | 42% | 57% | 0% | 8/10 |
| 191-200 | 10 | 5.6 | 11.2 | 16.4 | 1.2 | 1/0/1 | 74% | 12% | 47% | 76% | 0% | 10/10 |
| Role (25-200) | levels | slack | human-like first try | 3 stars | greedy | greedy fails/loses move | range |
|---|---|---|---|---|---|---|---|
| normal 25-60 | 28 | 2.4 | 94% | 27% | 78% | 22/28 | 78%-100% |
| normal 61-200 | 112 | 1.5 | 77% | 16% | 79% | 98/112 | 44%-97% |
| hard (orange) | 21 | 1.0 | 70% | 14% | 70% | 17/21 | 44%-97% |
| very hard (red) | 7 | 1.0 | 60% | 29% | 77% | 5/7 | 25%-100% |
| boss | 8 | 1.0 | 46% | 18% | 73% | 6/8 | 17%-97% |

### After
| Levels | size | colours | groups | par | slack | hard/super/boss | human-like first try | 3 stars | no-undo | greedy | random | greedy fails/loses move |
|---|---|---|---|---|---|---|---|---|---|---|---|---|
| 1-10 | 6 | 3.2 | 3.8 | 3.9 | 3.0 | 0/0/0 | 100% | 86% | 100% | 100% | 100% | 0/10 |
| 11-20 | 7 | 3.8 | 6.2 | 7.3 | 2.7 | 1/1/0 | 100% | 68% | 77% | 100% | 16% | 3/10 |
| 21-30 | 7 | 3.9 | 4.8 | 7.3 | 2.8 | 1/0/1 | 96% | 63% | 76% | 86% | 0% | 2/10 |
| 31-40 | 8 | 4.3 | 6.7 | 9.1 | 2.0 | 1/1/0 | 86% | 37% | 49% | 50% | 0% | 7/10 |
| 41-50 | 8 | 4.7 | 6.9 | 11.4 | 2.0 | 1/0/1 | 84% | 22% | 49% | 79% | 0% | 6/10 |
| 51-60 | 8 | 4.9 | 7.0 | 11.4 | 2.0 | 1/1/0 | 81% | 26% | 43% | 56% | 0% | 6/10 |
| 61-70 | 8 | 4.2 | 5.2 | 10.3 | 2.0 | 2/0/0 | 81% | 13% | 58% | 78% | 0% | 9/10 |
| 71-80 | 8 | 4.9 | 7.2 | 11.8 | 2.0 | 0/1/1 | 80% | 14% | 59% | 80% | 1% | 9/10 |
| 81-90 | 9 | 5.0 | 8.4 | 12.9 | 2.0 | 2/0/0 | 75% | 8% | 50% | 73% | 0% | 10/10 |
| 91-100 | 9 | 5.1 | 7.7 | 13.9 | 2.0 | 1/0/1 | 74% | 20% | 50% | 79% | 0% | 10/10 |
| 101-110 | 9 | 5.0 | 8.3 | 13.4 | 1.2 | 2/0/0 | 72% | 14% | 42% | 64% | 0% | 8/10 |
| 111-120 | 9 | 4.9 | 8.1 | 14.0 | 1.2 | 1/1/0 | 72% | 20% | 44% | 76% | 0% | 7/10 |
| 121-130 | 9 | 5.3 | 7.8 | 13.9 | 1.2 | 1/0/1 | 69% | 16% | 42% | 73% | 0% | 8/10 |
| 131-140 | 9 | 5.5 | 8.6 | 15.0 | 1.2 | 1/1/0 | 69% | 18% | 42% | 71% | 0% | 7/10 |
| 141-150 | 10 | 5.5 | 10.0 | 15.6 | 1.2 | 1/0/1 | 68% | 25% | 37% | 62% | 0% | 8/10 |
| 151-160 | 10 | 5.8 | 10.4 | 15.7 | 1.2 | 1/1/0 | 68% | 1% | 41% | 61% | 0% | 10/10 |
| 161-170 | 10 | 5.7 | 11.0 | 17.0 | 1.2 | 2/0/0 | 71% | 20% | 45% | 55% | 0% | 10/10 |
| 171-180 | 10 | 5.4 | 10.9 | 16.4 | 1.2 | 0/1/1 | 64% | 10% | 41% | 70% | 0% | 10/10 |
| 181-190 | 10 | 5.4 | 10.6 | 16.8 | 1.2 | 2/0/0 | 69% | 25% | 41% | 60% | 0% | 8/10 |
| 191-200 | 10 | 5.7 | 11.3 | 16.5 | 1.2 | 1/0/1 | 74% | 12% | 46% | 71% | 0% | 10/10 |
| Role (25-200) | levels | slack | human-like first try | 3 stars | greedy | greedy fails/loses move | range |
|---|---|---|---|---|---|---|---|
| normal 25-60 | 28 | 2.4 | 93% | 36% | 80% | 13/28 | 78%-100% |
| normal 61-200 | 112 | 1.5 | 77% | 16% | 79% | 98/112 | 44%-97% |
| hard (orange) | 21 | 1.0 | 62% | 18% | 12% | 21/21 | 39%-97% |
| very hard (red) | 7 | 1.0 | 38% | 13% | 20% | 6/7 | 22%-61% |
| boss | 8 | 1.0 | 44% | 9% | 70% | 7/8 | 17%-86% |

**Hard / very hard / boss levels after the change.** Each entry is level: human-like % / greedy %.
25: 97/42 · 30: 86/17 · 35: 50/0 · 40: 61/0 · 45: 17/0 · 50: 61/0 · 55: 67/0 · 60: 22/0 · 65: 64/0 · 70: 58/33 · 75: 53/100 · 80: 36/0 · 85: 47/0 · 90: 39/33 · 95: 56/0 · 100: 33/92 · 105: 72/39 · 110: 83/0 · 115: 72/0 · 120: 25/100 · 125: 36/86 · 130: 50/6 · 135: 61/0 · 140: 33/0 · 145: 64/0 · 150: 39/100 · 155: 53/11 · 160: 42/11 · 165: 67/19 · 170: 64/0 · 175: 28/75 · 180: 47/31 · 185: 64/11 · 190: 61/19 · 195: 58/42 · 200: 64/92

The bosses 75, 100, 120, 125, 150, 175 and 200 still let the greedy bot win. They come from the docs/09 boss tuning, are hard for the human-like bot, and were left as they were.

## Levels 201-1000 (sample, unchanged)

| Levels (sampled every 7th) | n | size | colours | groups | par | slack | hard+ share | human-like | greedy |
|---|---|---|---|---|---|---|---|---|---|
| 201-300 | 15 | 10 | 5.5 | 9.9 | 15.9 | 2.9 | 20% | 78% | 96% |
| 301-400 | 14 | 10 | 5.4 | 10.3 | 16.1 | 2.0 | 21% | 74% | 79% |
| 401-500 | 14 | 10 | 5.5 | 8.4 | 15.0 | 1.9 | 21% | 54% | 88% |
| 501-600 | 15 | 10 | 5.6 | 10.1 | 15.9 | 1.9 | 20% | 62% | 88% |
| 601-700 | 14 | 10 | 5.3 | 7.7 | 14.7 | 2.0 | 14% | 63% | 81% |
| 701-800 | 14 | 10 | 5.2 | 8.7 | 15.7 | 1.9 | 21% | 54% | 90% |
| 801-900 | 14 | 10 | 5.6 | 8.4 | 15.9 | 1.9 | 21% | 62% | 89% |
| 901-1000 | 15 | 10 | 5.5 | 10.1 | 16.7 | 1.9 | 20% | 59% | 79% |

## Risks / notes

- **Bot proxy only.** The 3 free dead-end undos up to level 60 make even tight boards forgiving. If real players still find 31–60 easy, the next step is `free_undos` (3 → 2 from level 31). That is a design change, not a level change.
- **Stale rates.** `tools/level_winrates.json` (sim_economy input) still holds the old rates for the 49 re-tuned levels. Re-run `python3 -I tools/sim_economy.py --measure` before the next economy pass.
- **Old level 30 entry.** `levels_v2.BOSS_RETUNE[30]` is overridden by `curve_1_200.json`. `gen_levels.build_level` gives the curve table priority whenever its seed is used.
- **Rebuild.** `python3 -I tools/curve_1_200.py --apply` rebuilds 1–200 and keeps 201+ verbatim. The full `gen_levels.py` rebuild reads the same table.
