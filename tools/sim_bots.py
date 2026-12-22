#!/usr/bin/env python3
"""Bug Restorers: bots of several skill levels on every level, in resumable portions (round 14 balance pass).

The machine that runs this has few cores and a per-command time limit, so every job here
  * takes a level range, n, a seed and an output file,
  * uses a process pool (--procs, default: all cores),
  * appends one JSON line per finished level to <out> (JSON Lines) and skips levels already there,
  * stops by itself after --budget-sec seconds (run it again to continue).

Jobs
  python3 -I tools/sim_bots.py bots  --levels 1-1000 --n 24 [--bots random,greedy,smart,optimal] [--seed 0]
                                     --out reports/balance_r14_data/bots_basic.jsonl
      Plain bots of tools/sim_players.py. Per level and bot: win rate, 3-star share of the wins, mean moves.
      Also `order` (deterministic greedy order loses a move or fails) and the slack (charges - par).

  python3 -I tools/sim_bots.py tier  --tier novice|regular|strong --levels 1-1000 --n 24 [--seed 0]
                                     --out reports/balance_r14_data/tier_regular.jsonl
      The human-like bot with the tier's slip rate (TIERS), measured like `sim_economy.py --measure`:
      first-try win, stars, near miss, every rescue (continue packages, ladybugs, vacuum, rainbow) and the
      pre-level boosters (anthill, x-ray, +1 undo) on every 5th level and every boss.
      `--light` skips rescues and boosters (p1 / stars / near only). A boss is measured twice (own seed stream,
      columns b_*) for the regular tier as in the older caches, once for the other tiers (--two-boss-streams /
      --one-boss-stream to choose).

  python3 -I tools/sim_bots.py pack  --in reports/balance_r14_data/tier_regular.jsonl --out tools/level_winrates.json
      JSON Lines -> the cache format `sim_economy.LevelTable` reads.

  python3 -I tools/sim_bots.py xray  --ids 100,150,175,460 --n 200 [--seed 0] [--modes none,start,mid,doubt]
                                     --out .../xray_bosses.jsonl          (--n 0: only the start check)
      Paired check of the X-ray magnifier (same bot seeds with and without it): at the start of the level
      (the old model: the first 2 moves are optimal), in the middle (after par // 2 moves), "when in doubt"
      (the first time the bot's own best move leaves a group without a covering charge), with the game's node
      limit (RC xray_node_limit, 400 000) and with sleepers under grime counted as freed, like GameSession.xray.
      When the solver finds nothing the bot gets the plain hint (first still-valid move of the stored solution),
      as GameSessionBridge.useXRay does. `start_found` / `start_nodes`: can the X-ray solve the untouched board.

  python3 -I tools/sim_bots.py mercy --ids 45,325,500 --n 200 [--seed 0] --out .../mercy.jsonl
      Boss mercy variants: +1 / +2 / +3 charges (GameSession: round-robin over speciesByUse) from the 2nd
      attempt; P(win) of each attempt and the share of players through after 2 and 3 attempts.

  python3 -I tools/sim_bots.py summary [--dir reports/balance_r14_data]
      Joins the files above into levels_summary.csv (one row per level), problem_levels.csv and
      retune_next_round.csv (level -> what to change), prints the band tables.

Skill tiers (TIERS): the human-like bot = one-move lookahead + "slips" (a random plausible move), free undos on a
dead end exactly as the UI offers them. novice 35% slips, regular 15% (the bot the curve was tuned for), strong 5%.
`optimal` (the exact solver) is the expert: always wins in par.
"""
import json
import os
import random
import sys
import time
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import gen_levels as G  # noqa: E402
import sim_players as S  # noqa: E402
import sim_economy as E  # noqa: E402
from gen_levels import Board, Solver, SolverAbort, SP_INDEX, SPECIES  # noqa: E402

