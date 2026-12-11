#!/usr/bin/env python3
"""Bug Restorers: reference implementation of board, rules, solver and level generator.

This file is the single source of truth for the game rules, the solver and the deterministic
generator. `BugRestorers/Game/{Board,Rules,Solver,Generator}.swift` port it line by line:
the same seed gives the same level in Python and Swift (golden tests in
`BugRestorers/Tests/GeneratorTests.swift`).

Usage:
    python3 -I tools/gen_levels.py              # generate 1000 levels (stored seeds), verify, write JSON
    python3 -I tools/gen_levels.py --tune --curve [--levels 201-1000] [--cache /tmp/curve.json]
                                                # Dec 2026 curve: seeds of 201-1000 (sim_players.tune_curve)
    python3 -I tools/gen_levels.py --tune       # re-pick seeds with the human-like bot (slow, see sim_players.py)
    python3 -I tools/gen_levels.py --golden     # print golden boards for the Swift tests
    python3 -I tools/gen_levels.py --tune --boss         # docs/09: 26 boss levels (tools/boss_levels.json)
    python3 -I tools/gen_levels.py --tune --onboarding   # docs/10 2.7: levels 1-20 (tools/levels_v2.py)
    python3 -I tools/curve_1_200.py --tune / --apply     # 25-200 brain-teaser saw-tooth (tools/curve_1_200.json)

Only the Python standard library is used.

---------------------------------------------------------------------------
RULES (spec 02-bugs-requirements.md, sections 3-4)
---------------------------------------------------------------------------
Board: W x H cells, row-major, index i = r * W + c.
  grime[i]   -1 = clean, else colour 0..5
  layers[i]  0 (clean), 1 or 2
  special[i] 'none' | 'sleeper' | 'crumb' | 'frame' | 'varnish'
  sleeper[i] species name for 'sleeper' cells, else None

cells_to_eat(board, species, r, c) -> list of flat indices, in ANIMATION ORDER:
  * empty list if (r, c) is out of bounds, clean, or a frame cell;
  * empty list if species is ant/longhorn and the tapped cell is varnish;
  * first element is always the tapped cell;
  * then rays, one after the other, each ray walking outward from the tap:
        ant         : left (0,-1), right (0,+1)
        longhorn    : up (-1,0), down (+1,0)
        bee         : NE (-1,+1), NW (-1,-1), SE (+1,+1), SW (+1,-1)
        scarab      : left, right, up, down
        ladybug     : no rays (only the tapped cell, any colour, varnish too)
    A ray continues while the next cell is in bounds and has grime of the
    tapped colour (layers ignored). Frame cells have no grime, so rays stop there.
    For ant/longhorn a ray also stops before a varnish cell.
  * caterpillar: BFS flood fill over 4-neighbours of the same colour, starting
    at the tap; neighbour order up, right, down, left; output = BFS visit order.
apply(board, cells): every listed cell loses one layer; at 0 layers the grime is
  removed ("cleared"). Clearing a sleeper cell frees a charge of its species,
  clearing a crumb cell gives coins (5 each, awarded by GameSession).
  The `special` value stays on the cell after clearing; UI shows specials only
  while the cell still has grime.

Pieces of the same colour may touch (generator `touchPct`), so one move can run into the next piece
and the order of moves matters (a ray through a crossing splits the other run).

Levels 201-500 add one mechanic every 50 levels (Board.mech, `Mech`; spec section 4.1; optional JSON keys
locks / resin / arrows / mold / bridges / tunnels): lock & key (201), resin (251), arrows (301), mould (351),
two-tone cells (401), tunnels (451). See `_cells_to_eat_mech` and `mold_hardens`. Without them (`mech is None`)
every function runs the unchanged code of levels 1-200, so those levels stay byte-identical.

---------------------------------------------------------------------------
GENERATOR (spec section 6.1), deterministic with SplitMix64
---------------------------------------------------------------------------
See `generate()` below; every RNG call is listed in order so that the Swift port
can match it exactly. rng.int(n) = next() % n. `par`, the solution and the base
charges come from the exact `Solver` (no RNG).
"""
import json
import os
import sys

MASK64 = (1 << 64) - 1

SPECIES = ['ant', 'longhorn', 'bee', 'caterpillar', 'scarab', 'ladybug']  # == Species.allCases order
SP_INDEX = {s: i for i, s in enumerate(SPECIES)}

RAYS = {
    'ant': [(0, -1), (0, 1)],
    'longhorn': [(-1, 0), (1, 0)],
    'bee': [(-1, 1), (-1, -1), (1, 1), (1, -1)],
    'scarab': [(0, -1), (0, 1), (-1, 0), (1, 0)],
    'ladybug': [],
}
BFS_DIRS = [(-1, 0), (0, 1), (1, 0), (0, -1)]  # up, right, down, left
NO_VARNISH = ('ant', 'longhorn')
FILLER_FAILS = 6

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)
OUT_JSON = os.path.join(ROOT, 'BugRestorers', 'Resources', 'levels_bugs.json')
PAINTINGS_JSON = os.path.join(ROOT, 'BugRestorers', 'Resources', 'paintings.json')
SEEDS_JSON = os.path.join(HERE, 'level_seeds.json')


# ---------------------------------------------------------------------------
# RNG
# ---------------------------------------------------------------------------
class SplitMix64:
    def __init__(self, seed):
        self.state = seed & MASK64

    def next(self):
        self.state = (self.state + 0x9E3779B97F4A7C15) & MASK64
        z = self.state
        z = ((z ^ (z >> 30)) * 0xBF58476D1CE4E5B9) & MASK64
        z = ((z ^ (z >> 27)) * 0x94D049BB133111EB) & MASK64
        return z ^ (z >> 31)

    def int(self, n):
        return self.next() % n


# ---------------------------------------------------------------------------
# Board
# ---------------------------------------------------------------------------
class Mech:
    """Mechanics of levels 201+ (spec 02 section 4.1), static during play. Per cell (flat index):
      lockkey[i]  -1, or the flat index of the key that keeps lock cell i shut (same colour, same group)
      resin[i]    True: a ray stops right after eating it; the caterpillar does not spread from it
      arrow[i]    -1, or 0..3 (up, right, down, left): a ray that enters the cell turns that way
      mold[i]     True: mould cell (see apply_cells)
      grime2[i]   -1, or the second colour of a two-tone cell (it cannot be tapped)
      tunnel[i]   -1, or the flat index of the paired tunnel cell (clean cell, never grime)
    """
    __slots__ = ('lockkey', 'resin', 'arrow', 'mold', 'grime2', 'tunnel')

    def __init__(self, n):
        self.lockkey = [-1] * n
        self.resin = [False] * n
        self.arrow = [-1] * n
        self.mold = [False] * n
        self.grime2 = [-1] * n
        self.tunnel = [-1] * n

    def to_json(self):
        """Optional LevelDef keys (only the non-empty ones)."""
        n = len(self.lockkey)
        out = {}
        locks = {}
        for i in range(n):
            if self.lockkey[i] >= 0:
                locks.setdefault(self.lockkey[i], []).append(i)
        if locks:
            out['locks'] = [[k] + v for k, v in sorted(locks.items())]
        if any(self.resin):
            out['resin'] = [i for i in range(n) if self.resin[i]]
        if any(a >= 0 for a in self.arrow):
            out['arrows'] = [[i, self.arrow[i]] for i in range(n) if self.arrow[i] >= 0]
        if any(self.mold):
            out['mold'] = [i for i in range(n) if self.mold[i]]
        if any(g >= 0 for g in self.grime2):
            out['bridges'] = [[i, self.grime2[i]] for i in range(n) if self.grime2[i] >= 0]
        if any(t >= 0 for t in self.tunnel):
            out['tunnels'] = [[i, self.tunnel[i]] for i in range(n) if i < self.tunnel[i]]
        return out

    @staticmethod
    def from_json(lv, n):
        keys = ('locks', 'resin', 'arrows', 'mold', 'bridges', 'tunnels')
        if not any(lv.get(k) for k in keys):
            return None
        m = Mech(n)
        for row in lv.get('locks') or []:
            for j in row[1:]:
                m.lockkey[j] = row[0]
        for i in lv.get('resin') or []:
            m.resin[i] = True
        for i, d in lv.get('arrows') or []:
            m.arrow[i] = d
        for i in lv.get('mold') or []:
            m.mold[i] = True
        for i, c2 in lv.get('bridges') or []:
            m.grime2[i] = c2
        for a, b2 in lv.get('tunnels') or []:
            m.tunnel[a] = b2
            m.tunnel[b2] = a
        return m


class Board:
    __slots__ = ('w', 'h', 'grime', 'layers', 'special', 'sleeper', 'mech')

    def __init__(self, w, h):
        self.w, self.h = w, h
        n = w * h
        self.grime = [-1] * n
        self.layers = [0] * n
        self.special = ['none'] * n
        self.sleeper = [None] * n
        self.mech = None          # Mech (levels 201+) or None: the rules of levels 1-200, unchanged

    def copy(self):
        b = Board.__new__(Board)
        b.w, b.h = self.w, self.h
        b.grime = self.grime[:]
        b.layers = self.layers[:]
        b.special = self.special  # specials never change during play: share
        b.sleeper = self.sleeper
        b.mech = self.mech        # static too
        return b

    def grime_left(self):
        return sum(1 for g in self.grime if g >= 0)

    def layers_left(self):
        return sum(self.layers)

    def key(self):
        return tuple(self.layers) + tuple(self.grime)

    @staticmethod
    def from_level(lv):
        b = Board(lv['width'], lv['height'])
        b.grime = list(lv['grime'])
        b.layers = list(lv['layers'])
        for i, s in enumerate(lv['special']):
            if s.startswith('sleeper:'):
                b.special[i] = 'sleeper'
                b.sleeper[i] = s.split(':', 1)[1]
            else:
                b.special[i] = s
        b.mech = Mech.from_json(lv, b.w * b.h)
        return b


