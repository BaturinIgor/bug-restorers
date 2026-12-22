#!/usr/bin/env python3
"""Bug Restorers: the "skill x habits" matrix and the late-game economy check (round 14 balance pass).

  python3 -I tools/sim_matrix.py matrix [--players 150] [--days 90] [--seed 1] [--procs 4] [--out-dir reports/balance_r14_data]
      Every cell = one skill tier x one habit profile, simulated with tools/sim_economy.py (same economy model,
      RC defaults of tools/remote_config_defaults.json) on the tier's own measured win rates:
        novice / regular / strong   reports/balance_r14_data/tier_<tier>.jsonl (tools/sim_bots.py tier)
        expert                      the exact solver: always wins in par (checked by sim_bots.py bots)
      Habits = volume (little: 1 session, 3 wins a day / a lot: 4-6 sessions of 11-16 min) x coins (saves / spends) x
      rewarded ads (no / yes) x money (none / low: starter pack + gold pass / high: VIP + gem packs + no ads).
      Writes matrix.csv (one row per cell and horizon: day 30 and day 90), matrix_stuck.json (levels with >= 5
      fails in a row, by tier), matrix_triggers.csv (first reason to pay: day, level).

  python3 -I tools/sim_matrix.py late [--players 300] [--days 90] [--seed 1]
      Meeting item 14 (late-game economy): the shipped RC against each proposal and all of them together, for
      the three free / low segments of sim_economy. Writes late_economy.csv.

Model limits are listed in reports/balance_r14.md. Stdlib only."""
import copy
import csv
import json
import os
import random
import statistics as st
import sys
import tempfile
from collections import Counter
from multiprocessing import Pool

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
sys.path.insert(0, HERE)
import sim_economy as E  # noqa: E402

DATA = os.path.join(ROOT, 'reports', 'balance_r14_data')
SKILLS = ['novice', 'regular', 'strong', 'expert']
SKILL_RU = {'novice': 'новичок', 'regular': 'обычный', 'strong': 'сильный', 'expert': 'эксперт'}

VOLUME = {
    'little': dict(sessions=(1, 1), session_min=(10, 14), wins_cap=3),
    'lot': dict(sessions=(4, 6), session_min=(11, 16)),
}
SPEND = {
    'saves': dict(coin_continue=0.0, boost_bias=0.5, coin_bias=0.0, decor_want=0.0, gem_bias=0.0),
    'spends': dict(coin_continue=0.7, boost_bias=1.3, coin_bias=1.5, decor_want=0.6, gem_bias=1.5),
}
ADS = {
    'noads': dict(ad_appetite=(0, 0), ad_need=0.0),
    'ads': dict(ad_appetite=(3, 10), ad_need=0.8),
}
PAY = {
    'free': dict(pay=False, gem_continue=0.0, buy_gems=0.0, lives_wait=True, iap={}),
    # low: the starter pack as soon as it is offered and the gold pass of every season pass; never a gem pack
    'low': dict(pay=True, gem_continue=0.4, buy_gems=0.0, lives_wait=True,
                iap={'starter_pack': 3.0, 'pass_gold': 2.0}),
    # high: starter, no ads, gold pass, VIP from level 40 (renewed), gem packs whenever gems run short
    'high': dict(pay=True, gem_continue=0.7, buy_gems=0.5, lives_wait=False,
                 iap={'starter_pack': 3.0, 'no_ads': 20.0, 'pass_gold': 2.0, 'vip_monthly': 10.0}),
}
HORIZONS = (30, 90)


def habit_name(v, s, a, pay):
    return '%s/%s/%s/%s' % (v, s, a, pay)


def make_segment(v, s, a, pay):
    seg = dict(share=0.0, skill=0.0)
    seg.update(VOLUME[v])
    seg.update(SPEND[s])
    seg.update(ADS[a])
    seg.update(PAY[pay])
    if pay != 'free' and SPEND[s]['coin_continue'] == 0:
        seg['gem_continue'] = seg['gem_continue'] * 0.5       # a saver who pays still rescues less often
    return seg