TIERS = {'novice': 0.35, 'regular': 0.15, 'strong': 0.05}
DATA = os.path.join(ROOT, 'reports', 'balance_r14_data')
XRAY_NODES = 400000        # RC xray_node_limit
XRAY_MOVES = 2             # RC xray_moves


def _arg(argv, name, default):
    return argv[argv.index(name) + 1] if name in argv else default


def load_levels():
    return {lv['id']: lv for lv in json.load(open(E.LEVELS, encoding='utf-8'))}


def pick_ids(argv, levels):
    if '--ids' in argv:
        return [int(x) for x in _arg(argv, '--ids', '').split(',')]
    a, b = map(int, _arg(argv, '--levels', '1-%d' % max(levels)).split('-'))
    step = int(_arg(argv, '--every', 1))
    return [i for i in range(a, b + 1, step) if i in levels]


def read_jsonl(path):
    out = {}
    if os.path.exists(path):
        with open(path, encoding='utf-8') as f:
            for line in f:
                line = line.strip()
                if line:
                    r = json.loads(line)
                    out[r['id']] = r
    return out


def run_pool(fn, jobs, out, argv, key=lambda j: j[0]['id'], init=None, initargs=()):
    """Runs fn over jobs not yet in `out` (JSON Lines), slowest-looking first, until done or --budget-sec."""
    procs = int(_arg(argv, '--procs', os.cpu_count() or 4))
    budget = float(_arg(argv, '--budget-sec', 10 ** 9))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    done = read_jsonl(out)
    todo = [j for j in jobs if key(j) not in done]
    t0 = time.time()
    print('%s: %d done, %d to do, %d procs' % (os.path.basename(out), len(done), len(todo), procs), flush=True)
    if not todo:
        return True
    finished = 0
    pool = Pool(procs, initializer=init, initargs=initargs)
    try:
        with open(out, 'a', encoding='utf-8') as f:
            for r in pool.imap_unordered(fn, todo, chunksize=1):
                f.write(json.dumps(r, separators=(',', ':')) + '\n')
                f.flush()
                finished += 1
                if time.time() - t0 > budget:
                    print('budget used: %d of %d finished, run again to continue' % (finished, len(todo)), flush=True)
                    pool.terminate()
                    return False
    finally:
        pool.terminate()
        pool.join()
    print('finished %d levels in %.0f s' % (finished, time.time() - t0), flush=True)
    return True


# ---------------------------------------------------------------------------
# bots: plain bots of sim_players
# ---------------------------------------------------------------------------
def _bots_level(args):
    lv, n, bots, seed = args
    b = Board.from_level(lv)
    solver = Solver.for_board(b, [SP_INDEX[x] for x in lv['charges']], S.DEAD_END_NODES)
    par = lv['par']
    res = {'id': lv['id'], 'diff': lv['difficulty'], 'boss': bool(lv.get('boss')), 'par': par,
           'slack': sum(lv['charges'].values()) - par, 'n': n, 'seed': seed}
    for name in bots:
        runs = 1 if name == 'optimal' else n
        wins = s3 = s2 = moves = 0
        for k in range(runs):
            rnd = random.Random((seed * 1000003 + lv['id']) * 1000 + k)
            won, mv, _ = S.BOTS[name](lv, rnd, solver)
            if won:
                wins += 1
                moves += mv
                s3 += mv <= par
                s2 += mv == par + 1
        res[name] = {'p1': round(wins / runs, 3), 's3': round(s3 / max(1, wins), 3), 's2': round(s2 / max(1, wins), 3),
                     'moves': round(moves / wins, 2) if wins else None}
    res['order'] = S.order_matters(lv)
    return res


def job_bots(argv):
    levels = load_levels()
    n = int(_arg(argv, '--n', 24))
    seed = int(_arg(argv, '--seed', 0))
    bots = _arg(argv, '--bots', 'random,greedy,smart,optimal').split(',')
    out = _arg(argv, '--out', os.path.join(DATA, 'bots_basic.jsonl'))
    jobs = [(levels[i], n, bots, seed) for i in pick_ids(argv, levels)]
    return run_pool(_bots_level, jobs, out, argv)