def cells_to_eat(b, species, r, c):
    if b.mech is not None:
        return _cells_to_eat_mech(b, species, r, c)
    w, h = b.w, b.h
    if r < 0 or c < 0 or r >= h or c >= w:
        return []
    i0 = r * w + c
    col = b.grime[i0]
    if col < 0 or b.special[i0] == 'frame':
        return []
    novarnish = species in NO_VARNISH
    if novarnish and b.special[i0] == 'varnish':
        return []
    if species == 'caterpillar':
        out = [i0]
        seen = {i0}
        head = 0
        while head < len(out):
            i = out[head]
            head += 1
            rr, cc = divmod(i, w)
            for dr, dc in BFS_DIRS:
                nr, nc = rr + dr, cc + dc
                if 0 <= nr < h and 0 <= nc < w:
                    j = nr * w + nc
                    if j not in seen and b.grime[j] == col:
                        seen.add(j)
                        out.append(j)
        return out
    out = [i0]
    for dr, dc in RAYS[species]:
        nr, nc = r + dr, c + dc
        while 0 <= nr < h and 0 <= nc < w:
            j = nr * w + nc
            if b.grime[j] != col or (novarnish and b.special[j] == 'varnish'):
                break
            out.append(j)
            nr += dr
            nc += dc
    return out


def is_locked(b, j):
    """Lock cell whose key still has grime."""
    k = b.mech.lockkey[j]
    return k >= 0 and b.grime[k] >= 0


def _cells_to_eat_mech(b, species, r, c):
    """cells_to_eat with the mechanics of levels 201+ (spec 02 section 4.1):
    * tap: illegal on a locked cell and on a two-tone cell (ladybug: any grime cell);
    * a cell "matches" the tapped colour if its colour or its second colour (two-tone) is that colour and it
      is not locked (rays and the caterpillar stop before locked cells);
    * rays: a ray that reaches a tunnel cell continues from the paired tunnel in the same direction; after
      eating an arrow cell the ray turns to the arrow's direction; after eating a resin cell the ray stops;
      a ray never eats a cell twice (it stops there);
    * caterpillar: BFS as before, but it does not spread from resin cells (except from the tap itself); it
      does not use tunnels."""
    m = b.mech
    w, h = b.w, b.h
    if r < 0 or c < 0 or r >= h or c >= w:
        return []
    i0 = r * w + c
    col = b.grime[i0]
    if col < 0 or b.special[i0] == 'frame':
        return []
    if species == 'ladybug':
        return [i0]
    novarnish = species in NO_VARNISH
    if novarnish and b.special[i0] == 'varnish':
        return []
    if m.grime2[i0] >= 0 or is_locked(b, i0):
        return []

    def match(j):
        g = b.grime[j]
        return g >= 0 and (g == col or m.grime2[j] == col) and not is_locked(b, j)

    if species == 'caterpillar':
        out = [i0]
        seen = {i0}
        head = 0
        while head < len(out):
            i = out[head]
            head += 1
            if i != i0 and m.resin[i]:
                continue
            rr, cc = divmod(i, w)
            for dr, dc in BFS_DIRS:
                nr, nc = rr + dr, cc + dc
                if 0 <= nr < h and 0 <= nc < w:
                    j = nr * w + nc
                    if j not in seen and match(j):
                        seen.add(j)
                        out.append(j)
        return out
    out = [i0]
    seen = {i0}
    for dr, dc in RAYS[species]:
        rr, cc = r, c
        while True:
            nr, nc = rr + dr, cc + dc
            hops = 0
            while 0 <= nr < h and 0 <= nc < w and m.tunnel[nr * w + nc] >= 0 and hops < 4:
                pr, pc = divmod(m.tunnel[nr * w + nc], w)
                nr, nc = pr + dr, pc + dc
                hops += 1
            if not (0 <= nr < h and 0 <= nc < w):
                break
            j = nr * w + nc
            if j in seen or not match(j) or (novarnish and b.special[j] == 'varnish'):
                break
            seen.add(j)
            out.append(j)
            if m.arrow[j] >= 0:
                dr, dc = BFS_DIRS[m.arrow[j]]
            if m.resin[j]:
                break
            rr, cc = nr, nc
    return out


def mold_hardens(b, cells):
    """Mould (spec 02 section 4.1): if a move eats at least one mould cell, every mould cell of the tapped
    colour's 8-connected group (before the move) that the move did not eat and that is left with 1 layer
    gets a 2nd layer. `cells` is a cells_to_eat result (cells[0] = tap). Returns the cells to harden
    (computed BEFORE the move is applied; apply_cells calls it)."""
    m = b.mech
    if m is None or not cells or not any(m.mold[i] and b.grime[i] >= 0 for i in cells):
        return []
    w, h = b.w, b.h
    tap = cells[0]
    col = b.grime[tap]

    def has(j):
        g = b.grime[j]
        return g >= 0 and (g == col or m.grime2[j] == col)

    seen = {tap}
    stack = [tap]
    while stack:
        i = stack.pop()
        r, c = divmod(i, w)
        for dr in (-1, 0, 1):
            for dc in (-1, 0, 1):
                nr, nc = r + dr, c + dc
                if 0 <= nr < h and 0 <= nc < w:
                    j = nr * w + nc
                    if j not in seen and has(j):
                        seen.add(j)
                        stack.append(j)
    eaten = set(cells)
    return sorted(j for j in seen if m.mold[j] and j not in eaten and b.layers[j] == 1)


def apply_cells(b, cells):
    """Mutates b. Returns (cleared indices, freed sleeper species list, crumbs cleared)."""
    harden = mold_hardens(b, cells) if b.mech is not None else []
    cleared, freed, crumbs = [], [], 0
    for i in cells:
        if b.grime[i] < 0:
            continue
        b.layers[i] -= 1
        if b.layers[i] <= 0:
            b.layers[i] = 0
            b.grime[i] = -1
            cleared.append(i)
            sp = b.special[i]
            if sp == 'sleeper':
                freed.append(b.sleeper[i])
            elif sp == 'crumb':
                crumbs += 1
    for i in harden:
        b.layers[i] = 2
    return cleared, freed, crumbs


# ---------------------------------------------------------------------------
# Solver (minimum number of moves; IDA* with an exact lower bound)
# ---------------------------------------------------------------------------
# Same-colour 8-connected groups ("parts") never interact: every move eats cells of one part only
# (rays and the caterpillar's flood fill follow the tapped colour through 4/8-neighbours) and eating
# never merges anything. So moves on different parts commute, and the search only ever branches on
# the moves of the FIRST part (smallest cell index); the others wait their turn.
#
# Lower bound: two cells that no single move can eat together now can never be eaten together later
# (rays and floods only get shorter), so a greedy set of pairwise "never together" cells needs at least
# the sum of their layers in moves. A cell no available species can eat makes the state impossible.
#
# Moves of a part: for each species (index order) and tap cell (ascending flat index) the eaten set;
# duplicates and strict subsets of another move of the same species are dropped (eating less with the
# same bug never helps in practice: this keeps the search small; the solver is "near-exact" only in
# this sense). Moves are tried biggest first: key (-cells eaten, SOLVER_RANK[species], tap index).
#
# Deterministic, no RNG. The Swift port (Game/Solver.swift) must match it step by step.
PLAY_N = 5
# Tie-break between moves that eat the same number of cells: the most specific bug first
# (ant, longhorn, bee, scarab, caterpillar), so the solution keeps the generalist caterpillar for blobs.
SOLVER_RANK = (0, 1, 2, 4, 3)
SOLVER_NODES = 200000      # DFS nodes per call; more = SolverAbort (the generator rejects the attempt)
INF = 1 << 20


class SolverAbort(Exception):
    pass


class SolverMech:
    """Static per-cell data of a board with mechanics (levels 201+), taken from the board the solver is built
    for (grime colours never change during play; cells only disappear).
      col[i]    primary colour (-1 clean); cmask[i] bit mask of the colours (two-tone: 2 bits)
      links[i]  cells that belong to the same part as i whenever both have grime even if not 8-adjacent:
                key <-> its lock cells, and cells around one tunnel <-> cells around its pair (sharing a colour)
    Parts are 8-connected through cells that share a colour, plus links; the solver's invariants hold:
    moves eat inside one part, eating never merges parts, and with locks open (`relaxed`) rays only get
    shorter, so the lower bound uses the relaxed moves."""
    __slots__ = ('col', 'cmask', 'lockkey', 'resin', 'arrow', 'mold', 'grime2', 'tunnel', 'links', 'has_locks')

    def __init__(self, b):
        m = b.mech
        w, h = b.w, b.h
        n = w * h
        self.col = list(b.grime)
        self.cmask = [0] * n
        for i in range(n):
            if b.grime[i] >= 0:
                self.cmask[i] = (1 << b.grime[i]) | ((1 << m.grime2[i]) if m.grime2[i] >= 0 else 0)
        self.lockkey, self.resin, self.arrow, self.mold = m.lockkey, m.resin, m.arrow, m.mold
        self.grime2, self.tunnel = m.grime2, m.tunnel
        self.has_locks = any(k >= 0 for k in m.lockkey)
        links = [set() for _ in range(n)]
        for i in range(n):
            k = m.lockkey[i]
            if k >= 0:
                links[i].add(k)
                links[k].add(i)

        def around(t):
            r, c = divmod(t, w)
            out = []
            for dr in (-1, 0, 1):
                for dc in (-1, 0, 1):
                    nr, nc = r + dr, c + dc
                    if (dr or dc) and 0 <= nr < h and 0 <= nc < w and self.cmask[nr * w + nc]:
                        out.append(nr * w + nc)
            return out

        for a in range(n):
            t = m.tunnel[a]
            if t > a:
                for x in around(a):
                    for y in around(t):
                        if x != y and self.cmask[x] & self.cmask[y]:
                            links[x].add(y)
                            links[y].add(x)
        self.links = [sorted(x) for x in links]


