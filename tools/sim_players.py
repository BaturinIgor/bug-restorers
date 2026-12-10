#!/usr/bin/env python3
"""Bug Restorers: bot players, seed tuning and the difficulty report.

Bots (none uses the ladybug booster):
  random       random species with charges + random grime cell (illegal taps are retried)
  greedy       the move that eats the most cells (random tie-break)
  smart        one-move lookahead (see `smart_scores`): prefers moves after which every same-colour group can
               still be eaten whole by a bug with charges left, then moves that eat a whole group, then more
               cells; ties random. No deeper search, no undo.
  human-like   smart, but 15% of the moves are a "slip": a random plausible move (eats >= 2 cells, any tap,
               any species with charges). Uses the level's free undos exactly like the UI offers them:
               when GameSession would flag `isDeadEnd` after a move, the move is undone and not repeated.
               This is the bot the curve is tuned for ("first-try win" = won without continue / ladybug).
  optimal      the exact solver with the level's charges (sanity check: always wins in par moves).

Also measured per level:
  order matters  the deterministic greedy order (max cells, ties by species then cell index) needs
                 >= par + 1 moves or fails with the level's charges;
  combo          biggest move of the stored optimal solution; levels >= 4 need >= 10 cells.

Usage:
  python3 -I tools/sim_players.py                 # report for levels_bugs.json, N=40
  python3 -I tools/sim_players.py --n 10 --levels 1-40
  python3 -I tools/sim_players.py --curve --n 20  # levels 201+: win per tier x saw-tooth role (Dec 2026 curve)
  python3 -I tools/gen_levels.py --tune --curve [--levels 201-1000 | --ids ...] [--k 6] [--n 12] [--tol 0.08]
                  [--bot-base 300000] [--cache /tmp/curve.json]   # Dec 2026 curve seeds (re-tune: other --bot-base)
  python3 -I tools/gen_levels.py --tune [--k 16] [--n 24] [--levels 31-60 | --ids 5,17]  # pick seeds (tools/level_seeds.json)
  python3 -I tools/gen_levels.py --tune --essential [--n 24] [--cache /tmp/ess.json]  # arrow 301-350 / tunnel 451-500:
                                                  # only seeds whose band mechanic is essential (round-3 fix)
"""
import json
import os
import random
import sys
from multiprocessing import Pool

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))  # works with python3 -I too
import gen_levels as G  # noqa: E402
from gen_levels import Board, Solver, SolverAbort, SPECIES, SP_INDEX, PLAY_N, INF  # noqa: E402

REPORT = os.path.join(G.ROOT, 'reports', 'difficulty_report.md')
SLIP = 0.15
# Levels 8-20 where the seed must carry a mild order decision (greedy needs >= par + 1): about 25% of them.
# Levels 8-10 have only the ant (+ the one-move guest caterpillar), where the greedy order never loses a move,
# so the traps sit on the ant + longhorn levels. Such seeds are rare (~3%), so these levels try TRAP_K seeds.
ORDER_TRAP_LEVELS = (12, 16, 20)
TRAP_K = 96
DEAD_END_NODES = 20000


def free_undos(level_id):
    """Spec 5: 3 free undos per level up to level 60, then 1."""
    return 3 if level_id <= 60 else 1


# ---------------------------------------------------------------------------
# State on "parts" (same-colour 8-connected groups as dicts flat -> layers)
# ---------------------------------------------------------------------------
class Game:
    def __init__(self, lv, solver=None):
        self.lv = lv
        b = Board.from_level(lv)
        self.w = b.w
        self.allowed = [SP_INDEX[s] for s in lv['charges'] if s in SP_INDEX and SP_INDEX[s] < PLAY_N]
        self.solver = solver or Solver.for_board(b, self.allowed, DEAD_END_NODES)
        self.sleeper = {i: SP_INDEX[b.sleeper[i]] for i in range(b.w * b.h) if b.special[i] == 'sleeper'}
        self.parts = self.solver.parts_of(b)
        self.charges = list(G.charges_vec(lv['charges']))
        self.moves = 0
        self.max_eat = 0

    def snapshot(self):
        return ([dict(p) for p in self.parts], list(self.charges), self.moves, self.max_eat)

    def restore(self, s):
        self.parts, self.charges, self.moves, self.max_eat = [dict(p) for p in s[0]], list(s[1]), s[2], s[3]

    def won(self):
        return not self.parts

    def legal(self, pruned=True):
        """[(part index, species, tap, eaten)] for species with charges."""
        out = []
        for pi, p in enumerate(self.parts):
            if pruned:
                for sp, i, e in self.solver.moves(p, Solver.key(p)):
                    if self.charges[sp] > 0:
                        out.append((pi, sp, i, e))
            else:
                for sp in self.allowed:
                    if self.charges[sp] <= 0:
                        continue
                    seen = set()
                    for i in sorted(p):
                        e = self.solver.eat(p, sp, i)
                        if e is None or e in seen:
                            continue
                        seen.add(e)
                        out.append((pi, sp, i, e))
        return out

    def after(self, pi, e, sp=None, tap=None):
        """Parts that replace part pi after eating e, and the sleeper species freed. With mechanics (levels 201+)
        the move (sp, tap) goes through Solver.bite (mould hardening)."""
        part = self.parts[pi]
        if self.solver.mech is not None:
            rest = self.solver.bite(part, sp, tap, e)
            freed = [self.sleeper[j] for j in e if j in self.sleeper and j not in rest]
            return self.solver.split(rest), freed
        rest = dict(part)
        freed = []
        for j in e:
            if rest[j] <= 1:
                del rest[j]
                if j in self.sleeper:
                    freed.append(self.sleeper[j])
            else:
                rest[j] -= 1
        return self.solver.split(rest), freed

    def play(self, pi, sp, e, tap=None):
        sub, freed = self.after(pi, e, sp, tap)
        self.parts = sorted(self.parts[:pi] + sub + self.parts[pi + 1:], key=min)
        self.charges[sp] -= 1
        for s in freed:
            self.charges[s] += 1
        self.moves += 1
        self.max_eat = max(self.max_eat, len(e))

    def dead_end(self):
        """GameSession.isDeadEnd: charges + every sleeper still under grime cannot clear the board."""
        if not self.parts:
            return False
        # exact shortcut (same answer, no search): every group has 1 layer and can be eaten whole by one move of
        # a bug, and the charges cover one such move per group -> clearly solvable
        if all(max(p.values()) == 1 for p in self.parts):
            units = [whole_caps(self, p, Solver.key(p)) for p in self.parts]
            if all(units) and _unmatched(units, self.charges) == 0:
                return False
        ch = list(self.charges)
        for p in self.parts:
            for i in p:
                if i in self.sleeper:
                    ch[self.sleeper[i]] += 1
        s = self.solver
        s.nodes = 0
        keys = tuple(Solver.key(p) for p in self.parts)
        try:
            return s._dfs(self.parts, keys, tuple(ch), sum(ch)) is None
        except SolverAbort:
            return False


def whole_caps(g, p, key):
    """Bitmask of species that eat every cell of part p with one move (charges ignored); cached on the solver."""
    cache = g.solver.__dict__.setdefault('whole_cache', {})
    v = cache.get(key)
    if v is None:
        v = 0
        n = len(p)
        for sp, _, e in g.solver.moves(p, key):
            if len(e) == n:
                v |= 1 << sp
        cache[key] = v
    return v


