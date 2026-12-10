#!/usr/bin/env python3
"""Bug Restorers: level changes of docs/09 (boss levels) and docs/10 section 2.7 (levels 1-20).

Used by tools/gen_levels.py (build_level / build_all / verify_level) and by the tuners:

  python3 -I tools/gen_levels.py --tune --boss [--k 12] [--n 32] [--ids 45,500]   # 26 boss levels
  python3 -I tools/gen_levels.py --tune --onboarding [--ids 4,13]                 # levels 1-20 (doc 10 2.7)
  python3 -I tools/levels_v2.py --check                                           # constraints + boss table

Boss levels (09 section 3): 30, 45, every 25th from 75, every 40th from 220 that is not a 25th (26 levels).
Each boss has an entry in tools/boss_levels.json: {"variant": v, "seed": s, measured p1/ah/xr/un}
  as_is   the band's parameters with the given seed (the stored seed = the level as it was)
  slack1  the band's parameters with slack 1 (charges = par + 1)
  hard1   slack 1 and +2 pieces (for the low bosses, where the band alone is too easy)
  hard2   slack 1 and +4 pieces
  strip / slack0 (slack 0, doc 09 section 3 rule 2) are still understood by build_level, but the tuner no
  longer proposes them: every bundled level keeps charges >= par + 1 (owner decision, Dec 2026; the boss
  difficulty comes from the seed choice instead). Targets (human-like bot, tools/sim_players.py): first try
  30-38% (level 30: 45-55%, level 45: 35-45%), with Anthill 70-80% (reject < 55%).
The JSON entry of a boss level gets "boss": true. Non-boss levels are byte-identical.

Levels 1-20 (10 section 2.7): 1-8 are built by `onboarding_pending` (own layouts, the guest caterpillar blob,
full ant rows), 11 / 13-16 use `campaign_params` overrides and a seed search with constraint checks.
Levels 9, 10, 12, 17-20 keep their seeds (they already meet the constraints).
"""
import json
import os
import random
import sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import gen_levels as G  # noqa: E402

BOSS_JSON = os.path.join(HERE, 'boss_levels.json')
BOSS_CFG = {'fixed': [30, 45], 'every': 25, 'from': 75, 'extra_every': 40, 'extra_from': 220}


def boss_levels(upto=G.LEVEL_COUNT, cfg=BOSS_CFG):
    s = set(cfg['fixed'])
    s |= set(range(cfg['from'], upto + 1, cfg['every']))
    s |= set(range(cfg['extra_from'], upto + 1, cfg['extra_every']))
    return sorted(x for x in s if x <= upto)


BOSS_LEVELS = boss_levels()


def is_boss(lid):
    return lid in BOSS_LEVELS


def load_boss_table():
    try:
        with open(BOSS_JSON) as f:
            t = {int(k): v for k, v in json.load(f).items()}
    except (OSError, ValueError):
        t = {}
    t.update({k: dict(v) for k, v in BOSS_RETUNE.items()})
    return t