def register(name, seg, pay):
    E.SEGMENTS[name] = seg
    if pay == 'high':
        E.PACK_BY_SEG[name] = [1, 2, 3]
        E.CFG['decor_premium_prob'][name] = 0.08
        E.CFG['payer_gem_lives_prob'][name] = 0.6
        E.TREATS['near_miss_buy'][name] = 0.12
    elif pay == 'low':
        E.CFG['decor_premium_prob'][name] = 0.03
        E.CFG['payer_gem_lives_prob'][name] = 0.35
        E.TREATS['near_miss_buy'][name] = 0.0


# ---------------------------------------------------------------------------
# level tables per skill tier
# ---------------------------------------------------------------------------
def read_jsonl(path):
    rows = {}
    with open(path, encoding='utf-8') as f:
        for line in f:
            if line.strip():
                r = json.loads(line)
                rows[r['id']] = r
    return rows


def table_for(skill, data_dir=None):
    """sim_economy.LevelTable of a skill tier."""
    data_dir = data_dir or DATA
    if skill == 'expert':
        base = read_jsonl(os.path.join(data_dir, 'tier_regular.jsonl'))
        rows = []
        for i in sorted(base):
            r = {'id': i, 'diff': base[i]['diff'], 'par': base[i]['par'], 'p1': 1.0, 's3': 1.0, 's2': 0.0, 'near': 1.0,
                 'left': 0.0, 'c1': 1.0, 'c2': 1.0, 'c3': 1.0, 'lb1': 1.0, 'lb3': 1.0, 'vac': 1.0, 'rb': 1.0,
                 'ah': 1.0, 'xr': 1.0, 'un': 1.0}
            if i in E.BOSS_LEVELS:
                r.update({'b_' + k: r[k] for k in E.BOSS_KEYS})
            rows.append(r)
    else:
        src = read_jsonl(os.path.join(data_dir, 'tier_%s.jsonl' % skill))
        rows = []
        for i in sorted(src):
            r = {k: v for k, v in src[i].items() if k != 'n'}
            # a boss measured twice (2 x n runs, columns x and b_x): the table uses the mean of both
            for k in E.BOSS_KEYS:
                if 'b_' + k in r and k in r:
                    r['b_' + k] = round((r[k] + r['b_' + k]) / 2, 3)
            rows.append(r)
        # boss mercy measured with tools/sim_bots.py mercy (+1 charge): column mc of the boss rows
        mpath = os.path.join(data_dir, 'mercy_%s.jsonl' % skill)
        if os.path.exists(mpath):
            for i, m in read_jsonl(mpath).items():
                if i <= len(rows) and 'c1' in m:
                    rows[i - 1]['mc_gain'] = round(E.logit(m['c1']['p1']) - E.logit(m['plain']['p1']), 3)
    data = {'boss_levels': E.BOSS_LEVELS, 'levels': rows}
    fd, path = tempfile.mkstemp(suffix='.json')
    with os.fdopen(fd, 'w') as f:
        json.dump(data, f)
    try:
        return E.LevelTable(path)
    finally:
        os.unlink(path)


# ---------------------------------------------------------------------------
# one cell
# ---------------------------------------------------------------------------
def _q(xs, q):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(q * len(xs)))] if xs else 0


def _med(xs):
    return st.median(xs) if xs else 0