def _unmatched(units, ch):
    """units: list of species bitmasks (one per needed move); maximum matching against charges.
    Returns how many units cannot get a charge. Hall's deficiency formula over the 32 species subsets T:
    max(0, max_T #units with mask within T - charges of T), equal to the size of a maximum matching's
    deficit (the same number the former augmenting-path matching returned, ~10x faster)."""
    f = [0] * 32
    for u in units:
        f[u] += 1
    return _deficit(f, ch)


def _deficit(f, ch):
    """`_unmatched` on unit counts per species mask (f: 32 counts; f is copied)."""
    f = list(f)
    for sp in range(PLAY_N):          # sum over submasks
        bit = 1 << sp
        for t in range(32):
            if t & bit:
                f[t] += f[t ^ bit]
    c0, c1, c2, c3, c4 = (max(0, c) for c in ch[:PLAY_N])
    worst = 0
    for t in range(1, 32):
        d = f[t] - ((c0 if t & 1 else 0) + (c1 if t & 2 else 0) + (c2 if t & 4 else 0) + (c3 if t & 8 else 0) +
                    (c4 if t & 16 else 0))
        if d > worst:
            worst = d
    return worst


def _unmatched_kuhn(units, ch):
    """Reference implementation of `_unmatched` (augmenting paths), kept for the equivalence check."""
    slots = [sp for sp in range(PLAY_N) for _ in range(max(0, ch[sp]))]
    match = [-1] * len(slots)

    def aug(u, seen):
        for si, sp in enumerate(slots):
            if units[u] >> sp & 1 and not seen[si]:
                seen[si] = True
                if match[si] < 0 or aug(match[si], seen):
                    match[si] = u
                    return True
        return False

    m = 0
    for u in range(len(units)):
        if aug(u, [False] * len(slots)):
            m += 1
    return len(units) - m


def smart_scores(g, moves):
    """One-move lookahead, the way a careful player reads the board: after the move, which groups can
    still be eaten whole by one bug that has charges left (a group needs as many such moves as its
    layers), and do the charges cover them? Groups no bug can eat whole count as 2 moves.
    Score (bigger = better): -1000 per group-move left without a charge, -100 per group that needs
    more than one bite, +50 if the move eats its whole group, + cells eaten."""
    def unit(p):   # (mask, count, broken) of one part
        caps = whole_caps(g, p, Solver.key(p))
        need = max(p.values())
        return (caps, need, 0) if caps else (31, 2 * need, 1)

    base = [unit(p) for p in g.parts]
    f0 = [0] * 32
    broken0 = 0
    for m, k, br in base:
        f0[m] += k
        broken0 += br
    out = []
    cache = {}
    for pi, sp, i, e in moves:
        sub, freed = g.after(pi, e, sp, i)
        ch = list(g.charges)
        ch[sp] -= 1
        for s in freed:
            ch[s] += 1
        m, k, br = base[pi]
        f = list(f0)
        f[m] -= k
        broken = broken0 - br
        for p in sub:
            m2, k2, br2 = unit(p)
            f[m2] += k2
            broken += br2
        ck = (tuple(f), tuple(ch))
        lost = cache.get(ck)
        if lost is None:
            lost = cache[ck] = _deficit(f, ch)
        whole = len(e) == len(g.parts[pi])
        out.append(-1000 * lost - 100 * broken + (50 if whole else 0) + len(e))
    return out


def choose_smart(g, rnd, banned=()):
    moves = [m for m in g.legal() if (m[1], m[3]) not in banned]
    if not moves:
        moves = [m for m in g.legal(pruned=False) if (m[1], m[3]) not in banned]
    if not moves:
        return None
    sc = smart_scores(g, moves)
    best = max(sc)
    return rnd.choice([m for m, s in zip(moves, sc) if s == best])


# ---------------------------------------------------------------------------
# bots: each returns (won, moves, biggest move)
# ---------------------------------------------------------------------------
def play_random(lv, rnd, solver):
    g = Game(lv, solver)
    while not g.won():
        sps = [t for t in g.allowed if g.charges[t] > 0]
        cells = sorted(i for p in g.parts for i in p)
        opts = [(sp, i) for sp in sps for i in cells]
        rnd.shuffle(opts)
        done = False
        for sp, i in opts:
            pi = next(k for k, p in enumerate(g.parts) if i in p)
            e = g.solver.eat(g.parts[pi], sp, i)
            if e:
                g.play(pi, sp, e, i)
                done = True
                break
        if not done:
            return False, g.moves, g.max_eat
    return True, g.moves, g.max_eat


def play_greedy(lv, rnd, solver, deterministic=False):
    g = Game(lv, solver)
    while not g.won():
        ms = g.legal(pruned=False)
        if not ms:
            return False, g.moves, g.max_eat
        best = max(len(m[3]) for m in ms)
        top = [m for m in ms if len(m[3]) == best]
        m = min(top, key=lambda m: (m[1], m[2])) if deterministic else rnd.choice(top)
        g.play(m[0], m[1], m[3], m[2])
    return True, g.moves, g.max_eat


def play_smart(lv, rnd, solver):
    g = Game(lv, solver)
    while not g.won():
        m = choose_smart(g, rnd)
        if m is None:
            return False, g.moves, g.max_eat
        g.play(m[0], m[1], m[3], m[2])
    return True, g.moves, g.max_eat


def play_human(lv, rnd, solver, slip=SLIP, undos=None):
    g = Game(lv, solver)
    undos = free_undos(lv['id']) if undos is None else undos
    banned = {}
    while not g.won():
        key = tuple(Solver.key(p) for p in g.parts), tuple(g.charges)
        ban = banned.get(key, set())
        m = None
        if rnd.random() < slip:
            pool = [x for x in g.legal(pruned=False) if len(x[3]) >= 2 and (x[1], x[3]) not in ban]
            if pool:
                m = rnd.choice(pool)
        if m is None:
            m = choose_smart(g, rnd, ban)
        if m is None:
            return False, g.moves, g.max_eat
        snap = g.snapshot()
        g.play(m[0], m[1], m[3], m[2])
        if undos > 0 and g.dead_end():
            undos -= 1
            g.restore(snap)
            banned.setdefault(key, set()).add((m[1], m[3]))
    return True, g.moves, g.max_eat


def play_optimal(lv, rnd, solver):
    b = Board.from_level(lv)
    s = Solver.for_board(b, [SP_INDEX[x] for x in lv['charges']], 10 ** 7)
    r = s.best_with(b, G.charges_vec(lv['charges']))
    return (r is not None), (r[0] if r else 0), 0


def play_human_no_undo(lv, rnd, solver):
    return play_human(lv, rnd, solver, undos=0)


BOTS = {'random': play_random, 'greedy': play_greedy, 'smart': play_smart, 'human': play_human,
        'human0': play_human_no_undo, 'optimal': play_optimal}


def order_matters(lv):
    """Deterministic greedy (max cells) needs >= par + 1 moves or fails."""
    won, mv, _ = play_greedy(lv, None, None, deterministic=True)
    return (not won) or mv >= lv['par'] + 1


def solution_stats(lv):
    """(biggest move, number of moves >= 10 cells) of the stored solution."""
    b = Board.from_level(lv)
    big, n10 = 0, 0
    for sp, r, c in lv['solution']:
        e = G.cells_to_eat(b, SPECIES[sp], r, c)
        big = max(big, len(e))
        n10 += len(e) >= G.COMBO_MIN
        G.apply_cells(b, e)
    return big, n10