# ---------------------------------------------------------------------------
# tier: the human-like bot with a slip rate, full measurement (sim_economy._measure_level)
# ---------------------------------------------------------------------------
def _set_slip(slip, seed, second_stream=True):
    S.SLIP = slip
    E.SEED_OFFSET = seed
    E.BOSS_SECOND_STREAM = second_stream


def _tier_level(args):
    lv, n, light = args
    if light:
        r = {'id': lv['id'], 'diff': lv['difficulty'], 'par': lv['par']}
        r.update(E._measure_variant(lv, n, E._seed(lv['id']), full=False, pre=False))
        r = {k: (round(v, 3) if isinstance(v, float) else v) for k, v in r.items()}
    else:
        r = E._measure_level((lv, n))
    r['n'] = n
    return r


def job_tier(argv):
    levels = load_levels()
    tier = _arg(argv, '--tier', 'regular')
    slip = float(_arg(argv, '--slip', TIERS[tier]))
    n = int(_arg(argv, '--n', 24))
    seed = int(_arg(argv, '--seed', 0))
    out = _arg(argv, '--out', os.path.join(DATA, 'tier_%s.jsonl' % tier))
    light = '--light' in argv
    ids = pick_ids(argv, levels)
    # bosses (slowest) first
    jobs = sorted(((levels[i], n, light) for i in ids), key=lambda j: (not j[0].get('boss'), j[0]['id'] % 5 != 0, j[0]['id']))
    # the regular tier keeps the second boss stream of the older caches; the other tiers measure a boss once
    second = ('--one-boss-stream' not in argv) and (tier == 'regular' or '--two-boss-streams' in argv)
    return run_pool(_tier_level, jobs, out, argv, init=_set_slip, initargs=(slip, seed, second))


def levels_md5():
    import hashlib
    return hashlib.md5(open(E.LEVELS, 'rb').read()).hexdigest()


def cache_is_stale(path=None):
    """True when tools/level_winrates.json was measured on another levels_bugs.json (or has no hash)."""
    try:
        return json.load(open(path or E.CACHE, encoding='utf-8')).get('levels_md5') != levels_md5()
    except (OSError, ValueError):
        return True


def job_pack(argv):
    src = _arg(argv, '--in', os.path.join(DATA, 'tier_regular.jsonl'))
    out = _arg(argv, '--out', E.CACHE)
    rows = read_jsonl(src)
    n = sorted({r.get('n', 0) for r in rows.values()})
    slip = float(_arg(argv, '--slip', TIERS['regular']))
    data = {'generated_by': 'python3 -I tools/sim_bots.py tier + pack (round 14)', 'n': n[0] if len(n) == 1 else n,
            'bot': 'human-like (tools/sim_players.py, %d%% slips, free undos on dead end)' % round(slip * 100),
            'continue_packages': E.CONTINUE, 'anthill_charges': E.ANTHILL, 'boss_levels': E.BOSS_LEVELS,
            # the old cache went stale twice (levels re-seeded after it was built): `stale` compares this hash
            'levels_md5': levels_md5(),
            'levels': [{k: v for k, v in rows[i].items() if k != 'n'} for i in sorted(rows)]}
    with open(out, 'w', encoding='utf-8') as f:
        json.dump(data, f, separators=(',', ':'))
        f.write('\n')
    print('wrote', out, len(rows), 'levels', 'ids %d-%d' % (min(rows), max(rows)))
    return True


