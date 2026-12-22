#!/usr/bin/env python3
"""Bug Restorers: economy simulation (spec docs/09-monetization-economy-2.md).

Two parts, stdlib only, run with `python3 -I`:

1. Measure (slow, cached):  python3 -I tools/sim_economy.py --measure [--n 40] [--procs 4] [--levels A-B or --ids 30,45]
   Plays the human-like bot of tools/sim_players.py on every level of levels_bugs.json and writes
   tools/level_winrates.json. Per level:
     p1          first-try win (free undos as in the game, no boosters, no continue)
     s3, s2      share of first-try wins with 3 stars (moves <= par) / 2 stars (par + 1)
     near        share of fails that are a near miss (<= 5 grime cells or <= 10% of the level's cells left)
     c1 c2 c3    P(win | fail) after the 1st / 2nd / 3rd "Save the attempt" (cumulative), packages in CONTINUE
     lb1 lb3     P(win | fail) with 1 / 3 ladybugs at the fail state
     vac rb      P(win | fail) with a Vacuum (3x3) / a Rainbow bug (one colour) at the fail state
   Pre-level boosters (every 5th level, every boss, every very-hard level):
     ah          first-try win with "Anthill" (+2 charges, see ANTHILL)
     xr          with "X-ray magnifier" (the first 2 moves are the solver's optimal moves)
     un          with +1 undo ("Back in time" bought before the level)
   Boss levels (BOSS_LEVELS): the bundled boss level ("boss": true, seed tuned by gen_levels.py --tune --boss,
   charges >= par + 1 like every level), measured a second time with its own seed stream:
     b_p1 b_ah b_xr b_un b_c1 b_lb3 b_vac b_rb   (as above)

2. Economy (fast):  python3 -I tools/sim_economy.py [--players 1000] [--days 30] [--seed 1]
   1000 players per segment x 30 days: sessions, lives, attempts with the measured win rates, continues,
   boosters, rewarded ads with caps, purchases, rewards from levels / chests / daily / ad systems / pass /
   album / events (rolling calendar of EventCalendar.swift), Museum Fame, login-streak milestones. Writes
   reports/economy_sim.md. All economy numbers live in CFG, read from tools/remote_config_defaults.json
   (explicit constants only where RC has no key). Also a long run (--long-days 90 --long-players 300) and
   --calendar rotation|rc_passes (rc_passes = the 2027-02.. RC schedule: a 30-step pass always running).

3. Blestki (docs/10 4.2, 4.11):  appended to the same report by part 2 (or alone with --blestki-only)
   F2P / minnow players over --blestki-days (240) days: duplicates by the real rarity of cards_bugs.json
   (pack odds of the game, album season of 56 days), the 4 mastery sources (gold frame 2, first boss win 5,
   museum room done 10, weekly masterpiece 10) and a weekly decision "star chest now or save for the Dream"
   (1 500). Targets: median days to 1 500 earned blestki 140-200 (no ads) / 80-120 (ads); a chest opener
   opens the small chest (300) at most every 14 days.
"""
import json
import math
import os
import random
import sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
LEVELS = os.path.join(ROOT, 'BugRestorers', 'Resources', 'levels_bugs.json')
CACHE = os.path.join(HERE, 'level_winrates.json')
REPORT = os.environ.get('BR_SIM_REPORT') or os.path.join(ROOT, 'reports', 'economy_sim.md')   # BR_SIM_REPORT: A/B run
CARDS = os.path.join(ROOT, 'BugRestorers', 'Resources', 'cards_bugs.json')
RC_JSON = os.environ.get('BR_RC_JSON') or os.path.join(HERE, 'remote_config_defaults.json')   # BR_RC_JSON: A/B run on another RC file

# Boss levels (doc section 3): 30 and 45 (introduction), every 25th level from 75, plus every 40th from 220
# (very hard levels of 201+ that are not already a 25th).
BOSS_LAST = 1000   # the bundled levels (round 14: was 500, so bosses 525-1000 were measured as plain levels)
BOSS_LEVELS = sorted({30, 45} | set(range(75, BOSS_LAST + 1, 25)) | set(range(220, BOSS_LAST + 1, 40)))
# Bot seed stream of a measurement (round 14, tools/sim_bots.py --seed): 0 = the seeds of the older caches.
SEED_OFFSET = 0
BOSS_SECOND_STREAM = True


def _seed(lid):
    return lid + SEED_OFFSET * 1000003
# "Save the attempt" packages: (extra charges, ladybugs). Doc section 1.1.
CONTINUE = [(2, 0), (2, 1), (3, 2)]
ANTHILL = 2


# ===========================================================================
# Part 1: measurement with the human-like bot
# ===========================================================================
def _imports():
    sys.path.insert(0, HERE)
    import gen_levels as G  # noqa
    import sim_players as S  # noqa
    return G, S


def _remove_cells(g, solver, cells):
    """One layer off every cell in `cells` (any colour); parts re-split. Returns freed sleeper species."""
    cells = set(cells)
    new_parts, freed = [], []
    for p in g.parts:
        hit = [j for j in p if j in cells]
        if not hit:
            new_parts.append(p)
            continue
        rest = dict(p)
        for j in hit:
            if rest[j] <= 1:
                del rest[j]
                if j in g.sleeper:
                    freed.append(g.sleeper[j])
            else:
                rest[j] -= 1
        if rest:
            new_parts += solver.split(rest)
    g.parts = sorted(new_parts, key=min)
    for s in freed:
        g.charges[s] += 1
    g.moves += 1


def _layers(g):
    return sum(sum(p.values()) for p in g.parts)


def _ladybug(g, solver):
    """Ladybug policy: a cell under which a bug sleeps, else a cell of the smallest group."""
    cand = [j for p in g.parts for j in p if j in g.sleeper and p[j] == 1]
    if not cand:
        p = min(g.parts, key=lambda q: (sum(q.values()), min(q)))
        cand = [min(p)]
    _remove_cells(g, solver, [cand[0]])


def _human_loop(g, rnd, S, Solver, undos, ladybugs=0, banned=None, xray=0):
    """sim_players.play_human from the current state; ladybugs are used only when no bug move is left.
    xray: the next `xray` moves are the solver's optimal moves (if the solver finds one in its node limit)."""
    banned = {} if banned is None else banned
    while not g.won():
        if xray > 0:
            xray -= 1
            try:
                g.solver.nodes = 0
                r = g.solver._ida(g.parts, tuple(g.charges))
            except Exception:
                r = None
            if r:
                sp, i = r[0]
                pi = next(k for k, p in enumerate(g.parts) if i in p)
                e = g.solver.eat(g.parts[pi], sp, i)
                if e:
                    g.play(pi, sp, e, i)
                    continue
        key = tuple(Solver.key(p) for p in g.parts), tuple(g.charges)
        ban = banned.get(key, set())
        m = None
        if rnd.random() < S.SLIP:
            pool = [x for x in g.legal(pruned=False) if len(x[3]) >= 2 and (x[1], x[3]) not in ban]
            if pool:
                m = rnd.choice(pool)
        if m is None:
            m = S.choose_smart(g, rnd, ban)
        if m is None:
            if ladybugs > 0:
                ladybugs -= 1
                _ladybug(g, g.solver)
                continue
            return False, undos
        snap = g.snapshot()
        g.play(m[0], m[1], m[3], m[2])
        if undos > 0 and g.dead_end():
            undos -= 1
            g.restore(snap)
            banned.setdefault(key, set()).add((m[1], m[3]))
    return True, undos


def _clone(g):
    import copy
    h = copy.copy(g)
    h.parts = [dict(p) for p in g.parts]
    h.charges = list(g.charges)
    return h


def _continue_charges(g, n):
    """+n charges to the species whose best move eats the most right now (doc 1.1: the game picks them)."""
    best = []
    for sp in g.allowed:
        m = 0
        for p in g.parts:
            for i in p:
                e = g.solver.eat(p, sp, i)
                if e:
                    m = max(m, len(e))
        best.append((m, -sp, sp))
    best.sort(reverse=True)
    order = [sp for m, _, sp in best if m > 0] or [best[0][2]]
    for k in range(n):
        g.charges[order[k % len(order)]] += 1


def _vacuum(g, solver, w, h):
    best, bw = -1, None
    cells = {j: v for p in g.parts for j, v in p.items()}
    for r0 in range(h - 2):
        for c0 in range(w - 2):
            win = [r * w + c for r in range(r0, r0 + 3) for c in range(c0, c0 + 3) if r * w + c in cells]
            cleared = sum(1 for j in win if cells[j] == 1)
            if cleared > best:
                best, bw = cleared, win
    if bw:
        _remove_cells(g, solver, bw)


def _rainbow(g, solver, colour_of):
    cells = {j: v for p in g.parts for j, v in p.items()}
    by = Counter()
    for j, v in cells.items():
        by[colour_of[j]] += 1 if v == 1 else 0
    col = max(by, key=lambda c: (by[c], -c)) if by else None
    if col is not None:
        _remove_cells(g, solver, [j for j in cells if colour_of[j] == col])


def _fail_branches(g, rnd, S, Solver, undos, lv):
    """Every fail-state rescue from the same fail state. Returns dict of bools."""
    G, _ = _imports()
    out = {}
    w, h = lv['width'], lv['height']
    # continues, cumulative
    c = _clone(g)
    won = False
    for k, (n, lb) in enumerate(CONTINUE):
        if not won:
            _continue_charges(c, n)
            won, undos2 = _human_loop(c, rnd, S, Solver, 0, ladybugs=lb)
        out['c%d' % (k + 1)] = won
    for name, lb in (('lb1', 1), ('lb3', 3)):
        c = _clone(g)
        out[name] = _human_loop(c, rnd, S, Solver, 0, ladybugs=lb)[0]
    c = _clone(g)
    _vacuum(c, c.solver, w, h)
    out['vac'] = _human_loop(c, rnd, S, Solver, 0)[0]
    c = _clone(g)
    _rainbow(c, c.solver, lv['grime'])
    out['rb'] = _human_loop(c, rnd, S, Solver, 0)[0]
    return out


def _slack0(lv):
    v = dict(lv)
    cnt = Counter()
    sol = lv['solution']
    for mv in sol:
        cnt[mv[0]] += 1
    G, _ = _imports()
    v['charges'] = {G.SPECIES[sp]: n for sp, n in cnt.items()}
    return v


def anthill_ranking(lv):
    """Mirror of GameSession.speciesByUse (Swift): the level's squad (playable species with a charges entry, in
    Species.allCases order; ladybug excluded) sorted by how often the stored solution uses them, most first,
    ties by Species index. An empty squad falls back to the species of the solution."""
    G, _ = _imports()
    cnt = Counter(G.SPECIES[mv[0]] for mv in lv['solution'] if G.SPECIES[mv[0]] != 'ladybug')
    squad = [s for s in G.SPECIES if s != 'ladybug' and s in lv['charges']]
    pool = squad if squad else list(cnt)
    return sorted(pool, key=lambda s: (-cnt[s], G.SP_INDEX[s]))


def _anthill(lv):
    """"Anthill" exactly as GameSession.init (Swift): for k in 0..<anthillCharges, +1 charge to
    ranked[k % ranked.count] (ranked = anthill_ranking). With one squad species it gets both charges."""
    v = dict(lv)
    ch = dict(lv['charges'])
    ranked = anthill_ranking(lv)
    for k in range(ANTHILL if ranked else 0):
        sp = ranked[k % len(ranked)]
        ch[sp] = ch.get(sp, 0) + 1
    v['charges'] = ch
    return v


def _measure_variant(lv, n, seed, full=True, pre=True):
    G, S = _imports()
    from gen_levels import Board, Solver, SP_INDEX
    b = Board.from_level(lv)
    allowed = [SP_INDEX[x] for x in lv['charges']]
    solver = Solver.for_board(b, allowed, S.DEAD_END_NODES)
    total_cells = sum(1 for x in lv['grime'] if x >= 0)
    par = lv['par']
    res = Counter()
    wins = fails = 0
    for k in range(n):
        rnd = random.Random(seed * 7919 + k)
        g = S.Game(lv, solver)
        undos = S.free_undos(lv['id'])
        won, left = _human_loop(g, rnd, S, Solver, undos)
        if won:
            wins += 1
            res['s3'] += g.moves <= par
            res['s2'] += g.moves == par + 1
        else:
            fails += 1
            cells_left = sum(len(p) for p in g.parts)
            res['near'] += cells_left <= 5 or cells_left <= 0.1 * total_cells
            res['layers_left'] += _layers(g)
            if full:
                for key, v in _fail_branches(g, rnd, S, Solver, left, lv).items():
                    res[key] += v
    out = {'p1': wins / n, 's3': res['s3'] / max(1, wins), 's2': res['s2'] / max(1, wins)}
    out['near'] = res['near'] / max(1, fails)
    out['left'] = res['layers_left'] / max(1, fails)
    if full:
        for key in ('c1', 'c2', 'c3', 'lb1', 'lb3', 'vac', 'rb'):
            out[key] = res[key] / fails if fails else 1.0
    if pre:
        for name, mk, kw in (('ah', _anthill, {}), ('xr', None, {'xray': 2}), ('un', None, {'undo': 1})):
            lv2 = mk(lv) if mk else lv
            b2 = Board.from_level(lv2)
            s2 = Solver.for_board(b2, [SP_INDEX[x] for x in lv2['charges']], S.DEAD_END_NODES)
            w2 = 0
            for k in range(n):
                rnd = random.Random(seed * 104729 + k)
                g = S.Game(lv2, s2)
                undos = S.free_undos(lv['id']) + kw.get('undo', 0)
                w2 += _human_loop(g, rnd, S, Solver, undos, xray=kw.get('xray', 0))[0]
            out[name] = w2 / n
    return out


def _measure_level(args):
    lv, n = args
    lid = lv['id']
    pre = lid % 5 == 0 or lid in BOSS_LEVELS
    r = {'id': lid, 'diff': lv['difficulty'], 'par': lv['par']}
    r.update(_measure_variant(lv, n, _seed(lid), full=True, pre=pre))
    if lid in BOSS_LEVELS:
        # the bundled level is already the boss version (tools/boss_levels.json); _slack0 is kept for experiments.
        # BOSS_SECOND_STREAM False (tools/sim_bots.py tier --one-boss-stream): the b_* columns repeat the first
        # measurement instead of a second one with its own seeds (bosses are the slowest levels).
        if BOSS_SECOND_STREAM or not lv.get('boss'):
            bv = _measure_variant(lv if lv.get('boss') else _slack0(lv), n, _seed(lid) + 100000, full=True, pre=True)
        else:
            bv = r
        for k in ('p1', 'ah', 'xr', 'un', 'c1', 'c2', 'lb1', 'lb3', 'vac', 'rb', 's3', 'near'):
            r['b_' + k] = bv[k]
    return {k: (round(v, 3) if isinstance(v, float) else v) for k, v in r.items()}


def measure(argv):
    from multiprocessing import Pool
    n = int(_arg(argv, '--n', 40))
    procs = int(_arg(argv, '--procs', 4))
    ids = _arg(argv, '--levels', None)
    levels = json.load(open(LEVELS, encoding='utf-8'))
    if ids:
        a, b = map(int, ids.split('-'))
        levels = [lv for lv in levels if a <= lv['id'] <= b]
    sel = _arg(argv, '--ids', None)          # comma list, e.g. the boss levels after a boss retune
    if sel:
        want = {int(x) for x in sel.split(',')}
        levels = [lv for lv in levels if lv['id'] in want]
    # biggest first, for the pool
    args = sorted([(lv, n) for lv in levels], key=lambda x: -(x[0]['id'] in BOSS_LEVELS) * 1000 - x[0]['id'])
    with Pool(procs) as pool:
        rows = pool.map(_measure_level, args, chunksize=1)
    rows.sort(key=lambda r: r['id'])
    old = {}
    if os.path.exists(CACHE) and (ids or sel):
        old = {r['id']: r for r in json.load(open(CACHE))['levels']}
    for r in rows:
        old[r['id']] = r
    data = {'generated_by': 'python3 -I tools/sim_economy.py --measure --n %d' % n, 'n': n,
            'bot': 'human-like (tools/sim_players.py, 15% slips, free undos on dead end)',
            'continue_packages': CONTINUE, 'anthill_charges': ANTHILL, 'boss_levels': BOSS_LEVELS,
            'levels': [old[k] for k in sorted(old)]}
    with open(CACHE, 'w', encoding='utf-8') as f:
        json.dump(data, f, separators=(',', ':'))
        f.write('\n')
    print('wrote', CACHE, len(data['levels']), 'levels')


def _arg(argv, name, default):
    if name in argv:
        return argv[argv.index(name) + 1]
    return default




# ===========================================================================
# Part 2: economy simulation
# ===========================================================================
# Every economy number is read from tools/remote_config_defaults.json (the RC defaults the game ships, same as
# RCFallbacks.swift). Explicit constants are kept only where RC has no key; each one names the Swift source.
MUSEUM_JSON = os.path.join(ROOT, 'BugRestorers', 'Resources', 'museum.json')


def _load_rc():
    """RC defaults: {key: parsed value} (JSON / NUMBER / BOOLEAN / STRING)."""
    try:
        with open(RC_JSON, encoding='utf-8') as f:
            params = json.load(f).get('parameters', {})
    except (OSError, ValueError):
        return {}
    out = {}
    for k, v in params.items():
        raw = v.get('defaultValue', {}).get('value')
        t = v.get('valueType', 'STRING')
        try:
            if t == 'JSON':
                out[k] = json.loads(raw)
            elif t == 'NUMBER':
                x = float(raw)
                out[k] = int(x) if x.is_integer() else x
            elif t == 'BOOLEAN':
                out[k] = str(raw).lower() == 'true'
            else:
                out[k] = raw
        except (TypeError, ValueError):
            continue
    return out


RC = _load_rc()
RC_USED = set()      # keys actually read (listed in the report)
RC_MISSING = set()   # keys asked for but absent (the default was used)


def _rc_value(key, default):
    if key in RC:
        RC_USED.add(key)
        return RC[key]
    RC_MISSING.add(key)
    return default


def _ad_ladder():
    out = []
    for st in _rc_value('ad_ladder', []):
        rew = {}
        for k, v in st.get('reward', {}).items():
            if k == 'chest':
                rew['chest_daily'] = 1                       # "ad_goal" chest (DailySystems.claimLadderStep)
            elif k == 'boosters':
                n_random = v.get('random', 0)
                named = {b: n for b, n in v.items() if b != 'random'}
                if named:
                    rew['boosters'] = named
                if n_random:
                    rew['boosters_n'] = n_random
            elif k in ('coins', 'gems', 'packs'):
                rew[k] = v
            # week_seal: exclusive-card seal, not an economy resource
        out.append((st['step'], rew))
    return out


def _booster_prices_coins():
    out = {}
    for b in ('ladybug', 'magnifier', 'undo', 'net', 'anthill', 'xray'):
        v = _rc_value('booster_price_' + b, None)
        if v is not None:
            out[b] = v
    return out