# ---------------------------------------------------------------------------
# evaluation
# ---------------------------------------------------------------------------
def eval_level(args):
    lv, n, bots, seed = args
    b = Board.from_level(lv)
    solver = Solver.for_board(b, [SP_INDEX[x] for x in lv['charges']], DEAD_END_NODES)
    res = {'id': lv['id']}
    for name in bots:
        runs = 1 if name == 'optimal' else n
        wins, moves_sum, glut = 0, 0, 0
        for k in range(runs):
            rnd = random.Random(seed * 1000 + k)
            won, mv, big = BOTS[name](lv, rnd, solver)
            if won:
                wins += 1
                moves_sum += mv
            glut += big >= G.COMBO_MIN
        res[name] = (wins / runs, (moves_sum / wins) if wins else None, glut / runs)
    res['order'] = order_matters(lv)
    res['combo'] = solution_stats(lv)
    fk = featured_key(lv['id'])
    res['mech'] = (fk in lv, mech_matters(lv, fk)) if fk else (False, False)
    return res


MECH_KEYS = ('locks', 'resin', 'arrows', 'mold', 'bridges', 'tunnels')


def featured_key(lid):
    """JSON key of the mechanic a level 201+ is built around (None below 201)."""
    ms = G.mechanics_for_level(lid)
    return G.MECH_PARAM[ms[0][0]] if ms else None


def mech_matters(lv, key=None):
    """Does the mechanic (JSON key, default: all of them) change the optimal play? True if the level without it
    has another par, or its optimal solution does not clear the real level."""
    keys = [key] if key else [k for k in MECH_KEYS if k in lv]
    if not any(k in lv for k in keys):
        return False
    lv0 = {k: v for k, v in lv.items() if k not in keys}
    b0 = Board.from_level(lv0)
    s = Solver.for_board(b0, [SP_INDEX[x] for x in lv['charges']], 10 ** 6)
    try:
        r = s.best_unlimited(b0)
    except SolverAbort:
        return True
    if r is None or r[0] != lv['par']:
        return True
    b = Board.from_level(lv)
    for sp, rr, cc in r[2]:
        e = G.cells_to_eat(b, SPECIES[sp], rr, cc)
        if not e:
            return True
        G.apply_cells(b, e)
    return b.grime_left() != 0


def mech_essential(lv, key):
    """Hard check (round-3 fix): the mechanic (JSON key) is used by EVERY optimal solution and removing it changes
    par. Equivalent to: the level without the mechanic needs strictly more moves (or cannot be cleared). A solution
    that never uses the mechanic plays the same on the board without it, so par0 > par means no optimal solution
    can avoid it. None when the key is missing or the solver ran out of nodes."""
    if key not in lv:
        return None
    lv0 = {k: v for k, v in lv.items() if k != key}
    b0 = Board.from_level(lv0)
    s = Solver.for_board(b0, [SP_INDEX[x] for x in lv['charges']], 10 ** 6)
    try:
        r = s.best_unlimited(b0)
    except SolverAbort:
        return None
    return r is None or r[0] > lv['par']


# Bands where the mechanic must be essential (round-3 panel: arrows and tunnels were "for decoration").
ESSENTIAL_BANDS = {'arrows': (301, 350), 'tunnels': (451, 500)}
ESSENTIAL_FIRST = 3        # the first 3 levels of each such band: 100%
ESSENTIAL_SHARE = 0.70     # the rest of the band: >= 70%


# Levels 201+ (Dec 2026 curve, gen_levels.CURVE_TIERS / curve_role): human-like first-try aim of a normal level per
# tier; breather +10, ramp -5 points; hard 48-55%, very hard 45-52%; bosses 501+ 30-38% like the docs/09 table.
CURVE_AIM = [(201, 300, 0.80), (301, 400, 0.70), (401, 500, 0.62), (501, None, 0.60)]


def curve_aim(lid):
    for a, b, aim in CURVE_AIM:
        if a <= lid and (b is None or lid <= b):
            return aim
    return CURVE_AIM[-1][2]


def target_band(lv):
    """(lo, hi, aim) for the human-like bot's first-try win rate."""
    lid, d = lv['id'], lv['difficulty']
    if lid > 200:
        role = G.curve_role(lid)
        if role == 'boss':
            return 0.30, 0.38, 0.34
        if role == 'very_hard':
            return 0.45, 0.52, 0.47
        if role == 'hard':
            return 0.48, 0.55, 0.52
        aim = curve_aim(lid) + {'breather': 0.10, 'ramp': -0.05}.get(role, 0.0)
        return aim - 0.08, min(1.0, aim + 0.08), aim
    if lid <= 30:
        lo, hi, aim = 0.90, 1.00, 0.97
        if d == 1:
            lo, aim = 0.75, 0.88
        if d == 2:
            lo, aim = 0.70, 0.82
        if lid <= 3:
            aim = 1.0
        return lo, hi, aim
    if lid <= 100:
        lo, hi, aim = 0.75, 0.90, 0.83
    else:
        lo, hi, aim = 0.60, 0.80, 0.70
    if d == 1:
        lo, hi, aim = 0.50, 0.65, 0.58
    if d == 2:
        lo, hi, aim = 0.40, 0.55, 0.48
    return lo, hi, aim


def run_all(levels, n, bots, procs=4):
    args = [(lv, n, bots, lv['id']) for lv in levels]
    with Pool(procs) as pool:
        return pool.map(eval_level, args, chunksize=1)


# ---------------------------------------------------------------------------
# tuning: pick a seed per level whose human-like win rate is closest to the aim
# ---------------------------------------------------------------------------
def _tune_one(args):
    """Stage 1: k candidate seeds x n human-like runs. Stage 2: the 3 best are re-measured with 3n runs
    (fresh bot seeds) and the best wins. Score = |win - aim| + 0.10 if the order does not matter
    (levels 31+), + 0.3 if it does not matter on an ORDER_TRAP_LEVELS level, + 0.5 if a level >= 4 has no
    combo. Bot seeds differ from the report run."""
    lid, k, n, pids = args
    if lid in ORDER_TRAP_LEVELS:
        k = max(k, TRAP_K)
    stage1 = []
    for j in range(k):
        seed = G.default_seed(lid, j)
        lv = G.build_level(lid, seed, pids)
        if lv is None:
            continue
        lo, hi, aim = target_band(lv)
        om = order_matters(lv)
        big, _ = solution_stats(lv)
        pen = ((0.10 if (lid > 30 and not om) else 0) + (0.3 if (lid in ORDER_TRAP_LEVELS and not om) else 0) +
               (0.5 if (lid >= G.COMBO_FROM and big < G.COMBO_MIN) else 0))
        fk = featured_key(lid)
        if fk:   # levels 201+: the band's mechanic must be on the board and should change the optimal play
            pen += 0.4 if fk not in lv else (0 if mech_matters(lv, fk) else 0.15)
            pen += 0.05 if not om else 0
        r = eval_level((lv, n, ['human'], lid + 100000))
        stage1.append((abs(r['human'][0] - aim) + pen, j, seed, lv, aim, pen))
    stage1.sort(key=lambda t: (t[0], t[1]))
    best = None
    for dist, j, seed, lv, aim, pen in stage1[:3]:
        if lid <= 10 and dist == 0:
            best = (0.0, seed)
            break
        r = eval_level((lv, 3 * n, ['human'], lid + 200000))
        d2 = abs(r['human'][0] - aim) + pen
        if best is None or d2 < best[0] - 1e-9:
            best = (d2, seed)
    print('tuned level %d: seed %d score %.3f' % (lid, best[1], best[0]), flush=True)
    return lid, best