# ---------------------------------------------------------------------------
# xray: paired check of the X-ray magnifier
# ---------------------------------------------------------------------------
def _xray_moves(g, xs):
    """The next XRAY_MOVES optimal moves as GameSession.xray finds them (sleepers under grime counted as freed,
    node limit XRAY_NODES), or None (the game then shows the plain hint and does not charge the X-ray)."""
    ch = list(g.charges)
    for p in g.parts:
        for i in p:
            if i in g.sleeper:
                ch[g.sleeper[i]] += 1
    cache = xs.__dict__.setdefault('xray_cache', {})
    ck = (tuple(Solver.key(p) for p in g.parts), tuple(ch))
    if ck in cache:
        return list(cache[ck]) if cache[ck] is not None else None     # a copy: the caller pops from it
    xs.nodes = 0
    try:
        r = xs._ida(g.parts, tuple(ch))
    except SolverAbort:
        r = None
    xs.last_nodes = xs.nodes
    cache[ck] = list(r[:XRAY_MOVES]) if r else None
    return list(cache[ck]) if cache[ck] is not None else None


def _plain_hint(g, lv):
    """Hint.next step 1: the first move of the stored solution that still eats exactly what it ate in the
    solution and whose species has a charge. Used when the X-ray finds nothing (the game shows it for free)."""
    exp = g.solver.__dict__.get('hint_sets')
    if exp is None:
        b = Board.from_level(lv)
        exp = []
        for sp, r, c in lv['solution']:
            e = G.cells_to_eat(b, SPECIES[sp], r, c)
            exp.append((sp, r * b.w + c, frozenset(e)))
            G.apply_cells(b, e)
        g.solver.hint_sets = exp
    for sp, i, cells in exp:
        if sp < len(g.charges) and g.charges[sp] > 0:
            pi = next((k for k, p in enumerate(g.parts) if i in p), None)
            if pi is not None:
                e = g.solver.eat(g.parts[pi], sp, i)
                if e and frozenset(e) == cells:
                    return [(sp, i)]
    return None


def _play_xray(lv, rnd, solver, xs, mode, slip):
    """One attempt of the human-like bot with one X-ray use. mode: none | start | mid | doubt.
    Returns (won, moves, x-ray used, x-ray found nothing)."""
    g = S.Game(lv, solver)
    undos = S.free_undos(lv['id'])
    banned = {}
    queue = []
    used = miss = False
    mid = lv['par'] // 2
    while not g.won():
        if not used and ((mode == 'start' and g.moves == 0) or (mode == 'mid' and g.moves >= mid)):
            used = True
            q = _xray_moves(g, xs)
            miss = q is None
            queue = q or _plain_hint(g, lv) or []      # no X-ray: the game shows the plain hint, not charged
        key = tuple(Solver.key(p) for p in g.parts), tuple(g.charges)
        ban = banned.get(key, set())
        m = None
        while queue and m is None:
            sp, i = queue.pop(0)
            pi = next((k for k, p in enumerate(g.parts) if i in p), None)
            e = g.solver.eat(g.parts[pi], sp, i) if pi is not None else None
            if e and g.charges[sp] > 0:
                m = (pi, sp, i, e)
            else:
                queue = []
        from_xray = m is not None
        if m is None and rnd.random() < slip:
            pool = [x for x in g.legal(pruned=False) if len(x[3]) >= 2 and (x[1], x[3]) not in ban]
            if pool:
                m = rnd.choice(pool)
        if m is None:
            m = S.choose_smart(g, rnd, ban)
        if m is None:
            return False, g.moves, used, miss
        if mode == 'doubt' and not used and not from_xray:
            # "when in doubt": the first time the board looks risky to the bot (its best move leaves a group
            # without a covering charge, i.e. smart score < 0) it asks the X-ray instead
            sc = S.smart_scores(g, [m])[0]
            if sc < 0:
                used = True
                q = _xray_moves(g, xs)
                miss = q is None
                q = q or _plain_hint(g, lv)
                if q:
                    queue = q
                    continue
        snap = g.snapshot()
        g.play(m[0], m[1], m[3], m[2])
        if not from_xray and undos > 0 and g.dead_end():
            undos -= 1
            g.restore(snap)
            banned.setdefault(key, set()).add((m[1], m[3]))
    return True, g.moves, used, miss