# Boss re-tune of 8 Dec 2026 (reports/boss_tuning.md). tools/boss_levels.json still holds the old slack-0 / strip
# entries, which fail verify_level (charges >= par + 1); these entries win over it (save_boss_table folds them
# in, after which this dict can be emptied). p1 / ah / xr / un: human-like bot, 64 runs (levels_v2._stage2),
# Anthill as Swift GameSession.speciesByUse (sim_economy._anthill).
BOSS_RETUNE = {
    30: {'variant': 'hard1', 'seed': 233238269, 'p1': 0.984, 'ah': 0.922, 'xr': 1.0, 'un': 0.984},
    45: {'variant': 'slack1', 'seed': 200356955, 'p1': 0.156, 'ah': 0.953, 'xr': 0.984, 'un': 0.156},
    75: {'variant': 'slack1', 'seed': 306594843, 'p1': 0.594, 'ah': 0.797, 'xr': 0.984, 'un': 0.688},
    100: {'variant': 'hard1', 'seed': 332792896, 'p1': 0.422, 'ah': 0.75, 'xr': 0.391, 'un': 0.5},
    125: {'variant': 'slack1', 'seed': 205990490, 'p1': 0.312, 'ah': 0.719, 'xr': 0.625, 'un': 0.406},
    150: {'variant': 'hard2', 'seed': 264188639, 'p1': 0.359, 'ah': 0.891, 'xr': 0.859, 'un': 0.5},
    175: {'variant': 'slack1', 'seed': 302386728, 'p1': 0.25, 'ah': 0.75, 'xr': 0.281, 'un': 0.375},
    200: {'variant': 'hard2', 'seed': 263584586, 'p1': 0.344, 'ah': 0.797, 'xr': 0.594, 'un': 0.688},
    220: {'variant': 'hard1', 'seed': 334743179, 'p1': 0.312, 'ah': 0.953, 'xr': 0.469, 'un': 0.5},
    225: {'variant': 'hard1', 'seed': 234782474, 'p1': 0.391, 'ah': 0.641, 'xr': 0.672, 'un': 0.688},
    250: {'variant': 'hard2', 'seed': 263980536, 'p1': 0.469, 'ah': 0.891, 'xr': 0.719, 'un': 0.594},
    260: {'variant': 'slack1', 'seed': 206059552, 'p1': 0.281, 'ah': 0.656, 'xr': 0.453, 'un': 0.484},
    275: {'variant': 'slack1', 'seed': 205178334, 'p1': 0.328, 'ah': 0.875, 'xr': 0.359, 'un': 0.5},
    300: {'variant': 'slack1', 'seed': 209376321, 'p1': 0.359, 'ah': 0.75, 'xr': 0.328, 'un': 0.391},
    325: {'variant': 'hard1', 'seed': 232574365, 'p1': 0.375, 'ah': 0.812, 'xr': 0.391, 'un': 0.531},
    340: {'variant': 'hard1', 'seed': 234693156, 'p1': 0.422, 'ah': 0.844, 'xr': 0.609, 'un': 0.719},
    350: {'variant': 'hard2', 'seed': 263772433, 'p1': 0.406, 'ah': 0.844, 'xr': 0.625, 'un': 0.406},
    375: {'variant': 'slack1', 'seed': 202970225, 'p1': 0.266, 'ah': 0.672, 'xr': 0.328, 'un': 0.562},
    380: {'variant': 'slack1', 'seed': 203009820, 'p1': 0.375, 'ah': 0.812, 'xr': 0.391, 'un': 0.578},
    400: {'variant': 'slack1', 'seed': 210168221, 'p1': 0.234, 'ah': 0.828, 'xr': 0.328, 'un': 0.516},
    420: {'variant': 'slack1', 'seed': 204326583, 'p1': 0.328, 'ah': 0.703, 'xr': 0.938, 'un': 0.406},
    425: {'variant': 'hard2', 'seed': 266366364, 'p1': 0.312, 'ah': 0.906, 'xr': 0.328, 'un': 0.359},
    450: {'variant': 'slack1', 'seed': 205564156, 'p1': 0.375, 'ah': 0.609, 'xr': 0.484, 'un': 0.422},
    460: {'variant': 'hard1', 'seed': 234643433, 'p1': 0.344, 'ah': 0.719, 'xr': 0.5, 'un': 0.484},
    475: {'variant': 'hard1', 'seed': 233762215, 'p1': 0.375, 'ah': 0.781, 'xr': 0.391, 'un': 0.547},
    500: {'variant': 'slack1', 'seed': 203960100, 'p1': 0.172, 'ah': 0.75, 'xr': 0.828, 'un': 0.203},
}


def save_boss_table(t):
    with open(BOSS_JSON, 'w') as f:
        json.dump({str(k): t[k] for k in sorted(t)}, f, indent=1)
        f.write('\n')


# ---------------------------------------------------------------------------
# parameters
# ---------------------------------------------------------------------------
ONBOARDING_CUSTOM = range(1, 9)            # built by onboarding_pending
ONBOARDING_SEARCH = (11, 13, 14, 15, 16)   # generator + overrides + constraint search
ONBOARDING_CHANGED = tuple(ONBOARDING_CUSTOM) + ONBOARDING_SEARCH


