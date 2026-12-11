#!/usr/bin/env python3
"""«Теплица» (docs/16-greenhouse.md): the greenhouse on top of the economy sim.

    python3 -I tools/sim_greenhouse.py [--players 150] [--days 120] [--seed 3]

Runs tools/sim_economy.py twice with the same seed: baseline (no greenhouse) and with the greenhouse played
once a day at the end of the day's museum step (`museum` is wrapped; growth is simulated on a real 24 h clock
with the day's check-ins spread over 14 waking hours, plants keep growing overnight). All numbers come from
RC `greenhouse` in tools/remote_config_defaults.json; the plant catalog (40 plants, grow minutes) mirrors
GameCore/Greenhouse.swift.

Player model: visits the greenhouse on `VISIT` of his days (one check-in per session, at most 4), claims the
daily seed, harvests, waters every growing plant (free), plants every empty plot (free seed first, else a seed
of the highest open tier whose herbarium page is not complete; bought only while coins stay >= RESERVE, the
price of a rescue, so boosters / continues are never starved), buys the next plot when coins >= price +
RESERVE. Ad watchers (f2p_ads, minnow) use the ad skips; nobody pays gems here (conservative). After the
herbarium is complete he keeps at most one tier-5 plant for petals only when coins >= 3 x RESERVE.
Writes reports/greenhouse_sim.md.
"""
import json
import os
import sys
from collections import Counter

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import sim_economy as se  # noqa: E402

ROOT = os.path.dirname(HERE)
REPORT = os.path.join(ROOT, 'reports', 'greenhouse_sim.md')

GROW = {  # plant -> (tier, minutes); mirrors GreenhouseCatalog.plants
    'daisy': (1, 10), 'cornflower': (1, 15), 'clover': (1, 20), 'bellflower': (1, 25), 'poppy': (1, 30),
    'dandelion': (1, 40), 'forgetmenot': (1, 45), 'buttercup': (1, 60),
    'tulip': (2, 90), 'rose': (2, 100), 'peony': (2, 120), 'lavender': (2, 120), 'sunflower': (2, 150),
    'iris': (2, 150), 'lily': (2, 180), 'hyacinth': (2, 180),
    'camellia': (3, 180), 'fuchsia': (3, 210), 'hibiscus': (3, 240), 'gardenia': (3, 240),
    'passionflower': (3, 300), 'magnolia': (3, 300), 'jasmine': (3, 360), 'begonia': (3, 360),
    'orchid': (4, 360), 'strelitzia': (4, 420), 'lotus': (4, 480), 'anthurium': (4, 480), 'bromeliad': (4, 540),
    'plumeria': (4, 540), 'heliconia': (4, 600), 'protea': (4, 600),
    'moonflower': (5, 600), 'starlily': (5, 660), 'crystalrose': (5, 720), 'fernflower': (5, 720),
    'goldlotus': (5, 780), 'dragonorchid': (5, 840), 'aurora': (5, 900), 'queenofnight': (5, 960),
}
VISIT = {'f2p_noads': 0.75, 'f2p_ads': 0.8, 'minnow': 0.85, 'dolphin': 0.85, 'whale': 0.9}
USES_ADS = {'f2p_ads': 1.0, 'minnow': 0.5, 'dolphin': 0.2, 'whale': 0.0, 'f2p_noads': 0.0}
RESERVE = 900          # = continue_cost_coins: a rescue always stays affordable
MAX_CHECKINS = 4


def gh_config():
    p = json.load(open(se.RC_JSON, encoding='utf-8'))['parameters']
    return json.loads(p['greenhouse']['defaultValue']['value'])


G = gh_config()


def tier_cfg(t):
    return G['tiers'][t - 1]


def pages(p, t=None):
    h = p.gh['harvests']
    return sum(1 for k, (tt, _) in GROW.items() if (t is None or tt == t) and h[k] >= tier_cfg(tt)['need'])


def tier_open(p, t):
    if t == 1:
        return True
    return tier_open(p, t - 1) and pages(p, t - 1) >= tier_cfg(t)['unlock_pages']


def pick_plant(p):
    """Highest open tier with an unfinished page; the plant with the fewest harvests (then the shortest)."""
    h = p.gh['harvests']
    for t in range(5, 0, -1):
        if not tier_open(p, t):
            continue
        todo = [k for k, (tt, _) in GROW.items() if tt == t and h[k] < tier_cfg(t)['need']]
        busy = Counter(x['plant'] for x in p.gh['plots'] if x)
        todo = [k for k in todo if h[k] + busy[k] < tier_cfg(t)['need']] or todo
        if todo:
            return min(todo, key=lambda k: (h[k] + busy[k], GROW[k][1]))
    return None