def _xray_level(args):
    lv, n, seed, slip, modes = args
    b = Board.from_level(lv)
    allowed = [SP_INDEX[x] for x in lv['charges']]
    solver = Solver.for_board(b, allowed, S.DEAD_END_NODES)
    xs = Solver.for_board(b, allowed, XRAY_NODES)
    res = {'id': lv['id'], 'boss': bool(lv.get('boss')), 'diff': lv['difficulty'], 'par': lv['par'], 'n': n, 'slip': slip}
    # can the X-ray solve the untouched board at all within the game's node limit?
    g0 = S.Game(lv, solver)
    res['start_found'] = _xray_moves(g0, xs) is not None
    res['start_nodes'] = xs.last_nodes
    for mode in modes:
        wins = s3 = used = miss = 0
        for k in range(n):
            rnd = random.Random((seed * 1000003 + lv['id']) * 1000 + k)   # the same seeds for every mode (paired)
            won, mv, u, ms = _play_xray(lv, rnd, solver, xs, mode, slip)
            wins += won
            s3 += won and mv <= lv['par']
            used += u
            miss += ms
        res[mode] = {'p1': round(wins / n, 3), 's3': round(s3 / n, 3), 'used': round(used / n, 3), 'miss': round(miss / n, 3)}
    return res


def job_xray(argv):
    levels = load_levels()
    n = int(_arg(argv, '--n', 200))
    seed = int(_arg(argv, '--seed', 0))
    slip = float(_arg(argv, '--slip', TIERS['regular']))
    out = _arg(argv, '--out', os.path.join(DATA, 'xray.jsonl'))
    modes = _arg(argv, '--modes', 'none,start,mid,doubt').split(',')   # n 0 + no modes: only the start check
    jobs = [(levels[i], n, seed, slip, modes if n > 0 else []) for i in pick_ids(argv, levels)]
    return run_pool(_xray_level, jobs, out, argv)


# ---------------------------------------------------------------------------
# mercy: boss mercy variants
# ---------------------------------------------------------------------------
def mercy_level(lv, charges):
    """The level with `charges` mercy charges, given like GameSession.init gives the Anthill: round-robin over
    speciesByUse (the stored solution's most used species first)."""
    v = dict(lv)
    ch = dict(lv['charges'])
    ranked = E.anthill_ranking(lv)
    for k in range(charges if ranked else 0):
        sp = ranked[k % len(ranked)]
        ch[sp] = ch.get(sp, 0) + 1
    v['charges'] = ch
    return v


def _mercy_level(args):
    lv, n, seed, slip, extra_undo = args
    S.SLIP = slip
    res = {'id': lv['id'], 'par': lv['par'], 'n': n, 'slip': slip, 'charges': dict(lv['charges'])}
    for name, plus, undo in [('plain', 0, 0), ('c1', 1, 0), ('c2', 2, 0), ('c3', 3, 0), ('c4', 4, 0), ('u1', 0, 1),
                             ('c1u1', 1, 1), ('c2u1', 2, 1)]:
        lv2 = mercy_level(lv, plus)
        b = Board.from_level(lv2)
        solver = Solver.for_board(b, [SP_INDEX[x] for x in lv2['charges']], S.DEAD_END_NODES)
        wins = s3 = 0
        for k in range(n):
            rnd = random.Random((seed * 1000003 + lv['id']) * 1000 + k)
            g = S.Game(lv2, solver)
            won, _ = E._human_loop(g, rnd, S, Solver, S.free_undos(lv['id']) + undo)
            wins += won
            s3 += won and g.moves <= lv['par']
        res[name] = {'p1': round(wins / n, 3), 's3': round(s3 / n, 3)}
    return res