def _cand_stage1(args):
    """One candidate seed of a level: (lid, j, seed, score, aim, pen) or None."""
    lid, j, n, pids = args
    seed = G.default_seed(lid, j)
    lv = G.build_level(lid, seed, pids)
    if lv is None:
        return None
    lo, hi, aim = target_band(lv)
    om = order_matters(lv)
    big, _ = solution_stats(lv)
    pen = ((0.10 if (lid > 30 and not om) else 0) + (0.3 if (lid in ORDER_TRAP_LEVELS and not om) else 0) +
           (0.5 if (lid >= G.COMBO_FROM and big < G.COMBO_MIN) else 0))
    fk = featured_key(lid)
    if fk:
        pen += 0.4 if fk not in lv else (0 if mech_matters(lv, fk) else 0.15)
        pen += 0.05 if not om else 0
    r = eval_level((lv, n, ['human'], lid + 100000))
    return lid, j, seed, abs(r['human'][0] - aim) + pen, aim, pen


def _cand_stage2(args):
    lid, seed, n, aim, pen, pids = args
    lv = G.build_level(lid, seed, pids)
    r = eval_level((lv, n, ['human'], lid + 200000))
    return lid, seed, abs(r['human'][0] - aim) + pen


def tune_parallel(ids, k, n, top=2, cache=None):
    """Seed selection for levels 201+ (spreads single candidates over the pool, so slow levels do not block it):
    stage 1 = k candidate seeds x n human-like runs, stage 2 = the `top` best re-measured with 3n fresh runs.
    Same scoring as `_tune_one` (penalties: order, combo, and for 201+ the band's mechanic missing / not
    changing the optimal play). Progress is kept in `cache` (JSON) so an interrupted run resumes."""
    pids = G.painting_ids()
    done = {}
    if cache and os.path.exists(cache):
        with open(cache) as f:
            done = {int(a): b for a, b in json.load(f).items()}
    todo = [lid for lid in ids if lid not in done]
    with Pool(4) as pool:
        for chunk in range(0, len(todo), 20):
            part = todo[chunk:chunk + 20]
            s1 = [r for r in pool.imap_unordered(_cand_stage1, [(lid, j, n, pids) for lid in part for j in range(k)])
                  if r is not None]
            jobs = []
            for lid in part:
                rs = sorted((r for r in s1 if r[0] == lid), key=lambda r: (r[3], r[1]))
                jobs += [(lid, r[2], 3 * n, r[4], r[5], pids) for r in rs[:top]]
            s2 = list(pool.imap_unordered(_cand_stage2, jobs))
            for lid in part:
                rs = sorted((r for r in s2 if r[0] == lid), key=lambda r: (r[2], r[1]))
                if rs:
                    done[lid] = [rs[0][1], rs[0][2]]
                    print('tuned level %d: seed %d score %.3f' % (lid, rs[0][1], rs[0][2]), flush=True)
            if cache:
                with open(cache, 'w') as f:
                    json.dump({str(a): b for a, b in sorted(done.items())}, f)
    return {lid: done[lid] for lid in ids if lid in done}


def _essential_scan(args):
    """Stage 0 of the essential tuner: scan seeds default_seed(lid, j), j = 0.. until `want` levels with an
    essential band mechanic are found (or `jmax` seeds). Returns (lid, [(j, seed), ...])."""
    lid, want, jmax, pids = args
    key = featured_key(lid)
    found = []
    for j in range(jmax):
        seed = G.default_seed(lid, j)
        lv = G.build_level(lid, seed, pids)
        if lv is None or key not in lv:
            continue
        if mech_essential(lv, key):
            found.append((j, seed))
            if len(found) >= want:
                break
    return lid, found


def _essential_cand(args):
    """Stage 1 of the essential tuner: score one essential candidate like _cand_stage1 (no mechanic penalty)."""
    lid, j, seed, n, pids = args
    lv = G.build_level(lid, seed, pids)
    lo, hi, aim = target_band(lv)
    om = order_matters(lv)
    big, _ = solution_stats(lv)
    pen = (0.10 if not om else 0) + (0.5 if big < G.COMBO_MIN else 0) + (0.05 if not om else 0)
    r = eval_level((lv, n, ['human'], lid + 100000))
    return lid, j, seed, abs(r['human'][0] - aim) + pen, aim, pen


def tune_essential(ids, n, want=6, jmax=4000, jmax_first=12000, top=2, cache=None):
    """Round-3 tuner for the arrow (301-350) and tunnel (451-500) bands. Hard constraint: the band's mechanic is
    essential (`mech_essential`). Stage 0 scans seeds for up to `want` essential candidates (the generator itself
    is unchanged, so every other level and the Swift port stay byte-identical); stage 1 scores them with n
    human-like runs, stage 2 re-measures the `top` best with 3n runs. A level without any essential candidate
    keeps its old seed (reported). Progress in `cache` (JSON) so an interrupted run resumes."""
    pids = G.painting_ids()
    done = {}
    if cache and os.path.exists(cache):
        with open(cache) as f:
            done = {int(a): b for a, b in json.load(f).items()}
    todo = [lid for lid in ids if lid not in done]

    def first_of_band(lid):
        return any(lo <= lid < lo + ESSENTIAL_FIRST for lo, _ in ESSENTIAL_BANDS.values())

    with Pool(4) as pool:
        for chunk in range(0, len(todo), 8):
            part = todo[chunk:chunk + 8]
            scans = dict(pool.imap_unordered(
                _essential_scan, [(lid, want, jmax_first if first_of_band(lid) else jmax, pids) for lid in part]))
            jobs = [(lid, j, seed, n, pids) for lid in part for j, seed in scans[lid]]
            s1 = list(pool.imap_unordered(_essential_cand, jobs))
            jobs = []
            for lid in part:
                rs = sorted((r for r in s1 if r[0] == lid), key=lambda r: (r[3], r[1]))
                jobs += [(lid, r[2], 3 * n, r[4], r[5], pids) for r in rs[:top]]
            s2 = list(pool.imap_unordered(_cand_stage2, jobs))
            for lid in part:
                rs = sorted((r for r in s2 if r[0] == lid), key=lambda r: (r[2], r[1]))
                done[lid] = [rs[0][1], rs[0][2]] if rs else None
                print('essential level %d: %s (%d candidates)' % (
                    lid, ('seed %d score %.3f' % tuple(done[lid])) if rs else 'none, old seed kept',
                    len(scans[lid])), flush=True)
            if cache:
                with open(cache, 'w') as f:
                    json.dump({str(a): b for a, b in sorted(done.items())}, f)
    return {lid: done[lid] for lid in ids if done.get(lid)}


# ---------------------------------------------------------------------------
# Dec 2026 curve tuner (levels 201+ except the boss levels <= 500, which keep their docs/09 table entries)
# ---------------------------------------------------------------------------
CURVE_N = 12          # human-like runs per candidate (6 first: a candidate far off the aim is dropped after them)
CURVE_K = 6           # candidates measured per level (stops early once within CURVE_TOL of the aim)
CURVE_K_HARD = 10     # ... on hard / very hard / boss levels, whose untuned boards are further off the aim
CURVE_TOL = 0.08
CURVE_BOT_BASE = 300000   # bot seeds of the tuner (--bot-base: a re-tune of chosen levels measures with fresh ones;
                          # curve_report uses 500000)
CURVE_DROP = 0.35     # |win - aim| after the first half of the runs that drops a candidate
ESS_SCAN = 120        # arrow / tunnel bands: seeds scanned for an essential candidate (first 3 levels: 3x)