def campaign_params(lid, variant=None):
    """params_for_level + doc 10 overrides (levels 13-16) + boss slack 0. params_for_level itself is unchanged,
    so the Swift port (Generator.params(forLevel:)) and its golden tests stay valid."""
    # boss levels 201-500 keep the parameters of the 500-level build (their seeds / variants are tuned for them)
    p = G.params_legacy(lid) if (is_boss(lid) and lid <= G.LEGACY_LEVEL_COUNT) else G.params_for_level(lid)
    if lid == 13:   # first "hard restoration": difficulty 1, +2 pieces, slack 1
        p['difficulty'] = 1
        p['piecesMin'] += 2
        p['piecesMax'] += 2
        p['slack'] = 1
    elif lid == 14:  # easy after the hard one: slack 3 + 1
        p['slack'] = 4
    elif lid == 15:  # normal (the saw-tooth hard level moved to 13)
        base = G.params_for_level(14)
        p['difficulty'] = 0
        p['piecesMin'], p['piecesMax'] = base['piecesMin'], base['piecesMax']
        p['slack'] = 3
    elif lid == 16:  # normal, not "after a hard level"
        p['slack'] = 3
    if variant == 'slack0':
        p['slack'] = 0
    elif variant == 'slack1':
        p['slack'] = 1
    elif variant in ('hard1', 'hard2'):
        extra = 2 if variant == 'hard1' else 4
        p['slack'] = 1
        p['piecesMin'] += extra
        p['piecesMax'] += extra
    return p


# ---------------------------------------------------------------------------
# levels 1-8: own layouts
# ---------------------------------------------------------------------------
TUTORIAL_ROWS = {1: [(1, 0), (3, 1), (5, 2)],
                 2: [(0, 1), (2, 2), (4, 3)],
                 # two pieces of different colours side by side (rows 1 and 2 touch), then row 4
                 3: [(1, 2), (2, 0), (4, 1)]}


def _blob(rng, b, size, rows):
    """4-connected caterpillar blob of `size` cells inside `rows` (free cells only)."""
    w = b.w
    free = [r * w + c for r in rows for c in range(w) if b.grime[r * w + c] < 0]
    for _ in range(200):
        start = free[rng.int(len(free))]
        cells = [start]
        seen = {start}
        guard = 0
        while len(cells) < size and guard < 400:
            guard += 1
            a = cells[rng.int(len(cells))]
            dr, dc = G.BFS_DIRS[rng.int(4)]
            r, c = divmod(a, w)
            nr, nc = r + dr, c + dc
            j = nr * w + nc
            if nr in rows and 0 <= nc < w and j not in seen and b.grime[j] < 0:
                seen.add(j)
                cells.append(j)
        if len(cells) == size:
            return cells
    return None


def _colour_ok(b, cells, col):
    return G._group_size_with(b, cells, col) == len(cells)


def _put(b, cells, col):
    for i in cells:
        b.grime[i] = col
        b.layers[i] = 1


def onboarding_pending(lid, seed):
    """Pending level (board + slack rolls) for levels 1-8, or None when this seed does not fit."""
    rng = G.SplitMix64(seed)
    w = h = 6
    b = G.Board(w, h)
    pieces = 0
    if lid <= 3:
        for r, col in TUTORIAL_ROWS[lid]:
            _put(b, [r * w + c for c in range(w)], col)
            pieces += 1
    elif lid == 4:
        # guest blob 12-13 cells in rows 0-2, then 3 ant runs in rows 3-5: 26-30 cells, par 4
        size = 12 + rng.int(2)
        blob = _blob(rng, b, size, range(0, 3))
        if blob is None:
            return None
        bc = rng.int(4)
        _put(b, blob, bc)
        total = size
        target = 26 + rng.int(5)
        prev = bc
        for k, r in enumerate((3, 4, 5)):
            left = target - total
            L = min(6, max(4, left - 4 * (2 - k))) if k < 2 else left
            if not 4 <= L <= 6:
                return None
            c0 = rng.int(w - L + 1)
            cols = [x for x in range(4) if x != prev]
            col = cols[rng.int(len(cols))]
            cells = [r * w + c0 + c for c in range(L)]
            if not _colour_ok(b, cells, col):
                return None
            _put(b, cells, col)
            prev = col
            total += L
            pieces += 1
        pieces += 1
    else:
        # 5-8: guest blob 10-12, one full ant row (6), 1-2 more ant runs; 20-26 cells
        size = 10 + rng.int(3)
        top = rng.int(2) == 0
        blob = _blob(rng, b, size, range(0, 3) if top else range(3, 6))
        if blob is None:
            return None
        _put(b, blob, rng.int(4))
        rows = [r for r in range(6) if all(b.grime[r * w + c] < 0 for c in range(w))]
        if not rows:
            return None
        r = rows[rng.int(len(rows))]
        full = [r * w + c for c in range(w)]
        for _ in range(8):
            col = rng.int(4)
            if _colour_ok(b, full, col):
                break
        else:
            return None
        _put(b, full, col)
        total = size + 6
        pieces = 2
        target = 20 + rng.int(7)
        tries = 0
        while total < target and tries < 300:
            tries += 1
            L = min(2 + rng.int(4), max(2, target - total))
            rr = rng.int(h)
            c0 = rng.int(w - L + 1)
            cells = [rr * w + c0 + c for c in range(L)]
            if any(b.grime[i] >= 0 for i in cells):
                continue
            col = rng.int(4)
            if not _colour_ok(b, cells, col):
                continue
            _put(b, cells, col)
            total += L
            pieces += 1
        if not 20 <= total <= 26:
            return None
    slack = 3
    rolls = [rng.int(1 << 16) for _ in range(slack)]
    filled = sum(1 for g in b.grime if g >= 0)
    return {'board': b, 'interesting': True, 'pieces': pieces, 'slack_rolls': rolls,
            'density': round(filled / (w * h), 3)}