def job_mercy(argv):
    levels = load_levels()
    n = int(_arg(argv, '--n', 200))
    seed = int(_arg(argv, '--seed', 0))
    slip = float(_arg(argv, '--slip', TIERS['regular']))
    out = _arg(argv, '--out', os.path.join(DATA, 'mercy.jsonl'))
    jobs = [(levels[i], n, seed, slip, 0) for i in pick_ids(argv, levels)]
    return run_pool(_mercy_level, jobs, out, argv)


# ---------------------------------------------------------------------------
# summary: one CSV row per level + the retune list for the next round
# ---------------------------------------------------------------------------
def _role(lv):
    if lv.get('boss'):
        return 'boss'
    if lv['id'] > 200:
        return G.curve_role(lv['id'])
    return {0: 'normal', 1: 'hard', 2: 'very_hard'}[lv['difficulty']]


def job_summary(argv):
    """Joins bots_basic.jsonl and tier_*.jsonl of --dir into levels_summary.csv, problem_levels.csv and
    retune_next_round.csv (level -> what to change), and prints the band tables."""
    import csv
    d = _arg(argv, '--dir', DATA)
    levels = load_levels()
    basic = read_jsonl(os.path.join(d, 'bots_basic.jsonl'))
    tiers = {t: read_jsonl(os.path.join(d, 'tier_%s.jsonl' % t)) for t in TIERS}
    seed1 = read_jsonl(os.path.join(d, 'tier_regular_seed1.jsonl'))
    if cache_is_stale():
        print('WARNING: tools/level_winrates.json was measured on another levels_bugs.json - re-run tier + pack')
    rows = []
    for i in sorted(levels):
        lv = levels[i]
        b = basic.get(i, {})
        lo, hi, aim = S.target_band(lv)
        r = {'id': i, 'role': _role(lv), 'diff': lv['difficulty'], 'boss': int(bool(lv.get('boss'))), 'par': lv['par'],
             'slack': sum(lv['charges'].values()) - lv['par'],
             'mech': '+'.join(k for k in S.MECH_KEYS if k in lv), 'order_matters': b.get('order', '')}
        for name in ('random', 'greedy', 'smart', 'optimal'):
            r[name] = b.get(name, {}).get('p1', '')
        r['greedy_s3'] = b.get('greedy', {}).get('s3', '')
        for t in ('novice', 'regular', 'strong'):
            x = tiers[t].get(i)
            # a boss has two measurements of n runs each: the mean of both is the best estimate
            r[t] = '' if x is None else round((x['p1'] + x['b_p1']) / 2 if 'b_p1' in x else x['p1'], 3)
            r[t + '_s3'] = '' if x is None else x['s3']
        if i in seed1 and r['regular'] != '':
            n_a = 2 if 'b_p1' in tiers['regular'][i] else 1
            r['regular_pooled'] = round((r['regular'] * n_a + seed1[i]['p1']) / (n_a + 1), 3)
        else:
            r['regular_pooled'] = r['regular']
        reg = tiers['regular'].get(i, {})
        for k in ('near', 'c1', 'ah', 'xr'):
            r['regular_' + k] = reg.get(k, '')
        r['target_lo'], r['target_hi'] = round(lo, 2), round(hi, 2)
        rows.append(r)
    with open(os.path.join(d, 'levels_summary.csv'), 'w', newline='', encoding='utf-8') as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)

    def num(r, k):
        return r[k] if r[k] != '' else None

    # problem lists
    prob = []
    retune = []
    for r in rows:
        i = r['id']
        reg, nov, gr = num(r, 'regular_pooled'), num(r, 'novice'), num(r, 'greedy')
        if reg is None:
            continue
        flags, act = [], []
        if reg < 0.20:
            flags.append('first_try_under_20')
            act.append('ease to %d-%d%%: +1 charge (slack %d -> %d) or another seed' % (
                round(r['target_lo'] * 100), round(r['target_hi'] * 100), r['slack'], r['slack'] + 1))
        if i > 50 and nov is not None and nov >= 0.95:
            flags.append('novice_over_95')
            act.append('too easy for its place: seed with the human-like bot inside %d-%d%%' % (
                round(r['target_lo'] * 100), round(r['target_hi'] * 100)))
        if i > 200 and gr is not None and gr >= 0.9 and gr - reg >= 0.25 and r['role'] in ('hard', 'very_hard', 'boss'):
            flags.append('greedy_beats_hard_level')
            act.append('brain-teaser rule: seed where the deterministic greedy order fails and the random-tie greedy '
                       'bot wins <= 30%')
        if i > 200 and not flags and (reg < r['target_lo'] - 0.15 or reg > r['target_hi'] + 0.15):
            flags.append('off_target_by_15')
            act.append('%s than its role allows (%d%% vs %d-%d%%): re-seed' % (
                'harder' if reg < r['target_lo'] else 'easier', round(reg * 100), round(r['target_lo'] * 100),
                round(r['target_hi'] * 100)))
        if flags:
            p = dict(id=i, role=r['role'], par=r['par'], slack=r['slack'], mech=r['mech'], regular=reg, novice=nov,
                     strong=num(r, 'strong'), greedy=gr, target='%d-%d%%' % (round(r['target_lo'] * 100), round(r['target_hi'] * 100)),
                     flags='|'.join(flags), action='; '.join(act))
            prob.append(p)
            if i > 200:
                retune.append(p)
    for name, data in (('problem_levels.csv', prob), ('retune_next_round.csv', retune)):
        with open(os.path.join(d, name), 'w', newline='', encoding='utf-8') as f:
            w = csv.DictWriter(f, fieldnames=list(prob[0].keys()))
            w.writeheader()
            w.writerows(data)

    def mean(xs):
        xs = [x for x in xs if x is not None]
        return sum(xs) / len(xs) if xs else float('nan')

    def line(sel, label):
        rs = [r for r in rows if sel(r)]
        cells = ['%3.0f%%' % (100 * mean([num(r, k) for r in rs])) for k in
                 ('random', 'novice', 'regular_pooled', 'strong', 'smart', 'greedy', 'optimal', 'novice_s3', 'regular_s3', 'strong_s3', 'greedy_s3')]
        print('| %s | %d | %s |' % (label, len(rs), ' | '.join(cells)))

    head = ('| levels | n | random | novice 35% | regular 15% (both seeds) | strong 5% | smart | greedy | optimal | 3* novice | 3* regular | '
            '3* strong | 3* greedy |')        # 3* = share of the wins
    print(head)
    print('|' + '---|' * 13)
    for a in range(1, 1001, 100):
        line(lambda r, a=a: a <= r['id'] < a + 100, '%d-%d' % (a, a + 99))
    print()
    print(head.replace('levels', 'role (201-1000)'))
    print('|' + '---|' * 13)
    for role in ('breather', 'normal', 'ramp', 'hard', 'very_hard', 'boss'):
        line(lambda r, role=role: r['id'] > 200 and r['role'] == role, role)
    print()
    print('problem levels: %d (first try < 20%%: %d, novice >= 95%% after 50: %d), retune list 201-1000: %d' % (
        len(prob), sum('first_try_under_20' in p['flags'] for p in prob), sum('novice_over_95' in p['flags'] for p in prob), len(retune)))
    return True


JOBS = {'bots': job_bots, 'tier': job_tier, 'pack': job_pack, 'xray': job_xray, 'mercy': job_mercy, 'summary': job_summary}

if __name__ == '__main__':
    if len(sys.argv) < 2 or sys.argv[1] not in JOBS:
        print(__doc__)
        sys.exit(2)
    sys.exit(0 if JOBS[sys.argv[1]](sys.argv[2:]) else 3)