def _cell(args):
    skill, v, s, a, pay, players, days, seed = args
    name = habit_name(v, s, a, pay)
    register(name, make_segment(v, s, a, pay), pay)
    T = table_for(skill)
    rnd = random.Random('%d/%s/%s' % (seed, skill, name))
    res = [E.run_player(name, random.Random(rnd.random()), T, days) for _ in range(players)]
    rows = []

    def done1000(h):
        out = [next((i + 1 for i, d in enumerate(log[:h]) if d['level'] > 1000), None) for _, log in res]
        return [x for x in out if x is not None]

    for h in HORIZONS:
        if h > days:
            continue
        snap = [log[h - 1] for _, log in res]
        cum = lambda key: [sum(d[key] for d in log[:h]) for _, log in res]   # noqa: E731
        minutes, wins, attempts = cum('minutes'), cum('wins'), cum('attempts')
        rewards = [d['t_rewards_play'] for d in snap]
        rewards_all = [d['t_rewards'] for d in snap]
        stuck = [[lv for day, lv in p.stuck if day <= h] for p, _ in res]
        walls = [[lv for day, lv, n in p.walls if day <= h] for p, _ in res]
        coin_in, coin_out = [d['t_coin_in'] for d in snap], [d['t_coin_out'] for d in snap]
        gem_in, gem_out = [d['t_gem_in'] for d in snap], [d['t_gem_out'] for d in snap]
        lives_out_days = [sum(1 for d in log[:h] if d['stuck_events'] > 0) for _, log in res]
        plateau = []                      # longest run of played days without a new level
        for _, log in res:
            best = run = 0
            for d in log[:h]:
                run = run + 1 if (d['levels'] == 0 and d['attempts'] > 0) else 0
                best = max(best, run)
            plateau.append(best)
        row = {
            'skill': skill, 'volume': v, 'coins_habit': s, 'ads': a, 'pay': pay, 'day': h, 'players': players,
            'level_med': int(_med([d['level'] for d in snap])), 'level_p10': _q([d['level'] for d in snap], 0.1),
            'level_p90': _q([d['level'] for d in snap], 0.9),
            'wins_per_day': round(st.mean(wins) / h, 1), 'minutes_per_day': round(st.mean(minutes) / h, 1),
            'attempts_per_win': round(sum(attempts) / max(1, sum(wins)), 2),
            'stuck_levels_mean': round(st.mean(len(x) for x in stuck), 2),
            'stuck_players_pct': round(100 * sum(1 for x in stuck if x) / players),
            'walls10_mean': round(st.mean(len(x) for x in walls), 2),
            'plateau_days_max': max(plateau), 'plateau_3d_players_pct': round(100 * sum(1 for x in plateau if x >= 3) / players),
            'lives_lost_med': int(_med(cum('lives_lost'))),
            'days_out_of_lives_mean': round(st.mean(lives_out_days), 1),
            'boosters_used_med': int(_med([d['t_boost_used'] for d in snap])),
            'min_per_win': round(sum(minutes) / max(1, sum(wins)), 1),
            'min_per_reward': round(sum(minutes) / max(1, sum(rewards)), 1),          # rewards earned by playing
            'rewards_per_day_all': round(st.mean(rewards_all) / h, 1),                 # + login, wheel, tasks, ads
            'coins_med': int(_med([d['coins'] for d in snap])),
            'coin_in_per_day': round(st.mean(coin_in) / h), 'coin_out_per_day': round(st.mean(coin_out) / h),
            'coin_spent_share': round(sum(coin_out) / max(1, sum(coin_in)), 2),
            'gems_med': int(_med([d['gems'] for d in snap])),
            'gem_in_per_day': round(st.mean(gem_in) / h, 1), 'gem_out_per_day': round(st.mean(gem_out) / h, 1),
            'cant_afford_days_pct': round(100 * st.mean(sum(1 for d in log[:h] if d['cant_afford'] > 0) / h for _, log in res)),
            'usd_mean': round(st.mean(d['t_usd'] for d in snap), 2),
            'rooms_done_med': int(_med([d['t_rooms'] for d in snap])),
            # the bundled 1000 levels are over (the game then generates levels): share of players, median day
            'reach_1000_pct': round(100 * len(done1000(h)) / players),
            'day_reach_1000_med': int(_med(done1000(h))) if done1000(h) else '',
        }
        rows.append(row)
    # triggers: first reason to pay
    trig = []
    for tname in ('lives_out', 'fail_streak_3', 'near_miss_no_coins', 'boss_fail_x2', 'decor_no_coins'):
        got = [p.triggers[tname] for p, _ in res if tname in p.triggers]
        trig.append({'skill': skill, 'habit': name, 'trigger': tname, 'players_pct': round(100 * len(got) / players),
                     'day_med': int(_med([g[0] for g in got])) if got else '',
                     'level_med': int(_med([g[1] for g in got])) if got else ''})
    # the three offers that appear by level (RC: starter offer from level 5, pass 30, VIP 40)
    for tname, lvl in (('starter_offer', 5), ('gold_pass', int(E._rc_value('pass_unlock_level', 30))),
                       ('vip', int(E._rc_value('vip_paywall_min_level', 40)))):
        got = [next((i + 1 for i, d in enumerate(log) if d['level'] >= lvl), None) for _, log in res]
        got = [g for g in got if g is not None]
        trig.append({'skill': skill, 'habit': name, 'trigger': tname, 'players_pct': round(100 * len(got) / players),
                     'day_med': int(_med(got)) if got else '', 'level_med': lvl})
    stuck_levels = Counter(lv for p, _ in res for _, lv in p.stuck)
    wall_levels = Counter(lv for p, _ in res for _, lv, _ in p.walls)
    buys = Counter(prod for p, _ in res for _, _, prod, _ in p.purchases)
    first_buy = [p.purchases[0] for p, _ in res if p.purchases]
    extra = {'skill': skill, 'habit': name, 'stuck': stuck_levels.most_common(40), 'walls': wall_levels.most_common(40),
             'purchases': buys.most_common(12),
             'first_buy_day_med': int(_med([b[0] for b in first_buy])) if first_buy else None,
             'first_buy_level_med': int(_med([b[1] for b in first_buy])) if first_buy else None}
    return rows, trig, extra