def human_rate(lv, n, base, start=0):
    """First-try win rate of the human-like bot over n runs (bot seeds base * 1000 + start + k)."""
    b = Board.from_level(lv)
    solver = Solver.for_board(b, [SP_INDEX[x] for x in lv['charges']], DEAD_END_NODES)
    return sum(play_human(lv, random.Random(base * 1000 + start + k), solver)[0] for k in range(n)) / n


def curve_penalty(lv):
    """Soft constraints of a 201+ candidate: combo (+0.5), the level's first mechanic on the board (+0.4),
    the second one (+0.1), the greedy order loses a move (+0.05 if not)."""
    lid = lv['id']
    big, _ = solution_stats(lv)
    keys = [G.MECH_PARAM[m] for m, _, _ in G.mechanics_for_level(lid)]
    pen = 0.5 if big < G.COMBO_MIN else 0.0
    pen += 0.4 if keys and keys[0] not in lv else 0.0
    pen += 0.1 * sum(1 for k in keys[1:] if k not in lv)
    pen += 0.05 if not order_matters(lv) else 0.0
    return pen


def _curve_one(args):
    """Seeds default_seed(lid, j), j = 0..: score = |human-like win - aim| + curve_penalty (candidates with a
    penalty >= 0.4 only as a last resort). Sequential test: n/2 runs, dropped if more than CURVE_DROP off the
    aim, else n runs; the first candidate within tol wins, else the best of k measured ones. In the arrow /
    tunnel bands (ESSENTIAL_BANDS) only candidates whose band mechanic is essential are measured (falls back to
    any candidate if none of ESS_SCAN seeds is). Returns (lid, [seed, score, win, essential])."""
    lid, n, k, tol, pids = args
    ess = next((key for key, (lo, hi) in ESSENTIAL_BANDS.items() if lo <= lid <= hi), None)
    half = n // 2
    if G.curve_role(lid) in ('hard', 'very_hard', 'boss'):
        k = max(k, CURVE_K_HARD)
    for need_ess, strict in ([(True, True), (False, True), (False, False)] if ess else [(False, True), (False, False)]):
        first = any(lo <= lid < lo + ESSENTIAL_FIRST for lo, _ in ESSENTIAL_BANDS.values())
        jmax = ESS_SCAN * (3 if first else 1) if need_ess else 5 * k
        best, tried = None, 0
        for j in range(jmax):
            seed = G.default_seed(lid, j)
            lv = G.build_level(lid, seed, pids)
            if lv is None:
                continue
            pen = curve_penalty(lv)
            if strict and pen >= 0.4:
                continue
            if best is not None and pen >= best[1]:
                continue
            if need_ess and not (ess in lv and mech_essential(lv, ess)):
                continue
            aim = target_band(lv)[2]
            tried += 1
            w = human_rate(lv, half, lid + CURVE_BOT_BASE)
            if abs(w - aim) <= CURVE_DROP:
                w = (w * half + human_rate(lv, n - half, lid + CURVE_BOT_BASE, half) * (n - half)) / n
            sc = abs(w - aim) + pen
            if best is None or sc < best[1]:
                best = [seed, sc, w, bool(need_ess)]
            if sc <= tol or tried >= k:
                break
        if best is not None:
            return lid, best
    return lid, None


def tune_curve(ids, n=CURVE_N, k=CURVE_K, tol=CURVE_TOL, cache=None, procs=4):
    """Parallel per-level seed choice for the Dec 2026 curve. Progress in `cache` (JSON) so a run resumes."""
    pids = G.painting_ids()
    done = {}
    if cache and os.path.exists(cache):
        with open(cache) as f:
            done = {int(a): b for a, b in json.load(f).items()}
    todo = [lid for lid in ids if lid not in done]
    # slow (essential-scan) levels first so they do not finish last on one core
    todo.sort(key=lambda lid: (not any(lo <= lid <= hi for lo, hi in ESSENTIAL_BANDS.values()), lid))
    with Pool(procs) as pool:
        for i, (lid, best) in enumerate(pool.imap_unordered(_curve_one, [(lid, n, k, tol, pids) for lid in todo])):
            done[lid] = best
            if best:
                print('curve level %d: seed %d score %.3f win %.2f%s' % (
                    lid, best[0], best[1], best[2], ' essential' if best[3] else ''), flush=True)
            if cache:   # every level: a tuned level costs seconds to minutes, the dump milliseconds
                with open(cache, 'w') as f:
                    json.dump({str(a): b for a, b in sorted(done.items())}, f)
    return {lid: done[lid] for lid in ids if done.get(lid)}


def _curve_eval(args):
    lv, n = args
    return lv['id'], human_rate(lv, n, lv['id'] + 500000)


def curve_report(levels, n=20, procs=4):
    """Dec 2026 curve: human-like first-try win per tier and role (fresh bot seeds, not the tuner's), fail rate
    (1 - win) and "stuck" levels (win <= 25%). Prints a markdown table; returns {id: win}."""
    lvs = [lv for lv in levels if lv['id'] > 200]
    with Pool(procs) as pool:
        win = dict(pool.imap_unordered(_curve_eval, [(lv, n) for lv in lvs], chunksize=2))
    tiers = [(201, 300), (301, 400), (401, 500), (501, 750), (751, 1000)]
    roles = ['normal', 'breather', 'ramp', 'hard', 'very_hard', 'boss']
    print('| Levels | ' + ' | '.join(roles) + ' | fail (all) | stuck levels (<=25%) |')
    print('|---|' + '---|' * (len(roles) + 2))
    for a, b in tiers:
        band = [lv for lv in lvs if a <= lv['id'] <= b]
        if not band:
            continue
        cells = []
        for r in roles:
            ws = [win[lv['id']] for lv in band if G.curve_role(lv['id']) == r]
            cells.append('%s (%d)' % (fmt_pct(sum(ws) / len(ws)).strip(), len(ws)) if ws else '-')
        ws = [win[lv['id']] for lv in band]
        print('| %d-%d | %s | %s | %d |' % (a, b, ' | '.join(cells), fmt_pct(1 - sum(ws) / len(ws)).strip(),
                                            sum(1 for w in ws if w <= 0.25)))
    return win