def generate_onboarding(lid, seed):
    p = campaign_params(lid)
    if lid <= 3:
        p['guest'] = None
    pend = onboarding_pending(lid, seed)
    if pend is None:
        return None
    res = G._finish(p, pend)
    return None if res is None else res[0]


def generate_campaign(lid, seed, variant=None):
    """The generated level dict (as G.generate) for a campaign level with the v2 rules."""
    if lid in ONBOARDING_CUSTOM:
        return generate_onboarding(lid, seed)
    return G.generate(campaign_params(lid, variant), seed)


def strip_slack(lv):
    """Charges = species of the optimal solution (slack 0, the guest keeps its own count)."""
    cnt = Counter(G.SPECIES[m[0]] for m in lv['solution'])
    lv = dict(lv)
    lv['charges'] = {s: cnt[s] for s in lv['charges'] if cnt[s] > 0}
    return lv


# ---------------------------------------------------------------------------
# constraints of doc 10 section 2.7
# ---------------------------------------------------------------------------
def _moves(lv):
    b = G.Board.from_level(lv)
    out = []
    for sp, r, c in lv['solution']:
        e = G.cells_to_eat(b, G.SPECIES[sp], r, c)
        out.append((G.SPECIES[sp], len(e)))
        G.apply_cells(b, e)
    return out


def _runs(lv, horizontal=True):
    """Longest single-colour straight run (rows or columns)."""
    w, h, g = lv['width'], lv['height'], lv['grime']
    best = 0
    outer, inner = (h, w) if horizontal else (w, h)
    for a in range(outer):
        run, prev = 0, None
        for k in range(inner):
            i = a * w + k if horizontal else k * w + a
            col = g[i]
            if col >= 0 and col == prev:
                run += 1
            elif col >= 0:
                run = 1
            else:
                run = 0
            prev = col if col >= 0 else None
            best = max(best, run)
    return best


def constraint_problems(lv):
    """List of violated doc-10 constraints for levels 1-20 (empty = ok)."""
    import sim_players as S
    lid = lv['id']
    cells = sum(1 for x in lv['grime'] if x >= 0)
    par = lv['par']
    mv = _moves(lv)
    out = []
    if lid <= 3:
        if (lv['width'], lv['height']) != (6, 6) or set(lv['charges']) != {'ant'}:
            out.append('6x6 ant only')
        if cells != 18 or par != 3 or sum(lv['charges'].values()) != 6:
            out.append('18 cells, par 3, slack 3')
        if sorted(n for _, n in mv) != [6, 6, 6]:
            out.append('three rows of 6')
    elif lid == 4:
        guest = [n for s, n in mv if s == 'caterpillar']
        if guest != [12] and guest != [13]:
            out.append('guest blob 12-13')
        if not 26 <= cells <= 30 or par != 4:
            out.append('26-30 cells, par 4')
    elif lid <= 8:
        if par > 5 or not 20 <= cells <= 26:
            out.append('par <= 5, 20-26 cells')
        if not any(s == 'ant' and n >= 6 for s, n in mv):
            out.append('ant row >= 6')
    elif lid == 11:
        if par > 6:
            out.append('par <= 6')
        if _runs(lv, horizontal=False) < 5:
            out.append('column >= 5')
        if S.order_matters(lv):
            out.append('no order trap')
    elif lid == 13:
        if lv['difficulty'] != 1 or par not in (7, 8):
            out.append('hard, par 7-8')
        if not S.order_matters(lv):
            out.append('order trap')
    elif lid == 14:
        if par > 6 or sum(lv['charges'].values()) - par < 4:
            out.append('par <= 6, slack 4')
    elif lid == 15:
        if lv['difficulty'] != 0 or par > 8:
            out.append('normal, par <= 8')
    elif lid == 16:
        if lv['difficulty'] != 0:
            out.append('normal')
    elif 17 <= lid <= 19:
        if par > 8:
            out.append('par <= 8')
    elif lid == 20:
        if lv['difficulty'] != 2:
            out.append('very hard label')
    if 4 <= lid <= 20 and not any(s == 'caterpillar' and n >= G.COMBO_MIN for s, n in mv):
        out.append('guest combo >= 10')
    return out


