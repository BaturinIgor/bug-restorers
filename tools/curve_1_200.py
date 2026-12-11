#!/usr/bin/env python3
"""Bug Restorers: brain-teaser re-tune of levels 25-200 (owner feedback, Dec 2026: "at level 36 everything is
easy, we need levels where you really have to think").

Levels 1-24 (FTUE) and 201+ (Dec 2026 curve, sim_players.tune_curve) are not touched. In 25-200 every level
gets a saw-tooth role and an aim for the human-like bot's first-try win rate (tools/sim_players.py, free undos
included), close to the genre curve (Royal Match / Candy Crush: ~95% to level 20, ~85% by 50, 70-80% later,
hard levels ~55%, "super hard" ~40%):

  role        levels                                     aim (human-like first try)        badge
  hard        every 5th that is not a 20th / boss         25: 70%, 35-60: 60%, 61+: 52%     difficulty 1 (orange)
  very hard   every 20th (40, 60, ... 180)               40: 50%, 60+: 40%                difficulty 2 (red)
  boss        30 (first boss; other bosses keep their    30: 60%                           boss
              docs/09 tuning)
  normal      26-60, except the breather after a hard    88%                               -
              level (n % 5 == 1, slack + 1)

Hard / very hard / boss 30 are "brain teasers": the deterministic max-cells greedy order must fail (or need
par + 1 moves) and the random-tie greedy bot may win at most GREEDY_MAX of its runs, while the exact solver
clears the board in par moves within the charges (gen_levels.verify_level). They use the parameter variants of
the boss tuner (levels_v2.campaign_params: slack1 = charges par + 1, hard1 = slack 1 and +2 pieces (decoys),
hard2 = slack 1 and +4 pieces); charges never drop below par + 1 (owner rule) and stars stay par / par + 1.
`params_for_level` (and so the Swift Generator port and its golden tests) is unchanged: the result lives in
tools/curve_1_200.json ({id: variant, seed, difficulty, measured rates}), read by gen_levels.build_level /
build_all. Level ids, painting fragments and order stay as they were (saved progress is unaffected).

Usage:
  python3 -I tools/curve_1_200.py --tune [--ids 25,35] [--k 240] [--n 36]   # writes tools/curve_1_200.json
  python3 -I tools/curve_1_200.py --apply      # rebuild levels 1-200 into levels_bugs.json (201+ kept verbatim)
"""
import json
import os
import random
import sys
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen_levels as G  # noqa: E402
import sim_players as S  # noqa: E402

TABLE_JSON = os.path.join(HERE, 'curve_1_200.json')
FIRST, LAST = 25, 200
GREEDY_MAX = 0.30      # random-tie greedy bot: at most this share of wins on a brain-teaser level
BOT_BASE = 710000      # bot seeds of this tuner (fresh ones, not the ones of the other tuners)


def role(lid):
    """(role, aim, difficulty badge, variants to try) of a level 25-200, or None (level not re-tuned)."""
    if lid < FIRST or lid > LAST:
        return None
    if lid == 30:
        return 'boss', 0.60, None, ('hard1', 'slack1')
    if G.is_boss_level(lid):
        return None                                    # docs/09 boss tuning (levels_v2.BOSS_RETUNE) stays
    if lid == 120:
        return None   # heart frame: no candidate of 700 made the greedy bot fail; the old very hard board stays
    if lid % 20 == 0:
        return 'very_hard', (0.50 if lid == 40 else 0.40), 2, ('hard2', 'hard1')
    if lid % 5 == 0:
        aim = 0.70 if lid == 25 else (0.60 if lid <= 60 else 0.52)
        return 'hard', aim, 1, ('hard1', 'slack1')
    if lid <= 60 and lid % 5 != 1:
        return 'normal', 0.88, None, (None,)
    return None


def load_table():
    try:
        with open(TABLE_JSON) as f:
            return {int(k): v for k, v in json.load(f).items()}
    except (OSError, ValueError):
        return {}