def gh_init(p):
    p.gh = dict(plots=[None] * G['start_plots'], extra=0, harvests=Counter(), nectar=0, petals=0, seeds=Counter(),
                milestones=set(), start_day=None, done_day=None, spent=0, plot_spent=0, ads=0, visitors=0,
                harvests_total=0, lives=0, packs=Counter())


def checkin(p, t_abs, day, first):
    gh = p.gh
    cfg = G
    # harvest
    for i, x in enumerate(gh['plots']):
        if x and x['ready'] <= t_abs:
            k = x['plant']
            tc = tier_cfg(GROW[k][0])
            gh['harvests'][k] += 1
            gh['harvests_total'] += 1
            gh['nectar'] += tc['nectar']
            gh['petals'] += round(tc['petals'] * cfg.get('petal_mult', 1))
            if tc.get('visitor', 0) and p.rnd.random() < tc['visitor']:
                gh['visitors'] += 1
                pool = cfg['visitor_pool']
                rew = pool[se._weighted(p.rnd, pool)]['reward']
                p.earn({k: v for k, v in rew.items() if k in ('coins', 'gems', 'boosters', 'packs')}, 'greenhouse')
            gh['plots'][i] = None
    # milestones
    n = pages(p)
    for m in cfg['milestones']:
        if m['pages'] <= n and m['pages'] not in gh['milestones']:
            gh['milestones'].add(m['pages'])
            r = {k: v for k, v in m['reward'].items() if k in ('coins', 'gems', 'boosters', 'packs')}
            p.earn(r, 'greenhouse')
    if n >= len(GROW) and gh['done_day'] is None:
        gh['done_day'] = day
    # petals -> packs (the biggest affordable), nectar -> lives when short
    for o in sorted(cfg['petal_packs'], key=lambda o: -o['petals']):
        while gh['petals'] >= o['petals']:
            gh['petals'] -= o['petals']
            gh['packs'][o['pack']] += 1
            p.earn({'packs': {o['pack']: 1}}, 'greenhouse')
    while gh['nectar'] >= cfg['nectar_per_life'] and p.lives < p.lives_max(day):
        gh['nectar'] -= cfg['nectar_per_life']
        p.lives += 1
        gh['lives'] += 1
    if first and cfg.get('daily_gift', True):
        k = pick_plant(p)
        if k:
            gh['seeds'][k] += 1
    # buy a plot
    i = gh['extra']
    if i < len(cfg['plots']):
        pr = cfg['plots'][i]
        if p.level >= pr['level'] and p.coins >= pr['coins'] + RESERVE:
            p.coins -= pr['coins']
            p.coin_sink['greenhouse_plot'] += pr['coins']
            gh['plot_spent'] += pr['coins']
            gh['extra'] += 1
            gh['plots'].append(None)
    # plant
    for i, x in enumerate(gh['plots']):
        if x:
            continue
        k = pick_plant(p)
        rich_extra = False
        if k is None:
            if p.coins < 3 * RESERVE or any(y and y['plant'] == 'queenofnight' for y in gh['plots']):
                break
            k = 'queenofnight'
            rich_extra = True
        t, mins = GROW[k]
        if gh['seeds'][k] > 0 and not rich_extra:
            gh['seeds'][k] -= 1
        else:
            price = tier_cfg(t)['seed']
            if p.coins < price + RESERVE:
                break
            p.coins -= price
            p.coin_sink['greenhouse_seed'] += price
            gh['spent'] += price
        grow = mins * cfg.get('grow_mult', 1)
        gh['plots'][i] = dict(plant=k, start=t_abs, ready=t_abs + grow, watered=False)
    # water (free) + ad skips
    for x in gh['plots']:
        if x and not x['watered'] and x['ready'] > t_abs:
            x['watered'] = True
            x['ready'] = max(t_abs, x['ready'] - (x['ready'] - x['start']) * cfg['water_cut'])
    if p.rnd.random() < USES_ADS[p.seg]:
        for _ in range(cfg['ad_daily_cap'] - gh['ads_today']):
            grow = [x for x in gh['plots'] if x and x['ready'] > t_abs]
            if not grow or p.ads_today >= se.CFG.get('ads_soft_cap', 10):
                break
            x = max(grow, key=lambda x: x['ready'])
            x['ready'] = max(t_abs, x['ready'] - cfg['ad_skip_min'])
            gh['ads_today'] += 1
            gh['ads'] += 1
            p.ads_today += 1