# ---------------------------------------------------------------------------
# bot measurement (sim_economy's human-like loop: p1, Anthill, X-ray, +1 undo)
# ---------------------------------------------------------------------------
def measure(lv, n, seed, pre=True):
    import sim_economy as E
    return E._measure_variant(lv, n, seed, full=False, pre=pre)


def boss_band(lid):
    if lid == 30:
        return 0.45, 0.55
    if lid == 45:
        return 0.35, 0.45
    return 0.30, 0.38


def _dist(x, lo, hi):
    return 0.0 if lo <= x <= hi else min(abs(x - lo), abs(x - hi))


def boss_score(lid, r, lv):
    lo, hi = boss_band(lid)
    s = 2 * _dist(r['p1'], lo, hi) + _dist(r['ah'], 0.70, 0.80)
    if r['ah'] < 0.55:
        s += 1.0                      # the booster must help
    if r['xr'] < 0.45:
        s += 0.2 * (0.45 - r['xr']) / 0.45
    if r['ah'] < r['p1'] + 0.2:
        s += 0.3
    fk = None
    ms = G.mechanics_for_level(lid)
    if ms:
        fk = G.MECH_PARAM[ms[0][0]]
        if fk not in lv:
            s += 0.4                  # the band's mechanic must be on the board
    return s


def boss_candidate(args):
    lid, variant, seed, n = args
    pids = G.painting_ids()
    lv = G.build_level(lid, seed, pids, variant=variant)
    if lv is None:
        return None
    try:
        G.verify_level(lv)
    except AssertionError:
        return None
    r = measure(lv, n, lid * 31 + 7)
    return lid, variant, seed, boss_score(lid, r, lv), r


