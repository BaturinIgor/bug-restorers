#!/usr/bin/env python3
"""Bug Restorers: parity check of the bot engine against the board rules that mirror Swift.

tools/gen_levels.py has two implementations of the rules:
  * the BOARD engine (`cells_to_eat`, `apply_cells`, `mold_hardens`, `is_dead_end`): a line-by-line mirror of
    Game/Rules.swift (`cellsToEat`, `cellsToEatMech`, `moldHardens`, `apply`) and Solver.isDeadEnd;
  * the PARTS engine (`Solver.eat`, `Solver.bite`, `Solver.split`) that the bots of sim_players.py play on.
This script plays random games on both at once and reports every difference, so a rule change in Swift that is
ported to the board engine only is caught before the bots measure a different game.

  python3 -I tools/sim_parity.py [--ids 12,37,...] [--levels A-B --every 37] [--games 6] [--seed 1]

Checks per level:
  solution   the stored solution replays on the board engine: every move legal, board clean after exactly `par`
             moves, charges (with freed sleepers) never negative;
  moves      at every visited state, for every species and every grime cell: eaten set (board) == eaten set (parts);
  state      after the move: grime layers per cell and the charges are equal on both engines;
  dead end   Game.dead_end() == gen_levels.is_dead_end() at every visited state (same node limit).
Exit code 1 if anything differs."""
import json
import os
import random
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import gen_levels as G  # noqa: E402
import sim_players as S  # noqa: E402
from gen_levels import Board, Solver, SPECIES, SP_INDEX, PLAY_N  # noqa: E402

DEFAULT_IDS = [5, 12, 37, 66, 88, 120, 150, 230, 270, 320, 370, 420, 470, 512, 560, 610, 700, 760, 913, 1000]


def _arg(argv, name, default):
    return argv[argv.index(name) + 1] if name in argv else default


def check_solution(lv):
    b = Board.from_level(lv)
    ch = {s: n for s, n in lv['charges'].items()}
    for k, (sp, r, c) in enumerate(lv['solution']):
        name = SPECIES[sp]
        if ch.get(name, 0) <= 0:
            return 'solution move %d: no charge of %s' % (k + 1, name)
        e = G.cells_to_eat(b, name, r, c)
        if not e:
            return 'solution move %d is illegal' % (k + 1)
        ch[name] -= 1
        _, freed, _ = G.apply_cells(b, e)
        for f in freed:
            ch[f] = ch.get(f, 0) + 1
    if b.grime_left() != 0:
        return 'solution leaves %d cells' % b.grime_left()
    if len(lv['solution']) != lv['par']:
        return 'solution has %d moves, par %d' % (len(lv['solution']), lv['par'])
    return None


def check_games(lv, games, seed):
    """Returns (states checked, moves compared, list of differences)."""
    diffs = []
    states = compared = 0
    b0 = Board.from_level(lv)
    solver = Solver.for_board(b0, [SP_INDEX[x] for x in lv['charges']], S.DEAD_END_NODES)
    dsolver = Solver.for_board(b0, [SP_INDEX[x] for x in lv['charges']], S.DEAD_END_NODES)
    for gi in range(games):
        rnd = random.Random(seed * 1009 + lv['id'] * 31 + gi)
        g = S.Game(lv, solver)
        b = Board.from_level(lv)
        ch = {s: n for s, n in lv['charges'].items()}
        while not g.won():
            states += 1
            # dead end on both
            de_parts = g.dead_end()
            de_board = G.is_dead_end(dsolver, b, ch)
            if de_parts != de_board:
                diffs.append('level %d game %d move %d: dead end parts=%s board=%s' % (lv['id'], gi, g.moves, de_parts, de_board))
            cell_part = {i: pi for pi, p in enumerate(g.parts) for i in p}
            legal = []
            for sp in g.allowed:
                name = SPECIES[sp]
                for i in range(b.w * b.h):
                    eb = G.cells_to_eat(b, name, i // b.w, i % b.w) if b.grime[i] >= 0 else []
                    ep = g.solver.eat(g.parts[cell_part[i]], sp, i) if i in cell_part else None
                    compared += 1
                    if set(eb) != set(ep or ()):
                        diffs.append('level %d game %d move %d: %s at %d board=%s parts=%s' % (
                            lv['id'], gi, g.moves, name, i, sorted(eb), sorted(ep or ())))
                    elif eb and g.charges[sp] > 0:
                        legal.append((sp, i, eb, ep))
            if not legal or len(diffs) > 20:
                break
            sp, i, eb, ep = rnd.choice(legal) if rnd.random() < 0.5 else max(legal, key=lambda m: len(m[2]))
            _, freed, _ = G.apply_cells(b, eb)
            ch[SPECIES[sp]] -= 1
            for f in freed:
                ch[f] = ch.get(f, 0) + 1
            g.play(cell_part[i], sp, ep, i)
            layers_parts = {j: v for p in g.parts for j, v in p.items()}
            layers_board = {j: b.layers[j] for j in range(b.w * b.h) if b.grime[j] >= 0}
            if layers_parts != layers_board:
                diffs.append('level %d game %d move %d: board state differs after %s at %d' % (lv['id'], gi, g.moves, SPECIES[sp], i))
                break
            if [ch.get(SPECIES[t], 0) for t in range(PLAY_N)] != list(g.charges[:PLAY_N]):
                diffs.append('level %d game %d move %d: charges differ' % (lv['id'], gi, g.moves))
                break
        if (b.grime_left() == 0) != g.won():
            diffs.append('level %d game %d: win flag differs' % (lv['id'], gi))
    return states, compared, diffs


def main(argv):
    levels = {lv['id']: lv for lv in json.load(open(G.OUT_JSON, encoding='utf-8'))}
    ids = DEFAULT_IDS
    if '--ids' in argv:
        ids = [int(x) for x in _arg(argv, '--ids', '').split(',')]
    elif '--levels' in argv:
        a, b = map(int, _arg(argv, '--levels', '1-1000').split('-'))
        ids = list(range(a, b + 1, int(_arg(argv, '--every', 1))))
    games = int(_arg(argv, '--games', 6))
    seed = int(_arg(argv, '--seed', 1))
    bad = 0
    tot_states = tot_cmp = 0
    for lid in ids:
        lv = levels[lid]
        err = check_solution(lv)
        states, compared, diffs = check_games(lv, games, seed)
        tot_states += states
        tot_cmp += compared
        mech = [k for k in S.MECH_KEYS if k in lv]
        status = 'ok' if not err and not diffs else 'DIFF'
        print('level %4d %-4s size %dx%d par %2d mech %-22s states %4d moves compared %6d' % (
            lid, status, lv['width'], lv['height'], lv['par'], ','.join(mech) or '-', states, compared))
        if err:
            bad += 1
            print('   ', err)
        for d in diffs[:5]:
            bad += 1
            print('   ', d)
    print('total: %d levels, %d states, %d move comparisons, %d differences' % (len(ids), tot_states, tot_cmp, bad))
    return 1 if bad else 0


if __name__ == '__main__':
    sys.exit(main(sys.argv[1:]))