def _museum_rooms():
    """[(id, level_from, [task star costs])] of the bundled rooms: stars from RC museum_rooms, tasks = stars x
    RC museum_task_weights (Museum.swift), the lobby has its own task_costs; level ranges from museum.json."""
    weights = _rc_value('museum_task_weights', [0.08, 0.10, 0.11, 0.12, 0.13, 0.14, 0.15, 0.17])
    try:
        with open(MUSEUM_JSON, encoding='utf-8') as f:
            lv = {r['id']: r.get('levels', [1, 1]) for r in json.load(f)['rooms']}
    except (OSError, ValueError, KeyError):
        lv = {}
    out = []
    for i, r in enumerate(_rc_value('museum_rooms', [])):
        stars = int(r.get('stars', 55))
        costs = r.get('task_costs') or [max(1, int(round(stars * w))) for w in weights]
        out.append((r['id'], lv.get(r['id'], [1 + 35 * i])[0], list(costs)))
    return out


_PACKS = _rc_value('pack_odds', {'rarity_weights': [55, 27, 12, 5, 1], 'packs': {}})
_PASS = _rc_value('pass_tracks', {})
_START = _rc_value('economy_start', {'coins': 200, 'lives': 5, 'boosters': {}, 'packs': {}})
_INTER_SEC = 60.0
CFG = {
    # start + levels
    'economy_start': {'coins': _START.get('coins', 200), 'lives': _START.get('lives', 5), 'gems': 0,
                      'boosters': dict(_START.get('boosters', {})), 'packs': dict(_START.get('packs', {}))},
    'reward_level_coins_base': _rc_value('reward_level_coins_base', 10),
    'reward_level_coins_per_star': _rc_value('reward_level_coins_per_star', 5),
    'very_hard_coins_mult': 2,                                   # Economy.swift (no RC key)
    'boss_coins_mult': _rc_value('boss_coins_mult', 3),
    'combo_bonus_cap': _rc_value('combo_bonus_cap', 20), 'combo_bonus_avg': 6,   # avg: model of the bot
    'crumb_coins': 5,                                            # LevelFlowV2 crumbs (no RC key)
    'chest_every': _rc_value('level_chest', {}).get('every', 10),
    'chest': {k: v for k, v in _rc_value('level_chest', {'coins': 50, 'boosters': 1}).items()
              if k in ('coins', 'gems', 'boosters', 'packs')},
    # round 14 (late game): +per_100_levels coins per win for every 100 levels (flat, after the x2 / boss mult,
    # Economy.levelCoinsGrowth), the 10th-level chest grows the same way (level_chest.coins_per_100_levels)
    'level_coins_growth': _rc_value('reward_level_coins_growth', {}),
    'chest_coins_per_100': _rc_value('level_chest', {}).get('coins_per_100_levels', 0),
    'chest_coins_growth_max': _rc_value('level_chest', {}).get('coins_growth_max', 0),
    'boss_first_win': {'gems': 0, 'boosters': 0},
    # Economy.swift: 1 token per win, 2 on hard levels, + RC boss_tokens on a boss's first win
    'tokens_per_win': 1, 'tokens_hard_win': 2, 'tokens_boss_extra': _rc_value('boss_tokens', 3),
    'event_tokens_to_coins': _rc_value('event_tokens_to_coins', 5),
    # lives
    'lives_max': _rc_value('lives_max', 5), 'lives_regen_min': _rc_value('lives_regen_min', 30),
    'lives_refill_cost_coins': _rc_value('lives_refill_cost_coins', 900),
    'gems_lives_refill': _rc_value('gems_lives_refill', 30),
    'vip_extra_lives': _rc_value('vip_extra_lives', 2), 'vip_regen_min': _rc_value('vip_regen_min', 20),
    # save the attempt (continue)
    'continue_cost_coins': _rc_value('continue_cost_coins', 600),
    'continue_coins_max_per_attempt': _rc_value('continue_coins_max_per_attempt', 1),
    'gems_continue_prices': _rc_value('gems_continue_prices', [29, 59, 99]),
    # boosters: coins / gems prices, unlock level
    'booster_price_coins': _booster_prices_coins(),
    'booster_price_gems': _rc_value('gems_booster_prices', {}),
    'booster_unlock': _rc_value('booster_unlock_levels', {}),
    'booster_inventory_cap': _rc_value('booster_inventory_cap', 9),
    'booster_overflow_coins': _rc_value('booster_overflow_coins', 50),
    # ads
    'ads_daily_cap': _rc_value('ads_daily_cap', 15), 'ads_soft_cap': _rc_value('ads_soft_cap', 12),
    'ads_life_daily_cap': _rc_value('ads_life_daily_cap', 3),
    'ads_double_daily_cap': _rc_value('ads_double_daily_cap', 2),
    'ads_continue_per_attempt': _rc_value('ads_continue_per_attempt', 1),
    'ads_continue_first_attempt_only': _rc_value('ads_continue_first_attempt_only', False),
    'ad_ladder': _ad_ladder(),
    'vip_ad_ladder_multiplier': _rc_value('vip_ad_ladder_multiplier', 2),
    'daily_ad_goal_chest': {('boosters_random' if k == 'booster_chance' else k): v
                            for k, v in _rc_value('ad_goal_chest', {}).items()},
    'ad_chest_seals': _rc_value('ad_chest', {}).get('seals', 20),
    'ad_chest': _rc_value('ad_chest', {}).get('reward', {}),
    'ads_inter_min_level': _rc_value('ads_inter_min_level', 25),
    'ads_inter_cooldown_min': _rc_value('ads_inter_cooldown_sec', 300) / _INTER_SEC,
    'ads_inter_daily_cap': _rc_value('ads_inter_daily_cap', 5),
    'ads_inter_after_rewarded_min': _rc_value('ads_inter_after_rewarded_sec', 300) / _INTER_SEC,
    'ads_inter_min_wins_in_session': _rc_value('ads_inter_min_wins_in_session', 2),
    'ecpm_rewarded': 3.0, 'ecpm_inter': 1.2, 'fill': 0.95,        # placeholder revenue model
    # daily reward (7-day cycle) + claim-streak milestones (DailySystems.swift streakMilestones, no RC key)
    'daily_reward': _rc_value('daily_reward_cycle', []),
    'streak_milestones': {14: {'gems': 20, 'packs': {'rare': 1}}, 28: {'gems': 50, 'packs': {'gold': 1}}},
    # daily tasks (DailySystems.makeTasks): win 5 levels, use 3 boosters, watch 1 video; each pays RC values
    'daily_tasks_tokens': _rc_value('daily_tasks_reward', {}).get('tokens_per_task', 4),
    'daily_tasks_coins': _rc_value('daily_tasks_reward', {}).get('coins_per_task', 30),
    'daily_tasks_all_done_gems': _rc_value('daily_tasks_reward', {}).get('all_done_gems', 15),   # bonus chest
    # round 14: three tasks a day from a pool; "watch a video" is a bonus 4th task that does not gate the chest
    'daily_tasks_pool': bool(_rc_value('daily_tasks_pool', {}).get('enabled', False)),
    'daily_tasks_meta_prob': 0.8,                                # model: P(does the non-level task of the day)
    'daily_puzzle_level': _rc_value('ui_reveal_levels', {}).get('daily_puzzle', 60),
    'daily_puzzle_coins': 50, 'daily_puzzle_prob': 0.7,          # GameSessionBridge (no RC key) / model
    # season pass: tiers of LiveEvents.tiers(.pass) (code, not RC pass_tracks which only sets skin_at)
    'pass_model': 'code',
    'pass_steps': 20, 'pass_tokens_per_step': 6,                 # EventCalendar.swift rotation pass (RC passes match)
    'pass_free': {'coins_per_step': _PASS.get('free', {}).get('coins_per_step', 25),
                  'boosters_every': _PASS.get('free', {}).get('booster_every', 5),
                  'gems_total': sum(_PASS.get('free', {}).get('gems_at', {}).values()) or 15,
                  'packs_every': _PASS.get('free', {}).get('rare_pack_every', 10)},
    'pass_gold': {'coins_per_step': _PASS.get('gold', {}).get('coins_per_step', 120),
                  'boosters_every': _PASS.get('gold', {}).get('booster_every', 2),
                  'gems_total': sum(_PASS.get('gold', {}).get('gems_at', {}).values()) or 60, 'skin': True},
    # live events: rolling calendar of EventCalendar.swift (no RC events before 2027-02-01): every ISO week one
    # main event (pass -> puzzle -> pass -> stamp -> pass -> special), a weekend race, double cards Fri-Sun
    # every other week.
    'calendar': 'rotation',
    'rotation': ['pass', 'puzzle', 'pass', 'stamp', 'pass', 'special'],
    'rot_pass_steps': 20, 'rot_pass_tps': 6, 'rot_stamp_wins': 4, 'rot_stamps': 8, 'rot_puzzle_pieces': 25,
    'rot_special_goal': 9, 'rot_race_goal': 15,
    'events_level': _rc_value('ui_reveal_levels', {}).get('events', 17),
    'masterpiece_level': _rc_value('ui_reveal_levels', {}).get('masterpiece', 60),
    'special_play_prob': 0.8,                                    # model: P(plays 1-2 fragments on a day)
    'race_place_if_goal': [0.5, 0.3, 0.2],                       # model of RaceBots: place 1/2/3 when finished
    'gems_race_places': _rc_value('gems_race_places', [10, 5, 0]),
    # album
    'album_cards': 108, 'set_size': 9, 'rarity_weights': _PACKS.get('rarity_weights', [55, 27, 12, 5, 1]),
    'set_reward': {'coins': 300, 'boosters': {'ladybug': 1}},    # overwritten from cards_bugs.json below
    'gems_album_set': _rc_value('gems_album_set', 10),
    'album_complete_reward': {'coins': 10000, 'packs': {'gold': 2}, 'gems': _rc_value('gems_album_complete', 100)},
    'joker_silver_gems': _rc_value('joker_silver_gems', 150),
    'gold_block_last_days': _rc_value('gold_block_last_days', 7),
    # museum (stars -> tasks; decor choice: 2 free, 1 luxury for coins, 1 premium for gems)
    'museum_unlock_level': _rc_value('museum_unlock_level', 4),
    'museum_cash': _rc_value('museum_cash', {'cap': 30, 'from_level': 20, 'vip_mult': 2}),
    'decor_luxury_coins_base': _rc_value('decor_luxury_coins', {}).get('base', 250),
    'decor_luxury_coins_per_level': _rc_value('decor_luxury_coins', {}).get('per_level', 3),
    'decor_luxury_coins_max': _rc_value('decor_luxury_coins', {}).get('max', 0),   # 0 = no cap (round 14: 2400)
    'decor_luxury_want': 0.3, 'decor_coin_reserve': 200, 'decor_luxury_from_level': 13,   # behaviour model
    'decor_premium_gems': _rc_value('decor_premium_gems', 59),
    'decor_premium_prob': {'minnow': 0.03, 'dolphin': 0.08, 'whale': 0.12},
    'wing_levels': _rc_value('museum_wing', {}).get('levels', 50),             # Museum.swift MuseumContent
    'wing_room_stars': _rc_value('museum_wing', {}).get('room_stars', 68),     # (RC museum_wing since round 14)
    'fame_step_coins': _rc_value('fame_step_coins', {}),          # MuseumFame.reward plain steps (round 14)
    'pass_unlock_level': _rc_value('pass_unlock_level', 30),
    # Museum Fame (MuseumFame.swift, no RC key): points per source
    'fame_on': True,
    'fame_points': {'painting': 30, 'task': 10, 'set': 30, 'event': 50},   # MuseumFame.points* (round 14: painting 20 -> 30 as in Swift)
    # VIP
    'vip_daily_gems': _rc_value('vip_daily_gems', 8),
    # Game Center achievements (GameCenterService.swift): gems = RC gems_achievement x tier (1 / 3 / 8 / 20)
    'gems_achievement': _rc_value('gems_achievement', 5),
    # model: a non-payer spends gems he already has on a booster when the level asks for one (gem prices of RC
    # gems_booster_prices; the shop and the level-start popup sell boosters for gems to everybody)
    'f2p_gem_booster_prob': 0.35, 'f2p_gem_reserve': 40,
    # round 9 lives model: out of lives, a non-payer with gems refills with them (LevelStartPopup offers the
    # gem refill to everybody); payers refill with gems (buying a pack if short) or take the lives_out offer
    'f2p_gem_lives_prob': 0.6,
    'payer_gem_lives_prob': {'minnow': 0.35, 'dolphin': 0.6, 'whale': 0.7},
    'lives_out_buy': {'minnow': 0.15},
    # round 9 gem goal of non-payers: the cheapest showcase cosmetic (RC showcase.prices.pedestal / frame, shown
    # with a gem price from showcase.gems_from_level); weekly decision when gems cover price + reserve
    'showcase_gem_prices': sorted(v.get('gems', 10 ** 6) for k, v in _rc_value('showcase', {}).get('prices', {}).items()
                                  if k in ('pedestal', 'frame')) or [250, 300],
    'showcase_gems_from_level': _rc_value('showcase', {}).get('gems_from_level', 25),
    'f2p_showcase_prob': 0.5,
    'lives_out_threshold': next((o.get('threshold', 2) for o in _rc_value('offers', []) if o.get('id') == 'lives_out'), 2),
    'lives_out_segments': next((o.get('segments', []) for o in _rc_value('offers', []) if o.get('id') == 'lives_out'),
                               ['nonpayer', 'minnow', 'lapsed']),
    # photo restore
    'photo_free_per_week': _rc_value('photo_free_per_week', 1), 'photo_extra_gems': _rc_value('photo_extra_gems', 90),
    'skin_price_gems': {k: v for k, v in _rc_value('skin_prices', {'rare': 150, 'epic': 400, 'legendary': 900}).items()
                        if k in ('rare', 'epic', 'legendary')},
    # blestki (= collection stars, docs/10 4.2): pack odds of the game, mastery sources, sinks
    'pack_rules': {k: (v['cards'], v['min_rarity']) for k, v in _PACKS.get('packs', {}).items()}
    or {'single': (1, 1), 'common': (2, 1), 'rare': (4, 3), 'gold': (6, 4)},
    'album_season_days': 7 * _rc_value('album_season_weeks', 8),
    'blestki_sources': _rc_value('blestki_sources', {'gold_frame': 2, 'boss_first_win': 5, 'room_done': 10,
                                                     'masterpiece_done': 10}),
    'museum_room_done': _rc_value('museum_room_done_reward', {'blestki': 10, 'packs': {'common': 1}}),
    'masterpiece_min_wins_week': 20, 'masterpiece_week_prob': 0.7,
    'star_chest': {'small': (300, {'packs': {'rare': 1}, 'boosters': {'ladybug': 1, 'magnifier': 1, 'undo': 1}}),
                   'big': (800, {'packs': {'gold': 1}, 'boosters': {'ladybug': 2, 'magnifier': 2, 'undo': 2}})},
    'dream_price': 1500, 'dream_level': 10, 'dream_share': 0.5, 'big_chest_prob': 0.3,
    # share of finished paintings that get the gold frame (11-12 of 12 stars). docs/10 4.2 assumes ~50% (players
    # replay for 3 stars); None = only the bot's first-try stars (s3 0.2-0.36, no replays: a lower bound).
    # Replays that do not raise stars pay 0 coins / tokens and count for nothing (Economy.swift), so replays are
    # not modelled as a source at all.
    'gold_frame_share': 0.5,
    # ---- round 14 (reports/balance_r14.md): things the game does that the sim did not model
    # Economy.paintingReward: 400 coins + 1 magnifier when the 4th fragment of a painting is restored for the
    # first time. Levels 501-1000 show the same 125 paintings again (`completedPaintings` already holds them), so
    # the chest and the painting fame stop at level 500.
    'painting_reward': {'coins': 400, 'boosters': {'magnifier': 1}}, 'painting_unique_levels': 500,
    # boss mercy (LevelFlowV2.bossMercyAvailable): +1 charge after N fails in a row, once per boss; RC
    # boss_mercy_levels: boss -> fails after which the charge comes on every attempt until the win.
    'boss_mercy_after_fails': _rc_value('boss_mercy_after_fails', 4),
    'boss_mercy_levels': {int(k): v for k, v in _rc_value('boss_mercy_levels', {}).items()},
    'mercy_share_of_anthill': 0.8,     # model: logit gain of +1 charge as a share of the Anthill's (+2); the
                                       # 3 bosses measured with tools/sim_bots.py mercy give 0.6 / 0.84 / 0.93
    # ---- round 14 late-game proposals (meeting item 14); 0 / None = the shipped game
    'level_coins_per_100': 0, 'level_coins_growth_cap': 40,     # + per_100 * (level // 100) coins per win
    'chest_coins_per_100_extra': 0,                             # variant knob on top of RC level_chest growth
    'decor_luxury_cap': None,                                   # price ceiling of the luxury decor
    'room_gold_pack_every': 0,                                  # every k-th finished room: + 1 gold pack
    'fame_step_coins_per_level': 0,                             # plain fame steps: + this * fame level coins
}
MUSEUM_ROOMS = _museum_rooms()


def _card_rarity():
    """Rarity of album card k (set k // 9, the 12 sets of cards_bugs.json, weekly cards excluded) and the set
    rewards of the file."""
    try:
        with open(CARDS, encoding='utf-8') as f:
            data = json.load(f)
        sets = [s['id'] for s in data['sets']]
        rewards = [s.get('reward') for s in data['sets']]
        by = {sid: [c['rarity'] for c in data['cards'] if c.get('setId') == sid] for sid in sets}
        out = [r for sid in sets for r in by[sid][:CFG['set_size']]]
        if rewards and all(rewards):
            CFG['set_reward'] = rewards[0]
            CFG['set_rewards'] = rewards
        return out[:CFG['album_cards']] if len(out) >= CFG['album_cards'] else None
    except (OSError, ValueError, KeyError):
        return None