def tune_bosses(argv):
    from multiprocessing import Pool
    k = _arg(argv, '--k', 12)
    n = _arg(argv, '--n', 32)
    off = _arg(argv, '--off', 50)       # seed offset: a second round (--off 100) tries new seeds
    ids = BOSS_LEVELS
    if '--ids' in argv:
        ids = [int(x) for x in argv[argv.index('--ids') + 1].split(',')]
    seeds = G.load_seeds()
    table = load_boss_table()
    jobs = []
    for lid in ids:
        base = seeds.get(lid, G.default_seed(lid))
        jobs.append((lid, 'as_is', base, n))
        jobs.append((lid, 'slack1', base, n))
        if lid in table:                 # the current choice competes again (stage 2 re-measures it)
            jobs.append((lid, table[lid]['variant'], table[lid]['seed'], n))
        for j in range(k):
            jobs.append((lid, 'slack1', G.default_seed(lid, off + j), n))
        for j in range(k // 2 if (lid < 200 or off > 50) else 0):
            jobs.append((lid, 'hard1', G.default_seed(lid, off + 30 + j), n))
        if lid < 250 and off > 50:
            for j in range(k // 3):
                jobs.append((lid, 'hard2', G.default_seed(lid, off + 60 + j), n))
    jobs.sort(key=lambda a: -a[0])
    with Pool(4) as pool:
        res = [r for r in pool.imap_unordered(boss_candidate, jobs) if r]
    by = {}
    for r in res:
        by.setdefault(r[0], []).append(r)
    # stage 2: the 3 best of each level again with 2n fresh runs
    jobs2 = []
    for lid, rs in by.items():
        rs.sort(key=lambda t: t[3])
        for t in rs[:3]:
            jobs2.append((lid, t[1], t[2], 2 * n))
    with Pool(4) as pool:
        res2 = [r for r in pool.imap_unordered(_stage2, jobs2) if r]
    best = {}
    for lid, variant, seed, score, r in res2:
        if lid not in best or score < best[lid][3]:
            best[lid] = (lid, variant, seed, score, r)
    for lid in sorted(best):
        _, variant, seed, score, r = best[lid]
        table[lid] = {'variant': variant, 'seed': seed,
                      'p1': round(r['p1'], 3), 'ah': round(r['ah'], 3), 'xr': round(r['xr'], 3), 'un': round(r['un'], 3)}
        print('boss %d: %s seed %d score %.3f p1 %.2f anthill %.2f xray %.2f undo %.2f'
              % (lid, variant, seed, score, r['p1'], r['ah'], r['xr'], r['un']), flush=True)
    save_boss_table(table)


def _stage2(args):
    lid, variant, seed, n = args
    pids = G.painting_ids()
    lv = G.build_level(lid, seed, pids, variant=variant)
    r = measure(lv, n, lid * 131 + 11)
    return lid, variant, seed, boss_score(lid, r, lv), r


# ---------------------------------------------------------------------------
# levels 1-20
# ---------------------------------------------------------------------------
def onboarding_target(lid):
    if lid == 13:
        return 0.60, 0.75
    if lid == 20:
        return 0.85, 1.0
    return 0.95, 1.0


def onboarding_candidate(args):
    lid, seed, n = args
    pids = G.painting_ids()
    lv = G.build_level(lid, seed, pids)
    if lv is None:
        return None
    try:
        G.verify_level(lv)
    except AssertionError:
        return None
    if constraint_problems(lv):
        return None
    r = measure(lv, n, lid * 17 + 3, pre=(lid == 13))
    lo, hi = onboarding_target(lid)
    s = _dist(r['p1'], lo, hi)
    if lid == 13:
        s += _dist(r['xr'], 0.90, 1.0) + _dist(r['un'], 0.85, 1.0)
    if 1 <= lid <= 3:
        s += 0
    return lid, seed, s, r


def tune_onboarding(argv):
    from multiprocessing import Pool
    ids = list(ONBOARDING_CHANGED)
    if '--ids' in argv:
        ids = [int(x) for x in argv[argv.index('--ids') + 1].split(',')]
    kmax = _arg(argv, '--k', 400)
    n = _arg(argv, '--n', 32)
    seeds = G.load_seeds()
    out = {}
    with Pool(4) as pool:
        for lid in ids:
            jobs = [(lid, G.default_seed(lid, 100 + j), n) for j in range(1 if lid <= 3 else kmax)]
            res = [r for r in pool.imap(onboarding_candidate, jobs, chunksize=4) if r]
            if not res:
                print('level %d: no candidate meets the constraints' % lid, flush=True)
                continue
            res.sort(key=lambda t: (t[2], -t[3]['p1']))
            top = res[:3]
            again = pool.map(_onb_stage2, [(lid, t[1], 2 * n) for t in top])
            again.sort(key=lambda t: t[2])
            lid_, seed, s, r = again[0]
            seeds[lid] = seed
            out[lid] = r
            print('level %d: seed %d score %.3f p1 %.2f%s (%d candidates ok)'
                  % (lid, seed, s, r['p1'], (' xray %.2f undo %.2f' % (r['xr'], r['un'])) if lid == 13 else '',
                     len(res)), flush=True)
    with open(G.SEEDS_JSON, 'w') as f:
        json.dump({str(k2): v for k2, v in sorted(seeds.items())}, f, indent=0)
    return out


def _onb_stage2(args):
    lid, seed, n = args
    r = onboarding_candidate((lid, seed, n))
    return r if r else (lid, seed, 9.0, {'p1': 0})


def _arg(argv, name, default):
    if name in argv:
        return type(default)(argv[argv.index(name) + 1])
    return default


def check(argv):
    levels = json.load(open(G.OUT_JSON, encoding='utf-8'))
    ok = True
    for lv in levels[:20]:
        pr = constraint_problems(lv)
        if pr:
            ok = False
        print('level %2d par %2d cells %2d %s' % (lv['id'], lv['par'], sum(1 for x in lv['grime'] if x >= 0),
                                                 'ok' if not pr else 'PROBLEMS: ' + ', '.join(pr)))
    bosses = [lv['id'] for lv in levels if lv.get('boss')]
    print('boss levels in JSON:', bosses)
    if bosses != BOSS_LEVELS:
        ok = False
        print('expected', BOSS_LEVELS)
    for lv in levels:
        G.verify_level(lv)
    print('all %d levels verified' % len(levels))
    return ok


if __name__ == '__main__':
    if '--check' in sys.argv:
        sys.exit(0 if check(sys.argv) else 1)
    print(__doc__)