def save_table(t):
    with open(TABLE_JSON, 'w') as f:
        json.dump({str(k): t[k] for k in sorted(t)}, f, indent=1)
        f.write('\n')


def greedy_rate(lv, n, solver):
    return sum(S.play_greedy(lv, random.Random(BOT_BASE + lv['id'] * 977 + k), solver)[0] for k in range(n)) / n


def measure(lv, n):
    """(human-like first try, random-tie greedy win, deterministic greedy fails or loses a move)."""
    b = G.Board.from_level(lv)
    solver = G.Solver.for_board(b, [G.SP_INDEX[x] for x in lv['charges']], S.DEAD_END_NODES)
    h = sum(S.play_human(lv, random.Random(BOT_BASE * 1000 + lv['id'] * 131 + k), solver)[0] for k in range(n)) / n
    return h, greedy_rate(lv, max(8, n // 2), solver), S.order_matters(lv)


def _tune_one(args):
    lid, k, n, pids = args
    rl, aim, diff, variants = role(lid)
    teaser = rl != 'normal'
    best = None
    if not teaser:
        k = max(12, k // 4)
    for j in range(k):
        variant = variants[j % len(variants)]
        seed = G.default_seed(lid, 40 + j)          # fresh seeds (j < 40 are the ones the old tuners tried)
        try:
            lv = G.build_level(lid, seed, pids, variant=variant or 'none')
        except G.SolverAbort:
            continue
        if lv is None:
            continue
        try:
            G.verify_level(lv)
        except AssertionError:
            continue
        big, _ = S.solution_stats(lv)
        pen = 0.5 if big < G.COMBO_MIN else 0.0
        if teaser and not S.order_matters(lv):
            pen += 0.4
        if best is not None and pen >= best['score']:
            continue
        h, g, order = measure(lv, n // 3)
        if abs(h - aim) <= 0.2 and not (teaser and g > GREEDY_MAX):                     # promising: measure properly
            h, g, order = measure(lv, n)
        if teaser and g > GREEDY_MAX:
            pen += 0.3 * (g - GREEDY_MAX) / (1 - GREEDY_MAX) + 0.1
        sc = abs(h - aim) + pen
        if best is None or sc < best['score']:
            best = {'variant': variant, 'seed': seed, 'difficulty': diff, 'role': rl, 'aim': aim,
                    'human': round(h, 3), 'greedy': round(g, 3), 'greedy_det_fails': bool(order), 'score': round(sc, 3)}
        if sc <= 0.06 and j >= 4:
            break
    return lid, best


def tune(argv):
    ids = [i for i in range(FIRST, LAST + 1) if role(i)]
    if '--ids' in argv:
        ids = [int(x) for x in argv[argv.index('--ids') + 1].split(',')]
    k = int(argv[argv.index('--k') + 1]) if '--k' in argv else 240
    n = int(argv[argv.index('--n') + 1]) if '--n' in argv else 36
    pids = G.painting_ids()
    table = load_table()
    with Pool(4) as pool:
        for lid, best in pool.imap_unordered(_tune_one, [(i, k, n, pids) for i in ids]):
            if best:
                table[lid] = best
                save_table(table)
            print(lid, best, flush=True)


def apply():
    """Levels 1-200 rebuilt (table entries win over stored / boss seeds), 201+ kept verbatim."""
    with open(G.OUT_JSON) as f:
        old = json.load(f)
    seeds = G.load_seeds()
    new = G.build_all(seeds, n=LAST)
    for lv in new:
        assert lv['id'] == old[lv['id'] - 1]['id']
    levels = new + old[LAST:]
    G.write_levels(levels)
    print('wrote %d levels (1-%d rebuilt and verified)' % (len(levels), LAST))


if __name__ == '__main__':
    if '--tune' in sys.argv:
        tune(sys.argv[1:])
    elif '--apply' in sys.argv:
        apply()
    else:
        print(__doc__)
