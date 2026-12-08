# Boss levels: re-tune (8 Dec 2026)

Targets (docs/09 section 3, human-like bot of `tools/sim_players.py`, first try): without booster 30-38% (level 30: 45-55%, level 45: 35-45%), with the intended booster "Anthill" 70-80%.

## Findings

1. **All 26 bundled boss levels had `charges == par` (slack 0)** and failed `gen_levels.verify_level` (charges >= par + 1, the Dec 2026 owner rule; also `V2Tests` slack assertion). So all 26 were re-picked, not only the out-of-band ones. No non-boss level changed.
2. **Anthill in the Python sim did not mirror Swift.** `GameSession.speciesByUse` ranks the level's squad (species with a charges entry, ladybug excluded) by use in the stored solution, ties by Species index, and gives `anthill_charges` (2) charges as `ranked[k % count]`. The old `sim_economy._anthill` used `Counter.most_common` (insertion-order ties, ignored squad species the solution does not use, duplicated the top species). It differed on 103 of 500 levels (bosses 225, 250, 380, 400). Fixed: `sim_economy.anthill_ranking` + `_anthill`.
3. With one spare charge (same boards, `slack1`) most old bosses become 50-80% first try (`/tmp/boss/quick.json`), so new seeds were needed.

## Method

- Candidates per boss: 8 `slack1` + 4 `hard1` + 4 `hard2` fresh seeds (`default_seed(lid, 200+j)`), plus `slack1` on the old seed; a second round (`300+j`) for 45, 75, 100, 175, 220. Each built with `gen_levels.build_level`, verified, scored by `levels_v2.boss_score` (24 runs), top 3 re-measured with 64 runs (`levels_v2._stage2`); lowest score wins. Driver: `/tmp/boss/tune2.py`, raw results `/tmp/boss/tune2.jsonl`.
- Result stored in `tools/levels_v2.py` `BOSS_RETUNE` (merged over `tools/boss_levels.json` by `load_boss_table`, because `boss_levels.json` was outside the files I was allowed to edit). `gen_levels.build_level` / `build_all` reproduce the new boss lines. Fold the dict into `boss_levels.json` on its next regeneration.
- Columns "p1 (64)" / "Anthill (64)": tuner re-measure. "sim_economy, 24": independent bot seeds, `tools/level_winrates.json` `b_p1` / `b_ah` (standard error about 10 points at 24 runs).

## Per boss