def _arg(argv, name, default):
    return argv[argv.index(name) + 1] if name in argv else default


def job_matrix(argv):
    players = int(_arg(argv, '--players', 150))
    days = int(_arg(argv, '--days', 90))
    seed = int(_arg(argv, '--seed', 1))
    procs = int(_arg(argv, '--procs', os.cpu_count() or 4))
    out_dir = _arg(argv, '--out-dir', DATA)
    skills = _arg(argv, '--skills', ','.join(SKILLS)).split(',')
    jobs = [(sk, v, s, a, pay, players, days, seed) for sk in skills for v in VOLUME for s in SPEND for a in ADS
            for pay in PAY]
    with Pool(procs) as pool:
        out = pool.map(_cell, jobs, chunksize=1)
    rows = [r for o in out for r in o[0]]
    trig = [r for o in out for r in o[1]]
    extra = [o[2] for o in out]
    os.makedirs(out_dir, exist_ok=True)
    for name, data in (('matrix.csv', rows), ('matrix_triggers.csv', trig)):
        with open(os.path.join(out_dir, name), 'w', newline='', encoding='utf-8') as f:
            w = csv.DictWriter(f, fieldnames=list(data[0].keys()))
            w.writeheader()
            w.writerows(data)
    with open(os.path.join(out_dir, 'matrix_stuck.json'), 'w', encoding='utf-8') as f:
        json.dump(extra, f, separators=(',', ':'))
        f.write('\n')
    print('wrote matrix.csv (%d rows), matrix_triggers.csv, matrix_stuck.json in %s' % (len(rows), out_dir))


# ---------------------------------------------------------------------------
# late-game economy (meeting item 14)
# ---------------------------------------------------------------------------
LATE_VARIANTS = [
    ('shipped', {}),
    ('room_reward', {'museum_room_done': {'coins': 300, 'gems': 10, 'packs': {'rare': 1}, 'blestki': 25}}),
    ('room_reward+gold_every_3', {'museum_room_done': {'coins': 300, 'gems': 10, 'packs': {'rare': 1}, 'blestki': 25},
                                  'room_gold_pack_every': 3}),
    ('level_coins_+5_per_100', {'level_coins_per_100': 5, 'level_coins_growth_cap': 40, 'chest_coins_per_100_extra': 10}),
    ('level_coins_+10_per_100', {'level_coins_per_100': 10, 'level_coins_growth_cap': 90, 'chest_coins_per_100_extra': 20}),
    # not in the meeting's list: the painting chest (400 coins + magnifier per 4 levels) paid again on 501-1000
    ('painting_chest_501+', {'painting_unique_levels': 1000}),
    ('daily_puzzle_25', {'daily_puzzle_level': 25}),
    ('wing_56', {'wing_room_stars': 56}),
    ('decor_cap_2400', {'decor_luxury_coins_per_level': 3, 'decor_luxury_cap': 2400}),
    ('all', {'museum_room_done': {'coins': 300, 'gems': 10, 'packs': {'rare': 1}, 'blestki': 25},
             'room_gold_pack_every': 3, 'level_coins_per_100': 5, 'level_coins_growth_cap': 40,
             'chest_coins_per_100_extra': 10, 'daily_puzzle_level': 25, 'wing_room_stars': 56,
             'decor_luxury_coins_per_level': 3, 'decor_luxury_cap': 2400}),
]
LATE_SEGMENTS = ('f2p_noads', 'f2p_ads', 'minnow')