class Solver:
    def __init__(self, w, h, varnish, allowed, node_limit=SOLVER_NODES, mech=None):
        """varnish: list of bools (w*h); allowed: species indices usable (subset of 0..4);
        mech: SolverMech (levels 201+) or None."""
        self.w, self.h = w, h
        self.varnish = varnish
        self.allowed = sorted(allowed)
        self.node_limit = node_limit
        self.nodes = 0
        self.move_cache = {}
        self.lb_cache = {}
        self.fail = {}
        self.mech = mech

    @staticmethod
    def for_board(b, allowed, node_limit=SOLVER_NODES):
        return Solver(b.w, b.h, [s == 'varnish' for s in b.special], allowed, node_limit,
                      SolverMech(b) if b.mech is not None else None)

    # -- geometry -----------------------------------------------------------
    def eat(self, cells, sp, i, relaxed=False):
        """Sorted eaten cells of species index sp tapped at i inside one part (dict flat -> layers).
        relaxed: locks count as open (lower bound only)."""
        if self.mech is not None:
            return self._eat_mech(cells, sp, i, relaxed)
        w, h = self.w, self.h
        novar = sp <= 1
        if novar and self.varnish[i]:
            return None
        if sp == 3:
            out = [i]
            seen = {i}
            head = 0
            while head < len(out):
                j = out[head]
                head += 1
                r, c = divmod(j, w)
                for dr, dc in BFS_DIRS:
                    nr, nc = r + dr, c + dc
                    if 0 <= nr < h and 0 <= nc < w:
                        k = nr * w + nc
                        if k in cells and k not in seen:
                            seen.add(k)
                            out.append(k)
            out.sort()
            return tuple(out)
        out = [i]
        r, c = divmod(i, w)
        for dr, dc in RAYS[SPECIES[sp]]:
            nr, nc = r + dr, c + dc
            while 0 <= nr < h and 0 <= nc < w:
                k = nr * w + nc
                if k not in cells or (novar and self.varnish[k]):
                    break
                out.append(k)
                nr += dr
                nc += dc
        out.sort()
        return tuple(out)

    def _eat_mech(self, cells, sp, i, relaxed):
        """Same as `_cells_to_eat_mech` inside one part; a lock is shut while its key is in `cells` (key and
        lock are linked, so both are in the same part while both have grime)."""
        m = self.mech
        w, h = self.w, self.h
        novar = sp <= 1
        if novar and self.varnish[i]:
            return None
        if m.grime2[i] >= 0:
            return None
        lk = m.lockkey
        if not relaxed and lk[i] >= 0 and lk[i] in cells:
            return None
        bit = 1 << m.col[i]
        cmask = m.cmask

        def ok(k):
            return k in cells and cmask[k] & bit and (relaxed or lk[k] < 0 or lk[k] not in cells)

        if sp == 3:
            out = [i]
            seen = {i}
            head = 0
            while head < len(out):
                j = out[head]
                head += 1
                if j != i and m.resin[j]:
                    continue
                r, c = divmod(j, w)
                for dr, dc in BFS_DIRS:
                    nr, nc = r + dr, c + dc
                    if 0 <= nr < h and 0 <= nc < w:
                        k = nr * w + nc
                        if k not in seen and ok(k):
                            seen.add(k)
                            out.append(k)
            out.sort()
            return tuple(out)
        out = [i]
        seen = {i}
        r0, c0 = divmod(i, w)
        for dr, dc in RAYS[SPECIES[sp]]:
            r, c = r0, c0
            while True:
                nr, nc = r + dr, c + dc
                hops = 0
                while 0 <= nr < h and 0 <= nc < w and m.tunnel[nr * w + nc] >= 0 and hops < 4:
                    pr, pc = divmod(m.tunnel[nr * w + nc], w)
                    nr, nc = pr + dr, pc + dc
                    hops += 1
                if not (0 <= nr < h and 0 <= nc < w):
                    break
                k = nr * w + nc
                if k in seen or not ok(k) or (novar and self.varnish[k]):
                    break
                seen.add(k)
                out.append(k)
                if m.arrow[k] >= 0:
                    dr, dc = BFS_DIRS[m.arrow[k]]
                if m.resin[k]:
                    break
                r, c = nr, nc
        out.sort()
        return tuple(out)

    def bite(self, part, sp, i, e):
        """Part cells after move (sp, i) ate e: one layer off every eaten cell, then mould hardening
        (`mold_hardens`) for boards with mechanics."""
        rest = dict(part)
        for j in e:
            if rest[j] <= 1:
                del rest[j]
            else:
                rest[j] -= 1
        m = self.mech
        if m is not None and any(m.mold[j] for j in e):
            w, h = self.w, self.h
            bit = 1 << m.col[i]
            seen = {i}
            stack = [i]
            while stack:
                j = stack.pop()
                r, c = divmod(j, w)
                for dr in (-1, 0, 1):
                    for dc in (-1, 0, 1):
                        nr, nc = r + dr, c + dc
                        if 0 <= nr < h and 0 <= nc < w:
                            k = nr * w + nc
                            if k not in seen and k in part and m.cmask[k] & bit:
                                seen.add(k)
                                stack.append(k)
            es = set(e)
            for k in seen:
                if m.mold[k] and k not in es and rest.get(k) == 1:
                    rest[k] = 2
        return rest

    def split(self, cells):
        """8-connected parts of a cell dict, ordered by their smallest index."""
        if self.mech is not None:
            return self._split_mech(cells)
        w, h = self.w, self.h
        seen = set()
        parts = []
        for i in sorted(cells):
            if i in seen:
                continue
            seen.add(i)
            stack = [i]
            part = {}
            while stack:
                j = stack.pop()
                part[j] = cells[j]
                r, c = divmod(j, w)
                for dr in (-1, 0, 1):
                    nr = r + dr
                    if nr < 0 or nr >= h:
                        continue
                    for dc in (-1, 0, 1):
                        nc = c + dc
                        if 0 <= nc < w:
                            k = nr * w + nc
                            if k in cells and k not in seen:
                                seen.add(k)
                                stack.append(k)
            parts.append(part)
        return parts

    def _split_mech(self, cells):
        """Parts: 8-adjacent cells sharing a colour, plus `SolverMech.links`; ordered by smallest index."""
        w, h = self.w, self.h
        cmask, links = self.mech.cmask, self.mech.links
        seen = set()
        parts = []
        for i in sorted(cells):
            if i in seen:
                continue
            seen.add(i)
            stack = [i]
            part = {}
            while stack:
                j = stack.pop()
                part[j] = cells[j]
                r, c = divmod(j, w)
                mj = cmask[j]
                for dr in (-1, 0, 1):
                    nr = r + dr
                    if nr < 0 or nr >= h:
                        continue
                    for dc in (-1, 0, 1):
                        nc = c + dc
                        if 0 <= nc < w:
                            k = nr * w + nc
                            if k in cells and k not in seen and cmask[k] & mj:
                                seen.add(k)
                                stack.append(k)
                for k in links[j]:
                    if k in cells and k not in seen:
                        seen.add(k)
                        stack.append(k)
            parts.append(part)
        return parts

    def parts_of(self, b):
        """Same-colour 8-connected groups of a board, ordered by smallest index."""
        if self.mech is not None:
            return self.split({i: b.layers[i] for i in range(b.w * b.h) if b.grime[i] >= 0})
        out = []
        for col in sorted(set(g for g in b.grime if g >= 0)):
            out += self.split({i: b.layers[i] for i in range(b.w * b.h) if b.grime[i] == col})
        out.sort(key=min)
        return out

    @staticmethod
    def key(cells):
        return tuple(sorted(cells.items()))

    def moves(self, cells, key, relaxed=False):
        """[(species index, tap, eaten tuple)] in search order (see header). relaxed: locks open (lower bound)."""
        ck = (key, True) if relaxed else key
        mv = self.move_cache.get(ck)
        if mv is not None:
            return mv
        out = []
        idx = sorted(cells)
        for sp in self.allowed:
            seen = set()
            mine = []
            for i in idx:
                e = self.eat(cells, sp, i, relaxed)
                if e is None or e in seen:
                    continue
                seen.add(e)
                mine.append((i, e, frozenset(e)))
            # drop strict subsets of another move of this species; supersets of fe must contain fe's first cell,
            # so only the moves through that cell are compared (same result as comparing all pairs, faster)
            through = {}
            for k, (_, e, _) in enumerate(mine):
                for j in e:
                    through.setdefault(j, []).append(k)
            for i, e, fe in mine:
                n = len(fe)
                if any(len(mine[k][2]) > n and fe < mine[k][2] for k in through[e[0]]):
                    continue
                out.append((sp, i, e))
        out.sort(key=lambda m: (-len(m[2]), SOLVER_RANK[m[0]], m[1]))
        self.move_cache[ck] = out
        return out

    def lb(self, cells, key, mask):
        """Lower bound on the moves a part needs using only species whose bit is set in mask."""
        ck = (key, mask)
        v = self.lb_cache.get(ck)
        if v is not None:
            return v
        co = {i: set() for i in cells}
        relaxed = self.mech is not None and self.mech.has_locks
        for sp, _, e in self.moves(cells, key, relaxed):
            if mask >> sp & 1:
                for i in e:
                    co[i].update(e)
        if any(not s for s in co.values()):
            v = INF
        else:
            order = sorted(cells, key=lambda i: (len(co[i]), -cells[i], i))
            blocked = set()
            v = 0
            for i in order:
                if i not in blocked:
                    v += cells[i]
                    blocked |= co[i]
        self.lb_cache[ck] = v
        return v

    # -- search -------------------------------------------------------------
    def _dfs(self, parts, keys, charges, budget):
        """A move sequence clearing all parts with <= budget moves within charges (None = unlimited),
        or None."""
        if not parts:
            return ()
        self.nodes += 1
        if self.nodes > self.node_limit:
            raise SolverAbort()
        mask = 31 if charges is None else sum(1 << t for t in range(PLAY_N) if charges[t] > 0)
        total = 0
        for p, k in zip(parts, keys):
            total += self.lb(p, k, mask)
            if total > budget:
                return None
        mk = (keys, charges)
        if self.fail.get(mk, -1) >= budget:
            return None
        first, fkey = parts[0], keys[0]
        for sp, i, e in self.moves(first, fkey):
            if charges is not None and charges[sp] <= 0:
                continue
            if self.mech is not None:
                rest = self.bite(first, sp, i, e)
            else:
                rest = dict(first)
                for j in e:
                    if rest[j] <= 1:
                        del rest[j]
                    else:
                        rest[j] -= 1
            np = self.split(rest) + parts[1:]
            np.sort(key=min)
            ch2 = None
            if charges is not None:
                ch2 = list(charges)
                ch2[sp] -= 1
                ch2 = tuple(ch2)
            r = self._dfs(np, tuple(self.key(p) for p in np), ch2, budget - 1)
            if r is not None:
                return ((sp, i),) + r
        self.fail[mk] = budget
        return None

    def _ida(self, parts, charges):
        keys = tuple(self.key(p) for p in parts)
        mask = 31 if charges is None else sum(1 << t for t in range(PLAY_N) if charges[t] > 0)
        bound = sum(self.lb(p, k, mask) for p, k in zip(parts, keys))
        limit = sum(sum(p.values()) for p in parts) if charges is None else sum(charges)
        while bound <= limit:
            r = self._dfs(parts, keys, charges, bound)
            if r is not None:
                return r
            bound += 1
        return None

    def best_unlimited(self, b):
        """(par, usage vector, solution [(sp, r, c)]) ignoring charges; each part solved on its own."""
        sol = []
        for part in self.parts_of(b):
            r = self._ida([part], None)
            if r is None:
                return None
            sol += list(r)
        vec = [0] * PLAY_N
        for sp, _ in sol:
            vec[sp] += 1
        return len(sol), tuple(vec), [(sp, i // b.w, i % b.w) for sp, i in sol]

    def best_with(self, b, charges):
        """Cheapest solution within charges (5-tuple): (moves, solution) or None if impossible."""
        r = self._ida(self.parts_of(b), tuple(charges))
        if r is None:
            return None
        return len(r), [(sp, i // b.w, i % b.w) for sp, i in r]

    def feasible(self, b, charges):
        """Any solution within charges (5-tuple)?"""
        parts = self.parts_of(b)
        keys = tuple(self.key(p) for p in parts)
        return self._dfs(parts, keys, tuple(charges), sum(charges)) is not None

    # -- star helpers (round 3, parity with Swift Solver.canFinish / bestWithin and the web prototype) ------
    def can_finish(self, b, charges, budget):
        """Can the board be cleared in at most `budget` moves within `charges` (5-tuple, None = unlimited)?
        One depth-first pass with the lower bound as the cut-off. Raises SolverAbort past node_limit."""
        if b.grime_left() == 0:
            return budget >= 0
        if budget <= 0:
            return False
        self.nodes = 0
        parts = self.parts_of(b)
        keys = tuple(self.key(p) for p in parts)
        return self._dfs(parts, keys, None if charges is None else tuple(charges), budget) is not None

    def best_within(self, b, charges, budget):
        """Optimal solution of at most `budget` moves within `charges` (None = unlimited) as [(sp, r, c)], or
        None. Iterative deepening from the lower bound up to `budget`."""
        if b.grime_left() == 0:
            return []
        self.nodes = 0
        parts = self.parts_of(b)
        keys = tuple(self.key(p) for p in parts)
        ch = None if charges is None else tuple(charges)
        mask = 31 if ch is None else sum(1 << t for t in range(PLAY_N) if ch[t] > 0)
        bound = sum(self.lb(p, k, mask) for p, k in zip(parts, keys))
        while bound <= budget:
            r = self._dfs(parts, keys, ch, bound)
            if r is not None:
                return [(sp, i // b.w, i % b.w) for sp, i in r]
            bound += 1
        return None


STAR_CHECK_NODES = 20000     # Swift Solver.starCheckNodeLimit
REVIEW_NODES = 400000        # Swift Solver.reviewNodeLimit


def three_stars_reachable(solver, b, charges, moves, par):
    """Live star check (Swift Solver.threeStarsReachable, web Core.threeStarsReachable): True = 3 stars still
    reachable after `moves` moves (sleepers under grime counted as freed, ladybugs ignored), False = out of
    reach, None = unknown (node limit)."""
    if moves > par:
        return False
    if b.grime_left() == 0:
        return True
    saved = solver.node_limit
    solver.node_limit = STAR_CHECK_NODES
    try:
        return solver.can_finish(b, charges_vec(charges, remaining_sleepers(b)), par - moves)
    except SolverAbort:
        return None
    finally:
        solver.node_limit = saved


def charges_vec(charges, extra=None):
    v = [charges.get(SPECIES[t], 0) for t in range(PLAY_N)]
    if extra:
        for s in extra:
            if s in SPECIES[:PLAY_N]:
                v[SP_INDEX[s]] += 1
    return tuple(max(0, x) for x in v)


def remaining_sleepers(b):
    return [b.sleeper[i] for i in range(b.w * b.h) if b.special[i] == 'sleeper' and b.grime[i] >= 0]


def is_dead_end(solver, b, charges):
    """True when the bug charges (no ladybug) cannot clear the board even if every sleeper still under
    grime were already freed. If the search runs out of nodes the answer is False (unknown)."""
    if b.grime_left() == 0:
        return False
    solver.nodes = 0
    try:
        return not solver.feasible(b, charges_vec(charges, remaining_sleepers(b)))
    except SolverAbort:
        return False

# ---------------------------------------------------------------------------
# Frame shapes. Returns a sorted list of flat indices. Every shape has frame cells inside the
# playing area too ("bars"): pieces may be laid across them, the frame cells are cut out, so a run
# of one colour continues on both sides of a frame cell and no ray can cross it.
# ---------------------------------------------------------------------------
def frame_cells(shape, w, h):
    s = set()

    def add(r, c):
        if 0 <= r < h and 0 <= c < w:
            s.add(r * w + c)

    def corners_tri(k, top=True, bottom=True):
        for r in range(h):
            for c in range(w):
                if top and (r + c < k or r + (w - 1 - c) < k):
                    add(r, c)
                if bottom and ((h - 1 - r) + c < k or (h - 1 - r) + (w - 1 - c) < k):
                    add(r, c)

    mr, mc = h // 2, w // 2
    if shape == 1:      # rounded corners + short vertical bar in the centre
        corners_tri(2)
        for d in (-1, 0, 1):
            add(mr + d, mc)
    elif shape == 2:    # plus-shaped hole in the centre
        for dr, dc in [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]:
            add(mr + dr, mc + dc)
    elif shape == 3:    # octagon + short horizontal bar in the centre
        corners_tri(3)
        for d in (-1, 0, 1):
            add(mr, mc + d)
    elif shape == 4:    # notches 2 deep in the middle of each edge
        for d in (0, 1):
            add(d, mc); add(h - 1 - d, mc); add(mr, d); add(mr, w - 1 - d)
    elif shape == 5:    # ring: 3x3 hole
        for dr in (-1, 0, 1):
            for dc in (-1, 0, 1):
                add(mr + dr, mc + dc)
    elif shape == 6:    # arched window + mullion at the bottom
        corners_tri(4, top=True, bottom=False)
        for d in (1, 2, 3):
            add(h - d, mc)
    elif shape == 7:    # two pillars
        for d in (-1, 0, 1):
            add(mr + d, 2); add(mr + d, w - 3)
    elif shape == 8:    # cross: 2x2 corners removed + centre cell
        for r in (0, 1):
            for c in (0, 1):
                add(r, c); add(r, w - 1 - c); add(h - 1 - r, c); add(h - 1 - r, w - 1 - c)
        add(mr, mc)
    elif shape == 9:    # rounded corners + diagonal bar
        corners_tri(2)
        for d in (-1, 0, 1):
            add(mr + d, mc + d)
    elif shape == 10:   # heart-ish: deep bottom corners, notch at top centre, centre bar
        corners_tri(4, top=False, bottom=True)
        add(0, mc)
        add(0, 0); add(0, w - 1)
        add(mr - 1, mc); add(mr, mc)
    return sorted(s)


# ---------------------------------------------------------------------------
# Difficulty table (spec section 6) + saw-tooth
# ---------------------------------------------------------------------------
# (first, last, size, species, pieces min/max, slack, density min/max %, colours, touch %)
BANDS = [
    (1, 7, 6, ['ant'], 3, 5, 3, 40, 55, 4, 0),
    (8, 10, 6, ['ant'], 3, 5, 3, 40, 55, 4, 10),
    (11, 20, 7, ['ant', 'longhorn'], 5, 7, 3, 50, 60, 4, 15),
    (21, 30, 7, ['ant', 'longhorn', 'bee'], 5, 7, 3, 55, 65, 5, 20),
    (31, 40, 8, ['ant', 'longhorn', 'bee', 'caterpillar'], 7, 9, 2, 60, 70, 5, 30),
    (41, 60, 8, ['ant', 'longhorn', 'bee', 'caterpillar'], 8, 10, 2, 65, 75, 6, 35),
    (61, 80, 8, ['ant', 'longhorn', 'bee', 'caterpillar'], 8, 10, 2, 70, 80, 6, 40),
    (81, 100, 9, ['ant', 'longhorn', 'bee', 'caterpillar'], 9, 11, 2, 70, 80, 6, 40),
    (101, 120, 9, ['ant', 'longhorn', 'bee', 'caterpillar'], 10, 12, 1, 70, 85, 6, 40),
    (121, 140, 9, ['ant', 'longhorn', 'bee', 'caterpillar', 'scarab'], 10, 12, 1, 75, 85, 6, 40),
    (141, 200, 10, ['ant', 'longhorn', 'bee', 'caterpillar', 'scarab'], 11, 14, 1, 75, 90, 6, 40),
    (201, 500, 10, ['ant', 'longhorn', 'bee', 'caterpillar', 'scarab'], 11, 14, 1, 75, 90, 6, 40),
]

NEW_MECHANIC = {1: 'ant', 4: 'guest_caterpillar', 6: 'ladybug', 11: 'longhorn', 13: 'undo', 21: 'bee', 31: 'caterpillar',
                41: 'double', 61: 'sleeper', 81: 'crumb', 101: 'frame', 121: 'scarab', 141: 'varnish',
                201: 'lock', 251: 'resin', 301: 'arrow', 351: 'mold', 401: 'bridge', 451: 'tunnel'}

# Levels 201-500 (spec 02 section 4.1): a new mechanic every 50 levels. The band's own mechanic is on every level
# of the band; on even levels one earlier 201+ mechanic comes back (rotation), with a smaller count.
# Levels 501+ (Dec 2026): no new mechanic; every 50 levels a new PAIR of the six mechanics (MECH_PAIRS, cycling
# past 1000 in the runtime generator), both on every level of the block (first with its own count, second with
# the "comes back" count).
LEVEL_COUNT = 1000
LEGACY_LEVEL_COUNT = 500   # boss levels <= 500 keep the parameters (and so the boards) of the 500-level build
PAIRS_FROM = 501
MECH_PAIRS = [('lock', 'arrow'), ('resin', 'mold'), ('bridge', 'tunnel'), ('lock', 'mold'), ('arrow', 'tunnel'),
              ('resin', 'bridge'), ('mold', 'tunnel'), ('lock', 'bridge'), ('arrow', 'resin'), ('lock', 'tunnel')]
# 501-951: first level of each mechanic-pair block, key "<a>+<b>" (no tutorial text yet: the UI ignores unknown keys)
NEW_MECHANIC.update({lid: '+'.join(MECH_PAIRS[(lid - 501) // 50]) for lid in range(501, 1000, 50)})
MECH_BANDS = [(201, 'lock'), (251, 'resin'), (301, 'arrow'), (351, 'mold'), (401, 'bridge'), (451, 'tunnel')]
MECH_PARAM = {'lock': 'locks', 'resin': 'resin', 'arrow': 'arrows', 'mold': 'mold', 'bridge': 'bridges',
              'tunnel': 'tunnels'}
MECH_COUNT = {'lock': (1, 2), 'resin': (2, 4), 'arrow': (2, 3), 'mold': (1, 2), 'bridge': (2, 3), 'tunnel': (1, 1)}
MECH_COUNT_BACK = {'lock': (1, 1), 'resin': (1, 2), 'arrow': (1, 2), 'mold': (1, 1), 'bridge': (1, 2), 'tunnel': (1, 1)}


def mechanics_for_level(level_id):
    """[(mechanic, min, max)] of a campaign level (empty below 201)."""
    if level_id >= PAIRS_FROM:
        a, b = mech_pair(level_id)
        return [(a,) + MECH_COUNT[a], (b,) + MECH_COUNT_BACK[b]]
    own = [k for k, (first, _) in enumerate(MECH_BANDS) if first <= level_id]
    if not own:
        return []
    k = own[-1]
    name = MECH_BANDS[k][1]
    out = [(name,) + MECH_COUNT[name]]
    prev = [m for _, m in MECH_BANDS[:k]]
    if prev and level_id % 2 == 0:
        back = prev[(level_id // 2) % len(prev)]
        out.append((back,) + MECH_COUNT_BACK[back])
    return out


def mech_pair(level_id):
    """Levels 501+: the two mechanics of the level's 50-level block."""
    return MECH_PAIRS[((level_id - PAIRS_FROM) // 50) % len(MECH_PAIRS)]

MAX_COMP = 24          # a touching piece may not grow its same-colour group beyond this many cells
COMBO_MIN = 10         # "Glutton!" size; levels >= 4 need such a move in the optimal solution
COMBO_FROM = 4         # first level with a combo piece (levels 1-3 are the tutorial)
GUEST_LEVELS = (4, 20)  # a "guest" caterpillar lays the combo piece before any combo bug is unlocked


# Levels 201+ (Dec 2026 curve): three tiers 201-300 / 301-400 / 401-500 with more pieces and less spare charge
# (slack 3 / 2 / 2, pieces 11-12 / 12-13 / 13-14), then 501+ (bundled up to LEVEL_COUNT, generated at runtime
# beyond) where every level carries a pair of mechanics. Saw-tooth inside each tier (curve_role): every 10th level
# very hard (slack 1, +3 pieces), every other 5th hard (slack - 1, +2 pieces), bosses (docs/09 table), a 2-3 level
# easier "breather" after each boss (slack + 1, -2 pieces) and a 2-level "ramp" before it (+1 piece). Spare charges
# never drop below 1 (owner rule: charges >= par + 1). Bundled levels get their seed from the human-like bot
# (sim_players.tune_curve); levels past LEVEL_COUNT are generated at runtime (Swift Generator) with the plain seed
# and no tuning, so their tier is a bit milder. Untuned boards (default seed, human-like bot, Dec 2026 survey):
# normal first try ~80% / ~70% / ~43% (slack 1; now slack 2) / ~55% in 201-300 / 301-400 / 401-500 / 501-1000.
# (first, last, pieces min, pieces max, slack of a normal level); last None = open end.
CURVE_TIERS = [
    (201, 300, 11, 12, 3),
    (301, 400, 12, 13, 2),
    (401, 500, 13, 14, 2),
    (501, 1000, 13, 14, 2),      # + a pair of mechanics on every level (MECH_PAIRS)
    (1001, None, 12, 13, 2),     # runtime only (Swift Generator, no seed tuning): a bit milder
]
BOSS_FIXED = (30, 45)
BOSS_EVERY = (75, 25)          # every 25th level from 75
BOSS_EXTRA = (220, 40)         # every 40th level from 220 (levels_v2.BOSS_CFG, Swift BossLevelsConfig.standard)


def is_boss_level(level_id):
    """docs/09 section 3 boss table rule (open-ended; levels_v2.boss_levels lists it up to LEVEL_COUNT)."""
    if level_id in BOSS_FIXED:
        return True
    if level_id >= BOSS_EVERY[0] and (level_id - BOSS_EVERY[0]) % BOSS_EVERY[1] == 0:
        return True
    return level_id >= BOSS_EXTRA[0] and (level_id - BOSS_EXTRA[0]) % BOSS_EXTRA[1] == 0


def curve_role(level_id):
    """Saw-tooth role of a level 201+: boss / very_hard / hard / breather / ramp / normal (first match wins)."""
    if is_boss_level(level_id):
        return 'boss'
    if level_id % 10 == 0:
        return 'very_hard'
    if level_id % 5 == 0:
        return 'hard'
    if (is_boss_level(level_id - 1) or is_boss_level(level_id - 2)
            or (is_boss_level(level_id - 3) and (level_id - 3) % 50 == 0)):
        return 'breather'
    if is_boss_level(level_id + 1) or is_boss_level(level_id + 2):
        return 'ramp'
    return 'normal'


def curve_tier(level_id):
    for t in CURVE_TIERS:
        if t[0] <= level_id and (t[1] is None or level_id <= t[1]):
            return t
    return CURVE_TIERS[-1]


def params_for_level(level_id):
    """Generator parameters for campaign level `level_id` (1-based): levels 1-200 as before (`params_legacy`),
    201+ from the tier curve (`_params_curve`)."""
    if level_id <= 200:
        return params_legacy(level_id)
    return _params_curve(level_id)


def _params_curve(level_id):
    """Levels 201+: CURVE_TIERS + curve_role (see above). Same board size, species, density and specials as the
    old 201-500 band."""
    p = params_legacy(level_id)     # size 10, five species, density 75-90, 6 colours, touch 40, specials
    _, _, pmin, pmax, slack = curve_tier(level_id)
    p['piecesMin'], p['piecesMax'], p['slack'], p['difficulty'] = pmin, pmax, slack, 0
    role = curve_role(level_id)
    if role in ('boss', 'very_hard'):
        p['difficulty'] = 2
        p['piecesMin'] += 3; p['piecesMax'] += 3
        p['slack'] = 1
    elif role == 'hard':
        p['difficulty'] = 1
        p['piecesMin'] += 2; p['piecesMax'] += 2
        p['slack'] = max(1, p['slack'] - 1)
    elif role == 'breather':
        p['piecesMin'] -= 2; p['piecesMax'] -= 2
        p['slack'] += 1
    elif role == 'ramp':
        p['piecesMin'] += 1; p['piecesMax'] += 1
    return p


def params_legacy(level_id):
    """Generator parameters of the 500-level build (levels > 500 reuse the last band). Used for levels 1-200 and
    for the bundled boss levels 201-500 (levels_v2.campaign_params), which stay as they were."""
    band = BANDS[-1]
    for b in BANDS:
        if b[0] <= level_id <= b[1]:
            band = b
            break
    _, _, size, species, pmin, pmax, slack, dmin, dmax, colors, touch = band
    p = {
        'width': size, 'height': size, 'species': list(species),
        'piecesMin': pmin, 'piecesMax': pmax, 'slack': slack,
        'densityMin': dmin, 'densityMax': dmax, 'colors': colors, 'touchPct': touch,
        'combo': level_id >= COMBO_FROM,
        # guest bug: lays only the combo piece, makes at most one move in the optimal solution and gets exactly
        # that charge (no slack)
        'guest': 'caterpillar' if GUEST_LEVELS[0] <= level_id <= GUEST_LEVELS[1] else None,
        'introduce': {1: 'ant', 11: 'longhorn', 21: 'bee', 31: 'caterpillar', 121: 'scarab'}.get(level_id),
        'doublesMin': 0, 'doublesMax': 0, 'sleepersMin': 0, 'sleepersMax': 0,
        'crumbsMin': 0, 'crumbsMax': 0, 'varnishMin': 0, 'varnishMax': 0,
        'frameShape': 0, 'difficulty': 0,
        # levels 201+ (all 0 below): see mechanics_for_level
        'locksMin': 0, 'locksMax': 0, 'resinMin': 0, 'resinMax': 0, 'arrowsMin': 0, 'arrowsMax': 0,
        'moldMin': 0, 'moldMax': 0, 'bridgesMin': 0, 'bridgesMax': 0, 'tunnelsMin': 0, 'tunnelsMax': 0,
    }
    if level_id >= 41:
        p['doublesMin'], p['doublesMax'] = (1, 2) if level_id <= 60 else (1, 3)
    if level_id >= 61:
        p['sleepersMin'], p['sleepersMax'] = 1, 1
    if level_id >= 81:
        p['crumbsMin'], p['crumbsMax'] = 1, 3
    if 101 <= level_id <= 120:
        p['frameShape'] = (level_id - 101) % 10 + 1
    elif level_id > 120 and level_id % 3 == 0:
        p['frameShape'] = (level_id // 3) % 10 + 1
    if level_id >= 141:
        p['varnishMin'], p['varnishMax'] = (1, 2) if level_id <= 200 else (0, 1)
    for name, lo, hi in mechanics_for_level(level_id):
        key = MECH_PARAM[name]
        p[key + 'Min'], p[key + 'Max'] = lo, hi
    # Tutorial: levels 1-3 are tiny and clean (3 segments, no filler).
    if level_id <= 3:
        p['piecesMin'] = p['piecesMax'] = 3
        p['densityMin'], p['densityMax'] = 0, 40
    # Saw-tooth. Slack never goes below 1.
    if level_id % 20 == 0:
        p['difficulty'] = 2
        p['piecesMin'] += 3; p['piecesMax'] += 3
        p['slack'] = 1
    elif level_id % 5 == 0 and level_id > 10:
        p['difficulty'] = 1
        p['piecesMin'] += 2; p['piecesMax'] += 2
        p['slack'] = max(1, p['slack'] - 1)
    elif level_id % 5 == 1 and level_id > 11:
        p['slack'] += 1
    return p


def daily_params():
    """Daily puzzle (spec section 9): 8x8, 4 species, like levels 61-80 without saw-tooth."""
    p = params_legacy(62)
    p['difficulty'] = 0
    p['introduce'] = None
    p['guest'] = None
    return p


# ---------------------------------------------------------------------------
# Generator
# ---------------------------------------------------------------------------
def _shape(rng, species, w, h, big=False):
    """Random piece shape: list of (r, c). `big` = the combo piece (bee/scarab arms 2-3, caterpillar 10-13)."""
    if species == 'ant':
        L = 2 + rng.int(4)
        r = rng.int(h)
        c = rng.int(w - L + 1)
        return [(r, c + k) for k in range(L)]
    if species == 'longhorn':
        L = 2 + rng.int(4)
        c = rng.int(w)
        r = rng.int(h - L + 1)
        return [(r + k, c) for k in range(L)]
    if species in ('bee', 'scarab'):
        r = rng.int(h)
        c = rng.int(w)
        cells = [(r, c)]
        for dr, dc in RAYS[species]:
            L = (2 if big else 1) + rng.int(2)
            for k in range(1, L + 1):
                cells.append((r + dr * k, c + dc * k))
        return cells
    if species == 'caterpillar':
        r = rng.int(h)
        c = rng.int(w)
        target = (10 if big else 4) + rng.int(4 if big else 5)
        cells = [(r, c)]
        seen = {(r, c)}
        guard = 0
        while len(cells) < target and guard < 80:
            guard += 1
            ar, ac = cells[rng.int(len(cells))]
            dr, dc = BFS_DIRS[rng.int(4)]
            nr, nc = ar + dr, ac + dc
            if 0 <= nr < h and 0 <= nc < w and (nr, nc) not in seen:
                seen.add((nr, nc))
                cells.append((nr, nc))
        return cells
    raise ValueError(species)


def _cut(b, cells):
    """Flat indices of the shape without frame cells; None if off the board, overlapping grime,
    or fewer than 2 cells remain."""
    w, h = b.w, b.h
    out = []
    for r, c in cells:
        if r < 0 or c < 0 or r >= h or c >= w:
            return None
        i = r * w + c
        if b.grime[i] >= 0:
            return None
        if b.special[i] != 'frame':
            out.append(i)
    return out if len(out) >= 2 else None


def _neighbour_colours(b, flat):
    """Sorted grime colours 8-adjacent to the shape (outside it)."""
    w, h = b.w, b.h
    own = set(flat)
    cols = set()
    for i in flat:
        r, c = divmod(i, w)
        for dr in (-1, 0, 1):
            for dc in (-1, 0, 1):
                nr, nc = r + dr, c + dc
                if 0 <= nr < h and 0 <= nc < w:
                    j = nr * w + nc
                    if j not in own and b.grime[j] >= 0:
                        cols.add(b.grime[j])
    return sorted(cols)


def _group_size_with(b, flat, col):
    """Size of the same-colour 8-connected group the shape would form with colour col."""
    w, h = b.w, b.h
    own = set(flat)
    seen = set(flat)
    stack = list(flat)
    while stack:
        i = stack.pop()
        r, c = divmod(i, w)
        for dr in (-1, 0, 1):
            for dc in (-1, 0, 1):
                nr, nc = r + dr, c + dc
                if 0 <= nr < h and 0 <= nc < w:
                    j = nr * w + nc
                    if j not in seen and (j in own or b.grime[j] == col):
                        seen.add(j)
                        stack.append(j)
    return len(seen)


def _colour_group(b, i):
    """Sorted 8-connected group of cells with the primary colour of cell i."""
    w, h = b.w, b.h
    col = b.grime[i]
    seen = {i}
    stack = [i]
    while stack:
        j = stack.pop()
        r, c = divmod(j, w)
        for dr in (-1, 0, 1):
            for dc in (-1, 0, 1):
                nr, nc = r + dr, c + dc
                if 0 <= nr < h and 0 <= nc < w:
                    k = nr * w + nc
                    if k not in seen and b.grime[k] == col:
                        seen.add(k)
                        stack.append(k)
    return sorted(seen)


def has_mechanics(p):
    return any(p.get(k + 'Max', 0) > 0 for k in ('locks', 'resin', 'arrows', 'mold', 'bridges', 'tunnels'))


def _place_mechanics(p, rng, b, pieces, taken):
    """Levels 201+: locks, resin, arrows, mould, two-tone cells, tunnels (in this order; each draws its count
    with _range, so nothing is drawn when a mechanic is off). Cells used by a mechanic go into `taken`
    (no sleeper / crumb / other mechanic on them)."""
    w, h = b.w, b.h
    n = w * h
    m = b.mech

    def free(i):
        return b.grime[i] >= 0 and b.special[i] == 'none' and i not in taken

    def nb4(i):
        r, c = divmod(i, w)
        out = []
        for d, (dr, dc) in enumerate(BFS_DIRS):
            nr, nc = r + dr, c + dc
            if 0 <= nr < h and 0 <= nc < w:
                out.append((d, nr * w + nc))
        return out

    # locks: an inner cell of a piece (>= 3 cells); its key: a cell of the same colour group, >= 2 cells away
    n_lock = _range(rng, p['locksMin'], p['locksMax'])
    cand = [k for k, pc in enumerate(pieces) if len(pc['cells']) >= 3]
    for _ in range(n_lock):
        if not cand:
            break
        cells = pieces[cand.pop(rng.int(len(cand)))]['cells']
        lock = cells[1 + rng.int(len(cells) - 2)]
        if not free(lock):
            continue
        lr, lc = divmod(lock, w)
        keys = [j for j in _colour_group(b, lock) if free(j) and max(abs(j // w - lr), abs(j % w - lc)) >= 2]
        if not keys:
            continue
        key = keys[rng.int(len(keys))]
        m.lockkey[lock] = key
        taken.add(lock)
        taken.add(key)
    # resin: cells with >= 2 same-colour 4-neighbours (inside a run or a blob)
    n_resin = _range(rng, p['resinMin'], p['resinMax'])
    cand = [i for i in range(n) if free(i) and sum(1 for _, j in nb4(i) if b.grime[j] == b.grime[i]) >= 2]
    for _ in range(min(n_resin, len(cand))):
        i = cand.pop(rng.int(len(cand)))
        m.resin[i] = True
        taken.add(i)
    # arrows: (cell, direction) with a same-colour neighbour that way and one at a right angle (a ray coming
    # from there turns)
    n_arrow = _range(rng, p['arrowsMin'], p['arrowsMax'])
    cand = []
    for i in range(n):
        if not free(i):
            continue
        same = {d for d, j in nb4(i) if b.grime[j] == b.grime[i]}
        for d in sorted(same):
            if (d + 1) % 4 in same or (d + 3) % 4 in same:
                cand.append((i, d))
    for _ in range(n_arrow):
        if not cand:
            break
        i, d = cand[rng.int(len(cand))]
        m.arrow[i] = d
        taken.add(i)
        cand = [x for x in cand if x[0] != i]
    # mould: whole pieces (>= 3 cells, 1 layer, no special / mechanic on them)
    n_mold = _range(rng, p['moldMin'], p['moldMax'])
    cand = [k for k, pc in enumerate(pieces)
            if len(pc['cells']) >= 3 and all(free(i) and b.layers[i] == 1 for i in pc['cells'])]
    for _ in range(min(n_mold, len(cand))):
        cells = pieces[cand.pop(rng.int(len(cand)))]['cells']
        if not all(free(i) for i in cells):
            continue
        for i in cells:
            m.mold[i] = True
            taken.add(i)
    # two-tone cells: a 1-layer cell with a same-colour 4-neighbour and a 4-neighbour of another colour,
    # which becomes its second colour
    n_bridge = _range(rng, p['bridgesMin'], p['bridgesMax'])
    cand = []
    for i in range(n):
        if not free(i) or b.layers[i] != 1:
            continue
        own = any(b.grime[j] == b.grime[i] for _, j in nb4(i))
        others = sorted({b.grime[j] for _, j in nb4(i) if b.grime[j] >= 0 and b.grime[j] != b.grime[i]})
        if own and others:
            cand.append((i, others))
    for _ in range(min(n_bridge, len(cand))):
        i, others = cand.pop(rng.int(len(cand)))
        if not free(i):
            continue
        m.grime2[i] = others[rng.int(len(others))]
        taken.add(i)
    # tunnels: two clean cells A, B (not frame, not next to another tunnel) and a direction d such that a
    # ray of colour col running d hits A (grime col at A - d) and goes on after B (grime col at B + d),
    # joining two different groups
    n_tunnel = _range(rng, p['tunnelsMin'], p['tunnelsMax'])
    for _ in range(n_tunnel):
        group = {}
        for i in range(n):
            if b.grime[i] >= 0 and i not in group:
                for j in _colour_group(b, i):
                    group[j] = i

        def open_cell(t):
            if b.grime[t] >= 0 or b.special[t] != 'none' or m.tunnel[t] >= 0:
                return False
            r, c = divmod(t, w)
            for dr in (-1, 0, 1):
                for dc in (-1, 0, 1):
                    nr, nc = r + dr, c + dc
                    if 0 <= nr < h and 0 <= nc < w and m.tunnel[nr * w + nc] >= 0:
                        return False
            return True

        ins = {}   # (d, colour) -> [(A, grime cell before A)]
        for a in range(n):
            if not open_cell(a):
                continue
            for d, x in nb4(a):       # x = A - d' with d' the opposite of d: a ray from x running (d+2)%4 hits A
                if b.grime[x] >= 0 and m.grime2[x] < 0:
                    ins.setdefault(((d + 2) % 4, b.grime[x]), []).append((a, x))
        pairs = set()
        for (d, col), lst in ins.items():
            outs = ins.get(((d + 2) % 4, col), [])   # B with grime col at B + d
            for a, x in lst:
                for t, y in outs:
                    ar, ac = divmod(a, w)
                    tr, tc = divmod(t, w)
                    if a != t and max(abs(ar - tr), abs(ac - tc)) >= 3 and group[x] != group[y]:
                        pairs.add((min(a, t), max(a, t)))
        if not pairs:
            break
        a, t = sorted(pairs)[rng.int(len(pairs))]
        m.tunnel[a] = t
        m.tunnel[t] = a


def _range(rng, lo, hi):
    """Draw from [lo, hi]. Consumes one RNG value only if hi > lo."""
    if hi <= lo:
        return lo
    return lo + rng.int(hi - lo + 1)


def _try_once(p, rng):
    """One generation attempt (all RNG draws). Returns a pending level dict (no par / charges yet) with
    the shape-interestingness flag, or None when a piece could not be placed."""
    w, h = p['width'], p['height']
    species = p['species']
    b = Board(w, h)
    for i in frame_cells(p['frameShape'], w, h):
        b.special[i] = 'frame'
    playable = sum(1 for s in b.special if s != 'frame')

    # 1. piece list: one of each species first, then random species
    n_pieces = _range(rng, p['piecesMin'], p['piecesMax'])
    plist = []
    for k in range(n_pieces):
        if k < len(species):
            plist.append(species[k])
        else:
            plist.append(species[rng.int(len(species))])
    # place bulky shapes first (stable order): scarab, bee, caterpillar, longhorn, ant
    order = {'scarab': 0, 'bee': 1, 'caterpillar': 2, 'longhorn': 3, 'ant': 4}
    plist.sort(key=lambda s: order[s])
    # combo piece (levels >= 4): one big bee / caterpillar / scarab, placed first; on levels 4-20 the guest lays it
    big_sp = None
    if p['combo']:
        pool = list(species) + ([p['guest']] if p.get('guest') else [])
        cands = [s for s in ('bee', 'caterpillar', 'scarab') if s in pool]
        if cands:
            big_sp = cands[rng.int(len(cands))]

    pieces = []  # dicts: species, cells (flat)
    filled = [0]

    def commit(sp, flat, col):
        for i in flat:
            b.grime[i] = col
            b.layers[i] = 1
        pieces.append({'species': sp, 'cells': flat, 'color': col})
        filled[0] += len(flat)

    def place(sp, big=False):
        toucher = False
        if p['touchPct'] > 0 and pieces and not big:
            toucher = rng.int(100) < p['touchPct']
        if toucher:
            for _ in range(300):
                flat = _cut(b, _shape(rng, sp, w, h))
                if flat is None:
                    continue
                cols = _neighbour_colours(b, flat)
                if not cols:
                    continue
                col = cols[rng.int(len(cols))]
                if _group_size_with(b, flat, col) <= MAX_COMP:
                    commit(sp, flat, col)
                    return True
        for _ in range(300):
            flat = _cut(b, _shape(rng, sp, w, h, big))
            col = rng.int(p['colors'])
            if flat is None or (big and len(flat) < COMBO_MIN):
                continue
            if _group_size_with(b, flat, col) == len(flat):   # no same-colour neighbour
                commit(sp, flat, col)
                return True
        return False

    # 2. base pieces
    if big_sp is not None and not place(big_sp, big=True):
        return None
    for sp in plist:
        if not place(sp):
            return None
    # 3. filler up to the minimum density; stops after FILLER_FAILS pieces that could not be placed
    fails = 0
    while filled[0] * 100 < p['densityMin'] * playable and fails < FILLER_FAILS:
        if not place(species[rng.int(len(species))]):
            fails += 1

    # 7. interestingness of the shapes (before specials)
    interesting = True
    if len(species) >= 2:
        counts = {}
        for pc in pieces:
            counts[pc['species']] = counts.get(pc['species'], 0) + 1
        if max(counts.values()) * 100 > 70 * len(pieces):
            interesting = False

    # 4. doubles: whole pieces get 2 layers
    n_double = min(_range(rng, p['doublesMin'], p['doublesMax']), len(pieces))
    cand = list(range(len(pieces)))
    for _ in range(n_double):
        k = cand.pop(rng.int(len(cand)))
        for i in pieces[k]['cells']:
            b.layers[i] = 2
    # varnish: one inner cell of an ant / longhorn run (>= 3 cells): the run's own bug stops at it
    n_var = _range(rng, p['varnishMin'], p['varnishMax'])
    cand = [k for k, pc in enumerate(pieces) if pc['species'] in NO_VARNISH and len(pc['cells']) >= 3]
    for _ in range(min(n_var, len(cand))):
        k = cand.pop(rng.int(len(cand)))
        cells = pieces[k]['cells']
        b.special[cells[1 + rng.int(len(cells) - 2)]] = 'varnish'
    # 4b. levels 201+: locks, resin, arrows, mould, two-tone cells, tunnels
    taken = set()
    if has_mechanics(p):
        b.mech = Mech(w * h)
        _place_mechanics(p, rng, b, pieces, taken)
    # 5. sleepers (species of a random piece) and crumbs under random grime cells (not varnish, no mechanic)
    n_sleep = _range(rng, p['sleepersMin'], p['sleepersMax'])
    cand = [i for i in range(w * h) if b.grime[i] >= 0 and b.special[i] == 'none' and i not in taken]
    for _ in range(min(n_sleep, len(cand))):
        i = cand.pop(rng.int(len(cand)))
        b.special[i] = 'sleeper'
        b.sleeper[i] = pieces[rng.int(len(pieces))]['species']
    n_crumb = _range(rng, p['crumbsMin'], p['crumbsMax'])
    for _ in range(min(n_crumb, len(cand))):
        i = cand.pop(rng.int(len(cand)))
        b.special[i] = 'crumb'
    # slack rolls: mapped onto the species of the optimal solution later (keeps the RNG stream
    # independent from the solver)
    slack_rolls = [rng.int(1 << 16) for _ in range(p['slack'])]
    return {'board': b, 'interesting': interesting, 'pieces': len(pieces), 'slack_rolls': slack_rolls,
            'density': round(filled[0] / playable, 3)}


def _finish(p, pend):
    """Solves a pending level. Returns (level dict, has_combo) or None if the solver gave up."""
    b = pend['board']
    w, h = b.w, b.h
    guest = p.get('guest')
    if guest in p['species']:
        guest = None
    allowed = [SP_INDEX[s] for s in p['species']] + ([SP_INDEX[guest]] if guest else [])
    solver = Solver.for_board(b, allowed)
    try:
        if guest:
            # the guest bug may make at most one move: par / solution under that cap (other bugs unlimited)
            cap = [0] * PLAY_N
            for s in p['species']:
                cap[SP_INDEX[s]] = sum(b.layers)
            cap[SP_INDEX[guest]] = 1
            r = solver.best_with(b, cap)
            res = None
            if r is not None:
                vec = [0] * PLAY_N
                for sp, _, _ in r[1]:
                    vec[sp] += 1
                res = (r[0], tuple(vec), r[1])
        else:
            res = solver.best_unlimited(b)
    except SolverAbort:
        return None
    if res is None:
        return None
    par, vec, sol = res
    charges = {s: vec[SP_INDEX[s]] for s in p['species']}
    rolls = list(pend['slack_rolls'])
    # the bug introduced on this level always gets a charge (the first slack charge if the solution skips it)
    intro = p.get('introduce')
    if intro in charges and charges[intro] == 0 and rolls:
        rolls.pop(0)
        charges[intro] = 1
    used = [s for s in p['species'] if vec[SP_INDEX[s]] > 0] or list(p['species'])
    for roll in rolls:
        charges[used[roll % len(used)]] += 1
    if guest:   # the guest gets exactly what the optimal solution uses (0 or 1), never slack
        charges[guest] = vec[SP_INDEX[guest]]
    # bugs without charges are not part of the level (not shown in the squad)
    charges = {s: v for s, v in charges.items() if v > 0}
    # combo: biggest move of the solution, replayed on the board
    bb = b.copy()
    best = 0
    for sp, r, c in sol:
        e = cells_to_eat(bb, SPECIES[sp], r, c)
        best = max(best, len(e))
        apply_cells(bb, e)
    special = []
    for i in range(w * h):
        s = b.special[i]
        special.append('sleeper:' + b.sleeper[i] if s == 'sleeper' else s)
    lv = {
        'width': w, 'height': h,
        'grime': b.grime[:], 'layers': b.layers[:], 'special': special,
        'charges': charges, 'par': par, 'solution': [list(m) for m in sol],
        'difficulty': p['difficulty'],
        'mech': b.mech.to_json() if b.mech is not None else {},
        '_pieces': pend['pieces'], '_slack': len(pend['slack_rolls']), '_density': pend['density'],
        '_combo': best, '_nodes': solver.nodes,
    }
    return lv, best >= COMBO_MIN


MAX_ATTEMPTS = 40


def generate(p, seed):
    """Deterministic: one SplitMix64 stream for all attempts. Returns the first level that is interesting
    (shapes) and, if p['combo'], has a move of >= COMBO_MIN cells in its optimal solution; otherwise the
    first solvable placeable attempt; None if nothing could be placed/solved."""
    rng = SplitMix64(seed)
    fallback = []
    for _ in range(MAX_ATTEMPTS):
        pend = _try_once(p, rng)
        if pend is None or not (pend['interesting'] or not fallback):
            continue
        res = _finish(p, pend)
        if res is None:
            continue
        lv, combo = res
        if pend['interesting'] and (combo or not p['combo']):
            return lv
        if not fallback:
            fallback.append(lv)
    return fallback[0] if fallback else None


# ---------------------------------------------------------------------------
# Verification
# ---------------------------------------------------------------------------
def verify_level(lv):
    b = Board.from_level(lv)
    charges = dict(lv['charges'])
    assert len(lv['grime']) == lv['width'] * lv['height']
    moves = 0
    for sp_i, r, c in lv['solution']:
        sp = SPECIES[sp_i]
        assert sp != 'ladybug'
        assert charges.get(sp, 0) > 0, 'level %s: not enough charges for %s' % (lv.get('id'), sp)
        cells = cells_to_eat(b, sp, r, c)
        assert cells, 'level %s: solution move %s at %d,%d eats nothing' % (lv.get('id'), sp, r, c)
        charges[sp] -= 1
        apply_cells(b, cells)   # sleepers are not needed by the solution
        moves += 1
    assert b.grime_left() == 0, 'level %s: board not clean after solution' % lv.get('id')
    assert moves == lv['par'], 'level %s: moves %d != par %d' % (lv.get('id'), moves, lv['par'])
    # every bundled level, boss levels included, keeps at least one spare charge (charges >= par + 1)
    assert sum(lv['charges'].values()) >= lv['par'] + 1, 'level %s: no slack' % lv.get('id')
    for i, s in enumerate(lv['special']):
        if s == 'frame':
            assert lv['grime'][i] == -1 and lv['layers'][i] == 0
    # levels 201+: the optional keys are consistent with the board
    n = lv['width'] * lv['height']
    g = lv['grime']
    for row in lv.get('locks', []):
        assert len(row) >= 2 and all(g[j] == g[row[0]] >= 0 for j in row), 'level %s: bad lock' % lv.get('id')
    for i in lv.get('resin', []) + lv.get('mold', []):
        assert 0 <= i < n and g[i] >= 0
    for i, d in lv.get('arrows', []):
        assert g[i] >= 0 and 0 <= d <= 3
    for i, c2 in lv.get('bridges', []):
        assert g[i] >= 0 and c2 != g[i] and lv['layers'][i] == 1
    for a, t in lv.get('tunnels', []):
        assert g[a] < 0 and g[t] < 0 and lv['special'][a] == 'none' and lv['special'][t] == 'none'
    return True


# ---------------------------------------------------------------------------
# Campaign
# ---------------------------------------------------------------------------
def default_seed(level_id, k=0):
    return level_id * 7919 + k * 1000003


def painting_ids():
    """Campaign painting ids in game order ("masterpieces" hall entries are event-only and skipped)."""
    try:
        with open(PAINTINGS_JSON, encoding='utf-8') as f:
            return [p['id'] for p in json.load(f) if p.get('hall') != 'masterpieces']
    except (OSError, ValueError, KeyError):
        return ['painting_%02d' % i for i in range(50)]


def _v2():
    sys.path.insert(0, HERE)  # same directory; needed with python3 -I
    import levels_v2  # noqa: E402
    return levels_v2


def build_level(level_id, seed, pids, variant=None):
    """One campaign level. docs/09-10 (tools/levels_v2.py): levels 1-8 use their own layouts, 11 / 13-16
    parameter overrides, boss levels a variant from tools/boss_levels.json (as_is / slack1 / hard1) and get
    "boss": true. Every other level is generated exactly as before (byte-identical JSON)."""
    V = _v2()
    boss = V.is_boss(level_id)
    curve = curve_1_200().get(level_id)   # brain-teaser re-tune of 25-200 (tools/curve_1_200.py) wins
    if curve is not None and curve['seed'] != seed:
        curve = None
    if curve is not None and variant is None:
        variant = curve['variant'] or 'none'
    if boss and variant is None:
        variant = V.load_boss_table().get(level_id, {}).get('variant')
    lv = V.generate_campaign(level_id, seed, variant if variant in ('slack0', 'slack1', 'hard1', 'hard2') else None)
    if lv is None:
        return None
    idx = (level_id - 1) // 4
    out = {
        'id': level_id,
        'paintingId': pids[idx % len(pids)],
        'fragment': (level_id - 1) % 4,
        'width': lv['width'], 'height': lv['height'],
        'grime': lv['grime'], 'layers': lv['layers'], 'special': lv['special'],
        'charges': lv['charges'], 'par': lv['par'], 'solution': lv['solution'],
        'difficulty': lv['difficulty'],
        'newMechanic': NEW_MECHANIC.get(level_id),
        'seed': seed,
    }
    if curve is not None and curve.get('difficulty') is not None:
        out['difficulty'] = curve['difficulty']   # hard (1) / very hard (2) badge of the re-tuned saw-tooth
    out.update(lv['mech'])   # optional keys of levels 201+ (locks, resin, arrows, mold, bridges, tunnels)
    if variant == 'strip':
        out['charges'] = V.strip_slack(out)['charges']
    if boss:
        out['boss'] = True
    out['_meta'] = {k: lv[k] for k in ('_pieces', '_slack', '_density', '_combo', '_nodes')}
    return out


_CURVE_1_200 = None


def curve_1_200():
    """tools/curve_1_200.json: {level id: {variant, seed, difficulty, ...}} of the 25-200 re-tune (cached)."""
    global _CURVE_1_200
    if _CURVE_1_200 is None:
        try:
            with open(os.path.join(HERE, 'curve_1_200.json')) as f:
                _CURVE_1_200 = {int(k): v for k, v in json.load(f).items()}
        except (OSError, ValueError):
            _CURVE_1_200 = {}
    return _CURVE_1_200


def load_seeds():
    try:
        with open(SEEDS_JSON) as f:
            return {int(k): v for k, v in json.load(f).items()}
    except (OSError, ValueError):
        return {}


def build_all(seeds=None, n=LEVEL_COUNT):
    pids = painting_ids()
    seeds = seeds or {}
    bosses = _v2().load_boss_table()
    levels = []
    for lid in range(1, n + 1):
        k = 0
        seed = seeds.get(lid, default_seed(lid))
        if lid in bosses:
            seed = bosses[lid]['seed']
        if lid in curve_1_200():
            seed = curve_1_200()[lid]['seed']
        lv = build_level(lid, seed, pids)
        while lv is None:
            k += 1
            seed = default_seed(lid, k)
            lv = build_level(lid, seed, pids)
        verify_level(lv)
        levels.append(lv)
    return levels


def write_levels(levels, path=OUT_JSON):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    rows = []
    for lv in levels:
        clean = {k: v for k, v in lv.items() if not k.startswith('_')}
        rows.append('  ' + json.dumps(clean, ensure_ascii=False, separators=(',', ':')))
    with open(path, 'w', encoding='utf-8') as f:
        f.write('[\n' + ',\n'.join(rows) + '\n]\n')


def board_ascii(lv):
    w = lv['width']
    lines = []
    for r in range(lv['height']):
        row = []
        for c in range(w):
            i = r * w + c
            s = lv['special'][i]
            if s == 'frame':
                row.append('#')
            elif lv['grime'][i] < 0:
                row.append('.')
            else:
                row.append(str(lv['grime'][i]))
        lines.append(''.join(row))
    return '\n'.join(lines)


def main(argv):
    if '--golden' in argv:
        cases = [(12345, 35), (20261207, 'daily'), (987654321, 150), (555, 107), (4242, 12),
                 # levels 201+: one seed per mechanic (odd levels: only the band's own mechanic), with the
                 # parameters of the 500-level build (Swift Generator.legacyParams)
                 (2011, -211), (2611, -261), (3111, -311), (3611, -361), (4111, -411), (4611, -461),
                 # Dec 2026 curve (Swift Generator.params): 201-300 tier, mechanic pairs, runtime tier past 1000
                 (2361, 236), (5111, 511), (6111, 611), (10111, 1011)]
        for seed, lid in cases:
            if lid == 'daily':
                p = daily_params()
            else:
                p = params_legacy(-lid) if lid < 0 else params_for_level(lid)
            lv = generate(p, seed)
            print('seed', seed, 'level params', lid, '(legacy)' if lid != 'daily' and lid < 0 else '',
                  'biggest move', lv['_combo'])
            print(json.dumps({k: lv[k] for k in ('grime', 'layers', 'special', 'charges', 'par', 'solution', 'mech')}))
        return
    if '--tune' in argv and '--boss' in argv:
        _v2().tune_bosses(argv)
        levels = build_all(load_seeds())
        write_levels(levels)
        print('boss levels tuned; wrote %d levels' % len(levels))
        return
    if '--tune' in argv and '--onboarding' in argv:
        _v2().tune_onboarding(argv)
        levels = build_all(load_seeds())
        write_levels(levels)
        print('levels 1-20 tuned; wrote %d levels' % len(levels))
        return
    if '--tune' in argv:
        sys.path.insert(0, HERE)  # same directory; needed with python3 -I
        import sim_players  # noqa: E402
        sim_players.tune_and_save(argv)
        return
    levels = build_all(load_seeds())
    write_levels(levels)
    print('wrote %d levels to %s' % (len(levels), OUT_JSON))
    print('all levels verified: solution replays clean, moves == par, charges >= par + 1')


if __name__ == '__main__':
    main(sys.argv[1:])