| Boss | Before p1 / Anthill (slack 0) | Variant, seed | par / charges | p1 (64) | Anthill (64) | X-ray | p1 / Anthill (sim_economy, 24) | In band |
|---|---|---|---|---|---|---|---|---|
| 30 | 98% / 97% | hard1, 233238269 | 11 / 12 | 98% | 92% | 100% | 96% / 96% | no |
| 45 | 30% / 61% | slack1, 200356955 | 13 / 14 | 16% | 95% | 98% | 12% / 88% | no |
| 75 | 50% / 77% | slack1, 306594843 | 14 / 15 | 59% | 80% | 98% | 75% / 75% | ah |
| 100 | 36% / 64% | hard1, 332792896 | 14 / 15 | 42% | 75% | 39% | 54% / 75% | ah |
| 125 | 48% / 70% | slack1, 205990490 | 16 / 17 | 31% | 72% | 62% | 33% / 75% | p1 ah |
| 150 | 34% / 77% | hard2, 264188639 | 16 / 17 | 36% | 89% | 86% | 42% / 83% | p1  |
| 175 | 31% / 81% | slack1, 302386728 | 19 / 20 | 25% | 75% | 28% | 38% / 88% | ah |
| 200 | 36% / 78% | hard2, 263584586 | 20 / 21 | 34% | 80% | 59% | 38% / 71% | p1 ah |
| 220 | 30% / 91% | hard1, 334743179 | 21 / 22 | 31% | 95% | 47% | 67% / 100% | p1  |
| 225 | 19% / 92% | hard1, 234782474 | 16 / 17 | 39% | 64% | 67% | 42% / 50% | no |
| 250 | 42% / 73% | hard2, 263980536 | 20 / 21 | 47% | 89% | 72% | 25% / 96% | no |
| 260 | 38% / 75% | slack1, 206059552 | 16 / 17 | 28% | 66% | 45% | 25% / 54% | no |
| 275 | 30% / 72% | slack1, 205178334 | 18 / 19 | 33% | 88% | 36% | 21% / 88% | p1  |
| 300 | 9% / 73% | slack1, 209376321 | 21 / 22 | 36% | 75% | 33% | 29% / 42% | p1 ah |
| 325 | 27% / 84% | hard1, 232574365 | 19 / 20 | 38% | 81% | 39% | 17% / 83% | p1  |
| 340 | 41% / 86% | hard1, 234693156 | 17 / 18 | 42% | 84% | 61% | 38% / 88% | no |
| 350 | 17% / 81% | hard2, 263772433 | 21 / 22 | 41% | 84% | 62% | 42% / 75% | no |
| 375 | 0% / 88% | slack1, 202970225 | 20 / 21 | 27% | 67% | 33% | 38% / 71% | no |
| 380 | 38% / 80% | slack1, 203009820 | 18 / 19 | 38% | 81% | 39% | 46% / 75% | p1  |
| 400 | 55% / 86% | slack1, 210168221 | 14 / 15 | 23% | 83% | 33% | 46% / 79% | no |
| 420 | 38% / 89% | slack1, 204326583 | 19 / 20 | 33% | 70% | 94% | 29% / 58% | p1 ah |
| 425 | 36% / 66% | hard2, 266366364 | 15 / 16 | 31% | 91% | 33% | 33% / 92% | p1  |
| 450 | 31% / 78% | slack1, 205564156 | 15 / 16 | 38% | 61% | 48% | 33% / 75% | p1  |
| 460 | 45% / 69% | hard1, 234643433 | 17 / 18 | 34% | 72% | 50% | 50% / 62% | p1 ah |
| 475 | 20% / 67% | hard1, 233762215 | 15 / 16 | 38% | 78% | 39% | 33% / 79% | p1 ah |
| 500 | 42% / 88% | slack1, 203960100 | 17 / 18 | 17% | 75% | 83% | 17% / 79% | ah |

Mean p1 37%, mean Anthill 79%; p1 in band: 13 / 26, Anthill in 70-80%: 10 / 26.


## Still off target

- **30**: about 96-98% whatever the seed. With slack >= 1 and 3 free undos (levels up to 60) the bot practically cannot lose a 9-12 move level. Reaching 45-55% needs a rule change (fewer free undos on boss 30, or allow slack 0 for this tutorial boss).
- **45** (16%, Anthill 95%): below 35-45%; the second round found only easier (97%) or similar candidates. **75** (59%) too easy; **400** (23%) and **500** (17%) too hard without booster but Anthill 75-83%. 250, 340, 350, 100 at 41-47%.
- Anthill above 80% on 150, 220, 250, 275, 325, 340, 350, 400, 425; below 70% on 225, 260, 375, 450.
- Next step: another seed round (`--off 400`) for 30/45/75/250/400/500; about 3-7 min per boss on 4 cores (generation of hard variants on 300+ dominates).

## Checks

- `levels_bugs.json`: only the 26 boss lines changed (line-by-line diff against the original: changed line numbers == boss ids). Every level passes `verify_level`: solution replays clean, moves == par, charges >= par + 1 (min slack 1 over 500). Band mechanic present on every boss of 201+. Boss flags == `BOSS_LEVELS`.
- `Tests/GeneratorTests.swift`: goldens use `Generator.params(forLevel:)` with fixed seeds, not bundled levels; `params_for_level` unchanged, so no update needed.
- `web-playtest/index.html` embeds bosses 30, 45, 200, 300, 500: re-embedded from the bundle. Node replay test `/tmp/boss/replay.js` (evals the CORE block): 76 embedded levels replay clean, moves == par, charges >= par + 1, the 5 re-embedded equal the bundle. Note: other embedded levels (1-8, 11, 13-16, 301, 451) are older generations than the bundle; untouched.
- `tools/level_winrates.json`: the 26 boss rows re-measured (`sim_economy.py --measure --n 24 --ids ...`). Non-boss every-5th rows still carry `ah` from the old Anthill rule (re-measure all with `--measure` when convenient).