def tune_and_save(argv):
    global CURVE_BOT_BASE, CURVE_K_HARD
    k = _arg(argv, '--k', 16)
    n = _arg(argv, '--n', 24)
    lo, hi = 1, 200
    if '--levels' in argv:
        lo, hi = map(int, argv[argv.index('--levels') + 1].split('-'))
    ids = list(range(lo, hi + 1))
    if '--ids' in argv:   # re-tune only these levels, e.g. the outliers of the last report
        ids = [int(x) for x in argv[argv.index('--ids') + 1].split(',')]
    pids = G.painting_ids()
    seeds = G.load_seeds()
    if '--curve' in argv:
        # Dec 2026: levels 201-LEVEL_COUNT (default), boss levels <= 500 excluded (docs/09 table)
        if '--levels' not in argv and '--ids' not in argv:
            ids = list(range(201, G.LEVEL_COUNT + 1))
        ids = [lid for lid in ids if not (G.is_boss_level(lid) and lid <= G.LEGACY_LEVEL_COUNT)]
        cache = argv[argv.index('--cache') + 1] if '--cache' in argv else None
        CURVE_BOT_BASE = _arg(argv, '--bot-base', CURVE_BOT_BASE)
        CURVE_K_HARD = max(CURVE_K_HARD, _arg(argv, '--k', CURVE_K))
        k, n = _arg(argv, '--k', CURVE_K), _arg(argv, '--n', CURVE_N)
        out = tune_curve(ids, n, k, _arg(argv, '--tol', CURVE_TOL), cache)
        for lid, best in out.items():
            seeds[lid] = best[0]
    elif '--essential' in argv:
        # round-3: arrow / tunnel bands with the hard "mechanic is essential" constraint (default: both bands)
        if '--levels' not in argv and '--ids' not in argv:
            ids = [lid for lo, hi in ESSENTIAL_BANDS.values() for lid in range(lo, hi + 1)]
        cache = argv[argv.index('--cache') + 1] if '--cache' in argv else None
        out = tune_essential(ids, n, _arg(argv, '--want', 6), _arg(argv, '--jmax', 4000),
                             _arg(argv, '--jmax-first', 12000), _arg(argv, '--top', 2), cache)
        for lid, (seed, _) in out.items():
            seeds[lid] = seed
    elif min(ids) > 200:
        # levels 201+: per-candidate parallel tuner, resumable (--cache), --top candidates re-measured
        cache = argv[argv.index('--cache') + 1] if '--cache' in argv else None
        out = tune_parallel(ids, k, n, _arg(argv, '--top', 2), cache)
        for lid, (seed, _) in out.items():
            seeds[lid] = seed
    else:
        args = [(lid, k, n, pids) for lid in ids]
        with Pool(4) as pool:
            out = pool.map(_tune_one, args, chunksize=1)
        for lid, best in out:
            seeds[lid] = best[1]
    with open(G.SEEDS_JSON, 'w') as f:
        json.dump({str(k2): v for k2, v in sorted(seeds.items())}, f, indent=0)
    levels = G.build_all(seeds)
    G.write_levels(levels)
    print('tuned %d levels (k=%d seeds, n=%d runs); seeds -> %s' % (len(ids), k, n, G.SEEDS_JSON))


def _arg(argv, name, default):
    if name in argv:
        return type(default)(argv[argv.index(name) + 1])
    return default


# ---------------------------------------------------------------------------
# report
# ---------------------------------------------------------------------------
def fmt_pct(x):
    return '%3.0f%%' % (x * 100)


BANDS_REPORT = [(1, 30), (31, 100), (101, 200)]


def write_report(levels, results, n, notes):
    byid = {r['id']: r for r in results}
    L = ['# Bug Restorers: difficulty report', '',
         'Generated by `tools/sim_players.py` on `BugRestorers/Resources/levels_bugs.json`. '
         'Bots: random, greedy, smart, human-like: N=%d runs per level each; the optimal solver runs once. '
         'Ladybug booster ignored. "First-try win" of the human-like bot includes the free undos the UI offers '
         'on a dead end (3 per level up to 60, then 1). Bot definitions: header of `tools/sim_players.py`.' % n, '']

    def avg(rs, key, idx=0):
        return sum(r[key][idx] for r in rs) / len(rs) if rs else 0

    L += ['## Curve against the targets', '',
          '| Group | Levels | Target (human-like) | human-like win | human-like, no undo | smart win | greedy win | random win |',
          '|---|---|---|---|---|---|---|---|']
    groups = [('1-30 (all)', [lv for lv in levels if lv['id'] <= 30], '>= 90%'),
              ('31-100 normal', [lv for lv in levels if 31 <= lv['id'] <= 100 and lv['difficulty'] == 0], '75-90%'),
              ('101-200 normal', [lv for lv in levels if lv['id'] >= 101 and lv['difficulty'] == 0], '60-80%'),
              ('hard (31+)', [lv for lv in levels if lv['id'] > 30 and lv['difficulty'] == 1], '50-65%'),
              ('very hard (31+)', [lv for lv in levels if lv['id'] > 30 and lv['difficulty'] == 2], '40-55%'),
              ('hard (61+)', [lv for lv in levels if lv['id'] > 60 and lv['difficulty'] == 1], '50-65%'),
              ('very hard (61+)', [lv for lv in levels if lv['id'] > 60 and lv['difficulty'] == 2], '40-55%')]
    for name, lvs, tgt in groups:
        rs = [byid[lv['id']] for lv in lvs]
        if rs:
            L.append('| %s | %d | %s | %s | %s | %s | %s | %s |' % (
                name, len(rs), tgt, fmt_pct(avg(rs, 'human')), fmt_pct(avg(rs, 'human0')),
                fmt_pct(avg(rs, 'smart')), fmt_pct(avg(rs, 'greedy')), fmt_pct(avg(rs, 'random'))))
    L += ['', '## Per 10-level band', '',
          '| Levels | Size | avg par | avg charges | human-like | smart | greedy | random | order matters | '
          'combo >=10 in solution | avg biggest move | human-like games with "Glutton!" |',
          '|---|---|---|---|---|---|---|---|---|---|---|---|']
    for a in range(1, len(levels) + 1, 10):
        band = levels[a - 1:a + 9]
        rs = [byid[lv['id']] for lv in band]
        L.append('| %d-%d | %dx%d | %.1f | %.1f | %s | %s | %s | %s | %d/%d | %d/%d | %.1f | %s |' % (
            a, a + len(band) - 1, band[0]['width'], band[0]['height'],
            sum(lv['par'] for lv in band) / len(band), sum(sum(lv['charges'].values()) for lv in band) / len(band),
            fmt_pct(avg(rs, 'human')), fmt_pct(avg(rs, 'smart')), fmt_pct(avg(rs, 'greedy')),
            fmt_pct(avg(rs, 'random')),
            sum(1 for r in rs if r['order']), len(rs),
            sum(1 for r in rs if r['combo'][0] >= G.COMBO_MIN), len(rs),
            sum(r['combo'][0] for r in rs) / len(rs), fmt_pct(avg(rs, 'human', 2))))
    late = [byid[lv['id']] for lv in levels if lv['id'] >= 31]
    c21 = [byid[lv['id']] for lv in levels if lv['id'] >= G.COMBO_FROM]
    early = [byid[lv['id']] for lv in levels if 8 <= lv['id'] <= 20]
    alln = sum(r['combo'][1] for r in results)
    L += ['', '## Depth', '',
          '- **Order matters** (deterministic max-cells greedy needs >= par + 1 or fails): %d of %d levels 31+ (%s); '
          'all levels: %d of %d.' % (sum(1 for r in late if r['order']), len(late),
                                      fmt_pct(sum(1 for r in late if r['order']) / max(1, len(late))).strip(),
                                      sum(1 for r in results if r['order']), len(results)),
          '- **Combos**: %d of %d levels 4+ have a move of >= 10 cells in the optimal solution; %d such moves in all '
          'solutions; biggest single move %d cells.' % (
              sum(1 for r in c21 if r['combo'][0] >= G.COMBO_MIN), len(c21), alln,
              max(r['combo'][0] for r in results)),
          '- **Optimal solver** with the level charges: %d of %d won, always in par moves: %s.' % (
              sum(1 for r in results if r['optimal'][0] == 1), len(results),
              'yes' if all(r['optimal'][1] == lv['par'] for r, lv in zip([byid[x['id']] for x in levels], levels))
              else 'no')]
    if early:
        L.append('- **Early decisions (8-20)**: the greedy order loses a move on %d of %d levels (%s): %s.' % (
            sum(1 for r in early if r['order']), len(early),
            fmt_pct(sum(1 for r in early if r['order']) / len(early)).strip(),
            ', '.join(str(r['id']) for r in early if r['order']) or 'none'))
    out = []
    for lv in levels:
        r = byid[lv['id']]
        lo, hi, _ = target_band(lv)
        h = r['human'][0]
        why = []
        if h < lo - 1e-9:
            why.append('human-like %s < %s' % (fmt_pct(h).strip(), fmt_pct(lo).strip()))
        if h > hi + 1e-9:
            why.append('human-like %s > %s' % (fmt_pct(h).strip(), fmt_pct(hi).strip()))
        if lv['id'] >= G.COMBO_FROM and r['combo'][0] < G.COMBO_MIN:
            why.append('no combo')
        if r['optimal'][0] < 1:
            why.append('optimal solver failed')
        if why:
            out.append((lv['id'], lv['difficulty'], why))
    L += ['', '## Outliers (per level, against the per-level band)', '',
          'Per-level bands: 1-30 >= 90%% (hard 75%%, very hard 70%%); 31-100 75-90%%; 101-200 60-80%%; hard (31+) '
          '50-65%%; very hard (31+) 40-55%%. With N=%d one level\'s rate has a standard error of 6-8 points, so '
          'single levels just outside their band are expected.' % n, '']
    if out:
        L += ['| Level | Difficulty | Why |', '|---|---|---|']
        for lid, d, why in out:
            L.append('| %d | %d | %s |' % (lid, d, '; '.join(why)))
    else:
        L.append('None.')
    L += ['', '## Per-level table', '',
          '| Level | diff | par | charges | human-like | smart | greedy | random | order matters | biggest move |',
          '|---|---|---|---|---|---|---|---|---|---|']
    for lv in levels:
        r = byid[lv['id']]
        L.append('| %d | %d | %d | %d | %s | %s | %s | %s | %s | %d |' % (
            lv['id'], lv['difficulty'], lv['par'], sum(lv['charges'].values()),
            fmt_pct(r['human'][0]).strip(), fmt_pct(r['smart'][0]).strip(), fmt_pct(r['greedy'][0]).strip(),
            fmt_pct(r['random'][0]).strip(), 'yes' if r['order'] else '-', r['combo'][0]))
    L += ['', '## What was tuned', ''] + notes + ['']
    with open(REPORT, 'w', encoding='utf-8') as f:
        f.write('\n'.join(x for x in L if x is not None))