def _late(args):
    name, over, players, days, seed, tier = args
    E.CFG.update(copy.deepcopy(over))
    T = table_for(tier)
    rows = []
    for seg in LATE_SEGMENTS:
        rnd = random.Random(seed * 31 + list(E.SEGMENTS).index(seg))
        res = [E.run_player(seg, random.Random(rnd.random()), T, days) for _ in range(players)]
        for h in (30, 60, 90):
            if h > days:
                continue
            snap = [log[h - 1] for _, log in res]
            lvl = int(_med([d['level'] for d in snap]))
            # rooms open at this level (bundled rooms by level_from, then 2 wing rooms per 50 levels)
            open_rooms = 0
            while E.museum_room(open_rooms)[1] <= lvl - 1 or open_rooms == 0:
                open_rooms += 1
            last30 = [(log[h - 1]['t_coin_in'] - log[h - 31]['t_coin_in']) / 30 if h > 30 else log[h - 1]['t_coin_in'] / h
                      for _, log in res]
            last30o = [(log[h - 1]['t_coin_out'] - log[h - 31]['t_coin_out']) / 30 if h > 30 else log[h - 1]['t_coin_out'] / h
                       for _, log in res]
            lv30 = [(log[h - 1]['level'] - (log[h - 31]['level'] if h > 30 else 1)) / min(h, 30) for _, log in res]
            rows.append({
                'variant': name, 'segment': seg, 'day': h, 'level_med': lvl,
                'levels_per_day_last30': round(st.mean(lv30), 1),
                'coins_med': int(_med([d['coins'] for d in snap])),
                'coin_in_per_day_last30': round(st.mean(last30)), 'coin_out_per_day_last30': round(st.mean(last30o)),
                'coin_in_per_level_last30': round(st.mean(last30) / max(0.1, st.mean(lv30)), 1),
                'gems_med': int(_med([d['gems'] for d in snap])),
                'gem_in_per_day': round(st.mean(d['t_gem_in'] for d in snap) / h, 1),
                'rooms_done_med': int(_med([d['t_rooms'] for d in snap])), 'rooms_open': open_rooms,
                'stars_unspent_med': int(_med([d['stars'] for d in snap])),
                'blestki_earned_med': int(_med([d['t_blestki'] for d in snap])),
                'cant_afford_days_pct': round(100 * st.mean(sum(1 for d in log[max(0, h - 30):h] if d['cant_afford'] > 0) / min(h, 30)
                                                           for _, log in res)),
                'cant_afford_decor_pct': round(100 * st.mean(sum(1 for d in log[max(0, h - 30):h] if d['cant_afford_decor'] > 0) / min(h, 30)
                                                            for _, log in res)),
            })
    return rows


def job_late(argv):
    players = int(_arg(argv, '--players', 300))
    days = int(_arg(argv, '--days', 90))
    seed = int(_arg(argv, '--seed', 1))
    procs = int(_arg(argv, '--procs', os.cpu_count() or 4))
    out_dir = _arg(argv, '--out-dir', DATA)
    tier = _arg(argv, '--tier', 'regular')
    jobs = [(name, over, players, days, seed, tier) for name, over in LATE_VARIANTS]
    with Pool(procs, maxtasksperchild=1) as pool:      # a fresh process per variant: CFG is patched in place
        out = pool.map(_late, jobs, chunksize=1)
    rows = [r for o in out for r in o]
    path = os.path.join(out_dir, 'late_economy.csv')
    with open(path, 'w', newline='', encoding='utf-8') as f:
        w = csv.DictWriter(f, fieldnames=list(rows[0].keys()))
        w.writeheader()
        w.writerows(rows)
    print('wrote', path, len(rows), 'rows')


if __name__ == '__main__':
    jobs = {'matrix': job_matrix, 'late': job_late}
    if len(sys.argv) < 2 or sys.argv[1] not in jobs:
        print(__doc__)
        sys.exit(2)
    jobs[sys.argv[1]](sys.argv[2:])
