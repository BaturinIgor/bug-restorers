#!/usr/bin/env python3
""""Museum Walk" dice board: laps per event from dice income (LiveEventsDigBoard.swift, BoardMilestones.swift).

Stdlib only:  python3 -I tools/sim_board.py [--players 20000] [--seed 1]

Board: the exact ring of BoardRules.path (28 tiles, 2 arrows, 2 "back", double, 2 extra-roll dice tiles, mystery
extra roll every 4th roll index) -> ~6.85 rolls per lap.
Dice income per event (all numbers from RC `board_milestones` in tools/remote_config_defaults.json, the event
params of EventCalendar(.Fix).swift):
  start_rolls (3) + rolls_per_win (1) x wins + free daily rolls (first board visit of a UTC day; `daily_rolls`
  for events up to `long_event_days`, `daily_rolls_long` for longer ones) + rolls of the lap milestones
  + gem packs (`pack_rolls` for `pack_gems`, at most `pack_limit` per event).
Players: engagement z ~ N(0, 1); wins on an active day = 10 x exp(0.6 z) (median 10, p95 ~27, cap 35; the economy
sim's segments play 8.6-18.8 wins a day); share of active days = 0.72 + 0.18 z (0.25..1).
Targets (owner, Dec 2026): median 10-15 laps, engaged (p75-p90) 30-50, top 5% with some purchases 100.
"""
import json
import math
import os
import random
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
RC_JSON = os.path.join(HERE, 'remote_config_defaults.json')

PATH = ('start coin heart gem mystery trap arrow coin double pack coin heart dice back chest '
        'coin key star arrow trap mystery gem coin key coin dice back chest').split()
SHORTCUTS = {6: 10, 18: 23}


def config():
    with open(RC_JSON, encoding='utf-8') as f:
        p = json.load(f)['parameters']
    return json.loads(p['board_milestones']['defaultValue']['value'])


class Board:
    def __init__(self, rnd):
        self.rnd, self.pos, self.laps, self.double, self.rolls = rnd, 0, 0, False, 0

    def roll(self):
        """One roll (BoardEngine.move). Returns True when the roll gave an extra roll."""
        steps = self.rnd.randint(1, 6) * (2 if self.double else 1)
        self.double = False
        self.laps += (self.pos + steps) // len(PATH)
        self.pos = (self.pos + steps) % len(PATH)
        t, extra = PATH[self.pos], False
        if t == 'arrow':
            target = SHORTCUTS[self.pos]
            if target < self.pos:
                self.laps += 1
            self.pos = target
        elif t == 'back':
            self.pos = max(0, self.pos - 3)
        elif t == 'double':
            self.double = True
        elif t == 'dice':
            extra = True
        elif t == 'mystery' and self.rolls % 4 == 2:
            extra = True
        self.rolls += 1
        return extra


def play_event(rnd, cfg, days, z, packs=0, rolls_per_win=1):
    wins_day = min(35.0, 10 * math.exp(0.6 * z))
    active = max(0.25, min(1.0, 0.72 + 0.18 * z))
    long_event = days > cfg['long_event_days']
    daily = cfg['daily_rolls_long'] if long_event else cfg['daily_rolls']
    ms = {m['lap']: m.get('rolls', 0) for m in cfg['milestones']}
    b = Board(rnd)
    tokens = 3
    bought = 0
    income = {'start': 3, 'wins': 0, 'daily': 0, 'milestones': 0, 'packs': 0}
    for day in range(days):
        if rnd.random() < active:
            w = max(0, int(round(rnd.gauss(wins_day, wins_day * 0.25))))
            tokens += daily + w * rolls_per_win
            income['daily'] += daily
            income['wins'] += w * rolls_per_win
        # a buyer spends its packs over the second half of the event
        if packs and day >= days // 2:
            k = min(packs - bought, math.ceil(packs / max(1, days - days // 2)))
            tokens += k * cfg['pack_rolls']
            income['packs'] += k * cfg['pack_rolls']
            bought += k
        while tokens > 0:
            tokens -= 1
            before = b.laps
            if b.roll():
                tokens += 1
            for lap in range(before + 1, b.laps + 1):
                tokens += ms.get(lap, 0)
                income['milestones'] += ms.get(lap, 0)
    return b.laps, income


def pct(v, q):
    v = sorted(v)
    return v[min(len(v) - 1, int(q * len(v)))]


def run(players, seed, cfg):
    out = []
    for days, label in ((9, 'year-round rotation (9 days)'), (14, 'seasonal / Valentine (14 days)')):
        rnd = random.Random(seed * 7 + days)
        zs = [rnd.gauss(0, 1) for _ in range(players)]
        laps = [play_event(rnd, cfg, days, z)[0] for z in zs]
        z95 = 1.645
        top = {}
        for packs in (0, 5, 10, 15, cfg['pack_limit']):
            res = [play_event(rnd, cfg, days, z95 + abs(rnd.gauss(0, 0.25)), packs) for _ in range(400)]
            top[packs] = (pct([r[0] for r in res], 0.5), res[0][1])
        ms = sorted(m['lap'] for m in cfg['milestones'])
        reach = {m: sum(1 for x in laps if x >= m) / len(laps) for m in ms}
        out.append((label, days, laps, top, reach))
    return out


def report(cfg, results):
    lines = ['# Museum Walk: laps per event', '',
             'Config: RC `board_milestones` — daily_rolls %d (events <= %d days) / %d (longer), pack %d rolls for %d gems '
             '(max %d), milestone rolls %d in total.' % (cfg['daily_rolls'], cfg['long_event_days'], cfg['daily_rolls_long'],
                                                       cfg['pack_rolls'], cfg['pack_gems'], cfg['pack_limit'],
                                                       sum(m.get('rolls', 0) for m in cfg['milestones'])), '']
    for label, days, laps, top, reach in results:
        lines.append('## %s' % label)
        lines.append('')
        lines.append('| p25 | median | p75 | p90 | p95 (no purchases) | p99 |')
        lines.append('|---|---|---|---|---|---|')
        lines.append('| %d | %d | %d | %d | %d | %d |' % tuple(pct(laps, q) for q in (0.25, 0.5, 0.75, 0.9, 0.95, 0.99)))
        lines.append('')
        lines.append('Top 5% player (z = 1.645+), median laps by gem packs bought: ' +
                     ', '.join('%d packs (%d gems) -> %d' % (k, k * cfg['pack_gems'], v[0]) for k, v in top.items()))
        lines.append('')
        lines.append('Share of all players reaching each milestone: ' +
                     ', '.join('%d: %.1f%%' % (m, 100 * r) for m, r in reach.items()))
        lines.append('')
    return '\n'.join(lines)


def main(argv):
    players = int(argv[argv.index('--players') + 1]) if '--players' in argv else 20000
    seed = int(argv[argv.index('--seed') + 1]) if '--seed' in argv else 1
    cfg = config()
    print(report(cfg, run(players, seed, cfg)))


if __name__ == '__main__':
    main(sys.argv[1:])