REPORT_201_MARK = '## Levels 201-500'


def append_report_201(levels, results, n):
    """Appends (or replaces) the 201-500 section at the end of the report; the 1-200 part stays as it is."""
    byid = {r['id']: r for r in results}
    lvs = [lv for lv in levels if lv['id'] > 200]

    def avg(rs, key, idx=0):
        return sum(r[key][idx] for r in rs) / len(rs) if rs else 0

    def pct(a, b):
        return fmt_pct(a / b).strip() if b else '-'

    L = [REPORT_201_MARK, '',
         'Same bots as above, N=%d runs per level (the optimal solver once). One new mechanic every 50 levels '
         '(201 lock, 251 resin, 301 arrow, 351 mould, 401 two-tone cell, 451 tunnel); on even levels one earlier '
         'mechanic returns. "Mechanic matters": without the band\'s mechanic the level has another par or its '
         'optimal solution does not clear the real level.' % n, '',
         '### Curve against the targets', '',
         '| Group | Levels | Target (human-like) | human-like win | human-like, no undo | smart win | greedy win | '
         'random win |', '|---|---|---|---|---|---|---|---|']
    groups = [('201-300 normal', [lv for lv in lvs if lv['id'] <= 300 and lv['difficulty'] == 0], '65-80%'),
              ('301-500 normal', [lv for lv in lvs if lv['id'] > 300 and lv['difficulty'] == 0], '60-78%'),
              ('hard (201+)', [lv for lv in lvs if lv['difficulty'] == 1], '50-62%'),
              ('very hard (201+)', [lv for lv in lvs if lv['difficulty'] == 2], '40-52%')]
    for name, g, tgt in groups:
        rs = [byid[lv['id']] for lv in g]
        if rs:
            L.append('| %s | %d | %s | %s | %s | %s | %s | %s |' % (
                name, len(rs), tgt, fmt_pct(avg(rs, 'human')), fmt_pct(avg(rs, 'human0')),
                fmt_pct(avg(rs, 'smart')), fmt_pct(avg(rs, 'greedy')), fmt_pct(avg(rs, 'random'))))
    L += ['', '### Per 25-level band', '',
          '| Levels | Mechanic | Size | avg par | avg charges | human-like normal | hard | very hard | smart | greedy | '
          'order matters | combo >=10 | mechanic on board | mechanic matters | avg biggest move |',
          '|---|---|---|---|---|---|---|---|---|---|---|---|---|---|---|']
    for a in range(201, 501, 25):
        band = [lv for lv in lvs if a <= lv['id'] < a + 25]
        if not band:
            continue
        rs = [byid[lv['id']] for lv in band]
        by_d = [[byid[lv['id']] for lv in band if lv['difficulty'] == d] for d in (0, 1, 2)]
        ms = G.mechanics_for_level(a)
        L.append('| %d-%d | %s | %dx%d | %.1f | %.1f | %s | %s | %s | %s | %s | %s | %s | %s | %s | %.1f |' % (
            a, band[-1]['id'], ms[0][0] if ms else '-', band[0]['width'], band[0]['height'],
            sum(lv['par'] for lv in band) / len(band), sum(sum(lv['charges'].values()) for lv in band) / len(band),
            fmt_pct(avg(by_d[0], 'human')).strip() if by_d[0] else '-',
            fmt_pct(avg(by_d[1], 'human')).strip() if by_d[1] else '-',
            fmt_pct(avg(by_d[2], 'human')).strip() if by_d[2] else '-',
            fmt_pct(avg(rs, 'smart')).strip(), fmt_pct(avg(rs, 'greedy')).strip(),
            pct(sum(1 for r in rs if r['order']), len(rs)),
            pct(sum(1 for r in rs if r['combo'][0] >= G.COMBO_MIN), len(rs)),
            pct(sum(1 for r in rs if r['mech'][0]), len(rs)),
            pct(sum(1 for r in rs if r['mech'][1]), len(rs)),
            sum(r['combo'][0] for r in rs) / len(rs)))
    rs = [byid[lv['id']] for lv in lvs]
    L += ['', '### Depth', '',
          '- **Order matters**: %d of %d levels (%s; target >= 85%%).' % (
              sum(1 for r in rs if r['order']), len(rs), pct(sum(1 for r in rs if r['order']), len(rs))),
          '- **Combos**: %d of %d levels have a >= 10-cell move in the optimal solution.' % (
              sum(1 for r in rs if r['combo'][0] >= G.COMBO_MIN), len(rs)),
          '- **Mechanic of the band** on the board: %d of %d; changes the optimal play: %d of %d.' % (
              sum(1 for r in rs if r['mech'][0]), len(rs), sum(1 for r in rs if r['mech'][1]), len(rs)),
          '- **Optimal solver** with the level charges: %d of %d won, always in par moves: %s.' % (
              sum(1 for r in rs if r['optimal'][0] == 1), len(rs),
              'yes' if all(byid[lv['id']]['optimal'][1] == lv['par'] for lv in lvs) else 'no')]
    # Round 3: arrow / tunnel bands tuned with the hard "mechanic is essential" constraint (mech_essential).
    for key, (lo, hi) in ESSENTIAL_BANDS.items():
        band = [lv for lv in lvs if lo <= lv['id'] <= hi]
        if not band:
            continue
        ess = [mech_essential(lv, key) for lv in band]
        first = ess[:ESSENTIAL_FIRST]
        L.append('- **%s essential** (%d-%d, round 3: every optimal solution uses it and without it par grows): '
                 '%d of %d (%s; target >= %d%%), first %d levels: %d of %d.' % (
                     key.capitalize(), lo, hi, sum(1 for e in ess if e), len(ess),
                     pct(sum(1 for e in ess if e), len(ess)), round(ESSENTIAL_SHARE * 100), ESSENTIAL_FIRST,
                     sum(1 for e in first if e), len(first)))
    out = []
    for lv in lvs:
        r = byid[lv['id']]
        lo, hi, _ = target_band(lv)
        h = r['human'][0]
        why = []
        if h < lo - 1e-9:
            why.append('human-like %s < %s' % (fmt_pct(h).strip(), fmt_pct(lo).strip()))
        if h > hi + 1e-9:
            why.append('human-like %s > %s' % (fmt_pct(h).strip(), fmt_pct(hi).strip()))
        if r['combo'][0] < G.COMBO_MIN:
            why.append('no combo')
        if not r['order']:
            why.append('order does not matter')
        if not r['mech'][0]:
            why.append('no band mechanic')
        if r['optimal'][0] < 1:
            why.append('optimal solver failed')
        if why:
            out.append((lv['id'], lv['difficulty'], why))
    L += ['', '### Outliers', '',
          'Per-level bands: 201-300 65-80%%, 301-500 60-78%%, hard 50-62%%, very hard 40-52%%. At N=%d a single '
          'level\'s rate has a standard error of 7-10 points; the tuner measured each chosen seed with 30 runs.' % n, '']
    if out:
        L += ['| Level | Difficulty | Why |', '|---|---|---|']
        L += ['| %d | %d | %s |' % (lid, d, '; '.join(w)) for lid, d, w in out]
    else:
        L.append('None.')
    L += ['', '### Per-level table (201-500)', '',
          '| Level | diff | par | charges | mechanics | human-like | smart | greedy | order | biggest move |',
          '|---|---|---|---|---|---|---|---|---|---|']
    for lv in lvs:
        r = byid[lv['id']]
        L.append('| %d | %d | %d | %d | %s | %s | %s | %s | %s | %d |' % (
            lv['id'], lv['difficulty'], lv['par'], sum(lv['charges'].values()),
            ','.join(k for k in MECH_KEYS if k in lv) or '-',
            fmt_pct(r['human'][0]).strip(), fmt_pct(r['smart'][0]).strip(), fmt_pct(r['greedy'][0]).strip(),
            'yes' if r['order'] else '-', r['combo'][0]))
    with open(REPORT, encoding='utf-8') as f:
        old = f.read()
    i = old.find('\n' + REPORT_201_MARK + '\n')
    if i >= 0:
        old = old[:i]
    with open(REPORT, 'w', encoding='utf-8') as f:
        f.write(old.rstrip('\n') + '\n\n' + '\n'.join(L) + '\n')