def greenhouse_day(p, day):
    if not hasattr(p, 'gh'):
        gh_init(p)
    if not G.get('enabled', True) or p.level < G['min_level']:
        return
    if p.gh['start_day'] is None:
        p.gh['start_day'] = day
    p.gh['ads_today'] = 0
    if p.rnd.random() > VISIT[p.seg]:
        return
    n = min(MAX_CHECKINS, p.rnd.randint(*p.S['sessions']))
    times = sorted(p.rnd.uniform(0, 14 * 60) for _ in range(n))
    for j, t in enumerate(times):
        checkin(p, day * 1440 + t, day, j == 0)


ORIG_MUSEUM = se.museum


def museum_with_greenhouse(p, day):
    ORIG_MUSEUM(p, day)
    greenhouse_day(p, day)


def run(players, days, seed, on):
    se.museum = museum_with_greenhouse if on else ORIG_MUSEUM
    return se.simulate(players, days, seed, se.LevelTable())


def med(xs):
    xs = sorted(xs)
    return xs[len(xs) // 2] if xs else 0


def pct(xs, q):
    xs = sorted(xs)
    return xs[min(len(xs) - 1, int(q * len(xs)))] if xs else 0


def main(argv):
    players = int(se._arg(argv, '--players', 150))
    days = int(se._arg(argv, '--days', 120))
    seed = int(se._arg(argv, '--seed', 3))
    base = run(players, days, seed, False)
    gh = run(players, days, seed, True)
    lines = ['# «Теплица»: симуляция экономики', '',
             'Сгенерировано `python3 -I tools/sim_greenhouse.py --players %d --days %d --seed %d` '
             '(tools/sim_economy.py + теплица, RC `greenhouse`). Одинаковый seed: «база» = без теплицы.' % (players, days, seed), '',
             '| Сегмент | Доход монет/день | Теплица, монет/день открытой теплицы | Доля дохода | Монеты д.60: база → теплица '
             '| Монеты на спасения+бустеры/день: база → теплица | Уровень д.60: база → теплица | Гербарий 40/40: p25 / медиана / p75, дней | Видео теплицы/день |',
             '|---|---|---|---|---|---|---|---|---|']
    summary = {}
    for seg in se.SEGMENTS:
        rb, rg = base[seg], gh[seg]
        n = len(rg)
        inc = sum(sum(p.coin_src.values()) for p, _ in rg) / n / days
        # mid-game window: days 20..60 from the coin sinks' daily deltas is not logged; use totals per active day
        gh_spent = [(p.gh['spent'] + p.gh['plot_spent']) / max(1, days - (p.gh['start_day'] or days) + 1) for p, _ in rg]
        share = med(gh_spent) / inc if inc else 0
        cb = med(dl[59]['coins'] for _, dl in rb) if days >= 60 else 0
        cg = med(dl[59]['coins'] for _, dl in rg) if days >= 60 else 0

        def boost(rs):
            tot = sum(sum(v for k, v in p.coin_sink.items() if k.startswith('booster') or k in ('continue', 'lives'))
                      for p, _ in rs)
            return tot / len(rs) / days
        lb = med(dl[59]['level'] for _, dl in rb) if days >= 60 else 0
        lg = med(dl[59]['level'] for _, dl in rg) if days >= 60 else 0
        done = [(p.gh['done_day'] - p.gh['start_day']) if p.gh['done_day'] else 10 ** 6 for p, _ in rg]
        fmt = lambda v: ('>%d' % days) if v >= 10 ** 6 else str(v)
        ads = sum(p.gh['ads'] for p, _ in rg) / n / days
        lines.append('| %s | %d | %d | %d%% | %d → %d | %d → %d | %d → %d | %s / %s / %s | %.1f |' % (
            seg, inc, med(gh_spent), round(share * 100), cb, cg, boost(rb), boost(rg), lb, lg,
            fmt(pct(done, 0.25)), fmt(med(done)), fmt(pct(done, 0.75)), ads))
        summary[seg] = dict(share=share, done=med(done))
        print(seg, 'income/day %d, greenhouse/day %d (%.0f%%), herbarium median %s days' % (inc, med(gh_spent), share * 100, fmt(med(done))))
    lines += ['', 'Пояснения: «Теплица, монет/день» — семена + грядки, делённые на дни с открытой теплицей (медиана). '
              '«Спасения+бустеры» — монеты, потраченные на продолжения, бустеры и жизни: теплица их не вытесняет, '
              'потому что игрок покупает семена только из остатка сверх цены одного спасения (%d).' % RESERVE, '']
    os.makedirs(os.path.dirname(REPORT), exist_ok=True)
    with open(REPORT, 'w', encoding='utf-8') as f:
        f.write('\n'.join(lines))
    print('wrote', REPORT)


if __name__ == '__main__':
    main(sys.argv)