CARD_RARITY = _card_rarity() or [1 + (k % 9) // 3 for k in range(CFG['album_cards'])]
CARDS_BY_RARITY = {r: [k for k, x in enumerate(CARD_RARITY) if x == r] for r in range(1, 6)}


# ---- Museum Fame (MuseumFame.swift): thresholds and level rewards
FAME_MAX = 50


def fame_cost(level):
    if level < 1 or level >= FAME_MAX:
        return 0
    v = 70.0
    for k in range(1, level):
        v *= 1.15 if k < 9 else (1.03 if k < 24 else 1.02)
    return int(round(v / 5)) * 5


FAME_THRESH = [0, 0]
for _l in range(2, FAME_MAX + 1):
    FAME_THRESH.append(FAME_THRESH[-1] + fame_cost(_l - 1))


def fame_level(points):
    lv = 1
    while lv < FAME_MAX and points >= FAME_THRESH[lv + 1]:
        lv += 1
    return lv


def fame_reward(level):
    """MuseumFame.reward(for:): every 10th a showcase frame + 500 coins (assumed: unowned frames exist),
    every 5th rare pack + 15 gems + coins, else by level % 4. Plain steps grow with RC `fame_step_coins`
    (round 14; without the key: the old flat 50 + 5 x level / 50 coins)."""
    if level < 2 or level > FAME_MAX:
        return {}
    # round 14: coin amounts as in MuseumFame.reward(for:) (the sim had 300 + 10L / 100 + 10L)
    if level % 10 == 0:
        return {'coins': 500, 'frames': 1}
    if level % 5 == 0:
        return {'packs': {'rare': 1}, 'gems': 15, 'coins': 150 + 5 * level}
    fs = CFG['fame_step_coins']
    base = fs.get('base', 50)
    legacy = ['ladybug', 'magnifier', 'undo']
    m = level % 4
    grow = CFG.get('fame_step_coins_per_level', 0) * level
    if m == 0:
        return {'boosters': {legacy[(level // 4) % 3]: 1}}
    if m == 1:
        return {'packs': {'common': 1}}
    if m == 2:
        return {'coins': base + fs.get('per_level', 5) * level + grow}
    return {'gems': 5, 'coins': base + fs.get('gem_step_per_level', 0) * level + grow}

# Segment behaviour. share = share of DAU (for weighted ARPDAU); the rest are knobs of the behaviour model.
# ---- docs/09 sections 12-13, 17 ("конфетка"): read from the RC JSON so the sim follows the game.
TREATS = {
    'on': True,
    'streak_thresholds': [3, 6, 10],          # Boosters.swift streakTierThresholds: net / anthill / ladybug
    # the Net stays on from 3 wins; the Anthill comes at 6 and then every 12th win of the streak (6, 18, 30...),
    # the Ladybug at 10 and then every 10th (10, 20, 30...): gifts are moments, not a permanent buff.
    'anthill_every': 12, 'ladybug_every': 10,
    'wheel': _rc_value('lucky_wheel', {}),
    'surprise': _rc_value('surprise_chest', {}),
    'foil': _rc_value('foil_cards', {'chance': 0.04, 'min_rarity': 2, 'blestki_bonus': 2}),
    'near_miss': _rc_value('near_miss_offer', {}),
    'near_miss_buy': {'minnow': 0.06, 'dolphin': 0.12, 'whale': 0.2},   # P(buy | offer shown)
    'lb_weekly': _rc_value('lb_weekly_reward', {'top_pct': 10, 'reward': {'gems': 30}}),
    'gc_share': 0.6,                           # players signed in to Game Center
}


def _weighted(rnd, items):
    tot = sum(max(0, i['weight']) for i in items)
    x = rnd.random() * tot
    for i, it in enumerate(items):
        x -= max(0, it['weight'])
        if x < 0:
            return i
    return len(items) - 1


def _reward_ok(p, rew):
    return all(p.level >= CFG['booster_unlock'].get(b, 0) for b in rew.get('boosters', {}))


def wheel_day(p, day, d):
    w = TREATS['wheel']
    if not TREATS['on'] or not w or p.level < w.get('min_level', 6):
        return
    spins = 1
    for _ in range(w.get('ad_spins', 0)):
        if wants_ad(p, 0.6) and watch_ad(p, 'wheel', day, d, voluntary=True):
            spins += 1
    for _ in range(spins):
        secs = w['sectors']
        i = _weighted(p.rnd, secs)
        if w.get('pity') and p.wheel_since_big + 1 >= w['pity']:
            i = next((k for k, s in enumerate(secs) if s.get('big')), i)
        big = secs[i].get('big', False)
        p.wheel_since_big = 0 if big else p.wheel_since_big + 1
        p.earn(secs[i]['reward'], 'wheel')
        d['wheel_spins'] += 1


def surprise_chest(p, lid):
    c = TREATS['surprise']
    if not TREATS['on'] or not c or lid < c.get('min_level', 15) or (lid - c.get('offset', 0)) % c.get('every', 10):
        return
    pool = [x for x in c['pool'] if _reward_ok(p, x['reward'])]
    for _ in range(max(1, c.get('rolls', 1))):
        if not pool:
            break
        x = pool.pop(_weighted(p.rnd, pool))
        p.earn(x['reward'], 'surprise_chest')


SEGMENTS = {
    'f2p_noads':  dict(share=0.30, sessions=(2, 4), session_min=(6, 10), skill=0.0, ad_appetite=(0, 0),
                       ad_need=0.05, pay=False, coin_continue=0.35, gem_continue=0.0, buy_gems=0.0,
                       lives_wait=True, iap={}),
    'f2p_ads':    dict(share=0.63, sessions=(2, 5), session_min=(6, 10), skill=0.0, ad_appetite=(3, 12),
                       ad_need=0.8, pay=False, coin_continue=0.35, gem_continue=0.0, buy_gems=0.0,
                       lives_wait=True, iap={}),
    'minnow':     dict(share=0.05, sessions=(3, 5), session_min=(7, 12), skill=0.1, ad_appetite=(1, 6),
                       ad_need=0.5, pay=True, coin_continue=0.5, gem_continue=0.5, buy_gems=0.2,
                       lives_wait=True,
                       iap={'starter_pack': 0.55, 'no_ads': 0.2, 'pass_gold': 0.12, 'vip_monthly': 0.03}),
    'dolphin':    dict(share=0.016, sessions=(3, 5), session_min=(8, 13), skill=0.15, ad_appetite=(0, 3),
                       ad_need=0.3, pay=True, coin_continue=0.6, gem_continue=0.7, buy_gems=0.35,
                       lives_wait=False,
                       iap={'starter_pack': 0.8, 'no_ads': 0.35, 'pass_gold': 0.6, 'vip_monthly': 0.25,
                            'vip_yearly': 0.05, 'skin_epic': 0.4, 'joker': 0.35, 'photo': 0.3}),
    'whale':      dict(share=0.004, sessions=(3, 6), session_min=(9, 15), skill=0.2, ad_appetite=(0, 1),
                       ad_need=0.1, pay=True, coin_continue=0.8, gem_continue=0.85, buy_gems=0.5,
                       lives_wait=False,
                       iap={'starter_pack': 0.9, 'no_ads': 0.5, 'pass_gold': 0.95, 'vip_monthly': 0.3,
                            'vip_yearly': 0.35, 'skin_epic': 0.9, 'skin_legendary': 0.5, 'joker': 0.8,
                            'photo': 0.6}),
}
GEM_PACKS = [(0.99, 80), (4.99, 440), (9.99, 930), (19.99, 1950), (49.99, 5000), (99.99, 10100)]
PACK_BY_SEG = {'minnow': [0, 1], 'dolphin': [1, 2, 3], 'whale': [3, 4, 5]}
PRICES = {'starter_pack': 1.99, 'no_ads': 4.99, 'pass_gold': 4.99, 'vip_monthly': 7.99, 'vip_yearly': 49.99,
          'lives_unlimited_1h': 0.99}
BOSS_KEYS = ('p1', 'ah', 'xr', 'un', 'c1', 'c2', 'lb1', 'lb3', 'vac', 'rb', 's3', 'near')
BOOSTERS = ['ladybug', 'magnifier', 'undo', 'net', 'anthill', 'xray', 'vacuum', 'rainbow']


def sigmoid(x):
    return 1 / (1 + math.exp(-x))


def logit(p):
    p = min(0.995, max(0.005, p))
    return math.log(p / (1 - p))


class LevelTable:
    """Per-level probabilities from tools/level_winrates.json, gaps filled from the nearest measured level."""

    def __init__(self, path=CACHE, bosses=True):
        data = json.load(open(path, encoding='utf-8'))
        self.boss = set(data['boss_levels']) if bosses else set()
        rows = {r['id']: r for r in data['levels']}
        levels = {lv['id']: lv for lv in json.load(open(LEVELS, encoding='utf-8'))}
        try:
            btable = json.load(open(os.path.join(HERE, 'boss_levels.json'), encoding='utf-8'))
        except (OSError, ValueError):
            btable = {}
        self.n = max(rows)
        self.L = {}
        pre = sorted(k for k, r in rows.items() if 'ah' in r)
        for lid in range(1, self.n + 1):
            r = dict(rows[lid])
            r['cells'] = sum(1 for x in levels[lid]['grime'] if x >= 0)
            r['boss'] = lid in self.boss
            if not bosses:
                r.pop('b_p1', None)
            if 'ah' not in r:
                near = min(pre, key=lambda k: (abs(k - lid), k))
                q = rows[near]
                for k in ('ah', 'xr', 'un'):
                    r[k] = sigmoid(logit(r['p1']) + logit(q[k]) - logit(q['p1']))
            if r['boss']:
                # boss version: the bundled boss level (seed tuned by gen_levels.py --tune --boss). Old caches
                # measured b_* on a slack-0 copy; then pick the variant closer to the 30% aim with Anthill >= 50%.
                if levels[lid].get('boss'):
                    cands = [(btable.get(str(lid), {}).get('variant', 'bundled'),
                              {k: r.get('b_' + k, r[k]) for k in BOSS_KEYS})]
                else:
                    cands = [('slack0', {k: r['b_' + k] for k in BOSS_KEYS})]
                    if r['diff'] >= 1:
                        cands.append(('as_is', {k: r[k] for k in BOSS_KEYS}))
                ok_ = [c for c in cands if c[1]['ah'] >= 0.5] or cands
                name, vals = min(ok_, key=lambda c: abs(c[1]['p1'] - 0.27))
                r.update(vals)
                r['boss_variant'] = name
            self.L[lid] = r

    def get(self, lid):
        """Levels past the bundled ones (the game generates them) reuse the last 100 bundled rows; a boss of
        the extended table (every 25th from 75, every 40th from 220) takes a boss row, other levels a plain row."""
        if lid <= self.n:
            return self.L[lid]
        first = max(1, self.n - 99)
        base = first + (lid - first) % (self.n - first + 1)
        boss = bool(self.boss) and ((lid - 75) % 25 == 0 or (lid - 220) % 40 == 0)
        pool = [k for k in range(first, self.n + 1) if self.L[k]['boss'] == boss] or [base]
        return self.L[min(pool, key=lambda k: (abs(k - base), k))]


class Player:
    def __init__(self, seg, rnd):
        self.seg, self.S, self.rnd = seg, SEGMENTS[seg], rnd
        st = CFG['economy_start']
        self.level = 1
        self.coins, self.gems, self.lives = st['coins'], st['gems'], st['lives']
        self.boost = Counter(st['boosters'])
        self.stars = 0
        self.skill = rnd.gauss(self.S['skill'], 0.45)
        self.attempts_on = 0
        self.spend = Counter()          # $ by product
        self.gem_sink = Counter()       # gems by sink
        self.gem_src = Counter()
        self.coin_sink = Counter()
        self.coin_src = Counter()
        self.boost_src = Counter()
        self.boost_use = Counter()
        self.vip_until = -1
        self.no_ads = False
        self.payer = False
        self.ad_chest = 0
        self.tokens = 0
        self.pass_gold = False
        self.cards = Counter()
        self.blestki = 0                # balance
        self.blestki_earned = 0         # earned since install (the "from zero, no spending" clock)
        self.blestki_src = Counter()
        self.blestki_1500_day = None
        self.best = {}                  # level -> stars of the first win
        self.rooms_done = 0
        self.dreamer = None             # decided at dream_level
        self.dreams = []                # days a 1 500 item was bought
        self.chests = []                # (day, kind)
        self.wins_week = 0
        self.streak = 0                 # first-try win streak (streak tier gifts)
        self.wheel_since_big = 0
        self.near_miss_day = -1
        self.daily_day = 0
        self.lives_t = 0.0              # minutes of the current life timer
        self.minute = 0.0
        self.unlimited_until = -1.0
        self.lives_out_day, self.lives_out_dkey = 0, -1
        self.showcase_owned = 0
        self.log = []
        # round 14 instrumentation (tools/sim_matrix.py)
        self.lives_lost = 0
        self.fail_run = 0               # fails in a row on the current level
        self.stuck = []                 # (day, level) where the 5th fail in a row happened
        self.walls = []                 # (day, level, attempts) levels that took >= 10 attempts
        self.reward_events = Counter()  # reward moments by source (everything except the plain level coins)
        self.purchases = []             # (day, level, product, usd)
        self.triggers = {}              # first "reason to pay": name -> (day, level)
        self.mercy_used = set()
        self.boss_fails = Counter()
        self.day = 0
        # v3: fame, museum, live events, login streak, album
        self.fame = 0
        self.fame_prestige = 0
        self.fame_lv = 1
        self.fame_src = Counter()
        self.fame_frames = 0
        self.stars_spent = 0
        self.tasks = 0
        self.room_i = 0                 # index of the room being repaired (bundled rooms, then wings)
        self.room_task = 0              # tasks done in it
        self.museum_intro = False
        self.tokens_conv = 0            # event tokens converted to coins (no pass running)
        self.events_done = Counter()    # completed live events by type
        self.ev = {}                    # progress of the running events {key: value}
        self.double_cards = False
        self.login_streak = 0
        self.sets_total = 0             # sets completed since install (all seasons)
        self.albums_done = 0
        self.week_phase = rnd.randrange(7)          # weekday of install (0 = Monday)
        self.rot_phase = rnd.randrange(len(CFG['rotation']))  # rotation index of the install week
        self.pass_tokens = 0            # tokens of the running pass
        self.pass_claimed = 0
        self.pass_key = None
        self.ach = set()                # Game Center achievements reached
        self.three_stars = 0
        self.race_wins = 0
        self.puzzle_days = 0
        for pk, n in st.get('packs', {}).items():
            for _ in range(n):
                self.open_pack(pk)

    # ---- helpers
    def vip(self, day):
        return day <= self.vip_until

    def lives_max(self, day):
        return CFG['lives_max'] + (CFG['vip_extra_lives'] if self.vip(day) else 0)

    def regen(self, minutes, day):
        per = CFG['vip_regen_min'] if self.vip(day) else CFG['lives_regen_min']
        if self.lives >= self.lives_max(day):
            self.lives_t = 0
            return
        self.lives_t += minutes
        while self.lives_t >= per and self.lives < self.lives_max(day):
            self.lives += 1
            self.lives_t -= per

    def trigger(self, name):
        """First moment a reason to pay shows up (name -> (day, level))."""
        if name not in self.triggers:
            self.triggers[name] = (self.day, self.level)

    def buy(self, product, usd):
        self.spend[product] += usd
        self.purchases.append((self.day, self.level, product, usd))

    def earn(self, bundle, src):
        if bundle and src not in ('level', 'ad_double', 'tokens_to_coins', 'booster_overflow', 'iap'):
            self.reward_events[src] += 1
        for k, v in bundle.items():
            if k == 'coins':
                self.coins += v
                self.coin_src[src] += v
            elif k == 'gems':
                self.gems += v
                self.gem_src[src] += v
            elif k == 'boosters':
                if isinstance(v, int):
                    for _ in range(v):
                        self.add_booster(self.rnd.choice(self.unlocked_boosters(free=True)), src)
                else:
                    for b, n in v.items():
                        for _ in range(n):
                            self.add_booster(b, src)
            elif k == 'packs':
                for p, n in v.items():
                    for _ in range(n):
                        self.open_pack(p)
            elif k == 'boosters_random':
                if self.rnd.random() < v:
                    self.add_booster(self.rnd.choice(self.unlocked_boosters(free=True)), src)
            elif k == 'boosters_n':
                for _ in range(v):
                    self.add_booster(self.rnd.choice(self.unlocked_boosters(free=True)), src)
            elif k == 'frames':
                self.fame_frames += v

    def unlocked_boosters(self, free=False):
        out = [b for b in BOOSTERS if self.level >= CFG['booster_unlock'][b]]
        if free:  # free drops never give the rainbow bug before 130 and are weighted to the cheap ones
            out = [b for b in out if b != 'rainbow'] or ['ladybug']
        return out or ['ladybug']

    def add_booster(self, b, src):
        if self.boost[b] < CFG['booster_inventory_cap']:
            self.boost[b] += 1
            self.boost_src[src] += 1
        else:
            self.coins += CFG['booster_overflow_coins']
            self.coin_src['booster_overflow'] += CFG['booster_overflow_coins']

    def open_pack(self, p):
        """Like Album.openPack: rarity by weights, the last card of the pack at least min_rarity, a duplicate
        gives blestki = its rarity."""
        n, min_r = CFG['pack_rules'][p]
        if self.double_cards:            # "double cards" live event (Album.cardsPerPack)
            n *= 2
        w = CFG['rarity_weights']
        for i in range(n):
            lo = min_r if i == n - 1 else 1
            r = self.rnd.choices(range(lo, 6), weights=w[lo - 1:])[0]
            pool = CARDS_BY_RARITY.get(r) or next(CARDS_BY_RARITY[x] for x in (r - 1, r + 1, r - 2, r + 2, 1)
                                                   if CARDS_BY_RARITY.get(x))
            c = self.rnd.choice(pool)
            fo = TREATS['foil']
            if TREATS['on'] and r >= fo.get('min_rarity', 2) and self.rnd.random() < fo.get('chance', 0):
                self.earn_blestki(fo.get('blestki_bonus', 2), 'foil')
            if self.cards[c] > 0:
                self.earn_blestki(CARD_RARITY[c], 'duplicates')
            self.cards[c] += 1

    def add_fame(self, n, src):
        """MuseumFame.add + claimAll: every reached level's reward is granted at once."""
        if not CFG.get('fame_on') or n <= 0:
            return
        self.fame += n
        self.fame_src[src] += n
        new = fame_level(self.fame)
        while self.fame_lv < new:
            self.fame_lv += 1
            self.earn(fame_reward(self.fame_lv), 'fame')
        # prestige past level 50 (MuseumFame.prestigeStep 500 fame -> a gold pack)
        pres = max(0, self.fame - FAME_THRESH[FAME_MAX]) // 500 if self.fame_lv >= FAME_MAX else 0
        while self.fame_prestige < pres:
            self.fame_prestige += 1
            self.earn({'packs': {'gold': 1}}, 'fame')

    def add_tokens(self, n, day):
        """LiveEvents.onTokens: tokens feed the running pass, else convert to coins (RC event_tokens_to_coins)."""
        if n <= 0:
            return
        if self.pass_key is not None:
            self.pass_tokens += n
            self.tokens += n
        else:
            c = n * CFG['event_tokens_to_coins']
            self.tokens_conv += n
            if c:
                self.earn({'coins': c}, 'tokens_to_coins')

    def earn_blestki(self, n, src):
        if n <= 0:
            return
        self.blestki += n
        self.blestki_earned += n
        self.blestki_src[src] += n

    def buy_gems(self, need, day, why):
        """Buy the smallest pack of the segment's range that covers `need`. Returns True if bought."""
        opts = PACK_BY_SEG.get(self.seg)
        if not opts:
            return False
        for i in opts:
            price, gems = GEM_PACKS[i]
            first = ('gems%d' % i) not in self.spend
            got = gems * (2 if first else 1)
            if got >= need or i == opts[-1]:
                self.buy('gems%d' % i, price)
                self.spend['_gems_for_' + why] += price
                self.gems += got
                self.gem_src['iap'] += got
                self.payer = True
                return True
        return False

    def spend_gems(self, n, sink, day, buy_prob):
        if self.gems < n:
            if not self.S['pay'] or self.rnd.random() >= buy_prob or not self.buy_gems(n - self.gems, day, sink):
                return False
        self.gems -= n
        self.gem_sink[sink] += n
        return True


# Reward moments that come from playing levels (the others come once a day: login, wheel, tasks, ads, VIP).
PLAY_REWARDS = ('chest', 'painting', 'surprise_chest', 'fame', 'room_done', 'pass', 'pass_gold', 'album',
                'album_complete', 'events', 'race', 'star_chest', 'achievements')


def simulate(players=1000, days=30, seed=1, table=None, cfg_over=None):
    if cfg_over:
        CFG.update(cfg_over)
    T = table or LevelTable()
    out = {}
    for seg in SEGMENTS:
        rnd = random.Random(seed * 31 + list(SEGMENTS).index(seg))
        res = [run_player(seg, random.Random(rnd.random()), T, days) for _ in range(players)]
        out[seg] = res
    return out


def run_player(seg, rnd, T, days):
    p = Player(seg, rnd)
    S = p.S
    daylog = []
    p.boss_stats = Counter()
    for day in range(1, days + 1):
        d = Counter()
        p.day_log = d
        p.day = day
        p.ads_today = 0
        p.ads_life = 0
        p.ads_double = 0
        p.inter_today = 0
        p.ladder_claimed = 0
        start_level = p.level
        boost_used_start = sum(p.boost_use.values())
        # overnight: lives full
        p.regen(8 * 60, day)
        # live events of the day (rolling calendar), before any win of the day
        events_day_start(p, day)
        # daily reward (RC daily_reward_cycle, 7 days) + claim-streak milestones (day 14 / 28)
        p.login_streak += 1
        cyc = CFG['daily_reward']
        p.earn(cyc[(day - 1) % len(cyc)], 'daily')
        ms = CFG['streak_milestones'].get((p.login_streak - 1) % 28 + 1)   # repeats every 28 days
        if ms:
            p.earn(ms, 'streak_milestone')
        if p.vip(day):
            p.earn({'gems': CFG['vip_daily_gems']}, 'vip')
        # scheduled IAP decisions
        scheduled_iap(p, day)
        wheel_day(p, day, d)
        if TREATS['on'] and day % 7 == 0 and rnd.random() < TREATS['gc_share'] * TREATS['lb_weekly']['top_pct'] / 100:
            p.earn(TREATS['lb_weekly']['reward'], 'lb_weekly')
        n_sess = rnd.randint(*S['sessions'])
        gaps = sorted(rnd.uniform(0, 14 * 60) for _ in range(n_sess))
        last = 0.0
        appetite = rnd.randint(*S['ad_appetite']) if S['ad_appetite'][1] else 0
        if p.no_ads and S['ad_appetite'][1] == 0:
            appetite = 0
        wins_today = 0
        for si, t in enumerate(gaps):
            p.regen(t - last, day)
            last = t
            budget = rnd.uniform(*S['session_min'])
            used, w, stuck = play_session(p, T, day, budget, d)
            wins_today += w
            last += used
            if stuck:
                d['stuck_sessions'] += 1
            # voluntary ladder views at the end of the session (spread over the day)
            want = appetite * (si + 1) // n_sess - p.ads_today
            for _ in range(max(0, want)):
                if not watch_ad(p, 'ladder', day, d, voluntary=True):
                    break
        # daily puzzle (from level 60): 50 coins for the first solve of the day
        if p.level >= CFG['daily_puzzle_level'] and rnd.random() < CFG['daily_puzzle_prob']:
            p.earn({'coins': CFG['daily_puzzle_coins']}, 'daily_puzzle')
            p.puzzle_days += 1
        # daily tasks (DailySystems.makeTasks, shown from the "today" reveal level 9): win 5 levels, use 3
        # boosters, watch 1 rewarded video; each pays tokens_per_task tokens + coins_per_task coins
        if p.level >= 9:
            if CFG['daily_tasks_pool']:
                # round 14: 3 tasks from the pool. Model: two "play" tasks (5 wins; 3 wins / stars / first try)
                # and one meta task (wheel, greenhouse, museum, puzzle...) done on most played days.
                core = (wins_today >= 5) + (wins_today >= 3) + (wins_today >= 1 and
                                                               rnd.random() < CFG['daily_tasks_meta_prob'])
                bonus = 1 if (p.ads_today >= 1 and not p.vip(day)) else 0      # the 4th task: a video
            else:
                core = (wins_today >= 5) + (sum(p.boost_use.values()) - boost_used_start >= 3) + (p.ads_today >= 1)
                bonus = 0
            for _ in range(core + bonus):
                p.add_tokens(CFG['daily_tasks_tokens'], day)
                p.earn({'coins': CFG['daily_tasks_coins']}, 'daily_tasks')
            if core >= 3:                                        # DailySystems.claimTasksBonus (all_done_gems)
                p.earn({'gems': CFG['daily_tasks_all_done_gems']}, 'daily_tasks')
                d['tasks_chest'] = 1
            d['tasks_done'] = core
        events_day_end(p, day)
        pass_progress(p, day)
        album_check(p, day)
        museum(p, day)
        blestki_day(p, day)
        achievements(p, day, d)
        showcase_goal(p, day, d)
        # round 14: running totals for day snapshots (tools/sim_matrix.py)
        d['t_boost_used'] = sum(p.boost_use.values())
        d['t_rewards'] = sum(p.reward_events.values())
        d['t_rewards_play'] = sum(p.reward_events[k] for k in PLAY_REWARDS)
        d['t_coin_in'] = sum(p.coin_src.values())
        d['t_coin_out'] = sum(p.coin_sink.values())
        d['t_gem_in'] = sum(p.gem_src.values())
        d['t_gem_out'] = sum(p.gem_sink.values())
        d['t_usd'] = sum(v for k, v in p.spend.items() if not k.startswith('_'))
        d['t_rooms'] = p.rooms_done
        d['t_blestki'] = p.blestki_earned
        d['levels'] = p.level - start_level
        d['wins'] = wins_today
        d['coins'] = p.coins
        d['gems'] = p.gems
        d['boosters'] = sum(p.boost.values())
        d['lives'] = p.lives
        d['level'] = p.level
        d['ads'] = p.ads_today
        d['inter'] = p.inter_today
        d['stars'] = p.stars - p.stars_spent
        d['fame_lv'] = p.fame_lv
        d['sets'] = len(getattr(p, 'sets_done', ()))
        d['sets_total'] = p.sets_total
        d['tokens_conv'] = p.tokens_conv
        daylog.append(d)
    return p, daylog


def showcase_goal(p, day, d):
    """Round 9: a non-payer's gem goal. Once a week he buys the cheapest showcase cosmetic he does not own
    yet (pedestal, then frame) when his gems cover its price + the reserve kept for a rescue."""
    if p.S['pay'] or day % 7 != 5 or p.level < CFG['showcase_gems_from_level']:
        return
    prices = CFG['showcase_gem_prices']
    price = prices[min(p.showcase_owned, len(prices) - 1)]
    if p.gems >= price + CFG['f2p_gem_reserve'] and p.rnd.random() < CFG['f2p_showcase_prob']:
        p.spend_gems(price, 'showcase', day, 0)
        p.showcase_owned += 1
        d['showcase_bought'] += 1


def scheduled_iap(p, day):
    S, rnd = p.S, p.rnd
    iap = S['iap']
    if not iap:
        return
    if day <= 3 and 'starter_pack' in iap and 'starter_pack' not in p.spend and p.level >= 5:
        if rnd.random() < iap['starter_pack'] / 3:
            p.buy('starter_pack', PRICES['starter_pack'])
            p.payer = True
            # round 14: the contents of ProductID.starterPack in Products.swift (the sim had 1 500 coins and
            # anthill 1 / ladybug 2 / undo 2)
            p.earn({'coins': 2000, 'gems': 50, 'boosters': {'ladybug': 3, 'magnifier': 3, 'undo': 3},
                    'packs': {'rare': 1}}, 'iap')
            p.unlimited_until = day + 0.08
    if 'no_ads' in iap and not p.no_ads and p.level >= 25 and rnd.random() < iap['no_ads'] / 20:
        p.no_ads = True
        p.buy('no_ads', PRICES['no_ads'])
    # gold pass: decided in the first 3 days of a running pass (from level 40)
    if p.pass_key is not None and p.level >= 40 and not p.pass_gold and day - p.pass_start < 3:
        if rnd.random() < iap.get('pass_gold', 0) / 2:
            p.pass_gold = True
            p.buy('pass_gold', PRICES['pass_gold'])
            p.pass_bought_tokens = p.tokens
    if p.level >= 40 and p.vip_until < day:
        if rnd.random() < iap.get('vip_yearly', 0) / 10:
            p.vip_until = 10 ** 6
            p.buy('vip_yearly', PRICES['vip_yearly'])
        elif rnd.random() < iap.get('vip_monthly', 0) / 10:
            p.vip_until = day + 29
            p.buy('vip_monthly', PRICES['vip_monthly'])
    # cosmetics / collection / viral (gems): weekly decision
    if day % 7 == 3:
        for key, sink, price in (('skin_epic', 'skins', CFG['skin_price_gems']['epic']),
                                 ('skin_legendary', 'skins', CFG['skin_price_gems']['legendary']),
                                 ('photo', 'photo', CFG['photo_extra_gems'])):
            if rnd.random() < iap.get(key, 0) / 2:
                p.spend_gems(price, sink, day, 0.9)


LEGACY_BOOSTERS = ['ladybug', 'magnifier', 'undo']


def pass_tier(k, steps, gold):
    """LiveEvents.tiers(.pass): free / gold reward of step k (code, not RC pass_tracks)."""
    lb = LEGACY_BOOSTERS
    if not gold:
        if k % 10 == 0:
            return {'packs': {'rare': 1}}
        if k % 5 == 0:
            return {'packs': {'common': 1}, 'gems': 5}
        if k % 3 == 0:
            return {'boosters': {lb[(k // 3) % 3]: 1}}
        return {'coins': 50 + 5 * k}
    if k == steps or k % 10 == 0:
        return {'packs': {'gold': 1}}
    if k % 5 == 0:
        return {'packs': {'rare': 1}, 'gems': 15}
    if k % 2 == 0:
        return {'boosters': {lb[k % 3]: 2}}
    return {'coins': 150}


def pass_progress(p, day):
    """Running pass: tokens -> steps; tiers are claimed once the pass is revealed (pass_unlock_level)."""
    if p.pass_key is None or p.level < CFG['pass_unlock_level']:
        return
    st, tps = p.pass_steps, p.pass_tps
    steps = min(st, p.pass_tokens // tps)
    for k in range(p.pass_claimed + 1, steps + 1):
        if CFG['pass_model'] == 'code':
            p.earn(pass_tier(k, st, False), 'pass')
            if p.pass_gold:
                p.earn(pass_tier(k, st, True), 'pass_gold')
        else:   # RC pass_tracks shape (kept for the RC 1.2 baseline)
            fr = CFG['pass_free']
            p.earn({'coins': fr['coins_per_step']}, 'pass')
            if k % fr['boosters_every'] == 0:
                p.earn({'boosters': 1}, 'pass')
            if k % fr['packs_every'] == 0:
                p.earn({'packs': {'rare': 1}}, 'pass')
            if k in (10, 20, 30):
                p.earn({'gems': fr['gems_total'] // 3}, 'pass')
            if p.pass_gold:
                gd = CFG['pass_gold']
                p.earn({'coins': gd['coins_per_step']}, 'pass_gold')
                if k % gd['boosters_every'] == 0:
                    p.earn({'boosters': 1}, 'pass_gold')
                if k in (10, 20, 30):
                    p.earn({'gems': gd['gems_total'] // 3}, 'pass_gold')
    if steps >= st and p.pass_claimed < st:
        event_done(p, 'pass')
    p.pass_claimed = max(p.pass_claimed, steps)


# ---- live events: rolling calendar (EventCalendar.swift) ----
def _weekday(p, day):
    return (p.week_phase + day - 1) % 7


def _week(p, day):
    return (p.week_phase + day - 1) // 7


def event_done(p, kind):
    p.events_done[kind] += 1
    p.add_fame(CFG['fame_points']['event'], 'event')


def _start_pass(p, key, day, steps, tps):
    p.pass_key, p.pass_start = key, day
    p.pass_steps, p.pass_tps = steps, tps
    p.pass_tokens = 0
    p.pass_claimed = 0
    p.pass_gold = False


def _end_pass(p):
    p.pass_key = None
    p.pass_gold = False


def events_day_start(p, day):
    wd, wk = _weekday(p, day), _week(p, day)
    if CFG['calendar'] == 'rc_passes':
        # RC events_schedule (2027-02..): back-to-back 14-day passes of 30 steps, main events as the rotation
        if (day - 1) % 14 == 0:
            _start_pass(p, ('rc', (day - 1) // 14), day, CFG['pass_steps'], CFG['pass_tokens_per_step'])
    if day == 1 or wd == 0:
        kind = CFG['rotation'][(p.rot_phase + wk) % len(CFG['rotation'])]
        if CFG['calendar'] == 'rc_passes' and kind == 'pass':
            kind = 'puzzle'
        p.ev = {'kind': kind, 'week': wk, 'prog': 0, 'aux': 0, 'done': False}
        if CFG['calendar'] != 'rc_passes':
            if kind == 'pass':
                _start_pass(p, wk, day, CFG['rot_pass_steps'], CFG['rot_pass_tps'])
            else:
                _end_pass(p)
    # weekend race Sat 10:00 .. Sun 22:00 (one race over the two days)
    if wd == 5 or (wd == 6 and 'race' not in p.ev):
        p.ev['race'] = {'prog': 0, 'done': False}
    # double cards Fri..Sun every other week
    p.double_cards = (p.rot_phase + wk) % 2 == 0 and wd >= 4


def _tier_puzzle(t):
    return {1: {'coins': 100}, 2: {'coins': 100, 'boosters': {'ladybug': 1}}, 3: {'packs': {'common': 1}},
            0: {'coins': 200, 'boosters': {'magnifier': 1}}}[(t // 5) % 4]


def events_on_win(p, day):
    if p.level < CFG['events_level'] or not p.ev:
        return
    ev = p.ev
    kind = ev['kind']
    if kind == 'puzzle' and not ev['done']:
        g = CFG['rot_puzzle_pieces']
        before = ev['prog']
        ev['prog'] = min(g, before + p.rnd.randint(1, 3))
        for t in range(5, g, 5):
            if before < t <= ev['prog']:
                p.earn(_tier_puzzle(t), 'events')
        if ev['prog'] >= g:
            ev['done'] = True
            p.earn({'coins': 500}, 'events')
            event_done(p, 'puzzle')
    elif kind == 'stamp' and not ev['done']:
        ev['aux'] += 1
        if ev['aux'] >= CFG['rot_stamp_wins']:
            ev['aux'] = 0
            _stamp(p, ev)
    r = ev.get('race')
    if r and not r['done'] and _weekday(p, day) in (5, 6):
        r['prog'] += 1
        if r['prog'] >= CFG['rot_race_goal']:
            r['done'] = True
            place = 1 + _weighted(p.rnd, [{'weight': w} for w in CFG['race_place_if_goal']])
            _race_reward(p, place)
            event_done(p, 'race')


def _stamp(p, ev):
    g = CFG['rot_stamps']
    ev['prog'] += 1
    k = ev['prog']
    if k == g:
        p.earn({'packs': {'gold': 1}, 'coins': 1000}, 'events')
        ev['done'] = True
        event_done(p, 'stamp')
    elif k == 5:
        p.earn({'packs': {'rare': 1}}, 'events')
    else:
        p.earn({'coins': 150}, 'events')


def _race_reward(p, place):
    gems = CFG['gems_race_places']
    g = gems[place - 1] if place - 1 < len(gems) else 0
    rew = {1: {'packs': {'gold': 1}}, 2: {'packs': {'rare': 1}}, 3: {'coins': 300}}.get(place, {})
    rew = dict(rew)
    p.race_wins += place == 1
    if g:
        rew['gems'] = g
    p.earn(rew, 'race')


def events_day_end(p, day):
    if p.level < CFG['events_level'] or not p.ev:
        return
    ev = p.ev
    if ev['kind'] == 'special' and not ev['done'] and p.level >= CFG['masterpiece_level'] \
            and p.rnd.random() < CFG['special_play_prob']:
        g = CFG['rot_special_goal']
        before = ev['prog']
        ev['prog'] = min(g, before + p.rnd.randint(1, 2))
        for k in range(before + 1, ev['prog'] + 1):
            if k < g:
                p.earn({'coins': 50}, 'events')
        if ev['prog'] >= g:
            ev['done'] = True
            p.earn({'coins': 500}, 'events')
            p.earn_blestki(CFG['blestki_sources']['masterpiece_done'], 'masterpiece_done')
            event_done(p, 'special')
    # race ends Sunday 22:00: an unfinished racer may still place 3rd
    r = ev.get('race')
    if r and _weekday(p, day) == 6 and not r['done']:
        r['done'] = True
        if r['prog'] >= 0.7 * CFG['rot_race_goal'] and p.rnd.random() < 0.4:
            _race_reward(p, 3)


# ---- museum: rooms (RC museum_rooms + museum.json levels), wings past the last room (Museum.swift)
def museum_room(i):
    if i < len(MUSEUM_ROOMS):
        return MUSEUM_ROOMS[i]
    k = i - len(MUSEUM_ROOMS)
    last = 500 if not MUSEUM_ROOMS else max(500, MUSEUM_ROOMS[-1][1] + 29)
    weights = _rc_value('museum_task_weights', [0.08, 0.10, 0.11, 0.12, 0.13, 0.14, 0.15, 0.17])
    stars = CFG['wing_room_stars']
    costs = [max(1, int(round(stars * w))) for w in weights]
    return ('wing%d_%s' % (k // 2 + 1, 'ab'[k % 2]), last + 1 + (k // 2) * CFG['wing_levels'] + (k % 2) *
            (CFG['wing_levels'] // 2), costs)


def museum(p, day):
    """Stars -> renovation tasks of the current open room. Each task: decor choice (2 free variants, 1 luxury
    for coins, 1 premium for gems). The cash desk of the museum gives a small daily coin amount (cap)."""
    if p.level < CFG['museum_unlock_level']:
        return
    if not p.museum_intro:
        p.museum_intro = True
        p.add_fame(CFG['fame_points']['task'], 'task')      # free intro task sends museumTaskDone
    max_level = p.level - 1
    while True:
        rid, lv_from, costs = museum_room(p.room_i)
        if p.room_i > 0 and max_level < lv_from:
            break
        if p.room_task >= len(costs):
            p.room_i += 1
            p.room_task = 0
            p.rooms_done += 1
            rd = CFG['museum_room_done']
            p.earn_blestki(rd.get('blestki', CFG['blestki_sources']['room_done']), 'room_done')
            p.earn({k: v for k, v in rd.items() if k in ('coins', 'gems', 'packs', 'boosters')}, 'room_done')
            # round 14: every `bonus_every`-th hall (its 1-based position) adds `bonus` (a gold pack)
            if rd.get('bonus_every', 0) > 0 and p.room_i % rd['bonus_every'] == 0:
                p.earn({k: v for k, v in rd.get('bonus', {}).items() if k in ('coins', 'gems', 'packs', 'boosters')},
                       'room_done')
            elif CFG['room_gold_pack_every'] and p.rooms_done % CFG['room_gold_pack_every'] == 0:
                p.earn({'packs': {'gold': 1}}, 'room_done')
            continue
        cost = costs[p.room_task]
        if p.stars - p.stars_spent < cost:
            break
        p.stars_spent += cost
        p.room_task += 1
        p.tasks += 1
        p.add_fame(CFG['fame_points']['task'], 'task')
        price = CFG['decor_luxury_coins_base'] + CFG['decor_luxury_coins_per_level'] * p.level
        if CFG['decor_luxury_coins_max'] > 0:
            price = min(price, CFG['decor_luxury_coins_max'])
        if CFG['decor_luxury_cap']:
            price = min(price, CFG['decor_luxury_cap'])
        if p.level >= CFG['decor_luxury_from_level'] and p.rnd.random() < p.S.get('decor_want', CFG['decor_luxury_want']):
            if p.coins >= price + CFG['decor_coin_reserve']:
                p.coins -= price
                p.coin_sink['decor_luxury'] += price
            else:
                p.day_log['cant_afford'] += 1
                p.day_log['cant_afford_decor'] += 1
                p.trigger('decor_no_coins')
        elif p.rnd.random() < CFG['decor_premium_prob'].get(p.seg, 0):
            p.spend_gems(CFG['decor_premium_gems'], 'decor', day, p.S['buy_gems'])
    mc = CFG['museum_cash']
    if mc and p.level >= mc.get('from_level', 20):
        p.earn({'coins': mc.get('cap', 30) * (mc.get('vip_mult', 1) if p.vip(day) else 1)}, 'museum_cash')


def blestki_day(p, day):
    """Weekly masterpiece, the album season reset, the 1 500 clock and the weekly chest / Dream decision."""
    if p.blestki_1500_day is None and p.blestki_earned >= CFG['dream_price']:
        p.blestki_1500_day = day
    if p.dreamer is None and p.level >= CFG['dream_level']:
        p.dreamer = p.rnd.random() < CFG['dream_share']
    if day % 7 == 0:
        p.wins_week = 0
        if p.dreamer:
            if p.blestki >= CFG['dream_price']:
                p.blestki -= CFG['dream_price']
                p.dreams.append(day)
        elif p.dreamer is not None:
            big, small = CFG['star_chest']['big'], CFG['star_chest']['small']
            if p.blestki >= big[0] and p.rnd.random() < CFG['big_chest_prob']:
                p.blestki -= big[0]
                p.earn(big[1], 'star_chest')
                p.chests.append((day, 'big'))
            elif p.blestki >= small[0]:
                p.blestki -= small[0]
                p.earn(small[1], 'star_chest')
                p.chests.append((day, 'small'))
    if day % CFG['album_season_days'] == 0:
        p.cards.clear()
        p.sets_done = set()


def album_check(p, day):
    """Sets of 9; a set with 8/9 and the last card missing -> joker decision (gems)."""
    ss = CFG['set_size']
    if not hasattr(p, 'sets_done'):
        p.sets_done = set()
    for s in range(CFG['album_cards'] // ss):
        if s in p.sets_done:
            continue
        have = sum(1 for c in range(s * ss, s * ss + ss) if p.cards[c] > 0)
        if have == ss:
            p.sets_done.add(s)
            sr = CFG.get('set_rewards')
            p.earn(sr[s] if sr and s < len(sr) else CFG['set_reward'], 'album')
            p.earn({'gems': CFG['gems_album_set']}, 'album')
            p.sets_total += 1
            p.add_fame(CFG['fame_points']['set'], 'set')
            if len(p.sets_done) == CFG['album_cards'] // ss:
                p.albums_done += 1
                p.earn(CFG['album_complete_reward'], 'album_complete')
        elif have == ss - 1 and p.rnd.random() < p.S['iap'].get('joker', 0) / 7:
            if p.spend_gems(CFG['joker_silver_gems'], 'joker', day, 0.8):
                miss = next(c for c in range(s * ss, s * ss + ss) if p.cards[c] == 0)
                p.cards[miss] += 1


# ---- Game Center achievements (GameCenterService.Achievement: target, gemMultiplier); one-time gems
ACHIEVEMENTS = [
    # (id, tier multiplier, test(p, day, d))
    ('first_win', 1, lambda p, day, d: p.level > 1),
    ('levels_10', 1, lambda p, day, d: p.level > 10),
    ('levels_50', 3, lambda p, day, d: p.level > 50),
    ('levels_100', 8, lambda p, day, d: p.level > 100),
    ('levels_200', 20, lambda p, day, d: p.level > 200),
    ('first_painting', 1, lambda p, day, d: (p.level - 1) // 4 >= 1),
    ('paintings_10', 3, lambda p, day, d: (p.level - 1) // 4 >= 10),
    ('paintings_25', 8, lambda p, day, d: (p.level - 1) // 4 >= 25),
    ('paintings_50', 20, lambda p, day, d: (p.level - 1) // 4 >= 50),
    ('login_7_days', 3, lambda p, day, d: p.login_streak >= 7),
    ('stars3_10', 3, lambda p, day, d: p.three_stars >= 10),
    ('stars3_50', 8, lambda p, day, d: p.three_stars >= 50),
    ('first_set', 1, lambda p, day, d: p.sets_total >= 1),
    ('album_complete', 20, lambda p, day, d: p.albums_done >= 1),
    ('race_win_first', 3, lambda p, day, d: p.race_wins >= 1),
    ('race_win_10', 8, lambda p, day, d: p.race_wins >= 10),
    ('ads_25_day', 3, lambda p, day, d: p.ads_today >= 10),
    ('unique_cards_50', 8, lambda p, day, d: len(p.cards) >= 50),
    ('star_chest_first', 1, lambda p, day, d: bool(p.chests)),
    ('daily_puzzle_7', 3, lambda p, day, d: p.puzzle_days >= 7),
]


def achievements(p, day, d):
    for aid, mult, test in ACHIEVEMENTS:
        if aid not in p.ach and test(p, day, d):
            p.ach.add(aid)
            g = CFG['gems_achievement'] * mult
            if g:
                p.earn({'gems': g}, 'achievements')


def watch_ad(p, placement, day, d, voluntary=False):
    """One rewarded view if the caps allow. Ladder / daily goal / ad chest rewards are granted here."""
    if p.ads_today >= CFG['ads_daily_cap']:
        return False
    if voluntary and p.ads_today >= CFG['ads_soft_cap']:
        return False
    p.ads_today += 1
    p.since_rw = 0.0
    d['rewarded'] += 1
    d['rw_' + placement] += 1
    # ladder steps (any rewarded view counts)
    for step, rew in CFG['ad_ladder']:
        if p.ads_today == step:
            if 'chest_daily' in rew:
                p.earn(CFG['daily_ad_goal_chest'], 'ad_goal')
            else:
                mult = CFG['vip_ad_ladder_multiplier'] if p.vip(day) else 1
                r = {}
                for k, v in rew.items():
                    if k == 'coins' or k == 'gems':
                        r[k] = v * mult
                    else:
                        r[k] = v
                p.earn(r, 'ad_ladder')
    p.ad_chest += 1
    if p.ad_chest >= CFG['ad_chest_seals']:
        p.ad_chest = 0
        p.earn(CFG['ad_chest'], 'ad_chest')
    return True


def wants_ad(p, base):
    """Need-based rewarded view (continue, life, x2): segment's ad_need scales the placement's base rate."""
    return p.rnd.random() < base * p.S['ad_need'] / 0.8


def attempt_minutes(row):
    return 0.9 + 0.032 * row['cells']


def play_session(p, T, day, budget, d):
    """Plays attempts until the time budget is used or the player is stuck without lives.
    Returns (minutes used, wins, stuck)."""
    S, rnd = p.S, p.rnd
    used = 0.0
    wins = 0
    since_inter = 99.0
    p.since_rw = 99.0
    cap = S.get('wins_cap')
    while used < budget:
        if cap is not None and d['wins_capped'] >= cap:     # "plays a little": stops after `wins_cap` wins a day
            break
        row = T.get(p.level)
        unlimited = p.unlimited_until >= day
        if p.lives <= 0 and not unlimited:
            if not refill_lives(p, day, d):
                d['stuck_events'] += 1
                p.trigger('lives_out')
                if p.coins < CFG['lives_refill_cost_coins']:
                    d['stuck_hard'] += 1
                return used, wins, True
        mins = attempt_minutes(row)
        used += mins
        since_inter += mins
        p.since_rw += mins
        p.regen(mins, day)
        won, stars = play_attempt(p, row, day, d)
        p.minute += mins
        d['attempts'] += 1
        d['minutes'] += mins
        if won:
            wins += 1
            d['wins_capped'] += 1
            if p.attempts_on >= 10:
                p.walls.append((day, p.level, p.attempts_on))
            p.fail_run = 0
            level_win(p, row, stars, day, d)
            # interstitial after a win
            if (not p.no_ads and not p.vip(day) and not p.payer and p.level > CFG['ads_inter_min_level']
                    and since_inter >= CFG['ads_inter_cooldown_min'] and p.inter_today < CFG['ads_inter_daily_cap']
                    and p.since_rw >= CFG['ads_inter_after_rewarded_min']
                    and wins >= CFG['ads_inter_min_wins_in_session']
                    and p.ads_today < 3):   # AdsService: no interstitials after 3 rewarded videos today
                p.inter_today += 1
                d['interstitial'] += 1
                since_inter = 0
                used += 0.5
        else:
            p.fail_run += 1
            if p.fail_run == 3 and not row['boss']:
                p.trigger('fail_streak_3')          # RC offers: fail_streak threshold 3 (not on bosses)
            if p.fail_run == 5:
                p.stuck.append((day, p.level))
            if row['boss']:
                p.boss_fails[p.level] += 1
                if p.boss_fails[p.level] == 2:
                    p.trigger('boss_fail_x2')       # RC offers: boss_fail threshold 2
            if not unlimited:
                # boss fail costs 2 lives when the player has 2+ (Economy.failLifeCost)
                cost = 2 if (row['boss'] and p.lives >= 2) else 1
                p.lives -= cost
                p.lives_lost += cost
                d['lives_lost'] += cost
                if p.lives <= 0:
                    d['lives_zero'] += 1
    return used, wins, False


def refill_lives(p, day, d):
    """Out of lives (LevelStartPopup / ShopView): +1 life for a video (ads_life_daily_cap), a full refill for
    gems (gems_lives_refill, offered to everybody), coins (lives_refill_cost_coins), the lives_out offer
    (lives_unlimited_1h, RC offers: 2nd time out of lives in a day, segments nonpayer / minnow / lapsed) or
    wait (stuck). Round 9 model: a non-payer with gems spends them on a refill (that is the gem goal of the
    ad watchers), a payer of any segment may refill with gems or buy the hour of unlimited lives."""
    S, rnd = p.S, p.rnd
    d['lives_out'] += 1
    p.lives_out_day = p.lives_out_day + 1 if p.lives_out_dkey == day else 1
    p.lives_out_dkey = day
    if p.ads_life < CFG['ads_life_daily_cap'] and wants_ad(p, 0.85) and watch_ad(p, 'life', day, d):
        p.ads_life += 1
        p.lives += 1
        d['refill_ad'] += 1
        return True
    gl = CFG['gems_lives_refill']
    if not S['pay'] and p.gems >= gl + CFG['f2p_gem_reserve'] and rnd.random() < CFG['f2p_gem_lives_prob'] * S.get('gem_bias', 1.0):
        p.spend_gems(gl, 'lives', day, 0)
        p.lives = p.lives_max(day)
        d['refill_gems'] += 1
        return True
    # lives_out offer (RC offers threshold 2): the 2nd time out of lives today
    if (S['pay'] and p.seg in CFG['lives_out_segments'] and p.lives_out_day == CFG['lives_out_threshold']
            and rnd.random() < CFG['lives_out_buy'].get(p.seg, 0)):
        p.buy('lives_unlimited_1h', PRICES['lives_unlimited_1h'])
        p.payer = True
        p.unlimited_until = day + 0.04
        p.lives = p.lives_max(day)
        d['refill_offer'] += 1
        return True
    if S['pay'] and rnd.random() < CFG['payer_gem_lives_prob'].get(p.seg, 0):
        if p.spend_gems(gl, 'lives', day, S['buy_gems']):
            p.lives = p.lives_max(day)
            d['refill_gems'] += 1
            return True
    if p.coins >= CFG['lives_refill_cost_coins'] + 300 and rnd.random() < 0.5:
        p.coins -= CFG['lives_refill_cost_coins']
        p.coin_sink['lives'] += CFG['lives_refill_cost_coins']
        p.lives = p.lives_max(day)
        d['refill_coins'] += 1
        return True
    return False


def wealth(p, price, prob):
    """Players with many coins spend them more freely: + up to 0.5 when coins >= 6 prices."""
    return min(0.95, prob + 0.5 * min(1.0, max(0.0, p.coins / price - 1.5) / 4.5))


def use_or_buy(p, b, day, buy_coin_prob, buy_gem_prob):
    """Uses booster b from the inventory, else buys it (coins first, then gems). Returns source or None."""
    if p.level < CFG['booster_unlock'][b]:
        return None
    if p.boost[b] > 0:
        p.boost[b] -= 1
        p.boost_use[b] += 1
        return 'inv'
    pc = CFG['booster_price_coins'].get(b)
    if pc and p.coins >= pc and p.rnd.random() < wealth(p, pc, buy_coin_prob):
        p.coins -= pc
        p.coin_sink['booster_' + b] += pc
        p.boost_use[b] += 1
        return 'coins'
    if p.S['pay'] and p.rnd.random() < buy_gem_prob:
        if p.spend_gems(CFG['booster_price_gems'][b], 'booster', day, p.S['buy_gems']):
            p.boost_use[b] += 1
            return 'gems'
    gp = CFG['booster_price_gems'].get(b)
    if (not p.S['pay'] and buy_coin_prob > 0 and gp and p.gems >= gp + CFG['f2p_gem_reserve']
            and p.rnd.random() < CFG['f2p_gem_booster_prob'] * p.S.get('gem_bias', 1.0)):
        p.spend_gems(gp, 'booster', day, 0)
        p.boost_use[b] += 1
        return 'gems'
    return None


def play_attempt(p, row, day, d):
    """One attempt incl. pre-level boosters, rescue on fail. Returns (won, stars)."""
    S, rnd = p.S, p.rnd
    lid = p.level
    retry = p.attempts_on
    p.attempts_on += 1
    boss = row['boss']
    hard = row['diff'] >= 1
    # pre-level booster decision: bosses always ask; hard levels after a fail; otherwise rarely
    ctx = 0.95 if boss else (0.5 if (hard and retry) else (0.35 if retry >= 2 else 0.03))
    if sum(p.boost.values()) >= 6:
        ctx = min(1.0, ctx * 1.5 + 0.04)  # big inventory -> used more freely
    ctx = min(1.0, ctx * S.get('boost_bias', 1.0))          # round 14 habits: saver < 1 < spender
    used = None
    if rnd.random() < ctx:
        coin_p = min(1.0, (0.75 if boss else (0.3 if retry >= 2 else 0.1)) * S.get('coin_bias', 1.0))
        gem_p = S['gem_continue'] * (0.6 if boss else (0.2 if retry >= 2 else 0.0))
        # inventory first (any kind), then buy the recommended one
        for b, key in (('anthill', 'ah'), ('xray', 'xr'), ('undo', 'un'), ('magnifier', 'xr')):
            if p.boost[b] > 0 and p.level >= CFG['booster_unlock'][b]:
                used = (b, key, use_or_buy(p, b, day, 0, 0))
                break
        if not used:
            b = 'anthill' if p.level >= CFG['booster_unlock']['anthill'] else 'undo'
            if CFG['booster_price_coins'].get(b, 10 ** 9) > p.coins and rnd.random() < coin_p:
                d['cant_afford'] += 1
            src = use_or_buy(p, b, day, coin_p, gem_p)
            if src:
                used = (b, 'ah' if b == 'anthill' else 'un', src)
    tier = sum(p.streak >= t for t in TREATS['streak_thresholds']) if TREATS['on'] and retry == 0 else 0
    th = TREATS['streak_thresholds']
    gift_anthill = tier >= 2 and (p.streak - th[1]) % TREATS['anthill_every'] == 0
    gift_ladybug = tier >= 3 and (p.streak - th[2]) % TREATS['ladybug_every'] == 0
    if gift_anthill and not used and p.level >= CFG['booster_unlock']['anthill']:
        used = ('anthill', 'ah', 'streak')     # free anthill of the streak (not from the inventory)
        p.boost_src['streak'] += 1
        p.boost_use['anthill'] += 1
    if used:
        d['pre_boost'] += 1
        if boss:
            d['boss_boosted'] += 1
        pb = row[used[1]]
        if used[0] == 'magnifier':
            pb = row['p1'] + 0.5 * (row['xr'] - row['p1'])
    else:
        pb = row['p1']
    # boss mercy: +1 charge (free, automatic). General rule: once, after boss_mercy_after_fails fails in a row;
    # bosses of RC boss_mercy_levels: on every attempt after their own number of fails.
    mercy = False
    if boss:
        early = CFG['boss_mercy_levels'].get(lid)
        if early is not None:
            mercy = retry >= early
        elif retry >= CFG['boss_mercy_after_fails'] and lid not in p.mercy_used:
            mercy = True
            p.mercy_used.add(lid)
    if mercy:
        d['mercy'] += 1
        gain = row.get('mc_gain')       # measured logit gain of the +1 charge (tools/sim_bots.py mercy), else the model
        if gain is None:
            gain = CFG['mercy_share_of_anthill'] * max(0.0, logit(row['ah']) - logit(row['p1']))
        pb = sigmoid(logit(pb) + gain)
    x = logit(pb) + p.skill + min(0.75, 0.25 * retry)
    pw = sigmoid(x)
    if boss:
        d['boss_attempts'] += 1
        p.boss_stats['att_boost' if used else 'att_plain'] += 1
    if rnd.random() < pw:
        if boss:
            p.boss_stats['win_boost' if used else 'win_plain'] += 1
        p.streak = p.streak + 1 if retry == 0 else 0
        stars = 3 if rnd.random() < row['s3'] else (2 if rnd.random() < row['s2'] / max(0.01, 1 - row['s3']) else 1)
        if stars == 2 and tier >= 1:            # free net of the streak: +1 move to par
            p.boost_src['streak'] += 1
            p.boost_use['net'] += 1
            stars = 3
        if stars == 2 and p.boost['net'] > 0 and lid >= CFG['booster_unlock']['net']:
            p.boost['net'] -= 1
            p.boost_use['net'] += 1
            stars = 3
        return True, stars
    # ---- fail: "Save the attempt"
    d['fails'] += 1
    p.streak = 0
    near = rnd.random() < row['near']
    if near:
        d['near_miss'] += 1
    if gift_ladybug:                            # streak ladybug charge, used before the rescue screen
        p.boost_src['streak'] += 1
        p.boost_use['ladybug'] += 1
        d['rescue_booster'] += 1
        if rnd.random() < row['lb1']:
            d['rescued'] += 1
            return True, 1
    nm = TREATS['near_miss']
    if TREATS['on'] and near and nm.get('enabled') and lid >= nm.get('min_level', 15) and p.near_miss_day != day \
            and S['pay'] and k_free(p):
        p.near_miss_day = day
        d['near_miss_offer'] += 1
        if rnd.random() < TREATS['near_miss_buy'].get(p.seg, 0):
            p.buy('near_miss', 0.99)
            p.payer = True
            p.earn(nm.get('reward', {}), 'near_miss')
            d['near_miss_bought'] += 1
            if rnd.random() < row['c1']:
                d['rescued'] += 1
                return True, 1
    k = 0
    gem_prices = CFG['gems_continue_prices']
    cont_p = [row['c1'], row['c2'], row.get('c3', 1.0)]
    # in-level boosters from the inventory first (vacuum, rainbow, ladybugs)
    for b, key in (('vacuum', 'vac'), ('rainbow', 'rb'), ('ladybug', 'lb1')):
        if p.boost[b] > 0 and p.level >= CFG['booster_unlock'][b] and rnd.random() < 0.7:
            p.boost[b] -= 1
            p.boost_use[b] += 1
            d['rescue_booster'] += 1
            if rnd.random() < row[key]:
                d['rescued'] += 1
                return True, 1
            break
    ad_used = 0
    coins_used = 0
    while k < 3:
        prev = cont_p[k - 1] if k else 0.0
        cond = (cont_p[k] - prev) / max(1e-6, 1 - prev)   # P(win now | not won with k continues)
        took = None
        will = 0.9 if near else 0.55
        if k == 0 and ad_used < CFG['ads_continue_per_attempt'] and (retry == 0 or not CFG['ads_continue_first_attempt_only']) \
                and wants_ad(p, 0.75 * will / 0.9):
            if watch_ad(p, 'continue', day, d):
                ad_used += 1
                took = 'ad'
        want_coins = rnd.random() < wealth(p, CFG['continue_cost_coins'], S['coin_continue'] * will * (1.3 if boss else 1.0)) \
            if S['coin_continue'] > 0 else False
        if not took and want_coins and coins_used < CFG['continue_coins_max_per_attempt'] \
                and p.coins < CFG['continue_cost_coins']:
            d['cant_afford'] += 1
            if near:
                p.trigger('near_miss_no_coins')
        if not took and coins_used < CFG['continue_coins_max_per_attempt'] and p.coins >= CFG['continue_cost_coins'] \
                and want_coins:
            p.coins -= CFG['continue_cost_coins']
            p.coin_sink['continue'] += CFG['continue_cost_coins']
            coins_used += 1
            took = 'coins'
        gc = S['gem_continue'] if S['pay'] else (0.3 if p.gems >= gem_prices[min(k, len(gem_prices) - 1)] else 0)
        if not took and rnd.random() < gc * will * (1.2 if boss else 1.0) * (0.8 ** k):
            price = gem_prices[min(k, len(gem_prices) - 1)]
            if p.spend_gems(price, 'continue', day, S['buy_gems']):
                took = 'gems'
        if not took:
            break
        d['continue_' + took] += 1
        k += 1
        if rnd.random() < cond:
            d['rescued'] += 1
            return True, 1
    return False, 0


def k_free(p):
    """The near-miss offer is not shown while the first rescue of the account is still the free gift."""
    return True


def level_win(p, row, stars, day, d):
    lid = p.level
    coins = CFG['reward_level_coins_base'] + CFG['reward_level_coins_per_star'] * stars
    coins += min(CFG['level_coins_growth_cap'], CFG['level_coins_per_100'] * (lid // 100))   # round 14 proposal
    if row['boss']:
        coins *= CFG['boss_coins_mult']
    elif row['diff'] >= 2:
        coins *= CFG['very_hard_coins_mult']
    g = CFG['level_coins_growth']
    if g:
        coins += max(0, min(g.get('max', 0), g.get('per_100_levels', 0) * (lid // 100)))
    coins += min(CFG['combo_bonus_cap'], int(p.rnd.expovariate(1 / max(1, CFG['combo_bonus_avg']))))
    if lid >= 81:
        coins += CFG['crumb_coins'] * p.rnd.randint(0, 3)
    p.earn({'coins': coins}, 'level')
    # x2 for video (only on 3-star wins and boss wins, cap per day)
    if (stars == 3 or row['boss']) and p.ads_double < CFG['ads_double_daily_cap'] and wants_ad(p, 0.5):
        if watch_ad(p, 'double', day, d):
            p.ads_double += 1
            p.earn({'coins': coins}, 'ad_double')
    if lid % CFG['chest_every'] == 0:
        p.earn(CFG['chest'], 'chest')
        extra = max(0, min(CFG['chest_coins_growth_max'], CFG['chest_coins_per_100'] * (lid // 100)))
        extra += CFG['chest_coins_per_100_extra'] * (lid // 100)
        if extra:
            p.earn({'coins': extra}, 'chest')
    if lid % 4 == 0 and lid <= CFG['painting_unique_levels'] and CFG['painting_reward']:
        p.earn(CFG['painting_reward'], 'painting')
    surprise_chest(p, lid)
    if row['boss']:
        p.earn(CFG['boss_first_win'], 'boss')
        p.earn_blestki(CFG['blestki_sources']['boss_first_win'], 'boss_first_win')
    p.best[lid] = stars
    p.three_stars += stars == 3
    if lid % 4 == 0:
        share = CFG.get('gold_frame_share')
        gold = (sum(p.best.get(lid - k, 0) for k in range(4)) >= 11) if share is None else p.rnd.random() < share
        if gold:
            p.earn_blestki(CFG['blestki_sources']['gold_frame'], 'gold_frame')
    p.wins_week += 1
    tok = CFG['tokens_hard_win'] if row['diff'] >= 1 else CFG['tokens_per_win']
    if row['boss']:
        tok += CFG['tokens_boss_extra']
    p.add_tokens(tok, day)
    # museum stars: the win's stars, +1 on a boss's first win (Museum.swift)
    p.stars += stars + (1 if row['boss'] else 0)
    p.add_fame(stars, 'level')
    if lid % 4 == 0 and lid <= CFG['painting_unique_levels']:   # a painting = 4 campaign levels, counted once
        p.add_fame(CFG['fame_points']['painting'], 'painting')
    events_on_win(p, day)
    p.level += 1
    p.attempts_on = 0


# ---------------------------------------------------------------------------
# report
# ---------------------------------------------------------------------------
CHECK_DAYS = (1, 3, 7, 14, 30)


def _med(xs):
    xs = sorted(xs)
    return xs[len(xs) // 2] if xs else 0


def _pct(x):
    return '%d%%' % round(100 * x)


def analyse(res, days):
    """Per segment metrics. Returns dict seg -> metrics."""
    M = {}
    for seg, rows in res.items():
        P = [p for p, _ in rows]
        logs = [lg for _, lg in rows]
        n = len(rows)
        m = {'n': n}
        m['level'] = {dd: _med([lg[dd - 1]['level'] for lg in logs]) for dd in CHECK_DAYS if dd <= days}
        m['levels_day'] = {dd: sum(lg[dd - 1]['levels'] for lg in logs) / n for dd in CHECK_DAYS if dd <= days}
        for key in ('coins', 'gems', 'boosters', 'lives', 'stars', 'fame_lv', 'sets', 'sets_total'):
            m[key] = {dd: _med([lg[dd - 1][key] for lg in logs]) for dd in CHECK_DAYS if dd <= days}
        m['fame_p25'] = {dd: sorted(lg[dd - 1]['fame_lv'] for lg in logs)[n // 4] for dd in CHECK_DAYS if dd <= days}
        m['fame_p75'] = {dd: sorted(lg[dd - 1]['fame_lv'] for lg in logs)[3 * n // 4] for dd in CHECK_DAYS if dd <= days}
        m['album_done'] = sum(1 for p in P if p.albums_done) / n
        m['events_done'] = {k: sum(p.events_done[k] for p in P) / n for k in ('puzzle', 'stamp', 'special', 'pass', 'race')}
        m['tokens_conv'] = sum(p.tokens_conv for p in P) / n
        fs = Counter()
        for p in P:
            fs.update(p.fame_src)
        m['fame_src'] = fs
        m['fame_frames'] = sum(p.fame_frames for p in P) / n
        m['rooms'] = _med([p.rooms_done for p in P])
        m['stuck'] = {dd: sum(1 for lg in logs if lg[dd - 1]['stuck_sessions']) / n for dd in range(1, days + 1)}
        # round 9: lives as a limit. Share of players that ran out of lives (0 after a fail, or a session ended
        # without lives) at least once in week w (days 7w+1 .. 7w+7), and the refills per DAU by method
        weeks = days // 7
        m['zero_week'] = [sum(1 for lg in logs if any(lg[k]['lives_zero'] or lg[k]['stuck_sessions']
                                                      for k in range(7 * w, 7 * w + 7))) / n for w in range(weeks)]
        m['zero_week_mean'] = sum(m['zero_week']) / max(1, len(m['zero_week']))
        m['stuck_hard'] = {dd: sum(1 for lg in logs if lg[dd - 1]['stuck_hard']) / n for dd in range(1, days + 1)}
        m['coin_pressure'] = {dd: sum(1 for lg in logs if lg[dd - 1]['coins'] < CFG['continue_cost_coins']) / n
                              for dd in CHECK_DAYS if dd <= days}
        # felt pressure: wanted a coin continue / booster and could not afford it, at least once by day dd
        m['cant_afford_by'] = {dd: sum(1 for lg in logs if any(lg[k]['cant_afford'] for k in range(dd))) / n
                               for dd in CHECK_DAYS if dd <= days}
        m['cant_afford_play_by'] = {dd: sum(1 for lg in logs if any(lg[k]['cant_afford'] - lg[k]['cant_afford_decor'] > 0
                                                                for k in range(dd))) / n for dd in CHECK_DAYS if dd <= days}
        m['cant_afford_day'] = {dd: sum(1 for lg in logs if lg[dd - 1]['cant_afford']) / n for dd in CHECK_DAYS if dd <= days}
        tot = Counter()
        for lg in logs:
            for d in lg:
                tot.update(d)
        pdays = n * days
        m['lives_out_dau'] = tot['lives_out'] / pdays
        m['refill_dau'] = {k: tot['refill_' + k] / pdays for k in ('ad', 'gems', 'coins', 'offer')}
        m['showcase_bought'] = tot['showcase_bought'] / n
        m['rewarded_dau'] = tot['rewarded'] / pdays
        m['inter_dau'] = tot['interstitial'] / pdays
        m['rw_by'] = {k[3:]: v / pdays for k, v in tot.items() if k.startswith('rw_')}
        m['wins_dau'] = tot['wins'] / pdays
        m['fails_dau'] = tot['fails'] / pdays
        m['near_share'] = tot['near_miss'] / max(1, tot['fails'])
        m['continues'] = {k: tot['continue_' + k] / pdays for k in ('ad', 'coins', 'gems')}
        m['rescue_rate'] = tot['rescued'] / max(1, tot['fails'])
        m['pre_boost_per_win'] = tot['pre_boost'] / max(1, tot['wins'])
        # booster need after level 60: boosters + continues per win for wins at levels > 60 (approx: days with level > 60)
        late = Counter()
        for lg in logs:
            for d in lg:
                if d['level'] > 60:
                    late.update(d)
        help_ = late['pre_boost'] + late['rescue_booster'] + late['continue_ad'] + late['continue_coins'] + late['continue_gems']
        m['help_per_win_60'] = help_ / max(1, late['wins'])
        m['boost_only_per_win_60'] = (late['pre_boost'] + late['rescue_booster']) / max(1, late['wins'])
        bs = Counter()
        for p in P:
            bs.update(p.boss_stats)
        m['boss'] = {'plain': bs['win_plain'] / max(1, bs['att_plain']), 'boost': bs['win_boost'] / max(1, bs['att_boost']),
                     'att': bs['att_plain'] + bs['att_boost'], 'boost_share': bs['att_boost'] / max(1, bs['att_plain'] + bs['att_boost'])}
        spend = Counter()
        for p in P:
            spend.update(p.spend)
        m['iap_total'] = sum(v for k, v in spend.items() if not k.startswith('_'))
        m['spend'] = spend
        m['payers'] = sum(1 for p in P if p.payer) / n
        gs, gsrc, cs, csrc, bsrc, buse = Counter(), Counter(), Counter(), Counter(), Counter(), Counter()
        for p in P:
            gs.update(p.gem_sink)
            gsrc.update(p.gem_src)
            cs.update(p.coin_sink)
            csrc.update(p.coin_src)
            bsrc.update(p.boost_src)
            buse.update(p.boost_use)
        m['gem_sink'], m['gem_src'], m['coin_sink'], m['coin_src'] = gs, gsrc, cs, csrc
        m['boost_src'], m['boost_use'] = bsrc, buse
        m['arpdau_iap'] = m['iap_total'] / pdays
        m['arpdau_ads'] = (tot['rewarded'] * CFG['ecpm_rewarded'] + tot['interstitial'] * CFG['ecpm_inter']) \
            * CFG['fill'] / 1000 / pdays
        # imba: free boosters accumulate (> 7 days of use) or coins never a constraint
        use_per_day = sum(buse.values()) / pdays
        m['boost_days_stock'] = (_med([lg[-1]['boosters'] for lg in logs]) / use_per_day) if use_per_day else 99
        last = [lg[-1]['coins'] for lg in logs]
        m['coins_never_constraint'] = sum(1 for lg in logs if min(d['coins'] for d in lg[2:]) >= 2 * CFG['continue_cost_coins']) / n
        m['imba'] = m['boost_days_stock'] > 7 or m['coins_never_constraint'] > 0.5
        M[seg] = m
    return M


def drivers(M):
    """IAP $ by driver: direct products + gem packs attributed to the gem sinks of the same segment."""
    out = Counter()
    for seg, m in M.items():
        w = SEGMENTS[seg]['share'] / m['n']
        sp = m['spend']
        gem_dollars = sum(v for k, v in sp.items() if k.startswith('gems') and not k.startswith('_'))
        tot_sink = sum(m['gem_sink'].values()) or 1
        for sink, g in m['gem_sink'].items():
            out[sink] += w * gem_dollars * g / tot_sink
        for k in ('starter_pack', 'no_ads', 'pass_gold', 'vip_monthly', 'vip_yearly', 'lives_unlimited_1h'):
            out[k] += w * sp.get(k, 0)
    return out


def write_report(M, days, players, notes, compare=None, T=None, long_run=None, changes=None):
    segs = list(M)
    L = []
    L.append('# Bug Restorers: economy simulation (30 days)\n')
    if changes:
        L += changes
    L.append('Generated by `python3 -I tools/sim_economy.py --players %d --days %d --long-days 90 --long-players 300 '
             '--no-blestki` from `tools/level_winrates.json` '
             '(human-like bot of `tools/sim_players.py` on the real `levels_bugs.json`). Numbers = RC defaults of '
             '`tools/remote_config_defaults.json` (+ the GameCore constants that have no RC key). Medians unless stated. All money is a placeholder model '
             '(eCPM rewarded $%.1f, interstitial $%.1f, fill %d%%), useful for comparing variants, not as a forecast.\n'
             % (players, days, CFG['ecpm_rewarded'], CFG['ecpm_inter'], CFG['fill'] * 100))
    L.append('Segments (share of DAU used for the weighted totals): ' + ', '.join(
        '%s %.1f%%' % (s, SEGMENTS[s]['share'] * 100) for s in segs) + '.\n')
    L.append('## Targets of docs/09 section 5 and the result\n')
    L.append('| Target | Value | Status |\n|---|---|---|')
    for row in notes:
        L.append('| %s | %s | %s |' % row)
    L.append('')
    if compare:
        L.append('## Before / after: RC 1.2 (docs/01) against this doc\n')
        L.append('Same players, same seeds. "Before" = the shipped numbers (level coins 20 + 10/star, continue 600, '
                 '3 boosters x2 at start, ad cap 30 with the 1/3/5/10/25 ladder, pass 3 tokens per step) and no boss '
                 'levels.\n')
        L.append('| Segment | Metric | RC 1.2 | docs/09 |')
        L.append('|---|---|---|---|')
        for r in compare:
            L.append('| %s | %s | %s | %s |' % r)
        L.append('')
    if T is not None:
        L.append('## Boss levels (bot, %s)\n' % 'human-like')
        L.append('Variant (tools/boss_levels.json, chosen by `gen_levels.py --tune --boss`): `as_is` = the band\'s '
                 'parameters, `slack1` = slack 1, `hard1` / `hard2` = slack 1 and +2 / +4 pieces; every boss keeps '
                 'charges >= par + 1. Win rates: first try, no booster / with Anthill (+%d charges) / with the '
                 'X-ray magnifier / with +1 undo; c1 = P(win | fail) after one "Save the attempt".\n' % ANTHILL)
        L.append('| Level | variant | no booster | Anthill | X-ray | +1 undo | Save x1 | Vacuum at fail | Rainbow at fail |')
        L.append('|---|---|---|---|---|---|---|---|---|')
        for k in sorted(T.boss):
            r = T.L[k]
            L.append('| %d | %s | %s | %s | %s | %s | %s | %s | %s |' % (
                k, r.get('boss_variant', '-'), _pct(r['p1']), _pct(r['ah']), _pct(r['xr']), _pct(r['un']),
                _pct(r['c1']), _pct(r['vac']), _pct(r['rb'])))
        bs = [T.L[k] for k in sorted(T.boss)]
        L.append('| **mean** | | **%s** | **%s** | **%s** | **%s** | **%s** | **%s** | **%s** |' % tuple(
            _pct(sum(r[x] for r in bs) / len(bs)) for x in ('p1', 'ah', 'xr', 'un', 'c1', 'vac', 'rb')))
        L.append('')
        L.append('Normal levels by band (bot): first-try win, P(win | fail) after Save x1 / x2, share of near misses '
                 'among fails, mean layers left at a fail.\n')
        L.append('| Levels | first try | Save x1 | Save x2 | near miss | layers left | Anthill | X-ray | +1 undo |')
        L.append('|---|---|---|---|---|---|---|---|---|')
        for a, b in ((1, 30), (31, 60), (61, 100), (101, 140), (141, 200), (201, 300), (301, 400), (401, 500)):
            rs = [T.L[i] for i in range(a, b + 1) if not T.L[i]['boss']]
            L.append('| %d-%d | %s | %s | %s | %s | %.1f | %s | %s | %s |' % (
                a, b, *(_pct(sum(r[x] for r in rs) / len(rs)) for x in ('p1', 'c1', 'c2', 'near')),
                sum(r['left'] for r in rs) / len(rs),
                *(_pct(sum(r[x] for r in rs) / len(rs)) for x in ('ah', 'xr', 'un'))))
        L.append('')
    L.append('## Progress (median level reached; levels per active day)\n')
    L.append('| Segment | ' + ' | '.join('day %d' % d for d in CHECK_DAYS) + ' | levels/day d1 | d7 | d30 |')
    L.append('|---|' + '---|' * (len(CHECK_DAYS) + 3))
    for s in segs:
        m = M[s]
        L.append('| %s | %s | %.1f | %.1f | %.1f |' % (s, ' | '.join(str(m['level'][d]) for d in CHECK_DAYS),
                                                      m['levels_day'][1], m['levels_day'][7], m['levels_day'][30]))
    L.append('')
    for key, title in (('coins', 'Coins'), ('gems', 'Gems'), ('boosters', 'Boosters in stock (all kinds)'),
                       ('lives', 'Lives at the end of the day'),
                       ('stars', 'Museum stars not yet spent (rooms open with their level range)'),
                       ('fame_lv', 'Museum Fame level (1-50)'),
                       ('sets', 'Album sets completed in the running season (of 12)')):
        L.append('## %s (median at the end of the day)\n' % title)
        L.append('| Segment | ' + ' | '.join('day %d' % d for d in CHECK_DAYS) + ' |')
        L.append('|---|' + '---|' * len(CHECK_DAYS))
        for s in segs:
            L.append('| %s | %s |' % (s, ' | '.join(str(M[s][key][d]) for d in CHECK_DAYS)))
        L.append('')
    L.append('## Museum Fame, album, live events (per player over %d days)\n' % days)
    L.append('Fame (MuseumFame.swift): +stars per counted win, +20 per painting (4 levels), +10 per museum task, '
             '+30 per album set, +50 per completed live event; rewards of every level are claimed at once. Events: '
             'rolling calendar of EventCalendar.swift (main event of the ISO week: pass -> puzzle -> pass -> stamps '
             '-> pass -> masterpiece, a weekend race, double cards Fri-Sun every other week); tokens earned while no pass runs '
             'become %d coins each.\n' % CFG['event_tokens_to_coins'])
    L.append('| Segment | fame level d7 (p25-p75) | d30 (p25-p75) | fame by source (level / painting / task / set / event) '
             '| fame frames | museum rooms done d%d | album sets d7 / d30 (this season) | album completed | events done: '
             'puzzle / stamps / masterpiece / pass / race | tokens converted to coins |' % days)
    L.append('|---|' + '---|' * 10)
    for s in segs:
        m = M[s]
        fs = m['fame_src']
        n = m['n']
        ed = m['events_done']
        L.append('| %s | %d (%d-%d) | %d (%d-%d) | %s | %.1f | %d | %d / %d | %s | %s | %d (= %d coins) |' % (
            s, m['fame_lv'][7], m['fame_p25'][7], m['fame_p75'][7], m['fame_lv'][days], m['fame_p25'][days],
            m['fame_p75'][days], ' / '.join('%d' % (fs[k] / n) for k in ('level', 'painting', 'task', 'set', 'event')),
            m['fame_frames'], m['rooms'], m['sets'][7], m['sets'][days], _pct(m['album_done']),
            ' / '.join('%.1f' % ed[k] for k in ('puzzle', 'stamp', 'special', 'pass', 'race')),
            m['tokens_conv'], m['tokens_conv'] * CFG['event_tokens_to_coins']))
    L.append('')
    if long_run:
        Ml, ld = long_run
        L.append('## Long run (%d days, %d players per segment)\n' % (ld, Ml[segs[0]]['n']))
        L.append('Same model, run for %d days (the album season restarts on day %d). Medians.\n'
                 % (ld, CFG['album_season_days']))
        L.append('| Segment | level d30 / d%d | coins d30 / d%d | gems d30 / d%d | museum stars unspent d30 / d%d | '
                 'fame level d7 / d30 / d%d | fame 50 reached by d%d | album sets since install d%d | rooms done d%d |'
                 % (ld, ld, ld, ld, ld, ld, ld, ld))
        L.append('|---|' + '---|' * 8)
        for s in segs:
            m = Ml[s]
            L.append('| %s | %d / %d | %d / %d | %d / %d | %d / %d | %d / %d / %d | %s | %d | %d |' % (
                s, m['level'][30], m['level'][ld], m['coins'][30], m['coins'][ld], m['gems'][30], m['gems'][ld],
                m['stars'][30], m['stars'][ld], m['fame_lv'][7], m['fame_lv'][30], m['fame_lv'][ld],
                _pct(m['fame50']), m['sets_total'][ld], m['rooms']))
        L.append('')
    L.append('## Pressure: coins below one continue (%d), stuck without lives\n' % CFG['continue_cost_coins'])
    L.append('"Stuck" = a session ended because lives were 0 and the player did not refill (ad, coins, gems). '
             '"Hard stuck" = the same and coins below a refill.\n')
    L.append('"Could not afford" = wanted a coin continue, a coin booster or a luxury decor and had too few coins (cumulative by the day); the next three columns count only continues and boosters.\n')
    L.append('| Segment | could not afford by d1 | d3 | d7 | d14 | d30 | of it a continue / booster: by d3 | d7 | d30 | coins < continue d3 | d30 | stuck d1 | d3 | d7 | d14 | d30 | hard stuck d7 | d30 |')
    L.append('|---|' + '---|' * 17)
    for s in segs:
        m = M[s]
        L.append('| %s | %s | %s | %s | %s | %s | %s | %s | %s | %s |' % (
            s, ' | '.join(_pct(m['cant_afford_by'][d]) for d in CHECK_DAYS),
            _pct(m['cant_afford_play_by'][3]), _pct(m['cant_afford_play_by'][7]), _pct(m['cant_afford_play_by'][30]),
            _pct(m['coin_pressure'][3]), _pct(m['coin_pressure'][30]),
            ' | '.join(_pct(m['stuck'][d]) for d in CHECK_DAYS), _pct(m['stuck_hard'][7]), _pct(m['stuck_hard'][30])))
    L.append('')
    L.append('Stuck share by day (all days):\n')
    L.append('| Segment | ' + ' | '.join(str(d) for d in range(1, days + 1)) + ' |')
    L.append('|---|' + '---|' * days)
    for s in segs:
        L.append('| %s | %s |' % (s, ' | '.join(str(round(100 * M[s]['stuck'][d])) for d in range(1, days + 1))))
    L.append('')
    L.append('## Lives (lives_max %d, regen %d min, VIP +%d / %d min)\n' % (
        CFG['lives_max'], CFG['lives_regen_min'], CFG['vip_extra_lives'], CFG['vip_regen_min']))
    L.append('"Ran out" = 0 lives after a fail, or a session that ended without lives. Refills per DAU: +1 life for a '
             'video (cap %d a day), full refill for %d gems, for %d coins, the lives_out offer (lives_unlimited_1h). '
             'Showcase = cosmetics a non-payer bought for gems over the run (the gem goal of the ad watchers).\n'
             % (CFG['ads_life_daily_cap'], CFG['gems_lives_refill'], CFG['lives_refill_cost_coins']))
    L.append('| Segment | ran out wk1 | wk2 | wk3 | wk4 | times out of lives / DAU | refill ad | gems | coins | offer | lives d30 | showcase items |')
    L.append('|---|' + '---|' * 11)
    for s in segs:
        m = M[s]
        r = m['refill_dau']
        L.append('| %s | %s | %.2f | %.2f | %.2f | %.2f | %.3f | %d | %.2f |' % (
            s, ' | '.join(_pct(x) for x in m['zero_week'][:4]), m['lives_out_dau'], r['ad'], r['gems'], r['coins'],
            r['offer'], m['lives'][30] if 30 in m['lives'] else -1, m['showcase_bought']))
    L.append('')
    L.append('## Help per win after level 60 (boosters + continues), boss levels\n')
    L.append('| Segment | wins/day | fails/day | near-miss share of fails | help per win (60+) | boosters per win (60+) '
             '| continues ad / coins / gems per day | rescued fails | boss win, no booster | boss win, booster | '
             'boss attempts with booster |')
    L.append('|---|' + '---|' * 10)
    for s in segs:
        m = M[s]
        L.append('| %s | %.1f | %.1f | %s | 1 in %.1f | 1 in %.1f | %.2f / %.2f / %.2f | %s | %s | %s | %s |' % (
            s, m['wins_dau'], m['fails_dau'], _pct(m['near_share']), 1 / max(1e-6, m['help_per_win_60']),
            1 / max(1e-6, m['boost_only_per_win_60']), m['continues']['ad'], m['continues']['coins'],
            m['continues']['gems'], _pct(m['rescue_rate']), _pct(m['boss']['plain']), _pct(m['boss']['boost']),
            _pct(m['boss']['boost_share'])))
    L.append('')
    L.append('## Ads per DAU\n')
    L.append('| Segment | rewarded | of it: ladder | continue | life | x2 | interstitial |')
    L.append('|---|---|---|---|---|---|---|')
    for s in segs:
        m = M[s]
        rb = m['rw_by']
        L.append('| %s | %.2f | %.2f | %.2f | %.2f | %.2f | %.2f |' % (
            s, m['rewarded_dau'], rb.get('ladder', 0), rb.get('continue', 0), rb.get('life', 0),
            rb.get('double', 0), m['inter_dau']))
    wr = sum(SEGMENTS[s]['share'] * M[s]['rewarded_dau'] for s in segs)
    wi = sum(SEGMENTS[s]['share'] * M[s]['inter_dau'] for s in segs)
    L.append('| **weighted** | **%.2f** | | | | | **%.2f** |' % (wr, wi))
    L.append('')
    L.append('## Revenue model (placeholder)\n')
    L.append('| Segment | payers | IAP $/DAU | ads $/DAU | ARPDAU |')
    L.append('|---|---|---|---|---|')
    ti = ta = 0
    for s in segs:
        m = M[s]
        ti += SEGMENTS[s]['share'] * m['arpdau_iap']
        ta += SEGMENTS[s]['share'] * m['arpdau_ads']
        L.append('| %s | %s | $%.3f | $%.4f | $%.3f |' % (s, _pct(m['payers']), m['arpdau_iap'], m['arpdau_ads'],
                                                         m['arpdau_iap'] + m['arpdau_ads']))
    L.append('| **weighted** | | **$%.3f** | **$%.4f** | **$%.3f** |' % (ti, ta, ti + ta))
    L.append('')
    dr = drivers(M)
    tot = sum(dr.values()) or 1
    L.append('IAP by driver (gem packs attributed to what the gems were spent on):\n')
    L.append('| Driver | share of IAP |')
    L.append('|---|---|')
    for k, v in dr.most_common():
        L.append('| %s | %s |' % (k, _pct(v / tot)))
    L.append('')
    L.append('## Sources and sinks (per player over %d days, mean)\n' % days)
    for s in segs:
        m = M[s]
        n = m['n']
        L.append('**%s.** Coins in: %s. Coins out: %s. Gems in: %s. Gems out: %s. Boosters in: %s. Boosters used: %s.\n' % (
            s, _fmt(m['coin_src'], n), _fmt(m['coin_sink'], n), _fmt(m['gem_src'], n), _fmt(m['gem_sink'], n),
            _fmt(m['boost_src'], n), _fmt(m['boost_use'], n)))
    L.append('## Imba check\n')
    L.append('Flag if the median booster stock covers more than 7 days of use, or if more than half of the segment '
             'never drops below 2 continues of coins after day 3.\n')
    L.append('| Segment | stock in days of use (day 30) | coins never a constraint | flag |')
    L.append('|---|---|---|---|')
    for s in segs:
        m = M[s]
        L.append('| %s | %.1f | %s | %s |' % (s, m['boost_days_stock'], _pct(m['coins_never_constraint']),
                                              'IMBA' if m['imba'] else 'ok'))
    L.append('')
    with open(REPORT, 'w', encoding='utf-8') as f:
        f.write('\n'.join(L) + '\n')


def _fmt(c, n):
    items = [(k, v / n) for k, v in c.most_common() if v / n >= 0.05]
    return ', '.join('%s %.1f' % (k, v) if v < 10 else '%s %d' % (k, round(v)) for k, v in items) or '-'


def targets(M, T):
    """docs/09 section 5 targets -> rows (target, value, status)."""
    rows = []
    f = M['f2p_noads']
    a = M['f2p_ads']

    def ok(c):
        return 'ok' if c else '**miss**'
    v = f['cant_afford_by'][3]
    rows.append(('F2P (no ads): by day 3 wanted something for coins (continue, booster, luxury decor) and could not afford it: 40-80%', _pct(v),
                 ok(0.4 <= v <= 0.8)))
    v = a['cant_afford_by'][3]
    rows.append(('F2P (ads): the same by day 3: 25-60%', _pct(v), ok(0.25 <= v <= 0.6)))
    v = f['cant_afford_play_by'][7]
    rows.append(('F2P (no ads): could not afford a continue / booster (not decor) by day 7: >= 25%', _pct(v), ok(v >= 0.25)))
    v = f['cant_afford_day'][30]
    rows.append(('F2P (no ads): coin pressure persists (could not afford on day 30): >= 15%', _pct(v), ok(v >= 0.15)))
    ids = range(61, T.n + 1)
    need = sum((1 - T.L[i]['p1']) ** 2 for i in ids) / len(ids)
    rows.append(('Levels 61+: a level is not won in 2 plain attempts (= needs a booster / continue) 1 in 6-10',
                 '1 in %.1f' % (1 / need), ok(1 / 10 <= need <= 1 / 6)))
    v = f['help_per_win_60']
    rows.append(('F2P no ads after 60: help actually used (boosters + continues) 1 in 3-8 wins',
                 '1 in %.1f' % (1 / max(1e-6, v)), ok(1 / 8 <= v <= 1 / 3)))
    # tuning bands (tools/levels_v2.py boss_band): 30-38% first try (level 30: 45-55%, level 45: 35-45%), Anthill 70-80%
    bosses = [T.L[k] for k in sorted(T.boss) if k <= T.n and k not in (30, 45)]
    p0 = sum(r['p1'] for r in bosses) / len(bosses)
    p1 = sum(r['ah'] for r in bosses) / len(bosses)
    rows.append(('Boss levels 75-500 (mean), bot first-try win without boosters 30-38%', _pct(p0), ok(0.30 <= p0 <= 0.38)))
    rows.append(('Boss levels 75-500 (mean), bot win with Anthill 70-80%', _pct(p1), ok(0.70 <= p1 <= 0.80)))
    for s in ('f2p_noads', 'f2p_ads'):
        v = max(M[s]['stuck'][d] for d in range(1, len(M[s]['stuck']) + 1))
        rows.append(('%s: share of players stuck on any day <= 35%%' % s, _pct(v), ok(v <= 0.35)))
        v = M[s]['stuck_hard'][30]
        rows.append(('%s: hard stuck on day 30 <= 15%%' % s, _pct(v), ok(v <= 0.15)))
    v = a['rewarded_dau']
    rows.append(('Ad watchers: rewarded per DAU 5-9 (soft cap 12, hard cap %d)' % CFG['ads_daily_cap'], '%.1f' % v,
                 ok(5 <= v <= 9)))
    for s in ('f2p_noads', 'f2p_ads'):
        rows.append(('%s: no imba (stock <= 7 days, coins a constraint)' % s,
                     '%.1f days, %s never constrained' % (M[s]['boost_days_stock'], _pct(M[s]['coins_never_constraint'])),
                     ok(not M[s]['imba'])))
    dr = drivers(M)
    tot = sum(dr.values()) or 1
    # round 9: lives must be a real but fair limit
    v = f['zero_week_mean']
    rows.append(('F2P (no ads): ran out of lives at least once in a week (mean of weeks 1-4): 20-45%% '
                 '(F2P with ads: %s, all F2P: %s)' % (_pct(a['zero_week_mean']),
                                                    _pct((0.30 * v + 0.63 * a['zero_week_mean']) / 0.93)),
                 _pct(v), ok(0.20 <= v <= 0.45)))
    v = (dr['lives'] + dr['lives_unlimited_1h']) / tot
    # Round 14 (meeting C15): "lives 8-20% of IAP" is no longer a target. Lives stay a fair pace limit (the row
    # above); making them sell would need continues that cost a life, which the meeting rejected.
    rows.append(('Lives (gem refills + lives_out offer), share of IAP (no target: lives are a pace limit, not a '
                 'sales driver)', _pct(v), 'info'))
    v = dr['continue'] / tot
    top = dr.most_common(1)[0][0] if dr else ''
    rows.append(('"Save the attempt" is the #1 IAP driver, 30-55% of IAP', '%s (#1: %s)' % (_pct(v), top),
                 ok(0.30 <= v <= 0.55 and top == 'continue')))
    return rows


# RC 1.2 as shipped (docs/01 sections 3, 4, 13): the "before" of this doc. No boss levels, no new boosters.
BASELINE = {
    'economy_start': {'coins': 300, 'lives': 5, 'gems': 0, 'boosters': {'ladybug': 2, 'magnifier': 2, 'undo': 2}},
    'reward_level_coins_base': 20, 'reward_level_coins_per_star': 10, 'boss_coins_mult': 1,
    'combo_bonus_cap': 40, 'combo_bonus_avg': 10,
    'chest': {'coins': 100, 'boosters': 1, 'packs': {'common': 1}},
    'continue_cost_coins': 600, 'continue_coins_max_per_attempt': 3, 'gems_continue_prices': [15, 25, 39],
    'lives_refill_cost_coins': 600,
    'booster_price_coins': {'ladybug': 400, 'magnifier': 300, 'undo': 300},
    'booster_price_gems': {'ladybug': 25, 'magnifier': 19, 'undo': 19},
    'booster_unlock': {'ladybug': 6, 'undo': 1, 'magnifier': 1, 'net': 10 ** 6, 'anthill': 10 ** 6,
                       'xray': 10 ** 6, 'vacuum': 10 ** 6, 'rainbow': 10 ** 6},
    'ads_daily_cap': 30, 'ads_soft_cap': 30, 'ads_double_daily_cap': 30, 'ads_life_daily_cap': 30,
    'ad_ladder': [(1, {'coins': 50}), (3, {'packs': {'single': 1}}), (5, {'boosters': {'ladybug': 2}}),
                  (10, {'packs': {'rare': 1}}), (25, {'gems': 5})],
    'daily_ad_goal_chest': {}, 'ad_chest_seals': 10 ** 6,
    'ads_inter_cooldown_min': 4.0, 'ads_inter_daily_cap': 99, 'ads_inter_after_rewarded_min': 0,
    'ads_inter_min_wins_in_session': 1,
    'daily_reward': [{'coins': 100}, {'boosters': {'ladybug': 1}}, {'coins': 200}, {'packs': {'common': 1}},
                     {'boosters': {'magnifier': 1, 'undo': 1}}, {'coins': 300}, {'packs': {'rare': 1}}],
    'daily_tasks_tokens': 5, 'daily_tasks_coins': 0,
    'pass_tokens_per_step': 3, 'pass_unlock_level': 1, 'pass_model': 'rc_tracks', 'calendar': 'rc_passes',
    'fame_on': False, 'streak_milestones': {}, 'event_tokens_to_coins': 0,
    'pass_free': {'coins_per_step': 80, 'boosters_every': 3, 'gems_total': 15, 'packs_every': 10},
    'museum_cash': {}, 'decor_luxury_want': 0, 'decor_premium_prob': {},
}


def run_variant(players, days, seed, over, bosses):
    saved = json.loads(json.dumps(CFG))
    CFG.update(over)
    try:
        T = LevelTable(bosses=bosses)
        res = simulate(players, days, seed, T)
        M = analyse(res, days)
        return M, T
    finally:
        CFG.clear()
        CFG.update(saved)


def compare_rows(Mb, M):
    rows = []
    for seg in ('f2p_noads', 'f2p_ads', 'minnow'):
        b, m = Mb[seg], M[seg]
        rows.append((seg, 'coins day 7 / 30 (median)', '%d / %d' % (b['coins'][7], b['coins'][30]),
                     '%d / %d' % (m['coins'][7], m['coins'][30])))
        rows.append((seg, 'boosters in stock day 30 (median)', str(b['boosters'][30]), str(m['boosters'][30])))
        rows.append((seg, 'could not afford by day 3 / 30', '%s / %s' % (_pct(b['cant_afford_by'][3]), _pct(b['cant_afford_by'][30])),
                     '%s / %s' % (_pct(m['cant_afford_by'][3]), _pct(m['cant_afford_by'][30]))))
        rows.append((seg, 'coins never a constraint after day 3', _pct(b['coins_never_constraint']),
                     _pct(m['coins_never_constraint'])))
        rows.append((seg, 'rewarded / interstitial per DAU', '%.1f / %.1f' % (b['rewarded_dau'], b['inter_dau']),
                     '%.1f / %.1f' % (m['rewarded_dau'], m['inter_dau'])))
        rows.append((seg, 'median level day 30', str(b['level'][30]), str(m['level'][30])))
    wb = sum(SEGMENTS[s]['share'] * (Mb[s]['arpdau_iap'] + Mb[s]['arpdau_ads']) for s in Mb)
    wm = sum(SEGMENTS[s]['share'] * (M[s]['arpdau_iap'] + M[s]['arpdau_ads']) for s in M)
    rows.append(('all', 'ARPDAU (weighted, placeholder model)', '$%.3f' % wb, '$%.3f' % wm))
    return rows


# ---------------------------------------------------------------------------
# part 3: blestki (docs/10 4.2 / 4.11)
# ---------------------------------------------------------------------------
BLESTKI_SEGMENTS = ('f2p_noads', 'f2p_ads', 'minnow')
BLESTKI_HEADER = '## Blestki (docs/10 4.2, 4.11)'


def blestki_run(players=200, days=240, seed=7, over=None):
    saved = json.loads(json.dumps(CFG))
    CFG.update(over or {})
    try:
        T = LevelTable()
        out = {}
        for seg in BLESTKI_SEGMENTS:
            rnd = random.Random(seed * 131 + BLESTKI_SEGMENTS.index(seg))
            out[seg] = [run_player(seg, random.Random(rnd.random()), T, days)[0] for _ in range(players)]
        return out
    finally:
        CFG.clear()
        CFG.update(saved)


def blestki_analyse(res, days):
    M = {}
    for seg, ps in res.items():
        n = len(ps)
        reach = sorted(p.blestki_1500_day if p.blestki_1500_day is not None else 10 ** 6 for p in ps)
        med = reach[n // 2]
        src = Counter()
        for p in ps:
            src.update(p.blestki_src)
        per_day = {k: v / n / days for k, v in src.items()}
        openers = [p for p in ps if p.dreamer is False]
        gaps = []
        for p in openers:
            ds = [d for d, k in p.chests if k == 'small']
            gaps += [b - a for a, b in zip(ds, ds[1:])]
        first = sorted(min([d for d, k in p.chests if k == 'small'] or [10 ** 6]) for p in openers)
        smalls = [sum(1 for _, k in p.chests if k == 'small') for p in openers]
        dreamers = [p for p in ps if p.dreamer]
        M[seg] = {
            'median_1500': med, 'reached': sum(1 for x in reach if x < 10 ** 6) / n,
            'p25_1500': reach[n // 4], 'p75_1500': reach[3 * n // 4],
            'per_day': per_day, 'per_day_total': sum(per_day.values()),
            'small_gap_median': _med(gaps) if gaps else None,
            'small_gap_min_share': (sum(1 for g in gaps if g < 14) / len(gaps)) if gaps else 0.0,
            'small_per_opener': (sum(smalls) / len(smalls)) if smalls else 0.0,
            'small_days_per_chest': (days / (sum(smalls) / len(smalls))) if smalls and sum(smalls) else None,
            'first_small_median': first[len(first) // 2] if first else None,
            'dreams_per_dreamer': (sum(len(p.dreams) for p in dreamers) / len(dreamers)) if dreamers else 0.0,
            'level_end': _med([p.level for p in ps]),
        }
    return M


def blestki_targets(M):
    rows = []
    v = M['f2p_noads']['median_1500']
    rows.append(('F2P (no ads): median days to 1 500 earned blestki 140-200', str(v), 'ok' if 140 <= v <= 200 else '**miss**'))
    v = M['f2p_ads']['median_1500']
    rows.append(('F2P (ads): median days to 1 500 earned blestki 80-120', str(v), 'ok' if 80 <= v <= 120 else '**miss**'))
    for seg in ('f2p_noads', 'f2p_ads'):
        g = M[seg]['small_days_per_chest']
        rows.append(('%s: a chest opener gets the small star chest at most every 14 days' % seg,
                     '%s days per chest' % ('%.0f' % g if g else 'never'),
                     'ok' if g is None or g >= 14 else '**IMBA**'))
    return rows


def blestki_section(M, players, days, sens=None):
    L = [BLESTKI_HEADER, '',
         'Generated by `python3 -I tools/sim_economy.py` (part 3): %d players per segment, %d days. Duplicates use '
         'the real card rarities of `cards_bugs.json` and the pack odds of the game (55/27/12/5/1, the last card of a '
         'pack at least `min_rarity`), the album restarts every 56 days. Mastery sources: `blestki_sources` '
         '(gold frame 2, first boss win 5, museum room 10 + a common pack, weekly masterpiece 10 from level 60). '
         'From level 10 half of the players set a 1 500 Dream and save; the other half decide weekly: big chest '
         '(800, 30%%) or small chest (300) when affordable.' % (players, days), '',
         '| Target | Value | Status |', '|---|---|---|']
    for t, v, st in blestki_targets(M):
        L.append('| %s | %s | %s |' % (t, v, st))
    L += ['', '| Segment | median days to 1 500 (p25-p75) | reached in %d days | blestki / day | duplicates | gold frame '
          '| boss | rooms | masterpiece | small chests per opener | days per small chest | first small chest (median day) '
          '| Dreams bought per dreamer | median level day %d |' % (days, days),
          '|---|---|---|---|---|---|---|---|---|---|---|---|---|---|']
    for seg, m in M.items():
        pd = m['per_day']

        def f(k):
            return '%.2f' % pd.get(k, 0.0)

        def d(x):
            return '-' if x is None or x >= 10 ** 6 else str(x)
        L.append('| %s | %s (%s-%s) | %s | %.1f | %s | %s | %s | %s | %s | %.1f | %s | %s | %.2f | %d |' % (
            seg, d(m['median_1500']), d(m['p25_1500']), d(m['p75_1500']), _pct(m['reached']), m['per_day_total'],
            f('duplicates'), f('gold_frame'), f('boss_first_win'), f('room_done'), f('masterpiece_done'),
            m['small_per_opener'], '%.0f' % m['small_days_per_chest'] if m['small_days_per_chest'] else '-',
            d(m['first_small_median']), m['dreams_per_dreamer'], m['level_end']))
    L += ['', 'Gold frames: the model gives the gold frame to 50%% of finished paintings (`gold_frame_share`, the '
          'assumption of docs/10 4.2: players replay levels for 3 stars). Rooms: 15 rooms exist, so `room_done` dries '
          'up after the last room (~day 80-120); the per-day figure is the %d-day average.' % days]
    if sens:
        L += ['', 'Sensitivity (lower bound): gold frames only from the bot\'s first-try stars (s3 0.2-0.36, no replays):']
        for seg, m in sens.items():
            md = m['median_1500']
            L.append('- %s: median days to 1 500 %s, %.1f blestki / day (gold frame %.2f / day)' % (
                seg, 'over %d' % days if md >= 10 ** 6 else str(md), m['per_day_total'], m['per_day'].get('gold_frame', 0.0)))
        L.append('  If live data shows few gold frames (the bot case), apply the rule of docs/10 4.11 below.')
    L += ['', 'Rule of docs/10 4.11: if the no-ads median is > 220 days raise `blestki_sources.gold_frame` to 3; '
          'if < 120 lower `room_done` to 5.', '']
    return '\n'.join(L)


def write_blestki(M, players, days, sens=None):
    try:
        with open(REPORT, encoding='utf-8') as f:
            text = f.read()
    except OSError:
        text = ''
    k = text.find(BLESTKI_HEADER)
    if k >= 0:
        text = text[:k].rstrip() + '\n'
    text = text.rstrip() + '\n\n' + blestki_section(M, players, days, sens)
    with open(REPORT, 'w', encoding='utf-8') as f:
        f.write(text)


def run_blestki(argv):
    bp = int(_arg(argv, '--blestki-players', 200))
    bd = int(_arg(argv, '--blestki-days', 240))
    seed = int(_arg(argv, '--seed', 1)) + 6
    M = blestki_analyse(blestki_run(bp, bd, seed), bd)
    sens = blestki_analyse(blestki_run(bp, bd, seed, {'gold_frame_share': None}), bd)
    write_blestki(M, bp, bd, sens)
    for r in blestki_targets(M):
        print(' | '.join(r))
    return M


def analyse_long(res, ld):
    out = {}
    pts = sorted({7, 30, ld})
    for seg, rows in res.items():
        logs = [lg for _, lg in rows]
        P = [p for p, _ in rows]
        n = len(rows)
        m = {'n': n}
        for key in ('level', 'coins', 'gems', 'stars', 'fame_lv', 'sets_total'):
            m[key] = {dd: _med([lg[dd - 1][key] for lg in logs]) for dd in pts}
        m['fame50'] = sum(1 for p in P if p.fame_lv >= FAME_MAX) / n
        m['rooms'] = _med([p.rooms_done for p in P])
        out[seg] = m
    return out


def _old_tables(text):
    """{section title: {segment: [cells]}} of the markdown tables of a previous report."""
    out, cur = {}, None
    for line in text.split('\n'):
        if line.startswith('## '):
            cur = line[3:].strip()
            out[cur] = {}
        elif cur and line.startswith('| ') and not line.startswith('|---'):
            cells = [c.strip() for c in line.strip().strip('|').split('|')]
            out[cur][cells[0]] = cells[1:]
    return out


CHANGES = [
    'Round 14 (design review: "rewards are flat for all 1000 levels, the luxury decor price keeps growing, the plain '
    'Fame steps read as nothing, the hall reward is 10 blestki + a common pack"; parents: "the video task gates the '
    'daily chest"). "Previous" below = the RC of 1.1.0 run through the same model (`BR_RC_JSON=<old json>`), so the '
    'columns compare values, not model changes.',
    'RC: `museum_room_done_reward` 10 blestki + common pack -> 300 coins, 10 gems, a rare pack, 25 blestki, and a gold '
    'pack on every 3rd hall (meeting values). `reward_level_coins_growth` (new): +3 coins per 100 levels, at most +30 '
    '(the review asked +5 / +40: with it F2P (ads) held 5 300 coins on day 14 and 31% never met a coin limit). '
    '`level_chest`: +10 coins per 100 levels, at most +100. `decor_luxury_coins`: a ceiling of 2 400 (level 300), '
    '`per_level` stays 6 (the review asked 3: F2P (ads) coins on day 30 went 3 204 -> 11 205 and 64% never met a coin '
    'limit, the luxury decor is the coin sink of the ad watchers). `fame_step_coins` (new): the coin step 50 + 10 x '
    'level (was 50 + 5 x level), the gem step 5 gems + 50 + 5 x level coins (was 50). `museum_wing` (new): 56 stars '
    'a wing room (was 68). `ui_reveal_levels.daily_puzzle` 60 -> 25. `daily_tasks_pool` (new): three tasks a day from '
    'a pool, the video is a bonus fourth task that no longer gates the chest.',
    'Model: daily tasks: a player who wins 5 / 3 / 1 levels finishes 3 / 2 / 1 chest tasks (a non-level task of the '
    'pool is done on 80% of days); the all-tasks chest (`all_done_gems`, 15) needs the three chest tasks only; an ad '
    'watcher also finishes the bonus video task. Before: 2 tasks without a video, 3 and the chest only with one (the '
    'chest gems were not modelled at all). Hall reward: `bonus` on every `bonus_every`-th hall. Luxury price: `max`. '
    'Level coins / chest growth, Fame steps and the wing room stars read their RC keys.',
    'Result: progress is unchanged (level on day 30 within 1%). F2P (no ads) coins on day 30 1 857 -> ~2 120, on day 90 '
    '1 982 -> ~1 880; F2P (ads) day 30 3 204 -> ~4 640, day 90 3 704 -> ~2 440: more comes in (halls, the third task, '
    'growth), the continues and the luxury decor take it back, nothing piles up in the long run. Coin pressure stays '
    '(F2P (no ads) could not afford something on day 30: 30% -> 23%, target >= 15%), early pressure is softer (by '
    'day 3: 38% -> 31%; the lobby pays 300 coins on day 1). F2P (no ads) gems on day 30 139 -> ~260: the chest of the '
    'three tasks (15 gems) is now reachable without a video. Lever if this is too generous: '
    '`daily_tasks_reward.all_done_gems`.',
    'Targets: the row "Lives 8-20% of IAP" is informational now (meeting C15: lives are not tightened, the target '
    'is dropped; docs/09 1.7 "Lives").',
    'Known cost of the meeting values: 25 blestki a hall speeds the blestki pace (F2P (no ads) 1 500 blestki in 75 -> '
    '56 days, the small star chest every 16 -> 12 days = the guard row below turns IMBA). Lever: '
    '`museum_room_done_reward.blestki` (15 keeps the chest at ~14 days).',
]


def changes_section(old_text, M):
    L = ['## Changes since last run\n']
    L += ['- ' + c for c in CHANGES]
    L.append('- RC keys read: %d%s.' % (len(RC_USED), (' (missing, default used: %s)' % ', '.join(sorted(RC_MISSING)))
                                         if RC_MISSING else ''))
    L.append('')
    old = _old_tables(old_text) if old_text else {}
    prog = old.get('Progress (median level reached; levels per active day)', {})
    coins = old.get('Coins (median at the end of the day)', {})
    gems = old.get('Gems (median at the end of the day)', {})
    if prog and coins:
        L.append('Previous run -> this run (medians; previous columns day 1/3/7/14/30):\n')
        L.append('| Segment | level d7 | level d30 | coins d7 | coins d30 | gems d7 | gems d30 |')
        L.append('|---|---|---|---|---|---|---|')
        for s, m in M.items():
            def pair(tab, i, now):
                v = tab.get(s, [])
                return '%s -> %s' % (v[i] if len(v) > i else '-', now)
            L.append('| %s | %s | %s | %s | %s | %s | %s |' % (
                s, pair(prog, 2, m['level'][7]), pair(prog, 4, m['level'][30]), pair(coins, 2, m['coins'][7]),
                pair(coins, 4, m['coins'][30]), pair(gems, 2, m['gems'][7]), pair(gems, 4, m['gems'][30])))
        L.append('')
    # targets: previous report -> this run
    prev = {}
    if old_text and '## Targets of docs/09' in old_text:
        for line in old_text.split('## Targets of docs/09', 1)[1].split('\n## ', 1)[0].splitlines():
            c = [x.strip() for x in line.strip().strip('|').split('|')]
            if len(c) == 3 and c[0] not in ('Target', '---'):
                prev[c[0]] = (c[1], c[2])
    if prev and TARGETS_NOW:
        L.append('Targets, previous run -> this run:\n')
        L.append('| Target | previous | this run |')
        L.append('|---|---|---|')
        for t, v, st in TARGETS_NOW:
            pv, ps = prev.get(t, ('-', ''))
            L.append('| %s | %s %s | %s %s |' % (t, pv, '' if ps == 'ok' else ps, v, '' if st == 'ok' else st))
        L.append('')
    return L


TARGETS_NOW = []


def main(argv):
    if '--no-treats' in argv:
        TREATS['on'] = False
    players = int(_arg(argv, '--players', 1000))
    days = int(_arg(argv, '--days', 30))
    seed = int(_arg(argv, '--seed', 1))
    if '--calendar' in argv:
        CFG['calendar'] = _arg(argv, '--calendar', 'rotation')      # rotation | rc_passes
    if '--blestki-only' not in argv:
        try:
            with open(REPORT, encoding='utf-8') as f:
                old_text = f.read()
        except OSError:
            old_text = ''
        M, T = run_variant(players, days, seed, {}, True)
        Mb, _ = run_variant(players, days, seed, BASELINE, False)
        long_run = None
        ld = int(_arg(argv, '--long-days', 90))
        if ld > days:
            lp = int(_arg(argv, '--long-players', 300))
            res = simulate(lp, ld, seed + 100, LevelTable())
            long_run = (analyse_long(res, ld), ld)
        notes = targets(M, T)
        TARGETS_NOW[:] = notes
        write_report(M, days, players, notes, compare_rows(Mb, M), T, long_run, changes_section(old_text, M))
        for r in notes:
            print(' | '.join(r))
    if '--no-blestki' not in argv:
        run_blestki(argv)
    print('wrote', REPORT)


if __name__ == '__main__':
    if '--measure' in sys.argv:
        measure(sys.argv)
    else:
        main(sys.argv)