TUNING_NOTES = [
    '- **Core change (spec 02 v1.1)**: pieces of one colour may touch (`touchPct` 0 / 15 / 20 / 30 / 35 / 40% by band), '
    'so rays run on into the next piece and the order of moves matters; `par` and the solution come from the exact solver '
    '(IDA* per same-colour group); levels 4+ get a combo piece and must have a >= 10-cell move in the optimal solution.',
    '- **Levels 1-20 (round-2 panel fix)**: 1-3 stay the tutorial (3 segments, unchanged boards). On 4-20 a *guest caterpillar* '
    'lays the combo piece (10-13 cells): the solver lets it make at most one move and it gets exactly that 1 charge, no slack, '
    'so every level 4-20 has a >= 10-cell "Glutton!" in its optimal solution and the first choice is where to spend it. '
    '`touchPct` 10% on 8-10 and 15% on 11-20; levels 12, 16 and 20 are tuned with an order trap (greedy needs >= par + 1, '
    'up to 96 candidate seeds). With only the ant on 8-10 the greedy order cannot lose a move there. Levels 21-200 are unchanged.',
    '- **Charges** = species of the optimal solution + slack 3 (1-30) / 2 (31-100) / 1 (101-200); hard -1 (min 1), very hard 1, '
    'after-hard +1; sleepers add on top. The bug introduced on a level always gets a charge; bugs with 0 charges are dropped '
    'from the level. Solver tie-break: the most specific bug first (ant, longhorn, bee, scarab, caterpillar), otherwise the '
    'scarab was never part of a solution (the caterpillar eats every cross too).',
    '- **Frame** (101-120, then every 3rd level): every shape has bars inside the field; pieces laid across a bar are cut. '
    '**Varnish** (141+): one inner cell of an ant / longhorn run, so the run is one caterpillar / scarab bite or several ant bites.',
    '- **Bots**: the smart bot reads the board one move ahead (whole-group capabilities + charge matching), the human-like bot '
    'adds 15% slips (random move eating >= 2 cells) and uses the free undos when the game flags a dead end. '
    'Its first-try rate is the tuning target; the "no undo" column shows the same bot without undos.',
    '- **Seed selection** (`gen_levels.py --tune --k 16 --n 24`): 16 candidate seeds per level, 24 human-like runs each '
    '(bot seeds independent from this report), the 3 closest to the aim re-measured with 72 runs. Aims: 1-30 97%, 31-100 83%, '
    '101-200 70%, hard (31+) 58%, very hard (31+) 48% (hard / very hard 88% / 82% on 1-30). Penalties: +0.10 if the greedy order '
    'does not lose a move (31+) / +0.3 on the trap levels 12, 16, 20, +0.5 without a combo (4+). Outliers of the first pass were re-tuned with `--ids ... --k 20`.',
    '- **Known limits**: levels 31-60 stay above their band (about 90-100%): with slack 2 and 3 free undos a one-move-lookahead '
    'player almost never runs out, even on hard levels; candidates with more pieces / touching did not change that. '
    'Options: 2 free undos for 31-60, or slack 1 on 41-60. Per-level rates have a standard error of 6-8 points at N=40.',
]


def main(argv):
    n = _arg(argv, '--n', 40)
    with open(G.OUT_JSON, encoding='utf-8') as f:
        levels = json.load(f)
    if '--levels' in argv:
        a, b = map(int, argv[argv.index('--levels') + 1].split('-'))
        levels = [lv for lv in levels if a <= lv['id'] <= b]
    if '--curve' in argv:   # Dec 2026 curve table for 201+ (human-like bot only), e.g. --curve --n 20
        curve_report(levels, n)
        return
    bots = ['random', 'greedy', 'smart', 'human', 'human0', 'optimal']
    results = run_all(levels, n, bots)
    for r, lv in zip(results, levels):
        print('%3d d%d par %2d ch %2d ' % (lv['id'], lv['difficulty'], lv['par'], sum(lv['charges'].values())) +
              '  '.join('%s %s' % (k[:3], fmt_pct(r[k][0])) for k in bots) +
              '  order %s combo %d' % ('Y' if r['order'] else '-', r['combo'][0]))
    if '--levels' not in argv:
        write_report([lv for lv in levels if lv['id'] <= 200], [r for r in results if r['id'] <= 200], n,
                     TUNING_NOTES)
        if any(lv['id'] > 200 for lv in levels):
            append_report_201(levels, results, n)
        print('report ->', REPORT)
    elif '--append201' in argv:   # e.g. --levels 201-500 --append201: section 201-500 at the end of the report
        append_report_201(levels, results, n)
        print('report (201-500 section) ->', REPORT)


if __name__ == '__main__':
    main(sys.argv[1:])
